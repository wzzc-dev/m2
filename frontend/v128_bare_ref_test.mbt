///|
/// Bare `Type::method` references to concrete `impl Trait for
/// <builtin receiver>` methods (`V128::equal`, `V128::not_equal`)
/// desugar to forwarding closures over the synthesized
/// `impl_...` function; a generic impl stays rejected because
/// its function name depends on type arguments.
test "bare V128::equal reference forwards to the impl function" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|  fn not_equal(Self, Self) -> Bool
    #|}
    #|impl Eq for V128 with fn equal(self : V128, other : V128) -> Bool {
    #|  true
    #|}
    #|impl Eq for V128 with fn not_equal(self : V128, other : V128) -> Bool {
    #|  false
    #|}
    #|fn pick(a : V128, b : V128) -> Bool {
    #|  let equal = V128::equal
    #|  let ne = V128::not_equal
    #|  equal(a, b) && !ne(a, b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_V128_equal(ptr %self, ptr %other)")
  assert_has(ir, "define i1 @impl_Eq_V128_not_equal(ptr %self, ptr %other)")
  assert_has(ir, "call i1 @impl_Eq_V128_equal(ptr %__arg0, ptr %__arg1)")
  assert_has(ir, "call i1 @impl_Eq_V128_not_equal(ptr %__arg0, ptr %__arg1)")
}

///|
test "bare impl reference to a generic builtin impl is still rejected" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl[T] Eq for Array[T] with fn equal(self : Array[T], other : Array[T]) -> Bool {
    #|  true
    #|}
    #|fn pick(a : Array[Int32], b : Array[Int32]) -> Bool {
    #|  let equal = Array::equal
    #|  equal(a, b)
    #|}
  expect_failure(
    source, "bare 'TypeName::method' reference is not supported in the subset",
  )
}
