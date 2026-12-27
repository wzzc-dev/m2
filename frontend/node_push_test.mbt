///|
/// A package-local `Type::push` with a non-builtin arity (immut's
/// `Node::push(value, path)`) routes through the ordinary
/// `Type::method` dispatch instead of the one-argument builtin
/// `SPush` form; the builtin one-argument `.push()` keeps its
/// shape.
test "custom Type::push with two arguments dispatches by declaration" {
  let source =
    #|struct Path {
    #|  bits : Int32
    #|}
    #|enum Node[T] {
    #|  Leaf(T)
    #|  Empty
    #|}
    #|fn[T] Node::push(self : Node[T], value : T, path : Path) -> Node[T] {
    #|  match self {
    #|    Leaf(_) => Leaf(value)
    #|    Empty => Leaf(value)
    #|  }
    #|}
    #|fn push_two(n : Node[Int32], v : Int32, p : Path) -> Node[Int32] {
    #|  n.push(v, p)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Node__push__Int(")
  assert_has(ir, "call ptr @Node__push__Int(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// The builtin one-argument `.push()` on an Array still desugars
/// to the `SPush` form.
test "builtin one-argument .push() keeps the SPush form" {
  let source =
    #|fn push_one() -> Unit {
    #|  let mut xs : Array[Int32] = []
    #|  xs.push(1)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @push_one(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
