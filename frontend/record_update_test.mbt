///|
test "struct update copies unlisted fields" {
  let source =
    #|struct Point {
    #|  x : Int
    #|  y : Int
    #|  label : String
    #|}
    #|fn updated(p : Point) -> Point {
    #|  return ({ ..p, x: 10 })
    #|}
    #|fn main {
    #|  let p = Point::{ x: 1, y: 2, label: "a" }
    #|  let q = updated(p)
    #|  let _ = (q.x, q.y, q.label)
    #|}
  let _ = ir_of(source)
}

///|
test "struct update rejects unknown field" {
  let source =
    #|struct Point {
    #|  x : Int
    #|  y : Int
    #|}
    #|fn updated(p : Point) -> Point {
    #|  return ({ ..p, z: 3 })
    #|}
    #|fn main {
    #|  let p = Point::{ x: 1, y: 2 }
    #|  let _ = updated(p)
    #|}
  expect_failure(source, "has no field 'z'")
}

///|
test "struct update rejects non-struct base" {
  let source =
    #|fn updated(x : Int) -> Int {
    #|  return ({ ..x, y: 1 })
    #|}
    #|fn main {
    #|  let _ = updated(42)
    #|}
  expect_failure(source, "expected a struct value")
}
