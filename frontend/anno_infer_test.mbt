///|
/// Unannotated top-level constants inferred from their literal
/// initializer, and unannotated impl-method parameters filled from
/// the trait declaration. The inference is deliberately narrow:
/// only initializers that fold to a literal with a unique type are
/// accepted; wide integer literals, array literals, enum
/// constructions, calls, and sibling references keep the explicit
/// annotation requirement, and ordinary function parameters still
/// require annotations.
test "anno: unannotated double constant infers Double" {
  let source =
    #|const ZERO = 0.0
    #|fn use_zero() -> Double {
    #|  ZERO
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "ZERO")
  // Double literals lower to hexadecimal bit patterns.
  assert_has(ir, "define double @use_zero()")
  assert_has(ir, "ret double 0x0")
}

///|
test "anno: unannotated int constant infers Int" {
  let source =
    #|const LIMIT = 42
    #|fn use_limit() -> Int {
    #|  LIMIT
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "LIMIT")
  assert_has(ir, "42")
}

///|
test "anno: unannotated string and bool constants infer their types" {
  let source =
    #|const NAME = "moonbit"
    #|const ENABLED = true
    #|fn use_name() -> String {
    #|  NAME
    #|}
    #|fn use_enabled() -> Bool {
    #|  ENABLED
    #|}
  let ir = ir_of(source)
  assert_has(ir, "moonbit")
  assert_has(ir, "true")
}

///|
test "anno: unannotated Int64, UInt and Float constants infer their types" {
  let source =
    #|const BIG = 42L
    #|const COUNT = 7U
    #|const RATIO = 2.5F
    #|fn use_big() -> Int64 {
    #|  BIG
    #|}
    #|fn use_count() -> UInt {
    #|  COUNT
    #|}
    #|fn use_ratio() -> Float {
    #|  RATIO
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i64 @use_big()")
  assert_has(ir, "ret i64 42")
  assert_has(ir, "define i32 @use_count()")
  assert_has(ir, "ret i32 7")
  assert_has(ir, "define float @use_ratio()")
}

///|
test "anno: negated literal constant infers its type" {
  let source =
    #|const NEG = -5
    #|fn use_neg() -> Int {
    #|  NEG
    #|}
  let ir = ir_of(source)
  assert_has(ir, "-5")
}

///|
test "anno: integer arithmetic constant infers Int" {
  let source =
    #|const TOTAL = 40 + 2
    #|fn use_total() -> Int {
    #|  TOTAL
    #|}
  let ir = ir_of(source)
  assert_has(ir, "42")
}

///|
test "anno: unannotated let constant infers its type" {
  let source =
    #|let exp_bias = 1023
    #|fn use_bias() -> Int {
    #|  exp_bias
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "exp_bias")
  assert_has(ir, "1023")
}

///|
test "anno: array literal constant still requires an annotation" {
  expect_failure(
    "const XS = [1, 2, 3]\nfn use_xs() -> Int { 0 }", "top-level constant 'XS' needs an explicit type annotation in the subset",
  )
}

///|
test "anno: wide integer literal constant still requires an annotation" {
  expect_failure(
    "const BIG = 9223372036854775807\nfn use_big() -> Int64 { 0 }", "top-level constant 'BIG' needs an explicit type annotation in the subset",
  )
}

///|
test "anno: enum construction constant still requires an annotation" {
  let source =
    #|enum Color { Red; Green; Blue }
    #|const FAV = Red
    #|fn use_fav() -> Int { 0 }
  expect_failure(
    source, "top-level constant 'FAV' needs an explicit type annotation in the subset",
  )
}

///|
test "anno: constant referencing a sibling still requires an annotation" {
  let source =
    #|const BASE = 40
    #|const TOTAL = BASE + 2
    #|fn use_total() -> Int { TOTAL }
  expect_failure(
    source, "top-level constant 'TOTAL' needs an explicit type annotation in the subset",
  )
}

