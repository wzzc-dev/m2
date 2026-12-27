///|
test "abstract type alias over a struct resolves to the struct" {
  let source =
    #|struct Wrap {
    #|  value : Int32
    #|}
    #|type Wrap
    #|fn get(w : Wrap) -> Int32 {
    #|  w.value
    #|}
    #|fn main {
    #|  let w : Wrap = Wrap::{ value: 42 }
    #|  let _ = get(w)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "get")
}

///|
test "abstract type alias over an enum resolves to the enum" {
  let source =
    #|enum Shape {
    #|  Square(Int32)
    #|  Circle(Int32)
    #|}
    #|type Shape
    #|fn area(s : Shape) -> Int32 {
    #|  match s {
    #|    Square(x) => x * x
    #|    Circle(r) => r
    #|  }
    #|}
    #|fn main {
    #|  let _ = area(Square(3))
    #|}
  let _ = ir_of(source)
}

///|
test "abstract type alias over a struct uses before declaration" {
  let source =
    #|fn get(w : Wrap) -> Int32 {
    #|  w.value
    #|}
    #|struct Wrap {
    #|  value : Int32
    #|}
    #|type Wrap
    #|fn main {
    #|  let _ = get(Wrap::{ value: 7 })
    #|}
  let _ = ir_of(source)
}

///|
test "bare abstract type without a matching declaration degrades to opaque" {
  // A bare abstract type with no real declaration behind it is a
  // foreign handle with no layout (`type Timestamp`): accepted
  // and ignored, uses resolve to the opaque placeholder.
  let source =
    #|type Ghost
    #|fn main {
    #|  let _ = 0
    #|}
  let _ = ir_of(source)
}
