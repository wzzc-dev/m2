///|
/// Core re-declares a builtin-receiver inline primitive in every
/// package that uses it: `deque`'s private
/// `UninitializedArray::unsafe_get = "%fixedarray.unsafe_get"`
/// duplicates the main package's declaration. `merge_dependencies`
/// pulls the imported copy into the merged program, and the
/// `builtin_methods` registry (keyed by bare receiver + method)
/// must dedup identical `SPrim` bodies instead of reporting
/// `duplicate builtin method`.
let dup_prim_deque : String =
  #|fn[T] UninitializedArray::unsafe_get(
  #|  self : UninitializedArray[T],
  #|  index : Int32,
  #|) -> T = "%fixedarray.unsafe_get"
  #|
  #|pub struct Deque[T] {
  #|  buf : UninitializedArray[T]
  #|}
  #|
  #|pub fn[T] Deque::at(d : Deque[T], i : Int32) -> T {
  #|  d.buf.unsafe_get(i)
  #|}

fn dup_prim_import_ir(source : String, imports : Map[String, String]) -> String raise Failure {
  @frontend.compile_ir_with_imports(source, imports)
  .to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

test "imported inline primitive duplicating a main-package one dedups" {
  let source =
    #|import { "wzzc-dev/deque" }
    #|
    #|fn[T] UninitializedArray::unsafe_get(
    #|  self : UninitializedArray[T],
    #|  index : Int32,
    #|) -> T = "%fixedarray.unsafe_get"
    #|
    #|fn use_at(d : @deque.Deque[Int32]) -> Int32 { @deque.Deque::at(d, 0) }
  let ir = dup_prim_import_ir(
    source, Map([("wzzc-dev/deque", dup_prim_deque)]),
  )
  assert_has(ir, "define i32 @use_at")
}

test "two different primitives under one builtin key still fail" {
  let other_deque : String =
    #|fn[T] UninitializedArray::unsafe_get(
    #|  self : UninitializedArray[T],
    #|  index : Int32,
    #|) -> T = "%fixedarray.get"
    #|
    #|pub struct Deque[T] {
    #|  buf : UninitializedArray[T]
    #|}
    #|
    #|pub fn[T] Deque::at(d : Deque[T], i : Int32) -> T {
    #|  d.buf.unsafe_get(i)
    #|}
  let source =
    #|import { "wzzc-dev/deque" }
    #|
    #|fn[T] UninitializedArray::unsafe_get(
    #|  self : UninitializedArray[T],
    #|  index : Int32,
    #|) -> T = "%fixedarray.unsafe_get"
    #|
    #|fn use_at(d : @deque.Deque[Int32]) -> Int32 { @deque.Deque::at(d, 0) }
  let message : String? = try {
    let _ = @frontend.compile_ir_with_imports(
      source, Map([("wzzc-dev/deque", other_deque)]),
    )
    None
  } catch {
    FrontendError(message) => Some(message)
  }
  match message {
    Some(text) =>
      assert_true(
        text.contains("duplicate builtin method 'UninitializedArray::unsafe_get'"),
      )
    None => fail("expected duplicate builtin method error")
  }
}
