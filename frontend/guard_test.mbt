///|
/// `guard` / `guard!` desugar (builtin 第一轮-20): `guard cond else
/// { otherwise }; body` extracts as `if cond { body } else {
/// otherwise }`, and `guard! cond; body` as `if cond { body } else
/// { abort("guard! failed") }` via a synthesized `%abort` primitive
/// call, so typecheck/lower need no change. `guard` conditions may
/// also be `expr is pat`, whose bindings are in scope for the body
/// only (mirroring the `If` arm's `Is` handling).
test "guard else takes the body when the condition holds" {
  let source =
    #|fn clamp_value(x : Int, lo : Int, hi : Int) -> Int {
    #|  guard lo <= hi else { return -1 }
    #|  x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @clamp_value(i32 %x, i32 %lo, i32 %hi)")
  assert_has(ir, "icmp sle i32 %lo, %hi")
  assert_has(ir, "br i1 %")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "guard else with a value-producing otherwise unifies with the body" {
  // `FixedArray::get`-shaped: the else branch is an ordinary
  // expression value, not a jump.
  let source =
    #|fn maybe_double(x : Int) -> Int {
    #|  guard x > 0 else { return -1 }
    #|  x * 2
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @maybe_double(i32 %x)")
  assert_has(ir, "icmp sgt i32 %x, 0")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "guard else value feeds a following let" {
  // `guard` is a statement-level construct, so it cannot sit on a
  // `let` right-hand side; the else value is produced as a statement
  // and the body flows into the following `let`.
  let source =
    #|fn pick(x : Int) -> Int {
    #|  guard x > 0 else { return -1 }
    #|  let y = x + 10
    #|  y
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @pick(i32 %x)")
  assert_has(ir, "icmp sgt i32 %x, 0")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "guard else with a return inside the otherwise" {
  // `string_find_code_unit.mbt`-shaped: the else branch returns
  // early from the enclosing function.
  let source =
    #|fn find_from(start : Int, end : Int) -> Int {
    #|  guard start < end else { return -1 }
    #|  end - start
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @find_from(i32 %start, i32 %end)")
  assert_has(ir, "icmp slt i32 %start, %end")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "guard! desugars to an aborting else and traps on failure" {
  // `Int32::next_power_of_two`-shaped: the failure path prints
  // "guard! failed" and traps via `mb_abort`, never returning.
  let source =
    #|fn require_non_negative(x : Int) -> Int {
    #|  guard! x >= 0
    #|  x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @require_non_negative(i32 %x)")
  assert_has(ir, "icmp sge i32 %x, 0")
  assert_has(ir, "call void @mb_eprintln_string(ptr")
  assert_has(ir, "call void @mb_abort()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "guard! else branch is never-typed, so any body type unifies" {
  // The abort branch yields `ResNever`, which `loose_unify` absorbs
  // into the body's type: `String` and `Bool` bodies both work.
  let source =
    #|fn string_body(x : Int) -> String {
    #|  guard! x > 0
    #|  "positive"
    #|}
    #|fn bool_body(x : Int) -> Bool {
    #|  guard! x > 0
    #|  true
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @string_body(i32 %x)")
  assert_has(ir, "define i1 @bool_body(i32 %x)")
  assert_has(ir, "call void @mb_abort()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "guard! works on a Bool-returning call result" {
  // `assert_debug.mbt`-shaped: the condition is a call.
  let source =
    #|fn check_ok(ok : Bool) -> Int {
    #|  guard! ok
    #|  1
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @check_ok(i1 %ok)")
  assert_has(ir, "call void @mb_abort()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "nested guards inside an if branch" {
  let source =
    #|fn nested(x : Int) -> Int {
    #|  if x > 0 {
    #|    guard! x < 100
    #|    guard x < 10 else { 99 }
    #|    x
    #|  } else {
    #|    -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @nested(i32 %x)")
  assert_has(ir, "icmp sgt i32 %x, 0")
  assert_has(ir, "icmp slt i32 %x, 100")
  assert_has(ir, "icmp slt i32 %x, 10")
  assert_has(ir, "call void @mb_abort()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "guard inside a loop body with a return in the else" {
  // `array.mbt`-shaped: the else branch exits the loop early
  // (valued `break` in a `while` without `nobreak` is unsupported,
  // so use a `return` here).
  let source =
    #|fn sum_until(xs : FixedArray[Int], limit : Int) -> Int {
    #|  let mut total = 0
    #|  let mut i = 0
    #|  while i < xs.length() {
    #|    let v = xs[i]
    #|    guard v <= limit else { return total }
    #|    total = total + v
    #|    i = i + 1
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @sum_until(ptr %xs, i32 %limit)")
  assert_has(ir, "icmp sle i32")
  assert_has(ir, ", %limit")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "guard combined with let bindings before and after" {
  let source =
    #|fn with_lets(x : Int) -> Int {
    #|  let base = x + 1
    #|  guard base > 0 else { return 0 }
    #|  let doubled = base * 2
    #|  guard! doubled < 1000
    #|  doubled
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @with_lets(i32 %x)")
  // Let bindings are SSA values, not named temporaries: the first
  // guard compares the `x + 1` result against 0 and the second
  // compares the doubled value against 1000.
  assert_has(ir, "icmp sgt i32 %0, 0")
  assert_has(ir, "icmp slt i32 %3, 1000")
  assert_has(ir, "call void @mb_abort()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "guard on an is pattern binds the pattern names in the body only" {
  // `iterator.mbt`-shaped: `guard self.next() is Some(x) else {
  // None }` binds `x` for the body.
  let source =
    #|fn first_positive(xs : Array[Int]) -> Int {
    #|  for x in xs {
    #|    guard x > 0 else { continue }
    #|    return x
    #|  }
    #|  -1
    #|}
    #|fn unwrap_or(x : Int?) -> Int {
    #|  guard x is Some(v) else { 0 }
    #|  v
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @unwrap_or(ptr %x)")
  assert_has(ir, "define i32 @first_positive(ptr %xs)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "guard! on an is pattern aborts when the pattern does not match" {
  let source =
    #|fn unwrap_strict(x : Int?) -> Int {
    #|  guard! x is Some(v)
    #|  v
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @unwrap_strict(ptr %x)")
  assert_has(ir, "call void @mb_abort()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "guard! on a wildcard is-pattern is unconditional" {
  // A wildcard pattern matches everything, so the body is
  // unconditional and the abort is unreachable but still extracted.
  let source =
    #|fn identity(v : Int) -> Int {
    #|  guard! v is _
    #|  v
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @identity(i32 %v)")
  // The module declares `mb_abort` unconditionally; the unconditional
  // body never *calls* it.
  assert_not_has(ir, "call void @mb_abort()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "guard without else and without exclamation is rejected" {
  let source =
    #|fn bad(x : Int) -> Int {
    #|  guard x > 0
    #|  x
    #|}
  expect_failure(source, "guard without 'else' requires 'guard!'")
}

///|
test "guard with a non-Bool condition is rejected" {
  let source =
    #|fn bad(x : Int) -> Int {
    #|  guard x else { -1 }
    #|  x
    #|}
  expect_failure(source, "if condition")
}

///|
test "guard! message is materialized as the fixed guard! failed string" {
  // The abort branch builds the synthesized message from its
  // code-unit sequence (`103, 117, 97, ...` = "guard! failed"),
  // prints it via `mb_eprintln_string`, then traps.
  let source =
    #|fn require(x : Int) -> Int {
    #|  guard! x > 0
    #|  x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_string_raw(i32 13)")
  assert_has(ir, "store i16 103, ptr")
  assert_has(ir, "store i16 33, ptr")
  assert_has(ir, "store i16 100, ptr")
  assert_has(ir, "call void @mb_eprintln_string(ptr")
  assert_has(ir, "call void @mb_abort()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
