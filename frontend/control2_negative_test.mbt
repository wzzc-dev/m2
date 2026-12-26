///|
test "errors: break/continue outside loops and with unknown labels" {
  expect_failure("fn f() -> Int { break }", "'break' outside a loop")
  expect_failure("fn f() -> Int { continue }", "'continue' outside a loop")
  let bad_label =
    #|fn f() -> Int {
    #|  while true {
    #|    break missing~
    #|  }
    #|  0
    #|}
  expect_failure(
    bad_label, "'break' label 'missing' does not match any enclosing loop or block",
  )
  let bad_continue_label =
    #|fn f() -> Int {
    #|  while true {
    #|    continue missing~
    #|  }
    #|  0
    #|}
  expect_failure(
    bad_continue_label, "'continue' label 'missing' does not match any enclosing loop or block",
  )
  // `break outer~` inside a plain labelled block is now legal
  // (see labelled_block_test.mbt); the remaining negative cases for
  // blocks live there too.
}

///|
test "valued break without nobreak is evaluated and discarded" {
  // Core allows `break <value>` in a Unit-valued loop (e.g.
  // buffer's growth loop): the value is evaluated for its
  // effects and discarded. The loop still types as Unit.
  let source =
    #|fn f(n : Int) -> Int {
    #|  let mut i = 0
    #|  while i < n {
    #|    i = i + 1
    #|    if i == 2 {
    #|      break i * 10
    #|    }
    #|  }
    #|  i
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @f(i32 %n)")
  assert_has(ir, "while_cond_")
  assert_not_has(ir, "while_nobreak_")
}

///|
test "errors: continue with value arguments" {
  let continue_args =
    #|fn f() -> Int {
    #|  while true {
    #|    continue 1, 2
    #|  }
    #|  0
    #|}
  expect_failure(
    continue_args, "continue with 2 value(s) does not match the enclosing loop's 0 binder(s)",
  )
}

///|
test "errors: for x in ... shape restrictions" {
  let multi_pattern =
    #|fn f(n : Int) -> Int {
    #|  for i, j in 0..<n { i }
    #|  0
    #|}
  expect_failure(
    multi_pattern, "range for loops support exactly one loop variable in the subset",
  )
  let tuple_pattern =
    #|fn f(n : Int) -> Int {
    #|  for (i, j) in 0..<n { i }
    #|  0
    #|}
  expect_failure(
    tuple_pattern, "for x in ... only supports variable patterns in the subset",
  )
  // A range `for` with an init block is now supported (desugared
  // to `SFor`); a non-init `continue` block is still rejected.
  let with_continue_block =
    #|fn f(n : Int) -> Int {
    #|  let mut t = 0
    #|  for i in 0..<n; t = 0; t = t + 1 { t }
    #|  t
    #|}
  expect_failure(
    with_continue_block, "range for loops do not support a continue block in the subset",
  )
  let with_continue =
    #|fn f(n : Int) -> Int {
    #|  let mut t = 0
    #|  for i in 0..<n; t = 0; i = i + 1 { t }
    #|  t
    #|}
  expect_failure(
    with_continue, "range for loops do not support a continue block in the subset",
  )
  let dotdot =
    #|fn f(n : Int) -> Int {
    #|  for i in 0..n { i }
    #|  0
    #|}
  expect_failure(dotdot, "parse error at")
  // Non-range `for x in ...` now iterates `Array[Int]`; a non-array
  // iterable is rejected by the type checker.
  let non_array_iterable =
    #|fn f(n : Int) -> Int {
    #|  for i in 42 { i }
    #|  0
    #|}
  expect_failure(
    non_array_iterable, "for x in ... iterable must be an Array, FixedArray",
  )
  let bool_bound =
    #|fn f(n : Int) -> Int {
    #|  for i in true..<n { i }
    #|  0
    #|}
  expect_failure(
    bool_bound, "operand of 'for x in ... range start': expected Int, found Bool",
  )
}

///|
test "errors: unary plus on non-Int" {
  expect_failure(
    "fn f(x : Bool) -> Int { +x }", "operand of '+': expected Int, found Bool",
  )
}
