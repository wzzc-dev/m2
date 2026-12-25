///|
/// Batch-2 (#491) `%v128.*` saturation and float intrinsics: the
/// signature table drives `is_v128_intrinsic` / return types /
/// typecheck / lowering, so these tests assert that each new name
/// extracts, typechecks against its declaration signature and
/// lowers to scalar word operations (no vector instructions).
/// Executable boundary semantics (INT_MIN/MAX saturation, avgr
/// rounding, q15mulr rounding, NaN/±Inf/±0 propagation) are
/// covered by the moonc differential in
/// `frontend/moonc_simd_batch2/`; here the generated IR shape
/// pins the template dispatch per family.

///|
test "batch2 integer saturation intrinsics extract and clamp" {
  let splat_prelude = "#intrinsic(\"%v128.i8x16_splat\")\nfn i8x16_splat(value : Byte) -> V128 {\n  0\n}\n" +
    "#intrinsic(\"%v128.i16x8_splat\")\nfn i16x8_splat(value : UInt16) -> V128 {\n  0\n}\n"
  for
    intrinsic in [
      "%v128.i8x16_add_sat_s", "%v128.i8x16_add_sat_u", "%v128.i8x16_sub_sat_s",
      "%v128.i8x16_sub_sat_u", "%v128.i16x8_add_sat_s", "%v128.i16x8_add_sat_u",
      "%v128.i16x8_sub_sat_s", "%v128.i16x8_sub_sat_u", "%v128.i8x16_avgr_u", "%v128.i16x8_avgr_u",
    ] {
    let src = splat_prelude +
      batch1_decl(
        intrinsic, "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
      )
    let _ = ir_of(src)
  }
  // Signed i8 saturation clamps at 127 / -128; i16 at 32767 /
  // -32768. Unsigned addition clamps at the lane mask.
  let ir_s = ir_of(
    splat_prelude +
    batch1_decl(
      "%v128.i8x16_add_sat_s", "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
    ),
  )
  assert_has(ir_s, "127")
  assert_has(ir_s, "-128")
  let ir_u = ir_of(
    splat_prelude +
    batch1_decl(
      "%v128.i16x8_add_sat_u", "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
    ),
  )
  assert_has(ir_u, "65535")
  // avgr_u is the rounding average (a + b + 1) >> 1.
  let ir_avg = ir_of(
    splat_prelude +
    batch1_decl(
      "%v128.i16x8_avgr_u", "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
    ),
  )
  assert_has(ir_avg, "lshr")
  // Saturation does not exist for i32x4/i64x2 in core.
  for
    intrinsic in [
      "%v128.i32x4_add_sat_s", "%v128.i64x2_add_sat_u", "%v128.i32x4_avgr_u",
    ] {
    expect_failure(
      batch1_decl(
        intrinsic, "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
      ),
      "unsupported intrinsic '" + intrinsic + "'",
    )
  }
}

///|
test "batch2 integer min/max intrinsics extract" {
  let splat_prelude = "#intrinsic(\"%v128.i8x16_splat\")\nfn i8x16_splat(value : Byte) -> V128 {\n  0\n}\n"
  for
    intrinsic in [
      "%v128.i8x16_min_s", "%v128.i8x16_min_u", "%v128.i8x16_max_s", "%v128.i8x16_max_u",
      "%v128.i16x8_min_s", "%v128.i16x8_min_u", "%v128.i16x8_max_s", "%v128.i16x8_max_u",
      "%v128.i32x4_min_s", "%v128.i32x4_min_u", "%v128.i32x4_max_s", "%v128.i32x4_max_u",
    ] {
    let src = splat_prelude +
      batch1_decl(
        intrinsic, "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
      )
    let _ = ir_of(src)
  }
  // i64x2 has no min/max in core.
  expect_failure(
    batch1_decl(
      "%v128.i64x2_min_s", "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
    ),
    "unsupported intrinsic '%v128.i64x2_min_s'",
  )
}

