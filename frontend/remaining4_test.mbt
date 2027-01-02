///|
/// builtin 第一轮-31：`-30` 新暴露的两个静态方法收口。
///
/// `UninitializedArray::unsafe_make_and_blit_with_init`：核心是
/// `#intrinsic("%fixedarray.make_with_init_blit")`——先
/// `unchecked_fill(0, init, allocate_len)`，再把 `blit_len` 个
/// 元素 blit 覆盖到 `dst_offset`。前端的
/// `SUninitMakeWithInitBlit` / `TEUninitMakeWithInitBlit` /
/// `lower_uninit_make_with_init_blit` 链路已由 intrinsic 拼写
/// 完整实现，本轮只补 `UninitializedArray::` 静态提取分支
/// （六参 positional：src / allocate_len / init / src_offset /
/// dst_offset / blit_len），不改共享节点语义。
///
/// `Array::makei(length, f)`：核心签名 `raise?`，`length <= 0`
/// 得空数组，否则逐下标调 `f(i)`。前端此前无 `Array::make` /
/// `SArrayMake` 路径，只有 `FixedArray::makei`；本轮新增
/// `SArrayMakei` / `TEArrayMakei`（镜像 `FixedArray::makei` 的
/// expected 上下文与闭包形状校验），lower 复用同一 `makei` 循环
/// （`alloc_array_payload` / `element_ptr` 只看元素类型，
/// `Array[T]` 与 `FixedArray[T]` 堆布局相同）。闭包返回值是
/// 新鲜自有所有权，直接 store 不 incref；`raise?` 闭包在子集
/// 内仍拒绝（与 `FixedArray::makei` 同一限制）。
///
/// 保留拒绝（第二轮）：`Array::blit_to`、`Default::default`、
/// `Show::output`、`<+`（`TemplateWriting`，含 `char.mbt` /
/// `v128.mbt` / `bytesview.mbt`）。每个放行类至少 2 个正例
/// + 1 个负例，保留类各加 1 个拒绝负例。
test "unsafe_make_and_blit_with_init fills then blits" {
  let source =
    #|fn with_init_fill() -> Int {
    #|  let src : UninitializedArray[Int] = UninitializedArray::make(2)
    #|  let dst = UninitializedArray::unsafe_make_and_blit_with_init(
    #|    src, 4, 7, 0, 1, 1,
    #|  )
    #|  dst.length()
    #|}
  let ir = ir_of(source)
  // Fresh payload of the clamped allocate_len, then the init fill
  // loop and the blit loop.
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(")
  assert_has(ir, "ua_make_init_fill")
  assert_has(ir, "ua_make_init_blit")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "unsafe_make_and_blit_with_init accepts a FixedArray source" {
  let source =
    #|fn with_init_fixed_src() -> Int {
    #|  let src : FixedArray[Int] = [10, 20]
    #|  let dst = UninitializedArray::unsafe_make_and_blit_with_init(
    #|    src, 3, 0, 0, 0, 2,
    #|  )
    #|  dst.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "ua_make_init_fill")
  assert_has(ir, "ua_make_init_blit")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "unsafe_make_and_blit_with_init rejects wrong arity" {
  let bad =
    #|fn bad() -> Int {
    #|  let src : UninitializedArray[Int] = UninitializedArray::make(2)
    #|  let dst = UninitializedArray::unsafe_make_and_blit_with_init(
    #|    src, 4, 7, 0, 1,
    #|  )
    #|  dst.length()
    #|}
  expect_failure(
    bad, "'UninitializedArray::unsafe_make_and_blit_with_init' takes exactly six arguments in the subset",
  )
}

///|
test "unsafe_make_and_blit_with_init rejects a mismatched init type" {
  let bad =
    #|fn bad() -> Int {
    #|  let src : UninitializedArray[Int] = UninitializedArray::make(2)
    #|  let dst = UninitializedArray::unsafe_make_and_blit_with_init(
    #|    src, 4, "x", 0, 1, 1,
    #|  )
    #|  dst.length()
    #|}
  expect_failure(bad, "'%fixedarray.make_with_init_blit' init")
}

///|
test "Array::make fills len copies of the initializer" {
  let source =
    #|fn arr_make() -> Int64 {
    #|  let xs : Array[Int64] = Array::make(4, Int64(0))
    #|  Int64(xs.length().to_int64()) + xs[3]
    #|}
  let ir = ir_of(source)
  // Fresh payload, then the shared FixedArray::make fill loop
  // (fa_make_* blocks), wrapped in an Array shell.
  assert_has(ir, "call ptr @moonbit_make_int64_array_raw(")
  assert_has(ir, "fa_make_cond")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Array::make clamps a negative length to empty" {
  let source =
    #|fn arr_make_neg() -> Int {
    #|  let xs : Array[Int] = Array::make(-1, 7)
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "fa_make_cond")
  assert_has(ir, "fa_make_merge")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Array::make infers the element type from the initializer" {
  let source =
    #|fn arr_make_infer() -> Int {
    #|  let xs = Array::make(3, 9)
    #|  xs.length() + xs[1]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "fa_make_cond")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Array::makei calls the closure per index" {
  let source =
    #|fn arr_makei() -> Int {
    #|  let xs : Array[Int] = Array::makei(4, fn(i : Int) -> Int { i * i })
    #|  xs[0] + xs[1] + xs[2] + xs[3]
    #|}
  let ir = ir_of(source)
  // The shared makei loop allocates a scalar payload and calls
  // the closure once per slot.
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(")
  assert_has(ir, "fa_makei_cond")
  let riscv = riscv_of(source)
  assert_has(riscv, "call moonbit_make_int32_array_raw")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "bl _moonbit_make_int32_array_raw")
}

///|
test "Array::makei infers the element type from the closure" {
  let source =
    #|fn arr_makei_infer() -> Int {
    #|  let xs = Array::makei(3, fn(i : Int) -> Int { i + 1 })
    #|  xs.length() + xs[2]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "fa_makei_cond")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Array::makei rejects wrong arity" {
  let bad =
    #|fn bad() -> Int {
    #|  let xs : Array[Int] = Array::makei(3)
    #|  xs.length()
    #|}
  expect_failure(
    bad, "'Array::makei' takes exactly two arguments in the subset",
  )
}

///|
test "Array::makei rejects a non-function second argument" {
  let bad =
    #|fn bad() -> Int {
    #|  let xs : Array[Int] = Array::makei(3, 7)
    #|  xs.length()
    #|}
  expect_failure(bad, "'Array::makei' second argument must be a function value")
}

///|
test "Array::makei rejects a FixedArray annotation" {
  let bad =
    #|fn bad() -> Int {
    #|  let xs : FixedArray[Int] = Array::makei(3, fn(i : Int) -> Int { i })
    #|  xs.length()
    #|}
  expect_failure(
    bad, "annotation of 'let xs': expected FixedArray[Int], found Array[Int]",
  )
}

///|
test "Array::blit_to stays rejected" {
  let bad =
    #|fn bad() -> Unit {
    #|  let dst : Array[Int] = [0, 0]
    #|  let src : Array[Int] = [1]
    #|  dst.blit_to(src, 0, 0, 1)
    #|}
  expect_failure(
    bad, "'.blit_to()' takes exactly one positional 'dst' argument in the subset",
  )
}

///|
test "Default::default stays rejected" {
  let bad =
    #|fn bad() -> Int {
    #|  Default::default[Int]()
    #|}
  expect_failure(
    bad, "bare 'TypeName::method' reference is not supported in the subset",
  )
}

///|
test "Show::output on a scalar with a non-logger second argument is rejected" {
  let bad =
    #|fn bad() -> Unit {
    #|  Show::output(1, 2)
    #|}
  expect_failure(
    bad, "static call 'Show::output' logger: expected &Logger or StringBuilder, found Int",
  )
}

///|
test "TemplateWriting <+ stays rejected" {
  let bad =
    #|fn bad() -> Unit {
    #|  let logger = 1
    #|  logger <+ "x"
    #|}
  expect_failure(
    bad, "template writing '<+' requires a 'StringBuilder' or '&Logger' receiver in the subset, found Int",
  )
}
