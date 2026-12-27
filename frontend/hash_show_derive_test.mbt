///|
/// `#derive(Hash)` / `#derive(Show)` synthesis: the derived impls
/// are materialized at typecheck as ordinary SubImpl bodies (the
/// `Hash` impl implements only `hash_combine`, relying on the
/// trait's default `hash`; the `Show` impl implements only
/// `to_string`). The `Hasher`/`Hash` declarations here mirror
/// core's `builtin/hasher.mbt` / `builtin/traits.mbt:119-122`
/// shape (the subset has no builtin `Hash` trait, unlike Eq/Debug
/// injection).
let hash_trait_stub : String =
  #|struct Hasher {
  #|  mut acc : UInt32
  #|}
  #|
  #|pub fn Hasher::Hasher() -> Hasher {
  #|  { acc: 0U, }
  #|}
  #|
  #|pub fn Hasher::combine_int(self : Hasher, value : Int) -> Unit {
  #|  self.acc = self.acc + value.reinterpret_as_uint()
  #|}
  #|
  #|pub fn[T : Hash] Hasher::combine(self : Hasher, value : T) -> Unit {
  #|  value.hash_combine(self)
  #|}
  #|
  #|pub fn Hasher::combine_unit(self : Hasher) -> Unit {
  #|  self.acc = self.acc + 1U
  #|}
  #|
  #|trait Hash {
  #|  fn hash_combine(Self, Hasher) -> Unit
  #|}
  #|
  #|impl Hash for Int with fn hash_combine(self : Int, hasher : Hasher) {
  #|  hasher.combine_int(self)
  #|}

///|
let show_trait_stub : String =
  #|trait Show {
  #|  fn to_string(Self) -> String
  #|}

///|
fn hash_show_source(body : String) -> String {
  hash_trait_stub + "\n" + show_trait_stub + "\n" + body
}

