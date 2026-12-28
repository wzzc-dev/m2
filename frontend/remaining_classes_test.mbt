///|
/// First-round-27 remaining extract classes, as measured by the
/// per-file census against pinned core `c08494f3` on HEAD
/// `51bb82d`:
///
/// - `impl-self`: a zero-parameter inline-primitive impl
///   (`impl Default for Bool with fn default() = "%bool_default"`)
///   and discarded `_` receivers (`fn equal(_ : Unit, _ : Unit)`).
/// - `bare-method-ref`: a bare `Type::method` function value
///   desugars to a forwarding closure over synthetic parameters.
/// - `methods-block`: `Hasher` (a plain struct declared in the
///   package) joins `StringBuilder` as a `Type::method` receiver.
/// - `impl-no-for` and `error-type`: kept rejected (blanket impl
///   dispatch and cross-function `raise?` propagation are second
///   round); the negative tests pin the current diagnostics.
/// - `anno`: an unannotated closure parameter fills from the
///   expected function type at the use site.
test "impl-self: zero-parameter inline-primitive default impl" {
  let source =
    #|pub impl Default for Bool with fn default() = "%bool_default"
    #|pub impl Default for Int64 with fn default() = "%i64_default"
    #|pub impl Default for Int with fn default() = "%i32_default"
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Default_Bool_default()")
  assert_has(ir, "define i64 @impl_Default_Int64_default()")
  assert_has(ir, "define i32 @impl_Default_Int32_default()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "impl-self: non-nullary inline-primitive impl still takes self" {
  let source =
    #|pub impl Eq for Int with fn equal(self, other) = "%i32_eq"
    #|pub impl Neg for Double with fn neg(self) = "%f64_neg"
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_Int32_equal(i32 %self, i32 %other)")
  assert_has(ir, "define double @impl_Neg_Double_neg(double %self)")
}

///|
test "impl-self: discarded _ receiver and _ operands in a body impl" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|  fn compare(Self, Self) -> Int
    #|}
    #|pub impl Eq for Unit with fn equal(_ : Unit, _ : Unit) -> Bool {
    #|  true
    #|}
    #|pub impl Eq for Unit with fn compare(_, _) {
    #|  0
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i1 @impl_Eq_Unit_equal(ptr %__discard_self, ptr %__discard_1)",
  )
  assert_has(
    ir, "define i32 @impl_Eq_Unit_compare(ptr %__discard_self, ptr %__discard_1)",
  )
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "impl-self: discarded receiver annotation must name the impl type" {
  expect_failure(
    (
      #|trait Eq {
      #|  fn equal(Self, Self) -> Bool
      #|}
      #|pub impl Eq for Unit with fn equal(_ : Int, _ : Unit) -> Bool {
      #|  true
      #|}
    ),
    "self annotation must name the impl type",
  )
}

