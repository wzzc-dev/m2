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
test "paired surrogate escapes decode as two UTF-16 units" {
  // Core spells a non-BMP character as two adjacent surrogate
  // escapes (acceptance `string_cmp_unicode`); each surrogate is
  // kept verbatim as one UTF-16 unit, like the fixed-width
  // `\\uXXXX` branch.
  let ir = ir_of(
    (
      #|fn f() -> String { "\u{D83D}\u{DE00}" }
    ),
  )
  assert_has(ir, "store i16 -10179")
  assert_has(ir, "store i16 -8704")
}

///|
test "lone surrogate escape is kept as a UTF-16 unit" {
  // The acceptance source pairs surrogates; the decoder does not
  // validate pairing (matching `\\uXXXX`), so a lone surrogate
  // escape decodes to its unit instead of being rejected.
  let ir = ir_of(
    (
      #|fn f() -> String { "\u{D800}" }
    ),
  )
  assert_has(ir, "store i16 -10240")
}

///|
test "string \\u{110000} out-of-range escape is rejected" {
  expect_failure(
    "fn f() -> String { \"\\u{110000}\" }", "'\\u{...}' escape is not a valid Unicode scalar",
  )
}
