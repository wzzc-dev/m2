import { "wzzc-dev/moonc_demo3/mid" }

using @mid { add_squared, fib_plus }

///|
test "mid add_squared from outside" {
  assert_eq(add_squared(2, 3), 25)
  assert_eq(fib_plus(6, 1), 9)
}
