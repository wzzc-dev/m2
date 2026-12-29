///|
test "debug seed: static Debug::to_repr keeps the synthesized prim impls" {
  let source =
    #|fn repr_int(x : Int) -> Int { match Debug::to_repr(x) { _ => 1 } }
  let ir = ir_of(source)
  assert_has(ir, "impl_Debug_Int32_to_repr")
}

///|
test "debug seed: &Debug boxing of a primitive keeps the synthesized prim impls" {
  let source =
    #|fn take_debug(x : &Debug) -> Int { 1 }
    #|fn use_box() -> Int { take_debug(42) }
  let ir = ir_of(source)
  assert_has(ir, "impl_Debug_Int32_to_repr")
}

///|
test "debug seed: programs without a Debug use emit no seed impls and keep enum offsets" {
  let source =
    #|fn get_first(xs : Array[Int]) -> Int {
    #|  match xs.get(0) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_regular_make_raw_tagged(i32 0, i32 0, i32 4)")
  assert_not_has(ir, "impl_Debug_Int32_to_repr")
}
