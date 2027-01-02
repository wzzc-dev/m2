///|
/// Second-round-4 blockers: `Self` at every position of a
/// `Type::method` signature (core `Double::is_close` spells the
/// second parameter and the labelled defaults as `Self`), the
/// `#valtype` by-value tuple structs of core `double_ryu_nonjs.mbt`
/// (`Umul128` / `Pow5Pair` / `MulShiftAll64Result`, degraded to
/// plain tuples), and the whitelisted `extern "C" fn
/// fused_multiply_add = "fma"` declaration of core
/// `double_fma_native.mbt` (a no-body stub). `v128_load` /
/// `abort` are cross-file declarations that resolve in the merged
/// job without any frontend change; the file-target tests pin the
/// `string_find_js.mbt` (`extern "js"`, targets `["js"]`) shape:
/// a js-only file is blanked whole in a native compile, so its
/// `js_index_of` stub never reaches extraction.
fn ir_for_files_r4(
  source : String,
  file_targets : Map[String, Array[String]],
  target : String,
) -> String raise Failure {
  @frontend.compile_ir_with_imports_for_target_with_files(
    source,
    Map([]),
    target,
    file_targets,
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
test "self: non-first Self parameter and labelled Self defaults (is_close shape)" {
  let source =
    #|pub fn Double::is_close(self : Self, other : Self, relative_tolerance~ : Self = 1.0e-09, absolute_tolerance~ : Self = 0.0) -> Bool { true }
    #|fn check(x : Double, y : Double) -> Bool { x.is_close(y) }
  let ir = ir_of(source)
  assert_has(ir, "define i1 @Double__is_close")
}

///|
test "self: Self return type materializes to the receiver" {
  let source =
    #|pub fn Double::doubled(self : Self) -> Self { self * 2.0 }
    #|fn use_it(x : Double) -> Double { x.doubled() }
  let ir = ir_of(source)
  assert_has(ir, "define double @Double__doubled")
}

///|
test "self: Self[T] in a second parameter of a parameterized receiver" {
  let source =
    #|pub fn[T] Array::same_length(self : Self[T], other : Self[T]) -> Bool { true }
    #|fn use_it(xs : Array[Int], ys : Array[Int]) -> Bool { xs.same_length(ys) }
  let ir = ir_of(source)
  assert_has(ir, "Array__same_length")
}

///|
test "self: Self in a nested position (Array[Self])" {
  let source =
    #|pub fn Double::group(self : Self) -> Array[Self] { [self] }
    #|fn use_it(x : Double) -> Array[Double] { x.group() }
  let ir = ir_of(source)
  assert_has(ir, "Double__group")
}

///|
test "self: Self in a plain function is still rejected" {
  expect_failure(
    (
      #|fn bad(x : Self) -> Int { 0 }
    ),
    "unknown type 'Self'",
  )
}

///|
test "self: Self return type in a plain function is still rejected" {
  expect_failure(
    (
      #|fn bad(x : Int) -> Self { x }
    ),
    "unknown type 'Self'",
  )
}

///|
test "valtype: tuple struct construction, destructuring and annotation degrade to tuples" {
  let source =
    #|#valtype
    #|priv struct Umul128(UInt64, UInt64)
    #|fn split(lo : UInt64, hi : UInt64) -> Umul128 { Umul128(lo, hi) }
    #|fn get_hi(p : Umul128) -> UInt64 {
    #|  let Umul128(lo, hi) = p
    #|  hi
    #|}
    #|fn use_it() -> UInt64 { get_hi(split(1UL, 2UL)) }
  let ir = ir_of(source)
  assert_has(ir, "define i64 @get_hi")
  assert_not_has(ir, "Umul128")
}

///|
test "valtype: three-field tuple struct degrades to a three-tuple" {
  let source =
    #|#valtype
    #|priv struct MulShiftAll64Result(UInt64, UInt64, UInt64)
    #|fn combine(a : UInt64, b : UInt64, c : UInt64) -> UInt64 {
    #|  let MulShiftAll64Result(x, y, z) = MulShiftAll64Result(a, b, c)
    #|  x + y + z
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i64 @combine")
  assert_not_has(ir, "MulShiftAll64Result")
}

///|
test "valtype: non-scalar field keeps the tuple-struct rejection" {
  expect_failure(
    (
      #|#valtype
      #|struct Pair(String, Int)
      #|fn bad(p : Pair) -> Int { 0 }
    ),
    "only 'struct' and 'enum'",
  )
}

///|
test "valtype: generic tuple struct keeps the rejection" {
  expect_failure(
    (
      #|#valtype
      #|struct Box[T](T, Int)
      #|fn bad(x : Int) -> Int { 0 }
    ),
    "only 'struct' and 'enum'",
  )
}

///|
test "valtype: wrong-arity construction is rejected" {
  expect_failure(
    (
      #|#valtype
      #|struct Umul128(UInt64, UInt64)
      #|fn bad() -> Umul128 { Umul128(1UL) }
    ),
    "takes exactly 2 argument(s)",
  )
}

///|
test "valtype: wrong-arity pattern is rejected" {
  expect_failure(
    (
      #|#valtype
      #|struct Umul128(UInt64, UInt64)
      #|fn bad(p : Umul128) -> UInt64 {
      #|  let Umul128(lo) = p
      #|  lo
      #|}
    ),
    "pattern expects 2 field(s)",
  )
}

///|
test "fma: extern C fma stub registers and callers compile" {
  let source =
    #|extern "C" fn fused_multiply_add(x : Double, y : Double, z : Double) -> Double = "fma"
    #|fn fma(x : Double, y : Double, z : Double) -> Double { fused_multiply_add(x, y, z) }
  let ir = ir_of(source)
  // The user function named `fma` is mangled to `__fma` (see
  // below); only the extern declaration keeps the bare symbol.
  assert_has(ir, "define double @__fma")
  // The extern declaration is a plain `declare` (the C side
  // supplies the definition), while the user function named
  // `fma` keeps its own mangled symbol so the two never collide.
  assert_has(ir, "declare double @fma(double, double, double)")
}

///|
test "fma: Double::fma-style method calling the stub" {
  let source =
    #|extern "C" fn fused_multiply_add(x : Double, y : Double, z : Double) -> Double = "fma"
    #|pub fn Double::fma(self : Double, factor : Double, addend : Double) -> Double {
    #|  fused_multiply_add(self, factor, addend)
    #|}
    #|fn use_fma(x : Double, y : Double, z : Double) -> Double { x.fma(y, z) }
  let ir = ir_of(source)
  assert_has(ir, "Double__fma")
}

///|
test "fma: other extern C stubs are accepted as declares" {
  // Any `extern "C"` stub lowers to a plain `declare`; the C side
  // supplies the definition at link time.
  let ir = ir_of(
    (
      #|extern "C" fn sin(x : Double) -> Double = "sin"
      #|fn use_sin(x : Double) -> Double { sin(x) }
    ),
  )
  assert_has(ir, "declare double @sin(double)")
  assert_has(ir, "define double @use_sin")
}

///|
test "platform stubs lower to a default return, implementation supersedes" {
  // A non-`extern "C"` stub (core `math/*_js.mbt` `= "Math" "sin"`,
  // `extern "js"`, wasm `(func ...)` text) is extracted as a
  // no-body stub whose signature registers; a cfg-gated
  // implementation of the same name later in the package
  // supersedes it, and a duplicate stub after a body is dropped.
  let ir = ir_of(
    (
      #|extern "js" fn js_index_of(s : String, sub : String) -> Int = "indexOf"
      #|fn use_js(s : String) -> Int { js_index_of(s, "x") }
    ),
  )
  assert_has(ir, "define i32 @js_index_of(ptr %s, ptr %sub)")
  let ir2 = ir_of(
    (
      #|fn sin(x : Double) -> Double = "Math" "sin"
      #|fn sin(x : Double) -> Double { x }
      #|fn use_sin(x : Double) -> Double { sin(x) }
    ),
  )
  assert_has(ir2, "define double @sin(double %x)")
  let ir3 = ir_of(
    (
      #|fn sin(x : Double) -> Double { x }
      #|fn sin(x : Double) -> Double = "Math" "sin"
    ),
  )
  assert_has(ir3, "define double @sin(double %x)")
}

///|
test "extern js method stub with non-receiver first parameter is accepted" {
  // core `bigint_js.mbt`: `extern "js" fn
  // BigInt::js_parse_string(str : String, ...)` — the first
  // parameter is not the receiver, but the stub is
  // platform-only and its body lives in JS, so the receiver /
  // return-type shape check is skipped and the signature
  // registers like any other no-body stub. A plain (non-extern)
  // declaration with the same bad shape is still rejected
  // (see `negative_test.mbt` `Foo::bar`).
  let ir = ir_of(
    (
      #|struct BigInt {
      #|  value : Int32
      #|}
      #|extern "js" fn BigInt::js_parse_string(str : String, start : Int32, end : Int32, base : Int32, some : (BigInt) -> BigInt?, none : BigInt?) -> BigInt? = "parse"
    ),
  )
  assert_has(ir, "js_parse_string")
  // The `extern "C"` path keeps the receiver check: a C-symbol
  // declaration is not platform-only in the same sense and its
  // shape is validated by `check_extern_c_shape`.
  expect_failure(
    "extern \"C\" fn Foo::bar(x : Int) -> Int = \"bar\"",
    "method 'Foo::bar' first parameter must be 'Foo'",
  )
}

///|
test "cross-file: abort inline primitive declared after its caller" {
  let source =
    #|pub fn[T] abort(msg : String) -> T = "%abort"
    #|fn use_abort(msg : String) -> Int { abort(msg) }
  let ir = ir_of(source)
  assert_has(ir, "mb_abort")
}

///|
test "cross-file: #intrinsic v128_load declared after its caller" {
  let source =
    #|fn v128_make(lo : UInt64, hi : UInt64) -> V128 = "%v128.make"
    #|fn use_v128(bytes : FixedArray[Byte], offset : Int32) -> V128 { v128_load(bytes, offset) }
    #|#borrow(bytes) #intrinsic("%v128.v128_load")
    #|fn v128_load(bytes : FixedArray[Byte], offset : Int32) -> V128 { v128_make(0UL, 0UL) }
  let ir = ir_of(source)
  assert_has(ir, "v128_load")
}

///|
test "file targets: js-only extern file is blanked whole in a native compile" {
  let source =
    #|// __FILE__ string_find_js.mbt
    #|extern "js" fn js_index_of(s : String, sub : String) -> Int = "indexOf"
    #|fn find_js(s : String) -> Int { js_index_of(s, "x") }
    #|// __FILE__ main.mbt
    #|fn main() -> Int { 42 }
  let ir = ir_for_files_r4(
    source,
    Map([("string_find_js.mbt", ["js"])]),
    "native",
  )
  assert_has(ir, "define i32 @main")
  assert_not_has(ir, "js_index_of")
  assert_not_has(ir, "find_js")
}
