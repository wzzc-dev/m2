///|
/// A package-local `Type::insert` with a non-builtin arity
/// (`Array::insert(index, value)`, used by immut's HAMT) routes
/// through the ordinary `Type::method` dispatch instead of the
/// one-argument builtin `SHashSetInsert` form; the builtin
/// one-argument `.insert()` keeps its shape.
test "custom Type::insert with two arguments dispatches by declaration" {
  let source =
    #|fn[T] Array::insert(self : Array[T], index : Int32, value : T) -> Unit {
    #|  self.unsafe_set(index, value)
    #|}
    #|fn insert_at(xs : Array[Int32], index : Int32, value : Int32) -> Int32 {
    #|  xs.insert(index, value)
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @Array__insert__Int(")
  assert_has(ir, "define i32 @insert_at(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// The builtin one-argument `.insert()` on a HashSet variable
/// still desugars to the `SHashSetInsert` form.
test "builtin one-argument .insert() keeps the HashSet form" {
  let source =
    #|fn add_one(s : HashSet[Int32]) -> Unit {
    #|  let mut t = s
    #|  t.insert(1)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @add_one(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