///|
test "anno: ordinary function parameter still requires an annotation" {
  expect_failure(
    "fn f(x) -> Int { 0 }", "parameter 'x' needs an explicit type annotation in the subset",
  )
}

///|
test "anno: function literal parameter filled from the expected type, rejected without one" {
  // A closure passed where a function type is expected fills its
  // unannotated parameters from that type (see
  // remaining_classes_test.mbt for the generic-call form).
  let ir = ir_of(
    (
      #|fn apply(f : (Int) -> Int, x : Int) -> Int {
      #|  f(x)
      #|}
      #|fn main() -> Int {
      #|  apply(n => n * 2, 21)
      #|  }
    ),
  )
  assert_has(ir, "define i32 @main()")
  let source =
    #|fn make() -> Int {
    #|  let g = fn(x) { x }
    #|  g(1)
    #|}
  expect_failure(
    source, "unresolved type parameter '$unannotated_param': generic function was not instantiated",
  )
}

///|
test "anno: impl method parameter filled from the trait declaration" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|struct Point { x : Int; y : Int }
    #|pub impl Eq for Point with fn equal(self, other) -> Bool {
    #|  self.x == other.x && self.y == other.y
    #|}
    #|fn use_equal(a : Point, b : Point) -> Bool {
    #|  a.equal(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "impl_Eq_Point_equal")
}

///|
test "anno: impl method parameter filled even when trait is declared later" {
  let source =
    #|struct Word { value : String }
    #|pub impl Eq for Word with fn equal(self, other) -> Bool {
    #|  self.value == other.value
    #|}
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|fn use_equal(a : Word, b : Word) -> Bool {
    #|  a.equal(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "impl_Eq_Word_equal")
}

///|
test "anno: unannotated impl parameter against the synthesized Eq trait fills from the trait" {
  // `Eq` is a synthesized builtin trait, so the unannotated
  // `other` parameter fills from the trait declaration.
  let source =
    #|struct Word { value : String }
    #|pub impl Eq for Word with fn equal(self, other) -> Bool {
    #|  self.value == other.value
    #|}
  let ir = ir_of(source)
  assert_has(ir, "impl_Eq_Word_equal")
}

///|
test "anno: unannotated impl parameter against an unknown trait is rejected" {
  let source =
    #|struct Word { value : String }
    #|pub impl NotATrait for Word with fn equal(self, other) -> Bool {
    #|  self.value == other.value
    #|}
  let message = failure_of(source)
  // The registration pass rejects the unknown trait before any
  // parameter filling is attempted.
  assert_has(message, "impl for unknown trait 'NotATrait'")
}

///|
test "anno: unannotated trait parameter beyond the first is accepted" {
  let source =
    #|trait Hasher2 {
    #|  fn combine(Self, Int) -> Unit
    #|}
    #|struct Acc { total : Int }
    #|pub impl Hasher2 for Acc with fn combine(self, value) {
    #|  ()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "impl_Hasher2_Acc_combine")
}

///|
test "anno: impl method with all parameters unannotated fills from trait" {
  let source =
    #|trait Pair {
    #|  fn combine(Self, String) -> String
    #|}
    #|struct Box { text : String }
    #|pub impl Pair for Box with fn combine(self, suffix) -> String {
    #|  self.text + suffix
    #|}
    #|fn use_combine(b : Box) -> String {
    #|  b.combine("!")
    #|}
  let ir = ir_of(source)
  assert_has(ir, "impl_Pair_Box_combine")
}

///|
test "anno: impl method parameter that the trait does not declare is rejected" {
  let source =
    #|trait Pair {
    #|  fn combine(Self, String) -> String
    #|}
    #|struct Box { text : String }
    #|pub impl Pair for Box with fn combine(self, a, b) -> String {
    #|  self.text
    #|}
  let message = failure_of(source)
  assert_has(message, "has 2 parameter(s), but the trait declares 1")
}

///|
test "anno: annotated const with a mismatched literal type is still rejected" {
  expect_failure(
    "const X : String = 42\nfn use_x() -> String { X }", "body of function 'use_x': expected String, found Int",
  )
}
