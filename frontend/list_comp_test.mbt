///|
/// White-box tests for list comprehensions (`[for …]`), added in
/// the builtin gate-1 round: no-guard, Bool-guard, `is`-pattern
/// guard, dual binders, ArrayView sources, and the rejected forms
/// (iterator `|for …|`, C-style `for`, init/continue blocks).
/// Comprehensions desugar at typecheck into a `let mut` accumulator
/// plus a `TEForEachArray` loop, so the tests assert on the lowered
/// IR block names and on `mb_array_push_*` calls.

///|
test "list comprehension without guard lowers to a push loop" {
  let source =
    #|fn doubled(xs : Array[Int]) -> Array[Int] {
    #|  [ for x in xs => x * 2 ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_cond")
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "for_each_array_merge")
  assert_has(ir, "mb_array_push_int")
}

///|
test "list comprehension with a discarded loop variable builds a constant array" {
  let source =
    #|fn sixteen() -> Array[Int32] {
    #|  [ for _ in 0..<16 => 7 ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_cond")
  assert_has(ir, "mb_array_push_int")
}

///|
test "list comprehension with Bool guard lowers to a guarded push" {
  let source =
    #|fn evens(xs : Array[Int]) -> Array[Int] {
    #|  [ for x in xs if x % 2 == 0 => x ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "mb_array_push_int")
  // The guard is an `if` inside the loop body, so the body block
  // branches on the guard before pushing.
  assert_has(ir, "br i1")
}

///|
test "list comprehension with is-pattern guard lowers to a match" {
  let source =
    #|fn unwrapped(xs : Array[Option[Int]]) -> Array[Int] {
    #|  [ for x in xs if x is Some(y) => y ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "match_test")
  assert_has(ir, "match_case")
  assert_has(ir, "mb_array_push_int")
}

///|
test "list comprehension with dual binders uses index and element" {
  let source =
    #|fn weighted(xs : Array[Int]) -> Array[Int] {
    #|  [ for i, x in xs if i > 0 => x + i ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "load i32, ptr %for_idx_")
  assert_has(ir, "mb_array_push_int")
}

///|
test "list comprehension over an ArrayView source walks the view" {
  let source =
    #|fn view_evens(xs : Array[Int]) -> Array[Int] {
    #|  let v = xs[1:4]
    #|  [ for x in v if x % 2 == 0 => x ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_cond")
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "mb_array_push_int")
}

///|
test "list comprehension guard may call a closure" {
  let source =
    #|fn keep(xs : Array[Int], f : (Int) -> Bool) -> Array[Int] {
    #|  [ for v in xs if f(v) => v ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "mb_array_push_int")
}

///|
test "list comprehension over a String yields Char elements" {
  let source =
    #|fn firsts(s : String) -> Array[Char] {
    #|  [ for c in s => c ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_body")
  assert_has(ir, "mb_array_push_int")
}

///|
test "list comprehension with is-pattern guard binds nested patterns" {
  let source =
    #|fn pairs(xs : Array[Option[(Int, Int)]]) -> Array[Int] {
    #|  [ for x in xs if x is Some((a, b)) => a + b ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "match_test")
  assert_has(ir, "mb_array_push_int")
}

///|
test "C-style list comprehension lowers to a push loop" {
  let source =
    #|fn halving(n : Int) -> Array[Int] {
    #|  [ for k = n / 2; k > 0; k = k / 2 => k ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_cond")
  assert_has(ir, "for_body")
  assert_has(ir, "for_merge")
  assert_has(ir, "mb_array_push_int")
}

///|
test "C-style list comprehension with Bool guard and steps lowers guarded push" {
  let source =
    #|fn squares(n : Int) -> Array[Int] {
    #|  [ for i = 0; i < n; i = i + 1 if i % 2 == 0 => i * i ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_cond")
  assert_has(ir, "for_body")
  assert_has(ir, "mb_array_push_int")
  assert_has(ir, "br i1")
}

///|
test "C-style list comprehension with is-pattern guard lowers to a match" {
  let source =
    #|fn from_opt(n : Int) -> Array[Int] {
    #|  [ for i = 0; i < n; i = i + 1 if Some(i * 10) is Some(y) => y + 1 ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_body")
  assert_has(ir, "match_test")
  assert_has(ir, "mb_array_push_int")
}

///|
test "C-style list comprehension with multiple binders updates each step" {
  let source =
    #|fn chained() -> Array[Int] {
    #|  [ for i = 1, j = 0; i < 4; i = i + 1, j = j + 1 => i * 10 + j ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_cond")
  assert_has(ir, "mb_array_push_int")
}

///|
test "C-style list comprehension step type mismatch is rejected" {
  let source =
    #|fn f() -> Array[Int] {
    #|  [ for i = 0; i < 3; i = 1.0 => i ]
    #|}
  expect_failure(source, "step value for 'i'")
}

///|
test "C-style list comprehension init may see earlier binders" {
  let source =
    #|fn f(n : Int) -> Array[Int] {
    #|  [ for i = 0, j = i + n; i < 2; i = i + 1, j = j => j ]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "mb_array_push_int")
}

///|
test "list comprehension with init block is rejected" {
  let source =
    #|fn f(xs : Array[Int]) -> Array[Int] {
    #|  [ for x in xs; count = 0; count = count + 1 => x ]
    #|}
  expect_failure(source, "init or continue blocks")
}

///|
test "list comprehension with non-Bool guard is rejected" {
  let source =
    #|fn f(xs : Array[Int]) -> Array[Int] {
    #|  [ for x in xs if x => x ]
    #|}
  expect_failure(source, "list comprehension guard")
}

///|
test "list comprehension with non-iterable source is rejected" {
  let source =
    #|fn f(n : Int) -> Array[Int] {
    #|  [ for x in n => x ]
    #|}
  expect_failure(source, "list comprehension iterable must be")
}

///|
test "list comprehension over an Iter source is rejected for dual binders" {
  let source =
    #|fn f(xs : Array[Int]) -> Array[Int] {
    #|  [ for i, x in xs.iter() => x ]
    #|}
  expect_failure(
    source, "list comprehension over an Iter supports only a single",
  )
}
