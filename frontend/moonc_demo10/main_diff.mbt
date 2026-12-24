///|
/// Differential for `main.mbt`: the same checks expressed with
/// the public `@simd` functions from `moonbitlang/core/simd`,
/// plus plain scalar reference helpers for the two operations
/// with no public wrapper:
///
/// * `v128_load_i16x8(FixedArray[UInt16])` — core's builtin
///   declares both overloads under `%v128.v128_load_i16x8`, but
///   the public package exposes only the `String` form. The
///   reference helper below reads the lanes directly.
/// * `v128_store_i16x8` — also builtin-only; the reference
///   helper writes the lanes of a vector read back through the
///   `String` load after a byte round-trip through
///   `v128_store` / `v128_load`.
///
/// Every helper returns the same values the intrinsic would, so
/// `expected.txt` must match byte for byte.

/// Reference `v128_load_i16x8` for `FixedArray[UInt16]`: build
/// a vector whose i16 lanes are `data[offset + k]`, by storing
/// each lane little-endian into a byte array, storing the
/// resulting vector's byte image with `v128_store`, then
/// re-loading it with `v128_load`. The byte image is exactly
/// the lane bytes, so `i16x8_bitmask` / `all_true` see the
/// same lanes as the intrinsic load.
fn load_i16x8_fixedarray(data : FixedArray[UInt16], offset : Int32) -> V128 {
  let mut bytes : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  for k in 0..<8 {
    let lane = data[offset + k]
    bytes[2 * k] = (lane & 0xFF).to_byte()
    bytes[2 * k + 1] = ((lane >> 8) & 0xFF).to_byte()
  }
  @simd.v128_load(bytes, 0)
}

/// Reference `v128_store_i16x8`: store `value`'s byte image
/// with `v128_store`, then copy the 16 bytes back into
/// `data[offset + k]` as little-endian i16 lanes.
fn store_i16x8(data : FixedArray[UInt16], offset : Int32, value : V128) -> Unit {
  let mut bytes : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  @simd.v128_store(bytes, 0, value)
  for k in 0..<8 {
    let lo = bytes[2 * k].to_uint16()
    let hi = bytes[2 * k + 1].to_uint16()
    data[offset + k] = lo + (hi << 8)
  }
}

// -- user code (identical checks, `@simd` + reference helpers) --

fn check_splats() -> Unit {
  println(@simd.i8x16_bitmask(@simd.i8x16_splat(b'\x80')).to_string())
  println(@simd.i8x16_bitmask(@simd.i8x16_splat(b'\x40')).to_string())
  println(@simd.i16x8_bitmask(@simd.i16x8_splat(0x8000)).to_string())
  println(@simd.i16x8_bitmask(@simd.i16x8_splat(0x7FFF)).to_string())
}

fn check_bitwise() -> Unit {
  let a = @simd.i8x16_splat(b'\xF0')
  let b = @simd.i8x16_splat(b'\x3C')
  println(@simd.i8x16_bitmask(@simd.v128_and_(a, b)).to_string())
  println(@simd.i8x16_bitmask(@simd.v128_or_(a, b)).to_string())
  let c = @simd.i16x8_splat(0x8000)
  let d = @simd.i16x8_splat(0xFFFF)
  println(@simd.i16x8_bitmask(@simd.v128_and_(c, d)).to_string())
  println(
    @simd.i16x8_bitmask(@simd.v128_or_(c, @simd.i16x8_splat(0x0001))).to_string(),
  )
}

fn check_add_sub() -> Unit {
  println(
    @simd.i16x8_bitmask(
      @simd.i16x8_add(@simd.i16x8_splat(0x8000), @simd.i16x8_splat(0x8000)),
    ).to_string(),
  )
  println(
    @simd.i16x8_bitmask(
      @simd.i16x8_add(@simd.i16x8_splat(0xFFFF), @simd.i16x8_splat(0x0001)),
    ).to_string(),
  )
  println(
    @simd.i16x8_bitmask(
      @simd.i16x8_add(@simd.i16x8_splat(0x8000), @simd.i16x8_splat(0x0001)),
    ).to_string(),
  )
  println(
    @simd.i16x8_bitmask(
      @simd.i16x8_sub(@simd.i16x8_splat(0x0000), @simd.i16x8_splat(0x0001)),
    ).to_string(),
  )
  println(
    @simd.i16x8_bitmask(
      @simd.i16x8_sub(@simd.i16x8_splat(0x8000), @simd.i16x8_splat(0x0001)),
    ).to_string(),
  )
}

