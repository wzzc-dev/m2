///|
/// `Generator`-style user structs whose `map`/`flat_map` are
/// declared `Type::method`s: the iterator-chain extraction arms
/// claim only Iter-shaped receivers, so a call returning such a
/// struct falls back to the ordinary `SMethodCall` dispatch.

///|
test "Generator flat_map on a call receiver dispatches as a method" {
  let source =
    #|struct Generator[T] {
    #|  generate : (Int32) -> T
    #|}
    #|
    #|pub fn[T] Generator::Generator(
    #|  generate : (Int32) -> T,
    #|) -> Generator[T] {
    #|  { generate, }
    #|}
    #|
    #|pub fn[T, U] Generator::flat_map(
    #|  self : Generator[T],
    #|  transform : (T) -> Generator[U],
    #|) -> Generator[U] {
    #|  Generator(n => transform(self.generate(n)).generate(n))
    #|}
    #|
    #|pub fn int_gen(lo : Int32) -> Generator[Int32] {
    #|  Generator(n => lo + n)
    #|}
    #|
    #|pub fn one_of() -> Generator[Int32] {
    #|  int_gen(0).flat_map((x : Int32) => Generator((n : Int32) => x * 10 + n))
    #|}
    #|
    #|fn use_it() -> Int32 {
    #|  one_of().generate(3)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "@Generator__flat_map")
  assert_has(ir, "call ptr @Generator__flat_map")
}

///|
test "Generator map on a bound receiver dispatches as a method" {
  let source =
    #|struct Generator[T] {
    #|  generate : (Int32) -> T
    #|}
    #|
    #|pub fn[T] Generator::Generator(
    #|  generate : (Int32) -> T,
    #|) -> Generator[T] {
    #|  { generate, }
    #|}
    #|
    #|pub fn[T, U] Generator::map(
    #|  self : Generator[T],
    #|  transform : (T) -> U,
    #|) -> Generator[U] {
    #|  Generator(n => transform(self.generate(n)))
    #|}
    #|
    #|pub fn base() -> Generator[Int32] {
    #|  Generator(n => n)
    #|}
    #|
    #|fn use_it() -> Int32 {
    #|  let g = base()
    #|  g.map((x : Int32) => x * 2).generate(21)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "@Generator__map")
}
