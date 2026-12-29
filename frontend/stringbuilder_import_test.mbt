/// Regression: an imported package may use the builtin
/// `StringBuilder` without declaring it. Extraction prefixes
/// the name (`testpkg__StringBuilder`) but no declaration
/// existed in the imported surface, so census test mode failed
/// with `unknown type 'test__StringBuilder'`. The import merge
/// now injects the mangled declaration and `Type::method`
/// functions when the package references it, and the main
/// package's own bare injection is suppressed by the mangled
/// spelling (otherwise `duplicate builtin method`).

fn sb_import_ir(source : String) -> String raise Failure {
  @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/testpkg", sb_pkg)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

let sb_pkg : String =
  #|struct Test {
  #|  name : String
  #|  buffer : StringBuilder
  #|}
  #|
  #|pub fn Test::Test(name : String) -> Test {
  #|  { name, buffer: StringBuilder(), }
  #|}
  #|
  #|pub fn Test::greet(self : Test) -> String {
  #|  let mut b = StringBuilder(capacity=16)
  #|  b.write_string("hi ")
  #|  b.write_char('x')
  #|  b <+ "\{self.name}"
  #|  b.to_string()
  #|}

test "imported package uses builtin StringBuilder field and constructor" {
  let source =
    #|import {
    #|  "wzzc-dev/testpkg"
    #|}
    #|
    #|fn f() -> String {
    #|  let t = @testpkg.Test::Test("x")
    #|  t.greet()
    #|}
  let ir = sb_import_ir(source)
  assert_has(ir, "define ptr @f()")
  // The imported constructor is mangled, not the bare builtin.
  assert_has(ir, "define ptr @testpkg__StringBuilder__StringBuilder")
}

///|
test "imported StringBuilder alongside a main-package StringBuilder" {
  // The main package keeps its own bare builtin injection; the
  // imported package's mangled declaration must not collide.
  let source =
    #|import {
    #|  "wzzc-dev/testpkg"
    #|}
    #|
    #|fn g() -> String {
    #|  let b = StringBuilder()
    #|  b.write_string("main")
    #|  b.to_string()
    #|}
    #|
    #|fn f() -> String {
    #|  let t = @testpkg.Test::Test("x")
    #|  t.greet()
    #|}
  let ir = sb_import_ir(source)
  assert_has(ir, "define ptr @g()")
  assert_has(ir, "define ptr @f()")
  assert_has(ir, "define ptr @StringBuilder__StringBuilder")
  assert_has(ir, "define ptr @testpkg__StringBuilder__StringBuilder")
}
