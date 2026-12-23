///|
pub fn add(a : Int, b : Int) -> Int {
  a + b
}

///|
pub fn fib(n : Int) -> Int {
  if n <= 1 {
    n
  } else {
    fib(n - 1) + fib(n - 2)
  }
}

///|
pub fn square(x : Int) -> Int {
  x * x
}

///|
fn private_double(x : Int) -> Int {
  x * 2
}

///|
test "lib add" {
  assert_eq(add(2, 3), 5)
  assert_eq(add(-1, 1), 0)
}

///|
test "lib fib" {
  assert_eq(fib(0), 0)
  assert_eq(fib(10), 55)
}

///|
test "lib private double" {
  assert_eq(private_double(21), 42)
}
