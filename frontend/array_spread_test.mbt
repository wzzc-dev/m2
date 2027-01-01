///|
test "array spread: concatenation with plain elements in order" {
  let ir = ir_of(
    (
      #|fn join(a : Array[Int], b : FixedArray[Int]) -> Array[Int] {
      #|  [..a, 99, ..b]
      #|}
      #|fn only_spread(xs : Array[String]) -> Array[String] {
      #|  [..xs]
      #|}
    ),
  )
  assert_has(ir, "define ptr @join(ptr %a, ptr %b)")
  assert_has(ir, "define ptr @only_spread(ptr %xs)")
  assert_has(ir, "spread_copy_cond")
}

///|
test "array spread: ReadOnlyArray source and expected FixedArray" {
  let ir = ir_of(
    (
      #|fn fa(ro : ReadOnlyArray[Int]) -> FixedArray[Int] {
      #|  [0, ..ro, 9]
      #|}
    ),
  )
  assert_has(ir, "define ptr @fa(ptr %ro)")
}

///|
test "array spread: non-array source is rejected" {
  let message = failure_of(
    (
      #|fn f(n : Int) -> Array[Int] {
      #|  [..n]
      #|}
    ),
  )
  assert_has(
    message, "array spread source must be an Array, FixedArray or ReadOnlyArray",
  )
}

///|
test "array spread: mismatched element type is rejected" {
  let message = failure_of(
    (
      #|fn f(xs : Array[String]) -> Array[Int] {
      #|  [1, ..xs]
      #|}
    ),
  )
  assert_has(message, "array spread source element")
}

///|
test "string spread: String and StringView sources concatenate" {
  let ir = ir_of(
    (
      #|fn pad_start(s : String, padding : String) -> String {
      #|  [..padding, ..s]
      #|}
      #|fn pad_end(v : StringView, padding : String) -> String {
      #|  [..v, ..padding]
      #|}
      #|fn add(a : StringView, b : StringView) -> StringView {
      #|  [..a, ..b]
      #|}
    ),
  )
  assert_has(ir, "define ptr @pad_start(ptr %s, ptr %padding)")
  assert_has(ir, "define ptr @pad_end(ptr %v, ptr %padding)")
  assert_has(ir, "define ptr @add(ptr %a, ptr %b)")
  assert_has(ir, "call ptr @moonbit_make_string_raw")
  assert_has(ir, "string_spread_copy_cond")
  assert_has(ir, "mb_regular_make_raw")
  let _ = riscv_of(
    (
      #|fn pad_start(s : String, padding : String) -> String {
      #|  [..padding, ..s]
      #|}
    ),
  )
  let _ = aarch64_of(
    (
      #|fn pad_end(v : StringView, padding : String) -> String {
      #|  [..v, ..padding]
      #|}
    ),
  )
}

///|
test "string spread: guard early return still propagates the expectation" {
  // `guard len < total_width else { return s }` desugars to
  // `SIf(cond, [..padding, ..s], Some(return s))`; the then-branch
  // must be re-checked under the enclosing `String` expectation
  // (not `None`) when the else branch is `ResNever`.
  let ir = ir_of(
    (
      #|fn pad_start(s : String, padding : String, total_width : Int32) -> String {
      #|  guard s.length() < total_width else { return s }
      #|  [..padding, ..s]
      #|}
      #|fn pad_end(v : StringView, padding : String, total_width : Int32) -> String {
      #|  guard v.length() < total_width else { return padding }
      #|  [..v, ..padding]
      #|}
    ),
  )
  assert_has(ir, "define ptr @pad_start(ptr %s, ptr %padding, i32 %total_width)")
  assert_has(ir, "define ptr @pad_end(ptr %v, ptr %padding, i32 %total_width)")
  assert_has(ir, "call ptr @moonbit_make_string_raw")
  assert_has(ir, "string_spread_copy_cond")
  let _ = riscv_of(
    (
      #|fn pad_start(s : String, padding : String, total_width : Int32) -> String {
      #|  guard s.length() < total_width else { return s }
      #|  [..padding, ..s]
      #|}
    ),
  )
  let _ = aarch64_of(
    (
      #|fn pad_end(v : StringView, padding : String, total_width : Int32) -> String {
      #|  guard v.length() < total_width else { return padding }
      #|  [..v, ..padding]
      #|}
    ),
  )
}

///|
test "string spread: non-string source is rejected" {
  let message = failure_of(
    (
      #|fn f(xs : Array[Int]) -> String {
      #|  [..xs]
      #|}
    ),
  )
  assert_has(
    message, "string spread source must be a String or StringView",
  )
}

///|
test "array spread: struct elements are rejected at lowering" {
  let message = failure_of(
    (
      #|struct P { x : Int }
      #|fn f(ps : Array[P]) -> Array[P] {
      #|  [..ps]
      #|}
    ),
  )
  assert_has(
    message, "array spread literals with struct elements are not supported",
  )
}
