///|
/// Array expansion smoke tests (`rev`/`rev_in_place`/`sort`/
/// `sort_by`/`copy`/`contains_all`/`concat`). The dual-arch
/// acceptance rows in `c/expected.txt` carry the hand-computed
/// numeric expectations; these tests pin the IR shape (allocation +
/// copy loops, swap loop, insertion-sort loops, nested scan) and
/// the rejection rules (core has no `reverse`/`concat`/
/// `contains_all`, `sort`/`sort_by` need a `let mut` receiver of a
/// scalar element type, and the `sort_by` comparator must be a
/// `(T, T) -> Int` function).
test "rev lowers to a fresh array filled in reverse order" {
  let ir = ir_of(
    (
      #|fn f() -> Array[Int] {
      #|  [1, 2, 3].rev()
      #|}
    ),
  )
  assert_has(ir, "rev_cond")
  assert_has(ir, "rev_body")
  assert_has(ir, "moonbit_make_int32_array_raw")
}

///|
test "rev_in_place lowers to a swap loop on the slot's array" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut xs = [1, 2, 3]
      #|  xs.rev_in_place()
      #|  xs[0]
      #|}
    ),
  )
  assert_has(ir, "rev_in_place_cond")
  assert_has(ir, "rev_in_place_body")
}

///|
test "sort lowers to nested insertion-sort loops" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut xs = [3, 1, 2]
      #|  xs.sort()
      #|  xs[0]
      #|}
    ),
  )
  assert_has(ir, "sort_outer_cond")
  assert_has(ir, "sort_inner_cond")
  assert_has(ir, "sort_inner_check")
}

///|
test "copy lowers to a fresh array copy loop" {
  let ir = ir_of(
    (
      #|fn f() -> Array[String] {
      #|  ["a", "bb"].copy()
      #|}
    ),
  )
  assert_has(ir, "copy_cond")
  assert_has(ir, "moonbit_make_ref_array_raw")
}

///|
test "contains_all lowers to a nested scan" {
  let ir = ir_of(
    (
      #|fn f() -> Bool {
      #|  [1, 2, 3].contains_all([3, 1])
      #|}
    ),
  )
  assert_has(ir, "contains_all_outer_cond")
  assert_has(ir, "contains_all_inner_cond")
}

///|
test "concat lowers to two copy passes over a fresh array" {
  let ir = ir_of(
    (
      #|fn f() -> Array[Int] {
      #|  [1, 2].concat([3])
      #|}
    ),
  )
  assert_has(ir, "concat_first_cond")
  assert_has(ir, "concat_second_cond")
}

///|
test "rev_in_place and sort require a let mut receiver" {
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2]
      #|  xs.rev_in_place()
      #|  xs[0]
      #|}
    ),
    "rev_in_place",
  )
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2]
      #|  xs.sort()
      #|  xs[0]
      #|}
    ),
    "sort",
  )
}

///|
test "sort rejects non-scalar element types" {
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let mut xs = ["b", "a"]
      #|  xs.sort()
      #|  xs.length()
      #|}
    ),
    "sort",
  )
}

///|
test "core spelling reverse is rejected" {
  expect_failure(
    (
      #|fn f() -> Array[Int] {
      #|  [1, 2].reverse()
      #|}
    ),
    "reverse",
  )
}

///|
test "sort_by_key lowers to nested insertion-sort loops with a key call" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut xs = [3, 1, 2]
      #|  xs.sort_by_key((x : Int) => -x)
      #|  xs[0]
      #|}
    ),
  )
  assert_has(ir, "sort_by_key_outer_cond")
  assert_has(ir, "sort_by_key_inner_cond")
  assert_has(ir, "sort_by_key_inner_check")
  assert_has(ir, "mb_regular_make_raw")
  assert_has(ir, "call")
}

///|
test "sort_by_key accepts a FixedArray receiver" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut xs : FixedArray[Int] = [3, 1, 2]
      #|  xs.sort_by_key((x : Int) => -x)
      #|  xs[0]
      #|}
    ),
  )
  assert_has(ir, "sort_by_key_outer_cond")
  assert_has(ir, "sort_by_key_inner_check")
}

