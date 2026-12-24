///|
/// Impls whose target is not a named type: `X?` (`TyNamedArgs`
/// `"Option"`) and tuples (`TyTuple`). The dispatch key for a
/// tuple self type is its encoded type (`Tuple2_Int_String`);
/// generic tuple templates unify against the decoded receiver key.
/// `self` annotations may be tuple or `X?` spellings, checked by
/// `extract_type` equality.
test "X? Eq impl dispatches for Some/Some, None/None and mixed" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl Eq for Int with fn equal(self : Int, other : Int) -> Bool {
    #|  self == other
    #|}
    #|impl[X : Eq] Eq for X? with fn equal(self : X?, other : X?) {
    #|  match (self, other) {
    #|    (None, None) => true
    #|    (Some(x), Some(y)) => x == y
    #|    _ => false
    #|  }
    #|}
    #|fn opt_eq(a : Int?, b : Int?) -> Bool {
    #|  a.equal(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_Option__Int_equal(")
  assert_has(ir, "call i1 @impl_Eq_Option__Int_equal(")
  let riscv = riscv_of(source)
  assert_has(riscv, ".global impl_Eq_Option__Int_equal")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _impl_Eq_Option__Int_equal")
}

///|
test "X? Eq impl unannotated self is accepted" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl Eq for Int with fn equal(self : Int, other : Int) -> Bool {
    #|  self == other
    #|}
    #|impl[X : Eq] Eq for X? with fn equal(self, other : X?) {
    #|  match (self, other) {
    #|    (None, None) => true
    #|    (Some(x), Some(y)) => x == y
    #|    _ => false
    #|  }
    #|}
    #|fn opt_eq(a : Int?, b : Int?) -> Bool {
    #|  a.equal(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_Option__Int_equal(")
}

///|
test "tuple Eq impl arity 2 dispatches through element Eq impls" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl Eq for Int with fn equal(self : Int, other : Int) -> Bool {
    #|  self == other
    #|}
    #|impl Eq for String with fn equal(self : String, other : String) -> Bool {
    #|  self == other
    #|}
    #|pub impl[T0 : Eq, T1 : Eq] Eq for (T0, T1) with fn equal(
    #|  self : (T0, T1),
    #|  other : (T0, T1),
    #|) -> Bool {
    #|  self.0 == other.0 && self.1 == other.1
    #|}
    #|fn pair_eq(a : (Int, String), b : (Int, String)) -> Bool {
    #|  a.equal(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_Tuple2_Int_String_equal(")
  assert_has(ir, "call i1 @impl_Eq_Tuple2_Int_String_equal(")
  let riscv = riscv_of(source)
  assert_has(riscv, ".global impl_Eq_Tuple2_Int_String_equal")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _impl_Eq_Tuple2_Int_String_equal")
}

///|
test "tuple Eq impl arity 3 with distinct element types" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl Eq for Int with fn equal(self : Int, other : Int) -> Bool {
    #|  self == other
    #|}
    #|impl Eq for Bool with fn equal(self : Bool, other : Bool) -> Bool {
    #|  self == other
    #|}
    #|impl Eq for String with fn equal(self : String, other : String) -> Bool {
    #|  self == other
    #|}
    #|pub impl[T0 : Eq, T1 : Eq, T2 : Eq] Eq for (T0, T1, T2) with fn equal(
    #|  self : (T0, T1, T2),
    #|  other : (T0, T1, T2),
    #|) -> Bool {
    #|  self.0 == other.0 && self.1 == other.1 && self.2 == other.2
    #|}
    #|fn triple_eq(a : (Int, Bool, String), b : (Int, Bool, String)) -> Bool {
    #|  a.equal(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_Tuple3_Int_Bool_String_equal(")
  assert_has(ir, "call i1 @impl_Eq_Tuple3_Int_Bool_String_equal(")
}

///|
test "tuple Compare impl dispatches through element Compare impls" {
  let source =
    #|trait Compare {
    #|  fn compare(Self, Self) -> Int32
    #|}
    #|impl Compare for Int with fn compare(self : Int, other : Int) -> Int32 {
    #|  if self < other {
    #|    -1
    #|  } else if self > other {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|impl Compare for String with fn compare(
    #|  self : String,
    #|  other : String,
    #|) -> Int32 {
    #|  if self < other {
    #|    -1
    #|  } else if self > other {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|pub impl[T0 : Compare, T1 : Compare] Compare for (T0, T1) with fn compare(
    #|  self : (T0, T1),
    #|  other : (T0, T1),
    #|) -> Int32 {
    #|  let t0 = self.0.compare(other.0)
    #|  if t0 != 0 {
    #|    t0
    #|  } else {
    #|    self.1.compare(other.1)
    #|  }
    #|}
    #|fn pair_cmp(a : (Int, String), b : (Int, String)) -> Int32 {
    #|  a.compare(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Compare_Tuple2_Int_String_compare(")
  assert_has(ir, "call i32 @impl_Compare_Tuple2_Int_String_compare(")
}

