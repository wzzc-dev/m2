///|
/// `StringView::unsafe_range_equal` (core) delegates to the
/// `String` intrinsic after rebasing each view onto its backing
/// string; the dot spelling of `.unsafe_range_equal()` now
/// accepts `StringView` operands, folding `view.start()` into
/// the checked offset.
test "StringView operands rebase onto the backing String" {
  let source =
    #|#intrinsic("%string.unsafe_range_equal")
    #|pub fn String::unsafe_range_equal(self : String, start~ : Int32, other : String, other_start~ : Int32, len~ : Int32) -> Bool {
    #|  true
    #|}
    #|fn via_views(a : StringView, b : StringView, start : Int32, other_start : Int32, len : Int32) -> Bool {
    #|  a.unsafe_range_equal(b, start~, other_start~, len~)
    #|}
    #|fn via_mixed(a : String, b : StringView) -> Bool {
    #|  a.unsafe_range_equal(b, start=1, other_start=2, len=3)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i1 @via_views(ptr %a, ptr %b, i32 %start, i32 %other_start, i32 %len)",
  )
  assert_has(ir, "define i1 @via_mixed(ptr %a, ptr %b)")
  assert_has(ir, "call i1 @mb_string_range_equal(")
  // View rebasing reads the backing-string pointer and the start
  // field inline (the prims lower as field loads, not calls).
  assert_has(ir, "load ptr, ptr")
  assert_has(ir, "load i32, ptr")
}

///|
/// `BytesView` operands rebase onto the backing `Bytes` the same
/// way (core's `BytesView::unsafe_range_equal` body).
test "BytesView operands rebase onto the backing Bytes" {
  let source =
    #|#intrinsic("%bytes.unsafe_range_equal")
    #|#unsafe
    #|pub fn Bytes::unsafe_range_equal(
    #|  self : Bytes,
    #|  start~ : Int32,
    #|  other : Bytes,
    #|  other_start~ : Int32,
    #|  len~ : Int32,
    #|) -> Bool {
    #|  true
    #|}
    #|fn via_views(a : BytesView, b : BytesView, start : Int32, other_start : Int32, len : Int32) -> Bool {
    #|  a.unsafe_range_equal(b, start~, other_start~, len~)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i1 @via_views(ptr %a, ptr %b, i32 %start, i32 %other_start, i32 %len)",
  )
  assert_has(ir, "call i1 @mb_bytes_range_equal(")
  // View rebasing reads the backing-bytes pointer and the start
  // field inline (the prims lower as field loads, not calls).
  assert_has(ir, "load ptr, ptr")
  assert_has(ir, "load i32, ptr")
}

///|
/// A non-string / non-bytes operand still fails, naming the
/// accepted family.
test "unsafe_range_equal still rejects unrelated operand types" {
  let source =
    #|fn f(a : StringView, n : Int) -> Bool {
    #|  a.unsafe_range_equal(n, start=0, other_start=0, len=1)
    #|}
  expect_failure(
    source,
    "'.unsafe_range_equal()' other: expected a Bytes, BytesView, String or StringView, found Int",
  )
}
