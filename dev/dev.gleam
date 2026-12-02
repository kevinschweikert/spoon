import gleam/http/response
import gleam/int
import gleam/io
import gleam/uri
import spoon
import spoon/resource

pub fn main() {
  let assert Ok(url) = spoon.request("https://kevinschweikert.de")

  spoon.new(url)
  |> spoon.max_pages(100)
  |> spoon.max_depth(1)
  |> spoon.allow_all_hosts
  |> spoon.delay(1000)
  |> spoon.scrape(on_site)
  |> spoon.fold([], fn(acc, _visited_url) { acc })
}

fn on_site(
  current: resource.Resource(String),
  resp: response.Response(String),
) -> resource.Resource(String) {
  let url = uri.to_string(resource.url(current))
  io.println(int.to_string(resp.status) <> " " <> url)
  resource.set_scraped(current, url)
}
