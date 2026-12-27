///|
test "labelled block valued break joins multiple break points" {
  // Two `break blk~` points and a fall-through value all join through
  // a PHI in the block merge.
  let source =
    #|fn valued_block(c : Bool, d : Bool) -> Int {
    #|  blk~: {
    #|    if c {
    #|      break blk~ 1
    #|    }
    #|    if d {
    #|      break blk~ 2
    #|    }
    #|    3
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @valued_block(i1 %c, i1 %d)")
  assert_has(ir, "labelled_block_merge_")
  assert_has(ir, "%phi_")
  assert_has(ir, "br label %labelled_block_merge_")
}

///|
test "labelled block valued break with Never fall-through" {
  // The fall-through diverges (`return`), so the block's type comes
  // from the break alone.
  let source =
    #|fn valued_block_never() -> Int {
    #|  blk~: {
    #|    break blk~ 42
    #|    return 7
    #|  }
    #|  0
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @valued_block_never()")
  assert_has(ir, "labelled_block_merge_")
}

///|
test "labelled block valued break carries a String" {
  // The break value is a heap object: it must be evaluated before the
  // scope unwind and transferred into the merge PHI, not incref'd or
  // decref'd again.
  let source =
    #|fn valued_block_string(c : Bool) -> Int {
    #|  let s = blk~: {
    #|    if c {
    #|      break blk~ "hello"
    #|    }
    #|    "hi"
    #|  }
    #|  s.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @valued_block_string(i1 %c)")
  assert_has(ir, "%phi_")
}

///|
test "labelled block valued break carries an Array" {
  let source =
    #|fn valued_block_array(c : Bool) -> Int {
    #|  let xs = blk~: {
    #|    if c {
    #|      break blk~ [1, 2, 3]
    #|    }
    #|    [4]
    #|  }
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @valued_block_array(i1 %c)")
  assert_has(ir, "%phi_")
}

///|
test "labelled block valued break unwinding a let mut scope drops the binding" {
  // The value is computed from `y`, then `y`'s binding is dropped on
  // the break path before the merge branch.
  let source =
    #|fn valued_block_mut(c : Bool) -> Int {
    #|  blk~: {
    #|    let y = "abcd"
    #|    if c {
    #|      break blk~ y.length()
    #|    }
    #|    0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @valued_block_mut(i1 %c)")
  assert_has(ir, "%phi_")
}

///|
test "while valued break with nobreak joins cond-exit and break" {
  let source =
    #|fn while_valued(n : Int) -> Int {
    #|  let mut i = 0
    #|  while i < n {
    #|    i = i + 1
    #|    if i == 3 {
    #|      break i * 10
    #|    }
    #|  } nobreak {
    #|    -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @while_valued(i32 %n)")
  assert_has(ir, "while_nobreak_")
  assert_has(ir, "while_merge_")
  assert_has(ir, "%phi_")
}

///|
test "while valued break with Never nobreak" {
  // The `nobreak` diverges (`return`), so the loop's type comes from
  // the break alone.
  let source =
    #|fn while_valued_never(n : Int) -> Int {
    #|  let mut i = 0
    #|  while i < n {
    #|    i = i + 1
    #|    break i
    #|  } nobreak {
    #|    return 7
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @while_valued_never(i32 %n)")
  assert_has(ir, "while_nobreak_")
}

///|
test "C-style for valued break with nobreak" {
  let source =
    #|fn for_valued(n : Int) -> Int {
    #|  for i = 0; i < n; i = i + 1 {
    #|    if i == 2 {
    #|      break i * 100
    #|    }
    #|  } nobreak {
    #|    999
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @for_valued(i32 %n)")
  assert_has(ir, "for_nobreak_")
  assert_has(ir, "%phi_")
}

///|
test "range for valued break with nobreak" {
  let source =
    #|fn range_valued(n : Int) -> Int {
    #|  for i in 0..<n {
    #|    if i == 2 {
    #|      break i * 10
    #|    }
    #|  } nobreak {
    #|    -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @range_valued(i32 %n)")
  assert_has(ir, "for_each_nobreak_")
  assert_has(ir, "%phi_")
}

///|
test "for x in array valued break with nobreak" {
  // The iterable is dropped once in the merge after the join, so
  // break predecessors do not leak it.
  let source =
    #|fn array_valued(xs : Array[Int]) -> Int {
    #|  for x in xs {
    #|    if x == 2 {
    #|      break x * 10
    #|    }
    #|  } nobreak {
    #|    -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @array_valued(ptr %xs)")
  assert_has(ir, "for_each_array_nobreak_")
  assert_has(ir, "%phi_")
}

