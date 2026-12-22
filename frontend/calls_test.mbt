///|
test "direct call to a function declared later" {
  let source =
    #|fn caller(x : Int) -> Int {
    #|  callee(x + 1)
    #|}
    #|fn callee(y : Int) -> Int {
    #|  y * 2
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @caller(i32 %x)")
  assert_has(ir, "add i32 %x, 1")
  assert_has(ir, "call i32 @callee(i32 %")
  assert_has(ir, "define i32 @callee(i32 %y)")
  assert_has(ir, "mul i32 %y, 2")
  assert_has(ir, "ret i32 %")
}

///|
test "recursive call lowering" {
  let source =
    #|fn fib(n : Int) -> Int {
    #|  if n <= 1 {
    #|    n
    #|  } else {
    #|    fib(n - 1) + fib(n - 2)
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @fib(i32 %n)")
  assert_has(ir, "sext i32 %n to i64")
  assert_has(ir, "icmp sle i64")
  assert_has(ir, "sub i32 %n, 1")
  assert_has(ir, "call i32 @fib(i32 %")
  assert_has(ir, "sub i32 %n, 2")
  assert_has(ir, "add i32 %")
  assert_has(ir, "phi i32")
  assert_has(ir, "ret i32 %phi")
}

///|
test "multi-argument calls mix Int and Bool" {
  let source =
    #|fn mix(a : Int, b : Bool) -> Bool {
    #|  helper(a + 1, b)
    #|}
    #|fn helper(v : Int, flag : Bool) -> Bool {
    #|  v > 0 && flag
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @mix(i32 %a, i1 %b)")
  assert_has(ir, "call i1 @helper(i32 %")
  assert_has(ir, "define i1 @helper(i32 %v, i1 %flag)")
  assert_has(ir, "icmp sgt i64")
  // `v > 0 && flag` short-circuits: the flag read only happens in the rhs
  // block, merged by a PHI.
  assert_has(ir, "br i1 %1, label %rhs_1, label %merge_2")
  assert_has(ir, "phi i1 [ false, %entry ], [ %flag, %rhs_1 ]")
  assert_not_has(ir, "and i1")
  assert_has(ir, "ret i1 %")
}

///|
test "Unit functions and Unit arguments: signatures and calls" {
  let source =
    #|fn echo_unit(x : Int) -> Unit {
    #|  let _ = x + 1
    #|  ()
    #|}
    #|fn use_unit(x : Int) -> Unit {
    #|  echo_unit(x)
    #|}
    #|fn unit_arg(u : Unit, x : Int) -> Int {
    #|  x
    #|}
    #|fn call_unit(x : Int) -> Int {
    #|  unit_arg((), x)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @echo_unit(i32 %x)")
  assert_has(ir, "add i32 %x, 1")
  assert_has(ir, "ret void")
  assert_has(ir, "define void @use_unit(i32 %x)")
  assert_has(ir, "call void @echo_unit(i32 %x)")
  assert_has(ir, "define i32 @unit_arg(ptr %u, i32 %x)")
  assert_has(ir, "ret i32 %x")
  assert_has(ir, "define i32 @call_unit(i32 %x)")
  assert_has(ir, "call i32 @unit_arg(ptr null, i32 %x)")
  assert_has(ir, "ret i32 %")
}

///|
test "explicit returns: value, bare Unit return and Unit call return" {
  let source =
    #|fn echo_unit(x : Int) -> Unit {
    #|  let _ = x + 1
    #|  ()
    #|}
    #|fn ret_value(x : Int) -> Int {
    #|  return x + 1
    #|}
    #|fn ret_bare(flag : Bool) -> Unit {
    #|  if flag { return }
    #|  ()
    #|}
    #|fn ret_call(x : Int) -> Unit {
    #|  return echo_unit(x)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @ret_value(i32 %x)")
  assert_has(ir, "add i32 %x, 1")
  assert_has(ir, "ret i32 %")
  assert_not_has(ir, "phi")
  assert_has(ir, "define void @ret_bare(i1 %flag)")
  assert_has(ir, "br i1 %flag")
  assert_has(ir, "ret void")
  assert_has(ir, "define void @ret_call(i32 %x)")
  assert_has(ir, "call void @echo_unit(i32 %x)")
  assert_has(ir, "ret void")
}
