///|
/// builtin 第一轮-29 收尾：`unsupported-static-method` 残留的
/// `UninitializedArray::make_and_blit`（checked 变体）、`top-level-decl`
/// 的 `pub extend`、以及 `expr-construct` 的函数体内嵌套 `fn`。
/// `Array::blit_to`、`Default::default` 与 `<+`（`TemplateWriting`）
/// 保留拒绝：前者依赖 `Array` 的 capacity/realloc 模型、后者需要
/// 从期望类型填充 Self 的泛型实例化、`<+` 需要 `&Logger` trait
/// object 的动态分发——三者均超出本轮范围（见报告）。
test "make_and_blit allocates and blits with labelled arguments" {
  let source =
    #|fn make_and_blit_basic() -> Int {
    #|  let mut src : UninitializedArray[Int] = UninitializedArray::make(2)
    #|  let dst = UninitializedArray::make_and_blit(src, allocate_len=3, len=1)
    #|  dst.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "make_and_blit accepts explicit offsets" {
  let source =
    #|fn make_and_blit_offsets() -> Int {
    #|  let mut src : UninitializedArray[Int] = UninitializedArray::make(4)
    #|  let dst = UninitializedArray::make_and_blit(
    #|    src,
    #|    allocate_len=5,
    #|    len=2,
    #|    src_offset=1,
    #|    dst_offset=2,
    #|  )
    #|  dst.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "make_and_blit rejects a FixedArray source" {
  let bad_src =
    #|fn bad_src() -> Int {
    #|  let src : FixedArray[Int] = [1, 2]
    #|  let dst = UninitializedArray::make_and_blit(src, allocate_len=2, len=1)
    #|  dst.length()
    #|}
  expect_failure(
    bad_src, "'UninitializedArray::make_and_blit' source: expected an UninitializedArray type, found FixedArray",
  )
}

///|
test "make_and_blit requires allocate_len and len labels" {
  let bad =
    #|fn bad() -> Int {
    #|  let mut src : UninitializedArray[Int] = UninitializedArray::make(2)
    #|  let dst = UninitializedArray::make_and_blit(src, allocate_len=2)
    #|  dst.length()
    #|}
  expect_failure(bad, "requires 'allocate_len~' and 'len~' arguments")
  let bad2 =
    #|fn bad2() -> Int {
    #|  let mut src : UninitializedArray[Int] = UninitializedArray::make(2)
    #|  let dst = UninitializedArray::make_and_blit(src, 2, 1)
    #|  dst.length()
    #|}
  expect_failure(
    bad2, "'UninitializedArray::make_and_blit' takes exactly one positional source argument",
  )
}

///|
test "make_and_blit rejects unknown and duplicated labels" {
  let bad =
    #|fn bad() -> Int {
    #|  let mut src : UninitializedArray[Int] = UninitializedArray::make(2)
    #|  let dst = UninitializedArray::make_and_blit(src, allocate_len=2, len=1, count=1)
    #|  dst.length()
    #|}
  expect_failure(bad, "does not take a 'count~' argument")
  let bad2 =
    #|fn bad2() -> Int {
    #|  let mut src : UninitializedArray[Int] = UninitializedArray::make(2)
    #|  let dst = UninitializedArray::make_and_blit(src, allocate_len=2, allocate_len=3, len=1)
    #|  dst.length()
    #|}
  expect_failure(bad2, "duplicate 'allocate_len~' argument")
}

///|
test "make_and_blit rejects a non-integer length" {
  let bad_len =
    #|fn bad_len(n : Double) -> Int {
    #|  let mut src : UninitializedArray[Int] = UninitializedArray::make(2)
    #|  let dst = UninitializedArray::make_and_blit(src, allocate_len=2, len=n)
    #|  dst.length()
    #|}
  expect_failure(bad_len, "'UninitializedArray::make_and_blit' len")
}

