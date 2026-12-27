///|
/// `#derive(Debug)` synthesis: structs become `Record([...])`
/// trees, enums become `Enum(name, [...])` with labelled arguments
/// wrapped in `EnumLabeledArg`, and every child dispatches through
/// its own `Debug` impl. Mirrors the corpus `Observation` shape.
test "derive Debug on an enum synthesizes a to_repr impl" {
  let source =
    #|trait Debug {
    #|  fn to_repr(Self) -> Repr
    #|}
    #|enum Repr {
    #|  Integer(String)
    #|  StringLit(String)
    #|  BoolLit(Bool)
    #|  Enum(String, Array[Repr])
    #|  EnumLabeledArg(String, Repr)
    #|}
    #|impl Debug for String with fn to_repr(self : String) -> Repr {
    #|  StringLit(self)
    #|}
    #|impl Debug for Bool with fn to_repr(self : Bool) -> Repr {
    #|  BoolLit(self)
    #|}
    #|#derive(Debug)
    #|enum Observation {
    #|  Label(String)
    #|  Class(label~ : String, hit~ : Bool)
    #|}
    #|fn describe(o : Observation) -> Repr {
    #|  o.to_repr()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Debug_Observation_to_repr(ptr %self)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// A `#derive(Debug)` struct becomes a `Record` of `RecordField`
/// entries, one per field.
test "derive Debug on a struct synthesizes a to_repr impl" {
  let source =
    #|trait Debug {
    #|  fn to_repr(Self) -> Repr
    #|}
    #|enum Repr {
    #|  StringLit(String)
    #|  Record(Array[Repr])
    #|  RecordField(String, Repr)
    #|}
    #|impl Debug for String with fn to_repr(self : String) -> Repr {
    #|  StringLit(self)
    #|}
    #|#derive(Debug)
    #|struct Pair {
    #|  first : String
    #|  second : String
    #|}
    #|fn describe(p : Pair) -> Repr {
    #|  p.to_repr()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Debug_Pair_to_repr(ptr %self)")
  let _ = riscv_of(source)
}

///|
/// `#derive(Debug)` without a local `Debug` declaration injects a
/// builtin trait whose return type inherits `Repr` from the trait
/// method, so child dispatch still reaches the enum construction.
test "derive Debug without a local trait injects the builtin Debug trait" {
  let source =
    #|enum Repr {
    #|  StringLit(String)
    #|  Record(Array[Repr])
    #|  RecordField(String, Repr)
    #|}
    #|impl Debug for String with fn to_repr(self : String) -> Repr {
    #|  StringLit(self)
    #|}
    #|#derive(Debug)
    #|struct Note {
    #|  text : String
    #|}
    #|fn describe(n : Note) -> Repr {
    #|  n.to_repr()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Debug_Note_to_repr(ptr %self)")
  let _ = riscv_of(source)
}

///|
/// `#derive(Hash)` synthesizes a `hash_combine` impl (see
/// `hash_derive_test.mbt`); the Debug derive keeps working
/// alongside it.
test "derive Hash on a struct synthesizes a hash_combine impl" {
  let source =
    #|trait Hash {
    #|  fn hash_combine(Self, Hasher) -> Unit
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
    #|impl Hash for Int32 with fn hash_combine(self : Int32, h : Hasher) {
    #|  h.combine_unit()
    #|}
    #|#derive(Hash)
    #|struct Entry {
    #|  key : Int
    #|}
    #|fn hash_of(e : Entry) -> Unit {
    #|  let h = Hasher()
    #|  e.hash_combine(h)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define void @impl_Hash_Entry_hash_combine(ptr %self, ptr %__derived_h)",
  )
}
