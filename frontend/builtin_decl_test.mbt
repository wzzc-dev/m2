///|
/// Builtin type declarations from core's `builtin` package are
/// accepted and ignored: `#builtin.valtype` declarations
/// (`arrayview.mbt`'s `type ArrayView[T]`, `mutarrayview.mbt`'s
/// `type MutArrayView[T]`) and the bare `type X` declarations in
/// `builtin_types.mbt` name types whose representation is already
/// a dedicated `Ty` variant or a typecheck-synthesized
/// instantiation. The declarations carry no layout, so the
/// extractor skips them and `extract_type`'s builtin arms keep
/// resolving the names. `FuncRef[T]` is accepted at the
/// declaration level only and uses stay rejected (see the
/// declaration-level acceptance test in `type_decl_kind_test.mbt`).
test "builtin.valtype ArrayView and MutArrayView declarations are accepted" {
  let source =
    #|#builtin.valtype
    #|type ArrayView[T]
    #|#builtin.valtype
    #|type MutArrayView[T]
    #|fn first_view(v : ArrayView[Int]) -> Int { v[0] }
    #|fn first_mut_view(v : MutArrayView[Int]) -> Int { v[0] }
    #|fn make_view() -> Int {
    #|  let v = [1, 2, 3, 4][1:3]
    #|  v.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @first_view(ptr %v)")
  assert_has(ir, "define i32 @first_mut_view(ptr %v)")
  assert_has(ir, "define i32 @make_view()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "builtin_types bare type declarations are accepted (sample)" {
  // A sample of the 18 `builtin_types.mbt` bare `type` declarations
  // that have a `Ty` representation, including the `#valtype`
  // views and the `#alias` spellings; each name is then used in a
  // signature so the declaration must not shadow the builtin arm.
  let source =
    #|#builtin
    #|pub type Unit
    #|#builtin
    #|pub type Bool
    #|#builtin
    #|pub type Byte
    #|#builtin
    #|pub type Char
    #|#builtin
    #|#alias(Int32)
    #|pub type Int
    #|#builtin
    #|pub type Int64
    #|#builtin
    #|#alias(UInt32)
    #|pub type UInt
    #|#builtin
    #|pub type UInt16
    #|#builtin
    #|pub type UInt64
    #|#builtin
    #|pub type Double
    #|#builtin
    #|pub type String
    #|#builtin
    #|pub type V128
    #|#builtin
    #|pub type Bytes
    #|#builtin
    #|#valtype
    #|pub type StringView
    #|#builtin
    #|#valtype
    #|pub type BytesView
    #|#builtin
    #|pub type FixedArray[T]
    #|#builtin
    #|pub type ReadOnlyArray[T]
    #|#builtin
    #|pub type Error
    #|fn id_bool(b : Bool) -> Bool { b }
    #|fn id_byte(b : Byte) -> Byte { b }
    #|fn id_char(c : Char) -> Char { c }
    #|fn id_int64(n : Int64) -> Int64 { n }
    #|fn id_uint(u : UInt) -> UInt { u }
    #|fn id_uint16(u : UInt16) -> UInt16 { u }
    #|fn id_uint64(u : UInt64) -> UInt64 { u }
    #|fn id_double(d : Double) -> Double { d }
    #|fn id_string(s : String) -> String { s }
    #|fn id_bytes(b : Bytes) -> Bytes { b }
    #|fn id_string_view(v : StringView) -> StringView { v }
    #|fn id_bytes_view(v : BytesView) -> BytesView { v }
    #|fn id_fixed(xs : FixedArray[Int]) -> FixedArray[Int] { xs }
    #|fn id_readonly(xs : ReadOnlyArray[Int]) -> ReadOnlyArray[Int] { xs }
    #|fn id_error(e : Error) -> Error { e }
    #|fn id_v128(v : V128) -> V128 { v }
    #|fn id_unit() -> Unit { () }
  let ir = ir_of(source)
  assert_has(ir, "define i1 @id_bool(i1 %b)")
  assert_has(ir, "define i32 @id_byte(i32 %b)")
  assert_has(ir, "define i32 @id_char(i32 %c)")
  assert_has(ir, "define i64 @id_int64(i64 %n)")
  assert_has(ir, "define i32 @id_uint(i32 %u)")
  assert_has(ir, "define i32 @id_uint16(i32 %u)")
  assert_has(ir, "define i64 @id_uint64(i64 %u)")
  assert_has(ir, "define double @id_double(double %d)")
  assert_has(ir, "define ptr @id_string(ptr %s)")
  assert_has(ir, "define ptr @id_fixed(ptr %xs)")
  assert_has(ir, "define ptr @id_readonly(ptr %xs)")
  assert_has(ir, "define ptr @id_error(ptr %e)")
  assert_has(ir, "define ptr @id_v128(ptr %v)")
  assert_has(ir, "define void @id_unit()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "builtin Option enum declaration is accepted and skipped" {
  // The exact core spelling (`builtin_types.mbt:114`) is
  // accepted and ignored: `check_program` registers the built-in
  // `Option` shape itself, so the declaration must not collide.
  let source =
    #|#builtin
    #|pub(all) enum Option[T] {
    #|  None
    #|  Some(T)
    #|}
    #|fn maybe_none() -> Option[Int] { None }
    #|fn maybe_some() -> Option[Int] { Some(42) }
    #|fn unwrap_or(x : Option[Int], dflt : Int) -> Int {
    #|  match x { Some(v) => v; None => dflt }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @maybe_none()")
  assert_has(ir, "define ptr @maybe_some()")
  assert_has(ir, "define i32 @unwrap_or(ptr %x, i32 %dflt)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "builtin Result enum declaration is accepted and skipped" {
  // The exact core spelling (`builtin_types.mbt:124`) is
  // accepted and ignored for the same reason as `Option`.
  let source =
    #|pub(all) enum Result[T, E] {
    #|  Err(E)
    #|  Ok(T)
    #|}
    #|fn ok_value() -> Result[Int, String] { Ok(1) }
    #|fn err_value() -> Result[Int, String] { Err("no") }
    #|fn result_or(r : Result[Int, String], dflt : Int) -> Int {
    #|  match r { Ok(v) => v; Err(_) => dflt }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @ok_value()")
  assert_has(ir, "define ptr @err_value()")
  assert_has(ir, "define i32 @result_or(ptr %r, i32 %dflt)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "reordered Option and Result enum declarations are still rejected" {
  // Only the exact core spellings are skipped; a reordered
  // declaration is an ordinary user declaration and collides
  // with the built-in registration in `check_program`.
  expect_failure(
    "pub(all) enum Option[T] { Some(T)\nNone }\nfn f() -> Int { 1 }", "duplicate type definition 'Option'",
  )
  expect_failure(
    "pub(all) enum Result[T, E] { Ok(T)\nErr(E) }\nfn f() -> Int { 1 }", "duplicate type definition 'Result'",
  )
  expect_failure(
    "enum Result[T, E] { Err(E)\nOk(T) }\nfn f() -> Int { 1 }", "duplicate type definition 'Result'",
  )
}

///|
test "bare abstract placeholder beside a struct of the same name is ignored" {
  // `bigint_js.mbt`'s `type BigInt` next to the real `struct
  // BigInt` of the other merged files: the placeholder carries no
  // layout and uses resolve through the struct table.
  let source =
    #|type BigInt
    #|struct BigInt {
    #|  value : Int32
    #|}
    #|fn make(v : Int32) -> BigInt {
    #|  BigInt::{ value: v, }
    #|}
    #|fn get(b : BigInt) -> Int32 {
    #|  b.value
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @get(ptr %b)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "unknown bare type declarations are still rejected" {
  // A bare abstract type with no builtin arm has nothing to
  // resolve against and keeps the extract rejection. (`FuncRef`
  // declarations are now accepted at the declaration level only;
  // see `type_decl_kind_test.mbt`.)
  expect_failure(
    "type Foo\nfn f() -> Int { 1 }", "only 'struct' and 'enum' type declarations are supported in the subset, got 'Foo'",
  )
}
