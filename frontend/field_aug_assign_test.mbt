///|
test "field += literal takes the field type" {
  let source =
    #|struct Hasher {
    #|  mut acc : UInt32
    #|}
    #|
    #|fn Hasher::bump(self : Hasher) -> UInt32 {
    #|  self.acc += 8
    #|  self.acc
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define")
}

///|
test "field -= literal takes the field type" {
  let source =
    #|struct Counter {
    #|  mut value : UInt64
    #|}
    #|
    #|fn Counter::dec(self : Counter) -> UInt64 {
    #|  self.value -= 1
    #|  self.value
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define")
}

///|
test "field += with a mismatched literal is still rejected" {
  let source =
    #|struct Counter {
    #|  mut value : UInt32
    #|}
    #|
    #|fn Counter::bump(self : Counter, other : Int32) -> UInt32 {
    #|  self.value += other
    #|  self.value
    #|}
  expect_failure(source, "requires both operands to have the same integer type")
}
