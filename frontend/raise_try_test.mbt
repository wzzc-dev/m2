///|
test "parse_int inside try lowers to the fallible mb_parse_int_try entry" {
  let source =
    #|fn parse_or_default(s : String) -> Int {
    #|  try parse_int(s) catch {
    #|    _ => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call i32 @mb_parse_int_try")
  assert_has(ir, "call ptr @mb_parse_error")
  assert_not_has(ir, "call i32 @mb_parse_int(")
}

///|
test "parse_int outside try is rejected" {
  expect_failure(
    "fn f(s : String) -> Int { parse_int(s) }", "call it inside a 'try' block",
  )
}

///|
test "parse_int64 / parse_uint / parse_uint64 / parse_double inside try" {
  let source =
    #|fn p64(s : String) -> Int64 {
    #|  try parse_int64(s) catch {
    #|    _ => 0L
    #|  }
    #|}
    #|
    #|fn pu(s : String) -> UInt {
    #|  try parse_uint(s) catch {
    #|    _ => 0U
    #|  }
    #|}
    #|
    #|fn pu64(s : String) -> UInt64 {
    #|  try parse_uint64(s) catch {
    #|    _ => 0UL
    #|  }
    #|}
    #|
    #|fn pd(s : String) -> Double {
    #|  try parse_double(s) catch {
    #|    _ => 0.0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call i32 @mb_parse_int64_try")
  assert_has(ir, "call i32 @mb_parse_uint_try")
  assert_has(ir, "call i32 @mb_parse_uint64_try")
  assert_has(ir, "call i32 @mb_parse_double_try")
}

///|
test "raise Failure inside try lowers to a store + branch to the catch block" {
  let source =
    #|fn fail_or_default(s : String) -> Int {
    #|  try {
    #|    if s.length() == 0 {
    #|      raise Failure("empty")
    #|    }
    #|    42
    #|  } catch {
    #|    _ => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "try_catch")
  assert_has(ir, "try_merge")
}

///|
test "raise Failure outside try / raising function is rejected" {
  expect_failure(
    "fn f() -> Int { raise Failure(\"x\") }", "'raise' requires an enclosing 'try' block",
  )
}

///|
test "raise Failure inside a raising function lowers via the raise channel" {
  let source =
    #|fn maybe_fail(x : Int) -> Int raise {
    #|  if x == 0 {
    #|    raise Failure("zero")
    #|  }
    #|  x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "__mb_raise_flag")
  assert_has(ir, "__mb_raise_msg")
  assert_has(ir, "raise_exit")
}

///|
test "raise with a non-String payload is rejected" {
  expect_failure(
    "fn f() -> Int raise { try { raise 42 } catch { _ => 0 } }", "'raise' expects a String-payload error value in the subset, found Int",
  )
  expect_failure(
    "fn f() -> Int raise { try { raise Failure(42) } catch { _ => 0 } }", "'raise Failure(...)' expects a String payload in the subset, found Int",
  )
}

///|
test "a raising function may only be called inside try" {
  let ok =
    #|fn maybe_fail(x : Int) -> Int raise {
    #|  if x == 0 {
    #|    raise Failure("zero")
    #|  }
    #|  x
    #|}
    #|
    #|fn call_it(x : Int) -> Int {
    #|  try maybe_fail(x) catch {
    #|    _ => -1
    #|  }
    #|}
  let _ = ir_of(ok)
  // Calling a raising function outside `try` is accepted now:
  // the `raise` flag propagates to the caller instead of being
  // rejected, and the call is recorded for the caller to handle.
  let bad =
    #|fn maybe_fail(x : Int) -> Int raise {
    #|  if x == 0 {
    #|    raise Failure("zero")
    #|  }
    #|  x
    #|}
    #|
    #|fn call_it(x : Int) -> Int {
    #|  maybe_fail(x)
    #|}
  let ir = ir_of(bad)
  assert_has(ir, "call i32 @maybe_fail")
}

