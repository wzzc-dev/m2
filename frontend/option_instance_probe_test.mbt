///|
test "probe: for x = Some(v) iterator with break" {
  let ir = ir_of(
    "fn f(v : Int) -> Int {\n" +
    "  for x = Some(v) {\n" +
    "    match x {\n" +
    "      Some(n) => continue None\n" +
    "      None => break v\n" +
    "    }\n" +
    "  }\n" +
    "}\n",
  )
  let _ = ir
}

///|
test "probe: for stack = stack iterator" {
  let ir = ir_of(
    "enum Stack { A(Int) }\n" +
    "fn f(s : Stack) -> Int {\n" +
    "  for stack = s {\n" +
    "    match stack {\n" +
    "      A(n) => continue A(n + 1)\n" +
    "    }\n" +
    "  }\n" +
    "  0\n" +
    "}\n",
  )
  let _ = ir
}

///|
test "probe: for x = ctx.offset iterator" {
  let ir = ir_of(
    "fn f(off : Int) -> Int {\n" +
    "  for offset = off {\n" +
    "    if offset >= 3 { break offset }\n" +
    "    continue offset + 1\n" +
    "  }\n" +
    "}\n",
  )
  let _ = ir
}
