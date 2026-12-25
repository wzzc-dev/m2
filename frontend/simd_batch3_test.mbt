///|
/// Batch-3 (#491) `%v128.*` memory intrinsics over
/// `FixedArray[Byte]`: the signature table drives
/// `is_v128_intrinsic` / return types / typecheck / lowering, so
/// these tests assert that each new name extracts, typechecks
/// against its declaration signature and lowers to scalar word
/// operations (no vector instructions).
///
/// Bounds contract (documented choice, matching the pre-existing
/// `v128_load` / `v128_store_i16x8` arms): memory accesses are
/// raw unchecked `element_ptr` loads/stores with no trap and no
/// clamping. Core's declarations are `#borrow` unchecked
/// reads/writes (`unsafe_get` / `store_u64_le` fallbacks), so
/// out-of-bounds behaviour is whatever the generated unchecked
/// access does — the frontend does not invent a new contract.
/// Executable boundary semantics (sign extension of 0x80/0xFF
/// bytes, lane preservation, out-of-range lanes, store
/// round-trips) are covered by the moonc differential in
/// `frontend/moonc_simd_batch3/`; here the generated IR shape
/// pins the per-name dispatch and argument validation.

///|
/// Helper: a source declaring one memory intrinsic with a dummy
/// body and calling it once from `main`.
fn batch3_decl(intrinsic : String, decl : String, call : String) -> String {
  "#intrinsic(\"" +
  intrinsic +
  "\")\n" +
  decl +
  "\nfn main() -> Int {\n" +
  "  let _ = " +
  call +
  "\n  0\n}"
}

///|
/// Common prelude: an `i8x16_splat` to build a `V128` value for
/// `*_lane` calls and a FixedArray[Byte] fixture builder.
fn batch3_prelude() -> String {
  "#intrinsic(\"%v128.i8x16_splat\")\nfn i8x16_splat(value : Byte) -> V128 {\n  0\n}\n" +
  "fn bytes16() -> FixedArray[Byte] {\n  FixedArray::make(16, b'0')\n}\n"
}

///|
test "batch3 load*_splat intrinsics extract and lower" {
  for
    (intrinsic, decl, call) in [
      (
        "%v128.v128_load8_splat", "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
        "f(bytes16(), 0)",
      ),
      (
        "%v128.v128_load16_splat", "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
        "f(bytes16(), 0)",
      ),
      (
        "%v128.v128_load32_splat", "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
        "f(bytes16(), 0)",
      ),
      (
        "%v128.v128_load64_splat", "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
        "f(bytes16(), 0)",
      ),
    ] {
    let ir = ir_of(batch3_prelude() + batch3_decl(intrinsic, decl, call))
    // Every splat builds a fresh V128 from the loaded lane value.
    assert_has(ir, "call ptr @mb_regular_make_raw")
  }
  // The 64-bit splat reuses the i64-lane packer (two `zext`
  // paths through make_v128_from_i64_lanes); narrower splats
  // repack masked lane values with shifts.
  let ir64 = ir_of(
    batch3_prelude() +
    batch3_decl(
      "%v128.v128_load64_splat", "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
      "f(bytes16(), 0)",
    ),
  )
  assert_has(ir64, "zext")
}

///|
test "batch3 load8x8 and load16x4 intrinsics extract and widen" {
  for
    intrinsic in [
      "%v128.v128_load8x8_s", "%v128.v128_load8x8_u", "%v128.v128_load16x4_s", "%v128.v128_load16x4_u",
    ] {
    let ir = ir_of(
      batch3_prelude() +
      batch3_decl(
        intrinsic, "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
        "f(bytes16(), 0)",
      ),
    )
    assert_has(ir, "call ptr @mb_regular_make_raw")
  }
  // Signed widening sign-extends each byte / half-word with the
  // `sign_extend_lane` idiom (`value - 2 * sign_bit`); unsigned
  // widening has no subtraction of a sign term.
  let ir_s = ir_of(
    batch3_prelude() +
    batch3_decl(
      "%v128.v128_load8x8_s", "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
      "f(bytes16(), 0)",
    ),
  )
  assert_has(ir_s, "mul")
  assert_has(ir_s, "sub")
  let ir_u = ir_of(
    batch3_prelude() +
    batch3_decl(
      "%v128.v128_load8x8_u", "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
      "f(bytes16(), 0)",
    ),
  )
  assert_has(ir_u, "call ptr @mb_regular_make_raw")
  let ir_16s = ir_of(
    batch3_prelude() +
    batch3_decl(
      "%v128.v128_load16x4_s", "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
      "f(bytes16(), 0)",
    ),
  )
  assert_has(ir_16s, "mul")
  assert_has(ir_16s, "sub")
}

