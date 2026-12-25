///|
/// Batch-1 (#491) acceptance demo for the `frontend/cmd/moonc`
/// shim: the 92 new `%v128.*` integer-core intrinsics (plus the
/// 14 #436 regression names) declared with `#intrinsic` and dummy
/// fallback bodies. Every result is observed through extract_lane /
/// bitmask / all_true / any_true so the output is printable.

#intrinsic("%v128.i8x16_splat")
fn i8x16_splat(value : Byte) -> V128 {
  0
}

#intrinsic("%v128.i16x8_splat")
fn i16x8_splat(value : UInt16) -> V128 {
  0
}

#intrinsic("%v128.i32x4_splat")
fn i32x4_splat(value : UInt32) -> V128 {
  0
}

#intrinsic("%v128.i64x2_splat")
fn i64x2_splat(value : UInt64) -> V128 {
  0
}

#intrinsic("%v128.i8x16_add")
fn i8x16_add(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_sub")
fn i8x16_sub(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_add")
fn i16x8_add(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_sub")
fn i16x8_sub(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_mul")
fn i16x8_mul(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_add")
fn i32x4_add(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_sub")
fn i32x4_sub(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_mul")
fn i32x4_mul(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i64x2_add")
fn i64x2_add(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i64x2_sub")
fn i64x2_sub(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i64x2_mul")
fn i64x2_mul(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_neg")
fn i8x16_neg(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i8x16_abs")
fn i8x16_abs(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i16x8_neg")
fn i16x8_neg(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i16x8_abs")
fn i16x8_abs(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_neg")
fn i32x4_neg(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i32x4_abs")
fn i32x4_abs(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i64x2_neg")
fn i64x2_neg(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i64x2_abs")
fn i64x2_abs(value : V128) -> V128 {
  value
}

#intrinsic("%v128.i8x16_eq")
fn i8x16_eq(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_ne")
fn i8x16_ne(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_lt_s")
fn i8x16_lt_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_lt_u")
fn i8x16_lt_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_le_s")
fn i8x16_le_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_le_u")
fn i8x16_le_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_gt_s")
fn i8x16_gt_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_gt_u")
fn i8x16_gt_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_ge_s")
fn i8x16_ge_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_ge_u")
fn i8x16_ge_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_eq")
fn i16x8_eq(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_ne")
fn i16x8_ne(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_lt_s")
fn i16x8_lt_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_lt_u")
fn i16x8_lt_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_le_s")
fn i16x8_le_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_le_u")
fn i16x8_le_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_gt_s")
fn i16x8_gt_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_gt_u")
fn i16x8_gt_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_ge_s")
fn i16x8_ge_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_ge_u")
fn i16x8_ge_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_eq")
fn i32x4_eq(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_ne")
fn i32x4_ne(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_lt_s")
fn i32x4_lt_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_lt_u")
fn i32x4_lt_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_le_s")
fn i32x4_le_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_le_u")
fn i32x4_le_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_gt_s")
fn i32x4_gt_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_gt_u")
fn i32x4_gt_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_ge_s")
fn i32x4_ge_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_ge_u")
fn i32x4_ge_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i64x2_eq")
fn i64x2_eq(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i64x2_ne")
fn i64x2_ne(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i64x2_lt_s")
fn i64x2_lt_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i64x2_le_s")
fn i64x2_le_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i64x2_gt_s")
fn i64x2_gt_s(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i64x2_ge_s")
fn i64x2_ge_s(a : V128, b : V128) -> V128 {
  a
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

#intrinsic("%v128.i8x16_replace_lane")
fn i8x16_replace_lane(value : V128, replacement : UInt32, lane : Int32) -> V128 {
  value
}

#intrinsic("%v128.i16x8_replace_lane")
fn i16x8_replace_lane(value : V128, replacement : UInt32, lane : Int32) -> V128 {
  value
}

#intrinsic("%v128.i32x4_replace_lane")
fn i32x4_replace_lane(value : V128, replacement : UInt32, lane : Int32) -> V128 {
  value
}

#intrinsic("%v128.i64x2_replace_lane")
fn i64x2_replace_lane(value : V128, replacement : UInt64, lane : Int32) -> V128 {
  value
}

#intrinsic("%v128.i8x16_shl")
fn i8x16_shl(value : V128, shift : Int32) -> V128 {
  value
}

#intrinsic("%v128.i8x16_shr_s")
fn i8x16_shr_s(value : V128, shift : Int32) -> V128 {
  value
}

#intrinsic("%v128.i8x16_shr_u")
fn i8x16_shr_u(value : V128, shift : Int32) -> V128 {
  value
}

#intrinsic("%v128.i16x8_shl")
fn i16x8_shl(value : V128, shift : Int32) -> V128 {
  value
}

#intrinsic("%v128.i16x8_shr_s")
fn i16x8_shr_s(value : V128, shift : Int32) -> V128 {
  value
}

#intrinsic("%v128.i16x8_shr_u")
fn i16x8_shr_u(value : V128, shift : Int32) -> V128 {
  value
}

#intrinsic("%v128.i32x4_shl")
fn i32x4_shl(value : V128, shift : Int32) -> V128 {
  value
}

#intrinsic("%v128.i32x4_shr_s")
fn i32x4_shr_s(value : V128, shift : Int32) -> V128 {
  value
}

#intrinsic("%v128.i32x4_shr_u")
fn i32x4_shr_u(value : V128, shift : Int32) -> V128 {
  value
}

#intrinsic("%v128.i64x2_shl")
fn i64x2_shl(value : V128, shift : Int32) -> V128 {
  value
}

#intrinsic("%v128.i64x2_shr_s")
fn i64x2_shr_s(value : V128, shift : Int32) -> V128 {
  value
}

#intrinsic("%v128.i64x2_shr_u")
fn i64x2_shr_u(value : V128, shift : Int32) -> V128 {
  value
}

#intrinsic("%v128.v128_and")
fn v128_and(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.v128_or")
fn v128_or(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.v128_xor")
fn v128_xor(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.v128_andnot")
fn v128_andnot(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.v128_bitselect")
fn v128_bitselect(a : V128, b : V128, mask : V128) -> V128 {
  a
}

#intrinsic("%v128.v128_not")
fn v128_not(value : V128) -> V128 {
  value
}

#intrinsic("%v128.v128_any_true")
fn v128_any_true(value : V128) -> Bool {
  false
}

#intrinsic("%v128.i8x16_all_true")
fn i8x16_all_true(value : V128) -> Bool {
  false
}

#intrinsic("%v128.i8x16_bitmask")
fn i8x16_bitmask(value : V128) -> Int32 {
  0
}

#intrinsic("%v128.i16x8_all_true")
fn i16x8_all_true(value : V128) -> Bool {
  false
}

#intrinsic("%v128.i16x8_bitmask")
fn i16x8_bitmask(value : V128) -> Int32 {
  0
}

#intrinsic("%v128.i32x4_all_true")
fn i32x4_all_true(value : V128) -> Bool {
  false
}

#intrinsic("%v128.i32x4_bitmask")
fn i32x4_bitmask(value : V128) -> Int32 {
  0
}

#intrinsic("%v128.i64x2_all_true")
fn i64x2_all_true(value : V128) -> Bool {
  false
}

#intrinsic("%v128.i64x2_bitmask")
fn i64x2_bitmask(value : V128) -> Int32 {
  0
}

#intrinsic("%v128.i8x16_relaxed_laneselect")
fn i8x16_relaxed_laneselect(a : V128, b : V128, mask : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_relaxed_laneselect")
fn i16x8_relaxed_laneselect(a : V128, b : V128, mask : V128) -> V128 {
  a
}

#intrinsic("%v128.i32x4_relaxed_laneselect")
fn i32x4_relaxed_laneselect(a : V128, b : V128, mask : V128) -> V128 {
  a
}

#intrinsic("%v128.i64x2_relaxed_laneselect")
fn i64x2_relaxed_laneselect(a : V128, b : V128, mask : V128) -> V128 {
  a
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

fn check() -> Unit {
  println(i8x16_extract_lane_u(i8x16_add(i8x16_splat(b'\xFF'), i8x16_splat(b'\x02')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_add(i8x16_splat(b'\x7F'), i8x16_splat(b'\x01')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_sub(i8x16_splat(b'\x00'), i8x16_splat(b'\x01')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_neg(i8x16_splat(b'\x80')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_neg(i8x16_splat(b'\x01')), 0).to_string())
  println(i8x16_extract_lane_s(i8x16_abs(i8x16_splat(b'\x80')), 0).to_string())
  println(i8x16_extract_lane_s(i8x16_abs(i8x16_splat(b'\xFF')), 0).to_string())
  println(i8x16_extract_lane_s(i8x16_abs(i8x16_splat(b'\x7F')), 0).to_string())
  println(i8x16_extract_lane_s(i8x16_splat(b'\x80'), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_splat(b'\x80'), 0).to_string())
  println(i8x16_extract_lane_s(i8x16_splat(b'\x7F'), 15).to_string())
  println(i8x16_extract_lane_u(i8x16_splat(b'\x80'), 16).to_string())
  println(i16x8_extract_lane_u(i16x8_add(i16x8_splat(0x7FFF), i16x8_splat(1)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_add(i16x8_splat(0xFFFF), i16x8_splat(1)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_sub(i16x8_splat(0), i16x8_splat(1)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_mul(i16x8_splat(65535), i16x8_splat(2)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_mul(i16x8_splat(0x8000), i16x8_splat(2)), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_neg(i16x8_splat(1)), 0).to_string())
  println(i16x8_extract_lane_s(i16x8_abs(i16x8_splat(0x8000)), 0).to_string())
  println(i16x8_extract_lane_s(i16x8_abs(i16x8_splat(0xFFFF)), 0).to_string())
  println(i16x8_extract_lane_s(i16x8_abs(i16x8_splat(0x7FFF)), 0).to_string())
  println(i16x8_extract_lane_s(i16x8_splat(0x8000), 7).to_string())
  println(i16x8_extract_lane_u(i16x8_splat(0x8000), 8).to_string())
  println(i32x4_extract_lane(i32x4_add(i32x4_splat(0x7FFFFFFF), i32x4_splat(1)), 0).to_string())
  println(i32x4_extract_lane(i32x4_add(i32x4_splat(0xFFFFFFFF), i32x4_splat(1)), 0).to_string())
  println(i32x4_extract_lane(i32x4_sub(i32x4_splat(0), i32x4_splat(1)), 0).to_string())
  println(i32x4_extract_lane(i32x4_mul(i32x4_splat(0x10000), i32x4_splat(0x10000)), 0).to_string())
  println(i32x4_extract_lane(i32x4_mul(i32x4_splat(3), i32x4_splat(7)), 0).to_string())
  println(i32x4_extract_lane(i32x4_neg(i32x4_splat(1)), 0).to_string())
  println(i32x4_extract_lane(i32x4_abs(i32x4_splat(0x80000000)), 0).to_string())
  println(i32x4_extract_lane(i32x4_abs(i32x4_splat(0xFFFFFFFF)), 0).to_string())
  println(i32x4_extract_lane(i32x4_abs(i32x4_splat(0x7FFFFFFF)), 0).to_string())
  println(i64x2_extract_lane(i64x2_add(i64x2_splat(9223372036854775807), i64x2_splat(1)), 0).to_string())
  println(i64x2_extract_lane(i64x2_sub(i64x2_splat(0), i64x2_splat(1)), 0).to_string())
  println(i64x2_extract_lane(i64x2_mul(i64x2_splat(3), i64x2_splat(7)), 0).to_string())
  println(i64x2_extract_lane(i64x2_neg(i64x2_splat(1)), 0).to_string())
  println(i64x2_extract_lane(i64x2_abs(i64x2_splat(9223372036854775808)), 0).to_string())
  println(i64x2_extract_lane(i64x2_abs(i64x2_splat(18446744073709551615)), 0).to_string())
  println(i64x2_extract_lane(i64x2_splat(42), 1).to_string())
  println(i8x16_bitmask(i8x16_lt_s(i8x16_splat(b'\xFF'), i8x16_splat(b'\x01'))).to_string())
  println(i8x16_bitmask(i8x16_lt_u(i8x16_splat(b'\xFF'), i8x16_splat(b'\x01'))).to_string())
  println(i8x16_bitmask(i8x16_ge_s(i8x16_splat(b'\x80'), i8x16_splat(b'\x7F'))).to_string())
  println(i8x16_bitmask(i8x16_ge_u(i8x16_splat(b'\x80'), i8x16_splat(b'\x7F'))).to_string())
  println(i8x16_bitmask(i8x16_eq(i8x16_splat(b'\x55'), i8x16_splat(b'\x55'))).to_string())
  println(i8x16_bitmask(i8x16_ne(i8x16_splat(b'\x55'), i8x16_splat(b'\x54'))).to_string())
  println(i16x8_bitmask(i16x8_lt_s(i16x8_splat(0x8000), i16x8_splat(1))).to_string())
  println(i16x8_bitmask(i16x8_lt_u(i16x8_splat(0x8000), i16x8_splat(1))).to_string())
  println(i16x8_bitmask(i16x8_le_u(i16x8_splat(0xFFFF), i16x8_splat(0xFFFF))).to_string())
  println(i16x8_bitmask(i16x8_gt_s(i16x8_splat(0xFFFF), i16x8_splat(1))).to_string())
  println(i16x8_bitmask(i16x8_ge_u(i16x8_splat(0xFFFF), i16x8_splat(1))).to_string())
  println(i32x4_bitmask(i32x4_lt_s(i32x4_splat(0x80000000), i32x4_splat(1))).to_string())
  println(i32x4_bitmask(i32x4_lt_u(i32x4_splat(0x80000000), i32x4_splat(1))).to_string())
  println(i32x4_bitmask(i32x4_gt_u(i32x4_splat(0xFFFFFFFF), i32x4_splat(1))).to_string())
  println(i32x4_bitmask(i32x4_ge_s(i32x4_splat(0x80000000), i32x4_splat(0x80000000))).to_string())
  println(i64x2_bitmask(i64x2_lt_s(i64x2_splat(9223372036854775808), i64x2_splat(1))).to_string())
  println(i64x2_bitmask(i64x2_ge_s(i64x2_splat(9223372036854775808), i64x2_splat(1))).to_string())
  println(i64x2_bitmask(i64x2_eq(i64x2_splat(42), i64x2_splat(42))).to_string())
  println(i64x2_bitmask(i64x2_ne(i64x2_splat(42), i64x2_splat(43))).to_string())
  println(i8x16_extract_lane_u(i8x16_shl(i8x16_splat(b'\x01'), 0), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_shl(i8x16_splat(b'\x01'), 7), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_shl(i8x16_splat(b'\x01'), 8), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_shl(i8x16_splat(b'\x01'), 9), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_shr_u(i8x16_splat(b'\x80'), 8), 0).to_string())
  println(i8x16_extract_lane_s(i8x16_shr_s(i8x16_splat(b'\x80'), 1), 0).to_string())
  println(i8x16_extract_lane_s(i8x16_shr_s(i8x16_splat(b'\x80'), 8), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_shl(i16x8_splat(1), 16), 0).to_string())
  println(i16x8_extract_lane_s(i16x8_shr_s(i16x8_splat(0x8000), 15), 0).to_string())
  println(i32x4_extract_lane(i32x4_shl(i32x4_splat(1), 32), 0).to_string())
  println(i32x4_extract_lane(i32x4_shr_s(i32x4_splat(0x80000000), 31), 0).to_string())
  println(i64x2_extract_lane(i64x2_shl(i64x2_splat(1), 64), 0).to_string())
  println(i64x2_extract_lane(i64x2_shr_s(i64x2_splat(9223372036854775808), 63), 0).to_string())
  println(i64x2_extract_lane(i64x2_shr_u(i64x2_splat(9223372036854775808), 63), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_replace_lane(i8x16_splat(b'\x00'), 0x55U, 3), 3).to_string())
  println(i8x16_extract_lane_u(i8x16_replace_lane(i8x16_splat(b'\x00'), 0x55U, 3), 4).to_string())
  println(i8x16_extract_lane_u(i8x16_replace_lane(i8x16_splat(b'\x00'), 0x55U, 15), 15).to_string())
  println(i8x16_extract_lane_u(i8x16_replace_lane(i8x16_splat(b'\x00'), 0x1FFU, 0), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_replace_lane(i8x16_splat(b'\x00'), 0x55U, 16), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_replace_lane(i16x8_splat(0), 0xBEEFU, 7), 7).to_string())
  println(i32x4_extract_lane(i32x4_replace_lane(i32x4_splat(0), 0xDEADBEEFU, 2), 2).to_string())
  println(i32x4_extract_lane(i32x4_replace_lane(i32x4_splat(0), 0xDEADBEEFU, 2), 3).to_string())
  println(i64x2_extract_lane(i64x2_replace_lane(i64x2_splat(0), 12345UL, 1), 1).to_string())
  println(i64x2_extract_lane(i64x2_replace_lane(i64x2_splat(7), 12345UL, 5), 0).to_string())
  println(i8x16_bitmask(v128_xor(i8x16_splat(b'\xF0'), i8x16_splat(b'\x3C'))).to_string())
  println(i8x16_bitmask(v128_andnot(i8x16_splat(b'\xFF'), i8x16_splat(b'\x0F'))).to_string())
  println(i8x16_bitmask(v128_not(i8x16_splat(b'\x0F'))).to_string())
  println(i8x16_bitmask(v128_bitselect(i8x16_splat(b'\x80'), i8x16_splat(b'\x01'), i8x16_splat(b'\x80'))).to_string())
  println(i8x16_bitmask(v128_bitselect(i8x16_splat(b'\x80'), i8x16_splat(b'\x01'), i8x16_splat(b'\x7F'))).to_string())
  println(v128_any_true(v128_not(i8x16_splat(b'\x00'))).to_string())
  println(v128_any_true(i8x16_splat(b'\x00')).to_string())
  println(i32x4_all_true(i32x4_splat(1)).to_string())
  println(i32x4_all_true(i32x4_splat(0)).to_string())
  println(i64x2_all_true(i64x2_splat(1)).to_string())
  println(i64x2_all_true(i64x2_splat(0)).to_string())
  println(i32x4_bitmask(i32x4_splat(0x80000000)).to_string())
  println(i32x4_bitmask(i32x4_splat(0x7FFFFFFF)).to_string())
  println(i64x2_bitmask(i64x2_splat(9223372036854775808)).to_string())
  println(i64x2_bitmask(i64x2_splat(9223372036854775807)).to_string())
  println(i8x16_extract_lane_u(i8x16_relaxed_laneselect(i8x16_splat(b'\x11'), i8x16_splat(b'\x22'), i8x16_splat(b'\x80')), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_relaxed_laneselect(i8x16_splat(b'\x11'), i8x16_splat(b'\x22'), i8x16_splat(b'\x7F')), 0).to_string())
  println(i16x8_extract_lane_u(i16x8_relaxed_laneselect(i16x8_splat(0x1111), i16x8_splat(0x2222), i16x8_splat(0x8000)), 0).to_string())
  println(i32x4_extract_lane(i32x4_relaxed_laneselect(i32x4_splat(0x11111111), i32x4_splat(0x22222222), i32x4_splat(0x7FFFFFFF)), 0).to_string())
  println(i64x2_extract_lane(i64x2_relaxed_laneselect(i64x2_splat(111), i64x2_splat(222), i64x2_splat(9223372036854775808)), 0).to_string())
  println(i64x2_extract_lane(i64x2_relaxed_laneselect(i64x2_splat(111), i64x2_splat(222), i64x2_splat(9223372036854775807)), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_const(b'\x00', b'\x01', b'\x02', b'\x03', b'\x04', b'\x05', b'\x06', b'\x07', b'\x08', b'\x09', b'\x0A', b'\x0B', b'\x0C', b'\x0D', b'\x0E', b'\x0F'), 0).to_string())
  println(i8x16_extract_lane_u(i8x16_const(b'\x00', b'\x01', b'\x02', b'\x03', b'\x04', b'\x05', b'\x06', b'\x07', b'\x08', b'\x09', b'\x0A', b'\x0B', b'\x0C', b'\x0D', b'\x0E', b'\x0F'), 15).to_string())
  println(i16x8_extract_lane_u(i16x8_const(0x0001, 0x0002, 0x0003, 0x0004, 0x0005, 0x0006, 0x0007, 0x0008), 7).to_string())
  println(i32x4_extract_lane(i32x4_const(0x11111111U, 0x22222222U, 0x33333333U, 0x44444444U), 2).to_string())
  println(i64x2_extract_lane(i64x2_const(111UL, 222UL), 1).to_string())
  println(i32x4_extract_lane(f32x4_const(1.5, -2.5, 0.25, 100.0), 0).to_string())
  println(i32x4_extract_lane(f32x4_const(1.5, -2.5, 0.25, 100.0), 1).to_string())
  println(i32x4_extract_lane(f32x4_const(1.5, -2.5, 0.25, 100.0), 2).to_string())
  println(i32x4_extract_lane(f32x4_const(1.5, -2.5, 0.25, 100.0), 3).to_string())
  println(i64x2_extract_lane(f64x2_const(1.5, -2.5), 0).to_string())
  println(i64x2_extract_lane(f64x2_const(1.5, -2.5), 1).to_string())
}

fn main() -> Unit {
  check()
}
