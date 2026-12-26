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
  // A plain `let` Array binding is a valid push receiver (the
  // shell mutates in place); a non-Array `let` binding is not.
  expect_failure(
    "fn f() -> Int { let s = \"x\"; s.push(1) }", "'.push()' receiver 's' must be a 'let mut' variable",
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
  expect_failure(
    "fn f() -> String { \"bad \\u{1234567}\" }", "'\\u{...}' escape must have at most 6 hex digits",
  )
  expect_failure(
    "fn f() -> String { \"bad \\u{110000}\" }", "'\\u{...}' escape must be a valid Unicode scalar value",
  )
  expect_failure(
    "fn f() -> String { \"bad \\u{D800}\" }", "'\\u{...}' escape must be a valid Unicode scalar value",
  )
  expect_failure(
    "fn f() -> String { \"bad \\u{}\" }", "'\\u{...}' escape must have at least one hex digit",
  )
}

///|
test "errors: unsupported array and string constructs" {
  // Spread literals are supported for Array/Bytes sources; a
  // non-array spread operand is rejected.
  expect_failure(
    "fn f() -> Array[Int] { [..1] }", "array spread literal source must be an Array, FixedArray or ArrayView, found Int",
  )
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
  expect_failure(
    "fn f() -> Int { match [1] { [a, b] => 0 } }", "match on an Array must end with a wildcard '_' or binding catch-all pattern",
  )
}
