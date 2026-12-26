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
test "platform runtime Import stub stays rejected" {
  let source =
    #|fn instant_elapsed_as_secs_f64(x : Int64) -> Double = "__moonbit_time_unstable" "instant_elapsed_as_secs_f64"
  expect_failure(
    source, "external/embedded function stubs are not supported in the subset",
  )
}

///|
test "non-foreign Embedded stub stays rejected" {
  let source =
    #|fn unsafe_make_string(length : Int32, value : Char) -> String = "$moonbit.unsafe_make_string"
  expect_failure(
    source, "external/embedded function stubs are not supported in the subset",
  )
}
