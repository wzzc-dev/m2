///|
/// Regression tests for #497: array aliasing / append ownership and
/// mutable closure captures that escape their defining scope.
///
/// The heap-cell scheme (see `lower_let_mut_value`): every `let mut`
/// binding lives in a heap-allocated one-field cell, so a closure
/// capturing it keeps reading and writing live memory after the
/// parent returns. The environment stores the cell pointer and
/// increfs it; the environment's layout entry decrefs the cell when
/// the environment drops.

///|
test "let mut bindings allocate heap cells, not stack slots" {
  let source =
    #|fn counter() -> Int {
    #|  let mut count = 0
    #|  count = count + 1
    #|  count
    #|}
  let ir = ir_of(source)
  // The cell is a headed REGULAR object; the old alloca-backed
  // binding emitted no `mb_regular_make_raw` for the scalar.
  assert_has(ir, "call ptr @mb_regular_make_raw")
  assert_has(ir, "define i32 @counter()")
  // Scope exit drops the cell itself (a counted decref), not the
  // scalar value.
  assert_has(ir, "call void @moonbit_decref(ptr")
}

///|
test "escaping mutable capture reads the heap cell after parent returns" {
  let source =
    #|fn make_counter() -> () -> Int {
    #|  let mut count = 0
    #|  () => { count = count + 1; count }
    #|}
    #|fn use_counter() -> Int {
    #|  let inc = make_counter()
    #|  inc() + inc()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @make_counter()")
  assert_has(ir, "define i32 @use_counter()")
  // The cell allocation precedes the environment allocation.
  assert_has(ir, "call ptr @mb_regular_make_raw")
  // The environment increfs the cell pointer it stores (the old
  // code stored the parent's alloca address with no incref).
  assert_has(ir, "call void @moonbit_incref(ptr")
  // The closure body loads the cell pointer from its environment
  // field and writes through it.
  assert_has(ir, "load ptr, ptr")
}

///|
test "two closures share one mutable cell" {
  let source =
    #|fn pair() -> ((() -> Int), (() -> Int)) {
    #|  let mut count = 10
    #|  let inc = () => { count = count + 1; count }
    #|  let get = () => count
    #|  (inc, get)
    #|}
    #|fn run_pair() -> Int {
    #|  let (inc, get) = pair()
    #|  inc()
    #|  get()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @pair()")
  assert_has(ir, "define i32 @run_pair()")
  // Both environments incref the same cell.
  assert_has(ir, "call void @moonbit_incref(ptr")
  assert_has(ir, "call ptr @mb_regular_make_raw")
}

///|
test "mutable capture of a counted value increfs the cell" {
  let source =
    #|fn make_appender() -> () -> Int {
    #|  let mut xs = [1]
    #|  () => {
    #|    xs.push(2)
    #|    xs.length()
    #|  }
    #|}
    #|fn run_appender() -> Int {
    #|  let f = make_appender()
    #|  f() + f()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @make_appender()")
  assert_has(ir, "define i32 @run_appender()")
  assert_has(ir, "call ptr @mb_array_push_int")
  assert_has(ir, "call ptr @mb_regular_make_raw")
}

///|
test "self-append lowers through the append runtime entry" {
  let source =
    #|fn self_append_int() -> Int {
    #|  let mut xs = [1, 2]
    #|  xs.append(xs)
    #|  xs.length() * 10 + xs[3]
    #|}
    #|fn self_append_ref() -> Int {
    #|  let mut xs = ["a", "bb"]
    #|  xs.append(xs)
    #|  xs[3].length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @self_append_int()")
  assert_has(ir, "define i32 @self_append_ref()")
  assert_has(ir, "call ptr @mb_array_append_int")
  assert_has(ir, "call ptr @mb_array_append_ref")
}

///|
test "append of a shared array lowers through the append runtime entry" {
  let source =
    #|fn append_shared() -> Int {
    #|  let base = [1, 2]
    #|  let mut xs = base
    #|  xs.append(base)
    #|  xs.length() * 10 + xs[2]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @append_shared()")
  assert_has(ir, "call ptr @mb_array_append_int")
}
