///|
/// Regression tests for the `Double::until` / `Int32::until` /
/// `Int64::until` census error: those wrappers delegate to a
/// generic `until_impl` whose body mixes an early-return `[||]`
/// guard (`if step == zero { return [||] }`), `let mut` state and
/// a trailing `Iter(() => ...)` constructor. The Iter-return gate
/// (`subexpr_is_iter_constr_only`) and `lower_iter_constr_value`
/// accept that spine, plus a single-call delegation to a
/// closure-ified Iter-returning callee, without accepting source
/// iterators like `xs.iter()`.

///|
let until_traits_source : String =
  (
    #|pub trait Add {
    #|  fn add(self : Self, other : Self) -> Self
    #|}
    #|pub trait Compare {
    #|  fn compare(self : Self, other : Self) -> Int32
    #|  fn lt(x : Self, y : Self) -> Bool
    #|  fn le(x : Self, y : Self) -> Bool
    #|  fn gt(x : Self, y : Self) -> Bool
    #|  fn ge(x : Self, y : Self) -> Bool
    #|}
    #|pub trait Default {
    #|  fn default() -> Self
    #|}
    #|pub impl Add for Int32 with fn add(self, other) = "%i32_add"
    #|pub impl Compare for Int32 with fn compare(self, other) = "%i32_compare"
    #|pub impl Compare for Int32 with fn lt(x, y) = "%i32.lt"
    #|pub impl Compare for Int32 with fn le(x, y) = "%i32.le"
    #|pub impl Compare for Int32 with fn gt(x, y) = "%i32.gt"
    #|pub impl Compare for Int32 with fn ge(x, y) = "%i32.ge"
    #|pub impl Default for Int32 with fn default() = "%i32_default"
    #|
  )

///|
let until_impl_source : String =
  (
    #|fn[T : Add + Compare + Default] until_impl(
    #|  start : T,
    #|  end : T,
    #|  step : T,
    #|  inclusive : Bool,
    #|) -> Iter[T] {
    #|  let zero = Default::default()
    #|  if step == zero {
    #|    return [||]
    #|  }
    #|  let mut i = start
    #|  let mut done = false
    #|  Iter(() => {
    #|    guard !done else { None }
    #|    guard (step > zero && i < end) ||
    #|      (step < zero && i > end) ||
    #|      (inclusive && i == end) else {
    #|      None
    #|    }
    #|    let value = i
    #|    let next = i + step
    #|    if (step > zero && next >= i) || (step < zero && next <= i) {
    #|      i = next
    #|    } else {
    #|      done = true
    #|    }
    #|    Some(value)
    #|  })
    #|}
    #|fn Int32::until(
    #|  self : Int32,
    #|  end : Int32,
    #|  step~ : Int32 = 1,
    #|  inclusive~ : Bool = false,
    #|) -> Iter[Int32] {
    #|  until_impl(self, end, step, inclusive)
    #|}
    #|
  )

///|
test "until: generic impl with early-return empty iter and wrapper delegation lowers" {
  let ir = ir_of(
    until_traits_source + until_impl_source + (
      #|fn collect(start : Int32, end : Int32) -> Int32 {
      #|  let mut n = 0
      #|  for _ in start.until(end) {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define")
  assert_has(ir, "define ptr @until_impl__Int")
}

///|
test "until: ascending order, exclusive end by default" {
  let ir = ir_of(
    until_traits_source + until_impl_source + (
      #|fn run() -> Int32 {
      #|  let mut total = 0
      #|  for x in (0 : Int32).until(5, step=2) {
      #|    total = total + x
      #|  }
      #|  total
      #|}
    ),
  )
  assert_has(ir, "define")
}

///|
test "until: inclusive end is accepted through the wrapper" {
  let ir = ir_of(
    until_traits_source + until_impl_source + (
      #|fn run() -> Int32 {
      #|  let mut n = 0
      #|  for _ in (0 : Int32).until(4, inclusive=true) {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define")
}

///|
test "until: negative step walks down" {
  let ir = ir_of(
    until_traits_source + until_impl_source + (
      #|fn run() -> Int32 {
      #|  let mut n = 0
      #|  for _ in (5 : Int32).until(0, step=-1) {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define")
}

///|
test "until: zero step yields the empty iterator early return" {
  let ir = ir_of(
    until_traits_source + until_impl_source + (
      #|fn run() -> Int32 {
      #|  let mut n = 0
      #|  for _ in (0 : Int32).until(5, step=0) {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define")
}

///|
test "until: delegation to a closure-ified Iter-returning callee is accepted" {
  let ir = ir_of(
    (
      #|fn count_up(n : Int32) -> Iter[Int32] {
      #|  let mut i = 0
      #|  Iter(() => {
      #|    if i >= n { None } else { let v = i; i = i + 1; Some(v) }
      #|  })
      #|}
      #|fn wrap(n : Int32) -> Iter[Int32] { count_up(n) }
      #|fn run() -> Int32 {
      #|  let mut total = 0
      #|  for x in wrap(4) {
      #|    total = total + x
      #|  }
      #|  total
      #|}
    ),
  )
  assert_has(ir, "define")
}

///|
test "until: delegation to a non-construction callee is still rejected" {
  expect_failure(
    (
      #|fn source(xs : Array[Int32]) -> Iter[Int32] { xs.iter() }
      #|fn wrap(xs : Array[Int32]) -> Iter[Int32] { source(xs) }
    ),
    "Iter return type",
  )
}
