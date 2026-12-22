///|
test "iter map collect lowers through the lazy drain" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3, 4]
      #|  let doubled = xs.iter().map((x : Int) => x * 2).collect()
      #|  doubled[0] * 1000 + doubled[1] * 100 + doubled[2] * 10 + doubled[3]
      #|}
    ),
  )
  assert_has(ir, "define i32 @f()")
  assert_has(ir, "iter_collect_cond")
  assert_has(ir, "iter_map")
  assert_has(ir, "iter_array_cond")
  assert_has(ir, "mb_array_push_int")
  assert_has(ir, "mb_decref")
}

///|
test "iter filter length lowers through the skip loop" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3, 4, 5, 6]
      #|  xs.iter().filter((x : Int) => x % 2 == 0).length()
      #|}
    ),
  )
  assert_has(ir, "iter_count_cond")
  assert_has(ir, "iter_filter_skip")
  assert_has(ir, "iter_filter_kept")
  assert_has(ir, "iter_filter_reject")
}

///|
test "range collect lowers through the range cursor" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = (0..<5).collect()
      #|  xs[0] * 1000 + xs[1] * 100 + xs[2] * 10 + xs[3] * 1
      #|}
    ),
  )
  assert_has(ir, "iter_collect_cond")
  assert_has(ir, "iter_range_cond")
  assert_has(ir, "mb_array_push_int")
}

///|
test "range inclusive and reverse collect lower" {
  let inc = ir_of(
    (
      #|fn inc() -> Int {
      #|  let xs = (2..=5).collect()
      #|  xs[0] * 1000 + xs[1] * 100 + xs[2] * 10 + xs[3]
      #|}
    ),
  )
  assert_has(inc, "iter_range_cond")
  assert_has(inc, "icmp sle")
  let rev = ir_of(
    (
      #|fn rev() -> Int {
      #|  let xs = (5>..1).collect()
      #|  xs[0] * 1000 + xs[1] * 100 + xs[2] * 10 + xs[3]
      #|}
    ),
  )
  assert_has(rev, "iter_range_cond")
  assert_has(rev, "icmp sgt")
}

///|
test "chained map filter collect lowers nested stages" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3, 4, 5, 6]
      #|  let kept = xs.iter()
      #|    .map((x : Int) => x * 10)
      #|    .filter((x : Int) => x >= 30)
      #|    .collect()
      #|  kept[0] * 1000 + kept[1] * 100 + kept[2] * 10 + kept[3]
      #|}
    ),
  )
  assert_has(ir, "iter_map")
  assert_has(ir, "iter_filter_skip")
  assert_has(ir, "mb_array_push_int")
}

///|
test "iter chain assembles on both architectures" {
  let riscv = riscv_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3, 4, 5, 6]
      #|  xs.iter().filter((x : Int) => x % 2 == 0).count()
      #|}
    ),
  )
  assert_has(riscv, "iter_filter_skip")
  let aarch64 = aarch64_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3, 4, 5, 6]
      #|  xs.iter().filter((x : Int) => x % 2 == 0).count()
      #|}
    ),
  )
  assert_has(aarch64, "iter_filter_skip")
}

///|
test "binding an Iter value is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  let it = [1, 2, 3].iter()
      #|  it.count()
      #|}
    ),
  )
  assert_has(message, "single-pass")
}

///|
test "Iter type annotation is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Iter[Int] {
      #|  [1, 2, 3].iter()
      #|}
    ),
  )
  assert_has(message, "Iter")
}

///|
test "collect on a non-iterator is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3]
      #|  xs.collect()
      #|}
    ),
  )
  assert_has(message, ".collect()")
}

///|
test "iter map with wrong closure arity is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  [1, 2, 3].iter().map((x : Int, y : Int) => x + y).collect().length()
      #|}
    ),
  )
  assert_has(message, "'.map()' function must take one")
}

///|
test "range with non-Int bound is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  (0.0..<5.0).collect().length()
      #|}
    ),
  )
  assert_has(message, "range start")
}
