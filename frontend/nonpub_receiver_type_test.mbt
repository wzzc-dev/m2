///|
/// A non-`pub` struct whose `Type::method` declarations are `pub`
/// (core's `Rand`) is visible to importing packages through those
/// methods: `pub fn Rand::chacha8(...) -> Rand` merges
/// unconditionally, so the receiver type must merge too, or
/// `@random.Rand` raises "unknown struct type 'random__Rand'".
test "non-pub struct with pub Type::method merges from imports" {
  let ir = @frontend.compile_ir_with_imports(
    (
      #|import { "wzzc-dev/random" @random }
      #|fn make() -> @random.Rand {
      #|  @random.Rand::new()
      #|}
    ),
    Map([
      (
        "wzzc-dev/random",
        (
          #|struct Rand { seed : UInt64 }
          #|pub fn Rand::new() -> Rand {
          #|  { seed: 0, }
          #|}
        ),
      ),
    ]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define ptr @make()")
  assert_has(ir, "call ptr @random__Rand__new()")
}