///|
test "batch3 load32x2 and load*_zero intrinsics extract and lower" {
  for
    intrinsic in [
      "%v128.v128_load32x2_s", "%v128.v128_load32x2_u", "%v128.v128_load32_zero",
      "%v128.v128_load64_zero",
    ] {
    let ir = ir_of(
      batch3_prelude() +
      batch3_decl(
        intrinsic, "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
        "f(bytes16(), 0)",
      ),
    )
    assert_has(ir, "call ptr @mb_regular_make_raw")
  }
  // `load32x2_s` sign-extends both 32-bit halves into words 1
  // and 3 (the `-1 * zext(sign != 0)` idiom); `_u` leaves them
  // zero. The `icmp ne` on the 0x80000000 mask pins the split.
  let ir_s = ir_of(
    batch3_prelude() +
    batch3_decl(
      "%v128.v128_load32x2_s", "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
      "f(bytes16(), 0)",
    ),
  )
  assert_has(ir_s, "icmp ne")
  assert_has(ir_s, "2147483648")
  let ir_u = ir_of(
    batch3_prelude() +
    batch3_decl(
      "%v128.v128_load32x2_u", "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
      "f(bytes16(), 0)",
    ),
  )
  assert_has(ir_u, "call ptr @mb_regular_make_raw")
  // `load32_zero` / `load64_zero` zero the lanes above lane 0.
  let ir_z = ir_of(
    batch3_prelude() +
    batch3_decl(
      "%v128.v128_load64_zero", "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
      "f(bytes16(), 0)",
    ),
  )
  assert_has(ir_z, "call ptr @mb_regular_make_raw")
}

///|
test "batch3 load*_lane intrinsics extract, range-check and preserve" {
  for
    intrinsic in [
      "%v128.v128_load8_lane", "%v128.v128_load16_lane", "%v128.v128_load32_lane",
      "%v128.v128_load64_lane",
    ] {
    let ir = ir_of(
      batch3_prelude() +
      batch3_decl(
        intrinsic, "fn f(bytes : FixedArray[Byte], offset : Int32, value : V128, lane : Int32) -> V128 {\n  value\n}",
        "f(bytes16(), 0, i8x16_splat(b'1'), 0)",
      ),
    )
    assert_has(ir, "call ptr @mb_regular_make_raw")
    // Out-of-range lanes keep `value`: the lowering gates the
    // patch on a signed range check (`0 <= lane < lane_count`).
    assert_has(ir, "icmp sge")
    assert_has(ir, "icmp slt")
  }
}

///|
test "batch3 v128_store intrinsics extract and store unchecked" {
  let ir = ir_of(
    batch3_prelude() +
    batch3_decl(
      "%v128.v128_store", "fn f(bytes : FixedArray[Byte], offset : Int32, value : V128) -> Unit {\n  ()\n}",
      "f(bytes16(), 0, i8x16_splat(b'1'))",
    ),
  )
  // All 16 bytes are written as i32-slot stores.
  assert_has(ir, "store i32")
}

