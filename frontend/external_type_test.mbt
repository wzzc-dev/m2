///|
/// Regression tests for `#external priv type` opaque handles
/// (core `env.mbt`'s `XStringReadHandle` family): the declaration
/// is accepted and ignored, uses thread as a non-refcounted `ptr`
/// (`TyOpaque`/`ResOpaque`), and `Import` stub signatures mentioning
/// the handle lower as ordinary `ptr` parameters/returns.
test "#external priv type registers an opaque ptr handle" {
  let source =
    #|#external
    #|priv type XStringReadHandle
    #|fn begin_create_string() -> XStringReadHandle = "moonbitlang/async" "runtime/get_platform"
    #|fn get_read_handle() -> XStringReadHandle { begin_create_string() }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @begin_create_string()")
  assert_has(ir, "define ptr @get_read_handle()")
}

///|
test "#external handle passes through a stub parameter" {
  let source =
    #|#external
    #|priv type XStringCreateHandle
    #|fn string_append_char(handle : XStringCreateHandle, ch : Char) -> Unit = "moonbitlang/async" "runtime/get_platform"
    #|fn append(handle : XStringCreateHandle, ch : Char) -> Unit { string_append_char(handle, ch) }
  let ir = ir_of(source)
  assert_has(ir, "define void @string_append_char(ptr %handle, i32 %ch)")
  assert_has(ir, "define void @append(ptr %handle, i32 %ch)")
}
