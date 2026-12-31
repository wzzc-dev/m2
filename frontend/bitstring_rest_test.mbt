///|
test "bitstring rest binder on Bytes binds a BytesView window" {
  let source =
    #|fn walk(bs : Bytes) -> Int {
    #|  match bs {
    #|    [u16be(code_unit), .. rest] => if code_unit == 0 { rest.length() } else { rest.length() }
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define")
}

///|
test "bitstring rest binder on BytesView binds a sub-window" {
  let source =
    #|fn walk(v : BytesView) -> Int {
    #|  match v {
    #|    [u16be(code_unit), .. rest] => if code_unit == 0 { rest.length() } else { rest.length() }
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define")
}

///|
test "bitstring suffix pattern is still rejected" {
  let source =
    #|fn walk(bs : Bytes) -> Int {
    #|  match bs {
    #|    [u16be(_), .., u16be(_)] => 1
    #|    _ => 0
    #|  }
    #|}
  expect_failure(source, "byte patterns with suffix are not supported")
}
