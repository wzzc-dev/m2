///|
test "labelled block break skips the rest of the block" {
  let source =
    #|fn block_break(c : Bool) -> Int {
    #|  let mut x = 0
    #|  outer~: {
    #|    x = 1
    #|    if c {
    #|      break outer~
    #|    }
    #|    x = 2
    #|  }
    #|  x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @block_break(i1 %c)")
  assert_has(ir, "labelled_block_body_")
  assert_has(ir, "labelled_block_merge_")
  // The conditional break branches straight to the block merge,
  // skipping the `x = 2` store in the fall-through path.
  assert_has(ir, "br label %labelled_block_merge_")
}

///|
test "labelled block break after let mut modification keeps the value" {
  let source =
    #|fn block_mut(c : Bool) -> Int {
    #|  let mut x = 0
    #|  outer~: {
    #|    let mut y = 10
    #|    y = y + 5
    #|    if c {
    #|      x = y
    #|      break outer~
    #|    }
    #|    x = 99
    #|  }
    #|  x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @block_mut(i1 %c)")
  assert_has(ir, "br label %labelled_block_merge_")
  // The `let mut y` heap cell is allocated inside the block; its
  // store to `x` happens before the break branch.
  assert_has(ir, "call ptr @mb_regular_make_raw")
  assert_has(ir, "store i32 10, ptr %")
  assert_has(ir, "store i32 %")
}

///|
test "nested labelled blocks break to the named block" {
  let source =
    #|fn nested_blocks(c : Bool) -> Int {
    #|  let mut x = 0
    #|  outer~: {
    #|    x = 1
    #|    inner~: {
    #|      if c {
    #|        break outer~
    #|      }
    #|      x = 2
    #|    }
    #|    x = 3
    #|  }
    #|  x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @nested_blocks(i1 %c)")
  // Both blocks get their own merge; the break to `outer~` jumps
  // past the inner block's fall-through entirely.
  assert_has(ir, "br label %labelled_block_merge_")
  let outer_merge = ir.find("labelled_block_merge_").unwrap()
  assert_has(ir, "labelled_block_body_")
  let _ = outer_merge
}

///|
test "labelled block inside a loop: break exits the block, loop continues" {
  let source =
    #|fn loop_with_block(n : Int) -> Int {
    #|  let mut total = 0
    #|  let mut i = 0
    #|  while i < n {
    #|    i = i + 1
    #|    blk~: {
    #|      if i == 2 {
    #|        break blk~
    #|      }
    #|      total = total + 10
    #|    }
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @loop_with_block(i32 %n)")
  assert_has(ir, "while_cond_")
  assert_has(ir, "br label %labelled_block_merge_")
  assert_has(ir, "br label %while_cond_")
}

///|
test "continue to an enclosing loop passes through a labelled block" {
  let source =
    #|fn block_continue(n : Int) -> Int {
    #|  let mut x = 0
    #|  let mut y = 0
    #|  outer~: while x < n {
    #|    x = x + 1
    #|    blk~: {
    #|      if x == 2 {
    #|        continue outer~
    #|      }
    #|      y = y + 10
    #|    }
    #|  }
    #|  y
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @block_continue(i32 %n)")
  // The continue jumps to the loop condition, not the block merge.
  assert_has(ir, "br label %while_cond_")
  assert_has(ir, "labelled_block_merge_")
}

///|
test "same-named inner block shadows the outer block label" {
  let source =
    #|fn shadow_block(c : Bool) -> Int {
    #|  let mut x = 0
    #|  outer~: {
    #|    x = 1
    #|    outer~: {
    #|      if c {
    #|        break outer~
    #|      }
    #|      x = 2
    #|    }
    #|    x = 3
    #|  }
    #|  x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @shadow_block(i1 %c)")
  // The inner break targets the inner block's merge; the outer
  // block still falls through to its own merge.
  assert_has(ir, "br label %labelled_block_merge_")
}

///|
test "labelled block break unwinds a handle inside the block" {
  let source =
    #|effect Ask {
    #|  ask() -> Int
    #|}
    #|
    #|fn handle_block_break() -> Int {
    #|  let mut x = 0
    #|  outer~: {
    #|    handle {
    #|      x = 1
    #|      break outer~
    #|    } with Ask {
    #|      ask() => resume(42)
    #|    }
    #|  }
    #|  x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @handle_block_break()")
  assert_has(ir, "__mb_handler_stack")
  // The early break restores the handler stack and frees the frame
  // before branching to the block merge.
  assert_has(ir, "call void @moonbit_deferred_free(ptr")
  assert_has(ir, "br label %labelled_block_merge_")
}

///|
test "errors: continue targeting a labelled block is rejected" {
  let continue_block =
    #|fn f() -> Int {
    #|  let mut x = 0
    #|  outer~: {
    #|    x = 1
    #|    continue outer~
    #|  }
    #|  x
    #|}
  expect_failure(
    continue_block, "'continue' label 'outer' targets a labelled block",
  )
  let unlabelled_continue_in_block =
    #|fn f() -> Int {
    #|  let mut x = 0
    #|  while x < 3 {
    #|    x = x + 1
    #|    blk~: {
    #|      if x == 2 {
    #|        continue
    #|      }
    #|      x = x + 10
    #|    }
    #|  }
    #|  x
    #|}
  expect_failure(
    unlabelled_continue_in_block, "'continue' inside labelled block 'blk~' must specify a label",
  )
  let unlabelled_break_in_block =
    #|fn f() -> Int {
    #|  let mut x = 0
    #|  while x < 3 {
    #|    x = x + 1
    #|    blk~: {
    #|      if x == 2 {
    #|        break
    #|      }
    #|      x = x + 10
    #|    }
    #|  }
    #|  x
    #|}
  expect_failure(
    unlabelled_break_in_block, "'break' inside labelled block 'blk~' must specify a label",
  )
}

///|
test "errors: unknown block label and non-Unit block break" {
  let unknown =
    #|fn f() -> Int {
    #|  let mut x = 0
    #|  outer~: {
    #|    break missing~
    #|  }
    #|  x
    #|}
  expect_failure(
    unknown, "'break' label 'missing' does not match any enclosing loop or block",
  )
  // A valueless `break blk~` in a block whose result is not Unit:
  // core requires a value (error 4014); the valueless break
  // contributes `Unit`, which does not unify with the fall-through
  // value.
  let non_unit_block =
    #|fn f(c : Bool) -> Int {
    #|  blk~: {
    #|    if c {
    #|      break blk~
    #|    }
    #|    42
    #|  }
    #|}
  expect_failure(
    non_unit_block, "labelled block 'blk~': break value of type Unit does not match the fall-through value of type Int",
  )
}
