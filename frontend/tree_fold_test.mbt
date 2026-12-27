///|
/// A package-local `Type::fold(acc, f)` with two positionals
/// (immut's `Tree::fold`) routes through the ordinary
/// `Type::method` dispatch instead of the one-positional
/// `Iter::fold` form; the labelled `fold(init=, f)` spelling
/// keeps the iterator form.
test "custom Type::fold with two positionals dispatches by declaration" {
  let source =
    #|enum Tree[T] {
    #|  Leaf(T)
    #|  Empty
    #|}
    #|fn[A, B] Tree::fold(self : Tree[A], acc : B, f : (B, A) -> B) -> B {
    #|  match self {
    #|    Leaf(v) => f(acc, v)
    #|    Empty => acc
    #|  }
    #|}
    #|fn total(t : Tree[Int32]) -> Int32 {
    #|  t.fold(0, (acc, v) => acc + v)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Tree__fold__Int_Int(")
  assert_has(ir, "call i32 @Tree__fold__Int_Int(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// `Array::fold` with the labelled `init=` spelling still
/// desugars to the iterator fold form.
test "labelled fold(init=, f) keeps the iterator fold form" {
  let source =
    #|fn total(xs : Array[Int32]) -> Int32 {
    #|  xs.iter().fold(init=0, (acc, v) => acc + v)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @total(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
