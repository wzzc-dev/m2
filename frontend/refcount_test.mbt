///|
test "Array[String] literal lowers to moonbit_make_ref_array_raw with incref/decref" {
  let source =
    #|fn string_array_length() -> Int {
    #|  let xs = ["aa", "b", "ccc"]
    #|  xs.length()
    #|}
    #|fn first_length(xs : Array[String]) -> Int {
    #|  xs[0].length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @string_array_length()")
  assert_has(ir, "call ptr @moonbit_make_ref_array_raw(i32 3)")
  assert_has(ir, "call ptr @moonbit_make_string_raw(i32 2)")
  assert_has(ir, "call ptr @moonbit_make_string_raw(i32 1)")
  assert_has(ir, "call ptr @moonbit_make_string_raw(i32 3)")
  assert_has(ir, "getelementptr [0 x ptr]")
  assert_has(ir, "store ptr")
  // The binding is dropped at scope exit and the read increfs the element.
  assert_has(ir, "call void @moonbit_decref(ptr")
  assert_has(ir, "call void @moonbit_incref(ptr")
  // Parameter `xs` is borrowed: reading it increfs, then the borrow is dropped.
  assert_has(ir, "define i32 @first_length(ptr %xs)")
  assert_has(ir, "load ptr, ptr")
}

///|
test "Array[Array[Int]] literal and nested index lower with ref-array calls" {
  let source =
    #|fn nested_sum() -> Int {
    #|  let rows = [[1, 2], [3, 4, 5]]
    #|  rows[0][1] + rows[1][2]
    #|}
    #|fn deep_sum() -> Int {
    #|  let grid = [[[1, 2], [3]], [[4, 5, 6]]]
    #|  grid[0][1][0] + grid[1][0][2]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_ref_array_raw(i32 2)")
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(i32 2)")
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(i32 3)")
  assert_has(ir, "call ptr @moonbit_make_ref_array_raw(i32 1)")
  assert_has(ir, "call void @moonbit_decref(ptr")
  assert_has(ir, "call void @moonbit_incref(ptr")
}

///|
test "index write on a reference array stores then decrefs the old element" {
  let source =
    #|fn replace_first() -> Int {
    #|  let mut xs = ["old", "keep"]
    #|  xs[0] = "new"
    #|  xs[1].length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_ref_array_raw(i32 2)")
  assert_has(ir, "call ptr @moonbit_make_string_raw(i32 3)")
  // Old element decref comes after the store of the new value.
  match ir.find("store ptr %") {
    Some(store_at) =>
      match ir.find("call void @moonbit_decref") {
        Some(decref_at) =>
          if decref_at < store_at {
            fail("expected a decref of the replaced element after its store")
          }
        None => fail("expected an moonbit_decref call after the ptr store")
      }
    None => fail("expected a ptr store in the IR")
  }
}

///|
test "let mut reassignment decrefs the previous value before storing the new one" {
  let source =
    #|fn reassign() -> Int {
    #|  let mut s = "first"
    #|  s = "second"
    #|  s.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_string_raw(i32 5)")
  assert_has(ir, "call ptr @moonbit_make_string_raw(i32 6)")
  assert_has(ir, "call void @moonbit_decref(ptr")
  assert_has(ir, "call void @moonbit_incref(ptr")
}

///|
test "for x in Array[String] drops each element reference per iteration" {
  let source =
    #|fn total_length(xs : Array[String]) -> Int {
    #|  let mut total = 0
    #|  for s in xs {
    #|    total = total + s.length()
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_cond_")
  assert_has(ir, "call void @moonbit_incref(ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
}

///|
test "errors: reference array element type rules" {
  expect_failure(
    "fn f() -> Int { let xs = [\"a\", 1]; xs.length() }", "array literal element: expected String, found Int",
  )
  expect_failure(
    "fn f(xs : Array[String]) -> Unit { xs[0] = 1; () }", "assigned array element: expected String, found Int",
  )
  expect_failure(
    "fn f(xs : Array[String]) -> Unit { xs[0] += 1; () }", "augmented index assignment '+=' requires an integer or floating-point element type in the subset, found Array[String]",
  )
  expect_failure(
    "fn f(xs : Array[String]) -> Int { xs[0] + xs[1] }", "body of function 'f': expected Int, found String",
  )
}
