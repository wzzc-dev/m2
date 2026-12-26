test "valued for with guard else never-returning call" {
  let source =
    #|fn[T] syntax_err() -> T raise {
    #|  raise Failure::Failure("invalid syntax")
    #|}
    #|fn parse_like(n : Int32) -> Int32 raise {
    #|  for s = n, acc = 0 {
    #|    match s {
    #|      0 => raise Failure::Failure("invalid syntax")
    #|      1 => {
    #|        let d = match s {
    #|          48..=57 => s - 48
    #|          _ => syntax_err()
    #|        }
    #|        if d >= 36 { syntax_err() }
    #|        let next_acc = acc * 10 + d
    #|        continue s - 1, next_acc
    #|      }
    #|      _ => break acc
    #|    }
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_merge")
}
