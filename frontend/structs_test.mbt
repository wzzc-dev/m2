///|
test "struct literal, field access and field assignment lower to headed heap objects" {
  let source =
    #|struct Point {
    #|  x : Int
    #|  mut y : Int
    #|}
    #|fn point_sum() -> Int {
    #|  let p = Point::{ x: 3, y: 4 }
    #|  p.x + p.y
    #|}
    #|fn point_move() -> Int {
    #|  let mut p = Point::{ x: 1, y: 2 }
    #|  p.y = p.y + 10
    #|  p.y += 5
    #|  p.x + p.y
    #|}
    #|fn point_return(p : Point) -> Int {
    #|  p.x * 10 + p.y
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @point_sum()")
  assert_has(ir, "define i32 @point_move()")
  assert_has(ir, "define i32 @point_return(ptr %p)")
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 0, i32 8)")
  assert_has(ir, "getelementptr { i32, i32 }, ptr")
  assert_has(ir, "store i32 3, ptr")
  assert_has(ir, "store i32 4, ptr")
  assert_has(ir, "load i32, ptr")
  assert_has(ir, "call void @moonbit_incref(ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
  let riscv = riscv_of(source)
  assert_has(riscv, ".global point_sum")
  assert_has(riscv, "call mb_regular_make_raw")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _point_sum")
  assert_has(aarch64, "bl _mb_regular_make_raw")
}

///|
test "struct literals require the exact field set and matching types" {
  let decl =
    #|struct Point {
    #|  x : Int
    #|  mut y : Int
    #|}
  expect_failure(
    decl + "\nfn f() -> Int { let p = Point::{ x: 1, x: 2 }\n  p.x }",
    "duplicate field 'x' in struct 'Point' literal",
  )
  expect_failure(
    decl + "\nfn f() -> Int { let p = Point::{ x: 1, y: 2, z: 3 }\n  p.x }",
    "struct 'Point' expects 2 field(s), got 3",
  )
  expect_failure(
    decl + "\nfn f() -> Int { let p = Point::{ x: 1, y: true }\n  p.x }",
    "field 'y' of struct 'Point': expected Int, found Bool",
  )
  expect_failure(
    decl + "\nfn f() -> Int { let p = Point::{ x: 1, y: 2 }\n  p.z }",
    "struct 'Point' has no field 'z'",
  )
  expect_failure(
    decl + "\nfn f() -> Int { let p = Missing::{ x: 1 }\n  p.x }",
    "unknown struct type 'Missing'",
  )
  expect_failure(
    decl + "\nfn f() -> Int { let x = 1\n  x.y }",
    "field access '.y' on a non-struct value of type Int",
  )
}

