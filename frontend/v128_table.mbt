///|
/// Signature table for the `%v128.*` SIMD intrinsics supported by
/// the subset (#436's 17 names, the #491 batch-1 integer core
/// family, the #491 batch-2 saturation/float family, the #491
/// batch-3 memory family, the #491 batch-4
/// cross-width family, and the #491 batch-5 i8x16
/// index/counting family: 261 names total — 106 batch-1 +
/// 80 batch-2 + 21 batch-3 + 47 batch-4 + 4 batch-5 + the 3
/// #436 memory names
/// `v128_load` / `v128_load_i16x8` / `v128_store_i16x8`).
///
/// The three consumers (`is_v128_intrinsic` / `intrinsic_return_type`
/// in `ast.mbt`, the `SV128` branch in `typecheck.mbt`, and
/// `lower_v128` in `lower.mbt`) all dispatch through this table so a
/// new name is registered in exactly one place: lane prefix x
/// suffix -> lane width / lane count, argument kinds, return kind,
/// and a template key for lowering.
///
/// Lane prefix mapping (core `simd/*.mbt` declarations, pinned
/// `c08494f`): `i8x16` = 8-bit x 16, `i16x8` = 16-bit x 8,
/// `i32x4` = 32-bit x 4, `i64x2` = 64-bit x 2; `v128` is whole-word
/// (no lane). `v128_const_*` consts are keyed by their lane prefix
/// (`i8x16` / `i16x8` / `i32x4` / `i64x2` / `f32x4` / `f64x2`).
///
/// Argument kinds are the resolved parameter types, not the source
/// spelling: core's `Int32` is `Int` (`ResInt`), `UInt32` is `UInt`
/// (`ResUInt`), `UInt64` is `ResUInt64`, `Byte` is `ResByte`,
/// `UInt16` is `ResUInt16`, `Float` is `ResFloat`, `Double` is
/// `ResDouble`. The `Int32`/`UInt32` spellings are aliases of
/// `Int`/`UInt` in core and resolve to the same `Ty`/`ResTy`, so
/// accepting the declaration signature here is exact, not a
/// loosening: a `UInt` argument is not interchangeable with `Int`
/// (`res_eq` keeps them distinct).
///
/// `ParamLoadI16x8` marks the overloaded first parameter of
/// `v128_load_i16x8` (`String` or `FixedArray[UInt16]`,
/// distinguished by argument type at typecheck).
priv enum V128ArgKind {
  V128
  Int32
  Byte
  UInt16
  UInt
  UInt64
  Float
  Double
  FixedArrayByte
  FixedArrayUInt16
  ParamLoadI16x8
}

///|
/// Return kinds of a supported `%v128.*` intrinsic.
priv enum V128RetKind {
  V128
  Bool
  Int32
  UInt
  UInt64
  Float
  Double
  Unit
}

///|
/// One row of the `%v128.*` signature table.
priv struct V128Spec {
  /// Lane prefix (`"i8x16"`, `"i16x8"`, `"i32x4"`, `"i64x2"`,
  /// `"f32x4"`, `"f64x2"` or `"v128"` for whole-word ops).
  lane : String
  /// Lane width in bits (0 for whole-word `v128` ops).
  lane_bits : Int32
  /// Number of lanes (1 for whole-word `v128` ops).
  lane_count : Int32
  /// Argument kinds, in declaration order.
  args : Array[V128ArgKind]
  /// Return kind.
  ret : V128RetKind
  /// Lowering template key (see `lower_v128`).
  template : String
}

///|
/// Lane geometry for a lane prefix. `None` for whole-word `v128`
/// ops and unknown prefixes.
fn v128_lane_shape(prefix : String) -> (Int32, Int32)? {
  match prefix {
    "i8x16" => Some((8, 16))
    "i16x8" => Some((16, 8))
    "i32x4" => Some((32, 4))
    "i64x2" => Some((64, 2))
    "f32x4" => Some((32, 4))
    "f64x2" => Some((64, 2))
    _ => None
  }
}