///|
test "batch2 q15mulr intrinsics extract and saturate" {
  let prelude = "#intrinsic(\"%v128.i16x8_splat\")\nfn i16x8_splat(value : UInt16) -> V128 {\n  0\n}\n"
  for
    intrinsic in ["%v128.i16x8_q15mulr_sat_s", "%v128.i16x8_relaxed_q15mulr_s"] {
    let ir = ir_of(
      prelude +
      batch1_decl(
        intrinsic, "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(i16x8_splat(1), i16x8_splat(2))",
      ),
    )
    assert_has(ir, "32767")
    assert_has(ir, "-32768")
    assert_has(ir, "16384")
  }
  // q15mulr is i16x8-only in core.
  expect_failure(
    batch1_decl(
      "%v128.i32x4_q15mulr_sat_s", "fn f(a : V128, b : V128) -> V128 {\n  a\n}",
      "f(i16x8_splat(1), i16x8_splat(2))",
    ),
    "unsupported intrinsic '%v128.i32x4_q15mulr_sat_s'",
  )
}

///|
test "batch2 f32x4 arithmetic and comparisons lower to float IR" {
  let prelude = "#intrinsic(\"%v128.f32x4_splat\")\nfn f32x4_splat(value : Float) -> V128 {\n  0\n}\n"
  for
    (intrinsic, needle) in [
      ("%v128.f32x4_add", "fadd"),
      ("%v128.f32x4_sub", "fsub"),
      ("%v128.f32x4_mul", "fmul"),
      ("%v128.f32x4_div", "fdiv"),
      ("%v128.f32x4_neg", "fneg"),
      ("%v128.f32x4_eq", "fcmp oeq"),
      ("%v128.f32x4_ne", "fcmp une"),
      ("%v128.f32x4_lt", "fcmp olt"),
      ("%v128.f32x4_le", "fcmp ole"),
      ("%v128.f32x4_gt", "fcmp ogt"),
      ("%v128.f32x4_ge", "fcmp oge"),
    ] {
    let arity = if intrinsic.ends_with("neg") { 1 } else { 2 }
    let (decl, call) = if arity == 1 {
      ("fn f(value : V128) -> V128 {\n  value\n}", "f(f32x4_splat(1.5))")
    } else {
      (
        "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(f32x4_splat(1.5), f32x4_splat(2.5))",
      )
    }
    let ir = ir_of(prelude + batch1_decl(intrinsic, decl, call))
    assert_has(ir, needle)
  }
  // abs clears the sign bit through the integer mask, not FAdd.
  let ir_abs = ir_of(
    prelude +
    batch1_decl(
      "%v128.f32x4_abs", "fn f(value : V128) -> V128 {\n  value\n}", "f(f32x4_splat(1.5))",
    ),
  )
  assert_has(ir_abs, "2147483647")
}

///|
test "batch2 f64x2 arithmetic and comparisons lower to float IR" {
  let prelude = "#intrinsic(\"%v128.f64x2_splat\")\nfn f64x2_splat(value : Double) -> V128 {\n  0\n}\n"
  for
    (intrinsic, needle) in [
      ("%v128.f64x2_add", "fadd"),
      ("%v128.f64x2_sub", "fsub"),
      ("%v128.f64x2_mul", "fmul"),
      ("%v128.f64x2_div", "fdiv"),
      ("%v128.f64x2_neg", "fneg"),
      ("%v128.f64x2_eq", "fcmp oeq"),
      ("%v128.f64x2_ne", "fcmp une"),
      ("%v128.f64x2_lt", "fcmp olt"),
      ("%v128.f64x2_le", "fcmp ole"),
      ("%v128.f64x2_gt", "fcmp ogt"),
      ("%v128.f64x2_ge", "fcmp oge"),
    ] {
    let arity = if intrinsic.ends_with("neg") { 1 } else { 2 }
    let (decl, call) = if arity == 1 {
      ("fn f(value : V128) -> V128 {\n  value\n}", "f(f64x2_splat(1.5))")
    } else {
      (
        "fn f(a : V128, b : V128) -> V128 {\n  a\n}", "f(f64x2_splat(1.5), f64x2_splat(2.5))",
      )
    }
    let ir = ir_of(prelude + batch1_decl(intrinsic, decl, call))
    assert_has(ir, needle)
  }
  let ir_abs = ir_of(
    prelude +
    batch1_decl(
      "%v128.f64x2_abs", "fn f(value : V128) -> V128 {\n  value\n}", "f(f64x2_splat(1.5))",
    ),
  )
  assert_has(ir_abs, "9223372036854775807")
}

