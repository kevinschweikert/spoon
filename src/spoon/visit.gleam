import gleam/option
import gleam/uri

pub type Visit(scraped) {
  Visit(
    url: uri.Uri,
    depth: Int,
    outcome: Outcome(scraped),
    parent: option.Option(uri.Uri),
  )
}

pub type Outcome(scraped) {
  Responded(status: Int, links: List(uri.Uri), scraped: option.Option(scraped))
  Skipped(reason: Skip)
  Failed(reason: Failure)
}

pub type Skip {
  Disallowed
  RobotsUnavailable
}

pub type Failure {
  Timeout
  BadResponse
  Throttled(retry_after_ms: option.Option(Int))
  Network
  Crashed
}
