///|
test "dep impl for a builtin self type merges when the trait is merged" {
  let debug_src =
    #|pub trait Debug {
    #|  fn to_repr(Self) -> Repr
    #|}
    #|pub enum Repr {
    #|  Integer(String)
    #|}
    #|pub impl Debug for Int32 with fn to_repr(self) {
    #|  Integer(self.to_string())
    #|}
    #|pub fn[T : Debug] Repr::Repr(value : T) -> Repr {
    #|  Debug::to_repr(value)
    #|}
  let quick_src =
    #|import { "moonbitlang/core/debug" }
    #|pub fn describe(n : Int32) -> @debug.Repr {
    #|  Repr(n)
    #|}
  let main =
    #|import { "moonbitlang/core/quickcheck" @quick }
    #|fn f() -> Int {
    #|  let _ = @quick.describe(1)
    #|  1
    #|}
  let _ = @frontend.compile_ir_with_imports(
    main,
    Map([
      ("moonbitlang/core/quickcheck", quick_src),
      ("moonbitlang/core/debug", debug_src),
    ]),
  )
}
