///|
/// Stage-4b acceptance demo for the `frontend/cmd/moonc` shim:
/// the 17 `%v128.*` `#intrinsic` declarations from
/// `moonbitlang/core/builtin/simd.mbt` — `i8x16_splat` /
/// `i16x8_splat`, `v128_load`, both `v128_load_i16x8` overloads
/// (`String` and `FixedArray[UInt16]`, distinguished by the first
/// argument's type), `v128_store_i16x8`, `v128_and` / `v128_or`,
/// `v128_any_true`, `i16x8_add` / `i16x8_sub` (16-bit wrapping per
/// lane), `i16x8_le_u`, `i8x16_eq` / `i16x8_eq`, `i8x16_bitmask` /
/// `i16x8_bitmask`, and `i8x16_all_true` / `i16x8_all_true`.
///
/// Every fallback body below is deliberately unrepresentable in
/// the subset (`0` / `()`); the frontend synthesizes the body from
/// the intrinsic name instead. V128 is simulated as a counted heap
/// object of four i32 words (no hardware vector instructions):
/// byte lanes are little-endian within each word, i16 lanes are
/// the low/high 16-bit halves.
///
/// Official `moon` cannot compile `#intrinsic` declarations in a
/// user package, so `verify.sh` runs the differential against
/// `main_diff.mbt`: the same user code with the intrinsic
/// declarations replaced by the public `@simd` functions from
/// `moonbitlang/core/simd`, whose result must match
/// `expected.txt` byte for byte.

// -- splats --

#intrinsic("%v128.i8x16_splat")
fn i8x16_splat(value : Byte) -> V128 {
  0
}

#intrinsic("%v128.i16x8_splat")
fn i16x8_splat(value : UInt16) -> V128 {
  0
}

// -- loads --

#intrinsic("%v128.v128_load")
fn v128_load(bytes : FixedArray[Byte], offset : Int32) -> V128 {
  0
}

#intrinsic("%v128.v128_load_i16x8")
fn v128_load_i16x8(data : String, offset : Int32) -> V128 {
  0
}

#intrinsic("%v128.v128_load_i16x8")
fn v128_load_i16x8_fixedarray(data : FixedArray[UInt16], offset : Int32) -> V128 {
  0
}

// -- store --

#intrinsic("%v128.v128_store_i16x8")
fn v128_store_i16x8(data : FixedArray[UInt16], offset : Int32, value : V128) -> Unit {
  ()
}

// -- bitwise / reductions --

