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
  assert_has(ir, "moonbit_decref")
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
  assert_has(miss, "moonbit_decref")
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
  assert_has(removed, "moonbit_decref")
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
  assert_has(ir, "moonbit_decref")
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
  assert_has(ir, "moonbit_decref")
  assert_has(ir, "moonbit_make_ref_array_raw")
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
  assert_has(ir, "moonbit_decref")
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
  assert_has(ir, "moonbit_decref")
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
  assert_has(ir, "moonbit_decref")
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
  assert_has(ir, "moonbit_decref")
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
  assert_has(ir, "moonbit_decref")
  assert_has(ir, "moonbit_make_int32_array_raw")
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
  assert_has(ir, "moonbit_decref")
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
  // `Bytes` is now a valid key type (census 69453:41): the seed
  // dedupes through `mb_bytes_equal`.
  let _ = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Bytes, Int] = HashMap([])
      #|  m.length()
      #|}
    ),
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Bytes] = HashMap([])
      #|  m.length()
      #|}
    ),
    "'HashMap' values must be a scalar (Int, UInt, Int64, UInt64, Float, Double, Bool or String) in the subset",
  )
}

///|
test "HashMap: scalar key and value types lower through the parallel arrays" {
  let source =
    #|fn main() -> Int {
    #|  let mut m : HashMap[Double, Int] = HashMap([])
    #|  m.set(1.5, 7)
    #|  match m.get(1.5) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "mb_array_push_double")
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
    "'.get()' target: expected an Array, FixedArray, ArrayView, MutArrayView, Bytes, BytesView, String, StringView, ReadOnlyArray or HashMap type",
  )
}

///|
test "HashMap: clear lowers to fresh empty arrays and drops the old ones" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  m.set(2, 20)
      #|  m.clear()
      #|  m.length()
      #|}
    ),
  )
  assert_has(ir, "moonbit_make_int32_array_raw")
  assert_has(ir, "moonbit_decref")
}

///|
test "HashMap: is_empty and get_or_default lower" {
  let empty = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  if m.is_empty() { 1 } else { 0 }
      #|}
    ),
  )
  assert_has(empty, "moonbit_decref")
  let god = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  m.get_or_default(2, -1)
      #|}
    ),
  )
  assert_has(god, "moonbit_decref")
}

///|
test "HashMap: update lowers through the callback call" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.update(1, (v : Option[Int]) => Some(7))
      #|  m.length()
      #|}
    ),
  )
  assert_has(ir, "moonbit_decref")
  assert_has(ir, "__closure_")
}

///|
test "HashMap: remove_and_get lowers to an Option result" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  match m.remove_and_get(1) {
      #|    Some(v) => v
      #|    None => -1
      #|  }
      #|}
    ),
  )
  assert_has(ir, "moonbit_decref")
}

///|
test "HashMap and HashSet: copy lowers to independent child arrays" {
  let map = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  let c = m.copy()
      #|  c.length()
      #|}
    ),
  )
  assert_has(map, "moonbit_decref")
  let set = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut s : HashSet[Int] = HashSet([])
      #|  s.insert(1)
      #|  let c = s.copy()
      #|  c.length()
      #|}
    ),
  )
  assert_has(set, "moonbit_decref")
}

///|
test "HashMap: iter/keys/values lower through the drain" {
  let pairs = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  m.set(2, 20)
      #|  m.iter().count()
      #|}
    ),
  )
  assert_has(pairs, "iter_pair_cond")
  assert_has(pairs, "iter_count_cond")
  let keys = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  m.keys().collect().length()
      #|}
    ),
  )
  assert_has(keys, "iter_array_cond")
  let values = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  m.values().collect().length()
      #|}
    ),
  )
  assert_has(values, "iter_array_cond")
}

///|
test "HashSet: iter lowers through the drain" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut s : HashSet[Int] = HashSet([])
      #|  s.insert(1)
      #|  s.insert(2)
      #|  s.iter().count()
      #|}
    ),
  )
  assert_has(ir, "iter_array_cond")
  assert_has(ir, "iter_count_cond")
}

///|
test "HashMap: keys collect assembles on both architectures" {
  let riscv = riscv_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  m.keys().collect().length()
      #|}
    ),
  )
  assert_has(riscv, "iter_array_cond")
  let aarch64 = aarch64_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  m.keys().collect().length()
      #|}
    ),
  )
  assert_has(aarch64, "iter_array_cond")
}

