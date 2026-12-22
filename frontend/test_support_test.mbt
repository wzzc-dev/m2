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
fn assert_not_has(text : String, needle : String) -> Unit raise Failure {
  if text.contains(needle.to_string_view()) {
    fail(
      "expected text NOT to contain substring:\n  " +
      needle +
      "\nactual text:\n" +
      text,
    )
  }
}

///|
fn ir_of(source : String) -> String raise Failure {
  try {
    @frontend.compile_ir(source).to_string()
  } catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn riscv_of(source : String) -> String raise Failure {
  try {
    @frontend.riscv64_assembly(source)
  } catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn aarch64_of(source : String) -> String raise Failure {
  try {
    @frontend.aarch64_assembly(source)
  } catch {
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
