///|
/// Print MoonLLVM IR followed by the riscv64 and aarch64 assembly emitted by
/// MoonMIR for the acceptance subset program.
fn main {
  let source = @frontend.acceptance_source()
  try {
    println("===== IR =====")
    println(@frontend.compile_ir(source).to_string())
    println("===== RISCV64 =====")
    println(@frontend.riscv64_assembly(source))
    println("===== AARCH64 =====")
    println(@frontend.aarch64_assembly(source))
  } catch {
    e => println(e)
  } noraise {
    _ => ()
  }
}
