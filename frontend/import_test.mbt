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
      "using 'nosuch' names unknown function or constant 'nosuch'".to_string_view(),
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
  assert_true(
    acceptance.contains("pub let base_offset : Int = 6 * 7".to_string_view()),
  )
  assert_true(acceptance.contains("const HIDDEN : Int = 999".to_string_view()))
  assert_true(!acceptance.contains("pub const HIDDEN".to_string_view()))
}