///|
test "Array clear empties a let mut binding" {
  let source =
    #|fn cleared_len() -> Int32 {
    #|  let mut xs = [1, 2, 3]
    #|  xs.clear()
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "moonbit_make_int32_array_raw")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "HashMap and HashSet: clear/is_empty on a non-container is rejected" {
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let xs = [1, 2]
      #|  xs.clear()
      #|  xs.length()
      #|}
    ),
    "'.clear()' receiver 'xs' must be a 'let mut' variable in the subset",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut n = 1
      #|  n.clear()
      #|  n
      #|}
    ),
    "'.clear()' receiver 'n' must be a HashMap or HashSet in the subset",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut n = 1
      #|  if n.is_empty() { 1 } else { 0 }
      #|}
    ),
    "'.is_empty()' is only supported on Array, FixedArray, ArrayView, MutArrayView, Bytes, BytesView, HashMap and HashSet in the subset",
  )
}

///|
test "HashMap: update with a wrong callback shape is rejected" {
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.update(1, (v : Int) => v + 1)
      #|  m.length()
      #|}
    ),
    "'.update()' function must be a ( Option[Int] ) -> Option[Int] function",
  )
  expect_failure(
    (
      #|fn f(m : HashMap[Int, Int]) -> Int {
      #|  m.update(1, (v : Option[Int]) => Some(1))
      #|  m.length()
      #|}
    ),
    "'.update()' receiver 'm' must be a 'let mut' variable in the subset",
  )
}

///|
test "HashMap: get_or_default on a non-HashMap is rejected" {
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut s : HashSet[Int] = HashSet([])
      #|  s.get_or_default(1, 0)
      #|}
    ),
    "'.get_or_default()' target: expected a HashMap type",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.get_or_default(1, "x")
      #|}
    ),
    "argument of '.get_or_default'",
  )
}

///|
test "HashMap: keys/values on a non-HashMap are rejected" {
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut s : HashSet[Int] = HashSet([])
      #|  s.keys().count()
      #|}
    ),
    "'.keys()' target: expected a HashMap type",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let xs = [1, 2]
      #|  xs.values().count()
      #|}
    ),
    "'.values()' target: expected a HashMap type",
  )
}

///|
test "HashMap and HashSet: remove_and_get and copy on wrong receivers are rejected" {
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut s : HashSet[Int] = HashSet([])
      #|  match s.remove_and_get(1) {
      #|    Some(v) => v
      #|    None => -1
      #|  }
      #|}
    ),
    "'.remove_and_get()' receiver 's' must be a HashMap in the subset",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let n = 1
      #|  n.copy()
      #|}
    ),
    "'.copy()' target: expected an Array, FixedArray, HashMap or HashSet type",
  )
}

///|
test "HashSet: union lowers to a fresh set scan" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut a : HashSet[Int] = HashSet([])
      #|  a.insert(1)
      #|  a.insert(2)
      #|  let mut b : HashSet[Int] = HashSet([])
      #|  b.insert(2)
      #|  b.insert(3)
      #|  let u = a.union(b)
      #|  u.length()
      #|}
    ),
  )
  assert_has(ir, "set_algebra_cond")
  assert_has(ir, "moonbit_decref")
}

///|
test "HashSet: intersection lowers to a filtered self scan" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut a : HashSet[Int] = HashSet([])
      #|  a.insert(1)
      #|  a.insert(2)
      #|  let mut b : HashSet[Int] = HashSet([])
      #|  b.insert(2)
      #|  b.insert(3)
      #|  let i = a.intersection(b)
      #|  i.length()
      #|}
    ),
  )
  assert_has(ir, "set_algebra_cond")
  assert_has(ir, "set_algebra_keep")
}

///|
test "HashSet: difference lowers to a filtered self scan" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut a : HashSet[Int] = HashSet([])
      #|  a.insert(1)
      #|  a.insert(2)
      #|  let mut b : HashSet[Int] = HashSet([])
      #|  b.insert(2)
      #|  b.insert(3)
      #|  let d = a.difference(b)
      #|  d.length()
      #|}
    ),
  )
  assert_has(ir, "set_algebra_cond")
  assert_has(ir, "set_algebra_drop")
}

///|
test "HashSet: symmetric_difference lowers to two scans" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut a : HashSet[Int] = HashSet([])
      #|  a.insert(1)
      #|  a.insert(2)
      #|  let mut b : HashSet[Int] = HashSet([])
      #|  b.insert(2)
      #|  b.insert(3)
      #|  let s = a.symmetric_difference(b)
      #|  s.length()
      #|}
    ),
  )
  assert_has(ir, "set_algebra_cond")
  assert_has(ir, "set_algebra_other_cond")
}

