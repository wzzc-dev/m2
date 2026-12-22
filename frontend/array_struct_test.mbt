///|
test "Array[Struct] literal, indexing, length and for-in lower" {
  let source =
    #|struct Point {
    #|  x : Int
    #|  y : Int
    #|}
    #|fn point_array_sum() -> Int {
    #|  let pts = [Point::{ x: 1, y: 2 }, Point::{ x: 3, y: 4 }, Point::{ x: 5, y: 6 }]
    #|  let mut total = 0
    #|  for p in pts {
    #|    total = total + p.x + p.y
    #|  }
    #|  total
    #|}
    #|fn point_array_second() -> Int {
    #|  let pts = [Point::{ x: 1, y: 2 }, Point::{ x: 10, y: 20 }]
    #|  pts.length() * 100 + pts[1].x + pts[1].y
    #|}
    #|fn point_array_replace() -> Int {
    #|  let mut pts = [Point::{ x: 1, y: 1 }, Point::{ x: 2, y: 2 }]
    #|  pts[0] = Point::{ x: 9, y: 9 }
    #|  pts[0].x + pts[1].y
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @point_array_sum()")
  assert_has(ir, "define i32 @point_array_second()")
  assert_has(ir, "define i32 @point_array_replace()")
  assert_has(ir, "call ptr @mb_ref_array_make_raw")
  assert_has(ir, "call void @mb_drop_Point(ptr")
  let riscv = riscv_of(source)
  assert_has(riscv, ".global point_array_sum")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _point_array_sum")
}

///|
test "Array[Enum] literal, indexing, length and for-in lower" {
  let source =
    #|enum Shape {
    #|  Circle(Int)
    #|  Dot
    #|}
    #|fn shape_array_area_sum() -> Int {
    #|  let shapes = [Shape::Circle(2), Dot, Shape::Circle(3)]
    #|  let mut total = 0
    #|  for s in shapes {
    #|    match s {
    #|      Circle(r) => total = total + r * r
    #|      Dot => total = total + 1
    #|    }
    #|  }
    #|  total
    #|}
    #|fn shape_array_first() -> Int {
    #|  let shapes = [Circle(5), Circle(1)]
    #|  match shapes[0] {
    #|    Circle(r) => r
    #|    Dot => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @shape_array_area_sum()")
  assert_has(ir, "define i32 @shape_array_first()")
  assert_has(ir, "call ptr @mb_ref_array_make_raw")
  assert_has(ir, "define void @mb_drop_Shape(ptr %p)")
}

///|
test "Array[Struct] push and append lower" {
  let source =
    #|struct Point {
    #|  x : Int
    #|}
    #|fn point_push() -> Int {
    #|  let mut pts = [Point::{ x: 1 }]
    #|  pts.push(Point::{ x: 2 })
    #|  pts.length() * 10 + pts[1].x
    #|}
    #|fn point_append() -> Int {
    #|  let mut pts = [Point::{ x: 1 }]
    #|  pts.append([Point::{ x: 2 }, Point::{ x: 3 }])
    #|  pts.length() * 10 + pts[2].x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @point_push()")
  assert_has(ir, "define i32 @point_append()")
  assert_has(ir, "call ptr @mb_array_push_ref")
  assert_has(ir, "call ptr @mb_array_append_ref")
}

///|
test "Array[Struct] element type mismatch is rejected" {
  let decl =
    #|struct Point {
    #|  x : Int
    #|}
  expect_failure(
    decl + "\nfn f() -> Int { let pts = [Point::{ x: 1 }, 2]\n  pts.length() }",
    "array literal element",
  )
  expect_failure(
    decl + "\nfn f(pts : Array[Point]) -> Int { pts[0].y }",
    "struct 'Point' has no field 'y'",
  )
}
