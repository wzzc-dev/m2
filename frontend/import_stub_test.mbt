///|
/// Runtime `Import` stubs (`fn f() = "moonbitlang/async" "..."`,
/// core `env.mbt`'s `moonrun_platform` / `EnvSnapshot::copy`):
/// the signature registers and lowers to a zero-value stub body.
test "runtime Import stub registers a zero-value body" {
  let source =
    #|fn moonrun_platform() -> Int32 = "moonbitlang/async" "runtime/get_platform"
    #|fn is_windows() -> Bool { moonrun_platform() == 2 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @moonrun_platform()")
  assert_has(ir, "define i1 @is_windows()")
}

///|
test "Import stub Type::method registers for dot calls" {
  let source =
    #|struct EnvSnapshot {
    #|  handle : UInt64
    #|}
    #|fn EnvSnapshot::copy(
    #|  self : EnvSnapshot,
    #|  src_offset : Int32,
    #|  dst : Bytes,
    #|  dst_offset : Int32,
    #|  length : Int32,
    #|) -> Unit = "moonbitlang/async" "c_buffer/blit_from_c"
    #|fn fetch(snapshot : EnvSnapshot) -> Unit {
    #|  let bytes = Bytes::make(4, 0)
    #|  snapshot.copy(0, bytes, 0, 4)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define void @EnvSnapshot__copy(ptr %self, i32 %src_offset, ptr %dst, i32 %dst_offset, i32 %length)",
  )
  assert_has(ir, "define void @fetch(ptr %snapshot)")
}
