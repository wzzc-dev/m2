///|
/// `%utf8.decode_into_utf16`, `%utf8.decode_lossy_into_utf16`,
/// `%utf8.len_from_utf16` and `%utf8.encode_from_utf16` (core
/// `encoding/utf8.mbt`): plain-function intrinsics lowered to the
/// `mb_utf8_*` runtime helpers.
test "utf8 decode/len/encode intrinsics synthesize prim bodies" {
  let source =
    #|#intrinsic("%utf8.decode_into_utf16")
    #|fn utf8_decode_into_utf16(
    #|  src : Bytes,
    #|  src_offset : Int32,
    #|  src_length : Int32,
    #|  dst : FixedArray[UInt16],
    #|  dst_offset : Int32,
    #|) -> Int32 { 0 }
    #|#intrinsic("%utf8.decode_lossy_into_utf16")
    #|fn utf8_decode_lossy_into_utf16(
    #|  src : Bytes,
    #|  src_offset : Int32,
    #|  src_length : Int32,
    #|  dst : FixedArray[UInt16],
    #|  dst_offset : Int32,
    #|) -> Int32 { 0 }
    #|#intrinsic("%utf8.len_from_utf16")
    #|fn utf8_len_from_utf16(
    #|  src : String,
    #|  src_offset : Int32,
    #|  src_length : Int32,
    #|) -> Int32 { 0 }
    #|#intrinsic("%utf8.encode_from_utf16")
    #|fn utf8_encode_from_utf16(
    #|  src : String,
    #|  src_offset : Int32,
    #|  src_length : Int32,
    #|  dst : FixedArray[Byte],
    #|  dst_offset : Int32,
    #|) -> Int32 { 0 }
    #|fn decode(bs : Bytes, dst : FixedArray[UInt16]) -> Int32 {
    #|  utf8_decode_into_utf16(bs, 0, 2, dst, 0)
    #|}
    #|fn decode_lossy(bs : Bytes, dst : FixedArray[UInt16]) -> Int32 {
    #|  utf8_decode_lossy_into_utf16(bs, 0, 2, dst, 0)
    #|}
    #|fn byte_len(s : String) -> Int32 { utf8_len_from_utf16(s, 0, 2) }
    #|fn encode(s : String, dst : FixedArray[Byte]) -> Int32 {
    #|  utf8_encode_from_utf16(s, 0, 2, dst, 0)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i32 @utf8_decode_into_utf16(ptr %src, i32 %src_offset, i32 %src_length, ptr %dst, i32 %dst_offset)",
  )
  assert_has(ir, "call i32 @mb_utf8_decode_into_utf16")
  assert_has(ir, "call i32 @mb_utf8_decode_lossy_into_utf16")
  assert_has(ir, "call i32 @mb_utf8_len_from_utf16")
  assert_has(ir, "call i32 @mb_utf8_encode_from_utf16")
  assert_has(ir, "define i32 @byte_len(ptr %s)")
}
