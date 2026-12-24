///|
test "Float arithmetic lowers to f32 float instructions" {
  let source =
    #|fn f_add(a : Float, b : Float) -> Float { a + b }
    #|fn f_sub(a : Float, b : Float) -> Float { a - b }
    #|fn f_mul(a : Float, b : Float) -> Float { a * b }
    #|fn f_div(a : Float, b : Float) -> Float { a / b }
    #|fn f_rem(a : Float, b : Float) -> Float { a % b }
    #|fn f_neg(x : Float) -> Float { -x }
    #|fn f_const() -> Float { 2.25F }
  let ir = ir_of(source)
  assert_has(ir, "define float @f_add(float %a, float %b)")
  assert_has(ir, "fadd float %a, %b")
  assert_has(ir, "fsub float %a, %b")
  assert_has(ir, "fmul float %a, %b")
  assert_has(ir, "fdiv float %a, %b")
  assert_has(ir, "call float @mb_fmod32(float %a, float %b)")
  assert_has(ir, "fneg float %x")
  assert_has(ir, "fneg float 0xC002000000000000")
}

///|
test "Double arithmetic lowers to double float instructions" {
  let source =
    #|fn d_add(a : Double, b : Double) -> Double { a + b }
    #|fn d_sub(a : Double, b : Double) -> Double { a - b }
    #|fn d_mul(a : Double, b : Double) -> Double { a * b }
    #|fn d_div(a : Double, b : Double) -> Double { a / b }
    #|fn d_rem(a : Double, b : Double) -> Double { a % b }
    #|fn d_neg(x : Double) -> Double { -x }
    #|fn d_const() -> Double { 2.25 }
  let ir = ir_of(source)
  assert_has(ir, "define double @d_add(double %a, double %b)")
  assert_has(ir, "fadd double %a, %b")
  assert_has(ir, "fsub double %a, %b")
  assert_has(ir, "fmul double %a, %b")
  assert_has(ir, "fdiv double %a, %b")
  assert_has(ir, "call double @mb_fmod64(double %a, double %b)")
  assert_has(ir, "fneg double %x")
  assert_has(ir, "ret double 0x4002000000000000")
}

///|
test "Float and Double comparisons use ordered fcmp predicates" {
  let source =
    #|fn f_eq(a : Float, b : Float) -> Bool { a == b }
    #|fn f_ne(a : Float, b : Float) -> Bool { a != b }
    #|fn f_lt(a : Float, b : Float) -> Bool { a < b }
    #|fn f_le(a : Float, b : Float) -> Bool { a <= b }
    #|fn f_gt(a : Float, b : Float) -> Bool { a > b }
    #|fn f_ge(a : Float, b : Float) -> Bool { a >= b }
    #|fn d_lt(a : Double, b : Double) -> Bool { a < b }
    #|fn d_ge(a : Double, b : Double) -> Bool { a >= b }
  let ir = ir_of(source)
  assert_has(ir, "fcmp oeq float")
  assert_has(ir, "fcmp one float")
  assert_has(ir, "fcmp olt float")
  assert_has(ir, "fcmp ole float")
  assert_has(ir, "fcmp ogt float")
  assert_has(ir, "fcmp oge float")
  assert_has(ir, "fcmp olt double")
  assert_has(ir, "fcmp oge double")
}

///|
test "plain decimal literals coerce to Float in a Float context" {
  let source =
    #|fn f_lit(x : Float) -> Float { x + 0.5 }
    #|fn f_const() -> Float { 2.25 }
    #|fn f_neg_lit() -> Float { -2.25F }
  let ir = ir_of(source)
  assert_has(ir, "fadd float %x, 0x3FE0000000000000")
  assert_has(ir, "fneg float 0xC002000000000000")
  assert_has(ir, "fneg float 0x4002000000000000")
}

///|
test "Float and Double to_string and parse_double bindings" {
  let source =
    #|fn f_str(x : Float) -> String { x.to_string() }
    #|fn d_str(x : Double) -> String { x.to_string() }
    #|fn pd(s : String) -> Double raise { parse_double(s) }
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_float_to_string(float %x)")
  assert_has(ir, "call ptr @mb_double_to_string(double %x)")
  assert_has(ir, "call i32 @mb_parse_double_try")
}

///|
test "float augmented assignment and index assignment use float ops" {
  let source =
    #|fn f_aug() -> Float {
    #|  let mut x = 1.5F
    #|  x += 2.25F
    #|  x *= 2.0F
    #|  x
    #|}
    #|fn d_aug() -> Double {
    #|  let mut x = 1.5
    #|  x -= 0.5
    #|  x /= 2.0
    #|  x
    #|}
    #|fn d_index_set() -> Double {
    #|  let mut xs = [1.5]
    #|  xs[0] += 2.25
    #|  xs[0]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "fadd float")
  assert_has(ir, "fmul float")
  assert_has(ir, "fsub double")
  assert_has(ir, "fdiv double")
  assert_has(ir, "fadd double")
}

