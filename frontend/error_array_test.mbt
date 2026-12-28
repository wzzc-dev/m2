///|
/// `Array[Error]` of suberror values (census first error
/// `59390:11`): two independent `suberror` declarations build an
/// `Array[Error]` literal, and iterating it destructures each
/// `Error` element by variant. Suberror constructions checked
/// against an expected `Error` fold to `ResError` while keeping
/// the suberror enum's variant layout for lowering; constructor
/// patterns against an `Error` scrutinee resolve through the
/// suberror flag.

///|
fn compile_error(source : String) -> String raise Failure {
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
test "Array[Error] literal of suberror values and match destructuring" {
  let source =
    #|suberror StringError {
    #|  StringError(String)
    #|}
    #|suberror IntError {
    #|  IntError(Int32)
    #|}
    #|fn probe() -> Int32 {
    #|  let v : Array[Error] = [StringError("x"), IntError(1)]
    #|  let buf = StringBuilder()
    #|  for i in v {
    #|    match i {
    #|      StringError(s) => buf.write_string(s)
    #|      IntError(i) => buf.write_string(i.to_string())
    #|      _ => abort("impossible")
    #|    }
    #|  }
    #|  v.length()
    #|}
  let ir = ir_of(source)
  // The literal stores both suberror variant values into one
  // `Array[Error]` (ptr elements, heap-allocated variant layouts).
  assert_has(ir, "define i32 @probe()")
  assert_has(ir, "mb_array_push_ref")
}

///|
test "suberror construction folds to Error only under an Error expectation" {
  // Without an `Error` expectation the construction keeps its
  // suberror enum type, so a plain `Array[IntError]` annotation
  // still accepts it.
  let ok_source =
    #|suberror IntError {
    #|  IntError(Int32)
    #|}
    #|fn probe() -> Int32 {
    #|  let v : Array[IntError] = [IntError(1), IntError(2)]
    #|  v.length()
    #|}
  let _ = ir_of(ok_source)
  // A construction checked directly against an `Error` annotation
  // folds and is accepted.
  let _ = ir_of(
    (
      #|suberror IntError {
      #|  IntError(Int32)
      #|}
      #|fn probe() -> Error { IntError(1) }
    ),
  )
  // But a value already bound as the suberror enum cannot be
  // widened to `Error` afterwards: the fold only happens when the
  // construction itself sees the `Error` expectation.
  let bad = compile_error(
    (
      #|suberror IntError {
      #|  IntError(Int32)
      #|}
      #|fn probe() -> Error {
      #|  let v = IntError(1)
      #|  let w : Error = v
      #|  w
      #|}
    ),
  )
  assert_has(bad, "expected Error, found IntError")
}

///|
test "constructor pattern for an unknown variant on Error is rejected" {
  let bad = compile_error(
    (
      #|suberror IntError {
      #|  IntError(Int32)
      #|}
      #|fn probe(v : Array[Error]) -> Int32 {
      #|  for i in v {
      #|    match i {
      #|      Nope(x) => x
      #|      _ => 0
      #|    }
      #|  }
      #|  0
      #|}
    ),
  )
  assert_has(bad, "unknown variant 'Nope' for Error")
}
