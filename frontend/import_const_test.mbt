///|
/// Top-level constants (`const` / `let`) and nested imports.
///
/// Constants are folded to literals at extraction time
/// (`ast.mbt::extract_const_decl` / `fold_const_expr`), so
/// typecheck re-checks the folded literal at each use site and
/// lowering sees no constant machinery. Imported packages may
/// themselves import (nested imports, resolved bottom-up in
/// `typecheck.mbt::resolve_imported_package`); nested symbols are
/// NOT transitively visible, but declarations actually referenced
/// by a merged declaration are linked in
/// (`merge_dependencies`), and `pub using` re-exports make a
/// nested symbol visible under the intermediate package's alias.
let inner_source : String =
  #|pub fn inner_add(a : Int, b : Int) -> Int {
  #|  a + b
  #|}
  #|
  #|pub const INNER_LIMIT : Int = 42
  #|
  #|pub fn inner_base(x : Int) -> Int {
  #|  x + INNER_LIMIT
  #|}

///|
let mid_source : String =
  #|import { "inner" @inner }
  #|pub using @inner { inner_add }
  #|
  #|pub fn mid_wrap(a : Int, b : Int) -> Int {
  #|  @inner.inner_add(a, b) + @inner.INNER_LIMIT
  #|}
  #|
  #|pub fn mid_base(x : Int) -> Int {
  #|  @inner.inner_base(x)
  #|}

///|
fn nested_ir(
  source : String,
  sources : Map[String, String],
) -> String raise Failure {
  @frontend.compile_ir_with_imports(source, sources).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn nested_failure(
  source : String,
  sources : Map[String, String],
) -> String raise Failure {
  let extracted : String? = try {
    let _ = @frontend.compile_ir_with_imports(source, sources)
    None
  } catch {
    FrontendError(message) => Some(message)
  }
  match extracted {
    Some(message) => message
    None =>
      fail("expected FrontendError, but compilation succeeded for:\n" + source)
  }
}

///|
test "const: local constant folds to a literal in the IR" {
  let source =
    #|const MAX_VALUE : Int = 100
    #|fn use_max() -> Int {
    #|  MAX_VALUE
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "MAX_VALUE")
  assert_has(ir, "100")
}

///|
test "const: arithmetic initializer folds" {
  let source =
    #|const TWICE : Int = 6 * 7
    #|fn use_twice() -> Int {
    #|  TWICE + 1
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "TWICE")
  assert_has(ir, "43")
}

///|
test "const: forward reference from a function declared earlier" {
  let source =
    #|fn use_later() -> Int {
    #|  LATER
    #|}
    #|const LATER : Int = 5
  let ir = ir_of(source)
  assert_not_has(ir, "LATER")
  assert_has(ir, "5")
}

///|
test "const: let constant with negated literal" {
  let source =
    #|let min_value : Int = -3
    #|fn use_min() -> Int {
    #|  min_value
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "min_value")
  assert_has(ir, "-3")
}

///|
test "const: Int64 and UInt constants fold" {
  let source =
    #|const BIG : Int64 = 6L * 7L
    #|const U : UInt = 6U * 7U
    #|fn use_big() -> Int64 {
    #|  BIG
    #|}
    #|fn use_u() -> UInt {
    #|  U
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "BIG")
  assert_not_has(ir, "U")
  assert_has(ir, "42")
}

///|
test "const: bool, string, byte and char constants fold" {
  let source =
    #|const FLAG : Bool = !false
    #|const LABEL : String = "hi"
    #|const B : Byte = b'A'
    #|const C : Char = 'z'
    #|fn use_flag() -> Bool {
    #|  FLAG
    #|}
    #|fn use_label() -> String {
    #|  LABEL
    #|}
    #|fn use_b() -> Byte {
    #|  B
    #|}
    #|fn use_c() -> Char {
    #|  C
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "FLAG")
  assert_not_has(ir, "LABEL")
  assert_has(ir, "65")
  assert_has(ir, "122")
}

///|
test "const: Float and Double constants fold" {
  let source =
    #|const PI_F : Float = 2.25F
    #|const PI_D : Double = 2.25
    #|fn use_pi_f() -> Float {
    #|  PI_F
    #|}
    #|fn use_pi_d() -> Double {
    #|  PI_D
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "PI_F")
  assert_not_has(ir, "PI_D")
  assert_has(ir, "define float @use_pi_f")
  assert_has(ir, "define double @use_pi_d")
}

///|
test "const: Bytes constant folds" {
  let source =
    #|const MAGIC : Bytes = b"AB"
    #|fn use_magic() -> Bytes {
    #|  MAGIC
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "MAGIC")
  assert_has(ir, "65")
}

///|
test "const: constant used as a call argument" {
  let source =
    #|const OFFSET : Int = 10
    #|fn shift(x : Int) -> Int {
    #|  x + OFFSET
    #|}
    #|fn use_shift() -> Int {
    #|  shift(OFFSET)
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "OFFSET")
}

///|
test "const: a parameter shadows a constant of the same spelling" {
  let source =
    #|const LIMIT : Int = 100
    #|fn use_limit(limit : Int) -> Int {
    #|  limit
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "LIMIT")
  assert_has(ir, "define i32 @use_limit")
}

///|
test "const: a let binding shadows a constant of the same spelling" {
  let source =
    #|let value : Int = 9
    #|fn use_value() -> Int {
    #|  let value = 1
    #|  value
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @use_value")
  assert_has(ir, "i32 1")
}

