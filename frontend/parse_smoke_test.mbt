///|
test "parser smoke" {
  let source =
    #|fn add(a: Int, b: Int) -> Int {
    #|  a + b
    #|}
  let (impls, reports) = @parser.parse_string(source)
  assert_eq(reports.length(), 0)
  assert_eq(impls.length(), 1)
  assert_true(@frontend.parse_smoke(source) == 1)
}
