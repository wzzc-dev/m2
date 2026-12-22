///|
/// End-to-end acceptance program used by `cmd/main` and
/// `verify_cross.sh`. It stays inside the documented frontend subset and
/// exercises recursion, if/else, match, let bindings, operators and calls.
pub fn acceptance_source() -> String {
  let source =
    #|fn fib(n : Int) -> Int {
    #|  if n <= 1 {
    #|    n
    #|  } else {
    #|    fib(n - 1) + fib(n - 2)
    #|  }
    #|}
    #|
    #|fn classify(x : Int, flag : Bool) -> Int {
    #|  if flag {
    #|    match x {
    #|      0 => 10
    #|      1 => 20
    #|      other => other * 2
    #|    }
    #|  } else {
    #|    match x {
    #|      3 => -1
    #|      4 => -2
    #|      _ => 0
    #|    }
    #|  }
    #|}
    #|
    #|fn bool_match(b : Bool) -> Int {
    #|  match b {
    #|    true => 1
    #|    false => 2
    #|  }
    #|}
    #|
    #|fn bool_same(a : Bool, b : Bool) -> Bool {
    #|  a == b
    #|}
    #|
    #|fn arithmetic(a : Int, b : Int) -> Int {
    #|  let sum = a + b
    #|  let product = a * b
    #|  let quotient = a / b
    #|  let remainder = a % b
    #|  let negative_sum = -sum
    #|  sum + product - quotient + remainder + negative_sum
    #|}
    #|
    #|fn negate(x : Int) -> Int {
    #|  -x
    #|}
    #|
    #|fn compare(a : Int, b : Int) -> Int {
    #|  if a <= b && a >= 0 {
    #|    1
    #|  } else {
    #|    if a > b || a == b {
    #|      2
    #|    } else {
    #|      if a < b && b != 0 {
    #|        3
    #|      } else {
    #|        4
    #|      }
    #|    }
    #|  }
    #|}
    #|
    #|fn different_only(a : Int, b : Int) -> Int {
    #|  let same = a == b
    #|  if !same {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|
    #|fn is_positive(n : Int) -> Bool {
    #|  n > 0
    #|}
    #|
    #|fn maybe_bump(x : Int, flag : Bool) -> Int {
    #|  let y = x
    #|  if flag {
    #|    let _ = y * 2
    #|  }
    #|  y + 1
    #|}
    #|
    #|fn echo_unit(x : Int) -> Unit {
    #|  let _ = x * 2
    #|  ()
    #|}
    #|
    #|fn unit_arg(u : Unit, x : Int) -> Int {
    #|  x
    #|}
    #|
    #|fn sum_to(n : Int) -> Int {
    #|  let mut total = 0
    #|  let mut i = 1
    #|  while i <= n {
    #|    total = total + i
    #|    i = i + 1
    #|  }
    #|  total
    #|}
    #|
    #|fn sum_range(n : Int) -> Int {
    #|  let mut total = 0
    #|  for i = 1; i <= n; i = i + 1 {
    #|    total += i
    #|  }
    #|  total
    #|}
    #|
    #|fn count_down(n : Int) -> Int {
    #|  let mut i = n
    #|  let mut seen = 0
    #|  while i > 0 {
    #|    seen += 1
    #|    i = i - 1
    #|  }
    #|  seen
    #|}
    #|
    #|fn bump(n : Int) -> Int {
    #|  n + 1
    #|}
    #|
    #|fn short_circuit_probe(n : Int) -> Int {
    #|  let mut hits = 0
    #|  let mut i = 0
    #|  while i < 4 {
    #|    if n > 0 && bump(n) > 0 {
    #|      hits = hits + 1
    #|    }
    #|    if n < 0 || bump(n) > 100 {
    #|      hits = hits + 10
    #|    }
    #|    i = i + 1
    #|  }
    #|  hits
    #|}
    #|
    #|fn recursive_rhs(n : Int) -> Int {
    #|  if n <= 0 {
    #|    1
    #|  } else if n > 100 || recursive_rhs(n - 1) > 0 {
    #|    2
    #|  } else {
    #|    3
    #|  }
    #|}
    #|
    #|fn range_sum(n : Int) -> Int {
    #|  let mut total = 0
    #|  for i in 0..<n {
    #|    total = total + i
    #|  }
    #|  total
    #|}
    #|
    #|fn range_sum_inclusive(n : Int) -> Int {
    #|  let mut total = 0
    #|  for i in 0..=n {
    #|    total = total + i
    #|  }
    #|  total
    #|}
    #|
    #|fn range_count(n : Int) -> Int {
    #|  let mut count = 0
    #|  for i in 0..=n {
    #|    count = count + 1
    #|  }
    #|  count
    #|}
    #|
    #|fn capped_sum(n : Int) -> Int {
    #|  let mut total = 0
    #|  let mut i = 0
    #|  while i < n {
    #|    i = i + 1
    #|    if i == 3 {
    #|      continue
    #|    }
    #|    if i > 6 {
    #|      break
    #|    }
    #|    total = total + i
    #|  }
    #|  total
    #|}
    #|
    #|fn outer_break(n : Int) -> Int {
    #|  let mut hits = 0
    #|  outer~: while hits < 100 {
    #|    while true {
    #|      break outer~
    #|    }
    #|    hits = hits + 1
    #|  }
    #|  hits
    #|}
    #|
    #|fn outer_continue(n : Int) -> Int {
    #|  let mut hits = 0
    #|  let mut i = 0
    #|  outer~: while i < n {
    #|    i = i + 1
    #|    while true {
    #|      continue outer~
    #|    }
    #|    hits = hits + 100
    #|  }
    #|  hits
    #|}
    #|
    #|fn range_down(n : Int) -> Int {
    #|  let mut total = 0
    #|  for i in n>=..0 {
    #|    total = total + i
    #|  }
    #|  total
    #|}
    #|
    #|fn range_down_exclusive(n : Int) -> Int {
    #|  let mut total = 0
    #|  for i in n>..0 {
    #|    total = total + i
    #|  }
    #|  total
    #|}
    #|
    #|fn unary_plus(x : Int) -> Int {
    #|  +x + 1
    #|}
    #|
    #|fn array_literal_sum() -> Int {
    #|  let xs = [10, 20, 30, 40]
    #|  xs[0] + xs[1] + xs[2] + xs[3]
    #|}
    #|
    #|fn array_index_assign(n : Int) -> Int {
    #|  let mut xs = [1, 2, 3, 4]
    #|  xs[0] = n
    #|  xs[1] += n
    #|  xs[2] = xs[2] * n
    #|  xs[0] + xs[1] + xs[2] + xs[3]
    #|}
    #|
    #|fn array_length(xs : Array[Int]) -> Int {
    #|  xs.length()
    #|}
    #|
    #|fn array_for_in_sum(xs : Array[Int]) -> Int {
    #|  let mut total = 0
    #|  for x in xs {
    #|    total = total + x
    #|  }
    #|  total
    #|}
    #|
    #|fn array_make_and_sum(n : Int) -> Int {
    #|  let xs = [n, n + 1, n + 2]
    #|  let mut total = 0
    #|  for i in 0..<xs.length() {
    #|    total = total + xs[i]
    #|  }
    #|  total
    #|}
    #|
    #|fn string_length(s : String) -> Int {
    #|  s.length()
    #|}
    #|
    #|fn string_concat_length(a : String, b : String) -> Int {
    #|  (a + b).length()
    #|}
    #|
    #|fn string_literal_length() -> Int {
    #|  "hello world".length()
    #|}
    #|
    #|fn [T] identity(x : T) -> T {
    #|  x
    #|}
    #|
    #|fn identity_int() -> Int {
    #|  identity(41)
    #|}
    #|
    #|fn identity_bool() -> Int {
    #|  if identity(true) {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|
    #|fn [T] first_of(xs : Array[T], fallback : T) -> T {
    #|  if xs.length() > 0 {
    #|    xs[0]
    #|  } else {
    #|    fallback
    #|  }
    #|}
    #|
    #|fn first_int() -> Int {
    #|  first_of([7, 8, 9], 0)
    #|}
    #|
    #|fn first_bool() -> Int {
    #|  if first_of([false, true], true) {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|
    #|fn [T] pair_head(a : T, b : T) -> T {
    #|  a
    #|}
    #|
    #|fn pair_head_int() -> Int {
    #|  pair_head(3, 4)
    #|}
    #|
    #|fn pair_head_bool() -> Int {
    #|  if pair_head(true, false) {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|
    #|fn first_of_or(xs : Array[Int], fb : Int) -> Int {
    #|  if xs.length() > 0 {
    #|    first_of(xs, fb)
    #|  } else {
    #|    fb
    #|  }
    #|}
    #|
    #|fn make_adder(base : Int) -> (Int) -> Int {
    #|  (x : Int) => x + base
    #|}
    #|
    #|fn adder_result() -> Int {
    #|  let add = make_adder(10)
    #|  add(5)
    #|}
    #|
    #|fn adder_twice(base : Int, x : Int) -> Int {
    #|  let add = make_adder(base)
    #|  add(add(x))
    #|}
    #|
    #|fn apply_twice(f : (Int) -> Int, x : Int) -> Int {
    #|  f(f(x))
    #|}
    #|
    #|fn apply_twice_literal(x : Int) -> Int {
    #|  apply_twice((y : Int) => y * 2, x)
    #|}
    #|
    #|fn apply_twice_adder() -> Int {
    #|  apply_twice(make_adder(1), 0)
    #|}
    #|
    #|fn mutable_counter() -> Int {
    #|  let mut count = 0
    #|  let bump = () => { count = count + 1; count }
    #|  bump()
    #|  bump()
    #|  count
    #|}
    #|
    #|fn counter_with_param(start : Int) -> Int {
    #|  let mut count = start
    #|  let bump = () => { count = count + 1 }
    #|  bump()
    #|  bump()
    #|  bump()
    #|  count
    #|}
    #|
    #|fn add_10() -> (Int) -> Int {
    #|  make_adder(10)
    #|}
    #|
    #|fn curried() -> Int {
    #|  let add10 = add_10()
    #|  add10(32)
    #|}
    #|
    #|fn string_array_total_length() -> Int {
    #|  let xs = ["aa", "bbb", "c"]
    #|  let mut total = 0
    #|  for s in xs {
    #|    total = total + s.length()
    #|  }
    #|  total
    #|}
    #|
    #|fn nested_array_sum() -> Int {
    #|  let rows = [[1, 2], [3, 4, 5]]
    #|  rows[0][1] + rows[1][2]
    #|}
    #|
    #|fn deep_array_sum() -> Int {
    #|  let grid = [[[1, 2], [3]], [[4, 5, 6]]]
    #|  grid[0][1][0] + grid[1][0][2]
    #|}
    #|
    #|fn string_array_first_length(xs : Array[String]) -> Int {
    #|  xs[0].length()
    #|}
    #|
    #|fn string_array_replace_first() -> Int {
    #|  let mut xs = ["old", "keep"]
    #|  xs[0] = "new"
    #|  xs[1].length()
    #|}
    #|
    #|fn string_concat_drop() -> Int {
    #|  let a = "ab"
    #|  let b = "cd"
    #|  (a + b).length()
    #|}
    #|
    #|fn make_string_array_drop() -> Int {
    #|  let xs = ["x", "yy"]
    #|  let _ = xs.length()
    #|  0
    #|}
    #|
    #|fn nested_drop() -> Int {
    #|  let rows = [[1, 2], [3, 4, 5]]
    #|  let _ = rows[1].length()
    #|  42
    #|}
    #|
    #|fn return_and_drop() -> Int {
    #|  let s = "hello"
    #|  if s.length() > 3 {
    #|    return 1
    #|  }
    #|  0
    #|}
    #|
    #|fn int_to_string_len(n : Int) -> Int {
    #|  n.to_string().length()
    #|}
    #|
    #|fn int_to_string_value(n : Int) -> Int {
    #|  parse_int(n.to_string())
    #|}
    #|
    #|fn bool_to_string_len(b : Bool) -> Int {
    #|  b.to_string().length()
    #|}
    #|
    #|fn string_to_string_len(s : String) -> Int {
    #|  s.to_string().length()
    #|}
    #|
    #|fn parse_int_value(s : String) -> Int {
    #|  parse_int(s)
    #|}
    #|
    #|fn parse_int_negative(s : String) -> Int {
    #|  parse_int(s) + 10
    #|}
    #|
    #|fn push_int() -> Int {
    #|  let mut xs = [1, 2]
    #|  xs.push(3)
    #|  xs.push(4)
    #|  xs.length() * 10 + xs[2] + xs[3]
    #|}
    #|
    #|fn push_bool() -> Int {
    #|  let mut xs = [true]
    #|  xs.push(false)
    #|  xs.push(true)
    #|  if xs[2] {
    #|    xs.length()
    #|  } else {
    #|    0
    #|  }
    #|}
    #|
    #|fn push_string() -> Int {
    #|  let mut xs = ["a"]
    #|  xs.push("bb")
    #|  xs[1].length()
    #|}
    #|
    #|fn append_int() -> Int {
    #|  let mut xs = [1, 2]
    #|  xs.append([3, 4])
    #|  xs.length() * 10 + xs[3]
    #|}
    #|
    #|fn append_bool() -> Int {
    #|  let mut xs = [true]
    #|  xs.append([false, true])
    #|  xs.length()
    #|}
    #|
    #|fn append_string() -> Int {
    #|  let mut xs = ["a", "b"]
    #|  xs.append(["ccc"])
    #|  xs[2].length()
    #|}
    #|
    #|fn map_int_sum() -> Int {
    #|  let xs = [1, 2, 3]
    #|  let doubled = xs.map((x : Int) => x * 2)
    #|  doubled[0] + doubled[1] + doubled[2]
    #|}
    #|
    #|fn map_int_to_string() -> Int {
    #|  let xs = [1, 22, 333]
    #|  xs.map((x : Int) => x.to_string())[2].length()
    #|}
    #|
    #|fn filter_even_length() -> Int {
    #|  let xs = [1, 2, 3, 4, 5, 6]
    #|  xs.filter((x : Int) => x % 2 == 0).length()
    #|}
    #|
    #|fn filter_string_length() -> Int {
    #|  let xs = ["a", "bb", "ccc", "dddd"]
    #|  xs.filter((s : String) => s.length() > 1).length()
    #|}
    #|
    #|fn println_int() -> Int {
    #|  println(42)
    #|  1
    #|}
    #|
    #|fn println_string() -> Int {
    #|  println("core")
    #|  2
    #|}
    #|
    #|fn println_bool() -> Int {
    #|  println(true)
    #|  3
    #|}
    #|
    #|fn print_int() -> Int {
    #|  print(7)
    #|  4
    #|}
    #|
    #|effect Ask {
    #|  ask() -> Int
    #|}
    #|
    #|fn ask_once() -> Int {
    #|  handle {
    #|    raise Ask.ask()
    #|  } with Ask {
    #|    ask() => resume(42)
    #|  }
    #|}
    #|
    #|fn ask_twice() -> Int {
    #|  handle {
    #|    Ask.ask() + Ask.ask()
    #|  } with Ask {
    #|    ask() => resume(7)
    #|  }
    #|}
    #|
    #|fn ask_fallback() -> Int {
    #|  handle {
    #|    let _ = raise Ask.ask()
    #|    99
    #|  } with Ask {
    #|    ask() => 5
    #|  }
    #|}
    #|
    #|fn ask_nested() -> Int {
    #|  handle {
    #|    handle {
    #|      raise Ask.ask()
    #|    } with Ask {
    #|      ask() => resume(1)
    #|    }
    #|  } with Ask {
    #|    ask() => resume(2)
    #|  }
    #|}
    #|
    #|struct Point {
    #|  x : Int
    #|  mut y : Int
    #|}
    #|
    #|fn point_sum() -> Int {
    #|  let p = Point::{ x: 3, y: 4 }
    #|  p.x + p.y
    #|}
    #|
    #|fn point_move() -> Int {
    #|  let mut p = Point::{ x: 1, y: 2 }
    #|  p.y = p.y + 10
    #|  p.y += 5
    #|  p.x + p.y
    #|}
    #|
    #|fn point_return(p : Point) -> Int {
    #|  p.x * 10 + p.y
    #|}
    #|
    #|fn point_make_and_sum() -> Int {
    #|  point_return(Point::{ x: 2, y: 3 })
    #|}
    #|
    #|enum Shape {
    #|  Circle(Int)
    #|  Square(Int, Int)
    #|  Dot
    #|}
    #|
    #|fn shape_area(s : Shape) -> Int {
    #|  match s {
    #|    Circle(r) => r * r
    #|    Square(w, h) => w * h
    #|    Dot => 1
    #|  }
    #|}
    #|
    #|fn shape_make_circle() -> Int {
    #|  shape_area(Shape::Circle(3))
    #|}
    #|
    #|fn shape_make_square() -> Int {
    #|  shape_area(Square(2, 5))
    #|}
    #|
    #|fn shape_make_dot() -> Int {
    #|  shape_area(Dot)
    #|}
    #|
    #|trait Greeter {
    #|  greet(self : Self) -> Int
    #|  greet_extra(self : Self, extra : Int) -> Int
    #|}
    #|
    #|impl Greeter for Point with greet(self) {
    #|  self.x + self.y
    #|}
    #|
    #|impl Greeter for Point with greet_extra(self, extra : Int) {
    #|  self.x + self.y + extra
    #|}
    #|
    #|impl Greeter for Shape with greet(self) {
    #|  shape_area(self)
    #|}
    #|
    #|impl Greeter for Shape with greet_extra(self, extra : Int) {
    #|  shape_area(self) + extra
    #|}
    #|
    #|fn greet_point() -> Int {
    #|  let p = Point::{ x: 4, y: 6 }
    #|  p.greet()
    #|}
    #|
    #|fn greet_point_extra() -> Int {
    #|  let p = Point::{ x: 4, y: 6 }
    #|  p.greet_extra(10)
    #|}
    #|
    #|fn greet_shape() -> Int {
    #|  let s = Shape::Square(3, 4)
    #|  s.greet()
    #|}
    #|
    #|fn greet_shape_extra() -> Int {
    #|  let s = Shape::Circle(2)
    #|  s.greet_extra(100)
    #|}
    #|
    #|struct Labeled {
    #|  mut label : String
    #|  mut tags : Array[String]
    #|  count : Int
    #|}
    #|
    #|fn labeled_label_len() -> Int {
    #|  let h = Labeled::{ label: "abcd", tags: ["x", "yz"], count: 3 }
    #|  h.label.length() + h.tags.length()
    #|}
    #|
    #|fn labeled_replace_label() -> Int {
    #|  let mut h = Labeled::{ label: "ab", tags: ["x"], count: 1 }
    #|  h.label = "abcdef"
    #|  h.label.length() + h.count
    #|}
    #|
    #|fn labeled_tag_len() -> Int {
    #|  let h = Labeled::{ label: "a", tags: ["xx", "yyy"], count: 0 }
    #|  h.tags[1].length()
    #|}
    #|
    #|struct Vec2 {
    #|  x : Int
    #|  y : Int
    #|}
    #|
    #|fn vec_array_sum() -> Int {
    #|  let pts = [Vec2::{ x: 1, y: 2 }, Vec2::{ x: 3, y: 4 }, Vec2::{ x: 5, y: 6 }]
    #|  let mut total = 0
    #|  for p in pts {
    #|    total = total + p.x + p.y
    #|  }
    #|  total
    #|}
    #|
    #|fn vec_array_second() -> Int {
    #|  let pts = [Vec2::{ x: 1, y: 2 }, Vec2::{ x: 10, y: 20 }]
    #|  pts.length() * 100 + pts[1].x + pts[1].y
    #|}
    #|
    #|fn vec_array_replace() -> Int {
    #|  let mut pts = [Vec2::{ x: 1, y: 1 }, Vec2::{ x: 2, y: 2 }]
    #|  pts[0] = Vec2::{ x: 9, y: 9 }
    #|  pts[0].x + pts[1].y
    #|}
    #|
    #|fn vec_push() -> Int {
    #|  let mut pts = [Vec2::{ x: 1, y: 0 }]
    #|  pts.push(Vec2::{ x: 2, y: 0 })
    #|  pts.length() * 10 + pts[1].x
    #|}
    #|
    #|enum Msg {
    #|  Text(String)
    #|  Count(Int)
    #|  Empty
    #|}
    #|
    #|fn msg_len(m : Msg) -> Int {
    #|  match m {
    #|    Text(s) => s.length()
    #|    Count(n) => n
    #|    Empty => 0
    #|  }
    #|}
    #|
    #|fn msg_array_sum() -> Int {
    #|  let msgs = [Msg::Text("ab"), Count(5), Empty, Text("cde")]
    #|  let mut total = 0
    #|  for m in msgs {
    #|    total = total + msg_len(m)
    #|  }
    #|  total
    #|}
    #|
    #|fn msg_array_first() -> Int {
    #|  let msgs = [Text("hello"), Count(1)]
    #|  msg_len(msgs[0]) + msgs.length()
    #|}
    #|
    #|trait Sized {
    #|  fn [A] sized_of(self : Self, v : A) -> Int
    #|}
    #|
    #|impl Sized for Vec2 with fn [A] sized_of(self, v : A) {
    #|  self.x + self.y
    #|}
    #|
    #|fn vec_sized_int() -> Int {
    #|  Vec2::{ x: 3, y: 4 }.sized_of(99)
    #|}
    #|
    #|fn vec_sized_bool() -> Int {
    #|  Vec2::{ x: 3, y: 4 }.sized_of(true)
    #|}
    #|
    #|fn [T : Greeter] greet_via_constraint(t : T) -> Int {
    #|  t.greet()
    #|}
    #|
    #|fn greet_point_constrained() -> Int {
    #|  greet_via_constraint(Point::{ x: 6, y: 7 })
    #|}
    #|
    #|fn greet_shape_constrained() -> Int {
    #|  greet_via_constraint(Shape::Square(2, 3))
    #|}
  source
}
