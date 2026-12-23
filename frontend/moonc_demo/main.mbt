///|
fn add(a : Int, b : Int) -> Int {
  a + b
}

///|
fn fib(n : Int) -> Int {
  if n <= 1 {
    n
  } else {
    fib(n - 1) + fib(n - 2)
  }
}

///|
fn describe(x : Int) -> String {
  if x > 0 {
    "positive"
  } else if x < 0 {
    "negative"
  } else {
    "zero"
  }
}

///|
fn main {
  println(add(2, 3).to_string())
  println(fib(10).to_string())
  println(describe(7))
  println(describe(0))
}

///|
test "add sums integers" {
  assert_eq(add(2, 3), 5)
  assert_eq(add(-1, 1), 0)
  assert_true(add(1, 2) == 3)
  assert_false(add(1, 2) == 4)
}

///|
test "fib recurses" {
  assert_eq(fib(0), 0)
  assert_eq(fib(1), 1)
  assert_eq(fib(10), 55)
}

///|
test {
  assert_eq(describe(7), "positive")
  assert_eq(describe(-3), "negative")
  assert_eq(describe(0), "zero")
}
