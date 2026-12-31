///|
/// `String::unsafe_substring(self, start~, end~)` is the
/// `#intrinsic("%string.substring")` raw code-unit blit: the dot
/// spelling desugars to the dedicated `SSubstring` node with a
/// required `end`, accepting both the `start~`/`end~` pun and the
/// `start=v`/`end=v` labelled spellings.
test "String::unsafe_substring accepts pun and labelled arguments" {
  let source =
    #|#intrinsic("%string.substring")
    #|#unsafe
    #|pub fn String::unsafe_substring(str : String, start~ : Int32, end~ : Int32) -> String {
    #|  str
    #|}
    #|fn via_pun(s : String, start : Int32, end : Int32) -> String {
    #|  s.unsafe_substring(start~, end~)
    #|}
    #|fn via_labelled(s : String) -> String {
    #|  s.unsafe_substring(start=1, end=2)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define ptr @String__unsafe_substring(ptr %str, i32 %start, i32 %end)",
  )
  assert_has(
    ir, "define ptr @via_pun(ptr %s, i32 %start, i32 %end)",
  )
  assert_has(ir, "define ptr @via_labelled(ptr %s)")
  assert_has(ir, "call ptr @mb_string_substring(")
  let riscv = riscv_of(source)
  assert_has(riscv, "via_pun:")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "via_pun:")
}

///|
/// A missing bound still fails, naming the required labels.
test "String::unsafe_substring requires both bounds" {
  let source =
    #|fn f(s : String) -> String {
    #|  s.unsafe_substring(start=1)
    #|}
  expect_failure(
    source,
    "'.unsafe_substring()' requires 'start~' and 'end~' in the subset",
  )
}
