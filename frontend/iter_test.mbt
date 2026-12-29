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
  assert_has(ir, "moonbit_decref")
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
test "binding an Iter value lowers through a persistent cursor" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let it = [1, 2, 3].iter()
      #|  it.count()
      #|}
    ),
  )
  assert_has(ir, "iter_count_cond")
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
  assert_has(ir, "mb_regular_make_raw")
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
  assert_has(ir, "mb_regular_make_raw_tagged")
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
test "iter take on a plain Array variable auto-iterates" {
  // A bare `Array` variable receiver is wrapped as an iterator
  // (`check_iter_receiver`), so `xs.take(2)` is the same lazy
  // stage as `xs.iter().take(2)`.
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3]
      #|  xs.take(2).collect().length()
      #|}
    ),
  )
  assert_has(ir, "iter_take_cond")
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
test "iter zip with a plain Array argument auto-iterates" {
  // The argument goes through `check_iter_receiver` too, so a
  // plain `Array` literal zips element-wise like its `.iter()`
  // form.
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  [1, 2, 3].iter().zip([10, 20]).collect().length()
      #|}
    ),
  )
  assert_has(ir, "iter_zip_left")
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
  assert_has(ir, "moonbit_decref")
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
  assert_has(ir, "moonbit_decref")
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

///|
test "iter take_while lowers through the done gate" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3, 4, 5].iter().take_while((x : Int) => x < 4).collect()
      #|  xs[0] * 100 + xs[1] * 10 + xs[2]
      #|}
    ),
  )
  assert_has(ir, "iter_take_while_check")
  assert_has(ir, "iter_take_while_pull")
  assert_has(ir, "iter_take_while_fail")
}

///|
test "iter drop_while lowers through the skip loop" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3, 4, 5].iter().drop_while((x : Int) => x < 3).collect()
      #|  xs[0] * 100 + xs[1] * 10 + xs[2]
      #|}
    ),
  )
  assert_has(ir, "iter_drop_while_check")
  assert_has(ir, "iter_drop_while_cond")
  assert_has(ir, "iter_drop_while_plain")
}

///|
test "iter filter_map lowers through the Some/None test" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let f = fn(x : Int) -> Option[Int] { if x % 2 == 0 { Some(x * 10) } else { None } }
      #|  let xs = [1, 2, 3, 4].iter().filter_map(f).collect()
      #|  xs[0] * 100 + xs[1]
      #|}
    ),
  )
  assert_has(ir, "iter_filter_map_skip")
  assert_has(ir, "iter_filter_map_some")
  assert_has(ir, "iter_filter_map_none")
}

///|
test "iter flat_map lowers through the inner-array cursor" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3].iter().flat_map((x : Int) => [x, x * 10].iter()).collect()
      #|  xs[0] * 100000 + xs[1] * 10000 + xs[2] * 1000 + xs[3] * 100 + xs[4] * 10 + xs[5]
      #|}
    ),
  )
  assert_has(ir, "iter_flat_map_check")
  assert_has(ir, "iter_flat_map_advance")
  assert_has(ir, "iter_flat_map_outer")
  assert_has(ir, "iter_collect_cond")
}

///|
test "Int64 range collect lowers through the i64 range cursor" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = (1L..<5L).collect()
      #|  let mut total : Int64 = 0L
      #|  for v in xs {
      #|    total = total + v
      #|  }
      #|  total.to_string().length() * 100 + xs.length()
      #|}
    ),
  )
  assert_has(ir, "iter_range_cond")
  assert_has(ir, "i64")
}

///|
test "iter take_while with a non-Bool predicate is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  [1, 2, 3].iter().take_while((x : Int) => x + 1).collect().length()
      #|}
    ),
  )
  assert_has(message, "'.take_while()' function must take one")
}

///|
test "iter filter_map with a non-Option return is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  [1, 2, 3].iter().filter_map((x : Int) => x * 2).collect().length()
      #|}
    ),
  )
  assert_has(message, "'.filter_map()' function must return an Option type")
}

///|
test "iter flat_map with a non-Iter return is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  [1, 2, 3].iter().flat_map((x : Int) => [x]).collect().length()
      #|}
    ),
  )
  assert_has(message, "'.flat_map()' function must return an Iter type")
}

