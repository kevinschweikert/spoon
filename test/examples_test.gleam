import spoon

pub fn readme_usage_test() {
  let assert Ok(example_com) = spoon.request("https://example.com")

  example_com
  |> spoon.new()
  |> spoon.run()
}
