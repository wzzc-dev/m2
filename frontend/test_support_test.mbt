///|
fn assert_has(text : String, needle : String) -> Unit raise Failure {
  if !text.contains(needle.to_string_view()) {
    fail(
      "expected text to contain substring:\n  " +
      needle +
      "\nactual text:\n" +
      text,
    )
  }
}

///|
///|
/// The IR body of one function (`define ... @name(...)` up to its
/// closing brace), so `assert_not_has` can scope checks to the
/// function under test instead of the whole module — generated
/// helpers (`Hasher__combine_*`, `code_units`, ...) legitimately
/// contain constructs like `phi` that the test function must not.
fn fn_body(ir : String, name : String) -> StringView raise Failure {
  let parts = ir.split("@\{name}(").to_array()
  if parts.length() < 2 {
    fail("function '" + name + "' not found in IR")
  }
  parts[1].split("\n}").to_array()[0]
}

///|
fn assert_not_has(text : StringView, needle : String) -> Unit raise Failure {
  if text.contains(needle.to_string_view()) {
    fail(
      "expected text NOT to contain substring:\n  " +
      needle +
      "\nactual text:\n" +
      text.to_string(),
    )
  }
}

///|
fn ir_of(source : String) -> String raise Failure {
  @frontend.compile_ir(source).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn riscv_of(source : String) -> String raise Failure {
  @frontend.riscv64_assembly(source) catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn aarch64_of(source : String) -> String raise Failure {
  @frontend.aarch64_assembly(source) catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn failure_of(source : String) -> String raise Failure {
  let extracted : String? = try {
    let _ = @frontend.compile_ir(source)
    None
  } catch {
    FrontendError(message) => Some(message)
  }
  match extracted {
    Some(message) => message
    None =>
      fail("expected FrontendError, but compilation succeeded for:\n" + source)
  }
}

///|
fn expect_failure(source : String, needle : String) -> Unit raise Failure {
  let message = failure_of(source)
  if !message.contains(needle.to_string_view()) {
    fail(
      "expected FrontendError containing:\n  " +
      needle +
      "\nactual message:\n  " +
      message,
    )
  }
}
