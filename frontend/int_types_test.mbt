///|
test "Int64 literals, arithmetic and wrapping use i64" {
  let source =
    #|fn i64_add(a : Int64, b : Int64) -> Int64 {
    #|  a + b
    #|}
    #|fn i64_max() -> Int64 { 9223372036854775807L }
    #|fn i64_min() -> Int64 { -9223372036854775808L }
  let ir = ir_of(source)
  assert_has(ir, "define i64 @i64_add(i64 %a, i64 %b)")
  assert_has(ir, "add i64 %a, %b")
  assert_has(ir, "define i64 @i64_max()")
  assert_has(ir, "ret i64 9223372036854775807")
  assert_has(ir, "ret i64 -9223372036854775808")
}

///|
test "Int64 division and remainder are signed; comparisons use i64 predicates" {
  let source =
    #|fn i64_div(a : Int64, b : Int64) -> Int64 { a / b }
    #|fn i64_rem(a : Int64, b : Int64) -> Int64 { a % b }
    #|fn i64_lt(a : Int64, b : Int64) -> Bool { a < b }
    #|fn i64_gt(a : Int64, b : Int64) -> Bool { a > b }
  let ir = ir_of(source)
  assert_has(ir, "sdiv i64 %a, %b")
  assert_has(ir, "srem i64 %a, %b")
  assert_has(ir, "icmp slt i64")
  assert_has(ir, "icmp sgt i64")
  assert_not_has(ir, "sext")
}

///|
test "Int64 shifts mask the Int amount with 63 and widen it to i64" {
  let source =
    #|fn shl64(x : Int64, n : Int) -> Int64 { x << n }
    #|fn shr64(x : Int64, n : Int) -> Int64 { x >> n }
  let ir = ir_of(source)
  assert_has(ir, "zext i32 %n to i64")
  assert_has(ir, "and i64 %")
  assert_has(ir, "shl i64 %x, %")
  assert_has(ir, "ashr i64 %x, %")
}

///|
test "UInt arithmetic stays in i32 and division goes through runtime helpers" {
  let source =
    #|fn u_add(a : UInt, b : UInt) -> UInt { a + b }
    #|fn u_div(a : UInt, b : UInt) -> UInt { a / b }
    #|fn u_rem(a : UInt, b : UInt) -> UInt { a % b }
    #|fn u_max() -> UInt { 4294967295U }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @u_add(i32 %a, i32 %b)")
  assert_has(ir, "add i32 %a, %b")
  assert_has(ir, "call i32 @mb_udiv32(i32 %a, i32 %b)")
  assert_has(ir, "call i32 @mb_urem32(i32 %a, i32 %b)")
  assert_has(ir, "ret i32 -1")
  assert_not_has(ir, "sdiv i32")
  assert_not_has(ir, "srem i32")
}

///|
test "UInt comparisons use i32 unsigned predicates" {
  let source =
    #|fn u_gt(a : UInt, b : UInt) -> Bool { a > b }
    #|fn u_le(a : UInt, b : UInt) -> Bool { a <= b }
    #|fn u_shr(a : UInt, n : Int) -> UInt { a >> n }
  let ir = ir_of(source)
  assert_has(ir, "icmp ugt i32 %a, %b")
  assert_has(ir, "icmp ule i32 %a, %b")
  assert_not_has(ir, "zext i32")
  assert_has(ir, "and i32 %n, 31")
  assert_has(ir, "lshr i32 %a, %")
  assert_not_has(ir, "ashr")
}

///|
test "UInt64 uses i64 with runtime unsigned division helpers" {
  let source =
    #|fn u64_add(a : UInt64, b : UInt64) -> UInt64 { a + b }
    #|fn u64_div(a : UInt64, b : UInt64) -> UInt64 { a / b }
    #|fn u64_rem(a : UInt64, b : UInt64) -> UInt64 { a % b }
    #|fn u64_max() -> UInt64 { 18446744073709551615UL }
    #|fn u64_gt(a : UInt64, b : UInt64) -> Bool { a > b }
  let ir = ir_of(source)
  assert_has(ir, "define i64 @u64_add(i64 %a, i64 %b)")
  assert_has(ir, "call i64 @mb_udiv64(i64 %a, i64 %b)")
  assert_has(ir, "call i64 @mb_urem64(i64 %a, i64 %b)")
  assert_has(ir, "ret i64 -1")
  assert_has(ir, "icmp ugt i64")
}