///|
test "sort and sort_by accept a FixedArray receiver" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut xs : FixedArray[Int] = [3, 1, 2]
      #|  xs.sort()
      #|  xs[0]
      #|}
    ),
  )
  assert_has(ir, "sort_outer_cond")
  assert_has(ir, "sort_inner_check")
  let ir_by = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut xs : FixedArray[Int] = [3, 1, 2]
      #|  xs.sort_by((a : Int, b : Int) => a - b)
      #|  xs[0]
      #|}
    ),
  )
  assert_has(ir_by, "sort_by_outer_cond")
  assert_has(ir_by, "sort_by_inner_check")
}

///|
test "sort_by_key rejects a non-scalar key type" {
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let mut xs = [3, 1, 2]
      #|  xs.sort_by_key((x : Int) => "k")
      #|  xs[0]
      #|}
    ),
    "sort_by_key",
  )
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let mut xs = [(3, "a"), (1, "b")]
      #|  xs.sort_by_key((t : (Int, String)) => t.1)
      #|  xs[0].0
      #|}
    ),
    "sort_by_key",
  )
}

///|
test "sort_by lowers to nested insertion-sort loops with a comparator call" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut xs = [3, 1, 2]
      #|  xs.sort_by((a : Int, b : Int) => a - b)
      #|  xs[0]
      #|}
    ),
  )
  assert_has(ir, "sort_by_outer_cond")
  assert_has(ir, "sort_by_inner_cond")
  assert_has(ir, "sort_by_inner_check")
  assert_has(ir, "mb_regular_make_raw")
  assert_has(ir, "call")
}

///|
test "sort_by accepts a named closure value as the comparator" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let cmp_desc = fn(a : Int, b : Int) -> Int { b - a }
      #|  let mut xs = [1, 3, 2]
      #|  xs.sort_by(cmp_desc)
      #|  xs[0]
      #|}
    ),
  )
  assert_has(ir, "sort_by_inner_check")
}

///|
test "sort_by accepts a capturing inline closure" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let bias = 0
      #|  let mut xs = [3, 1, 2]
      #|  xs.sort_by((a : Int, b : Int) => a - b + bias)
      #|  xs[0]
      #|}
    ),
  )
  assert_has(ir, "sort_by_inner_check")
}

///|
test "sort_by requires a let mut array receiver" {
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2]
      #|  xs.sort_by((a : Int, b : Int) => a - b)
      #|  xs[0]
      #|}
    ),
    "sort_by",
  )
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let mut s = "abc"
      #|  s.sort_by((a : Int, b : Int) => a - b)
      #|  0
      #|}
    ),
    "sort_by",
  )
  expect_failure(
    (
      #|fn f() -> Int {
      #|  [3, 1, 2].sort_by((a : Int, b : Int) => a - b)
      #|}
    ),
    "sort_by",
  )
}

///|
test "sort_by accepts non-scalar element types" {
  // The element type is unrestricted: the comparator takes
  // ownership of its (incref'd) element copies, so counted
  // elements such as `String` sort through the same insertion
  // sort as scalars.
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut xs = ["b", "a"]
      #|  xs.sort_by((a : String, b : String) => 0)
      #|  xs.length()
      #|}
    ),
  )
  assert_has(ir, "sort_by_outer_cond")
  assert_has(ir, "sort_by_inner_check")
}

///|
test "sort_by rejects a comparator with the wrong shape" {
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let mut xs = [3, 1, 2]
      #|  xs.sort_by((a : Int, b : Int) => a < b)
      #|  xs[0]
      #|}
    ),
    "sort_by",
  )
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let mut xs = [3, 1, 2]
      #|  xs.sort_by((a : Int64, b : Int64) => 0)
      #|  xs[0]
      #|}
    ),
    "sort_by",
  )
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let mut xs = [3, 1, 2]
      #|  xs.sort_by((a : Int) => a)
      #|  xs[0]
      #|}
    ),
    "sort_by",
  )
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let mut xs = [3, 1, 2]
      #|  xs.sort_by(42)
      #|  xs[0]
      #|}
    ),
    "sort_by",
  )
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let mut xs = [3, 1, 2]
      #|  xs.sort_by((a : Int, b : Int) => a - b, (a : Int, b : Int) => a - b)
      #|  xs[0]
      #|}
    ),
    "sort_by",
  )
}

///|
test "copy, rev and concat reject non-array receivers" {
  expect_failure(
    (
      #|fn f() -> Int {
      #|  "abc".copy().length()
      #|}
    ),
    "copy",
  )
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let n = 42
      #|  n.rev().length()
      #|}
    ),
    "rev",
  )
  expect_failure(
    (
      #|fn f() -> Int {
      #|  [1, 2].concat("no")
      #|}
    ),
    "concat",
  )
}
