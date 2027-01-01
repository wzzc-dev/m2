///|
test "parse_array shape, push of a let-bound match value" {
  let source =
    #|enum Json {
    #|  JInt(Int)
    #|  JArray(Array[Json])
    #|}
    #|fn next_value() -> Json? {
    #|  Some(JInt(7))
    #|}
    #|fn parse_array() -> Json {
    #|  let vec = []
    #|  for ;; {
    #|    let value = match next_value() {
    #|      Some(value) => value
    #|      None => return Json::JArray(vec)
    #|    }
    #|    vec.push(value)
    #|    break Json::JArray(vec)
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @parse_array()")
  assert_has(ir, "mb_array_push_ref")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "let xs = [1, 2] then xs.push(3) still requires let mut" {
  let bad =
    #|fn bad_push() -> Int {
    #|  let xs = [1, 2]
    #|  xs.push(3)
    #|  xs.length()
    #|}
  expect_failure(bad, "must be a 'let mut' variable")
}

///|
test "literal push to let xs = []" {
  let source =
    #|fn collect() -> Array[Int32] {
    #|  let xs = []
    #|  xs.push(42)
    #|  xs.push(7)
    #|  xs
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @collect()")
  assert_has(ir, "mb_array_push")
}

///|
test "mismatched push argument is rejected" {
  let bad =
    #|fn bad() -> Unit {
    #|  let xs = []
    #|  xs.push(1)
    #|  xs.push("nope")
    #|}
  expect_failure(bad, "argument of '.push'")
}

///|
test "empty literal with no later push still errors" {
  let bad =
    #|fn bad() -> Unit {
    #|  let xs = []
    #|  let _ = xs.length()
    #|}
  expect_failure(bad, "empty array literal has no element type")
}

///|
test "let mut xs = [] with later push" {
  let source =
    #|fn collect_mut() -> Array[String] {
    #|  let mut xs = []
    #|  xs.push("a")
    #|  xs
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @collect_mut()")
}

///|
test "parameter push still requires let mut" {
  let bad =
    #|fn f(xs : Array[Int]) -> Int {
    #|  xs.push(1)
    #|  0
    #|}
  expect_failure(bad, "must be a 'let mut' variable")
}

///|
test "Tree::iter shape, pattern-bound tuple push inside a closure" {
  let source =
    #|enum Tree {
    #|  Leaf
    #|  Node(Tree, Int32, Tree)
    #|}
    #|fn walk(head : Tree) -> Array[(Int32, Tree)] {
    #|  let parents = []
    #|  let next = Iter(fn() {
    #|    match head {
    #|      Node(l, x, r) => {
    #|        parents.push((x, r))
    #|        Some(l)
    #|      }
    #|      Leaf => None
    #|    }
    #|  })
    #|  parents
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @walk(ptr")
}

///|
test "push of a pattern-bound value inside for ;;" {
  let source =
    #|fn collect_pairs() -> Array[(Int, Int)] {
    #|  let xs = []
    #|  for ;; {
    #|    match Some((1, 2)) {
    #|      Some(pair) => {
    #|        xs.push(pair)
    #|        break xs
    #|      }
    #|      None => break xs
    #|    }
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @collect_pairs()")
}
