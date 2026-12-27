///|
test "zero-argument split on a struct dispatches as a Type::method" {
  // quickcheck's `RandomState::split(self) -> RandomState` (the
  // splitmix generator splitter) shares the name with the string
  // `split(sep)` form; with zero arguments the string form does
  // not apply and the declared method wins.
  let source =
    #|struct RandomState {
    #|  mut seed : UInt64
    #|  gamma : UInt64
    #|}
    #|pub fn RandomState::split(self : RandomState) -> RandomState {
    #|  { seed: self.seed + self.gamma, gamma: self.gamma, }
    #|}
    #|fn use_split(r : RandomState) -> UInt64 {
    #|  r.split().seed
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @RandomState__split(ptr %self)")
  assert_has(ir, "define i64 @use_split(ptr %r)")
}

///|
test "string split with a separator still desugars" {
  let source =
    #|fn split_name(s : String) -> Array[String] {
    #|  s.split(",")
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @split_name(ptr %s)")
  assert_has(ir, "mb_string_split")
}