///|
test "generic tuple Eq binds element constraints from the receiver" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl Eq for Int with fn equal(self : Int, other : Int) -> Bool {
    #|  self == other
    #|}
    #|pub impl[T0 : Eq, T1 : Eq] Eq for (T0, T1) with fn equal(
    #|  self : (T0, T1),
    #|  other : (T0, T1),
    #|) -> Bool {
    #|  self.0 == other.0 && self.1 == other.1
    #|}
    #|fn use_pair_eq() -> Bool {
    #|  (1, 2).equal((1, 2))
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_Tuple2_Int_Int_equal(")
}

///|
test "tuple impl rejects a self annotation naming a different type" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl[T0 : Eq, T1 : Eq] Eq for (T0, T1) with fn equal(
    #|  self : (T1, T0),
    #|  other : (T0, T1),
    #|) -> Bool {
    #|  true
    #|}
  expect_failure(source, "self annotation must name the impl type")
}

///|
test "tuple impl rejects an impl type parameter not determined by the self type" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl[T0 : Eq, T1 : Eq, T2 : Eq] Eq for (T0, T1) with fn equal(
    #|  self : (T0, T1),
    #|  other : (T0, T1),
    #|) -> Bool {
    #|  true
    #|}
  expect_failure(
    source, "impl type parameter 'T2' of 'Eq.equal' is not determined by the self type",
  )
}

///|
test "zero-parameter tuple Default impl registers and dispatches" {
  let source =
    #|trait Default {
    #|  fn default() -> Self
    #|}
    #|impl Default for Int with fn default() {
    #|  0
    #|}
    #|impl Default for String with fn default() {
    #|  ""
    #|}
    #|pub impl[A : Default, B : Default] Default for (A, B) with fn default() {
    #|  (0, "")
    #|}
    #|fn make_pair() -> (Int, String) {
    #|  (1, "x").default()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Default_Tuple2_Int_String_default(")
  assert_has(ir, "call ptr @impl_Default_Tuple2_Int_String_default(")
}

///|
test "tuple Hash impl dispatches hasher.combine through element Hash impls" {
  let source =
    #|struct Hasher[T] {
    #|  state : T
    #|}
    #|trait Hash {
    #|  fn hash_combine(Self, Hasher[Int]) -> Unit
    #|}
    #|trait Combine {
    #|  fn combine(Self, Int) -> Unit
    #|}
    #|impl Combine for Hasher[Int] with fn combine(
    #|  self : Hasher[Int],
    #|  v : Int,
    #|) -> Unit {
    #|  ()
    #|}
    #|impl Hash for Int with fn hash_combine(
    #|  self : Int,
    #|  hasher : Hasher[Int],
    #|) -> Unit {
    #|  hasher.combine(self)
    #|}
    #|pub impl[A : Hash, B : Hash] Hash for (A, B) with fn hash_combine(
    #|  self : (A, B),
    #|  hasher : Hasher[Int],
    #|) {
    #|  let (a, b) = self
    #|  hasher.combine(a)
    #|  hasher.combine(b)
    #|}
    #|fn hash_pair(p : (Int, Int), h : Hasher[Int]) -> Unit {
    #|  p.hash_combine(h)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @impl_Hash_Tuple2_Int_Int_hash_combine(")
  assert_has(ir, "call void @impl_Hash_Tuple2_Int_Int_hash_combine(")
}

///|
test "nested tuple receiver dispatches to the nested tuple impl" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl Eq for Int with fn equal(self : Int, other : Int) -> Bool {
    #|  self == other
    #|}
    #|pub impl[T0 : Eq, T1 : Eq] Eq for (T0, T1) with fn equal(
    #|  self : (T0, T1),
    #|  other : (T0, T1),
    #|) -> Bool {
    #|  self.0.equal(other.0) && self.1 == other.1
    #|}
    #|fn nested_eq(a : ((Int, Int), Int), b : ((Int, Int), Int)) -> Bool {
    #|  a.equal(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_Tuple2_Tuple2_Int_Int_Int_equal(")
}

///|
test "tuple impl with an undeclared type parameter is rejected at extraction" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl[T0 : Eq] Eq for (T0, T9) with fn equal(
    #|  self : (T0, T9),
    #|  other : (T0, T9),
    #|) -> Bool {
    #|  true
    #|}
  expect_failure(
    source, "impl 'Eq.equal' self type mentions type parameter 'T9'",
  )
}

///|
test "concrete tuple Eq impl with no quantifiers registers under its encoding" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl Eq for (Int, Bool) with fn equal(
    #|  self : (Int, Bool),
    #|  other : (Int, Bool),
    #|) -> Bool {
    #|  self.0 == other.0 && self.1 == other.1
    #|}
    #|fn concrete_pair_eq(a : (Int, Bool), b : (Int, Bool)) -> Bool {
    #|  a.equal(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_Tuple2_Int_Bool_equal(")
  assert_has(ir, "call i1 @impl_Eq_Tuple2_Int_Bool_equal(")
}

///|
test "tuple Eq call on an unimplemented element type is rejected" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl Eq for Int with fn equal(self : Int, other : Int) -> Bool {
    #|  self == other
    #|}
    #|pub impl[T0 : Eq, T1 : Eq] Eq for (T0, T1) with fn equal(
    #|  self : (T0, T1),
    #|  other : (T0, T1),
    #|) -> Bool {
    #|  self.0 == other.0 && self.1 == other.1
    #|}
    #|fn bad(a : (Int, Double), b : (Int, Double)) -> Bool {
    #|  a.equal(b)
    #|}
  expect_failure(
    source, "type 'Double' does not implement trait 'Eq' required by type parameter 'T1'",
  )
}
