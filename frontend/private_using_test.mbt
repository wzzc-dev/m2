///|
/// A `using @pkg { type T }` may name a non-`pub` type of the
/// imported package (core's `pub using @splitmix {type RandomState}`
/// re-exports a package-private struct); the using validation
/// checks the private declaration lists too.
test "using a non-pub type of an imported package is accepted" {
  let inner_source =
    #|struct Hidden {
    #|  seed : UInt64
    #|}
    #|pub fn make(seed : UInt64) -> Hidden {
    #|  Hidden::{ seed: seed }
    #|}
  let source =
    #|import { "wzzc-dev/inner" }
    #|using @inner { type Hidden }
    #|fn seed_of(h : Hidden) -> UInt64 {
    #|  h.seed
    #|}
  let ir = @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/inner", inner_source)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define i64 @seed_of(")
}
