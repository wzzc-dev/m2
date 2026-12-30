///|
/// A function-valued hole in an interpolated / multiline template
/// (`\{sb => ...}`) is a writer callback: the hole is evaluated by
/// calling the closure once with a `StringBuilder` cast to
/// `&Logger` and taking the builder's string. The closure's
/// unannotated parameter is pinned by the call in its body (the
/// method's declared `&Logger` parameter), not by the template.
/// Regression test for the census first error on
/// `SourceLocRepr::to_json_string` (`$unannotated_param`).
test "multiline template hole with an unannotated Logger writer parameter" {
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
    #|priv struct SourceLocRepr {
    #|  filename : StringView
    #|  start_line : StringView
    #|}
    #|fn StringView::escape_to(self : StringView, logger : &Logger) -> Unit {
    #|  logger.write_string(self.to_string())
    #|}
    #|fn StringView::to_string(self : StringView) -> String { self.to_owned() }
    #|fn SourceLocRepr::to_json_string(self : SourceLocRepr) -> String {
    #|  $|{"filename":\{sb => self.filename.escape_to(sb)},"start_line":\{self.start_line}}
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @SourceLocRepr__to_json_string(ptr %self)")
  assert_has(ir, "call ptr @StringBuilder__to_string")
  assert_has(ir, "call void @StringView__escape_to")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// The same hole shape through a generic writer method
/// (`[T : Logger] fn ... (logger : T)`): the unannotated parameter
/// resolves to the trait object `&Logger`, not the bare type
/// variable.
test "interpolated hole with a generic [T : Logger] writer method" {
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
    #|fn[T : Logger] write_escaped(logger : T, value : String) -> Unit {
    #|  logger.write_string(value)
    #|}
    #|fn render(value : String) -> String {
    #|  $|"escaped: \{sb => write_escaped(sb, value)}"
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @render(ptr %value)")
  assert_has(ir, "call ptr @StringBuilder__to_string")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// The hole callback may itself be a trait-object method call
/// (`cb.write_object(x)`): the parameter is the receiver, pinned
/// to `&Logger` from the method's self type.
test "interpolated hole calling a &Logger method on the writer parameter" {
  let source =
    #|trait Logger {
    #|  fn write_string(Self, String) -> Unit
    #|}
    #|pub fn &Logger::write_object(self : &Logger, obj : String) -> Unit {
    #|  self.write_string(obj)
    #|}
    #|fn render(value : String) -> String {
    #|  $|"value: \{cb => cb.write_object(value)}"
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @render(ptr %value)")
  assert_has(ir, "call ptr @StringBuilder__to_string")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
