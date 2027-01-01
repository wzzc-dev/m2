///|
/// Static-method dispatch whitelist (builtin 第一轮-25):
/// `UninitializedArray::make` / `unsafe_blit` / `unsafe_blit_fixed` /
/// `unsafe_make_and_blit`, `FixedArray::unsafe_blit` / `from_iter`,
/// `UInt32::trunc_double` / `UInt64::trunc_double`, and the trait
/// associated functions `Hash::hash` / `Compare::compare`. Each
/// released spelling has a positive test; wrong argument counts,
/// wrong argument types, unknown methods and `Default::default`
/// keep the rejection.
test "UninitializedArray::make allocates an uninitialized payload" {
  let source =
    #|fn uninit_make_len() -> Int {
    #|  let mut buf : UninitializedArray[Int] = UninitializedArray::make(4)
    #|  buf.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
  expect_failure(
    source + "\nfn bad() -> Int { UninitializedArray::make() }",
    "'UninitializedArray::make' takes exactly one argument",
  )
  let bad_ctx =
    #|fn bad_ctx() -> Int {
    #|  let buf = UninitializedArray::make(4)
    #|  buf.length()
    #|}
  expect_failure(
    bad_ctx, "'UninitializedArray::make' expects an UninitializedArray type context, found Int",
  )
}

///|
test "UninitializedArray::make rejects a non-integer length" {
  let bad_len =
    #|fn bad_len(n : Double) -> Int {
    #|  let mut buf : UninitializedArray[Int] = UninitializedArray::make(n)
    #|  buf.length()
    #|}
  expect_failure(
    bad_len, "operand of ''UninitializedArray::make' length': expected Int, found Double",
  )
}

///|
test "UninitializedArray::unsafe_blit copies unchecked via %fixedarray.copy" {
  let source =
    #|fn uninit_blit() -> Int {
    #|  let mut dst : UninitializedArray[Int] = UninitializedArray::make(3)
    #|  let mut src : UninitializedArray[Int] = UninitializedArray::make(3)
    #|  UninitializedArray::unsafe_blit(dst, 1, src, 0, 1)
    #|  dst.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(")
  expect_failure(
    source + "\nfn bad() -> Unit { UninitializedArray::unsafe_blit() }",
    "'UninitializedArray::unsafe_blit' takes exactly five arguments",
  )
  let bad_src =
    #|fn bad_src() -> Int {
    #|  let mut dst : UninitializedArray[Int] = UninitializedArray::make(2)
    #|  UninitializedArray::unsafe_blit(dst, 0, 42, 0, 1)
    #|  dst.length()
    #|}
  expect_failure(
    bad_src, "'%fixedarray.copy' source: expected an Array, FixedArray or UninitializedArray type",
  )
}

///|
test "UninitializedArray::unsafe_blit_fixed copies from a FixedArray" {
  let source =
    #|fn uninit_blit_fixed() -> Int {
    #|  let mut dst : UninitializedArray[Int] = UninitializedArray::make(2)
    #|  let mut src : FixedArray[Int] = [5, 6]
    #|  UninitializedArray::unsafe_blit_fixed(dst, 0, src, 0, 2)
    #|  dst.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(")
  let bad_src =
    #|fn bad_src() -> Int {
    #|  let mut dst : UninitializedArray[Int] = UninitializedArray::make(2)
    #|  UninitializedArray::unsafe_blit_fixed(dst, 0, 42, 0, 1)
    #|  dst.length()
    #|}
  expect_failure(
    bad_src, "'%fixedarray.copy' source: expected an Array, FixedArray or UninitializedArray type",
  )
}

///|
test "UninitializedArray::unsafe_make_and_blit allocates and blits" {
  let source =
    #|fn uninit_make_blit() -> Int {
    #|  let mut src : UninitializedArray[Int] = UninitializedArray::make(2)
    #|  let dst = UninitializedArray::unsafe_make_and_blit(src, 3, 0, 1, 1)
    #|  dst.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(")
  expect_failure(
    source + "\nfn bad() -> Unit { UninitializedArray::unsafe_make_and_blit() }",
    "'UninitializedArray::unsafe_make_and_blit' takes exactly five arguments",
  )
}

///|
test "FixedArray::unsafe_blit copies unchecked via %fixedarray.copy" {
  let source =
    #|fn fa_unsafe_blit() -> Int {
    #|  let mut dst : FixedArray[Int] = FixedArray::make(3, 0)
    #|  let mut src : FixedArray[Int] = [1, 2, 3]
    #|  FixedArray::unsafe_blit(dst, 1, src, 0, 1)
    #|  dst.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(")
  expect_failure(
    source + "\nfn bad() -> Unit { FixedArray::unsafe_blit() }",
    "'FixedArray::unsafe_blit' takes exactly five arguments",
  )
}

