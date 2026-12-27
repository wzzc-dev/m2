///|
test "regex match: unanchored search yields Bool" {
  let source =
    #|fn is_key(key : String) -> Bool {
    #|  key =~ re"^[a-z_][a-zA-Z0-9_]*$"
    #|}
    #|fn has_digit(text : String) -> Bool {
    #|  text =~ re"[0-9]+"
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @is_key(ptr %key)")
  assert_has(ir, "define i1 @has_digit(ptr %text)")
  assert_has(ir, "call i32 @mb_lexmatch(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "regex match: unanchored hit on StringView" {
  let source =
    #|fn check(view : StringView) -> Bool {
    #|  view =~ re"foo"
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @check(ptr %view)")
  let _ = riscv_of(source)
}
