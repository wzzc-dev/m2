///|
test "plain integer literals beyond Int32 narrow to Int64 and UInt64 contexts" {
  let source =
    #|fn i64_max_plain() -> Int64 { 9223372036854775807 }
    #|fn i64_min_plain() -> Int64 { -9223372036854775808 }
    #|fn u64_max_plain() -> UInt64 { 18446744073709551615 }
    #|fn u64_from_plain() -> UInt64 { 9223372036854775808 }
    #|fn hex_i64() -> Int64 { 0x7FFFFFFFFFFFFFFF }
  let ir = ir_of(source)
  assert_has(ir, "define i64 @i64_max_plain()")
  assert_has(ir, "ret i64 9223372036854775807")
  assert_has(ir, "ret i64 -9223372036854775808")
  assert_has(ir, "define i64 @u64_max_plain()")
  assert_has(ir, "ret i64 -1")
  assert_has(ir, "define i64 @u64_from_plain()")
  assert_has(ir, "ret i64 -9223372036854775808")
  assert_has(ir, "define i64 @hex_i64()")
  assert_has(ir, "ret i64 9223372036854775807")
}

///|
test "hex Int64 literals above Int64 max parse as bit patterns" {
  let source =
    #|fn double_min_bits() -> Int64 { 0xFFEFFFFFFFFFFFFFL }
    #|fn double_max_bits() -> Int64 { 0x7FEFFFFFFFFFFFFFL }
  let ir = ir_of(source)
  assert_has(ir, "define i64 @double_min_bits()")
  // 0xFFEFFFFFFFFFFFFF as signed Int64 is -4503599627370497.
  assert_has(ir, "ret i64 -4503599627370497")
  assert_has(ir, "define i64 @double_max_bits()")
  assert_has(ir, "ret i64 9218868437227405311")
}

///|
test "hex plain literals narrow to UInt32 and truncating contexts" {
  let source =
    #|const GPRIME1 : UInt32 = 0x9E3779B1
    #|const GPRIME4 : UInt32 = 0x27D4EB2F
    #|fn g1() -> UInt32 { GPRIME1 }
    #|fn g4() -> UInt32 { GPRIME4 }
    #|fn as_byte() -> Byte { 0x1FF }
    #|fn as_u16() -> UInt16 { 0x12345 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @g1()")
  assert_has(ir, "ret i32 -1640531535")
  assert_has(ir, "define i32 @g4()")
  assert_has(ir, "ret i32 668265263")
  assert_has(ir, "define i32 @as_byte()")
  assert_has(ir, "ret i32 255")
  assert_has(ir, "define i32 @as_u16()")
  assert_has(ir, "ret i32 9029")
}

///|
test "plain integer literal outside Int range is rejected without annotation" {
  expect_failure(
    "fn bad() -> Int { 9223372036854775807 }", "outside the Int range",
  )
  // `0x9E3779B1` denotes the low-32-bit pattern `-1640531535`,
  // which fits `Int`; `0x80000000` is `Int` minimum. Hex
  // payloads are bit patterns, not magnitudes.
  let ir = ir_of("fn f() -> Int { 0x9E3779B1 }")
  assert_has(ir, "ret i32 -1640531535")
  let ir_min = ir_of("fn f() -> Int { 0x80000000 }")
  assert_has(ir_min, "ret i32 -2147483648")
  expect_failure(
    "fn bad() -> Int { 9223372036854775808 }", "outside the Int range",
  )
}

