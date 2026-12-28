///|
/// A generic function may declare a type-parameter error type
/// (`raise Err` on `Err : Error`); instantiation substitutes the
/// concrete error type before the body is checked.
test "generic raise Err accepts a type-parameter error type" {
  let source =
    #|pub fn[T, Err : Error] Option::unwrap_or_error(
    #|  self : T?,
    #|  err : Err,
    #|) -> T raise Err {
    #|  guard self is Some(v) else { raise err }
    #|  v
    #|}
    #|fn main {
    #|  let r = try (None : String?).unwrap_or_error(Failure::Failure("boom")) catch {
    #|    _ => "caught"
    #|  }
    #|  inspect(r, content="caught")
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Option__unwrap_or_error__String_Failure")
  assert_has(ir, "store ptr %err, ptr @__mb_raise_msg")
}
