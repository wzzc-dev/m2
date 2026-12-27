///|
/// A package-local `Type::fold` with the `init~` + `f` spelling
/// (immut's `SortedSet::fold`) dispatches through the ordinary
/// `Type::method` path when the receiver is not an Iter; the
/// `init~` pun form (`left.fold(init~, f)`) is accepted too.
test "custom Type::fold with init~ dispatches by declaration" {
  let source =
    #|enum SortedSet[T] {
    #|  Empty
    #|  Node(left~ : SortedSet[T], value~ : T, right~ : SortedSet[T])
    #|}
    #|fn[A, B] SortedSet::fold(
    #|  self : SortedSet[A],
    #|  init~ : B,
    #|  f : (B, A) -> B raise?,
    #|) -> B raise? {
    #|  match self {
    #|    Empty => init
    #|    Node(left~, value~, right~, ..) =>
    #|      right.fold(init=f(left.fold(init~, f), value), f)
    #|  }
    #|}
    #|fn sum(s : SortedSet[Int32]) -> Int32 raise? {
    #|  s.fold(init=0, (acc, x) => acc + x)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @SortedSet__fold__Int_Int(")
  assert_has(ir, "define i32 @sum(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// The builtin `it.fold(init~, f)` on an iterator keeps the
/// `SIterFold` form.
test "builtin iterator fold keeps the SIterFold form" {
  let source =
    #|fn total(xs : Array[Int32]) -> Int32 {
    #|  xs.iter().fold(init=0, (acc, x) => acc + x)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @total(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
