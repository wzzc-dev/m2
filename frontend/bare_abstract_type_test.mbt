///|
/// A bare abstract type declaration (`type Timestamp`, a foreign
/// handle with no layout) degrades to the non-counted `TyOpaque`
/// placeholder, exactly like `#external priv type`: signatures
/// may name it and foreign stubs take/return it.
test "bare abstract type degrades to an opaque placeholder" {
  let source =
    #|type Timestamp
    #|extern "C" fn monotonic_clock_start() -> Timestamp =
    #|  "moonbit_monotonic_clock_start"
    #|extern "C" fn monotonic_clock_end(ts : Timestamp) -> Double =
    #|  "moonbit_monotonic_clock_end"
    #|fn elapsed() -> Double {
    #|  monotonic_clock_end(monotonic_clock_start())
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @monotonic_clock_start()")
  assert_has(ir, "define double @monotonic_clock_end(ptr %ts)")
  assert_has(ir, "define double @elapsed()")
}

///|
test "bare abstract type with type parameters stays rejected" {
  expect_failure(
    (
      #|type Box[T]
      #|fn use_it(b : Box[Int]) -> Unit { () }
    ),
    "only 'struct' and 'enum' type declarations are supported in the subset, got 'Box'",
  )
}
