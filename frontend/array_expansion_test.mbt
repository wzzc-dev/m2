///|
/// Array expansion smoke tests (`rev`/`rev_in_place`/`sort`/`copy`/
/// `contains_all`/`concat`). The dual-arch acceptance rows in
/// `c/expected.txt` carry the hand-computed numeric expectations;
/// these tests pin the IR shape (allocation + copy loops, swap loop,
/// insertion-sort loops, nested scan) and the rejection rules
/// (core has no `reverse`/`concat`/`contains_all`/`sort_by`, and
/// `rev_in_place`/`sort` need a `let mut` receiver of a sortable
/// scalar type).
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
  assert_has(ir, "mb_array_make_raw")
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
  assert_has(ir, "mb_ref_array_make_raw")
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
test "core spellings reverse, sort_by and sort_by_key are rejected" {
  expect_failure(
    (
      #|fn f() -> Array[Int] {
      #|  [1, 2].reverse()
      #|}
    ),
    "reverse",
  )
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let mut xs = [3, 1, 2]
      #|  xs.sort_by((a : Int, b : Int) => a - b)
      #|  xs[0]
      #|}
    ),
    "sort_by",
  )
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let mut xs = [3, 1, 2]
      #|  xs.sort_by_key((x : Int) => -x)
      #|  xs[0]
      #|}
    ),
    "sort_by_key",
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
