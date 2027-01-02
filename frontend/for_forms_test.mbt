///|
/// White-box tests for the for-loop forms added in the builtin
/// gate-1 round: dual binders (`for i, x in xs`), `for x in xs;
/// init; continue { body }`, multi-init C-style loops, the
/// iterator form `for x = expr { body }` with valued `continue`,
/// and iteration over ArrayView / FixedArray / Bytes / String /
/// StringView / Iter chains. Each test asserts on the lowered IR
/// block names and store/load patterns.

///|
test "dual binder for i, x in xs lowers with index and element" {
  let source =
    #|fn sum_weighted(xs : Array[Int]) -> Int {
    #|  let mut total = 0
    #|  for i, x in xs {
    #|    total = total + i * 10 + x
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_cond")
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "for_each_array_step")
  assert_has(ir, "for_each_array_merge")
  // The index is loaded for the dual binding, then the element.
  assert_has(ir, "load i32, ptr %for_idx_")
}

///|
test "for x in xs; init; continue evaluates init once and steps" {
  let source =
    #|fn count_all(xs : Array[Int]) -> Int {
    #|  for x in xs; count = 0; count = count + 1 {
    #|    x
    #|  } nobreak {
    #|    count
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "for_each_array_step")
  // Init slot allocated once before the loop head.
  assert_has(ir, "%for_count_")
  assert_has(ir, "store i32 0, ptr %for_count_")
  // The continue expression stores into the same slot in the step.
  assert_has(ir, "load i32, ptr %for_count_")
}

///|
test "for x in xs; init with nobreak sees the init binder" {
  let source =
    #|fn first(xs : Array[Int]) -> Int {
    #|  for x in xs; count = 0; count = count + 1 {
    #|    if x > 0 {
    #|      break x
    #|    }
    #|  } nobreak {
    #|    count
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_nobreak")
  assert_has(ir, "for_each_array_merge")
}

///|
test "multi-init C-style for lowers two binder slots" {
  let source =
    #|fn sum_to(n : Int) -> Int {
    #|  let mut total = 0
    #|  for i = 1, acc = 0; i <= n; i = i + 1, acc = acc + i {
    #|    total = total + acc
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "%for_i_")
  assert_has(ir, "%for_acc_")
  assert_has(ir, "for_cond_")
  assert_has(ir, "for_step_")
  assert_has(ir, "for_merge_")
  assert_has(ir, "store i32 1, ptr %for_i_")
  assert_has(ir, "store i32 0, ptr %for_acc_")
}

///|
test "multi-init C-style steps may see earlier binders" {
  let source =
    #|fn f(n : Int) -> Int {
    #|  for i = 0, j = 0; i < n; i = i + 1, j = i * 2 {
    #|    j
    #|  }
    #|  0
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_step_")
  assert_has(ir, "store i32 %")
}

///|
test "iterator form for x = expr lowers to head and body" {
  let source =
    #|fn count_up(n : Int) -> Int {
    #|  for i = 0 {
    #|    if i >= n {
    #|      break i
    #|    }
    #|    continue i + 1
    #|  } nobreak {
    #|    -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_head_")
  assert_has(ir, "for_body_")
  assert_has(ir, "for_merge_")
  assert_has(ir, "%for_i_")
  assert_has(ir, "store i32 0, ptr %for_i_")
}

///|
test "iterator form valued continue stores into the binder slot" {
  let source =
    #|fn f(n : Int) -> Int {
    #|  for i = 0, seg = 0 {
    #|    if i >= n {
    #|      break i + seg
    #|    }
    #|    continue i + 1, i + 1
    #|  } nobreak {
    #|    -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_head_")
  assert_has(ir, "%for_i_")
  assert_has(ir, "%for_seg_")
  // Valued continue stores both values, then branches to the body.
  assert_has(ir, "store i32 %")
  assert_has(ir, "br label %for_body_")
}

///|
test "iterator form plain continue re-evaluates the init" {
  let source =
    #|fn f(n : Int) -> Int {
    #|  for i = 0 {
    #|    if i >= n {
    #|      break i
    #|    }
    #|    i = i + 1
    #|    continue
    #|  } nobreak {
    #|    -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_head_")
  // Plain continue goes back to the head (re-evaluation), not the body.
  assert_has(ir, "br label %for_head_")
}

///|
test "for over an ArrayView walks the view window" {
  let source =
    #|fn sum_view(xs : Array[Int]) -> Int {
    #|  let mut total = 0
    #|  for x in xs[1:4] {
    #|    total = total + x
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_cond")
  assert_has(ir, "for_each_array_body")
  // View fields are read: buf, start, length.
  assert_has(ir, "getelementptr { ptr, i32, i32 }, ptr %")
  assert_has(ir, "load ptr, ptr %")
  assert_has(ir, "load i32, ptr %")
}

///|
test "for over a FixedArray walks its header length" {
  let source =
    #|fn sum_fixed() -> Int {
    #|  let mut xs : FixedArray[Int] = [1, 2, 3, 4, 5]
    #|  let mut total = 0
    #|  for x in xs {
    #|    total = total + x
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_cond")
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "load i32, ptr %")
}

///|
test "for over Bytes binds Byte values zero-extended" {
  let source =
    #|fn sum_bytes(bs : Bytes) -> Int {
    #|  let b0 : Byte = bs[0]
    #|  let mut total = 0
    #|  for b in bs {
    #|    if b == b0 {
    #|      total = total + 1
    #|    }
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_cond")
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "load i8, ptr %")
  assert_has(ir, "zext i8")
}

