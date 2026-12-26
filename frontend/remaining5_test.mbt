///|
/// builtin 第一轮-32（尾巴）：`Array::unsafe_blit` 静态提取。
///
/// 核心 `Array::unsafe_blit(dst, dst_offset, src, src_offset, len)`
/// （`builtin/array_block.mbt`）只读 `dst.buffer().0` /
/// `src.buffer().0` 后委托 `FixedArray::unsafe_blit`——不增长、不
/// 重分配，源必须也是 `Array`。前端 `Array[T]` 与 `FixedArray[T]` /
/// `UninitializedArray[T]` 堆布局相同（payload 指针 + 头部 `meta`），
/// `drop_value` 对 `ResArray` 同样 decref，故复用同一
/// `SFixedArrayCopy` 节点；typecheck 按族配对：`Array` 目标只接受
/// `Array` 源，`FixedArray` / `UninitializedArray` 目标不接受 `Array`
/// 源，元素类型须一致。
test "Array::unsafe_blit copies between Array[Int] values" {
  let source =
    #|fn arr_unsafe_blit() -> Int {
    #|  let mut dst : Array[Int] = [0, 0, 0, 0, 0]
    #|  let src : Array[Int] = [1, 2, 3, 4, 5]
    #|  Array::unsafe_blit(dst, 1, src, 2, 2)
    #|  dst[0] * 10000 + dst[1] * 1000 + dst[2] * 100 + dst[3] * 10 + dst[4]
    #|}
  let ir = ir_of(source)
  // The shared copy loop branches on aliasing, then walks forward
  // or backward; the merge drops both owned references.
  assert_has(ir, "fa_copy_same")
  assert_has(ir, "fa_copy_diff")
  assert_has(ir, "call void @moonbit_decref(ptr")
  let riscv = riscv_of(source)
  assert_has(riscv, "call moonbit_make_int32_array_raw")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "bl _moonbit_make_int32_array_raw")
}

///|
test "Array::unsafe_blit copies reference elements with incref" {
  let source =
    #|fn arr_unsafe_blit_string() -> Int {
    #|  let mut dst : Array[String] = ["a", "b", "c"]
    #|  let src : Array[String] = ["x", "y", "z"]
    #|  Array::unsafe_blit(dst, 0, src, 1, 2)
    #|  dst[1].length() + dst[2].length()
    #|}
  let ir = ir_of(source)
  // Ref-array elements are incref'd on store and the overwritten
  // slots are dropped by the copy loop.
  assert_has(ir, "call ptr @moonbit_make_ref_array_raw(i32 ")
  assert_has(ir, "call void @moonbit_incref(ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Array::unsafe_blit self-alias walks in memmove order" {
  let source =
    #|fn arr_unsafe_blit_self() -> Int {
    #|  let mut xs : Array[Int] = [1, 2, 3, 4, 5]
    #|  Array::unsafe_blit(xs, 2, xs, 0, 3)
    #|  xs[0] * 10000 + xs[1] * 1000 + xs[2] * 100 + xs[3] * 10 + xs[4]
    #|}
  let ir = ir_of(source)
  // Aliased pointers take the same-ptr branch and pick the walk
  // direction from the offset comparison.
  assert_has(ir, "fa_copy_same")
  assert_has(ir, "fa_copy_fwd")
  assert_has(ir, "fa_copy_bwd")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Array::unsafe_blit rejects wrong arity" {
  let bad =
    #|fn bad() -> Int {
    #|  let mut dst : Array[Int] = [0, 0]
    #|  let src : Array[Int] = [1, 2]
    #|  Array::unsafe_blit(dst, 0, src, 0)
    #|  dst[0]
    #|}
  expect_failure(
    bad, "'Array::unsafe_blit' takes exactly five arguments in the subset",
  )
}

///|
test "Array::unsafe_blit rejects a FixedArray source" {
  let bad =
    #|fn bad() -> Int {
    #|  let mut dst : Array[Int] = [0, 0, 0]
    #|  let src : FixedArray[Int] = [1, 2, 3]
    #|  Array::unsafe_blit(dst, 0, src, 0, 2)
    #|  dst[0]
    #|}
  expect_failure(bad, "'Array::unsafe_blit' source: expected an Array type, found FixedArray[Int]")
}

///|
test "Array::unsafe_blit rejects mismatched element types" {
  let bad =
    #|fn bad() -> Int {
    #|  let mut dst : Array[Int] = [0, 0, 0]
    #|  let src : Array[String] = ["a", "b", "c"]
    #|  Array::unsafe_blit(dst, 0, src, 0, 2)
    #|  dst[0]
    #|}
  expect_failure(bad, "'Array::unsafe_blit' source: expected element type Int, found String")
}

///|
test "Array::unsafe_blit rejects a non-Array destination" {
  let bad =
    #|fn bad() -> Int {
    #|  let mut dst : FixedArray[Int] = [0, 0, 0]
    #|  let src : Array[Int] = [1, 2, 3]
    #|  Array::unsafe_blit(dst, 0, src, 0, 2)
    #|  dst[0]
    #|}
  expect_failure(
    bad, "'Array::unsafe_blit' destination: expected an Array type, found FixedArray[Int]",
  )
}
