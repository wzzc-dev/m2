///|
/// `compile_test_main*` / `test_*_assembly*`: the `moon test`
/// equivalent for the subset. Top-level `test` blocks become
/// zero-parameter `Unit` functions `mbtest_<index>` plus a
/// `test_main` that prints each test's name and calls it in
/// source order; `assert_eq` / `assert_true` / `assert_false`
/// trap via `mb_abort` on failure. `compile_ir*` still ignores
/// test blocks entirely (see `top_const_test.mbt`).
test "test_runner: compile_test_main emits mbtest functions and test_main" {
  let ir = @frontend.compile_test_main(
    (
      #|fn add(a : Int, b : Int) -> Int {
      #|  a + b
      #|}
      #|test "add works" {
      #|  assert_eq(add(2, 3), 5)
      #|}
      #|test {
      #|  assert_true(add(1, 1) == 2)
      #|}
    ),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define void @mbtest_0()")
  assert_has(ir, "define void @mbtest_1()")
  assert_has(ir, "define void @test_main()")
  assert_has(ir, "define i32 @add(i32")
}

///|
test "test_runner: compile_ir ignores test blocks (no mbtest / test_main)" {
  let ir = ir_of(
    (
      #|fn add(a : Int, b : Int) -> Int {
      #|  a + b
      #|}
      #|test "add works" {
      #|  assert_eq(add(2, 3), 5)
      #|}
    ),
  )
  assert_has(ir, "define i32 @add(i32")
  assert_not_has(ir, "@mbtest_0")
  assert_not_has(ir, "@test_main")
}

///|
test "test_runner: test assembly contains mbtest definitions and test_main" {
  let riscv = @frontend.test_riscv64_assembly(
    (
      #|test "one" {
      #|  assert_eq(1 + 1, 2)
      #|}
    ),
  ) catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(riscv, "mbtest_0:")
  assert_has(riscv, "test_main:")
  let aarch64 = @frontend.test_aarch64_assembly(
    (
      #|test "one" {
      #|  assert_eq(1 + 1, 2)
      #|}
    ),
  ) catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(aarch64, "_mbtest_0:")
  assert_has(aarch64, "_test_main:")
}

///|
test "test_runner: assert_eq on String, Int64, Double, Bool and Char lowers" {
  let ir = @frontend.compile_test_main(
    (
      #|test "scalars" {
      #|  assert_eq("hello", "hello")
      #|  assert_eq(42L, 42L)
      #|  assert_eq(1.5 + 1.5, 3.0)
      #|  assert_eq(true, true)
      #|  assert_eq('A', 'A')
      #|  assert_false(1 > 2)
      #|}
    ),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define void @mbtest_0()")
  // The String comparison routes through mb_string_compare.
  assert_has(ir, "mb_string_compare")
}

///|
test "test_runner: assert_eq rejects non-scalar and mismatched operands" {
  expect_test_failure(
    "test \"bad\" {\n  assert_eq([1, 2], [1, 2])\n}", "only supports Int, Int64, UInt, UInt64, Int16, UInt16, Byte, Char, Float, Double, Bool and String",
  )
  expect_test_failure(
    "test \"bad\" {\n  assert_eq(1, 1L)\n}", "requires both operands to have the same type",
  )
  expect_test_failure("test \"bad\" {\n  assert_true(1)\n}", "expected Bool")
}

///|
test "test_runner: assert_eq with wrong arity is rejected at extraction" {
  expect_test_failure(
    "test \"bad\" {\n  assert_eq(1)\n}", "takes exactly two arguments",
  )
  expect_test_failure(
    "test \"bad\" {\n  assert_true(true, false)\n}", "takes exactly one argument",
  )
}

///|
test "test_runner: a test body must not raise or call a fallible function" {
  // Raising calls outside a `try` are accepted by the typechecker
  // (the `raise` flag is propagated instead of rejected), so a test
  // body calling a fallible function is rejected at its own return
  // type: a `test` body must be `Unit`.
  expect_test_failure(
    "fn parse_it(s : String) -> Int raise {\n  parse_int(s)\n}\ntest \"bad\" {\n  parse_it(\"1\")\n}",
    "body of function 'mbtest_0': expected Unit, found Int",
  )
}

///|
test "test_runner: async and parameterized tests are rejected" {
  expect_test_failure(
    "async test \"bad\" {\n  assert_true(true)\n}", "async tests are not supported",
  )
  // A single positional parameter of a non-struct type has no
  // harness value the subset can supply.
  expect_test_failure(
    "test \"bad\" (x : Int) {\n  assert_eq(x, 1)\n}", "parameterized test 'x' has unsupported type 'Int'",
  )
  expect_test_failure(
    "test \"bad\" (x : Int, y : Int) {\n  assert_eq(x, 1)\n}", "parameterized tests are not supported",
  )
}

///|
test "test_runner: a bench-parameterized test injects a fresh Bench" {
  // The single supported parameterized shape is `(it : @bench.T)`;
  // `T` is `Bench`'s `#alias(T)`, and the subset constructs one
  // `Bench` per test like `moon test` does.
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
          #|pub struct Bench { buffer : Int32 }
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

///|
test "test_runner: a source with no test blocks still gets a no-op test_main" {
  let ir = @frontend.compile_test_main(
    (
      #|fn add(a : Int, b : Int) -> Int {
      #|  a + b
      #|}
    ),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define void @test_main()")
  assert_not_has(ir, "@mbtest_0")
}

///|
test "test_runner: test blocks in an imported package are not run" {
  let ir = @frontend.compile_test_main_with_imports(
    (
      #|import { "pkg" @pkg }
      #|test "local" {
      #|  assert_eq(@pkg.use_limit(), 10)
      #|}
    ),
    Map([
      (
        "pkg",
        (
          #|pub const LIMIT : Int = 10
          #|pub fn use_limit() -> Int {
          #|  LIMIT
          #|}
          #|test "imported" {
          #|  assert_eq(use_limit(), 10)
          #|}
        ),
      ),
    ]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  // Exactly one test function: the local one. The imported
  // package's test is dropped at extraction under its prefix.
  assert_has(ir, "define void @mbtest_0()")
  assert_not_has(ir, "@mbtest_1")
}

///|
/// Expect `compile_test_main` to fail with a `FrontendError`
/// containing `needle`.
fn expect_test_failure(source : String, needle : String) -> Unit raise Failure {
  let message : String? = try {
    let _ = @frontend.compile_test_main(source)
    None
  } catch {
    FrontendError(message) => Some(message)
  }
  match message {
    Some(message) =>
      if !message.contains(needle.to_string_view()) {
        fail(
          "expected FrontendError containing:\n  " +
          needle +
          "\nactual message:\n  " +
          message,
        )
      }
    None =>
      fail("expected FrontendError, but compilation succeeded for:\n" + source)
  }
}
