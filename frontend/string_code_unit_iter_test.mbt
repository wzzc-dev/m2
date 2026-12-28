///|
/// `String::code_unit_iter` (`#intrinsic("%string.code_unit_iter")`)
/// is a lazy `Iter[UInt16]` over the string's UTF-16 code units,
/// mirroring `StringView::code_unit_iter`.
test "String::code_unit_iter iterates UTF-16 code units" {
  let source =
    #|#intrinsic("%string.code_unit_iter")
    #|pub fn String::code_unit_iter(self : String) -> Iter[UInt16] {
    #|  self
    #|}
    #|fn main {
    #|  let mut total = 0
    #|  for u in "ab".code_unit_iter() {
    #|    total += u.to_uint64().to_int()
    #|  }
    #|  inspect(total, content="195")
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @String__code_unit_iter")
  let riscv = riscv_of(source)
  let aarch64 = aarch64_of(source)
}

///|
test "String::code_unit_iter rejects a non-String receiver" {
  expect_failure(
    (
      #|#intrinsic("%string.code_unit_iter")
      #|pub fn Bytes::code_unit_iter(self : Bytes) -> Iter[UInt16] {
      #|  self
      #|}
    ),
    "intrinsic '%string.code_unit_iter' is only defined on String in the subset",
  )
}
