///|
/// Imported packages spell main-only single-`String`-payload
/// suberrors bare: `bigint` catches and raises `Failure`,
/// `test`'s `Test::snapshot` raises `SnapshotError` through an
/// `err_ty`, and `debug` implements `Debug` for `Failure` /
/// `SnapshotError` / `BenchError`. Extraction prefixes every
/// reference to `<alias>__<Name>`, but no declaration exists in
/// the imported package's own sources, so before the injection
/// the merged program reported
/// `unknown type '<alias>__<Name>'`. Each imported package gets
/// its own injected suberror declaration; the main package keeps
/// its own local declarations.
let main_only_bigint_pkg : String =
  #|pub fn parse_or_abort(text : String) -> Int32 {
  #|  try {
  #|    raise Failure("bad input")
  #|  } catch {
  #|    Failure(msg) => msg.length()
  #|    _ => 0
  #|  }
  #|}
  #|
  #|pub fn parse_qualified(text : String) -> Int32 raise Failure {
  #|  raise Failure::Failure("bad input")
  #|}

let main_only_test_pkg : String =
  #|pub fn snapshot() -> Unit raise SnapshotError {
  #|  raise SnapshotError("no snapshot")
  #|}

let main_only_debug_pkg : String =
  #|pub fn is_bench(e : BenchError) -> Bool {
  #|  match e {
  #|    BenchError(m) => m == ""
  #|  }
  #|}

test "imported packages referencing main-only suberrors inject their own declaration" {
  let source =
    #|import { "moonbitlang/core/bigint" @bigint, "moonbitlang/core/test" @test, "moonbitlang/core/debug" @debug }
    #|
    #|suberror Failure {
    #|  Failure(String)
    #|}
    #|
    #|suberror SnapshotError {
    #|  SnapshotError(String)
    #|}
    #|
    #|suberror BenchError {
    #|  BenchError(String)
    #|}
  let ir = @frontend.compile_ir_with_imports(
    source,
    Map([
      ("moonbitlang/core/bigint", main_only_bigint_pkg),
      ("moonbitlang/core/test", main_only_test_pkg),
      ("moonbitlang/core/debug", main_only_debug_pkg),
    ]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define i32 @bigint__parse_or_abort")
  assert_has(ir, "define i32 @bigint__parse_qualified")
  assert_has(ir, "define void @test__snapshot")
  assert_has(ir, "define i1 @debug__is_bench")
}
