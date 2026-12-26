///|
test "range patterns: inclusive and exclusive bounds, hit and miss" {
  let source =
    #|fn grade(x : Int) -> Int {
    #|  match x {
    #|    _..<0 => 1
    #|    0..<=59 => 2
    #|    60..<80 => 3
    #|    80..<=100 => 4
    #|    _ => 5
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "icmp sge i32")
  assert_has(ir, "icmp sle i32")
  assert_has(ir, "icmp slt i32")
  // Boundary behaviour is exercised end-to-end via verify_cross.sh
  // (grade(-1)=1, grade(0)=2, grade(59)=2, grade(60)=3, grade(79)=3,
  // grade(80)=4, grade(100)=4, grade(101)=5).
}

///|
test "range patterns: reverse spellings normalise to the same interval" {
  // `20>=..10` is `10..=20` and `20>..10` is `10..<20` (verified
  // against core 0.1.20261126: the low end is inclusive, the high
  // end inclusive for `>=..` and exclusive for `>..`).
  let inc_source =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    20>=..10 => 1
    #|    _ => 0
    #|  }
    #|}
  let inc = ir_of(inc_source)
  assert_has(inc, "icmp sge i32")
  assert_has(inc, "icmp sle i32")
  let exc_source =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    20>..10 => 1
    #|    _ => 0
    #|  }
    #|}
  let exc = ir_of(exc_source)
  assert_has(exc, "icmp sge i32")
  assert_has(exc, "icmp slt i32")
}

///|
test "range patterns: unsigned, 64-bit and char widths" {
  let u_source =
    #|fn u(x : UInt) -> Int {
    #|  match x {
    #|    0U..<10U => 1
    #|    10U..<=20U => 2
    #|    _ => 3
    #|  }
    #|}
  let _ = ir_of(u_source)
  let w_source =
    #|fn w(x : Int64) -> Int {
    #|  match x {
    #|    0L..<10L => 1
    #|    10L..<=20L => 2
    #|    _ => 3
    #|  }
    #|}
  let _ = ir_of(w_source)
  let c_source =
    #|fn c(ch : Char) -> Int {
    #|  match ch {
    #|    'a'..<'e' => 1
    #|    'e'..='z' => 2
    #|    _ => 3
    #|  }
    #|}
  let _ = ir_of(c_source)
}

///|
test "range patterns: rejected shapes" {
  // Non-constant bound.
  let var_bound =
    #|fn f(x : Int) -> Int {
    #|  let lo = 5
    #|  match x {
    #|    lo..<10 => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(var_bound, "range pattern bound 'lo' must be a literal or '_'")
  // Wrong width: `Int` literal bound against an `Int64` scrutinee.
  let wrong_width =
    #|fn f(x : Int64) -> Int {
    #|  match x {
    #|    1..<10 => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(
    wrong_width, "integer range bound cannot match a Int64 scrutinee",
  )
  // Float/Double range patterns are a frontend extension (core
  // rejects them: "Type Float is not supported by range pattern").
  // They compile to ordered `fcmp` predicates, so the IR contains
  // no integer compare at all.
  let float_source =
    #|fn f(x : Float) -> Int {
    #|  match x {
    #|    0.0F..<1.0F => 1
    #|    _ => 2
    #|  }
    #|}
  let float_ir = ir_of(float_source)
  assert_has(float_ir, "fcmp olt float")
  assert_has(float_ir, "fcmp oge float")
  let double_source =
    #|fn g(x : Double) -> Int {
    #|  match x {
    #|    0.0..<=1.0 => 1
    #|    _ => 2
    #|  }
    #|}
  let double_ir = ir_of(double_source)
  assert_has(double_ir, "fcmp ole double")
  // Wrong-width float bound against an integer scrutinee.
  let float_bound_int =
    #|fn h(x : Int) -> Int {
    #|  match x {
    #|    0.0F..<1.0F => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(
    float_bound_int, "float range bound cannot match a Int scrutinee",
  )
  // Float bound against a Double scrutinee (and vice versa).
  let float_bound_double =
    #|fn h(x : Double) -> Int {
    #|  match x {
    #|    0.0F..<1.0F => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(
    float_bound_double, "float range bound cannot match a Double scrutinee",
  )
  // A range case still needs an explicit catch-all.
  let no_catch_all =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    1..<5 => 1
    #|    5..<=10 => 2
    #|  }
    #|}
  expect_failure(
    no_catch_all, "must end with a wildcard '_' or binding catch-all pattern",
  )
}