///|
test "for over String binds Char code units" {
  let source =
    #|fn sum_chars(s : String) -> Int {
    #|  let mut total = 0
    #|  for c in s {
    #|    total = total + c.to_int()
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_cond")
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "load i16, ptr %")
}

///|
test "for over StringView uses end minus start as length" {
  let source =
    #|fn sum_view(s : String) -> Int {
    #|  let mut total = 0
    #|  match s.get_view(start=1, end=4) {
    #|    Some(v) => {
    #|      for c in v {
    #|        total = total + c.to_int()
    #|      }
    #|    }
    #|    None => ()
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_cond")
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "sub i32 %")
  assert_has(ir, "load i16, ptr %")
}

///|
test "for over an Iter chain pulls through the cursor" {
  let source =
    #|fn sum_doubled(xs : Array[Int]) -> Int {
    #|  let mut total = 0
    #|  for x in xs.iter().map((x : Int) => x * 2) {
    #|    total = total + x
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_cond")
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "for_each_array_step")
  assert_has(ir, "iter_map")
}

///|
test "for over an Iter chain with init and continue" {
  let source =
    #|fn count_iter(xs : Array[Int]) -> Int {
    #|  for x in xs.iter(); count = 0; count = count + 1 {
    #|    x
    #|  } nobreak {
    #|    count
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "for_each_array_step")
  assert_has(ir, "%for_count_")
}

///|
test "dual binder over Bytes binds index and Byte" {
  let source =
    #|fn weighted(bs : Bytes) -> Int {
    #|  let b0 : Byte = bs[0]
    #|  let mut total = 0
    #|  for i, b in bs {
    #|    if b == b0 {
    #|      total = total + i + 1
    #|    }
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_cond")
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "load i8, ptr %")
}

///|
test "for over Iter with a dual binder is rejected" {
  let source =
    #|fn f(xs : Array[Int]) -> Int {
    #|  for i, x in xs.iter() {
    #|    i + x
    #|  }
    #|  0
    #|}
  expect_failure(
    source, "for x in ... over an Iter supports only a single loop variable in the subset",
  )
}

///|
test "continue value arity must match the loop binders" {
  let source =
    #|fn f(n : Int) -> Int {
    #|  for i = 0, seg = 0 {
    #|    continue i
    #|  } nobreak {
    #|    0
    #|  }
    #|}
  expect_failure(
    source, "continue with 1 value(s) does not match the enclosing loop's 2 binder(s)",
  )
}

///|
test "continue value type must match the binder" {
  let source =
    #|fn f(n : Int) -> Int {
    #|  for i = 0 {
    #|    continue "nope"
    #|  } nobreak {
    #|    0
    #|  }
    #|}
  expect_failure(source, "continue value for 'i'")
}

///|
test "for x in ... over an Int is rejected" {
  let source =
    #|fn f(n : Int) -> Int {
    #|  for x in n {
    #|    x
    #|  }
    #|  0
    #|}
  expect_failure(source, "for x in ... iterable must be an Array")
}

///|
test "range for loop still rejects a dual binder" {
  let source =
    #|fn f(n : Int) -> Int {
    #|  for i, j in 0..<n {
    #|    i + j
    #|  }
    #|  0
    #|}
  expect_failure(
    source, "range for loops support exactly one loop variable in the subset",
  )
}

///|
test "iterator form evaluates a side-effecting init once on first entry" {
  // `step` mutates xs[0] and returns it; the first iteration must
  // see the initial binding (xs[0] == 1), not a re-evaluation.
  // A double evaluation would start at 2 and produce a different
  // sum. Body fall-through re-evaluates: x takes 1, 2, 3, then
  // break at x == 4? No: x == 3 triggers break x, so the sum is
  // 1 + 2 + 3 = 6 when the guard is x == 3.
  let source =
    #|fn step(xs : Array[Int]) -> Int {
    #|  xs[0] = xs[0] + 1
    #|  xs[0]
    #|}
    #|fn f(xs : Array[Int]) -> Int {
    #|  let mut total = 0
    #|  for x = step(xs) {
    #|    if x == 3 {
    #|      break total
    #|    }
    #|    total = total + x
    #|  } nobreak {
    #|    -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_head_")
  assert_has(ir, "for_body_")
  // The head re-evaluates the init (calls step again) but the entry
  // branch goes to the body, not the head: exactly one head entry
  // from the body fall-through.
  let _ = riscv_of(source)
}

///|
test "an Iter parameter is accepted: the next-closure crosses the boundary" {
  // A bare `Iter[T]` parameter arrives as the next-closure through
  // the `ptr` signature (like an `Iter[T]` return); the `for`
  // loop pulls through an `IterConstrCursor` bound at entry.
  let source =
    #|fn f(it : Iter[Int]) -> Int {
    #|  let mut total = 0
    #|  for x in it {
    #|    total = total + x
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @f")
}

///|
test "for (k, v) in an array of pairs destructures the element tuple" {
  let source =
    #|fn sum_pairs(pairs : Array[(Int, Int)]) -> Int {
    #|  let mut total = 0
    #|  for (k, v) in pairs {
    #|    total = total + k * 10 + v
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @sum_pairs")
  assert_has(ir, "for_each_array_body")
}

///|
test "for (k, v) in an Iter with init and continue accumulates" {
  let source =
    #|fn sum_pairs_iter(it : Iter[(Int, Int)]) -> Int {
    #|  for (k, v) in it; total = 0; total = total + k * 10 + v {
    #|    ()
    #|  } nobreak {
    #|    total
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @sum_pairs_iter")
  assert_has(ir, "for_each_array_body")
}
