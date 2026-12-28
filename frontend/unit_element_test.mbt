///|
/// `FixedArray[Unit]` / `Array[Unit]` are valid container
/// spellings (core's `map` test binds `let empty : FixedArray[Unit]
/// = ([] : FixedArray[_]).map(x => x)`); `Unit` elements lower as
/// dummy `i32` slots.
test "FixedArray[Unit] and Array[Unit] extract and lower" {
  let source =
    #|fn empty_fixed() -> FixedArray[Unit] {
    #|  []
    #|}
    #|fn empty_array() -> Array[Unit] {
    #|  Array::unsafe_make_uninit(0)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @empty_fixed()")
  assert_has(ir, "define ptr @empty_array()")
}
