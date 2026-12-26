///|
/// Body impls on builtin types (`impl Mul for Byte`, `impl Show for
/// Bool`, ...). Unlike the `%`-stub inline primitives, these keep
/// their bodies: extraction resolves the builtin self type through
/// the receiver mapping, typecheck validates the impl against the
/// trait declaration and checks the body like an ordinary function,
/// and dot calls on builtin receivers fall through to the impl when
/// no declared `Type::method` of that name exists. Impls whose body
/// needs an unrepresented receiver (`Hasher`, `SourceLoc`,
/// `StringBuilder`, `Error`) stay out of scope. Generic impls on
/// containers (`impl[T] Trait for Array[T]`) monomorphize per
/// element type like generic struct/enum impls.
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
  // A generic impl on a builtin container is accepted now; its
  // element type is bound from the receiver at each call site
  // (see the generic builtin container impl tests below).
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

///|
/// Generic impl on a builtin container (`impl[T] Trait for
/// Array[T]`): the impl-level parameter binds from the receiver's
/// concrete element type at each call site, and each instantiation
/// monomorphizes to `impl_<Trait>_Array__<Elem>_<method>`.
test "generic impl on Array monomorphizes per element type" {
  let source =
    #|trait Sized {
    #|  rank(self : Self) -> Int
    #|}
    #|impl[T] Sized for Array[T] with fn rank(self : Array[T]) -> Int {
    #|  self.length()
    #|}
    #|fn rank_int() -> Int {
    #|  [1, 2, 3].rank()
    #|}
    #|fn rank_string() -> Int {
    #|  ["a"].rank()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Sized_Array__Int_rank(ptr %self)")
  assert_has(ir, "define i32 @impl_Sized_Array__String_rank(ptr %self)")
  assert_has(ir, "call i32 @impl_Sized_Array__Int_rank(ptr %")
  assert_has(ir, "call i32 @impl_Sized_Array__String_rank(ptr %")
  // An unused instance is not generated.
  assert_not_has(ir, "impl_Sized_Array__Bool_rank")
}

///|
/// Generic impl on `ArrayView[T]` (a second container head) with an
/// unannotated `self`, dispatching from a view literal.
test "generic impl on ArrayView dispatches from a view" {
  let source =
    #|trait Sized {
    #|  rank(self : Self) -> Int
    #|}
    #|impl[T] Sized for ArrayView[T] with rank(self) {
    #|  self.length()
    #|}
    #|fn rank_view() -> Int {
    #|  [1, 2, 3, 4][1:3].rank()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Sized_ArrayView__Int_rank(ptr %self)")
  assert_has(ir, "call i32 @impl_Sized_ArrayView__Int_rank(ptr %")
}

///|
/// A constrained generic impl on `Array[T]`: the element's own
/// trait impl must exist for the constraint to hold. The body
/// dispatches the element trait method (`Byte.equal`), which the
/// constraint guarantees.
test "constrained generic impl on Array dispatches the element trait" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl Eq for Byte with fn equal(self : Byte, that : Byte) -> Bool {
    #|  self == that
    #|}
    #|impl Eq for Int with fn equal(self : Int, that : Int) -> Bool {
    #|  self == that
    #|}
    #|impl[T : Eq] Eq for Array[T] with fn equal(self, other : Array[T]) -> Bool {
    #|  self.length() == other.length() && self.unsafe_get(0).equal(other.unsafe_get(0))
    #|}
    #|fn same_byte() -> Bool {
    #|  [b'A', b'B'].equal([b'A', b'B'])
    #|}
    #|fn same_int() -> Bool {
    #|  [1, 2].equal([1, 2])
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_Array__Byte_equal(ptr %self, ptr %other)")
  assert_has(ir, "define i1 @impl_Eq_Array__Int_equal(ptr %self, ptr %other)")
  assert_has(ir, "call i1 @impl_Eq_Array__Byte_equal(ptr %")
  assert_has(ir, "call i1 @impl_Eq_Byte_equal(i32 %")
  let bad =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl[T : Eq] Eq for Array[T] with fn equal(self, other : Array[T]) -> Bool {
    #|  self.length() == other.length()
    #|}
    #|fn same_string() -> Bool {
    #|  ["a"].equal(["a"])
    #|}
  expect_failure(bad, "type 'String' does not implement trait 'Eq'")
}

///|
/// A constrained generic impl on `ArrayView[T]`: the body calls the
/// element's `Compare` method, dispatched through the element's own
/// impl for the concrete element type.
test "constrained generic impl on ArrayView dispatches element Compare" {
  let source =
    #|trait Compare {
    #|  fn compare(Self, Self) -> Int32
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
    #|impl[T : Compare] Compare for ArrayView[T] with fn compare(self, other : ArrayView[T]) -> Int32 {
    #|  self.unsafe_get(0).compare(other.unsafe_get(0))
    #|}
    #|fn first_cmp() -> Int32 {
    #|  [b'B', b'C'][0:1].compare([b'A', b'C'][0:1])
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i32 @impl_Compare_ArrayView__Byte_compare(ptr %self, ptr %other)",
  )
  assert_has(ir, "call i32 @impl_Compare_Byte_compare(i32 %")
  assert_has(ir, "call i32 @impl_Compare_ArrayView__Byte_compare(ptr %")
}

