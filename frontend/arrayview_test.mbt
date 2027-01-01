///|
/// Read-only `ArrayView[T]` lowering: `xs[start:end]` builds a heap
/// view `{ buf, start, length }` holding a fresh reference to the
/// backing array, and reads pass through to `buf[start + index]`.
/// `MutArrayView` (writable, below) shares the shape but allocates
/// under its own layout id. `slice` stays a copy.
test "array view creation allocates a view object holding the backing array" {
  let source =
    #|fn view_middle() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:4]
    #|  v.length()
    #|}
  let ir = ir_of(source)
  // View allocated through the built-in ArrayView layout (id 0).
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(ir, "@moonbit_layout_table_data")
  // Length is read from the view's third field.
  assert_has(ir, "getelementptr { ptr, i32, i32 }, ptr")
  assert_has(ir, "define void @mb_init_layouts_entry()")
  assert_has(ir, "call void @mb_init_layouts(ptr @moonbit_layout_table_data)")
  let riscv = riscv_of(source)
  assert_has(riscv, "call mb_regular_make_raw")
}

///|
test "array view indexing reads through the backing array" {
  let source =
    #|fn view_read() -> Int {
    #|  let v = [10, 20, 30, 40][1:3]
    #|  v[0] + v[1]
    #|}
  let ir = ir_of(source)
  // Field 0 (buf) loaded, then index rebased by the field-1 offset.
  assert_has(ir, "getelementptr { ptr, i32, i32 }, ptr %")
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  // The view itself is dropped at scope end.
  assert_has(ir, "call void @moonbit_decref(ptr")
}

///|
test "array view of a view rebases onto the original backing array" {
  let source =
    #|fn view_of_view() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:4]
    #|  let w = v[0:2]
    #|  w[1]
    #|}
  let ir = ir_of(source)
  // Inner view construction incref's the shared backing buffer.
  assert_has(ir, "call void @moonbit_incref(ptr")
  // Two view allocations (layout id 0), plus the Array shell
  // allocation (layout id 14) for the array literal.
  let parts = ir.split("call ptr @mb_regular_make_raw(i32 0, i32 16)")
  if parts.count() != 3 {
    fail("expected 2 ArrayView allocations, got {parts.count() - 1}")
  }
}

///|
test "array view get, contains and defaults lower through the view" {
  let source =
    #|fn view_get() -> Int {
    #|  let v = [1, 2, 3][1:]
    #|  match v.get(0) {
    #|    Some(x) => x
    #|    None => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  // `get` bounds-checks against the view length field.
  assert_has(ir, "getelementptr { ptr, i32, i32 }, ptr")
  let contains =
    #|fn view_contains() -> Int {
    #|  if [1, 2, 3, 4][1:3].contains(2) { 1 } else { 0 }
    #|}
  let cir = ir_of(contains)
  assert_has(cir, "contains_cond_")
  assert_has(cir, "contains_body_")
  assert_has(cir, "call ptr @mb_regular_make_raw(i32 ")
}

///|
test "array view over a reference array increfs elements on read" {
  let source =
    #|fn view_string_len() -> Int {
    #|  let v = ["a", "bb", "ccc"][1:3]
    #|  v[1].length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(ir, "call void @moonbit_incref(ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
}

///|
test "array view slice clamps bounds instead of trapping" {
  // `xs[start:end]` is core's `_[_:_]` alias of `clamped_view`:
  // both bounds clamp into [0, length] and `hi = max(hi, lo)`,
  // so there is no `mb_abort` trap block in the generated code.
  let source =
    #|fn view_clamp() -> Int {
    #|  [1, 2, 3][1:2].length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "view_clamp")
  assert_has(ir, "slice_clamped_lo")
  assert_has(ir, "slice_clamped_hi")
  assert_not_has(ir, "call void @mb_abort()")
}

///|
test "array view rejects writes, mutation and iteration" {
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs[0:1]; v.set(0, 9); v[0] }", "'.set()' receiver 'v' must be an Array in the subset, found ArrayView[Int]",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs[0:1]; v[0] = 9; v[0] }", "index assignment target: expected an Array, FixedArray or MutArrayView type, found ArrayView[Int]",
  )
  expect_failure(
    "fn f(xs : Int) -> Int { xs[0:1].length() }", "array view target: expected an Array, FixedArray, ArrayView, MutArrayView, Bytes, BytesView, String or StringView type",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[true:1].length() }", "operand of 'array view start': expected Int, found Bool",
  )
}

///|
test "mut array view creation allocates a MutArrayView object" {
  let source =
    #|fn mut_view_middle() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  v.length()
    #|}
  let ir = ir_of(source)
  // Writable view allocated under the MutArrayView layout (id 1,
  // after ArrayView's 0).
  assert_has(ir, "@moonbit_layout_table_data")
  assert_has(ir, "define void @mb_init_layouts_entry()")
  assert_has(ir, "call void @mb_init_layouts(ptr @moonbit_layout_table_data)")
  let riscv = riscv_of(source)
  assert_has(riscv, "call mb_regular_make_raw")
}

///|
test "mut array view set and index assignment write through the view" {
  let source =
    #|fn mut_view_write() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  v.set(0, 20)
    #|  v[2] = 40
    #|  xs[1] * 1000 + xs[3]
    #|}
  let ir = ir_of(source)
  // Both writes go through the view's { buf, start, length } object
  // and trap when the view index is out of range.
  assert_has(ir, "call void @moonbit_decref(ptr")
  assert_has(ir, "call void @mb_abort()")
  // The backing array is still live: `xs` read after the writes.
  assert_has(ir, "call void @moonbit_incref(ptr")
}

///|
test "mut array view of a mut array view rebases onto the backing array" {
  let source =
    #|fn mut_view_of_mut_view() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=5)
    #|  let mut w = v.mut_view(start=1, end=3)
    #|  w.set(0, 99)
    #|  xs[2]
    #|}
  let ir = ir_of(source)
  // Rebasing incref's the shared backing buffer for the new view.
  assert_has(ir, "call void @moonbit_incref(ptr")
  // Two MutArrayView allocations (layout id 3, after the four
  // built-in view entries); the `let mut` bindings' heap cells use
  // the same entry point under their own layout ids, so count only
  // id 3.
  let parts = ir.split("call ptr @mb_regular_make_raw(i32 3, ")
  if parts.count() != 3 {
    fail("expected 2 MutArrayView allocations, got {parts.count() - 1}")
  }
}

