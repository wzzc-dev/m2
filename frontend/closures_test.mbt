///|
test "closure literals allocate an environment object and indirect-call" {
  let source =
    #|fn make_adder(base : Int) -> (Int) -> Int {
    #|  (x : Int) => x + base
    #|}
    #|fn apply_adder() -> Int {
    #|  let add = make_adder(10)
    #|  add(5)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @make_adder(i32 %base)")
  // Headed kind-3 environment: layout 7 (first closure signature; ids 0..2 are the built-in views ArrayView, MutArrayView and BytesView, plus VIEW_LAYOUT_RESERVE=4 spare ids),
  // 16 bytes ({ ptr, i32 }), reference counted.
  assert_has(ir, "call ptr @mb_closure_make_raw(i32 7, i32 16)")
  assert_has(ir, "store ptr @make_adder__closure_")
  assert_has(ir, "store i32 %base, ptr")
  assert_has(ir, "define i32 @make_adder__closure_")
  assert_has(ir, "define i32 @apply_adder()")
  assert_has(ir, "call i32 %3(ptr %0, i32 5)")
  assert_has(ir, "call void @mb_drop_closure_env(ptr %0)")
  assert_has(ir, "getelementptr { ptr, i32 }")
  assert_has(ir, "define void @mb_drop_closure_env(ptr")
  assert_has(
    ir, "call void @mb_register_layout(i32 7, i32 0, ptr @mb_layout_closure_7)",
  )
  assert_has(
    ir, "call void @mb_register_layout_drop(i32 7, ptr @mb_drop_closure_env)",
  )
}

///|
test "higher-order function takes and applies a function value" {
  let source =
    #|fn apply_twice(f : (Int) -> Int, x : Int) -> Int { f(f(x)) }
    #|fn twice_via_literal() -> Int { apply_twice((x : Int) => x + 3, 1) }
    #|fn twice_via_param() -> Int { apply_twice(make_adder(2), 10) }
    #|fn make_adder(base : Int) -> (Int) -> Int {
    #|  (x : Int) => x + base
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @apply_twice(ptr %f, i32 %x)")
  // Each call borrows `f` with an incref; the parameter scope drops
  // it once at the end through the shared environment helper.
  assert_has(ir, "call void @mb_incref(ptr %f)")
  assert_has(ir, "call i32 %3(ptr %f, i32 %x)")
  assert_has(ir, "call void @mb_drop_closure_env(ptr %f)")
  assert_has(ir, "call ptr @mb_closure_make_raw(i32 7, i32 8)")
  assert_has(ir, "call ptr @mb_closure_make_raw(i32 8, i32 16)")
  assert_has(ir, "call i32 @apply_twice(ptr")
}

///|
test "closures capture let mut variables by reference" {
  let source =
    #|fn mutable_counter() -> Int {
    #|  let mut count = 0
    #|  let bump = () => { count = count + 1; count }
    #|  bump()
    #|  bump()
    #|  count
    #|}
  let ir = ir_of(source)
  // Mutable capture: the environment stores a `ptr` to the alloca, so
  // the closure function loads the pointer and writes through it.
  assert_has(ir, "define i32 @mutable_counter()")
  assert_has(ir, "getelementptr { ptr, ptr }")
  assert_has(ir, "load ptr, ptr")
  assert_has(ir, "call i32 %")
}

///|
test "closures can return function values (currying)" {
  let source =
    #|fn make_adder(base : Int) -> (Int) -> Int {
    #|  (x : Int) => x + base
    #|}
    #|fn add_10() -> (Int) -> Int { make_adder(10) }
    #|fn curried() -> Int {
    #|  let add10 = add_10()
    #|  add10(32)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @add_10()")
  assert_has(ir, "define i32 @curried()")
  assert_has(ir, "call ptr @add_10()")
}

///|
test "riscv64 and aarch64 assembly for closures uses indirect calls" {
  let source =
    #|fn make_adder(base : Int) -> (Int) -> Int {
    #|  (x : Int) => x + base
    #|}
    #|fn apply_adder() -> Int {
    #|  let add = make_adder(10)
    #|  add(5)
    #|}
  let riscv = riscv_of(source)
  assert_has(riscv, ".global make_adder")
  assert_has(riscv, "call mb_closure_make_raw")
  assert_has(riscv, "jalr")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _make_adder")
  assert_has(aarch64, "bl _mb_closure_make_raw")
  assert_has(aarch64, "blr")
}

