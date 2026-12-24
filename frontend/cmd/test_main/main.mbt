///|
/// Print the riscv64, aarch64 and x86_64 assembly emitted by
/// MoonMIR for the `test` block acceptance program
/// (`test_runner_source`), with the generated `test_main` entry
/// point. `verify_cross.sh` links the assembly with
/// `c/test_main.c` and runs it under qemu.
fn main {
  let source = @frontend.test_runner_source()
  try {
    println("===== TEST RISCV64 =====")
    println(@frontend.test_riscv64_assembly(source))
    println("===== TEST AARCH64 =====")
    println(@frontend.test_aarch64_assembly(source))
    println("===== TEST X86_64 =====")
    println(@frontend.test_x86_64_assembly(source))
  } catch {
    e => println(e)
  } noraise {
    _ => ()
  }
}
