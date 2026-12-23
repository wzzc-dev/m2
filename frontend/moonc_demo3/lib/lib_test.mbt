import { "wzzc-dev/moonc_demo3/lib" }

using @lib { add, square }

///|
test "lib add from outside" {
  assert_eq(add(10, 32), 42)
  assert_eq(square(9), 81)
}
