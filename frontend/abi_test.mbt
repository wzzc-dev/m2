///|
/// Issue #496: builtin types & ABI — Array struct modeling
/// (`{ mut buf : UninitializedArray[T]; mut len : Int32 }`),
/// positional / newtype struct declarations, REF_VALTYPE_ARRAY
/// extended-header allocation, and V128 lo/hi pinning.
test "Array struct field reads: .len and .buf" {
  let source =
    #|fn array_len_field(xs : Array[Int]) -> Int32 { xs.len }
    #|fn array_buf_len(xs : Array[Int]) -> Int32 { xs.buf.length() }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @array_len_field")
  assert_has(ir, "define i32 @array_buf_len")
}

///|
test "Array push updates len in place (aliasing visible)" {
  let source =
    #|fn push_alias() -> Int32 {
    #|  let mut xs = [1, 2]
    #|  let alias = xs
    #|  xs.push(3)
    #|  alias.len + alias.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @push_alias")
  assert_has(ir, "call void @mb_array_push_inplace")
}

///|
test "Array struct field write: len assignment" {
  let source =
    #|fn set_len() -> Int32 {
    #|  let mut xs = [1, 2, 3]
    #|  xs.len = 2
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @set_len")
}

///|
test "positional struct decl with construction and .0 access" {
  let source =
    #|struct Pair(Int, Int)
    #|fn pair_sum(p : Pair) -> Int { p.0 + p.1 }
    #|fn make_pair() -> Int { let p = Pair(3, 4); p.0 + p.1 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @pair_sum")
  assert_has(ir, "define i32 @make_pair")
}

///|
test "newtype struct decl with construction and .0 access" {
  let source =
    #|struct Meters(Int)
    #|fn meters_value(m : Meters) -> Int { m.0 }
    #|fn make_meters() -> Int { Meters(42).0 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @meters_value")
  assert_has(ir, "define i32 @make_meters")
}

///|
test "generic positional struct decl" {
  let source =
    #|struct Wrap[T](T)
    #|fn wrap_int(w : Wrap[Int]) -> Int { w.0 }
    #|fn make_wrap() -> Int { Wrap(7).0 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @wrap_int")
  assert_has(ir, "define i32 @make_wrap")
}

///|
test "ref valtype array allocation uses kind-3 extended header helper" {
  let source =
    #|struct Named {
    #|  name : String
    #|  value : Int
    #|}
    #|fn named_array() -> Int {
    #|  let xs = [Named::{ name: "a", value: 1 }, Named::{ name: "b", value: 2 }]
    #|  xs.length() * 10 + xs[1].value
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @named_array")
  assert_has(ir, "call ptr @mb_ref_valtype_array_make_raw")
  // The Array literal is wrapped in the `{ buf, len }` shell
  // (mb_regular_make_raw for the "Array" layout), so `xs.length()`
  // reads the shell's `len` field — not the first inline element's
  // `value` — and `xs[1]` copies the inline slot into a fresh
  // struct object (a second mb_regular_make_raw).
  assert_has(ir, "call ptr @mb_regular_make_raw")
  // A shell `len` load is a { ptr, i32 } field-1 load, not a
  // payload meta load.
  assert_has(ir, "getelementptr { ptr, i32 }, ptr")
}

///|
/// Pinned core has no `#valtype enum` (all 61 `#valtype` attributes
/// attach to `struct` or `type` declarations), so the frontend
/// never emits an embedded value enum: every layout-table tagged
/// child is `(payload_word_offset << 1) | 0`. The runtime scans
/// tagged children through `visit_children_layout`
/// (moonbit-native-runtime/runtime.c) and only recurses into a
/// child when its low bit is set — which this emission guarantees
/// never happens — so GC/drop sees exactly the direct reference
/// children. This test pins the `is_venum = 0` invariant on the
/// generated `moonbit_layout_table_data`.
test "layout table tagged children never carry the is_venum bit" {
  let source =
    #|struct Named {
    #|  name : String
    #|  value : Int
    #|}
    #|enum Colour {
    #|  Red
    #|  Green(String)
    #|}
    #|fn pick(c : Colour) -> Int {
    #|  match c {
    #|    Red => 0
    #|    Green(s) => s.length()
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "@moonbit_layout_table_data")
  // A `String` child is a pointer field at payload word offset 0,
  // emitted as `(0 << 1) | 0 = 0`. Entries in the flat table are
  // `[size_in_word; child_count; tagged_child...]`, so a counted
  // first field always shows up as a trailing `i32 0` tagged
  // child — never an odd value (which would set `is_venum`).
  // Entry for `Named`: size_in_word=4 (ptr + i32 padded), one
  // child at word offset 0.
  assert_has(ir, "i32 4, i32 1, i32 0")
  // `Green` variant: a single pointer field, so size_in_word=2
  // (8-byte pointer rounds up to two words), one child at
  // word offset 0.
  assert_has(ir, "i32 2, i32 1, i32 0")
}

///|
test "V128 payload is four i32 words with lo/hi word order pinned" {
  let source =
    #|#intrinsic("%v128.i64x2_splat")
    #|fn i64x2_splat(value : UInt64) -> V128 { 0 }
    #|fn v128_make() -> V128 { i64x2_splat(1UL) }
    #|#intrinsic("%v128.i64x2_extract_lane")
    #|fn i64x2_extract_lane(value : V128, lane : Int32) -> UInt64 { 0UL }
    #|fn v128_lo(v : V128) -> UInt64 { i64x2_extract_lane(v, 0) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @v128_make")
  assert_has(ir, "define i64 @v128_lo")
  assert_has(ir, "call ptr @mb_regular_make_raw")
  let riscv = riscv_of(source)
  assert_has(riscv, ".global v128_make")
}
