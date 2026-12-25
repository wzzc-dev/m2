///|
test "generic function with trait constraint monomorphizes per type" {
  let source =
    #|struct Point {
    #|  x : Int
    #|  y : Int
    #|}
    #|trait Greeter {
    #|  greet(self : Self) -> Int
    #|}
    #|impl Greeter for Point with greet(self) {
    #|  self.x + self.y
    #|}
    #|fn [T : Greeter] greet_of(t : T) -> Int {
    #|  t.greet()
    #|}
    #|fn greet_point_via_constraint() -> Int {
    #|  greet_of(Point::{ x: 3, y: 4 })
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @greet_of__Point(ptr %t)")
  assert_has(ir, "define i32 @greet_point_via_constraint()")
  // Struct-typed parameters are cell-allocated (a `mut` field
  // write through a parameter must reach the shared heap object),
  // so the trait dispatch loads the parameter from its cell.
  assert_has(ir, "call i32 @impl_Greeter_Point_greet(ptr %2)")
  assert_has(ir, "call i32 @greet_of__Point(ptr %0)")
}

///|
test "trait constraint rejects a type with no impl" {
  let source =
    #|struct Point {
    #|  x : Int
    #|}
    #|struct Other {
    #|  x : Int
    #|}
    #|trait Greeter {
    #|  greet(self : Self) -> Int
    #|}
    #|impl Greeter for Point with greet(self) {
    #|  self.x
    #|}
    #|fn [T : Greeter] greet_of(t : T) -> Int {
    #|  t.greet()
    #|}
    #|fn bad() -> Int {
    #|  greet_of(Other::{ x: 1 })
    #|}
  expect_failure(source, "type 'Other' does not implement trait 'Greeter'")
}

///|
test "generic trait method monomorphizes per argument type" {
  let source =
    #|struct Point {
    #|  x : Int
    #|}
    #|trait Doubler {
    #|  fn [A] double(self : Self, v : A) -> Int
    #|}
    #|impl Doubler for Point with fn [A] double(self, v : A) {
    #|  self.x * 2
    #|}
    #|fn double_bool() -> Int {
    #|  Point::{ x: 5 }.double(true)
    #|}
    #|fn double_int() -> Int {
    #|  Point::{ x: 5 }.double(3)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i32 @impl_Doubler_Point_double__Bool(ptr %self, i1 %v)",
  )
  assert_has(
    ir, "define i32 @impl_Doubler_Point_double__Int(ptr %self, i32 %v)",
  )
  assert_has(ir, "define i32 @double_bool()")
  assert_has(ir, "define i32 @double_int()")
  assert_has(ir, "call i32 @impl_Doubler_Point_double__Bool(ptr %0, i1 true)")
}

///|
test "generic trait method with constraint rejects non-implementing type" {
  let source =
    #|struct Point {
    #|  x : Int
    #|}
    #|trait Greeter {
    #|  greet(self : Self) -> Int
    #|}
    #|impl Greeter for Point with greet(self) {
    #|  self.x
    #|}
    #|trait Echoer {
    #|  fn [A : Greeter] echo(self : Self, v : A) -> Int
    #|}
    #|impl Echoer for Point with fn [A : Greeter] echo(self, v : A) {
    #|  v.greet() + self.x
    #|}
    #|fn echo_point() -> Int {
    #|  Point::{ x: 1 }.echo(Point::{ x: 2 })
    #|}
    #|fn echo_int() -> Int {
    #|  Point::{ x: 1 }.echo(3)
    #|}
  expect_failure(source, "type 'Int' does not implement trait 'Greeter'")
}

///|
test "generic trait method call with uninferable type parameter is rejected" {
  let source =
    #|struct Point {
    #|  x : Int
    #|}
    #|trait Echoer {
    #|  fn [A] echo(self : Self) -> Int
    #|}
    #|impl Echoer for Point with fn [A] echo(self) {
    #|  self.x
    #|}
    #|fn f() -> Int {
    #|  Point::{ x: 1 }.echo()
    #|}
  expect_failure(source, "cannot infer type parameter 'A' of function 'echo'")
}
