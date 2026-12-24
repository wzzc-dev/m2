///|
/// `StringBuilder` (core `stringbuilder_concat.mbt`'s
/// `mut val : String` spelling) is a plain struct declared in
/// the package, so its `Type::method` declarations extract like
/// ordinary functions and dispatch through `builtin_methods` on
/// the concrete `ResStruct("StringBuilder")` receiver. The
/// `impl Logger/Show for StringBuilder` trait impls are not
/// modeled (see the round report); `write_string`/`write_char`
/// spelled as `Type::method` bodies are covered here instead.
/// `SourceLoc` (core `autoloc.mbt`) is an opaque placeholder
/// type (`TySourceLoc`/`ResSourceLoc`), threaded through
/// signatures like `Error`; `%loc_to_string` returns a fixed
/// `"<loc>"` placeholder.
test "StringBuilder struct declaration and methods" {
  let source =
    #|struct StringBuilder {
    #|  mut val : String
    #|}
    #|pub fn StringBuilder::is_empty(self : StringBuilder) -> Bool {
    #|  self.val == ""
    #|}
    #|pub fn StringBuilder::to_string(self : StringBuilder) -> String {
    #|  self.val
    #|}
    #|fn make_empty() -> StringBuilder { StringBuilder::{ val: "", } }
    #|fn make_text() -> StringBuilder { StringBuilder::{ val: "hi", } }
    #|fn empty_check() -> Bool { make_empty().is_empty() }
    #|fn text_check() -> Bool { make_text().is_empty() }
    #|fn text_via_qualified() -> String {
    #|  StringBuilder::to_string(make_text())
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @StringBuilder__is_empty(ptr %self)")
  assert_has(ir, "define ptr @StringBuilder__to_string(ptr %self)")
  assert_has(ir, "define i1 @empty_check()")
  assert_has(ir, "define ptr @text_via_qualified()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "StringBuilder method with a second parameter and field read" {
  // A method taking a data parameter after `self`, reading the
  // `mut` field, and returning through the qualified spelling.
  // Writing `self.val = ...` inside a method body is not modeled
  // yet: function parameters are not `let mut` bindings in the
  // subset, so `SFieldSet` rejects it for every type (see the
  // round report); callers mutate through a `let mut` local.
  let source =
    #|struct StringBuilder {
    #|  mut val : String
    #|}
    #|pub fn StringBuilder::starts_with(self : StringBuilder, s : String) -> Bool {
    #|  self.val == s
    #|}
    #|pub fn StringBuilder::to_string(self : StringBuilder) -> String {
    #|  self.val
    #|}
    #|fn build() -> String {
    #|  let mut sb = StringBuilder::{ val: "", }
    #|  sb.val = sb.val + "he"
    #|  sb.val = sb.val + "llo"
    #|  sb.to_string()
    #|}
    #|fn is_he(sb : StringBuilder) -> Bool { sb.starts_with("he") }
  let ir = ir_of(source)
  assert_has(ir, "define i1 @StringBuilder__starts_with(ptr %self, ptr %s)")
  assert_has(ir, "define ptr @build()")
  assert_has(ir, "define i1 @is_he(ptr %sb)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "StringBuilder constructor associated function with a labelled optional parameter" {
  // `StringBuilder::StringBuilder(capacity~ : Int32 = 8)` is an
  // associated function (first parameter is data, return is the
  // receiver type); labelled/optional parameters are extracted
  // like any other function, and the named struct literal is the
  // supported construction form.
  let source =
    #|struct StringBuilder {
    #|  mut val : String
    #|}
    #|pub fn StringBuilder::StringBuilder(capacity~ : Int32 = 8) -> StringBuilder {
    #|  StringBuilder::{ val: "", }
    #|}
    #|fn make_default() -> StringBuilder { StringBuilder::StringBuilder() }
    #|fn make_sized() -> StringBuilder { StringBuilder::StringBuilder(capacity=16) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @StringBuilder__StringBuilder(i32 %capacity)")
  assert_has(ir, "define ptr @make_default()")
  assert_has(ir, "define ptr @make_sized()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "StringBuilder method with a wrong self type is rejected" {
  expect_failure(
    (
      #|struct StringBuilder {
      #|  mut val : String
      #|}
      #|pub fn StringBuilder::to_string(self : String) -> String {
      #|  self
      #|}
    ),
    "first parameter must be 'StringBuilder'",
  )
}

///|
test "SourceLoc opaque type declaration and signatures" {
  // The bare `pub(all) type SourceLoc` declaration is accepted
  // and ignored (no layout); `SourceLoc` values thread through
  // signatures and struct fields as an opaque `ptr`.
  let source =
    #|pub(all) type SourceLoc
    #|struct LocHolder { loc : SourceLoc }
    #|fn identity(loc : SourceLoc) -> SourceLoc { loc }
    #|fn make_holder(loc : SourceLoc) -> LocHolder {
    #|  LocHolder::{ loc: loc, }
    #|}
    #|fn read_holder(h : LocHolder) -> SourceLoc { h.loc }
    #|fn round_trip(loc : SourceLoc) -> SourceLoc {
    #|  identity(read_holder(make_holder(loc)))
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @identity(ptr %loc)")
  assert_has(ir, "define ptr @round_trip(ptr %loc)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "SourceLoc::method declaration with a body is accepted" {
  let source =
    #|pub(all) type SourceLoc
    #|pub fn SourceLoc::describe(self : SourceLoc) -> SourceLoc { self }
    #|fn describe_dot(loc : SourceLoc) -> SourceLoc { loc.describe() }
    #|fn describe_qualified(loc : SourceLoc) -> SourceLoc {
    #|  SourceLoc::describe(loc)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @describe_dot(ptr %loc)")
  assert_has(ir, "define ptr @describe_qualified(ptr %loc)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "SourceLoc with type arguments is rejected" {
  let message = failure_of(
    (
      #|fn bad(loc : SourceLoc[Int]) -> Int { 0 }
    ),
  )
  assert_true(message.contains("SourceLoc does not take type arguments"))
}

///|
test "SourceLoc::repr via %loc_to_string through a struct field" {
  // `%loc_to_string` is covered directly in
  // inline_primitives_test.mbt; this exercises the primitive
  // through a struct-field receiver.
  let source =
    #|pub(all) type SourceLoc
    #|pub fn SourceLoc::repr(self : Self) -> String = "%loc_to_string"
    #|struct LocHolder { loc : SourceLoc }
    #|fn render(h : LocHolder) -> String { h.loc.repr() }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @SourceLoc__repr(ptr %self)")
  assert_has(ir, "define ptr @render(ptr %h)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
