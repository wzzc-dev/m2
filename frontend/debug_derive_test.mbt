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
/// `#derive(Hash)` now synthesizes a `hash_combine` impl (see
/// `hash_show_derive_test.mbt`); an unknown derived trait still
/// rejects.
test "derive of an unknown trait remains unsupported" {
  let source =
    #|#derive(PartialEq)
    #|struct Entry {
    #|  key : Int
    #|}
  expect_failure(
    source, "deriving trait 'PartialEq' on struct 'Entry' is not supported in the subset",
  )
}
