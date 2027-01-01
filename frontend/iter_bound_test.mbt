///|
/// Bound `Iter` values: `let it = xs.iter()` owns a persistent
/// cursor; `for x in it`, `it.next()`, `it.collect()` and stages
/// pull through the same single-pass state. The binding's scope
/// cleans the cursor up exactly once.
test "bound Iter consumed by for x in it" {
  let ir = ir_of(
    (
      #|fn f(xs : Array[Int]) -> Int {
      #|  let mut total = 0
      #|  let it = xs.iter()
      #|  for x in it {
      #|    total = total + x
      #|  }
      #|  total
      #|}
    ),
  )
  assert_has(ir, "for_each_array_cond")
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "iter_array_cond")
}

///|
test "bound Iter with an annotation consumes by for x in it" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let it : Iter[Int] = [1, 2, 3].iter()
      #|  let mut total = 0
      #|  for x in it {
      #|    total = total + x * 10
      #|  }
      #|  total
      #|}
    ),
  )
  assert_has(ir, "for_each_array_cond")
  assert_has(ir, "iter_array_cond")
}

///|
test "bound Iter next pulls one element at a time" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let it = [10, 20, 30].iter()
      #|  match it.next() {
      #|    Some(v) => v
      #|    None => -1
      #|  }
      #|}
    ),
  )
  assert_has(ir, "iter_next_cond")
  assert_has(ir, "iter_array_cond")
}

///|
test "bound Iter next followed by for x in it drains the rest" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let it = [1, 2, 3, 4].iter()
      #|  let first = match it.next() {
      #|    Some(v) => v
      #|    None => 0
      #|  }
      #|  let mut total = first
      #|  for x in it {
      #|    total = total + x
      #|  }
      #|  total
      #|}
    ),
  )
  assert_has(ir, "iter_next_cond")
  assert_has(ir, "for_each_array_cond")
}

///|
test "for x = it.next() iterates through the bound cursor" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let it = [1, 2, 3].iter()
      #|  let mut total = 0
      #|  for x = it.next() {
      #|    match x {
      #|      Some(v) => total = total + v
      #|      None => break total
      #|    }
      #|  } nobreak {
      #|    -1
      #|  }
      #|}
    ),
  )
  assert_has(ir, "for_head_")
  assert_has(ir, "iter_next_cond")
}

///|
test "bound Iter collect and count pull from the same cursor" {
  let collect_ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let it = [1, 2, 3].iter()
      #|  let xs = it.collect()
      #|  xs[0] + xs[1] + xs[2]
      #|}
    ),
  )
  assert_has(collect_ir, "iter_collect_cond")
  let count_ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let it = [1, 2, 3].iter()
      #|  it.count()
      #|}
    ),
  )
  assert_has(count_ir, "iter_count_cond")
}

///|
test "bound Iter stages pull through the borrowed cursor" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let it = [1, 2, 3, 4].iter()
      #|  it.map((x : Int) => x * 10).collect()[1]
      #|}
    ),
  )
  assert_has(ir, "iter_map")
  assert_has(ir, "iter_collect_cond")
}

///|
test "let mut Iter binding is consumed by for x in it" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut it = [1, 2, 3].iter()
      #|  let mut total = 0
      #|  for x in it {
      #|    total = total + x
      #|  }
      #|  total
      #|}
    ),
  )
  assert_has(ir, "for_each_array_cond")
  assert_has(ir, "iter_array_cond")
}

///|
test "let mut Iter binding next pulls one element at a time" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut it = [10, 20, 30].iter()
      #|  match it.next() {
      #|    Some(v) => v
      #|    None => -1
      #|  }
      #|}
    ),
  )
  assert_has(ir, "iter_next_cond")
  assert_has(ir, "iter_array_cond")
}

///|
test "let mut Iter binding reassignment is rejected" {
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let mut it = [1, 2, 3].iter()
      #|  it = [4, 5].iter()
      #|  it.count()
      #|}
    ),
    "cannot assign to Iter variable 'it'",
  )
}

///|
test "bound Iter .each() lowers through the pull loop" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let it = [10, 20, 30].iter2()
      #|  let mut total = 0
      #|  it.each((i : Int, x : Int) => {
      #|    total = total + i * 100 + x
      #|  })
      #|  total
      #|}
    ),
  )
  assert_has(ir, "iter_each_cond")
  assert_has(ir, "iter_indexed_cond")
}

///|
test "let mut bound Iter .each() lowers through the pull loop" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let mut it = [10, 20, 30].iter2()
      #|  let mut total = 0
      #|  it.each((i : Int, x : Int) => {
      #|    total = total + i * 100 + x
      #|  })
      #|  total
      #|}
    ),
  )
  assert_has(ir, "iter_each_cond")
  assert_has(ir, "iter_indexed_cond")
}

///|
test "bound Iter over a second for is exhausted" {
  // Single-pass: the second `for x in it` pulls from the same
  // cursor, so it sees no elements. The shape still lowers (the
  // second loop's cond branches straight to the merge).
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let it = [1, 2].iter()
      #|  let mut total = 0
      #|  for x in it {
      #|    total = total + x
      #|  }
      #|  for x in it {
      #|    total = total + x * 100
      #|  }
      #|  total
      #|}
    ),
  )
  assert_has(ir, "for_each_array_cond")
}

///|
test "Iter return over an array parameter compiles" {
  let ir = ir_of(
    (
      #|fn f(xs : Array[Int]) -> Iter[Int] {
      #|  xs.iter()
      #|}
      #|fn collect(xs : Array[Int]) -> Int {
      #|  let mut n = 0
      #|  for _ in f(xs) {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define ptr @f")
}

///|
test "closure capturing a bound Iter is rejected: cursors have no value representation" {
  // A closure body that calls `it.next()` captures the Iter binding,
  // but `IterCursor` is a lowering-time structure (slots + source
  // refs), not a value that fits the closure environment; the
  // capture is rejected at lowering rather than guessed at.
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let it = [1, 2, 3].iter()
      #|  let g = () => match it.next() {
      #|    Some(v) => v
      #|    None => -1
      #|  }
      #|  g()
      #|}
    ),
    "Iter type reached lowering as a value type",
  )
}

///|
test "Array rev_iter lowers through the reverse array pull" {
  let ir = ir_of(
    (
      #|fn f(xs : Array[Int]) -> Int {
      #|  xs.rev_iter().collect()[0]
      #|}
    ),
  )
  assert_has(ir, "iter_array_cond")
  assert_has(ir, "iter_collect_cond")
}

///|
test "BytesView rev_iter lowers through the reverse view pull" {
  let ir = ir_of(
    (
      #|fn f(bv : BytesView) -> Byte {
      #|  bv.rev_iter().collect()[0]
      #|}
    ),
  )
  assert_has(ir, "iter_view_cond")
  assert_has(ir, "zext i8")
}

///|
test "bound Iter map filter stages chain on a bound variable" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let it = [1, 2, 3, 4, 5, 6].iter()
      #|  it.filter((x : Int) => x % 2 == 0).map((x : Int) => x * 10).count()
      #|}
    ),
  )
  assert_has(ir, "iter_filter_skip")
  assert_has(ir, "iter_map")
  assert_has(ir, "iter_count_cond")
}
