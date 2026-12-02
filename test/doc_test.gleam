import checkmark
import envoy
import simplifile

pub fn doc_test() {
  let checker = checkmark.new(simplifile.read, simplifile.write)
  let assert Ok(snippets) =
    checkmark.load_snippet_source(checker, "./test/examples_test.gleam")
  assert checker
    |> checkmark.document("README.md")
    |> checkmark.should_contain_snippet_from(
      snippets,
      checkmark.FunctionBody("readme_usage_test"),
      tagged: "usage",
    )
    |> checkmark.check_or_update(when: envoy.get("CI") == Error(Nil))
    == Ok(Nil)
}