///|
test "mut array view exact_view converts to a read-only view" {
  let source =
    #|fn mut_view_exact() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=5)
    #|  let r = v.exact_view(start=1, end=3)
    #|  r[1]
    #|}
  let ir = ir_of(source)
  // The read-only conversion reuses the ArrayView layout.
  assert_has(ir, "@moonbit_layout_table_data")
  assert_has(ir, "@moonbit_layout_table_data")
  assert_has(ir, "call void @moonbit_decref(ptr")
  assert_has(ir, "call void @mb_abort()")
}

///|
/// `Array::exact_view`: the shared `lower_view` skeleton transfers
/// the array's fresh owned reference into the read-only view (no
/// extra `moonbit_incref` for the transfer), still trap-checking the
/// range. Out-of-bounds is asserted structurally here (`view_trap`
/// + `mb_abort`) rather than executed — the acceptance program has
/// no trap harness, matching the `xs[start:end]` precedent.
test "array exact_view transfers the array into a read-only view" {
  let source =
    #|fn array_exact() -> Int {
    #|  let r = [1, 2, 3, 4, 5].exact_view(start=1, end=4)
    #|  r[1] * 10 + r.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "@moonbit_layout_table_data")
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  // Bounds check traps on violation (shared `lower_view` skeleton).
  assert_has(ir, "view_trap")
  assert_has(ir, "call void @mb_abort()")
  // Defaults: `exact_view()` and `exact_view(start=1)`.
  let defaults =
    #|fn array_exact_defaults() -> Int {
    #|  let a = [1, 2, 3].exact_view().length()
    #|  let b = [1, 2, 3].exact_view(start=1).length()
    #|  a * 10 + b
    #|}
  assert_has(ir_of(defaults), "view_trap")
}

