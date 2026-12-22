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

///|
test "iter take lowers through the remaining-count gate" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3, 4, 5].iter().take(3).collect()
      #|  xs[0] * 100 + xs[1] * 10 + xs[2]
      #|}
    ),
  )
  assert_has(ir, "iter_take_cond")
  assert_has(ir, "iter_array_cond")
}

///|
test "iter drop lowers through the skip loop" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3, 4, 5].iter().drop(2).collect()
      #|  xs[0] * 100 + xs[1] * 10 + xs[2]
      #|}
    ),
  )
  assert_has(ir, "iter_drop_skip")
  assert_has(ir, "iter_drop_skipped")
}

///|
test "iter zip lowers through both cursors" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let pairs = [1, 2, 3].iter().zip([10, 20].iter()).collect()
      #|  pairs[0].0 * 1000 + pairs[0].1 * 100 + pairs[1].0 * 10 + pairs[1].1
      #|}
    ),
  )
  assert_has(ir, "iter_zip_left")
  assert_has(ir, "mb_struct_make_raw")
}

///|
test "iter concat lowers through the first/second switch" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2].iter().concat([3, 4].iter()).collect()
      #|  xs[0] * 1000 + xs[1] * 100 + xs[2] * 10 + xs[3]
      #|}
    ),
  )
  assert_has(ir, "iter_concat_check")
  assert_has(ir, "iter_concat_first")
}

///|
test "iter find_first lowers through the hit/miss drain" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  match [1, 2, 3, 4].iter().find_first((x : Int) => x > 2) {
      #|    Some(v) => v
      #|    None => 0
      #|  }
      #|}
    ),
  )
  assert_has(ir, "iter_find_cond")
  assert_has(ir, "iter_find_found")
  assert_has(ir, "mb_enum_make_raw")
}

///|
test "iter any and all lower through the short-circuit drain" {
  let any_ir = ir_of(
    (
      #|fn f() -> Int {
      #|  if [1, 2, 3].iter().any((x : Int) => x == 2) { 1 } else { 0 }
      #|}
    ),
  )
  assert_has(any_ir, "iter_any_all_cond")
  let all_ir = ir_of(
    (
      #|fn f() -> Int {
      #|  if [1, 2, 3].iter().all((x : Int) => x < 4) { 1 } else { 0 }
      #|}
    ),
  )
  assert_has(all_ir, "iter_any_all_cond")
  assert_has(all_ir, "iter_any_all_decided")
}

///|
test "iter fold lowers through the accumulator loop" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  [1, 2, 3, 4].iter().fold(init=0, (acc : Int, x : Int) => acc + x)
      #|}
    ),
  )
  assert_has(ir, "iter_fold_cond")
  assert_has(ir, "iter_fold_body")
}

///|
test "iter take then map chain lowers nested stages" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3, 4, 5].iter().take(3).map((x : Int) => x * 10).collect()
      #|  xs[0] * 1000 + xs[1] * 100 + xs[2]
      #|}
    ),
  )
  assert_has(ir, "iter_take_cond")
  assert_has(ir, "iter_map")
}

///|
test "iter take on a non-iterator is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3]
      #|  xs.take(2).length()
      #|}
    ),
  )
  assert_has(message, "non-iterator")
}

///|
test "iter take with a non-Int count is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  [1, 2, 3].iter().take(2.5).collect().length()
      #|}
    ),
  )
  assert_has(message, "'.take()' count")
}

///|
test "iter zip with a non-iterator argument is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  [1, 2, 3].iter().zip([4, 5]).collect().length()
      #|}
    ),
  )
  assert_has(message, "'.zip()' argument")
}

///|
test "iter concat with mismatched element types is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  [1, 2].iter().concat(["a"].iter()).collect().length()
      #|}
    ),
  )
  assert_has(message, "does not match the receiver element type")
}

///|
test "iter fold with a wrong closure shape is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  [1, 2, 3].iter().fold(init=0, (acc : Int) => acc + 1)
      #|}
    ),
  )
  assert_has(message, "'.fold()' function must take")
}

///|
test "iter any with a non-Bool predicate is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  if [1, 2, 3].iter().any((x : Int) => x + 1) { 1 } else { 0 }
      #|}
    ),
  )
  assert_has(message, "'.any()' predicate")
}

///|
test "string iter collect lowers through the string cursor" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  "abc".iter().collect().length()
      #|}
    ),
  )
  assert_has(ir, "define i32 @f()")
  assert_has(ir, "iter_string_cond")
  assert_has(ir, "iter_collect_cond")
  assert_has(ir, "mb_array_push_int")
  assert_has(ir, "mb_decref")
}

///|
test "string iter count merges surrogate pairs into one Char" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  "a😀b".iter().count()
      #|}
    ),
  )
  assert_has(ir, "iter_string_cond")
  assert_has(ir, "iter_string_first")
  assert_has(ir, "iter_string_second")
  assert_has(ir, "iter_string_pair")
  assert_has(ir, "iter_string_single")
  assert_has(ir, "iter_count_cond")
}

///|
test "string iter map and filter chain lowers nested stages" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  "abc".iter()
      #|    .map((c : Char) => c.to_int())
      #|    .filter((x : Int) => x >= 98)
      #|    .collect().length()
      #|}
    ),
  )
  assert_has(ir, "iter_string_cond")
  assert_has(ir, "iter_map")
  assert_has(ir, "iter_filter_skip")
}

///|
test "string iter assembles on both architectures" {
  let riscv = riscv_of(
    (
      #|fn f() -> Int {
      #|  "aé😀".iter().collect().length()
      #|}
    ),
  )
  assert_has(riscv, "iter_string_cond")
  assert_has(riscv, "iter_string_pair")
  let aarch64 = aarch64_of(
    (
      #|fn f() -> Int {
      #|  "aé😀".iter().collect().length()
      #|}
    ),
  )
  assert_has(aarch64, "iter_string_cond")
  assert_has(aarch64, "iter_string_pair")
}

///|
test "string iter on a let mut variable lowers through the owned source" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut s = "ab"
      #|  s.iter().collect().length()
      #|}
    ),
  )
  assert_has(ir, "iter_string_cond")
  assert_has(ir, "mb_decref")
}

///|
test "string iter with an Int predicate is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  if "abc".iter().any((c : Char) => c.to_int()) { 1 } else { 0 }
      #|}
    ),
  )
  assert_has(message, "'.any()' predicate")
}

///|
test "string iter map with an Int argument is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  "abc".iter().map((x : Int) => x).collect().length()
      #|}
    ),
  )
  assert_has(message, "'.map()' function must take one Char argument")
}
