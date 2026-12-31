///|
test "UninitializedArray::make binds T from the enclosing expectation" {
  // Core `Array::unsafe_make_uninit` (builtin/array.mbt:51) builds
  // `{ buf: UninitializedArray::make(len), len, }` inside a generic
  // function: `T` occurs only in the return types
  // `UninitializedArray[T]` / `Array[T]`, never in an argument, so
  // both calls must bind it from the enclosing expectation. The
  // shell literal desugars through the dedicated
  // `SArrayUnsafeMakeUninit` node like the qualified call form.
  let source =
    #|pub fn[T] UninitializedArray::make(size : Int32) -> UninitializedArray[T] = "%fixedarray.make_uninit"
    #|pub fn[T] Array::unsafe_make_uninit(len : Int32) -> Array[T] {
    #|  { buf: UninitializedArray::make(len), len, }
    #|}
    #|fn make_ints(len : Int32) -> Array[Int32] { Array::unsafe_make_uninit(len) }
    #|fn make_direct() -> UninitializedArray[Int32] { UninitializedArray::make(5) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @make_ints(i32 %len)")
  assert_has(ir, "define ptr @make_direct()")
}

///|
/// With the inline-prim stub declared, an annotated
/// `UninitializedArray::make` must still take the element type from
/// the annotation (the dedicated `SUninitMake` node), not fall
/// back to the generic call route.
test "UninitializedArray::make with a declared inline-prim stub takes the annotation's element type" {
  let source =
    #|pub fn[T] UninitializedArray::make(size : Int32) -> UninitializedArray[T] = "%fixedarray.make_uninit"
    #|fn make_bytes(n : Int32) -> Int32 {
    #|  let data : UninitializedArray[Byte] = UninitializedArray::make(n * 2)
    #|  data.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @make_bytes(i32 %n)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "UninitializedArray::make through the qualified call form binds T" {
  // The `SUninitMake` extraction fallback (no local declaration)
  // takes the element type from the enclosing `expected` context.
  let source =
    #|fn make_direct() -> UninitializedArray[Int32] { UninitializedArray::make(5) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @make_direct()")
}