///|
/// `ArrayView::exact_view`: bounds are relative to the current
/// view, so lowering rebases onto the backing array
/// (`base_start + start`) and drops the source view.
test "array view exact_view rebases onto the backing array" {
  let source =
    #|fn view_exact_nested() -> Int {
    #|  let v = [1, 2, 3, 4, 5, 6][1:6]
    #|  let r = v.exact_view(start=1, end=3)
    #|  r[0] * 10 + r.start_offset()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "@moonbit_layout_table_data")
  // Rebase incref's the shared backing buffer for the new view.
  assert_has(ir, "call void @moonbit_incref(ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
  assert_has(ir, "view_trap")
  assert_has(ir, "call void @mb_abort()")
}

///|
test "mut array view reads use the view length, bounds and contains" {
  let source =
    #|fn mut_view_reads() -> Int {
    #|  let mut xs = [1, 2, 3, 4]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  match v.get(1) {
    #|    Some(x) => x
    #|    None => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(ir, "getelementptr { ptr, i32, i32 }, ptr")
  let contains =
    #|fn mut_view_contains() -> Int {
    #|  let mut xs = [1, 2, 3, 4]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  if v.contains(3) { 1 } else { 0 }
    #|}
  let cir = ir_of(contains)
  assert_has(cir, "contains_cond_")
  assert_has(cir, "contains_body_")
}

///|
/// `FixedArray::exact_view`: like `Array::exact_view`, the shared
/// `lower_view` skeleton transfers the FixedArray's fresh owned
/// reference into the read-only view (no `moonbit_incref`), trap-checking
/// the range. The deprecated `view`/`sub` aliases extract to the
/// same `SExactView` (trap semantics, not `clamped_view`).
test "fixed array exact_view transfers the array into a read-only view" {
  let source =
    #|fn fixed_array_exact() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3, 4, 5]
    #|  let r = xs.exact_view(start=1, end=4)
    #|  r[1] * 10 + r.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "@moonbit_layout_table_data")
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  // Bounds check traps on violation (shared `lower_view` skeleton).
  assert_has(ir, "view_trap")
  assert_has(ir, "call void @mb_abort()")
  // Defaults: `exact_view()` and `exact_view(start=1)`.
  let defaults =
    #|fn fixed_array_exact_defaults() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3]
    #|  let a = xs.exact_view().length()
    #|  let b = xs.exact_view(start=1).length()
    #|  a * 10 + b
    #|}
  assert_has(ir_of(defaults), "view_trap")
  // Aliases: `.view()`/`.sub()` on a FixedArray behave exactly like
  // `.exact_view()` (trap path present, no clamped labels).
  let via_view =
    #|fn fixed_array_via_view() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3, 4]
    #|  let r = xs.view(start=1, end=3)
    #|  r[1] * 10 + r.length()
    #|}
  let vir = ir_of(via_view)
  assert_has(vir, "view_trap")
  assert_has(vir, "call void @mb_abort()")
  assert_not_has(vir, "array_clamped_lo")
  let via_sub =
    #|fn fixed_array_via_sub() -> Int {
    #|  let mut xs : FixedArray[Int] = [10, 20, 30, 40]
    #|  let r = xs.sub(start=1, end=3)
    #|  r[0] * 100 + r[1] * 10 + r.length()
    #|}
  let sir = ir_of(via_sub)
  assert_has(sir, "view_trap")
  assert_has(sir, "call void @mb_abort()")
  assert_not_has(sir, "array_clamped_lo")
}

///|
/// Deprecated `view`/`sub` aliases on `Array` and `ArrayView`
/// receivers extract to `SExactView` too: same trap-checked lowering
/// as `.exact_view()`, positional and labelled spellings alike.
test "view/sub aliases extract to exact_view" {
  let array_alias =
    #|fn array_via_sub() -> Int {
    #|  let r = [1, 2, 3, 4].sub(1, 3)
    #|  r[0] * 10 + r.length()
    #|}
  let air = ir_of(array_alias)
  assert_has(air, "view_trap")
  assert_has(air, "call void @mb_abort()")
  assert_not_has(air, "array_clamped_lo")
  let view_alias =
    #|fn view_via_view() -> Int {
    #|  let v = [1, 2, 3, 4, 5, 6][1:6]
    #|  let r = v.view(start=1, end=3)
    #|  r[0] * 10 + r.start_offset()
    #|}
  let vir = ir_of(view_alias)
  assert_has(vir, "view_trap")
  assert_has(vir, "call void @mb_abort()")
  // Rebase incref's the shared backing buffer, as `exact_view` does.
  assert_has(vir, "call void @moonbit_incref(ptr")
  assert_has(vir, "call void @moonbit_decref(ptr")
  // `String` is now a valid exact-view receiver (`%string.view`);
  // unrelated receivers are still rejected through the alias.
  expect_failure(
    "fn f(n : Int) -> Int { n.sub(start=0, end=1).length() }", "'.exact_view()' target: expected an Array, FixedArray, ArrayView, MutArrayView, ReadOnlyArray, Bytes, BytesView, String or StringView type, found Int",
  )
}

///|
test "array view start_offset reads the view start field" {
  let source =
    #|fn view_start_offset() -> Int {
    #|  let v = [1, 2, 3, 4, 5][2:4]
    #|  v.start_offset()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(ir, "call void @moonbit_decref(ptr")
  // Field 1 (start) is loaded from the view object.
  assert_has(ir, "getelementptr { ptr, i32, i32 }, ptr")
  // A nested sub-view rebases: the outer view's start accumulates.
  let nested =
    #|fn view_nested_offset() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:4]
    #|  let w = v.get_view(start=1, end=2)
    #|  match w {
    #|    Some(sv) => sv.start_offset()
    #|    None => -1
    #|  }
    #|}
  let nir = ir_of(nested)
  assert_has(nir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(nir, "call void @moonbit_incref(ptr")
  assert_has(nir, "call void @moonbit_decref(ptr")
}

///|
test "array view get_view is option-returning and never traps" {
  let source =
    #|fn view_get_view_ok(v : ArrayView[Int]) -> Int {
    #|  match v.get_view(start=1, end=3) {
    #|    Some(sv) => sv[1]
    #|    None => -1
    #|  }
    #|}
  let ir = ir_of(source)
  // Sub-view allocated via the ArrayView layout, wrapped in an
  // Option enum; no out-of-range trap block (unlike `xs[start:end]`).
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(ir, "@moonbit_layout_table_data")
  assert_has(ir, "array_view_get_view_some")
  assert_has(ir, "array_view_get_view_none")
  // No view-creation trap block: the `Some`/`None` split is the
  // only bounds handling (`sv[1]` has its own index trap block).
  assert_not_has(ir, "view_trap")
  // Defaults: `get_view()` and `get_view(start=1)`.
  let defaults =
    #|fn view_get_view_defaults() -> Int {
    #|  let v = [1, 2, 3][0:3]
    #|  let a = match v.get_view() {
    #|    Some(sv) => sv.length()
    #|    None => -1
    #|  }
    #|  let b = match v.get_view(start=1) {
    #|    Some(sv) => sv.length()
    #|    None => -1
    #|  }
    #|  a * 10 + b
    #|}
  let dir = ir_of(defaults)
  assert_has(dir, "@moonbit_layout_table_data")
}

///|
test "get_view accepts start~/end~ pun arguments" {
  // `arr.get_view(start~, end~)` in a `for start in ...` loop: the
  // pun spelling must bind by name like `Labelled`, not fall to the
  // labelled/optional rejection.
  let source =
    #|fn array_get_view_pun(xs : Array[Int]) -> Int {
    #|  let mut total = 0
    #|  for start in 0..<3 {
    #|    for end in 0..<3 {
    #|      match xs.get_view(start~, end~) {
    #|        Some(v) => total += v.length()
    #|        None => ()
    #|      }
    #|    }
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "array_get_view_some")
  assert_has(ir, "array_get_view_none")
}

///|
test "array get_view is option-returning and never traps" {
  let source =
    #|fn array_get_view_ok(xs : Array[Int]) -> Int {
    #|  match xs.get_view(start=1, end=3) {
    #|    Some(sv) => sv[1]
    #|    None => -1
    #|  }
    #|}
  let ir = ir_of(source)
  // Array source: the fresh owned reference transfers into the
  // view (the `Some` arm does not incref `buf` again).
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(ir, "@moonbit_layout_table_data")
  assert_has(ir, "array_get_view_some")
  assert_has(ir, "array_get_view_none")
  assert_not_has(ir, "view_trap")
  // Defaults: `get_view()` and `get_view(start=1)`.
  let defaults =
    #|fn array_get_view_defaults() -> Int {
    #|  let a = match [1, 2, 3].get_view() {
    #|    Some(sv) => sv.length()
    #|    None => -1
    #|  }
    #|  let b = match [1, 2, 3].get_view(start=1) {
    #|    Some(sv) => sv.length()
    #|    None => -1
    #|  }
    #|  a * 10 + b
    #|}
  let dir = ir_of(defaults)
  assert_has(dir, "@moonbit_layout_table_data")
  assert_has(dir, "array_get_view_some")
}

///|
test "array clamped_view never traps and clamps both bounds" {
  let source =
    #|fn array_clamped(xs : Array[Int]) -> Int {
    #|  let c = xs.clamped_view(start=-3, end=99)
    #|  c.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(ir, "array_clamped_lo")
  assert_has(ir, "array_clamped_hi")
  assert_not_has(ir, "view_trap")
  assert_not_has(ir, "call void @mb_abort()")
  // Inverted range collapses to an empty view at `lo`.
  let inverted =
    #|fn array_clamped_inverted(xs : Array[Int]) -> Int {
    #|  xs.clamped_view(start=3, end=1).length()
    #|}
  let iir = ir_of(inverted)
  assert_has(iir, "call ptr @mb_regular_make_raw(i32 ")
  assert_not_has(iir, "call void @mb_abort()")
}

///|
test "array view clamped_view never traps and clamps both bounds" {
  let source =
    #|fn view_clamped(v : ArrayView[Int]) -> Int {
    #|  let c = v.clamped_view(start=-3, end=99)
    #|  c.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(ir, "clamped_lo")
  assert_has(ir, "clamped_hi")
  assert_not_has(ir, "view_trap")
  assert_not_has(ir, "call void @mb_abort()")
  // Inverted range collapses to an empty view at `lo`.
  let inverted =
    #|fn view_clamped_inverted(v : ArrayView[Int]) -> Int {
    #|  v.clamped_view(start=3, end=1).length()
    #|}
  let iir = ir_of(inverted)
  assert_has(iir, "call ptr @mb_regular_make_raw(i32 ")
  assert_not_has(iir, "call void @mb_abort()")
}

///|
/// `MutArrayView::clamped_view`: reuses the `ArrayView` clamping
/// path (`clamp_to_range` + PHI `hi = max(hi, lo)`), rebases onto
/// the backing array, and releases the source through
/// `moonbit_decref` (the `drop_value` dispatch on the
/// `ResMutArrayView` receiver). Never traps.
test "mut array view clamped_view clamps and drops the mut view" {
  // Parameter receiver: `clamped_view` itself emits no trap path.
  let source =
    #|fn mut_view_clamped(v : MutArrayView[Int]) -> Int {
    #|  let c = v.clamped_view(start=-3, end=99)
    #|  c.length() * 10 + c[0]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(ir, "clamped_lo")
  assert_has(ir, "clamped_hi")
  assert_has(ir, "call void @moonbit_decref(ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
  assert_has(ir, "call void @moonbit_incref(ptr")
  assert_not_has(ir, "call void @mb_abort()")
  // Inverted range collapses to an empty view at `lo`.
  let inverted =
    #|fn mut_view_clamped_inverted(v : MutArrayView[Int]) -> Int {
    #|  let c = v.clamped_view(start=3, end=1)
    #|  c.length() * 10 + c.start_offset()
    #|}
  let iir = ir_of(inverted)
  assert_has(iir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(iir, "call void @moonbit_decref(ptr")
  assert_not_has(iir, "call void @mb_abort()")
  // Defaults: `clamped_view()` and `clamped_view(end=2)`.
  let defaults =
    #|fn mut_view_clamped_defaults(v : MutArrayView[Int]) -> Int {
    #|  let a = v.clamped_view().length()
    #|  let b = v.clamped_view(end=2).length()
    #|  a * 10 + b
    #|}
  let dir = ir_of(defaults)
  assert_has(dir, "clamped_lo")
  assert_has(dir, "call void @moonbit_decref(ptr")
}

///|
/// `FixedArray::clamped_view`: shares `Array`'s headed layout, so it
/// routes to the same `TEArrayClampedView` node — length via
/// `header_meta_ptr`, fresh owned reference transferred into the
/// view, never traps.
test "fixed array clamped_view never traps and clamps both bounds" {
  let source =
    #|fn fixed_array_clamped() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3, 4, 5]
    #|  let c = xs.clamped_view(start=-3, end=99)
    #|  c.length() * 10 + c[0]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(ir, "array_clamped_lo")
  assert_has(ir, "array_clamped_hi")
  assert_not_has(ir, "view_trap")
  assert_not_has(ir, "call void @mb_abort()")
  // Inverted range collapses to an empty view at `lo`.
  let inverted =
    #|fn fixed_array_clamped_inverted() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3, 4]
    #|  let c = xs.clamped_view(start=3, end=1)
    #|  c.length() * 10 + c.start_offset()
    #|}
  let iir = ir_of(inverted)
  assert_has(iir, "call ptr @mb_regular_make_raw(i32 ")
  assert_not_has(iir, "call void @mb_abort()")
  // Defaults: `clamped_view()` and `clamped_view(end=2)`.
  let defaults =
    #|fn fixed_array_clamped_defaults() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3]
    #|  let a = xs.clamped_view().length()
    #|  let b = xs.clamped_view(end=2).length()
    #|  a * 10 + b
    #|}
  assert_has(ir_of(defaults), "array_clamped_lo")
}

///|
test "array view to_owned materializes a fresh array" {
  let source =
    #|fn view_to_owned() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:4]
    #|  let owned = v.to_owned()
    #|  owned[1] * 10 + owned.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "to_owned_cond")
  assert_has(ir, "call void @moonbit_decref(ptr")
  // Reference elements are incref'd into the fresh array.
  let strings =
    #|fn view_to_owned_strings() -> Int {
    #|  let v = ["a", "bb", "ccc"][1:3]
    #|  v.to_owned()[1].length()
    #|}
  let sir = ir_of(strings)
  assert_has(sir, "call void @moonbit_incref(ptr")
  assert_has(sir, "call void @moonbit_decref(ptr")
}

///|
test "array view methods reject wrong receivers and bad arguments" {
  // `MutArrayView` is not accepted by `get_view`/`to_owned`
  // (`start_offset` and `clamped_view` accept both view kinds now).
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs.mut_view(start=0, end=2); match v.get_view() { Some(_) => 1\n      None => 0 } }",
    "'.get_view()' target: expected a Bytes, BytesView, Array, ArrayView, ReadOnlyArray, FixedArray, String or StringView type, found MutArrayView[Int]",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs.mut_view(start=0, end=2); v.to_owned().length() }",
    "'.to_owned()' target: expected an ArrayView or StringView type, found MutArrayView[Int]",
  )
  // `String` is now a valid clamped-view receiver
  // (`%string.clamped_view`); unrelated receivers are still rejected.
  expect_failure(
    "fn f(n : Int) -> Int { n.clamped_view().length() }", "'.clamped_view()' target: expected an Array, FixedArray, ArrayView, MutArrayView, ReadOnlyArray, Bytes, BytesView, String or StringView type, found Int",
  )
  expect_failure(
    "fn f(s : String) -> Int { s.start_offset() }", "'.start_offset()' target: expected an ArrayView, MutArrayView, StringView or BytesView type, found String",
  )
  // `Array` receivers are now accepted for `get_view`/`clamped_view`
  // (core `Array::get_view` / `Array::clamped_view`); `Array` is
  // still rejected for `start_offset` / `to_owned`.
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { match xs.get_view(start=true) { Some(_) => 1\n      None => 0 } }",
    "operand of ''.get_view()' start': expected Int, found Bool",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs.clamped_view(end=\"x\").length() }", "operand of ''.clamped_view()' end': expected Int, found String",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs.start_offset() }", "'.start_offset()' target: expected an ArrayView, MutArrayView, StringView or BytesView type, found Array[Int]",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs.to_owned().length() }", "'.to_owned()' target: expected an ArrayView or StringView type, found Array[Int]",
  )
  // Bounds must be Int.
  let bad_start =
    #|fn f(xs : Array[Int]) -> Int {
    #|  let v = xs[0:2]
    #|  match v.get_view(start=true) {
    #|    Some(_) => 1
    #|    None => 0
    #|  }
    #|}
  expect_failure(
    bad_start, "operand of ''.get_view()' start': expected Int, found Bool",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let v = xs[0:2]; v.clamped_view(end=\"x\").length() }",
    "operand of ''.clamped_view()' end': expected Int, found String",
  )
  // Unknown / duplicate labels are rejected at extraction.
  let bad_label =
    #|fn f(xs : Array[Int]) -> Int {
    #|  let v = xs[0:2]
    #|  match v.get_view(foo=1) {
    #|    Some(_) => 1
    #|    None => 0
    #|  }
    #|}
  expect_failure(
    bad_label, "'.get_view()' only takes 'start~' and 'end?' arguments in the subset, got 'foo~'",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let v = xs[0:2]; v.clamped_view(start=0, start=1).length() }",
    "duplicate 'start~' argument for '.clamped_view' in the subset",
  )
}

