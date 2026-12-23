import { "wzzc-dev/moonc_demo3/lib" }

///|
pub fn add_squared(a : Int, b : Int) -> Int {
  @lib.square(@lib.add(a, b))
}

///|
pub fn fib_plus(n : Int, extra : Int) -> Int {
  @lib.fib(n) + extra
}

///|
test "mid add_squared" {
  assert_eq(add_squared(3, 4), 49)
  assert_eq(add_squared(0, 5), 25)
}

///|
test "mid fib_plus" {
  assert_eq(fib_plus(10, 7), 62)
}
