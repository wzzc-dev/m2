///|
/// `String::unsafe_view` / `StringView::unsafe_view` (core
/// `%stringview.make` / body): unchecked `StringView` sub-view over
/// UTF-16 code-unit offsets — absolute bounds for a `String`
/// receiver (the string's fresh owned reference transfers into the
/// view), bounds relative to the current window for a `StringView`
/// receiver (rebased onto the backing string, which is incref'd, and
/// the source view is dropped). No bounds check, no surrogate
/// adjustment, unlike `exact_view`.
test "String::unsafe_view lowers as an unchecked whole-string-window view" {
  let source =
    #|fn string_unsafe_view(s : String) -> Int {
    #|  s.unsafe_view(start=1, end=3).length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @string_unsafe_view(ptr %s)")
  // The view is a fresh `{ ptr str, i32 start, i32 end }` object
  // under the "StringView" layout; no trap or guard branch.
  assert_has(ir, "call ptr @mb_regular_make_raw(")
  assert_not_has(ir, "call void @mb_abort()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

test "StringView::unsafe_view lowers relative to the current window" {
  let source =
    #|fn stringview_unsafe_view(v : StringView) -> Int {
    #|  v.unsafe_view(start=1, end=2).length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @stringview_unsafe_view(ptr %v)")
  assert_has(ir, "call ptr @mb_regular_make_raw(")
  // The backing string is incref'd for the sub-view.
  assert_has(ir, "call void @moonbit_incref(ptr")
  assert_not_has(ir, "call void @mb_abort()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
  // Bounds are not validated: a non-literal bound still lowers
  // without a range branch.
  let shifted_source =
    #|fn shifted(v : StringView, n : Int32) -> Int {
    #|  v.unsafe_view(start=n, end=n + 1).length()
    #|}
  let shifted_ir = ir_of(shifted_source)
  assert_has(shifted_ir, "define i32 @shifted(ptr %v, i32 %n)")
  assert_not_has(shifted_ir, "call void @mb_abort()")
}

test "unsafe_view on String/StringView requires Int bounds" {
  expect_failure(
    "fn f(s : String) -> Int { s.unsafe_view(start=\"x\", end=1).length() }",
    "operand of ''.unsafe_view()' start': expected Int, found String",
  )
  expect_failure(
    "fn f(v : StringView) -> Int { v.unsafe_view(start=0, end=\"x\").length() }",
    "operand of ''.unsafe_view()' end': expected Int, found String",
  )
}
