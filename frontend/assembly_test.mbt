///|
test "riscv64 and aarch64 assembly: exported symbols and arithmetic ops" {
  let source =
    #|fn add(a : Int, b : Int) -> Int { a + b }
    #|fn sub(a : Int, b : Int) -> Int { a - b }
    #|fn mul(a : Int, b : Int) -> Int { a * b }
    #|fn div(a : Int, b : Int) -> Int { a / b }
    #|fn rem(a : Int, b : Int) -> Int { a % b }
  let riscv = riscv_of(source)
  assert_has(riscv, ".global add")
  assert_has(riscv, "add:")
  assert_has(riscv, "addw ")
  assert_has(riscv, ".global sub")
  assert_has(riscv, "sub:")
  assert_has(riscv, "subw ")
  assert_has(riscv, ".global mul")
  assert_has(riscv, "mul:")
  assert_has(riscv, "mulw ")
  assert_has(riscv, ".global div")
  assert_has(riscv, "div:")
  assert_has(riscv, "divw ")
  assert_has(riscv, ".global rem")
  assert_has(riscv, "rem:")
  assert_has(riscv, "remw ")
  assert_has(riscv, "ret")

  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _add")
  assert_has(aarch64, "_add:")
  assert_has(aarch64, "add w")
  assert_has(aarch64, ".global _sub")
  assert_has(aarch64, "_sub:")
  assert_has(aarch64, "sub w")
  assert_has(aarch64, ".global _mul")
  assert_has(aarch64, "_mul:")
  assert_has(aarch64, "mul w")
  assert_has(aarch64, ".global _div")
  assert_has(aarch64, "_div:")
  assert_has(aarch64, "sdiv w")
  assert_has(aarch64, ".global _rem")
  assert_has(aarch64, "_rem:")
  assert_has(aarch64, "sdiv w")
  assert_has(aarch64, "ret")
}

///|
test "riscv64 and aarch64 assembly: recursive call and i32 comparison" {
  let source =
    #|fn fib(n : Int) -> Int {
    #|  if n <= 1 {
    #|    n
    #|  } else {
    #|    fib(n - 1) + fib(n - 2)
    #|  }
    #|}
  let riscv = riscv_of(source)
  assert_has(riscv, ".global fib")
  assert_has(riscv, "fib:")
  assert_has(riscv, "bge t5, a1, then_")
  assert_has(riscv, "addiw a0, a1, -1")
  assert_has(riscv, "addiw a0, a1, -2")
  assert_has(riscv, "call fib")
  assert_has(riscv, "addw a0, ")
  assert_has(riscv, "ret")

  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _fib")
  assert_has(aarch64, "_fib:")
  assert_has(aarch64, "sxtw x1, w1")
  assert_has(aarch64, "cmp w1, w15")
  assert_has(aarch64, "b.le then_")
  assert_has(aarch64, "sub w0, w1, #1")
  assert_has(aarch64, "sub w0, w1, #2")
  assert_has(aarch64, "bl _fib")
  assert_has(aarch64, "add w0, ")
  assert_has(aarch64, "ret")
}

///|
test "riscv64 and aarch64 assembly: signed Int comparisons use i32 cmp" {
  let source =
    #|fn is_positive(x : Int) -> Bool {
    #|  x > 0
    #|}
    #|fn less(a : Int, b : Int) -> Bool {
    #|  a <= b
    #|}
    #|fn compare(a : Int, b : Int) -> Int {
    #|  if a <= b { 1 } else { 2 }
    #|}
  let riscv = riscv_of(source)
  assert_has(riscv, ".global is_positive")
  assert_has(riscv, "is_positive:")
  assert_has(riscv, "li a1, 0")
  assert_has(riscv, "slt a0, a1, a0")
  assert_has(riscv, "less:")
  assert_has(riscv, "slt a0, a1, a0")
  assert_has(riscv, "xori a0, a0, 1")
  assert_has(riscv, "compare:")
  assert_has(riscv, "bge a1, a0, then_")

  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _is_positive")
  assert_has(aarch64, "_is_positive:")
  assert_has(aarch64, "mov w1, #0")
  assert_has(aarch64, "cmp w0, w1")
  assert_has(aarch64, "cset x0, gt")
  assert_has(aarch64, "_less:")
  assert_has(aarch64, "cmp w0, w1")
  assert_has(aarch64, "cset x0, le")
  assert_has(aarch64, "_compare:")
  assert_has(aarch64, "cmp w0, w1")
  assert_has(aarch64, "b.le then_")
}

