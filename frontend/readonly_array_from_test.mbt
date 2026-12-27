///|
test "ReadOnlyArray::from_array copies an Array into a fresh payload" {
  // quickcheck's `impl[X : Arbitrary] Arbitrary for ReadOnlyArray[X]`
  // and the regex engine's `desc: Sequence(ReadOnlyArray::from_array(exprs))`
  // both build `ReadOnlyArray` from an `Array` source.
  let source =
    #|fn copy_it(xs : Array[Int]) -> ReadOnlyArray[Int] {
    #|  ReadOnlyArray::from_array(xs)
    #|}
    #|fn first_it(xs : Array[Int]) -> Int {
    #|  ReadOnlyArray::from_array(xs)[0]
    #|}
    #|fn len_it(xs : Array[Int]) -> Int {
    #|  ReadOnlyArray::from_array(xs).length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @copy_it(ptr %xs)")
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(i32 %")
  assert_has(ir, "define i32 @first_it(ptr %xs)")
  assert_has(ir, "define i32 @len_it(ptr %xs)")
}

///|
test "ReadOnlyArray::from_array accepts FixedArray and ArrayView sources" {
  let source =
    #|fn from_fa(xs : FixedArray[Int]) -> ReadOnlyArray[Int] {
    #|  ReadOnlyArray::from_array(xs)
    #|}
    #|fn from_view(xs : Array[Int]) -> ReadOnlyArray[Int] {
    #|  ReadOnlyArray::from_array(xs[0:2])
    #|}
    #|fn from_roa(xs : ReadOnlyArray[Int]) -> ReadOnlyArray[Int] {
    #|  ReadOnlyArray::from_array(xs)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @from_fa(ptr %xs)")
  assert_has(ir, "define ptr @from_view(ptr %xs)")
  assert_has(ir, "define ptr @from_roa(ptr %xs)")
}

///|
test "ReadOnlyArray::from_array rejects a non-array argument" {
  expect_failure(
    "fn f() -> ReadOnlyArray[Int] { ReadOnlyArray::from_array(1) }", "'ReadOnlyArray::from_array' requires an Array, FixedArray, ReadOnlyArray, ArrayView or MutArrayView in the subset, found Int",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> ReadOnlyArray[Int] { ReadOnlyArray::from_array(xs, xs) }",
    "'ReadOnlyArray::from_array' takes exactly one argument in the subset",
  )
}
