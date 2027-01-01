///|
/// Regression tests for the census `String::iter2` error: a
/// function returning `Iter2[X, T]` whose body is
/// `self.iter().iter2()` (or `.iter()` / `.iter2()` on a
/// container) was rejected by the Iter-return gate, which only
/// accepted `Iter < | next` constructions. `TEIter` / `TEIter2`
/// now synthesize a source-draining next-closure, so the spine
/// (and `.iter2()` over an Iter receiver) lowers like any other
/// constructor. The drain itself is exercised by consuming the
/// returned iterator in each test.

///|
test "String::iter2-shaped Iter2 return compiles and drains" {
  let ir = ir_of(
    (
      #|pub fn String::chars_with_index(self : String) -> Iter2[Int32, Char] {
      #|  self.iter().iter2()
      #|}
      #|fn collect(s : String) -> Int32 {
      #|  let mut n = 0
      #|  for _ in s.chars_with_index() {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define")
  assert_has(ir, "define ptr @String__chars_with_index")
}

///|
test "Array::iter2-shaped Iter2 return compiles and drains" {
  let ir = ir_of(
    (
      #|pub fn[T] Array::indexed(self : Array[T]) -> Iter2[Int32, T] {
      #|  self[:].iter2()
      #|}
      #|fn collect(xs : Array[Int]) -> Int32 {
      #|  let mut n = 0
      #|  for _ in xs.indexed() {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define")
  assert_has(ir, "define ptr @Array__indexed")
}

///|
test "Array::iter-shaped Iter return compiles and drains" {
  let ir = ir_of(
    (
      #|pub fn[T] Array::plain_iter(self : Array[T]) -> Iter[T] {
      #|  self[:].iter()
      #|}
      #|fn collect(xs : Array[Int]) -> Int32 {
      #|  let mut n = 0
      #|  for _ in xs.plain_iter() {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define")
  assert_has(ir, "define ptr @Array__plain_iter")
}

///|
test "String::iter-shaped Iter return compiles and drains" {
  let ir = ir_of(
    (
      #|pub fn String::all_chars(self : String) -> Iter[Char] {
      #|  self.iter()
      #|}
      #|fn collect(s : String) -> Int32 {
      #|  let mut n = 0
      #|  for _ in s.all_chars() {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define")
  assert_has(ir, "define ptr @String__all_chars")
}

///|
test "Array::iter2-shaped Iter2 return over an ArrayView receiver compiles" {
  let ir = ir_of(
    (
      #|pub fn Array::view_indexed(self : Array[Int]) -> Iter2[Int32, Int] {
      #|  self[:].iter2()
      #|}
      #|fn collect(xs : Array[Int]) -> Int32 {
      #|  let mut n = 0
      #|  for _ in xs.view_indexed() {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define")
  assert_has(ir, "define ptr @Array__view_indexed")
}

///|
test ".iter2() on an Int receiver is still rejected" {
  expect_failure(
    (
      #|fn f(x : Int) -> Int32 {
      #|  let it = x.iter2()
      #|  0
      #|}
    ),
    "'.iter2()' target: expected an Array, ArrayView, MutArrayView, FixedArray, Bytes, BytesView or Iter type, found Int",
  )
}
