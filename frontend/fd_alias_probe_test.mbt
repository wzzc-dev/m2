test "probe: pub type alias to nested struct merges through fd_util" {
  let types_src =
    #|#cfg(all(target="native", not(platform="windows")))
    #|struct Fd(Int32)
  let fd_util_src =
    #|import { "moonbitlang/core/async/types" }
    #|pub type Fd = @types.Fd
    #|pub fn is_valid(fd : Fd) -> Bool {
    #|  true
    #|}
  let source =
    #|import { "moonbitlang/core/async/internal/fd_util" }
    #|fn use_it(fd : @fd_util.Fd) -> Bool {
    #|  @fd_util.is_valid(fd)
    #|}
  let _ir = try {
    @frontend.compile_ir_with_imports(
      source,
      Map([
        ("moonbitlang/core/async/internal/fd_util", fd_util_src),
        ("moonbitlang/core/async/types", types_src),
      ]),
    )
  } catch {
    FrontendError(message) => fail("compile failed: " + message.to_string())
  }
}
