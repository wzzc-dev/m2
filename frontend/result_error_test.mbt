///|
/// `Result[T, E]` is a built-in generic enum (`Err(E)` / `Ok(T)`,
/// in core's declaration order) monomorphized like `Option[T]`,
/// and `Error` is an opaque placeholder type. `Result::method`
/// declarations on the built-in receiver and `Error`-typed
/// signatures are accepted; `%error.to_string` is covered in
/// inline_primitives_test.mbt.
test "Result[Int, String] construction and match" {
  let source =
    #|fn unwrap_or_default(x : Result[Int, String], fallback : Int) -> Int {
    #|  match x {
    #|    Ok(value) => value
    #|    Err(_) => fallback
    #|  }
    #|}
    #|fn make_ok() -> Result[Int, String] { Ok(42) }
    #|fn make_err() -> Result[Int, String] { Err("boom") }
    #|fn use_ok() -> Int { unwrap_or_default(make_ok(), 0) }
    #|fn use_err() -> Int { unwrap_or_default(make_err(), 7) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @make_ok()")
  assert_has(ir, "define ptr @make_err()")
  assert_has(ir, "define i32 @use_ok()")
  assert_has(ir, "define i32 @use_err()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Result monomorphizes per type argument pair" {
  let source =
    #|fn first_ok(x : Result[String, Int]) -> String {
    #|  match x {
    #|    Ok(s) => s
    #|    Err(code) => "err"
    #|  }
    #|}
    #|fn pick() -> String { first_ok(Ok("hello")) }
    #|fn pick_err() -> String { first_ok(Err(3)) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @pick()")
  assert_has(ir, "define ptr @pick_err()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// The declaration itself is the acceptance target: `Result::map`
/// with a `Result[T, E]` self parameter and a `Result[U, E]`
/// return. Calls go through the qualified `Result::map(...)`
/// spelling: the extractor routes `.map(...)` to the Array/Iter
/// dedicated forms before typecheck, so dot dispatch for `Result`
/// is a separate extractor concern.
test "Result::map declaration is accepted and callable" {
  let source =
    #|pub fn[T, E, U] Result::map(
    #|  self : Result[T, E],
    #|  f : (T) -> U,
    #|) -> Result[U, E] {
    #|  match self {
    #|    Ok(value) => Ok(f(value))
    #|    Err(err) => Err(err)
    #|  }
    #|}
    #|fn doubled(x : Result[Int, String]) -> Result[Int, String] {
    #|  Result::map(x, (v : Int) => v * 2)
    #|}
    #|fn doubled_ok() -> Int {
    #|  match doubled(Ok(21)) {
    #|    Ok(v) => v
    #|    Err(_) => 0
    #|  }
    #|}
    #|fn doubled_err() -> Int {
    #|  match doubled(Err("no")) {
    #|    Ok(v) => v
    #|    Err(_) => 99
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @doubled")
  assert_has(ir, "define i32 @doubled_ok()")
  assert_has(ir, "define i32 @doubled_err()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Error type is accepted in signatures and fields" {
  let source =
    #|struct Holder { err : Error }
    #|fn identity(e : Error) -> Error { e }
    #|fn make_holder(e : Error) -> Holder { Holder::{ err: e } }
    #|fn read_holder(h : Holder) -> Error { h.err }
    #|fn round_trip(e : Error) -> Error { identity(read_holder(make_holder(e))) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @identity(ptr %e)")
  assert_has(ir, "define ptr @round_trip(ptr %e)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Error::method declaration with a body is accepted" {
  let source =
    #|pub fn Error::describe(self : Error) -> Error { self }
    #|fn describe_dot(e : Error) -> Error { e.describe() }
    #|fn describe_qualified(e : Error) -> Error { Error::describe(e) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @describe_dot(ptr %e)")
  assert_has(ir, "define ptr @describe_qualified(ptr %e)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Result[Int, Error] uses Error as the error payload" {
  let source =
    #|fn wrap(e : Error) -> Result[Int, Error] { Err(e) }
    #|fn is_err(r : Result[Int, Error]) -> Bool {
    #|  match r {
    #|    Ok(_) => false
    #|    Err(_) => true
    #|  }
    #|}
    #|fn check(e : Error) -> Bool { is_err(wrap(e)) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @wrap(ptr %e)")
  assert_has(ir, "define i1 @check(ptr %e)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Result with the wrong number of type arguments is rejected" {
  let message = failure_of(
    (
      #|fn bad() -> Result[Int] { Ok(1) }
    ),
  )
  assert_true(message.contains("Result requires exactly two type arguments"))
}

///|
test "a user enum may reuse the builtin Ok variant name" {
  // Variant resolution disambiguates by the expected type, so a
  // user enum's `Ok` coexists with the prelude `Result`'s.
  let ir = ir_of(
    (
      #|enum Tag { Ok(String) }
      #|fn f() -> String {
      #|  match Ok("x") {
      #|    Ok(s) => s
      #|  }
      #|}
    ),
  )
  assert_has(ir, "define ptr @f()")
}

///|
test "Error with type arguments is rejected" {
  let message = failure_of(
    (
      #|fn bad(e : Error[Int]) -> Int { 0 }
    ),
  )
  assert_true(message.contains("Error does not take type arguments"))
}