///|
test "bare-method-ref: bare Type::method value desugars to a closure" {
  let source =
    #|pub fn FixedArray::join(self : FixedArray[String], separator : String) -> String {
    #|  separator
    #|}
    #|fn use_join() -> String {
    #|  let join : (FixedArray[String], String) -> String = FixedArray::join
    #|  join(["a", "b"], ",")
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @FixedArray__join(")
  assert_has(ir, "define ptr @use_join()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "bare-method-ref: bare reference returned as a function value" {
  let source =
    #|pub fn FixedArray::join(self : FixedArray[String], separator : String) -> String {
    #|  separator
    #|}
    #|fn get_join() -> (FixedArray[String], String) -> String {
    #|  FixedArray::join
    #|}
    #|fn use_it() -> String {
    #|  let j = get_join()
    #|  j(["a", "b"], ",")
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @get_join()")
  assert_has(ir, "define ptr @use_it()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "bare-method-ref: bare reference to a non-declared method stays rejected" {
  expect_failure(
    (
      #|fn use_make() -> Bytes {
      #|  let make : (Int32, Int32) -> Bytes = Bytes::make
      #|  make(0, 0)
      #|}
    ),
    "bare 'TypeName::method' reference is not supported in the subset",
  )
}

///|
test "methods-block: Hasher struct methods dispatch through builtin_methods" {
  let source =
    #|struct Hasher {
    #|  mut acc : UInt32
    #|}
    #|pub fn Hasher::Hasher(seed~ : Int32 = 0) -> Hasher {
    #|  { acc: 0U, }
    #|}
    #|pub fn Hasher::combine_int(self : Hasher, value : UInt32) -> Unit {
    #|  let mut h = self
    #|  h.acc = value
    #|}
    #|pub fn Hasher::finalize(self : Hasher) -> UInt32 {
    #|  self.acc
    #|}
    #|fn hash_one(v : UInt32) -> UInt32 {
    #|  let h = Hasher::Hasher()
    #|  h.combine_int(v)
    #|  h.finalize()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Hasher__Hasher(")
  assert_has(ir, "define void @Hasher__combine_int(ptr %self, i32 %value)")
  assert_has(ir, "define i32 @Hasher__finalize(ptr %self)")
  assert_has(ir, "define i32 @hash_one(i32 %v)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "methods-block: @builtin.Hasher(seed=) resolves to the local constructor (census 61270:16)" {
  // Core's hash tests spell the constructor `@builtin.Hasher(seed=0)`
  // even though the declaration lives in the same package; the
  // prelude `builtin` package is never imported, so the spelling
  // routes through `builtin_methods` like the bare form.
  let source =
    #|struct Hasher {
    #|  mut acc : UInt32
    #|}
    #|pub fn Hasher::Hasher(seed~ : Int32 = 0) -> Hasher {
    #|  { acc: 0U, }
    #|}
    #|pub fn Hasher::finalize(self : Hasher) -> UInt32 {
    #|  self.acc
    #|}
    #|fn hash_one() -> UInt32 {
    #|  let h = @builtin.Hasher(seed=0)
    #|  h.finalize()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Hasher__Hasher(")
  assert_has(ir, "define i32 @hash_one()")
}

///|
test "methods-block: @builtin undeclared constructor stays rejected" {
  expect_failure(
    (
      #|fn f() -> Int {
      #|  @builtin.Nope(1)
      #|}
    ),
    "uses unimported package 'builtin'",
  )
}

///|
test "methods-block: Hasher associated constructor in qualified spelling" {
  let source =
    #|struct Hasher {
    #|  mut acc : UInt32
    #|}
    #|pub fn Hasher::Hasher(seed~ : Int32 = 0) -> Hasher {
    #|  { acc: 0U, }
    #|}
    #|fn seeded() -> Hasher { Hasher::Hasher(seed=42) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @seeded()")
}

///|
test "methods-block: undeclared receiver keeps the rejection" {
  // The first parameter must spell the receiver type.
  expect_failure(
    (
      #|pub fn Map::Map(arr : ArrayView[(Int32, Int32)]) -> Int32 {
      #|  0
      #|}
    ),
    "method 'Map::Map' first parameter must be 'Map'",
  )
}

///|
test "impl-no-for: blanket impl with no for type is accepted" {
  // A blanket impl is instantiated per concrete receiver on first
  // use; it no longer rejects at extraction. The instance name
  // encodes the receiver, so an unused blanket impl emits nothing.
  let ir = ir_of(
    (
      #|trait Eq {
      #|  fn equal(Self, Self) -> Bool
      #|  fn not_equal(Self, Self) -> Bool = _
      #|}
      #|impl Eq with fn not_equal(x, y) {
      #|  true
      #|}
      #|struct Point { x : Int; y : Int }
      #|fn use_not_equal(x : Point, y : Point) -> Bool {
      #|  x.not_equal(y)
      #|}
    ),
  )
  assert_has(ir, "impl_Eq_Point_not_equal")
}

///|
test "error-type: raise? function type in a signature extracts and checks" {
  // `raise?` is a distinct MaybeError effect: a `raise?` function
  // may call a `raise?` callback, and the signature carries the
  // effect through `TyFn` / `SubFunc.err_ty` as `TyMaybeError`.
  // Generic declarations lower only once instantiated, so the
  // caller is the acceptance target.
  let source =
    #|pub fn[T, E, U] Result::map(
    #|  self : Result[T, E],
    #|  f : (T) -> U raise?,
    #|) -> Result[U, E] raise? {
    #|  match self {
    #|    Ok(value) => Ok(f(value))
    #|    Err(err) => Err(err)
    #|  }
    #|}
    #|fn doubled(x : Result[Int, String]) -> Result[Int, String] raise? {
    #|  Result::map(x, (v : Int) => v * 2)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @doubled")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "error-type: raise? parameter callback extracts and checks" {
  let source =
    #|pub fn StringView::trim_start_by(
    #|  self : StringView,
    #|  pred : (Char) -> Bool raise?,
    #|) -> StringView raise? {
    #|  self
    #|}
    #|fn trimmed(v : StringView) -> StringView raise? {
    #|  StringView::trim_start_by(v, (c : Char) => c == ' ')
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @trimmed")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "error-type: raise? body calling a bare raise function is rejected" {
  // Official moonc rejects a `raise?` body calling a bare-`raise`
  // function ("wanted: ?Error, has: Error"). A `raise?` body is
  // checked with `in_try = false`, so the named-call gate rejects
  // the bare-`raise` callee outright.
  expect_failure(
    (
      #|fn bare() -> Int raise {
      #|  42
      #|}
      #|fn maybe_calls_bare() -> Int raise? {
      #|  bare()
      #|}
    ),
    "wanted ?Error, has Error",
  )
}

///|
test "anno: unannotated closure parameters fill from a generic callee's bound T" {
  let source =
    #|fn [T, K] sort_like(arr : Array[T], map : (T) -> K) -> Int32 {
    #|  0
    #|}
    #|fn use_it(xs : Array[Int]) -> Int32 {
    #|  sort_like(xs, x => x)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @use_it(ptr %xs)")
}

///|
test "anno: unannotated two-parameter closure fills both parameters" {
  let source =
    #|fn [T] fold(xs : Array[T], cmp : (T, T) -> Int32) -> Int32 {
    #|  0
    #|}
    #|fn use_it(xs : Array[String]) -> Int32 {
    #|  fold(xs, (a, b) => 0)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @use_it(ptr %xs)")
}

///|
test "closure literal without an explicit error-type clause extracts" {
  // A bare `x => ...` literal parses with `DefaultErrorType`
  // (the parser's default `raise` clause), as do `impl` method
  // bodies in core's debug package (`self[:].map(x => Repr(x))`).
  // Closures carry no error type in `SClosure`, so the default
  // clause is accepted; a named error type still rejects.
  let source =
    #|fn [T, K] map_like(xs : Array[T], f : (T) -> K) -> Int32 {
    #|  0
    #|}
    #|fn use_it(xs : Array[Int]) -> Int32 {
    #|  map_like(xs, x => x + 1)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @use_it(ptr %xs)")
  expect_failure(
    "fn f(xs : Array[Int]) -> Int32 { map_like(xs, fn(x : Int) raise MyErr { x }) }",
    "error types are not supported in the subset",
  )
}

///|
test "anno: unannotated closure parameter with no expected type stays rejected" {
  expect_failure(
    (
      #|fn main() -> Int {
      #|  let g = fn(x) { x }
      #|  g(1)
      #|}
    ),
    "unresolved type parameter '$unannotated_param'",
  )
}
