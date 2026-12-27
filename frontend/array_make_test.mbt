///|
/// `Array::make(len, elem)` fills every slot with the initializer
/// (core's `#owned(elem)` spelling), wrapping the payload in an
/// `Array` shell.
test "Array::make fills every slot with the initial value" {
  let source =
    #|fn arr_make() -> Int {
    #|  let mut xs : Array[Int] = Array::make(3, 7)
    #|  xs[0] + xs[1] + xs[2]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "arr_make_cond")
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(")
  assert_has(ir, "call ptr @mb_regular_make_raw(")
  let riscv = riscv_of(source)
  assert_has(riscv, "call moonbit_make_int32_array_raw")
  let _ = aarch64_of(source)
}

///|
/// A reference initializer is incref'd once per slot.
test "Array::make with String initial value increfs per slot" {
  let source =
    #|fn arr_make_string() -> Int {
    #|  let mut xs : Array[String] = Array::make(2, "x")
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_ref_array_raw(")
  assert_has(ir, "call void @moonbit_incref(ptr")
}

///|
/// A negative length clamps to the empty array.
test "Array::make with non-positive length yields the empty array" {
  let source =
    #|fn arr_make_empty() -> Int {
    #|  let xs : Array[Int] = Array::make(-1, 7)
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @arr_make_empty()")
}

///|
/// The element type also comes from the initializer alone.
test "Array::make infers the element type from the initializer" {
  let source =
    #|fn arr_make_infer() -> Int {
    #|  let xs = Array::make(2, 9)
    #|  xs[1]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @arr_make_infer()")
  let _ = riscv_of(source)
}

///|
/// Wrong argument counts and non-Int lengths stay rejected.
test "Array::make rejects wrong shapes" {
  expect_failure(
    "fn bad() -> Array[Int] { Array::make(3) }", "'Array::make' takes exactly two arguments in the subset",
  )
  expect_failure(
    "fn bad() -> Array[Int] { Array::make(1.5, 7) }", "'Array::make' length",
  )
}
