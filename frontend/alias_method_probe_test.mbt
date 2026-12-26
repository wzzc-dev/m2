test "probe: alias-typed Type::method call resolves" {
  let source =
    #|priv struct Extra {
    #|  x : Int
    #|}
    #|type PlatformExtra = Extra
    #|fn Extra::new() -> Extra {
    #|  { x: 0 }
    #|}
    #|fn make() -> Int {
    #|  PlatformExtra::new().x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @make()")
}
