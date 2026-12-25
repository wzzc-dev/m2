///|
/// Import/using subset: `import { "wzzc-dev/testpkg" }` + qualified
/// `@testpkg.name(...)` calls and `using @testpkg { name }` bare
/// calls. The imported package source is inlined here (mirroring
/// `frontend/testpkg/testpkg.mbt`) and passed to
/// `compile_ir_with_imports`; `pub` visibility, name mangling and
/// monomorphization isolation are checked at the IR/assembly level.
/// The end-to-end acceptance (both architectures, qemu) lives in
/// `examples.mbt` / `c/main.c` / `c/expected.txt` via
/// `verify_cross.sh`.
let testpkg_source : String =
  #|pub fn add(a : Int, b : Int) -> Int {
  #|  a + b
  #|}
  #|
  #|pub fn double(x : Int) -> Int {
  #|  x * 2
  #|}
  #|
  #|fn secret(x : Int) -> Int {
  #|  x + 1000
  #|}
  #|
  #|pub fn [T] id(x : T) -> T {
  #|  x
  #|}

///|
fn import_ir(source : String) -> String raise Failure {
  @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/testpkg", testpkg_source)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn import_riscv(source : String) -> String raise Failure {
  @frontend.riscv64_assembly_with_imports(
    source,
    Map([("wzzc-dev/testpkg", testpkg_source)]),
  ) catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn import_aarch64(source : String) -> String raise Failure {
  @frontend.aarch64_assembly_with_imports(
    source,
    Map([("wzzc-dev/testpkg", testpkg_source)]),
  ) catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn import_failure(source : String) -> String raise Failure {
  let extracted : String? = try {
    let _ = @frontend.compile_ir_with_imports(
      source,
      Map([("wzzc-dev/testpkg", testpkg_source)]),
    )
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
test "import: qualified call lowers to mangled name" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn use_add(x : Int) -> Int {
    #|  @testpkg.add(x, 1)
    #|}
  let ir = import_ir(source)
  assert_has(ir, "define i32 @testpkg__add(i32 %a, i32 %b)")
  assert_has(ir, "define i32 @use_add(i32 %x)")
  assert_has(ir, "call i32 @testpkg__add(i32 %x, i32 1)")
  // The imported function is emitted once, under its mangled name,
  // and the caller's own `use_add` keeps the bare name.
  assert_not_has(ir, "define i32 @add(")
}

///|
test "import: using binding rewrites bare call to mangled name" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|using @testpkg { add }
    #|fn use_add(x : Int) -> Int {
    #|  add(x, 40)
    #|}
  let ir = import_ir(source)
  assert_has(ir, "call i32 @testpkg__add(i32 %x, i32 40)")
  assert_not_has(ir, "define i32 @add(")
}

///|
test "import: using alias rewrites to the target name" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|using @testpkg { add as my_add }
    #|fn use_add(x : Int) -> Int {
    #|  my_add(x, 2)
    #|}
  let ir = import_ir(source)
  assert_has(ir, "call i32 @testpkg__add(i32 %x, i32 2)")
}

///|
test "import: explicit @alias import" {
  let source =
    #|import { "wzzc-dev/testpkg" @tp }
    #|fn use_double(x : Int) -> Int {
    #|  @tp.double(x)
    #|}
  let ir = import_ir(source)
  assert_has(ir, "define i32 @tp__double(i32 %x)")
  assert_has(ir, "call i32 @tp__double(i32 %x)")
}

///|
test "import: namespace isolation (local function shadows imported name)" {
  // A local `add` and the imported `testpkg.add` coexist: the
  // qualified call uses the mangled name, the bare call the local.
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn add(a : Int, b : Int) -> Int {
    #|  a - b
    #|}
    #|fn use_both(x : Int) -> Int {
    #|  @testpkg.add(x, 1) + add(x, 2)
    #|}
  let ir = import_ir(source)
  assert_has(ir, "define i32 @add(i32 %a, i32 %b)")
  assert_has(ir, "define i32 @testpkg__add(i32 %a, i32 %b)")
  assert_has(ir, "call i32 @testpkg__add(i32 %x, i32 1)")
  assert_has(ir, "call i32 @add(i32 %x, i32 2)")
}

///|
test "import: generic imported function monomorphizes with alias prefix" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn use_id(x : Int) -> Int {
    #|  @testpkg.id(x)
    #|}
  let ir = import_ir(source)
  // The generic base is dropped; only the `Int` instance exists,
  // named `testpkg__id__Int` (alias prefix + `__Int` suffix).
  assert_has(ir, "define i32 @testpkg__id__Int(i32 %x)")
  assert_has(ir, "call i32 @testpkg__id__Int(i32 %x)")
  assert_not_has(ir, "define i32 @testpkg__id(")
}

///|
test "import: assembly emits mangled symbol on both architectures" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn use_add(x : Int) -> Int {
    #|  @testpkg.add(x, 1)
    #|}
  let rv = import_riscv(source)
  assert_has(rv, ".global testpkg__add")
  assert_has(rv, "testpkg__add:")
  assert_has(rv, ".global use_add")
  let a64 = import_aarch64(source)
  assert_has(a64, ".global _testpkg__add")
  assert_has(a64, "_testpkg__add:")
  assert_has(a64, ".global _use_add")
}

///|
/// Imported package whose `pub` function `use_base` calls a
/// private helper `base` and reads a degraded top-level `let`
/// `shared` by bare name (the `let` initializer itself calls the
/// private helper, so both the function body and the initializer
/// need the `<alias>__` mangling). `use_pub` calls the `pub`
/// sibling `double` by bare name; `shadowed` binds a local named
/// `base` that must NOT be mangled.
let sibling_pkg_source : String =
  #|fn base(x : Int) -> Int {
  #|  x + 1
  #|}
  #|
  #|pub fn double(x : Int) -> Int {
  #|  x * 2
  #|}
  #|
  #|let shared : Int = base(39)
  #|
  #|pub fn use_base(x : Int) -> Int {
  #|  base(x) + shared
  #|}
  #|
  #|pub fn use_pub(x : Int) -> Int {
  #|  double(x)
  #|}
  #|
  #|pub fn shadowed(x : Int) -> Int {
  #|  let base = x + 100
  #|  base * 2
  #|}
  #|

///|
fn sibling_ir(source : String) -> String raise Failure {
  @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/testpkg", sibling_pkg_source)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
test "import: pub fn calls bare private helper and bare let" {
  // Extraction must mangle the bare sibling references inside the
  // imported package to `testpkg__base` / `testpkg__shared`, and
  // the merge must link the non-`pub` helper and the degraded
  // `let` (initialized by `mb_init_top_lets`) on demand.
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn use_it(x : Int) -> Int {
    #|  @testpkg.use_base(x)
    #|}
  let ir = sibling_ir(source)
  assert_has(ir, "define i32 @testpkg__use_base(i32 %x)")
  assert_has(ir, "define i32 @testpkg__base(i32 %x)")
  assert_has(ir, "call i32 @testpkg__base(i32 %x)")
  assert_has(ir, "call i32 @testpkg__base(i32 39)")
  assert_has(
    ir, "@__mb_top_let_testpkg__shared = internal global i32 zeroinitializer",
  )
  assert_has(ir, "load i32, ptr @__mb_top_let_testpkg__shared")
  // The bare spellings must not survive anywhere.
  assert_not_has(ir, "define i32 @base(")
  assert_not_has(ir, "call i32 @base(")
}

///|
test "import: pub fn calls bare pub sibling" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn use_it(x : Int) -> Int {
    #|  @testpkg.use_pub(x)
    #|}
  let ir = sibling_ir(source)
  assert_has(ir, "define i32 @testpkg__use_pub(i32 %x)")
  assert_has(ir, "define i32 @testpkg__double(i32 %x)")
  assert_has(ir, "call i32 @testpkg__double(i32 %x)")
  assert_not_has(ir, "call i32 @double(")
}

///|
test "import: local binding shadows a sibling function name" {
  // A `let base` inside an imported function is a local, not a
  // sibling reference: it must keep the bare name, and the private
  // helper must not be pulled in (this package has no other `pub`
  // function referencing it).
  let only_shadowed =
    #|fn base(x : Int) -> Int {
    #|  x + 1
    #|}
    #|
    #|pub fn shadowed(x : Int) -> Int {
    #|  let base = x + 100
    #|  base * 2
    #|}
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn use_it(x : Int) -> Int {
    #|  @testpkg.shadowed(x)
    #|}
  let ir : String = @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/testpkg", only_shadowed)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define i32 @testpkg__shadowed(i32 %x)")
  assert_not_has(ir, "define i32 @testpkg__base(")
  assert_not_has(ir, "call i32 @testpkg__base(")
}

///|
test "import: main package cannot call an imported private sibling directly" {
  // The private helper is linked only when a merged `pub` function
  // references it; naming it from the importing package is still
  // the pre-existing visibility error.
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn use_it(x : Int) -> Int {
    #|  @testpkg.base(x)
    #|}
  let extracted : String? = try {
    let _ = @frontend.compile_ir_with_imports(
      source,
      Map([("wzzc-dev/testpkg", sibling_pkg_source)]),
    )
    None
  } catch {
    FrontendError(message) => Some(message)
  }
  match extracted {
    Some(message) =>
      assert_true(
        message.contains("unknown function 'testpkg__base'".to_string_view()),
      )
    None => fail("expected FrontendError for direct private sibling call")
  }
}

///|
test "import: non-pub imported function is rejected at the call site" {
  // `secret` is not `pub`, so it is not merged into the importing
  // package's table; the qualified call resolves to an unknown
  // mangled name.
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn use_secret(x : Int) -> Int {
    #|  @testpkg.secret(x)
    #|}
  let message = import_failure(source)
  assert_true(
    message.contains("unknown function 'testpkg__secret'".to_string_view()),
  )
}

///|
test "import: non-pub imported constant is rejected at the use site" {
  // `HIDDEN` is not `pub`, so it is not merged into the importing
  // package's constant table; the qualified read resolves to an
  // unknown mangled name. (The member `testpkg` declares it; the
  // inline `testpkg_source` above does not, so a separate source
  // with a non-`pub` constant is used here.)
  let with_hidden =
    #|pub const MAX_VALUE : Int = 100
    #|
    #|const HIDDEN : Int = 999
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn use_hidden() -> Int {
    #|  @testpkg.HIDDEN
    #|}
  let extracted : String? = try {
    let _ = @frontend.compile_ir_with_imports(
      source,
      Map([("wzzc-dev/testpkg", with_hidden)]),
    )
    None
  } catch {
    FrontendError(message) => Some(message)
  }
  match extracted {
    Some(message) =>
      assert_true(
        message.contains("unknown variable 'testpkg__HIDDEN'".to_string_view()),
      )
    None => fail("expected FrontendError for non-pub constant read")
  }
}

///|
test "import: unimported package qualification is rejected" {
  let source =
    #|fn use_other(x : Int) -> Int {
    #|  @other.add(x, 1)
    #|}
  let message = import_failure(source)
  assert_true(message.contains("unimported package 'other'".to_string_view()))
}

///|
test "import: using of unimported package is rejected" {
  let source =
    #|using @testpkg { add }
    #|fn use_add(x : Int) -> Int {
    #|  add(x, 1)
    #|}
  let message = import_failure(source)
  assert_true(message.contains("using of unimported package".to_string_view()))
}

///|
test "import: using of an unknown type name is rejected" {
  // `using @testpkg { type Nope }` binds a bare name for a type
  // the imported package does not export; the annotation resolves
  // to an unknown mangled name at typecheck.
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|using @testpkg { type Nope }
    #|fn f(x : Nope) -> Int {
    #|  1
    #|}
  let message = import_failure(source)
  // The using binding is validated against the import surface at
  // merge time, before typecheck (the mangled `testpkg__Nope`
  // would otherwise surface as an unknown type).
  assert_true(
    message.contains("using 'Nope' names unknown type 'Nope'".to_string_view()),
  )
}

///|
test "import: using unknown function is rejected" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|using @testpkg { nosuch }
    #|fn f() -> Int {
    #|  nosuch(1)
    #|}
  let message = import_failure(source)
  assert_true(
    message.contains(
      "using 'nosuch' names unknown function, constant or variant 'nosuch'".to_string_view(),
    ),
  )
}

///|
test "import: star import is rejected" {
  let source =
    #|import { "wzzc-dev/testpkg" @testpkg* }
    #|fn f() -> Int {
    #|  1
    #|}
  let message = import_failure(source)
  assert_true(message.contains("star imports".to_string_view()))
}

///|
test "import: duplicate import alias is rejected" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|import { "wzzc-dev/other" @testpkg }
    #|fn f() -> Int {
    #|  1
    #|}
  let message = import_failure(source)
  assert_true(message.contains("duplicate import alias".to_string_view()))
}

///|
test "import: unknown imported function is rejected at typecheck" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn f(x : Int) -> Int {
    #|  @testpkg.nosuch(x)
    #|}
  let message = import_failure(source)
  assert_true(
    message.contains("unknown function 'testpkg__nosuch'".to_string_view()),
  )
}

///|
test "import: missing import source is rejected" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn f(x : Int) -> Int {
    #|  @testpkg.add(x, 1)
    #|}
  let extracted : String? = try {
    let _ = @frontend.compile_ir_with_imports(source, Map([]))
    None
  } catch {
    FrontendError(message) => Some(message)
  }
  match extracted {
    Some(message) =>
      assert_true(
        message.contains(
          "no source provided for imported package".to_string_view(),
        ),
      )
    None => fail("expected FrontendError for missing import source")
  }
}

///|
test "import: acceptance testpkg_source stays in sync with the member package" {
  // `examples.testpkg_source()` is what `cmd/main` compiles against;
  // the member package under `frontend/testpkg/` is the real
  // `moon.work` member. Both must export the same `pub fn` surface
  // (the member file adds doc comments only).
  let acceptance = @frontend.testpkg_source()
  assert_true(
    acceptance.contains("pub fn add(a : Int, b : Int) -> Int".to_string_view()),
  )
  assert_true(
    acceptance.contains("pub fn double(x : Int) -> Int".to_string_view()),
  )
  assert_true(acceptance.contains("pub fn [T] id(x : T) -> T".to_string_view()))
  assert_true(acceptance.contains("fn secret(x : Int) -> Int".to_string_view()))
  assert_true(!acceptance.contains("pub fn secret".to_string_view()))
  assert_true(
    acceptance.contains("pub const MAX_VALUE : Int = 100".to_string_view()),
  )
  assert_true(acceptance.contains("pub const BASE : Int = 40".to_string_view()))
  assert_true(
    acceptance.contains("pub const DERIVED : Int = BASE + 2".to_string_view()),
  )
  assert_true(
    acceptance.contains("pub let base_offset : Int = 6 * 7".to_string_view()),
  )
  assert_true(acceptance.contains("const HIDDEN : Int = 999".to_string_view()))
  assert_true(!acceptance.contains("pub const HIDDEN".to_string_view()))
  assert_true(acceptance.contains("fn base(x : Int) -> Int".to_string_view()))
  assert_true(!acceptance.contains("pub fn base".to_string_view()))
  assert_true(
    acceptance.contains("let shared : Int = base(39)".to_string_view()),
  )
  assert_true(
    acceptance.contains("pub fn use_base(x : Int) -> Int".to_string_view()),
  )
  assert_true(
    acceptance.contains("pub fn use_pub(x : Int) -> Int".to_string_view()),
  )
  assert_true(acceptance.contains("pub struct Box[T]".to_string_view()))
  assert_true(acceptance.contains("pub trait Sized".to_string_view()))
  assert_true(acceptance.contains("impl[T] Sized for Box[T]".to_string_view()))
}

///|
let statepkg_source : String =
  #|pub struct State {
  #|  mut count : Int
  #|}
  #|
  #|pub fn State::new() -> State {
  #|  { count: 0 }
  #|}
  #|
  #|pub fn State::reset(self : State) -> Unit {
  #|  self.count = 0
  #|}
  #|
  #|pub fn State::bump(self : State) -> Unit {
  #|  self.count += 1
  #|}

///|
test "imported package Type::method resolves through the import index" {
  // `@statepkg.State::new()` / `@statepkg.State::reset(s)` must find
  // the imported package's `Type::method` declarations even though
  // the main package's own `builtin_methods` table does not contain
  // them; the two-phase extraction pre-seeds the index from the
  // import declarations before the main package is extracted.
  let source =
    #|import { "wzzc-dev/statepkg" }
    #|
    #|fn use_it() -> Int {
    #|  let s = @statepkg.State::new()
    #|  @statepkg.State::bump(s)
    #|  @statepkg.State::reset(s)
    #|  s.count
    #|}
  let ir = @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/statepkg", statepkg_source)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define ptr @statepkg__State__new()")
  assert_has(ir, "define void @statepkg__State__reset(ptr %self)")
  assert_has(ir, "define void @statepkg__State__bump(ptr %self)")
  assert_has(ir, "define i32 @use_it()")
}
