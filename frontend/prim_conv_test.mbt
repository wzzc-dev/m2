///|
let prim_conv_source : String =
  #|fn convert() -> Int64 {
  #|  Int64(1) + Int64(UInt64(0xffff_ffff_ffff_ffff)) + Int64(UInt(42)) + Int64(-1)
  #|}
  #|fn convert16() -> Int16 {
  #|  Int16(UInt16(65535)) + Int16(-1)
  #|}
  #|fn convert_float() -> Float {
  #|  Float(42) + Float(Double(2.5))
  #|}

test "bare primitive-type conversions extract and lower" {
  let ir = ir_of(prim_conv_source)
  assert_true(ir.contains("define i64 @convert"))
  assert_true(ir.contains("define i32 @convert16"))
  assert_true(ir.contains("define float @convert_float"))
}

let prim_conv_ctx_source : String =
  #|fn make_u32() -> FixedArray[UInt] {
  #|  FixedArray::make(3, UInt64(0))
  #|}

test "primitive conversion lands in a numeric expected context" {
  let ir = ir_of(prim_conv_ctx_source)
  assert_true(ir.contains("define ptr @make_u32"))
}
