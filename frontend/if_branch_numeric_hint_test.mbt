///|
/// An `if` whose branches mix a bare numeric literal (`0`, typed
/// `Int` unhinted) with a suffixed literal (`4294967295U`, `UInt`)
/// unifies through the enclosing numeric expectation: both branches
/// re-check under it. Mirrors core's `Double::to_uint`.

///|
test "if branches bare and suffixed numeric literals unify via expected" {
  let source =
    #|fn clamp(x : Double) -> UInt {
    #|  if x != x {
    #|    0
    #|  } else if x >= 4294967295.0 {
    #|    4294967295U
    #|  } else if x <= 0 {
    #|    0
    #|  } else {
    #|    42U
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "if branches with incompatible numeric types and no expected still reject" {
  let source =
    #|fn f(c : Bool) -> Int {
    #|  let r = if c {
    #|    0
    #|  } else {
    #|    1U
    #|  }
    #|  r
    #|}
  expect_failure(source, "if branches: branches have incompatible types")
}
