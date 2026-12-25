///|
/// Batch-4 (#491) acceptance demo for the `frontend/cmd/moonc`
/// shim: the 47 cross-width `%v128.*` intrinsics (extend /
/// extmul / extadd_pairwise / narrow / dot products / float<->
/// int convert and saturating trunc), declared with `#intrinsic`
/// and dummy fallback bodies. Vectors are observed through the
/// batch-1 lane extractors as integer bit patterns (float lanes
/// through i32x4/i64x2 extractors), so the output is identical
/// to the official-moon differential.

#intrinsic("%v128.v128_const_i8x16")
fn i8x16_const(
  a0 : Byte, a1 : Byte, a2 : Byte, a3 : Byte, a4 : Byte, a5 : Byte,
  a6 : Byte, a7 : Byte, a8 : Byte, a9 : Byte, a10 : Byte, a11 : Byte,
  a12 : Byte, a13 : Byte, a14 : Byte, a15 : Byte,
) -> V128 {
  0
}

#intrinsic("%v128.v128_const_i16x8")
fn i16x8_const(
  a0 : UInt16, a1 : UInt16, a2 : UInt16, a3 : UInt16, a4 : UInt16,
  a5 : UInt16, a6 : UInt16, a7 : UInt16,
) -> V128 {
  0
}

#intrinsic("%v128.v128_const_i32x4")
fn i32x4_const(a0 : UInt, a1 : UInt, a2 : UInt, a3 : UInt) -> V128 {
  0
}

#intrinsic("%v128.v128_const_i64x2")
fn i64x2_const(a0 : UInt64, a1 : UInt64) -> V128 {
  0
}

#intrinsic("%v128.v128_const_f32x4")
fn f32x4_const(a0 : Float, a1 : Float, a2 : Float, a3 : Float) -> V128 {
  0
}

#intrinsic("%v128.v128_const_f64x2")
fn f64x2_const(a0 : Double, a1 : Double) -> V128 {
  0
}

#intrinsic("%v128.i8x16_extract_lane_s")
fn i8x16_extract_lane_s(value : V128, lane : Int32) -> UInt {
  0U
}

#intrinsic("%v128.i8x16_extract_lane_u")
fn i8x16_extract_lane_u(value : V128, lane : Int32) -> UInt {
  0U
}

#intrinsic("%v128.i16x8_extract_lane_s")
fn i16x8_extract_lane_s(value : V128, lane : Int32) -> UInt {
  0U
}

#intrinsic("%v128.i16x8_extract_lane_u")
fn i16x8_extract_lane_u(value : V128, lane : Int32) -> UInt {
  0U
}

#intrinsic("%v128.i32x4_extract_lane")
fn i32x4_extract_lane(value : V128, lane : Int32) -> UInt {
  0U
}

#intrinsic("%v128.i64x2_extract_lane")
fn i64x2_extract_lane(value : V128, lane : Int32) -> UInt64 {
  0UL
}