///|
test "wide literal in a comparison narrows to the other operand" {
  // `len - position >= 0xfffffff0` (crc32): a wide literal
  // compared against an `Int` takes the low 32 bits as `Int`
  // (-16), not an out-of-range rejection.
  let source =
    #|fn remains(len : Int, position : Int) -> Bool {
    #|  len - position >= 0xfffffff0
    #|}
    #|fn aligned(len : Int, position : Int) -> Bool {
    #|  len - position >= 0xfffffc00
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @remains(i32 %len, i32 %position)")
  assert_has(ir, "define i1 @aligned(i32 %len, i32 %position)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "struct literal field narrows a wide literal to the field type" {
  // `{ state: 0xFFFFFFFF }` for a `UInt32` field: the field
  // expression is hinted with the declared field type, so the
  // wide literal keeps its low 32 bits (crc32's `Crc32()`).
  let source =
    #|struct Crc32 {
    #|  mut state : UInt32
    #|}
    #|fn Crc32::Crc32() -> Crc32 { { state: 0xFFFFFFFF, } }
    #|fn Crc32::finish(self : Crc32) -> UInt32 { self.state ^ 0xFFFFFFFF }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Crc32__Crc32()")
  assert_has(ir, "define i32 @Crc32__finish(ptr %self)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "struct parameter field writes reach the shared heap object" {
  // Core mutates the receiver's `mut` fields directly in a
  // method body (`self.buf_len += 1`, `self.state = ...` in
  // `Md5::update`): a struct parameter is a local binding whose
  // heap object is shared with the caller, so the write must be
  // accepted and reach the same object.
  let source =
    #|struct Acc {
    #|  mut count : Int
    #|  mut total : Int
    #|}
    #|fn bump(acc : Acc, by : Int) -> Unit {
    #|  acc.count += 1
    #|  acc.total += by
    #|}
    #|fn main_acc() -> Int {
    #|  let mut acc = Acc::{ count: 0, total: 0 }
    #|  bump(acc, 7)
    #|  acc.count * 100 + acc.total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @bump(ptr %acc, i32 %by)")
  assert_has(ir, "define i32 @main_acc()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "struct field assignment requires a let mut binding and a mut field" {
  let decl =
    #|struct Point {
    #|  x : Int
    #|  mut y : Int
    #|}
  // A plain `let` of a struct with a `mut` field is cell-backed,
  // so field assignment through it is accepted (see
  // `mut_field_via_let` below); a non-mut field still rejects.
  let ir = ir_of(
    decl + "\nfn f() -> Int { let p = Point::{ x: 1, y: 2 }\n  p.y = 9\n  p.y }",
  )
  assert_has(ir, "define i32 @f()")
  expect_failure(
    decl +
    "\nfn f() -> Int { let mut p = Point::{ x: 1, y: 2 }\n  p.x = 9\n  p.x }",
    "field 'x' of struct 'Point' is not mutable",
  )
  expect_failure(
    decl +
    "\nfn f() -> Int { let mut p = Point::{ x: 1, y: 2 }\n  p.z = 9\n  p.y }",
    "struct 'Point' has no field 'z'",
  )
  expect_failure(
    decl +
    "\nfn f() -> Int { let mut p = Point::{ x: 1, y: 2 }\n  p.y = true\n  p.y }",
    "field 'y' of struct 'Point': expected Int, found Bool",
  )
}

///|
test "push on a non-mut Array field mutates the heap shell in place" {
  // Corpus `SliceProbe::slice` does `self.events.push("slice")`
  // on a plain `events : Array[String]` field: the `Array` shell
  // is a heap object, so the push needs no `mut` declaration and
  // no store-back, unlike field assignment (`p.x = 9`, still
  // rejected above).
  let decl =
    #|priv struct Holder {
    #|  events : Array[String]
    #|}
    #|fn Holder::record(self : Holder) -> Unit {
    #|  self.events.push("slice")
    #|}
    #|fn make_holder() -> Holder { Holder::{ events: [] } }
  let ir = ir_of(decl)
  assert_has(ir, "define void @Holder__record(ptr %self)")
  assert_has(ir, "define ptr @make_holder()")
  let _ = riscv_of(decl)
  let _ = aarch64_of(decl)
  // A non-Array field with no declared `push` still rejects.
  expect_failure(
    #|struct Counter {
    #|  count : Int
    #|}
    #|fn Counter::bump(self : Counter) -> Unit { self.count.push(1) }
    ,
    "must be an Array in the subset",
  )
}

///|
test "struct fields support nested heap types (String, Array, struct, enum)" {
  let source =
    #|struct Inner {
    #|  x : Int
    #|}
    #|enum Choice {
    #|  Pick(Int)
    #|  Skip
    #|}
    #|struct Outer {
    #|  label : String
    #|  tags : Array[String]
    #|  inner : Inner
    #|  choice : Choice
    #|  mut nums : Array[Int]
    #|}
    #|fn outer_label_len() -> Int {
    #|  let o = Outer::{ label: "ab", tags: ["x", "yz"], inner: Inner::{ x: 5 }, choice: Pick(3), nums: [1, 2] }
    #|  o.label.length()
    #|}
    #|fn outer_inner_x() -> Int {
    #|  let o = Outer::{ label: "a", tags: ["t"], inner: Inner::{ x: 7 }, choice: Skip, nums: [9] }
    #|  o.inner.x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @outer_label_len()")
  assert_has(ir, "define i32 @outer_inner_x()")
  assert_has(ir, "call void @moonbit_decref(ptr")
}

///|
test "struct field of function type lowers to kind-3 closure field" {
  let source =
    #|struct Handler {
    #|  mut f : (Int) -> Int
    #|  n : Int
    #|}
    #|
    #|fn handler_apply() -> Int {
    #|  let mut h = Handler::{ f: (x : Int) => x + 1, n: 10 }
    #|  let a = h.f(5)
    #|  h.f = (x : Int) => x * 10
    #|  a + h.f(2) + h.n
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @handler_apply()")
  assert_has(ir, "call void @moonbit_decref(ptr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "record patterns destructure structs in match" {
  let source =
    #|struct Point {
    #|  x : Int
    #|  y : Int
    #|}
    #|fn sum_x(p : Point) -> Int {
    #|  match p {
    #|    { x, y: _ } => x
    #|  }
    #|}
    #|fn both(p : Point) -> Int {
    #|  match p {
    #|    { x: a, y: b } => a * 10 + b
    #|  }
    #|}
    #|fn open(p : Point) -> Int {
    #|  match p {
    #|    { x, .. } => x + 1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @sum_x(ptr %p)")
  assert_has(ir, "define i32 @both(ptr %p)")
  assert_has(ir, "define i32 @open(ptr %p)")
  let _ = riscv_of(source)
}

///|
test "record patterns reject unknown fields and non-struct scrutinees" {
  let decl =
    #|struct Point {
    #|  x : Int
    #|  y : Int
    #|}
  expect_failure(
    decl + "\nfn f(p : Point) -> Int { match p { { x, z: _ } => x } }",
    "record pattern field 'z' is not a field of struct 'Point'",
  )
  expect_failure(
    decl +
    "\nfn f(p : Int) -> Int {\n  match p {\n    { x: _ } => 1\n    _ => 2\n  }\n}",
    "record pattern cannot match a Int scrutinee",
  )
  expect_failure(
    decl +
    "\nfn f(p : Point) -> Int {\n  match p {\n    { x: true, y: _ } => 1\n    _ => 2\n  }\n}",
    "boolean literal pattern cannot match a Int scrutinee",
  )
}
