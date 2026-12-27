///|
test "until: unit-step and explicit step collect in order" {
  let ir = ir_of(
    (
      #|fn sum_until(n : Int) -> Int {
      #|  let mut acc = 0
      #|  for x in (0).until(n) {
      #|    acc = acc + x
      #|  }
      #|  acc
      #|}
      #|fn stepped() -> Int {
      #|  (1).until(10, step=3).fold(init=0, (acc : Int, x : Int) => acc + x)
      #|}
      #|fn down() -> Int {
      #|  (10).until(0, step=-3).fold(init=0, (acc : Int, x : Int) => acc + x)
      #|}
      #|fn incl() -> Int {
      #|  (0).until(4, inclusive=true).fold(init=0, (acc : Int, x : Int) => acc + x)
      #|}
    ),
  )
  assert_has(ir, "define i32 @sum_until(i32 %n)")
  assert_has(ir, "define i32 @stepped()")
  assert_has(ir, "define i32 @down()")
  assert_has(ir, "define i32 @incl()")
  assert_has(ir, "iter_until_cond")
}

///|
test "until: Int64 and Float forms typecheck" {
  let ir = ir_of(
    (
      #|fn big() -> Int64 {
      #|  (0L).until(5L, step=2L).fold(init=0L, (acc : Int64, x : Int64) => acc + x)
      #|}
      #|fn flt() -> Float {
      #|  (0.0).until(2.0, step=0.5).fold(init=0.0, (acc : Float, x : Float) => acc + x)
      #|}
    ),
  )
  assert_has(ir, "define i64 @big()")
  assert_has(ir, "define float @flt()")
}

///|
test "until: mismatched step type is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  (0).until(5, step=1L).fold(init=0, (acc : Int, x : Int) => acc + x)
      #|}
    ),
  )
  assert_has(message, "'.until()' step must be Int to match the receiver")
}

///|
test "until: mismatched end type is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  (0).until(5L).fold(init=0, (acc : Int, x : Int) => acc + x)
      #|}
    ),
  )
  assert_has(
    message, "'.until()' receiver and end must both be Int, Int64, Float or Double",
  )
}
