///|
/// A package-local `Type::union` with a non-builtin arity
/// (`SparseArray::union(other, f)`, used by immut's HAMT merge)
/// routes through the ordinary `Type::method` dispatch instead
/// of the one-argument builtin `SHashSetAlgebra` form; the
/// builtin one-argument `.union()` keeps its shape.
test "custom Type::union with two arguments dispatches by declaration" {
  let source =
    #|struct SparseArray[T] {
    #|  data : Array[T]
    #|}
    #|fn[T] SparseArray::union(
    #|  self : SparseArray[T],
    #|  other : SparseArray[T],
    #|  f : (T, T) -> T,
    #|) -> SparseArray[T] {
    #|  SparseArray::{ data: self.data }
    #|}
    #|fn merge_all(a : SparseArray[Int32], b : SparseArray[Int32]) -> SparseArray[Int32] {
    #|  a.union(b, (x, y) => x + y)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @SparseArray__union__Int(")
  assert_has(ir, "define ptr @merge_all(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// The builtin one-argument `.union()` on a HashSet variable
/// still desugars to the `SHashSetAlgebra` form.
test "builtin one-argument .union() keeps the HashSet form" {
  let source =
    #|fn merge_sets(a : HashSet[Int32], b : HashSet[Int32]) -> HashSet[Int32] {
    #|  a.union(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @merge_sets(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