///|
test "array view iter lowers through the view source" {
  let source =
    #|fn view_iter_collect() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:4]
    #|  let xs = v.iter().collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
  let ir = ir_of(source)
  // View source: backing `buf` loaded from view field 0, `start`/
  // `length` from fields 1/2, pull walks `start + idx`.
  assert_has(ir, "iter_view_cond")
  assert_has(ir, "iter_collect_cond")
  assert_has(ir, "getelementptr { ptr, i32, i32 }, ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
  // Reference elements are incref'd on pull.
  let strings =
    #|fn view_iter_strings() -> Int {
    #|  let v = ["a", "bb", "ccc"][1:3]
    #|  let xs = v.iter().collect()
    #|  xs[1].length() * 10 + xs.length()
    #|}
  assert_has(ir_of(strings), "call void @moonbit_incref(ptr")
  let riscv = riscv_of(source)
  assert_has(riscv, "call moonbit_decref")
}

///|
test "array view rev_iter lowers through the reversed view source" {
  let source =
    #|fn view_rev_iter_collect() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:4]
    #|  let xs = v.rev_iter().collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
  let ir = ir_of(source)
  // Same `iter_view_cond` pull; the reverse index
  // `start + (len - 1 - idx)` is a subtraction on the view length.
  assert_has(ir, "iter_view_cond")
  assert_has(ir, "iter_collect_cond")
  assert_has(ir, "call void @moonbit_decref(ptr")
  let a64 = aarch64_of(source)
  assert_has(a64, "bl _moonbit_decref")
}

///|
test "array view iter chains with map filter take and fold" {
  let chain =
    #|fn view_iter_chain() -> Int {
    #|  let v = [1, 2, 3, 4, 5, 6][1:6]
    #|  let xs = v.iter().map((x : Int) => x * 10).filter((x : Int) => x > 20).take(2).collect()
    #|  xs[0] * 10 + xs[1]
    #|}
  let cir = ir_of(chain)
  assert_has(cir, "iter_view_cond")
  assert_has(cir, "iter_map")
  assert_has(cir, "iter_filter_skip")
  assert_has(cir, "iter_take_cond")
  let rev_fold =
    #|fn view_rev_iter_fold() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:4]
    #|  v.rev_iter().fold(init=0, (acc : Int, x : Int) => acc + x)
    #|}
  let fir = ir_of(rev_fold)
  assert_has(fir, "iter_view_cond")
  assert_has(fir, "iter_fold_cond")
}

///|
test "array view iter and rev_iter reject bad receivers and arguments" {
  // `Array::rev_iter` (core `builtin/array.mbt`, delegating to the
  // view form) lowers through the reverse array pull.
  let array_rev_ir = ir_of(
    (
      #|fn f(xs : Array[Int]) -> Int { xs.rev_iter().count() }
    ),
  )
  assert_has(array_rev_ir, "iter_array_cond")
  assert_has(array_rev_ir, "iter_count_cond")
  // A non-iterable `rev_iter` receiver is still rejected.
  expect_failure(
    "fn f() -> Int { let n = 0; n.rev_iter().count() }", "'.rev_iter()' target: expected an Array, ArrayView, MutArrayView, BytesView or StringView type, found Int",
  )
  // A non-iterable `let mut` binding is still rejected.
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut n = 0; n.iter().count() }", "'.iter()' receiver 'n' must be an Array, HashMap, HashSet, String, ArrayView, MutArrayView or StringView in the subset, found Int",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let v = xs[0:2]; v.iter(1).count() }", "'.iter()' takes no arguments in the subset",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let v = xs[0:2]; v.rev_iter(1).count() }", "'.rev_iter()' takes no arguments in the subset",
  )
  // An Array receiver still walks the array source, not the view.
  let array_ir = ir_of(
    (
      #|fn f(xs : Array[Int]) -> Int { xs.iter().count() }
    ),
  )
  assert_has(array_ir, "iter_array_cond")
  assert_not_has(array_ir, "iter_view_cond")
}

