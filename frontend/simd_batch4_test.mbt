///|
/// Batch-4 (#491) `%v128.*` cross-width intrinsics: extend /
/// extmul / extadd_pairwise / narrow / dot products / float<->
/// int convert and saturating trunc. The signature table drives
/// `is_v128_intrinsic` / return types / typecheck / lowering, so
/// these tests assert that each of the 47 new names extracts,
/// typechecks against its declaration signature and lowers to
/// scalar word operations (no vector instructions). Executable
/// boundary semantics (sign vs zero extension, narrow saturation,
/// NaN -> 0, dot products with negative lanes, promote/demote
/// round trips, extmul/extadd pairing) are covered by the moonc
/// differential in `frontend/moonc_simd_batch4/`; here the IR
/// shape pins the per-name dispatch and argument validation.

///|
/// Splats for building `V128` fixtures of each lane family.
fn batch4_splats() -> String {
  "#intrinsic(\"%v128.i8x16_splat\")\nfn i8x16_splat(value : Byte) -> V128 {\n  0\n}\n" +
  "#intrinsic(\"%v128.i16x8_splat\")\nfn i16x8_splat(value : UInt16) -> V128 {\n  0\n}\n" +
  "#intrinsic(\"%v128.i32x4_splat\")\nfn i32x4_splat(value : UInt) -> V128 {\n  0\n}\n" +
  "#intrinsic(\"%v128.f32x4_splat\")\nfn f32x4_splat(value : Float) -> V128 {\n  0.0F\n}\n" +
  "#intrinsic(\"%v128.f64x2_splat\")\nfn f64x2_splat(value : Double) -> V128 {\n  0.0\n}\n"
}

///|
test "batch4 extend intrinsics extract and lower" {
  for
    (intrinsic, call) in [
      ("%v128.i16x8_extend_low_i8x16_s", "f(i8x16_splat(b'1'))"),
      ("%v128.i16x8_extend_low_i8x16_u", "f(i8x16_splat(b'1'))"),
      ("%v128.i16x8_extend_high_i8x16_s", "f(i8x16_splat(b'1'))"),
      ("%v128.i16x8_extend_high_i8x16_u", "f(i8x16_splat(b'1'))"),
      ("%v128.i32x4_extend_low_i16x8_s", "f(i16x8_splat(1))"),
      ("%v128.i32x4_extend_low_i16x8_u", "f(i16x8_splat(1))"),
      ("%v128.i32x4_extend_high_i16x8_s", "f(i16x8_splat(1))"),
      ("%v128.i32x4_extend_high_i16x8_u", "f(i16x8_splat(1))"),
      ("%v128.i64x2_extend_low_i32x4_s", "f(i32x4_splat(1U))"),
      ("%v128.i64x2_extend_low_i32x4_u", "f(i32x4_splat(1U))"),
      ("%v128.i64x2_extend_high_i32x4_s", "f(i32x4_splat(1U))"),
      ("%v128.i64x2_extend_high_i32x4_u", "f(i32x4_splat(1U))"),
    ] {
    let _ = ir_of(
      batch4_splats() +
      batch1_decl(intrinsic, "fn f(value : V128) -> V128 {\n  value\n}", call),
    )
  }
  // Signed 8-bit extension uses the `sign_extend_lane` idiom
  // (`value - 2 * sign_bit`); unsigned extension does not.
  let ir_s = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.i16x8_extend_low_i8x16_s", "fn f(value : V128) -> V128 {\n  value\n}",
      "f(i8x16_splat(b'1'))",
    ),
  )
  assert_has(ir_s, "mul")
  assert_has(ir_s, "sub")
  let ir_u = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.i16x8_extend_low_i8x16_u", "fn f(value : V128) -> V128 {\n  value\n}",
      "f(i8x16_splat(b'1'))",
    ),
  )
  assert_has(ir_u, "call ptr @mb_regular_make_raw")
}

