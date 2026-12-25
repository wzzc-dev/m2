///|
/// Qualified trait constraints (`T : @pkg.Trait`) in quantifier
/// lists: `extract_quantifiers` resolves them through the import
/// context to the mangled `pkg__Trait` name, like trait
/// super-traits and impl trait names. Bare constraint names keep
/// their pre-existing handling.
let qualified_eq_pkg : String =
  #|pub trait Eq {
  #|  fn equal(Self, Self) -> Bool
  #|}
  #|
  #|pub struct Counter {
  #|  value : Int
  #|}
  #|
  #|impl Eq for Counter with fn equal(self : Counter, that : Counter) -> Bool {
  #|  self.value == that.value
  #|}

///|
fn qualified_eq_ir(source : String) -> String raise Failure {
  @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/eqpkg", qualified_eq_pkg)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
test "qualified trait constraint on a generic function resolves and checks" {
  // The constraint must reach typecheck as `eqpkg__Eq` (a declared,
  // merged trait) and the `Counter` instantiation must satisfy it
  // via the imported `impl Eq for Counter`. (Imported primitive
  // self-type impls are dropped from the import surface by an
  // unrelated pre-existing filter, so the positive case uses a
  // struct self type.)
  let source =
    #|import { "wzzc-dev/eqpkg" }
    #|fn[T : @eqpkg.Eq] probe(x : T) -> T {
    #|  x
    #|}
    #|fn use_probe(c : @eqpkg.Counter) -> @eqpkg.Counter {
    #|  probe(c)
    #|}
  let ir = qualified_eq_ir(source)
  assert_has(ir, "define ptr @probe__eqpkg__Counter(ptr %x)")
  assert_has(ir, "call ptr @probe__eqpkg__Counter(ptr %c)")
}

///|
test "qualified trait constraint naming an unknown trait fails at the call site" {
  // Proves the constraint is mangled (`eqpkg__Nope`), not rejected
  // at extract: typecheck reports the unknown trait by mangled name.
  let source =
    #|import { "wzzc-dev/eqpkg" }
    #|fn[T : @eqpkg.Nope] bad(x : T) -> T {
    #|  x
    #|}
    #|fn use_bad() -> Int {
    #|  bad(42)
    #|}
  let message = @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/eqpkg", qualified_eq_pkg)]),
  ).to_string() catch {
    FrontendError(message) => message
  }
  assert_true(message.contains("unknown trait 'eqpkg__Nope'".to_string_view()))
}

///|
test "qualified trait constraint with an unimported package fails at extract" {
  let source =
    #|fn[T : @ghost.Eq] bad(x : T) -> T {
    #|  x
    #|}
  let message = @frontend.compile_ir(source).to_string() catch {
    FrontendError(message) => message
  }
  assert_true(
    message.contains("uses unimported package 'ghost'".to_string_view()),
  )
}

///|
test "qualified impl-level constraint is not prefixed twice when imported" {
  // `mid` is extracted under the `mid` prefix; its impl-level
  // constraint `@base.Eq` already carries the `base__` mangling, so
  // the impl_constraints prefixing must skip it. A double prefix
  // (`mid__base__Eq`) would fail declaration-time trait validation.
  let base_pkg : String =
    #|pub trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|
    #|impl Eq for Int with fn equal(self : Int, that : Int) -> Bool {
    #|  self == that
    #|}
  let mid_pkg : String =
    #|import { "wzzc-dev/base" }
    #|pub fn probe_base(x : Int) -> Int {
    #|  x
    #|}
    #|
    #|impl[T : @base.Eq] @base.Eq for Array[T] with fn equal(
    #|  self,
    #|  other : Array[T],
    #|) -> Bool {
    #|  self.length() == other.length() &&
    #|    self.unsafe_get(0).equal(other.unsafe_get(0))
    #|}
  let source =
    #|import { "wzzc-dev/mid" }
    #|fn use_mid() -> Int {
    #|  @mid.probe_base(7)
    #|}
  let ir : String = @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/base", base_pkg), ("wzzc-dev/mid", mid_pkg)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define i32 @mid__probe_base(i32 %x)")
  assert_has(ir, "call i32 @mid__probe_base(i32 7)")
}