///|
test "riscv64 and aarch64 assembly: Bool equality, not and logical operators" {
  let source =
    #|fn bool_same(a : Bool, b : Bool) -> Bool { a == b }
    #|fn bool_diff(a : Bool, b : Bool) -> Bool { a != b }
    #|fn bool_and(a : Bool, b : Bool) -> Bool { a && b }
    #|fn bool_or(a : Bool, b : Bool) -> Bool { a || b }
    #|fn bool_not(a : Bool) -> Bool { !a }
    #|fn bool_and_not(a : Bool, b : Bool) -> Bool { a && !b }
  let riscv = riscv_of(source)
  assert_has(riscv, "bool_same:")
  assert_has(riscv, "xor a0, a0, a1")
  assert_has(riscv, "seqz a0, a0")
  assert_has(riscv, "bool_diff:")
  assert_has(riscv, "snez ")
  assert_has(riscv, "bool_and:")
  // Short-circuit: branch on the LHS; the RHS value is loaded only in the
  // rhs block and merged through the merge block (no `and`/`or` instruction).
  assert_has(riscv, "bne a0, t5, rhs_")
  assert_has(riscv, "j merge_")
  assert_has(riscv, "bool_or:")
  assert_has(riscv, "bne a0, t5, merge_")
  assert_has(riscv, "bool_not:")
  assert_has(riscv, "xori a0, a0, 1")
  assert_has(riscv, "bool_and_not:")
  assert_has(riscv, "xori a0, a0, 1")

  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "_bool_same:")
  assert_has(aarch64, "cmp x0, x1")
  assert_has(aarch64, "cset x0, eq")
  assert_has(aarch64, "_bool_diff:")
  assert_has(aarch64, "cset x0, ne")
  assert_has(aarch64, "_bool_and:")
  // Short-circuit: compare the LHS against 0 and branch; the RHS value is
  // only moved into the result register in the rhs block.
  assert_has(aarch64, "b.ne rhs_")
  assert_has(aarch64, "_bool_or:")
  assert_has(aarch64, "b.ne merge_")
  assert_has(aarch64, "_bool_not:")
  assert_has(aarch64, "eor w")
  assert_has(aarch64, "_bool_and_not:")
  assert_has(aarch64, "b.ne rhs_")
}

///|
test "riscv64 and aarch64 assembly: Int and Bool match lowering" {
  let source =
    #|fn classify(x : Int) -> Int {
    #|  match x {
    #|    0 => 10
    #|    1 => 20
    #|    _ => x * 2
    #|  }
    #|}
    #|fn bool_match(b : Bool) -> Int {
    #|  match b {
    #|    true => 1
    #|    false => 2
    #|  }
    #|}
  let riscv = riscv_of(source)
  assert_has(riscv, "classify:")
  assert_has(riscv, "match_test_")
  assert_has(riscv, "match_case_")
  assert_has(riscv, "match_merge_")
  assert_has(riscv, "beq a0, t5, pat_test_ok_")
  assert_has(riscv, "mulw ")
  assert_has(riscv, "bool_match:")
  assert_has(riscv, "li t5, 1")
  assert_has(riscv, "beq a1, t5, pat_test_ok_")
  assert_has(riscv, "li a2, 1")
  assert_has(riscv, "li a2, 2")

  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "_classify:")
  assert_has(aarch64, "match_test_")
  assert_has(aarch64, "match_case_")
  assert_has(aarch64, "match_merge_")
  assert_has(aarch64, "cmp w0, w15")
  assert_has(aarch64, "b.eq pat_test_ok_")
  assert_has(aarch64, "mul w0, w0, w16")
  assert_has(aarch64, "_bool_match:")
  assert_has(aarch64, "mov w15, #1")
  assert_has(aarch64, "cmp x1, x15")
  assert_has(aarch64, "b.eq pat_test_ok_")
  assert_has(aarch64, "mov w2, #1")
  assert_has(aarch64, "mov w2, #2")
}

