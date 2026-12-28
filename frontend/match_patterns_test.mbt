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
test "open constructor patterns: Variant(..) as name binds the scrutinee" {
  let source =
    #|enum Tree {
    #|  Leaf(Int)
    #|  Node(Tree, Tree)
    #|}
    #|fn weight(t : Tree) -> Int {
    #|  match t {
    #|    Node(..) as n => 1
    #|    Leaf(v) => v
    #|  }
    #|}
    #|fn check(t : Tree) -> Int {
    #|  if t is (Node(..) as r) { 7 } else { 0 }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @weight")
  assert_has(ir, "define i32 @check")
  // Nested open patterns inside a tuple pattern bind each whole
  // scrutinee element.
  let nested =
    #|enum Tree {
    #|  Leaf(Int)
    #|  Node(Tree, Tree)
    #|}
    #|fn pair(t : (Tree, Tree)) -> Int {
    #|  match t {
    #|    (Node(..) as l, Node(..) as r) => 2
    #|    _ => 0
    #|  }
    #|}
  let _ = ir_of(nested)
  // riscv64 lowering also accepts the open pattern form.
  let _ = riscv_of(source)
}

///|
test "open constructor patterns: alias on any pattern binds the scrutinee" {
  // `A(x) as y` binds both the payload `x` and the whole
  // scrutinee `y`; `0 as y` binds the scrutinee for a literal.
  let alias_ctor =
    #|enum E {
    #|  A(Int)
    #|}
    #|fn f(e : E) -> Int {
    #|  match e {
    #|    A(x) as y => x
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(alias_ctor)
  assert_has(ir, "define i32 @f")
  let alias_lit =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    0 as y => y
    #|    _ => 2
    #|  }
    #|}
  assert_has(ir_of(alias_lit), "define i32 @f")
  let bad_variant =
    #|enum E {
    #|  A(Int)
    #|}
    #|fn f(e : E) -> Int {
    #|  match e {
    #|    B(..) => 1
    #|    _ => 0
    #|  }
    #|}
  expect_failure(bad_variant, "unknown variant 'B' of enum 'E'")
  let wrong_scrutinee =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    A(..) => 1
    #|    _ => 0
    #|  }
    #|}
  expect_failure(
    wrong_scrutinee, "constructor pattern 'A(..)' cannot match a Int scrutinee",
  )
}

///|
test "open constructor patterns: leading argument patterns are checked and bound" {
  // `Number(value, ..)` keeps the leading argument pattern; only
  // the trailing payload is ignored. The prefix pattern binds and
  // literal prefixes reject other payloads.
  let source =
    #|enum Json {
    #|  Null
    #|  Number(Int, String)
    #|  Str(String)
    #|}
    #|fn first_number(j : Json) -> Int {
    #|  match j {
    #|    Number(value, ..) => value
    #|    _ => -1
    #|  }
    #|}
    #|fn is_int(j : Json) -> Bool {
    #|  match j {
    #|    Number(_, "int") => true
    #|    _ => false
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @first_number")
  assert_has(ir, "define i1 @is_int")
  let _ = riscv_of(source)
}

///|
test "map patterns: present-key entries bind values and miss falls through" {
  let source =
    #|fn lookup(m : HashMap[String, Int]) -> Int {
    #|  match m {
    #|    { "a": value, .. } => value
    #|    _ => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @lookup")
  // The lookup runs through the parallel-array key scan.
  assert_has(ir, "call ptr @moonbit_make_string_raw")
  let _ = riscv_of(source)
}

///|
test "map patterns: match_absent entry binds an Option value" {
  // `"id"? : id` binds `Option[Int]` whether or not the key is
  // present; the nested `Some` pattern unwraps the hit.
  let source =
    #|fn read_id(m : HashMap[String, Int]) -> Int {
    #|  match m {
    #|    { "id"? : Some(id) } => id
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @read_id")
  let _ = riscv_of(source)
}

///|
test "map patterns: integer keys and closed patterns are checked" {
  let source =
    #|fn total(m : HashMap[Int, Int]) -> Int {
    #|  match m {
    #|    { 1: a, 2: b } => a + b
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @total")
  let _ = riscv_of(source)
  // A value pattern against the wrong scrutinee type is rejected.
  let err = failure_of(
    (
      #|fn bad(m : HashMap[String, Int]) -> Int {
      #|  match m {
      #|    { "a": "nope", .. } => 1
      #|    _ => 0
      #|  }
      #|}
    ),
  )
  assert_true(
    err.contains("string literal pattern cannot match a Int scrutinee"),
  )
}
