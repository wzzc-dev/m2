///|
/// Batch-2 (#491) acceptance demo for the `frontend/cmd/moonc`
/// shim: the 80 saturation and float `%v128.*` intrinsics
/// declared with `#intrinsic` and dummy fallback bodies.
/// Float lanes are observed through i32x4/i64x2_extract_lane
/// bit patterns (NaN behaviour through eq/ne bitmasks), so the
/// output is identical to the official-moon differential.

#intrinsic("%v128.i8x16_splat")
fn i8x16_splat(value : Byte) -> V128 {
  0
}

#intrinsic("%v128.i16x8_splat")
fn i16x8_splat(value : UInt16) -> V128 {
  0
}

#intrinsic("%v128.i8x16_extract_lane_s")
fn i8x16_extract_lane_s(value : V128, lane : Int32) -> UInt32 {
  0U
}

#intrinsic("%v128.i8x16_extract_lane_u")
fn i8x16_extract_lane_u(value : V128, lane : Int32) -> UInt32 {
  0U
}

#intrinsic("%v128.i16x8_extract_lane_s")
fn i16x8_extract_lane_s(value : V128, lane : Int32) -> UInt32 {
  0U
}

#intrinsic("%v128.i16x8_extract_lane_u")
fn i16x8_extract_lane_u(value : V128, lane : Int32) -> UInt32 {
  0U
}

#intrinsic("%v128.i32x4_extract_lane")
fn i32x4_extract_lane(value : V128, lane : Int32) -> UInt32 {
  0U
}

#intrinsic("%v128.i64x2_extract_lane")
fn i64x2_extract_lane(value : V128, lane : Int32) -> UInt64 {
  0UL
}

#intrinsic("%v128.i32x4_bitmask")
fn i32x4_bitmask(value : V128) -> Int32 {
  0
}

#intrinsic("%v128.i64x2_bitmask")
fn i64x2_bitmask(value : V128) -> Int32 {
  0
}

#intrinsic("%v128.v128_const_i8x16")
fn i8x16_const(a0 : Byte, a1 : Byte, a2 : Byte, a3 : Byte, a4 : Byte, a5 : Byte, a6 : Byte, a7 : Byte, a8 : Byte, a9 : Byte, a10 : Byte, a11 : Byte, a12 : Byte, a13 : Byte, a14 : Byte, a15 : Byte) -> V128 {
  0
}

#intrinsic("%v128.v128_const_i16x8")
fn i16x8_const(a0 : UInt16, a1 : UInt16, a2 : UInt16, a3 : UInt16, a4 : UInt16, a5 : UInt16, a6 : UInt16, a7 : UInt16) -> V128 {
  0
}

#intrinsic("%v128.v128_const_i32x4")
fn i32x4_const(a0 : UInt32, a1 : UInt32, a2 : UInt32, a3 : UInt32) -> V128 {
  0
}