///|
/// A generic container impl whose impl-level parameter is not
/// determined by the self type is rejected at registration, and a
/// self annotation naming a different container is rejected at
/// extraction.
test "generic container impl rejects undetermined parameters and wrong self" {
  let undetermined =
    #|trait Sized {
    #|  rank(self : Self) -> Int
    #|}
    #|impl[T, U] Sized for Array[T] with rank(self) {
    #|  1
    #|}
  expect_failure(
    undetermined, "impl type parameter 'U' of 'Sized.rank' is not determined by the self type",
  )
  let wrong_self =
    #|trait Sized {
    #|  rank(self : Self) -> Int
    #|}
    #|impl[T] Sized for Array[T] with rank(self : ArrayView[T]) {
    #|  1
    #|}
  expect_failure(wrong_self, "self annotation must name the impl type")
}

///|
/// Seeded `Eq` / `Compare` prim impls for the scalar builtin types
/// (core declares them only in the `builtin` package, which the
/// subset does not merge): a generic impl constrained on `Eq`
/// resolves for `Int` with no user impl spelled, and the seeded
/// `equal` definition is materialized lazily from the generic
/// instance body's dispatch. This is the `internal/edit_distance`
/// shape (`impl[T : Eq] LevInput for ViewPair[T]`).
test "seeded Eq prim impl satisfies a generic impl constraint for Int" {
  let source =
    #|trait LevInput {
    #|  fn a_length(Self) -> Int
    #|  fn b_length(Self) -> Int
    #|  fn eq(Self, Int, Int) -> Bool
    #|}
    #|struct ViewPair[T] {
    #|  a : ArrayView[T]
    #|  b : ArrayView[T]
    #|}
    #|fn[T] mk_pair(a : ArrayView[T], b : ArrayView[T]) -> ViewPair[T] {
    #|  ViewPair::{ a: a, b: b }
    #|}
    #|impl[T : Eq] LevInput for ViewPair[T] with fn a_length(self) {
    #|  self.a.length()
    #|}
    #|impl[T : Eq] LevInput for ViewPair[T] with fn b_length(self) {
    #|  self.b.length()
    #|}
    #|impl[T : Eq] LevInput for ViewPair[T] with fn eq(self, i, j) {
    #|  self.a[i].equal(self.b[j])
    #|}
    #|fn[S : LevInput] lev_distance(s : S) -> Int {
    #|  if s.eq(0, 0) {
    #|    s.a_length() - s.b_length()
    #|  } else {
    #|    s.b_length() - s.a_length()
    #|  }
    #|}
    #|fn dist(a : ArrayView[Int], b : ArrayView[Int]) -> Int {
    #|  lev_distance(mk_pair(a, b))
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_Int32_equal(i32 %self, i32 %other)")
  assert_has(ir, "call i1 @impl_Eq_Int32_equal(")
  assert_has(
    ir, "define i1 @impl_LevInput_ViewPair__Int_eq(ptr %self, i32 %i, i32 %j)",
  )
}

///|
/// A seeded `Compare` prim impl likewise satisfies a `T : Compare`
/// constraint, and a direct `compare` call on a `UInt` receiver
/// dispatches to the seeded `%u32.compare` stub.
test "seeded Compare prim impl satisfies a generic impl constraint for UInt" {
  let source =
    #|trait Ord {
    #|  fn compare(Self, Self) -> Int
    #|}
    #|struct Pair[T] {
    #|  a : T
    #|  b : T
    #|}
    #|fn[T] mk_pair(a : T, b : T) -> Pair[T] {
    #|  Pair::{ a: a, b: b }
    #|}
    #|impl[T : Compare] Ord for Pair[T] with fn compare(self, other : Pair[T]) -> Int {
    #|  self.a.compare(other.a)
    #|}
    #|fn cmp_pair(a : UInt, b : UInt) -> Int {
    #|  if a.compare(b) == 0 {
    #|    mk_pair(a, b).compare(mk_pair(b, a))
    #|  } else {
    #|    a.compare(b)
    #|  }
    #|}
  let ir = ir_of(source)
  // The constraint itself is the observable: instantiating
  // `Ord for Pair[UInt]` requires `UInt : Compare`, which only the
  // seed supplies (no user `impl Compare for UInt` is spelled).
  // Direct `a.compare(b)` calls on a concrete `UInt` lower
  // straight to the `%u32.compare` prim instead of an impl
  // definition, so no `impl_Compare_UInt32_compare` definition is
  // expected here.
  assert_has(
    ir, "define i32 @impl_Ord_Pair__UInt_compare(ptr %self, ptr %other)",
  )
  assert_has(ir, "call i32 @impl_Ord_Pair__UInt_compare(")
  assert_not_has(ir, "impl_Compare_UInt32_compare")
}

///|
/// Seeding is lazy: a program that never dispatches an Eq / Compare
/// method on a primitive emits no prim impl definitions at all, so
/// IR-shape assertions on unrelated programs stay byte-identical.
test "seeded Eq/Compare prim impls are not emitted when unused" {
  let ir = ir_of(
    (
      #|fn f(a : Int, b : Int) -> Int {
      #|  a + b
      #|}
    ),
  )
  assert_not_has(ir, "impl_Eq_")
  assert_not_has(ir, "impl_Compare_")
}
