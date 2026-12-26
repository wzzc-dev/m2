///|
test "errors: array literal and indexing type rules" {
  expect_failure(
    "fn f() -> Int { let xs = [1, true]; xs[0] }", "array literal element: expected Int, found Bool",
  )
  expect_failure(
    "fn f() -> Int { let xs = [1, \"x\"]; xs[0] }", "array literal element: expected Int, found String",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs[true] }", "operand of 'array index': expected Int, found Bool",
  )
  expect_failure(
    "fn f(n : Int) -> Int { n[0] }", "indexing target: expected an Array, FixedArray, ArrayView, MutArrayView, Bytes, BytesView or StringView type, found Int",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Unit { xs[0] = true; () }", "assigned array element: expected Int, found Bool",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Unit { xs[0] = xs; () }", "assigned array element: expected Int, found Array[Int]",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Unit { xs[0] += \"x\"; () }", "operand of '+': expected Int, found String",
  )
  // `&&=`/`<<=` are not parser-level augmented assignments, so the
  // aug-op rejection in typecheck is exercised through a value of the
  // wrong type instead (covered above); shift aug-ops stay rejected
  // at the parser level.
  expect_failure(
    "fn f(s : String) -> Int { s[0] }", "indexing target: expected an Array, FixedArray, ArrayView, MutArrayView, Bytes, BytesView or StringView type, found String",
  )
  expect_failure(
    "fn f() -> Int { [1, 2][true] }", "operand of 'array index': expected Int, found Bool",
  )
}

///|
test "errors: length() and string typing rules" {
  expect_failure(
    "fn f(n : Int) -> Int { n.length() }", "'.length()' is only supported on Array, FixedArray, ArrayView, MutArrayView, ReadOnlyArray, String, Bytes, BytesView, StringView, HashMap and HashSet in the subset",
  )
  expect_failure(
    "fn f(b : Bool) -> Int { b.length() }", "'.length()' is only supported on Array, FixedArray, ArrayView, MutArrayView, ReadOnlyArray, String, Bytes, BytesView, StringView, HashMap and HashSet in the subset",
  )
  expect_failure(
    "fn f(s : String) -> Int { s.length(1) }", "'.length()' takes no arguments in the subset",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs.push(1) }", "'.push()' receiver 'xs' must be a 'let mut' variable",
  )
  expect_failure(
    "fn f() -> String { \"a\" + 1 }", "right operand of '+': expected String, found Int",
  )
  expect_failure(
    "fn f() -> Int { \"a\" + \"b\" }", "body of function 'f': expected Int, found String",
  )
  expect_failure(
    "fn f(s : String) -> Int { s - s }", "operand of '-': expected Int, found String",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { xs + xs }", "operand of '+': expected Int, found Array[Int]",
  )
}

///|
test "errors: array iteration and string literal escapes" {
  expect_failure(
    "fn f(xs : Array[Int]) -> Unit { for x in xs { x = 1; () } }", "cannot assign to immutable variable 'x'",
  )
  expect_failure(
    "fn f() -> String { \"bad \\q\" }", "unsupported escape sequence in string literal",
  )
  expect_failure(
    "fn f() -> String { \"bad \\u{12\" }", "unterminated '\\u{...}' escape",
  )
  // `\u{12345}` is a valid Unicode scalar above the BMP: it
  // decodes to a surrogate pair (see mini_record-era tests).
  expect_failure(
    "fn f() -> String { \"bad \\u{D800}\" }", "'\\u{...}' escape is not a valid Unicode scalar",
  )
  expect_failure(
    "fn f() -> String { \"bad \\u{}\" }", "'\\u{...}' escape must have at least one hex digit",
  )
}

///|
test "errors: unsupported array and string constructs" {
  // Array spread literals are supported (see mini_spread).
  expect_failure(
    "fn f() -> Int { [for i, j in 0..<3 => i].length() }", "list comprehension over an Iter supports only a single loop variable",
  )
  // Multiline strings are supported (see small_classes_test.mbt):
  // a plain one lowers to a `SStringLit` and an interpolated one
  // desugars through `extract_interp`.
  let _multiline_source =
    #|fn f() -> String {
    #|  #|hello
    #|  #|world
    #|}
  let _ = ir_of(_multiline_source)
  // Interpolated strings desugar to `SToString` + concatenation
  // (see small_classes_test.mbt); a non-`Show` interpolation is
  // still rejected by the `SToString` check.
  expect_failure(
    "fn f() -> String { \"a\\{(1, 2)}\" }", "'.to_string()' is only supported on integer, Float, Double, Bool, String, Bytes, Array and FixedArray",
  )
  // A fixed-length array pattern against a literal scrutinee of
  // a different length is rejected at lowering (the pattern's
  // length guard fails at runtime); the exhaustiveness check
  // accepts the shape. Kept as a positive compile: the guard
  // emits a runtime length check, not a static error.
  let _ = ir_of("fn f() -> Int { match [1, 2] { [a, b] => a + b } }")
}
