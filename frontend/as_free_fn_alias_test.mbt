///|
/// `#as_free_fn(alias)` / `#alias(alias)` expose a `Type::method`
/// declaration under the qualified alias spelling (`Vector::from_array`
/// for `Vector::Vector`). The alias resolves to the same declaration
/// instead of hitting the `unsupported 'Type::from_array'` fallback.
test "as_free_fn alias resolves a qualified Type::alias call" {
  let source =
    #|struct Vector[T] {
    #|  vals : Array[T]
    #|}
    #|#alias(from_array)
    #|#as_free_fn(from_array)
    #|pub fn[T] Vector::Vector(arr : Array[T]) -> Vector[T] {
    #|  Vector::{ vals: arr }
    #|}
    #|fn count(v : Vector[Int32]) -> Int32 {
    #|  v.vals.length()
    #|}
    #|fn main2() -> Int32 {
    #|  let v = Vector::from_array([1, 2, 3])
    #|  count(v)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Vector__Vector__Int(")
  assert_has(ir, "call ptr @Vector__Vector__Int(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// An `#alias(alias)` without a paired `#as_free_fn` indexes the same
/// qualified spelling.
test "alias alone indexes the qualified spelling" {
  let source =
    #|struct Queue[T] {
    #|  vals : Array[T]
    #|}
    #|#alias(new)
    #|pub fn[T] Queue::Queue(arr : Array[T]) -> Queue[T] {
    #|  Queue::{ vals: arr }
    #|}
    #|fn main3() -> Int32 {
    #|  let q = Queue::new([1])
    #|  q.vals.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Queue__Queue__Int(")
  assert_has(ir, "call ptr @Queue__Queue__Int(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