///|
test "mut array view start_offset reads the view start field" {
  let source =
    #|fn mut_view_start_offset() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=2, end=4)
    #|  v.start_offset()
    #|}
  let ir = ir_of(source)
  // Field 1 (start) is loaded from the view object and the fresh
  // reference is released via the mut drop helper, not the
  // read-only one.
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(ir, "getelementptr { ptr, i32, i32 }, ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
  // A nested mut sub-view rebases: the outer view's start
  // accumulates.
  let nested =
    #|fn mut_view_nested_offset() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5, 6]
    #|  let mut v = xs.mut_view(start=1, end=6)
    #|  let mut w = v.mut_view(start=2, end=4)
    #|  w.start_offset()
    #|}
  let nir = ir_of(nested)
  assert_has(nir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(nir, "call void @moonbit_incref(ptr")
  assert_has(nir, "call void @moonbit_decref(ptr")
  // A read-only view's `start_offset` still uses the read-only drop.
  let ro =
    #|fn view_start_offset_drop() -> Int {
    #|  let v = [1, 2, 3, 4, 5][2:4]
    #|  v.start_offset()
    #|}
  let rir = ir_of(ro)
  assert_has(rir, "call void @moonbit_decref(ptr")
}

///|
test "mut array view iter lowers through the view source" {
  let source =
    #|fn mut_view_iter_collect() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  let ys = v.iter().collect()
    #|  ys[0] * 100 + ys[1] * 10 + ys[2]
    #|}
  let ir = ir_of(source)
  // Same `IterView` source as `ArrayView::iter` (fields 0/1/2), but
  // the drain releases the fresh reference via the mut drop helper.
  assert_has(ir, "iter_view_cond")
  assert_has(ir, "iter_collect_cond")
  assert_has(ir, "getelementptr { ptr, i32, i32 }, ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
  // Reference elements are incref'd on pull.
  let strings =
    #|fn mut_view_iter_strings() -> Int {
    #|  let mut xs = ["a", "bb", "ccc", "dddd"]
    #|  let mut v = xs.mut_view(start=1, end=3)
    #|  let ys = v.iter().collect()
    #|  ys[1].length() * 10 + ys.length()
    #|}
  assert_has(ir_of(strings), "call void @moonbit_incref(ptr")
  let riscv = riscv_of(source)
  assert_has(riscv, "call moonbit_decref")
}

///|
test "mut array view rev_iter lowers through the reversed view source" {
  let source =
    #|fn mut_view_rev_iter_collect() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  let ys = v.rev_iter().collect()
    #|  ys[0] * 100 + ys[1] * 10 + ys[2]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "iter_view_cond")
  assert_has(ir, "iter_collect_cond")
  assert_has(ir, "call void @moonbit_decref(ptr")
  let a64 = aarch64_of(source)
  assert_has(a64, "bl _moonbit_decref")
}

///|
test "mut array view iter chains with map take and fold" {
  let chain =
    #|fn mut_view_iter_chain() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5, 6]
    #|  let mut v = xs.mut_view(start=1, end=6)
    #|  let ys = v.iter().map((x : Int) => x * 10).take(2).collect()
    #|  ys[0] * 10 + ys[1]
    #|}
  let cir = ir_of(chain)
  assert_has(cir, "iter_view_cond")
  assert_has(cir, "iter_map")
  assert_has(cir, "iter_take_cond")
  let rev_fold =
    #|fn mut_view_rev_iter_fold() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  v.rev_iter().fold(init=0, (acc : Int, x : Int) => acc + x)
    #|}
  let fir = ir_of(rev_fold)
  assert_has(fir, "iter_view_cond")
  assert_has(fir, "iter_fold_cond")
  // Empty mut view: the pull exhausts immediately.
  let empty =
    #|fn mut_view_iter_empty() -> Int {
    #|  let mut xs = [1, 2, 3]
    #|  let mut v = xs.mut_view(start=2, end=2)
    #|  v.iter().count() * 10 + v.rev_iter().count()
    #|}
  assert_has(ir_of(empty), "iter_view_cond")
}

///|
test "mut array view iter sees writes made through the view" {
  // The pull reads `buf[start + idx]` at drain time, so a write
  // through the view before the chain is visible to the iterator.
  let source =
    #|fn mut_view_iter_after_write() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  v[0] = 20
    #|  v[2] = 40
    #|  let ys = v.iter().collect()
    #|  ys[0] * 100 + ys[1] * 10 + ys[2]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "iter_view_cond")
  assert_has(ir, "call void @mb_abort()")
  assert_has(ir, "call void @moonbit_decref(ptr")
}

///|
test "mut array view rejects wrong sources, immutable writes and iteration" {
  // A writable view cannot be derived from a read-only one.
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let v = xs[0:2].mut_view(start=0, end=1); v.length() }",
    "mut view target: expected an Array, FixedArray or MutArrayView type, found ArrayView[Int]",
  )
  // `exact_view` accepts `Array`, `FixedArray`, `ArrayView` and
  // `String` is now a valid exact-view receiver (`%string.view`);
  // unrelated receivers are still rejected.
  expect_failure(
    "fn f(n : Int) -> Int { n.exact_view(start=0, end=1).length() }", "'.exact_view()' target: expected an Array, FixedArray, ArrayView, MutArrayView, ReadOnlyArray, Bytes, BytesView, String or StringView type, found Int",
  )
  // Bounds must be Int for every receiver kind.
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs.exact_view(start=true, end=1).length() }",
    "operand of ''.exact_view()' start': expected Int, found Bool",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[0:2].exact_view(start=0, end=\"x\").length() }",
    "operand of ''.exact_view()' end': expected Int, found String",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs.mut_view(start=0, end=2); v.exact_view(end=\"x\").length() }",
    "operand of ''.exact_view()' end': expected Int, found String",
  )
  // Bounds must be Int.
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs.mut_view(start=true, end=1).length() }", "operand of 'mut view start': expected Int, found Bool",
  )
  // Writes through a non-`let mut` binding are rejected.
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let v = xs.mut_view(start=0, end=1); v.set(0, 9); v[0] }",
    "'.set()' receiver 'v' must be a 'let mut' variable in the subset",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let v = xs.mut_view(start=0, end=1); v[0] = 9; v[0] }",
    "index assignment target: MutArrayView 'v' must be a 'let mut' variable in the subset",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs.mut_view(start=0, end=1); xs[0:1][0] = 9; v[0] }",
    "index assignment target: expected an Array, FixedArray or MutArrayView type, found ArrayView[Int]",
  )
}

