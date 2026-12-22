///|
test "int literals: decimal, negative and hex" {
  let source =
    #|fn dec() -> Int { 42 }
    #|fn neg_lit() -> Int { -17 }
    #|fn hex_lit() -> Int { 0x10 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @dec()")
  assert_has(ir, "ret i32 42")
  assert_has(ir, "define i32 @neg_lit()")
  assert_has(ir, "ret i32 -17")
  assert_has(ir, "define i32 @hex_lit()")
  assert_has(ir, "ret i32 16")
}

///|
test "bool and unit literals" {
  let source =
    #|fn yes() -> Bool { true }
    #|fn no() -> Bool { false }
    #|fn done() -> Unit { () }
  let ir = ir_of(source)
  assert_has(ir, "define i1 @yes()")
  assert_has(ir, "ret i1 true")
  assert_has(ir, "define i1 @no()")
  assert_has(ir, "ret i1 false")
  assert_has(ir, "define void @done()")
  assert_has(ir, "ret void")
}

///|
test "let bindings feed arithmetic and shadowing" {
  let source =
    #|fn inc_twice(a : Int) -> Int {
    #|  let x = a + 1
    #|  x * 2
    #|}
    #|fn shadow(a : Int) -> Int {
    #|  let x = a + 1
    #|  let x = x * 2
    #|  x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @inc_twice(i32 %a)")
  assert_has(ir, "%0 = add i32 %a, 1")
  assert_has(ir, "%1 = mul i32 %0, 2")
  assert_has(ir, "ret i32 %1")
  assert_has(ir, "define i32 @shadow(i32 %a)")
  assert_has(ir, "mul i32 %")
}

///|
test "let discard and sequences" {
  let source =
    #|fn seq(a : Int, b : Int) -> Int {
    #|  let _ = a + b
    #|  let c = a - b
    #|  c * 2
    #|}
    #|fn bool_bind(flag : Bool) -> Int {
    #|  let f = flag
    #|  if f { 1 } else { 0 }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @seq(i32 %a, i32 %b)")
  assert_has(ir, "add i32 %a, %b")
  assert_has(ir, "sub i32 %a, %b")
  assert_has(ir, "mul i32 %")
  assert_has(ir, "ret i32 %")
  assert_has(ir, "define i32 @bool_bind(i1 %flag)")
  assert_has(ir, "br i1 %flag")
  assert_has(ir, "phi i32")
}

///|
test "function signatures: Int, Bool, Unit params and returns" {
  let source =
    #|fn identity(x : Int) -> Int { x }
    #|fn flip(b : Bool) -> Bool { !b }
    #|fn ignore_unit(u : Unit, x : Int) -> Int { x }
    #|fn produce_unit(x : Int) -> Unit {
    #|  let _ = x
    #|  ()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @identity(i32 %x)")
  assert_has(ir, "define i1 @flip(i1 %b)")
  assert_has(ir, "xor i1 %b, true")
  assert_has(ir, "ret i1 %")
  assert_has(ir, "define i32 @ignore_unit(ptr %u, i32 %x)")
  assert_has(ir, "ret i32 %x")
  assert_has(ir, "define void @produce_unit(i32 %x)")
  assert_has(ir, "ret void")
}
