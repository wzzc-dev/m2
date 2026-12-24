///|
/// Body impls on builtin types (`impl Mul for Byte`, `impl Show for
/// Bool`, ...). Unlike the `%`-stub inline primitives, these keep
/// their bodies: extraction resolves the builtin self type through
/// the receiver mapping, typecheck validates the impl against the
/// trait declaration and checks the body like an ordinary function,
/// and dot calls on builtin receivers fall through to the impl when
/// no declared `Type::method` of that name exists. Impls whose body
/// needs an unrepresented receiver (`Hasher`, `SourceLoc`,
/// `StringBuilder`, `Error`) stay out of scope; generic impls on
/// containers (`impl[X] Show for Array[X]`) are rejected at
/// extraction.
test "Mul impl on Byte lowers to an impl function and dispatches" {
  let source =
    #|trait Mul {
    #|  fn mul(Self, Self) -> Self
    #|}
    #|impl Mul for Byte with fn mul(self : Byte, that : Byte) -> Byte {
    #|  (self * that).to_byte()
    #|}
    #|fn twice(b : Byte) -> Byte {
    #|  b.mul(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Mul_Byte_mul(i32 %self, i32 %that)")
  assert_has(ir, "call i32 @impl_Mul_Byte_mul(")
  let riscv = riscv_of(source)
  assert_has(riscv, ".global impl_Mul_Byte_mul")
  assert_has(riscv, "call impl_Mul_Byte_mul")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _impl_Mul_Byte_mul")
  assert_has(aarch64, "bl _impl_Mul_Byte_mul")
}

///|
test "Eq impl on Byte with declared to_int and trait arity check" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl Eq for Byte with fn equal(self : Byte, that : Byte) -> Bool {
    #|  self == that
    #|}
    #|fn same(a : Byte, b : Byte) -> Bool {
    #|  a.equal(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_Byte_equal(i32 %self, i32 %that)")
  assert_has(ir, "call i1 @impl_Eq_Byte_equal(")
  expect_failure(
    source + "\nfn bad(a : Byte) -> Bool { a.equal() }",
    "method 'equal' of 'Byte' expects 1 argument(s), got 0",
  )
}

///|
test "Compare impl with bare Self trait params and inherited return" {
  let source =
    #|trait Compare {
    #|  fn compare(Self, Self) -> Int32
    #|  fn lt(Self, Self) -> Bool
    #|}
    #|impl Compare for Byte with fn compare(self : Byte, that : Byte) -> Int32 {
    #|  if self < that {
    #|    -1
    #|  } else if self > that {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|impl Compare for Byte with fn lt(x : Byte, y : Byte) {
    #|  x < y
    #|}
    #|fn less(a : Byte, b : Byte) -> Bool {
    #|  a.lt(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Compare_Byte_compare(i32 %self, i32 %that)")
  assert_has(ir, "define i1 @impl_Compare_Byte_lt(i32 %x, i32 %y)")
  assert_has(ir, "call i1 @impl_Compare_Byte_lt(")
}

///|
test "Show impls on Bool, String and Unit keep their bodies" {
  let source =
    #|trait Show {
    #|  fn to_string(Self) -> String
    #|}
    #|impl Show for Bool with fn to_string(self) {
    #|  if self {
    #|    "true"
    #|  } else {
    #|    "false"
    #|  }
    #|}
    #|impl Show for String with fn to_string(self) {
    #|  self
    #|}
    #|impl Show for Unit with fn to_string(_self) {
    #|  "()"
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Show_Bool_to_string(i1 %self)")
  assert_has(ir, "define ptr @impl_Show_String_to_string(ptr %self)")
  assert_has(ir, "define ptr @impl_Show_Unit_to_string(ptr %_self)")
}

///|
test "Default impl with zero parameters synthesizes a self binding" {
  let source =
    #|trait Default {
    #|  fn default() -> Self
    #|}
    #|impl Default for Byte with fn default() {
    #|  b'\x00'
    #|}
    #|impl Default for Int with fn default() {
    #|  0
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Default_Byte_default(i32 %self)")
  assert_has(ir, "define i32 @impl_Default_Int32_default(i32 %self)")
}

///|
test "BitAnd impl on UInt16 dispatches from a dot call" {
  let source =
    #|trait BitAnd {
    #|  fn land(Self, Self) -> Self
    #|}
    #|impl BitAnd for UInt16 with fn land(self : UInt16, that : UInt16) -> UInt16 {
    #|  self & that
    #|}
    #|fn masked(a : UInt16, b : UInt16) -> UInt16 {
    #|  a.land(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_BitAnd_UInt16_land(i32 %self, i32 %that)")
  assert_has(ir, "call i32 @impl_BitAnd_UInt16_land(")
}

///|
test "builtin impls keep trait validation and reject generic self types" {
  let decl =
    #|trait Greeter {
    #|  fn greet(self : Self) -> Int
    #|}
  // A builtin impl of a real trait method compiles (the trait
  // method is `greet` here); the same impl against a missing
  // trait or a wrong method name is rejected.
  let _ = ir_of(decl + "\nimpl Greeter for Int with greet(self) { 0 }")
  expect_failure(
    decl + "\nimpl Greeter for Int with wave(self) { 0 }",
    "trait 'Greeter' has no method 'wave'",
  )
  expect_failure(
    decl + "\nimpl Missing for Int with greet(self) { 0 }",
    "impl for unknown trait 'Missing'",
  )
  expect_failure(
    decl +
    "\nimpl Greeter for Int with greet(self) { 0 }\nimpl Greeter for Int with greet(self) { 1 }",
    "duplicate impl of method 'greet' for type 'Int32'",
  )
  expect_failure(
    decl + "\nimpl Greeter for String with greet(self : Int) { 0 }",
    "self annotation must name the impl type",
  )
  expect_failure(
    decl + "\nimpl Greeter for Int with greet(self : String) { 0 }",
    "self annotation must name the impl type",
  )
  let generic_builtin =
    #|trait Show {
    #|  fn to_string(Self) -> String
    #|}
    #|impl[X : Show] Show for Array[X] with fn to_string(self) {
    #|  ""
    #|}
  expect_failure(
    generic_builtin, "generic impl of builtin type 'Array' is not supported in the subset",
  )
  expect_failure(
    decl + "\nfn f() -> Int { let x = 1\n  x.greet() }",
    "method call '.greet()' on a non-struct/non-enum value of type Int",
  )
}

///|
test "declared Type::method wins over a same-named builtin impl" {
  let source =
    #|trait Doubler {
    #|  fn double(Self) -> Self
    #|}
    #|pub fn Byte::double(self : Byte) -> Byte {
    #|  self
    #|}
    #|impl Doubler for Byte with fn double(self : Byte) -> Byte {
    #|  self
    #|}
    #|fn twice(b : Byte) -> Byte {
    #|  b.double()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Byte__double(i32 %self)")
  assert_has(ir, "define i32 @impl_Doubler_Byte_double(i32 %self)")
  assert_has(ir, "call i32 @Byte__double(")
}
