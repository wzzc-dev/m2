///|
test "trait impl method calls lower to static impl functions" {
  let source =
    #|struct Point {
    #|  x : Int
    #|  mut y : Int
    #|}
    #|trait Greeter {
    #|  greet(self : Self) -> Int
    #|  greet_extra(self : Self, extra : Int) -> Int
    #|}
    #|impl Greeter for Point with greet(self) {
    #|  self.x + self.y
    #|}
    #|impl Greeter for Point with greet_extra(self, extra : Int) {
    #|  self.x + self.y + extra
    #|}
    #|fn greet_point() -> Int {
    #|  let p = Point::{ x: 4, y: 6 }
    #|  p.greet()
    #|}
    #|fn greet_point_extra() -> Int {
    #|  let p = Point::{ x: 4, y: 6 }
    #|  p.greet_extra(10)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Greeter_Point_greet(ptr %self)")
  assert_has(
    ir, "define i32 @impl_Greeter_Point_greet_extra(ptr %self, i32 %extra)",
  )
  assert_has(ir, "call i32 @impl_Greeter_Point_greet(ptr %")
  assert_has(ir, "call i32 @impl_Greeter_Point_greet_extra(ptr %")
  let riscv = riscv_of(source)
  assert_has(riscv, ".global impl_Greeter_Point_greet")
  assert_has(riscv, "call impl_Greeter_Point_greet")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _impl_Greeter_Point_greet")
  assert_has(aarch64, "bl _impl_Greeter_Point_greet")
}

///|
test "enum types can implement traits and call methods through enum values" {
  let source =
    #|enum Shape {
    #|  Circle(Int)
    #|  Dot
    #|}
    #|trait Sizer {
    #|  size(self : Self) -> Int
    #|}
    #|impl Sizer for Shape with size(self) {
    #|  match self {
    #|    Circle(r) => r * 2
    #|    Dot => 0
    #|  }
    #|}
    #|fn shape_size() -> Int {
    #|  Shape::Circle(21).size()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Sizer_Shape_size(ptr %self)")
  assert_has(ir, "define i32 @shape_size()")
}

///|
test "trait impls reject unknown traits, methods and duplicate impls" {
  let decl =
    #|struct Point {
    #|  x : Int
    #|  mut y : Int
    #|}
    #|trait Greeter {
    #|  greet(self : Self) -> Int
    #|}
  expect_failure(
    decl + "\nimpl Missing for Point with greet(self) { self.x }",
    "impl for unknown trait 'Missing'",
  )
  expect_failure(
    decl + "\nimpl Greeter for Point with wave(self) { self.x }",
    "trait 'Greeter' has no method 'wave'",
  )
  expect_failure(
    decl +
    "\nimpl Greeter for Point with greet(self) { self.x }\nimpl Greeter for Point with greet(self) { self.y }",
    "duplicate impl of method 'greet' for type 'Point'",
  )
  // Builtin self types are now accepted (see builtin_impl_test.mbt);
  // an `impl` for a builtin type still needs a real trait method.
  expect_failure(
    decl + "\nimpl Greeter for Int with wave(self) { 0 }",
    "trait 'Greeter' has no method 'wave'",
  )
  expect_failure(
    decl + "\nimpl Missing for Int with greet(self) { 0 }",
    "impl for unknown trait 'Missing'",
  )
}

///|
test "method calls require an impl for the receiver type" {
  let decl =
    #|struct Point {
    #|  x : Int
    #|  mut y : Int
    #|}
    #|trait Greeter {
    #|  greet(self : Self) -> Int
    #|}
  expect_failure(
    decl + "\nfn f() -> Int { let p = Point::{ x: 1, y: 2 }\n  p.greet() }",
    "no impl of method 'greet' for type 'Point'",
  )
  // Builtin receivers fall back to the impl path only when an impl
  // of the method exists; a missing impl keeps the rejection.
  expect_failure(
    decl + "\nfn f() -> Int { let x = 1\n  x.greet() }",
    "method call '.greet()' on a non-struct/non-enum value of type Int",
  )
  expect_failure(
    decl +
    "\nimpl Greeter for Point with greet(self) { self.x }\nfn f() -> Int { let p = Point::{ x: 1, y: 2 }\n  p.greet(3) }",
    "method 'greet' of 'Point' expects 0 argument(s), got 1",
  )
}

///|
test "trait methods may take a fixed-type first parameter and impls must match arity" {
  // A fixed first-parameter type (core `FromJson::from_json(Json,
  // ...)` whose receiver is the JSON value) is the return-keyed
  // dispatch shape: the first parameter is the receiver and is
  // dropped from the rest list, like `self : Self`.
  let _fixed_first = "trait T { m(self : Int) -> Int }"
  let _ = ir_of(_fixed_first)
  let _fixed_first_named = "trait T { m(x : Int) -> Int }"
  let _ = ir_of(_fixed_first_named)
  // An unannotated first parameter still needs a type: a bare
  // `_` receiver reaches extraction unannotated.
  // A trait method whose first parameter is a bare type without
  // a binder (the discard form) is accepted only when it carries
  // a type; `m(Self)` is the `Self`-keyed shape and extracts.
  let _bare_self = "trait T { m(Self) -> Int }"
  let _ = ir_of(_bare_self)
  let decl =
    #|struct Point {
    #|  x : Int
    #|  mut y : Int
    #|}
    #|trait Greeter {
    #|  greet(self : Self, extra : Int) -> Int
    #|}
  expect_failure(
    decl + "\nimpl Greeter for Point with greet(self) { self.x }",
    "has 0 parameter(s), but the trait declares 1",
  )
}