///|
test "HashSet: is_disjoint/is_subset/is_superset lower to a scan" {
  for
    src in [
      (
        #|fn main() -> Int {
        #|  let mut a : HashSet[Int] = HashSet([])
        #|  a.insert(1)
        #|  let mut b : HashSet[Int] = HashSet([])
        #|  b.insert(2)
        #|  if a.is_disjoint(b) { 1 } else { 0 }
        #|}
      ),
      (
        #|fn main() -> Int {
        #|  let mut a : HashSet[Int] = HashSet([])
        #|  a.insert(1)
        #|  let mut b : HashSet[Int] = HashSet([])
        #|  b.insert(1)
        #|  b.insert(2)
        #|  if a.is_subset(b) { 1 } else { 0 }
        #|}
      ),
      (
        #|fn main() -> Int {
        #|  let mut a : HashSet[Int] = HashSet([])
        #|  a.insert(1)
        #|  a.insert(2)
        #|  let mut b : HashSet[Int] = HashSet([])
        #|  b.insert(1)
        #|  if a.is_superset(b) { 1 } else { 0 }
        #|}
      ),
    ] {
    assert_has(ir_of(src), "set_predicate_cond")
  }
}

///|
test "HashSet: set-algebra predicates and operations on mismatched types are rejected" {
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut a : HashSet[Int] = HashSet([])
      #|  let mut b : HashSet[String] = HashSet([])
      #|  a.union(b).length()
      #|}
    ),
    "'.union()' argument: expected HashSet[Int], found HashSet[String]",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut a : HashSet[Int] = HashSet([])
      #|  let mut b : HashMap[Int, Int] = HashMap([])
      #|  a.union(b).length()
      #|}
    ),
    "'.union()' argument: expected a HashSet type",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut a : HashSet[Int] = HashSet([])
      #|  let mut b : HashSet[String] = HashSet([])
      #|  if a.is_subset(b) { 1 } else { 0 }
      #|}
    ),
    "'.is_subset()' argument: expected HashSet[Int], found HashSet[String]",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let xs = [1, 2]
      #|  let mut b : HashSet[Int] = HashSet([])
      #|  xs.union(b).length()
      #|}
    ),
    "'.union()' target: expected a HashSet type",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut a : HashSet[Int] = HashSet([])
      #|  let mut b : HashSet[Int] = HashSet([])
      #|  let u = a.union(1)
      #|  u.length()
      #|}
    ),
    "'.union()' argument: expected a HashSet type",
  )
}

///|
test "HashMap: merge lowers to a copy plus upsert scan" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut a : HashMap[Int, Int] = HashMap([])
      #|  a.set(1, 10)
      #|  let mut b : HashMap[Int, Int] = HashMap([])
      #|  b.set(1, 99)
      #|  b.set(2, 20)
      #|  let m = a.merge(b)
      #|  m.length()
      #|}
    ),
  )
  assert_has(ir, "map_merge_cond")
  assert_has(ir, "map_merge_hit")
  assert_has(ir, "map_merge_miss")
  assert_has(ir, "moonbit_decref")
}

///|
test "HashMap: merge on mismatched types is rejected" {
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut a : HashMap[Int, Int] = HashMap([])
      #|  let mut b : HashMap[String, Int] = HashMap([])
      #|  a.merge(b).length()
      #|}
    ),
    "'.merge()' argument: expected HashMap[Int, Int], found HashMap[String, Int]",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut a : HashMap[Int, Int] = HashMap([])
      #|  let mut s : HashSet[Int] = HashSet([])
      #|  a.merge(s).length()
      #|}
    ),
    "'.merge()' argument: expected a HashMap type",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let xs = [1, 2]
      #|  let mut b : HashMap[Int, Int] = HashMap([])
      #|  xs.merge(b).length()
      #|}
    ),
    "'.merge()' target: expected a HashMap type",
  )
}

///|
test "HashMap: retain lowers through the predicate call" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  m.set(2, 20)
      #|  m.retain((k : Int, v : Int) => v > 10)
      #|  m.length()
      #|}
    ),
  )
  assert_has(ir, "map_retain_cond")
  assert_has(ir, "__closure_")
  assert_has(ir, "moonbit_decref")
}

///|
test "HashSet: retain lowers through the predicate call" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut s : HashSet[Int] = HashSet([])
      #|  s.insert(1)
      #|  s.insert(2)
      #|  s.retain((x : Int) => x > 1)
      #|  s.length()
      #|}
    ),
  )
  assert_has(ir, "set_retain_cond")
  assert_has(ir, "__closure_")
  assert_has(ir, "moonbit_decref")
}

///|
test "HashMap and HashSet: retain on a non-container or with a wrong predicate is rejected" {
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut n = 1
      #|  n.retain((x : Int) => true)
      #|  n
      #|}
    ),
    "'.retain()' receiver 'n' must be a HashMap or HashSet in the subset",
  )
  expect_failure(
    (
      #|fn f(m : HashMap[Int, Int]) -> Int {
      #|  m.retain((k : Int, v : Int) => true)
      #|  m.length()
      #|}
    ),
    "'.retain()' receiver 'm' must be a 'let mut' variable in the subset",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.retain((v : Int) => true)
      #|  m.length()
      #|}
    ),
    "'.retain()' predicate must be a ( Int, Int ) -> Bool function",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut s : HashSet[Int] = HashSet([])
      #|  s.retain((x : Int) => 1)
      #|  s.length()
      #|}
    ),
    "'.retain()' predicate must be a ( Int ) -> Bool function",
  )
}

