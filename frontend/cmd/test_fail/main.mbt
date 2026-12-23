///|
/// Emit the riscv64 and aarch64 assembly for the intentionally
/// failing `test` block acceptance program
/// (`test_runner_failing_source`). `verify_test_failure.sh` links
/// it with `c/test_main.c` and asserts that the process traps
/// (non-zero exit) after printing the failing test's name. This
/// program is deliberately NOT part of `verify_cross.sh`: it must
/// fail at run time, so it cannot share the passing sequence.
fn main {
  let source = @frontend.test_runner_failing_source()
  try {
    println("===== FAIL RISCV64 =====")
    println(@frontend.test_riscv64_assembly(source))
    println("===== FAIL AARCH64 =====")
    println(@frontend.test_aarch64_assembly(source))
  } catch {
    e => println(e)
  } noraise {
    _ => ()
  }
}
