///|
/// `#intrinsic("%array.rev_iter")` on `Array::rev_iter` desugars
/// to the same `SIterRev` node as the dot spelling, so
/// `self[:].rev_iter()` inside the declaration body and callers
/// using `xs.rev_iter()` share the `ResArray` reverse iteration.
test "Array::rev_iter intrinsic desugars to reverse iteration" {
  let source =
    #|#intrinsic("%array.rev_iter")
    #|#warnings("-unknown_intrinsic")
    #|#alias(rev_iterator, deprecated)
    #|pub fn[T] Array::rev_iter(self : Array[T]) -> Iter[T] {
    #|  self[:].rev_iter()
    #|}
    #|fn last(xs : Array[Int32]) -> Int32? {
    #|  xs.rev_iter().next()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Array__rev_iter__Int(ptr %self)")
  assert_has(ir, "define ptr @last(ptr %xs)")
}

///|
test "%array.rev_iter on a non-Array receiver is rejected" {
  expect_failure(
    (
      #|#intrinsic("%array.rev_iter")
      #|pub fn Bytes::rev_iter(self : Bytes) -> Iter[Byte] {
      #|  self[:].rev_iter()
      #|}
    ),
    "intrinsic '%array.rev_iter' is only defined on Array in the subset",
  )
}