///|
test "float and double arrays use width-aware storage" {
  let source =
    #|fn make_fs() -> Array[Float] { [0.5F, 1.5F, 2.25F] }
    #|fn make_ds() -> Array[Double] { [1.5, 2.25] }
    #|fn push_f() -> Unit {
    #|  let mut xs = [1.5F]
    #|  xs.push(2.25F)
    #|  ()
    #|}
    #|fn push_d() -> Unit {
    #|  let mut xs = [1.5]
    #|  xs.push(2.25)
    #|  ()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_float_array_raw(i32 3)")
  assert_has(ir, "call ptr @moonbit_make_double_array_raw(i32 2)")
  assert_has(ir, "call ptr @mb_array_push_float(ptr %")
  assert_has(ir, "call ptr @mb_array_push_double(ptr %")
}

///|
test "floats reject mixed types, integers, shifts and bitwise ops" {
  expect_failure(
    "fn f(a : Float, b : Double) -> Float { a + b }", "requires both operands to have the same floating-point type",
  )
  expect_failure(
    "fn f(a : Float, b : Int) -> Float { a + b }", "requires both operands to have the same floating-point type",
  )
  // A numeric literal is coerced to the float operand's type in a
  // comparison (see literal_range_test.mbt); a non-literal integer
  // operand still requires the same type.
  expect_failure(
    "fn f(a : Double, n : Int) -> Bool { a < n }", "requires both operands to have the same floating-point type",
  )
  expect_failure(
    "fn f(a : Float, b : Float) -> Float { a & b }", "operand of '&': expected Int, found Float",
  )
  expect_failure(
    "fn f(a : Float, n : Int) -> Float { a << n }", "operator '<<' requires an integer left operand",
  )
  expect_failure(
    "fn f() -> Float { parse_float(\"1.5\") }", "unknown function 'parse_float' in call",
  )
}

///|
test "match on Float and Double scrutinees: literal and range patterns" {
  // Float/Double literal patterns lower to ordered `fcmp oeq`;
  // range patterns to ordered `fcmp` predicates, so a NaN
  // scrutinee fails every comparison and falls through. Both
  // still require an explicit catch-all (frontend extension:
  // core rejects float ranges outright).
  let float_source =
    #|fn f(x : Float) -> Int {
    #|  match x {
    #|    1.5F => 1
    #|    0.0F..<=2.0F => 2
    #|    _ => 0
    #|  }
    #|}
  let float_ir = ir_of(float_source)
  assert_has(float_ir, "fcmp oeq float")
  assert_has(float_ir, "fcmp ole float")
  assert_has(float_ir, "fcmp oge float")
  let double_source =
    #|fn g(x : Double) -> Int {
    #|  match x {
    #|    1.5 => 1
    #|    0.0..<2.0 => 2
    #|    _ => 0
    #|  }
    #|}
  let double_ir = ir_of(double_source)
  assert_has(double_ir, "fcmp oeq double")
  assert_has(double_ir, "fcmp olt double")
  let float_no_catch_all =
    #|fn h(x : Float) -> Int {
    #|  match x {
    #|    1.5F => 1
    #|  }
    #|}
  expect_failure(
    float_no_catch_all, "match on Float must end with a wildcard '_' or binding catch-all pattern",
  )
  let double_no_catch_all =
    #|fn h(x : Double) -> Int {
    #|  match x {
    #|    1.5 => 1
    #|  }
    #|}
  expect_failure(
    double_no_catch_all, "match on Double must end with a wildcard '_' or binding catch-all pattern",
  )
  // Cross-width literal patterns are rejected.
  let float_double_lit =
    #|fn f(x : Float) -> Int {
    #|  match x {
    #|    1.5 => 1
    #|    _ => 0
    #|  }
    #|}
  expect_failure(
    float_double_lit, "double literal pattern cannot match a Float scrutinee",
  )
  let double_float_lit =
    #|fn f(x : Double) -> Int {
    #|  match x {
    #|    1.5F => 1
    #|    _ => 0
    #|  }
    #|}
  expect_failure(
    double_float_lit, "float literal pattern cannot match a Double scrutinee",
  )
  // Duplicate float literal patterns are rejected.
  let dup_float_lit =
    #|fn f(x : Float) -> Int {
    #|  match x {
    #|    1.5F => 1
    #|    1.5F => 2
    #|    _ => 0
    #|  }
    #|}
  expect_failure(dup_float_lit, "duplicate float literal pattern")
}

///|
test "riscv64 and aarch64 assembly emit for float and double programs" {
  let source =
    #|fn f_add(a : Float, b : Float) -> Float { a + b }
    #|fn d_add(a : Double, b : Double) -> Double { a + b }
    #|fn d_lt(a : Double, b : Double) -> Bool { a < b }
  let riscv = riscv_of(source)
  assert_has(riscv, "f_add:")
  assert_has(riscv, "fadd.s")
  assert_has(riscv, "fadd.d")
  assert_has(riscv, "flt.d")
  let arm = aarch64_of(source)
  assert_has(arm, "_f_add:")
  assert_has(arm, "fadd s")
  assert_has(arm, "fadd d")
  assert_has(arm, "fcmp")
}
