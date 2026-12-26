test "valued for with inner match and guards" {
  let source =
    #|fn parse_like(n : Int32) -> Int32 raise {
    #|  for s = n, acc = 0, allow_underscore = true {
    #|    match (s, acc, allow_underscore) {
    #|      (0, _, _) => { raise Failure::Failure("invalid syntax") }
    #|      (1, _, false) => raise Failure::Failure("invalid syntax")
    #|      (1, acc, true) => continue s - 1, acc, false
    #|      (2, acc, _) => {
    #|        let d = match s {
    #|          48..=57 => s - 48
    #|          97..=122 => s + (10 - 97)
    #|          _ => raise Failure::Failure("invalid syntax")
    #|        }
    #|        guard d < 36 else { raise Failure::Failure("invalid syntax") }
    #|        if acc >= 0 {
    #|          guard acc >= 0 else { raise Failure::Failure("invalid syntax") }
    #|          let next_acc = acc * 10 - d
    #|          guard next_acc <= acc else { raise Failure::Failure("invalid syntax") }
    #|          continue s - 1, next_acc, true
    #|        } else {
    #|          guard acc.to_int64() < 9223372036854775807L else { raise Failure::Failure("invalid syntax") }
    #|          let next_acc = acc * 10 + d
    #|          guard next_acc >= acc else { raise Failure::Failure("invalid syntax") }
    #|          continue s - 1, next_acc, true
    #|        }
    #|      }
    #|      (_, acc, _) => break acc
    #|    }
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_merge")
}
