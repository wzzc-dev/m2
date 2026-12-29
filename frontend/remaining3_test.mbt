///|
/// builtin 第一轮-30 收尾：收尾普查（第二次，§4）未声明的 14 个
/// extract 成员中的放行部分——静态方法白名单 3 个新名
/// （`UninitializedArray::unsafe_make_and_blit_from_fixed`、
/// `FixedArray::is_sorted`、`Int32::min`）、`type-decl-kind` 的
/// `priv type UnsafeMaybeUninit[_]`、intrinsic
/// `%bytesview.rev_iter`。保留拒绝：`Show::output`（需要
/// `&Logger` trait object 动态分发与 `Show` 的 impl 解析，
/// `logger.write_string` / `logger.write_char` 本身尚无分发）
/// 与 `char.mbt` / `v128.mbt` / `bytesview.mbt` 的兜底
/// `expr-construct`——探针定位确认触发构造均为 `logger <+ ...`
/// （`TemplateWriting`），属边界明确保留拒绝。每个放行类至少
/// 2 个正例 + 1 个负例，保留类各加拒绝负例。
test "unsafe_make_and_blit_from_fixed blits a FixedArray source" {
  let source =
    #|fn from_fixed() -> Int {
    #|  let src : FixedArray[Int] = [1, 2, 3]
    #|  let dst = UninitializedArray::unsafe_make_and_blit_from_fixed(
    #|    src, 4, 0, 0, 3,
    #|  )
    #|  dst.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "unsafe_make_and_blit_from_fixed accepts offsets" {
  let source =
    #|fn from_fixed_offsets() -> Int {
    #|  let src : FixedArray[Int] = [1, 2, 3, 4]
    #|  let dst = UninitializedArray::unsafe_make_and_blit_from_fixed(
    #|    src, 5, 1, 2, 2,
    #|  )
    #|  dst.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "unsafe_make_and_blit_from_fixed rejects wrong arity" {
  let bad =
    #|fn bad() -> Int {
    #|  let src : FixedArray[Int] = [1, 2]
    #|  let dst = UninitializedArray::unsafe_make_and_blit_from_fixed(src, 2, 0, 0)
    #|  dst.length()
    #|}
  expect_failure(
    bad, "'UninitializedArray::unsafe_make_and_blit_from_fixed' takes exactly five arguments in the subset",
  )
}

///|
test "unsafe_make_and_blit_from_fixed rejects a non-FixedArray source" {
  let bad =
    #|fn bad() -> Int {
    #|  let src : Array[Int] = [1, 2]
    #|  let dst = UninitializedArray::unsafe_make_and_blit_from_fixed(src, 2, 0, 0, 1)
    #|  dst.length()
    #|}
  expect_failure(
    bad, "'%fixedarray.make_with_blit' source: expected an UninitializedArray or FixedArray type, found Array",
  )
}

