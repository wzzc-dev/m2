///|
/// `#derive(Hash)` synthesis: structs fold every field through
/// `h.combine`, enums match on the variant (payload arguments
/// through `combine`, payload-free variants through
/// `combine_unit`), and generic declarations synthesize a
/// template impl constrained by `Hash` itself. Mirrors core's
/// `Bound[T]` shape from `cmp.mbt`.
test "derive Hash on a struct synthesizes a hash_combine impl" {
  let source =
    #|trait Hash {
    #|  fn hash_combine(Self, Hasher) -> Unit
    #|  fn hash(Self) -> Int32 = _
    #|}
    #|struct Hasher {
    #|  mut acc : Int32
    #|}
    #|fn Hasher::Hasher() -> Hasher {
    #|  { acc: 0 }
    #|}
    #|fn[T : Hash] Hasher::combine(self : Hasher, value : T) -> Unit {
    #|  value.hash_combine(self)
    #|}
    #|fn Hasher::combine_unit(self : Hasher) -> Unit {
    #|  self.acc = self.acc + 1
    #|}
    #|fn Hasher::finalize(self : Hasher) -> Int32 {
    #|  self.acc
    #|}
    #|impl Hash for Int32 with fn hash_combine(self : Int32, h : Hasher) {
    #|  h.combine_unit()
    #|}
    #|impl Hash with fn hash(self) {
    #|  let h = Hasher()
    #|  h.combine(self)
    #|  h.finalize()
    #|}
    #|#derive(Hash)
    #|struct Point {
    #|  x : Int32
    #|  y : Int32
    #|}
    #|fn use_point() -> Int32 {
    #|  Point::{ x: 1, y: 2 }.hash()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @impl_Hash_Point_hash_combine(")
  assert_has(ir, "call void @impl_Hash_Point_hash_combine(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// A generic enum derives a template impl: `Bound[Int32].hash()`
/// instantiates `impl_Hash_Bound__Int_hash_combine` (instance keys
/// encode `Int32` as `Int`), and a payload-free variant folds
/// through `combine_unit`.
test "derive Hash on a generic enum instantiates per argument" {
  let source =
    #|trait Hash {
    #|  fn hash_combine(Self, Hasher) -> Unit
    #|  fn hash(Self) -> Int32 = _
    #|}
    #|struct Hasher {
    #|  mut acc : Int32
    #|}
    #|fn Hasher::Hasher() -> Hasher {
    #|  { acc: 0 }
    #|}
    #|fn[T : Hash] Hasher::combine(self : Hasher, value : T) -> Unit {
    #|  value.hash_combine(self)
    #|}
    #|fn Hasher::combine_unit(self : Hasher) -> Unit {
    #|  self.acc = self.acc + 1
    #|}
    #|fn Hasher::finalize(self : Hasher) -> Int32 {
    #|  self.acc
    #|}
    #|impl Hash for Int32 with fn hash_combine(self : Int32, h : Hasher) {
    #|  h.combine_unit()
    #|}
    #|impl Hash with fn hash(self) {
    #|  let h = Hasher()
    #|  h.combine(self)
    #|  h.finalize()
    #|}
    #|#derive(Hash)
    #|enum Bound[T] {
    #|  Included(T)
    #|  Excluded(T)
    #|  Unbounded
    #|}
    #|fn use_bound() -> Int32 {
    #|  let a : Bound[Int32] = Included(1)
    #|  a.hash()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @impl_Hash_Bound__Int_hash_combine(")
  assert_has(ir, "call void @impl_Hash_Bound__Int_hash_combine(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