///|
test "batch2 float min/max/pmin/pmax use NaN propagation" {
  let prelude = "#intrinsic(\"%v128.f32x4_splat\")\nfn f32x4_splat(value : Float) -> V128 {\n  0\n}\n" +
    "#intrinsic(\"%v128.f64x2_splat\")\nfn f64x2_splat(value : Double) -> V128 {\n  0\n}\n"
  for
    intrinsic in [
      "%v128.f32x4_min", "%v128.f32x4_max", "%v128.f32x4_pmin", "%v128.f32x4_pmax",
      "%v128.f64x2_min", "%v128.f64x2_max", "%v128.f64x2_pmin", "%v128.f64x2_pmax",
      "%v128.f32x4_relaxed_min", "%v128.f32x4_relaxed_max", "%v128.f64x2_relaxed_min",
      "%v128.f64x2_relaxed_max",
    ] {
    let splat = if intrinsic.starts_with("%v128.f64x2") {
      "f64x2_splat(1.5)"
    } else {
      "f32x4_splat(1.5)"
    }
    let ir = ir_of(
      prelude +
      batch1_decl(
        intrinsic,
        "fn f(a : V128, b : V128) -> V128 {\n  a\n}",
        "f(" + splat + ", " + splat + ")",
      ),
    )
    // NaN detection is `fcmp une x, x` in the strict/relaxed
    // min/max lowering.
    if intrinsic.contains("_min") || intrinsic.contains("_max") {
      assert_has(ir, "fcmp une")
    }
  }
}

///|
test "batch2 float unary ops lower through runtime helpers" {
  let prelude = "#intrinsic(\"%v128.f32x4_splat\")\nfn f32x4_splat(value : Float) -> V128 {\n  0\n}\n" +
    "#intrinsic(\"%v128.f64x2_splat\")\nfn f64x2_splat(value : Double) -> V128 {\n  0\n}\n"
  for
    (intrinsic, splat, needle) in [
      ("%v128.f32x4_sqrt", "f32x4_splat(4.0)", "@mb_sqrt32"),
      ("%v128.f32x4_floor", "f32x4_splat(4.5)", "@mb_floor32"),
      ("%v128.f32x4_ceil", "f32x4_splat(4.5)", "@mb_ceil32"),
      ("%v128.f32x4_trunc", "f32x4_splat(4.5)", "@mb_trunc32"),
      ("%v128.f32x4_nearest", "f32x4_splat(4.5)", "@mb_nearest32"),
      ("%v128.f64x2_sqrt", "f64x2_splat(4.0)", "@mb_sqrt64"),
      ("%v128.f64x2_floor", "f64x2_splat(4.5)", "@mb_floor64"),
      ("%v128.f64x2_ceil", "f64x2_splat(4.5)", "@mb_ceil64"),
      ("%v128.f64x2_trunc", "f64x2_splat(4.5)", "@mb_trunc64"),
      ("%v128.f64x2_nearest", "f64x2_splat(4.5)", "@mb_nearest64"),
    ] {
    let ir = ir_of(
      prelude +
      batch1_decl(
        intrinsic,
        "fn f(value : V128) -> V128 {\n  value\n}",
        "f(" + splat + ")",
      ),
    )
    assert_has(ir, needle)
  }
}