///|
test "hex-float literals parse to the correct Double bit patterns" {
  let source =
    #|fn p1023() -> Double { 0x1.0p1023 }
    #|fn p63() -> Double { 0x1.0p63 }
    #|fn neg_p63() -> Double { -0x1.0p63 }
    #|fn p_minus_1022() -> Double { 0x1.0p-1022 }
    #|fn p53() -> Double { 0x1.0p53 }
    #|fn one() -> Double { 0x1.0p0 }
    #|fn one_half() -> Double { 0x1.8p0 }
    #|fn subnormal() -> Double { 0x0.0000000000001p-1022 }
  let ir = ir_of(source)
  // 2^1023: exponent field 2046, fraction 0.
  assert_has(ir, "ret double 0x7FE0000000000000")
  // 2^63: exponent field 1023+63 = 1086 = 0x43E.
  assert_has(ir, "ret double 0x43E0000000000000")
  // -2^63.
  assert_has(ir, "ret double 0xC3E0000000000000")
  // 2^-1022 (smallest normal): exponent field 1.
  assert_has(ir, "ret double 0x10000000000000")
  // 2^53: exponent field 1076 = 0x434.
  assert_has(ir, "ret double 0x4340000000000000")
  // 1.0.
  assert_has(ir, "ret double 0x3FF0000000000000")
  // 1.5.
  assert_has(ir, "ret double 0x3FF8000000000000")
  // Smallest subnormal: fraction 1.
  assert_has(ir, "ret double 0x1")
}

///|
test "hex-float literals without a p exponent default to exponent zero" {
  let source =
    #|fn pi() -> Double { 0x3.243F6A8885A308CA8A54 }
    #|fn one() -> Double { 0x1.0 }
    #|fn neg_three() -> Double { -0x3.0 }
    #|fn frac() -> Double { 0x0.8 }
  let ir = ir_of(source)
  // PI: exponent field 1023, fraction 0x243F6A8885A308.
  assert_has(ir, "ret double 0x400921FB54442D18")
  // 1.0.
  assert_has(ir, "ret double 0x3FF0000000000000")
  // -3.0: exponent field 1024, fraction 0x8000000000000.
  assert_has(ir, "ret double 0xC008000000000000")
  // 0.5.
  assert_has(ir, "ret double 0x3FE0000000000000")
}

///|
test "hex-float with fraction digits scales by the binary exponent" {
  let source =
    #|fn two_and_half() -> Double { 0x2.8p1 }
    #|fn three_quarter() -> Double { 0x0.Cp2 }
    #|fn hex_frac() -> Double { 0x1.2p4 }
  let ir = ir_of(source)
  // 0x2.8p1 = 2.5 * 2 = 5.0.
  assert_has(ir, "ret double 0x4014000000000000")
  // 0x0.Cp2 = 0.75 * 4 = 3.0.
  assert_has(ir, "ret double 0x4008000000000000")
  // 0x1.2p4 = 1.125 * 16 = 18.0.
  assert_has(ir, "ret double 0x4032000000000000")
}

///|
test "float comparison against an integer literal coerces the literal" {
  let source =
    #|fn d_ge(x : Double) -> Bool { x >= 2147483647 }
    #|fn d_le(x : Double) -> Bool { x <= -2147483648 }
    #|fn d_ge_max(x : Double) -> Bool { x >= 9223372036854775807 }
    #|fn d_le_min(x : Double) -> Bool { x <= -9223372036854775808 }
    #|fn d_ge_hex(x : Double) -> Bool { x >= 0x1FFFFFFFF }
    #|fn lit_left(x : Double) -> Bool { 1 < x }
    #|fn f_ge(x : Float) -> Bool { x >= 2147483647 }
  let ir = ir_of(source)
  assert_has(ir, "fcmp oge double")
  assert_has(ir, "fcmp ole double")
  assert_has(ir, "define i1 @d_ge_max(double %x)")
  assert_has(ir, "define i1 @d_le_min(double %x)")
  assert_has(ir, "define i1 @lit_left(double %x)")
  assert_has(ir, "fcmp oge float")
}

///|
test "float comparison against an integer variable still requires same type" {
  expect_failure(
    "fn bad(x : Double, n : Int) -> Bool { x >= n }", "same floating-point type",
  )
}

///|
test "int64 comparison against a Double variable still requires same type" {
  expect_failure(
    "fn bad(x : Double, n : Int64) -> Bool { x >= n }", "same floating-point type",
  )
}
