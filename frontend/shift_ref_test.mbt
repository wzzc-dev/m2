///|
/// census 72045:15 — bare `Int32::shl` / `Int32::shr` / `Int64::shl`
/// / `Int64::shr` / `UInt32::shl` / `UInt32::shr` / `UInt64::shl` /
/// `UInt64::shr` references as function values. The `Shl`/`Shr`
/// impls for these receivers are inline prims
/// (`fn shl(self, other) = "%i32_shl"`), not `Type::method`
/// declarations, so the bare-reference arm desugars through
/// `primitive_method_prim` into a forwarding closure over the prim.
test "integer shift methods as function values" {
  let source =
    #|fn main {
    #|  let shl32 = Int32::shl
    #|  let shr32 = Int32::shr
    #|  let shl64 = Int64::shl
    #|  let shr64 = Int64::shr
    #|  let ushl32 = UInt32::shl
    #|  let ushr32 = UInt32::shr
    #|  let ushl64 = UInt64::shl
    #|  let ushr64 = UInt64::shr
    #|  let _ = shl32(1, 3)
    #|  let _ = shr32(-8, 2)
    #|  let _ = shl64(1, 40)
    #|  let _ = shr64(-8, 2)
    #|  let _ = ushl32(1, 31)
    #|  let _ = ushr32(0x80000000, 31)
    #|  let _ = ushl64(1, 63)
    #|  let _ = ushr64(0x8000000000000000, 63)
    #|}
  let ir = ir_of(source)
  // Shifts lower through the `shl` / `ashr` / `lshr` IR
  // instructions on the i32 / i64 containers.
  assert_has(ir, "shl i32")
  assert_has(ir, "ashr i32")
  assert_has(ir, "shl i64")
  assert_has(ir, "lshr i64")
}

///|
test "shift function value rejects a non-Int32 shift amount" {
  let source =
    #|fn main {
    #|  let shl32 = Int32::shl
    #|  let _ = shl32(1, 3L)
    #|}
  expect_failure(
    source, "argument 2 of call to a function value: expected Int, found Int64",
  )
}
