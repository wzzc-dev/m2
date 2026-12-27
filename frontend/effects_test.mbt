///|
/// `handle` as an ordinary identifier (a `let` binding / parameter,
/// as in core's `env.mbt`) is not the handler expression: the
/// prepass only rewrites `handle {`.
test "handle as an identifier is not rewritten" {
  let source =
    #|fn read(handle : Int32) -> Int32 {
    #|  let handle2 = handle + 1
    #|  handle2
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @read(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "effect declaration and handle lower to handler frame and body" {
  let source =
    #|effect Console {
    #|  println(String) -> Unit
    #|}
    #|
    #|fn greet(name : String) -> Int {
    #|  handle {
    #|    raise Console.println("hi")
    #|    42
    #|  } with Console {
    #|    println(msg) => resume(())
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @greet")
  assert_has(ir, "__mb_handler_stack")
  assert_has(ir, "moonbit_malloc")
}

///|
test "effect operation with return value resumes with a value" {
  let source =
    #|effect Ask {
    #|  ask() -> Int
    #|}
    #|
    #|fn ask_once() -> Int {
    #|  handle {
    #|    raise Ask.ask()
    #|  } with Ask {
    #|    ask() => resume(42)
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @ask_once")
  assert_has(ir, "__mb_handler_stack")
}

///|
test "riscv64 and aarch64 assembly for effect handlers" {
  let source =
    #|effect Ask {
    #|  ask() -> Int
    #|}
    #|
    #|fn ask_once() -> Int {
    #|  handle {
    #|    raise Ask.ask()
    #|  } with Ask {
    #|    ask() => resume(42)
    #|  }
    #|}
  let rv = riscv_of(source)
  let a64 = aarch64_of(source)
  assert_has(rv, "__mb_handler_stack")
  assert_has(a64, "__mb_handler_stack")
}

///|
test "early return inside handle restores the handler stack" {
  let source =
    #|effect Ask {
    #|  ask() -> Int
    #|}
    #|
    #|fn ask_early_return() -> Int {
    #|  handle {
    #|    return 1
    #|  } with Ask {
    #|    ask() => resume(42)
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @ask_early_return")
  // The early return restores the saved handler-stack head and frees
  // the frame before returning, rather than leaving it pushed.
  assert_has(ir, "store ptr")
  assert_has(ir, "call void @moonbit_deferred_free(ptr")
}

///|
test "early break and continue inside handle restore the handler stack" {
  let source =
    #|effect Ask {
    #|  ask() -> Int
    #|}
    #|
    #|fn ask_break() -> Int {
    #|  let mut i = 0
    #|  handle {
    #|    while i < 10 {
    #|      i = i + 1
    #|      if i == 3 {
    #|        break
    #|      }
    #|    }
    #|  } with Ask {
    #|    ask() => resume(42)
    #|  }
    #|  i
    #|}
    #|
    #|fn ask_continue() -> Int {
    #|  let mut i = 0
    #|  handle {
    #|    while i < 5 {
    #|      i = i + 1
    #|      if i == 2 {
    #|        continue
    #|      }
    #|    }
    #|  } with Ask {
    #|    ask() => resume(42)
    #|  }
    #|  i
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @ask_break")
  assert_has(ir, "define i32 @ask_continue")
  // Both early exits restore the handler stack before branching.
  assert_has(ir, "call void @moonbit_deferred_free(ptr")
}

///|
test "errors: unknown effect and operation" {
  let missing_op =
    #|effect Ask {
    #|  ask() -> Int
    #|}
    #|
    #|fn f() -> Int {
    #|  handle {
    #|    raise Ask.missing()
    #|  } with Ask {
    #|    ask() => resume(1)
    #|  }
    #|}
  expect_failure(missing_op, "unknown operation 'missing' of effect 'Ask'")
  let unknown_effect =
    #|fn f() -> Int {
    #|  handle {
    #|    raise Nope.ask()
    #|  } with Nope {
    #|    ask() => resume(1)
    #|  }
    #|}
  expect_failure(unknown_effect, "unknown effect 'Nope' in 'handle'")
}

///|
test "errors: resume outside a handler clause" {
  let outside =
    #|fn f() -> Int {
    #|  resume(1)
    #|}
  expect_failure(
    outside, "'resume' is only supported inside an effect handler clause",
  )
}
