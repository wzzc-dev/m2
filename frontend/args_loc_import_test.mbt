///|
/// An imported package spells `ArgsLoc` (core's `pub(all) struct
/// ArgsLoc(Array[SourceLoc?])` in `autoloc.mbt`, declared only in
/// the main package) as a bare parameter type, calls
/// `args_loc.to_json()`, and destructures it with
/// `let ArgsLoc(arr) = ...`. Extraction prefixes every reference
/// to `<alias>__ArgsLoc`, but no declaration exists in the
/// imported package's own sources, so before the injection the
/// merged program reported `unknown type '<alias>__ArgsLoc'`.
/// Two imported packages use it independently, each getting its
/// own injected declaration; the main package keeps its own
/// local declaration for construction and destructuring.
let args_loc_json_pkg : String =
  #|pub fn json_inspect(args_loc~ : ArgsLoc) -> String {
  #|  args_loc.to_json()
  #|}
  #|
  #|pub fn count_locs(args_loc~ : ArgsLoc) -> Int32 {
  #|  let ArgsLoc(arr) = args_loc
  #|  arr.length()
  #|}

let args_loc_debug_pkg : String =
  #|pub fn debug_count(args_loc~ : ArgsLoc) -> Int32 {
  #|  let ArgsLoc(arr) = args_loc
  #|  arr.length()
  #|}

test "two imported packages referencing ArgsLoc inject their own declaration" {
  let source =
    #|import { "moonbitlang/core/json" @json, "moonbitlang/core/debug" @debug }
    #|
    #|struct ArgsLoc(Array[SourceLoc?])
    #|
    #|fn use_local() -> Int32 {
    #|  let ArgsLoc(arr) = ArgsLoc([])
    #|  arr.length()
    #|}
  let ir = @frontend.compile_ir_with_imports(
    source,
    Map([
      ("moonbitlang/core/json", args_loc_json_pkg),
      ("moonbitlang/core/debug", args_loc_debug_pkg),
    ]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define i32 @use_local")
  assert_has(ir, "json__ArgsLoc__to_json")
  assert_has(ir, "define i32 @json__count_locs")
  assert_has(ir, "define i32 @debug__debug_count")
}
