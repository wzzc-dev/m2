///|
/// Bare trait-method references used as function values
/// (`Arbitrary::arbitrary` inside `fn[T : Arbitrary] spawn()`):
/// extraction desugars them to a forwarding closure whose body
/// dispatches through `STraitStaticCallTyParam`, with the arity
/// taken from the trait's first-pass method table.

///|
test "trait method reference on a constrained type parameter" {
  let source =
    #|trait Gen {
    #|  fn gen(Int32, Int32) -> Self = _
    #|}
    #|
    #|impl Gen for Int32 with fn gen(self, a, b) {
    #|  a + b
    #|}
    #|
    #|impl Gen for Bool with fn gen(self, a, b) {
    #|  a > b
    #|}
    #|
    #|fn[T : Gen] spawn() -> (Int32, Int32) -> T {
    #|  Gen::gen
    #|}
    #|
    #|fn use_int() -> Int32 {
    #|  let f : (Int32, Int32) -> Int32 = spawn()
    #|  f(20, 22)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "@impl_Gen_Int32_gen")
  assert_has(ir, "@spawn__Int")
}

///|
test "trait method reference forwards all arguments" {
  let source =
    #|trait Gen {
    #|  fn gen(Int32, Int32) -> Self = _
    #|}
    #|
    #|impl Gen for Int32 with fn gen(self, a, b) {
    #|  a + b
    #|}
    #|
    #|fn[T : Gen] make() -> (Int32, Int32) -> T {
    #|  Gen::gen
    #|}
    #|
    #|fn use_it() -> Int32 {
    #|  let f : (Int32, Int32) -> Int32 = make()
    #|  f(40, 2)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "@impl_Gen_Int32_gen")
}
