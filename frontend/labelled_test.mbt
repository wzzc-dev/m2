///|
test "labelled arguments match by name, out of declaration order" {
  let source =
    #|fn add_pair(a~ : Int, b~ : Int) -> Int {
    #|  a + b
    #|}
    #|fn caller() -> Int {
    #|  add_pair(b=3, a=4)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @caller()")
  assert_has(ir, "call i32 @add_pair(i32 4, i32 3)")
}

///|
test "labelled arguments accept puns and mix with positional arguments" {
  let source =
    #|fn mix(head : Int, tail~ : Int, flag~ : Bool) -> Int {
    #|  let bonus = if flag { 1 } else { 0 }
    #|  head + tail + bonus
    #|}
    #|fn caller() -> Int {
    #|  let tail = 2
    #|  let flag = true
    #|  mix(10, tail~, flag~)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @caller()")
  assert_has(ir, "call i32 @mix(i32 10, i32 2, i1 true)")
}

///|
test "optional parameter defaults fill omitted arguments" {
  let source =
    #|fn scaled(x : Int, k~ : Int = 2) -> Int {
    #|  x * k
    #|}
    #|fn caller() -> Int {
    #|  scaled(21)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @caller()")
  assert_has(ir, "call i32 @scaled(i32 21, i32 2)")
}

///|
test "optional parameter accepts an explicit value by name" {
  let source =
    #|fn scaled(x : Int, k~ : Int = 2) -> Int {
    #|  x * k
    #|}
    #|fn caller() -> Int {
    #|  scaled(21, k=3)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @caller()")
  assert_has(ir, "call i32 @scaled(i32 21, i32 3)")
}

///|
test "question-optional parameter wraps a value and omits to None" {
  let source =
    #|fn maybe_add(x : Int, extra? : Int) -> Int {
    #|  match extra {
    #|    Some(v) => x + v
    #|    None => x
    #|  }
    #|}
    #|fn caller() -> Int {
    #|  maybe_add(1) + maybe_add(1, extra=2)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @caller()")
  assert_has(ir, "call i32 @maybe_add(")
}

///|
test "question-optional parameter accepts an Option value with the ? form" {
  let source =
    #|fn maybe_add(x : Int, extra? : Int) -> Int {
    #|  match extra {
    #|    Some(v) => x + v
    #|    None => x
    #|  }
    #|}
    #|fn caller() -> Int {
    #|  maybe_add(1, extra?=Some(2))
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @caller()")
  assert_has(ir, "call i32 @maybe_add(")
}

///|
test "optional parameter with a question-optional sibling omits both" {
  let source =
    #|fn view(x : Int, start~ : Int = 0, end? : Int) -> Int {
    #|  match end {
    #|    Some(v) => x + start + v
    #|    None => x + start
    #|  }
    #|}
    #|fn caller() -> Int {
    #|  view(1)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @caller()")
  assert_has(ir, "call i32 @view(i32 1, i32 0,")
}

///|
test "unknown labelled argument is rejected" {
  expect_failure(
    (
      #|fn f(a~ : Int) -> Int { a }
      #|fn caller() -> Int { f(b=1) }
    ),
    "has no parameter with label 'b~'",
  )
}

///|
test "missing required labelled argument is rejected" {
  expect_failure(
    (
      #|fn f(a~ : Int, b~ : Int) -> Int { a + b }
      #|fn caller() -> Int { f(a=1) }
    ),
    "missing required labelled argument 'b~'",
  )
}
