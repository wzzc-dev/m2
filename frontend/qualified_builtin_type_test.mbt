/// Regression: a qualified builtin type spelling (`@float.Float`
/// in `range.mbt` / `random.mbt`) resolves to the mangled
/// `float__Float`, but builtin types have no declaration — census
/// test mode failed with `unknown type 'float__Float'`.
/// `extract_type` restores the bare head for builtin names, and
/// `extract_impl`'s self-type head does the same, so qualified
/// builtin spellings extract to the dedicated `Ty` instead of a
/// `TyNamed` that no declaration backs.

fn qualified_builtin_ir(source : String) -> String raise Failure {
  @frontend.compile_ir_with_imports(
    source,
    Map([("moonbitlang/core/float", qualified_builtin_float_pkg)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

let qualified_builtin_float_pkg : String =
  #|#builtin
  #|pub type Float
  #|
  #|pub fn Float::Float(self : Float) -> Float = "%identity"
  #|
  #|pub fn Float::from_int(x : Int32) -> Float = "%i32.to_f32"
  #|
  #|pub let answer : Float = Float(1.0)

test "qualified builtin type annotation resolves to TyFloat" {
  let source =
    #|import {
    #|  "moonbitlang/core/float"
    #|}
    #|
    #|fn f(x : @float.Float) -> @float.Float {
    #|  @float.Float::from_int(3)
    #|}
    #|
    #|fn g() -> @float.Float {
    #|  @float.answer
    #|}
  let ir = qualified_builtin_ir(source)
  assert_has(ir, "define float @f(float %x)")
  assert_has(ir, "define float @g()")
}

///|
///|
test "impl method with qualified builtin self annotation" {
  // `json.mbt`: `impl ToJson for @float.Float with fn to_json(self : @float.Float)`.
  let source =
    #|import {
    #|  "moonbitlang/core/float"
    #|}
    #|
    #|trait ToJson {
    #|  fn to_json(self : Self) -> Float
    #|}
    #|
    #|impl ToJson for @float.Float with fn to_json(self : @float.Float) -> Float {
    #|  self
    #|}
    #|
    #|fn f(x : @float.Float) -> Float {
    #|  x.to_json()
    #|}
  let ir = qualified_builtin_ir(source)
  assert_has(ir, "define float @f(float %x)")
}

test "impl for qualified builtin self type" {
  let source =
    #|import {
    #|  "moonbitlang/core/float"
    #|}
    #|
    #|trait Step {
    #|  fn step_one() -> Float
    #|}
    #|
    #|impl Step for @float.Float with fn step_one() {
    #|  @float.Float(1.0)
    #|}
    #|
    #|fn f(x : @float.Float) -> Float {
    #|  x.step_one()
    #|}
  let ir = qualified_builtin_ir(source)
  assert_has(ir, "define float @f(float %x)")
}
