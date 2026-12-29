///|
/// census 76949:24 — `text.clamped_view(start~, end?)`: the
/// `end?` optional pun was rejected by the view arm's fallthrough,
/// and a `LabelledOption` `end?` bound (an `Option[Int]`) hit the
/// view node's plain-`Int` bound check. The view arm now unwraps
/// `?`-labelled bounds with a `Some`/`None` match.
test "clamped_view start~ end? puns unwrap the Option end" {
  let ir = ir_of(
    (
      #|fn f(s : String, start : Int32, end : Int32?) -> Int {
      #|  let v = s.clamped_view(start~, end?)
      #|  v.length()
      #|}
    ),
  )
  assert_has(ir, "define i32 @f")
}

///|
test "clamped_view start? end? unwraps both optional bounds" {
  let ir = ir_of(
    (
      #|fn f(s : String, start : Int32?, end : Int32?) -> Int {
      #|  let v = s.clamped_view(start?, end?)
      #|  v.length()
      #|}
    ),
  )
  assert_has(ir, "define i32 @f")
}

///|
test "exact_view end? labelled option unwraps" {
  let ir = ir_of(
    (
      #|fn f(xs : Array[Int32], end : Int32?) -> Int {
      #|  let v = xs.exact_view(end?)
      #|  v.length()
      #|}
    ),
  )
  assert_has(ir, "define i32 @f")
}

///|
test "view arm still rejects unknown labels" {
  expect_failure(
    "fn f(s : String) -> Int { s.clamped_view(foo=1).length() }", "only takes 'start~' and 'end?' arguments",
  )
}
