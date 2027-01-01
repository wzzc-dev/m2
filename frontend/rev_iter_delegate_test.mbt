///|
/// Regression tests for the census `String::rev_iter` error: a
/// `String` receiver's `.rev_iter()` delegates to the
/// `StringView::rev_iter` `Type::method` (a real `Iter(fn() {...})`
/// body in core). Extraction folds every `.rev_iter()` into the
/// `SIterRev` source-cursor node, so the `SIterRev` arm now routes
/// a `ResStringView` receiver through `check_builtin_method_call`
/// instead of rejecting it, and the Iter-return gate accepts
/// `SIterRev` as a constructor shape.

///|
test "String::rev_iter delegation to StringView::rev_iter compiles and drains" {
  let ir = ir_of(
    (
      #|pub fn StringView::rev_iter(self : StringView) -> Iter[Char] {
      #|  let mut index = 0
      #|  Iter(fn() {
      #|    guard index < 10 else { None }
      #|    index += 1
      #|    Some('x')
      #|  })
      #|}
      #|pub fn String::rev_iter(self : String) -> Iter[Char] {
      #|  self[:].rev_iter()
      #|}
      #|fn collect(s : String) -> Int32 {
      #|  let mut n = 0
      #|  for _ in s.rev_iter() {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define ptr @String__rev_iter")
  assert_has(ir, "define ptr @StringView__rev_iter")
}

test "bare Iter constructor callee for StringView::rev_iter compiles" {
  let ir = ir_of(
    (
      #|pub fn StringView::rev_iter(self : StringView) -> Iter[Char] {
      #|  Iter(fn() { None })
      #|}
      #|pub fn String::rev_iter(self : String) -> Iter[Char] {
      #|  self[:].rev_iter()
      #|}
    ),
  )
  assert_has(ir, "define ptr @String__rev_iter")
}

test ".rev_iter() on an Int receiver is still rejected" {
  expect_failure(
    (
      #|fn f(x : Int) -> Int32 {
      #|  let it = x.rev_iter()
      #|  0
      #|}
    ),
    "'.rev_iter()' target: expected an Array, ArrayView, MutArrayView, BytesView or StringView type",
  )
}