///|
test "closure environments with counted captures are reference counted" {
  let source =
    #|fn make_greeter(name : String) -> (Int) -> Int {
    #|  (x : Int) => name.length() + x
    #|}
    #|fn greet_and_discard() -> Int {
    #|  let g = make_greeter("hello")
    #|  g(2)
    #|}
  let ir = ir_of(source)
  // The environment's counted capture (the String) is incref'd on
  // store, and the shared helper drops it when the environment's
  // last reference goes away.
  assert_has(ir, "call ptr @mb_closure_make_raw(i32 7, i32 16)")
  assert_has(ir, "call void @mb_incref(ptr %name)")
  assert_has(ir, "call void @mb_drop_closure_env(ptr")
  assert_has(
    ir, "call void @mb_register_layout(i32 7, i32 1, ptr @mb_layout_closure_7)",
  )
  assert_has(
    ir, "call void @mb_register_layout_drop(i32 7, ptr @mb_drop_closure_env)",
  )
  let riscv = riscv_of(source)
  assert_has(riscv, "call mb_drop_closure_env")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "bl _mb_drop_closure_env")
}

///|
test "discarded closures drop through the environment helper" {
  let source =
    #|fn make_adder(base : Int) -> (Int) -> Int {
    #|  (x : Int) => x + base
    #|}
    #|fn discard_closure() -> Int {
    #|  let _ = make_adder(10)
    #|  42
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call void @mb_drop_closure_env(ptr")
  assert_has(ir, "call ptr @mb_closure_make_raw(i32 7, i32 16)")
}

///|
test "errors: closure typing rules" {
  expect_failure(
    "fn f() -> Int { let g = (x : Int) => x + true; g(1) }", "operand of '+': expected Int, found Bool",
  )
  expect_failure(
    "fn f() -> Int { let g = (x : Int) => x + 1; g(true) }", "argument 1 of call to a function value: expected Int, found Bool",
  )
  expect_failure(
    "fn f() -> Int { let g = (x : Int) => x; g(1, 2) }", "call to a function value expects 1 argument(s), got 2",
  )
  expect_failure(
    "fn f() -> Int { let g = (x : Int) => x; g + 1 }", "operand of '+': expected Int, found",
  )
  expect_failure(
    "fn f() -> Int { 1(2) }", "cannot call a value of type Int; expected a function type",
  )
  expect_failure(
    "fn f() -> Int { let g = (x : Int) => x; g() }", "call to a function value expects 1 argument(s), got 0",
  )
  expect_failure(
    "fn f(x : Int) -> Int { let g = (y : Int) => y + missing; g(1) }", "unknown variable 'missing'",
  )
  expect_failure(
    "fn f() -> (Int) -> Bool { (x : Int) => x }", "body of function 'f': expected",
  )
}

///|
test "arrays of function values store and call closure elements" {
  let source =
    #|fn fn_array_apply() -> Int {
    #|  let fs = [(x : Int) => x + 1, (x : Int) => x * 10]
    #|  fs[0](5) + fs[1](5)
    #|}
    #|
    #|fn fn_array_for_in() -> Int {
    #|  let fs = [(x : Int) => x + 1, (x : Int) => x * 10]
    #|  let mut total = 0
    #|  for f in fs {
    #|    total = total + f(3)
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @fn_array_apply")
  assert_has(ir, "define i32 @fn_array_for_in")
  // Function elements live in a reference array (kind 2), so the
  // literal allocates a REF_ARRAY and indexing increfs the element.
  assert_has(ir, "call ptr @mb_ref_array_make_raw(i32 2)")
  assert_has(ir, "call void @mb_incref(ptr")
  assert_has(ir, "call i32 %")
}

///|
test "arrays of function values accept push and index assignment" {
  let source =
    #|fn fn_array_push() -> Int {
    #|  let mut fs = [(x : Int) => x]
    #|  fs.push((x : Int) => x + 100)
    #|  fs[1](1)
    #|}
    #|
    #|fn fn_array_index_set() -> Int {
    #|  let mut fs = [(x : Int) => x + 1]
    #|  fs[0] = (x : Int) => x * 2
    #|  fs[0](21)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @fn_array_push")
  assert_has(ir, "define i32 @fn_array_index_set")
  assert_has(ir, "call ptr @mb_array_push_ref(ptr")
}
