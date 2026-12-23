import { "wzzc-dev/moonc_demo3/mid" }

///|
fn main {
  println(@mid.add_squared(3, 4).to_string())
  println(@mid.fib_plus(10, 7).to_string())
  println(@mid.add_squared(1, 2).to_string())
}

///|
test "app add_squared via mid" {
  assert_eq(@mid.add_squared(3, 4), 49)
  assert_eq(@mid.fib_plus(6, 1), 9)
}
