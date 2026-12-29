///|
/// census 75106:46 — `"\b"` (and `"\f"`) in a string literal: the
/// string decoder lacked the backspace / form-feed escapes that the
/// char, byte and bytes decoders already accept.
test "string literal \\b and \\f decode to 8 and 12" {
  let ir = ir_of(
    (
      #|fn f() -> String { "a\bb\fc" }
    ),
  )
  assert_has(ir, "store i16 97")
  assert_has(ir, "store i16 8")
  assert_has(ir, "store i16 98")
  assert_has(ir, "store i16 12")
  assert_has(ir, "store i16 99")
}

///|
test "string literal unknown escape is still rejected" {
  expect_failure(
    "fn f() -> String { \"bad \\q\" }", "unsupported escape sequence in string literal",
  )
}
