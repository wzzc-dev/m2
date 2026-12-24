///|
/// Print MoonLLVM IR followed by the riscv64, aarch64 and x86_64
/// assembly emitted by MoonMIR for the acceptance subset program. The acceptance program
/// (`acceptance_source_with_imports`) imports the local
/// `wzzc-dev/testpkg` package, so it is compiled through the
/// `*_with_imports` entry points against `testpkg_source()`; the
/// imported functions are emitted into the same module under mangled
/// names (`testpkg__add`, `testpkg__double`, `testpkg__id__Int`).
fn main {
  let source = @frontend.acceptance_source_with_imports()
  let import_sources = Map([("wzzc-dev/testpkg", @frontend.testpkg_source())])
  try {
    println("===== IR =====")
    println(
      @frontend.compile_ir_with_imports(source, import_sources).to_string(),
    )
    println("===== RISCV64 =====")
    println(@frontend.riscv64_assembly_with_imports(source, import_sources))
    println("===== AARCH64 =====")
    println(@frontend.aarch64_assembly_with_imports(source, import_sources))
    println("===== X86_64 =====")
    println(@frontend.x86_64_assembly_with_imports(source, import_sources))
  } catch {
    e => println(e)
  } noraise {
    _ => ()
  }
}
