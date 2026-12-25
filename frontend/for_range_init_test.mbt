///|
/// Tests for range `for` loops with an init block desugared to a
/// C-style `SFor` (builtin round 21): the range variable and the
/// hoisted hi bound become binders, the user init binders join the
/// init list, and a valued `continue v1, v2, ...` in the body is
/// rewritten to one assignment per init binder followed by a plain
/// `continue` so the `SFor` step still advances the range variable.
/// `SFor` typecheck/lower are untouched; these tests assert the
/// lowered IR shape (binder slots, condition, step, nobreak).

///|
test "discarded range loop variable binds a hidden name" {
  // `for _ in 0..<8` (crc64's bitwise reference): the body reads
  // no loop variable, so the loop binds a hidden fresh name.
  let source =
    #|fn spin8(x : Int) -> Int {
    #|  let mut acc = x
    #|  for _ in 0..<8 {
    #|    acc = acc + 1
    #|  }
    #|  acc
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @spin8(i32 %x)")
  assert_has(ir, "%for___for_discard_")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "range for with init desugars to SFor binder slots" {
  let source =
    #|fn accumulate(n : Int) -> Int {
    #|  for i in 0..<n; acc = 0 {
    #|    continue acc + i
    #|  } nobreak {
    #|    acc
    #|  }
    #|}
  let ir = ir_of(source)
  // Range binder + hidden hi binder + user init binder.
  assert_has(ir, "%for_i_")
  assert_has(ir, "%for___range_hi_i_")
  assert_has(ir, "%for_acc_")
  assert_has(ir, "for_cond_")
  assert_has(ir, "for_step_")
  assert_has(ir, "for_nobreak")
  assert_has(ir, "for_merge")
}

///|
test "range for inclusive ..= uses <= condition" {
  let source =
    #|fn sum_inclusive(n : Int) -> Int {
    #|  for i in 0..=n; acc = 0 {
    #|    continue acc + i
    #|  } nobreak {
    #|    acc
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "%for_i_")
  assert_has(ir, "%for_acc_")
  // icmp sle on the range variable against the hoisted hi binder.
  assert_has(ir, "icmp sle")
}

///|
test "range for reverse >.. uses > condition and -1 step" {
  let source =
    #|fn sum_reverse(n : Int) -> Int {
    #|  for i in n>..0; acc = 0 {
    #|    continue acc + i
    #|  } nobreak {
    #|    acc
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "%for_i_")
  assert_has(ir, "%for_acc_")
  assert_has(ir, "icmp sgt")
  // Step subtracts 1 from the range variable.
  assert_has(ir, "sub i32")
}

///|
test "range for reverse inclusive >=.. uses >= condition" {
  let source =
    #|fn sum_reverse_inc(n : Int) -> Int {
    #|  for i in n>=..0; acc = 0 {
    #|    continue acc + i
    #|  } nobreak {
    #|    acc
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "icmp sge")
  assert_has(ir, "sub i32")
}

///|
test "valued continue rewrites to init assignment then plain continue" {
  let source =
    #|fn mask(n : Int) -> Int {
    #|  for i in 0..<n; result = 0 {
    #|    continue result + i
    #|  } nobreak {
    #|    result
    #|  }
    #|}
  let ir = ir_of(source)
  // The accumulator slot is stored to in the body (the rewritten
  // assignment) and the step still advances the range variable.
  assert_has(ir, "%for_result_")
  assert_has(ir, "for_step_")
  // No valued-continue path: the desugared loop is the C-style
  // form, whose plain continue branches to the step block.
  assert_not_has(ir, "valued_continue")
}

///|
test "multi init binders accept multi-valued continue" {
  let source =
    #|fn two_acc(n : Int) -> Int {
    #|  for i in 0..<n; a = 0, b = 0 {
    #|    continue a + i, b + 1
    #|  } nobreak {
    #|    a + b
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "%for_a_")
  assert_has(ir, "%for_b_")
  assert_has(ir, "%for_i_")
  assert_has(ir, "for_nobreak")
}

///|
test "plain continue in range for with init stays plain" {
  let source =
    #|fn skip(n : Int) -> Int {
    #|  let mut seen = 0
    #|  for i in 0..<n; acc = 0 {
    #|    if i % 2 == 0 {
    #|      continue
    #|    }
    #|    seen = seen + 1
    #|    continue acc + i
    #|  } nobreak {
    #|    acc + seen
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "%for_acc_")
  assert_has(ir, "for_step_")
  assert_has(ir, "for_nobreak")
}

///|
test "range for with init and no nobreak lowers as Unit loop" {
  let source =
    #|fn side_effect(n : Int) -> Unit {
    #|  for i in 0..<n; acc = 0 {
    #|    continue acc + i
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_cond_")
  assert_has(ir, "for_step_")
  assert_not_has(ir, "for_nobreak")
}

///|
test "range for with init binds hi once before the loop" {
  let source =
    #|fn bound(n : Int) -> Int { n }
    #|fn hoisted(n : Int) -> Int {
    #|  for i in 0..<bound(n); acc = 0 {
    #|    continue acc + i
    #|  } nobreak {
    #|    acc
    #|  }
    #|}
  let ir = ir_of(source)
  // The hi expression is stored into the hidden binder exactly once
  // (its init), not re-evaluated per iteration in the condition.
  assert_has(ir, "%for___range_hi_i_")
  assert_has(ir, "for_cond_")
}

///|
test "nested range for with init keeps inner continue on inner loop" {
  let source =
    #|fn nested(n : Int) -> Int {
    #|  for i in 0..<n; outer = 0 {
    #|    for j in 0..<n; inner = 0 {
    #|      continue inner + j
    #|    } nobreak {
    #|      outer = outer + inner
    #|      continue outer
    #|    }
    #|  } nobreak {
    #|    outer
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "%for_outer_")
  assert_has(ir, "%for_inner_")
  assert_has(ir, "%for_i_")
  assert_has(ir, "%for_j_")
  assert_has(ir, "for_step_")
}

///|
test "range for with init rejects continue block" {
  let bad =
    #|fn bad(n : Int) -> Int {
    #|  for i in 0..<n; acc = 0; acc = acc + 1 {
    #|    acc
    #|  } nobreak {
    #|    acc
    #|  }
    #|}
  expect_failure(bad, "continue block")
}

///|
test "range for with init rejects mismatched valued continue count" {
  let bad2 =
    #|fn bad2(n : Int) -> Int {
    #|  for i in 0..<n; a = 0, b = 0 {
    #|    continue a + i
    #|  } nobreak {
    #|    a
    #|  }
    #|}
  expect_failure(bad2, "continue")
}
