import gleam/bool
import gleam/dict
import gleam/erlang/process
import gleam/http/request
import gleam/http/response
import gleam/int
import gleam/list
import gleam/option
import gleam/result
import gleam/string
import gleam/time/duration
import gleam/time/timestamp
import gleam/uri
import presentable_soup as soup
import spoon/internal/config
import spoon/internal/crawl
import spoon/internal/frontier
import spoon/internal/policy_cache
import spoon/internal/requestable
import spoon/resource
import spoon/visit

pub fn run(
  scoop: frontier.Scoop,
  config: config.Config(scraped),
  policy_cache: process.Name(policy_cache.Message),
) -> crawl.Event(scraped) {
  let config.Config(fetch:, scrape:, user_agent:, respect_robots:, ..) = config
  let policy_answer = case respect_robots {
    True ->
      process.call(process.named_subject(policy_cache), 10_000, fn(reply) {
        policy_cache.Check(scoop:, reply:)
      })
    False -> Ok(policy_cache.PolicyAnswer(True, option.None))
  }
  case policy_answer {
    Ok(policy_cache.PolicyAnswer(allowed:, delay_ms:)) -> {
      case allowed {
        False ->
          //#(delay_ms, crawl.Skipped(visit.Disallowed))
          crawl.Attempted(
            scoop:,
            crawl_delay_ms: delay_ms,
            attempt: crawl.Skipped(visit.Disallowed),
          )
        True ->
          case do_fetch(scoop, user_agent, fetch) {
            Ok(response) ->
              crawl.Attempted(
                scoop:,
                crawl_delay_ms: delay_ms,
                attempt: responded(scoop, response, scrape),
              )
            Error(failure) ->
              crawl.Attempted(
                scoop:,
                crawl_delay_ms: delay_ms,
                attempt: crawl.Failed(failure),
              )
          }
      }
    }
    Error(failure) ->
      crawl.Attempted(
        scoop:,
        crawl_delay_ms: option.None,
        attempt: crawl.Failed(failure),
      )
  }
}

fn responded(
  scoop: frontier.Scoop,
  response: response.Response(String),
  scrape: fn(resource.Resource(scraped), response.Response(String)) ->
    resource.Resource(scraped),
) -> crawl.Attempt(scraped) {
  let prefilled =
    resource.from_scoop(scoop)
    |> prefill_anchors(response.body)
    |> prefill_location_header(response.headers)
  let scraped_resource = case
    http_ok(response.status) && is_noindex(response.body)
  {
    True -> prefilled
    False -> scrape(prefilled, response)
  }
  crawl.Responded(
    status: response.status,
    links: resource.requestable_links(scraped_resource),
    scraped: resource.scraped(scraped_resource),
  )
}

fn prefill_location_header(
  resource: resource.Resource(scraped),
  headers: List(#(String, String)),
) -> resource.Resource(scraped) {
  case headers |> dict.from_list() |> dict.get("location") {
    Ok(location) ->
      case uri.parse(location) {
        Ok(link) ->
          case resource.add_link(resource, link) {
            Ok(new_resource) -> new_resource
            Error(_) -> resource
          }
        Error(_) -> resource
      }
    Error(_) -> resource
  }
}

fn prefill_anchors(
  resource: resource.Resource(scraped),
  body: String,
) -> resource.Resource(scraped) {
  [soup.with_tag("a")]
  |> soup.elements()
  |> soup.return(soup.attributes())
  |> soup.scrape(body)
  |> result.unwrap([])
  |> list.map(dict.from_list)
  |> list.filter(allowed_to_follow)
  |> list.filter_map(has_href)
  |> list.filter_map(uri.parse)
  |> list.fold(resource, fn(resource, link) {
    case resource.add_link(resource, link) {
      Ok(new_resource) -> new_resource
      Error(_) -> resource
    }
  })
}

fn has_href(attributes: dict.Dict(String, String)) -> Result(String, Nil) {
  dict.get(attributes, "href")
}

fn allowed_to_follow(attributes: dict.Dict(String, String)) -> Bool {
  dict.get(attributes, "rel")
  |> result.map(fn(rel) {
    rel
    |> string.lowercase
    |> string.split(" ")
    |> list.contains("nofollow")
    |> bool.negate
  })
  |> result.unwrap(True)
}

fn http_ok(status: Int) -> Bool {
  status >= 200 && status <= 299
}

fn do_fetch(
  scoop: frontier.Scoop,
  user_agent: String,
  fetch: fn(request.Request(String)) ->
    Result(response.Response(String), visit.Failure),
) -> Result(response.Response(String), visit.Failure) {
  let request = requestable.to_request(scoop.requestable, user_agent)
  use response <- result.try(fetch(request))
  case response.status {
    429 | 503 -> {
      response.get_header(response, "retry-after")
      |> result.try(parse_retry_after)
      |> option.from_result()
      |> visit.Throttled
      |> Error
    }
    _ -> Ok(response)
  }
}

fn is_noindex(body: String) -> Bool {
  let metas =
    [soup.with_tag("meta")]
    |> soup.elements()
    |> soup.return(soup.attributes())
    |> soup.scrape(body)
    |> result.unwrap([])

  use meta <- list.any(metas)
  let attrs = dict.from_list(meta)
  case dict.get(attrs, "name"), dict.get(attrs, "content") {
    Ok(name), Ok(content) ->
      string.trim(string.lowercase(name)) == "robots"
      && string.contains(string.lowercase(content), "noindex")
    _, _ -> False
  }
}

fn parse_retry_after(value: String) -> Result(Int, Nil) {
  let value = string.trim(value)
  parse_delay(value)
  |> result.lazy_or(fn() { parse_http_date(value) })
}

fn parse_delay(value: String) -> Result(Int, Nil) {
  case int.parse(value) {
    Ok(delay) if delay >= 0 -> Ok(delay)
    _ -> Error(Nil)
  }
}

fn parse_http_date(value: String) -> Result(Int, Nil) {
  use at <- result.map(timestamp.parse_http_date(value))
  timestamp.system_time()
  |> timestamp.difference(at)
  |> duration.to_milliseconds()
  |> int.max(0)
}
