///|
test "probe dep calling qualified Repr::ctor" {
  let debug_src =
    #|pub enum Repr {
    #|  Integer(String)
    #|  Enum(String, Array[Repr])
    #|  EnumLabeledArg(String, Repr)
    #|}
    #|pub fn Repr::ctor(name : String, args : Array[(String?, Repr)]) -> Repr {
    #|  Enum(
    #|    name,
    #|    args.map((pair : (String?, Repr)) => match pair.0 {
    #|      Some(label) => EnumLabeledArg(label, pair.1)
    #|      None => pair.1
    #|    }),
    #|  )
    #|}
  let quick_src =
    #|import { "moonbitlang/core/debug" }
    #|pub fn mk(n : String) -> @debug.Repr {
    #|  @debug.Repr::ctor(n, [])
    #|}
  let main =
    #|import { "moonbitlang/core/quickcheck" @quick }
    #|fn f() -> Int {
    #|  let r = @quick.mk("x")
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