///|
test "or patterns: literals, constructors and nested branches" {
  let oddish_source =
    #|fn oddish(x : Int) -> Int {
    #|  match x {
    #|    1 | 3 | 5 => 10
    #|    2 | 4 => 20
    #|    _ => 30
    #|  }
    #|}
  let _ = ir_of(oddish_source)
  let opt_source =
    #|fn opt(o : Option[Int]) -> Int {
    #|  match o {
    #|    Some(1) | Some(2) => 10
    #|    Some(n) => n
    #|    None => 0
    #|  }
    #|}
  let _ = ir_of(opt_source)
  let pair_source =
    #|fn pair(p : (Int, Int)) -> Int {
    #|  match p {
    #|    (1, _) | (2, _) => 1
    #|    (x, y) => x + y
    #|    _ => 0
    #|  }
    #|}
  let _ = ir_of(pair_source)
  // Or-patterns compose with ranges.
  let mix_source =
    #|fn mix(x : Int) -> Int {
    #|  match x {
    #|    1..<5 | 10..<15 => 1
    #|    _ => 2
    #|  }
    #|}
  let _ = ir_of(mix_source)
}

///|
test "or patterns: branches must bind the same names" {
  let opt_mismatch =
    #|fn f(o : Option[Int]) -> Int {
    #|  match o {
    #|    Some(a) | None => a
    #|    Some(b) => b
    #|  }
    #|}
  expect_failure(
    opt_mismatch, "or-pattern branches must bind the same names in match",
  )
  let pair_mismatch =
    #|fn f(p : (Int, Int)) -> Int {
    #|  match p {
    #|    (a, _) | (b, c) => a
    #|    _ => 0
    #|  }
    #|}
  expect_failure(
    pair_mismatch, "or-pattern branches must bind the same names in match",
  )
}

///|
test "string literal patterns: exact match, fall-through, or-branches" {
  let source =
    #|fn greet(s : String) -> Int {
    #|  match s {
    #|    "hello" => 1
    #|    "bye" | "goodbye" => 2
    #|    _ => 3
    #|  }
    #|}
  let ir = ir_of(source)
  // Equality through the `mb_string_compare` == path, not a prefix
  // test: the literal is built with `moonbit_make_string_raw` and the
  // comparison is an `icmp` against 0.
  assert_has(ir, "moonbit_make_string_raw")
  assert_has(ir, "mb_string_compare")
  assert_has(ir, "icmp eq i64")
}

///|
test "string literal patterns: rejected shapes" {
  // String scrutinee still needs an explicit catch-all.
  let no_catch_all =
    #|fn f(s : String) -> Int {
    #|  match s {
    #|    "a" => 1
    #|    "b" => 2
    #|  }
    #|}
  expect_failure(
    no_catch_all, "match on String must end with a wildcard '_' or binding catch-all pattern",
  )
  // Duplicate string literal.
  let duplicate =
    #|fn f(s : String) -> Int {
    #|  match s {
    #|    "a" => 1
    #|    "a" => 2
    #|    _ => 3
    #|  }
    #|}
  expect_failure(duplicate, "duplicate string literal pattern in match")
  // String literal against a non-String scrutinee.
  let wrong_type =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    "a" => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(
    wrong_type, "string literal pattern cannot match a Int scrutinee",
  )
  // Bytes scrutinee is supported, but still needs an explicit
  // catch-all and rejects non-Bytes literal patterns.
  let bytes_no_catch_all =
    #|fn f(b : Bytes) -> Int {
    #|  match b {
    #|    b"a" => 1
    #|  }
    #|}
  expect_failure(
    bytes_no_catch_all, "match on Bytes must end with a wildcard '_' or binding catch-all pattern",
  )
  let bytes_wrong_type =
    #|fn f(b : Bytes) -> Int {
    #|  match b {
    #|    "a" => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(
    bytes_wrong_type, "string literal pattern cannot match a Bytes scrutinee",
  )
}

