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
  assert_has(ir, "call ptr @mb_struct_make_raw(i32 ")
  assert_has(ir, "@mb_layout_ArrayView")
  // Length is read from the view's third field.
  assert_has(ir, "getelementptr { ptr, i32, i32 }, ptr")
  assert_has(ir, "define void @mb_drop_array_view(ptr")
  assert_has(
    ir, "call void @mb_register_layout(i32 0, i32 1, ptr @mb_layout_ArrayView)",
  )
  let riscv = riscv_of(source)
  assert_has(riscv, "call mb_struct_make_raw")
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
  assert_has(ir, "call ptr @mb_struct_make_raw(i32 ")
  // The view itself is dropped at scope end.
  assert_has(ir, "call void @mb_drop_array_view(ptr")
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
  assert_has(ir, "call void @mb_incref(ptr")
  // Two view allocations.
  let parts = ir.split("call ptr @mb_struct_make_raw(i32 ")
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
  assert_has(ir, "call ptr @mb_struct_make_raw(i32 ")
  // `get` bounds-checks against the view length field.
  assert_has(ir, "getelementptr { ptr, i32, i32 }, ptr")
  let contains =
    #|fn view_contains() -> Int {
    #|  if [1, 2, 3, 4][1:3].contains(2) { 1 } else { 0 }
    #|}
  let cir = ir_of(contains)
  assert_has(cir, "contains_cond_")
  assert_has(cir, "contains_body_")
  assert_has(cir, "call ptr @mb_struct_make_raw(i32 ")
}

///|
test "array view over a reference array increfs elements on read" {
  let source =
    #|fn view_string_len() -> Int {
    #|  let v = ["a", "bb", "ccc"][1:3]
    #|  v[1].length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_struct_make_raw(i32 ")
  assert_has(ir, "call void @mb_incref(ptr")
  assert_has(ir, "call void @mb_drop_array_view(ptr")
}

///|
test "array view bounds are checked at creation" {
  // `0 <= start <= end <= length` is enforced by an `mb_abort`
  // trap block in the generated code.
  let source =
    #|fn view_trap() -> Int {
    #|  [1, 2, 3][1:2].length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "view_trap")
  assert_has(ir, "call void @mb_abort()")
  assert_has(ir, "view_ok")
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
    "fn f(xs : Array[Int]) -> Int { let mut n = 0; for x in xs[0:1] { n = n + x }; n }",
    "for x in ... over an ArrayView or MutArrayView is not supported in the subset",
  )
  expect_failure(
    "fn f(xs : Int) -> Int { xs[0:1].length() }", "array view target: expected an Array, FixedArray or ArrayView type",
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
  assert_has(ir, "@mb_layout_MutArrayView")
  assert_has(
    ir, "call void @mb_register_layout(i32 1, i32 1, ptr @mb_layout_MutArrayView)",
  )
  assert_has(ir, "define void @mb_drop_mut_array_view(ptr")
  let riscv = riscv_of(source)
  assert_has(riscv, "call mb_struct_make_raw")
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
  assert_has(ir, "call void @mb_drop_mut_array_view(ptr")
  assert_has(ir, "call void @mb_abort()")
  // The backing array is still live: `xs` read after the writes.
  assert_has(ir, "call void @mb_incref(ptr")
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
  assert_has(ir, "call void @mb_incref(ptr")
  let parts = ir.split("call ptr @mb_struct_make_raw(i32 ")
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
  assert_has(ir, "@mb_layout_ArrayView")
  assert_has(ir, "@mb_layout_MutArrayView")
  assert_has(ir, "call void @mb_drop_array_view(ptr")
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
  assert_has(ir, "call ptr @mb_struct_make_raw(i32 ")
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
test "mut array view rejects wrong sources, immutable writes and iteration" {
  // A writable view cannot be derived from a read-only one.
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let v = xs[0:2].mut_view(start=0, end=1); v.length() }",
    "mut view target: expected an Array or MutArrayView type, found ArrayView[Int]",
  )
  // `exact_view` is MutArrayView-only.
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs.exact_view(start=0, end=1).length() }", "'.exact_view()' target: expected a MutArrayView type, found Array[Int]",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[0:2].exact_view(start=0, end=1).length() }",
    "'.exact_view()' target: expected a MutArrayView type, found ArrayView[Int]",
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
  // No iteration over a writable view either.
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let mut n = 0; let mut v = xs.mut_view(start=0, end=2); for x in v { n = n + x }; n }",
    "for x in ... over an ArrayView or MutArrayView is not supported in the subset",
  )
}
