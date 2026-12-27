///|
test "type parameter static trait call dispatches per concrete instantiation" {
  // quickcheck's `impl[X : Arbitrary] Arbitrary for Iter[X]` calls
  // `X::arbitrary(i, rs)`: the head is a type parameter, the
  // constraint trait names the dispatch, and the concrete type is
  // bound only when the generic declaration is instantiated.
  let source =
    #|trait Gen {
    #|  gen(seed : Int32) -> Self
    #|}
    #|impl Gen for Int32 with fn gen(self, seed : Int32) {
    #|  seed * 2
    #|}
    #|impl Gen for Bool with fn gen(self, seed : Int32) {
    #|  seed > 0
    #|}
    #|fn [T : Gen] make_from(seed : Int32) -> T {
    #|  T::gen(seed)
    #|}
    #|fn use_int() -> Int32 {
    #|  make_from(21)
    #|}
    #|fn use_bool() -> Bool {
    #|  make_from(3)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Gen_Int32_gen(i32 %seed)")
  assert_has(ir, "define i1 @impl_Gen_Bool_gen(i32 %seed)")
  assert_has(ir, "define i32 @make_from__Int(i32 %seed)")
  assert_has(ir, "define i1 @make_from__Bool(i32 %seed)")
  assert_has(ir, "call i32 @impl_Gen_Int32_gen(i32 %")
  assert_has(ir, "call i1 @impl_Gen_Bool_gen(i32 %")
  assert_not_has(ir, "define i32 @make_from(i32")
}

///|
test "type parameter static trait call inside a constrained impl body" {
  // `impl[T : Gen] Gen for Wrap[T]` forwards to `T::gen`, so the
  // impl instance for `Wrap[Int32]` must check `T::gen` against
  // `Int32` and emit the concrete `Gen` impl call.
  let source =
    #|trait Gen {
    #|  gen(seed : Int32) -> Self
    #|}
    #|struct Cell {
    #|  mut v : Int
    #|}
    #|impl Gen for Cell with fn gen(self, seed : Int32) {
    #|  Cell::{ v: seed }
    #|}
    #|struct Wrap[T] {
    #|  mut v : T
    #|}
    #|impl[T : Gen] Gen for Wrap[T] with fn gen(self, seed : Int32) {
    #|  Wrap::{ v: T::gen(seed) }
    #|}
    #|fn [T : Gen] make_from(seed : Int32) -> T {
    #|  T::gen(seed)
    #|}
    #|fn use_wrap() -> Wrap[Cell] {
    #|  make_from(21)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @make_from__Wrap__Cell(i32 %seed)")
  assert_has(ir, "define ptr @impl_Gen_Wrap__Cell_gen(i32 %seed)")
  assert_has(ir, "call ptr @impl_Gen_Wrap__Cell_gen(i32 %")
  assert_has(ir, "call ptr @impl_Gen_Cell_gen(i32 %")
}

///|
test "type parameter static trait call without a concrete impl is rejected" {
  // Instantiating the generic for `String`, which has no `Gen`
  // impl, must fail dispatch instead of emitting a phantom call.
  let source =
    #|trait Gen {
    #|  gen(seed : Int32) -> Self
    #|}
    #|fn [T : Gen] make_from(seed : Int32) -> T {
    #|  T::gen(seed)
    #|}
    #|fn use_missing() -> String {
    #|  make_from(1)
    #|}
  expect_failure(source, "type 'String' does not implement trait 'Gen'")
}
