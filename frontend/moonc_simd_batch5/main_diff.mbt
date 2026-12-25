///|
/// Differential for `main.mbt`: the same batch-5 index /
/// counting checks with the public `@simd` functions from
/// `moonbitlang/core/simd`.

fn show(v : V128) -> Unit {
  for i in 0..<16 {
    println(@simd.i8x16_extract_lane_u(v, i).to_string())
  }
}

fn check_shuffle() -> Unit {
  let value = @simd.i8x16_const(b'0', b'1', b'2', b'3', b'4', b'5', b'6', b'7', b'8', b'9', 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F)
  let other = @simd.i8x16_const(0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1A, 0x1B, 0x1C, 0x1D, 0x1E, 0x1F)
  // Boundaries 0 / 15 / 16 / 17 / 31, plus >= 32 and negative
  // indices: pinned core's `u8_lane` Euclidean modulo folds
  // them back into 0..31 (32 -> value[0], -1 -> value[7],
  // 36 -> other[4], 1000 -> other[8]).
  show(@simd.i8x16_shuffle(value, other, 0, 15, 16, 17, 31, 32, 33, -1, -16, 255, 8, 24, 15, 16, 31, 32))
  show(@simd.i8x16_shuffle(value, other, 36, -9, 48, -32, 100, 64, -24, 15, 16, 0, 31, 8, 24, 40, -8, 1000))
  show(@simd.i8x16_shuffle(value, other, 7, 8, 23, 24, 39, 40, -1, -8, 0, 0, 0, 0, 0, 0, 0, 0))
}

fn check_swizzle() -> Unit {
  let value = @simd.i8x16_const(b'0', b'1', b'2', b'3', b'4', b'5', b'6', b'7', b'8', b'9', 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F)
  let idx = @simd.i8x16_const(b'0', 0x0F, 0x10, 0x1F, 0xFF, b'8', 0x18, b'1', 0x0E, b'2', 0x0D, b'3', 0x0C, b'4', 0x0B, b'5')
  show(@simd.i8x16_swizzle(value, idx))
  show(@simd.i8x16_relaxed_swizzle(value, idx))
  let idx2 = @simd.i8x16_const(0x10, 0x11, 0x20, 0x7F, 0x80, 0xFE, 0xFF, 0x0F, b'0', b'1', b'2', b'3', b'4', b'5', b'6', b'7')
  show(@simd.i8x16_swizzle(value, idx2))
  show(@simd.i8x16_relaxed_swizzle(value, idx2))
  // Identity permutation.
  show(@simd.i8x16_swizzle(value, @simd.i8x16_const(b'0', b'1', b'2', b'3', b'4', b'5', b'6', b'7', b'8', b'9', 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F)))
}

fn check_popcnt() -> Unit {
  show(@simd.i8x16_popcnt(@simd.i8x16_const(b'0', 0xFF, 0x80, 0x0F, 0xF0, b'1', 0xAA, 0x55, b'3', 0xFC, b'0', 0xFF, b'0', 0xFF, b'0', 0xFF)))
  show(@simd.i8x16_popcnt(@simd.i8x16_const(b'0', b'0', b'0', b'0', b'0', b'0', b'0', b'0', b'0', b'0', b'0', b'0', b'0', b'0', b'0', b'0')))
  show(@simd.i8x16_popcnt(@simd.i8x16_const(0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF)))
  show(@simd.i8x16_popcnt(@simd.i8x16_const(b'1', b'2', b'4', b'8', 0x10, 0x20, 0x40, 0x80, 0xFF, 0x7F, 0x41, 0xAA, 0x55, 0xFF, b'0', b'1')))
}

fn main() -> Unit {
  check_shuffle()
  check_swizzle()
  check_popcnt()
}
