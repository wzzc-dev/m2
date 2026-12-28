///|
/// A one-argument `count(value)` on a container with a declared
/// `Type::count(self, value)` routes to the ordinary method call,
/// while the zero-argument spelling stays the `Iter::count`
/// builtin.
test "Array::count(value) routes to the declared method" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl Eq for Int32 with fn equal(self : Int32, other : Int32) {
    #|  self == other
    #|}
    #|pub fn[T : Eq] Array::count(self : Array[T], value : T) -> Int32 {
    #|  let mut n = 0
    #|  for v in self {
    #|    if v == value {
    #|      n = n + 1
    #|    }
    #|  }
    #|  n
    #|}
    #|fn count_ones(xs : Array[Int32]) -> Int32 {
    #|  xs.count(1)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Array__count__Int(ptr %self, i32 %value)")
  assert_has(ir, "define i32 @count_ones(ptr %xs)")
  assert_has(ir, "call i32 @Array__count__Int(")
}

///|
test "Iter::count() with no arguments stays the builtin" {
  let source =
    #|fn count_all(xs : Array[Int32]) -> Int32 {
    #|  xs.iter().count()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @count_all(ptr %xs)")
}
