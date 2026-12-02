import gleam/list
import gleam/option
import gleam/result
import gleam/uri
import spoon/internal/frontier
import spoon/internal/requestable

@internal
pub type Link {
  Link(url: uri.Uri, nofollow: Bool)
}

pub opaque type Resource(scraped) {
  Resource(
    url: requestable.Requestable,
    depth: Int,
    links: List(requestable.Requestable),
    scraped: option.Option(scraped),
  )
}

@internal
pub fn from_scoop(scoop: frontier.Scoop) -> Resource(scraped) {
  Resource(
    url: scoop.requestable,
    depth: scoop.depth,
    links: [],
    scraped: option.None,
  )
}

pub fn url(resource: Resource(scraped)) -> uri.Uri {
  resource.url |> requestable.to_uri
}

pub fn links(resource: Resource(scraped)) -> List(uri.Uri) {
  resource.links |> list.map(requestable.to_uri)
}

pub fn scraped(resource: Resource(scraped)) -> option.Option(scraped) {
  resource.scraped
}

@internal
pub fn requestable_links(
  resource: Resource(scraped),
) -> List(requestable.Requestable) {
  resource.links
}

pub fn add_link(
  resource: Resource(scraped),
  link: uri.Uri,
) -> Result(Resource(scraped), Nil) {
  use requestable <- result.try(requestable.resolve(resource.url, link))
  Ok(Resource(..resource, links: [requestable, ..resource.links]))
}

pub fn set_scraped(
  resource: Resource(scraped),
  scraped: scraped,
) -> Resource(scraped) {
  Resource(..resource, scraped: option.Some(scraped))
}