///|
test "labelled loop valued break with nobreak" {
  let source =
    #|fn labelled_while_valued(n : Int) -> Int {
    #|  let mut i = 0
    #|  outer~: while i < n {
    #|    i = i + 1
    #|    if i == 3 {
    #|      break outer~ 30
    #|    }
    #|  } nobreak {
    #|    0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @labelled_while_valued(i32 %n)")
  assert_has(ir, "while_nobreak_")
  assert_has(ir, "%phi_")
}

///|
test "Unit nobreak accepts valueless break" {
  let source =
    #|fn while_unit(n : Int) -> Int {
    #|  let mut i = 0
    #|  while i < n {
    #|    i = i + 1
    #|    if i == 2 {
    #|      break
    #|    }
    #|  } nobreak {
    #|    ()
    #|  }
    #|  i
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @while_unit(i32 %n)")
  assert_has(ir, "while_nobreak_")
}

///|
test "Unit nobreak accepts valued break ()" {
  let source =
    #|fn while_unit_valued(n : Int) -> Int {
    #|  let mut i = 0
    #|  while i < n {
    #|    i = i + 1
    #|    if i == 2 {
    #|      break ()
    #|    }
    #|  } nobreak {
    #|    ()
    #|  }
    #|  i
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @while_unit_valued(i32 %n)")
  assert_has(ir, "while_nobreak_")
}

///|
test "iterator for valued break without a nobreak block" {
  // `for offset = ctx.offset { ... break offset ... }`: no condition
  // and no fall-through exit, so the valued break is the loop value
  // even without a `nobreak` block.
  let source =
    #|fn lex_skip(end : Int, offset : Int) -> Int {
    #|  for off = offset {
    #|    if off >= end {
    #|      break off
    #|    }
    #|    continue off + 1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @lex_skip(i32 %end, i32 %offset)")
  assert_has(ir, "for_merge_")
}

///|
test "iterator for valued break of incompatible types is rejected" {
  expect_failure(
    (
      #|fn f(c : Bool) -> Int {
      #|  for off = 0 {
      #|    if c {
      #|      break 1
      #|    } else {
      #|      break "x"
      #|    }
      #|  }
      #|}
    ),
    "for loop: break values have incompatible types",
  )
}

///|
test "for x in code_unit_iter with init binders and nobreak" {
  let source =
    #|fn offset_to_position(s : String) -> (Int, Int) {
    #|  for c in s.code_unit_iter(); line = 1, column = 0 {
    #|    if c == 10 {
    #|      break (line + 1, 0)
    #|    } else {
    #|      continue line, column + 1
    #|    }
    #|  } nobreak {
    #|    (line, column)
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @offset_to_position(ptr %s)")
  assert_has(ir, "for_each_array_nobreak_")
}

///|
test "errors: valued break in loops without nobreak is rejected" {
  expect_failure(
    (
      #|fn f() -> Int {
      #|  for i in 0..<10 {
      #|    break 1
      #|  }
      #|  0
      #|}
    ),
    "valued 'break' in a 'for x in ...' loop without a 'nobreak' block is not supported in the subset; add a 'nobreak' block or remove the break value",
  )
  expect_failure(
    (
      #|fn f(xs : Array[Int]) -> Int {
      #|  for x in xs {
      #|    break 1
      #|  }
      #|  0
      #|}
    ),
    "valued 'break' in a 'for x in ...' loop without a 'nobreak' block is not supported in the subset; add a 'nobreak' block or remove the break value",
  )
  expect_failure(
    (
      #|fn f(n : Int) -> Int {
      #|  for i = 0; i < n; i = i + 1 {
      #|    break 1
      #|  }
      #|  0
      #|}
    ),
    "valued 'break' in a 'for' loop without a 'nobreak' block is not supported in the subset; add a 'nobreak' block or remove the break value",
  )
}

///|
test "errors: break values of incompatible types are rejected" {
  expect_failure(
    (
      #|fn f(c : Bool) -> Int {
      #|  blk~: {
      #|    if c {
      #|      break blk~ "x"
      #|    }
      #|    42
      #|  }
      #|}
    ),
    "labelled block 'blk~': break value of type String does not match the fall-through value of type Int",
  )
  expect_failure(
    (
      #|fn f(n : Int) -> Int {
      #|  while n > 0 {
      #|    break "x"
      #|  } nobreak {
      #|    0
      #|  }
      #|}
    ),
    "while loop: break value of type String does not match the fall-through value of type Int",
  )
  // Two break points disagreeing with each other.
  expect_failure(
    (
      #|fn f(c : Bool, d : Bool) -> Int {
      #|  blk~: {
      #|    if c {
      #|      break blk~ 1
      #|    }
      #|    if d {
      #|      break blk~ "x"
      #|    }
      #|    2
      #|  }
      #|}
    ),
    "labelled block 'blk~': break values have incompatible types Int and String",
  )
}
