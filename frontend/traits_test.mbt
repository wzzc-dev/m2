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
test "trait methods must take self : Self first and impls must match arity" {
  expect_failure(
    "trait T { m(self : Int) -> Int }", "first parameter of trait method 'm' must be 'self : Self'",
  )
  // A named non-`Self` first parameter is an associated
  // function's data parameter, not a receiver: it stays legal.
  let _ = ir_of("trait T { m(x : Int) -> Int }")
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
    "has 1 parameter(s), but the trait declares 1",
  )
}

///|
test "associated function impls take every parameter as data" {
  // `FromJson::from_json` has no `Self` value: the impl method's
  // first parameter is a data parameter, not a receiver.
  let source =
    #|trait Decoder {
    #|  fn decode(text : String) -> Self
    #|}
    #|pub impl Decoder for Int with fn decode(text) { text.length() }
    #|pub impl Decoder for Bool with fn decode(text : String) -> Bool {
    #|  text.length() == 0
    #|}
    #|fn make_int() -> Int { Int::decode("42") }
    #|fn make_bool() -> Bool { Bool::decode("") }
  let ir = ir_of(source)
  assert_has(
    ir, "define i32 @impl_Decoder_Int32_decode(ptr %text)",
  )
  assert_has(
    ir, "define i1 @impl_Decoder_Bool_decode(ptr %text)",
  )
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "associated function impls inherit the trait raise channel" {
  // A `raise` clause on the trait method seeds the impl's raise
  // channel even when the impl omits it.
  let source =
    #|trait Decoder {
    #|  fn decode(text : String) -> Self raise
    #|}
    #|pub impl Decoder for Int with fn decode(text) { text.length() }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Decoder_Int32_decode")
}

///|
test "type-parameter associated function call dispatches to the bound type" {
  // `T::decode` inside a generic function resolves through the
  // instantiation's binding to the concrete type's impl.
  let source =
    #|trait Decoder {
    #|  fn decode(text : String) -> Self
    #|}
    #|pub impl Decoder for Int with fn decode(text) { text.length() }
    #|pub impl Decoder for Bool with fn decode(text : String) -> Bool {
    #|  text.length() == 0
    #|}
    #|fn[T : Decoder] parse(text : String) -> T { T::decode(text) }
    #|fn use_int() -> Int { parse("42") }
    #|fn use_bool() -> Bool { parse("") }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Decoder_Int32_decode")
  assert_has(ir, "define i1 @impl_Decoder_Bool_decode")
  let _ = riscv_of(source)
}
