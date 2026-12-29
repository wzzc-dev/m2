///|
/// Parse, extract the supported subset, typecheck and lower `source` into
/// MoonLLVM IR. `#cfg` predicates are evaluated for the native
/// target (see `compile_ir_for_target`).
pub fn compile_ir(source : String) -> @IR.Module raise FrontendError {
  compile_ir_with_imports(source, Map([]))
}

///|
/// Like `compile_ir`, but `#cfg` predicates are evaluated for
/// `target` (`"native"`, `"wasm"`, `"js"` or `"wasm-gc"`):
/// declarations guarded by a predicate that does not hold for
/// `target` are skipped entirely. The moonc shim passes the
/// `-target` value; the plain `compile_ir` defaults to `"native"`.
pub fn compile_ir_for_target(
  source : String,
  target : String,
) -> @IR.Module raise FrontendError {
  compile_ir_with_imports_for_target(source, Map([]), target)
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
  compile_ir_with_imports_for_target(source, import_sources, "native")
}

///|
/// Like `compile_ir_with_imports`, evaluating `#cfg` predicates
/// (in the main package and every imported package) for `target`.
pub fn compile_ir_with_imports_for_target(
  source : String,
  import_sources : Map[String, String],
  target : String,
) -> @IR.Module raise FrontendError {
  compile_ir_with_imports_for_target_with_files(
    source,
    import_sources,
    target,
    Map([]),
  )
}

