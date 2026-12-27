///|
/// `..if cond { xs }` (no else) spreads `xs` when the condition
/// holds and nothing otherwise: the missing else branch is the
/// empty array, not the `Unit` an ordinary `if` defaults to. The
/// `Is` form binds the pattern in the then branch only.
test "if-spread with is-pattern and plain condition" {
  let source =
    #|fn build(context : String?, show : Bool) -> Array[Int] {
    #|  [
    #|    1,
    #|    ..if context is Some(text) {
    #|      [2]
    #|    },
    #|    ..if show {
    #|      [3]
    #|    } else {
    #|      []
    #|    },
    #|  ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @build(ptr %context, i1 %show)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
/// An `..if` with an explicit else keeps its else branch.
test "if-spread with explicit else keeps the else branch" {
  let source =
    #|fn pick(flag : Bool) -> Array[Int] {
    #|  [..if flag { [1] } else { [2] }]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @pick(i1 %flag)")
  let _ = riscv_of(source)
}

///|
test "if-spread with is-pattern against a labelled tuple array" {
  let source =
    #|fn build(context : String?) -> Array[(Int?, String)] {
    #|  [
    #|    (Some(1), "a"),
    #|    ..if context is Some(text) {
    #|      [(Some(2), text)]
    #|    },
    #|  ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @build(ptr %context)")
  let _ = riscv_of(source)
}

///|
/// A `Repr::ctor`-shaped call: the array argument mixes plain
/// tuple elements, an `is`-spread and a condition-spread whose
/// branches carry `Enum(text, [])`. The empty inner array gets
/// its element type from the variant declaration.
test "if-spread inside a labelled tuple argument with nested enum" {
  let source =
    #|enum Repr {
    #|  Enum(String, Array[(String?, Repr)])
    #|}
    #|fn ctor(name : String, args : Array[(String?, Repr)]) -> Repr {
    #|  Enum(name, args)
    #|}
    #|fn build(context : String?, observations : Array[Int]) -> Repr {
    #|  ctor(
    #|    "Raised",
    #|    [
    #|      (Some("counterexample"), Enum("x", [])),
    #|      ..if context is Some(text) {
    #|        [(Some("context"), Enum(text, []))]
    #|      },
    #|      ..if !observations.is_empty() {
    #|        [(Some("observations"), Enum("y", []))]
    #|      },
    #|    ],
    #|  )
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @build(ptr %context, ptr %observations)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
