///|
/// Foreign-language function stubs (`= "Math" "min"`, `extern "js"`,
/// `(func ...)` wasm bodies): the merged corpus declares each such
/// spelling alongside a native implementation of the same signature,
/// and the native copy is the one selected for native targets. An
/// unpaired foreign stub lowers to the declared return type's zero
/// value (like a `declare fn` stub), never to a call into a body
/// that does not exist.
test "foreign Math stub pairs with a native implementation" {
  let source =
    #|pub fn Double::min(self : Double, other : Double) -> Double = "Math" "min"
    #|
    #|pub fn Double::min(self : Double, other : Double) -> Double {
    #|  if self < other { self } else { other }
    #|}
    #|
    #|fn use_min() -> Double { 2.0.min(1.0) }
  let ir = ir_of(source)
  assert_has(ir, "define double @Double__min")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
  expect_failure(
    source + "\nfn bad() -> Double { 2.0.min() }",
    "method 'min' of 'Double' expects 1 argument(s), got 0",
  )
}

///|
test "unpaired foreign stub lowers to a default return" {
  let source =
    #|pub fn Double::max(self : Double, other : Double) -> Double = "Math" "max"
    #|
    #|fn use_max() -> Double { 2.0.max(1.0) }
  let ir = ir_of(source)
  assert_has(ir, "define double @Double__max")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "extern js stub with a multiline body is accepted as a stub" {
  // Core `double_mod_js.mbt`: `extern "js" fn Double::mod_ffi(...) =`
  // followed by a `#|` multiline body. Unpaired here, so it lowers
  // to the declared return type's zero value like a `declare fn`.
  let source =
    #|extern "js" fn Double::mod_ffi(self : Double, other : Double) -> Double =
    #|  #| (a, b) => (a % b)
    #|
    #|fn use_mod() -> Double { 5.0.mod_ffi(2.0) }
  let ir = ir_of(source)
  assert_has(ir, "define double @Double__mod_ffi")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "wasm embedded stub pairs with a native implementation" {
  let source =
    #|pub fn Double::trunc(self : Double) -> Double = "(func (param $d f64) (result f64) (f64.trunc (local.get $d)))"
    #|
    #|pub fn Double::trunc(self : Double) -> Double {
    #|  if self < 0.0 { -(-self) } else { self }
    #|}
    #|
    #|fn use_trunc() -> Double { 3.7.trunc() }
  let ir = ir_of(source)
  assert_has(ir, "define double @Double__trunc")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// Runtime `Import` stubs now register as zero-value stubs (see
/// `import_stub_test.mbt`); the Embedded (`= "$..."`) form stays
/// rejected.
test "platform runtime Import stub registers as a zero-value stub" {
  let source =
    #|fn instant_elapsed_as_secs_f64(x : Int64) -> Double = "__moonbit_time_unstable" "instant_elapsed_as_secs_f64"
  let ir = ir_of(source)
  assert_has(ir, "define double @instant_elapsed_as_secs_f64(i64 %x)")
}

///|
test "non-foreign Embedded stub stays rejected" {
  let source =
    #|fn unsafe_make_string(length : Int32, value : Char) -> String = "$moonbit.unsafe_make_string"
  expect_failure(
    source, "external/embedded function stubs are not supported in the subset",
  )
}

///|
test "non-receiver trait impls keep every parameter" {
  // `Arbitrary::arbitrary(Int32, RandomState) -> Self` is a
  // non-receiver trait method: the impl header's first parameter
  // is data, not the receiver. Extraction keeps the whole
  // parameter list, and a static call resolves the impl by the
  // call site's expected return type.
  let source =
    #|pub trait Arbitrary {
    #|  fn arbitrary(Int32, Int32) -> Self
    #|}
    #|pub impl Arbitrary for Int with fn arbitrary(_size : Int32, _rs : Int32) -> Int {
    #|  0
    #|}
    #|pub impl[X : Arbitrary] Arbitrary for Array[X] with fn arbitrary(size : Int32, rs : Int32) -> Array[X] {
    #|  let values : Array[X] = Arbitrary::arbitrary(size, rs)
    #|  values
    #|}
    #|fn use_arbitrary(size : Int32, rs : Int32) -> Int32 {
    #|  let xs : Array[Int] = Arbitrary::arbitrary(size, rs)
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "impl_Arbitrary_Array__Int_arbitrary")
  assert_has(ir, "impl_Arbitrary_Int32_arbitrary")
}

///|
test "unannotated non-receiver impl keeps all parameters" {
  // The impl header omits both the first parameter's annotation
  // and the return type; the trait declaration (first-pass) is
  // authoritative that `arbitrary` is non-receiver, so `size`
  // and `rs` both stay as rest parameters.
  let source =
    #|pub trait Arbitrary {
    #|  fn arbitrary(Int32, Int32) -> Self
    #|}
    #|pub impl[X : Arbitrary] Arbitrary for Array[X] with fn arbitrary(size, rs) {
    #|  Arbitrary::arbitrary(size, rs)
    #|}
    #|pub impl Arbitrary for Int with fn arbitrary(_size : Int32, _rs : Int32) -> Int {
    #|  0
    #|}
    #|fn use_it(size : Int32, rs : Int32) -> Int32 {
    #|  let xs : Array[Int] = Arbitrary::arbitrary(size, rs)
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "impl_Arbitrary_Array__Int_arbitrary")
}

///|
test "bare trait method reference in generic fn" {
  let source =
    #|pub(open) trait Arbitrary {
    #|  fn arbitrary(Int32, Int32) -> Self
    #|}
    #|pub impl Arbitrary for Int with fn arbitrary(_size : Int32, _rs : Int32) -> Int {
    #|  0
    #|}
    #|pub fn[T : Arbitrary] spawn() -> T {
    #|  let f : (Int32, Int32) -> T = Arbitrary::arbitrary
    #|  f(1, 2)
    #|}
    #|fn use_spawn() -> Int {
    #|  spawn()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "impl_Arbitrary_Int32_arbitrary")
}

///|
test "extern js stub with a data first parameter skips the receiver check" {
  // Core `bigint.mbt`: `extern "js" fn BigInt::js_parse_string(str :
  // String, ...) -> BigInt?` is an associated function (data first
  // parameter), not a method; the native duplicate selected on
  // native targets is elsewhere in the package. The stub registers
  // its signature without the receiver-type rejection.
  let source =
    #|struct BigInt {
    #|  limbs : Int32
    #|}
    #|type BigInt
    #|extern "js" fn BigInt::js_parse_string(str : String, base : Int32) -> BigInt? =
    #|  #| (str, base) => null
    #|
    #|fn use_parse(s : String) -> Int32 {
    #|  match BigInt::js_parse_string(s, 10) {
    #|    Some(_) => 1
    #|    None => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "BigInt__js_parse_string")
}

///|
test "type-param static call through an imported trait constraint" {
  // Core `list.mbt`: `impl[A : @json.FromJson] @json.FromJson for
  // List[A]` calls `A::from_json(...)` inside the impl body. The
  // constraint trait lives in an imported package, so its mangled
  // key (`json__FromJson`) is used directly as the dispatch trait.
  let json_src =
    #|pub enum Json {
    #|  Num(Int32)
    #|}
    #|pub enum DecodeContext {
    #|  Root
    #|}
    #|pub(open) trait FromJson {
    #|  fn from_json(Json, DecodeContext) -> Self
    #|}
    #|pub impl FromJson for Bool with fn from_json(json, _path) -> Bool {
    #|  match json {
    #|    Num(n) => n != 0
    #|  }
    #|}
  let list_src =
    #|import { "moonbitlang/core/json" }
    #|pub enum List[A] {
    #|  Empty
    #|  Node(A, List[A])
    #|}
    #|pub impl[A : @json.FromJson] @json.FromJson for List[A] with fn from_json(json, path) -> List[A] {
    #|  match json {
    #|    @json.Json::Num(n) => {
    #|      let value : Bool = A::from_json(@json.Json::Num(n), path)
    #|      Node(value, Empty)
    #|    }
    #|  }
    #|}
  let main =
    #|import { "moonbitlang/core/json" @json, "moonbitlang/core/list" @list }
    #|fn f() -> @list.List[Bool] {
    #|  @json.FromJson::from_json(@json.Json::Num(1), @json.DecodeContext::Root)
    #|}
  let _ = @frontend.compile_ir_with_imports(
    main,
    Map([
      ("moonbitlang/core/json", json_src),
      ("moonbitlang/core/list", list_src),
    ]),
  )
}

///|
test "dep-style trait static call in generic impl" {
  let source =
    #|pub(open) trait Arbitrary {
    #|  fn arbitrary(Int32, Int32) -> Self
    #|}
    #|pub impl[K : Arbitrary, V : Arbitrary] Arbitrary for Array[(K, V)] with fn arbitrary(size, rs) {
    #|  let values : Array[(K, V)] = Arbitrary::arbitrary(size, rs)
    #|  values
    #|}
    #|pub impl Arbitrary for Int with fn arbitrary(_size : Int32, _rs : Int32) -> Int {
    #|  0
    #|}
    #|fn use_it(size : Int32, rs : Int32) -> Int32 {
    #|  let xs : Array[(Int, Int)] = Arbitrary::arbitrary(size, rs)
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "impl_Arbitrary_Array__")
}
