///|
/// `FixedArray[T]` subset: core's single-type-parameter,
/// runtime-length fixed array (no compile-time `N`; the parser has
/// no value parameters, so `FixedArray[T, N]` is rejected at
/// extraction). Heap layout is identical to `Array[T]` — same
/// `moonbit_make_int32_array_raw` family and header `meta` — but the type stays
/// distinct from `Array[T]` (no unification). Writes through a
/// `let mut` binding are bounds-checked and trap out of range.
test "FixedArray::copy returns a fresh FixedArray of the same elements" {
  // Core `FixedArray::copy(self)`: a fresh `FixedArray[T]` of the
  // receiver's length, blitted element-for-element.
  let source =
    #|fn dup(xs : FixedArray[UInt64]) -> FixedArray[UInt64] {
    #|  xs.copy()
    #|}
    #|fn dup_bytes(xs : FixedArray[Byte]) -> FixedArray[Byte] {
    #|  xs.copy()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @dup(ptr %xs)")
  assert_has(ir, "define ptr @dup_bytes(ptr %xs)")
  assert_has(ir, "fa_copy_self")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
  expect_failure(
    "fn f(s : String) -> Unit { let _ = s.copy() }", "'.copy()' target: expected an Array, FixedArray, HashMap or HashSet type, found String",
  )
  // A user struct's own `Type::copy` dispatches through the generic
  // method machinery, not the container copy nodes.
  let struct_source =
    #|struct State {
    #|  a : UInt32
    #|  b : UInt32
    #|}
    #|fn State::copy(self : State) -> State {
    #|  { a: self.a, b: self.b }
    #|}
    #|fn clone_it(s : State) -> State { s.copy() }
  let struct_ir = ir_of(struct_source)
  assert_has(struct_ir, "define ptr @clone_it(ptr %s)")
}

///|
test "FixedArray::blit_from_bytes guards its ranges and copies bytes" {
  // Core `FixedArray::blit_from_bytes(self : FixedArray[Byte],
  // bytes_offset, src : Bytes, src_offset, length)`: guarded bulk
  // byte copy; out-of-range ranges trap.
  let source =
    #|fn blit(dst : FixedArray[Byte], src : Bytes) -> Unit {
    #|  dst.blit_from_bytes(1, src, 2, 3)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @blit(ptr %dst, ptr %src)")
  assert_has(ir, "call void @mb_abort()")
  assert_has(ir, "fa_blit_bytes")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
  expect_failure(
    "fn f(xs : FixedArray[Int], src : Bytes) -> Unit { xs.blit_from_bytes(0, src, 0, 1) }",
    "'FixedArray::blit_from_bytes' target: expected a FixedArray[Byte] type, found FixedArray[Int]",
  )
  expect_failure(
    "fn f(xs : FixedArray[Byte], src : BytesView) -> Unit { xs.blit_from_bytes(0, src, 0, 1) }",
    "'FixedArray::blit_from_bytes' source: expected a Bytes type, found BytesView",
  )
}

///|
test "FixedArray::fill guards its range and fills from start to end" {
  // Core `FixedArray::fill(self, value, start~, end?)`: guarded
  // (out-of-range traps), `end` defaults to the length, an empty
  // target is a no-op.
  let source =
    #|fn fill_all(xs : FixedArray[Byte]) -> Unit {
    #|  xs.fill(b'\x00')
    #|}
    #|fn fill_range(xs : FixedArray[Byte], lo : Int, hi : Int) -> Unit {
    #|  xs.fill(b'\xFF', start=lo, end=hi)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @fill_all(ptr %xs)")
  assert_has(ir, "call void @mb_abort()")
  assert_has(ir, "fa_fill_checked")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
  expect_failure(
    "fn f(xs : FixedArray[Byte]) -> Unit { xs.fill(true) }", "'.fill()' value: expected Byte, found Bool",
  )
  expect_failure(
    "fn f(xs : Array[Byte]) -> Unit { xs.fill(b'\\x00') }", "'.fill()' target: expected a FixedArray or UninitializedArray type, found Array[Byte]",
  )
}

