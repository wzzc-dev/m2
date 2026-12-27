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
