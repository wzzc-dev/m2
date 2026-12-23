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
    let typed = check_program_with_imports(program, import_sources, ctx)
    lower_program(typed)
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e => raise FrontendError(e.to_string())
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
