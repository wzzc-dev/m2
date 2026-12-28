///|
/// `Array::blit_to` / `ArrayView::blit_to` (no `len~`) route to the
/// declared method by receiver type, which grows the destination;
/// the FixedArray spelling always carries `len~` and stays the
/// `SFixedArrayCopy` builtin.
test "ArrayView::blit_to without len routes to the declared method" {
  let source =
    #|pub fn[A] Array::blit_to(
    #|  self : Array[A],
    #|  dst : Array[A],
    #|  dst_offset~ : Int32 = 0,
    #|) -> Unit {
    #|  let _ = (self, dst, dst_offset)
    #|}
    #|pub fn[A] ArrayView::blit_to(
    #|  self : ArrayView[A],
    #|  dst : Array[A],
    #|  dst_offset~ : Int32 = 0,
    #|) -> Unit {
    #|  let _ = (self, dst, dst_offset)
    #|}
    #|fn copy_range(src : Array[Int32], dst : Array[Int32]) -> Unit {
    #|  src[1:4].blit_to(dst, dst_offset=2)
    #|}
    #|fn copy_whole(src : Array[Int32], dst : Array[Int32]) -> Unit {
    #|  src.blit_to(dst)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @ArrayView__blit_to__Int(")
  assert_has(ir, "define void @Array__blit_to__Int(")
  assert_has(ir, "define void @copy_range(")
  assert_has(ir, "call void @ArrayView__blit_to__Int(")
  assert_has(ir, "call void @Array__blit_to__Int(")
}