///|
test "mut array view blit_from_array lowers with sequential trap branches and both copy directions" {
  let source =
    #|fn blit_basic() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view()
    #|  v.blit_from_array([10, 20, 30][0:2])
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
  let ir = ir_of(source)
  // Three sequential short-circuit checks into a shared trap block
  // (no `createAnd` chain on the guard, per #398).
  assert_has(ir, "blit_check_len_")
  assert_has(ir, "blit_check_fit_")
  assert_has(ir, "blit_trap_")
  assert_has(ir, "call void @mb_abort()")
  // Memmove order: forward and backward copy loops.
  assert_has(ir, "blit_fwd_cond_")
  assert_has(ir, "blit_bwd_cond_")
  // Both views dropped once the copy completes.
  assert_has(ir, "call void @moonbit_decref(ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
  let riscv = riscv_of(source)
  assert_has(riscv, "call moonbit_decref")
  let a64 = aarch64_of(source)
  assert_has(a64, "bl _moonbit_decref")
  // `dst_offset~` lowering branches on the overlap test.
  let offset =
    #|fn blit_offset() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=5)
    #|  v.blit_from_array([9, 8][0:2], dst_offset=2)
    #|  xs[3] * 10 + xs[4]
    #|}
  let oir = ir_of(offset)
  assert_has(oir, "blit_fwd_cond_")
  assert_has(oir, "blit_bwd_cond_")
  // String elements: incref the loaded source value, drop the
  // overwritten destination value after the store.
  let strings =
    #|fn blit_strings() -> Int {
    #|  let mut xs = ["a", "bb", "ccc"]
    #|  let mut v = xs.mut_view()
    #|  v.blit_from_array(["xx", "yy"][0:2], dst_offset=1)
    #|  xs[1].length() * 10 + xs[2].length()
    #|}
  let sir = ir_of(strings)
  assert_has(sir, "call void @moonbit_incref(ptr")
  assert_has(sir, "call void @moonbit_decref(ptr")
  assert_has(sir, "blit_fwd_body_")
  assert_has(sir, "blit_bwd_body_")
}

///|
test "mut array view blit_from_array rejects bad receivers, sources and arguments" {
  // Receiver must be a MutArrayView.
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let v = xs[0:2]; v.blit_from_array(xs[0:1]); v.length() }",
    "'.blit_from_array()' target: expected a MutArrayView type, found ArrayView[Int]",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs.blit_from_array(xs[0:1]); xs.length() }",
    "'.blit_from_array()' target: expected a MutArrayView type, found Array[Int]",
  )
  expect_failure(
    "fn f(s : String) -> Int { s.blit_from_array(s[0:1]); s.length() }", "'.blit_from_array()' target: expected a MutArrayView type, found String",
  )
  // Source must be an ArrayView of the same element type.
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs.mut_view(); v.blit_from_array(xs); v.length() }",
    "'.blit_from_array()' source: expected an ArrayView type, found Array[Int]",
  )
  expect_failure(
    "fn f(xs : Array[Int], ys : Array[String]) -> Int { let mut v = xs.mut_view(); v.blit_from_array(ys[0:1]); v.length() }",
    "'.blit_from_array()' source: expected ArrayView[Int], found ArrayView[String]",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs.mut_view(); let mut w = xs.mut_view(); v.blit_from_array(w); v.length() }",
    "'.blit_from_array()' source: expected an ArrayView type, found MutArrayView[Int]",
  )
  // `dst_offset` must be Int.
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs.mut_view(); v.blit_from_array(xs[0:1], dst_offset=\"x\"); v.length() }",
    "operand of ''.blit_from_array()' dst_offset': expected Int, found String",
  )
  // Extraction: duplicate / unknown / positional `dst_offset` rejected.
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs.mut_view(); v.blit_from_array(xs[0:1], dst_offset=0, dst_offset=1); v.length() }",
    "duplicate 'dst_offset~' argument for '.blit_from_array()' in the subset",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs.mut_view(); v.blit_from_array(xs[0:1], start=0); v.length() }",
    "'.blit_from_array()' only takes a 'dst_offset~' labelled argument in the subset, got 'start~'",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs.mut_view(); v.blit_from_array(xs[0:1], 0); v.length() }",
    "'.blit_from_array()' takes exactly one positional source argument in the subset",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs.mut_view(); v.blit_from_array(); v.length() }",
    "'.blit_from_array()' takes exactly one positional source argument in the subset",
  )
}

