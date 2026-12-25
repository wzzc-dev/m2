///|
/// builtin second-round-5: the independently closable builtin
/// classes from the second-round census — `shift-amount` (an
/// `expected`-hint leak retyped an unannotated `let` shift
/// amount), `String::char_length` (zero-argument form; the
/// labelled `start~`/`end?` forms stay out of scope) and
/// `Double::floor` (plus the `UInt64::to_int` it and the
/// `double_round` `trunc` walk depend on). Each released class
/// has positive tests and a negative test pinning what stays
/// rejected; `Double::ceil`/`Double::trunc` stay out of scope
/// (their bit-manipulation walk still needs `UInt64::to_int`'s
/// `Double::trunc` dependency chain settled first).
test "unannotated let shift amount keeps Int in a UInt64 function" {
  let source =
    #|fn f(a : UInt64) -> UInt64 {
    #|  let shift = 8 * 2
    #|  a >> shift
    #|}
  let ir = ir_of(source)
  assert_has(ir, "lshr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
  // The corpus `u64_byte_eq_mask` loop shape: an unannotated
  // `let shift = 8 * i` over a `for` loop inside a `-> UInt64`.
  let loop_source =
    #|fn u64_byte_eq_mask(a : UInt64, b : UInt64) -> UInt64 {
    #|  for i in 0..<8; result = (0 : UInt64) {
    #|    let shift = 8 * i
    #|    let mask = if ((a >> shift) & 0xFF) == ((b >> shift) & 0xFF) {
    #|      (0xFF : UInt64)
    #|    } else {
    #|      0
    #|    }
    #|    continue result | (mask << shift)
    #|  } nobreak {
    #|    result
    #|  }
    #|}
  let loop_ir = ir_of(loop_source)
  assert_has(loop_ir, "lshr")
  assert_has(loop_ir, "shl")
  let _ = riscv_of(loop_source)
  let _ = aarch64_of(loop_source)
}

///|
test "literal operand coerces to the partner type in arithmetic" {
  // The enclosing `Int` return hint must not retype the `1` to
  // `Int` against the `UInt64` shift result.
  let source = "fn f() -> Int { ((0x1UL << 11) - 1).to_int() }"
  // The whole expression constant-folds to `2047`, so the IR
  // proves the coercion without a shift instruction.
  let ir = ir_of(source)
  assert_has(ir, "ret i32 2047")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
  // And a plain `UInt64` context still takes the literal.
  let plain = "fn g() -> UInt64 { (0x1UL << 11) - 1 }"
  let _ = ir_of(plain)
}

///|
test "shift amount stays strictly Int" {
  expect_failure(
    "fn f(a : UInt64, b : UInt64) -> UInt64 { a >> b }", "shift amount of '>>': expected Int, found UInt64",
  )
  expect_failure(
    "fn f(a : Int64, b : Int64) -> Int64 { a << b }", "shift amount of '<<': expected Int, found Int64",
  )
}

///|
test "String::char_length zero-argument form lowers through the runtime walk" {
  let source = "fn f(s : String) -> Int { s.char_length() }"
  let ir = ir_of(source)
  assert_has(ir, "call i32 @mb_string_char_length(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "surrogate range predicates on UInt16 and Int32" {
  let u16_leading = "fn f(u : UInt16) -> Bool { u.is_leading_surrogate() }"
  let u16_ir = ir_of(u16_leading)
  assert_has(u16_ir, "icmp uge")
  assert_has(u16_ir, "icmp ule")
  let _ = riscv_of(u16_leading)
  let _ = aarch64_of(u16_leading)
  let i32_trailing = "fn g(u : Int32) -> Bool { u.is_trailing_surrogate() }"
  let _ = ir_of(i32_trailing)
  let _ = riscv_of(i32_trailing)
  let _ = aarch64_of(i32_trailing)
}

///|
test "labelled char_length forms stay out of scope" {
  expect_failure(
    "fn f(s : String) -> Int { s.char_length(start=0) }", "labelled/optional arguments for impl method 'char_length' are not supported in the subset",
  )
  expect_failure(
    "fn f(s : String) -> Int { s.char_length(0) }", "method call '.char_length()' on a String value expects 0 argument(s), got 1",
  )
}

///|
test "Double::floor lowers through mb_floor64" {
  let source = "fn f(x : Double) -> Double { x.floor() }"
  let ir = ir_of(source)
  assert_has(ir, "call double @mb_floor64(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
  // The `double_round_nonjs` `round` shape: `(self + 0.5).floor()`.
  let round_source =
    #|fn r(x : Double) -> Double {
    #|  if x == 0.0 || x != x || x.abs() >= 4503599627370496.0 {
    #|    x
    #|  } else if x > 0.0 {
    #|    if x < 0.5 { 0.0 } else { (x + 0.5).floor() }
    #|  } else if x >= -0.5 {
    #|    -0.0
    #|  } else {
    #|    (x + 0.5).floor()
    #|  }
    #|}
  let round_ir = ir_of(round_source)
  assert_has(round_ir, "call double @mb_floor64(")
  let _ = riscv_of(round_source)
  let _ = aarch64_of(round_source)
}

///|
test "UInt64::to_int truncates to Int" {
  let source = "fn f(u : UInt64) -> Int { u.to_int() }"
  let ir = ir_of(source)
  assert_has(ir, "trunc i64")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "UInt16 and Int32 to_uint64 widen through Int64" {
  let u16_source = "fn f(u : UInt16) -> UInt64 { u.to_uint64() }"
  let u16_ir = ir_of(u16_source)
  assert_has(u16_ir, "zext i32")
  let _ = riscv_of(u16_source)
  let _ = aarch64_of(u16_source)
  let i32_source = "fn g(n : Int32) -> UInt64 { n.to_uint64() }"
  let i32_ir = ir_of(i32_source)
  assert_has(i32_ir, "sext i32")
  let _ = riscv_of(i32_source)
  let _ = aarch64_of(i32_source)
  expect_failure(
    "fn h(u : UInt16) -> UInt64 { u.to_uint64(1) }", "method call '.to_uint64()' on a UInt16 value expects 0 argument(s), got 1",
  )
}

///|
test "String::unsafe_char_at lowers through the runtime helper" {
  let source = "fn f(s : String, i : Int32) -> Char { s.unsafe_char_at(i) }"
  let ir = ir_of(source)
  assert_has(ir, "call i32 @mb_string_unsafe_char_at(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "UInt64::reinterpret_as_int64 is a container identity" {
  let source = "fn f(u : UInt64) -> Int64 { u.reinterpret_as_int64() }"
  let ir = ir_of(source)
  assert_has(ir, "define i64 @f(i64 %u)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Double::ceil and trunc lower through mb_ceil64/mb_trunc64" {
  // `Double::ceil`/`trunc` are prelude-injected builtin methods;
  // the subset lowers the dot spellings through the `%f64.ceil` /
  // `%f64.trunc` prims.
  let ir = ir_of("fn f(x : Double) -> Double { x.ceil() }")
  assert_has(ir, "call double @mb_ceil64")
  let ir_trunc = ir_of("fn f(x : Double) -> Double { x.trunc() }")
  assert_has(ir_trunc, "call double @mb_trunc64")
  expect_failure(
    "fn f(u : UInt16) -> Bool { u.is_surrogate() }", "method call '.is_surrogate()' on a non-struct/non-enum value of type UInt16",
  )
}
