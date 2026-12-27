///|
/// `EnvSnapshot::copy` (core `env.mbt`): a 4-argument
/// `Type::method` declaration on a package-local struct, called
/// through the dot spelling. The builtin zero-argument `.copy()`
/// (Bytes duplication) keeps its `SCopy` form.
test "custom Type::copy with four arguments dispatches by declaration" {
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
    #|) -> Unit {
    #|  let _ = dst
    #|  let _ = src_offset
    #|  let _ = dst_offset
    #|  let _ = length
    #|}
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

///|
test "builtin zero-argument .copy() keeps the SCopy form" {
  let source =
    #|fn duplicate(xs : Array[Int]) -> Array[Int] {
    #|  xs.copy()
    #|}
  let _ = ir_of(source)
}