///|
test "batch4 extmul and extadd_pairwise intrinsics extract and lower" {
  for
    (intrinsic, call) in [
      (
        "%v128.i16x8_extmul_low_i8x16_s", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
      ),
      (
        "%v128.i16x8_extmul_low_i8x16_u", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
      ),
      (
        "%v128.i16x8_extmul_high_i8x16_s", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
      ),
      (
        "%v128.i16x8_extmul_high_i8x16_u", "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
      ),
      ("%v128.i32x4_extmul_low_i16x8_s", "f(i16x8_splat(1), i16x8_splat(2))"),
      ("%v128.i32x4_extmul_low_i16x8_u", "f(i16x8_splat(1), i16x8_splat(2))"),
      ("%v128.i32x4_extmul_high_i16x8_s", "f(i16x8_splat(1), i16x8_splat(2))"),
      ("%v128.i32x4_extmul_high_i16x8_u", "f(i16x8_splat(1), i16x8_splat(2))"),
      ("%v128.i64x2_extmul_low_i32x4_s", "f(i32x4_splat(1U), i32x4_splat(2U))"),
      ("%v128.i64x2_extmul_low_i32x4_u", "f(i32x4_splat(1U), i32x4_splat(2U))"),
      ("%v128.i64x2_extmul_high_i32x4_s", "f(i32x4_splat(1U), i32x4_splat(2U))"),
      ("%v128.i64x2_extmul_high_i32x4_u", "f(i32x4_splat(1U), i32x4_splat(2U))"),
      ("%v128.i16x8_extadd_pairwise_i8x16_s", "f(i8x16_splat(b'1'))"),
      ("%v128.i16x8_extadd_pairwise_i8x16_u", "f(i8x16_splat(b'1'))"),
      ("%v128.i32x4_extadd_pairwise_i16x8_s", "f(i16x8_splat(1))"),
      ("%v128.i32x4_extadd_pairwise_i16x8_u", "f(i16x8_splat(1))"),
    ] {
    let decl = if intrinsic.contains("extmul".to_string_view()) {
      "fn f(value : V128, other : V128) -> V128 {\n  value\n}"
    } else {
      "fn f(value : V128) -> V128 {\n  value\n}"
    }
    let _ = ir_of(batch4_splats() + batch1_decl(intrinsic, decl, call))
  }
  // extmul multiplies the extended operands; extadd_pairwise
  // adds adjacent extended pairs.
  let ir_mul = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.i16x8_extmul_low_i8x16_s", "fn f(value : V128, other : V128) -> V128 {\n  value\n}",
      "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
    ),
  )
  assert_has(ir_mul, "mul")
  let ir_add = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.i32x4_extadd_pairwise_i16x8_s", "fn f(value : V128) -> V128 {\n  value\n}",
      "f(i16x8_splat(1))",
    ),
  )
  assert_has(ir_add, "add")
}

///|
test "batch4 narrow intrinsics extract and saturate" {
  for
    (intrinsic, call) in [
      ("%v128.i8x16_narrow_i16x8_s", "f(i16x8_splat(1), i16x8_splat(2))"),
      ("%v128.i8x16_narrow_i16x8_u", "f(i16x8_splat(1), i16x8_splat(2))"),
      ("%v128.i16x8_narrow_i32x4_s", "f(i32x4_splat(1U), i32x4_splat(2U))"),
      ("%v128.i16x8_narrow_i32x4_u", "f(i32x4_splat(1U), i32x4_splat(2U))"),
    ] {
    let _ = ir_of(
      batch4_splats() +
      batch1_decl(
        intrinsic, "fn f(value : V128, other : V128) -> V128 {\n  value\n}", call,
      ),
    )
  }
  // Signed narrowing clamps at the target lane min/max; unsigned
  // narrowing clamps at the target maximum (and maps negatives
  // to 0) — core's `narrow_*_u` helpers saturate, not wrap.
  let ir_s8 = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.i8x16_narrow_i16x8_s", "fn f(value : V128, other : V128) -> V128 {\n  value\n}",
      "f(i16x8_splat(1), i16x8_splat(2))",
    ),
  )
  assert_has(ir_s8, "127")
  assert_has(ir_s8, "-128")
  let ir_u8 = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.i8x16_narrow_i16x8_u", "fn f(value : V128, other : V128) -> V128 {\n  value\n}",
      "f(i16x8_splat(1), i16x8_splat(2))",
    ),
  )
  assert_has(ir_u8, "255")
  let ir_s16 = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.i16x8_narrow_i32x4_s", "fn f(value : V128, other : V128) -> V128 {\n  value\n}",
      "f(i32x4_splat(1U), i32x4_splat(2U))",
    ),
  )
  assert_has(ir_s16, "32767")
  assert_has(ir_s16, "-32768")
}

