///|
test "char literal patterns match an Int scrutinee by code unit" {
  // Core's quickcheck shape: `Array[Int]` holds UTF-16 code
  // units, so `match other[pos] { 'a' => ... }` compares the
  // code unit directly.
  let source =
    #|fn swap_unit(units : Array[Int], pos : Int) -> Int {
    #|  match units[pos] {
    #|    'a' => 98
    #|    'b' => 97
    #|    '😀' => 128513
    #|    _ => 0
    #|  }
    #|}
    #|fn swap_char(c : Char) -> Char {
    #|  match c {
    #|    'a' => 'b'
    #|    'b' => 'a'
    #|    _ => 'x'
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @swap_unit(ptr %units, i32 %pos)")
  assert_has(ir, "define i32 @swap_char(i32 %c)")
}

///|
test "char range bounds match an Int scrutinee by code unit" {
  // Same UTF-16 code unit shape as the literal test: a char
  // range bound on an `Array[Int]` element compares code units.
  let source =
    #|fn bucket(unit : Int) -> Int {
    #|  match unit {
    #|    'a'..='z' => 1
    #|    'A'..='Z' => 2
    #|    '0'..='9' => 3
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @bucket(i32 %unit)")
}

test "char range bound still rejects other scrutinee types" {
  let source =
    #|fn f(n : Int64) -> Int {
    #|  match n {
    #|    'a'..='z' => 1
    #|    _ => 0
    #|  }
    #|}
  expect_failure(
    source,
    "char range bound cannot match a Int64 scrutinee",
  )
}

///|
test "char literal compares against integer operands by code unit" {
  // Core's `String::unsafe_get` / `code_unit_iter` yields compare
  // directly against char literals (`cu != '0'`, `code < ' '`,
  // `unit == '"'`); a char literal against an integer operand is
  // its UTF-16 code unit, in either operand order.
  let source =
    #|fn eq_int(unit : Int) -> Bool {
    #|  unit == 'a' && 'b' != unit
    #|}
    #|fn lt_unit(unit : Int) -> Bool {
    #|  unit < ' ' || 'z' >= unit
    #|}
    #|fn eq_u16(unit : UInt16) -> Bool {
    #|  unit == '"'
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @eq_int(i32 %unit)")
  assert_has(ir, "define i1 @lt_unit(i32 %unit)")
  assert_has(ir, "define i1 @eq_u16(i32 %unit)")
}

test "char literal .to_int() keeps Char despite Int expectation" {
  // The acceptance program's `char_ascii_code` shape: a char
  // literal receiver of `.to_int()` in an `-> Int` function must
  // stay `ResChar` (the expected-type code-unit coercion in the
  // `SCharLit` arm would otherwise re-type it as an integer
  // literal before the `SCharToInt` arm sees it).
  let ir = ir_of(
    (
      #|fn char_ascii_code() -> Int {
      #|  'A'.to_int()
      #|}
      #|fn char_cjk_code() -> Int {
      #|  '中'.to_int()
      #|}
    ),
  )
  assert_has(ir, "define i32 @char_ascii_code")
  assert_has(ir, "define i32 @char_cjk_code")
  // The `UInt`-expected sibling: `'é'.to_uint()` in an `-> UInt`
  // function hits the same coercion in the `SCharToUInt` arm.
  let ir2 = ir_of(
    (
      #|fn char_to_uint() -> UInt {
      #|  'é'.to_uint()
      #|}
    ),
  )
  assert_has(ir2, "define i32 @char_to_uint")
}

test "char literal arithmetic against integer operands by code unit" {
  // Core's ASCII fold (`ascii_fold_lower_u16` / `ascii_case_pair_u16`):
  // a `UInt16` code unit is subtracted from / bit-or'd with char
  // literals; in the arithmetic arms a char literal against an
  // integer operand is its UTF-16 code unit, in either order.
  let source =
    #|fn fold_lower(c : UInt16) -> UInt16 {
    #|  if c - 'A' < 26 { c | 0x20 } else { c }
    #|}
    #|fn case_pair(a : UInt16, b : UInt16) -> Bool {
    #|  (a ^ b) == 0x20 && (a | 0x20) - 'a' < 26
    #|}
    #|fn shifted(n : Int) -> Int {
    #|  'a' - n + n * 2
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @fold_lower(i32 %c)")
  assert_has(ir, "define i1 @case_pair(i32 %a, i32 %b)")
  assert_has(ir, "define i32 @shifted(i32 %n)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

test "char value still rejects integer comparison" {
  // Only a char *literal* coerces to the integer code unit; a
  // Char-valued expression keeps the strict Char rule.
  let source =
    #|fn f(c : Char, n : Int) -> Bool {
    #|  c == n
    #|}
  expect_failure(source, "right operand of '==': expected Char, found Int")
}

///|
///|
test "char literal patterns match a UInt16 scrutinee by code unit" {
  // Core's escape shape: `String::unsafe_get` / `StringView::unsafe_get`
  // yield a `UInt16` UTF-16 code unit, matched against char literals
  // (including an or-pattern alias bound as the `UInt16` unit).
  let source =
    #|fn escape_like(code : UInt16) -> Int {
    #|  match code {
    #|    '"' | '\\' as c => if c == '"' { 1 } else { 2 }
    #|    '\n' => 10
    #|    '\t' => 9
    #|    _ => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @escape_like(i32 %code)")
  let riscv = riscv_of(source)
  assert_has(riscv, "escape_like:")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "escape_like:")
}

///|
test "char range bounds match a UInt16 scrutinee by code unit" {
  let source =
    #|fn is_digit_unit(unit : UInt16) -> Bool {
    #|  match unit {
    #|    '0'..='9' => true
    #|    _ => false
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @is_digit_unit(i32 %unit)")
}

///|
test "integer literal patterns match a UInt scrutinee" {
  // Core's `build_ascii_char_set` shape: `c.to_uint()` yields a
  // `UInt`, matched with plain unsuffixed literals.
  let source =
    #|fn word_index(code : UInt) -> Int {
    #|  match code >> 7 {
    #|    0 => 0
    #|    1 => 1
    #|    2 => 2
    #|    _ => 3
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @word_index(i32 %code)")
  let riscv = riscv_of(source)
  assert_has(riscv, "word_index:")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "word_index:")
}

///|
test "char literal pattern still rejects other scrutinee types" {
  let source =
    #|fn f(n : Int64) -> Int {
    #|  match n {
    #|    'a' => 1
    #|    _ => 0
    #|  }
    #|}
  expect_failure(
    source,
    "char literal pattern cannot match a Int64 scrutinee",
  )
}
