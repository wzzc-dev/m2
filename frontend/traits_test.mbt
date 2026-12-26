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
  expect_failure(
    "trait T { m(x : Int) -> Int }", "first parameter of trait method 'm' must be 'self : Self'",
  )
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

///|
test "trait method error types are inherited by impls that omit the clause" {
  // A named `raise <Name>` on the trait method: the impl header
  // omits the clause (the parser reports `NoErrorType`), so the
  // impl body may call fallible helpers and raise through the
  // inherited effect, and a non-try caller is rejected.
  let source =
    #|struct Point {
    #|  x : Int
    #|}
    #|trait Lookup {
    #|  lookup(self : Self, key : Int) -> Int raise Failure
    #|}
    #|impl Lookup for Point with lookup(self, key : Int) {
    #|  if key < 0 {
    #|    raise Failure("negative key")
    #|  } else {
    #|    self.x + key
    #|  }
    #|}
    #|fn lookup_or_zero(p : Point, key : Int) -> Int {
    #|  try p.lookup(key) catch {
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Lookup_Point_lookup(ptr %self, i32 %key)")
  assert_has(ir, "define i32 @lookup_or_zero(ptr %p, i32 %key)")
  // An impl that omits the clause inherits `raise Failure`, so a
  // raise? caller calling it is rejected with the effect-mismatch
  // diagnostic (the subset's plain-caller check is promotion-based,
  // so the effect mismatch is the observable rejection).
  expect_failure(
    source + "\nfn bad(p : Point, key : Int) -> Int raise? { p.lookup(key) }",
    "wanted ?Error, has Error",
  )
}

///|
test "trait method bare raise and raise? clauses extract and check" {
  // Bare `raise` on the trait method maps to the default Failure
  // effect; `raise?` keeps the distinct MaybeError effect. Impls
  // omit the clause and inherit either form.
  let source =
    #|struct Point {
    #|  x : Int
    #|}
    #|trait Parse {
    #|  parse(self : Self, text : String) -> Int raise
    #|}
    #|impl Parse for Point with parse(self, text : String) {
    #|  let _ = self
    #|  parse_int(text)
    #|}
    #|trait Maybe {
    #|  maybe(self : Self, text : String) -> Int raise?
    #|}
    #|impl Maybe for Point with maybe(self, text : String) {
    #|  let _ = self
    #|  42
    #|}
    #|fn use_parse(p : Point, text : String) -> Int {
    #|  try p.parse(text) catch {
    #|    _ => 0
    #|  }
    #|}
    #|fn use_maybe(p : Point, text : String) -> Int {
    #|  p.maybe(text)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Parse_Point_parse(ptr %self, ptr %text)")
  assert_has(ir, "define i32 @impl_Maybe_Point_maybe(ptr %self, ptr %text)")
  assert_has(ir, "define i32 @use_parse(ptr %p, ptr %text)")
  assert_has(ir, "define i32 @use_maybe(ptr %p, ptr %text)")
}

///|
test "non-receiver trait method with Self return extracts and checks" {
  // `FromJson::from_json(Json, DecodeContext) -> Self`: the first
  // parameter is data, not `Self`; the static `Trait::method`
  // form supplies the receiver separately.
  let source =
    #|struct Ctx {
    #|  depth : Int
    #|}
    #|trait Decode {
    #|  decode(json : Int, ctx : Ctx) -> Self raise
    #|}
    #|impl Decode for Ctx with decode(self, json, ctx : Ctx) {
    #|  { depth: json + ctx.depth }
    #|}
    #|fn decode_ctx(json : Int, ctx : Ctx) -> Ctx {
    #|  try Decode::decode(json, ctx) catch {
    #|    _ => ctx
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Decode_Ctx_decode(i32 %json, ptr %ctx)")
  assert_has(ir, "define ptr @decode_ctx(i32 %json, ptr %ctx)")
}
