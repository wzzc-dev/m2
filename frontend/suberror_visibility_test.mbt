///|
test "suberror accepts #visibility abstract" {
  let source =
    #|#visibility(change_to="abstract")
    #|pub suberror ParseError {
    #|  InvalidChar(Int, Int)
    #|  InvalidEof
    #|}
    #|fn main() -> Int { 1 }
  let _ = ir_of(source)
}
