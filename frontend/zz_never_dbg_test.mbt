test "never-dbg-1" {
  let source =
    #|fn[T] syntax_err() -> T raise {
    #|  raise Failure::Failure("x")
    #|}
    #|fn f(n : Int32) -> Int32 raise {
    #|  if n >= 36 { syntax_err() }
    #|  n
    #|}
  let _ = ir_of(source)
}
test "never-dbg-2" {
  let source =
    #|fn[T] syntax_err() -> T raise {
    #|  raise Failure::Failure("x")
    #|}
    #|fn f(n : Int32) -> Int32 raise {
    #|  let d = match n {
    #|    48..=57 => n - 48
    #|    _ => syntax_err()
    #|  }
    #|  d
    #|}
  let _ = ir_of(source)
}
