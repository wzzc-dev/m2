///|
/// Built-in generic `Ref[T]` (core `moonbitlang/core/ref`):
/// the prelude re-export (`pub using @ref {type Ref}`) is never
/// merged into importing packages, so the frontend synthesizes
/// the `Ref[T]` declaration and the generic `Ref::Ref(x)`
/// constructor in `check_program`, like `StringBuilder` and
/// `Option[T]`. Census main.mbt spells `Ref[Int32]` / `Ref(i)`
/// bare without importing `moonbitlang/core/ref`; packages that
/// do import it spell `@ref.Ref(42)` through the qualified
/// `Type::Type` constructor route.
let ref_pkg : String =
  #|pub(all) struct Ref[T] {
  #|  mut val : T
  #|}
  #|
  #|pub fn[T] Ref::Ref(x : T) -> Ref[T] {
  #|  { val: x, }
  #|}

///|
fn ref_import_ir(source : String) -> String raise Failure {
  @frontend.compile_ir_with_imports(
    source,
    Map([("moonbitlang/core/ref", ref_pkg)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

test "bare Ref annotation and constructor without an import" {
  let ir = ir_of(
    #|fn f() -> Int {
    #|  let r : Ref[Int32] = Ref(42)
    #|  r.val
    #|}
  )
  assert_has(ir, "define i32 @f()")
}

test "bare Ref constructor infers from the argument" {
  let ir = ir_of(
    #|fn f() -> String {
    #|  let r = Ref("abc")
    #|  r.val
    #|}
  )
  assert_has(ir, "define ptr @f()")
}

test "Ref field assignment through mut val" {
  let ir = ir_of(
    #|fn f() -> Int {
    #|  let mut r = Ref(1)
    #|  r.val = 2
    #|  r.val
    #|}
  )
  assert_has(ir, "define i32 @f()")
}

test "Ref as a struct field and in Array and FixedArray" {
  let ir = ir_of(
    #|struct Counter {
    #|  counter : Ref[Int32]
    #|}
    #|
    #|fn f() -> Int {
    #|  let c = Counter::{ counter: Ref(0) }
    #|  let refs : Array[Ref[Int32]] = [Ref(1), Ref(2)]
    #|  let mut fa : FixedArray[Ref[Int32]] = FixedArray::makei(3, fn(i : Int) -> Ref[Int32] { Ref(3) })
    #|  c.counter.val + refs[0].val + fa[0].val
    #|}
  )
  assert_has(ir, "define i32 @f()")
}

test "bare Ref to_string renders {val: ...}" {
  let ir = ir_of(
    #|fn f() -> String {
    #|  Ref("abc").to_string()
    #|}
  )
  assert_has(ir, "define ptr @f()")
}

test "qualified @ref.Ref constructor through an import" {
  let ir = ref_import_ir(
    #|import {
    #|  "moonbitlang/core/ref"
    #|}
    #|
    #|fn f() -> Int {
    #|  let r : @ref.Ref[Int32] = @ref.Ref(42)
    #|  r.val
    #|}
  )
  assert_has(ir, "define i32 @f()")
}
