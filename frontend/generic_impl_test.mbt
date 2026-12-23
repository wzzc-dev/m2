///|
/// Generic `impl[T] Trait for Box[T]` subset: the impl-level
/// quantifier is bound from the receiver's concrete instance name
/// (`Box__Int` decodes to `T = Int`), each `(T, method type
/// arguments)` combination monomorphizes to
/// `impl_<Trait>_<Base>__<T>_<method>` (plus `__<M>` for
/// method-level generics), and the same machinery serves imported
/// packages (`testpkg__Box__Int` style names, via
/// `decode_instance_args`, not the first-`__` split of
/// `decode_instance_key`).
let generic_impl_pkg : String =
  #|pub struct Box[T] {
  #|  pub mut v : T
  #|}
  #|
  #|pub trait Sized {
  #|  rank(self : Self) -> Int
  #|}
  #|
  #|impl[T] Sized for Box[T] with rank(self) {
  #|  42
  #|}
  #|
  #|pub enum Wrapper[T] {
  #|  Wrap(T)
  #|  NoWrap
  #|}

///|
fn generic_impl_import_ir(source : String) -> String raise Failure {
  @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/testpkg", generic_impl_pkg)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn generic_impl_import_failure(source : String) -> String raise Failure {
  let extracted : String? = try {
    let _ = @frontend.compile_ir_with_imports(
      source,
      Map([("wzzc-dev/testpkg", generic_impl_pkg)]),
    )
    None
  } catch {
    FrontendError(message) => Some(message)
  }
  match extracted {
    Some(message) => message
    None =>
      fail("expected FrontendError, but compilation succeeded for:\n" + source)
  }
}

///|
test "generic impl monomorphizes per self type argument" {
  let source =
    #|struct Box[T] {
    #|  mut v : T
    #|}
    #|
    #|trait Sized {
    #|  rank(self : Self) -> Int
    #|}
    #|
    #|impl[T] Sized for Box[T] with rank(self) {
    #|  42
    #|}
    #|
    #|fn rank_int() -> Int {
    #|  Box::{ v: 1 }.rank()
    #|}
    #|
    #|fn rank_string() -> Int {
    #|  Box::{ v: "x" }.rank()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Sized_Box__Int_rank(ptr %self)")
  assert_has(ir, "define i32 @impl_Sized_Box__String_rank(ptr %self)")
  assert_has(ir, "call i32 @impl_Sized_Box__Int_rank(ptr %0)")
  assert_has(ir, "call i32 @impl_Sized_Box__String_rank(ptr %0)")
  // An unused instance is not generated.
  assert_not_has(ir, "impl_Sized_Box__Bool_rank")
}

///|
test "generic impl body reads the self field of its instance" {
  let source =
    #|struct Box[T] {
    #|  mut v : T
    #|}
    #|
    #|trait Identity {
    #|  value_of(self : Self) -> Int
    #|}
    #|
    #|impl[T] Identity for Box[T] with value_of(self) {
    #|  1
    #|}
    #|
    #|fn get_int() -> Int {
    #|  Box::{ v: 9 }.value_of()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Identity_Box__Int_value_of(ptr %self)")
  assert_has(ir, "define i32 @get_int()")
}

///|
test "generic impl combines impl-level and method-level type parameters" {
  let source =
    #|struct Box[T] {
    #|  mut v : T
    #|}
    #|
    #|trait Echoer {
    #|  fn [A] echo(self : Self, v : A) -> Int
    #|}
    #|
    #|impl[T] Echoer for Box[T] with fn [A] echo(self, v : A) {
    #|  1
    #|}
    #|
    #|fn echo_int_box() -> Int {
    #|  Box::{ v: 1 }.echo(2)
    #|}
    #|
    #|fn echo_bool_box() -> Int {
    #|  Box::{ v: "x" }.echo(true)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i32 @impl_Echoer_Box__Int_echo__Int(ptr %self, i32 %v)",
  )
  assert_has(
    ir, "define i32 @impl_Echoer_Box__String_echo__Bool(ptr %self, i1 %v)",
  )
}

///|
test "generic impl with constraint on the impl-level parameter" {
  // The impl-level constraint is on the element type `T` itself:
  // `impl[T : Greeter] Described for Box[T]` may only be
  // instantiated when the receiver's element type has a `Greeter`
  // impl (here a concrete `impl Greeter for Cell` on a plain
  // struct, so `Box[Cell]` satisfies it and `Box[String]` does
  // not). The `describe` body dispatches `self.v.greet()`, which
  // the constraint guarantees exists.
  let source =
    #|struct Cell {
    #|  mut v : Int
    #|}
    #|
    #|struct Box[T] {
    #|  mut v : T
    #|}
    #|
    #|trait Greeter {
    #|  greet(self : Self) -> Int
    #|}
    #|
    #|impl Greeter for Cell with greet(self) {
    #|  self.v
    #|}
    #|
    #|trait Described {
    #|  describe(self : Self) -> Int
    #|}
    #|
    #|impl[T : Greeter] Described for Box[T] with describe(self) {
    #|  self.v.greet()
    #|}
    #|
    #|fn describe_cell() -> Int {
    #|  Box::{ v: Cell::{ v: 5 } }.describe()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Described_Box__Cell_describe(ptr %self)")
  assert_has(ir, "call i32 @impl_Greeter_Cell_greet(ptr %")
  let bad =
    #|struct Cell {
    #|  mut v : Int
    #|}
    #|
    #|struct Box[T] {
    #|  mut v : T
    #|}
    #|
    #|trait Greeter {
    #|  greet(self : Self) -> Int
    #|}
    #|
    #|impl Greeter for Cell with greet(self) {
    #|  self.v
    #|}
    #|
    #|trait Described {
    #|  describe(self : Self) -> Int
    #|}
    #|
    #|impl[T : Greeter] Described for Box[T] with describe(self) {
    #|  self.v.greet()
    #|}
    #|
    #|fn describe_string() -> Int {
    #|  Box::{ v: "x" }.describe()
    #|}
  expect_failure(bad, "type 'String' does not implement trait 'Greeter'")
}

