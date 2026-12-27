///|
/// A package-local `Type::get` with a non-builtin arity (immut's
/// `Tree::get(index, shift)`) routes through the ordinary
/// `Type::method` dispatch instead of the one-argument builtin
/// `SGet` form; the builtin one-argument `.get()` keeps its
/// shape.
test "custom Type::get with two arguments dispatches by declaration" {
  let source =
    #|enum Tree[T] {
    #|  Leaf(T)
    #|  Empty
    #|}
    #|fn[T] Tree::get(self : Tree[T], index : Int32, shift : Int32) -> T {
    #|  match self {
    #|    Leaf(v) => v
    #|    Empty => index + shift
    #|  }
    #|}
    #|fn read(t : Tree[Int32]) -> Int32 {
    #|  t.get(1, 2)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Tree__get__Int(")
  assert_has(ir, "call i32 @Tree__get__Int(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// The builtin one-argument `.get()` on an Array still desugars
/// to the bounds-checked `SGet` form.
test "builtin one-argument .get() keeps the SGet form" {
  let source =
    #|fn first(xs : Array[Int32]) -> Int32? {
    #|  xs.get(0)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @first(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