///|
test "const: wrong declared type is rejected at the use site" {
  let source =
    #|const BAD : Int = true
    #|fn use_bad() -> Int {
    #|  BAD
    #|}
  expect_failure(source, "expected Int, found Bool")
}

///|
test "const: unannotated constant with a non-literal initializer is rejected" {
  expect_failure("const X = [1]", "needs an explicit type annotation")
}

///|
test "const: non-literal initializer is rejected" {
  expect_failure(
    "const X : Int = f(1)", "top-level constant initializer must be a literal",
  )
}

///|
test "const: division initializer is rejected" {
  expect_failure("const X : Int = 1 / 2", "constant initializer supports only")
}

///|
test "const: shift initializers fold at the left value's width" {
  // Core `bigint.mbt` spells `const RADIX : UInt64 = 1 << RADIX_BIT_LEN`
  // and `const RADIX_MASK : UInt64 = RADIX - 1`: shifts fold with
  // the left literal's width (32-bit forms wrap, 64-bit forms wrap
  // at 64) and the amount is a plain `Int` literal.
  let ir = ir_of(
    (
      #|const RADIX_BIT_LEN : Int32 = 32
      #|const RADIX : UInt64 = 1 << RADIX_BIT_LEN
      #|const RADIX_MASK : UInt64 = RADIX - 1
      #|const NEG_SHIFT : Int32 = -16 >> 2
      #|fn use_radix() -> UInt64 { RADIX_MASK }
    ),
  )
  assert_has(ir, "define i64 @use_radix()")
  assert_has(ir, "ret i64 4294967295")
}

///|
test "nested: intermediate package uses its own import" {
  let source =
    #|import { "mid" @mid }
    #|fn use_mid(a : Int, b : Int) -> Int {
    #|  @mid.mid_wrap(a, b)
    #|}
  let ir = nested_ir(
    source,
    Map([("mid", mid_source), ("inner", inner_source)]),
  )
  assert_has(ir, "mid__mid_wrap")
  assert_has(ir, "inner__inner_add")
  assert_has(ir, "42")
}

///|
test "nested: dependency closure pulls a nested function through a chain" {
  let source =
    #|import { "mid" @mid }
    #|fn use_mid_base(x : Int) -> Int {
    #|  @mid.mid_base(x)
    #|}
  let ir = nested_ir(
    source,
    Map([("mid", mid_source), ("inner", inner_source)]),
  )
  assert_has(ir, "mid__mid_base")
  assert_has(ir, "inner__inner_base")
}

///|
test "nested: direct use of a nested symbol is rejected" {
  let source =
    #|import { "mid" @mid }
    #|fn use_inner(a : Int, b : Int) -> Int {
    #|  @inner.inner_add(a, b)
    #|}
  let message = nested_failure(
    source,
    Map([("mid", mid_source), ("inner", inner_source)]),
  )
  assert_true(message.contains("unimported package 'inner'".to_string_view()))
}

///|
test "nested: pub using re-export is visible under the intermediate alias" {
  let source =
    #|import { "mid" @mid }
    #|using @mid { inner_add }
    #|fn use_reexported(a : Int, b : Int) -> Int {
    #|  inner_add(a, b)
    #|}
  let ir = nested_ir(
    source,
    Map([("mid", mid_source), ("inner", inner_source)]),
  )
  assert_has(ir, "inner__inner_add")
  assert_not_has(ir, "mid__inner_add")
}

///|
test "nested: plain using is not re-exported" {
  let plain_mid =
    #|import { "inner" @inner }
    #|using @inner { inner_add }
    #|pub fn mid_wrap(a : Int, b : Int) -> Int {
    #|  inner_add(a, b)
    #|}
  let source =
    #|import { "mid" @mid }
    #|fn use_reexported(a : Int, b : Int) -> Int {
    #|  @mid.inner_add(a, b)
    #|}
  let message = nested_failure(
    source,
    Map([("mid", plain_mid), ("inner", inner_source)]),
  )
  assert_true(
    message.contains("unknown function 'mid__inner_add'".to_string_view()),
  )
}

///|
test "nested: missing nested source is rejected" {
  let source =
    #|import { "mid" @mid }
    #|fn use_mid(a : Int, b : Int) -> Int {
    #|  @mid.mid_wrap(a, b)
    #|}
  let message = nested_failure(source, Map([("mid", mid_source)]))
  assert_true(
    message.contains(
      "no source provided for imported package 'inner'".to_string_view(),
    ),
  )
}

///|
test "nested: import cycle is rejected" {
  let a =
    #|import { "b" @b }
    #|pub fn fa() -> Int {
    #|  @b.fb()
    #|}
  let b =
    #|import { "a" @a }
    #|pub fn fb() -> Int {
    #|  @a.fa()
    #|}
  let source =
    #|import { "a" @a }
    #|fn use_a() -> Int {
    #|  @a.fa()
    #|}
  let message = nested_failure(source, Map([("a", a), ("b", b)]))
  assert_true(message.contains("import cycle detected".to_string_view()))
}

///|
test "nested: unimported nested package inside the intermediate is rejected" {
  let bad_mid =
    #|pub fn mid_bad(a : Int, b : Int) -> Int {
    #|  @inner.inner_add(a, b)
    #|}
  let source =
    #|import { "mid" @mid }
    #|fn use_mid(a : Int, b : Int) -> Int {
    #|  @mid.mid_bad(a, b)
    #|}
  let message = nested_failure(
    source,
    Map([("mid", bad_mid), ("inner", inner_source)]),
  )
  assert_true(message.contains("unimported package 'inner'".to_string_view()))
}
