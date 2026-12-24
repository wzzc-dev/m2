///|
/// Parse, extract the supported subset, typecheck and lower `source` into
/// MoonLLVM IR.
pub fn compile_ir(source : String) -> @IR.Module raise FrontendError {
  compile_ir_with_imports(source, Map([]))
}

///|
/// Parse, extract the supported subset, typecheck and lower `source` into
/// MoonLLVM IR, resolving `import`/`using` declarations against
/// `import_sources`: a map from imported module path (e.g.
/// `"wzzc-dev/testpkg"`) to that package's source text. Imported
/// functions are merged into the same module under mangled names
/// (`<alias>__<name>`), so the caller can invoke them via qualified
/// `@alias.name(...)` calls or `using`-bound bare names; imported
/// functions must be declared `pub`, and importing a non-`pub`
/// function is rejected. Imported packages may themselves import
/// (nested imports are resolved bottom-up); nested symbols are not
/// transitively visible unless the intermediate package re-exports
/// them with `pub using`. Imported `pub` top-level constants are
/// merged the same way and fold to their initializer literal at
/// each use site.
pub fn compile_ir_with_imports(
  source : String,
  import_sources : Map[String, String],
) -> @IR.Module raise FrontendError {
  try {
    let (program, ctx) = extract_program(source)
    let typed = check_program_with_imports(program, import_sources, ctx, false)
    lower_program(typed, false)
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e => raise FrontendError(e.to_string())
  }
}

///|
/// Compile `source` into MoonLLVM IR with a generated `test_main`
/// entry point that runs the source's top-level `test` blocks in
/// source order. Each test becomes a zero-parameter `Unit` function
/// named `mbtest_<index>`; `test_main` prints the test's name
/// (or `test <index>` for an unnamed test) and calls it, so a
/// failed `assert_eq` / `assert_true` / `assert_false` traps via
/// `mb_abort` after naming the failing test. `test_main` is
/// `void (void)` — the C driver calls `mb_register_layouts()` /
/// `mb_init_top_lets()` first, then `test_main()`. A source with
/// no `test` blocks still gets a no-op `test_main`. This is the
/// `moon test` equivalent for the subset: synchronous,
/// parameterless tests only; a test body must not `raise` or call
/// a fallible function unguarded.
pub fn compile_test_main(source : String) -> @IR.Module raise FrontendError {
  compile_test_main_with_imports(source, Map([]))
}

///|
/// Like `compile_test_main`, resolving `import`/`using`
/// declarations against `import_sources` (see
/// `compile_ir_with_imports`). Imported packages' own `test`
/// blocks are not executed — only the importing package's tests
/// run.
pub fn compile_test_main_with_imports(
  source : String,
  import_sources : Map[String, String],
) -> @IR.Module raise FrontendError {
  try {
    let (program, ctx) = extract_program(source)
    let typed = check_program_with_imports(program, import_sources, ctx, true)
    lower_program(typed, true)
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e => raise FrontendError(e.to_string())
  }
}

///|
/// Compile `source` to riscv64 assembly text through MoonMIR,
/// including the generated `test_main` entry point (see
/// `compile_test_main`).
pub fn test_riscv64_assembly(source : String) -> String raise FrontendError {
  test_riscv64_assembly_with_imports(source, Map([]))
}

///|
/// Like `test_riscv64_assembly`, resolving `import`/`using`
/// declarations against `import_sources` (see
/// `compile_test_main_with_imports`).
pub fn test_riscv64_assembly_with_imports(
  source : String,
  import_sources : Map[String, String],
) -> String raise FrontendError {
  try {
    let module_ = compile_test_main_with_imports(source, import_sources)
    @riscv64.compile(module_).to_string()
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e => raise FrontendError("MoonMIR riscv64 backend error: \{e.to_string()}")
  }
}

///|
/// Compile `source` to aarch64 assembly text through MoonMIR,
/// including the generated `test_main` entry point (see
/// `compile_test_main`).
pub fn test_aarch64_assembly(source : String) -> String raise FrontendError {
  test_aarch64_assembly_with_imports(source, Map([]))
}

///|
/// Like `test_aarch64_assembly`, resolving `import`/`using`
/// declarations against `import_sources` (see
/// `compile_test_main_with_imports`).
pub fn test_aarch64_assembly_with_imports(
  source : String,
  import_sources : Map[String, String],
) -> String raise FrontendError {
  try {
    let module_ = compile_test_main_with_imports(source, import_sources)
    @aarch64.compile(module_).to_string()
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e => raise FrontendError("MoonMIR aarch64 backend error: \{e.to_string()}")
  }
}

///|
/// Compile `source` to x86_64 assembly text through MoonMIR,
/// including the generated `test_main` entry point (see
/// `compile_test_main`).
pub fn test_x86_64_assembly(source : String) -> String raise FrontendError {
  test_x86_64_assembly_with_imports(source, Map([]))
}

///|
/// Like `test_x86_64_assembly`, resolving `import`/`using`
/// declarations against `import_sources` (see
/// `compile_test_main_with_imports`).
pub fn test_x86_64_assembly_with_imports(
  source : String,
  import_sources : Map[String, String],
) -> String raise FrontendError {
  try {
    let module_ = compile_test_main_with_imports(source, import_sources)
    @x86_64.compile(module_).to_string()
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e => raise FrontendError("MoonMIR x86_64 backend error: \{e.to_string()}")
  }
}

///|
/// Compile `source` to riscv64 assembly text through MoonMIR.
pub fn riscv64_assembly(source : String) -> String raise FrontendError {
  riscv64_assembly_with_imports(source, Map([]))
}

///|
/// Compile `source` to riscv64 assembly text through MoonMIR,
/// resolving `import`/`using` declarations against `import_sources`
/// (see `compile_ir_with_imports`).
pub fn riscv64_assembly_with_imports(
  source : String,
  import_sources : Map[String, String],
) -> String raise FrontendError {
  try {
    let module_ = compile_ir_with_imports(source, import_sources)
    @riscv64.compile(module_).to_string()
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e => raise FrontendError("MoonMIR riscv64 backend error: \{e.to_string()}")
  }
}

///|
/// Compile `source` to x86_64 assembly text through MoonMIR.
pub fn x86_64_assembly(source : String) -> String raise FrontendError {
  x86_64_assembly_with_imports(source, Map([]))
}

///|
/// Compile `source` to x86_64 assembly text through MoonMIR,
/// resolving `import`/`using` declarations against `import_sources`
/// (see `compile_ir_with_imports`).
pub fn x86_64_assembly_with_imports(
  source : String,
  import_sources : Map[String, String],
) -> String raise FrontendError {
  try {
    let module_ = compile_ir_with_imports(source, import_sources)
    @x86_64.compile(module_).to_string()
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e => raise FrontendError("MoonMIR x86_64 backend error: \{e.to_string()}")
  }
}

///|
/// Compile `source` to aarch64 assembly text through MoonMIR.
pub fn aarch64_assembly(source : String) -> String raise FrontendError {
  aarch64_assembly_with_imports(source, Map([]))
}

///|
/// Compile `source` to aarch64 assembly text through MoonMIR,
/// resolving `import`/`using` declarations against `import_sources`
/// (see `compile_ir_with_imports`).
pub fn aarch64_assembly_with_imports(
  source : String,
  import_sources : Map[String, String],
) -> String raise FrontendError {
  try {
    let module_ = compile_ir_with_imports(source, import_sources)
    @aarch64.compile(module_).to_string()
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e => raise FrontendError("MoonMIR aarch64 backend error: \{e.to_string()}")
  }
}
