///|
/// An `output`-only `Show` impl (the corpus `impl Show for V128`)
/// gets a synthesized `to_string` that builds a `StringBuilder`,
/// calls `output(self, builder as &Logger)`, and returns
/// `builder.to_string()`. That synthesis needs a synthesized
/// `impl Logger for StringBuilder` (the corpus declares one, but
/// the subset synthesizes it when none is present) and `&Logger`
/// template writing (`<+`) through `write_string`.
test "output-only Show impl synthesizes to_string for inspect/println" {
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
    #|impl Logger with fn write_string(self, value) {
    #|  let _ = value.length()
    #|}
    #|impl Show for V128 with fn output(self : V128, logger) {
    #|  logger.write_string("v")
    #|}
    #|fn show_v(v : V128) -> Unit {
    #|  inspect(v)
    #|  println(v)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "impl_Show_V128_to_string")
  assert_has(ir, "call ptr @impl_Show_V128_to_string")
  // The synthesized Logger impl for StringBuilder exists.
  assert_has(ir, "impl_Logger_StringBuilder_write_string")
}

///|
test "output-only Show impl: bare V128::to_string reference forwards to synthesized impl" {
  let source =
    #|trait Logger {
    #|  fn write_string(Self, String) -> Unit
    #|}
    #|trait Show {
    #|  fn output(Self, &Logger) -> Unit
    #|  fn to_string(Self) -> String
    #|}
    #|impl Show for V128 with fn output(self : V128, logger) {
    #|  logger.write_string("v")
    #|}
    #|fn render(v : V128) -> String {
    #|  let to_string = V128::to_string
    #|  to_string(v)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Show_V128_to_string(ptr %self)")
  assert_has(ir, "call ptr @impl_Show_V128_to_string(ptr %__arg0)")
}

///|
test "output-only Show impl: dot to_string() dispatches to synthesized impl" {
  let source =
    #|trait Logger {
    #|  fn write_string(Self, String) -> Unit
    #|}
    #|trait Show {
    #|  fn output(Self, &Logger) -> Unit
    #|  fn to_string(Self) -> String
    #|}
    #|impl Show for V128 with fn output(self : V128, logger) {
    #|  logger.write_string("v")
    #|}
    #|fn render(v : V128) -> String { v.to_string() }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Show_V128_to_string(ptr %self)")
  assert_has(ir, "call ptr @impl_Show_V128_to_string(ptr %v)")
}
