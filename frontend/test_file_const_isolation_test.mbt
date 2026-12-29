fn test_const_isolation_ir(source : String) -> String raise Failure {
  @frontend.compile_test_main_with_imports(source, Map([]))
  .to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

test "test-segment top-level const colliding with a library const is isolated" {
  // `hasher.mbt`'s cfg-selected `seed` and `tuple_hash_test.mbt`'s
  // own `seed` coexist in `moon test` (test files are a separate
  // package); the merged census corpus must not report a duplicate.
  let source =
    #|#cfg(target="native")
    #|let seed : Int32 = 42
    #|
    #|#cfg(target="wasm")
    #|let seed : Int32 = 0
    #|
    #|fn use_seed() -> Int32 { seed }
    #|
    #|// __FILE__ tuple_hash_test.mbt
    #|let seed = 0x533D
    #|
    #|fn h() -> Int32 { seed }
    #|
    #|test "h reads the test file's seed" {
    #|  assert_eq(h(), 21357)
    #|}
  let ir = test_const_isolation_ir(source)
  assert_has(ir, "@use_seed")
  assert_has(ir, "@h")
  assert_has(ir, "@test_main")
}

test "a duplicate top-level const without a test segment still fails" {
  let source =
    #|let seed : Int32 = 42
    #|
    #|let seed : Int32 = 43
  expect_failure(source, "duplicate constant definition 'seed'")
}
