///|
test "bare UInt32::to_uint16 reference" {
  let source =
    #|fn g(xs : Array[UInt32]) -> Array[UInt16] {
    #|  xs.map(UInt32::to_uint16)
    #|}
    #|fn main { let _ = g([1, 2]) }
  let _ = ir_of(source)
}
