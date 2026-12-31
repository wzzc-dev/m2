///|
/// A valued `continue` in a range `for` with an init block updates
/// the init binders positionally, even when the body binds a
/// same-named immutable `let` that shadows the init binder (the
/// `to_chars` shape in core's `Double` formatting: a local
/// `let current = if ... { current - 1 } else { current }` inside
/// `for i in 0..<olength; current = index + 1, output = output
/// { ... continue current, output / 10 }`). The desugar keeps the
/// `continue` as an offset `SContinue` instead of a name-based
/// assignment, so the shadowing `let` cannot break the update.

///|
test "range for continue updates init binder shadowed by a let" {
  let source =
    #|fn render(olength : Int, exp : Int, output : Int) -> (Int, Int) {
    #|  for i in 0..<olength; current = 0, output = output {
    #|    let current = if olength - i - 1 == exp {
    #|      current - 1
    #|    } else {
    #|      current
    #|    }
    #|    continue current, output / 10
    #|  } nobreak {
    #|    (current, output)
    #|  }
    #|}
  let ir = ir_of(source)
  // Both init binders keep their slots; the valued continue stores
  // through them (no immutable-assignment rejection).
  assert_has(ir, "%for_current_")
  assert_has(ir, "%for_output_")
  assert_has(ir, "for_cond_")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "range for continue with a single shadowed init binder" {
  let source =
    #|fn step(n : Int) -> Int {
    #|  for i in 0..<n; acc = 0 {
    #|    let acc = acc + 1
    #|    continue acc
    #|  } nobreak {
    #|    acc
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "%for_acc_")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "range for continue still rejects a wrong value count" {
  let source =
    #|fn bad(n : Int) -> Int {
    #|  for i in 0..<n; acc = 0 {
    #|    continue acc, acc
    #|  } nobreak {
    #|    acc
    #|  }
    #|}
  expect_failure(source, "does not match the enclosing loop's")
}
