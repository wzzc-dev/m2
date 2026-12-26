///|
test "enum construction and constructor-pattern match lower to tag dispatch" {
  let source =
    #|enum Shape {
    #|  Circle(Int)
    #|  Square(Int, Int)
    #|  Dot
    #|}
    #|fn shape_area(s : Shape) -> Int {
    #|  match s {
    #|    Circle(r) => r * r
    #|    Square(w, h) => w * h
    #|    Dot => 1
    #|  }
    #|}
    #|fn shape_make_circle() -> Int {
    #|  shape_area(Shape::Circle(3))
    #|}
    #|fn shape_make_square() -> Int {
    #|  shape_area(Square(2, 5))
    #|}
    #|fn shape_make_dot() -> Int {
    #|  shape_area(Dot)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @shape_area(ptr %s)")
  // Layout indices are word offsets into the flattened table:
  // Circle = 0, Square = 2, Dot = 4 (each entry is 2 words here,
  // no counted args).
  assert_has(ir, "call ptr @mb_regular_make_raw_tagged(i32 0, i32 0, i32 4)")
  assert_has(ir, "call ptr @mb_regular_make_raw_tagged(i32 2, i32 1, i32 8)")
  assert_has(ir, "call ptr @mb_regular_make_raw_tagged(i32 4, i32 2, i32 1)")
  // Tag is read from the header `meta` field (struct { i32, i32 }
  // field 1 after the -8 step back to the header).
  assert_has(ir, "getelementptr { i32, i32 }, ptr")
  assert_has(ir, "icmp eq i32")
  assert_has(ir, "call void @moonbit_decref(ptr")
  let riscv = riscv_of(source)
  assert_has(riscv, ".global shape_area")
  assert_has(riscv, "call mb_regular_make_raw_tagged")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _shape_area")
  assert_has(aarch64, "bl _mb_regular_make_raw_tagged")
}

///|
test "enum match supports wildcard and binding catch-alls" {
  let source =
    #|enum Color {
    #|  Red(Int)
    #|  Blue
    #|}
    #|fn color_name(c : Color) -> Int {
    #|  match c {
    #|    Red(v) => v
    #|    _ => -1
    #|  }
    #|}
    #|fn color_any(c : Color) -> Int {
    #|  match c {
    #|    other => 7
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @color_name(ptr %c)")
  assert_has(ir, "define i32 @color_any(ptr %c)")
}

///|
test "enum construction rejects unknown variants, arity and type errors" {
  let decl =
    #|enum Shape {
    #|  Circle(Int)
    #|  Dot
    #|}
  expect_failure(
    decl + "\nfn f() -> Int { let s = Triangle(1)\n  0 }",
    "unknown enum variant 'Triangle'",
  )
  expect_failure(
    decl + "\nfn f() -> Int { let s = Circle(1, 2)\n  0 }",
    "variant 'Circle' expects 1 argument(s), got 2",
  )
  expect_failure(
    decl + "\nfn f() -> Int { let s = Circle(true)\n  0 }",
    "argument 1 of variant 'Circle': expected Int, found Bool",
  )
  // String / Array / named-struct / function-typed arguments are
  // all supported; only a type that is none of the supported shapes
  // is rejected.
  expect_failure("enum E { A; A }", "duplicate variant name 'A'")
}

///|
test "enum match rejects non-exhaustive and duplicate patterns" {
  let decl =
    #|enum Shape {
    #|  Circle(Int)
    #|  Square(Int, Int)
    #|  Dot
    #|}
  expect_failure(
    decl + "\nfn f(s : Shape) -> Int { match s { Circle(r) => r\n  Dot => 0 } }",
    "non-exhaustive match on 'Shape': variant 'Square' is not covered",
  )
  expect_failure(
    decl +
    "\nfn f(s : Shape) -> Int { match s { Circle(r) => r\n  Circle(q) => q\n  Square(w, h) => w\n  Dot => 0 } }",
    "duplicate pattern for variant 'Circle' in match",
  )
  expect_failure(
    decl +
    "\nfn f(s : Shape) -> Int { match s { Circle(r, q) => r\n  _ => 0 } }",
    "variant 'Circle' expects 1 argument pattern(s), got 2",
  )
  // Literal patterns inside constructor patterns are supported
  // (see tuple_test.mbt); only a shape mismatch is rejected.
  expect_failure(
    decl +
    "\nfn f(s : Shape) -> Int { match s { Circle(true) => 1\n  _ => 0 } }",
    "boolean literal pattern cannot match a Int scrutinee",
  )
}

///|
test "enum variant with a function argument matches and calls the bound value" {
  let source =
    #|enum Op {
    #|  Apply((Int) -> Int)
    #|  NoOp
    #|}
    #|
    #|fn op_apply(op : Op) -> Int {
    #|  match op {
    #|    Apply(f) => f(7)
    #|    NoOp => -1
    #|  }
    #|}
    #|
    #|fn op_make() -> Int {
    #|  op_apply(Apply((x : Int) => x * 3))
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @op_apply(ptr %op)")
  assert_has(ir, "define i32 @op_make()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "labelled enum variant parameters reorder at construction and in patterns" {
  let decl =
    #|enum Pair {
    #|  Both(Int, first~ : Int, second~ : Int)
    #|  Only(Int, first~ : Int)
    #|  Plain(Int)
    #|}
  // Labelled arguments may appear in any order after the
  // positionals, and omitted labelled pattern arguments are
  // wildcards.
  let _ = ir_of(
    decl +
    "\nfn make() -> Pair { Both(1, second=3, first=2) }\nfn get(p : Pair) -> Int {\n  match p {\n    Both(n, first~) => n + first\n    Only(n, first~) => n + first\n    Plain(n) => n\n  }\n}",
  )
  // A labelled parameter must be supplied at construction.
  expect_failure(
    decl + "\nfn make() -> Pair { Both(1, first=2) }",
    "missing an argument for parameter 3",
  )
  // A pattern may omit a labelled parameter.
  let _ = ir_of(
    decl +
    "\nfn get(p : Pair) -> Int {\n  match p {\n    Both(n) => n\n    Only(n) => n\n    Plain(n) => n\n  }\n}",
  )
}
