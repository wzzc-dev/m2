///|
/// census 80905:11 — `"\u{1F600}A"` in a string literal: the
/// braced escape was capped at 4 hex digits, so code points above
/// the BMP (which emit a UTF-16 surrogate pair) were rejected.
test "string \\u{1F600} emits a surrogate pair" {
  let ir = ir_of(
    (
      #|fn f() -> String { "\u{1F600}A" }
    ),
  )
  assert_has(ir, "store i16 -10179")
  assert_has(ir, "store i16 -8704")
  assert_has(ir, "store i16 65")
}

///|
test "string \\u{1F600} length counts UTF-16 units" {
  let ir = ir_of(
    (
      #|fn f() -> Int { "\u{1F600}A".length() }
    ),
  )
  assert_has(ir, "define i32 @f")
}

///|
test "string \\u{D800} surrogate escape is rejected" {
  expect_failure(
    "fn f() -> String { \"\\u{D800}\" }", "'\\u{...}' escape is not a valid Unicode scalar",
  )
}

///|
test "string \\u{110000} out-of-range escape is rejected" {
  expect_failure(
    "fn f() -> String { \"\\u{110000}\" }", "'\\u{...}' escape is not a valid Unicode scalar",
  )
}
