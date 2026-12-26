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
    #|fn int_to_string_value(n : Int) -> Int raise {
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
    #|fn parse_int_value(s : String) -> Int raise {
    #|  parse_int(s)
    #|}
    #|
    #|fn parse_int_negative(s : String) -> Int raise {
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
    #|fn println_array_int() -> Int {
    #|  println([1, 2, 3])
    #|  10
    #|}
    #|
    #|fn println_array_string() -> Int {
    #|  println(["a", "bb"])
    #|  11
    #|}
    #|
    #|fn println_array_nested() -> Int {
    #|  println([[1, 2], [3]])
    #|  12
    #|}
    #|
    #|fn println_bytes() -> Int {
    #|  println(b"a\x01z")
    #|  13
    #|}
    #|
    #|fn print_array_bool() -> Int {
    #|  print([true, false])
    #|  14
    #|}
    #|
    #|fn array_int_to_string_len() -> Int {
    #|  [1, 22, 333].to_string().length()
    #|}
    #|
    #|fn array_empty_to_string_len() -> Int {
    #|  let mut xs : Array[Int] = []
    #|  xs.to_string().length()
    #|}
    #|
    #|fn array_string_to_string_len() -> Int {
    #|  ["a", "bb"].to_string().length()
    #|}
    #|
    #|fn array_nested_to_string_len() -> Int {
    #|  [[1, 2], [3]].to_string().length()
    #|}
    #|
    #|fn array_float_to_string_len() -> Int {
    #|  [1.5F, 2.0F].to_string().length()
    #|}
    #|
    #|fn array_char_to_string_len() -> Int {
    #|  ['a', 'é'].to_string().length()
    #|}
    #|
    #|fn fixed_array_to_string_len() -> Int {
    #|  let mut xs : FixedArray[Int] = [4, 5, 6]
    #|  xs.to_string().length()
    #|}
    #|
    #|fn bytes_to_string_len() -> Int {
    #|  b"abcdefg".to_string().length()
    #|}
    #|
    #|fn bytes_escape_to_string_len() -> Int {
    #|  b"\x00\xff\x63".to_string().length()
    #|}
    #|
    #|fn bytes_quote_to_string_len() -> Int {
    #|  b"a\"b".to_string().length()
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
    #|fn ask_early_return() -> Int {
    #|  handle {
    #|    return 1
    #|  } with Ask {
    #|    ask() => resume(42)
    #|  }
    #|}
    #|
    #|fn ask_break() -> Int {
    #|  let mut i = 0
    #|  handle {
    #|    while i < 10 {
    #|      i = i + 1
    #|      if i == 3 {
    #|        break
    #|      }
    #|    }
    #|  } with Ask {
    #|    ask() => resume(42)
    #|  }
    #|  i
    #|}
    #|
    #|fn ask_continue() -> Int {
    #|  let mut i = 0
    #|  handle {
    #|    while i < 5 {
    #|      i = i + 1
    #|      if i == 2 {
    #|        continue
    #|      }
    #|    }
    #|  } with Ask {
    #|    ask() => resume(42)
    #|  }
    #|  i
    #|}
    #|
    #|fn fn_array_apply() -> Int {
    #|  let fs = [(x : Int) => x + 1, (x : Int) => x * 10]
    #|  fs[0](5) + fs[1](5)
    #|}
    #|
    #|fn fn_array_for_in() -> Int {
    #|  let fs = [(x : Int) => x + 1, (x : Int) => x * 10]
    #|  let mut total = 0
    #|  for f in fs {
    #|    total = total + f(3)
    #|  }
    #|  total
    #|}
    #|
    #|fn fn_array_push() -> Int {
    #|  let mut fs = [(x : Int) => x]
    #|  fs.push((x : Int) => x + 100)
    #|  fs[1](1)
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
    #|fn ask_multi_dispatch() -> Int {
    #|  handle {
    #|    let a = Ask.ask()
    #|    let b = Ask.ask()
    #|    let c = Ask.ask()
    #|    let d = Ask.ask()
    #|    let e = Ask.ask()
    #|    return a + b + c + d + e
    #|  } with Ask {
    #|    ask() => resume(1)
    #|  }
    #|}
    #|
    #|fn ask_two_clauses() -> Int {
    #|  handle {
    #|    return Ask.ask() + Ask.ask() * 10
    #|  } with Ask {
    #|    ask() => resume(3)
    #|    ask() => resume(4)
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
    #|enum LegacyShape {
    #|  LegacyCircle(Int)
    #|  LegacySquare(Int, Int)
    #|  LegacyDot
    #|}
    #|
    #|fn shape_area(s : LegacyShape) -> Int {
    #|  match s {
    #|    LegacyCircle(r) => r * r
    #|    LegacySquare(w, h) => w * h
    #|    LegacyDot => 1
    #|  }
    #|}
    #|
    #|fn shape_make_circle() -> Int {
    #|  shape_area(LegacyShape::LegacyCircle(3))
    #|}
    #|
    #|fn shape_make_square() -> Int {
    #|  shape_area(LegacySquare(2, 5))
    #|}
    #|
    #|fn shape_make_dot() -> Int {
    #|  shape_area(LegacyDot)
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
    #|impl Greeter for LegacyShape with greet(self) {
    #|  shape_area(self)
    #|}
    #|
    #|impl Greeter for LegacyShape with greet_extra(self, extra : Int) {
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
    #|  let s = LegacyShape::LegacySquare(3, 4)
    #|  s.greet()
    #|}
    #|
    #|fn greet_shape_extra() -> Int {
    #|  let s = LegacyShape::LegacyCircle(2)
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
    #|  greet_via_constraint(LegacyShape::LegacySquare(2, 3))
    #|}
    #|
    #|enum Link {
    #|  Ref(CycleNode)
    #|  Nil
    #|}
    #|
    #|struct CycleNode {
    #|  mut next : Link
    #|  v : Int
    #|}
    #|
    #|fn cycle_self() -> Int {
    #|  let mut n = CycleNode::{ next: Nil, v: 7 }
    #|  n.next = Ref(n)
    #|  n.v
    #|}
    #|
    #|fn cycle_two() -> Int {
    #|  let mut a = CycleNode::{ next: Nil, v: 11 }
    #|  let mut b = CycleNode::{ next: Nil, v: 22 }
    #|  a.next = Ref(b)
    #|  b.next = Ref(a)
    #|  a.v + b.v
    #|}
    #|
    #|fn cycle_chain() -> Int {
    #|  let mut a = CycleNode::{ next: Nil, v: 1 }
    #|  let mut b = CycleNode::{ next: Nil, v: 2 }
    #|  let mut c = CycleNode::{ next: Nil, v: 3 }
    #|  a.next = Ref(b)
    #|  b.next = Ref(c)
    #|  c.next = Ref(a)
    #|  a.v * 100 + b.v * 10 + c.v
    #|}
    #|
    #|fn cycle_array_ring() -> Int {
    #|  let mut a = CycleNode::{ next: Nil, v: 1 }
    #|  let mut b = CycleNode::{ next: Nil, v: 2 }
    #|  a.next = Ref(b)
    #|  b.next = Ref(a)
    #|  let arr = [a, b]
    #|  arr.length() * 100 + arr[0].v + arr[1].v
    #|}
    #|
    #|fn discard_closures() -> Int {
    #|  let _ = (x : Int) => x + 1
    #|  let _ = (x : Int) => x * 2
    #|  let _ = make_adder(3)
    #|  42
    #|}
    #|
    #|fn discard_greeters() -> Int {
    #|  let s = "hello"
    #|  let _ = (x : Int) => x + s.length()
    #|  43
    #|}
    #|
    #|fn discard_nested_closures() -> Int {
    #|  let inner = (x : Int) => x + 1
    #|  let _ = (x : Int) => inner(x) * 10
    #|  44
    #|}
    #|
    #|struct Handler {
    #|  mut f : (Int) -> Int
    #|  n : Int
    #|}
    #|
    #|fn handler_apply() -> Int {
    #|  let mut h = Handler::{ f: (x : Int) => x + 1, n: 10 }
    #|  let a = h.f(5)
    #|  h.f = (x : Int) => x * 10
    #|  a + h.f(2) + h.n
    #|}
    #|
    #|fn handler_return(h : Handler) -> Int {
    #|  h.f(3)
    #|}
    #|
    #|fn handler_make_and_call() -> Int {
    #|  handler_return(Handler::{ f: (x : Int) => x + 100, n: 0 })
    #|}
    #|
    #|enum Op {
    #|  Apply((Int) -> Int)
    #|  NoOp
    #|}
    #|
    #|fn op_apply(op : Op) -> Int {
    #|  match op {
    #|    Apply(f) => f(7)
    #|    NoOp => -1
    #|  }
    #|}
    #|
    #|fn op_make() -> Int {
    #|  op_apply(Apply((x : Int) => x * 3))
    #|}
    #|
    #|fn empty_ints() -> Int {
    #|  let mut xs : Array[Int] = []
    #|  xs.push(3)
    #|  xs.push(4)
    #|  xs[0] + xs[1]
    #|}
    #|
    #|fn empty_strings() -> Int {
    #|  let mut ss : Array[String] = []
    #|  ss.push("ab")
    #|  ss[0].length()
    #|}
    #|
    #|struct Box[T] {
    #|  mut v : T
    #|}
    #|
    #|enum Wrapper[T] {
    #|  Wrap(T)
    #|  NoWrap
    #|}
    #|
    #|fn box_int_value() -> Int {
    #|  let mut b = Box::{ v: 41 }
    #|  b.v = b.v + 1
    #|  b.v
    #|}
    #|
    #|fn box_string_len() -> Int {
    #|  let b = Box::{ v: "hello" }
    #|  b.v.length()
    #|}
    #|
    #|fn box_of_ints() -> Int {
    #|  let b = Box::{ v: [10, 20, 30] }
    #|  b.v[1] + b.v.length()
    #|}
    #|
    #|fn box_of_point() -> Int {
    #|  let b = Box::{ v: Point::{ x: 3, y: 4 } }
    #|  b.v.x * 10 + b.v.y
    #|}
    #|
    #|fn box_replace_value() -> Int {
    #|  let mut b = Box::{ v: "ab" }
    #|  b.v = "abcdef"
    #|  b.v.length()
    #|}
    #|
    #|fn unwrap_int(w : Wrapper[Int]) -> Int {
    #|  match w {
    #|    Wrap(v) => v
    #|    NoWrap => -1
    #|  }
    #|}
    #|
    #|fn unwrap_string(w : Wrapper[String]) -> Int {
    #|  match w {
    #|    Wrap(v) => v.length()
    #|    NoWrap => 0
    #|  }
    #|}
    #|
    #|fn unwrap_ints(w : Wrapper[Array[Int]]) -> Int {
    #|  match w {
    #|    Wrap(xs) => xs[0] + xs.length()
    #|    NoWrap => -1
    #|  }
    #|}
    #|
    #|fn unwrap_box(w : Wrapper[Box[Int]]) -> Int {
    #|  match w {
    #|    Wrap(b) => b.v
    #|    NoWrap => -1
    #|  }
    #|}
    #|
    #|fn box_wrap_value() -> Int {
    #|  let w = Wrap(7)
    #|  unwrap_int(w) + unwrap_int(NoWrap)
    #|}
    #|
    #|fn wrapper_of_string() -> Int {
    #|  unwrap_string(Wrap("abc")) + unwrap_string(NoWrap)
    #|}
    #|
    #|fn wrapper_of_ints() -> Int {
    #|  unwrap_ints(Wrap([5, 6]))
    #|}
    #|
    #|fn wrapper_of_box() -> Int {
    #|  unwrap_box(Wrap(Box::{ v: 12 }))
    #|}
    #|
    #|fn box_of_wrapper() -> Int {
    #|  let b = Box::{ v: Wrap(3) }
    #|  match b.v {
    #|    Wrap(n) => n * 10
    #|    NoWrap => 0
    #|  }
    #|}
    #|
    #|fn box_array_sum() -> Int {
    #|  let bs = [Box::{ v: 1 }, Box::{ v: 2 }, Box::{ v: 3 }]
    #|  let mut total = 0
    #|  for b in bs {
    #|    total = total + b.v
    #|  }
    #|  total
    #|}
    #|
    #|fn option_unwrap_or(x : Option[Int], fallback : Int) -> Int {
    #|  match x {
    #|    Some(v) => v
    #|    None => fallback
    #|  }
    #|}
    #|
    #|fn option_some_int() -> Int {
    #|  option_unwrap_or(Some(41), 0)
    #|}
    #|
    #|fn option_none_int() -> Int {
    #|  option_unwrap_or(None, 7)
    #|}
    #|
    #|fn option_first_len(x : Option[String]) -> Int {
    #|  match x {
    #|    Some(s) => s.length()
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn option_some_string() -> Int {
    #|  option_first_len(Some("hello"))
    #|}
    #|
    #|fn option_none_string() -> Int {
    #|  option_first_len(None)
    #|}
    #|
    #|fn option_first_of_arr(x : Option[Array[Int]]) -> Int {
    #|  match x {
    #|    Some(xs) => xs[0]
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn option_some_arr() -> Int {
    #|  option_first_of_arr(Some([9, 8]))
    #|}
    #|
    #|fn option_none_arr() -> Int {
    #|  option_first_of_arr(None)
    #|}
    #|
    #|fn option_find(x : Int) -> Option[Int] {
    #|  if x > 0 { Some(x) } else { None }
    #|}
    #|
    #|fn option_find_some() -> Int {
    #|  match option_find(33) {
    #|    Some(v) => v
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn option_find_none() -> Int {
    #|  match option_find(-1) {
    #|    Some(v) => v
    #|    None => -9
    #|  }
    #|}
    #|
    #|fn option_nested(x : Option[Option[Int]]) -> Int {
    #|  match x {
    #|    Some(inner) =>
    #|      match inner {
    #|        Some(v) => v
    #|        None => -1
    #|      }
    #|    None => -2
    #|  }
    #|}
    #|
    #|fn option_nested_some() -> Int {
    #|  option_nested(Some(Some(12)))
    #|}
    #|
    #|fn option_nested_inner_none() -> Int {
    #|  option_nested(Some(None))
    #|}
    #|
    #|fn option_nested_outer_none() -> Int {
    #|  option_nested(None)
    #|}
    #|
    #|struct OptionHolder {
    #|  maybe : Option[Int]
    #|}
    #|
    #|fn option_holder_value() -> Int {
    #|  let h = OptionHolder::{ maybe: Some(17) }
    #|  match h.maybe {
    #|    Some(v) => v
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn option_array_first(xs : Array[Option[Int]]) -> Int {
    #|  match xs[0] {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn option_array_some() -> Int {
    #|  option_array_first([Some(3), None])
    #|}
    #|
    #|fn option_array_none() -> Int {
    #|  option_array_first([None, Some(4)])
    #|}
    #|
    #|fn array_get_first(xs : Array[Int]) -> Int {
    #|  match xs.get(0) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_get_last(xs : Array[Int]) -> Int {
    #|  match xs.get(xs.length() - 1) {
    #|    Some(v) => v
    #|    None => -2
    #|  }
    #|}
    #|
    #|fn array_get_oob() -> Int { array_get_first([7, 8]) }
    #|
    #|fn array_get_negative() -> Int {
    #|  let mut xs : Array[Int] = []
    #|  array_get_last(xs)
    #|}
    #|
    #|fn array_get_string_len() -> Int {
    #|  match ["a", "bb", "ccc"].get(2) {
    #|    Some(s) => s.length()
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn array_get_string_oob() -> Int {
    #|  match ["a"].get(1) {
    #|    Some(s) => s.length()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_get_bool() -> Int {
    #|  match [true, false].get(1) {
    #|    Some(b) => if b { 1 } else { 0 }
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_set_int() -> Int {
    #|  let mut xs = [1, 2, 3]
    #|  xs.set(1, 20)
    #|  xs[1]
    #|}
    #|
    #|fn array_set_string() -> Int {
    #|  let mut xs = ["a", "bb"]
    #|  xs.set(0, "ccc")
    #|  xs[0].length()
    #|}
    #|
    #|fn array_set_bool() -> Int {
    #|  let mut xs = [true]
    #|  xs.set(0, false)
    #|  if xs[0] { 1 } else { 0 }
    #|}
    #|
    #|fn array_set_preserves() -> Int {
    #|  let mut xs = [1, 2, 3]
    #|  xs.set(1, 20)
    #|  xs[0] + xs[2]
    #|}
    #|
    #|fn array_contains_int() -> Int {
    #|  if [1, 2, 3].contains(2) { 1 } else { 0 }
    #|}
    #|
    #|fn array_contains_int_missing() -> Int {
    #|  if [1, 2, 3].contains(9) { 1 } else { 0 }
    #|}
    #|
    #|fn array_contains_empty() -> Int {
    #|  let mut xs : Array[Int] = []
    #|  if xs.contains(1) { 1 } else { 0 }
    #|}
    #|
    #|fn array_contains_string() -> Int {
    #|  if ["aa", "bb"].contains("bb") { 1 } else { 0 }
    #|}
    #|
    #|fn array_contains_string_missing() -> Int {
    #|  if ["aa", "bb"].contains("cc") { 1 } else { 0 }
    #|}
    #|
    #|fn array_contains_bool() -> Int {
    #|  if [true].contains(false) { 1 } else { 0 }
    #|}
    #|
    #|fn array_slice_middle() -> Int {
    #|  [1, 2, 3, 4, 5].slice(1, 4)[0] + [1, 2, 3, 4, 5].slice(1, 4)[2]
    #|}
    #|
    #|fn array_slice_to_end() -> Int {
    #|  [1, 2, 3].slice(1).length()
    #|}
    #|
    #|fn array_slice_empty() -> Int {
    #|  [1, 2, 3].slice(2, 2).length()
    #|}
    #|
    #|fn array_slice_first() -> Int {
    #|  [1, 2, 3].slice(0, 1)[0]
    #|}
    #|
    #|fn array_slice_string() -> Int {
    #|  ["a", "bb", "ccc"].slice(1, 3)[1].length()
    #|}
    #|
    #|fn array_view_middle() -> Int {
    #|  [1, 2, 3, 4, 5][1:4][0] + [1, 2, 3, 4, 5][1:4][2]
    #|}
    #|
    #|fn array_view_length() -> Int {
    #|  [1, 2, 3, 4, 5][1:4].length()
    #|}
    #|
    #|fn array_view_to_end() -> Int {
    #|  [1, 2, 3][1:].length()
    #|}
    #|
    #|fn array_view_from_start() -> Int {
    #|  [1, 2, 3][:2][1]
    #|}
    #|
    #|fn array_view_empty() -> Int {
    #|  [1, 2, 3][2:2].length()
    #|}
    #|
    #|fn array_view_get() -> Int {
    #|  match [1, 2, 3][1:3].get(1) {
    #|    Some(x) => x
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_view_contains() -> Int {
    #|  if [1, 2, 3, 4][1:3].contains(2) { 1 } else { 0 }
    #|}
    #|
    #|fn array_view_sees_mutation() -> Int {
    #|  let mut xs = [1, 2, 3]
    #|  let v = xs[0:3]
    #|  xs.set(1, 20)
    #|  v[1]
    #|}
    #|
    #|fn array_view_of_view() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:4]
    #|  let w = v[0:2]
    #|  w[1]
    #|}
    #|
    #|fn array_view_string() -> Int {
    #|  ["a", "bb", "ccc"][1:3][1].length()
    #|}
    #|
    #|fn array_view_keeps_backing_alive() -> Int {
    #|  let xs = [1, 2, 3]
    #|  let v = xs[0:2]
    #|  v[0] + xs[1]
    #|}
    #|
    #|fn array_view_bool() -> Int {
    #|  match [true, false][0:2].get(1) {
    #|    Some(b) => if b { 1 } else { 0 }
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_view_start_offset() -> Int {
    #|  [1, 2, 3, 4, 5][2:4].start_offset()
    #|}
    #|
    #|fn array_view_start_offset_nested() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:4]
    #|  let w = match v.get_view(start=1, end=2) {
    #|    Some(sv) => sv
    #|    None => v
    #|  }
    #|  w.start_offset()
    #|}
    #|
    #|fn array_view_start_offset_default() -> Int {
    #|  [1, 2, 3][0:2].start_offset()
    #|}
    #|
    #|fn array_view_get_view_middle() -> Int {
    #|  let v = [10, 20, 30, 40][0:4]
    #|  match v.get_view(start=1, end=3) {
    #|    Some(sv) => sv[0] * 10 + sv[1]
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_view_get_view_none_start_negative() -> Int {
    #|  let v = [1, 2, 3][0:3]
    #|  match v.get_view(start=-1, end=2) {
    #|    Some(_) => 1
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn array_view_get_view_none_end_overflow() -> Int {
    #|  let v = [1, 2, 3][0:3]
    #|  match v.get_view(start=0, end=4) {
    #|    Some(_) => 1
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn array_view_get_view_none_inverted() -> Int {
    #|  let v = [1, 2, 3][0:3]
    #|  match v.get_view(start=2, end=1) {
    #|    Some(_) => 1
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn array_view_get_view_default_end() -> Int {
    #|  let v = [1, 2, 3, 4][1:4]
    #|  match v.get_view(start=1) {
    #|    Some(sv) => sv.length() * 10 + sv[0]
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_view_get_view_default_start() -> Int {
    #|  let v = [7, 8, 9][0:3]
    #|  match v.get_view(end=2) {
    #|    Some(sv) => sv[1]
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_view_get_view_all_defaults() -> Int {
    #|  let v = [5, 6, 7][0:3]
    #|  match v.get_view() {
    #|    Some(sv) => sv.length()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_view_get_view_empty() -> Int {
    #|  let v = [1, 2, 3][0:3]
    #|  match v.get_view(start=1, end=1) {
    #|    Some(sv) => sv.length()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_view_clamped_view_overrange() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:5]
    #|  let c = v.clamped_view(start=-3, end=99)
    #|  c.length() * 10 + c[0]
    #|}
    #|
    #|fn array_view_clamped_view_inverted() -> Int {
    #|  let v = [1, 2, 3, 4][0:4]
    #|  let c = v.clamped_view(start=3, end=1)
    #|  c.length() * 10 + c.start_offset()
    #|}
    #|
    #|fn array_view_clamped_view_defaults() -> Int {
    #|  let v = [1, 2, 3][1:3]
    #|  let c = v.clamped_view()
    #|  c.length() * 10 + c[0]
    #|}
    #|
    #|fn array_view_clamped_view_end_only() -> Int {
    #|  let v = [1, 2, 3, 4][0:4]
    #|  let c = v.clamped_view(end=2)
    #|  c.length() * 10 + c[1]
    #|}
    #|
    #|fn array_view_clamped_view_start_clamp() -> Int {
    #|  let v = [1, 2, 3, 4][0:4]
    #|  let c = v.clamped_view(start=10)
    #|  c.length() * 10 + c.start_offset()
    #|}
    #|
    #|// `xs[start:end]` is core's `_[_:_]` alias of `clamped_view`: both
    #|// bounds clamp into [0, length] and hi = max(hi, lo), never traps.
    #|fn slice_clamped_array_overrange() -> Int {
    #|  let v = [1, 2, 3, 4, 5][-3:99]
    #|  v.length() * 10 + v[0]
    #|}
    #|
    #|fn slice_clamped_array_start_negative() -> Int {
    #|  let v = [1, 2, 3, 4, 5][-2:3]
    #|  v.length() * 10 + v[0]
    #|}
    #|
    #|fn slice_clamped_array_end_overflow() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:99]
    #|  v.length() * 10 + v[0]
    #|}
    #|
    #|fn slice_clamped_array_inverted() -> Int {
    #|  let v = [1, 2, 3, 4][3:1]
    #|  v.length() * 10 + v.start_offset()
    #|}
    #|
    #|fn slice_clamped_array_all_defaults() -> Int {
    #|  let v = [1, 2, 3][:]
    #|  v.length() * 10 + v[0]
    #|}
    #|
    #|fn slice_clamped_array_to_end() -> Int {
    #|  let v = [1, 2, 3, 4, 5][2:]
    #|  v.length() * 10 + v[0]
    #|}
    #|
    #|fn slice_clamped_array_from_start() -> Int {
    #|  let v = [1, 2, 3, 4, 5][:2]
    #|  v.length() * 10 + v[1]
    #|}
    #|
    #|fn slice_clamped_array_start_beyond_len() -> Int {
    #|  let v = [1, 2, 3][10:]
    #|  v.length() * 10 + v.start_offset()
    #|}
    #|
    #|fn slice_clamped_array_strings() -> Int {
    #|  ["a", "bb", "ccc"][1:99].length() * 10 +
    #|    ["a", "bb", "ccc"][1:99][0].length()
    #|}
    #|
    #|fn slice_clamped_fixed_array_overrange() -> Int {
    #|  let mut xs : FixedArray[Int] = [10, 20, 30, 40]
    #|  let v = xs[-1:99]
    #|  v.length() * 10 + v[0]
    #|}
    #|
    #|fn slice_clamped_fixed_array_inverted() -> Int {
    #|  let mut xs : FixedArray[Int] = [10, 20, 30, 40]
    #|  let v = xs[3:1]
    #|  v.length() * 10 + v.start_offset()
    #|}
    #|
    #|fn slice_clamped_fixed_array_all_defaults() -> Int {
    #|  let mut xs : FixedArray[Int] = [10, 20, 30]
    #|  let v = xs[:]
    #|  v.length() * 10 + v[0]
    #|}
    #|
    #|fn slice_clamped_fixed_array_from_start() -> Int {
    #|  let mut xs : FixedArray[Int] = [10, 20, 30, 40]
    #|  let v = xs[:2]
    #|  v.length() * 10 + v[1]
    #|}
    #|
    #|fn slice_clamped_view_overrange() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:5]
    #|  let c = v[-3:99]
    #|  c.length() * 10 + c[0]
    #|}
    #|
    #|fn slice_clamped_view_inverted() -> Int {
    #|  let v = [1, 2, 3, 4][0:4]
    #|  let c = v[3:1]
    #|  c.length() * 10 + c.start_offset()
    #|}
    #|
    #|fn slice_clamped_view_nested() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:4]
    #|  let w = v[1:99][0:2]
    #|  w[0] * 10 + w[1] + w.length()
    #|}
    #|
    #|fn slice_clamped_view_to_end() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:5]
    #|  let c = v[2:]
    #|  c.length() * 10 + c[0]
    #|}
    #|
    #|fn slice_clamped_view_from_start() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:5]
    #|  let c = v[:2]
    #|  c.length() * 10 + c[1]
    #|}
    #|
    #|fn slice_clamped_mut_view_overrange() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=5)
    #|  let c = v[-3:99]
    #|  c.length() * 10 + c[0]
    #|}
    #|
    #|fn slice_clamped_mut_view_inverted() -> Int {
    #|  let mut xs = [1, 2, 3, 4]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  let c = v[2:1]
    #|  c.length() * 10 + c.start_offset()
    #|}
    #|
    #|fn slice_clamped_mut_view_readable() -> Int {
    #|  let mut xs = [10, 20, 30, 40]
    #|  let mut v = xs.mut_view(start=1)
    #|  let c = v[1:3]
    #|  c[0] * 100 + c[1]
    #|}
    #|
    #|fn slice_clamped_mut_view_defaults() -> Int {
    #|  let mut xs = [1, 2, 3]
    #|  let mut v = xs.mut_view()
    #|  let c = v[:]
    #|  c.length() * 10 + c[0]
    #|}
    #|
    #|fn array_get_view_middle() -> Int {
    #|  match [10, 20, 30, 40].get_view(start=1, end=3) {
    #|    Some(sv) => sv[0] * 10 + sv[1]
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_get_view_none_start_negative() -> Int {
    #|  match [1, 2, 3].get_view(start=-1, end=2) {
    #|    Some(_) => 1
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn array_get_view_none_end_overflow() -> Int {
    #|  match [1, 2, 3].get_view(start=0, end=4) {
    #|    Some(_) => 1
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn array_get_view_none_inverted() -> Int {
    #|  match [1, 2, 3].get_view(start=2, end=1) {
    #|    Some(_) => 1
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn array_get_view_default_end() -> Int {
    #|  match [1, 2, 3, 4].get_view(start=1) {
    #|    Some(sv) => sv.length() * 10 + sv[0]
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_get_view_default_start() -> Int {
    #|  match [7, 8, 9].get_view(end=2) {
    #|    Some(sv) => sv[1]
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_get_view_all_defaults() -> Int {
    #|  match [5, 6, 7].get_view() {
    #|    Some(sv) => sv.length()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_get_view_empty_array() -> Int {
    #|  let mut xs : Array[Int] = []
    #|  match xs.get_view() {
    #|    Some(sv) => sv.length()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_get_view_empty() -> Int {
    #|  match [1, 2, 3].get_view(start=1, end=1) {
    #|    Some(sv) => sv.length()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_get_view_matches_slice() -> Int {
    #|  let xs = [10, 20, 30, 40, 50]
    #|  let via_get = match xs.get_view(start=1, end=4) {
    #|    Some(sv) => sv[0] * 100 + sv[1] * 10 + sv[2]
    #|    None => -1
    #|  }
    #|  let via_syntax = xs[1:4]
    #|  via_syntax[0] * 100 + via_syntax[1] * 10 + via_syntax[2] - via_get
    #|}
    #|
    #|fn array_clamped_view_overrange() -> Int {
    #|  let c = [1, 2, 3, 4, 5].clamped_view(start=-3, end=99)
    #|  c.length() * 10 + c[0]
    #|}
    #|
    #|fn array_clamped_view_inverted() -> Int {
    #|  let c = [1, 2, 3, 4].clamped_view(start=3, end=1)
    #|  c.length() * 10 + c.start_offset()
    #|}
    #|
    #|fn array_clamped_view_defaults() -> Int {
    #|  let c = [1, 2, 3].clamped_view()
    #|  c.length() * 10 + c[0]
    #|}
    #|
    #|fn array_clamped_view_end_only() -> Int {
    #|  let c = [1, 2, 3, 4].clamped_view(end=2)
    #|  c.length() * 10 + c[1]
    #|}
    #|
    #|fn array_clamped_view_start_clamp() -> Int {
    #|  let c = [1, 2, 3, 4].clamped_view(start=10)
    #|  c.length() * 10 + c.start_offset()
    #|}
    #|
    #|fn fixed_array_clamped_view_overrange() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3, 4, 5]
    #|  let c = xs.clamped_view(start=-3, end=99)
    #|  c.length() * 10 + c[0]
    #|}
    #|
    #|fn fixed_array_clamped_view_inverted() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3, 4]
    #|  let c = xs.clamped_view(start=3, end=1)
    #|  c.length() * 10 + c.start_offset()
    #|}
    #|
    #|fn fixed_array_clamped_view_defaults() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3]
    #|  let c = xs.clamped_view()
    #|  c.length() * 10 + c[0]
    #|}
    #|
    #|fn fixed_array_clamped_view_end_only() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3, 4]
    #|  let c = xs.clamped_view(end=2)
    #|  c.length() * 10 + c[1]
    #|}
    #|
    #|fn array_view_to_owned_middle() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:4]
    #|  let owned = v.to_owned()
    #|  owned[0] * 100 + owned[1] * 10 + owned[2]
    #|}
    #|
    #|fn array_view_to_owned_empty() -> Int {
    #|  let v = [1, 2, 3][1:1]
    #|  v.to_owned().length()
    #|}
    #|
    #|fn array_view_to_owned_independent() -> Int {
    #|  let mut xs = [1, 2, 3, 4]
    #|  let v = xs[1:3]
    #|  let owned = v.to_owned()
    #|  xs[1] = 99
    #|  xs[2] = 88
    #|  owned[0] * 10 + owned[1]
    #|}
    #|
    #|fn array_view_to_owned_strings() -> Int {
    #|  let v = ["a", "bb", "ccc"][1:3]
    #|  let owned = v.to_owned()
    #|  owned[1].length() * 10 + owned.length()
    #|}
    #|
    #|fn array_view_iter_collect() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:4]
    #|  let xs = v.iter().collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn array_view_iter_offset() -> Int {
    #|  let v = [10, 20, 30, 40, 50][2:5]
    #|  let xs = v.iter().collect()
    #|  xs[0] + xs[1] * 10 + xs[2] * 100
    #|}
    #|
    #|fn array_view_iter_nested() -> Int {
    #|  let v = [1, 2, 3, 4, 5, 6][1:6]
    #|  let w = v[1:4]
    #|  let xs = w.iter().collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn array_view_iter_map_filter_take() -> Int {
    #|  let v = [1, 2, 3, 4, 5, 6][1:6]
    #|  let xs = v.iter().map((x : Int) => x * 10).filter((x : Int) => x > 20).take(2).collect()
    #|  xs[0] * 10 + xs[1]
    #|}
    #|
    #|fn array_view_rev_iter_collect() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:4]
    #|  let xs = v.rev_iter().collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn array_view_rev_iter_offset() -> Int {
    #|  let v = [10, 20, 30, 40, 50][1:4]
    #|  let xs = v.rev_iter().collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn array_view_rev_iter_fold() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:4]
    #|  v.rev_iter().fold(init=0, (acc : Int, x : Int) => acc + x)
    #|}
    #|
    #|fn array_view_iter_empty() -> Int {
    #|  let v = [1, 2, 3][1:1]
    #|  v.iter().count() * 10 + v.rev_iter().count()
    #|}
    #|
    #|fn array_view_iter_strings() -> Int {
    #|  let v = ["a", "bb", "ccc", "dddd"][1:3]
    #|  let xs = v.iter().collect()
    #|  xs[0].length() * 10 + xs[1].length()
    #|}
    #|
    #|fn array_view_rev_iter_strings() -> Int {
    #|  let v = ["a", "bb", "ccc", "dddd"][1:3]
    #|  let xs = v.rev_iter().collect()
    #|  xs[0].length() * 10 + xs[1].length()
    #|}
    #|
    #|fn array_rev_iter_collect() -> Int {
    #|  let xs = [1, 2, 3, 4, 5].rev_iter().collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn bytes_view_rev_iter_collect() -> Byte {
    #|  match b"\x01\x02\x03".get_view(0, 3) {
    #|    Some(v) => v.rev_iter().collect()[0]
    #|    None => b'0'
    #|  }
    #|}
    #|
    #|fn bound_iter_for_each() -> Int {
    #|  let it = [1, 2, 3, 4].iter()
    #|  let mut total = 0
    #|  for x in it {
    #|    total = total + x
    #|  }
    #|  total
    #|}
    #|
    #|fn bound_iter_next_then_for() -> Int {
    #|  let it : Iter[Int] = [10, 20, 30].iter()
    #|  let first = match it.next() {
    #|    Some(v) => v
    #|    None => 0
    #|  }
    #|  let mut total = first
    #|  for x in it {
    #|    total = total + x
    #|  }
    #|  total
    #|}
    #|
    #|fn array_iter2_collect() -> Int {
    #|  let xs = [10, 20, 30].iter2().collect()
    #|  xs[0].0 * 1000 + xs[1].0 * 100 + xs[2].0 * 10 + xs[2].1
    #|}
    #|
    #|fn array_view_iter2_window() -> Int {
    #|  let v = [10, 20, 30, 40, 50][1:4]
    #|  let xs = v.iter2().collect()
    #|  xs[0].0 * 1000 + xs[1].0 * 100 + xs[2].0 * 10 + xs[2].1
    #|}
    #|
    #|fn array_view_iter2_map() -> Int {
    #|  let v = [10, 20, 30, 40][1:4]
    #|  v.iter2().map((p : (Int, Int)) => p.0 + p.1).collect().length()
    #|}
    #|
    #|fn array_iter2_empty() -> Int {
    #|  [1, 2, 3].iter2().count() * 10 + [1, 2, 3][1:1].iter2().count()
    #|}
    #|
    #|fn array_iter2_next_first() -> Int {
    #|  match [10, 20, 30].iter2().next() {
    #|    Some(p) => p.0 * 1000 + p.1
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_iter2_next_empty() -> Int {
    #|  match [1, 2, 3][1:1].iter2().next() {
    #|    Some(p) => p.1
    #|    None => 42
    #|  }
    #|}
    #|
    #|fn array_iter2_next_take() -> Int {
    #|  match [10, 20, 30].iter2().take(1).next() {
    #|    Some(p) => p.0 * 100 + p.1
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn array_iter2_each_sum() -> Int {
    #|  let mut total = 0
    #|  [10, 20, 30].iter2().each((i : Int, x : Int) => {
    #|    total = total + i * 100 + x
    #|  })
    #|  total
    #|}
    #|
    #|fn array_iter2_each_count() -> Int {
    #|  let mut count = 0
    #|  let mut last = 0
    #|  ["a", "bb", "ccc"].iter2().each((i : Int, s : String) => {
    #|    count = count + 1
    #|    last = i * 10 + s.length()
    #|  })
    #|  count * 100 + last
    #|}
    #|
    #|fn array_iter2_concat_collect() -> Int {
    #|  let xs = [10, 20, 30].iter2().concat([1, 2].iter2()).collect()
    #|  xs[0].0 * 1000 + xs[1].0 * 100 + xs[2].0 * 10 + xs[3].0 + xs[4].1
    #|}
    #|
    #|fn array_iter2_concat_empty_first() -> Int {
    #|  let xs = [1, 2, 3][1:1].iter2().concat([10, 20].iter2()).collect()
    #|  xs[0].0 * 1000 + xs[0].1 * 10 + xs[1].0 + xs[1].1
    #|}
    #|
    #|fn array_iter2_concat_next() -> Int {
    #|  match [1, 2, 3][1:1].iter2().concat([10, 20].iter2()).next() {
    #|    Some(p) => p.0 * 100 + p.1
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn mut_array_view_set() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  v.set(0, 20)
    #|  xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn mut_array_view_index() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  v[2] = 40
    #|  xs[3] * 10 + xs[0]
    #|}
    #|
    #|fn mut_array_view_boundaries() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=3)
    #|  v[0] = 10
    #|  v[1] = 30
    #|  xs[1] * 100 + xs[2] * 10 + xs[3]
    #|}
    #|
    #|fn mut_array_view_read_back() -> Int {
    #|  let mut xs = [10, 20, 30, 40, 50]
    #|  let mut v = xs.mut_view(start=2, end=5)
    #|  v.set(1, 99)
    #|  v[1] * 10 + v[2]
    #|}
    #|
    #|fn mut_array_view_of_view() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=5)
    #|  let mut w = v.mut_view(start=1, end=3)
    #|  w.set(0, 99)
    #|  xs[2] * 10 + xs[4]
    #|}
    #|
    #|fn mut_array_view_exact_view() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=5)
    #|  let r = v.exact_view(start=1, end=3)
    #|  r[1] * 10 + r.length()
    #|}
    #|
    #|fn array_exact_view_middle() -> Int {
    #|  let r = [10, 20, 30, 40, 50].exact_view(start=1, end=4)
    #|  r[0] * 100 + r[1] * 10 + r[2]
    #|}
    #|
    #|fn array_exact_view_defaults() -> Int {
    #|  let a = [1, 2, 3].exact_view().length()
    #|  let b = [1, 2, 3].exact_view(start=1).length()
    #|  a * 10 + b
    #|}
    #|
    #|fn array_exact_view_empty() -> Int {
    #|  [1, 2, 3].exact_view(start=1, end=1).length()
    #|}
    #|
    #|fn array_view_exact_view_nested() -> Int {
    #|  let v = [1, 2, 3, 4, 5, 6][1:6]
    #|  let r = v.exact_view(start=1, end=3)
    #|  r[0] * 10 + r.start_offset()
    #|}
    #|
    #|fn array_view_exact_view_defaults() -> Int {
    #|  let v = [5, 6, 7, 8][1:4]
    #|  let a = v.exact_view().length()
    #|  let b = v.exact_view(start=1).length()
    #|  a * 10 + b
    #|}
    #|
    #|fn fixed_array_exact_view_middle() -> Int {
    #|  let mut xs : FixedArray[Int] = [10, 20, 30, 40, 50]
    #|  let r = xs.exact_view(start=1, end=4)
    #|  r[0] * 100 + r[1] * 10 + r[2]
    #|}
    #|
    #|fn fixed_array_exact_view_defaults() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3]
    #|  let a = xs.exact_view().length()
    #|  let b = xs.exact_view(start=1).length()
    #|  a * 10 + b
    #|}
    #|
    #|fn fixed_array_exact_view_empty() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3]
    #|  xs.exact_view(start=1, end=1).length()
    #|}
    #|
    #|fn fixed_array_view_alias() -> Int {
    #|  let mut xs : FixedArray[Int] = [10, 20, 30, 40]
    #|  let r = xs.view(start=1, end=3)
    #|  r[0] * 10 + r[1]
    #|}
    #|
    #|fn fixed_array_sub_alias() -> Int {
    #|  let mut xs : FixedArray[Int] = [10, 20, 30, 40]
    #|  let r = xs.sub(start=1, end=4)
    #|  r[0] * 100 + r[2]
    #|}
    #|
    #|fn array_view_alias_middle() -> Int {
    #|  let r = [10, 20, 30, 40].view(1, 3)
    #|  r[0] * 10 + r[1]
    #|}
    #|
    #|fn array_sub_alias_defaults() -> Int {
    #|  let a = [1, 2, 3].sub().length()
    #|  let b = [1, 2, 3].sub(start=1).length()
    #|  a * 10 + b
    #|}
    #|
    #|fn mut_array_view_clamped_view_overrange() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=5)
    #|  let c = v.clamped_view(start=-3, end=99)
    #|  c.length() * 10 + c[0]
    #|}
    #|
    #|fn mut_array_view_clamped_view_inverted() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=5)
    #|  let c = v.clamped_view(start=3, end=1)
    #|  c.length() * 10 + c.start_offset()
    #|}
    #|
    #|fn mut_array_view_clamped_view_defaults() -> Int {
    #|  let mut xs = [1, 2, 3, 4]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  let a = v.clamped_view().length()
    #|  let b = v.clamped_view(end=2).length()
    #|  a * 10 + b
    #|}
    #|
    #|fn mut_array_view_clamped_view_start_clamp() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=5)
    #|  let c = v.clamped_view(start=10)
    #|  c.length() * 10 + c.start_offset()
    #|}
    #|
    #|fn mut_array_view_length() -> Int {
    #|  let xs = [1, 2, 3, 4, 5]
    #|  xs.mut_view(start=1, end=4).length()
    #|}
    #|
    #|fn mut_array_view_blit_from_array() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view()
    #|  v.blit_from_array([10, 20, 30][0:2])
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn mut_array_view_blit_from_array_dst_offset() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=5)
    #|  v.blit_from_array([9, 8][0:2], dst_offset=2)
    #|  xs[3] * 10 + xs[4]
    #|}
    #|
    #|fn mut_array_view_blit_from_array_overlap_forward() -> Int {
    #|  let mut xs = [0, 1, 2, 3, 4, 5, 6]
    #|  let mut v = xs.mut_view(start=1, end=6)
    #|  v.blit_from_array(xs[2:6])
    #|  xs[1] * 1000 + xs[2] * 100 + xs[3] * 10 + xs[4]
    #|}
    #|
    #|fn mut_array_view_blit_from_array_overlap_backward() -> Int {
    #|  let mut xs = [0, 1, 2, 3, 4]
    #|  let mut v = xs.mut_view(start=2)
    #|  v.blit_from_array(xs[0:3])
    #|  xs[2] * 100 + xs[3] * 10 + xs[4]
    #|}
    #|
    #|fn mut_array_view_blit_from_array_empty_source() -> Int {
    #|  let mut xs = [1, 2, 3]
    #|  let mut v = xs.mut_view(start=3)
    #|  v.blit_from_array(xs[0:0])
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn mut_array_view_blit_from_array_fill_remaining() -> Int {
    #|  let mut xs = [0, 0, 0, 0]
    #|  let mut v = xs.mut_view(start=1)
    #|  v.blit_from_array([7, 8, 9][0:3], dst_offset=0)
    #|  xs[1] * 100 + xs[2] * 10 + xs[3]
    #|}
    #|
    #|fn mut_array_view_blit_from_array_strings() -> Int {
    #|  let mut xs = ["a", "bb", "ccc", "dddd"]
    #|  let mut v = xs.mut_view(start=1)
    #|  v.blit_from_array(["xx", "yy"][0:2], dst_offset=1)
    #|  xs[2].length() * 10 + xs[3].length()
    #|}
    #|
    #|fn mut_array_view_get() -> Int {
    #|  let mut xs = [1, 2, 3, 4]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  match v.get(2) {
    #|    Some(x) => x
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn mut_array_view_get_none() -> Int {
    #|  let mut xs = [1, 2, 3, 4]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  match v.get(3) {
    #|    Some(x) => x
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn mut_array_view_contains() -> Int {
    #|  let mut xs = [1, 2, 3, 4]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  if v.contains(3) { 1 } else { 0 }
    #|}
    #|
    #|fn mut_array_view_start_offset() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  v.start_offset()
    #|}
    #|
    #|fn mut_array_view_start_offset_nested() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5, 6]
    #|  let mut v = xs.mut_view(start=1, end=5)
    #|  let mut w = v.mut_view(start=2, end=4)
    #|  w.start_offset()
    #|}
    #|
    #|fn mut_array_view_start_offset_default() -> Int {
    #|  let xs = [1, 2, 3]
    #|  xs.mut_view(start=0, end=2).start_offset()
    #|}
    #|
    #|fn mut_array_view_iter_collect() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  let ys = v.iter().collect()
    #|  ys[0] * 100 + ys[1] * 10 + ys[2]
    #|}
    #|
    #|fn mut_array_view_iter_offset() -> Int {
    #|  let mut xs = [10, 20, 30, 40, 50]
    #|  let mut v = xs.mut_view(start=2, end=5)
    #|  let ys = v.iter().collect()
    #|  ys[0] + ys[1] * 10 + ys[2] * 100
    #|}
    #|
    #|fn mut_array_view_iter_plain_binding() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let v = xs.mut_view(start=1, end=4)
    #|  let ys = v.iter().collect()
    #|  ys[0] * 100 + ys[1] * 10 + ys[2]
    #|}
    #|
    #|fn mut_array_view_rev_iter_collect() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  let ys = v.rev_iter().collect()
    #|  ys[0] * 100 + ys[1] * 10 + ys[2]
    #|}
    #|
    #|fn mut_array_view_rev_iter_offset() -> Int {
    #|  let mut xs = [10, 20, 30, 40, 50]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  let ys = v.rev_iter().collect()
    #|  ys[0] * 100 + ys[1] * 10 + ys[2]
    #|}
    #|
    #|fn mut_array_view_iter_map_take() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5, 6]
    #|  let mut v = xs.mut_view(start=1, end=6)
    #|  let ys = v.iter().map((x : Int) => x * 10).take(2).collect()
    #|  ys[0] * 10 + ys[1]
    #|}
    #|
    #|fn mut_array_view_iter_empty() -> Int {
    #|  let mut xs = [1, 2, 3]
    #|  let mut v = xs.mut_view(start=2, end=2)
    #|  v.iter().count() * 10 + v.rev_iter().count()
    #|}
    #|
    #|fn mut_array_view_iter_after_write() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  v[0] = 20
    #|  v[2] = 40
    #|  let ys = v.iter().collect()
    #|  ys[0] * 100 + ys[1] * 10 + ys[2]
    #|}
    #|
    #|fn mut_array_view_iter_strings() -> Int {
    #|  let mut xs = ["a", "bb", "ccc", "dddd"]
    #|  let mut v = xs.mut_view(start=1, end=3)
    #|  let ys = v.iter().collect()
    #|  ys[0].length() * 10 + ys[1].length()
    #|}
    #|
    #|fn mut_array_view_iter2_window() -> Int {
    #|  let mut xs = [10, 20, 30, 40, 50]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  let ys = v.iter2().collect()
    #|  ys[0].0 * 1000 + ys[1].0 * 100 + ys[2].0 * 10 + ys[2].1
    #|}
    #|
    #|fn mut_array_view_iter2_after_write() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  v[0] = 20
    #|  v[2] = 40
    #|  let ys = v.iter2().collect()
    #|  ys[0].0 * 1000 + ys[1].0 * 100 + ys[2].0 * 10 + ys[2].1
    #|}
    #|fn array_view_unsafe_get_offset() -> Int {
    #|  let v = [10, 20, 30, 40, 50][1:5]
    #|  v.unsafe_get(1) * 10 + v.unsafe_get(0)
    #|}
    #|
    #|fn array_view_unsafe_get_string() -> Int {
    #|  let v = ["a", "bb", "ccc"][1:3]
    #|  v.unsafe_get(1).length()
    #|}
    #|
    #|fn mut_array_view_unsafe_get() -> Int {
    #|  let mut xs = [1, 2, 3, 4]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  v.unsafe_get(2) * 10 + v.unsafe_get(0)
    #|}
    #|
    #|fn mut_array_view_unsafe_set() -> Int {
    #|  let mut xs = [1, 2, 3, 4]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  v.unsafe_set(1, 99)
    #|  xs[2] * 10 + v.unsafe_get(1)
    #|}
    #|
    #|fn mut_array_view_unsafe_set_string() -> Int {
    #|  let mut xs = ["a", "bb", "ccc"]
    #|  let mut v = xs.mut_view(start=1)
    #|  v.unsafe_set(1, "dddd")
    #|  xs[2].length() * 10 + xs[1].length()
    #|}
    #|
    #|fn array_view_unsafe_view_nested() -> Int {
    #|  let v = [1, 2, 3, 4, 5, 6][1:6]
    #|  let w = v.unsafe_view(start=1, end=4)
    #|  w.unsafe_get(0) * 100 + w.unsafe_get(2) * 10 + w.length()
    #|}
    #|
    #|fn mut_array_view_unsafe_view() -> Int {
    #|  let mut xs = [10, 20, 30, 40]
    #|  let mut v = xs.mut_view(start=1, end=4)
    #|  let w = v.unsafe_view(start=1, end=3)
    #|  w.length() * 100 + w.unsafe_get(0) * 10 + w.unsafe_get(1)
    #|}
    #|
    #|fn fixed_array_unsafe_view() -> Int {
    #|  let mut xs : FixedArray[Int] = [10, 20, 30, 40]
    #|  let v = xs.unsafe_view(start=1, end=3)
    #|  v.unsafe_get(0) * 10 + v.unsafe_get(1)
    #|}
    #|
    #|fn string_contains_sub() -> Int {
    #|  if "hello world".contains("world") { 1 } else { 0 }
    #|}
    #|
    #|fn string_contains_missing() -> Int {
    #|  if "hello".contains("z") { 1 } else { 0 }
    #|}
    #|
    #|fn string_contains_empty_needle() -> Int {
    #|  if "hello".contains("") { 1 } else { 0 }
    #|}
    #|
    #|fn string_contains_longer_needle() -> Int {
    #|  if "hi".contains("hello") { 1 } else { 0 }
    #|}
    #|
    #|fn string_contains_empty() -> Int {
    #|  if "".contains("") { 1 } else { 0 }
    #|}
    #|
    #|fn string_substring_middle() -> Int {
    #|  "hello world".substring(6, 11).length()
    #|}
    #|
    #|fn string_substring_to_end() -> Int {
    #|  "hello".substring(1).length()
    #|}
    #|
    #|fn string_substring_empty() -> Int {
    #|  "hello".substring(3, 3).length()
    #|}
    #|
    #|fn string_substring_first() -> Int {
    #|  "hello".substring(0, 1).length()
    #|}
    #|
    #|fn string_substring_full() -> Int {
    #|  "hello".substring(0, 5).length()
    #|}
    #|
    #|fn string_find_world() -> Int {
    #|  match "hello world".find("world") {
    #|    Some(i) => i
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn string_find_missing() -> Int {
    #|  match "hello".find("z") {
    #|    Some(i) => i
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn string_find_empty_needle() -> Int {
    #|  match "hello".find("") {
    #|    Some(i) => i
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn string_find_longer_needle() -> Int {
    #|  match "hi".find("hello") {
    #|    Some(i) => i
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn string_find_empty() -> Int {
    #|  match "".find("") {
    #|    Some(i) => i
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn string_find_first() -> Int {
    #|  match "banana".find("ana") {
    #|    Some(i) => i
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn string_index_of_alias() -> Int {
    #|  match "hello".index_of("l") {
    #|    Some(i) => i
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn string_split_length() -> Int {
    #|  "a,b,c".split(",").length()
    #|}
    #|
    #|fn string_split_first_len() -> Int {
    #|  "a,bb,ccc".split(",")[0].length()
    #|}
    #|
    #|fn string_split_second_len() -> Int {
    #|  "a,bb,ccc".split(",")[1].length()
    #|}
    #|
    #|fn string_split_last_len() -> Int {
    #|  "a,bb,ccc".split(",")[2].length()
    #|}
    #|
    #|fn string_split_missing() -> Int {
    #|  "abcde".split("x").length()
    #|}
    #|
    #|fn string_split_missing_first_len() -> Int {
    #|  "abcde".split("x")[0].length()
    #|}
    #|
    #|fn string_split_consecutive() -> Int {
    #|  "a,,b,,c".split(",").length()
    #|}
    #|
    #|fn string_split_consecutive_empty() -> Int {
    #|  "a,,b,,c".split(",")[1].length()
    #|}
    #|
    #|fn string_split_leading() -> Int {
    #|  ",a,b".split(",")[0].length()
    #|}
    #|
    #|fn string_split_trailing() -> Int {
    #|  "a,b,".split(",")[2].length()
    #|}
    #|
    #|fn string_split_multi_sep() -> Int {
    #|  "apple::orange::banana".split("::").length()
    #|}
    #|
    #|fn string_split_multi_sep_piece() -> Int {
    #|  "apple::orange::banana".split("::")[1].length()
    #|}
    #|
    #|fn string_split_empty_sep() -> Int {
    #|  "abcde".split("").length()
    #|}
    #|
    #|fn string_split_empty_sep_first() -> Int {
    #|  "a,b,c".split("")[0].length()
    #|}
    #|
    #|fn string_split_empty_sep_second() -> Int {
    #|  "a,b,c".split("")[1].length()
    #|}
    #|
    #|fn string_split_empty_string() -> Int {
    #|  "".split("").length()
    #|}
    #|
    #|fn string_split_empty_no_sep() -> Int {
    #|  "".split(",").length()
    #|}
    #|
    #|fn string_split_empty_no_sep_first() -> Int {
    #|  "".split(",")[0].length()
    #|}
    #|
    #|fn string_split_astral_piece() -> Int {
    #|  "😀,😃,😄".split(",")[1].length()
    #|}
    #|
    #|fn string_trim_default() -> Int {
    #|  "  hello  ".trim().length()
    #|}
    #|
    #|fn string_trim_whitespace() -> Int {
    #|  "\t\nhello\r\n".trim().length()
    #|}
    #|
    #|fn string_trim_chars() -> Int {
    #|  "xyhelloxy".trim(chars="xy").length()
    #|}
    #|
    #|fn string_trim_all() -> Int {
    #|  "aaaa".trim(chars="a").length()
    #|}
    #|
    #|fn string_trim_empty() -> Int {
    #|  "".trim().length()
    #|}
    #|
    #|fn string_trim_noop() -> Int {
    #|  "hello".trim().length()
    #|}
    #|
    #|fn string_trim_mixed() -> Int {
    #|  "  hello world  ".trim().length()
    #|}
    #|
    #|fn string_trim_interior() -> Int {
    #|  "  hello\nworld\t".trim().length()
    #|}
    #|
    #|fn string_trim_chars_empty() -> Int {
    #|  "hello".trim(chars="").length()
    #|}
    #|
    #|fn string_to_lower_len() -> Int {
    #|  "HeLLo".to_lower().length()
    #|}
    #|
    #|fn string_to_lower_contains() -> Int {
    #|  if "HeLLo".to_lower().contains("hello") { 1 } else { 0 }
    #|}
    #|
    #|fn string_to_lower_mixed() -> Int {
    #|  if "Hello, World!".to_lower().contains("hello, world!") {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|
    #|fn string_to_lower_noop() -> Int {
    #|  if "hello".to_lower().contains("hello") { 1 } else { 0 }
    #|}
    #|
    #|fn string_to_lower_astral() -> Int {
    #|  if "😀X".to_lower().contains("x") { 1 } else { 0 }
    #|}
    #|
    #|fn string_to_lower_astral_len() -> Int {
    #|  "😀X".to_lower().length()
    #|}
    #|
    #|fn string_to_lower_empty() -> Int {
    #|  "".to_lower().length()
    #|}
    #|
    #|fn string_to_upper_len() -> Int {
    #|  "HeLLo".to_upper().length()
    #|}
    #|
    #|fn string_to_upper_contains() -> Int {
    #|  if "HeLLo".to_upper().contains("HELLO") { 1 } else { 0 }
    #|}
    #|
    #|fn string_to_upper_mixed() -> Int {
    #|  if "Hello, World!".to_upper().contains("HELLO, WORLD!") {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|
    #|fn string_to_upper_noop() -> Int {
    #|  if "HELLO".to_upper().contains("HELLO") { 1 } else { 0 }
    #|}
    #|
    #|fn string_to_upper_astral() -> Int {
    #|  if "😀x".to_upper().contains("X") { 1 } else { 0 }
    #|}
    #|
    #|fn string_to_upper_astral_len() -> Int {
    #|  "😀x".to_upper().length()
    #|}
    #|
    #|fn string_to_upper_empty() -> Int {
    #|  "".to_upper().length()
    #|}
    #|
    #|fn i64_wrap_add() -> Int64 {
    #|  9223372036854775807L + 1L
    #|}
    #|
    #|fn i64_wrap_mul() -> Int64 {
    #|  4611686018427387904L * 4L
    #|}
    #|
    #|fn i64_div_trunc() -> Int64 {
    #|  -7L / 2L
    #|}
    #|
    #|fn i64_rem_sign() -> Int64 {
    #|  -7L % 2L
    #|}
    #|
    #|fn i64_shl_mask() -> Int64 {
    #|  1L << 65
    #|}
    #|
    #|fn i64_shr_arith() -> Int64 {
    #|  -16L >> 2
    #|}
    #|
    #|fn i64_neg_min() -> Int64 {
    #|  --9223372036854775808L
    #|}
    #|
    #|fn i64_bitwise() -> Int64 {
    #|  (12L & 10L) | (1L ^ 2L)
    #|}
    #|
    #|fn i64_match() -> Int {
    #|  match 42L {
    #|    0L => 1
    #|    42L => 2
    #|    _ => 3
    #|  }
    #|}
    #|
    #|fn i64_aug_add() -> Int64 {
    #|  let mut v = 9223372036854775807L
    #|  v += 2L
    #|  v
    #|}
    #|
    #|fn i64_array_sum() -> Int64 {
    #|  let xs = [1L, 2L, 3L]
    #|  xs[0] + xs[1] + xs[2]
    #|}
    #|
    #|fn i64_array_push() -> Int64 {
    #|  let mut xs = [10L]
    #|  xs.push(20L)
    #|  xs[1]
    #|}
    #|
    #|fn i64_to_string_len() -> Int {
    #|  (-9223372036854775808L).to_string().length()
    #|}
    #|
    #|fn i64_parse_min(s : String) -> Int64 raise {
    #|  parse_int64(s)
    #|}
    #|fn parse_int_hex(s : String) -> Int raise {
    #|  parse_int(s)
    #|}
    #|
    #|fn parse_int_underscore(s : String) -> Int raise {
    #|  parse_int(s)
    #|}
    #|
    #|fn parse_int64_hex(s : String) -> Int64 raise {
    #|  parse_int64(s)
    #|}
    #|
    #|fn parse_uint_hex(s : String) -> UInt raise {
    #|  parse_uint(s)
    #|}
    #|
    #|fn parse_uint64_hex(s : String) -> UInt64 raise {
    #|  parse_uint64(s)
    #|}
    #|
    #|fn double_parse_underscore(s : String) -> Double raise {
    #|  parse_double(s)
    #|}
    #|
    #|fn uint_wrap_add() -> UInt {
    #|  4294967295U + 1U
    #|}
    #|
    #|fn uint_wrap_sub() -> UInt {
    #|  3U - 5U
    #|}
    #|
    #|fn uint_div_high() -> UInt {
    #|  4294967295U / 2U
    #|}
    #|
    #|fn uint_rem_high() -> UInt {
    #|  4294967295U % 10U
    #|}
    #|
    #|fn uint_cmp_high() -> Int {
    #|  if 4294967295U > 1U { 1 } else { 0 }
    #|}
    #|
    #|fn uint_shr_logical() -> UInt {
    #|  4294967295U >> 4
    #|}
    #|
    #|fn uint_shl_mask() -> UInt {
    #|  1U << 33
    #|}
    #|
    #|fn uint_neg() -> UInt {
    #|  -1U
    #|}
    #|
    #|fn uint_to_string_len() -> Int {
    #|  (4294967295U).to_string().length()
    #|}
    #|
    #|fn uint_parse_max(s : String) -> UInt raise {
    #|  parse_uint(s)
    #|}
    #|
    #|fn uint32_alias_add(a : UInt32, b : UInt32) -> UInt32 {
    #|  a + b
    #|}
    #|
    #|fn uint64_wrap_add() -> UInt64 {
    #|  18446744073709551615UL + 1UL
    #|}
    #|
    #|fn uint64_div_high() -> UInt64 {
    #|  18446744073709551615UL / 2UL
    #|}
    #|
    #|fn uint64_rem_high() -> UInt64 {
    #|  18446744073709551615UL % 10UL
    #|}
    #|
    #|fn uint64_shr_logical() -> UInt64 {
    #|  18446744073709551615UL >> 4
    #|}
    #|
    #|fn uint64_shl_mask() -> UInt64 {
    #|  1UL << 65
    #|}
    #|
    #|fn uint64_cmp_high() -> Int {
    #|  if 18446744073709551615UL > 1UL { 1 } else { 0 }
    #|}
    #|
    #|fn uint64_to_string_len() -> Int {
    #|  (18446744073709551615UL).to_string().length()
    #|}
    #|
    #|fn uint64_parse_max(s : String) -> UInt64 raise {
    #|  parse_uint64(s)
    #|}
    #|
    #|fn int16_wrap_add() -> Int16 {
    #|  32767 + 1
    #|}
    #|
    #|fn int16_wrap_mul() -> Int16 {
    #|  20000 * 2
    #|}
    #|
    #|fn int16_lit_trunc() -> Int16 {
    #|  40000
    #|}
    #|
    #|fn int16_div() -> Int16 {
    #|  -7 / 2
    #|}
    #|
    #|fn int16_shr_arith() -> Int16 {
    #|  -16 >> 2
    #|}
    #|
    #|fn int16_to_string_len() -> Int {
    #|  (-32768).to_string().length()
    #|}
    #|
    #|fn uint16_wrap_add() -> UInt16 {
    #|  65535 + 1
    #|}
    #|
    #|fn uint16_wrap_sub() -> UInt16 {
    #|  3 - 5
    #|}
    #|
    #|fn uint16_lit_trunc() -> UInt16 {
    #|  70000
    #|}
    #|
    #|fn uint16_shr_logical() -> UInt16 {
    #|  65535 >> 4
    #|}
    #|
    #|fn uint16_cmp() -> Int {
    #|  if 65535 > 1 { 1 } else { 0 }
    #|}
    #|
    #|struct BigCounter {
    #|  mut total : Int64
    #|  mut count : UInt
    #|}
    #|
    #|fn big_counter_add() -> Int64 {
    #|  let mut c = BigCounter::{ total: 9223372036854775807L, count: 0U }
    #|  c.total += 1L
    #|  c.count += 4294967295U
    #|  c.total
    #|}
    #|
    #|fn big_counter_count() -> UInt {
    #|  let mut c = BigCounter::{ total: 0L, count: 4294967295U }
    #|  c.count += 1U
    #|  c.count
    #|}
    #|
    #|fn int32_alias(a : Int32, b : Int32) -> Int32 {
    #|  a + b
    #|}
    #|
    #|fn float_add(a : Float, b : Float) -> Float {
    #|  a + b
    #|}
    #|
    #|fn float_ops(a : Float, b : Float, c : Float, d : Float, e : Float) -> Float {
    #|  (a + b) * (c - d) / e
    #|}
    #|
    #|fn float_rem(a : Float, b : Float) -> Float {
    #|  a % b
    #|}
    #|
    #|fn float_cmp(a : Float, b : Float) -> Int {
    #|  if a < b && a != b { 1 } else { 0 }
    #|}
    #|
    #|fn float_neg(x : Float) -> Float {
    #|  -x
    #|}
    #|
    #|fn float_const() -> Float {
    #|  2.25F
    #|}
    #|
    #|fn float_aug() -> Float {
    #|  let mut x = 1.5F
    #|  x += 2.25F
    #|  x *= 2.0F
    #|  x
    #|}
    #|
    #|fn float_to_string_len(x : Float) -> Int {
    #|  x.to_string().length()
    #|}
    #|
    #|fn double_add(a : Double, b : Double) -> Double {
    #|  a + b
    #|}
    #|
    #|fn double_ops(a : Double, b : Double, c : Double, d : Double, e : Double) -> Double {
    #|  (a + b) * (c - d) / e
    #|}
    #|
    #|fn double_rem(a : Double, b : Double) -> Double {
    #|  a % b
    #|}
    #|
    #|fn double_cmp(a : Double, b : Double) -> Int {
    #|  if a >= b || a == b { 1 } else { 0 }
    #|}
    #|
    #|fn double_neg(x : Double) -> Double {
    #|  -x
    #|}
    #|
    #|fn double_const() -> Double {
    #|  2.25
    #|}
    #|
    #|fn double_aug() -> Double {
    #|  let mut x = 1.5
    #|  x += 2.25
    #|  x *= 2.0
    #|  x
    #|}
    #|
    #|fn double_to_string_len(x : Double) -> Int {
    #|  x.to_string().length()
    #|}
    #|
    #|fn float_array_sum() -> Float {
    #|  let xs = [0.5F, 1.5F, 2.25F]
    #|  xs[0] + xs[1] + xs[2]
    #|}
    #|
    #|fn double_array_push_sum() -> Double {
    #|  let mut xs = [1.5]
    #|  xs.push(2.25)
    #|  xs[0] + xs[1]
    #|}
    #|
    #|fn double_parse(s : String) -> Double raise {
    #|  parse_double(s)
    #|}
    #|
    #|fn byte_wrap_add() -> Byte {
    #|  b'\xFF' + b'\x02'
    #|}
    #|
    #|fn byte_wrap_mul() -> Byte {
    #|  b'\x10' * b'\x10'
    #|}
    #|
    #|fn byte_wrap_sub() -> Byte {
    #|  b'\x00' - b'\x01'
    #|}
    #|
    #|fn byte_div() -> Byte {
    #|  200 / 3
    #|}
    #|
    #|fn byte_rem() -> Byte {
    #|  200 % 30
    #|}
    #|
    #|fn byte_shl_trunc() -> Byte {
    #|  b'\xC0' << 2
    #|}
    #|
    #|fn byte_shr_logical() -> Byte {
    #|  b'\x80' >> 7
    #|}
    #|
    #|fn byte_bitwise() -> Byte {
    #|  (b'\xF0' & b'\x3C') | b'\x01'
    #|}
    #|
    #|fn byte_cmp() -> Int {
    #|  if b'\xFF' > b'\x01' && b'\x00' < b'\x01' { 1 } else { 0 }
    #|}
    #|
    #|fn byte_conv() -> Byte {
    #|  (300).to_byte()
    #|}
    #|
    #|fn byte_lit_trunc() -> Byte {
    #|  258
    #|}
    #|
    #|fn byte_char() -> Byte {
    #|  b'A'
    #|}
    #|
    #|fn byte_to_string_len() -> Int {
    #|  b'\xFF'.to_string().length()
    #|}
    #|
    #|fn byte_array_sum() -> Byte {
    #|  let xs = [b'\xC8', b'\x64', b'\x32']
    #|  xs[0] + xs[1] + xs[2]
    #|}
    #|
    #|fn byte_array_push() -> Byte {
    #|  let mut xs = [b'\x01']
    #|  xs.push(b'\x02')
    #|  xs[1]
    #|}
    #|
    #|fn byte_array_push_sum() -> Byte {
    #|  let mut xs = [b'\xC8']
    #|  xs.push(b'\x64')
    #|  xs[0] + xs[1]
    #|}
    #|
    #|fn byte_array_append() -> Byte {
    #|  let mut xs = [b'\x01']
    #|  xs.append([b'\x02', b'\x03'])
    #|  xs[2]
    #|}
    #|
    #|fn byte_match() -> Int {
    #|  let b = b'\xFF'
    #|  match b {
    #|    b'\x00' => 0
    #|    b'\xFF' => 1
    #|    _ => 2
    #|  }
    #|}
    #|
    #|fn bytes_lit_length() -> Int {
    #|  b"Hello".length()
    #|}
    #|
    #|fn bytes_lit_index() -> Byte {
    #|  b"Hello"[1]
    #|}
    #|
    #|fn bytes_make_length() -> Int {
    #|  Bytes::make(4, b'\x07').length()
    #|}
    #|
    #|fn bytes_make_index() -> Byte {
    #|  Bytes::make(3, b'\x09')[2]
    #|}
    #|
    #|fn bytes_make_negative() -> Int {
    #|  Bytes::make(-1, b'\x00').length()
    #|}
    #|
    #|fn bytes_concat_length() -> Int {
    #|  (b"ab" + b"cde").length()
    #|}
    #|
    #|fn bytes_concat_index() -> Byte {
    #|  (b"ab" + b"cde")[3]
    #|}
    #|
    #|fn bytes_from_array_length() -> Int {
    #|  Bytes::from_array([b'A', b'B', b'C']).length()
    #|}
    #|
    #|fn bytes_from_array_index() -> Byte {
    #|  Bytes::from_array([b'\x01', b'\x02'])[1]
    #|}
    #|
    #|fn bytes_to_array_length() -> Int {
    #|  b"xy".to_array().length()
    #|}
    #|
    #|fn bytes_to_array_index() -> Byte {
    #|  b"xy".to_array()[1]
    #|}
    #|
    #|fn string_to_bytes_length() -> Int {
    #|  "AB".to_bytes().length()
    #|}
    #|
    #|fn string_to_bytes_index() -> Byte {
    #|  "AB".to_bytes()[2]
    #|}
    #|
    #|fn bytes_get_some() -> Int {
    #|  match b"Hi".get(1) {
    #|    Some(v) => v.to_string().length()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn bytes_get_none() -> Int {
    #|  match b"Hi".get(5) {
    #|    Some(_) => 1
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn bytes_lit_escape_index() -> Byte {
    #|  b"\x41\x42"[1]
    #|}
    #|
    #|fn bytes_is_empty_empty() -> Bool {
    #|  b"".is_empty()
    #|}
    #|
    #|fn bytes_is_empty_nonempty() -> Bool {
    #|  b"ab".is_empty()
    #|}
    #|
    #|fn bytes_makei_length() -> Int {
    #|  Bytes::makei(4, (i : Int) => (i + 65).to_byte()).length()
    #|}
    #|
    #|fn bytes_makei_index() -> Byte {
    #|  Bytes::makei(4, (i : Int) => (i + 65).to_byte())[2]
    #|}
    #|
    #|fn bytes_makei_negative() -> Int {
    #|  Bytes::makei(-2, (i : Int) => b'X').length()
    #|}
    #|
    #|fn bytes_get_view_length() -> Int {
    #|  match b"Hello".get_view(1, 4) {
    #|    Some(v) => v.length()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn bytes_get_view_index() -> Byte {
    #|  match b"Hello".get_view(2) {
    #|    Some(v) => v[1]
    #|    None => b'?'
    #|  }
    #|}
    #|
    #|fn bytes_get_view_none() -> Int {
    #|  match b"Hi".get_view(1, 5) {
    #|    Some(_) => 1
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn bytes_get_view_is_empty() -> Bool {
    #|  match b"Hi".get_view(1, 1) {
    #|    Some(v) => v.is_empty()
    #|    None => false
    #|  }
    #|}
    #|
    #|fn bytes_subbytes_length() -> Int {
    #|  b"Hello".subbytes(1, 4).length()
    #|}
    #|
    #|fn bytes_subbytes_index() -> Byte {
    #|  b"Hello".subbytes(1, 4)[2]
    #|}
    #|
    #|fn bytes_subbytes_default_end() -> Byte {
    #|  b"Hello".subbytes(3)[1]
    #|}
    #|
    #|fn bytes_subbytes_empty() -> Int {
    #|  b"Hello".subbytes(2, 2).length()
    #|}
    #|
    #|fn bytes_iter2_collect() -> Int {
    #|  let xs = b"abc".iter2().collect()
    #|  xs[0].0 * 1000 + xs[1].0 * 100 + xs[2].0 * 10
    #|}
    #|
    #|fn bytes_iter2_count() -> Int {
    #|  b"Hello".iter2().count() * 10 + b"".iter2().count()
    #|}
    #|
    #|fn bytes_view_iter2_window() -> Int {
    #|  match b"Hello".get_view(1, 4) {
    #|    Some(v) => {
    #|      let xs = v.iter2().collect()
    #|      xs[0].0 * 1000 + xs[1].0 * 100 + xs[2].0 * 10
    #|    }
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn bytes_view_iter2_bytes() -> Byte {
    #|  match b"Hello".get_view(1, 4) {
    #|    Some(v) => v.iter2().collect()[2].1
    #|    None => b'0'
    #|  }
    #|}
    #|
    #|fn bytes_set_readback() -> Byte {
    #|  let mut bs = b"ab"
    #|  bs.set(0, b'Z')
    #|  bs[0]
    #|}
    #|
    #|fn bytes_set_keeps_other() -> Byte {
    #|  let mut bs = b"ab"
    #|  bs.set(1, b'Y')
    #|  bs[0]
    #|}
    #|
    #|fn char_ascii_code() -> Int {
    #|  'A'.to_int()
    #|}
    #|
    #|fn char_eacute_code() -> Int {
    #|  'é'.to_int()
    #|}
    #|
    #|fn char_cjk_code() -> Int {
    #|  '中'.to_int()
    #|}
    #|
    #|fn char_astral_code() -> Int {
    #|  '😀'.to_int()
    #|}
    #|
    #|fn char_escape_code() -> Int {
    #|  '\u{4E2D}'.to_int()
    #|}
    #|
    #|fn char_hex_escape_code() -> Int {
    #|  '\x41'.to_int()
    #|}
    #|
    #|fn char_to_uint() -> UInt {
    #|  'é'.to_uint()
    #|}
    #|
    #|fn char_param_code(c : Char) -> Int {
    #|  c.to_int()
    #|}
    #|
    #|fn char_param_call() -> Int {
    #|  char_param_code('B')
    #|}
    #|
    #|fn char_compare() -> Int {
    #|  if 'a' < 'b' && 'é' > 'A' && '中' > 'é' && 'A' != 'a' {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|
    #|fn char_equality() -> Int {
    #|  if 'é' == 'é' && '中' != 'A' {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|
    #|fn char_match() -> Int {
    #|  match 'é' {
    #|    'A' => 1
    #|    'é' => 2
    #|    _ => 0
    #|  }
    #|}
    #|
    #|fn char_to_string_len_ascii() -> Int {
    #|  'A'.to_string().length()
    #|}
    #|
    #|fn char_to_string_len_bmp() -> Int {
    #|  '中'.to_string().length()
    #|}
    #|
    #|fn char_to_string_len_astral() -> Int {
    #|  '😀'.to_string().length()
    #|}
    #|
    #|fn char_to_string_roundtrip() -> Int {
    #|  'é'.to_string().length()
    #|}
    #|
    #|fn char_to_string_concat_len() -> Int {
    #|  ('A'.to_string() + 'é'.to_string()).length()
    #|}
    #|
    #|fn char_to_bytes_len() -> Int {
    #|  'é'.to_string().to_bytes().length()
    #|}
    #|
    #|fn char_to_bytes_index() -> Byte {
    #|  'é'.to_string().to_bytes()[0]
    #|}
    #|
    #|fn char_to_bytes_astral_len() -> Int {
    #|  '😀'.to_string().to_bytes().length()
    #|}
    #|
    #|fn char_to_bytes_astral_first() -> Byte {
    #|  '😀'.to_string().to_bytes()[0]
    #|}
    #|
    #|fn char_to_bytes_astral_second() -> Byte {
    #|  '😀'.to_string().to_bytes()[2]
    #|}
    #|
    #|fn int_to_char_some() -> Int {
    #|  match (233).to_char() {
    #|    Some(c) => c.to_int()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn int_to_char_none() -> Int {
    #|  match (-1).to_char() {
    #|    Some(_) => 1
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn int_to_char_surrogate_none() -> Int {
    #|  match (55296).to_char() {
    #|    Some(_) => 1
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn uint_to_char() -> Int {
    #|  match 20013U.to_char() {
    #|    Some(c) => c.to_int()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn byte_to_char() -> Int {
    #|  // Core `Byte::to_char` returns a bare `Char`
    #|  // (`self.to_int().unsafe_to_char()`), not `Char?`.
    #|  b'A'.to_char().to_int()
    #|}
    #|
    #|fn char_array_sum() -> Int {
    #|  let xs = ['A', 'é']
    #|  xs[0].to_int() + xs[1].to_int()
    #|}
    #|
    #|fn char_array_push() -> Int {
    #|  let mut xs = ['A']
    #|  xs.push('é')
    #|  xs[1].to_int()
    #|}
    #|
    #|fn char_array_push_sum() -> Int {
    #|  let mut xs = ['A']
    #|  xs.push('é')
    #|  xs[0].to_int() + xs[1].to_int()
    #|}
    #|
    #|fn char_array_get_some() -> Int {
    #|  match ['A', 'é'].get(1) {
    #|    Some(c) => c.to_int()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn char_array_get_none() -> Int {
    #|  match ['A'].get(5) {
    #|    Some(_) => 1
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn char_array_contains() -> Int {
    #|  if ['A', 'é'].contains('é') {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|
    #|fn char_array_set() -> Int {
    #|  let mut xs = ['A', 'B']
    #|  xs.set(1, 'é')
    #|  xs[1].to_int()
    #|}
    #|
    #|fn array_rev_empty() -> Int {
    #|  let mut xs : Array[Int] = []
    #|  xs.rev().length()
    #|}
    #|
    #|fn array_rev_single() -> Int {
    #|  [7].rev()[0]
    #|}
    #|
    #|fn array_rev_multi() -> Int {
    #|  let r = [1, 2, 3, 4].rev()
    #|  r[0] * 100 + r[1] * 10 + r[2] + r[3] * 1000
    #|}
    #|
    #|fn array_rev_keeps_source() -> Int {
    #|  let xs = [1, 2, 3]
    #|  let _ = xs.rev()
    #|  xs[0] + xs[2]
    #|}
    #|
    #|fn array_rev_string() -> Int {
    #|  ["a", "bb", "ccc"].rev()[0].length()
    #|}
    #|
    #|fn array_rev_in_place() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  xs.rev_in_place()
    #|  xs[0] * 100 + xs[4]
    #|}
    #|
    #|fn array_rev_in_place_empty() -> Int {
    #|  let mut xs : Array[Int] = []
    #|  xs.rev_in_place()
    #|  xs.length()
    #|}
    #|
    #|fn array_rev_in_place_single() -> Int {
    #|  let mut xs = [9]
    #|  xs.rev_in_place()
    #|  xs[0]
    #|}
    #|
    #|fn array_sort_sorted() -> Int {
    #|  let mut xs = [1, 2, 3, 4]
    #|  xs.sort()
    #|  xs[0] + xs[3]
    #|}
    #|
    #|fn array_sort_descending() -> Int {
    #|  let mut xs = [5, 4, 3, 2, 1]
    #|  xs.sort()
    #|  xs[0] * 10 + xs[4]
    #|}
    #|
    #|fn array_sort_duplicates() -> Int {
    #|  let mut xs = [3, 1, 3, 2, 1]
    #|  xs.sort()
    #|  xs[0] * 100 + xs[2] * 10 + xs[4]
    #|}
    #|
    #|fn array_sort_float() -> Int {
    #|  let mut xs : Array[Float] = [3.5F, 1.25F, 2.0F]
    #|  xs.sort()
    #|  if xs[0] < xs[1] && xs[1] < xs[2] { 1 } else { 0 }
    #|}
    #|
    #|fn array_sort_double() -> Int {
    #|  let mut xs = [2.5, 0.5, 1.5]
    #|  xs.sort()
    #|  if xs[0] < xs[1] && xs[1] < xs[2] { 1 } else { 0 }
    #|}
    #|
    #|fn array_sort_uint() -> Int {
    #|  let mut xs = [4294967295U, 1U, 42U]
    #|  xs.sort()
    #|  if xs[0] == 1U && xs[1] == 42U { 1 } else { 0 }
    #|}
    #|
    #|fn array_sort_int64() -> Int64 {
    #|  let mut xs = [30L, 10L, 20L]
    #|  xs.sort()
    #|  xs[0] + xs[2]
    #|}
    #|
    #|fn array_sort_byte() -> Byte {
    #|  let mut xs = [b'\x64', b'\x01', b'\x32']
    #|  xs.sort()
    #|  xs[0] + xs[2]
    #|}
    #|
    #|fn array_sort_by_ascending() -> Int {
    #|  let mut xs = [3, 1, 2, 5, 4]
    #|  xs.sort_by((a : Int, b : Int) => a - b)
    #|  xs[0] * 100 + xs[4]
    #|}
    #|
    #|fn array_sort_by_descending() -> Int {
    #|  let mut xs = [1, 4, 2, 5, 3]
    #|  xs.sort_by((a : Int, b : Int) => b - a)
    #|  xs[0] * 10 + xs[4]
    #|}
    #|
    #|fn array_sort_by_named_cmp() -> Int {
    #|  let cmp_desc = fn(a : Int, b : Int) -> Int { b - a }
    #|  let mut xs = [3, 1, 2]
    #|  xs.sort_by(cmp_desc)
    #|  xs[0] * 10 + xs[2]
    #|}
    #|
    #|fn array_sort_by_uint_high() -> Int {
    #|  let mut xs = [4294967295U, 1U, 42U]
    #|  xs.sort_by((a : UInt, b : UInt) => if a < b { -1 } else if a > b { 1 } else { 0 })
    #|  if xs[0] == 1U && xs[2] == 4294967295U { 1 } else { 0 }
    #|}
    #|
    #|fn array_sort_by_float() -> Int {
    #|  let mut xs : Array[Float] = [3.5F, 1.25F, 2.0F]
    #|  xs.sort_by((a : Float, b : Float) => if a < b { -1 } else if a > b { 1 } else { 0 })
    #|  if xs[0] < xs[1] && xs[1] < xs[2] { 1 } else { 0 }
    #|}
    #|
    #|fn array_sort_by_empty() -> Int {
    #|  let mut xs : Array[Int] = []
    #|  xs.sort_by((a : Int, b : Int) => a - b)
    #|  xs.length()
    #|}
    #|
    #|fn array_sort_by_single() -> Int {
    #|  let mut xs = [7]
    #|  xs.sort_by((a : Int, b : Int) => a - b)
    #|  xs[0]
    #|}
    #|
    #|fn array_sort_by_duplicates() -> Int {
    #|  let mut xs = [2, 1, 2, 1, 2]
    #|  xs.sort_by((a : Int, b : Int) => a - b)
    #|  xs[0] * 100 + xs[1] * 10 + xs[4]
    #|}
    #|
    #|fn array_sort_by_capture() -> Int {
    #|  let sign = -1
    #|  let mut xs = [1, 3, 2]
    #|  xs.sort_by((a : Int, b : Int) => sign * (a - b))
    #|  xs[0] * 10 + xs[2]
    #|}
    #|
    #|fn array_sort_by_key_neg() -> Int {
    #|  let mut xs = [3, 1, 2]
    #|  xs.sort_by_key((x : Int) => -x)
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn array_sort_by_key_identity() -> Int {
    #|  let mut xs = [4, 1, 3, 2]
    #|  xs.sort_by_key((x : Int) => x)
    #|  xs[0] * 1000 + xs[1] * 100 + xs[2] * 10 + xs[3]
    #|}
    #|
    #|fn array_sort_by_key_uint16() -> Int {
    #|  let mut xs : Array[UInt16] = [65535, 1, 42]
    #|  xs.sort_by_key((x : UInt16) => x)
    #|  if xs[2] > xs[1] && xs[1] > xs[0] { 1 } else { 0 }
    #|}
    #|
    #|fn array_sort_by_key_double() -> Int {
    #|  let mut xs = [2.5, 0.5, 1.5]
    #|  xs.sort_by_key((x : Double) => x)
    #|  if xs[0] < xs[1] && xs[1] < xs[2] { 1 } else { 0 }
    #|}
    #|
    #|fn array_sort_by_key_tuple_first() -> Int {
    #|  let mut xs = [(3, "c"), (1, "a"), (2, "b")]
    #|  xs.sort_by_key((t : (Int, String)) => t.0)
    #|  xs[0].0 * 100 + xs[1].0 * 10 + xs[2].0
    #|}
    #|
    #|fn array_sort_by_key_empty() -> Int {
    #|  let mut xs : Array[Int] = []
    #|  xs.sort_by_key((x : Int) => -x)
    #|  xs.length()
    #|}
    #|
    #|fn array_sort_by_key_single() -> Int {
    #|  let mut xs = [7]
    #|  xs.sort_by_key((x : Int) => -x)
    #|  xs[0]
    #|}
    #|
    #|fn array_sort_by_key_named_key() -> Int {
    #|  let neg = fn(x : Int) -> Int { -x }
    #|  let mut xs = [1, 3, 2]
    #|  xs.sort_by_key(neg)
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn array_sort_by_key_uint_high() -> Int {
    #|  let mut xs = [4294967295U, 1U, 42U]
    #|  xs.sort_by_key((x : UInt) => x)
    #|  if xs[0] == 1U && xs[2] == 4294967295U { 1 } else { 0 }
    #|}
    #|
    #|fn array_sort_by_key_int64() -> Int64 {
    #|  let mut xs = [30L, 10L, 20L]
    #|  xs.sort_by_key((x : Int64) => x)
    #|  xs[0] + xs[2]
    #|}
    #|
    #|fn fixedarray_sort_basic() -> Int {
    #|  let mut xs : FixedArray[Int] = [5, 1, 4, 2, 3]
    #|  xs.sort()
    #|  xs[0] * 1000 + xs[1] * 100 + xs[2] * 10 + xs[3]
    #|}
    #|
    #|fn fixedarray_sort_by_desc() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 4, 2, 5, 3]
    #|  xs.sort_by((a : Int, b : Int) => b - a)
    #|  xs[0] * 100 + xs[4]
    #|}
    #|
    #|fn fixedarray_sort_by_key_neg() -> Int {
    #|  let mut xs : FixedArray[Int] = [3, 1, 2]
    #|  xs.sort_by_key((x : Int) => -x)
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn fixedarray_sort_by_key_tuple_first() -> Int {
    #|  let mut xs : FixedArray[(Int, String)] = [(2, "b"), (3, "c"), (1, "a")]
    #|  xs.sort_by_key((t : (Int, String)) => t.0)
    #|  xs[0].0 * 100 + xs[1].0 * 10 + xs[2].0
    #|}
    #|
    #|fn fixedarray_sort_empty() -> Int {
    #|  let mut xs : FixedArray[Int] = []
    #|  xs.sort()
    #|  xs.length()
    #|}
    #|
    #|fn array_contains_all_true() -> Int {
    #|  if [1, 2, 3].contains_all([3, 1]) { 1 } else { 0 }
    #|}
    #|
    #|fn array_contains_all_missing() -> Int {
    #|  if [1, 2, 3].contains_all([1, 9]) { 1 } else { 0 }
    #|}
    #|
    #|fn array_contains_all_empty_needles() -> Int {
    #|  let mut xs : Array[Int] = []
    #|  if [1, 2].contains_all(xs) { 1 } else { 0 }
    #|}
    #|
    #|fn array_contains_all_string() -> Int {
    #|  if ["aa", "bb", "cc"].contains_all(["cc", "aa"]) { 1 } else { 0 }
    #|}
    #|
    #|fn array_contains_all_duplicate_needle() -> Int {
    #|  if [1, 2].contains_all([2, 2]) { 1 } else { 0 }
    #|}
    #|
    #|fn array_concat_int() -> Int {
    #|  let c = [1, 2].concat([3, 4])
    #|  c[0] + c[1] + c[2] + c[3]
    #|}
    #|
    #|fn array_concat_with_empty_left() -> Int {
    #|  let mut xs : Array[Int] = []
    #|  let c = xs.concat([5, 6])
    #|  c[0] + c[1]
    #|}
    #|
    #|fn array_concat_with_empty_right() -> Int {
    #|  let mut xs : Array[Int] = []
    #|  let c = [7, 8].concat(xs)
    #|  c.length() * 10 + c[1]
    #|}
    #|
    #|fn array_concat_string() -> Int {
    #|  let c = ["a"].concat(["bb", "ccc"])
    #|  c[1].length() + c[2].length()
    #|}
    #|
    #|fn array_concat_keeps_sources() -> Int {
    #|  let a = [1, 2]
    #|  let b = [3]
    #|  let _ = a.concat(b)
    #|  a[1] + b[0]
    #|}
    #|
    #|fn array_copy_int() -> Int {
    #|  let xs = [4, 5, 6]
    #|  let c = xs.copy()
    #|  c[0] + c[2]
    #|}
    #|
    #|fn array_copy_empty() -> Int {
    #|  let mut xs : Array[Int] = []
    #|  xs.copy().length()
    #|}
    #|
    #|fn array_copy_independent() -> Int {
    #|  let mut xs = [1, 2, 3]
    #|  let c = xs.copy()
    #|  xs.set(0, 99)
    #|  c[0] + xs[0]
    #|}
    #|
    #|fn array_copy_string() -> Int {
    #|  let xs = ["aa", "bb"]
    #|  let c = xs.copy()
    #|  c[1].length() + xs[0].length()
    #|}
    #|
    #|fn tuple_make_sum() -> Int {
    #|  let p = (20, 22)
    #|  p.0 + p.1
    #|}
    #|
    #|fn tuple_field_mixed() -> Int {
    #|  let t = ("hello", 7)
    #|  t.0.length() * 10 + t.1
    #|}
    #|
    #|fn tuple_destructure() -> Int {
    #|  let (a, b) = (40, 2)
    #|  a + b
    #|}
    #|
    #|fn tuple_nested_destructure() -> Int {
    #|  let (Some(x), y) = (Some(10), 5)
    #|  x + y
    #|}
    #|
    #|fn tuple_swap(p : (Int, Int)) -> (Int, Int) { (p.1, p.0) }
    #|
    #|fn tuple_param_and_return() -> Int {
    #|  let q = tuple_swap((3, 4))
    #|  q.0 * 10 + q.1
    #|}
    #|
    #|fn tuple_pick(x : Option[(Int, Int)]) -> Int {
    #|  match x {
    #|    Some((a, b)) if a > b => a * 10 + b
    #|    Some((a, b)) => b * 10 + a
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn tuple_nested_option_guard() -> Int {
    #|  tuple_pick(Some((3, 1))) + tuple_pick(Some((1, 3))) + tuple_pick(None)
    #|}
    #|
    #|fn tuple_classify(x : Int) -> Int {
    #|  match x {
    #|    n if n < 0 => -1
    #|    n if n < 10 => 0
    #|    n if n < 100 => 1
    #|    _ => 2
    #|  }
    #|}
    #|
    #|fn tuple_guard_multi() -> Int {
    #|  tuple_classify(-5) + tuple_classify(5) * 10 +
    #|  tuple_classify(50) * 100 + tuple_classify(500) * 1000
    #|}
    #|
    #|fn tuple_first_of(xs : Array[(Int, Int)]) -> Int {
    #|  match xs {
    #|    [(a, b), ..] => a + b
    #|    [] => -1
    #|    _ => -2
    #|  }
    #|}
    #|
    #|fn tuple_nested_pattern() -> Int {
    #|  let mut empty : Array[(Int, Int)] = []
    #|  tuple_first_of([(3, 4), (5, 6)]) + tuple_first_of(empty) * 10 +
    #|  tuple_first_of([(7, 8)])
    #|}
    #|
    #|fn tuple_array_pattern_rest() -> Int {
    #|  match [1, 2, 3] {
    #|    [head, ..rest] => head * 100 + rest.length()
    #|    [] => -1
    #|    _ => -2
    #|  }
    #|}
    #|
    #|fn tuple_array_pattern_tail() -> Int {
    #|  match [1, 2, 3] {
    #|    [.., last] => last
    #|    _ => -1
    #|  }
    #|}
    #|
    #|fn tuple_array_pattern_fixed() -> Int {
    #|  match [7, 8] {
    #|    [a, b] => a * 10 + b
    #|    _ => -1
    #|  }
    #|}
    #|
    #|fn tuple_array_pattern_mismatch() -> Int {
    #|  match [7] {
    #|    [a, b] => a * 10 + b
    #|    _ => -1
    #|  }
    #|}
    #|
    #|struct TupleHolder {
    #|  mut p : (Int, Bool)
    #|}
    #|
    #|fn tuple_in_struct() -> Int {
    #|  let h = TupleHolder::{ p: (9, true) }
    #|  if h.p.1 { h.p.0 } else { -h.p.0 }
    #|}
    #|
    #|enum TupleWrap {
    #|  Wrapped((Int, Int))
    #|  Bare
    #|}
    #|
    #|fn tuple_in_enum() -> Int {
    #|  match Wrapped((11, 22)) {
    #|    Wrapped((a, b)) => a + b
    #|    Bare => 0
    #|  }
    #|}
    #|
    #|fn tuple_of_tuples() -> Int {
    #|  let t = ((1, 2), (3, 4))
    #|  let (x, y) = t.1
    #|  t.0.0 + t.0.1 * 10 + x * 100 + y * 1000
    #|}
    #|
    #|fn int_lnot() -> Int {
    #|  (42).lnot()
    #|}
    #|
    #|fn int_lnot_var(x : Int) -> Int {
    #|  x.lnot()
    #|}
    #|
    #|fn uint_lnot() -> UInt {
    #|  (42U).lnot()
    #|}
    #|
    #|fn int64_lnot() -> Int64 {
    #|  (42L).lnot()
    #|}
    #|
    #|fn uint64_lnot() -> UInt64 {
    #|  (42UL).lnot()
    #|}
    #|
    #|fn int16_lnot() -> Int16 {
    #|  (42).lnot()
    #|}
    #|
    #|fn uint16_lnot() -> UInt16 {
    #|  (42).lnot()
    #|}
    #|
    #|fn byte_lnot() -> Byte {
    #|  b'\x2A'.lnot()
    #|}
    #|
    #|fn int_shl_mask() -> Int {
    #|  1 << 33
    #|}
    #|
    #|fn int_shr_arith() -> Int {
    #|  -256 >> 4
    #|}
    #|
    #|fn uint_shr_mask() -> UInt {
    #|  4294967295U >> 32
    #|}
    #|
    #|fn int_bitwise() -> Int {
    #|  (12 & 10) | (5 ^ 3)
    #|}
    #|
    #|fn string_cmp_shortlex() -> Int {
    #|  if "ab" < "abc" && "abc" > "ab" && "z" < "aa" && "a" < "z" { 1 } else { 0 }
    #|}
    #|
    #|fn string_cmp_prefix() -> Int {
    #|  if "abc" <= "abc" && "abc" >= "abc" && "abc" < "abd" && "abd" > "abc" { 1 } else { 0 }
    #|}
    #|
    #|fn string_cmp_empty() -> Int {
    #|  if "" < "a" && "" <= "" && "" == "" && "" != "a" { 1 } else { 0 }
    #|}
    #|
    #|fn string_cmp_unicode() -> Int {
    #|  if "\u{D83D}\u{DE00}" < "\u{D83D}\u{DE01}" { 1 } else { 0 }
    #|}
    #|
    #|fn string_cmp_params(a : String, b : String) -> Int {
    #|  if a < b {
    #|    1
    #|  } else if a > b {
    #|    -1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|
    #|fn string_concat_empty() -> Int {
    #|  ("a" + "" + "b" + "").length()
    #|}
    #|
    #|fn string_concat_params(a : String, b : String) -> Int {
    #|  (a + b).length()
    #|}
    #|
    #|fn string_eq_unicode() -> Int {
    #|  if "\u{4E2D}" == "\u{4E2D}" && "\u{4E2D}" != "\u{4E28}" { 1 } else { 0 }
    #|}
    #|
    #|fn chain_nested() -> Int {
    #|  if 1 < 2 && 2 < 3 && 3 < 4 { 1 } else { 0 }
    #|}
    #|
    #|fn hashmap_int_get_hit() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  match m.get(2) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_int_get_miss() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  match m.get(9) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_int_upsert() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(1, 11)
    #|  m.length()
    #|}
    #|
    #|fn hashmap_int_upsert_value() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(1, 11)
    #|  match m.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_int_length() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.set(3, 30)
    #|  m.length()
    #|}
    #|
    #|fn hashmap_int_remove() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.remove(1)
    #|  m.length()
    #|}
    #|
    #|fn hashmap_int_remove_then_get() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.remove(1)
    #|  match m.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_int_contains() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  if m.contains(1) && !m.contains(2) { 1 } else { 0 }
    #|}
    #|
    #|fn hashmap_string_get() -> Int {
    #|  let mut m : HashMap[String, Int] = HashMap([])
    #|  m.set("a", 1)
    #|  m.set("b", 2)
    #|  match m.get("b") {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_string_get_miss() -> Int {
    #|  let mut m : HashMap[String, Int] = HashMap([])
    #|  m.set("a", 1)
    #|  match m.get("c") {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_string_value() -> Int {
    #|  let mut m : HashMap[String, String] = HashMap([])
    #|  m.set("k", "hello")
    #|  match m.get("k") {
    #|    Some(s) => s.length()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_string_remove() -> Int {
    #|  let mut m : HashMap[String, Int] = HashMap([])
    #|  m.set("a", 1)
    #|  m.set("b", 2)
    #|  m.remove("a")
    #|  if m.contains("b") && !m.contains("a") { 1 } else { 0 }
    #|}
    #|
    #|fn hashmap_seeded() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([(1, 10), (2, 20)])
    #|  match m.get(2) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashset_int_dedup() -> Int {
    #|  let mut s : HashSet[Int] = HashSet([])
    #|  s.insert(1)
    #|  s.insert(1)
    #|  s.insert(2)
    #|  s.length()
    #|}
    #|
    #|fn hashset_int_contains() -> Int {
    #|  let mut s : HashSet[Int] = HashSet([])
    #|  s.insert(1)
    #|  if s.contains(1) && !s.contains(2) { 1 } else { 0 }
    #|}
    #|
    #|fn hashset_int_remove() -> Int {
    #|  let mut s : HashSet[Int] = HashSet([])
    #|  s.insert(1)
    #|  s.insert(2)
    #|  s.remove(1)
    #|  if s.contains(2) && !s.contains(1) { 1 } else { 0 }
    #|}
    #|
    #|fn hashset_int_to_array() -> Int {
    #|  let mut s : HashSet[Int] = HashSet([])
    #|  s.insert(3)
    #|  s.insert(1)
    #|  s.insert(2)
    #|  s.to_array()[0] * 100 + s.to_array()[1] * 10 + s.to_array()[2]
    #|}
    #|
    #|fn hashset_string() -> Int {
    #|  let mut s : HashSet[String] = HashSet([])
    #|  s.insert("a")
    #|  s.insert("b")
    #|  s.insert("a")
    #|  s.length()
    #|}
    #|
    #|fn hashmap_clear_length() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.clear()
    #|  m.length()
    #|}
    #|
    #|fn hashmap_clear_then_get() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.clear()
    #|  match m.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_is_empty() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  let before = if m.is_empty() { 1 } else { 0 }
    #|  m.set(1, 10)
    #|  let after = if m.is_empty() { 1 } else { 0 }
    #|  before * 10 + after
    #|}
    #|
    #|fn hashset_clear_is_empty() -> Int {
    #|  let mut s : HashSet[Int] = HashSet([])
    #|  s.insert(1)
    #|  s.clear()
    #|  if s.is_empty() && s.length() == 0 { 1 } else { 0 }
    #|}
    #|
    #|fn hashmap_get_or_default_hit() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.get_or_default(1, -1)
    #|}
    #|
    #|fn hashmap_get_or_default_miss() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.get_or_default(2, -1)
    #|}
    #|
    #|fn hashmap_update_insert() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.update(1, (v : Option[Int]) => {
    #|    match v {
    #|      Some(_) => Some(-1)
    #|      None => Some(7)
    #|    }
    #|  })
    #|  match m.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_update_existing() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.update(1, (v : Option[Int]) => {
    #|    match v {
    #|      Some(x) => Some(x + 5)
    #|      None => Some(99)
    #|    }
    #|  })
    #|  match m.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_update_remove() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.update(1, (v : Option[Int]) => {
    #|    match v {
    #|      Some(_) => None
    #|      None => None
    #|    }
    #|  })
    #|  if m.length() == 1 && m.contains(2) && !m.contains(1) { 1 } else { 0 }
    #|}
    #|
    #|fn hashmap_remove_and_get() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  match m.remove_and_get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_remove_and_get_miss() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  match m.remove_and_get(9) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_copy_independent() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  let mut c = m.copy()
    #|  m.set(1, 99)
    #|  c.set(2, 88)
    #|  let m1 = match m.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  let c2 = match c.get(2) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  let c1 = match c.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  let m2 = match m.get(2) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  m1 * 1000 + c2 * 100 + c1 * 10 + m2
    #|}
    #|
    #|fn hashset_copy_independent() -> Int {
    #|  let mut s : HashSet[Int] = HashSet([])
    #|  s.insert(1)
    #|  let mut c = s.copy()
    #|  s.insert(2)
    #|  c.insert(3)
    #|  if s.length() == 2 && c.length() == 2 && s.contains(2) && !s.contains(3) &&
    #|    c.contains(3) && !c.contains(2) { 1 } else { 0 }
    #|}
    #|
    #|fn hashmap_keys_collect() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(3, 30)
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  let ks = m.keys().collect()
    #|  ks[0] * 100 + ks[1] * 10 + ks[2]
    #|}
    #|
    #|fn hashmap_values_collect() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(3, 30)
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  let vs = m.values().collect()
    #|  vs[0] / 10 * 100 + vs[1] / 10 * 10 + vs[2] / 10
    #|}
    #|
    #|fn hashmap_iter_count() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.set(3, 30)
    #|  m.iter().count()
    #|}
    #|
    #|fn hashset_iter_count() -> Int {
    #|  let mut s : HashSet[Int] = HashSet([])
    #|  s.insert(3)
    #|  s.insert(1)
    #|  s.insert(2)
    #|  s.iter().count()
    #|}
    #|
    #|fn hashmap_iter_pairs_sum() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  let total = m.iter().map((p : (Int, Int)) => p.0 + p.1).collect()
    #|  total[0] + total[1]
    #|}
    #|
    #|fn hashset_union_length() -> Int {
    #|  let mut a : HashSet[Int] = HashSet([])
    #|  a.insert(1)
    #|  a.insert(2)
    #|  a.insert(3)
    #|  let mut b : HashSet[Int] = HashSet([])
    #|  b.insert(3)
    #|  b.insert(4)
    #|  a.union(b).length()
    #|}
    #|
    #|fn hashset_union_contains() -> Int {
    #|  let mut a : HashSet[Int] = HashSet([])
    #|  a.insert(1)
    #|  a.insert(2)
    #|  let mut b : HashSet[Int] = HashSet([])
    #|  b.insert(2)
    #|  b.insert(3)
    #|  let u = a.union(b)
    #|  if u.contains(1) && u.contains(2) && u.contains(3) && !u.contains(4) { 1 } else { 0 }
    #|}
    #|
    #|fn hashset_union_keeps_operands() -> Int {
    #|  let mut a : HashSet[Int] = HashSet([])
    #|  a.insert(1)
    #|  let mut b : HashSet[Int] = HashSet([])
    #|  b.insert(2)
    #|  let u = a.union(b)
    #|  if a.length() == 1 && b.length() == 1 && u.length() == 2 { 1 } else { 0 }
    #|}
    #|
    #|fn hashset_intersection_length() -> Int {
    #|  let mut a : HashSet[Int] = HashSet([])
    #|  a.insert(1)
    #|  a.insert(2)
    #|  a.insert(3)
    #|  let mut b : HashSet[Int] = HashSet([])
    #|  b.insert(2)
    #|  b.insert(4)
    #|  a.intersection(b).length()
    #|}
    #|
    #|fn hashset_intersection_contains() -> Int {
    #|  let mut a : HashSet[Int] = HashSet([])
    #|  a.insert(1)
    #|  a.insert(2)
    #|  a.insert(3)
    #|  let mut b : HashSet[Int] = HashSet([])
    #|  b.insert(2)
    #|  b.insert(4)
    #|  let i = a.intersection(b)
    #|  if i.contains(2) && !i.contains(1) && !i.contains(4) { 1 } else { 0 }
    #|}
    #|
    #|fn hashset_difference_length() -> Int {
    #|  let mut a : HashSet[Int] = HashSet([])
    #|  a.insert(1)
    #|  a.insert(2)
    #|  a.insert(3)
    #|  let mut b : HashSet[Int] = HashSet([])
    #|  b.insert(2)
    #|  b.insert(4)
    #|  a.difference(b).length()
    #|}
    #|
    #|fn hashset_difference_contains() -> Int {
    #|  let mut a : HashSet[Int] = HashSet([])
    #|  a.insert(1)
    #|  a.insert(2)
    #|  a.insert(3)
    #|  let mut b : HashSet[Int] = HashSet([])
    #|  b.insert(2)
    #|  b.insert(4)
    #|  let d = a.difference(b)
    #|  if d.contains(1) && d.contains(3) && !d.contains(2) && !d.contains(4) { 1 } else { 0 }
    #|}
    #|
    #|fn hashset_symmetric_difference_length() -> Int {
    #|  let mut a : HashSet[Int] = HashSet([])
    #|  a.insert(1)
    #|  a.insert(2)
    #|  a.insert(3)
    #|  let mut b : HashSet[Int] = HashSet([])
    #|  b.insert(2)
    #|  b.insert(4)
    #|  a.symmetric_difference(b).length()
    #|}
    #|
    #|fn hashset_symmetric_difference_contains() -> Int {
    #|  let mut a : HashSet[Int] = HashSet([])
    #|  a.insert(1)
    #|  a.insert(2)
    #|  a.insert(3)
    #|  let mut b : HashSet[Int] = HashSet([])
    #|  b.insert(2)
    #|  b.insert(4)
    #|  let s = a.symmetric_difference(b)
    #|  if s.contains(1) && s.contains(3) && s.contains(4) && !s.contains(2) { 1 } else { 0 }
    #|}
    #|
    #|fn hashset_is_disjoint_true() -> Int {
    #|  let mut a : HashSet[Int] = HashSet([])
    #|  a.insert(1)
    #|  a.insert(2)
    #|  let mut b : HashSet[Int] = HashSet([])
    #|  b.insert(3)
    #|  b.insert(4)
    #|  if a.is_disjoint(b) { 1 } else { 0 }
    #|}
    #|
    #|fn hashset_is_disjoint_false() -> Int {
    #|  let mut a : HashSet[Int] = HashSet([])
    #|  a.insert(1)
    #|  a.insert(2)
    #|  let mut b : HashSet[Int] = HashSet([])
    #|  b.insert(2)
    #|  b.insert(4)
    #|  if a.is_disjoint(b) { 1 } else { 0 }
    #|}
    #|
    #|fn hashset_is_subset_true() -> Int {
    #|  let mut a : HashSet[Int] = HashSet([])
    #|  a.insert(1)
    #|  a.insert(2)
    #|  let mut b : HashSet[Int] = HashSet([])
    #|  b.insert(1)
    #|  b.insert(2)
    #|  b.insert(3)
    #|  if a.is_subset(b) { 1 } else { 0 }
    #|}
    #|
    #|fn hashset_is_subset_false() -> Int {
    #|  let mut a : HashSet[Int] = HashSet([])
    #|  a.insert(1)
    #|  a.insert(5)
    #|  let mut b : HashSet[Int] = HashSet([])
    #|  b.insert(1)
    #|  b.insert(2)
    #|  b.insert(3)
    #|  if a.is_subset(b) { 1 } else { 0 }
    #|}
    #|
    #|fn hashset_is_superset_true() -> Int {
    #|  let mut a : HashSet[Int] = HashSet([])
    #|  a.insert(1)
    #|  a.insert(2)
    #|  a.insert(3)
    #|  let mut b : HashSet[Int] = HashSet([])
    #|  b.insert(1)
    #|  b.insert(2)
    #|  if a.is_superset(b) { 1 } else { 0 }
    #|}
    #|
    #|fn hashset_is_superset_false() -> Int {
    #|  let mut a : HashSet[Int] = HashSet([])
    #|  a.insert(1)
    #|  let mut b : HashSet[Int] = HashSet([])
    #|  b.insert(1)
    #|  b.insert(2)
    #|  b.insert(3)
    #|  if a.is_superset(b) { 1 } else { 0 }
    #|}
    #|
    #|fn hashset_union_string() -> Int {
    #|  let mut a : HashSet[String] = HashSet([])
    #|  a.insert("a")
    #|  a.insert("b")
    #|  let mut b : HashSet[String] = HashSet([])
    #|  b.insert("b")
    #|  b.insert("c")
    #|  let u = a.union(b)
    #|  if u.length() == 3 && u.contains("a") && u.contains("b") && u.contains("c") { 1 } else { 0 }
    #|}
    #|
    #|fn hashset_difference_string() -> Int {
    #|  let mut a : HashSet[String] = HashSet([])
    #|  a.insert("a")
    #|  a.insert("b")
    #|  let mut b : HashSet[String] = HashSet([])
    #|  b.insert("b")
    #|  let d = a.difference(b)
    #|  if d.length() == 1 && d.contains("a") && !d.contains("b") { 1 } else { 0 }
    #|}
    #|
    #|fn hashmap_merge_length() -> Int {
    #|  let mut a : HashMap[Int, Int] = HashMap([])
    #|  a.set(1, 10)
    #|  a.set(2, 20)
    #|  let mut b : HashMap[Int, Int] = HashMap([])
    #|  b.set(2, 99)
    #|  b.set(3, 30)
    #|  a.merge(b).length()
    #|}
    #|
    #|fn hashmap_merge_conflict() -> Int {
    #|  let mut a : HashMap[Int, Int] = HashMap([])
    #|  a.set(1, 10)
    #|  a.set(2, 20)
    #|  let mut b : HashMap[Int, Int] = HashMap([])
    #|  b.set(2, 99)
    #|  b.set(3, 30)
    #|  let m = a.merge(b)
    #|  let v2 = match m.get(2) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  let v1 = match m.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  let v3 = match m.get(3) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  v2 * 100 + v1 * 10 + v3
    #|}
    #|
    #|fn hashmap_merge_keeps_operands() -> Int {
    #|  let mut a : HashMap[Int, Int] = HashMap([])
    #|  a.set(1, 10)
    #|  let mut b : HashMap[Int, Int] = HashMap([])
    #|  b.set(2, 20)
    #|  let m = a.merge(b)
    #|  if a.length() == 1 && b.length() == 1 && m.length() == 2 { 1 } else { 0 }
    #|}
    #|
    #|fn hashmap_merge_string() -> Int {
    #|  let mut a : HashMap[String, Int] = HashMap([])
    #|  a.set("a", 1)
    #|  let mut b : HashMap[String, Int] = HashMap([])
    #|  b.set("a", 2)
    #|  b.set("b", 3)
    #|  let m = a.merge(b)
    #|  match m.get("a") {
    #|    Some(v) => v * 10 + m.length()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_retain_value() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.set(3, 30)
    #|  m.retain((k : Int, v : Int) => v > 10)
    #|  m.length()
    #|}
    #|
    #|fn hashmap_retain_get() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.set(3, 30)
    #|  m.retain((k : Int, v : Int) => v > 10)
    #|  let a = match m.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  let b = match m.get(2) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  let c = match m.get(3) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  a * 100 + b * 10 + c
    #|}
    #|
    #|fn hashmap_retain_key() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.set(3, 30)
    #|  m.retain((k : Int, v : Int) => k % 2 == 1)
    #|  m.length()
    #|}
    #|
    #|fn hashmap_retain_string() -> Int {
    #|  let mut m : HashMap[String, Int] = HashMap([])
    #|  m.set("a", 1)
    #|  m.set("b", 2)
    #|  m.set("c", 3)
    #|  m.retain((k : String, v : Int) => v > 1)
    #|  match m.get("b") {
    #|    Some(v) => v * 10 + m.length()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashset_retain_length() -> Int {
    #|  let mut s : HashSet[Int] = HashSet([])
    #|  s.insert(1)
    #|  s.insert(2)
    #|  s.insert(3)
    #|  s.retain((x : Int) => x % 2 == 1)
    #|  s.length()
    #|}
    #|
    #|fn hashset_retain_contains() -> Int {
    #|  let mut s : HashSet[Int] = HashSet([])
    #|  s.insert(1)
    #|  s.insert(2)
    #|  s.insert(3)
    #|  s.retain((x : Int) => x % 2 == 1)
    #|  if s.contains(1) && s.contains(3) && !s.contains(2) { 1 } else { 0 }
    #|}
    #|
    #|fn hashset_retain_string() -> Int {
    #|  let mut s : HashSet[String] = HashSet([])
    #|  s.insert("a")
    #|  s.insert("bb")
    #|  s.insert("ccc")
    #|  s.retain((x : String) => x.length() > 1)
    #|  s.length()
    #|}
    #|
    #|fn hashmap_remove_two_survivors() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.set(3, 30)
    #|  m.remove(1)
    #|  let a = match m.get(2) {
    #|    Some(v) => v / 10
    #|    None => -1
    #|  }
    #|  let b = match m.get(3) {
    #|    Some(v) => v / 10
    #|    None => -1
    #|  }
    #|  m.length() * 100 + a * 10 + b
    #|}
    #|
    #|fn hashset_remove_two_survivors() -> Int {
    #|  let mut s : HashSet[Int] = HashSet([])
    #|  s.insert(1)
    #|  s.insert(2)
    #|  s.insert(3)
    #|  s.remove(1)
    #|  if s.length() == 2 && s.contains(2) && s.contains(3) && !s.contains(1) { 1 } else { 0 }
    #|}
    #|
    #|fn hashmap_get_or_init_miss() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  let mut calls = 0
    #|  let v = m.get_or_init(1, () => {
    #|    calls = calls + 1
    #|    42
    #|  })
    #|  v * 10 + calls
    #|}
    #|
    #|fn hashmap_get_or_init_hit() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  let mut calls = 0
    #|  let v = m.get_or_init(1, () => {
    #|    calls = calls + 1
    #|    99
    #|  })
    #|  v * 10 + calls
    #|}
    #|
    #|fn hashmap_get_or_init_stores() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  let _ = m.get_or_init(2, () => 20)
    #|  match m.get(2) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_get_or_init_string() -> Int {
    #|  let mut m : HashMap[String, Int] = HashMap([])
    #|  let a = m.get_or_init("a", () => 1)
    #|  let b = m.get_or_init("a", () => 2)
    #|  a * 10 + b
    #|}
    #|
    #|fn hashmap_update_or_default_insert() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.update_or_default(1, 5, (x : Int) => x + 100)
    #|  match m.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_update_or_default_update() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.update_or_default(1, 5, (x : Int) => x + 100)
    #|  match m.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_update_or_default_twice() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.update_or_default(1, 1, (x : Int) => x + 1)
    #|  m.update_or_default(1, 1, (x : Int) => x + 1)
    #|  m.update_or_default(2, 1, (x : Int) => x + 1)
    #|  let a = match m.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  let b = match m.get(2) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  a * 10 + b
    #|}
    #|
    #|fn hashmap_update_or_default_string() -> Int {
    #|  let mut m : HashMap[String, Int] = HashMap([])
    #|  m.update_or_default("a", 1, (x : Int) => x + 1)
    #|  m.update_or_default("a", 1, (x : Int) => x + 1)
    #|  match m.get("a") {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_each_count() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.set(3, 30)
    #|  let mut seen = 0
    #|  m.each((k : Int, v : Int) => {
    #|    seen = seen + k + v
    #|  })
    #|  seen
    #|}
    #|
    #|fn hashmap_each_empty() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  let mut seen = 0
    #|  m.each((k : Int, v : Int) => {
    #|    seen = seen + 1
    #|  })
    #|  seen
    #|}
    #|
    #|fn hashmap_each_string() -> Int {
    #|  let mut m : HashMap[String, Int] = HashMap([])
    #|  m.set("a", 1)
    #|  m.set("bb", 2)
    #|  let mut total = 0
    #|  m.each((k : String, v : Int) => {
    #|    total = total + k.length() * 10 + v
    #|  })
    #|  total
    #|}
    #|
    #|fn hashmap_filter_value() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.set(3, 30)
    #|  let f = m.filter((k : Int, v : Int) => v > 10)
    #|  f.length()
    #|}
    #|
    #|fn hashmap_filter_keeps_source() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.set(3, 30)
    #|  let f = m.filter((k : Int, v : Int) => v > 10)
    #|  if m.length() == 3 && f.length() == 2 { 1 } else { 0 }
    #|}
    #|
    #|fn hashmap_filter_get() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.set(3, 30)
    #|  let f = m.filter((k : Int, v : Int) => v % 20 == 0)
    #|  let a = match f.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  let b = match f.get(2) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  a * 10 + b
    #|}
    #|
    #|fn hashmap_filter_key() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.set(3, 30)
    #|  m.filter((k : Int, v : Int) => k % 2 == 1).length()
    #|}
    #|
    #|fn hashmap_filter_none() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.filter((k : Int, v : Int) => v > 100).length()
    #|}
    #|
    #|fn hashmap_filter_string() -> Int {
    #|  let mut m : HashMap[String, Int] = HashMap([])
    #|  m.set("a", 1)
    #|  m.set("b", 2)
    #|  m.set("c", 3)
    #|  let f = m.filter((k : String, v : Int) => v > 1)
    #|  match f.get("b") {
    #|    Some(v) => v * 10 + f.length()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn hashmap_to_array_length() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.set(3, 30)
    #|  m.to_array().length()
    #|}
    #|
    #|fn hashmap_to_array_order() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 10)
    #|  m.set(2, 20)
    #|  m.set(3, 30)
    #|  let arr = m.to_array()
    #|  arr[0].0 * 1000 + arr[0].1 * 100 + arr[1].0 * 10 + arr[2].1
    #|}
    #|
    #|fn hashmap_to_array_string() -> Int {
    #|  let mut m : HashMap[String, Int] = HashMap([])
    #|  m.set("a", 1)
    #|  m.set("b", 2)
    #|  let arr = m.to_array()
    #|  arr[0].0.length() * 100 + arr[1].1
    #|}
    #|
    #|fn hashmap_to_array_empty() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap([])
    #|  m.to_array().length()
    #|}
    #|
    #|fn hashmap_from_iter_array() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap::from_iter([(1, 10), (2, 20)].iter())
    #|  m.length() * 100 + (match m.get(2) {
    #|    Some(v) => v
    #|    None => -1
    #|  })
    #|}
    #|
    #|fn hashmap_from_iter_range() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap::from_iter((1..<4).map((x : Int) => (x, x * 10)))
    #|  m.length() * 100 + (match m.get(3) {
    #|    Some(v) => v
    #|    None => -1
    #|  })
    #|}
    #|
    #|fn hashmap_from_iter_dup() -> Int {
    #|  let mut m : HashMap[Int, Int] = HashMap::from_iter([(1, 10), (1, 99), (2, 20)].iter())
    #|  m.length() * 100 + (match m.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  })
    #|}
    #|
    #|fn hashmap_from_iter_string() -> Int {
    #|  let mut m : HashMap[String, Int] = HashMap::from_iter([("a", 1), ("b", 2)].iter())
    #|  m.length() * 10 + (match m.get("b") {
    #|    Some(v) => v
    #|    None => -1
    #|  })
    #|}
    #|
    #|fn hashmap_from_iter_empty() -> Int {
    #|  let mut empty : Array[Int] = []
    #|  let mut m : HashMap[Int, Int] = HashMap::from_iter(empty.iter().map((x : Int) => (x, x)))
    #|  m.length()
    #|}
    #|
    #|fn hashmap_from_iter_iter_roundtrip() -> Int {
    #|  let mut src : HashMap[Int, Int] = HashMap([])
    #|  src.set(1, 10)
    #|  src.set(2, 20)
    #|  src.set(3, 30)
    #|  let mut m : HashMap[Int, Int] = HashMap::from_iter(src.iter())
    #|  let a = match m.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  let b = match m.get(2) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  let c = match m.get(3) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  a + b + c
    #|}
    #|
    #|fn hashmap_to_array_roundtrip() -> Int {
    #|  let mut src : HashMap[Int, Int] = HashMap([])
    #|  src.set(1, 10)
    #|  src.set(2, 20)
    #|  let arr = src.to_array()
    #|  let mut m : HashMap[Int, Int] = HashMap::from_iter(arr.iter())
    #|  m.length() * 100 + (match m.get(2) {
    #|    Some(v) => v
    #|    None => -1
    #|  })
    #|}
    #|
    #|fn iter_map_collect() -> Int {
    #|  let xs = [1, 2, 3, 4]
    #|  let doubled = xs.iter().map((x : Int) => x * 2).collect()
    #|  doubled[0] * 1000 + doubled[1] * 100 + doubled[2] * 10 + doubled[3]
    #|}
    #|
    #|fn iter_filter_length() -> Int {
    #|  let xs = [1, 2, 3, 4, 5, 6]
    #|  xs.iter().filter((x : Int) => x % 2 == 0).length()
    #|}
    #|
    #|fn iter_range_collect() -> Int {
    #|  let xs = (0..<5).collect()
    #|  xs[0] * 1000 + xs[1] * 100 + xs[2] * 10 + xs[3] * 1
    #|}
    #|
    #|fn iter_chain_map_filter() -> Int {
    #|  let xs = [1, 2, 3, 4, 5, 6]
    #|  let kept = xs.iter()
    #|    .map((x : Int) => x * 10)
    #|    .filter((x : Int) => x >= 30)
    #|    .collect()
    #|  kept[0] * 1000 + kept[1] * 100 + kept[2] * 10 + kept[3]
    #|}
    #|
    #|fn iter_range_inclusive_collect() -> Int {
    #|  let xs = (2..=5).collect()
    #|  xs[0] * 1000 + xs[1] * 100 + xs[2] * 10 + xs[3]
    #|}
    #|
    #|fn iter_range_reverse_collect() -> Int {
    #|  let xs = (5>..1).collect()
    #|  xs[0] * 1000 + xs[1] * 100 + xs[2] * 10 + xs[3]
    #|}
    #|
    #|fn iter_empty_collect() -> Int {
    #|  let mut empty : Array[Int] = []
    #|  let xs = empty.iter().collect()
    #|  xs.length()
    #|}
    #|
    #|fn iter_take_collect() -> Int {
    #|  let xs = [1, 2, 3, 4, 5].iter().take(3).collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn iter_take_over_length() -> Int {
    #|  let xs = [1, 2].iter().take(10).collect()
    #|  xs.length()
    #|}
    #|
    #|fn iter_take_zero() -> Int {
    #|  let xs = [1, 2, 3].iter().take(0).collect()
    #|  xs.length()
    #|}
    #|
    #|fn iter_drop_collect() -> Int {
    #|  let xs = [1, 2, 3, 4, 5].iter().drop(2).collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn iter_drop_over_length() -> Int {
    #|  let xs = [1, 2].iter().drop(10).collect()
    #|  xs.length()
    #|}
    #|
    #|fn iter_drop_zero() -> Int {
    #|  let xs = [1, 2, 3].iter().drop(0).collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn iter_zip_shorter() -> Int {
    #|  let pairs = [1, 2, 3].iter().zip([10, 20].iter()).collect()
    #|  pairs[0].0 * 1000 + pairs[0].1 * 100 + pairs[1].0 * 10 + pairs[1].1
    #|}
    #|
    #|fn iter_zip_length() -> Int {
    #|  let pairs = [1, 2, 3].iter().zip([10, 20].iter()).collect()
    #|  pairs.length()
    #|}
    #|
    #|fn iter_zip_range_string() -> Int {
    #|  let pairs = (0..<3).zip(["a", "bb", "ccc"].iter()).collect()
    #|  pairs[0].1.length() + pairs[1].1.length() + pairs[2].1.length()
    #|}
    #|
    #|fn iter_concat_collect() -> Int {
    #|  let xs = [1, 2].iter().concat([3, 4].iter()).collect()
    #|  xs[0] * 1000 + xs[1] * 100 + xs[2] * 10 + xs[3]
    #|}
    #|
    #|fn iter_concat_empty_first() -> Int {
    #|  let mut empty : Array[Int] = []
    #|  let xs = empty.iter().concat([5, 6].iter()).collect()
    #|  xs[0] * 10 + xs[1]
    #|}
    #|
    #|fn iter_concat_empty_second() -> Int {
    #|  let mut empty : Array[Int] = []
    #|  let xs = [5, 6].iter().concat(empty.iter()).collect()
    #|  xs[0] * 10 + xs[1]
    #|}
    #|
    #|fn iter_find_first_hit() -> Int {
    #|  match [1, 2, 3, 4].iter().find_first((x : Int) => x > 2) {
    #|    Some(v) => v
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn iter_find_first_miss() -> Int {
    #|  match [1, 2, 3].iter().find_first((x : Int) => x > 10) {
    #|    Some(v) => v
    #|    None => 0
    #|  }
    #|}
    #|
    #|fn iter_any_true() -> Int {
    #|  if [1, 2, 3].iter().any((x : Int) => x == 2) { 1 } else { 0 }
    #|}
    #|
    #|fn iter_any_false() -> Int {
    #|  if [1, 2, 3].iter().any((x : Int) => x == 9) { 1 } else { 0 }
    #|}
    #|
    #|fn iter_any_short_circuit() -> Int {
    #|  let mut seen = 0
    #|  let hit = [1, 2, 3, 4].iter().any((x : Int) => {
    #|    seen = seen + 1
    #|    x == 2
    #|  })
    #|  if hit { seen * 10 + 1 } else { seen * 10 }
    #|}
    #|
    #|fn iter_all_true() -> Int {
    #|  if [2, 4, 6].iter().all((x : Int) => x % 2 == 0) { 1 } else { 0 }
    #|}
    #|
    #|fn iter_all_short_circuit() -> Int {
    #|  let mut seen = 0
    #|  let ok = [2, 4, 5, 6].iter().all((x : Int) => {
    #|    seen = seen + 1
    #|    x % 2 == 0
    #|  })
    #|  if ok { seen * 10 + 1 } else { seen * 10 }
    #|}
    #|
    #|fn iter_fold_sum() -> Int {
    #|  [1, 2, 3, 4].iter().fold(init=0, (acc : Int, x : Int) => acc + x)
    #|}
    #|
    #|fn iter_fold_empty_init() -> Int {
    #|  let mut empty : Array[Int] = []
    #|  empty.iter().fold(init=42, (acc : Int, x : Int) => acc + x)
    #|}
    #|
    #|fn iter_fold_product() -> Int {
    #|  [2, 3, 4].iter().fold(init=1, (acc : Int, x : Int) => acc * x)
    #|}
    #|
    #|fn iter_fold_string_concat() -> Int {
    #|  ["a", "bb"].iter().fold(init="", (acc : String, s : String) => acc + s).length()
    #|}
    #|
    #|fn iter_take_map_chain() -> Int {
    #|  let xs = [1, 2, 3, 4, 5].iter().take(3).map((x : Int) => x * 10).collect()
    #|  xs[0] * 1000 + xs[1] * 100 + xs[2]
    #|}
    #|
    #|fn iter_drop_filter_chain() -> Int {
    #|  let xs = [1, 2, 3, 4, 5, 6].iter().drop(2).filter((x : Int) => x % 2 == 0).collect()
    #|  xs[0] * 10 + xs[1]
    #|}
    #|
    #|fn iter_zip_take_chain() -> Int {
    #|  let pairs = [1, 2, 3].iter().zip([10, 20, 30].iter()).take(2).collect()
    #|  pairs[0].0 * 1000 + pairs[0].1 * 100 + pairs[1].0 * 10 + pairs[1].1
    #|}
    #|
    #|fn string_iter_ascii_collect() -> Int {
    #|  let xs = "abc".iter().collect()
    #|  xs[0].to_int() * 10000 + xs[1].to_int() * 100 + xs[2].to_int()
    #|}
    #|
    #|fn string_iter_count_multibyte() -> Int {
    #|  // 'é' and '中' are single BMP code units; the count is the
    #|  // code-point count, not the UTF-16 length (4 units here).
    #|  "aé中b".iter().count()
    #|}
    #|
    #|fn string_iter_emoji_count() -> Int {
    #|  // U+1F600 is one surrogate pair (two UTF-16 units) but one
    #|  // Char, so "a😀b" iterates three characters.
    #|  "a😀b".iter().count()
    #|}
    #|
    #|fn string_iter_emoji_codepoint() -> Int {
    #|  let xs = "😀".iter().collect()
    #|  xs.length() * 1000000 + xs[0].to_int()
    #|}
    #|
    #|fn string_iter_multibyte_codepoints() -> Int {
    #|  // 'é' = U+00E9 = 233, '中' = U+4E2D = 20013.
    #|  let xs = "é中".iter().collect()
    #|  xs[0].to_int() * 100000 + xs[1].to_int()
    #|}
    #|
    #|fn string_iter_filter() -> Int {
    #|  let xs = "a1b2c3".iter().filter((c : Char) => c.to_int() < 58).collect()
    #|  xs.length() * 1000000 + xs[0].to_int() * 10000 + xs[1].to_int() * 100 + xs[2].to_int()
    #|}
    #|
    #|fn string_iter_map_ints() -> Int {
    #|  let xs = "ab".iter().map((c : Char) => c.to_int() * 2).collect()
    #|  xs[0] * 100 + xs[1]
    #|}
    #|
    #|fn string_iter_take() -> Int {
    #|  let xs = "😀ab".iter().take(2).collect()
    #|  xs.length() * 1000000 + xs[0].to_int() * 100 + xs[1].to_int()
    #|}
    #|
    #|fn string_iter_drop() -> Int {
    #|  let xs = "é😀x".iter().drop(1).collect()
    #|  xs.length() * 1000000 + xs[0].to_int() * 100 + xs[1].to_int()
    #|}
    #|
    #|fn string_iter_fold() -> Int {
    #|  "abc".iter().fold(init=0, (acc : Int, c : Char) => acc + c.to_int())
    #|}
    #|
    #|fn string_iter_find_first() -> Int {
    #|  match "abé".iter().find_first((c : Char) => c.to_int() > 200) {
    #|    Some(c) => c.to_int()
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn string_iter_empty() -> Int {
    #|  "".iter().collect().length()
    #|}
    #|
    #|fn string_iter_let_mut() -> Int {
    #|  let mut s = "ab"
    #|  s.iter().collect().length()
    #|}
    #|
    #|fn string_iter_concat() -> Int {
    #|  let xs = "ab".iter().concat("c😀".iter()).collect()
    #|  xs.length() * 1000000 + xs[0].to_int() * 10000 + xs[1].to_int() * 100 + xs[2].to_int()
    #|}
    #|
    #|fn iter_take_while_collect() -> Int {
    #|  let xs = [1, 2, 3, 4, 5].iter().take_while((x : Int) => x < 4).collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn iter_take_while_all() -> Int {
    #|  [1, 2, 3].iter().take_while((x : Int) => x < 10).count()
    #|}
    #|
    #|fn iter_take_while_none() -> Int {
    #|  [5, 6, 7].iter().take_while((x : Int) => x < 4).count()
    #|}
    #|
    #|fn iter_drop_while_collect() -> Int {
    #|  let xs = [1, 2, 3, 4, 5].iter().drop_while((x : Int) => x < 3).collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn iter_drop_while_all() -> Int {
    #|  [1, 2, 3].iter().drop_while((x : Int) => x < 10).count()
    #|}
    #|
    #|fn iter_drop_while_none() -> Int {
    #|  let xs = [5, 6, 7].iter().drop_while((x : Int) => x < 4).collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn iter_filter_map_collect() -> Int {
    #|  let f = fn(x : Int) -> Option[Int] { if x % 2 == 0 { Some(x * 10) } else { None } }
    #|  let xs = [1, 2, 3, 4, 5, 6].iter().filter_map(f).collect()
    #|  xs[0] * 1000 + xs[1] * 100 + xs[2]
    #|}
    #|
    #|fn iter_filter_map_empty() -> Int {
    #|  let f = fn(x : Int) -> Option[Int] { None }
    #|  [1, 2, 3].iter().filter_map(f).count()
    #|}
    #|
    #|fn iter_flat_map_pairs() -> Int {
    #|  let xs = [1, 2, 3].iter().flat_map((x : Int) => [x, x * 10].iter()).collect()
    #|  xs[0] * 100000 + xs[1] * 10000 + xs[2] * 1000 + xs[3] * 100 + xs[4] * 10 + xs[5]
    #|}
    #|
    #|fn iter_flat_map_ranges() -> Int {
    #|  let xs = [2, 3].iter().flat_map((x : Int) => (0..<x)).collect()
    #|  xs.length() * 1000 + xs[0] * 100 + xs[1] * 10 + xs[2] * 1
    #|}
    #|
    #|fn iter_flat_map_empty_inner() -> Int {
    #|  let xs = [1, 2, 3].iter().flat_map((x : Int) => (0..<(x % 2)).map((y : Int) => 9)).collect()
    #|  xs.length() * 100 + xs[0]
    #|}
    #|
    #|fn iter_int64_range_collect() -> Int {
    #|  let xs = (1L..<5L).collect()
    #|  let mut total : Int64 = 0L
    #|  for v in xs {
    #|    total = total + v
    #|  }
    #|  xs.length() * 1000 + xs[0].to_string().length() * 100 + total.to_string().length()
    #|}
    #|
    #|fn iter_int64_range_inclusive() -> Int {
    #|  let xs = (10L..=12L).collect()
    #|  xs.length() * 1000 + xs[2].to_string().length()
    #|}
    #|
    #|fn iter_int64_range_reverse() -> Int {
    #|  let xs = (5L>..1L).collect()
    #|  xs.length() * 1000 + xs[0].to_string().length() + xs[3].to_string().length()
    #|}
    #|
    #|fn iter_map_while_collect() -> Int {
    #|  let f = fn(x : Int) -> Option[Int] { if x != 4 { Some(x) } else { None } }
    #|  let xs = [1, 2, 3, 4, 5].iter().map_while(f).collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn iter_map_while_none_first() -> Int {
    #|  let f = fn(x : Int) -> Option[Int] { if x != 4 { Some(x) } else { None } }
    #|  [4, 5, 6].iter().map_while(f).count()
    #|}
    #|
    #|fn iter_map_while_all() -> Int {
    #|  let f = fn(x : Int) -> Option[Int] { Some(x * 10) }
    #|  let xs = [1, 2, 3].iter().map_while(f).collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn iter_map_while_map_chain() -> Int {
    #|  let f = fn(x : Int) -> Option[Int] { if x < 4 { Some(x) } else { None } }
    #|  let xs = [1, 2, 3, 4, 5].iter().map_while(f).map((x : Int) => x * 10).collect()
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn iter_map_while_take_while_chain() -> Int {
    #|  let f = fn(x : Int) -> Option[Int] { if x != 3 { Some(x * 2) } else { None } }
    #|  let xs = [1, 2, 3, 4, 5].iter().take_while((x : Int) => x < 5).map_while(f).collect()
    #|  xs[0] * 10 + xs[1]
    #|}
    #|
    #|fn iter_map_while_fold() -> Int {
    #|  let f = fn(x : Int) -> Option[Int] { if x <= 3 { Some(x) } else { None } }
    #|  [1, 2, 3, 4, 5].iter().map_while(f).fold(init=0, (acc : Int, x : Int) => acc + x)
    #|}
    #|
    #|fn iter_map_while_find_first() -> Int {
    #|  let f = fn(x : Int) -> Option[Int] { if x != 4 { Some(x) } else { None } }
    #|  match [1, 2, 3, 4, 5].iter().map_while(f).find_first((x : Int) => x % 2 == 0) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn iter_map_while_string() -> Int {
    #|  let f = fn(s : String) -> Option[String] { if s.length() < 3 { Some(s) } else { None } }
    #|  let xs = ["a", "bb", "ccc", "dd"].iter().map_while(f).collect()
    #|  xs[0].length() * 100 + xs[1].length()
    #|}
    #|
    #|fn fixedarray_int_literal() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3]
    #|  xs[1] = 20
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn fixedarray_string_length() -> Int {
    #|  let mut xs : FixedArray[String] = ["aa", "bb", "cc"]
    #|  xs.length()
    #|}
    #|
    #|fn fixedarray_make() -> Int {
    #|  let mut xs : FixedArray[Int] = FixedArray::make(4, 7)
    #|  xs[0] * 1000 + xs[1] * 100 + xs[2] * 10 + xs[3]
    #|}
    #|
    #|fn fixedarray_makei() -> Int {
    #|  let mut xs : FixedArray[Int] = FixedArray::makei(4, fn(i : Int) -> Int { i * i })
    #|  xs[0] * 1000 + xs[1] * 100 + xs[2] * 10 + xs[3]
    #|}
    #|
    #|fn fixedarray_make_empty() -> Int {
    #|  let mut xs : FixedArray[Int] = FixedArray::make(0, 7)
    #|  xs.length()
    #|}
    #|
    #|fn fixedarray_from_array() -> Int {
    #|  let mut xs : FixedArray[Int] = FixedArray::from_array([10, 20, 30])
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn fixedarray_from_view() -> Int {
    #|  let v = [1, 2, 3, 4, 5][1:4]
    #|  let mut xs : FixedArray[Int] = FixedArray::from_array(v)
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn fixedarray_from_fixed_array() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3]
    #|  let mut ys : Array[Int] = Array::from_fixed_array(xs)
    #|  ys[0] * 100 + ys[1] * 10 + ys[2]
    #|}
    #|
    #|fn fixedarray_get() -> Int {
    #|  let mut xs : FixedArray[Int] = [4, 5, 6]
    #|  match xs.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn fixedarray_get_none() -> Int {
    #|  let mut xs : FixedArray[Int] = [4, 5, 6]
    #|  match xs.get(9) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|
    #|fn fixedarray_contains() -> Int {
    #|  let mut xs : FixedArray[String] = ["aa", "bb"]
    #|  if xs.contains("bb") { 1 } else { 0 }
    #|}
    #|
    #|fn fixedarray_is_empty() -> Int {
    #|  let mut xs : FixedArray[Int] = []
    #|  if xs.is_empty() { 1 } else { 0 }
    #|}
    #|
    #|fn fixedarray_view() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3, 4]
    #|  let v = xs[1:3]
    #|  v[0] * 10 + v[1]
    #|}
    #|
    #|fn fixedarray_set() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3]
    #|  xs.set(2, 30)
    #|  xs[0] * 100 + xs[1] * 10 + xs[2]
    #|}
    #|
    #|fn fixedarray_iter2_collect() -> Int {
    #|  let mut xs : FixedArray[Int] = [10, 20, 30]
    #|  let ys = xs.iter2().collect()
    #|  ys[0].0 * 1000 + ys[1].0 * 100 + ys[2].0 * 10 + ys[2].1
    #|}
    #|
    #|fn fixedarray_iter2_map() -> Int {
    #|  let mut xs : FixedArray[Int] = [10, 20, 30, 40]
    #|  xs.iter2().map((p : (Int, Int)) => p.0 + p.1).collect()[3]
    #|}
    #|
    #|fn fixedarray_iter2_empty() -> Int {
    #|  let mut xs : FixedArray[Int] = []
    #|  xs.iter2().count()
    #|}
    #|
    #|fn block_break_skip() -> Int {
    #|  let mut x = 0
    #|  outer~: {
    #|    x = 1
    #|    if true {
    #|      break outer~
    #|    }
    #|    x = 2
    #|  }
    #|  x
    #|}
    #|
    #|fn block_break_mut() -> Int {
    #|  let mut x = 0
    #|  outer~: {
    #|    let mut y = 10
    #|    y = y + 5
    #|    if true {
    #|      x = y
    #|      break outer~
    #|    }
    #|    x = 99
    #|  }
    #|  x
    #|}
    #|
    #|fn nested_block_break() -> Int {
    #|  let mut x = 0
    #|  outer~: {
    #|    x = 1
    #|    inner~: {
    #|      break outer~
    #|      x = 2
    #|    }
    #|    x = 3
    #|  }
    #|  x
    #|}
    #|
    #|fn loop_block_break(n : Int) -> Int {
    #|  let mut total = 0
    #|  let mut i = 0
    #|  while i < n {
    #|    i = i + 1
    #|    blk~: {
    #|      if i == 2 {
    #|        break blk~
    #|      }
    #|      total = total + 10
    #|    }
    #|  }
    #|  total
    #|}
    #|
    #|fn block_continue_loop(n : Int) -> Int {
    #|  let mut x = 0
    #|  let mut y = 0
    #|  outer~: while x < n {
    #|    x = x + 1
    #|    blk~: {
    #|      if x == 2 {
    #|        continue outer~
    #|      }
    #|      y = y + 10
    #|    }
    #|  }
    #|  y
    #|}
    #|
    #|fn grade(x : Int) -> Int {
    #|  match x {
    #|    _..<0 => 1
    #|    0..<=59 => 2
    #|    60..<80 => 3
    #|    80..<=100 => 4
    #|    _ => 5
    #|  }
    #|}
    #|
    #|fn rev_range(x : Int) -> Int {
    #|  match x {
    #|    20>=..10 => 1
    #|    20>..10 => 2
    #|    _ => 3
    #|  }
    #|}
    #|
    #|fn oddish(x : Int) -> Int {
    #|  match x {
    #|    1 | 3 | 5 => 10
    #|    2 | 4 => 20
    #|    _ => 30
    #|  }
    #|}
    #|
    #|fn or_range(x : Int) -> Int {
    #|  match x {
    #|    1..<5 | 10..<15 => 1
    #|    _ => 2
    #|  }
    #|}
    #|
    #|fn range64(x : Int64) -> Int {
    #|  match x {
    #|    0L..<10L => 1
    #|    10L..<=20L => 2
    #|    _ => 3
    #|  }
    #|}
    #|
    #|fn greet(s : String) -> Int {
    #|  match s {
    #|    "hello" => 1
    #|    "bye" | "goodbye" => 2
    #|    _ => 3
    #|  }
    #|}
    #|
    #|fn float_grade(x : Float) -> Int {
    #|  match x {
    #|    _..<0.0F => 1
    #|    0.0F..<=1.0F => 2
    #|    1.0F..<2.0F => 3
    #|    2.0F..<=3.0F => 4
    #|    _ => 5
    #|  }
    #|}
    #|
    #|fn float_nan_grade() -> Int {
    #|  match 0.0F / 0.0F {
    #|    0.0F..<=1.0F => 1
    #|    _ => 2
    #|  }
    #|}
    #|
    #|fn double_grade(x : Double) -> Int {
    #|  match x {
    #|    _..<0.0 => 1
    #|    0.0..<=1.0 => 2
    #|    1.0..<2.0 => 3
    #|    _ => 4
    #|  }
    #|}
    #|
    #|fn float_literal(x : Float) -> Int {
    #|  match x {
    #|    1.5F => 1
    #|    _ => 0
    #|  }
    #|}
    #|
    #|fn double_literal(x : Double) -> Int {
    #|  match x {
    #|    1.5 => 1
    #|    _ => 0
    #|  }
    #|}
    #|
    #|fn bytes_tag(b : Bytes) -> Int {
    #|  match b {
    #|    b"hello" => 1
    #|    b"hell" => 2
    #|    b"" => 3
    #|    other => other.to_array().length()
    #|  }
    #|}
    #|
    #|fn bytes_tag_hello() -> Int {
    #|  bytes_tag(b"hello")
    #|}
    #|
    #|fn bytes_tag_hell() -> Int {
    #|  bytes_tag(b"hell")
    #|}
    #|
    #|fn bytes_tag_empty() -> Int {
    #|  bytes_tag(b"")
    #|}
    #|
    #|fn bytes_tag_prefix() -> Int {
    #|  bytes_tag(b"hellx")
    #|}
    #|
    #|fn bytes_tag_longer() -> Int {
    #|  bytes_tag(b"helloo")
    #|}
    #|
    #|fn bytes_tag_other() -> Int {
    #|  bytes_tag(b"abc")
    #|}
    #|
    #|fn valued_block_two(c : Bool, d : Bool) -> Int {
    #|  blk~: {
    #|    if c {
    #|      break blk~ 1
    #|    }
    #|    if d {
    #|      break blk~ 2
    #|    }
    #|    3
    #|  }
    #|}
    #|
    #|fn valued_block_mixed(c : Bool) -> Int {
    #|  let mut total = 0
    #|  let v = blk~: {
    #|    if c {
    #|      break blk~ 10
    #|    }
    #|    total = 5
    #|    20
    #|  }
    #|  v + total
    #|}
    #|
    #|fn valued_block_string(c : Bool) -> Int {
    #|  let s = blk~: {
    #|    if c {
    #|      break blk~ "hello"
    #|    }
    #|    "hi"
    #|  }
    #|  s.length()
    #|}
    #|
    #|fn valued_block_array(c : Bool) -> Int {
    #|  let xs = blk~: {
    #|    if c {
    #|      break blk~ [1, 2, 3]
    #|    }
    #|    [4]
    #|  }
    #|  xs.length()
    #|}
    #|
    #|fn while_valued(n : Int) -> Int {
    #|  let mut i = 0
    #|  while i < n {
    #|    i = i + 1
    #|    if i == 3 {
    #|      break i * 10
    #|    }
    #|  } nobreak {
    #|    -1
    #|  }
    #|}
    #|
    #|fn for_valued(n : Int) -> Int {
    #|  for i = 0; i < n; i = i + 1 {
    #|    if i == 2 {
    #|      break i * 100
    #|    }
    #|  } nobreak {
    #|    999
    #|  }
    #|}
    #|
    #|fn range_valued(n : Int) -> Int {
    #|  for i in 0..<n {
    #|    if i == 2 {
    #|      break i * 10
    #|    }
    #|  } nobreak {
    #|    -1
    #|  }
    #|}
    #|
    #|fn array_valued(xs : Array[Int]) -> Int {
    #|  for x in xs {
    #|    if x == 2 {
    #|      break x * 10
    #|    }
    #|  } nobreak {
    #|    -1
    #|  }
    #|}
    #|
    #|fn while_valued_string(n : Int) -> Int {
    #|  let mut i = 0
    #|  let s = while i < n {
    #|    i = i + 1
    #|    if i == 2 {
    #|      break "found"
    #|    }
    #|  } nobreak {
    #|    "none"
    #|  }
    #|  s.length()
    #|}
    #|// `raise` / `try` acceptance: `parse_*` failures are caught by
    #|// the innermost `try` and fall back to a default; a
    #|// `raise`-declared helper propagates through the global raise
    #|// channel to the nearest `try` call site. Hand-computed
    #|// expectations live in c/expected.txt.
    #|fn parse_int_or(s : String, dflt : Int) -> Int {
    #|  try parse_int(s) catch {
    #|    _ => dflt
    #|  }
    #|}
    #|fn parse_int_or_msg(s : String, dflt : Int) -> Int {
    #|  try parse_int(s) catch {
    #|    msg => msg.length() + dflt
    #|  }
    #|}
    #|fn parse_int64_or(s : String) -> Int64 {
    #|  try parse_int64(s) catch {
    #|    _ => -1L
    #|  }
    #|}
    #|fn parse_uint_or(s : String) -> UInt {
    #|  try parse_uint(s) catch {
    #|    _ => 99U
    #|  }
    #|}
    #|fn parse_double_or(s : String) -> Double {
    #|  try parse_double(s) catch {
    #|    _ => -1.0
    #|  }
    #|}
    #|fn maybe_fail(x : Int) -> Int raise {
    #|  if x == 0 {
    #|    raise Failure("zero")
    #|  }
    #|  x * 10
    #|}
    #|fn maybe_fail_or(x : Int, dflt : Int) -> Int {
    #|  try maybe_fail(x) catch {
    #|    msg => dflt + msg.length()
    #|  }
    #|}
    #|fn nested_parse(s : String) -> Int {
    #|  try {
    #|    try parse_int(s) catch {
    #|      _ => 7
    #|    }
    #|  } catch {
    #|    _ => -1
    #|  }
    #|}
    #|fn loop_raise(n : Int) -> Int {
    #|  try {
    #|    let mut i = 0
    #|    while i < n {
    #|      i = i + 1
    #|      if i == 3 {
    #|        raise Failure("three")
    #|      }
    #|    }
    #|    99
    #|  } catch {
    #|    _ => -3
    #|  }
    #|}
    #|fn try_break(n : Int) -> Int {
    #|  let mut acc = 0
    #|  let r = try {
    #|    let mut i = 0
    #|    while i < n {
    #|      i = i + 1
    #|      if i == 2 {
    #|        acc = acc + 1000
    #|        break
    #|      }
    #|      acc = acc + i
    #|    }
    #|    100
    #|  } catch {
    #|    _ => -1
    #|  }
    #|  acc + r
    #|}
    #|fn try_return(n : Int) -> Int {
    #|  try {
    #|    if n == 0 {
    #|      return 55
    #|    }
    #|    parse_int("42")
    #|  } catch {
    #|    _ => -1
    #|  }
    #|}
    #|
    #|fn dual_binder_sum(n : Int) -> Int {
    #|  let xs = [10, 20, 30, 40]
    #|  let mut total = 0
    #|  for i, x in xs {
    #|    total = total + i * 100 + x
    #|  }
    #|  total
    #|}
    #|
    #|fn for_init_count(n : Int) -> Int {
    #|  let xs = [1, 2, 3, 4, 5]
    #|  for x in xs; count = 0; count = count + 1 {
    #|    if x > n {
    #|      break x
    #|    }
    #|  } nobreak {
    #|    count
    #|  }
    #|}
    #|
    #|fn multi_init_sum(n : Int) -> Int {
    #|  for i = 1, acc = 0; i <= n; i = i + 1, acc = acc + i {
    #|    if acc > 1000 {
    #|      break acc
    #|    }
    #|  } nobreak {
    #|    -1
    #|  }
    #|}
    #|
    #|fn iterator_count(n : Int) -> Int {
    #|  for i = 0, seg = 0 {
    #|    if i >= n {
    #|      break i + seg
    #|    }
    #|    continue i + 1, i + 1
    #|  } nobreak {
    #|    -1
    #|  }
    #|}
    #|
    #|fn arrayview_sum(n : Int) -> Int {
    #|  let xs = [1, 2, 3, 4, 5, 6]
    #|  let mut total = 0
    #|  for x in xs[1:4] {
    #|    total = total + x + n
    #|  }
    #|  total
    #|}
    #|
    #|fn iter_chain_sum(n : Int) -> Int {
    #|  let xs = [1, 2, 3, 4]
    #|  let mut total = 0
    #|  for x in xs.iter().map((x : Int) => x * n) {
    #|    total = total + x
    #|  }
    #|  total
    #|}
    #|
    #|fn iterator_step(xs : Array[Int]) -> Int {
    #|  xs[0] = xs[0] + 1
    #|  xs[0]
    #|}
    #|
    #|fn iterator_step_sum() -> Int {
    #|  let xs = [0, 0]
    #|  let mut total = 0
    #|  for x = iterator_step(xs) {
    #|    if x == 3 {
    #|      break total
    #|    }
    #|    total = total + x
    #|  } nobreak {
    #|    -1
    #|  }
    #|}
  source
}

///|
/// The main acceptance program (`acceptance_source()`) prepended
/// with `import`/`using` declarations and the three import
/// wrappers, so the whole acceptance runs as ONE compilation unit:
/// the imported functions (`testpkg__add`, `testpkg__double`,
/// `testpkg__id__Int`) are emitted into the same module as the
/// rest, avoiding duplicate `mb_*` helper definitions when two
/// units are linked. Compile with `compile_ir_with_imports` /
/// `riscv64_assembly_with_imports` / `aarch64_assembly_with_imports`
/// against `testpkg_source()`.
pub fn acceptance_source_with_imports() -> String {
  let prefix =
    #|import { "wzzc-dev/testpkg" }
    #|using @testpkg { add as add_using }
    #|fn imported_add(x : Int) -> Int {
    #|  @testpkg.add(x, 40) + add_using(x, 2)
    #|}
    #|fn imported_double(x : Int) -> Int {
    #|  @testpkg.double(x)
    #|}
    #|fn imported_id(x : Int) -> Int {
    #|  @testpkg.id(x) + 1
    #|}
    #|fn imported_point_sum(x : Int, y : Int) -> Int {
    #|  let p = @testpkg.Coord::{ x: x, y: y }
    #|  p.x * 10 + p.y
    #|}
    #|fn imported_point_size(x : Int, y : Int) -> Int {
    #|  @testpkg.Coord::{ x: x, y: y }.size()
    #|}
    #|fn imported_shape_area(s : @testpkg.Figure) -> Int {
    #|  match s {
    #|    @testpkg.Figure::Disk(p) => p.x * 10 + p.y
    #|    @testpkg.Figure::Blank => -1
    #|  }
    #|}
    #|fn imported_shape_circle(x : Int, y : Int) -> Int {
    #|  imported_shape_area(@testpkg.Figure::Disk(@testpkg.Coord::{ x: x, y: y }))
    #|}
    #|fn imported_shape_dot() -> Int {
    #|  imported_shape_area(@testpkg.Figure::Blank)
    #|}
    #|fn imported_origin_sum(x : Int, y : Int) -> Int {
    #|  @testpkg.origin_sum(@testpkg.Coord::{ x: x, y: y })
    #|}
    #|fn imported_box_get(b : @testpkg.Crate[Int]) -> Int {
    #|  b.v
    #|}
    #|fn imported_box_make(v : Int) -> Int {
    #|  imported_box_get(@testpkg.Crate::{ v: v })
    #|}
    #|// Cross-package generic impls: `testpkg`'s
    #|// `impl[T] Sized for Box[T]` is instantiated per receiver
    #|// argument (`Box__Int`, `Box__String`), and a main-package
    #|// generic impl for the imported type likewise.
    #|fn imported_box_rank_int(v : Int) -> Int {
    #|  @testpkg.Box::{ v: v }.rank()
    #|}
    #|fn imported_box_rank_string(s : String) -> Int {
    #|  @testpkg.Box::{ v: s }.rank()
    #|}
    #|trait Described {
    #|  describe(self : Self) -> Int
    #|}
    #|impl[T] Described for @testpkg.Box[T] with describe(self) {
    #|  self.rank() + 1
    #|}
    #|fn imported_box_describe_int(v : Int) -> Int {
    #|  @testpkg.Box::{ v: v }.describe()
    #|}
    #|using @testpkg { MAX_VALUE, base_offset }
    #|fn imported_const_sum(x : Int) -> Int {
    #|  @testpkg.MAX_VALUE + base_offset + MAX_VALUE + x
    #|}
    #|
    #|const TOP_BASE : Int = 40
    #|const TOP_TOTAL : Int = TOP_BASE + 2
    #|let top_offset : Int = TOP_TOTAL * 2
    #|fn top_const_sum(x : Int) -> Int {
    #|  TOP_TOTAL + top_offset + x
    #|}
    #|test "top_const_sum folds" {
    #|  assert_eq(top_const_sum(0), 126)
    #|  assert_eq(top_const_sum(1), 127)
    #|}
    #|
    #|// Cross-package constant folding: main-package `const`
    #|// initializers reference imported `pub const`s (`@testpkg.BASE`,
    #|// `@testpkg.DERIVED` and `using`-bound `MAX_VALUE`) and fold
    #|// against the imported packages' folded literals, in
    #|// dependency order with local constants (including forward
    #|// references to a deferred `const`).
    #|const CROSS_ANSWER : Int = @testpkg.BASE + 2
    #|const CROSS_DOUBLE : Int = @testpkg.DERIVED * 2
    #|const CROSS_GREETING : String = "hi" + "!"
    #|const CROSS_FLAG : Bool = !false
    #|const CROSS_LATER : Int = CROSS_EARLIER + 1
    #|const CROSS_EARLIER : Int = @testpkg.BASE + 1
    #|fn cross_const_sum(x : Int) -> Int {
    #|  CROSS_ANSWER + CROSS_DOUBLE + CROSS_LATER + x
    #|}
    #|fn cross_greeting_len() -> Int {
    #|  if CROSS_GREETING == "hi!" {
    #|    3
    #|  } else {
    #|    0
    #|  }
    #|}
    #|fn cross_flag_is() -> Int {
    #|  if CROSS_FLAG {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|fn imported_use_base(x : Int) -> Int {
    #|  @testpkg.use_base(x)
    #|}
    #|fn imported_use_pub(x : Int) -> Int {
    #|  @testpkg.use_pub(x)
    #|}
    #|fn top_let_base() -> Int {
    #|  @testpkg.double(5)
    #|}
    #|let top_let_via_call : Int = top_let_base() + 3
    #|let top_let_via_const : Int = TOP_TOTAL + top_let_via_call - 40
    #|let top_let_chain_c : Int = top_let_chain_b + top_let_via_call
    #|let top_let_chain_a : Int = top_let_via_const + 1
    #|let top_let_chain_b : Int = top_let_chain_a * 3
    #|fn top_let_sum(x : Int) -> Int {
    #|  top_let_via_call + top_let_via_const + top_let_chain_a +
    #|    top_let_chain_b + top_let_chain_c + x
    #|}
    #|test "top_let_sum degrades to globals" {
    #|  assert_eq(top_let_sum(0), 153)
    #|  assert_eq(top_let_sum(1), 154)
    #|}
    #|
    #|// Same-named enum/variant namespace isolation: the main
    #|// package declares its own `Shape { Circle | Triangle }`
    #|// (area `r * r` / `w * h`) while `testpkg` exports a
    #|// `Shape { Circle | Square }` (area `r * 10` / `w + h`).
    #|// Variants are namespaced per package (`testpkg__Circle`,
    #|// ...), so construction, `match` and trait methods on the
    #|// two enums never interfere.
    #|enum Shape {
    #|  Circle(Int)
    #|  Triangle(Int, Int)
    #|}
    #|trait Area {
    #|  area(self : Self) -> Int
    #|}
    #|impl Area for Shape with area(self) {
    #|  match self {
    #|    Circle(r) => r * r
    #|    Triangle(w, h) => w * h
    #|  }
    #|}
    #|fn dual_local_area(s : Shape) -> Int {
    #|  match s {
    #|    Circle(r) => r * r
    #|    Triangle(w, h) => w * h
    #|  }
    #|}
    #|fn dual_imported_area(s : @testpkg.Shape) -> Int {
    #|  match s {
    #|    @testpkg.Shape::Circle(r) => r * 10
    #|    @testpkg.Shape::Square(w, h) => w + h
    #|  }
    #|}
    #|fn dual_local_circle(r : Int) -> Int {
    #|  dual_local_area(Circle(r))
    #|}
    #|fn dual_imported_circle(r : Int) -> Int {
    #|  dual_imported_area(@testpkg.Shape::Circle(r))
    #|}
    #|fn dual_imported_pkg_circle(r : Int) -> Int {
    #|  dual_imported_area(@testpkg.Circle(r))
    #|}
    #|fn dual_local_method(r : Int) -> Int {
    #|  Circle(r).area()
    #|}
    #|fn dual_imported_method(r : Int) -> Int {
    #|  @testpkg.Shape::Circle(r).area()
    #|}
    #|using @testpkg { Circle as ImportedCircle, Square as ImportedSquare }
    #|fn dual_using_circle(r : Int) -> Int {
    #|  match ImportedCircle(r) {
    #|    ImportedCircle(v) => v * 2
    #|    _ => -1
    #|  }
    #|}
    #|fn dual_using_square(w : Int, h : Int) -> Int {
    #|  dual_imported_area(ImportedSquare(w, h))
    #|}
    #|using @testpkg { type Shape as ImportedShape }
    #|fn dual_type_using_circle(r : Int) -> Int {
    #|  match ImportedShape::Circle(r) {
    #|    ImportedShape::Circle(v) => v * 3
    #|    _ => -1
    #|  }
    #|}
    #|
    #|// Environment / file-system subset (runtime submodule
    #|// `moonbit-native-runtime` env.c, bridged in `runtime/mb_helpers.c`;
    #|// synchronous `mb_fs_*` layer in `runtime/mb_helpers.c`; see
    #|// `object-model-design.md` 2.8). The C driver seeds
    #|// `MB_ACCEPT_KEY=acceptance-value` and writes
    #|// `/tmp/mb_accept_probe.txt` before calling these; each probe
    #|// returns an Int encoding the hand-computed expectation.
    #|fn getenv_hit_len() -> Int {
    #|  match getenv("MB_ACCEPT_KEY") {
    #|    Some(v) => v.length()
    #|    None => -1
    #|  }
    #|}
    #|fn getenv_miss_len() -> Int {
    #|  match getenv("MB_ACCEPT_MISSING_KEY") {
    #|    Some(_) => -1
    #|    None => 0
    #|  }
    #|}
    #|fn getenv_set_roundtrip() -> Int {
    #|  setenv("MB_ACCEPT_ROUNDTRIP", "rt-value")
    #|  match getenv("MB_ACCEPT_ROUNDTRIP") {
    #|    Some(v) => v.length()
    #|    None => -1
    #|  }
    #|}
    #|fn getenv_unset_probe() -> Int {
    #|  setenv("MB_ACCEPT_TEMP", "x")
    #|  unsetenv("MB_ACCEPT_TEMP")
    #|  match getenv("MB_ACCEPT_TEMP") {
    #|    Some(_) => -1
    #|    None => 0
    #|  }
    #|}
    #|fn file_exists_probe() -> Int {
    #|  if file_exists("/tmp/mb_accept_probe.txt") {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|fn file_exists_missing_probe() -> Int {
    #|  if file_exists("/tmp/mb_accept_no_such_file.txt") {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|fn file_read_probe() -> Int raise {
    #|  read_file("/tmp/mb_accept_probe.txt").length()
    #|}
    #|fn file_read_missing_or(s : String) -> Int {
    #|  try read_file(s).length() catch {
    #|    _ => -1
    #|  }
    #|}
    #|fn file_write_read_back() -> Int raise {
    #|  write_file("/tmp/mb_accept_written.txt", b"written-by-frontend")
    #|  read_file("/tmp/mb_accept_written.txt").length()
    #|}
    #|fn file_write_missing_or() -> Int {
    #|  try {
    #|    write_file("/no/such/dir/mb_accept.txt", b"x")
    #|    1
    #|  } catch {
    #|    _ => -1
    #|  }
    #|}
    #|
  prefix + acceptance_source()
}

///|
/// Acceptance program for the `test` block runner
/// (`compile_test_main*` / `test_*_assembly*`). Three passing
/// tests exercise `assert_eq` on `Int`, `String`, `Int64`,
/// `Double`, `Bool` and `Char`, plus `assert_true` /
/// `assert_false`; an unnamed test exercises the `test <index>`
/// fallback label. `verify_cross.sh` compiles this through
/// `cmd/test_main`, links it with a C driver calling
/// `test_main()` after `mb_register_layouts()` /
/// `mb_init_top_lets()`, and diffs the printed test names
/// against `c/test_expected.txt` (each line is a test's name,
/// printed before the test runs; a failure would trap instead).
pub fn test_runner_source() -> String {
  let source =
    #|fn add(a : Int, b : Int) -> Int {
    #|  a + b
    #|}
    #|
    #|fn describe(x : Int) -> String {
    #|  if x > 0 {
    #|    "positive"
    #|  } else if x < 0 {
    #|    "negative"
    #|  } else {
    #|    "zero"
    #|  }
    #|}
    #|
    #|test "add sums integers" {
    #|  assert_eq(add(2, 3), 5)
    #|  assert_eq(add(-1, 1), 0)
    #|  assert_eq(40L + 2L, 42L)
    #|  assert_eq(1.5 + 1.5, 3.0)
    #|}
    #|
    #|test {
    #|  assert_true(add(1, 2) == 3)
    #|  assert_false(add(1, 2) == 4)
    #|}
    #|
    #|test "describe classifies" {
    #|  assert_eq(describe(7), "positive")
    #|  assert_eq(describe(0), "zero")
    #|  assert_eq(describe(-3), "negative")
    #|  assert_true('A' == 'A')
    #|}
  source
}

///|
/// Intentionally failing `test` block program for the negative
/// path of the `test` runner: the first test passes, the second
/// fails `assert_eq`, so `test_main` prints "first passes" and
/// "second fails" and then traps via `mb_abort`. Compiled through
/// `cmd/test_fail` and checked by `verify_test_failure.sh`, which
/// asserts a non-zero exit code; it is NOT part of
/// `verify_cross.sh`.
pub fn test_runner_failing_source() -> String {
  let source =
    #|fn add(a : Int, b : Int) -> Int {
    #|  a + b
    #|}
    #|
    #|test "first passes" {
    #|  assert_eq(add(2, 3), 5)
    #|}
    #|
    #|test "second fails" {
    #|  assert_eq(add(2, 3), 6)
    #|}
  source
}

///|
/// Source of the local `wzzc-dev/testpkg` package (mirrors
/// `frontend/testpkg/testpkg.mbt`) for the import acceptance run.
/// Kept in sync with that file by `import_test.mbt`.
pub fn testpkg_source() -> String {
  let source =
    #|pub fn add(a : Int, b : Int) -> Int {
    #|  a + b
    #|}
    #|
    #|pub fn double(x : Int) -> Int {
    #|  x * 2
    #|}
    #|
    #|fn secret(x : Int) -> Int {
    #|  x + 1000
    #|}
    #|
    #|pub fn [T] id(x : T) -> T {
    #|  x
    #|}
    #|
    #|pub struct Coord {
    #|  pub x : Int
    #|  pub mut y : Int
    #|  priv cache : Int
    #|}
    #|
    #|pub enum Figure {
    #|  Disk(Coord)
    #|  Blank
    #|}
    #|
    #|pub enum Shape {
    #|  Circle(Int)
    #|  Square(Int, Int)
    #|}
    #|
    #|pub trait Area {
    #|  area(self : Self) -> Int
    #|}
    #|
    #|impl Area for Shape with area(self) {
    #|  match self {
    #|    Circle(r) => r * 10
    #|    Square(w, h) => w + h
    #|  }
    #|}
    #|
    #|pub trait Sizable {
    #|  size(self : Self) -> Int
    #|}
    #|
    #|impl Sizable for Coord with size(self) {
    #|  self.x + self.y
    #|}
    #|
    #|pub fn origin_sum(p : Coord) -> Int {
    #|  p.x + p.y
    #|}
    #|
    #|pub struct Crate[T] {
    #|  pub mut v : T
    #|}
    #|
    #|pub struct Box[T] {
    #|  pub v : T
    #|}
    #|
    #|pub trait Sized {
    #|  rank(self : Self) -> Int
    #|}
    #|
    #|impl[T] Sized for Box[T] with rank(self) {
    #|  42
    #|}
    #|
    #|struct SecretStruct {
    #|  x : Int
    #|}
    #|
    #|pub const MAX_VALUE : Int = 100
    #|
    #|pub const BASE : Int = 40
    #|
    #|pub const DERIVED : Int = BASE + 2
    #|
    #|pub let base_offset : Int = 6 * 7
    #|
    #|const HIDDEN : Int = 999
    #|
    #|fn base(x : Int) -> Int {
    #|  x + 1
    #|}
    #|
    #|let shared : Int = base(39)
    #|
    #|pub fn use_base(x : Int) -> Int {
    #|  base(x) + shared
    #|}
    #|
    #|pub fn use_pub(x : Int) -> Int {
    #|  double(x)
    #|}
  source
}