#intrinsic("%v128.i16x8_extend_low_i8x16_s")
fn i16x8_extend_low_i8x16_s(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i16x8_extend_low_i8x16_u")
fn i16x8_extend_low_i8x16_u(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i16x8_extend_high_i8x16_s")
fn i16x8_extend_high_i8x16_s(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i16x8_extend_high_i8x16_u")
fn i16x8_extend_high_i8x16_u(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_extend_low_i16x8_s")
fn i32x4_extend_low_i16x8_s(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_extend_low_i16x8_u")
fn i32x4_extend_low_i16x8_u(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_extend_high_i16x8_s")
fn i32x4_extend_high_i16x8_s(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_extend_high_i16x8_u")
fn i32x4_extend_high_i16x8_u(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i64x2_extend_low_i32x4_s")
fn i64x2_extend_low_i32x4_s(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i64x2_extend_low_i32x4_u")
fn i64x2_extend_low_i32x4_u(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i64x2_extend_high_i32x4_s")
fn i64x2_extend_high_i32x4_s(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i64x2_extend_high_i32x4_u")
fn i64x2_extend_high_i32x4_u(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i16x8_extmul_low_i8x16_s")
fn i16x8_extmul_low_i8x16_s(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i16x8_extmul_low_i8x16_u")
fn i16x8_extmul_low_i8x16_u(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i16x8_extmul_high_i8x16_s")
fn i16x8_extmul_high_i8x16_s(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i16x8_extmul_high_i8x16_u")
fn i16x8_extmul_high_i8x16_u(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_extmul_low_i16x8_s")
fn i32x4_extmul_low_i16x8_s(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_extmul_low_i16x8_u")
fn i32x4_extmul_low_i16x8_u(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_extmul_high_i16x8_s")
fn i32x4_extmul_high_i16x8_s(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_extmul_high_i16x8_u")
fn i32x4_extmul_high_i16x8_u(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i64x2_extmul_low_i32x4_s")
fn i64x2_extmul_low_i32x4_s(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i64x2_extmul_low_i32x4_u")
fn i64x2_extmul_low_i32x4_u(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i64x2_extmul_high_i32x4_s")
fn i64x2_extmul_high_i32x4_s(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i64x2_extmul_high_i32x4_u")
fn i64x2_extmul_high_i32x4_u(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i16x8_extadd_pairwise_i8x16_s")
fn i16x8_extadd_pairwise_i8x16_s(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i16x8_extadd_pairwise_i8x16_u")
fn i16x8_extadd_pairwise_i8x16_u(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_extadd_pairwise_i16x8_s")
fn i32x4_extadd_pairwise_i16x8_s(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_extadd_pairwise_i16x8_u")
fn i32x4_extadd_pairwise_i16x8_u(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i8x16_narrow_i16x8_s")
fn i8x16_narrow_i16x8_s(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i8x16_narrow_i16x8_u")
fn i8x16_narrow_i16x8_u(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i16x8_narrow_i32x4_s")
fn i16x8_narrow_i32x4_s(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i16x8_narrow_i32x4_u")
fn i16x8_narrow_i32x4_u(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_dot_i16x8_s")
fn i32x4_dot_i16x8_s(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i16x8_relaxed_dot_s_i8x16")
fn i16x8_relaxed_dot_s_i8x16(value : V128, other : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_relaxed_dot_add_s_i16x8")
fn i32x4_relaxed_dot_add_s_i16x8(
  value : V128, other : V128, accumulator : V128,
) -> V128 {
  value
}

#intrinsic("%v128.i32x4_trunc_sat_f32x4_s")
fn i32x4_trunc_sat_f32x4_s(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_trunc_sat_f32x4_u")
fn i32x4_trunc_sat_f32x4_u(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_relaxed_trunc_f32x4_s")
fn i32x4_relaxed_trunc_f32x4_s(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_relaxed_trunc_f32x4_u")
fn i32x4_relaxed_trunc_f32x4_u(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_trunc_sat_f64x2_s_zero")
fn i32x4_trunc_sat_f64x2_s_zero(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_trunc_sat_f64x2_u_zero")
fn i32x4_trunc_sat_f64x2_u_zero(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_relaxed_trunc_f64x2_s_zero")
fn i32x4_relaxed_trunc_f64x2_s_zero(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_relaxed_trunc_f64x2_u_zero")
fn i32x4_relaxed_trunc_f64x2_u_zero(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f32x4_convert_i32x4_s")
fn f32x4_convert_i32x4_s(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f32x4_convert_i32x4_u")
fn f32x4_convert_i32x4_u(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f32x4_demote_f64x2_zero")
fn f32x4_demote_f64x2_zero(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f64x2_convert_low_i32x4_s")
fn f64x2_convert_low_i32x4_s(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f64x2_convert_low_i32x4_u")
fn f64x2_convert_low_i32x4_u(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f64x2_promote_low_f32x4")
fn f64x2_promote_low_f32x4(value : V128) -> V128 {
  value
}

fn main() -> Unit {
  check_extend8()
  check_extend16()
  check_extend32()
  check_extmul8()
  check_extmul16()
  check_extmul32()
  check_extadd()
  check_narrow8()
  check_narrow16()
  check_dot()
  check_relaxed_dot()
  check_relaxed_dot_add()
  check_trunc_sat_f32()
  check_trunc_sat_f64()
  check_relaxed_trunc()
  check_convert()
  check_promote_demote()
}

fn check_extend8() -> Unit {
  // i8x16 lanes: 0x80(-128), 0xFF(-1), 0x7F(127), 0x01, 0xFE(-2),
  // 0x00, 0x81(-127), 0x7E, then high half 0xAA(-86), 0x55, 0x80,
  // 0x7F, 0x00, 0x01, 0xFF, 0x02.
  let bytes = i8x16_const(
    0x80, 0xFF, 0x7F, 0x01, 0xFE, 0x00, 0x81, 0x7E,
    0xAA, 0x55, 0x80, 0x7F, 0x00, 0x01, 0xFF, 0x02,
  )
  println(i16x8_extract_lane_s(i16x8_extend_low_i8x16_s(bytes), 0).to_string())
  println(i16x8_extract_lane_s(i16x8_extend_low_i8x16_s(bytes), 1).to_string())
  println(i16x8_extract_lane_s(i16x8_extend_low_i8x16_s(bytes), 2).to_string())
  println(i16x8_extract_lane_s(i16x8_extend_low_i8x16_s(bytes), 4).to_string())
  println(i16x8_extract_lane_s(i16x8_extend_low_i8x16_s(bytes), 6).to_string())
  println(i16x8_extract_lane_s(i16x8_extend_low_i8x16_s(bytes), 7).to_string())
  println(i16x8_extract_lane_u(i16x8_extend_low_i8x16_u(bytes), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_extend_low_i8x16_u(bytes), 1).to_string())
  println(i16x8_extract_lane_u(i16x8_extend_low_i8x16_u(bytes), 4).to_string())
  println(i16x8_extract_lane_s(i16x8_extend_high_i8x16_s(bytes), 0).to_string())
  println(i16x8_extract_lane_s(i16x8_extend_high_i8x16_s(bytes), 1).to_string())
  println(i16x8_extract_lane_s(i16x8_extend_high_i8x16_s(bytes), 2).to_string())
  println(i16x8_extract_lane_s(i16x8_extend_high_i8x16_s(bytes), 6).to_string())
  println(i16x8_extract_lane_u(i16x8_extend_high_i8x16_u(bytes), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_extend_high_i8x16_u(bytes), 4).to_string())
}

fn check_extend16() -> Unit {
  // i16x8 lanes: 0x8000(-32768), 0xFFFF(-1), 0x7FFF, 0x1234,
  // 0xFFFE(-2), 0x0001, 0x8001(-32767), 0x7FFE, then high half
  // 0x8000, 0x0002, 0xFFFF, 0x7FFF, 0x0000, 0x0003, 0x8000, 0x0004.
  let words = i16x8_const(
    0x8000, 0xFFFF, 0x7FFF, 0x1234, 0xFFFE, 0x0001, 0x8001, 0x7FFE,
  )
  let words_hi = i16x8_const(
    0x0000, 0x0000, 0x0000, 0x0000, 0x8000, 0x0002, 0xFFFF, 0x7FFF,
  )
  println(i32x4_extract_lane(i32x4_extend_low_i16x8_s(words), 0).to_string())
  println(i32x4_extract_lane(i32x4_extend_low_i16x8_s(words), 1).to_string())
  println(i32x4_extract_lane(i32x4_extend_low_i16x8_s(words), 2).to_string())
  println(i32x4_extract_lane(i32x4_extend_low_i16x8_s(words), 3).to_string())
  println(i32x4_extract_lane(i32x4_extend_low_i16x8_u(words), 0).to_string())
  println(i32x4_extract_lane(i32x4_extend_low_i16x8_u(words), 1).to_string())
  println(i32x4_extract_lane(i32x4_extend_low_i16x8_u(words), 3).to_string())
  println(i32x4_extract_lane(i32x4_extend_high_i16x8_s(words_hi), 0).to_string())
  println(i32x4_extract_lane(i32x4_extend_high_i16x8_s(words_hi), 2).to_string())
  println(i32x4_extract_lane(i32x4_extend_high_i16x8_s(words_hi), 3).to_string())
  println(i32x4_extract_lane(i32x4_extend_high_i16x8_u(words_hi), 0).to_string())
  println(i32x4_extract_lane(i32x4_extend_high_i16x8_u(words_hi), 2).to_string())
}

fn check_extend32() -> Unit {
  let dwords = i32x4_const(0x80000000U, 0xFFFFFFFFU, 0x7FFFFFFFU, 0x12345678U)
  println(i64x2_extract_lane(i64x2_extend_low_i32x4_s(dwords), 0).to_string())
  println(i64x2_extract_lane(i64x2_extend_low_i32x4_s(dwords), 1).to_string())
  println(i64x2_extract_lane(i64x2_extend_low_i32x4_u(dwords), 0).to_string())
  println(i64x2_extract_lane(i64x2_extend_low_i32x4_u(dwords), 1).to_string())
  println(i64x2_extract_lane(i64x2_extend_high_i32x4_s(dwords), 0).to_string())
  println(i64x2_extract_lane(i64x2_extend_high_i32x4_s(dwords), 1).to_string())
  println(i64x2_extract_lane(i64x2_extend_high_i32x4_u(dwords), 0).to_string())
  println(i64x2_extract_lane(i64x2_extend_high_i32x4_u(dwords), 1).to_string())
}

fn check_extmul8() -> Unit {
  // Low pairs: 0x80(-128) * 0x02(2) = -256; 0xFF(-1) * 0x03(3) = -3;
  // 0x7F(127) * 0xFF(-1) = -127. High pairs: 0xAA(-86) * 0x02 = -172;
  // 0x55(85) * 0x03 = 255 (unsigned: 170 * 3 = 510).
  let a = i8x16_const(
    0x80, 0xFF, 0x7F, 0x01, 0x02, 0x03, 0x04, 0x05,
    0xAA, 0x55, 0x80, 0x7F, 0x00, 0x01, 0xFF, 0x02,
  )
  let b = i8x16_const(
    0x02, 0x03, 0xFF, 0x01, 0x00, 0x00, 0x00, 0x00,
    0x02, 0x03, 0x01, 0x02, 0x00, 0x00, 0x00, 0x00,
  )
  println(i16x8_extract_lane_s(i16x8_extmul_low_i8x16_s(a, b), 0).to_string())
  println(i16x8_extract_lane_s(i16x8_extmul_low_i8x16_s(a, b), 1).to_string())
  println(i16x8_extract_lane_s(i16x8_extmul_low_i8x16_s(a, b), 2).to_string())
  println(i16x8_extract_lane_u(i16x8_extmul_low_i8x16_u(a, b), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_extmul_low_i8x16_u(a, b), 2).to_string())
  println(i16x8_extract_lane_s(i16x8_extmul_high_i8x16_s(a, b), 0).to_string())
  println(i16x8_extract_lane_s(i16x8_extmul_high_i8x16_s(a, b), 1).to_string())
  println(i16x8_extract_lane_u(i16x8_extmul_high_i8x16_u(a, b), 1).to_string())
}

fn check_extmul16() -> Unit {
  let a = i16x8_const(0x8000, 0xFFFF, 0x0003, 0x0000, 0x0000, 0x0000, 0x8000, 0x0002)
  let b = i16x8_const(0x0002, 0x0003, 0xFFFF, 0x0000, 0x0000, 0x0000, 0x0003, 0x0004)
  println(i32x4_extract_lane(i32x4_extmul_low_i16x8_s(a, b), 0).to_string())
  println(i32x4_extract_lane(i32x4_extmul_low_i16x8_s(a, b), 1).to_string())
  println(i32x4_extract_lane(i32x4_extmul_low_i16x8_s(a, b), 2).to_string())
  println(i32x4_extract_lane(i32x4_extmul_low_i16x8_u(a, b), 0).to_string())
  println(i32x4_extract_lane(i32x4_extmul_low_i16x8_u(a, b), 2).to_string())
  println(i32x4_extract_lane(i32x4_extmul_high_i16x8_s(a, b), 0).to_string())
  println(i32x4_extract_lane(i32x4_extmul_high_i16x8_s(a, b), 1).to_string())
  println(i32x4_extract_lane(i32x4_extmul_high_i16x8_u(a, b), 0).to_string())
}

fn check_extmul32() -> Unit {
  let a = i32x4_const(0x80000000U, 0xFFFFFFFFU, 0x00000003U, 0x12345678U)
  let b = i32x4_const(0x00000002U, 0x00000003U, 0x00000004U, 0x00000005U)
  println(i64x2_extract_lane(i64x2_extmul_low_i32x4_s(a, b), 0).to_string())
  println(i64x2_extract_lane(i64x2_extmul_low_i32x4_s(a, b), 1).to_string())
  println(i64x2_extract_lane(i64x2_extmul_low_i32x4_u(a, b), 0).to_string())
  println(i64x2_extract_lane(i64x2_extmul_low_i32x4_u(a, b), 1).to_string())
  println(i64x2_extract_lane(i64x2_extmul_high_i32x4_s(a, b), 0).to_string())
  println(i64x2_extract_lane(i64x2_extmul_high_i32x4_s(a, b), 1).to_string())
  println(i64x2_extract_lane(i64x2_extmul_high_i32x4_u(a, b), 0).to_string())
  println(i64x2_extract_lane(i64x2_extmul_high_i32x4_u(a, b), 1).to_string())
}

fn check_extadd() -> Unit {
  // Signed pairs: (0x80,0xFF) = -128 + -1 = -129; (0x7F,0x01) = 128;
  // (0xFE,0x00) = -2; (0x81,0x7E) = -127 + 126 = -1. Unsigned:
  // (0x80,0xFF) = 128 + 255 = 383; (0xFE,0x00) = 254.
  let bytes = i8x16_const(
    0x80, 0xFF, 0x7F, 0x01, 0xFE, 0x00, 0x81, 0x7E,
    0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08,
  )
  println(i16x8_extract_lane_s(i16x8_extadd_pairwise_i8x16_s(bytes), 0).to_string())
  println(i16x8_extract_lane_s(i16x8_extadd_pairwise_i8x16_s(bytes), 1).to_string())
  println(i16x8_extract_lane_s(i16x8_extadd_pairwise_i8x16_s(bytes), 2).to_string())
  println(i16x8_extract_lane_s(i16x8_extadd_pairwise_i8x16_s(bytes), 3).to_string())
  println(i16x8_extract_lane_s(i16x8_extadd_pairwise_i8x16_s(bytes), 4).to_string())
  println(i16x8_extract_lane_u(i16x8_extadd_pairwise_i8x16_u(bytes), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_extadd_pairwise_i8x16_u(bytes), 2).to_string())
  println(i16x8_extract_lane_u(i16x8_extadd_pairwise_i8x16_u(bytes), 7).to_string())
  // i16 pairs: (0x8000,0xFFFF) = -32769; (0x7FFF,0x0001) = 32768;
  // (0xFFFE,0x0000) = -2; (0x1234,0x5678) = 71762 (unsigned:
  // (0x8000,0xFFFF) = 131071; (0x1234,0x5678) = 71762).
  let words = i16x8_const(
    0x8000, 0xFFFF, 0x7FFF, 0x0001, 0xFFFE, 0x0000, 0x1234, 0x5678,
  )
  println(i32x4_extract_lane(i32x4_extadd_pairwise_i16x8_s(words), 0).to_string())
  println(i32x4_extract_lane(i32x4_extadd_pairwise_i16x8_s(words), 1).to_string())
  println(i32x4_extract_lane(i32x4_extadd_pairwise_i16x8_s(words), 2).to_string())
  println(i32x4_extract_lane(i32x4_extadd_pairwise_i16x8_s(words), 3).to_string())
  println(i32x4_extract_lane(i32x4_extadd_pairwise_i16x8_u(words), 0).to_string())
  println(i32x4_extract_lane(i32x4_extadd_pairwise_i16x8_u(words), 3).to_string())
}

fn check_narrow8() -> Unit {
  // Signed: 0x0080 -> 0x80; 0x0100 (256) -> 127; 0xFF7F (-129) ->
  // -128; 0x0005 -> 5; 0xFFFF (-1) -> 0xFF. Second operand:
  // 0x00FF -> 0xFF; 0x8000 (-32768) -> -128; 0x007F -> 127.
  // Unsigned: 0xFFFF (-1) -> 0; 0x0100 (256) -> 255; 0x00FF -> 255.
  let lo = i16x8_const(0x0080, 0x0100, 0xFF7F, 0x0005, 0xFFFF, 0x0001, 0x00FE, 0x007F)
  let hi = i16x8_const(0x00FF, 0x8000, 0x007F, 0x0100, 0xFFFF, 0x0002, 0x00AB, 0x0000)
  println(i8x16_extract_lane_u(i8x16_narrow_i16x8_s(lo, hi), 0).to_string())
  println(i8x16_extract_lane_s(i8x16_narrow_i16x8_s(lo, hi), 1).to_string())
  println(i8x16_extract_lane_s(i8x16_narrow_i16x8_s(lo, hi), 2).to_string())
  println(i8x16_extract_lane_u(i8x16_narrow_i16x8_s(lo, hi), 3).to_string())
  println(i8x16_extract_lane_s(i8x16_narrow_i16x8_s(lo, hi), 4).to_string())
  println(i8x16_extract_lane_s(i8x16_narrow_i16x8_s(lo, hi), 6).to_string())
  println(i8x16_extract_lane_s(i8x16_narrow_i16x8_s(lo, hi), 7).to_string())
  println(i8x16_extract_lane_s(i8x16_narrow_i16x8_s(lo, hi), 8).to_string())
  println(i8x16_extract_lane_s(i8x16_narrow_i16x8_s(lo, hi), 9).to_string())
  println(i8x16_extract_lane_s(i8x16_narrow_i16x8_s(lo, hi), 10).to_string())
  println(i8x16_extract_lane_u(i8x16_narrow_i16x8_u(lo, hi), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_narrow_i16x8_u(lo, hi), 1).to_string())
  println(i8x16_extract_lane_u(i8x16_narrow_i16x8_u(lo, hi), 2).to_string())
  println(i8x16_extract_lane_u(i8x16_narrow_i16x8_u(lo, hi), 4).to_string())
  println(i8x16_extract_lane_u(i8x16_narrow_i16x8_u(lo, hi), 8).to_string())
  println(i8x16_extract_lane_u(i8x16_narrow_i16x8_u(lo, hi), 10).to_string())
}

fn check_narrow16() -> Unit {
  // Signed: 0x80000000 -> 0x8000; 0x00018000 (98304) -> 32767;
  // 0xFFFF7FFF (-32769) -> -32768; 0x00000005 -> 5. Unsigned:
  // 0xFFFFFFFF (-1) -> 0; 0x00010000 (65536) -> 65535;
  // 0x0000FFFF -> 65535.
  let lo = i32x4_const(0x80000000U, 0x00018000U, 0xFFFF7FFFU, 0x00000005U)
  let hi = i32x4_const(0xFFFFFFFFU, 0x00010000U, 0x0000FFFFU, 0x00000007U)
  println(i16x8_extract_lane_u(i16x8_narrow_i32x4_s(lo, hi), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_narrow_i32x4_s(lo, hi), 1).to_string())
  println(i16x8_extract_lane_u(i16x8_narrow_i32x4_s(lo, hi), 2).to_string())
  println(i16x8_extract_lane_u(i16x8_narrow_i32x4_s(lo, hi), 3).to_string())
  println(i16x8_extract_lane_u(i16x8_narrow_i32x4_s(lo, hi), 4).to_string())
  println(i16x8_extract_lane_u(i16x8_narrow_i32x4_s(lo, hi), 5).to_string())
  println(i16x8_extract_lane_u(i16x8_narrow_i32x4_s(lo, hi), 7).to_string())
  println(i16x8_extract_lane_u(i16x8_narrow_i32x4_u(lo, hi), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_narrow_i32x4_u(lo, hi), 1).to_string())
  println(i16x8_extract_lane_u(i16x8_narrow_i32x4_u(lo, hi), 4).to_string())
  println(i16x8_extract_lane_u(i16x8_narrow_i32x4_u(lo, hi), 5).to_string())
  println(i16x8_extract_lane_u(i16x8_narrow_i32x4_u(lo, hi), 6).to_string())
}

fn check_dot() -> Unit {
  // i16 dot: lane 0: (-32768*2) + (-1*3) = -65539; lane 1:
  // (32767*1) + (4660*(-1)) = 28107; lane 2: (-2*4) + (1*5) = -3;
  // lane 3: (-32767*6) + (32766*7) = 32764.
  let a = i16x8_const(0x8000, 0xFFFF, 0x7FFF, 0x1234, 0xFFFE, 0x0001, 0x8001, 0x7FFE)
  let b = i16x8_const(0x0002, 0x0003, 0x0001, 0xFFFF, 0x0004, 0x0005, 0x0006, 0x0007)
  println(i32x4_extract_lane(i32x4_dot_i16x8_s(a, b), 0).to_string())
  println(i32x4_extract_lane(i32x4_dot_i16x8_s(a, b), 1).to_string())
  println(i32x4_extract_lane(i32x4_dot_i16x8_s(a, b), 2).to_string())
  println(i32x4_extract_lane(i32x4_dot_i16x8_s(a, b), 3).to_string())
}

fn check_relaxed_dot() -> Unit {
  // i8 dot: lane 0: (-128*2) + (-1*3) = -259; lane 1: (127*1) +
  // (1*(-1)) = 126; lane 2: (-2*4) + (0*5) = -8; lane 3:
  // (-127*6) + (126*7) = 120; lane 4: (1*2) + (2*3) = 8;
  // lane 7: (7*2) + (8*3) = 38.
  let a = i8x16_const(
    0x80, 0xFF, 0x7F, 0x01, 0xFE, 0x00, 0x81, 0x7E,
    0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08,
  )
  let b = i8x16_const(
    0x02, 0x03, 0x01, 0xFF, 0x04, 0x05, 0x06, 0x07,
    0x02, 0x03, 0x02, 0x03, 0x02, 0x03, 0x02, 0x03,
  )
  println(i16x8_extract_lane_s(i16x8_relaxed_dot_s_i8x16(a, b), 0).to_string())
  println(i16x8_extract_lane_s(i16x8_relaxed_dot_s_i8x16(a, b), 1).to_string())
  println(i16x8_extract_lane_s(i16x8_relaxed_dot_s_i8x16(a, b), 2).to_string())
  println(i16x8_extract_lane_s(i16x8_relaxed_dot_s_i8x16(a, b), 3).to_string())
  println(i16x8_extract_lane_s(i16x8_relaxed_dot_s_i8x16(a, b), 4).to_string())
  println(i16x8_extract_lane_s(i16x8_relaxed_dot_s_i8x16(a, b), 7).to_string())
}

fn check_relaxed_dot_add() -> Unit {
  // Dot lanes above folded pairwise: (-259 + 126) + 1000 = 867;
  // (-8 + 120) + 2000 = 2112; (8 + 24) + 3000 = 3032; (36 + 38) + 4000 = 4074.
  let a = i8x16_const(
    0x80, 0xFF, 0x7F, 0x01, 0xFE, 0x00, 0x81, 0x7E,
    0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08,
  )
  let b = i8x16_const(
    0x02, 0x03, 0x01, 0xFF, 0x04, 0x05, 0x06, 0x07,
    0x02, 0x03, 0x02, 0x03, 0x02, 0x03, 0x02, 0x03,
  )
  let acc = i32x4_const(1000U, 2000U, 3000U, 4000U)
  println(i32x4_extract_lane(i32x4_relaxed_dot_add_s_i16x8(a, b, acc), 0).to_string())
  println(i32x4_extract_lane(i32x4_relaxed_dot_add_s_i16x8(a, b, acc), 1).to_string())
  println(i32x4_extract_lane(i32x4_relaxed_dot_add_s_i16x8(a, b, acc), 2).to_string())
  println(i32x4_extract_lane(i32x4_relaxed_dot_add_s_i16x8(a, b, acc), 3).to_string())
}

fn check_trunc_sat_f32() -> Unit {
  // 1.5 -> 1; -1.5 -> -1 (0xFFFFFFFF); 2147483648.0 (2^31) ->
  // 2147483647; -2147483649.0 -> -2147483648 (0x80000000);
  // NaN (0.0/0.0) -> 0. Unsigned: -1.5 -> 0; 4294967296.0 (2^32)
  // -> 4294967295 (0xFFFFFFFF); 4294967295.0 -> 4294967295;
  // NaN -> 0.
  let vals = f32x4_const(1.5, -1.5, 2147483648.0, -2147483649.0)
  println(i32x4_extract_lane(i32x4_trunc_sat_f32x4_s(vals), 0).to_string())
  println(i32x4_extract_lane(i32x4_trunc_sat_f32x4_s(vals), 1).to_string())
  println(i32x4_extract_lane(i32x4_trunc_sat_f32x4_s(vals), 2).to_string())
  println(i32x4_extract_lane(i32x4_trunc_sat_f32x4_s(vals), 3).to_string())
  let uvals = f32x4_const(-1.5, 4294967296.0, 4294967295.0, 3.9)
  println(i32x4_extract_lane(i32x4_trunc_sat_f32x4_u(uvals), 0).to_string())
  println(i32x4_extract_lane(i32x4_trunc_sat_f32x4_u(uvals), 1).to_string())
  println(i32x4_extract_lane(i32x4_trunc_sat_f32x4_u(uvals), 2).to_string())
  println(i32x4_extract_lane(i32x4_trunc_sat_f32x4_u(uvals), 3).to_string())
  let nan = f32x4_const(0.0 / 0.0, 2.5, -2.5, 0.0)
  println(i32x4_extract_lane(i32x4_trunc_sat_f32x4_s(nan), 0).to_string())
  println(i32x4_extract_lane(i32x4_trunc_sat_f32x4_u(nan), 0).to_string())
  println(i32x4_extract_lane(i32x4_trunc_sat_f32x4_s(nan), 1).to_string())
  println(i32x4_extract_lane(i32x4_trunc_sat_f32x4_u(nan), 2).to_string())
}

fn check_trunc_sat_f64() -> Unit {
  // 2147483648.0 -> 2147483647 (s); 4294967296.0 -> 4294967295 (u);
  // -2147483649.0 -> 0x80000000 (s); -1.5 -> 0 (u); 1.5 -> 1;
  // upper lanes zero.
  let vals = f64x2_const(2147483648.0, -2147483649.0)
  println(i32x4_extract_lane(i32x4_trunc_sat_f64x2_s_zero(vals), 0).to_string())
  println(i32x4_extract_lane(i32x4_trunc_sat_f64x2_s_zero(vals), 1).to_string())
  println(i32x4_extract_lane(i32x4_trunc_sat_f64x2_s_zero(vals), 2).to_string())
  println(i32x4_extract_lane(i32x4_trunc_sat_f64x2_s_zero(vals), 3).to_string())
  let uvals = f64x2_const(4294967296.0, -1.5)
  println(i32x4_extract_lane(i32x4_trunc_sat_f64x2_u_zero(uvals), 0).to_string())
  println(i32x4_extract_lane(i32x4_trunc_sat_f64x2_u_zero(uvals), 1).to_string())
  println(i32x4_extract_lane(i32x4_trunc_sat_f64x2_u_zero(uvals), 2).to_string())
  let nan = f64x2_const(0.0 / 0.0, 2.9)
  println(i32x4_extract_lane(i32x4_trunc_sat_f64x2_s_zero(nan), 0).to_string())
  println(i32x4_extract_lane(i32x4_trunc_sat_f64x2_s_zero(nan), 1).to_string())
}

fn check_relaxed_trunc() -> Unit {
  // Relaxed trunc shares the saturating path in pinned core:
  // NaN -> 0, overflow clamps, -1.5 -> 0 for `_u`.
  let vals = f32x4_const(2147483648.0, -1.5, 0.0 / 0.0, 2.9)
  println(i32x4_extract_lane(i32x4_relaxed_trunc_f32x4_s(vals), 0).to_string())
  println(i32x4_extract_lane(i32x4_relaxed_trunc_f32x4_s(vals), 1).to_string())
  println(i32x4_extract_lane(i32x4_relaxed_trunc_f32x4_s(vals), 2).to_string())
  println(i32x4_extract_lane(i32x4_relaxed_trunc_f32x4_s(vals), 3).to_string())
  let uvals = f32x4_const(-1.5, 4294967296.0, 0.0 / 0.0, 3.9)
  println(i32x4_extract_lane(i32x4_relaxed_trunc_f32x4_u(uvals), 0).to_string())
  println(i32x4_extract_lane(i32x4_relaxed_trunc_f32x4_u(uvals), 1).to_string())
  println(i32x4_extract_lane(i32x4_relaxed_trunc_f32x4_u(uvals), 2).to_string())
  let vals64 = f64x2_const(2147483648.0, -1.5)
  println(i32x4_extract_lane(i32x4_relaxed_trunc_f64x2_s_zero(vals64), 0).to_string())
  println(i32x4_extract_lane(i32x4_relaxed_trunc_f64x2_u_zero(vals64), 1).to_string())
  let nan64 = f64x2_const(0.0 / 0.0, 2.9)
  println(i32x4_extract_lane(i32x4_relaxed_trunc_f64x2_s_zero(nan64), 0).to_string())
}

fn check_convert() -> Unit {
  // Signed: 0xFFFFFFFF (-1) -> -1.0F (bits 0xBF800000); 0x80000000
  // -> -2147483648.0F (0xCF000000); 0x12345678 -> 305419776.0F.
  // Unsigned: 0xFFFFFFFF -> 4294967296.0F (2^32, bits 0x4F800000);
  // 0x12345678 -> 305419776.0F (same bits as signed, value is
  // positive). f64: -1 -> 0xBFF0000000000000; 0xFFFFFFFF ->
  // 4294967295.0 (bits 0x41EFFFFFC0000000); 0x12345678 ->
  // 305419896.0 (bits 0x41D23...). Upper lanes ignored by
  // convert_low (0xDEADBEEF / 0xCAFEBABE in lanes 2, 3).
  let vals = i32x4_const(0xFFFFFFFFU, 0x80000000U, 0x12345678U, 0xDEADBEEFU)
  println(i32x4_extract_lane(f32x4_convert_i32x4_s(vals), 0).to_string())
  println(i32x4_extract_lane(f32x4_convert_i32x4_s(vals), 1).to_string())
  println(i32x4_extract_lane(f32x4_convert_i32x4_s(vals), 2).to_string())
  println(i32x4_extract_lane(f32x4_convert_i32x4_u(vals), 0).to_string())
  println(i32x4_extract_lane(f32x4_convert_i32x4_u(vals), 1).to_string())
  println(i32x4_extract_lane(f32x4_convert_i32x4_u(vals), 2).to_string())
  println(i64x2_extract_lane(f64x2_convert_low_i32x4_s(vals), 0).to_string())
  println(i64x2_extract_lane(f64x2_convert_low_i32x4_s(vals), 1).to_string())
  println(i64x2_extract_lane(f64x2_convert_low_i32x4_u(vals), 0).to_string())
  println(i64x2_extract_lane(f64x2_convert_low_i32x4_u(vals), 1).to_string())
  let small = i32x4_const(1U, 255U, 65535U, 65536U)
  println(i32x4_extract_lane(f32x4_convert_i32x4_u(small), 0).to_string())
  println(i32x4_extract_lane(f32x4_convert_i32x4_u(small), 1).to_string())
  println(i32x4_extract_lane(f32x4_convert_i32x4_u(small), 2).to_string())
  println(i32x4_extract_lane(f32x4_convert_i32x4_u(small), 3).to_string())
  println(i64x2_extract_lane(f64x2_convert_low_i32x4_u(small), 0).to_string())
  println(i64x2_extract_lane(f64x2_convert_low_i32x4_u(small), 1).to_string())
}

fn check_promote_demote() -> Unit {
  // promote_low: 1.5F -> 1.5 (0x3FF8000000000000); -2.5F ->
  // -2.5 (0xC004000000000000); lanes 2, 3 dropped.
  // demote_f64x2_zero: 1.5 -> 1.5F (0x3FC00000); -2.5 ->
  // -2.5F (0xC0200000); upper lanes zero.
  let floats = f32x4_const(1.5, -2.5, 3.5, 4.5)
  println(i64x2_extract_lane(f64x2_promote_low_f32x4(floats), 0).to_string())
  println(i64x2_extract_lane(f64x2_promote_low_f32x4(floats), 1).to_string())
  let doubles = f64x2_const(1.5, -2.5)
  println(i32x4_extract_lane(f32x4_demote_f64x2_zero(doubles), 0).to_string())
  println(i32x4_extract_lane(f32x4_demote_f64x2_zero(doubles), 1).to_string())
  println(i32x4_extract_lane(f32x4_demote_f64x2_zero(doubles), 2).to_string())
  println(i32x4_extract_lane(f32x4_demote_f64x2_zero(doubles), 3).to_string())
  // Round trip: promote then demote restores the low lanes.
  println(
    i32x4_extract_lane(
      f32x4_demote_f64x2_zero(f64x2_promote_low_f32x4(floats)), 0,
    )
    .to_string(),
  )
  println(
    i32x4_extract_lane(
      f32x4_demote_f64x2_zero(f64x2_promote_low_f32x4(floats)), 1,
    )
    .to_string(),
  )
  // Round trip: demote then promote restores the two lanes.
  println(
    i64x2_extract_lane(
      f64x2_promote_low_f32x4(f32x4_demote_f64x2_zero(doubles)), 0,
    )
    .to_string(),
  )
  println(
    i64x2_extract_lane(
      f64x2_promote_low_f32x4(f32x4_demote_f64x2_zero(doubles)), 1,
    )
    .to_string(),
  )
}
