///|
/// A `pub using @nested { type T }` in an intermediate package
/// re-exports a package-private type of the nested package
/// (core's `pub using @splitmix {type RandomState}`); the
/// re-export merge must resolve the private struct/enum, not only
/// the `pub` ones, or the census hit "internal error:
/// re-exported type ... not found in nested imports".
test "pub using re-export of a non-pub struct resolves through the intermediate package" {
  let inner_source =
    #|struct Hidden {
    #|  seed : UInt64
    #|}
    #|pub fn make(seed : UInt64) -> Hidden {
    #|  Hidden::{ seed: seed }
    #|}
  let mid_source =
    #|import { "wzzc-dev/inner" }
    #|pub using @inner { type Hidden }
  let source =
    #|import { "wzzc-dev/mid" }
    #|fn seed_of(h : @mid.Hidden) -> UInt64 {
    #|  h.seed
    #|}
  let ir = @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/inner", inner_source), ("wzzc-dev/mid", mid_source)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define i64 @seed_of(")
}
