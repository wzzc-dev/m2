///|
/// Core's implicit array -> `ArrayView` coercion: an `Array[T]`,
/// `FixedArray[T]` or `ReadOnlyArray[T]` value in an `ArrayView[T]`
/// parameter position becomes a whole-array view (e.g. core's
/// `Bytes::from_array(arr : ArrayView[Byte])` called with a plain
/// `Array[Byte]` / `FixedArray[Byte]` / `ReadOnlyArray[Byte]`
/// literal). The coercion rewrites the argument to the same
/// `TEArrayView` node an unguarded `arr[:]` slice produces, so the
/// lowering is shared.
test "array to ArrayView coercion in a declared ArrayView parameter" {
  let source =
    #|pub fn Bytes::from_array(arr : ArrayView[Byte]) -> Bytes {
    #|  Bytes::make(arr.length(), b'a')
    #|}
    #|fn from_array_param(xs : Array[Byte]) -> Bytes {
    #|  Bytes::from_array(xs)
    #|}
    #|fn from_fixed_param(xs : FixedArray[Byte]) -> Bytes {
    #|  Bytes::from_array(xs)
    #|}
    #|fn from_readonly_param(xs : ReadOnlyArray[Byte]) -> Bytes {
    #|  Bytes::from_array(xs)
    #|}
    #|fn from_readonly_literal() -> Bytes {
    #|  let arr : ReadOnlyArray[Byte] = [b'h', b'i']
    #|  Bytes::from_array(arr)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Bytes__from_array(ptr %arr)")
  assert_has(ir, "define ptr @from_array_param(ptr %xs)")
  assert_has(ir, "define ptr @from_fixed_param(ptr %xs)")
  assert_has(ir, "define ptr @from_readonly_param(ptr %xs)")
  assert_has(ir, "define ptr @from_readonly_literal()")
}

///|
test "array to ArrayView coercion keeps element mismatch rejected" {
  let source =
    #|pub fn Bytes::from_array(arr : ArrayView[Byte]) -> Bytes {
    #|  Bytes::make(arr.length(), b'a')
    #|}
    #|fn f(xs : Array[Int]) -> Bytes {
    #|  Bytes::from_array(xs)
    #|}
  expect_failure(
    source,
    "argument 1 of call to 'Bytes::from_array': expected ArrayView[Byte], found Array[Int]",
  )
}
