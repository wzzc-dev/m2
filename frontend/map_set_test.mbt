///|
test "HashMap[Int, Int]: set/get upsert lowers to drop helper" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  m.set(2, 20)
      #|  m.set(1, 11)
      #|  match m.get(1) {
      #|    Some(v) => v
      #|    None => -1
      #|  }
      #|}
    ),
  )
  assert_has(ir, "mb_drop_hashmap")
}

///|
test "HashMap[Int, Int]: get miss and remove-then-get lower" {
  let miss = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  match m.get(9) {
      #|    Some(v) => v
      #|    None => -1
      #|  }
      #|}
    ),
  )
  assert_has(miss, "mb_drop_hashmap")
  let removed = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  m.set(2, 20)
      #|  m.remove(1)
      #|  match m.get(1) {
      #|    Some(v) => v
      #|    None => -1
      #|  }
      #|}
    ),
  )
  assert_has(removed, "mb_drop_hashmap")
}

///|
test "HashMap[String, Int]: string keys use range equality" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[String, Int] = HashMap([])
      #|  m.set("a", 1)
      #|  m.set("b", 2)
      #|  m.length()
      #|}
    ),
  )
  assert_has(ir, "mb_drop_hashmap")
  assert_has(ir, "mb_string_range_equal")
}

///|
test "HashMap[String, String]: string values are ref-counted" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[String, String] = HashMap([])
      #|  m.set("k", "hello")
      #|  match m.get("k") {
      #|    Some(v) => v.length()
      #|    None => -1
      #|  }
      #|}
    ),
  )
  assert_has(ir, "mb_drop_hashmap")
  assert_has(ir, "mb_ref_array_make_raw")
}

///|
test "HashMap seeded from an array literal" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([(1, 10), (2, 20)])
      #|  match m.get(2) {
      #|    Some(v) => v
      #|    None => -1
      #|  }
      #|}
    ),
  )
  assert_has(ir, "mb_drop_hashmap")
}

///|
test "HashMap: contains and length lower" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  m.set(2, 20)
      #|  m.set(3, 30)
      #|  if m.contains(2) { m.length() } else { -1 }
      #|}
    ),
  )
  assert_has(ir, "mb_drop_hashmap")
}

///|
test "HashSet[Int]: insert dedup lowers to drop helper" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut s : HashSet[Int] = HashSet([])
      #|  s.insert(1)
      #|  s.insert(1)
      #|  s.insert(2)
      #|  s.length()
      #|}
    ),
  )
  assert_has(ir, "mb_drop_hashset")
}

///|
test "HashSet[Int]: contains and remove lower" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut s : HashSet[Int] = HashSet([])
      #|  s.insert(1)
      #|  s.insert(2)
      #|  s.remove(1)
      #|  if s.contains(2) && !s.contains(1) { 1 } else { 0 }
      #|}
    ),
  )
  assert_has(ir, "mb_drop_hashset")
}

///|
test "HashSet[Int]: to_array lowers to a ref/int array copy" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut s : HashSet[Int] = HashSet([])
      #|  s.insert(3)
      #|  s.insert(1)
      #|  s.insert(2)
      #|  let a = s.to_array()
      #|  a[0] * 100 + a[1] * 10 + a[2]
      #|}
    ),
  )
  assert_has(ir, "mb_drop_hashset")
  assert_has(ir, "mb_array_make_raw")
}

///|
test "HashSet[String]: string elements dedup" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut s : HashSet[String] = HashSet([])
      #|  s.insert("a")
      #|  s.insert("b")
      #|  s.insert("a")
      #|  s.length()
      #|}
    ),
  )
  assert_has(ir, "mb_drop_hashset")
  assert_has(ir, "mb_string_range_equal")
}

///|
test "HashMap and HashSet: unannotated constructors are rejected" {
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut m = HashMap([])
      #|  m.length()
      #|}
    ),
    "'HashMap(...)' needs a type annotation",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut s = HashSet([])
      #|  s.length()
      #|}
    ),
    "'HashSet(...)' needs a type annotation",
  )
}

///|
test "HashMap: unsupported key and value types are rejected" {
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Bool, Int] = HashMap([])
      #|  m.length()
      #|}
    ),
    "'HashMap' keys must be Int or String in the subset",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Bool] = HashMap([])
      #|  m.length()
      #|}
    ),
    "'HashMap' values must be Int or String in the subset",
  )
}

///|
test "HashSet: unsupported element types are rejected" {
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut s : HashSet[Bool] = HashSet([])
      #|  s.length()
      #|}
    ),
    "'HashSet' elements must be Int, UInt or String in the subset",
  )
}

///|
test "HashMap and HashSet: mutating a parameter is rejected" {
  // Parameters are not `let mut` bindings, so `set`/`insert` reject
  // them (annotated immutable `let` is rejected even earlier, by the
  // uniform typed-pattern rule).
  expect_failure(
    (
      #|fn f(m : HashMap[Int, Int]) -> Int {
      #|  m.set(1, 10)
      #|  m.length()
      #|}
    ),
    "'.set()' receiver 'm' must be a 'let mut' variable in the subset",
  )
  expect_failure(
    (
      #|fn f(s : HashSet[Int]) -> Int {
      #|  s.insert(1)
      #|  s.length()
      #|}
    ),
    "'.insert()' receiver 's' must be a 'let mut' variable in the subset",
  )
}

///|
test "HashMap and HashSet: wrong-container mutators are rejected" {
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut s : HashSet[Int] = HashSet([])
      #|  s.set(1, 10)
      #|  s.length()
      #|}
    ),
    "'.set()' receiver 's' must be an Array in the subset",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.insert(1)
      #|  m.length()
      #|}
    ),
    "'.insert()' receiver 'm' must be a HashSet in the subset",
  )
}

///|
test "HashMap and HashSet: remove on a non-container is rejected" {
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut n = 1
      #|  n.remove(1)
      #|  n
      #|}
    ),
    "'.remove()' receiver 'n' must be a HashMap or HashSet",
  )
}

///|
test "HashMap: get on a non-HashMap is rejected" {
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let n = 1
      #|  match n.get(0) {
      #|    Some(v) => v
      #|    None => -1
      #|  }
      #|}
    ),
    "'.get()' target: expected an Array, FixedArray, ArrayView, MutArrayView, Bytes or HashMap type",
  )
}