///|
test "batch2 float relaxed madd/nmadd lower to mul+add/sub" {
  let prelude = "#intrinsic(\"%v128.f32x4_splat\")\nfn f32x4_splat(value : Float) -> V128 {\n  0\n}\n" +
    "#intrinsic(\"%v128.f64x2_splat\")\nfn f64x2_splat(value : Double) -> V128 {\n  0\n}\n"
  for
    intrinsic in [
      "%v128.f32x4_relaxed_madd", "%v128.f32x4_relaxed_nmadd", "%v128.f64x2_relaxed_madd",
      "%v128.f64x2_relaxed_nmadd",
    ] {
    let splat = if intrinsic.starts_with("%v128.f64x2") {
      "f64x2_splat(1.5)"
    } else {
      "f32x4_splat(1.5)"
    }
    let ir = ir_of(
      prelude +
      batch1_decl(
        intrinsic,
        "fn f(a : V128, b : V128, c : V128) -> V128 {\n  a\n}",
        "f(" + splat + ", " + splat + ", " + splat + ")",
      ),
    )
    assert_has(ir, "fmul")
    if intrinsic.ends_with("nmadd") {
      assert_has(ir, "fsub")
    } else {
      assert_has(ir, "fadd")
    }
  }
}

///|
test "batch2 float splat / extract_lane / replace_lane signatures" {
  let prelude = "#intrinsic(\"%v128.f32x4_splat\")\nfn f32x4_splat(value : Float) -> V128 {\n  0\n}\n" +
    "#intrinsic(\"%v128.f64x2_splat\")\nfn f64x2_splat(value : Double) -> V128 {\n  0\n}\n"
  for
    (intrinsic, decl, call) in [
      (
        "%v128.f32x4_extract_lane", "fn f(value : V128, lane : Int32) -> Float {\n  0.0\n}",
        "f(f32x4_splat(1.5), 0)",
      ),
      (
        "%v128.f64x2_extract_lane", "fn f(value : V128, lane : Int32) -> Double {\n  0.0\n}",
        "f(f64x2_splat(1.5), 0)",
      ),
      (
        "%v128.f32x4_replace_lane", "fn f(value : V128, replacement : Float, lane : Int32) -> V128 {\n  value\n}",
        "f(f32x4_splat(1.5), 2.5, 0)",
      ),
      (
        "%v128.f64x2_replace_lane", "fn f(value : V128, replacement : Double, lane : Int32) -> V128 {\n  value\n}",
        "f(f64x2_splat(1.5), 2.5, 0)",
      ),
    ] {
    let _ = ir_of(prelude + batch1_decl(intrinsic, decl, call))
  }
  // extract_lane returns Float/Double: using it as an Int main
  // value is rejected at the call site.
  expect_failure(
    prelude +
    "#intrinsic(\"%v128.f32x4_extract_lane\")\nfn extract(value : V128, lane : Int32) -> Float {\n  0.0\n}\nfn main() -> Int {\n  extract(f32x4_splat(1.5), 0)\n}",
    "expected Int, found Float",
  )
}

///|
test "batch2 table rejects unknown names" {
  // The float<->int convert / promote / demote names moved
  // out of this reject list with batch 4 (see
  // simd_batch4_test.mbt), and the batch-5 index names with
  // batch 5 (simd_batch5_test.mbt). Only the bogus
  // `v128_shuffle` name stays unsupported.
  let prelude = "#intrinsic(\"%v128.f32x4_splat\")\nfn f32x4_splat(value : Float) -> V128 {\n  0\n}\n"
  for intrinsic in ["%v128.v128_shuffle"] {
    expect_failure(
      prelude +
      batch1_decl(
        intrinsic, "fn f(value : V128) -> V128 {\n  value\n}", "f(f32x4_splat(1.5))",
      ),
      "unsupported intrinsic '" + intrinsic + "'",
    )
  }
}