///|
/// Like `compile_ir_with_imports_for_target`, additionally
/// applying file-level target gating to the main package: when
/// `source` is a `// __FILE__ <basename>`-delimited concatenation
/// of package files, `file_targets` maps each basename to its
/// `options(targets)` list from the package's `moon.pkg`, and
/// files whose list excludes `target` are blanked out (same line
/// count) before extraction. This is the census / cold-cache
/// harness path: builtin's `stringbuilder_buffer.mbt` (`["not",
/// "js"]`) and `stringbuilder_concat.mbt` (`["js"]`) both declare
/// `struct StringBuilder`, so an unfiltered concatenation collides
/// at typecheck; gating by file keeps exactly the one declaration
/// the current target compiles. Imported packages are unaffected
/// (their own `moon.pkg` selection happens upstream). An empty
/// map disables gating entirely.
pub fn compile_ir_with_imports_for_target_with_files(
  source : String,
  import_sources : Map[String, String],
  target : String,
  file_targets : Map[String, Array[String]],
) -> @IR.Module raise FrontendError {
  try {
    // Two-phase extraction: resolve the direct imports'
    // `Type::method` declarations first so `@alias.Type::method(...)`
    // calls in the main package resolve at extraction time.
    let (imported_methods, imported_type_aliases) = collect_imported_methods(
      import_decls_of(source, file_targets, target),
      import_sources,
      target,
      [],
    )
    let (program, ctx) = extract_program_with_file_targets(
      source, file_targets, target, import_sources, imported_methods, imported_type_aliases,
    )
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
  compile_test_main_with_imports_for_target(source, import_sources, "native")
}

///|
/// Like `compile_test_main_with_imports`, evaluating `#cfg`
/// predicates for `target`.
pub fn compile_test_main_with_imports_for_target(
  source : String,
  import_sources : Map[String, String],
  target : String,
) -> @IR.Module raise FrontendError {
  compile_test_main_with_imports_for_target_with_files(
    source,
    import_sources,
    target,
    Map([]),
  )
}

///|
/// Like `compile_test_main_with_imports_for_target`, additionally
/// applying file-level target gating to the main package: when
/// `source` is a `// __FILE__ <basename>`-delimited concatenation
/// of package files, `file_targets` maps each basename to its
/// `options(targets)` list from the package's `moon.pkg`, and
/// files whose list excludes `target` are blanked out (same line
/// count) before extraction — the test-mode counterpart of
/// `compile_ir_with_imports_for_target_with_files`, so gated
/// `*_wbtest.mbt` / `*_test.mbt` files compile only on the targets
/// they declare. An empty map disables gating entirely.
pub fn compile_test_main_with_imports_for_target_with_files(
  source : String,
  import_sources : Map[String, String],
  target : String,
  file_targets : Map[String, Array[String]],
) -> @IR.Module raise FrontendError {
  try {
    // Two-phase extraction, as in
    // `compile_ir_with_imports_for_target_with_files`: seed the
    // imports' `Type::method` index before extracting the tests.
    let (imported_methods, imported_type_aliases) = collect_imported_methods(
      import_decls_of(source, file_targets, target),
      import_sources,
      target,
      [],
    )
    let (program, ctx) = extract_program_with_file_targets(
      source, file_targets, target, import_sources, imported_methods, imported_type_aliases,
    )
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
  test_riscv64_assembly_with_imports_for_target(
    source, import_sources, "native",
  )
}

///|
/// Like `test_riscv64_assembly_with_imports`, evaluating `#cfg`
/// predicates for `target`.
pub fn test_riscv64_assembly_with_imports_for_target(
  source : String,
  import_sources : Map[String, String],
  target : String,
) -> String raise FrontendError {
  test_riscv64_assembly_with_imports_for_target_with_files(
    source,
    import_sources,
    target,
    Map([]),
  )
}

///|
/// Like `test_riscv64_assembly_with_imports_for_target`, additionally applying file-level target gating
/// (`options(targets)` in the main package's `moon.pkg`) — see
/// `compile_test_main_with_imports_for_target_with_files`.
pub fn test_riscv64_assembly_with_imports_for_target_with_files(
  source : String,
  import_sources : Map[String, String],
  target : String,
  file_targets : Map[String, Array[String]],
) -> String raise FrontendError {
  try {
    let module_ = compile_test_main_with_imports_for_target_with_files(
      source, import_sources, target, file_targets,
    )
    @riscv64.compile(module_).to_string()
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e =>
      raise FrontendError(
        "MoonMIR riscv64 backend error: \{Show::to_string(e)}",
      )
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
  test_aarch64_assembly_with_imports_for_target(
    source, import_sources, "native",
  )
}

///|
/// Like `test_aarch64_assembly_with_imports`, evaluating `#cfg`
/// predicates for `target`.
pub fn test_aarch64_assembly_with_imports_for_target(
  source : String,
  import_sources : Map[String, String],
  target : String,
) -> String raise FrontendError {
  test_aarch64_assembly_with_imports_for_target_with_files(
    source,
    import_sources,
    target,
    Map([]),
  )
}

///|
/// Like `test_aarch64_assembly_with_imports_for_target`, additionally applying file-level target gating
/// (`options(targets)` in the main package's `moon.pkg`) — see
/// `compile_test_main_with_imports_for_target_with_files`.
pub fn test_aarch64_assembly_with_imports_for_target_with_files(
  source : String,
  import_sources : Map[String, String],
  target : String,
  file_targets : Map[String, Array[String]],
) -> String raise FrontendError {
  try {
    let module_ = compile_test_main_with_imports_for_target_with_files(
      source, import_sources, target, file_targets,
    )
    @aarch64.compile(module_).to_string()
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e =>
      raise FrontendError(
        "MoonMIR aarch64 backend error: \{Show::to_string(e)}",
      )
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
  test_x86_64_assembly_with_imports_for_target(source, import_sources, "native")
}

///|
/// Like `test_x86_64_assembly_with_imports`, evaluating `#cfg`
/// predicates for `target`.
pub fn test_x86_64_assembly_with_imports_for_target(
  source : String,
  import_sources : Map[String, String],
  target : String,
) -> String raise FrontendError {
  test_x86_64_assembly_with_imports_for_target_with_files(
    source,
    import_sources,
    target,
    Map([]),
  )
}

///|
/// Like `test_x86_64_assembly_with_imports_for_target`, additionally applying file-level target gating
/// (`options(targets)` in the main package's `moon.pkg`) — see
/// `compile_test_main_with_imports_for_target_with_files`.
pub fn test_x86_64_assembly_with_imports_for_target_with_files(
  source : String,
  import_sources : Map[String, String],
  target : String,
  file_targets : Map[String, Array[String]],
) -> String raise FrontendError {
  try {
    let module_ = compile_test_main_with_imports_for_target_with_files(
      source, import_sources, target, file_targets,
    )
    @x86_64.compile(module_).to_string()
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e =>
      raise FrontendError("MoonMIR x86_64 backend error: \{Show::to_string(e)}")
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
  riscv64_assembly_with_imports_for_target(source, import_sources, "native")
}

///|
/// Like `riscv64_assembly_with_imports`, evaluating `#cfg`
/// predicates for `target`.
pub fn riscv64_assembly_with_imports_for_target(
  source : String,
  import_sources : Map[String, String],
  target : String,
) -> String raise FrontendError {
  riscv64_assembly_with_imports_for_target_with_files(
    source,
    import_sources,
    target,
    Map([]),
  )
}

///|
/// Like `riscv64_assembly_with_imports_for_target`, additionally applying file-level target gating
/// (`options(targets)` in the main package's `moon.pkg`) — see
/// `compile_ir_with_imports_for_target_with_files`.
pub fn riscv64_assembly_with_imports_for_target_with_files(
  source : String,
  import_sources : Map[String, String],
  target : String,
  file_targets : Map[String, Array[String]],
) -> String raise FrontendError {
  try {
    let module_ = compile_ir_with_imports_for_target_with_files(
      source, import_sources, target, file_targets,
    )
    @riscv64.compile(module_).to_string()
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e =>
      raise FrontendError(
        "MoonMIR riscv64 backend error: \{Show::to_string(e)}",
      )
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
  x86_64_assembly_with_imports_for_target(source, import_sources, "native")
}

///|
/// Like `x86_64_assembly_with_imports`, evaluating `#cfg`
/// predicates for `target`.
pub fn x86_64_assembly_with_imports_for_target(
  source : String,
  import_sources : Map[String, String],
  target : String,
) -> String raise FrontendError {
  x86_64_assembly_with_imports_for_target_with_files(
    source,
    import_sources,
    target,
    Map([]),
  )
}

///|
/// Like `x86_64_assembly_with_imports_for_target`, additionally applying file-level target gating
/// (`options(targets)` in the main package's `moon.pkg`) — see
/// `compile_ir_with_imports_for_target_with_files`.
pub fn x86_64_assembly_with_imports_for_target_with_files(
  source : String,
  import_sources : Map[String, String],
  target : String,
  file_targets : Map[String, Array[String]],
) -> String raise FrontendError {
  try {
    let module_ = compile_ir_with_imports_for_target_with_files(
      source, import_sources, target, file_targets,
    )
    @x86_64.compile(module_).to_string()
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e =>
      raise FrontendError("MoonMIR x86_64 backend error: \{Show::to_string(e)}")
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
  aarch64_assembly_with_imports_for_target(source, import_sources, "native")
}

///|
/// Like `aarch64_assembly_with_imports`, evaluating `#cfg`
/// predicates for `target`.
pub fn aarch64_assembly_with_imports_for_target(
  source : String,
  import_sources : Map[String, String],
  target : String,
) -> String raise FrontendError {
  aarch64_assembly_with_imports_for_target_with_files(
    source,
    import_sources,
    target,
    Map([]),
  )
}

///|
/// Like `aarch64_assembly_with_imports_for_target`, additionally applying file-level target gating
/// (`options(targets)` in the main package's `moon.pkg`) — see
/// `compile_ir_with_imports_for_target_with_files`.
pub fn aarch64_assembly_with_imports_for_target_with_files(
  source : String,
  import_sources : Map[String, String],
  target : String,
  file_targets : Map[String, Array[String]],
) -> String raise FrontendError {
  try {
    let module_ = compile_ir_with_imports_for_target_with_files(
      source, import_sources, target, file_targets,
    )
    @aarch64.compile(module_).to_string()
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e =>
      raise FrontendError(
        "MoonMIR aarch64 backend error: \{Show::to_string(e)}",
      )
  }
}
