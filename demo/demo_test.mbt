///|
test "riscv64 add assembly" {
  let assembly = @demo.riscv64_add_assembly()
  assert_true(assembly.contains("addw a0, a0, a1"))
  assert_true(assembly.contains("ret"))
}

///|
test "aarch64 add assembly" {
  let assembly = @demo.aarch64_add_assembly()
  assert_true(assembly.contains("add w0, w0, w1"))
  assert_true(assembly.contains("ret"))
}