///|
test "Int16 and UInt16 store normalized i32 values and truncate on every op" {
  let source =
    #|fn i16_add(a : Int16, b : Int16) -> Int16 { a + b }
    #|fn u16_add(a : UInt16, b : UInt16) -> UInt16 { a + b }
    #|fn i16_lit() -> Int16 { 40000 }
    #|fn u16_lit() -> UInt16 { 70000 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @i16_add(i32 %a, i32 %b)")
  assert_has(ir, "add i32 %a, %b")
  // After the add, an `and 65535` mask restores the 16-bit
  // invariant (Int16 then sign-extends with `xor 32768; sub 32768`).
  assert_has(ir, "and i32 %")
  assert_has(ir, "xor i32 %")
  assert_has(ir, "sub i32 %")
  assert_has(ir, "ret i32 -25536")
  assert_has(ir, "ret i32 4464")
}

///|
test "Int16 and UInt16 shifts use i32 with 16-bit normalization" {
  let source =
    #|fn i16_shl(x : Int16, n : Int) -> Int16 { x << n }
    #|fn u16_shr(x : UInt16, n : Int) -> UInt16 { x >> n }
  let ir = ir_of(source)
  assert_has(ir, "and i32 %n, 31")
  assert_has(ir, "shl i32 %x, %")
  assert_has(ir, "lshr i32 %x, %")
  // Shift results are re-normalized with `and 65535` masks
  // (Int16 then sign-extends with `xor 32768; sub 32768`).
  assert_has(ir, "and i32 %")
  assert_has(ir, "xor i32 %")
  assert_has(ir, "sub i32 %")
}

///|
test "Int32 and UInt32 names alias Int and UInt" {
  let source =
    #|fn f(a : Int32, b : UInt32) -> Int { a }
    #|fn g(x : Int32) -> Int32 { x + 1 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @f(i32 %a, i32 %b)")
  assert_has(ir, "define i32 @g(i32 %x)")
  assert_has(ir, "add i32 %x, 1")
}

///|
test "integer bitwise operators lower to and/or/xor" {
  let source =
    #|fn ops(a : Int, b : Int) -> Int {
    #|  let anded = a & b
    #|  let ored = a | b
    #|  anded ^ ored
    #|}
    #|fn u64_ops(a : UInt64, b : UInt64) -> UInt64 { a & b }
  let ir = ir_of(source)
  assert_has(ir, "and i32 %a, %b")
  assert_has(ir, "or i32 %a, %b")
  assert_has(ir, "xor i32 %")
  assert_has(ir, "and i64 %a, %b")
}

///|
test "Int64, UInt and UInt64 to_string and parse bindings" {
  let source =
    #|fn i64_str(x : Int64) -> String { x.to_string() }
    #|fn u_str(x : UInt) -> String { x.to_string() }
    #|fn u64_str(x : UInt64) -> String { x.to_string() }
    #|fn p64(s : String) -> Int64 raise { parse_int64(s) }
    #|fn pu(s : String) -> UInt raise { parse_uint(s) }
    #|fn pu64(s : String) -> UInt64 raise { parse_uint64(s) }
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_int64_to_string(i64 %x)")
  assert_has(ir, "call ptr @mb_uint_to_string(i32 %x)")
  assert_has(ir, "call ptr @mb_uint64_to_string(i64 %x)")
  // `parse_*` in a `raise`-declared function lowers to the fallible
  // `*_try` entry (see raise_try_test.mbt).
  assert_has(ir, "call i32 @mb_parse_int64_try")
  assert_has(ir, "call i32 @mb_parse_uint_try")
  assert_has(ir, "call i32 @mb_parse_uint64_try")
}