///|
test "batch4 dot intrinsics extract and lower" {
  let _ = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.i32x4_dot_i16x8_s", "fn f(value : V128, other : V128) -> V128 {\n  value\n}",
      "f(i16x8_splat(1), i16x8_splat(2))",
    ),
  )
  let _ = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.i16x8_relaxed_dot_s_i8x16", "fn f(value : V128, other : V128) -> V128 {\n  value\n}",
      "f(i8x16_splat(b'1'), i8x16_splat(b'2'))",
    ),
  )
  // The relaxed dot-add takes the accumulator as a third V128.
  let ir_add = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.i32x4_relaxed_dot_add_s_i16x8", "fn f(value : V128, other : V128, accumulator : V128) -> V128 {\n  value\n}",
      "f(i8x16_splat(b'1'), i8x16_splat(b'2'), i32x4_splat(3U))",
    ),
  )
  assert_has(ir_add, "mul")
  assert_has(ir_add, "add")
}

///|
test "batch4 trunc_sat and relaxed_trunc intrinsics extract and saturate" {
  for
    (intrinsic, call) in [
      ("%v128.i32x4_trunc_sat_f32x4_s", "f(f32x4_splat(1.0F))"),
      ("%v128.i32x4_trunc_sat_f32x4_u", "f(f32x4_splat(1.0F))"),
      ("%v128.i32x4_relaxed_trunc_f32x4_s", "f(f32x4_splat(1.0F))"),
      ("%v128.i32x4_relaxed_trunc_f32x4_u", "f(f32x4_splat(1.0F))"),
      ("%v128.i32x4_trunc_sat_f64x2_s_zero", "f(f64x2_splat(1.0))"),
      ("%v128.i32x4_trunc_sat_f64x2_u_zero", "f(f64x2_splat(1.0))"),
      ("%v128.i32x4_relaxed_trunc_f64x2_s_zero", "f(f64x2_splat(1.0))"),
      ("%v128.i32x4_relaxed_trunc_f64x2_u_zero", "f(f64x2_splat(1.0))"),
    ] {
    let _ = ir_of(
      batch4_splats() +
      batch1_decl(intrinsic, "fn f(value : V128) -> V128 {\n  value\n}", call),
    )
  }
  // Signed trunc goes through `fptosi` under a NaN / range
  // branch guard; unsigned through `fptoui`. Relaxed trunc uses
  // the same saturating path (pinned core delegates to
  // `trunc_sat_*`).
  let ir_s = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.i32x4_trunc_sat_f32x4_s", "fn f(value : V128) -> V128 {\n  value\n}",
      "f(f32x4_splat(1.0F))",
    ),
  )
  assert_has(ir_s, "fptosi")
  let ir_u = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.i32x4_trunc_sat_f32x4_u", "fn f(value : V128) -> V128 {\n  value\n}",
      "f(f32x4_splat(1.0F))",
    ),
  )
  assert_has(ir_u, "fptoui")
  let ir_relaxed = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.i32x4_relaxed_trunc_f32x4_s", "fn f(value : V128) -> V128 {\n  value\n}",
      "f(f32x4_splat(1.0F))",
    ),
  )
  assert_has(ir_relaxed, "fptosi")
}

