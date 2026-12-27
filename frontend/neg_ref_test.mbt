///|
test "bare Double::neg reference" {
  let source =
    #|fn f(xs : Array[Double]) -> Array[Double] {
    #|  xs.map(Double::neg)
    #|}
    #|fn main { let _ = f([1.5, -2.0]) }
  let _ = ir_of(source)
}

///|
test "qualified Type::neg calls" {
  let source =
    #|fn main {
    #|  let a = Double::neg(1.5)
    #|  let f : Float = 2.5
    #|  let b = Float::neg(f)
    #|  let c = Int32::neg(3)
    #|  let i64v : Int64 = 4
    #|  let d = Int64::neg(i64v)
    #|  let _ = (a, b, c, d)
    #|}
  let _ = ir_of(source)
}
