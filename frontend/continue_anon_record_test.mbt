///|
/// A valued `continue` supplying an anonymous record literal
/// (`continue { mantissa: q, exponent: ... }`) takes its struct
/// type from the binder it supplies, not from the enclosing
/// `expected` (the function's return type). Mirrors core's
/// `ryu_to_string` iterator form `for x = f { ... continue { ... } }`.

///|
test "valued continue with anonymous record literal hints the binder type" {
  let source =
    #|priv struct Dec {
    #|  mantissa : UInt64
    #|  exponent : Int32
    #|}
    #|
    #|fn strip(f : Dec) -> Dec {
    #|  for x = f {
    #|    let q : UInt64 = x.mantissa / 10
    #|    let r = x.mantissa - 10UL * q
    #|    if r != 0 {
    #|      break x
    #|    }
    #|    continue { mantissa: q, exponent: x.exponent + 1, }
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "valued continue with anonymous record still rejects wrong fields" {
  let source =
    #|priv struct Dec {
    #|  mantissa : UInt64
    #|  exponent : Int32
    #|}
    #|
    #|fn strip(f : Dec) -> Dec {
    #|  for x = f {
    #|    continue { mantissa: 1UL, exponent: 1, extra: 2, }
    #|  }
    #|}
  expect_failure(source, "expects 2 field(s), got 3")
}
