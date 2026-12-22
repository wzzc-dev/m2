///|
test "arithmetic operators lower to add/sub/mul/sdiv/srem" {
  let source =
    #|fn all_ops(a : Int, b : Int) -> Int {
    #|  let sum = a + b
    #|  let difference = a - b
    #|  let product = a * b
    #|  let quotient = a / b
    #|  let remainder = a % b
    #|  sum + difference + product + quotient + remainder
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @all_ops(i32 %a, i32 %b)")
  assert_has(ir, "add i32 %a, %b")
  assert_has(ir, "sub i32 %a, %b")
  assert_has(ir, "mul i32 %a, %b")
  assert_has(ir, "sdiv i32 %a, %b")
  assert_has(ir, "srem i32 %a, %b")
  assert_has(ir, "ret i32 %")
}

///|
test "unary minus and operator precedence" {
  let source =
    #|fn neg(x : Int) -> Int {
    #|  -x
    #|}
    #|fn precedence(a : Int, b : Int) -> Int {
    #|  a + b * 2
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @neg(i32 %x)")
  assert_has(ir, "sub i32 0, %x")
  assert_has(ir, "ret i32 %")
  assert_has(ir, "define i32 @precedence(i32 %a, i32 %b)")
  assert_has(ir, "%0 = mul i32 %b, 2")
  assert_has(ir, "%1 = add i32 %a, %0")
}

///|
test "all six Int comparisons sign-extend to i64 before icmp" {
  let source =
    #|fn cmp_all(a : Int, b : Int) -> Int {
    #|  let eq = a == b
    #|  let ne = a != b
    #|  let lt = a < b
    #|  let le = a <= b
    #|  let gt = a > b
    #|  let ge = a >= b
    #|  if eq && ne && lt && le && gt && ge { 1 } else { 0 }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "sext i32 %a to i64")
  assert_has(ir, "sext i32 %b to i64")
  assert_has(ir, "icmp eq i64")
  assert_has(ir, "icmp ne i64")
  assert_has(ir, "icmp slt i64")
  assert_has(ir, "icmp sle i64")
  assert_has(ir, "icmp sgt i64")
  assert_has(ir, "icmp sge i64")
  assert_has(ir, "ret i32")
}

///|
test "Bool equality and inequality compare i1 directly" {
  let source =
    #|fn b_eq(a : Bool, b : Bool) -> Bool {
    #|  a == b
    #|}
    #|fn b_ne(a : Bool, b : Bool) -> Bool {
    #|  a != b
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @b_eq(i1 %a, i1 %b)")
  assert_has(ir, "icmp eq i1 %a, %b")
  assert_has(ir, "define i1 @b_ne(i1 %a, i1 %b)")
  assert_has(ir, "icmp ne i1 %a, %b")
  assert_not_has(ir, "sext")
  assert_has(ir, "ret i1")
}

///|
test "logical operators and Bool not" {
  let source =
    #|fn logical(a : Bool, b : Bool) -> Bool {
    #|  let both = a && b
    #|  both || !a
    #|}
    #|fn not_true() -> Bool {
    #|  !true
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @logical(i1 %a, i1 %b)")
  // && and || now short-circuit: branch on the LHS, evaluate RHS only in
  // the rhs block, and merge with a PHI (no `and`/`or` instruction).
  assert_has(ir, "br i1 %a, label %rhs_")
  assert_has(ir, "%phi_3 = phi i1 [ false, %entry ], [ %b, %rhs_1 ]")
  assert_has(ir, "br i1 %phi_3, label %merge_")
  assert_has(ir, "%phi_6 = phi i1 [ true, %merge_2 ], [ %3, %rhs_4 ]")
  assert_has(ir, "xor i1 %a, true")
  assert_not_has(ir, "and i1")
  assert_not_has(ir, " = or i1")
  assert_has(ir, "ret i1")
  assert_has(ir, "define i1 @not_true()")
  assert_has(ir, "ret i1 false")
}

///|
test "comparisons feed logical operators" {
  let source =
    #|fn both_positive(a : Int, b : Int) -> Bool {
    #|  a > 0 && b > 0
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @both_positive(i32 %a, i32 %b)")
  assert_has(ir, "icmp sgt i64")
  // Short-circuit: the second comparison only runs in the rhs block.
  assert_has(ir, "br i1 %1, label %rhs_1, label %merge_2")
  assert_has(ir, "phi i1 [ false, %entry ], [ %4, %rhs_1 ]")
  assert_not_has(ir, "and i1")
  assert_has(ir, "ret i1 %")
}

///|
test ".lnot() lowers to xor with the all-ones constant of the operand width" {
  let source =
    #|fn int_lnot(x : Int) -> Int {
    #|  x.lnot()
    #|}
    #|fn int64_lnot(x : Int64) -> Int64 {
    #|  x.lnot()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @int_lnot(i32 %x)")
  assert_has(ir, "xor i32 %x, -1")
  assert_has(ir, "define i64 @int64_lnot(i64 %x)")
  assert_has(ir, "xor i64 %x, -1")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "bitwise ops lower to and/or/xor/shl with shift masking" {
  let source =
    #|fn bitwise(a : Int, b : Int) -> Int {
    #|  (a & b) | (a ^ b)
    #|}
    #|fn shift_masked(a : Int, b : Int) -> Int {
    #|  (a << b) + (a >> b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "and i32 %a, %b")
  assert_has(ir, "xor i32 %a, %b")
  assert_has(ir, "or i32 %")
  // Shift amounts are masked with `& 31` before the shift.
  assert_has(ir, "and i32 %b, 31")
  assert_has(ir, "shl i32 %a, %")
  assert_has(ir, "ashr i32 %a, %")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "comparison chains nest as Bool compared with Int and are rejected" {
  // The parser is left-associative for INFIX1, so `1 < 2 < 3` parses
  // as `(1 < 2) < 3` (Bool vs Int) and typecheck rejects it; the
  // subset has no chain desugaring.
  expect_failure(
    "fn f() -> Bool { 1 < 2 < 3 }", "operand of '<': expected Int, found Bool",
  )
  expect_failure(
    "fn f() -> Bool { \"a\" < \"b\" < \"c\" }", "operand of '<': expected Int, found Bool",
  )
}

///|
test ".lnot() rejects non-integer operands and arguments" {
  expect_failure(
    "fn f(a : Bool) -> Bool { a.lnot() }", "'.lnot()' only supports integer arguments in the subset, found Bool",
  )
  expect_failure(
    "fn f() -> Int { (1).lnot(2) }", "'.lnot()' takes no arguments in the subset",
  )
  // There is no `~` prefix token in parser 0.4.10: `~x` is a parse
  // error, not a frontend type error.
  let _ = failure_of("fn f(x : Int) -> Int { ~x }")
}
