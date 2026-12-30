///|
let abort_source : String =
  #|fn make() -> Int {
  #|  abort("boom")
  #|}
  #|fn choose(flag : Bool) -> Int {
  #|  if flag { 1 } else { abort("nope") }
  #|}

test "bare abort without a local declaration instantiates at the call site" {
  let ir = ir_of(abort_source)
  assert_true(ir.contains("define i32 @make"))
  assert_true(ir.contains("define i32 @choose"))
}
