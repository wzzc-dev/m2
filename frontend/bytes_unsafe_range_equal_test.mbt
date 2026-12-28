///|
/// `Bytes::unsafe_range_equal` accepts both the `start~` /
/// `other_start~` / `len~` pun spelling and the `start=v` /
/// `other_start=v` / `len=v` labelled spelling, desugaring to
/// `SBytesRangeEqual`.
test "Bytes::unsafe_range_equal accepts pun and labelled arguments" {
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
    #|fn via_pun(a : Bytes, b : Bytes, start : Int32, other_start : Int32, len : Int32) -> Bool {
    #|  a.unsafe_range_equal(b, start~, other_start~, len~)
    #|}
    #|fn via_labelled(a : Bytes, b : Bytes) -> Bool {
    #|  a.unsafe_range_equal(b, start=1, other_start=2, len=3)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i1 @Bytes__unsafe_range_equal(ptr %self, i32 %start, ptr %other, i32 %other_start, i32 %len)",
  )
  assert_has(
    ir, "define i1 @via_pun(ptr %a, ptr %b, i32 %start, i32 %other_start, i32 %len)",
  )
  assert_has(ir, "define i1 @via_labelled(ptr %a, ptr %b)")
  assert_has(ir, "call i1 @mb_bytes_range_equal(")
}