///|
test "FixedArray[Int] literal reads and writes through a let mut binding" {
  let source =
    #|fn fa_int_lit() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3]
    #|  xs[1] = 20
    #|  xs[0] + xs[1] + xs[2]
    #|}
  let ir = ir_of(source)
  // Plain scalar payload, like an `Array[Int]` literal.
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(i32 3)")
  // The write is bounds-checked against the header `meta` and traps.
  assert_has(ir, "call void @mb_abort()")
  let riscv = riscv_of(source)
  assert_has(riscv, "call moonbit_make_int32_array_raw")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "bl _moonbit_make_int32_array_raw")
}

///|
test "FixedArray[String] literal uses the ref-array allocator" {
  let source =
    #|fn fa_string_lit() -> Int {
    #|  let mut xs : FixedArray[String] = ["aa", "bb"]
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_ref_array_raw(i32 2)")
  // Reads the header `meta` for `length()`.
  assert_has(ir, "getelementptr { i32, i32 }, ptr")
}

///|
test "FixedArray::make fills every slot with the initial value" {
  let source =
    #|fn fa_make() -> Int {
    #|  let mut xs : FixedArray[Int] = FixedArray::make(3, 7)
    #|  xs[0] + xs[1] + xs[2]
    #|}
  let ir = ir_of(source)
  // Length is clamped (`len <= 0` -> empty) via a phi merge.
  assert_has(ir, "fa_len")
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(")
  let riscv = riscv_of(source)
  assert_has(riscv, "call moonbit_make_int32_array_raw")
}

///|
test "FixedArray::make with String initial value increfs per slot" {
  let source =
    #|fn fa_make_string() -> Int {
    #|  let mut xs : FixedArray[String] = FixedArray::make(2, "x")
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_ref_array_raw(")
  // Each filled slot gets an independent reference.
  assert_has(ir, "call void @moonbit_incref(ptr")
}

///|
/// When the program declares the inline-prim stub for
/// `FixedArray::make` (core's shape), the call must still use the
/// dedicated `SFixedArrayMake` node: the annotation binds the
/// element type and the literal `0` truncates to `Byte` instead of
/// inferring `Int` from the initializer.
test "FixedArray::make with a declared inline-prim stub takes the annotation's element type" {
  let source =
    #|pub fn[T] FixedArray::make(len : Int32, init : T) -> FixedArray[T] = "%fixedarray.make"
    #|fn base64_encode_string_codepoint(s : String) -> Int {
    #|  let n = s.length()
    #|  let data : FixedArray[Byte] = FixedArray::make(n * 4, 0)
    #|  data.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @base64_encode_string_codepoint(ptr %s)")
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
  // A non-constant length also binds from the annotation.
  let derived_source =
    #|pub fn[T] FixedArray::make(len : Int32, init : T) -> FixedArray[T] = "%fixedarray.make"
    #|fn build(s : String) -> Int {
    #|  let codepoint_length = s.char_length()
    #|  let data : FixedArray[Byte] = FixedArray::make(codepoint_length * 4, 0)
    #|  data.length()
    #|}
  let derived_ir = ir_of(derived_source)
  assert_has(derived_ir, "define i32 @build(ptr %s)")
}

///|
test "FixedArray::makei calls the closure per index" {
  let source =
    #|fn fa_makei() -> Int {
    #|  let mut xs : FixedArray[Int] = FixedArray::makei(4, fn(i : Int) -> Int { i * i })
    #|  xs[0] + xs[1] + xs[2] + xs[3]
    #|}
  let ir = ir_of(source)
  // The closure is invoked once per slot in the fill loop.
  assert_has(ir, "call ptr @")
  let riscv = riscv_of(source)
  assert_has(riscv, "call moonbit_make_int32_array_raw")
}

///|
test "FixedArray::from_array copies an Array" {
  let source =
    #|fn fa_from_array() -> Int {
    #|  let mut xs : FixedArray[Int] = FixedArray::from_array([1, 2, 3])
    #|  xs[2]
    #|}
  let ir = ir_of(source)
  // Source and destination are both plain scalar payloads.
  let parts = ir.split("call ptr @moonbit_make_int32_array_raw(i32 ")
  if parts.count() != 3 {
    fail(
      "expected 2 moonbit_make_int32_array_raw allocations, got \{parts.count() - 1}",
    )
  }
  // The source is released after the copy.
  assert_has(ir, "call void @moonbit_decref(ptr")
}

///|
test "FixedArray::from_array copies from an ArrayView" {
  let source =
    #|fn fa_from_view() -> Int {
    #|  let v = [1, 2, 3, 4][1:3]
    #|  let mut xs : FixedArray[Int] = FixedArray::from_array(v)
    #|  xs[0] + xs[1]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  let riscv = riscv_of(source)
  assert_has(riscv, "call moonbit_make_int32_array_raw")
}

///|
test "Array::from_fixed_array copies back to an Array" {
  let source =
    #|fn arr_from_fa() -> Int {
    #|  let mut fa : FixedArray[Int] = [1, 2, 3]
    #|  let mut xs : Array[Int] = Array::from_fixed_array(fa)
    #|  xs[1]
    #|}
  let ir = ir_of(source)
  let riscv = riscv_of(source)
  assert_has(riscv, "call moonbit_make_int32_array_raw")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "bl _moonbit_make_int32_array_raw")
}

///|
test "FixedArray get, contains and is_empty lower" {
  let source =
    #|fn fa_get() -> Int {
    #|  let mut xs : FixedArray[Int] = [4, 5, 6]
    #|  match xs.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
  let ir = ir_of(source)
  // `.get()` builds the `Option` through the enum allocator.
  assert_has(ir, "call ptr @mb_regular_make_raw_tagged(i32 ")

  let contains_source =
    #|fn fa_contains() -> Bool {
    #|  let mut xs : FixedArray[String] = ["aa", "bb"]
    #|  xs.contains("bb")
    #|}
  let contains_ir = ir_of(contains_source)
  assert_has(contains_ir, "@mb_string_range_equal(")

  let empty_source =
    #|fn fa_is_empty() -> Bool {
    #|  let mut xs : FixedArray[Int] = []
    #|  xs.is_empty()
    #|}
  let empty_ir = ir_of(empty_source)
  assert_has(empty_ir, "icmp eq i32")
}

///|
test "FixedArray slicing produces an ArrayView" {
  let source =
    #|fn fa_slice() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3, 4]
    #|  let v = xs[1:3]
    #|  v[0] + v[1]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  let riscv = riscv_of(source)
  assert_has(riscv, "call mb_regular_make_raw")
}

///|
test "FixedArray rejects writes through immutable bindings" {
  // Index writes through a `let` binding are allowed (core
  // `FixedArray` values are mutable through any binding); only a
  // non-variable receiver is rejected.
  expect_failure(
    "fn f(xs : Array[FixedArray[Int]]) -> Int { xs[0][0] = 9; xs[0][0] }", "index assignment target: FixedArray receiver must be a variable in the subset",
  )
  // `.set()` on a FixedArray is allowed only through a `let mut`
  // binding (its lowering bounds-checks, unlike plain `Array::set`).
  expect_failure(
    "fn f(xs : FixedArray[Int]) -> Int { xs.set(0, 9); xs[0] }", "'.set()' receiver 'xs' must be a 'let mut' variable in the subset",
  )
  expect_failure(
    "fn f() -> Int { let mut xs : FixedArray[Int] = [1, 2]; xs.set(0, true); xs[0] }",
    "argument of '.set': expected Int, found Bool",
  )
}

///|
test "FixedArray rejects two type arguments and Array-only operations" {
  // No value parameters exist in the parser grammar, so a length
  // parameter `N` is not even parseable (`FixedArray[Int, 3]` is a
  // syntax error before the extractor ever sees it); the extractor
  // additionally rejects any arity other than one.
  expect_failure(
    "fn f() -> Int { let mut xs : FixedArray[Int, 3] = [1, 2, 3]; xs[0] }", "Unexpected token",
  )
  expect_failure(
    "fn f() -> Int { let mut xs : FixedArray[Int, Int] = [1, 2, 3]; xs[0] }", "FixedArray requires exactly one type argument in the subset, got 2",
  )
  expect_failure(
    "fn f() -> Int { let mut xs : FixedArray[Int] = [1, 2]; xs.push(3); xs.length() }",
    "'.push()' receiver 'xs' must be an Array in the subset, found FixedArray[Int]",
  )
  // `.rev()` on a FixedArray routes through the declared
  // `FixedArray::rev` builtin method; with no such declaration
  // in scope the call is rejected instead of falling back to
  // the Array intrinsic.
  expect_failure(
    "fn f() -> Int { let mut xs : FixedArray[Int] = [1, 2]; xs.rev()[0] }", "method call '.rev()' on a non-struct/non-enum value of type FixedArray[Int]",
  )
}

///|
test "FixedArray does not unify with Array" {
  // A FixedArray value cannot be passed where an Array is expected.
  expect_failure(
    "fn takes_array(xs : Array[Int]) -> Int {\n  xs.length()\n}\nfn f() -> Int {\n  let mut xs : FixedArray[Int] = [1, 2]\n  takes_array(xs)\n}",
    "argument 1 of call to 'takes_array': expected Array[Int], found FixedArray[Int]",
  )
  // And the reverse direction is rejected too (a bare literal would
  // adapt to the expected type, so use a pre-bound Array value).
  expect_failure(
    "fn takes_fixed(xs : FixedArray[Int]) -> Int {\n  xs.length()\n}\nfn f() -> Int {\n  let mut xs : Array[Int] = [1, 2]\n  takes_fixed(xs)\n}",
    "argument 1 of call to 'takes_fixed': expected FixedArray[Int], found Array[Int]",
  )
}

///|
test "FixedArray unsafe_view lowers as an owned-reference transfer" {
  // `FixedArray[T]` shares `Array[T]`'s heap layout (header `meta`
  // length + payload), so `unsafe_view` transfers the fresh owned
  // reference into the `ArrayView` via `construct_view` — no
  // incref, no bounds check, no trap branch.
  let source =
    #|fn fa_unsafe_view(xs : FixedArray[Int]) -> Int {
    #|  let v = xs.unsafe_view(start=1, end=3)
    #|  v.length() * 10 + v.unsafe_get(1)
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "call void @mb_abort()")
  assert_not_has(ir, "icmp sge i32")
  assert_not_has(ir, "icmp slt i32")
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  assert_has(ir, "@moonbit_layout_table_data")
  // The FixedArray parameter is incref'd on entry and the
  // `unsafe_get` load increfs the (scalar) element a no-op — count
  // exactly the 3 incref sites the module template emits for a
  // parameter-only program; the view transfer itself adds none.
  let incref_parts = ir.split("call void @moonbit_incref(ptr")
  if incref_parts.length() != 4 {
    fail("unexpected moonbit_incref count for a transfer-only unsafe_view")
  }
  let riscv = riscv_of(source)
  assert_not_has(riscv, "call mb_abort")
  let a64 = aarch64_of(source)
  assert_not_has(a64, "bl _mb_abort")
  // String elements read through the sub-view.
  let string_source =
    #|fn fa_unsafe_view_string(xs : FixedArray[String]) -> Int {
    #|  let v = xs.unsafe_view(start=0, end=2)
    #|  v.unsafe_get(1).length()
    #|}
  let sir = ir_of(string_source)
  assert_has(sir, "call void @moonbit_incref(ptr")
  assert_not_has(sir, "call void @mb_abort()")
  // Non-FixedArray receivers are rejected (see arrayview_test.mbt
  // for the Array/String cases).
  expect_failure(
    "fn f(xs : FixedArray[Int]) -> Int { xs.unsafe_view(start=0).length() }", "'.unsafe_view()' requires both 'start~' and 'end~' in the subset",
  )
}
