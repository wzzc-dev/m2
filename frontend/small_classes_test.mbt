///|
/// Small remaining census classes (builtin 第一轮-26): interpolated
/// strings, anonymous record literals, `#label_migration` with a
/// bare-identifier payload, `.to_string(radix~)`, multiple `+`
/// trait constraints, and `pattern-with` or-branches. Each class
/// has at least two positive forms (IR contains the expected
/// lowering) and one negative form still rejected.
fn small_ir(source : String) -> String raise Failure {
  ir_of(source)
}

// ------------------------------------------------------------------
// interp-string
// ------------------------------------------------------------------

///|
test "interp-string: literal + Int + Bool desugars to concatenation" {
  let source =
    #|fn f(len : Int32, ok : Bool) -> String {
    #|  "len=\{len} ok=\{ok}"
    #|}
    #|fn main() -> String { f(3, true) }
  let ir = small_ir(source)
  assert_has(ir, "define ptr @f(i32 %len, i1 %ok)")
  assert_has(ir, "call ptr @moonbit_add_string")
}

///|
test "interp-string: adjacent interpolations and String fragment" {
  let source =
    #|fn f(name : String, n : Int32) -> String { "\{name}:\{n}!" }
    #|fn main() -> String { f("x", 1) }
  let ir = small_ir(source)
  assert_has(ir, "define ptr @f(ptr %name, i32 %n)")
}

///|
test "interp-string: expression fragment is a full expression" {
  let source =
    #|fn f(a : Int32, b : Int32) -> String { "sum=\{a + b}" }
    #|fn main() -> String { f(1, 2) }
  let ir = small_ir(source)
  assert_has(ir, "define ptr @f(i32 %a, i32 %b)")
}

///|
test "interp-string: tuple fragment renders via the Show default impl" {
  // A tuple has no concrete `Show` impl, so the synthesized
  // blanket `to_string` calls `output`, whose body writes
  // through a `&Logger` receiver; that trait-object write is
  // still outside the subset.
  expect_failure(
    "fn f() -> String { \"a\\{(1, 2)}\" }", "trait-object method dispatch on 'Logger' is not supported",
  )
}

// ------------------------------------------------------------------
// anon-record
// ------------------------------------------------------------------

///|
test "anon-record: return-position literal resolves to declared struct" {
  let source =
    #|struct Point { x : Int32; y : Int32 }
    #|fn make(x : Int32, y : Int32) -> Point { { x, y } }
    #|fn main() -> Int32 { make(1, 2).x }
  let ir = small_ir(source)
  assert_has(ir, "define ptr @make(i32 %x, i32 %y)")
}

///|
test "anon-record: let annotation resolves the literal" {
  let source =
    #|struct Pair { a : Int32; b : String }
    #|fn main() -> Int32 {
    #|  let p : Pair = { a: 7, b: "hi" }
    #|  p.a
    #|}
  let ir = small_ir(source)
  assert_has(ir, "define i32 @main()")
}

///|
test "anon-record: no expected struct type is rejected" {
  let source =
    #|fn f() -> Int {
    #|  let r = { x: 1 }
    #|  0
    #|}
  expect_failure(source, "anonymous record literal has no expected struct type")
}

///|
test "anon-record: unknown field is rejected after resolution" {
  let source =
    #|struct Point { x : Int32; y : Int32 }
    #|fn make() -> Point { { x: 1, z: 2 } }
  expect_failure(source, "struct 'Point' has no field 'z'")
}

// ------------------------------------------------------------------
// attribute (#label_migration with bare-identifier alias= payload)
// ------------------------------------------------------------------

///|
test "attribute: #label_migration with alias= bare identifier is accepted" {
  let source =
    #|#label_migration(capacity, alias=size_hint, msg="Use capacity= instead")
    #|fn f(capacity~ : Int32 = 8) -> Int32 { capacity }
    #|fn main() -> Int32 { f() }
  let ir = small_ir(source)
  assert_has(ir, "define i32 @f(i32 %capacity)")
}

///|
test "attribute: #label_migration with fill= and msg= is accepted" {
  let source =
    #|#label_migration(len, fill=false, msg="Use len= instead")
    #|fn f(len~ : Int32 = 8) -> Int32 { len }
    #|fn main() -> Int32 { f() }
  let ir = small_ir(source)
  assert_has(ir, "define i32 @f(i32 %len)")
}

///|
test "attribute: unknown attribute with unparseable payload is still rejected" {
  let source =
    #|#frobnicate(x, alias=y)
    #|fn f() -> Int32 { 1 }
  expect_failure(source, "unsupported attribute 'frobnicate' on function 'f'")
}

// ------------------------------------------------------------------
// to_string(radix~)
// ------------------------------------------------------------------

///|
test "to_string-args: Int radix=16 lowers to the radix helper" {
  let source =
    #|fn f(x : Int32) -> String { x.to_string(radix=16) }
    #|fn main() -> String { f(255) }
  let ir = small_ir(source)
  assert_has(ir, "call ptr @mb_int_to_string_radix")
}

///|
test "to_string-args: UInt64 radix variable lowers to the 64-bit helper" {
  let source =
    #|fn f(x : UInt64, r : Int32) -> String { x.to_string(radix=r) }
    #|fn main() -> String { f(255UL, 2) }
  let ir = small_ir(source)
  assert_has(ir, "call ptr @mb_uint64_to_string_radix")
}