///|
test "batch3 store*_lane intrinsics extract and branch on range" {
  for
    intrinsic in [
      "%v128.v128_store8_lane", "%v128.v128_store16_lane", "%v128.v128_store32_lane",
      "%v128.v128_store64_lane",
    ] {
    let ir = ir_of(
      batch3_prelude() +
      batch3_decl(
        intrinsic, "fn f(bytes : FixedArray[Byte], offset : Int32, value : V128, lane : Int32) -> Unit {\n  ()\n}",
        "f(bytes16(), 0, i8x16_splat(b'1'), 0)",
      ),
    )
    // Out-of-range lanes perform no store: the lowering emits a
    // conditional branch around the byte stores.
    assert_has(ir, "br i1")
    assert_has(ir, "store i32")
    assert_has(ir, "icmp sge")
    assert_has(ir, "icmp slt")
  }
}

///|
test "batch3 memory intrinsics reject wrong argument kinds" {
  // `offset` is `Int` (core `Int32`); a `UInt` argument is not
  // interchangeable.
  expect_failure(
    batch3_prelude() +
    batch3_decl(
      "%v128.v128_load8_splat", "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
      "f(bytes16(), 0U)",
    ),
    "argument 2 of call to 'f': expected Int, found UInt",
  )
  // The memory family takes `FixedArray[Byte]`, not `String`.
  expect_failure(
    batch3_prelude() +
    batch3_decl(
      "%v128.v128_load8_splat", "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
      "f(\"abc\", 0)",
    ),
    "argument 1 of call to 'f': expected FixedArray[Byte], found String",
  )
  // `*_lane` calls need exactly the declared arity: the
  // declaration's own arity check fires at the call site.
  expect_failure(
    batch3_prelude() +
    batch3_decl(
      "%v128.v128_load8_lane", "fn f(bytes : FixedArray[Byte], offset : Int32, value : V128, lane : Int32) -> V128 {\n  value\n}",
      "f(bytes16(), 0, i8x16_splat(b'1'))",
    ),
    "call to 'f' expects 4 argument(s), got 3",
  )
  // Batch-4 names stay unsupported (`v128_not` / `v128_xor`
  // are in fact implemented since batch 1; they are not in
  // this batch's scope). The batch-5 `i8x16_shuffle` /
  // `i8x16_popcnt` names moved out with batch 5 (see
  // simd_batch5_test.mbt).
  for intrinsic in ["%v128.i16x8_extend_low_i8x16_s"] {
    expect_failure(
      batch3_prelude() +
      batch3_decl(
        intrinsic, "fn f(value : V128) -> V128 {\n  value\n}", "f(i8x16_splat(b'1'))",
      ),
      "unsupported intrinsic '" + intrinsic + "'",
    )
  }
}

///|
test "batch3 regression: v128_load, load_i16x8 and store_i16x8 still lower" {
  let ir_load = ir_of(
    batch3_prelude() +
    batch3_decl(
      "%v128.v128_load", "fn f(bytes : FixedArray[Byte], offset : Int32) -> V128 {\n  bytes\n}",
      "f(bytes16(), 0)",
    ),
  )
  assert_has(ir_load, "call ptr @mb_regular_make_raw")
  // `v128_load_i16x8` accepts both the String and
  // FixedArray[UInt16] overloads.
  let ir_str = ir_of(
    batch3_decl(
      "%v128.v128_load_i16x8", "fn f(data : String, offset : Int32) -> V128 {\n  data\n}",
      "f(\"abcd\", 0)",
    ),
  )
  assert_has(ir_str, "call ptr @mb_regular_make_raw")
  let ir_arr = ir_of(
    batch3_decl(
      "%v128.v128_load_i16x8", "fn f(data : FixedArray[UInt16], offset : Int32) -> V128 {\n  data\n}",
      "f(FixedArray::make(8, 0), 0)",
    ),
  )
  assert_has(ir_arr, "call ptr @mb_regular_make_raw")
  let ir_store = ir_of(
    batch3_prelude() +
    batch3_decl(
      "%v128.v128_store_i16x8", "fn f(data : FixedArray[UInt16], offset : Int32, value : V128) -> Unit {\n  ()\n}",
      "f(FixedArray::make(8, 0), 0, i8x16_splat(b'1'))",
    ),
  )
  assert_has(ir_store, "store i32")
}
