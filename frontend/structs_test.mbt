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
  assert_has(ir, "call ptr @mb_struct_make_raw(i32 0, i32 8)")
  assert_has(ir, "getelementptr { i32, i32 }, ptr")
  assert_has(ir, "store i32 3, ptr")
  assert_has(ir, "store i32 4, ptr")
  assert_has(ir, "load i32, ptr")
  assert_has(ir, "call void @mb_incref(ptr")
  assert_has(ir, "call void @mb_decref(ptr")
  let riscv = riscv_of(source)
  assert_has(riscv, ".global point_sum")
  assert_has(riscv, "call mb_struct_make_raw")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _point_sum")
  assert_has(aarch64, "bl _mb_struct_make_raw")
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
test "struct field assignment requires a let mut binding and a mut field" {
  let decl =
    #|struct Point {
    #|  x : Int
    #|  mut y : Int
    #|}
  expect_failure(
    decl + "\nfn f() -> Int { let p = Point::{ x: 1, y: 2 }\n  p.y = 9\n  p.y }",
    "cannot assign field '.y' of immutable variable 'p'; use 'let mut'",
  )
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
  assert_has(ir, "define void @mb_drop_Outer(ptr %p)")
  assert_has(ir, "define void @mb_drop_Inner(ptr %p)")
  assert_has(ir, "define void @mb_drop_Choice(ptr %p)")
  assert_has(ir, "call void @mb_drop_Outer(ptr")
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
  assert_has(ir, "define void @mb_drop_Handler(ptr %p)")
  assert_has(ir, "call void @mb_drop_closure_env(ptr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