///|
test "FixedArray::is_sorted scans adjacent pairs" {
  let source =
    #|fn sorted_check(a : FixedArray[Int]) -> Bool {
    #|  FixedArray::is_sorted(a)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "is_sorted_cond")
  assert_has(ir, "is_sorted_sorted")
  assert_has(ir, "is_sorted_unsorted")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "FixedArray::is_sorted accepts Float and Double elements" {
  let source =
    #|fn sorted_floats(a : FixedArray[Float], b : FixedArray[Double]) -> Bool {
    #|  FixedArray::is_sorted(a) && FixedArray::is_sorted(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "is_sorted_cond")
  let _ = riscv_of(source)
}

///|
test "FixedArray::is_sorted rejects wrong arity" {
  let bad =
    #|fn bad(a : FixedArray[Int]) -> Bool { FixedArray::is_sorted(a, a) }
  expect_failure(
    bad, "'FixedArray::is_sorted' takes exactly one argument in the subset",
  )
}

///|
test "FixedArray::is_sorted rejects non-FixedArray and non-scalar elements" {
  let bad_recv =
    #|fn bad(a : Array[Int]) -> Bool { FixedArray::is_sorted(a) }
  expect_failure(
    bad_recv, "'FixedArray::is_sorted' argument: expected a FixedArray type, found Array",
  )
  let bad_elem =
    #|fn bad(a : FixedArray[String]) -> Bool { FixedArray::is_sorted(a) }
  expect_failure(
    bad_elem, "'FixedArray::is_sorted' is only supported on Int, Int64, UInt, UInt64, Int16, UInt16, Byte, Char, Float and Double arrays in the subset, found FixedArray[String]",
  )
}

///|
test "Int32::min picks the smaller operand" {
  let source =
    #|fn pick_min(a : Int32, b : Int32) -> Int32 { Int32::min(a, b) }
  let ir = ir_of(source)
  assert_has(ir, "int_min_merge")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Int32::min binds plain literals as Int32" {
  let source =
    #|fn pick_min_lit() -> Int32 { Int32::min(3, 7) }
  let ir = ir_of(source)
  assert_has(ir, "int_min_merge")
}

///|
test "Int32::min rejects wrong arity" {
  let bad =
    #|fn bad(a : Int32) -> Int32 { Int32::min(a) }
  expect_failure(bad, "'Int32::min' takes exactly two arguments in the subset")
}

///|
test "Int32::min dot form picks the smaller operand" {
  let source =
    #|fn pick_min_dot(a : Int32, b : Int32) -> Int32 { a.min(b) }
  let ir = ir_of(source)
  assert_has(ir, "int_min_merge")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Int32::min dot form binds plain literals as Int32" {
  let source =
    #|fn pick_min_dot_lit(x : Int32) -> Int32 { x.min(7) }
  let ir = ir_of(source)
  assert_has(ir, "int_min_merge")
}

///|
test "Int32::min dot form rejects wrong arity" {
  let bad =
    #|fn bad(a : Int32) -> Int32 { a.min() }
  expect_failure(
    bad, "method call '.min()' on a Int value expects 1 argument(s), got 0",
  )
}

///|
test "Int32::min rejects non-Int32 operands" {
  let bad_double =
    #|fn bad(a : Double, b : Double) -> Double { Int32::min(a, b) }
  expect_failure(
    bad_double, "inline primitive '%int.min' first argument: expected Int, found Double",
  )
  let bad_uint =
    #|fn bad(a : UInt, b : UInt) -> UInt { Int32::min(a, b) }
  expect_failure(
    bad_uint, "inline primitive '%int.min' first argument: expected Int, found UInt",
  )
}

///|
test "priv type UnsafeMaybeUninit[_] is accepted and ignored" {
  let source =
    #|priv type UnsafeMaybeUninit[_]
    #|fn identity(x : Int) -> Int { x }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @identity(i32 %x)")
}

///|
test "UnsafeMaybeUninit pairs with the UninitializedArray tuple struct" {
  let source =
    #|priv type UnsafeMaybeUninit[_]
    #|struct UninitializedArray[T](FixedArray[UnsafeMaybeUninit[T]])
    #|fn identity(x : Int) -> Int { x }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @identity(i32 %x)")
}

///|
test "UnsafeMaybeUninit keeps other visibility and arity shapes rejected" {
  let bad_pub =
    #|pub type UnsafeMaybeUninit[_]
    #|fn identity(x : Int) -> Int { x }
  expect_failure(
    bad_pub, "only 'struct' and 'enum' type declarations are supported in the subset, got 'UnsafeMaybeUninit'",
  )
  let bad_arity =
    #|priv type UnsafeMaybeUninit[T, U]
    #|fn identity(x : Int) -> Int { x }
  expect_failure(
    bad_arity, "only 'struct' and 'enum' type declarations are supported in the subset, got 'UnsafeMaybeUninit'",
  )
}

///|
test "unsupported-intrinsic: BytesView::rev_iter collects in reverse" {
  let source =
    #|#intrinsic("%bytesview.rev_iter")
    #|#warnings("-unknown_intrinsic")
    #|pub fn BytesView::rev_iter(self : BytesView) -> Iter[Byte] {
    #|  let len = self.length()
    #|  let mut i = len
    #|  Iter(size_hint=len) <| fn() {
    #|    guard i > 0 else { None }
    #|    i -= 1
    #|    Some(self.unsafe_get(i))
    #|  }
    #|}
    #|fn f(b : BytesView) -> Int {
    #|  b.rev_iter().collect().length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "iter_view_cond")
  let _ = riscv_of(source)
}

///|
test "unsupported-intrinsic: BytesView::rev_iter drives a for loop" {
  let source =
    #|#intrinsic("%bytesview.rev_iter")
    #|#warnings("-unknown_intrinsic")
    #|pub fn BytesView::rev_iter(self : BytesView) -> Iter[Byte] {
    #|  let len = self.length()
    #|  let mut i = len
    #|  Iter(size_hint=len) <| fn() {
    #|    guard i > 0 else { None }
    #|    i -= 1
    #|    Some(self.unsafe_get(i))
    #|  }
    #|}
    #|fn f(b : BytesView) -> Int {
    #|  let mut n = 0
    #|  for _x in b.rev_iter() {
    #|    n += 1
    #|  }
    #|  n
    #|}
  let ir = ir_of(source)
  assert_has(ir, "iter_view_cond")
}

///|
test "unsupported-intrinsic: rev_iter on a wrong receiver is rejected" {
  let bad =
    #|#intrinsic("%bytesview.rev_iter")
    #|#warnings("-unknown_intrinsic")
    #|pub fn StringView::rev_iter(self : StringView) -> Iter[Byte] {
    #|  self.iter()
    #|}
  expect_failure(bad, "only defined on BytesView")
}

///|
test "Show::output dispatches through the blanket for scalar values" {
  // `Show` is a synthesized builtin trait now; a static
  // `Show::output(value, logger)` dispatches through the impl
  // table. Scalars have a builtin `Show` impl, so the blanket
  // `output` (which forwards to `to_string`) compiles.
  let source =
    #|fn f(logger : &Logger) -> Unit { Show::output(1, logger) }
  assert_has(ir_of(source), "define void @f(ptr %logger)")
  let bad_zero =
    #|fn f() -> Unit { Show::output() }
  expect_failure(
    bad_zero, "static call 'Show::output' requires a Self argument in the subset",
  )
}

///|
test "TemplateWriting <+ on an &Logger dispatches through the vtable" {
  // `TemplateWriting` for `Logger` landed with trait-object
  // vtables: plain and interpolated templates both go through
  // `Logger::write_string`. Each source includes a coercion
  // site (`render(builder)`) so the `Logger`/`StringBuilder`
  // vtable is built.
  let plain =
    #|fn f(logger : &Logger) -> Unit { logger <+ "hi" }
    #|fn render(builder : StringBuilder) -> Unit { f(builder) }
  assert_has(ir_of(plain), "__mb_vt_tramp_Logger_write_string")
  let interp =
    #|fn f(logger : &Logger, x : Int) -> Unit { logger <+ "v=\{x}" }
    #|fn render(builder : StringBuilder, x : Int) -> Unit { f(builder, x) }
  assert_has(ir_of(interp), "__mb_vt_tramp_Logger_write_string")
}
