///|
test "String::view accepts legacy start_offset~/end_offset? labels" {
  // The deprecated `String::view` / `StringView::view` use
  // `start_offset~` / `end_offset?` instead of `start~` / `end?`;
  // both spellings bind the same raw code-unit bounds and lower
  // through the string exact-view path.
  let source =
    #|fn string_view_offsets() -> Int32 {
    #|  let nested = "xxab😀cdyy".view(start_offset=2, end_offset=8)
    #|  nested.view(end_offset=3).length() + nested.view(start_offset=3).length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "string_exact_view")
  assert_has(ir, "stringview_exact_view")
}

///|
test "String::view rejects unknown offset labels" {
  let bad =
    #|fn bad() -> Int32 {
    #|  "abc".view(begin_offset=1)
    #|}
  expect_failure(
    bad, "'.view' only takes 'start~' and 'end?' arguments in the subset, got 'begin_offset~'",
  )
}
