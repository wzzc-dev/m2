///|
/// `Type::each` on a non-variable receiver (immut's
/// `self.tree.each(f)`) dispatches through the ordinary
/// `Type::method` path instead of the iterator-chain /
/// `let mut`-variable shape split.
test "custom Type::each on a field receiver dispatches by declaration" {
  let source =
    #|struct Vector[T] {
    #|  tree : Tree[T]
    #|}
    #|enum Tree[T] {
    #|  Leaf(T)
    #|  Empty
    #|}
    #|fn[A] Tree::each(self : Tree[A], f : (A) -> Unit) -> Unit {
    #|  match self {
    #|    Leaf(v) => f(v)
    #|    Empty => ()
    #|  }
    #|}
    #|fn walk(v : Vector[Int32]) -> Unit {
    #|  v.tree.each(x => ())
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @Tree__each__Int(")
  assert_has(ir, "call void @Tree__each__Int(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