///|
test "integer match patterns dispatch on the widened literal value" {
  let source =
    #|fn classify64(x : Int64) -> Int {
    #|  match x {
    #|    0L => 1
    #|    42L => 2
    #|    _ => 3
    #|  }
    #|}
    #|fn classify_u(x : UInt) -> Int {
    #|  match x {
    #|    0U => 1
    #|    4294967295U => 2
    #|    _ => 3
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "icmp eq i64 %x, 0")
  assert_has(ir, "icmp eq i64 %x, 42")
  assert_has(ir, "icmp eq i32 %x, -1")
}

///|
test "integer types reject mixed operands and non-Int shift amounts" {
  expect_failure(
    "fn f(a : Int64, b : Int) -> Int64 { a + b }", "requires both operands to have the same integer type",
  )
  expect_failure(
    "fn f(a : Int, b : UInt) -> Int { a + b }", "requires both operands to have the same integer type",
  )
  // A numeric literal is coerced to the integer operand's type
  // (see literal_range_test.mbt); a non-literal operand still
  // requires the same integer type.
  expect_failure(
    "fn f(a : UInt, b : Int) -> UInt { a / b }", "requires both operands to have the same integer type",
  )
  expect_failure(
    "fn f(a : Int64, b : Int64) -> Int64 { a >> b }", "shift amount of '>>': expected Int, found Int64",
  )
  expect_failure(
    "fn f(a : Int, b : Int64) -> Bool { a < b }", "requires both operands to have the same integer type",
  )
}

///|
test "Int16 and UInt16 reject suffixed literals and mismatched operands" {
  expect_failure("fn f() -> Int16 { 42L }", "expected Int16, found Int64")
  expect_failure(
    "fn f(a : Int16, b : UInt16) -> Int16 { a + b }", "requires both operands to have the same integer type",
  )
  expect_failure(
    "fn f(a : Int16, b : Int) -> Int16 { a + b }", "requires both operands to have the same integer type",
  )
}

///|
test "Int8 does not exist in core and is rejected" {
  expect_failure("fn f(x : Int8) -> Int8 { x }", "unknown type 'Int8'")
}

///|
test "integer array literals and push use width-aware storage" {
  let source =
    #|fn make_i64s() -> Array[Int64] { [1L, 2L, 3L] }
    #|fn make_us() -> Array[UInt] { [1U, 2U] }
    #|fn push_i64() -> Unit {
    #|  let mut xs = [1L]
    #|  xs.push(4L)
    #|  ()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_int64_array_raw(i32 3)")
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(i32 2)")
  assert_has(ir, "call ptr @mb_array_push_int64(ptr %")
}

///|
test "riscv64 and aarch64 assembly emit for 64-bit and unsigned programs" {
  let source =
    #|fn i64_add(a : Int64, b : Int64) -> Int64 { a + b }
    #|fn u_div(a : UInt, b : UInt) -> UInt { a / b }
    #|fn u64_gt(a : UInt64, b : UInt64) -> Bool { a > b }
  let riscv = riscv_of(source)
  assert_has(riscv, "i64_add:")
  assert_has(riscv, "mb_udiv32")
  let arm = aarch64_of(source)
  assert_has(arm, "_i64_add:")
  assert_has(arm, "_mb_udiv32")
}

///|
test "parse_int family bindings reject non-String and arity errors" {
  // Declared with `raise` so the argument/arity checks (not the
  // enclosing-`try` gate) are what fires.
  let bad =
    #|fn f(x : Int) -> Int raise { parse_int(x) }
  expect_failure(bad, "'parse_int' expects a String argument")
  let bad64 =
    #|fn f(s : String) -> Int64 raise { parse_int64(s, s) }
  expect_failure(bad64, "'parse_int64' takes exactly one argument")
  let badu =
    #|fn f(x : Int) -> UInt raise { parse_uint(x) }
  expect_failure(badu, "'parse_uint' expects a String argument")
  let badu64 =
    #|fn f(x : Int) -> UInt64 raise { parse_uint64(x) }
  expect_failure(badu64, "'parse_uint64' expects a String argument")
  let badd =
    #|fn f(x : Int) -> Double raise { parse_double(x) }
  expect_failure(badd, "'parse_double' expects a String argument")
  // Outside a `try` / `raise` function the fallibility gate fires.
  expect_failure(
    "fn f(s : String) -> Int { parse_int(s) }", "call it inside a 'try' block or a function declared with 'raise'",
  )
}
