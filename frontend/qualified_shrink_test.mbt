///|
/// Qualified trait static calls (`@shrink.Shrink::shrink(current)`)
/// whose trait lives in an imported package, and receiver trait
/// methods called on a type parameter through such a qualified
/// head. The trait is not in the calling package's
/// `declared_traits`, so extraction defers to typecheck, where
/// imported traits are merged; the receiver dispatch resolves the
/// concrete self type from the instantiation's type bindings.

///|
test "qualified trait static call on a type parameter receiver" {
  let source =
    #|trait Shrink {
    #|  fn shrink(Self) -> Array[Self] = _
    #|}
    #|
    #|impl Shrink with fn shrink(_a) {
    #|  []
    #|}
    #|
    #|impl Shrink for Int32 with fn shrink(x) {
    #|  [x - 1]
    #|}
    #|
    #|fn[A : Shrink] shrink_next(current : A) -> Array[A] {
    #|  Shrink::shrink(current)
    #|}
    #|
    #|fn use_int() -> Int {
    #|  shrink_next(100).length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @shrink_next__Int")
  assert_has(ir, "define ptr @impl_Shrink_Int32_shrink")
  assert_has(ir, "call ptr @impl_Shrink_Int32_shrink(i32 %")
}

///|
test "qualified trait static call with concrete receiver" {
  let source =
    #|trait Shrink {
    #|  fn shrink(Self) -> Array[Self] = _
    #|}
    #|
    #|impl Shrink with fn shrink(_a) {
    #|  []
    #|}
    #|
    #|impl Shrink for Int32 with fn shrink(x) {
    #|  [x - 1]
    #|}
    #|
    #|fn f() -> Int {
    #|  let xs = Shrink::shrink(100)
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Shrink_Int32_shrink")
  assert_has(ir, "call ptr @impl_Shrink_Int32_shrink(i32 100)")
}