///|
test "to_string-args: Int64 radix helper is emitted" {
  let source =
    #|fn f(x : Int64) -> String { x.to_string(radix=36) }
    #|fn main() -> String { f(1L) }
  let ir = small_ir(source)
  assert_has(ir, "call ptr @mb_int64_to_string_radix")
}

///|
test "to_string-args: pun radix~ form lowers to the radix helper" {
  let source =
    #|fn f(x : Int32, radix : Int32) -> String { x.to_string(radix~) }
    #|fn main() -> String { f(255, 16) }
  let ir = small_ir(source)
  assert_has(ir, "call ptr @mb_int_to_string_radix")
}

///|
test "to_string-args: positional radix is rejected" {
  expect_failure(
    "fn f(x : Int32) -> String { x.to_string(16) }", "'.to_string()' argument must be labelled 'radix~' in the subset",
  )
}

///|
test "to_string-args: non-integer receiver is rejected" {
  expect_failure(
    "fn f(s : String) -> String { s.to_string(radix=16) }", "'.to_string(radix~)' is only supported on Int, Int64, UInt, UInt64, Int16, UInt16 and Byte",
  )
}

// ------------------------------------------------------------------
// multi-constraint
// ------------------------------------------------------------------

///|
test "multi-constraint: T : Add + Compare is accepted and checked" {
  let source =
    #|trait Add { fn add(self : Self, other : Self) -> Self }
    #|trait Compare { fn cmp(self : Self, other : Self) -> Int32 }
    #|fn[T : Add + Compare] use_t(x : T) -> T { x }
    #|fn main() -> Int32 { 1 }
  let ir = small_ir(source)
  assert_has(ir, "define i32 @main()")
}

///|
test "multi-constraint: undeclared trait in a + list is rejected" {
  // `Add` is satisfied by `Int` via an `impl` so that checking
  // reaches the undeclared `Nope` constraint.
  let source =
    #|trait Add { fn add(self : Self, other : Self) -> Self }
    #|impl Add for Int with fn add(self : Self, other : Self) -> Self { self + other }
    #|fn[T : Add + Nope] use_t(x : T) -> T { x }
    #|fn main() -> Int32 { use_t(1) }
  expect_failure(
    source, "has a constraint on type parameter 'T' requiring unknown trait 'Nope'",
  )
}

///|
test "multi-constraint: qualified trait in a + list is rejected" {
  // Qualified trait names are not accepted by the parser in a
  // constraint at all, so the rejection fires before extraction.
  expect_failure(
    "fn [T : Pkg::Add + Compare] use_t(x : T) -> T { x }", "Unexpected token `::`",
  )
}

// ------------------------------------------------------------------
// pattern-with
// ------------------------------------------------------------------

///|
test "pattern-with: None with default in an or-pattern" {
  let source =
    #|fn pick(x : Int32?) -> Int32 {
    #|  match x {
    #|    Some(v) | (None with v = 42) => v
    #|  }
    #|}
    #|fn main() -> Int32 { pick(Some(1)) }
  let ir = small_ir(source)
  assert_has(ir, "define i32 @pick(ptr %x)")
}

///|
test "pattern-with: Result unwrap_or with default" {
  let source =
    #|fn unwrap_or(r : Result[Int32, String], d : Int32) -> Int32 {
    #|  match r {
    #|    Ok(value) | (Err(_) with value = d) => value
    #|  }
    #|}
    #|fn main() -> Int32 { unwrap_or(Ok(1), 0) }
  let ir = small_ir(source)
  assert_has(ir, "define i32 @unwrap_or(ptr %r, i32 %d)")
}

///|
test "pattern-with: bare with (no or) binds its default" {
  let source =
    #|fn f(x : Int32?) -> Int32 {
    #|  match x {
    #|    (None with v = 42) => v
    #|    Some(v) => v
    #|  }
    #|}
    #|fn main() -> Int32 { f(None) }
  let ir = small_ir(source)
  assert_has(ir, "define i32 @f(ptr %x)")
}

///|
test "pattern-with: with inside a tuple pattern expands per element" {
  let source =
    #|fn f(x : (Int32?, Int32)) -> Int32 {
    #|  match x {
    #|    (Some(v), _) | ((None with v = 42), _) => v
    #|  }
    #|}
    #|fn main() -> Int32 { f((Some(0), 0)) }
  let ir = small_ir(source)
  assert_has(ir, "define i32 @f(ptr %x)")
}

///|
test "pattern-with: nested with in a tuple of records (height_ge shape)" {
  // Mirrors core sorted_map's `height_ge`: a `with` default nested
  // inside both tuple elements and a record pattern, in an `Or`
  // inside each tuple slot.
  let source =
    #|struct Node {
    #|  height : Int
    #|  value : Int
    #|}
    #|fn height_ge(x1 : Node?, x2 : Node?) -> Bool {
    #|  match (x1, x2) {
    #|    (
    #|      Some({ height: h1, .. })
    #|      | (None with h1 = 0),
    #|      Some({ height: h2, .. })
    #|      | (None with h2 = 0),
    #|    ) => h1 >= h2
    #|  }
    #|}
    #|fn main() -> Int { if height_ge(None, None) { 1 } else { 0 } }
  let ir = small_ir(source)
  assert_has(ir, "define i1 @height_ge(ptr %x1, ptr %x2)")
}
