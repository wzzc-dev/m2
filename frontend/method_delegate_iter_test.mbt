///|
/// Regression tests for the census `String::suffixes` error: a
/// wrapper whose body is a single builtin *method* call
/// delegating to a closure-ified `Iter`-returning callee
/// (`self[:].suffixes(include_empty~)`). `subexpr_is_iter_constr_only`
/// accepted only `SCall` delegation; the method-call form now
/// resolves through `builtin_methods` / `sigs` like the real
/// `check_builtin_method_call` and recurses on the callee body.
/// Lowering needs no change: the call already types as `TECall`
/// and `lower_iter_constr_value` hands the callee's next-closure
/// `ptr` return straight through.

///|
test "method delegation with a labelled default argument to an Iter constructor" {
  let ir = ir_of(
    (
      #|pub fn StringView::suffixes(
      #|  self : StringView,
      #|  include_empty~ : Bool = false,
      #|) -> Iter[StringView] {
      #|  let mut done = false
      #|  Iter(() => {
      #|    if done { None } else { done = true; Some(self) }
      #|  })
      #|}
      #|pub fn String::suffixes(
      #|  self : String,
      #|  include_empty~ : Bool = false,
      #|) -> Iter[StringView] {
      #|  self[:].suffixes(include_empty~)
      #|}
      #|fn collect(s : String) -> Int32 {
      #|  let mut n = 0
      #|  for _ in s.suffixes() {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define")
  assert_has(ir, "define ptr @String__suffixes")
  assert_has(ir, "define ptr @StringView__suffixes")
}

///|
test "method delegation without arguments to an Iter constructor" {
  let ir = ir_of(
    (
      #|pub fn StringView::code_unit_iter(self : StringView) -> Iter[UInt16] {
      #|  let mut done = false
      #|  Iter(() => {
      #|    if done { None } else { done = true; Some(0) }
      #|  })
      #|}
      #|pub fn String::code_unit_iter(self : String) -> Iter[UInt16] {
      #|  self[:].code_unit_iter()
      #|}
      #|fn collect(s : String) -> UInt16 {
      #|  let mut total : UInt16 = 0
      #|  for x in s.code_unit_iter() {
      #|    total = total + x
      #|  }
      #|  total
      #|}
    ),
  )
  assert_has(ir, "define")
  assert_has(ir, "define ptr @String__code_unit_iter")
}

///|
test "method delegation to a non-constructor Iter callee is still rejected" {
  expect_failure(
    (
      #|pub fn StringView::source(self : StringView) -> Iter[StringView] {
      #|  let it = self[:].suffixes()
      #|  it
      #|}
      #|pub fn String::source(self : String) -> Iter[StringView] {
      #|  self[:].source()
      #|}
    ),
    "Iter return type",
  )
}

///|
test "self-recursive method delegation to an Iter constructor is rejected, not looped" {
  expect_failure(
    (
      #|pub fn StringView::recurse(self : StringView) -> Iter[StringView] {
      #|  self.recurse()
      #|}
    ),
    "Iter return type",
  )
}
