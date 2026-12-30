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
test "range patterns: unsuffixed integer bounds on a UInt scrutinee" {
  // Core's `Char::to_int()` returns `UInt` and its `to_hex` match
  // spells the bounds as plain literals (`0..<=0xFF`,
  // `_..<=0xFFFF`); `UInt` is the unsigned i32 width, so an
  // unsuffixed bound is a valid `UInt` bound, lowered as an i32
  // constant with unsigned compares.
  let source =
    #|fn to_hex_class(code : UInt) -> Int {
    #|  match code {
    #|    0..<=0xFF => 1
    #|    _..<=0xFFFF => 2
    #|    _ => 3
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "icmp uge i32")
  assert_has(ir, "icmp ule i32")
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
test "open constructor patterns bind only the leading payload" {
  let source =
    #|pub enum Json {
    #|  Null
    #|  Number(Int, String?)
    #|  String(String)
    #|}
    #|fn first_number(json : Json) -> Int {
    #|  match json {
    #|    Number(n, ..) => n
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @first_number")
}

///|
test "open constructor pattern with too many bound payloads is rejected" {
  let source =
    #|pub enum E {
    #|  A(Int)
    #|}
    #|fn f(e : E) -> Int {
    #|  match e {
    #|    A(x, y, ..) => x + y
    #|    _ => 0
    #|  }
    #|}
  expect_failure(source, "more than the variant's")
}

///|
test "alias patterns bind the whole scrutinee under the alias name" {
  let source =
    #|pub enum E {
    #|  A(Int)
    #|  B
    #|}
    #|fn describe(e : E) -> Int {
    #|  match e {
    #|    A(_) as whole => 1
    #|    B as whole => 2
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @describe")
}

///|
test "open map patterns bind listed keys and ignore extra keys" {
  let source =
    #|fn lookup(m : HashMap[String, Int]) -> Int {
    #|  match m {
    #|    { "Ok": ok, .. } => ok
    #|    { "Err": err, .. } => -err
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @lookup")
}

///|
test "absent-key map patterns test key absence (census 70632:41)" {
  // `guard! m is { "a": 1, "b": 2, "c": 3, "d"? : None, .. }`
  // requires "d" to be missing; an absent entry binds nothing.
  let source =
    #|fn probe(m : HashMap[String, Int32]) -> Int32 {
    #|  match m {
    #|    { "a": 1, "b": 2, "c": 3, "d"? : None, .. } => 7
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @probe")
  // A binding pattern on an absent key has no value to bind.
  expect_failure(
    (
      #|fn bad(m : HashMap[String, Int32]) -> Int32 {
      #|  match m {
      #|    { "a"? : v, .. } => 1
      #|    _ => 0
      #|  }
      #|}
    ),
    "absent-key map pattern entries require a wildcard or 'None' pattern",
  )
}

///|
test "map patterns against a non-string key map are rejected" {
  let source =
    #|fn f(m : HashMap[Int, Int]) -> Int {
    #|  match m {
    #|    { 1: v } => v
    #|    _ => 0
    #|  }
    #|}
  expect_failure(source, "map pattern keys must be string literals")
}

///|
test "string spread in array patterns expands to per-code-unit char patterns" {
  let source =
    #|fn is_hex_escape(chars : Array[Char]) -> Bool {
    #|  match chars {
    #|    [.. "\\x", _, _, ..rest] => true
    #|    _ => false
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @is_hex_escape")
}

///|
test "labelled enum variant parameters construct, destructure and mutate" {
  let source =
    #|priv enum WriteFrame {
    #|  Array(Array[Int], mut i~ : Int32)
    #|  Object(Bool, mut first~ : Bool)
    #|}
    #|
    #|fn first_index(frame : WriteFrame) -> Int32 {
    #|  match frame {
    #|    Array(_, i) => i
    #|    Object(_, first) => if first { 1 } else { 0 }
    #|  }
    #|}
    #|
    #|fn bump(frame : WriteFrame) -> WriteFrame {
    #|  match frame {
    #|    Array(arr, i) as whole => {
    #|      whole.i = whole.i + 1
    #|      whole
    #|    }
    #|    Object(_, first) as whole => {
    #|      whole.first = false
    #|      whole
    #|    }
    #|  }
    #|}
    #|
    #|fn make_arr() -> WriteFrame {
    #|  Array([1], i=0)
    #|}
    #|fn make_obj() -> WriteFrame {
    #|  Object(true, first=true)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @first_index")
  assert_has(ir, "define ptr @bump")
  assert_has(ir, "define ptr @make_arr")
  assert_has(ir, "define ptr @make_obj")
}

///|
test "labelled enum construction rejects unknown labels" {
  let source =
    #|priv enum Frame { Array(Array[Int], mut i~ : Int32) }
    #|
    #|fn make() -> Frame {
    #|  Array([], wrong=0)
    #|}
  expect_failure(source, "has no parameter labelled")
}

///|
test "immutable labelled enum payload field assignment is rejected" {
  let source =
    #|priv enum Frame { Array(Array[Int], i~ : Int32) }
    #|
    #|fn bump(frame : Frame) -> Frame {
    #|  let mut f = frame
    #|  f.i = 1
    #|  f
    #|}
  expect_failure(source, "is not mutable")
}