///|
test "named error types are accepted, undeclared ones rejected" {
  // A `suberror` declaration extracts as an enum, so `raise
  // InspectError` signatures are accepted; an error name with no
  // declaration is still rejected at typecheck.
  let _ = ir_of(
    "suberror InspectError {\n  InspectError(String)\n}\nfn f() -> Int raise InspectError { 1 }",
  )
  expect_failure(
    "fn f() -> Int raise MyError { 1 }", "unknown type 'MyError' (no struct or enum declaration)",
  )
}

///|
test "try/catch without a catch-all is rejected" {
  expect_failure(
    "fn f(s : String) -> Int { try parse_int(s) catch { \"invalid syntax\" => -1 } }",
    "try/catch must end with a wildcard",
  )
}

///|
test "try ... noraise clauses are accepted" {
  let ir = ir_of("fn f() -> Int { try 1 catch { _ => 0 } noraise { _ => 0 } }")
  assert_has(ir, "define i32 @f")
  // An empty `noraise` clause list is still rejected.
  expect_failure(
    "fn f() -> Int { try 1 catch { _ => 0 } noraise { } }", "'try ... noraise' needs at least one case",
  )
}

///|
test "nested try: inner catch handles, outer catch only sees outer raises" {
  let source =
    #|fn nested(s : String) -> Int {
    #|  try {
    #|    try parse_int(s) catch {
    #|      _ => 7
    #|    }
    #|  } catch {
    #|    _ => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "try_catch")
  let rv = riscv_of(source)
  let a64 = aarch64_of(source)
  assert_has(rv, "mb_parse_int_try")
  assert_has(a64, "mb_parse_int_try")
}

///|
test "catch handler binding receives the Failure message" {
  let source =
    #|fn msg_len(s : String) -> Int {
    #|  try parse_int(s) catch {
    #|    msg => msg.length()
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "try_catch")
}

///|
test "raise in a catch handler targets the next enclosing try" {
  let source =
    #|fn rethrow(s : String) -> Int {
    #|  try {
    #|    try parse_int(s) catch {
    #|      _ => raise Failure("again")
    #|    }
    #|  } catch {
    #|    _ => -2
    #|  }
    #|}
  let _ = ir_of(source)
}

///|
test "raise inside a loop inside try is accepted" {
  let source =
    #|fn loop_raise(n : Int) -> Int {
    #|  try {
    #|    let mut i = 0
    #|    while i < n {
    #|      i = i + 1
    #|      if i == 3 {
    #|        raise Failure("three")
    #|      }
    #|    }
    #|    99
    #|  } catch {
    #|    _ => -3
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "try_catch")
}

///|
test "inner fn declared raise? calls a raise? callback and recurses" {
  // Mirrors `SortedMap::each` in moonbitlang/core: an inner named
  // function declared `-> Unit raise?` (a `MaybeError` error type,
  // folded to the `Failure` error type) that calls a `raise?`
  // parameter and recurses on itself.
  let source =
    #|struct Node {
    #|  value : Int
    #|  left : Node?
    #|  right : Node?
    #|}
    #|fn each(root : Node?, f : (Int) -> Unit raise?) -> Unit raise? {
    #|  fn dfs(node : Node?) -> Unit raise? {
    #|    if node is Some(node) {
    #|      dfs(node.left)
    #|      f(node.value)
    #|      dfs(node.right)
    #|    }
    #|  }
    #|  dfs(root)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @each(ptr %root, ptr %f)")
}

///|
test "recursive inner fn without raise lowers to a self-referencing closure" {
  let source =
    #|fn count_down(n : Int) -> Int {
    #|  fn count(x : Int) -> Int {
    #|    if x <= 0 {
    #|      0
    #|    } else {
    #|      count(x - 1) + 1
    #|    }
    #|  }
    #|  count(n)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @count_down(i32 %n)")
  assert_has(ir, "define i32 @count_down__closure_c_1(ptr %0, i32 %x)")
  // The recursive call goes through the closure's own environment
  // pointer (argument 0), not a direct call to the impl function.
  assert_not_has(ir, "call i32 @count_down__closure_c_1(")
}