///|
test "HashMap: get_or_init lowers the initializer call on a miss" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  m.get_or_init(1, () => 99) + m.get_or_init(2, () => 42)
      #|}
    ),
  )
  assert_has(ir, "map_get_or_init_hit")
  assert_has(ir, "__closure_")
  assert_has(ir, "moonbit_decref")
}

///|
test "HashMap: update_or_default lowers the update call on a hit" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  m.update_or_default(1, 0, (v : Int) => v + 1)
      #|  m.update_or_default(2, 5, (v : Int) => v + 1)
      #|  m.length()
      #|}
    ),
  )
  assert_has(ir, "map_update_or_default_hit")
  assert_has(ir, "__closure_")
  assert_has(ir, "moonbit_decref")
}

///|
test "HashMap: each lowers the callback scan" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  let mut total = 0
      #|  m.each((k : Int, v : Int) => { total = total + k + v })
      #|  total
      #|}
    ),
  )
  assert_has(ir, "map_each_cond")
  assert_has(ir, "__closure_")
  assert_has(ir, "moonbit_decref")
}

///|
test "HashMap: filter lowers to a fresh map scan" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  m.set(2, 20)
      #|  let f = m.filter((k : Int, v : Int) => v > 10)
      #|  f.length()
      #|}
    ),
  )
  assert_has(ir, "map_filter_cond")
  assert_has(ir, "__closure_")
  assert_has(ir, "moonbit_decref")
}

///|
test "HashMap: to_array lowers to a fresh tuple array" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.set(1, 10)
      #|  let arr = m.to_array()
      #|  arr.length()
      #|}
    ),
  )
  assert_has(ir, "map_to_array_cond")
  assert_has(ir, "moonbit_decref")
}

///|
test "HashMap: from_iter lowers through the pull drain" {
  let ir = ir_of(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap::from_iter([(1, 10), (2, 20)].iter())
      #|  m.length()
      #|}
    ),
  )
  assert_has(ir, "map_from_iter_cond")
  assert_has(ir, "moonbit_decref")
}

///|
test "HashMap: new methods reject wrong receivers and callback shapes" {
  expect_failure(
    (
      #|fn f(m : HashMap[Int, Int]) -> Int {
      #|  m.get_or_init(1, () => 0)
      #|}
    ),
    "'.get_or_init()' receiver 'm' must be a 'let mut' variable in the subset",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.get_or_init(1, (x : Int) => x)
      #|  m.length()
      #|}
    ),
    "'.get_or_init()' initializer must be a () -> Int function",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.update_or_default(1, 0, (v : Int) => "x")
      #|  m.length()
      #|}
    ),
    "'.update_or_default()' function must be a ( Int ) -> Int function",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.each((k : Int) => ())
      #|  m.length()
      #|}
    ),
    "'.each()' function must be a ( Int, Int ) -> Unit function",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap([])
      #|  m.filter((k : Int) => true)
      #|  m.length()
      #|}
    ),
    "'.filter()' predicate must be a ( Int, Int ) -> Bool function",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut s : HashSet[Int] = HashSet([])
      #|  s.to_array().length()
      #|  HashMap::from_iter([1, 2].iter())
      #|}
    ),
    "'HashMap::from_iter' expects a HashMap type context, found Int",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let mut m : HashMap[Int, Int] = HashMap::from_iter([1, 2].iter())
      #|  m.length()
      #|}
    ),
    "'HashMap::from_iter' argument: expected an Iter type",
  )
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let n = 1
      #|  n.to_array().length()
      #|}
    ),
    "'.to_array()' is only supported on HashMap, HashSet and Bytes in the subset",
  )
}

///|
test "plain let HashMap set mutates the map in place" {
  // The map object is a heap value, so `let mut` is not required
  // for `.set()` on a plain `let` binding.
  let source =
    #|fn run() -> Unit {
    #|  let m : HashMap[Int, Int] = HashMap([])
    #|  m.set(1, 2)
    #|  let _ = m
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @run()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "plain let HashMap set inside a test block" {
  // Test blocks check through `check_test_body`, which sets
  // `ctx.current_body` so the plain-`let` fallback applies there
  // too (capacity_wbtest corpus shape).
  let source =
    #|test "set in a test block" {
    #|  let map : HashMap[String, Int32] = HashMap([])
    #|  map.set("a", 1)
    #|  let _ = map
    #|}
  // `compile_ir` ignores test blocks; the test-main entry checks
  // them, which is where the `current_body` fix applies.
  let ir = @frontend.compile_test_main(source).to_string()
  assert_has(ir, "define void @mbtest_0")
}
