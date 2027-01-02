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
test "UInt32::compare orders two UInts as -1/0/1" {
  // `bigint.mbt`'s `BigInt::compare_int` shape.
  let source =
    #|fn cmp32(a : UInt, b : UInt) -> Int {
    #|  UInt32::compare(a, b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "icmp")
  assert_has(ir, "define i32 @cmp32(i32 %a, i32 %b)")
  expect_failure(
    source + "\nfn bad() -> Int { UInt32::compare(1) }",
    "'UInt32::compare' takes exactly two arguments",
  )
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "UInt64::compare orders two UInt64s as -1/0/1" {
  let source =
    #|fn cmp64(a : UInt64, b : UInt64) -> Int {
    #|  UInt64::compare(a, b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "icmp")
  assert_has(ir, "define i32 @cmp64(i64 %a, i64 %b)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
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
/// Constructor-style trait method through a type parameter
/// (`A::from_json(json, path)` inside `impl[A : FromJson]
/// FromJson for List[A]`): the enclosing generic instantiation
/// binds `A` concretely, and the call dispatches to that type's
/// receiver-less impl with a `TEUnitLit` receiver placeholder,
/// exactly as the `FromJson::from_json` head does.
test "type parameter trait method dispatches through the bound impl" {
  let source =
    #|trait FromJson {
    #|  fn from_json(data : Json, tag : Int32) -> Self
    #|}
    #|struct Json {
    #|  v : Int32
    #|}
    #|impl FromJson for Int32 with fn from_json(data : Json, tag : Int32) -> Int32 {
    #|  data.v + tag
    #|}
    #|impl[A : FromJson] FromJson for Array[A] with fn from_json(
    #|  data : Json,
    #|  tag : Int32,
    #|) -> Array[A] {
    #|  let elem = A::from_json(data, tag)
    #|  Array::make(1, elem)
    #|}
    #|fn [A : FromJson] decode(seed : Array[A], data : Json, tag : Int32) -> Array[A] {
    #|  let elem = A::from_json(data, tag)
    #|  let mut xs = seed
    #|  xs.push(elem)
    #|  xs
    #|}
    #|fn build_int() {
    #|  let inner : Array[Int32] = Array::make(0, 0)
    #|  let seed : Array[Array[Int32]] = [inner]
    #|  let _ = decode(seed, Json::{ v: 1 }, 2)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_FromJson_Int32_from_json(ptr %data, i32 %tag)")
  assert_has(ir, "define ptr @impl_FromJson_Array__Int_from_json(")
  assert_has(ir, "call ptr @impl_FromJson_Array__Int_from_json(")
  assert_has(ir, "call i32 @impl_FromJson_Int32_from_json(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// An imported trait head (`@json.FromJson::from_json`) inside a
/// generic impl: the trait merges under its mangled name and the
/// expected element type binds the generic impl template, exactly
/// as the local `FromJson::from_json` head does.
test "imported trait head dispatches through the expected type" {
  let json_pkg =
    #|pub trait FromJson {
    #|  fn from_json(data : Json, tag : Int32) -> Self
    #|}
    #|pub struct Json {
    #|  pub v : Int32
    #|}
    #|pub impl FromJson for Int32 with fn from_json(data : Json, tag : Int32) -> Int32 {
    #|  data.v + tag
    #|}
  let source =
    #|import { "wzzc-dev/json" }
    #|
    #|pub impl[A : @json.FromJson] @json.FromJson for Array[A] with fn from_json(
    #|  data : @json.Json,
    #|  tag : Int32,
    #|) -> Array[A] {
    #|  let elem : A = @json.FromJson::from_json(data, tag)
    #|  Array::make(1, elem)
    #|}
    #|fn [A : @json.FromJson] decode(
    #|  seed : Array[A],
    #|  data : @json.Json,
    #|  tag : Int32,
    #|) -> Array[A] {
    #|  let elem = A::from_json(data, tag)
    #|  let mut xs = seed
    #|  xs.push(elem)
    #|  xs
    #|}
    #|fn build_int() {
    #|  let inner : Array[Int32] = Array::make(0, 0)
    #|  let seed : Array[Array[Int32]] = [inner]
    #|  let _ = decode(seed, @json.Json::{ v: 1 }, 2)
    #|}
  let ir =
    @frontend.compile_ir_with_imports(
      source,
      Map([("wzzc-dev/json", json_pkg)]),
    ).to_string() catch {
      FrontendError(message) => fail("unexpected FrontendError: " + message)
    }
  assert_has(ir, "define i32 @impl_json__FromJson_Int32_from_json(")
  assert_has(ir, "define ptr @impl_json__FromJson_Array__Int_from_json(")
  assert_has(ir, "call ptr @impl_json__FromJson_Array__Int_from_json(")
  assert_has(ir, "call i32 @impl_json__FromJson_Int32_from_json(")
}

///|
/// The synthesized `moonbitlang/core/json` package: its trait
/// declarations seed the import surface (the package itself is
/// never merged), so an importing package's generic `FromJson`
/// impl can dispatch `@json.FromJson::from_json` through the
/// expected element type exactly as core `deque` does with an
/// `UninitializedArray` buffer.
test "synthesized json trait head dispatches through an UninitializedArray buffer" {
  let json_pkg =
    #|import { "moonbitlang/core/buffer" }
    #|
    #|pub fn make_buffer() -> Bytes {
    #|  let buffer = @buffer.Buffer(capacity=4)
    #|  buffer.to_bytes()
    #|}
  let buffer_pkg =
    #|struct Buffer {
    #|  mut data : FixedArray[Byte]
    #|  mut len : Int32
    #|}
    #|
    #|pub fn Buffer::Buffer(capacity~ : Int32 = 0) -> Buffer {
    #|  { data: FixedArray::make(capacity, b'\x00'), len: 0, }
    #|}
    #|
    #|pub fn Buffer::to_bytes(self : Buffer) -> Bytes {
    #|  Bytes::from_array(self.data[0:self.len])
    #|}
  let source =
    #|import { "moonbitlang/core/json" }
    #|
    #|pub impl @json.FromJson for Int32 with fn from_json(json, path) {
    #|  let _ = json
    #|  let _ = path
    #|  0
    #|}
    #|
    #|struct IntBox {
    #|  len : Int32
    #|  buf : UninitializedArray[Int32]
    #|}
    #|
    #|pub impl @json.FromJson for IntBox with fn from_json(json, path) {
    #|  let mut buf : UninitializedArray[Int32] = UninitializedArray::make(1)
    #|  buf[0] = @json.FromJson::from_json(json, path)
    #|  IntBox::{ len: 1, buf: buf }
    #|}
    #|fn [A : @json.FromJson] decode(seed : Array[A]) -> Array[A] {
    #|  let mut xs = seed
    #|  // The synthesized trait's parameter types are never merged,
    #|  // so the impl signature carries `TyAny` (ptr) parameters;
    #|  // string literals keep the lowering shapes in agreement.
    #|  xs.push(A::from_json("", ""))
    #|  xs
    #|}
    #|fn build_int() {
    #|  let seed : Array[IntBox] = [IntBox::{ len: 0, buf: UninitializedArray::make(0) }]
    #|  let _ = decode(seed)
    #|}
  let ir =
    @frontend.compile_ir_with_imports(
      source,
      Map([
        ("moonbitlang/core/buffer", buffer_pkg),
        ("moonbitlang/core/json", json_pkg),
      ]),
    ).to_string() catch {
      FrontendError(message) => fail("unexpected FrontendError: " + message)
    }
  assert_has(ir, "define i32 @impl_json__FromJson_Int32_from_json(")
  assert_has(ir, "define ptr @impl_json__FromJson_IntBox_from_json(")
  assert_has(ir, "call ptr @impl_json__FromJson_IntBox_from_json(")
  assert_has(ir, "call i32 @impl_json__FromJson_Int32_from_json(")
}

///|
test "type parameter trait method without a constraint is rejected" {
  let source =
    #|trait FromJson {
    #|  fn from_json(data : Json, tag : Int32) -> Self
    #|}
    #|struct Json {
    #|  v : Int32
    #|}
    #|fn [T] use_t(data : Json, tag : Int32) -> Int32 {
    #|  T::from_json(data, tag)
    #|}
  expect_failure(
    source,
    "unsupported 'T::from_json' in the subset",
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
    "static call 'Default::default' requires a Self argument in the subset",
  )
}
