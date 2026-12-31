///|
/// A wide plain integer literal (no suffix, value outside the
/// `Int32` range) in a binary operator narrows to its partner's
/// integer type. Previously the literal was checked before the
/// partner, with no `expected` hint (an unannotated `let` does not
/// inherit one), so `narrow_wide_literal` rejected it even though
/// the partner (`UInt64` here) pinned the type.

///|
test "wide hex mask in & against UInt64 narrows to UInt64" {
  let ir = ir_of(
    (
      #|fn set_low_word(bits : UInt64) -> UInt64 {
      #|  bits & 0xFFFF_FFFF_0000_0000
      #|}
    ),
  )
  assert_has(ir, "define")
}

test "wide hex mask in | against UInt64 narrows to UInt64" {
  let ir = ir_of(
    (
      #|fn f(bits : UInt64) -> UInt64 {
      #|  bits | 0xFFFF_FFFF_0000_0000
      #|}
    ),
  )
  assert_has(ir, "define")
}

test "wide decimal in + against Int64 narrows to Int64" {
  let ir = ir_of(
    (
      #|fn f(x : Int64) -> Int64 {
      #|  x + 9223372036854775807
      #|}
    ),
  )
  assert_has(ir, "define")
}

test "wide hex mask on the left of & against UInt64 narrows to UInt64" {
  let ir = ir_of(
    (
      #|fn f(bits : UInt64) -> UInt64 {
      #|  0xFFFF_FFFF_0000_0000 & bits
      #|}
    ),
  )
  assert_has(ir, "define")
}

test "wide literal against Int is still rejected" {
  expect_failure(
    (
      #|fn f(x : Int) -> Int {
      #|  x + 9223372036854775807
      #|}
    ),
    "outside the Int range",
  )
}

test "wide literal against Double coerces through the float path" {
  let ir = ir_of(
    (
      #|fn f(x : Double) -> Double {
      #|  x + 9223372036854775807
      #|}
    ),
  )
  assert_has(ir, "define")
}