///|
test "FixedArray::from_iter collects an iterator into a FixedArray" {
  let source =
    #|fn fa_from_iter() -> Int {
    #|  let xs = FixedArray::from_iter([1, 2, 3].iter())
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(")
  expect_failure(
    source + "\nfn bad() -> Int { FixedArray::from_iter(42) }",
    "'.collect()' target: expected an Iter type",
  )
  expect_failure(
    source + "\nfn bad2() -> Int { FixedArray::from_iter() }",
    "'FixedArray::from_iter' takes exactly one argument",
  )
}

///|
test "UInt32::trunc_double truncates a Double to UInt" {
  let source =
    #|fn trunc_u32(x : Double) -> UInt {
    #|  UInt32::trunc_double(x)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "fptoui")
  expect_failure(
    source + "\nfn bad() -> UInt { UInt32::trunc_double(3) }",
    "inline primitive '%f64.to_u32' argument",
  )
  expect_failure(
    source + "\nfn bad2() -> UInt { UInt32::trunc_double(1.0, 2.0) }",
    "'UInt32::trunc_double' takes exactly one argument",
  )
}

///|
test "UInt64::trunc_double truncates a Double to UInt64" {
  let source =
    #|fn trunc_u64(x : Double) -> UInt64 {
    #|  UInt64::trunc_double(x)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call i64 @mb_f64_to_u64(double")
  expect_failure(
    source + "\nfn bad() -> UInt64 { UInt64::trunc_double(\"x\") }",
    "inline primitive '%f64.to_u64' argument",
  )
}

///|
test "Hash::hash dispatches through the Hash impl of the argument type" {
  let source =
    #|trait Hash {
    #|  fn hash(Self) -> Int32
    #|}
    #|impl Hash for Byte with fn hash(self : Byte) -> Int32 {
    #|  42
    #|}
    #|fn hash_byte(b : Byte) -> Int32 {
    #|  Hash::hash(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Hash_Byte_hash(i32 %self)")
  assert_has(ir, "call i32 @impl_Hash_Byte_hash(")
  expect_failure(
    source + "\nfn bad() -> Int32 { Hash::hash() }",
    "unsupported 'Hash::hash' in the subset",
  )
  expect_failure(
    source + "\nfn bad2(b : Byte) -> Int32 { Hash::hash(b, b) }",
    "static call 'Hash::hash' expects 1 argument(s), got 2",
  )
}

///|
test "Compare::compare dispatches through the Compare impl of the argument type" {
  let source =
    #|trait Compare {
    #|  fn compare(Self, Self) -> Int32
    #|}
    #|impl Compare for Byte with fn compare(self : Byte, that : Byte) -> Int32 {
    #|  if self < that {
    #|    -1
    #|  } else if self > that {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|fn cmp_bytes(a : Byte, b : Byte) -> Int32 {
    #|  Compare::compare(a, b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Compare_Byte_compare(i32 %self, i32 %that)")
  assert_has(ir, "call i32 @impl_Compare_Byte_compare(")
  expect_failure(
    source + "\nfn bad(a : Byte) -> Int32 { Compare::compare(a) }",
    "static call 'Compare::compare' expects 2 argument(s), got 1",
  )
  expect_failure(
    source + "\nfn bad2(a : Byte) -> Int32 { Compare::compare(a, 1) }",
    "argument 2 of static call 'Compare::compare'",
  )
}

///|
test "trait static calls reject unknown traits, unknown impls and zero-argument forms" {
  let source =
    #|trait Hash {
    #|  fn hash(Self) -> Int32
    #|}
    #|impl Hash for Byte with fn hash(self : Byte) -> Int32 {
    #|  42
    #|}
  expect_failure(
    source + "\nfn bad() -> Int32 { Nope::hash(1) }",
    "unsupported 'Nope::hash' in the subset",
  )
  expect_failure(
    source + "\nfn bad2() -> Int32 { Hash::hash(1) }",
    "no impl of method 'hash' for type 'Int32'",
  )
  expect_failure(
    source + "\nfn bad3() -> Int32 { Default::default() }",
    "static call 'Default::default' requires unknown trait 'Default'",
  )
}

///|
test "Show::output dispatches a blanket impl once per receiver type" {
  let source =
    #|trait Show {
    #|  fn output(Self, &Logger) -> Unit
    #|}
    #|trait Logger {
    #|  fn write_string(Self, String) -> Unit
    #|}
    #|impl Logger with fn write_string(self, str) {
    #|  let _ = str.length()
    #|}
    #|impl Show with fn output(self, logger) {
    #|  logger.write_string("shown")
    #|}
    #|fn show_int(v : Int32, logger : &Logger) -> Unit {
    #|  Show::output(v, logger)
    #|}
    #|fn show_string(v : String, logger : &Logger) -> Unit {
    #|  Show::output(v, logger)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @impl_Show_Int32_output(i32 %self, ptr %logger)")
  assert_has(ir, "define void @impl_Show_String_output(ptr %self, ptr %logger)")
  assert_has(ir, "call void @impl_Show_Int32_output(")
  assert_has(ir, "call void @impl_Show_String_output(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
  expect_failure(
    source + "\nfn bad(logger : &Logger) -> Unit { Show::output() }",
    "static call 'Show::output' requires a Self argument in the subset",
  )
  expect_failure(
    source + "\nfn bad2(logger : &Logger) -> Unit { Show::output(1) }",
    "static call 'Show::output' expects 2 argument(s), got 1",
  )
}

///|
test "Show::output dispatches a concrete impl for the receiver type" {
  let source =
    #|trait Show {
    #|  fn output(Self, &Logger) -> Unit
    #|}
    #|impl Show with fn output(self, logger) {
    #|  logger.write_string("blanket")
    #|}
    #|trait Logger {
    #|  fn write_string(Self, String) -> Unit
    #|}
    #|impl Logger with fn write_string(self, str) {
    #|  let _ = str.length()
    #|}
    #|impl Show for String with fn output(self, logger) {
    #|  logger.write_string(self)
    #|}
    #|fn show_string(v : String, logger : &Logger) -> Unit {
    #|  Show::output(v, logger)
    #|}
  let ir = ir_of(source)
  // The concrete impl wins over the blanket one: exactly one
  // `impl_Show_String_output` definition is emitted (a blanket
  // instance for String would collide with it).
  assert_has(ir, "call void @impl_Show_String_output(")
  let mut definitions = 0
  for line in ir.split("\n") {
    if line.starts_with("define void @impl_Show_String_output") {
      definitions = definitions + 1
    }
  }
  if definitions != 1 {
    fail(
      "expected exactly one impl_Show_String_output definition, found " +
      definitions.to_string(),
    )
  }
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "dot-form unsafe_blit desugars the receiver as the destination" {
  // Core `FixedArray::unsafe_blit` / `Array::unsafe_blit` /
  // `UninitializedArray::unsafe_blit` in dot spelling: the
  // receiver is `dst` and the four arguments are
  // `(dst_offset, src, src_offset, len)`, exactly the corpus
  // `bigint` / `Array::flatten` shapes. All three receiver
  // families route through the shared `SFixedArrayCopy` node.
  let fa =
    #|fn fa_dot(dst : FixedArray[Int], src : FixedArray[Int]) -> Int {
    #|  dst.unsafe_blit(1, src, 0, 2)
    #|  dst.length()
    #|}
  let ir = ir_of(fa)
  assert_has(ir, "define i32 @fa_dot")
  let _ = riscv_of(fa)
  let _ = aarch64_of(fa)
  let arr =
    #|fn arr_dot(dst : Array[Int], src : Array[Int]) -> Int {
    #|  dst.unsafe_blit(1, src, 0, 2)
    #|  dst.length()
    #|}
  let ir2 = ir_of(arr)
  assert_has(ir2, "define i32 @arr_dot")
  let uninit =
    #|fn uninit_dot(dst : UninitializedArray[Int], src : UninitializedArray[Int]) -> Int {
    #|  dst.unsafe_blit(1, src, 0, 2)
    #|  dst.length()
    #|}
  let ir3 = ir_of(uninit)
  assert_has(ir3, "define i32 @uninit_dot")
  let bad_arity =
    #|fn bad_arity(dst : FixedArray[Int], src : FixedArray[Int]) -> Int {
    #|  dst.unsafe_blit(1, src, 0)
    #|  dst.length()
    #|}
  expect_failure(
    bad_arity, "'.unsafe_blit()' takes exactly four arguments",
  )
  let bad_mix =
    #|fn bad_mix(dst : FixedArray[Int], src : Array[Int]) -> Int {
    #|  dst.unsafe_blit(1, src, 0, 2)
    #|  dst.length()
    #|}
  expect_failure(
    bad_mix,
    "'%fixedarray.copy' source: expected a FixedArray or UninitializedArray type, found Array",
  )
  let bad_offset =
    #|fn bad_offset(dst : FixedArray[Int], src : FixedArray[Int]) -> Int {
    #|  dst.unsafe_blit(1.5, src, 0, 2)
    #|  dst.length()
    #|}
  expect_failure(
    bad_offset, "operand of ''%fixedarray.copy' dst_offset': expected Int, found Double",
  )
}
