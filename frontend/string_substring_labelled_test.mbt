///|
/// `String::substring(self, start~ = 0, end?)` is a declared
/// `Type::method`: labelled/optional spellings route through
/// `SMethodCall` and resolve the signature (defaults,
/// question-optional `end?`) instead of hitting the positional-only
/// `SSubstring` fast path.
test "String::substring accepts labelled start~/end? arguments" {
  let source =
    #|pub fn String::substring(
    #|  self : String,
    #|  start~ : Int32 = 0,
    #|  end? : Int32,
    #|) -> String {
    #|  let _ = self
    #|  let _ = start
    #|  match end {
    #|    Some(_) | None => ""
    #|  }
    #|}
    #|fn main {
    #|  let a = "test".substring(start=2, end=2)
    #|  let b = "test".substring()
    #|  inspect(a, content="")
    #|  inspect(b, content="test")
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define ptr @String__substring(ptr %self, i32 %start, ptr %end)",
  )
  assert_has(ir, "call ptr @String__substring(")
}
