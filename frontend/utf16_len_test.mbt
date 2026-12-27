///|
test "intrinsic %utf16.len_from_utf8 synthesizes the prim body" {
  let source =
    #|#intrinsic("%utf16.len_from_utf8")
    #|fn utf16_len_from_utf8(
    #|  src : Bytes,
    #|  src_offset : Int32,
    #|  src_length : Int32,
    #|) -> Int32 { 0 }
    #|fn count_units(bs : Bytes) -> Int32 {
    #|  utf16_len_from_utf8(bs, 0, 3)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i32 @utf16_len_from_utf8(ptr %src, i32 %src_offset, i32 %src_length)",
  )
  assert_has(ir, "call i32 @mb_utf16_len_from_utf8")
  assert_has(ir, "define i32 @count_units(ptr %bs)")
}
