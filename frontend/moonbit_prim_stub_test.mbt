///|
/// `$moonbit.unsafe_bytes_sub_string` / `$moonbit.unsafe_make_string`
/// runtime primitive stubs desugar to dedicated lowering nodes
/// instead of being rejected as embedded stubs.
test "$moonbit.unsafe_bytes_sub_string and unsafe_make_string stubs desugar" {
  let source =
    #|fn unsafe_sub_string(
    #|  bytes : Bytes,
    #|  byte_offset : Int32,
    #|  byte_length : Int32,
    #|) -> String = "$moonbit.unsafe_bytes_sub_string"
    #|fn unsafe_make_string(length : Int32, value : Char) -> String =
    #|  "$moonbit.unsafe_make_string"
    #|fn make(xs : Bytes, offset : Int32, len : Int32) -> String {
    #|  unsafe_sub_string(xs, offset, len)
    #|}
    #|fn fill(n : Int32, c : Char) -> String {
    #|  unsafe_make_string(n, c)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define ptr @unsafe_sub_string(ptr %bytes, i32 %byte_offset, i32 %byte_length)",
  )
  assert_has(ir, "define ptr @unsafe_make_string(i32 %length, i32 %value)")
  assert_has(ir, "define ptr @make(ptr %xs, i32 %offset, i32 %len)")
  assert_has(ir, "define ptr @fill(i32 %n, i32 %c)")
  assert_has(ir, "call ptr @mb_string_bytes_substring")
  assert_has(ir, "call ptr @mb_string_make_repeated")
}

///|
test "unknown $moonbit.* primitive stub is rejected" {
  expect_failure(
    (
      #|fn frobnicate(n : Int32) -> Int32 = "$moonbit.frobnicate"
    ),
    "unsupported '$moonbit.*' runtime primitive '$moonbit.frobnicate'",
  )
}
