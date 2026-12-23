///|
/// Stage-2 acceptance demo for the `frontend/cmd/moonc` shim:
/// the minimal builtin/prelude subset — `Array` get/set/length,
/// `String` add/eq/length, integer arithmetic, `println` — built
/// through the official `moon` CLI with `MOONC_OVERRIDE` in
/// GeneratedC mode. The shim never compiles `moonbitlang/core`
/// sources (warm-cache prebuilt `.core`s are linked by moon
/// itself); see `REPORT.md` for the honest boundary.
fn main {
  // Array: literal, length, get (index), set (index assignment),
  // push, get (Option form), set (method form).
  let mut xs : Array[Int] = [10, 20, 30]
  println(xs.length().to_string())
  println(xs[0].to_string())
  xs[1] = 99
  println(xs[1].to_string())
  xs.push(40)
  println(xs.length().to_string())
  println(xs[3].to_string())
  xs.set(0, 11)
  println(xs[0].to_string())
  let head = match xs.get(0) {
    Some(v) => v
    None => -1
  }
  println(head.to_string())
  let missing = match xs.get(99) {
    Some(v) => v
    None => -1
  }
  println(missing.to_string())

  // String: add (`+`), eq (`==` / `!=`), length.
  let s = "hello" + " " + "world"
  println(s)
  println(s.length().to_string())
  println(("hello" == "hello").to_string())
  println(("hello" == "world").to_string())
  println(("hello" != "world").to_string())
  println((("ab" + "cd") == "abcd").to_string())

  // Integer arithmetic: + - * / % and unary -.
  println((7 + 3 * 2).to_string())
  println((20 - 6).to_string())
  println((20 / 3).to_string())
  println((20 % 3).to_string())
  println((-5).to_string())
  println((2 * 3 + 4 * 5).to_string())
  println((100 / 7 * 7 + 100 % 7).to_string())
}

///|
test "array get set length" {
  let mut xs : Array[Int] = [1, 2, 3]
  assert_eq(xs.length(), 3)
  assert_eq(xs[0], 1)
  xs[1] = 20
  assert_eq(xs[1], 20)
  xs.set(2, 30)
  assert_eq(xs[2], 30)
  match xs.get(0) {
    Some(v) => assert_eq(v, 1)
    None => assert_true(false)
  }
  match xs.get(99) {
    Some(_) => assert_true(false)
    None => ()
  }
  xs.push(40)
  assert_eq(xs.length(), 4)
  assert_eq(xs[3], 40)
}

///|
test "string add eq length" {
  assert_eq("ab" + "cd", "abcd")
  assert_eq("hello".length(), 5)
  assert_eq("hello world".length(), 11)
  assert_true("hello" == "hello")
  assert_false("hello" == "world")
  assert_true("hello" != "world")
  assert_false("hello" != "hello")
}

///|
test "integer arithmetic" {
  assert_eq(7 + 3 * 2, 13)
  assert_eq(20 - 6, 14)
  assert_eq(20 / 3, 6)
  assert_eq(20 % 3, 2)
  assert_eq(-5, -5)
  assert_eq(2 * 3 + 4 * 5, 26)
  assert_eq(100 / 7 * 7 + 100 % 7, 100)
}