///|
test "range with mixed Int and Int64 bounds is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  (0L..<5).collect().length()
      #|}
    ),
  )
  assert_has(message, "range start and end must both be Int or both be Int64")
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

///|
test "iter map_while lowers through the done gate" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let f = fn(x : Int) -> Option[Int] { if x < 4 { Some(x * 10) } else { None } }
      #|  let xs = [1, 2, 3, 4, 5].iter().map_while(f).collect()
      #|  xs[0] * 100 + xs[1] * 10 + xs[2]
      #|}
    ),
  )
  assert_has(ir, "iter_map_while_check")
  assert_has(ir, "iter_map_while_pull")
  assert_has(ir, "iter_map_while_some")
  assert_has(ir, "iter_map_while_none")
}

///|
test "iter map_while assembles on both architectures" {
  let riscv = riscv_of(
    (
      #|fn f() -> Int {
      #|  let f = fn(x : Int) -> Option[Int] { if x != 3 { Some(x) } else { None } }
      #|  [1, 2, 3, 4].iter().map_while(f).count()
      #|}
    ),
  )
  assert_has(riscv, "iter_map_while_check")
  assert_has(riscv, "iter_map_while_none")
  let aarch64 = aarch64_of(
    (
      #|fn f() -> Int {
      #|  let f = fn(x : Int) -> Option[Int] { if x != 3 { Some(x) } else { None } }
      #|  [1, 2, 3, 4].iter().map_while(f).count()
      #|}
    ),
  )
  assert_has(aarch64, "iter_map_while_check")
  assert_has(aarch64, "iter_map_while_none")
}

///|
test "iter map_while then map chain lowers nested stages" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let f = fn(x : Int) -> Option[Int] { if x < 4 { Some(x) } else { None } }
      #|  let xs = [1, 2, 3, 4, 5].iter().map_while(f).map((x : Int) => x * 10).collect()
      #|  xs[0] * 100 + xs[1] * 10 + xs[2]
      #|}
    ),
  )
  assert_has(ir, "iter_map_while_check")
  assert_has(ir, "iter_map")
}

///|
test "iter take_while then map_while chain lowers nested stages" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let f = fn(x : Int) -> Option[Int] { if x != 3 { Some(x * 2) } else { None } }
      #|  let xs = [1, 2, 3, 4, 5].iter().take_while((x : Int) => x < 5).map_while(f).collect()
      #|  xs[0] * 100 + xs[1]
      #|}
    ),
  )
  assert_has(ir, "iter_take_while_check")
  assert_has(ir, "iter_map_while_check")
}

///|
test "iter map_while with a non-Option return is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  [1, 2, 3].iter().map_while((x : Int) => x * 2).collect().length()
      #|}
    ),
  )
  assert_has(message, "'.map_while()' function must return an Option type")
}

///|
test "iter map_while with a wrong-typed argument is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  let f = fn(x : String) -> Option[Int] { Some(1) }
      #|  [1, 2, 3].iter().map_while(f).collect().length()
      #|}
    ),
  )
  assert_has(message, "'.map_while()' function must take one Int argument")
}

///|
test "iter map_while on a plain Array variable auto-iterates" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3]
      #|  let f = fn(x : Int) -> Option[Int] { Some(x) }
      #|  xs.map_while(f).collect().length()
      #|}
    ),
  )
  assert_has(ir, "iter_map_while_check")
}

///|
test "iter2 Array collect lowers through the indexed pull" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [10, 20, 30].iter2().collect()
      #|  xs[0].0 * 1000 + xs[1].0 * 100 + xs[2].0 * 10 + xs[2].1
      #|}
    ),
  )
  assert_has(ir, "iter_indexed_cond")
  assert_has(ir, "iter_collect_cond")
  assert_has(ir, "mb_regular_make_raw")
  assert_has(ir, "mb_array_push_ref")
}

