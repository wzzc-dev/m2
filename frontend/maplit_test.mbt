///|
/// Map literal `{ "key": value, ... }` (parser `Expr::Map`):
/// string-literal keys, `Map[String, V]` expected context, seeded
/// through the `HashMap(...)` lowering path.
test "map literal builds a Map from string keys" {
  let source =
    #|fn map_lit_get() -> Int {
    #|  let mut m : Map[String, Int] = { "k": 1, "j": 2 }
    #|  let first = match m.get("k") {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|  let second = match m.get("j") {
    #|    Some(v) => v
    #|    None => -2
    #|  }
    #|  first + second
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_regular_make_raw(")
  let riscv = riscv_of(source)
  assert_has(riscv, "call mb_regular_make_raw")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "bl _mb_regular_make_raw")
}

///|
test "empty map literal" {
  let source =
    #|fn map_lit_empty() -> Int {
    #|  let mut m : Map[String, Int] = {}
    #|  m.length()
    #|}
  let _ = ir_of(source)
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "map literal in a match arm" {
  let source =
    #|fn map_lit_arm(x : Int) -> Int {
    #|  match x {
    #|    1 => {
    #|      let mut m : Map[String, Int] = { "Ok": 1 }
    #|      match m.get("Ok") {
    #|        Some(v) => v
    #|        None => 0
    #|      }
    #|    }
    #|    _ => 0
    #|  }
    #|}
  let _ = ir_of(source)
  let _ = riscv_of(source)
}

///|
test "map literal accepts scalar keys of any kind" {
  let source =
    #|fn map_lit_double_key() -> Int {
    #|  let m : Map[Double, Int32] = { 0.0: 42 }
    #|  match m.get(-0.0) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_regular_make_raw(")
}

///|
test "map literal accepts Int keys" {
  let source =
    #|fn map_lit_int_key() -> Int {
    #|  let m : Map[Int, Int] = { 1: 10, 2: 20 }
    #|  match m.get(2) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
  let _ = ir_of(source)
}

///|
test "map literal rejects a key of the wrong scalar kind" {
  let bad =
    #|fn bad() -> Int {
    #|  let m : Map[String, Int] = { 1: 2 }
    #|  0
    #|}
  expect_failure(bad, "map literal key: expected String, found Int")
}

///|
test "map literal accepts Bytes keys (census 69453:41)" {
  let source =
    #|fn probe() -> Int32 {
    #|  let bytes_map : Map[Bytes, Int32] = { b"abc": 10, b"xyz": 20 }
    #|  bytes_map.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @probe")
  assert_has(ir, "mb_array_push_ref")
  // Bytes keys dedupe through `mb_bytes_equal` in the seed loop.
  assert_has(ir, "mb_bytes_equal")
}

///|
test "map literal requires a Map type context" {
  let bad =
    #|fn bad() -> Int {
    #|  let m = { "k": 1 }
    #|  0
    #|}
  expect_failure(
    bad, "map literal needs a type annotation, e.g. 'let m : Map[String, Int] = { \"k\": 1 }'",
  )
}

///|
test "map literal rejects a non-Map context" {
  let bad =
    #|fn bad() -> Int {
    #|  let m : Int = { "k": 1 }
    #|  0
    #|}
  expect_failure(bad, "map literal expects a Map[K, V] type context, found Int")
}
