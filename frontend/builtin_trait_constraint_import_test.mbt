///|
/// Bare core builtin trait constraints (`Hash`, `Eq`, ...) inside an
/// imported package: the declaration lives in the merged main
/// package under the bare name, so extraction must not prefix it
/// (`set__Hash`). `normalize_constraint_trait` exempts builtin
/// trait names (unless the package declares one itself) for
/// function, impl-level, and method-level quantifiers alike.
let builtin_trait_main : String =
  #|import { "wzzc-dev/builtinpkg" }
  #|
  #|trait Hash {
  #|  fn hash_combine(self : Self, hasher : Hasher) -> Unit
  #|}
  #|
  #|struct Hasher {
  #|  pub mut seed : Int32
  #|}
  #|
  #|trait Eq {
  #|  fn equal(self : Self, other : Self) -> Bool
  #|}
  #|
  #|struct Box {
  #|  v : Int32
  #|}
  #|
  #|impl Hash for Box with fn hash_combine(self : Box, hasher : Hasher) {
  #|  hasher.seed = self.v
  #|}
  #|
  #|fn use_box(b : Box) -> Box { @builtinpkg.probe_hash(b) }
  #|
  #|fn use_set(s : @builtinpkg.Set[Int32]) -> Int32 { s.val }

fn builtin_trait_import_ir(source : String, imports : Map[String, String]) -> String raise Failure {
  @frontend.compile_ir_with_imports(source, imports)
  .to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

test "imported impl-level constraint on a core builtin trait stays bare" {
  // The census first error: `set`'s
  // `impl[X : @json.FromJson + Hash + Eq] @json.FromJson for Set[X]`
  // extracted `set__Hash` / `set__Eq` (unknown traits) instead of
  // the bare `Hash` / `Eq` declared in the main package.
  let builtin_pkg : String =
    #|pub trait FromJson {
    #|  fn from_json(json : Json, path : String) -> Self
    #|}
    #|
    #|struct Json {
    #|  raw : String
    #|}
    #|
    #|pub struct Set[X] {
    #|  val : Int32
    #|}
    #|
    #|pub impl[X : FromJson + Hash + Eq] FromJson for Set[X] with fn from_json(json, path) -> Set[X] {
    #|  Set::{ val: 0 }
    #|}
    #|
    #|pub fn[T : Hash] probe_hash(x : T) -> T {
    #|  x
    #|}
  let ir = builtin_trait_import_ir(
    builtin_trait_main,
    Map([("wzzc-dev/builtinpkg", builtin_pkg)]),
  )
  assert_has(ir, "define i32 @use_set")
  assert_has(ir, "define ptr @use_box")
}

test "imported function constraint on a core builtin trait stays bare" {
  let builtin_pkg : String =
    #|pub struct Set[X] {
    #|  val : Int32
    #|}
    #|
    #|pub fn[T : Hash] probe_hash(x : T) -> T {
    #|  x
    #|}
  let ir = builtin_trait_import_ir(
    builtin_trait_main,
    Map([("wzzc-dev/builtinpkg", builtin_pkg)]),
  )
  assert_has(ir, "@builtinpkg__probe_hash__Box")
  assert_has(ir, "define i32 @use_set")
}

test "a package declaring its own Hash trait keeps the prefixed constraint" {
  // The builtin exemption must not swallow a same-named local
  // trait: a package that declares `trait Hash` itself resolves
  // its bare constraint to `localpkg__Hash`.
  let local_pkg : String =
    #|pub trait Hash {
    #|  fn hash_local(self : Self) -> Int32
    #|}
    #|
    #|pub struct Local {
    #|  v : Int32
    #|}
    #|
    #|impl Hash for Local with fn hash_local(self : Local) -> Int32 {
    #|  self.v
    #|}
    #|
    #|pub fn[T : Hash] probe_local(x : T) -> Int32 {
    #|  x.hash_local()
    #|}
  let source =
    #|import { "wzzc-dev/localpkg" }
    #|
    #|fn use_local(l : @localpkg.Local) -> Int32 { @localpkg.probe_local(l) }
  let ir = builtin_trait_import_ir(
    source, Map([("wzzc-dev/localpkg", local_pkg)]),
  )
  assert_has(ir, "@localpkg__probe_local__localpkg__Local")
}
