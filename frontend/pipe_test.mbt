///|
/// Pipeline `|>` desugaring (builtin 第一轮-15 / A3): `x |> f(a)`
/// becomes `f(x, a)` and `x |> f` becomes `f(x)`, handled in the
/// extract layer by synthesizing the equivalent call AST. The
/// corpus shapes are bare identifiers (`x |> ignore`,
/// `array |> unsafe_to_bytes`) and bare enum constructors
/// (`... |> Ok`); the tests below cover those plus the
/// multi-argument, chained and `_.method` forms.
test "pipe: bare function name becomes a one-argument call" {
  let source =
    #|fn inc(x : Int) -> Int { x + 1 }
    #|fn via_pipe(x : Int) -> Int { x |> inc }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @via_pipe(i32 %x)")
  assert_has(ir, "call i32 @inc(i32 %x)")
}

///|
test "pipe: call arguments follow the piped value" {
  let source =
    #|fn add(a : Int, b : Int) -> Int { a + b }
    #|fn via_pipe(x : Int) -> Int { x |> add(10) }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @via_pipe(i32 %x)")
  assert_has(ir, "call i32 @add(i32 %x, i32 10)")
}

///|
test "pipe: multiple arguments follow the piped value" {
  let source =
    #|fn combine(a : Int, b : Int, c : Int) -> Int { a + b + c }
    #|fn via_pipe(x : Int) -> Int { x |> combine(10, 100) }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @via_pipe(i32 %x)")
  assert_has(ir, "call i32 @combine(i32 %x, i32 10, i32 100)")
}

///|
test "pipe: chains desugar left to right" {
  let source =
    #|fn inc(x : Int) -> Int { x + 1 }
    #|fn double(x : Int) -> Int { x * 2 }
    #|fn via_pipe(x : Int) -> Int { x |> inc |> double }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @via_pipe(i32 %x)")
  assert_has(ir, "call i32 @inc(i32 %x)")
  assert_has(ir, "call i32 @double(i32 %")
}

///|
test "pipe: chain with a call stage" {
  let source =
    #|fn inc(x : Int) -> Int { x + 1 }
    #|fn add(a : Int, b : Int) -> Int { a + b }
    #|fn via_pipe(x : Int) -> Int { x |> inc |> add(41) }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @via_pipe(i32 %x)")
  assert_has(ir, "call i32 @inc(i32 %x)")
  assert_has(ir, "call i32 @add(i32 %")
}

///|
test "pipe: bare enum constructor" {
  let source =
    #|fn via_pipe(x : Int) -> Option[Int] { x |> Some }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @via_pipe(i32 %x)")
}

///|
test "pipe: constructor call takes the piped value first" {
  let source =
    #|fn pair(x : Int, y : Int) -> (Int, Int) { (x, y) }
    #|fn via_pipe(x : Int) -> Option[(Int, Int)] { x |> pair(7) |> Some }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @via_pipe(i32 %x)")
  assert_has(ir, "call ptr @pair(i32 %x, i32 7)")
}

///|
test "pipe: _.method becomes a method call on the piped value" {
  // `Int::abs` is a `Type::method` declaration, not a dot method;
  // the `_.method` form needs a declared builtin-receiver method,
  // e.g. `Int32::next_power_of_two` (see builtin_methods_test.mbt).
  let source =
    #|pub fn Int32::next_power_of_two(self : Int32) -> Int32 {
    #|  if self <= 1 {
    #|    1
    #|  } else if self <= 2 {
    #|    2
    #|  } else {
    #|    4
    #|  }
    #|}
    #|fn via_pipe(x : Int) -> Int { x |> _.next_power_of_two() }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @via_pipe(i32 %x)")
  assert_has(ir, "call i32 @Int32__next_power_of_two(i32 %x)")
}

///|
test "pipe: _.method with arguments" {
  let source =
    #|fn via_pipe(x : String) -> Int { x |> _.length() }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @via_pipe(ptr %x)")
}

///|
test "pipe: discarding a value through a bare function" {
  let source =
    #|fn sink(x : Int) -> Unit { () }
    #|fn via_pipe(x : Int) -> Unit { x |> sink }
  let ir = ir_of(source)
  assert_has(ir, "define void @via_pipe(i32 %x)")
  assert_has(ir, "call void @sink(i32 %x)")
}

///|
test "pipe: nested in a larger expression" {
  let source =
    #|fn inc(x : Int) -> Int { x + 1 }
    #|fn via_pipe(x : Int) -> Int { (x |> inc) * 3 + 1 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @via_pipe(i32 %x)")
  assert_has(ir, "call i32 @inc(i32 %x)")
  assert_has(ir, "mul i32")
}
