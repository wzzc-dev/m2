///|
test "imported impl on pub struct accesses its priv field" {
  let inner =
    #|pub struct Box { priv value : Int32 }
    #|pub trait Hidden { fn get(Self) -> Int32 }
    #|impl Hidden for Box with fn get(self : Box) { self.value }
  let source =
    #|import { "wzzc-dev/inner" }
    #|fn get(b : @inner.Box) -> Int32 { b.get() }
  let ir = @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/inner", inner)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define i32 @get(")
}
