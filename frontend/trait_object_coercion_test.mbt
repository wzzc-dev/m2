///|
/// A concrete value passed where a trait object `&Trait` is
/// expected is coerced implicitly (core's `as &Trait` sugar at
/// call sites): the subset validates the impl exists via
/// `require_trait_impl` and lowers the argument as `TECast`, the
/// same opaque-`ptr` representation as an explicit cast. Regression
/// test for the census first error on `9fef005`:
/// `argument 2 of call to 'self.escape_to': expected &Logger, found
/// StringBuilder` (`Char`/`StringView::escape_to` take a `&Logger`
/// and are called with a `StringBuilder` value).
test "concrete StringBuilder coerces to &Logger in a labelled method call" {
  let source =
    #|trait Logger {
    #|  fn write_string(Self, String) -> Unit
    #|  fn write_char(Self, Char) -> Unit
    #|  fn write_view(Self, StringView) -> Unit
    #|  fn write_substring(Self, String, Int32, Int32) -> Unit
    #|  fn write(Self, &Show) -> Unit
    #|  fn write_string_interpolation(Self, &Show) -> Unit
    #|}
    #|trait Show {
    #|  fn output(Self, &Logger) -> Unit
    #|  fn to_string(Self) -> String
    #|}
    #|fn StringView::escape_to(self : StringView, logger : &Logger, quote~ : Bool = true) -> Unit {
    #|  if quote {
    #|    logger.write_string("\"")
    #|  }
    #|  logger.write_string(self.to_string())
    #|}
    #|fn StringView::to_string(self : StringView) -> String { self.to_owned() }
    #|fn escape(self : String) -> String {
    #|  let buf = StringBuilder()
    #|  self[:].escape_to(buf)
    #|  buf.to_string()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @escape(ptr %self)")
  assert_has(ir, "call ptr @StringBuilder__to_string")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "concrete value coerces to &Trait in a positional function call" {
  let source =
    #|trait Source {
    #|  fn read(Self) -> UInt64
    #|}
    #|struct ChaCha8 {
    #|  seed : Int32
    #|}
    #|impl Source for ChaCha8 with fn read(self : ChaCha8) -> UInt64 {
    #|  42UL
    #|}
    #|fn draw(source : &Source) -> UInt64 {
    #|  source.read()
    #|}
    #|fn draw_seed(seed : Int32) -> UInt64 {
    #|  draw(ChaCha8::{ seed: seed, })
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i64 @draw_seed(i32 %seed)")
  assert_has(ir, "define i64 @draw(ptr %source)")
}

///|
test "concrete value with no impl of the trait is rejected for &Trait" {
  let source =
    #|trait Source {
    #|  fn read(Self) -> UInt64
    #|}
    #|struct ChaCha8 {
    #|  seed : Int32
    #|}
    #|fn draw(source : &Source) -> UInt64 {
    #|  0UL
    #|}
    #|fn draw_seed(seed : Int32) -> UInt64 {
    #|  draw(ChaCha8::{ seed: seed, })
    #|}
  expect_failure(source, "no 'impl Source for ChaCha8' in scope")
}

///|
test "concrete value coerces to &Trait through a generic method call" {
  let source =
    #|trait Source {
    #|  fn read(Self) -> UInt64
    #|}
    #|struct ChaCha8 {
    #|  seed : Int32
    #|}
    #|impl Source for ChaCha8 with fn read(self : ChaCha8) -> UInt64 {
    #|  42UL
    #|}
    #|struct Bag {
    #|  seed : Int32
    #|}
    #|fn[T] Bag::draw(self : Bag, source : &Source, value : T) -> UInt64 {
    #|  source.read()
    #|}
    #|fn draw_seed(seed : Int32) -> UInt64 {
    #|  Bag::{ seed: seed, }.draw(ChaCha8::{ seed: seed, }, seed)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i64 @draw_seed(i32 %seed)")
}