///|
test "riscv64 and aarch64 assembly: Unit return and Unit parameter ABI" {
  let source =
    #|fn echo_unit(x : Int) -> Unit {
    #|  let _ = x + 1
    #|  ()
    #|}
    #|fn unit_arg(u : Unit, x : Int) -> Int {
    #|  x
    #|}
    #|fn call_unit(x : Int) -> Int {
    #|  unit_arg((), x)
    #|}
  let riscv = riscv_of(source)
  assert_has(riscv, "echo_unit:")
  assert_has(riscv, "ret")
  assert_has(riscv, "unit_arg:")
  assert_has(riscv, "mv a0, a1")
  assert_has(riscv, "call_unit:")
  assert_has(riscv, "call unit_arg")
  assert_has(riscv, "ret")

  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "_echo_unit:")
  assert_has(aarch64, "ret")
  assert_has(aarch64, "_unit_arg:")
  assert_has(aarch64, "mov x0, x1")
  assert_has(aarch64, "_call_unit:")
  assert_has(aarch64, "bl _unit_arg")
  assert_has(aarch64, "ret")
}

///|
test "riscv64 and aarch64 assembly: while and for loops use stack slots" {
  let source =
    #|fn sum_to(n : Int) -> Int {
    #|  let mut total = 0
    #|  let mut i = 1
    #|  while i <= n {
    #|    total = total + i
    #|    i = i + 1
    #|  }
    #|  total
    #|}
    #|fn sum_range(n : Int) -> Int {
    #|  let mut total = 0
    #|  for i = 1; i <= n; i = i + 1 {
    #|    total += i
    #|  }
    #|  total
    #|}
  let riscv = riscv_of(source)
  assert_has(riscv, "sum_to:")
  // Mutable locals live in stack slots: loads/stores plus a back edge to
  // the condition block.
  assert_has(riscv, "lw ")
  assert_has(riscv, "sw ")
  assert_has(riscv, "j while_cond_")
  assert_has(riscv, "sum_range:")
  assert_has(riscv, "j for_cond_")

  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "_sum_to:")
  assert_has(aarch64, "ldr w")
  assert_has(aarch64, "str w")
  assert_has(aarch64, "b while_cond_")
  assert_has(aarch64, "_sum_range:")
  assert_has(aarch64, "b for_cond_")
}

///|
test "riscv64 and aarch64 assembly: for x in range and break/continue" {
  let source =
    #|fn range_sum(n : Int) -> Int {
    #|  let mut total = 0
    #|  for i in 0..<n {
    #|    total = total + i
    #|  }
    #|  total
    #|}
    #|fn capped(n : Int) -> Int {
    #|  let mut total = 0
    #|  let mut i = 0
    #|  while i < n {
    #|    i = i + 1
    #|    if i == 3 {
    #|      continue
    #|    }
    #|    if i > 6 {
    #|      break
    #|    }
    #|    total = total + i
    #|  }
    #|  total
    #|}
  let riscv = riscv_of(source)
  assert_has(riscv, "range_sum:")
  assert_has(riscv, "lw ")
  assert_has(riscv, "sw ")
  assert_has(riscv, "j for_each_cond_")
  assert_has(riscv, "capped:")
  assert_has(riscv, "j while_merge_")
  assert_has(riscv, "j while_cond_")

  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "_range_sum:")
  assert_has(aarch64, "ldr w")
  assert_has(aarch64, "str w")
  assert_has(aarch64, "b for_each_cond_")
  assert_has(aarch64, "_capped:")
  assert_has(aarch64, "b while_merge_")
  assert_has(aarch64, "b while_cond_")
}

///|
test "riscv64 and aarch64 assembly: negative Int and high-bit UInt i32 comparisons" {
  let source =
    #|fn is_negative(x : Int) -> Bool { x < 0 }
    #|fn is_positive(x : Int) -> Bool { x > 0 }
    #|fn high_bit(u : UInt) -> Bool { u > 2147483647U }
  let ir = ir_of(source)
  assert_has(ir, "icmp slt i32 %x, 0")
  assert_has(ir, "icmp sgt i32 %x, 0")
  assert_has(ir, "icmp ugt i32 %u, 2147483647")
  assert_not_has(ir, "sext i32")
  assert_not_has(ir, "zext i32")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "_is_negative:")
  assert_has(aarch64, "cmp w0, w1")
  assert_has(aarch64, "cset x0, lt")
  assert_has(aarch64, "_high_bit:")
  assert_has(aarch64, "cmp w0, w1")
  assert_has(aarch64, "cset x0, hi")
}