///|
test "iter2 ArrayView collect lowers through the indexed view pull" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let v = [10, 20, 30, 40][1:4]
      #|  let xs = v.iter2().collect()
      #|  xs[0].0 * 1000 + xs[1].0 * 100 + xs[2].0 * 10 + xs[2].1
      #|}
    ),
  )
  assert_has(ir, "iter_indexed_view_cond")
  assert_has(ir, "iter_collect_cond")
  assert_has(ir, "mb_regular_make_raw")
  assert_has(ir, "moonbit_decref")
}

///|
test "iter2 MutArrayView collect lowers through the indexed view pull" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut xs = [10, 20, 30, 40]
      #|  let mut v = xs.mut_view(start=1, end=4)
      #|  let ys = v.iter2().collect()
      #|  ys[0].0 * 1000 + ys[1].0 * 100 + ys[2].0 * 10 + ys[2].1
      #|}
    ),
  )
  assert_has(ir, "iter_indexed_view_cond")
  assert_has(ir, "moonbit_decref")
}

///|
test "iter2 Bytes collect lowers through the indexed byte pull" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = b"abc".iter2().collect()
      #|  xs[0].0 * 1000 + xs[1].0 * 100 + xs[2].0 * 10
      #|}
    ),
  )
  assert_has(ir, "iter_indexed_cond")
  assert_has(ir, "iter_collect_cond")
  assert_has(ir, "zext")
}

///|
test "iter2 BytesView collect lowers through the indexed view byte pull" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = match b"Hello".get_view(1, 4) {
      #|    Some(v) => v.iter2().collect()
      #|    None => [(0, b'0'), (0, b'0'), (0, b'0')]
      #|  }
      #|  xs[0].0 * 1000 + xs[1].0 * 100 + xs[2].0 * 10
      #|}
    ),
  )
  assert_has(ir, "iter_indexed_view_cond")
  assert_has(ir, "iter_collect_cond")
  assert_has(ir, "moonbit_decref")
}

///|
test "iter2 FixedArray collect lowers through the indexed pull" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut xs : FixedArray[Int] = [10, 20, 30]
      #|  let ys = xs.iter2().collect()
      #|  ys[0].0 * 1000 + ys[1].0 * 100 + ys[2].0 * 10 + ys[2].1
      #|}
    ),
  )
  assert_has(ir, "iter_indexed_cond")
  assert_has(ir, "iter_collect_cond")
  assert_has(ir, "mb_regular_make_raw")
}

///|
test "iter2 map chain lowers through the tuple element type" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  [10, 20, 30].iter2().map((p : (Int, Int)) => p.0 + p.1).collect().length()
      #|}
    ),
  )
  assert_has(ir, "iter_indexed_cond")
  assert_has(ir, "iter_map")
  assert_has(ir, "iter_collect_cond")
}

///|
test "iter2 empty source lowers through the indexed pull" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3][1:1]
      #|  xs.iter2().count() * 10 + [1, 2, 3].iter2().count()
      #|}
    ),
  )
  assert_has(ir, "iter_indexed_view_cond")
  assert_has(ir, "iter_count_cond")
}

///|
test "iter2 on a String receiver is rejected" {
  expect_failure(
    "fn f() -> Int { \"abc\".iter2().count() }", "'.iter2()' target: expected an Array, ArrayView, MutArrayView, FixedArray, Bytes or BytesView type",
  )
}

///|
test "iter2 on a HashMap receiver is rejected" {
  expect_failure(
    "fn f() -> Int { let mut m : HashMap[Int, Int] = HashMap([])\n m.iter2().count() }",
    "'.iter2()' target: expected an Array, ArrayView, MutArrayView, FixedArray, Bytes or BytesView type",
  )
}

///|
test "iter2 with an argument is rejected" {
  expect_failure(
    "fn f() -> Int { [1, 2, 3].iter2(1).count() }", "'.iter2()' takes no arguments",
  )
}

///|
test "iter2 next lowers through a single pull" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  match [10, 20, 30].iter2().next() {
      #|    Some(p) => p.0 * 1000 + p.1
      #|    None => -1
      #|  }
      #|}
    ),
  )
  assert_has(ir, "iter_indexed_cond")
  assert_has(ir, "iter_next_cond")
  assert_has(ir, "mb_regular_make_raw_tagged")
}

