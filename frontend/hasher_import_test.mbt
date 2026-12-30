///|
/// An imported package spells `Hasher` (core's
/// `struct Hasher { mut acc : UInt32 }` + `Hasher::...` methods,
/// declared only in the main package) as a bare parameter type
/// and calls `hasher.combine(...)`; another only constructs and
/// dot-calls it in a body (`Hasher()`, `combine_int`, `finalize`).
/// Extraction prefixes every reference to `<alias>__Hasher`, but
/// no declaration exists in the imported package's own sources,
/// so before the injection the merged program reported
/// `unknown type '<alias>__Hasher'`. Two imported packages get
/// their own injected declaration and methods; the main package
/// keeps its own local declaration.
let hasher_bigint_pkg : String =
  #|pub fn hash_word(hasher : Hasher, word : Int32) -> Unit {
  #|  hasher.combine_int(word)
  #|}
  #|
  #|pub fn hash_value(hasher : Hasher, value : Int32) -> Unit {
  #|  hasher.combine(value)
  #|}

let hasher_regex_pkg : String =
  #|pub fn shape_hash() -> Int32 {
  #|  let hasher = Hasher()
  #|  hasher.combine_int(42)
  #|  hasher.finalize()
  #|}

test "two imported packages referencing Hasher inject their own declaration" {
  let source =
    #|import { "moonbitlang/core/bigint" @bigint, "moonbitlang/core/string/internal/regex_engine" @regex }
    #|
    #|struct Hasher {
    #|  mut acc : UInt32
    #|}
    #|
    #|pub fn Hasher::Hasher(seed~ : Int32 = 0) -> Hasher {
    #|  { acc: seed.reinterpret_as_uint() }
    #|}
    #|
    #|pub fn Hasher::combine_int(self : Hasher, value : Int32) -> Unit {
    #|  self.acc += value.reinterpret_as_uint()
    #|}
    #|
    #|pub fn Hasher::finalize(self : Hasher) -> Int32 {
    #|  self.acc.reinterpret_as_int()
    #|}
    #|
    #|trait Hash {
    #|  fn hash_combine(self : Self, hasher : Hasher) -> Unit
    #|}
    #|
    #|impl Hash for Int32 with fn hash_combine(self, hasher) {
    #|  hasher.combine_int(self)
    #|}
    #|
    #|fn use_hasher() -> Int32 {
    #|  let h = Hasher()
    #|  h.combine_int(1)
    #|  h.finalize()
    #|}
  let ir = @frontend.compile_ir_with_imports(
    source,
    Map([
      ("moonbitlang/core/bigint", hasher_bigint_pkg),
      ("moonbitlang/core/string/internal/regex_engine", hasher_regex_pkg),
    ]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define i32 @use_hasher")
  assert_has(ir, "define i32 @regex__shape_hash")
  assert_has(ir, "regex__Hasher__combine_int")
  assert_has(ir, "bigint__Hasher__combine_int")
  assert_has(ir, "bigint__Hasher__combine")
}