///|
test "batch4 convert, promote and demote intrinsics extract and lower" {
  for
    (intrinsic, call) in [
      ("%v128.f32x4_convert_i32x4_s", "f(i32x4_splat(1U))"),
      ("%v128.f32x4_convert_i32x4_u", "f(i32x4_splat(1U))"),
      ("%v128.f32x4_demote_f64x2_zero", "f(f64x2_splat(1.0))"),
      ("%v128.f64x2_convert_low_i32x4_s", "f(i32x4_splat(1U))"),
      ("%v128.f64x2_convert_low_i32x4_u", "f(i32x4_splat(1U))"),
      ("%v128.f64x2_promote_low_f32x4", "f(f32x4_splat(1.0F))"),
    ] {
    let _ = ir_of(
      batch4_splats() +
      batch1_decl(intrinsic, "fn f(value : V128) -> V128 {\n  value\n}", call),
    )
  }
  // Signed conversion is a plain `sitofp`; unsigned conversion
  // uses the exact hi/lo-16 split (still `sitofp`, no `uitofp`
  // — the RISC-V backend has no `UIToFP` translation).
  let ir_s = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.f32x4_convert_i32x4_s", "fn f(value : V128) -> V128 {\n  value\n}",
      "f(i32x4_splat(1U))",
    ),
  )
  assert_has(ir_s, "sitofp")
  assert_not_has(ir_s, "uitofp")
  let ir_u = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.f64x2_convert_low_i32x4_u", "fn f(value : V128) -> V128 {\n  value\n}",
      "f(i32x4_splat(1U))",
    ),
  )
  assert_has(ir_u, "sitofp")
  assert_not_has(ir_u, "uitofp")
  // promote is `fpext`, demote is `fptrunc`.
  let ir_promote = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.f64x2_promote_low_f32x4", "fn f(value : V128) -> V128 {\n  value\n}",
      "f(f32x4_splat(1.0F))",
    ),
  )
  assert_has(ir_promote, "fpext")
  let ir_demote = ir_of(
    batch4_splats() +
    batch1_decl(
      "%v128.f32x4_demote_f64x2_zero", "fn f(value : V128) -> V128 {\n  value\n}",
      "f(f64x2_splat(1.0))",
    ),
  )
  assert_has(ir_demote, "fptrunc")
}

///|
test "batch4 wrong-lane and unknown cross-width names are rejected" {
  // Core declares no two-step widenings and no i64x2 narrow.
  for
    (intrinsic, decl, call) in [
      (
        "%v128.i32x4_extend_low_i8x16_s", "fn f(value : V128) -> V128 {\n  value\n}",
        "f(i8x16_splat(b'1'))",
      ),
      (
        "%v128.i16x8_extend_low_i32x4_s", "fn f(value : V128) -> V128 {\n  value\n}",
        "f(i32x4_splat(1U))",
      ),
      (
        "%v128.i64x2_narrow_i32x4_s", "fn f(value : V128, other : V128) -> V128 {\n  value\n}",
        "f(i32x4_splat(1U), i32x4_splat(2U))",
      ),
      (
        "%v128.f64x2_convert_i32x4_s", "fn f(value : V128) -> V128 {\n  value\n}",
        "f(i32x4_splat(1U))",
      ),
      (
        "%v128.i32x4_trunc_sat_f32x4_s_zero", "fn f(value : V128) -> V128 {\n  value\n}",
        "f(f32x4_splat(1.0F))",
      ),
    ] {
    expect_failure(
      batch4_splats() + batch1_decl(intrinsic, decl, call),
      "unsupported intrinsic '" + intrinsic + "'",
    )
  }
}
