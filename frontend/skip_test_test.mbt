///|
/// `#skip("...")` on a test marks it as not to run: the test is
/// dropped entirely (no `mbtest_<index>` emission, no `test_main`
/// entry), and its body is never extracted — so even a body that
/// would fail extraction is fine.
test "#skip drops the test from test_main" {
  let ir = @frontend.compile_test_main(
    (
      #|fn add(a : Int, b : Int) -> Int {
      #|  a + b
      #|}
      #|#skip("slow benchmarking test")
      #|test "skipped" {
      #|  assert_eq(add(2, 3), 5)
      #|}
      #|test "kept" {
      #|  assert_eq(add(1, 1), 2)
      #|}
    ),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define void @mbtest_0()")
  assert_not_has(ir, "define void @mbtest_1()")
  assert_has(ir, "define void @test_main()")
}

///|
test "#skip body is not extracted" {
  let ir = @frontend.compile_test_main(
    (
      #|#skip("not runnable here")
      #|test "skipped" {
      #|  undefined_name_in_skipped_body()
      #|}
    ),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_not_has(ir, "define void @mbtest_0()")
  assert_has(ir, "define void @test_main()")
}
