///|
/// An imported package spells `InspectError` (core's
/// `pub(all) suberror InspectError { InspectError(String) }` in
/// the main package) bare as a `raise` error type, raises it
/// (bare and `InspectError::InspectError` qualified), and
/// matches on it. Extraction prefixes every reference to
/// `<alias>__InspectError`, but no declaration exists in the
/// imported package's own sources, so before the injection the
/// merged program reported
/// `unknown type '<alias>__InspectError'`. Two imported
/// packages use it independently, each getting its own injected
/// suberror declaration; the main package keeps its own local
/// declaration.
let inspect_json_pkg : String =
  #|pub fn json_inspect() -> Unit raise InspectError {
  #|  raise InspectError("mismatch")
  #|}
  #|
  #|pub fn json_inspect_qualified() -> Unit raise InspectError {
  #|  raise InspectError::InspectError("mismatch")
  #|}

let inspect_debug_pkg : String =
  #|pub fn is_empty(e : InspectError) -> Bool {
  #|  match e {
  #|    InspectError(m) => m == ""
  #|  }
  #|}

test "two imported packages referencing InspectError inject their own declaration" {
  let source =
    #|import { "moonbitlang/core/json" @json, "moonbitlang/core/debug" @debug }
    #|
    #|suberror InspectError {
    #|  InspectError(String)
    #|}
  let ir = @frontend.compile_ir_with_imports(
    source,
    Map([
      ("moonbitlang/core/json", inspect_json_pkg),
      ("moonbitlang/core/debug", inspect_debug_pkg),
    ]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define void @json__json_inspect")
  assert_has(ir, "define void @json__json_inspect_qualified")
  assert_has(ir, "define i1 @debug__is_empty")
}