fn check_compare() -> Unit {
  println(
    @simd.i8x16_bitmask(
      @simd.i8x16_eq(@simd.i8x16_splat(b'\x55'), @simd.i8x16_splat(b'\x55')),
    ).to_string(),
  )
  println(
    @simd.i8x16_bitmask(
      @simd.i8x16_eq(@simd.i8x16_splat(b'\x55'), @simd.i8x16_splat(b'\x54')),
    ).to_string(),
  )
  println(
    @simd.i16x8_bitmask(
      @simd.i16x8_eq(@simd.i16x8_splat(0x1234), @simd.i16x8_splat(0x1234)),
    ).to_string(),
  )
  println(
    @simd.i16x8_bitmask(
      @simd.i16x8_eq(@simd.i16x8_splat(0x1234), @simd.i16x8_splat(0x1235)),
    ).to_string(),
  )
  println(
    @simd.i16x8_bitmask(
      @simd.i16x8_le_u(@simd.i16x8_splat(0x8000), @simd.i16x8_splat(0xFFFF)),
    ).to_string(),
  )
  println(
    @simd.i16x8_bitmask(
      @simd.i16x8_le_u(@simd.i16x8_splat(0xFFFF), @simd.i16x8_splat(0x8000)),
    ).to_string(),
  )
  println(
    @simd.i16x8_bitmask(
      @simd.i16x8_le_u(@simd.i16x8_splat(0x0001), @simd.i16x8_splat(0x0001)),
    ).to_string(),
  )
}

fn check_reductions() -> Unit {
  println(@simd.v128_any_true(@simd.i8x16_splat(b'\x80')).to_string())
  println(@simd.i8x16_all_true(@simd.i8x16_splat(b'\x80')).to_string())
  println(@simd.v128_any_true(@simd.i8x16_splat(b'\x00')).to_string())
  println(@simd.i8x16_all_true(@simd.i8x16_splat(b'\x00')).to_string())
  println(@simd.v128_any_true(@simd.i16x8_splat(0x0001)).to_string())
  println(@simd.i16x8_all_true(@simd.i16x8_splat(0x0001)).to_string())
  println(@simd.v128_any_true(@simd.i16x8_splat(0x0000)).to_string())
  println(@simd.i16x8_all_true(@simd.i16x8_splat(0x0000)).to_string())
}

fn check_load_bytes() -> Unit {
  let mut fa : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  fa[0] = b'\x80'
  fa[1] = b'\x40'
  fa[2] = b'\x01'
  fa[3] = b'\xFE'
  let v = @simd.v128_load(fa, 0)
  println(@simd.i8x16_bitmask(v).to_string())
  println(@simd.v128_any_true(v).to_string())
}

fn check_load_string() -> Unit {
  let s = "\u{8000}\u{0001}\u{FFFF}\u{007F}\u{8001}\u{1234}\u{FF00}\u{0100}"
  let v = @simd.v128_load_i16x8(s, 0)
  println(@simd.i16x8_bitmask(v).to_string())
  println(@simd.v128_any_true(v).to_string())
}

fn check_load_fixedarray() -> Unit {
  let mut fa : FixedArray[UInt16] = FixedArray::make(8, 0)
  fa[0] = 0x8000
  fa[2] = 0xFFFF
  fa[3] = 0x0001
  fa[5] = 0x8001
  fa[7] = 0xFFFF
  let v = load_i16x8_fixedarray(fa, 0)
  println(@simd.i16x8_bitmask(v).to_string())
  println(@simd.i16x8_all_true(v).to_string())
}

fn check_store() -> Unit {
  let mut fa : FixedArray[UInt16] = FixedArray::make(10, 0)
  store_i16x8(fa, 2, @simd.i16x8_splat(0x8001))
  println(@simd.i16x8_bitmask(load_i16x8_fixedarray(fa, 2)).to_string())
  store_i16x8(fa, 0, @simd.i16x8_splat(0x0000))
  println(@simd.i16x8_all_true(load_i16x8_fixedarray(fa, 0)).to_string())
  println(@simd.v128_any_true(load_i16x8_fixedarray(fa, 0)).to_string())
}

fn main() -> Unit {
  check_splats()
  check_bitwise()
  check_add_sub()
  check_compare()
  check_reductions()
  check_load_bytes()
  check_load_string()
  check_load_fixedarray()
  check_store()
}