///|
test "unsafe_get lowers as an unchecked buf[start + index] load" {
  // Parameter receivers isolate the `unsafe_get` lowering: a literal
  // `xs[1:4]` slice would add its own (checked) trap branch.
  let source =
    #|fn unsafe_get_view(v : ArrayView[Int]) -> Int {
    #|  v.unsafe_get(1) * 10 + v.unsafe_get(0)
    #|}
  let ir = ir_of(source)
  // No bounds check / trap branch: a plain load through
  // `view_element_ptr` (field 0 `buf`, field 1 `start`), then the
  // view is dropped once.
  assert_not_has(ir, "call void @mb_abort()")
  assert_not_has(ir, "icmp sge i32")
  assert_not_has(ir, "icmp slt i32")
  assert_has(ir, "getelementptr { ptr, i32, i32 }, ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
  let riscv = riscv_of(source)
  assert_not_has(riscv, "call mb_abort")
  let a64 = aarch64_of(source)
  assert_not_has(a64, "bl _mb_abort")
  // MutArrayView receiver: same unchecked shape, mut drop helper.
  let mut_source =
    #|fn unsafe_get_mut(v : MutArrayView[Int]) -> Int {
    #|  v.unsafe_get(2)
    #|}
  let mir = ir_of(mut_source)
  assert_not_has(mir, "call void @mb_abort()")
  assert_has(mir, "call void @moonbit_decref(ptr")
  // String elements: the loaded value is incref'd before the view
  // is released, so the count balances at scope end.
  let string_source =
    #|fn unsafe_get_string(v : ArrayView[String]) -> Int {
    #|  v.unsafe_get(1).length()
    #|}
  let sir = ir_of(string_source)
  assert_has(sir, "call void @moonbit_incref(ptr")
  assert_not_has(sir, "call void @mb_abort()")
}

///|
test "unsafe_set lowers as an unchecked store through buf[start + index]" {
  let source =
    #|fn unsafe_set_view(v : MutArrayView[Int]) -> Int {
    #|  v.unsafe_set(1, 99)
    #|  v.unsafe_get(1)
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "call void @mb_abort()")
  assert_not_has(ir, "icmp sge i32")
  assert_not_has(ir, "icmp slt i32")
  assert_has(ir, "call void @moonbit_decref(ptr")
  // Expression-level receiver (not a `let mut` slot) is accepted.
  let expr_source =
    #|fn unsafe_set_expr() -> Int {
    #|  let mut xs = [1, 2, 3]
    #|  xs.mut_view().unsafe_set(0, 7)
    #|  xs[0]
    #|}
  assert_has(ir_of(expr_source), "call void @moonbit_decref(ptr")
  // String elements: the old slot value is dropped after the store.
  let string_source =
    #|fn unsafe_set_string(v : MutArrayView[String]) -> Int {
    #|  v.unsafe_set(1, "ccc")
    #|  v.unsafe_get(1).length()
    #|}
  let sir = ir_of(string_source)
  assert_has(sir, "call void @moonbit_decref(ptr")
  assert_not_has(sir, "call void @mb_abort()")
  let riscv = riscv_of(source)
  assert_not_has(riscv, "call mb_abort")
  let a64 = aarch64_of(source)
  assert_not_has(a64, "bl _mb_abort")
}

