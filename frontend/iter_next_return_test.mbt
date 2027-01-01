///|
/// Regression tests for the census `String::iter` error: a
/// next-closure with no return annotation was checked against a
/// `Unit` placeholder for `return`, so `return Some(c)` in an
/// `Iter[Char]` next-closure raised "return value: expected Unit,
/// found Option__Char". An unannotated closure now derives its
/// `return` placeholder from the expected function/result type
/// (the `SIterConstr` arm's `Option[T]` hint); with no expected
/// hint it still falls back to `Unit`.

///|
test "Iter next-closure returns Some(Int) from a guard" {
  let ir = ir_of(
    (
      #|pub fn Int32::until(self : Int32, end : Int32) -> Iter[Int32] {
      #|  let mut i = self
      #|  Iter(fn() {
      #|    guard i < end else { None }
      #|    let value = i
      #|    i = i + 1
      #|    return Some(value)
      #|  })
      #|}
      #|fn collect(x : Int32, end : Int32) -> Int32 {
      #|  let mut n = 0
      #|  for _ in x.until(end) {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define")
  assert_has(ir, "define ptr @Int32__until")
}

///|
test "Iter[Char] next-closure returns Some(Char) from a guard" {
  let ir = ir_of(
    (
      #|pub fn String::chars(self : String) -> Iter[Char] {
      #|  let mut index = 0
      #|  let len = self.length()
      #|  Iter(fn() {
      #|    guard index < len else { None }
      #|    index += 1
      #|    return Some('a')
      #|  })
      #|}
      #|fn collect(s : String) -> Int32 {
      #|  let mut n = 0
      #|  for _ in s.chars() {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define")
  assert_has(ir, "define ptr @String__chars")
}

///|
test "Iter next-closure returns Some(UInt16) from a guard" {
  let ir = ir_of(
    (
      #|pub fn String::code_unit_iter(self : String) -> Iter[UInt16] {
      #|  let mut index = 0
      #|  let len = self.length()
      #|  Iter(fn() {
      #|    guard index < len else { None }
      #|    index += 1
      #|    return Some(97)
      #|  })
      #|}
      #|fn collect(s : String) -> Int32 {
      #|  let mut n = 0
      #|  for _ in s.code_unit_iter() {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define")
  assert_has(ir, "define ptr @String__code_unit_iter")
}

///|
test "unannotated closure without an expected hint still rejects a value return" {
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let g = () => {
      #|    return Some(1)
      #|  }
      #|  g()
      #|}
    ),
    "return value: expected Unit, found Option__Int",
  )
}