///|
test "concrete instance impl for a generic type" {
  // `impl Greeter for Box[Int]` has no impl-level quantifier; the
  // extraction collapses the concrete spelling to the instance name
  // `Box__Int` and registers a plain impl for it.
  let source =
    #|struct Box[T] {
    #|  mut v : T
    #|}
    #|
    #|trait Greeter {
    #|  greet(self : Self) -> Int
    #|}
    #|
    #|impl Greeter for Box[Int] with greet(self) {
    #|  self.v
    #|}
    #|
    #|fn greet_int() -> Int {
    #|  Box::{ v: 7 }.greet()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Greeter_Box__Int_greet(ptr %self)")
  assert_has(ir, "call i32 @impl_Greeter_Box__Int_greet(ptr %0)")
  assert_not_has(ir, "impl_Greeter_Box__String_greet")
  let bad =
    #|struct Box[T] {
    #|  mut v : T
    #|}
    #|
    #|trait Greeter {
    #|  greet(self : Self) -> Int
    #|}
    #|
    #|impl Greeter for Box[Int] with greet(self) {
    #|  self.v
    #|}
    #|
    #|fn greet_string() -> Int {
    #|  Box::{ v: "x" }.greet()
    #|}
  expect_failure(bad, "no impl of method 'greet' for type 'Box__String'")
}

///|
test "generic impl rejects undetermined impl type parameters" {
  let source =
    #|struct Pair[T, U] {
    #|  mut first : T
    #|  mut second : U
    #|}
    #|
    #|trait Sized {
    #|  rank(self : Self) -> Int
    #|}
    #|
    #|impl[T, U] Sized for Pair[T, Int] with rank(self) {
    #|  1
    #|}
    #|
    #|fn f() -> Int {
    #|  Pair::{ first: 1, second: 2 }.rank()
    #|}
  expect_failure(source, "is not determined by the self type")
}

///|
test "generic impl rejects a bare self type with quantifiers" {
  let source =
    #|struct Box[T] {
    #|  mut v : T
    #|}
    #|
    #|trait Sized {
    #|  rank(self : Self) -> Int
    #|}
    #|
    #|impl[T] Sized for Box with rank(self) {
    #|  1
    #|}
  expect_failure(
    source, "generic impl 'rank' must give the impl type type arguments",
  )
}

///|
test "imported generic impl monomorphizes under the package prefix" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn rank_int() -> Int {
    #|  @testpkg.Box::{ v: 1 }.rank()
    #|}
    #|fn rank_string() -> Int {
    #|  @testpkg.Box::{ v: "x" }.rank()
    #|}
    #|fn rank_bool() -> Int {
    #|  @testpkg.Box::{ v: true }.rank()
    #|}
  let ir = generic_impl_import_ir(source)
  assert_has(
    ir, "define i32 @impl_testpkg__Sized_testpkg__Box__Int_rank(ptr %self)",
  )
  assert_has(
    ir, "define i32 @impl_testpkg__Sized_testpkg__Box__String_rank(ptr %self)",
  )
  assert_has(
    ir, "define i32 @impl_testpkg__Sized_testpkg__Box__Bool_rank(ptr %self)",
  )
}

///|
test "main package writes a generic impl for an imported generic type" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|trait Described {
    #|  describe(self : Self) -> Int
    #|}
    #|
    #|impl[T] Described for @testpkg.Box[T] with describe(self) {
    #|  7
    #|}
    #|
    #|fn describe_int() -> Int {
    #|  @testpkg.Box::{ v: 3 }.describe()
    #|}
    #|
    #|fn describe_string() -> Int {
    #|  @testpkg.Box::{ v: "x" }.describe()
    #|}
  let ir = generic_impl_import_ir(source)
  assert_has(
    ir, "define i32 @impl_Described_testpkg__Box__Int_describe(ptr %self)",
  )
  assert_has(
    ir, "define i32 @impl_Described_testpkg__Box__String_describe(ptr %self)",
  )
}

///|
test "generic impl of an imported generic enum" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|trait Tagger {
    #|  tag(self : Self) -> Int
    #|}
    #|
    #|impl[T] Tagger for @testpkg.Wrapper[T] with tag(self) {
    #|  3
    #|}
    #|
    #|fn tag_int() -> Int {
    #|  @testpkg.Wrapper::Wrap(1).tag()
    #|}
    #|
    #|fn tag_string() -> Int {
    #|  @testpkg.Wrapper::Wrap("x").tag()
    #|}
  let ir = generic_impl_import_ir(source)
  assert_has(ir, "define i32 @impl_Tagger_testpkg__Wrapper__Int_tag(ptr %self)")
  assert_has(
    ir, "define i32 @impl_Tagger_testpkg__Wrapper__String_tag(ptr %self)",
  )
  assert_has(ir, "call i32 @impl_Tagger_testpkg__Wrapper__Int_tag(ptr %0)")
  assert_has(ir, "call i32 @impl_Tagger_testpkg__Wrapper__String_tag(ptr %0)")
}
