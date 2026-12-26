///|
test "while loop lowers to cond/body/merge blocks with back edge" {
  let source =
    #|fn sum_to(n : Int) -> Int {
    #|  let mut total = 0
    #|  let mut i = 1
    #|  while i <= n {
    #|    total = total + i
    #|    i = i + 1
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @sum_to(i32 %n)")
  // `let mut` bindings live in heap cells (see ownership_test.mbt),
  // not alloca slots.
  assert_has(ir, "call ptr @mb_regular_make_raw")
  assert_has(ir, "while_cond_")
  assert_has(ir, "while_body_")
  assert_has(ir, "while_merge_")
  assert_has(ir, "load i32, ptr %")
  assert_has(ir, "store i32 %")
  assert_has(ir, "br i1 %")
  assert_has(ir, "br label %while_cond_")
  assert_has(ir, "ret i32 %")
}

///|
test "let mut Bool uses a heap cell with i1 load/store" {
  let source =
    #|fn toggle(flag : Bool) -> Bool {
    #|  let mut seen = flag
    #|  seen = !seen
    #|  seen
    #|}
  let ir = ir_of(source)
  // The Bool lives in a heap cell (layout id 17, a 4-byte payload:
  // after the four view entries, the V128 entry and the Array
  // shell entry); loads and stores still use the i1 shape.
  assert_has(ir, "mb_regular_make_raw(i32")
  assert_has(ir, ", i32 4)")
  assert_has(ir, "store i1 %flag, ptr %")
  assert_has(ir, "load i1, ptr %")
  assert_has(ir, "store i1 %")
  assert_has(ir, "ret i1 %")
}

///|
test "augmented assignment lowers to load, op, store" {
  let source =
    #|fn accumulate(n : Int) -> Int {
    #|  let mut total = 0
    #|  let mut i = 0
    #|  while i < n {
    #|    total += i
    #|    total *= 1
    #|    i += 1
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "load i32, ptr %")
  assert_has(ir, "add i32 %")
  assert_has(ir, "mul i32 %")
  assert_has(ir, "add i32 %")
  assert_has(ir, "store i32 %")
}

///|
test "C-style for loop lowers to init/cond/body/step blocks" {
  let source =
    #|fn sum_range(n : Int) -> Int {
    #|  let mut total = 0
    #|  for i = 1; i <= n; i = i + 1 {
    #|    total = total + i
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @sum_range(i32 %n)")
  // The loop binder still uses an alloca; `let mut total` is a heap
  // cell, so the binder's SSA number shifted.
  assert_has(ir, "alloca i32")
  assert_has(ir, "store i32 1, ptr %")
  assert_has(ir, "for_cond_")
  assert_has(ir, "for_body_")
  assert_has(ir, "for_step_")
  assert_has(ir, "for_merge_")
  assert_has(ir, "load i32, ptr %")
  assert_has(ir, "br i1 %")
  assert_has(ir, "br label %for_cond_")
}

///|
test "for loop without condition loops until a return" {
  let source =
    #|fn spin(n : Int) -> Int {
    #|  let mut i = 0
    #|  for i = 0; ; i = i + 1 {
    #|    if i >= n {
    #|      return i
    #|    }
    #|  }
    #|  -1
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_cond_")
  assert_has(ir, "br label %for_body_")
  assert_has(ir, "br label %for_cond_")
  assert_has(ir, "ret i32 %")
}

///|
test "short-circuit && skips RHS call when LHS is false" {
  let source =
    #|fn probe(n : Int) -> Int {
    #|  let mut hits = 0
    #|  let mut i = 0
    #|  while i < 3 {
    #|    if n > 0 && bump(n) > 0 {
    #|      hits = hits + 1
    #|    }
    #|    i = i + 1
    #|  }
    #|  hits
    #|}
    #|fn bump(n : Int) -> Int {
    #|  n + 1
    #|}
  let ir = ir_of(source)
  // The call to bump only appears in the rhs block, after the conditional
  // branch on the LHS comparison.
  assert_has(ir, "br i1 %")
  assert_has(ir, "call i32 @bump")
  assert_has(ir, "phi i1 [ false, %while_body_")
}

///|
test "short-circuit || skips RHS call when LHS is true" {
  let source =
    #|fn guarded(n : Int) -> Int {
    #|  if n < 0 || boom(n) > 0 {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|fn boom(n : Int) -> Int {
    #|  n * 2
    #|}
  let ir = ir_of(source)
  assert_has(ir, "br i1 %")
  assert_has(ir, "call i32 @boom")
  assert_has(ir, "phi i1 [ true, %entry ], [ %")
}

///|
test "short-circuit RHS may itself return; merge is still well formed" {
  let source =
    #|fn early(n : Int) -> Int {
    #|  if n > 0 && short_return(n) > 0 {
    #|    10
    #|  } else {
    #|    20
    #|  }
    #|}
    #|fn short_return(n : Int) -> Int {
    #|  if n > 100 {
    #|    return -1
    #|  }
    #|  n
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @early(i32 %n)")
  assert_has(ir, "define i32 @short_return(i32 %n)")
  assert_has(ir, "ret i32 -1")
  assert_has(ir, "ret i32 %")
}
