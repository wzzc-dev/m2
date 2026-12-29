///|
/// A native implementation written before
/// its foreign-language stub of the same signature (core's
/// `double_min_max.mbt` then `double_min_max_js.mbt`). The
/// duplicate-signature merge only allowed the stub-first order;
/// the native copy must win regardless of declaration order.
test "native implementation before a foreign stub of the same signature" {
  let source =
    #|pub fn Double::min(self : Double, other : Double) -> Double {
    #|  if self < other { self } else { other }
    #|}
    #|
    #|pub fn Double::min(self : Double, other : Double) -> Double = "Math" "min"
    #|
    #|fn use_min() -> Double { 2.0.min(1.0) }
  let ir = ir_of(source)
  assert_has(ir, "define double @Double__min")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
