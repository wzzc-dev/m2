///|
/// `#intrinsic("%arrayview.rev_iter")` on `ArrayView::rev_iter`
/// desugars to the same `SIterRev` node as the dot spelling, so
/// `self.rev_iter()` inside the declaration body and callers using
/// `xs[1:4].rev_iter()` share the `ResArrayView` reverse iteration.
test "ArrayView::rev_iter intrinsic desugars to reverse iteration" {
  let source =
    #|#intrinsic("%arrayview.rev_iter")
    #|#warnings("-unknown_intrinsic")
    #|#alias(rev_iterator, deprecated)
    #|pub fn[T] ArrayView::rev_iter(self : ArrayView[T]) -> Iter[T] {
    #|  self.rev_iter()
    #|}
    #|fn last(xs : Array[Int32]) -> Int32? {
    #|  xs[1:4].rev_iter().next()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @ArrayView__rev_iter__Int(ptr %self)")
  assert_has(ir, "define ptr @last(ptr %xs)")
}

///|
test "%arrayview.rev_iter on a non-ArrayView receiver is rejected" {
  expect_failure(
    (
      #|#intrinsic("%arrayview.rev_iter")
      #|pub fn Bytes::rev_iter(self : Bytes) -> Iter[Byte] {
      #|  self[:].rev_iter()
      #|}
    ),
    "intrinsic '%arrayview.rev_iter' is only defined on ArrayView in the subset",
  )
}
