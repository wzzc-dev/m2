///|
/// Test-mode compilation needs the same file-level target gating
/// as the lib path: the merged builtin corpus concatenates
/// `stringbuilder_buffer.mbt` (`["not", "js"]`) and
/// `stringbuilder_concat.mbt` (`["js"]`), both declaring
/// `struct StringBuilder`, so an ungated test-mode compile hit
/// "duplicate type definition 'StringBuilder'".
fn test_ir_for_files(
  source : String,
  file_targets : Map[String, Array[String]],
  target : String,
) -> String raise Failure {
  @frontend.compile_test_main_with_imports_for_target_with_files(
    source,
    Map([]),
    target,
    file_targets,
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn stringbuilder_test_source() -> String {
  (
    #|// __FILE__ stringbuilder_buffer.mbt
    #|struct StringBuilder {
    #|  mut data : UninitializedArray[UInt16]
    #|  mut len : Int32
    #|}
    #|fn buffer_make() -> StringBuilder {
    #|  let data : UninitializedArray[UInt16] = UninitializedArray::make(4)
    #|  { data, len: 0, }
    #|}
    #|// __FILE__ stringbuilder_concat.mbt
    #|struct StringBuilder {
    #|  mut val : String
    #|}
    #|fn concat_make() -> StringBuilder {
    #|  { val: "", }
    #|}
    #|// __FILE__ use.mbt
    #|test "make" {
    #|  let _ = buffer_make()
    #|}
  )
}

///|
fn stringbuilder_test_targets() -> Map[String, Array[String]] {
  Map([
    ("stringbuilder_buffer.mbt", ["not", "js"]),
    ("stringbuilder_concat.mbt", ["js"]),
  ])
}

///|
test "test file targets: native keeps the not-js StringBuilder" {
  let ir = test_ir_for_files(
    stringbuilder_test_source(),
    stringbuilder_test_targets(),
    "native",
  )
  assert_has(ir, "define ptr @buffer_make()")
  assert_not_has(ir, "define ptr @concat_make()")
  assert_has(ir, "define void @mbtest_0()")
}
