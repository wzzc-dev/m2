///|
/// Core's `moonbitlang/core/bench` declares `struct Bench` as a
/// package-private struct with a `#alias(T)` spelling; the alias
/// is the public handle (`(it : @bench.T)`). The typecheck merge
/// only merges `pub` declarations, so `bench__Bench` never entered
/// the merged type table and `check_test_body` raised
/// "unknown struct type 'bench__Bench'". Alias-bearing declarations
/// are now visible regardless of `pub`.
test "non-pub struct with #alias(T) merges for bench-parameterized tests" {
  let ir = @frontend.compile_test_main_with_imports(
    (
      #|import { "moonbitlang/core/bench" @bench }
      #|test "bench array conversions Int32 n=32" (it : @bench.T) {
      #|  it.keep(42)
      #|}
    ),
    Map([
      (
        "moonbitlang/core/bench",
        (
          #|#alias(T)
          #|struct Bench { buffer : Int32 }
          #|pub fn Bench::Bench() -> Bench {
          #|  { buffer: 0, }
          #|}
          #|pub fn[Any] Bench::keep(self : Bench, value : Any) -> Unit {
          #|  ()
          #|}
        ),
      ),
    ]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define void @mbtest_0()")
  assert_has(ir, "call ptr @bench__Bench__Bench()")
}