///|
test "pub extend promotes an existing impl without a body" {
  let source =
    #|trait Show {
    #|  fn label(Self) -> String
    #|}
    #|struct Point {
    #|  x : Int
    #|}
    #|pub impl Show for Point with fn label(self) -> String {
    #|  "point"
    #|}
    #|pub extend Point with Show::{label}
    #|fn point_text(p : Point) -> String {
    #|  p.label()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Show_Point_label(ptr %self)")
  assert_has(ir, "define ptr @point_text(ptr %p)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "pub extend with several methods and a deprecated attribute" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|trait Hash {
    #|  fn hash(Self) -> Int32
    #|}
    #|struct Word {
    #|  val : String
    #|}
    #|pub impl Eq for Word with fn equal(self, other) -> Bool {
    #|  self.val == other.val
    #|}
    #|pub impl Hash for Word with fn hash(self) -> Int32 {
    #|  7
    #|}
    #|#deprecated("Use `Eq::equal` instead")
    #|pub extend Word with Eq::{equal}
    #|pub extend Word with Hash::{hash}
    #|fn word_eq(a : Word, b : Word) -> Bool {
    #|  a.equal(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_Word_equal(ptr %self, ptr %other)")
  assert_has(ir, "define i32 @impl_Hash_Word_hash(ptr %self)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "pub extend on a type with no impl keeps the call rejection" {
  let source =
    #|trait Show {
    #|  fn label(Self) -> String
    #|}
    #|struct Point {
    #|  x : Int
    #|}
    #|pub extend Point with Show::{label}
    #|fn point_text(p : Point) -> String {
    #|  p.label()
    #|}
  expect_failure(source, "no impl of method 'label' for type 'Point'")
}

///|
test "nested fn lowers to a closure binding" {
  let source =
    #|fn inc_twice(x : Int) -> Int {
    #|  fn inc(v : Int) -> Int {
    #|    v + 1
    #|  }
    #|  inc(inc(x))
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @inc_twice(i32 %x)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "nested fn captures an enclosing binding" {
  let source =
    #|fn add_base(base : Int, x : Int) -> Int {
    #|  fn add(v : Int) -> Int {
    #|    v + base
    #|  }
    #|  add(x) + add(x + 1)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @add_base(i32 %base, i32 %x)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "nested fn without a return type annotation infers from the call" {
  // A local `fn` desugars to a closure binding; the return type is
  // inferred from the call sites, so the annotation is optional.
  let ir = ir_of(
    (
      #|fn f(x : Int) -> Int {
      #|  fn inc(v : Int) {
      #|    v + 1
      #|  }
      #|  inc(x)
      #|}
    ),
  )
  assert_has(ir, "define i32 @f(i32 %x)")
}

///|
test "recursive nested fn is rejected" {
  let bad =
    #|fn f(n : Int) -> Int {
    #|  fn recurse(v : Int) -> Int {
    #|    recurse(v - 1)
    #|  }
    #|  recurse(n)
    #|}
  expect_failure(bad, "unknown function 'recurse' in call")
}

///|
test "Array::blit_to stays rejected (capacity model)" {
  let bad =
    #|fn blit_to_demo(src : Array[Int], dst : Array[Int]) -> Unit {
    #|  Array::blit_to(src, dst, len=1)
    #|}
  expect_failure(bad, "unsupported 'Array::blit_to' in the subset")
}

///|
test "Default::default without an impl is rejected" {
  // `Default` is a synthesized builtin trait now; a static
  // `Default::default()` with an expected result type dispatches
  // through the impl table, so a type with no impl is rejected
  // by name. Without an expected type it cannot pick a `Self`.
  let bad =
    #|fn zero() -> Int {
    #|  let zero = Default::default()
    #|  zero
    #|}
  expect_failure(
    bad, "static call 'Default::default' needs an expected result type in the subset",
  )
  let bad2 =
    #|fn zero2() -> Int {
    #|  (Default::default() : Int)
    #|}
  expect_failure(
    bad2, "no impl of method 'default' for type 'Int32' of trait 'Default'",
  )
}

///|
test "<+ on an &Logger dispatches through the Logger vtable" {
  // `TemplateWriting` for `Logger` landed with trait-object
  // vtables: each template part calls `write_string` on the
  // `&Logger` object through its vtable trampoline. A coercion
  // site (`render(builder)`) builds the `Logger`/`StringBuilder`
  // vtable; without one no vtable is emitted.
  let source =
    #|fn write_demo(logger : &Logger, msg : String) -> Unit {
    #|  logger <+ "value: \{msg}"
    #|}
    #|fn render(builder : StringBuilder, msg : String) -> Unit {
    #|  write_demo(builder, msg)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "__mb_vt_Logger_StringBuilder")
  assert_has(ir, "__mb_vt_tramp_Logger_write_string")
}
