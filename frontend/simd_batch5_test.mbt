///|
/// Batch-5 (#491) `%v128.*` i8x16 index / counting intrinsics:
/// `i8x16_shuffle`, `i8x16_swizzle`, `i8x16_relaxed_swizzle` and
/// `i8x16_popcnt`. The signature table drives `is_v128_intrinsic`
/// / return types / typecheck / lowering, so these tests assert
/// that each new name extracts, typechecks against its
/// declaration signature (18 params for `shuffle`) and lowers to
/// scalar word operations (no vector instructions). Executable
/// boundary semantics — shuffle's Euclidean wrap of negative /
/// `>= 32` indices, swizzle `>= 16` zeroing, per-byte popcount —
/// are covered by the moonc differential in
/// `frontend/moonc_simd_batch5/`; here the generated IR shape
/// pins the per-name dispatch and argument validation.

///|
/// Helper: a source declaring one batch-5 intrinsic with a dummy
/// body and calling it once from `main`.
fn batch5_decl(intrinsic : String, decl : String, call : String) -> String {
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
/// Common prelude: an `i8x16_splat` to build a `V128` value.
fn batch5_prelude() -> String {
  "#intrinsic(\"%v128.i8x16_splat\")\nfn i8x16_splat(value : Byte) -> V128 {\n  0\n}\n"
}

///|
fn batch5_shuffle_decl() -> String {
  "fn f(value : V128, other : V128, i0 : Int32, i1 : Int32, i2 : Int32, i3 : Int32, i4 : Int32, i5 : Int32, i6 : Int32, i7 : Int32, i8 : Int32, i9 : Int32, i10 : Int32, i11 : Int32, i12 : Int32, i13 : Int32, i14 : Int32, i15 : Int32) -> V128 {\n  value\n}"
}

///|
fn batch5_shuffle_call() -> String {
  "f(i8x16_splat(b'1'), i8x16_splat(b'2'), 0, 15, 16, 31, 32, -1, 8, 24, 0, 0, 0, 0, 0, 0, 0, 0)"
}

///|
test "batch5 swizzle and relaxed_swizzle intrinsics extract and lower" {
  for intrinsic in ["%v128.i8x16_swizzle", "%v128.i8x16_relaxed_swizzle"] {
    let ir = ir_of(
      batch5_prelude() +
      batch5_decl(
        intrinsic, "fn f(value : V128, indices : V128) -> V128 {\n  value\n}", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
      ),
    )
    assert_has(ir, "call ptr @mb_regular_make_raw")
    // Out-of-range indices zero the byte: the lowering gates the
    // picked byte on a `0 <= index < 16` unsigned range check.
    assert_has(ir, "icmp ult")
    assert_has(ir, ", 16")
  }
}

///|
test "batch5 i8x16_shuffle intrinsic extracts, lowers and wraps" {
  let ir = ir_of(
    batch5_prelude() +
    batch5_decl(
      "%v128.i8x16_shuffle",
      batch5_shuffle_decl(),
      batch5_shuffle_call(),
    ),
  )
  assert_has(ir, "call ptr @mb_regular_make_raw")
  // The wrap reproduces core's `u8_lane` Euclidean modulo: a
  // signed remainder of the index by 8 is corrected when
  // negative (`srem` + add 8), instead of clamping to zero.
  assert_has(ir, "srem")
  assert_has(ir, "icmp slt")
  // Source selection is signed (`index < 16`): negative indices
  // read `value`, not the huge unsigned reading of a negative
  // `i32`.
  assert_has(ir, "icmp sge")
}

///|
test "batch5 i8x16_popcnt intrinsic extracts and lowers via runtime helper" {
  let ir = ir_of(
    batch5_prelude() +
    batch5_decl(
      "%v128.i8x16_popcnt", "fn f(value : V128) -> V128 {\n  value\n}", "f(i8x16_splat(b'1'))",
    ),
  )
  assert_has(ir, "call i32 @mb_popcnt32")
  assert_has(ir, "call ptr @mb_regular_make_raw")
}

///|
test "batch5 index intrinsics reject wrong argument kinds and arity" {
  // `shuffle` indices are `Int` (core `Int32`); a `UInt`
  // argument is not interchangeable.
  expect_failure(
    batch5_prelude() +
    batch5_decl(
      "%v128.i8x16_shuffle",
      batch5_shuffle_decl(),
      "f(i8x16_splat(b'1'), i8x16_splat(b'2'), 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0U)",
    ),
    "argument 18 of call to 'f': expected Int, found UInt",
  )
  // `shuffle` needs exactly 18 arguments.
  expect_failure(
    batch5_prelude() +
    batch5_decl(
      "%v128.i8x16_shuffle",
      batch5_shuffle_decl(),
      "f(i8x16_splat(b'1'), i8x16_splat(b'2'), 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)",
    ),
    "call to 'f' expects 18 argument(s), got 17",
  )
  // `swizzle` takes two `V128`s, not a `Byte`.
  expect_failure(
    batch5_prelude() +
    batch5_decl(
      "%v128.i8x16_swizzle", "fn f(value : V128, indices : V128) -> V128 {\n  value\n}",
      "f(i8x16_splat(b'1'), b'2')",
    ),
    "argument 2 of call to 'f': expected V128, found Byte",
  )
  // The batch-5 names are i8x16-only: other lane prefixes stay
  // unsupported.
  for
    intrinsic in [
      "%v128.i16x8_shuffle", "%v128.i32x4_swizzle", "%v128.i16x8_popcnt", "%v128.i32x4_relaxed_swizzle",
    ] {
    expect_failure(
      batch5_prelude() +
      batch5_decl(
        intrinsic, "fn f(value : V128) -> V128 {\n  value\n}", "f(i8x16_splat(b'1'))",
      ),
      "unsupported intrinsic '" + intrinsic + "'",
    )
  }
}