///|
/// A `#derive(Hash)` struct synthesizes a `hash_combine` impl
/// combining each field in declaration order.
test "derive Hash on a struct synthesizes a hash_combine impl" {
  let source = hash_show_source(
    (
      #|#derive(Hash)
      #|struct Position {
      #|  line : Int
      #|  column : Int
      #|}
      #|fn hash_pos(p : Position, h : Hasher) -> Unit {
      #|  p.hash_combine(h)
      #|}
    ),
  )
  let ir = ir_of(source)
  assert_has(
    ir, "define void @impl_Hash_Position_hash_combine(ptr %self, ptr %__derived_h)",
  )
  assert_has(ir, "call void @impl_Hash_Position_hash_combine(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// A `#derive(Hash)` enum synthesizes a `hash_combine` impl: each
/// variant combines its discriminant (its declaration index) and
/// then each payload, mirroring core's `Option`/`Result` impls.
test "derive Hash on an enum synthesizes a hash_combine impl" {
  let source = hash_show_source(
    (
      #|#derive(Hash)
      #|enum Shape {
      #|  Point
      #|  Circle(Int)
      #|  Rect(Int, Int)
      #|}
      #|fn hash_shape(s : Shape, h : Hasher) -> Unit {
      #|  s.hash_combine(h)
      #|}
    ),
  )
  let ir = ir_of(source)
  assert_has(
    ir, "define void @impl_Hash_Shape_hash_combine(ptr %self, ptr %__derived_h)",
  )
  assert_has(ir, "call void @impl_Hash_Shape_hash_combine(")
  let _ = riscv_of(source)
}

///|
/// A nested `#derive(Hash)` enum payload recurses through the
/// inner enum's derived `hash_combine`.
test "derive Hash recurses through a derived enum payload" {
  let source = hash_show_source(
    (
      #|#derive(Hash)
      #|enum Kind {
      #|  A
      #|  B(Int)
      #|}
      #|#derive(Hash)
      #|enum Wrapper {
      #|  Wrap(Kind)
      #|}
      #|fn hash_wrap(w : Wrapper, h : Hasher) -> Unit {
      #|  w.hash_combine(h)
      #|}
    ),
  )
  let ir = ir_of(source)
  assert_has(
    ir, "define void @impl_Hash_Wrapper_hash_combine(ptr %self, ptr %__derived_h)",
  )
  assert_has(ir, "call void @impl_Hash_Kind_hash_combine(")
  let _ = riscv_of(source)
}

///|
/// A `#derive(Hash)` enum whose payload type has no `Hash` impl
/// is rejected at typecheck (the synthesized `h.combine` has no
/// impl to dispatch to).
test "derive Hash on an enum with a non-hashable payload is rejected" {
  let source = hash_show_source(
    (
      #|struct Plain {
      #|  x : Int
      #|}
      #|#derive(Hash)
      #|enum Bad {
      #|  Wrap(Plain)
      #|}
      #|fn hash_bad(b : Bad, h : Hasher) -> Unit {
      #|  b.hash_combine(h)
      #|}
    ),
  )
  expect_failure(
    source, "type 'Plain' does not implement trait 'Hash' required by type parameter 'T' of function 'Hasher::combine'",
  )
}

///|
/// A `#derive(Hash)` struct with a field type that has no `Hash`
/// impl is rejected at typecheck (the synthesized dot call has no
/// impl to dispatch to).
test "derive Hash on a struct with a non-hashable field is rejected" {
  let source = hash_show_source(
    (
      #|struct Plain {
      #|  x : Int
      #|}
      #|#derive(Hash)
      #|struct Bad {
      #|  p : Plain
      #|}
      #|fn hash_bad(b : Bad, h : Hasher) -> Unit {
      #|  b.hash_combine(h)
      #|}
    ),
  )
  expect_failure(
    source, "type 'Plain' does not implement trait 'Hash' required by type parameter 'T' of function 'Hasher::combine'",
  )
}

///|
/// `#derive(Hash)` on generic declarations synthesizes a template
/// impl constrained by the trait (covered by `hash_derive_test.mbt`);
/// `#derive(Show)` on generic declarations stays rejected.
test "derive Show on generic declarations is rejected" {
  expect_failure(
    hash_show_source(
      (
        #|#derive(Show)
        #|struct Box[T] {
        #|  value : T
        #|}
      ),
    ),
    "#derive(Show) on generic struct 'Box' is not supported in the subset",
  )
  expect_failure(
    hash_show_source(
      (
        #|#derive(Show)
        #|enum Opt[T] {
        #|  Some(T)
        #|  None
        #|}
      ),
    ),
    "#derive(Show) on generic enum 'Opt' is not supported in the subset",
  )
}

///|
/// A `#derive(Show)` struct synthesizes a `to_string` impl
/// rendering `Name { field: value, ... }`.
test "derive Show on a struct synthesizes a to_string impl" {
  let source = hash_show_source(
    (
      #|#derive(Show)
      #|struct Position {
      #|  line : Int
      #|  column : Int
      #|}
      #|fn describe(p : Position) -> String {
      #|  p.to_string()
      #|}
    ),
  )
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Show_Position_to_string(ptr %self)")
  assert_has(ir, "call ptr @impl_Show_Position_to_string(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// A `#derive(Show)` enum synthesizes a `to_string` impl rendering
/// bare variant names for payload-free variants and
/// `Variant(arg, ...)` otherwise, with labelled arguments as
/// `label=value`.
test "derive Show on an enum synthesizes a to_string impl" {
  let source = hash_show_source(
    (
      #|#derive(Show)
      #|enum Shape {
      #|  Point
      #|  Circle(radius~ : Int)
      #|  Rect(width~ : Int, height~ : Int)
      #|}
      #|fn describe(s : Shape) -> String {
      #|  Show::to_string(s)
      #|}
    ),
  )
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Show_Shape_to_string(ptr %self)")
  assert_has(ir, "call ptr @impl_Show_Shape_to_string(")
  let _ = riscv_of(source)
}

///|
/// A nested `#derive(Show)` struct field recurses through the
/// inner type's derived `to_string`.
test "derive Show recurses through a derived struct field" {
  let source = hash_show_source(
    (
      #|#derive(Show)
      #|struct Inner {
      #|  x : Int
      #|}
      #|#derive(Show)
      #|struct Outer {
      #|  inner : Inner
      #|  y : Int
      #|}
      #|fn describe(o : Outer) -> String {
      #|  o.to_string()
      #|}
    ),
  )
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Show_Outer_to_string(ptr %self)")
  assert_has(ir, "call ptr @impl_Show_Inner_to_string(")
  let _ = riscv_of(source)
}

///|
/// Imported traits are discovered by their suffixed name
/// (`hashpkg__Hash` / `showpkg__Show`), like `alias__Debug`.
test "derive Hash and Show discover imported traits by suffix" {
  let hash_pkg : String =
    #|pub struct Hasher {
    #|  mut acc : UInt32
    #|}
    #|
    #|pub fn Hasher::combine_int(self : Hasher, value : Int) -> Unit {
    #|  self.acc = self.acc + value.reinterpret_as_uint()
    #|}
    #|
    #|pub fn[T : Hash] Hasher::combine(self : Hasher, value : T) -> Unit {
    #|  value.hash_combine(self)
    #|}
    #|
    #|pub fn Hasher::combine_unit(self : Hasher) -> Unit {
    #|  self.acc = self.acc + 1U
    #|}
    #|
    #|pub trait Hash {
    #|  fn hash_combine(Self, Hasher) -> Unit
    #|}
    #|
    #|pub impl Hash for Int with fn hash_combine(self : Int, hasher : Hasher) {
    #|  hasher.combine_int(self)
    #|}
  let show_pkg : String =
    #|pub trait Show {
    #|  fn to_string(Self) -> String
    #|}
  let source =
    #|import { "wzzc-dev/hashpkg", "wzzc-dev/showpkg" }
    #|#derive(Hash)
    #|struct Entry {
    #|  key : Int
    #|}
    #|#derive(Show)
    #|enum Token {
    #|  A
    #|  B(Int)
    #|}
    #|fn hash_entry(e : Entry, h : @hashpkg.Hasher) -> Unit {
    #|  e.hash_combine(h)
    #|}
    #|fn describe(t : Token) -> String {
    #|  @showpkg.Show::to_string(t)
    #|}
  let ir = @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/hashpkg", hash_pkg), ("wzzc-dev/showpkg", show_pkg)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(
    ir, "define void @impl_hashpkg__Hash_Entry_hash_combine(ptr %self, ptr %__derived_h)",
  )
  assert_has(ir, "define ptr @impl_showpkg__Show_Token_to_string(ptr %self)")
  let _ = @frontend.riscv64_assembly_with_imports(
    source,
    Map([("wzzc-dev/hashpkg", hash_pkg), ("wzzc-dev/showpkg", show_pkg)]),
  ) catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}
