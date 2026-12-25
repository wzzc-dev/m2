///|
test "unary plus is identity on Int" {
  let source =
    #|fn plus_id(x : Int) -> Int {
    #|  +x
    #|}
    #|fn plus_arith(x : Int) -> Int {
    #|  +x + 1
    #|}
    #|fn plus_lit() -> Int {
    #|  +5
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @plus_id(i32 %x)")
  assert_has(ir, "ret i32 %x")
  assert_has(ir, "define i32 @plus_arith(i32 %x)")
  assert_has(ir, "add i32 %x, 1")
  assert_has(ir, "define i32 @plus_lit()")
  assert_has(ir, "ret i32 5")
}

///|
test "for x in 0..<n lowers to cond/body/step blocks with i32 alloca" {
  let source =
    #|fn range_sum(n : Int) -> Int {
    #|  let mut total = 0
    #|  for i in 0..<n {
    #|    total = total + i
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @range_sum(i32 %n)")
  // The range binder still uses an alloca; `let mut total` is a heap
  // cell, so the binder's SSA number shifted.
  assert_has(ir, "alloca i32")
  assert_has(ir, "store i32 0, ptr %")
  assert_has(ir, "for_each_cond_")
  assert_has(ir, "for_each_body_")
  assert_has(ir, "for_each_step_")
  assert_has(ir, "for_each_merge_")
  assert_has(ir, "load i32, ptr %")
  assert_has(ir, "add i32 %")
  assert_has(ir, "store i32 %")
  assert_has(ir, "br i1 %")
  assert_has(ir, "br label %for_each_cond_")
}

///|
test "break branches to the loop merge and continue to the condition" {
  let source =
    #|fn capped(n : Int) -> Int {
    #|  let mut total = 0
    #|  let mut i = 0
    #|  while i < n {
    #|    i = i + 1
    #|    if i == 3 {
    #|      continue
    #|    }
    #|    if i > 6 {
    #|      break
    #|    }
    #|    total = total + i
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "while_cond_")
  assert_has(ir, "while_merge_")
  // break: branch directly to the merge block; continue: back to cond.
  assert_has(ir, "br label %while_merge_")
  assert_has(ir, "br label %while_cond_")
}

///|
test "continue in C-style for runs the step block, not the condition" {
  let source =
    #|fn skip_threes(n : Int) -> Int {
    #|  let mut total = 0
    #|  for i = 0; i < n; i = i + 1 {
    #|    if i == 3 {
    #|      continue
    #|    }
    #|    total += i
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_cond_")
  assert_has(ir, "for_body_")
  assert_has(ir, "for_step_")
  // continue jumps to the step, then the step back-edges to the condition.
  assert_has(ir, "br label %for_step_")
  assert_has(ir, "br label %for_cond_")
}

///|
test "labelled break skips a nested loop to the outer merge" {
  let source =
    #|fn outer_break(n : Int) -> Int {
    #|  let mut hits = 0
    #|  outer~: while hits < 100 {
    #|    while true {
    #|      break outer~
    #|    }
    #|    hits = hits + 1
    #|  }
    #|  hits
    #|}
  let ir = ir_of(source)
  assert_has(ir, "while_merge_")
  // The inner body branches straight to the outer merge, skipping the
  // inner loop's own merge and the `hits = hits + 1` increment.
  assert_has(ir, "br label %while_merge_")
}

///|
test "labelled continue skips to the outer loop condition" {
  let source =
    #|fn outer_continue(n : Int) -> Int {
    #|  let mut hits = 0
    #|  let mut i = 0
    #|  outer~: while i < n {
    #|    i = i + 1
    #|    while true {
    #|      continue outer~
    #|    }
    #|    hits = hits + 100
    #|  }
    #|  hits
    #|}
  let ir = ir_of(source)
  assert_has(ir, "while_cond_")
  assert_has(ir, "br label %while_cond_")
}
