///|
/// Entry point for the CLI or runnable program in this template.
/// Keep main focused; move logic into the library package.
/// Run with `moon run cmd/main` from the project root.
fn main {
  try {
    println("===== RISCV64 =====")
    println(@demo.riscv64_add_assembly())
    println("===== AARCH64 =====")
    println(@demo.aarch64_add_assembly())
  } catch {
    e => println(e)
  } noraise {
    _ => ()
  }
}