///|
test "unsafe_view lowers without checks, rebasing view sources" {
  let source =
    #|fn unsafe_view_view(v : ArrayView[Int]) -> Int {
    #|  let w = v.unsafe_view(start=1, end=3)
    #|  w.length() * 10 + w.unsafe_get(1)
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "call void @mb_abort()")
  assert_not_has(ir, "icmp sge i32")
  assert_not_has(ir, "icmp slt i32")
  assert_not_has(ir, "icmp sle i32")
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(ir, "@moonbit_layout_table_data")
  // Rebased onto the source view's backing `buf`: incref then drop
  // the source view.
  assert_has(ir, "call void @moonbit_incref(ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
  // MutArrayView source drops through its own helper.
  let mut_source =
    #|fn unsafe_view_mut(v : MutArrayView[Int]) -> Int {
    #|  let w = v.unsafe_view(start=1, end=3)
    #|  w.unsafe_get(1)
    #|}
  let mir = ir_of(mut_source)
  assert_not_has(mir, "call void @mb_abort()")
  assert_has(mir, "call void @moonbit_incref(ptr")
  assert_has(mir, "call void @moonbit_decref(ptr")
  let riscv = riscv_of(source)
  assert_not_has(riscv, "call mb_abort")
  let a64 = aarch64_of(source)
  assert_not_has(a64, "bl _mb_abort")
}

///|
test "unsafe_get/unsafe_set/unsafe_view reject bad receivers and arguments" {
  // Array, FixedArray, String and view receivers are valid now;
  // unrelated receivers are still rejected.
  expect_failure(
    "fn f(n : Int) -> Int { n.unsafe_get(0) }", "'.unsafe_get()' target: expected an Array, ArrayView, MutArrayView, BytesView, Bytes, String, StringView, FixedArray or UninitializedArray type, found Int",
  )
  expect_failure(
    "fn f(b : Bool) -> Int { b.unsafe_get(0) }", "'.unsafe_get()' target: expected an Array, ArrayView, MutArrayView, BytesView, Bytes, String, StringView, FixedArray or UninitializedArray type, found Bool",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[0:1].unsafe_get(\"x\") }", "operand of ''.unsafe_get()' index': expected Int, found String",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[0:1].unsafe_get(0, 1) }", "'.unsafe_get()' takes exactly one argument in the subset",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[0:1].unsafe_get(index=0) }", "labelled/optional arguments are not supported in the subset",
  )
  // (`.unsafe_get()` keeps rejecting labelled arguments: it is a
  // fixed-shape builtin form, not a declared signature.)
  // unsafe_set accepts Array, MutArrayView and FixedArray.
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let v = xs[0:2]; v.unsafe_set(0, 9); v.length() }",
    "'.unsafe_set()' target: expected an Array, MutArrayView or FixedArray type, found ArrayView[Int]",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let v = xs[0:2]; v.unsafe_set(0, true); v.length() }",
    "'.unsafe_set()' target: expected an Array, MutArrayView or FixedArray type, found ArrayView[Int]",
  )
  let fa_set = ir_of(
    (
      #|fn f(xs : FixedArray[Int]) -> Int {
      #|  xs.unsafe_set(0, 9)
      #|  xs[0]
      #|}
    ),
  )
  assert_has(fa_set, "store i32")
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs.mut_view(); v.unsafe_set(0, true); v.length() }",
    "argument of '.unsafe_set': expected Int, found Bool",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs.mut_view(); v.unsafe_set(\"x\", 1); v.length() }",
    "operand of ''.unsafe_set()' index': expected Int, found String",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut v = xs.mut_view(); v.unsafe_set(0); v.length() }",
    "'.unsafe_set()' takes exactly two arguments in the subset",
  )
  // unsafe_view rejects non-container receivers (Array is now valid
  // through %array.unsafe_view; String/StringView are now valid too,
  // see string_unsafe_view_test.mbt).
  expect_failure(
    "fn f(n : Int) -> Int { n.unsafe_view(start=0, end=1).length() }", "'.unsafe_view()' target: expected an Array, ArrayView, MutArrayView, FixedArray, BytesView, String or StringView type, found Int",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[0:2].unsafe_view(start=\"x\", end=1).length() }",
    "operand of ''.unsafe_view()' start': expected Int, found String",
  )
  // Both bounds are required labelled arguments.
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[0:2].unsafe_view(start=0).length() }", "'.unsafe_view()' requires both 'start~' and 'end~' in the subset",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[0:2].unsafe_view(end=1).length() }", "'.unsafe_view()' requires both 'start~' and 'end~' in the subset",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[0:2].unsafe_view().length() }", "'.unsafe_view()' requires both 'start~' and 'end~' in the subset",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[0:2].unsafe_view(0, 1).length() }", "'.unsafe_view()' takes only labelled 'start~'/'end~' arguments in the subset",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[0:2].unsafe_view(start=0, start=1, end=2).length() }",
    "duplicate 'start~' argument for '.unsafe_view()' in the subset",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[0:2].unsafe_view(start=0, end=1, end=2).length() }",
    "duplicate 'end~' argument for '.unsafe_view()' in the subset",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[0:2].unsafe_view(start=0, end=1, lo=0).length() }",
    "'.unsafe_view()' only takes 'start~' and 'end~' labelled arguments in the subset, got 'lo~'",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[0:2].unsafe_view(start?=0, end=1).length() }",
    "'.unsafe_view()' takes only labelled 'start~'/'end~' arguments in the subset",
  )
}
