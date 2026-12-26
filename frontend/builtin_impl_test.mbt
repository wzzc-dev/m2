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
/// A `#derive(Eq)` enum synthesizes an `equal` impl: the
/// registration pass sees the derived impl and dot calls dispatch
/// through it, comparing the variant tag and the payload fields.
test "derive Eq on an enum synthesizes an equal impl" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|#derive(Eq)
    #|enum Shape {
    #|  Point
    #|  Circle(Int32, String)
    #|  Rect(Int32, Int32)
    #|}
    #|fn same_shape(a : Shape, b : Shape) -> Bool {
    #|  a.equal(b)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i1 @impl_Eq_Shape_equal(ptr %self, ptr %__derived_other)",
  )
  assert_has(ir, "call i1 @impl_Eq_Shape_equal(")
}

///|
/// A derived enum's payload field of another derived enum compares
/// through the inner enum's derived `equal`, and labelled/mut
/// payload fields compare like positional ones.
test "derive Eq recurses into derived enum payload fields" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|#derive(Eq)
    #|enum Path {
    #|  Root
    #|  Key(Path, mut key~ : String)
    #|  Index(Path, mut index~ : Int32)
    #|}
    #|fn same_path(a : Path, b : Path) -> Bool {
    #|  a.equal(b)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i1 @impl_Eq_Path_equal(ptr %self, ptr %__derived_other)",
  )
  // The recursive field comparison lowers to a call from inside
  // the synthesized body: one per variant whose first field is a
  // `Path` (Key and Index), plus the caller's own call.
  let mut calls = 0
  for line in ir.split("\n").to_array() {
    if line.contains("call i1 @impl_Eq_Path_equal(") {
      calls = calls + 1
    }
  }
  if calls != 3 {
    fail(
      "expected 3 call sites of @impl_Eq_Path_equal, found " + calls.to_string(),
    )
  }
}

///|
/// Deriving a trait other than Eq is rejected at extraction, and a
/// hand-written Eq impl for a derived enum collides with the
/// synthesized one.
test "derive Eq rejects other traits and duplicate impls" {
  let show_src =
    #|trait Show {
    #|  fn to_string(Self) -> String
    #|}
    #|#derive(Show)
    #|enum Token {
    #|  A
    #|  B(Int)
    #|}
  expect_failure(
    show_src, "deriving trait 'Show' on enum 'Token' is not supported in the subset",
  )
  let dup_src =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|#derive(Eq)
    #|enum Pair {
    #|  Mk(Int, Int)
    #|}
    #|impl Eq for Pair with fn equal(self, other) -> Bool {
    #|  true
    #|}
  expect_failure(dup_src, "duplicate impl of method 'equal' for type 'Pair'")
}

///|
/// A `#derive(Eq)` struct synthesizes an `equal` impl comparing
/// each field; a field of a derived-enum type recurses through
/// the enum's derived `equal` dot call.
test "derive Eq on a struct synthesizes an equal impl" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|#derive(Eq)
    #|enum Kind {
    #|  A
    #|  B(Int)
    #|}
    #|#derive(Eq)
    #|struct Position {
    #|  line : Int32
    #|  column : Int32
    #|  kind : Kind
    #|}
    #|fn same_pos(a : Position, b : Position) -> Bool {
    #|  a.equal(b)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i1 @impl_Eq_Position_equal(ptr %self, ptr %__derived_other)",
  )
  assert_has(ir, "call i1 @impl_Eq_Position_equal(")
  assert_has(ir, "call i1 @impl_Eq_Kind_equal(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// Deriving a trait other than Eq on a struct is rejected at
/// extraction, and a field-less derived struct compares equal
/// unconditionally.
test "derive Eq on a struct rejects other traits" {
  let show_src =
    #|trait Show {
    #|  fn to_string(Self) -> String
    #|}
    #|#derive(Show)
    #|struct Token {
    #|  value : Int
    #|}
  expect_failure(
    show_src, "deriving trait 'Show' on struct 'Token' is not supported in the subset",
  )
  let single_src =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|#derive(Eq)
    #|struct Single {
    #|  value : Int
    #|}
    #|fn same_single(a : Single, b : Single) -> Bool {
    #|  a.equal(b)
    #|}
  let ir = ir_of(single_src)
  assert_has(
    ir, "define i1 @impl_Eq_Single_equal(ptr %self, ptr %__derived_other)",
  )
}

///|
/// A `#derive(ToJson)` struct synthesizes a `to_json` impl
/// producing `["field", field.to_json(), ...]`; the trait's
/// `Json` return type is inherited.
test "derive ToJson on a struct synthesizes a to_json impl" {
  let source =
    #|trait ToJson {
    #|  fn to_json(Self) -> Json
    #|}
    #|enum Json {
    #|  Null
    #|  String(String)
    #|  Array(Array[Json])
    #|}
    #|impl ToJson for Int with fn to_json(self : Int) -> Json {
    #|  String(self.to_string())
    #|}
    #|#derive(ToJson)
    #|struct Position {
    #|  line : Int
    #|  column : Int
    #|}
    #|fn encode(p : Position) -> Json {
    #|  p.to_json()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_ToJson_Position_to_json(ptr %self)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// A `#derive(ToJson)` enum matches on the variant, producing
/// `["Variant", arg.to_json(), ...]` (just the name for a
/// payload-free variant).
test "derive ToJson on an enum synthesizes a to_json impl" {
  let source =
    #|trait ToJson {
    #|  fn to_json(Self) -> Json
    #|}
    #|enum Json {
    #|  Null
    #|  String(String)
    #|  Array(Array[Json])
    #|}
    #|impl ToJson for Int with fn to_json(self : Int) -> Json {
    #|  String(self.to_string())
    #|}
    #|#derive(ToJson)
    #|enum Shape {
    #|  Point
    #|  Circle(Int)
    #|}
    #|fn encode(s : Shape) -> Json {
    #|  s.to_json()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_ToJson_Shape_to_json(ptr %self)")
  let _ = riscv_of(source)
}