#intrinsic("%v128.v128_and")
fn v128_and(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.v128_or")
fn v128_or(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.v128_any_true")
fn v128_any_true(value : V128) -> Bool {
  false
}

// -- i16 arithmetic (16-bit wrapping per lane) --

#intrinsic("%v128.i16x8_add")
fn i16x8_add(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_sub")
fn i16x8_sub(a : V128, b : V128) -> V128 {
  a
}

// -- comparisons (lane = 0xFF / 0xFFFF when true) --

#intrinsic("%v128.i16x8_le_u")
fn i16x8_le_u(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i8x16_eq")
fn i8x16_eq(a : V128, b : V128) -> V128 {
  a
}

#intrinsic("%v128.i16x8_eq")
fn i16x8_eq(a : V128, b : V128) -> V128 {
  a
}

// -- bitmasks (bit i = lane i sign bit) --

#intrinsic("%v128.i8x16_bitmask")
fn i8x16_bitmask(value : V128) -> Int32 {
  0
}

#intrinsic("%v128.i16x8_bitmask")
fn i16x8_bitmask(value : V128) -> Int32 {
  0
}

// -- all-true reductions --

#intrinsic("%v128.i8x16_all_true")
fn i8x16_all_true(value : V128) -> Bool {
  false
}

#intrinsic("%v128.i16x8_all_true")
fn i16x8_all_true(value : V128) -> Bool {
  false
}

// -- user code --

/// Print the result vector through `i8x16_bitmask` / `i16x8_bitmask`
/// so a V128 result is observable through printed values.
fn check_splats {
  // Every lane 0x80: all byte sign bits set.
  println(i8x16_bitmask(i8x16_splat(b'\x80')).to_string())
  // Every lane 0x40: no byte sign bits set.
  println(i8x16_bitmask(i8x16_splat(b'\x40')).to_string())
  // Every lane 0x8000: all i16 sign bits set.
  println(i16x8_bitmask(i16x8_splat(0x8000)).to_string())
  // Every lane 0x7FFF: no i16 sign bits set.
  println(i16x8_bitmask(i16x8_splat(0x7FFF)).to_string())
}

fn check_bitwise {
  // 0xF0 & 0x3C = 0x30 (sign bit clear), 0xF0 | 0x3C = 0xFC (set).
  let a = i8x16_splat(b'\xF0')
  let b = i8x16_splat(b'\x3C')
  println(i8x16_bitmask(v128_and(a, b)).to_string())
  println(i8x16_bitmask(v128_or(a, b)).to_string())
  // 0x8000 & 0xFFFF = 0x8000 (sign bit set), 0x8000 | 0x0001 = 0x8001 (set).
  let c = i16x8_splat(0x8000)
  let d = i16x8_splat(0xFFFF)
  println(i16x8_bitmask(v128_and(c, d)).to_string())
  println(i16x8_bitmask(v128_or(c, i16x8_splat(0x0001))).to_string())
}

fn check_add_sub {
  // 0x8000 + 0x8000 wraps to 0x0000 (sign bit clear);
  // 0xFFFF + 0x0001 wraps to 0x0000 as well.
  println(i16x8_bitmask(i16x8_add(i16x8_splat(0x8000), i16x8_splat(0x8000))).to_string())
  println(i16x8_bitmask(i16x8_add(i16x8_splat(0xFFFF), i16x8_splat(0x0001))).to_string())
  // 0x8000 + 0x0001 = 0x8001 (sign bit set).
  println(i16x8_bitmask(i16x8_add(i16x8_splat(0x8000), i16x8_splat(0x0001))).to_string())
  // 0x0000 - 0x0001 wraps to 0xFFFF (sign bit set);
  // 0x8000 - 0x0001 = 0x7FFF (sign bit clear).
  println(i16x8_bitmask(i16x8_sub(i16x8_splat(0x0000), i16x8_splat(0x0001))).to_string())
  println(i16x8_bitmask(i16x8_sub(i16x8_splat(0x8000), i16x8_splat(0x0001))).to_string())
}

fn check_compare {
  // i8x16_eq of equal splats: every byte lane 0xFF, bitmask 65535.
  println(i8x16_bitmask(i8x16_eq(i8x16_splat(b'\x55'), i8x16_splat(b'\x55'))).to_string())
  // i8x16_eq of differing splats: every byte lane 0x00, bitmask 0.
  println(i8x16_bitmask(i8x16_eq(i8x16_splat(b'\x55'), i8x16_splat(b'\x54'))).to_string())
  // i16x8_eq of equal splats: every lane 0xFFFF, bitmask 255.
  println(i16x8_bitmask(i16x8_eq(i16x8_splat(0x1234), i16x8_splat(0x1234))).to_string())
  // i16x8_eq of differing splats: every lane 0x0000, bitmask 0.
  println(i16x8_bitmask(i16x8_eq(i16x8_splat(0x1234), i16x8_splat(0x1235))).to_string())
  // i16x8_le_u: 0x8000 <= 0xFFFF is true for all lanes (mask 0xFFFF).
  println(i16x8_bitmask(i16x8_le_u(i16x8_splat(0x8000), i16x8_splat(0xFFFF))).to_string())
  // i16x8_le_u: 0xFFFF <= 0x8000 is false (mask 0x0000).
  println(i16x8_bitmask(i16x8_le_u(i16x8_splat(0xFFFF), i16x8_splat(0x8000))).to_string())
  // i16x8_le_u: equal lanes are <= (mask 0xFFFF).
  println(i16x8_bitmask(i16x8_le_u(i16x8_splat(0x0001), i16x8_splat(0x0001))).to_string())
}

fn check_reductions {
  // All 0x80 lanes: any_true and all_true are true.
  println(v128_any_true(i8x16_splat(b'\x80')).to_string())
  println(i8x16_all_true(i8x16_splat(b'\x80')).to_string())
  // All zero lanes: both reductions are false.
  println(v128_any_true(i8x16_splat(b'\x00')).to_string())
  println(i8x16_all_true(i8x16_splat(b'\x00')).to_string())
  // All 0x0001 lanes: i16 any_true / all_true are true.
  println(v128_any_true(i16x8_splat(0x0001)).to_string())
  println(i16x8_all_true(i16x8_splat(0x0001)).to_string())
  // All zero lanes: i16 reductions are false.
  println(v128_any_true(i16x8_splat(0x0000)).to_string())
  println(i16x8_all_true(i16x8_splat(0x0000)).to_string())
}

fn check_load_bytes {
  // Bytes 0x80 0x40 0x01 0xFE ... : sign bits set at lanes 0 and 3
  // (0x80 and 0xFE), bitmask = 1 + 8 = 9.
  let mut fa : FixedArray[Byte] = FixedArray::make(16, b'\x00')
  fa[0] = b'\x80'
  fa[1] = b'\x40'
  fa[2] = b'\x01'
  fa[3] = b'\xFE'
  let v = v128_load(fa, 0)
  println(i8x16_bitmask(v).to_string())
  println(v128_any_true(v).to_string())
}

fn check_load_string {
  // Code units 0x8000 0x0001 0xFFFF 0x007F 0x8001 0x1234 0xFF00 0x0100:
  // sign bits set at lanes 0, 2, 4, 6 -> bitmask = 1 + 4 + 16 + 64 = 85.
  let s = "\u{8000}\u{0001}\u{FFFF}\u{007F}\u{8001}\u{1234}\u{FF00}\u{0100}"
  let v = v128_load_i16x8(s, 0)
  println(i16x8_bitmask(v).to_string())
  println(v128_any_true(v).to_string())
}

fn check_load_fixedarray {
  // Lanes 0x8000 0x0000 0xFFFF 0x0001 0x7FFF 0x8001 0x0000 0xFFFF:
  // sign bits set at lanes 0, 2, 5, 7 -> bitmask = 1 + 4 + 32 + 128 = 165.
  let mut fa : FixedArray[UInt16] = FixedArray::make(8, 0)
  fa[0] = 0x8000
  fa[2] = 0xFFFF
  fa[3] = 0x0001
  fa[5] = 0x8001
  fa[7] = 0xFFFF
  let v = v128_load_i16x8_fixedarray(fa, 0)
  println(i16x8_bitmask(v).to_string())
  println(i16x8_all_true(v).to_string())
}

fn check_store {
  // Splat 0x8001 into every lane, store at offset 2, read back
  // lanes 2..9 of the target: all 0x8001, sign bits set -> 255.
  let mut fa : FixedArray[UInt16] = FixedArray::make(10, 0)
  v128_store_i16x8(fa, 2, i16x8_splat(0x8001))
  let v = v128_load_i16x8_fixedarray(fa, 2)
  println(i16x8_bitmask(v).to_string())
  // A zero splat stored at offset 0: all lanes zero, all_true false.
  v128_store_i16x8(fa, 0, i16x8_splat(0x0000))
  println(i16x8_all_true(v128_load_i16x8_fixedarray(fa, 0)).to_string())
  println(v128_any_true(v128_load_i16x8_fixedarray(fa, 0)).to_string())
}

fn main {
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
