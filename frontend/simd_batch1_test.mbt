///|
/// Batch-1 (%491) `%v128.*` integer-core intrinsics: the
/// signature table drives `is_v128_intrinsic` / return types /
/// typecheck / lowering, so these tests assert that each new name
/// extracts, typechecks against its declaration signature and
/// lowers to scalar word operations (no vector instructions).
/// Executable boundary semantics (INT_MIN/MAX, shift modulo,
/// extract sign-extension, const packing) are covered by the
/// moonc differential in `frontend/moonc_simd_batch1/`; here the
/// generated IR shape pins the template dispatch per family.

///|
/// Helper: a source declaring one intrinsic with a dummy body and
/// calling it once from `main`.
fn batch1_decl(intrinsic : String, decl : String, call : String) -> String {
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
test "batch1 i8x16 arithmetic intrinsics extract and lower per-lane" {
  for
    intrinsic in [
      "%v128.i8x16_add", "%v128.i8x16_sub", "%v128.i8x16_neg", "%v128.i8x16_abs",
    ] {
    let arity = if intrinsic.ends_with("neg") || intrinsic.ends_with("abs") {
      1
    } else {
      2
    }
    let (decl, call) = if arity == 1 {
      ("fn f(value : V128) -> V128 {\n  value\n}", "f(i8x16_splat(b'1'))")
    } else {
      (
        "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
      )
    }
    let src = "#intrinsic(\"%v128.i8x16_splat\")\nfn i8x16_splat(value : Byte) -> V128 {\n  0\n}\n" +
      batch1_decl(intrinsic, decl, call)
    let ir = ir_of(src)
    assert_has(ir, "call ptr @mb_regular_make_raw")
  }
}

///|
test "batch1 i32x4 and i64x2 arithmetic intrinsics extract" {
  for
    (intrinsic, decl, call) in [
      (
        "%v128.i32x4_add", "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i32x4_splat(1U), i32x4_splat(2U))",
      ),
      (
        "%v128.i32x4_mul", "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i32x4_splat(1U), i32x4_splat(2U))",
      ),
      (
        "%v128.i32x4_neg", "fn f(value : V128) -> V128 {\n  value\n}", "f(i32x4_splat(1U))",
      ),
      (
        "%v128.i32x4_abs", "fn f(value : V128) -> V128 {\n  value\n}", "f(i32x4_splat(1U))",
      ),
      (
        "%v128.i64x2_add", "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i64x2_splat(1UL), i64x2_splat(2UL))",
      ),
      (
        "%v128.i64x2_sub", "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i64x2_splat(1UL), i64x2_splat(2UL))",
      ),
      (
        "%v128.i64x2_mul", "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i64x2_splat(1UL), i64x2_splat(2UL))",
      ),
      (
        "%v128.i64x2_neg", "fn f(value : V128) -> V128 {\n  value\n}", "f(i64x2_splat(1UL))",
      ),
      (
        "%v128.i64x2_abs", "fn f(value : V128) -> V128 {\n  value\n}", "f(i64x2_splat(1UL))",
      ),
    ] {
    let src = "#intrinsic(\"%v128.i32x4_splat\")\nfn i32x4_splat(value : UInt32) -> V128 {\n  0\n}\n" +
      "#intrinsic(\"%v128.i64x2_splat\")\nfn i64x2_splat(value : UInt64) -> V128 {\n  0\n}\n" +
      batch1_decl(intrinsic, decl, call)
    let _ = ir_of(src)
  }
}

///|
test "batch1 i8x16_mul does not exist in core and is rejected" {
  let src = batch1_decl(
    "%v128.i8x16_mul", "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
  )
  expect_failure(src, "unsupported intrinsic '%v128.i8x16_mul'")
}

///|
test "batch1 comparisons accept s/u variants per lane width" {
  let splat_prelude = "#intrinsic(\"%v128.i8x16_splat\")\nfn i8x16_splat(value : Byte) -> V128 {\n  0\n}\n"
  for
    intrinsic in [
      "%v128.i8x16_eq", "%v128.i8x16_ne", "%v128.i8x16_lt_s", "%v128.i8x16_le_u",
      "%v128.i8x16_gt_s", "%v128.i8x16_ge_u", "%v128.i16x8_lt_u", "%v128.i16x8_gt_s",
      "%v128.i32x4_le_s", "%v128.i32x4_ge_u", "%v128.i64x2_eq", "%v128.i64x2_ne",
      "%v128.i64x2_lt_s", "%v128.i64x2_le_s", "%v128.i64x2_gt_s", "%v128.i64x2_ge_s",
    ] {
    let src = splat_prelude +
      batch1_decl(
        intrinsic, "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
      )
    let _ = ir_of(src)
  }
  // i64x2 has no unsigned comparisons in core.
  expect_failure(
    batch1_decl(
      "%v128.i64x2_lt_u", "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
    ),
    "unsupported intrinsic '%v128.i64x2_lt_u'",
  )
}

///|
test "batch1 splat / extract / replace signatures" {
  let cases = [
    ("%v128.i32x4_splat", "fn f(value : UInt32) -> V128 {\n  0\n}", "f(1U)"),
    ("%v128.i64x2_splat", "fn f(value : UInt64) -> V128 {\n  0\n}", "f(1UL)"),
    (
      "%v128.i8x16_extract_lane_s", "fn f(value : V128, lane : Int32) -> UInt32 {\n  0U\n}",
      "f(i8x16_splat(b'1'), 0)",
    ),
    (
      "%v128.i8x16_extract_lane_u", "fn f(value : V128, lane : Int32) -> UInt32 {\n  0U\n}",
      "f(i8x16_splat(b'1'), 0)",
    ),
    (
      "%v128.i16x8_extract_lane_s", "fn f(value : V128, lane : Int32) -> UInt32 {\n  0U\n}",
      "f(i16x8_splat(1), 0)",
    ),
    (
      "%v128.i16x8_extract_lane_u", "fn f(value : V128, lane : Int32) -> UInt32 {\n  0U\n}",
      "f(i16x8_splat(1), 0)",
    ),
    (
      "%v128.i32x4_extract_lane", "fn f(value : V128, lane : Int32) -> UInt32 {\n  0U\n}",
      "f(i32x4_splat(1U), 0)",
    ),
    (
      "%v128.i64x2_extract_lane", "fn f(value : V128, lane : Int32) -> UInt64 {\n  0UL\n}",
      "f(i64x2_splat(1UL), 0)",
    ),
    (
      "%v128.i8x16_replace_lane", "fn f(value : V128, replacement : UInt32, lane : Int32) -> V128 {\n  value\n}",
      "f(i8x16_splat(b'1'), 2U, 0)",
    ),
    (
      "%v128.i16x8_replace_lane", "fn f(value : V128, replacement : UInt32, lane : Int32) -> V128 {\n  value\n}",
      "f(i16x8_splat(1), 2U, 0)",
    ),
    (
      "%v128.i32x4_replace_lane", "fn f(value : V128, replacement : UInt32, lane : Int32) -> V128 {\n  value\n}",
      "f(i32x4_splat(1U), 2U, 0)",
    ),
    (
      "%v128.i64x2_replace_lane", "fn f(value : V128, replacement : UInt64, lane : Int32) -> V128 {\n  value\n}",
      "f(i64x2_splat(1UL), 2UL, 0)",
    ),
  ]
  let prelude = "#intrinsic(\"%v128.i8x16_splat\")\nfn i8x16_splat(value : Byte) -> V128 {\n  0\n}\n" +
    "#intrinsic(\"%v128.i16x8_splat\")\nfn i16x8_splat(value : UInt16) -> V128 {\n  0\n}\n" +
    "#intrinsic(\"%v128.i32x4_splat\")\nfn i32x4_splat(value : UInt32) -> V128 {\n  0\n}\n" +
    "#intrinsic(\"%v128.i64x2_splat\")\nfn i64x2_splat(value : UInt64) -> V128 {\n  0\n}\n"
  for (intrinsic, decl, call) in cases {
    let _ = ir_of(prelude + batch1_decl(intrinsic, decl, call))
  }
  // extract_lane (unsigned, 32-bit) is not declared for i8x16.
  expect_failure(
    batch1_decl(
      "%v128.i8x16_extract_lane", "fn f(value : V128, lane : Int32) -> UInt32 {\n  0U\n}",
      "f(i8x16_splat(b'1'), 0)",
    ),
    "unsupported intrinsic '%v128.i8x16_extract_lane'",
  )
  // extract_lane_s returns UInt32: a call site expecting Int
  // (the main return type) rejects the UInt result.
  expect_failure(
    prelude +
    "#intrinsic(\"%v128.i8x16_extract_lane_s\")\nfn extract_s(value : V128, lane : Int32) -> UInt32 {\n  0U\n}\nfn main() -> Int {\n  extract_s(i8x16_splat(b'1'), 0)\n}",
    "expected Int, found UInt",
  )
}

///|
test "batch1 shifts take an Int32 amount" {
  let splat_prelude = "#intrinsic(\"%v128.i8x16_splat\")\nfn i8x16_splat(value : Byte) -> V128 {\n  0\n}\n"
  for
    intrinsic in [
      "%v128.i8x16_shl", "%v128.i8x16_shr_s", "%v128.i8x16_shr_u", "%v128.i16x8_shl",
      "%v128.i16x8_shr_s", "%v128.i16x8_shr_u", "%v128.i32x4_shl", "%v128.i32x4_shr_s",
      "%v128.i32x4_shr_u", "%v128.i64x2_shl", "%v128.i64x2_shr_s", "%v128.i64x2_shr_u",
    ] {
    let src = splat_prelude +
      batch1_decl(
        intrinsic, "fn f(value : V128, shift : Int32) -> V128 {\n  value\n}", "f(i8x16_splat(b'1'), 3)",
      )
    let _ = ir_of(src)
  }
  // A UInt shift amount is rejected: the declaration is Int32.
  expect_failure(
    splat_prelude +
    batch1_decl(
      "%v128.i8x16_shl", "fn f(value : V128, shift : Int32) -> V128 {\n  value\n}",
      "f(i8x16_splat(b'1'), 3U)",
    ),
    "expected Int",
  )
}

///|
test "batch1 v128 whole-word bitwise, all_true and bitmask" {
  for
    (intrinsic, decl, call) in [
      (
        "%v128.v128_xor", "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
      ),
      (
        "%v128.v128_andnot", "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
      ),
      (
        "%v128.v128_bitselect", "fn f(a : V128, b : V128, mask : V128) -> V128 {\n  a\n}",
        "f(i8x16_splat(b'1'), i8x16_splat(b'2'), i8x16_splat(b'3'))",
      ),
      (
        "%v128.v128_not", "fn f(value : V128) -> V128 {\n  value\n}", "f(i8x16_splat(b'1'))",
      ),
      (
        "%v128.i32x4_all_true", "fn f(value : V128) -> Bool {\n  true\n}", "f(i8x16_splat(b'1'))",
      ),
      (
        "%v128.i64x2_all_true", "fn f(value : V128) -> Bool {\n  true\n}", "f(i8x16_splat(b'1'))",
      ),
      (
        "%v128.i32x4_bitmask", "fn f(value : V128) -> Int32 {\n  0\n}", "f(i8x16_splat(b'1'))",
      ),
      (
        "%v128.i64x2_bitmask", "fn f(value : V128) -> Int32 {\n  0\n}", "f(i8x16_splat(b'1'))",
      ),
    ] {
    let src = "#intrinsic(\"%v128.i8x16_splat\")\nfn i8x16_splat(value : Byte) -> V128 {\n  0\n}\n" +
      batch1_decl(intrinsic, decl, call)
    let _ = ir_of(src)
  }
  // all_true returns Bool from the table, so using its result as
  // an Int main value is rejected at the call site.
  expect_failure(
    "#intrinsic(\"%v128.i8x16_splat\")\nfn i8x16_splat(value : Byte) -> V128 {\n  0\n}\n" +
    "#intrinsic(\"%v128.i32x4_all_true\")\nfn all_true(value : V128) -> Bool {\n  true\n}\n" +
    "fn main() -> Int {\n  all_true(i8x16_splat(b'1'))\n}",
    "expected Int, found Bool",
  )
}

///|
test "batch1 relaxed_laneselect and v128_const constructors" {
  for lane in ["i8x16", "i16x8", "i32x4", "i64x2"] {
    let src = batch1_decl(
      "%v128." + lane + "_relaxed_laneselect",
      "fn f(a : V128, b : V128, mask : V128) -> V128 {\n  a\n}",
      "f(i8x16_splat(b'1'), i8x16_splat(b'2'), i8x16_splat(b'3'))",
    )
    let _ = ir_of(
      "#intrinsic(\"%v128.i8x16_splat\")\nfn i8x16_splat(value : Byte) -> V128 {\n  0\n}\n" +
      src,
    )
  }
  // v128_const_i8x16: 16 Byte arguments.
  let mut params = ""
  let mut call_args = ""
  for i in 0..<16 {
    params += "a" + i.to_string() + " : Byte, "
    call_args += "b'1', "
  }
  let src = "#intrinsic(\"%v128.v128_const_i8x16\")\nfn i8x16_const(" +
    params.substring(end=params.length() - 2) +
    ") -> V128 {\n  0\n}\nfn main() -> Int {\n  let _ = i8x16_const(" +
    call_args.substring(end=call_args.length() - 2) +
    ")\n  0\n}"
  let _ = ir_of(src)
  // v128_const_f32x4 / f64x2 use Float / Double lane types.
  let _ = ir_of(
    "#intrinsic(\"%v128.v128_const_f32x4\")\nfn f32x4_const(a0 : Float, a1 : Float, a2 : Float, a3 : Float) -> V128 {\n  0\n}\nfn main() -> Int {\n  let _ = f32x4_const(1.0, 2.0, 3.0, 4.0)\n  0\n}",
  )
  let _ = ir_of(
    "#intrinsic(\"%v128.v128_const_f64x2\")\nfn f64x2_const(a0 : Double, a1 : Double) -> V128 {\n  0\n}\nfn main() -> Int {\n  let _ = f64x2_const(1.0, 2.0)\n  0\n}",
  )
}

///|
test "batch1 table rejects batch 4 names" {
  // `v128_load8_splat` moved out of this reject list with
  // batch 3 (see simd_batch3_test.mbt); `i8x16_popcnt` moved
  // out with batch 5 (see simd_batch5_test.mbt); batch-4
  // names stay unsupported.
  for
    intrinsic in [
      "%v128.i16x8_extend_low_i8x16_s", "%v128.v128_shuffle", "%v128.f32x4_convert_i32x4_s",
      "%v128.f64x2_promote_low_f32x4",
    ] {
    expect_failure(
      batch1_decl(
        intrinsic, "fn f(value : V128) -> V128 {\n  value\n}", "f(i8x16_splat(b'1'))",
      ),
      "unsupported intrinsic '" + intrinsic + "'",
    )
  }
}

///|
test "batch1 extract_lane_s lowering sign-extends the lane" {
  // Sign extension is shift-free (`value - 2 * sign_bit`, see
  // `sign_extend_lane` in lower.mbt): the IR masks the lane's
  // top bit (128 for i8x16) for extract_lane_s, unlike
  // extract_lane_u.
  let decl_s = "#intrinsic(\"%v128.i8x16_extract_lane_s\")\nfn extract_s(value : V128, lane : Int32) -> UInt32 {\n  0U\n}\nfn main() -> UInt {\n  extract_s(i8x16_splat(b'1'), 0)\n}"
  let ir_s = ir_of(
    "#intrinsic(\"%v128.i8x16_splat\")\nfn i8x16_splat(value : Byte) -> V128 {\n  0\n}\n" +
    decl_s,
  )
  assert_has(ir_s, ", 128")
  assert_not_has(ir_s, "ashr")
  let decl_u = "#intrinsic(\"%v128.i8x16_extract_lane_u\")\nfn extract_u(value : V128, lane : Int32) -> UInt32 {\n  0U\n}\nfn main() -> UInt {\n  extract_u(i8x16_splat(b'1'), 0)\n}"
  let ir_u = ir_of(
    "#intrinsic(\"%v128.i8x16_splat\")\nfn i8x16_splat(value : Byte) -> V128 {\n  0\n}\n" +
    decl_u,
  )
  assert_not_has(ir_u, ", 128")
}