///|
test "bytes literal patterns: exact byte-wise match, binding catch-all" {
  // Core semantics (probe, moon 0.1.20261126): a `b"..."` pattern
  // matches only a scrutinee of the same length and content —
  // never a prefix. Lowering checks the header length first, then
  // each byte in order.
  let source =
    #|fn tag(b : Bytes) -> Int {
    #|  match b {
    #|    b"hello" => 1
    #|    b"hell" => 2
    #|    other => other.to_array().length()
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "moonbit_make_bytes_raw")
  assert_has(ir, "icmp eq i32")
  // Empty literal: length-only test, no byte loop.
  let empty_source =
    #|fn empty(b : Bytes) -> Int {
    #|  match b {
    #|    b"" => 1
    #|    _ => 0
    #|  }
    #|}
  let empty_ir = ir_of(empty_source)
  assert_has(empty_ir, "icmp eq i32")
  // Duplicate bytes literal.
  let dup_source =
    #|fn f(b : Bytes) -> Int {
    #|  match b {
    #|    b"a" => 1
    #|    b"a" => 2
    #|    _ => 3
    #|  }
    #|}
  expect_failure(dup_source, "duplicate bytes literal pattern in match")
  // Bytes literal against a non-Bytes scrutinee.
  let wrong_source =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    b"a" => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(
    wrong_source, "bytes literal pattern cannot match a Int scrutinee",
  )
}

///|
test "record patterns: field and pun bindings, open and closed" {
  let source =
    #|struct Point {
    #|  x : Int
    #|  y : Int
    #|  label : String
    #|}
    #|fn sum(p : Point) -> Int {
    #|  let { x: a, y, label: _, } = p
    #|  a + y
    #|}
  let ir = ir_of(source)
  // The field loads go through the struct payload GEP, and the
  // pun binding is dropped with the case body.
  assert_has(ir, "getelementptr")
  // Reordered, open (`..`) field listing.
  let open_source =
    #|struct Point {
    #|  x : Int
    #|  y : Int
    #|  label : String
    #|}
    #|fn first(p : Point) -> Int {
    #|  let { y, x: a, .. } = p
    #|  a + y
    #|}
  let _ = ir_of(open_source)
}

///|
test "record patterns: nested field patterns and rejections" {
  let source =
    #|struct Inner {
    #|  n : Int
    #|}
    #|struct Outer {
    #|  inner : Inner
    #|  flag : Bool
    #|}
    #|fn pick(o : Outer) -> Int {
    #|  match o {
    #|    { inner: { n, }, flag: true } => n
    #|    { inner: _, flag: _ } => 0
    #|  }
    #|}
  let _ = ir_of(source)
  // Unknown field.
  let unknown_source =
    #|struct Point {
    #|  x : Int
    #|}
    #|fn f(p : Point) -> Int {
    #|  let { z: a, } = p
    #|  a
    #|}
  expect_failure(unknown_source, "is not a field of struct")
  // Closed pattern missing a field.
  let missing_source =
    #|struct Point {
    #|  x : Int
    #|  y : Int
    #|}
    #|fn f(p : Point) -> Int {
    #|  let { x: a, } = p
    #|  a
    #|}
  expect_failure(missing_source, "must list every field when no '..' is spelled")
  // Duplicate field.
  let dup_source =
    #|struct Point {
    #|  x : Int
    #|}
    #|fn f(p : Point) -> Int {
    #|  let { x: a, x: b, .. } = p
    #|  a + b
    #|}
  expect_failure(dup_source, "duplicate field 'x' in record pattern")
  // Record pattern against a non-struct scrutinee.
  let wrong_source =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    { field: _ } => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(wrong_source, "record pattern cannot match a Int scrutinee")
}