///|
test "iter2 next on an empty source lowers through the pull" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  match [1, 2, 3][1:1].iter2().next() {
      #|    Some(p) => p.1
      #|    None => 42
      #|  }
      #|}
    ),
  )
  assert_has(ir, "iter_indexed_view_cond")
  assert_has(ir, "iter_next_cond")
}

///|
test "iter2 next on a chain lowers through the cursor" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  match [10, 20, 30].iter2().take(1).next() {
      #|    Some(p) => p.1
      #|    None => -1
      #|  }
      #|}
    ),
  )
  assert_has(ir, "iter_take_cond")
  assert_has(ir, "iter_next_cond")
}

///|
test "iter2 next with an argument is rejected" {
  expect_failure(
    "fn f() -> Int { [1, 2, 3].iter2().next(1) }", "'.next()' takes no arguments",
  )
}

///|
test "next on a plain Array variable auto-iterates and yields an Option" {
  // `xs.next()` pulls the first element as an `Option[Int]`;
  // the result must be unwrapped, so the function returns its
  // length instead of the `Option` itself.
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3]
      #|  match xs.next() {
      #|    Some(x) => x
      #|    None => 0
      #|  }
      #|}
    ),
  )
  assert_has(ir, "iter_next_cond")
}

///|
test "iter2 each lowers through a pull loop" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut total = 0
      #|  [10, 20, 30].iter2().each((i : Int, x : Int) => {
      #|    total = total + i * 100 + x
      #|  })
      #|  total
      #|}
    ),
  )
  assert_has(ir, "iter_indexed_cond")
  assert_has(ir, "iter_each_cond")
  assert_has(ir, "moonbit_decref")
}

///|
test "iter2 each on a String element type lowers through the pull" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut total = 0
      #|  ["a", "bb"].iter2().each((i : Int, s : String) => {
      #|    total = total + i * 10 + s.length()
      #|  })
      #|  total
      #|}
    ),
  )
  assert_has(ir, "iter_each_cond")
}

///|
test "iter2 each with a tuple callback is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  [10, 20, 30].iter2().each((p : (Int, Int)) => ())
      #|  0
      #|}
    ),
  )
  assert_has(
    message, "'.each()' function must be a ( Int, Int ) -> Unit function",
  )
}

///|
test "iter2 each with a wrong return type is rejected" {
  let message = failure_of(
    (
      #|fn f() -> Int {
      #|  [10, 20, 30].iter2().each((i : Int, x : Int) => x)
      #|  0
      #|}
    ),
  )
  assert_has(
    message, "'.each()' function must be a ( Int, Int ) -> Unit function",
  )
}

///|
test "iter2 each with a raise in the callback is rejected" {
  expect_failure(
    (
      #|fn f() -> Int {
      #|  [10, 20, 30].iter2().each((i : Int, x : Int) => {
      #|    raise Failure("boom")
      #|  })
      #|  0
      #|}
    ),
    "'raise' requires an enclosing 'try'",
  )
}

///|
test "iter each on a single-element iterator lowers through the pull" {
  // `Iter::each` (unlike `Iter2::each`) takes a one-parameter
  // callback over the element; the receiver is distinguished by
  // its `TEIter` shape, not the element being a pair.
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut total = 0
      #|  [10, 20, 30].iter().each((x : Int) => {
      #|    total = total + x
      #|  })
      #|  total
      #|}
    ),
  )
  assert_has(ir, "iter_each1_cond")
}

///|
test "iter2 concat collect lowers through the concat cursor" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [10, 20, 30].iter2().concat([1, 2].iter2()).collect()
      #|  xs[0].0 * 1000 + xs[1].0 * 100 + xs[2].0 * 10 + xs[3].0 + xs[4].1
      #|}
    ),
  )
  assert_has(ir, "iter_concat_check")
  assert_has(ir, "iter_collect_cond")
}

///|
test "iter2 concat next lowers through the concat cursor" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  match [1, 2, 3][1:1].iter2().concat([10, 20].iter2()).next() {
      #|    Some(p) => p.0 * 100 + p.1
      #|    None => -1
      #|  }
      #|}
    ),
  )
  assert_has(ir, "iter_concat_check")
  assert_has(ir, "iter_next_cond")
}
