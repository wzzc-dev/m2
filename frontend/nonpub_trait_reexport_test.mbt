///|
/// A `pub using @inner { trait T }` in an intermediate package
/// re-exports a package-private trait of the nested package; the
/// re-export merge must resolve `private_traits`, not only the
/// `pub` traits (the struct/enum case is covered by
/// `reexport_private_type_test.mbt`).
test "pub using re-export of a non-pub trait resolves through the intermediate package" {
  let inner_source =
    #|trait Hidden {
    #|  fn hidden(Self) -> Int32
    #|}
    #|pub struct Box { value : Int32 }
    #|impl Hidden for Box with fn hidden(self : Box) {
    #|  self.value
    #|}
  let mid_source =
    #|import { "wzzc-dev/inner" }
    #|pub using @inner { trait Hidden }
  let source =
    #|import { "wzzc-dev/mid" }
    #|import { "wzzc-dev/inner" }
    #|fn hidden_of(b : @inner.Box) -> Int32 {
    #|  b.hidden()
    #|}
  let ir = @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/inner", inner_source), ("wzzc-dev/mid", mid_source)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define i32 @hidden_of(")
}
