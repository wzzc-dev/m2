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

test ".rev() delegates String and StringView receivers to the declared method" {
  let ir = ir_of(
    (
      #|pub fn StringView::rev_iter(self : StringView) -> Iter[Char] {
      #|  Iter(fn() { None })
      #|}
      #|pub fn StringView::rev(self : StringView) -> String {
      #|  let buf = StringBuilder(capacity=self.length())
      #|  for c in self.rev_iter() {
      #|    buf.write_char(c)
      #|  }
      #|  buf.to_string()
      #|}
      #|pub fn String::rev(self : String) -> String {
      #|  self[:].rev()
      #|}
      #|fn use_string(s : String) -> String { s.rev() }
      #|fn use_view(v : StringView) -> String { v.rev() }
    ),
  )
  assert_has(ir, "define ptr @String__rev")
  assert_has(ir, "define ptr @StringView__rev")
}

test ".rev() delegates ArrayView and FixedArray receivers to the declared method" {
  let ir = ir_of(
    (
      #|pub fn[T] ArrayView::rev(self : ArrayView[T]) -> Array[T] {
      #|  let len = self.length()
      #|  let arr = Array::unsafe_make_uninit(len)
      #|  for i in 0..<len {
      #|    arr.unsafe_set(i, self.unsafe_get(len - i - 1))
      #|  }
      #|  arr
      #|}
      #|pub fn[T] FixedArray::rev(self : FixedArray[T]) -> FixedArray[T] {
      #|  match self {
      #|    [] => []
      #|    [.., first] => {
      #|      let res = FixedArray::make(self.length(), first)
      #|      let len = self.length()
      #|      for i in 1..<len {
      #|        res[i] = self[len - 1 - i]
      #|      }
      #|      res
      #|    }
      #|  }
      #|}
      #|fn use_arrayview(v : ArrayView[Int]) -> Array[Int] { v.rev() }
      #|fn use_fixed(f : FixedArray[Int]) -> FixedArray[Int] { f.rev() }
    ),
  )
  assert_has(ir, "define ptr @ArrayView__rev")
  assert_has(ir, "define ptr @FixedArray__rev")
  assert_has(ir, "pat_test_ok")
}

test ".rev() on an Int receiver is still rejected" {
  expect_failure(
    (
      #|fn f(x : Int) -> Int32 {
      #|  let y = x.rev()
      #|  0
      #|}
    ),
    "'.rev()' target: expected an Array, ArrayView, FixedArray, ReadOnlyArray, String or StringView type",
  )
}