///|
/// Build the spec for a lane-family name (`%v128.<lane>_<suffix>`)
/// from the suffix alone. Returns `None` when the suffix is not part
/// of batch 0/1/2/5 (extend, narrow, dot, float<->int cross-width
/// conversions, ... stay unsupported).
fn v128_lane_spec(lane : String, suffix : String) -> V128Spec? {
  let shape = match v128_lane_shape(lane) {
    Some(shape) => shape
    None => return None
  }
  let (lane_bits, lane_count) = shape
  let is_int = lane == "i8x16" ||
    lane == "i16x8" ||
    lane == "i32x4" ||
    lane == "i64x2"
  let is_float = lane == "f32x4" || lane == "f64x2"
  let is_64 = lane_bits == 64
  let splat_arg = match lane {
    "i8x16" => Byte
    "i16x8" => UInt16
    "i32x4" => UInt
    "i64x2" => UInt64
    "f32x4" => Float
    "f64x2" => Double
    _ => return None
  }
  let extract_ret = if is_float {
    if is_64 {
      V128RetKind::Double
    } else {
      V128RetKind::Float
    }
  } else if is_64 {
    V128RetKind::UInt64
  } else {
    V128RetKind::UInt
  }
  match suffix {
    "add" | "sub" | "mul" =>
      if is_float {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      } else if !is_int || (lane == "i8x16" && suffix == "mul") {
        None
      } else {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      }
    "div" =>
      if is_float {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "neg" | "abs" =>
      if is_float || is_int {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "eq" | "ne" =>
      if is_float || is_int {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "lt" | "le" | "gt" | "ge" =>
      if is_float {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "lt_s" | "le_s" | "gt_s" | "ge_s" | "lt_u" | "le_u" | "gt_u" | "ge_u" =>
      // i64x2 is signed-only in core's declarations.
      if !is_int || (is_64 && suffix.has_suffix("_u")) {
        None
      } else {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      }
    "splat" =>
      Some({
        lane,
        lane_bits,
        lane_count,
        args: [splat_arg],
        ret: V128,
        template: "splat",
      })
    "extract_lane" =>
      if lane == "i32x4" || lane == "i64x2" || is_float {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, Int32],
          ret: extract_ret,
          template: "extract_lane",
        })
      } else {
        None
      }
    "extract_lane_s" | "extract_lane_u" =>
      if lane == "i8x16" || lane == "i16x8" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, Int32],
          ret: UInt,
          template: suffix,
        })
      } else {
        None
      }
    "replace_lane" =>
      if is_float {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, if is_64 { Double } else { Float }, Int32],
          ret: V128,
          template: "replace_lane",
        })
      } else if is_int {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, if is_64 { UInt64 } else { UInt }, Int32],
          ret: V128,
          template: "replace_lane",
        })
      } else {
        None
      }
    "shl" | "shr_s" | "shr_u" =>
      if !is_int {
        None
      } else {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, Int32],
          ret: V128,
          template: suffix,
        })
      }
    "all_true" =>
      if !is_int {
        None
      } else {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128],
          ret: Bool,
          template: "all_true",
        })
      }
    "bitmask" =>
      if !is_int {
        None
      } else {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128],
          ret: Int32,
          template: "bitmask",
        })
      }
    "relaxed_laneselect" =>
      if !is_int {
        None
      } else {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128, V128],
          ret: V128,
          template: "relaxed_laneselect",
        })
      }
    // Batch 5: i8x16 index / counting. `shuffle` takes 16 Int32
    // lane indices (18 params total); `swizzle` / `relaxed_swizzle`
    // take a `V128` of index bytes; `popcnt` counts set bits per
    // byte lane. All four are i8x16-only in core.
    "shuffle" =>
      if lane != "i8x16" {
        None
      } else {
        let args : Array[V128ArgKind] = [V128, V128]
        for _ in 0..<16 {
          args.push(Int32)
        }
        Some({
          lane,
          lane_bits,
          lane_count,
          args,
          ret: V128,
          template: "shuffle",
        })
      }
    "swizzle" | "relaxed_swizzle" =>
      if lane != "i8x16" {
        None
      } else {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      }
    "popcnt" =>
      if lane != "i8x16" {
        None
      } else {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128],
          ret: V128,
          template: "popcnt",
        })
      }
    // Batch 2: integer saturation / averaging / min-max.
    "add_sat_s" | "add_sat_u" | "sub_sat_s" | "sub_sat_u" =>
      if !is_int || lane == "i32x4" || lane == "i64x2" {
        None
      } else {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      }
    "avgr_u" =>
      if !is_int || lane == "i32x4" || lane == "i64x2" {
        None
      } else {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: "avgr_u",
        })
      }
    "min_s" | "min_u" | "max_s" | "max_u" =>
      if !is_int || lane == "i64x2" {
        None
      } else {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      }
    "q15mulr_sat_s" | "relaxed_q15mulr_s" =>
      if lane == "i16x8" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    // Batch 2: float min/max family (add/sub/mul/div, neg/abs,
    // eq/ne/lt/le/gt/ge are handled by the shared arms above).
    "min" | "max" | "pmin" | "pmax" =>
      if is_float {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "sqrt" | "ceil" | "floor" | "nearest" | "trunc" =>
      if is_float {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "relaxed_min" | "relaxed_max" =>
      if is_float {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "relaxed_madd" | "relaxed_nmadd" =>
      if is_float {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128, V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    // Batch 4: cross-width moves. Extend / extmul / extadd
    // widen a half of a narrower source into this lane; narrow
    // packs two wider vectors into this lane. The template key
    // carries the source lane so `lower_v128_cross` can decode
    // (source width, target width, signed, half). Core declares
    // only the three widening steps below; there is no
    // i8x16<->i32x4 or i16x8<->i64x2 step.
    "extend_low_i8x16_s"
    | "extend_low_i8x16_u"
    | "extend_high_i8x16_s"
    | "extend_high_i8x16_u"
    | "extmul_low_i8x16_s"
    | "extmul_low_i8x16_u"
    | "extmul_high_i8x16_s"
    | "extmul_high_i8x16_u"
    | "extadd_pairwise_i8x16_s"
    | "extadd_pairwise_i8x16_u" =>
      if lane == "i16x8" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: if suffix.has_prefix("extmul") {
            [V128, V128]
          } else {
            [V128]
          },
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "extend_low_i16x8_s"
    | "extend_low_i16x8_u"
    | "extend_high_i16x8_s"
    | "extend_high_i16x8_u"
    | "extmul_low_i16x8_s"
    | "extmul_low_i16x8_u"
    | "extmul_high_i16x8_s"
    | "extmul_high_i16x8_u"
    | "extadd_pairwise_i16x8_s"
    | "extadd_pairwise_i16x8_u" =>
      if lane == "i32x4" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: if suffix.has_prefix("extmul") {
            [V128, V128]
          } else {
            [V128]
          },
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "extend_low_i32x4_s"
    | "extend_low_i32x4_u"
    | "extend_high_i32x4_s"
    | "extend_high_i32x4_u"
    | "extmul_low_i32x4_s"
    | "extmul_low_i32x4_u"
    | "extmul_high_i32x4_s"
    | "extmul_high_i32x4_u" =>
      if lane == "i64x2" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: if suffix.has_prefix("extmul") {
            [V128, V128]
          } else {
            [V128]
          },
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    // Batch 4: narrow packs two wider vectors into this lane
    // (first operand in the low half, second in the high half).
    "narrow_i16x8_s" | "narrow_i16x8_u" =>
      if lane == "i8x16" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "narrow_i32x4_s" | "narrow_i32x4_u" =>
      if lane == "i16x8" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    // Batch 4: dot products over sign-extended pairs.
    // `relaxed_dot_add_s_i16x8` accumulates the pairwise
    // i16x8 dot into the i32x4 accumulator (third argument,
    // core's `i32x4_relaxed_dot_i8x16_i7x16_add_s`).
    "dot_i16x8_s" =>
      if lane == "i32x4" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "relaxed_dot_s_i8x16" =>
      if lane == "i16x8" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "relaxed_dot_add_s_i16x8" =>
      if lane == "i32x4" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128, V128, V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    // Batch 4: float <-> int conversion and truncation. The
    // `relaxed_trunc_*` names delegate to the `trunc_sat_*`
    // helpers in pinned core, so they share the saturating
    // (NaN -> 0) behaviour; `lower_v128_cross` documents the
    // choice.
    "trunc_sat_f32x4_s"
    | "trunc_sat_f32x4_u"
    | "relaxed_trunc_f32x4_s"
    | "relaxed_trunc_f32x4_u" =>
      if lane == "i32x4" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "trunc_sat_f64x2_s_zero"
    | "trunc_sat_f64x2_u_zero"
    | "relaxed_trunc_f64x2_s_zero"
    | "relaxed_trunc_f64x2_u_zero" =>
      if lane == "i32x4" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "convert_i32x4_s" | "convert_i32x4_u" =>
      if lane == "f32x4" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "demote_f64x2_zero" =>
      if lane == "f32x4" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "convert_low_i32x4_s" | "convert_low_i32x4_u" =>
      if lane == "f64x2" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    "promote_low_f32x4" =>
      if lane == "f64x2" {
        Some({
          lane,
          lane_bits,
          lane_count,
          args: [V128],
          ret: V128,
          template: suffix,
        })
      } else {
        None
      }
    _ => None
  }
}

///|
/// Build the spec for a whole-word `%v128.<op>` name.
fn v128_word_spec(op : String) -> V128Spec? {
  match op {
    "and" | "or" | "xor" | "andnot" =>
      Some({
        lane: "v128",
        lane_bits: 0,
        lane_count: 1,
        args: [V128, V128],
        ret: V128,
        template: op,
      })
    "bitselect" =>
      Some({
        lane: "v128",
        lane_bits: 0,
        lane_count: 1,
        args: [V128, V128, V128],
        ret: V128,
        template: "bitselect",
      })
    "not" =>
      Some({
        lane: "v128",
        lane_bits: 0,
        lane_count: 1,
        args: [V128],
        ret: V128,
        template: "not",
      })
    "any_true" =>
      Some({
        lane: "v128",
        lane_bits: 0,
        lane_count: 1,
        args: [V128],
        ret: Bool,
        template: "any_true",
      })
    "load" =>
      Some({
        lane: "v128",
        lane_bits: 0,
        lane_count: 1,
        args: [FixedArrayByte, Int32],
        ret: V128,
        template: "load",
      })
    "load_i16x8" =>
      Some({
        lane: "v128",
        lane_bits: 0,
        lane_count: 1,
        args: [ParamLoadI16x8, Int32],
        ret: V128,
        template: "load_i16x8",
      })
    "store_i16x8" =>
      Some({
        lane: "v128",
        lane_bits: 0,
        lane_count: 1,
        args: [FixedArrayUInt16, Int32, V128],
        ret: Unit,
        template: "store_i16x8",
      })
    // Batch 3: memory family over `FixedArray[Byte]`. Loads take
    // `bytes` and a byte `offset`; `*_lane` loads/stores also take
    // the destination `value` (loads) and a `lane` index, and
    // stores return `Unit`. Template keys carry the lane width
    // (8/16/32/64) and the access kind for `lower_v128_memory`.
    "load8_splat"
    | "load16_splat"
    | "load32_splat"
    | "load64_splat"
    | "load8x8_s"
    | "load8x8_u"
    | "load16x4_s"
    | "load16x4_u"
    | "load32x2_s"
    | "load32x2_u"
    | "load32_zero"
    | "load64_zero" =>
      Some({
        lane: "v128",
        lane_bits: 0,
        lane_count: 1,
        args: [FixedArrayByte, Int32],
        ret: V128,
        template: op,
      })
    "load8_lane" | "load16_lane" | "load32_lane" | "load64_lane" =>
      Some({
        lane: "v128",
        lane_bits: 0,
        lane_count: 1,
        args: [FixedArrayByte, Int32, V128, Int32],
        ret: V128,
        template: op,
      })
    "store" =>
      Some({
        lane: "v128",
        lane_bits: 0,
        lane_count: 1,
        args: [FixedArrayByte, Int32, V128],
        ret: Unit,
        template: "store",
      })
    "store8_lane" | "store16_lane" | "store32_lane" | "store64_lane" =>
      Some({
        lane: "v128",
        lane_bits: 0,
        lane_count: 1,
        args: [FixedArrayByte, Int32, V128, Int32],
        ret: Unit,
        template: op,
      })
    _ => None
  }
}

///|
/// Build the spec for a `%v128.v128_const_<lane>` constructor.
fn v128_const_spec(lane : String) -> V128Spec? {
  let shape = match v128_lane_shape(lane) {
    Some(shape) => shape
    None => return None
  }
  let (lane_bits, lane_count) = shape
  let arg = match lane {
    "i8x16" => Byte
    "i16x8" => UInt16
    "i32x4" => UInt
    "i64x2" => UInt64
    "f32x4" => Float
    "f64x2" => Double
    _ => return None
  }
  let args : Array[V128ArgKind] = []
  for _ in 0..<lane_count {
    args.push(arg)
  }
  Some({ lane, lane_bits, lane_count, args, ret: V128, template: "const", })
}

///|
/// Look up the signature-table entry for a `%v128.*` intrinsic
/// name. Returns `None` for names outside the supported set
/// (unknown names, non-`%v128.` names).
fn v128_spec(intrinsic : String) -> V128Spec? {
  if !intrinsic.has_prefix("%v128.") {
    return None
  }
  let rest = intrinsic[6:].to_owned()
  // `%v128.v128_const_<lane>`
  if rest.has_prefix("v128_const_") {
    return v128_const_spec(rest[11:].to_owned())
  }
  // `%v128.v128_<op>`
  if rest.has_prefix("v128_") {
    return v128_word_spec(rest[5:].to_owned())
  }
  // `%v128.<lane>_<suffix>`
  for prefix in ["i8x16", "i16x8", "i32x4", "i64x2", "f32x4", "f64x2"] {
    if rest.has_prefix(prefix + "_") {
      return v128_lane_spec(prefix, rest[prefix.length() + 1:].to_owned())
    }
  }
  None
}

///|
/// Whether `intrinsic` is one of the supported `%v128.*` SIMD
/// names: the 17 #436 names, the 92 batch-1 names, the 80
/// batch-2 names, the 21 batch-3 names, the 47 batch-4
/// names and the 4 batch-5 names (261 total). Defined in
/// `ast.mbt` next to the intrinsic
/// dispatch; the signature lookup itself lives here.

///|
/// The `Ty` corresponding to a `V128RetKind`.
fn v128_ret_ty(ret : V128RetKind) -> Ty {
  match ret {
    V128 => TyV128
    Bool => TyBool
    Int32 => TyInt
    UInt => TyUInt
    UInt64 => TyUInt64
    Float => TyFloat
    Double => TyDouble
    Unit => TyUnit
  }
}

///|
/// The `ResTy` corresponding to a `V128RetKind`.
fn v128_ret_res(ret : V128RetKind) -> ResTy {
  match ret {
    V128 => ResV128
    Bool => ResBool
    Int32 => ResInt
    UInt => ResUInt
    UInt64 => ResUInt64
    Float => ResFloat
    Double => ResDouble
    Unit => ResUnit
  }
}

///|
/// The `ResTy` corresponding to a `V128ArgKind` (except
/// `ParamLoadI16x8`, which is overloaded and handled specially).
fn v128_arg_res(kind : V128ArgKind) -> ResTy {
  match kind {
    V128 => ResV128
    Int32 => ResInt
    Byte => ResByte
    UInt16 => ResUInt16
    UInt => ResUInt
    UInt64 => ResUInt64
    Float => ResFloat
    Double => ResDouble
    FixedArrayByte => ResFixedArray(ResByte)
    FixedArrayUInt16 => ResFixedArray(ResUInt16)
    ParamLoadI16x8 => ResString
  }
}