#intrinsic("%v128.i8x16_add_sat_s")
fn i8x16_add_sat_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_add_sat_u")
fn i8x16_add_sat_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_sub_sat_s")
fn i8x16_sub_sat_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_sub_sat_u")
fn i8x16_sub_sat_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_avgr_u")
fn i8x16_avgr_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_min_s")
fn i8x16_min_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_min_u")
fn i8x16_min_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_max_s")
fn i8x16_max_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_max_u")
fn i8x16_max_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_add_sat_s")
fn i16x8_add_sat_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_add_sat_u")
fn i16x8_add_sat_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_sub_sat_s")
fn i16x8_sub_sat_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_sub_sat_u")
fn i16x8_sub_sat_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_avgr_u")
fn i16x8_avgr_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_min_s")
fn i16x8_min_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_min_u")
fn i16x8_min_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_max_s")
fn i16x8_max_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_max_u")
fn i16x8_max_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_min_s")
fn i32x4_min_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_min_u")
fn i32x4_min_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_max_s")
fn i32x4_max_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_max_u")
fn i32x4_max_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_q15mulr_sat_s")
fn i16x8_q15mulr_sat_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_relaxed_q15mulr_s")
fn i16x8_relaxed_q15mulr_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_add")
fn f32x4_add(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_sub")
fn f32x4_sub(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_mul")
fn f32x4_mul(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_div")
fn f32x4_div(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_eq")
fn f32x4_eq(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_ne")
fn f32x4_ne(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_lt")
fn f32x4_lt(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_le")
fn f32x4_le(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_gt")
fn f32x4_gt(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_ge")
fn f32x4_ge(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_min")
fn f32x4_min(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_max")
fn f32x4_max(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_pmin")
fn f32x4_pmin(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_pmax")
fn f32x4_pmax(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_relaxed_min")
fn f32x4_relaxed_min(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_relaxed_max")
fn f32x4_relaxed_max(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_neg")
fn f32x4_neg(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f32x4_abs")
fn f32x4_abs(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f32x4_sqrt")
fn f32x4_sqrt(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f32x4_ceil")
fn f32x4_ceil(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f32x4_floor")
fn f32x4_floor(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f32x4_nearest")
fn f32x4_nearest(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f32x4_trunc")
fn f32x4_trunc(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f32x4_relaxed_madd")
fn f32x4_relaxed_madd(a : V128, b : V128, addend : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_relaxed_nmadd")
fn f32x4_relaxed_nmadd(a : V128, b : V128, addend : V128) -> V128 {
  a
}

#intrinsic("%v128.f32x4_splat")
fn f32x4_splat(value : Float) -> V128 {
  0
}

#intrinsic("%v128.f32x4_extract_lane")
fn f32x4_extract_lane(value : V128, lane : Int32) -> Float {
  0.0
}

#intrinsic("%v128.f32x4_replace_lane")
fn f32x4_replace_lane(value : V128, replacement : Float, lane : Int32) -> V128 {
  value
}

#intrinsic("%v128.f64x2_add")
fn f64x2_add(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_sub")
fn f64x2_sub(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_mul")
fn f64x2_mul(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_div")
fn f64x2_div(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_eq")
fn f64x2_eq(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_ne")
fn f64x2_ne(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_lt")
fn f64x2_lt(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_le")
fn f64x2_le(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_gt")
fn f64x2_gt(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_ge")
fn f64x2_ge(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_min")
fn f64x2_min(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_max")
fn f64x2_max(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_pmin")
fn f64x2_pmin(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_pmax")
fn f64x2_pmax(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_relaxed_min")
fn f64x2_relaxed_min(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_relaxed_max")
fn f64x2_relaxed_max(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_neg")
fn f64x2_neg(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f64x2_abs")
fn f64x2_abs(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f64x2_sqrt")
fn f64x2_sqrt(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f64x2_ceil")
fn f64x2_ceil(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f64x2_floor")
fn f64x2_floor(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f64x2_nearest")
fn f64x2_nearest(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f64x2_trunc")
fn f64x2_trunc(value : V128) -> V128 {
  value
}

#intrinsic("%v128.f64x2_relaxed_madd")
fn f64x2_relaxed_madd(a : V128, b : V128, addend : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_relaxed_nmadd")
fn f64x2_relaxed_nmadd(a : V128, b : V128, addend : V128) -> V128 {
  a
}

#intrinsic("%v128.f64x2_splat")
fn f64x2_splat(value : Double) -> V128 {
  0
}

#intrinsic("%v128.f64x2_extract_lane")
fn f64x2_extract_lane(value : V128, lane : Int32) -> Double {
  0.0
}

#intrinsic("%v128.f64x2_replace_lane")
fn f64x2_replace_lane(value : V128, replacement : Double, lane : Int32) -> V128 {
  value
}

fn check() -> Unit {
  println(i8x16_extract_lane_u(i8x16_add_sat_s(i8x16_splat(b'\x7F'), i8x16_splat(b'\x01')), 0).to_string())
  println(i8x16_extract_lane_s(i8x16_add_sat_s(i8x16_splat(b'\x80'), i8x16_splat(b'\xFF')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_add_sat_s(i8x16_splat(b'\x7F'), i8x16_splat(b'\x7F')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_add_sat_u(i8x16_splat(b'\xFF'), i8x16_splat(b'\x01')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_add_sat_u(i8x16_splat(b'\xF0'), i8x16_splat(b'\x20')), 0).to_string())
  println(i8x16_extract_lane_s(i8x16_sub_sat_s(i8x16_splat(b'\x80'), i8x16_splat(b'\x01')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_sub_sat_s(i8x16_splat(b'\x7F'), i8x16_splat(b'\xFF')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_sub_sat_u(i8x16_splat(b'\x00'), i8x16_splat(b'\x01')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_avgr_u(i8x16_splat(b'\x01'), i8x16_splat(b'\x02')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_avgr_u(i8x16_splat(b'\x02'), i8x16_splat(b'\x03')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_avgr_u(i8x16_splat(b'\xFF'), i8x16_splat(b'\xFF')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_avgr_u(i8x16_splat(b'\xFF'), i8x16_splat(b'\xFE')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_avgr_u(i8x16_splat(b'\x00'), i8x16_splat(b'\x01')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_avgr_u(i8x16_const(b'\x01', b'\x02', b'\xFF', b'\x04', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00'), i8x16_const(b'\x02', b'\x03', b'\xFF', b'\x05', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_avgr_u(i8x16_const(b'\x01', b'\x02', b'\xFF', b'\x04', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00'), i8x16_const(b'\x02', b'\x03', b'\xFF', b'\x05', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00')), 2).to_string())
  println(i8x16_extract_lane_u(i8x16_avgr_u(i8x16_const(b'\x01', b'\x02', b'\xFF', b'\x04', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00'), i8x16_const(b'\x02', b'\x03', b'\xFF', b'\x05', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00')), 3).to_string())
  println(i8x16_extract_lane_s(i8x16_min_s(i8x16_splat(b'\x80'), i8x16_splat(b'\x01')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_max_s(i8x16_splat(b'\x80'), i8x16_splat(b'\x01')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_min_u(i8x16_splat(b'\x80'), i8x16_splat(b'\x01')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_max_u(i8x16_splat(b'\x80'), i8x16_splat(b'\x01')), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_add_sat_s(i16x8_splat(0x7FFF), i16x8_splat(0x1)), 0).to_string())
  println(i16x8_extract_lane_s(i16x8_add_sat_s(i16x8_splat(0x8000), i16x8_splat(0xFFFF)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_add_sat_u(i16x8_splat(0xFFFF), i16x8_splat(0x1)), 0).to_string())
  println(i16x8_extract_lane_s(i16x8_sub_sat_s(i16x8_splat(0x8000), i16x8_splat(0x1)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_sub_sat_u(i16x8_splat(0x0), i16x8_splat(0x1)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_sub_sat_s(i16x8_splat(0x7FFF), i16x8_splat(0xFFFF)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_avgr_u(i16x8_splat(0x1), i16x8_splat(0x2)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_avgr_u(i16x8_splat(0xFFFF), i16x8_splat(0xFFFF)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_avgr_u(i16x8_splat(0x3), i16x8_splat(0x4)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_avgr_u(i16x8_const(0x1, 0x2, 0x3, 0xFFFF, 0x5, 0x6, 0x7, 0x8), i16x8_const(0x2, 0x3, 0x4, 0xFFFF, 0x6, 0x7, 0x8, 0x9)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_avgr_u(i16x8_const(0x1, 0x2, 0x3, 0xFFFF, 0x5, 0x6, 0x7, 0x8), i16x8_const(0x2, 0x3, 0x4, 0xFFFF, 0x6, 0x7, 0x8, 0x9)), 3).to_string())
  println(i16x8_extract_lane_u(i16x8_avgr_u(i16x8_const(0x1, 0x2, 0x3, 0xFFFF, 0x5, 0x6, 0x7, 0x8), i16x8_const(0x2, 0x3, 0x4, 0xFFFF, 0x6, 0x7, 0x8, 0x9)), 7).to_string())
  println(i16x8_extract_lane_s(i16x8_min_s(i16x8_splat(0x8000), i16x8_splat(0x1)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_max_s(i16x8_splat(0x8000), i16x8_splat(0x1)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_min_u(i16x8_splat(0x8000), i16x8_splat(0x1)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_max_u(i16x8_splat(0x8000), i16x8_splat(0x1)), 0).to_string())
  println(i32x4_extract_lane(i32x4_min_s(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 0).to_string())
  println(i32x4_extract_lane(i32x4_min_s(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 1).to_string())
  println(i32x4_extract_lane(i32x4_min_s(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 2).to_string())
  println(i32x4_extract_lane(i32x4_min_s(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 3).to_string())
  println(i32x4_extract_lane(i32x4_max_s(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 0).to_string())
  println(i32x4_extract_lane(i32x4_max_s(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 1).to_string())
  println(i32x4_extract_lane(i32x4_max_s(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 2).to_string())
  println(i32x4_extract_lane(i32x4_max_s(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 3).to_string())
  println(i32x4_extract_lane(i32x4_min_u(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 0).to_string())
  println(i32x4_extract_lane(i32x4_min_u(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 1).to_string())
  println(i32x4_extract_lane(i32x4_min_u(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 2).to_string())
  println(i32x4_extract_lane(i32x4_min_u(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 3).to_string())
  println(i32x4_extract_lane(i32x4_max_u(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 0).to_string())
  println(i32x4_extract_lane(i32x4_max_u(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 1).to_string())
  println(i32x4_extract_lane(i32x4_max_u(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 2).to_string())
  println(i32x4_extract_lane(i32x4_max_u(i32x4_const(0x5U, 0xFFFFFFFFU, 0xAU, 0xFFFFFFFBU), i32x4_const(0x3U, 0x2U, 0xAU, 0xFFFFFFF6U)), 3).to_string())
  println(i16x8_extract_lane_u(i16x8_q15mulr_sat_s(i16x8_splat(0x7FFF), i16x8_splat(0x7FFF)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_q15mulr_sat_s(i16x8_splat(0x8000), i16x8_splat(0x8000)), 0).to_string())
  println(i16x8_extract_lane_s(i16x8_q15mulr_sat_s(i16x8_splat(0x8000), i16x8_splat(0x1)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_q15mulr_sat_s(i16x8_splat(0x4000), i16x8_splat(0x4000)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_q15mulr_sat_s(i16x8_splat(0x1), i16x8_splat(0x1)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_relaxed_q15mulr_s(i16x8_splat(0x7FFF), i16x8_splat(0x7FFF)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_relaxed_q15mulr_s(i16x8_splat(0x8000), i16x8_splat(0x8000)), 0).to_string())
  println(i32x4_extract_lane(f32x4_add(f32x4_splat(1.5), f32x4_splat(2.25)), 0).to_string())
  println(i32x4_extract_lane(f32x4_sub(f32x4_splat(2.5), f32x4_splat(0.25)), 0).to_string())
  println(i32x4_extract_lane(f32x4_mul(f32x4_splat(1.5), f32x4_splat(-2.5)), 0).to_string())
  println(i32x4_extract_lane(f32x4_div(f32x4_splat(1.0), f32x4_splat(4.0)), 0).to_string())
  println(i32x4_extract_lane(f32x4_neg(f32x4_splat(1.5)), 0).to_string())
  println(i32x4_extract_lane(f32x4_neg(f32x4_splat(0.0)), 0).to_string())
  println(i32x4_extract_lane(f32x4_abs(f32x4_splat(-2.5)), 0).to_string())
  println(i32x4_extract_lane(f32x4_abs(f32x4_neg(f32x4_splat(0.0))), 0).to_string())
  println(i32x4_extract_lane(f32x4_sqrt(f32x4_splat(9.0)), 0).to_string())
  println(i32x4_extract_lane(f32x4_ceil(f32x4_splat(2.25)), 0).to_string())
  println(i32x4_extract_lane(f32x4_floor(f32x4_splat(2.75)), 0).to_string())
  println(i32x4_extract_lane(f32x4_nearest(f32x4_splat(2.5)), 0).to_string())
  println(i32x4_extract_lane(f32x4_nearest(f32x4_splat(3.5)), 0).to_string())
  println(i32x4_extract_lane(f32x4_trunc(f32x4_splat(2.75)), 0).to_string())
  println(i32x4_extract_lane(f32x4_trunc(f32x4_splat(-2.75)), 0).to_string())
  println(i32x4_bitmask(f32x4_eq(f32x4_splat(1.5), f32x4_splat(1.5))).to_string())
  println(i32x4_bitmask(f32x4_ne(f32x4_splat(1.5), f32x4_splat(2.5))).to_string())
  println(i32x4_bitmask(f32x4_lt(f32x4_splat(1.5), f32x4_splat(2.5))).to_string())
  println(i32x4_bitmask(f32x4_lt(f32x4_splat(2.5), f32x4_splat(1.5))).to_string())
  println(i32x4_bitmask(f32x4_le(f32x4_splat(2.5), f32x4_splat(2.5))).to_string())
  println(i32x4_bitmask(f32x4_gt(f32x4_splat(2.5), f32x4_splat(1.5))).to_string())
  println(i32x4_bitmask(f32x4_ge(f32x4_splat(1.5), f32x4_splat(1.5))).to_string())
  println(i32x4_extract_lane(f32x4_min(f32x4_splat(1.5), f32x4_splat(2.5)), 0).to_string())
  println(i32x4_extract_lane(f32x4_max(f32x4_splat(1.5), f32x4_splat(2.5)), 0).to_string())
  println(i32x4_extract_lane(f32x4_min(f32x4_splat(2.5), f32x4_splat(1.5)), 0).to_string())
  println(i32x4_extract_lane(f32x4_max(f32x4_splat(2.5), f32x4_splat(1.5)), 0).to_string())
  println(i32x4_extract_lane(f32x4_min(f32x4_splat(0.0), f32x4_neg(f32x4_splat(0.0))), 0).to_string())
  println(i32x4_extract_lane(f32x4_max(f32x4_splat(0.0), f32x4_neg(f32x4_splat(0.0))), 0).to_string())
  println(i32x4_extract_lane(f32x4_pmin(f32x4_splat(2.5), f32x4_splat(1.5)), 0).to_string())
  println(i32x4_extract_lane(f32x4_pmax(f32x4_splat(2.5), f32x4_splat(1.5)), 0).to_string())
  println(i32x4_extract_lane(f32x4_pmin(f32x4_splat(1.5), f32x4_splat(2.5)), 0).to_string())
  println(i32x4_extract_lane(f32x4_pmax(f32x4_splat(1.5), f32x4_splat(2.5)), 0).to_string())
  println(i32x4_bitmask(f32x4_ne(f32x4_min(f32x4_splat(1.5), f32x4_div(f32x4_splat(0.0), f32x4_splat(0.0))), f32x4_min(f32x4_splat(1.5), f32x4_div(f32x4_splat(0.0), f32x4_splat(0.0))))).to_string())
  println(i32x4_bitmask(f32x4_ne(f32x4_min(f32x4_div(f32x4_splat(0.0), f32x4_splat(0.0)), f32x4_splat(1.5)), f32x4_min(f32x4_div(f32x4_splat(0.0), f32x4_splat(0.0)), f32x4_splat(1.5)))).to_string())
  println(i32x4_bitmask(f32x4_ne(f32x4_max(f32x4_splat(1.5), f32x4_div(f32x4_splat(0.0), f32x4_splat(0.0))), f32x4_max(f32x4_splat(1.5), f32x4_div(f32x4_splat(0.0), f32x4_splat(0.0))))).to_string())
  println(i32x4_bitmask(f32x4_eq(f32x4_pmin(f32x4_splat(1.5), f32x4_div(f32x4_splat(0.0), f32x4_splat(0.0))), f32x4_splat(1.5))).to_string())
  println(i32x4_bitmask(f32x4_eq(f32x4_pmax(f32x4_div(f32x4_splat(0.0), f32x4_splat(0.0)), f32x4_splat(1.5)), f32x4_splat(1.5))).to_string())
  println(i32x4_bitmask(f32x4_eq(f32x4_pmin(f32x4_div(f32x4_splat(0.0), f32x4_splat(0.0)), f32x4_splat(1.5)), f32x4_splat(1.5))).to_string())
  println(i32x4_bitmask(f32x4_eq(f32x4_pmax(f32x4_splat(1.5), f32x4_div(f32x4_splat(0.0), f32x4_splat(0.0))), f32x4_splat(1.5))).to_string())
  println(i32x4_extract_lane(f32x4_min(f32x4_div(f32x4_splat(1.0), f32x4_splat(0.0)), f32x4_splat(1.5)), 0).to_string())
  println(i32x4_extract_lane(f32x4_max(f32x4_splat(1.5), f32x4_div(f32x4_splat(1.0), f32x4_splat(0.0))), 0).to_string())
  println(i32x4_extract_lane(f32x4_neg(f32x4_div(f32x4_splat(1.0), f32x4_splat(0.0))), 0).to_string())
  println(i32x4_extract_lane(f32x4_relaxed_min(f32x4_splat(1.5), f32x4_splat(2.5)), 0).to_string())
  println(i32x4_extract_lane(f32x4_relaxed_max(f32x4_splat(1.5), f32x4_splat(2.5)), 0).to_string())
  println(i32x4_extract_lane(f32x4_relaxed_madd(f32x4_splat(2.0), f32x4_splat(3.0), f32x4_splat(1.0)), 0).to_string())
  println(i32x4_extract_lane(f32x4_relaxed_nmadd(f32x4_splat(2.0), f32x4_splat(3.0), f32x4_splat(10.0)), 0).to_string())
  println(i32x4_bitmask(f32x4_ne(f32x4_relaxed_min(f32x4_splat(1.5), f32x4_div(f32x4_splat(0.0), f32x4_splat(0.0))), f32x4_relaxed_min(f32x4_splat(1.5), f32x4_div(f32x4_splat(0.0), f32x4_splat(0.0))))).to_string())
  println(f32x4_extract_lane(f32x4_splat(1.5), 0).to_string())
  println(f32x4_extract_lane(f32x4_splat(1.5), 4).to_string())
  println(f32x4_extract_lane(f32x4_splat(-2.5), 2).to_string())
  println(i32x4_extract_lane(f32x4_replace_lane(f32x4_splat(1.5), 2.5, 1), 1).to_string())
  println(i32x4_extract_lane(f32x4_replace_lane(f32x4_splat(1.5), 2.5, 1), 0).to_string())
  println(i32x4_extract_lane(f32x4_replace_lane(f32x4_splat(1.5), 2.5, 4), 0).to_string())
  println(i64x2_extract_lane(f64x2_add(f64x2_splat(1.5), f64x2_splat(2.25)), 0).to_string())
  println(i64x2_extract_lane(f64x2_sub(f64x2_splat(2.5), f64x2_splat(0.25)), 0).to_string())
  println(i64x2_extract_lane(f64x2_mul(f64x2_splat(1.5), f64x2_splat(-2.5)), 0).to_string())
  println(i64x2_extract_lane(f64x2_div(f64x2_splat(1.0), f64x2_splat(4.0)), 0).to_string())
  println(i64x2_extract_lane(f64x2_neg(f64x2_splat(1.5)), 0).to_string())
  println(i64x2_extract_lane(f64x2_neg(f64x2_splat(0.0)), 0).to_string())
  println(i64x2_extract_lane(f64x2_abs(f64x2_splat(-2.5)), 0).to_string())
  println(i64x2_extract_lane(f64x2_abs(f64x2_neg(f64x2_splat(0.0))), 0).to_string())
  println(i64x2_extract_lane(f64x2_sqrt(f64x2_splat(9.0)), 0).to_string())
  println(i64x2_extract_lane(f64x2_ceil(f64x2_splat(2.25)), 0).to_string())
  println(i64x2_extract_lane(f64x2_floor(f64x2_splat(2.75)), 0).to_string())
  println(i64x2_extract_lane(f64x2_nearest(f64x2_splat(2.5)), 0).to_string())
  println(i64x2_extract_lane(f64x2_nearest(f64x2_splat(3.5)), 0).to_string())
  println(i64x2_extract_lane(f64x2_trunc(f64x2_splat(2.75)), 0).to_string())
  println(i64x2_extract_lane(f64x2_trunc(f64x2_splat(-2.75)), 0).to_string())
  println(i64x2_bitmask(f64x2_eq(f64x2_splat(1.5), f64x2_splat(1.5))).to_string())
  println(i64x2_bitmask(f64x2_ne(f64x2_splat(1.5), f64x2_splat(2.5))).to_string())
  println(i64x2_bitmask(f64x2_lt(f64x2_splat(1.5), f64x2_splat(2.5))).to_string())
  println(i64x2_bitmask(f64x2_lt(f64x2_splat(2.5), f64x2_splat(1.5))).to_string())
  println(i64x2_bitmask(f64x2_le(f64x2_splat(2.5), f64x2_splat(2.5))).to_string())
  println(i64x2_bitmask(f64x2_gt(f64x2_splat(2.5), f64x2_splat(1.5))).to_string())
  println(i64x2_bitmask(f64x2_ge(f64x2_splat(1.5), f64x2_splat(1.5))).to_string())
  println(i64x2_extract_lane(f64x2_min(f64x2_splat(1.5), f64x2_splat(2.5)), 0).to_string())
  println(i64x2_extract_lane(f64x2_max(f64x2_splat(1.5), f64x2_splat(2.5)), 0).to_string())
  println(i64x2_extract_lane(f64x2_min(f64x2_splat(2.5), f64x2_splat(1.5)), 0).to_string())
  println(i64x2_extract_lane(f64x2_max(f64x2_splat(2.5), f64x2_splat(1.5)), 0).to_string())
  println(i64x2_extract_lane(f64x2_min(f64x2_splat(0.0), f64x2_neg(f64x2_splat(0.0))), 0).to_string())
  println(i64x2_extract_lane(f64x2_max(f64x2_splat(0.0), f64x2_neg(f64x2_splat(0.0))), 0).to_string())
  println(i64x2_extract_lane(f64x2_pmin(f64x2_splat(2.5), f64x2_splat(1.5)), 0).to_string())
  println(i64x2_extract_lane(f64x2_pmax(f64x2_splat(2.5), f64x2_splat(1.5)), 0).to_string())
  println(i64x2_bitmask(f64x2_ne(f64x2_min(f64x2_splat(1.5), f64x2_div(f64x2_splat(0.0), f64x2_splat(0.0))), f64x2_min(f64x2_splat(1.5), f64x2_div(f64x2_splat(0.0), f64x2_splat(0.0))))).to_string())
  println(i64x2_bitmask(f64x2_ne(f64x2_max(f64x2_div(f64x2_splat(0.0), f64x2_splat(0.0)), f64x2_splat(1.5)), f64x2_max(f64x2_div(f64x2_splat(0.0), f64x2_splat(0.0)), f64x2_splat(1.5)))).to_string())
  println(i64x2_bitmask(f64x2_eq(f64x2_pmin(f64x2_splat(1.5), f64x2_div(f64x2_splat(0.0), f64x2_splat(0.0))), f64x2_splat(1.5))).to_string())
  println(i64x2_bitmask(f64x2_eq(f64x2_pmax(f64x2_div(f64x2_splat(0.0), f64x2_splat(0.0)), f64x2_splat(1.5)), f64x2_splat(1.5))).to_string())
  println(i64x2_extract_lane(f64x2_min(f64x2_div(f64x2_splat(1.0), f64x2_splat(0.0)), f64x2_splat(1.5)), 0).to_string())
  println(i64x2_extract_lane(f64x2_max(f64x2_splat(1.5), f64x2_div(f64x2_splat(1.0), f64x2_splat(0.0))), 0).to_string())
  println(i64x2_extract_lane(f64x2_relaxed_min(f64x2_splat(1.5), f64x2_splat(2.5)), 0).to_string())
  println(i64x2_extract_lane(f64x2_relaxed_max(f64x2_splat(1.5), f64x2_splat(2.5)), 0).to_string())
  println(i64x2_extract_lane(f64x2_relaxed_madd(f64x2_splat(2.0), f64x2_splat(3.0), f64x2_splat(1.0)), 0).to_string())
  println(i64x2_extract_lane(f64x2_relaxed_nmadd(f64x2_splat(2.0), f64x2_splat(3.0), f64x2_splat(10.0)), 0).to_string())
  println(i64x2_bitmask(f64x2_ne(f64x2_relaxed_min(f64x2_splat(1.5), f64x2_div(f64x2_splat(0.0), f64x2_splat(0.0))), f64x2_relaxed_min(f64x2_splat(1.5), f64x2_div(f64x2_splat(0.0), f64x2_splat(0.0))))).to_string())
  println(f64x2_extract_lane(f64x2_splat(1.5), 0).to_string())
  println(f64x2_extract_lane(f64x2_splat(-2.5), 3).to_string())
  println(i64x2_extract_lane(f64x2_replace_lane(f64x2_splat(1.5), 2.5, 1), 1).to_string())
  println(i64x2_extract_lane(f64x2_replace_lane(f64x2_splat(1.5), 2.5, 1), 0).to_string())
  println(i64x2_extract_lane(f64x2_replace_lane(f64x2_splat(1.5), 2.5, 2), 0).to_string())
}

fn main() -> Unit {
  check()
}
