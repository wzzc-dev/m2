///|
/// A bare trait-method reference (`Compare::compare`) desugars to
/// a forwarding closure over the qualified call; the closure's
/// parameters take their types from the use site's annotation and
/// the body dispatches through the receiver's impl.
test "bare trait-method reference forwards to the qualified call" {
  let source =
    #|trait Compare {
    #|  fn compare(Self, Self) -> Int32
    #|}
    #|impl Compare for Byte with fn compare(self : Byte, that : Byte) -> Int32 {
    #|  if self < that {
    #|    -1
    #|  } else if self > that {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|fn sort_cmp(a : Byte, b : Byte) -> Int32 {
    #|  let cmp : (Byte, Byte) -> Int32 = Compare::compare
    #|  cmp(a, b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Compare_Byte_compare(i32 %self, i32 %that)")
  assert_has(ir, "call i32 @impl_Compare_Byte_compare(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// A bare reference to a method the trait does not declare stays
/// rejected.
test "bare trait-method reference to an unknown method stays rejected" {
  let bad =
    #|trait Compare {
    #|  fn compare(Self, Self) -> Int32
    #|}
    #|fn use_bad() -> Int32 {
    #|  let cmp : (Int32, Int32) -> Int32 = Compare::missing
    #|  cmp(1, 2)
    #|}
  // The local trait is found, so the desugar runs and typecheck
  // rejects the method the trait does not declare.
  expect_failure(bad, "static call 'Compare::missing' has no such trait method")
}
