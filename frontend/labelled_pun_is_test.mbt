///|
/// `mut_view` family `LabelledPun` (`start~`/`end~`) extraction and
/// the standalone `expr is pat` desugar (builtin 第一轮-19). The
/// pun spelling binds by label name exactly like `Labelled`, and
/// `is` lowers to a two-case `match` yielding Bool (with bindings
/// visible in an `if` then-branch).
test "mut_view pun start~ lowers identically to start=" {
  let pun =
    #|fn pun_view() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let start = 1
    #|  let v = xs.mut_view(start~)
    #|  v.length()
    #|}
  let labelled =
    #|fn pun_view() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let start = 1
    #|  let v = xs.mut_view(start=start)
    #|  v.length()
    #|}
  if ir_of(pun) != ir_of(labelled) {
    fail("pun and labelled mut_view forms produced different IR")
  }
  assert_has(ir_of(pun), "@moonbit_layout_table_data")
  assert_has(ir_of(pun), "call ptr @mb_regular_make_raw(i32 ")
}

///|
test "mut_view pun start~ and end~ lowers identically to labelled form" {
  let pun =
    #|fn pun_view() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let start = 1
    #|  let end = 4
    #|  let v = xs.mut_view(start~, end~)
    #|  v.length()
    #|}
  let labelled =
    #|fn pun_view() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let start = 1
    #|  let end = 4
    #|  let v = xs.mut_view(start=start, end=end)
    #|  v.length()
    #|}
  if ir_of(pun) != ir_of(labelled) {
    fail("pun and labelled mut_view forms produced different IR")
  }
}

///|
test "mut_view pun mixes with labelled arguments" {
  let source =
    #|fn mixed_view() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let start = 1
    #|  let v = xs.mut_view(start~, end=4)
    #|  v.length()
    #|}
  assert_has(ir_of(source), "@moonbit_layout_table_data")
  assert_has(ir_of(source), "call ptr @mb_regular_make_raw(i32 ")
}

///|
test "exact_view and clamped_view accept start~ and end~ puns" {
  let exact =
    #|fn pun_exact() -> Int {
    #|  let mut xs = [1, 2, 3, 4]
    #|  let start = 1
    #|  let end = 3
    #|  let r = xs.exact_view(start~, end~)
    #|  r.length()
    #|}
  assert_has(ir_of(exact), "view_trap")
  let clamped =
    #|fn pun_clamped() -> Int {
    #|  let mut xs = [1, 2, 3, 4]
    #|  let start = 1
    #|  let end = 3
    #|  let r = xs.clamped_view(start~, end~)
    #|  r.length()
    #|}
  assert_has(ir_of(clamped), "array_clamped_lo")
}

///|
test "mut_view rejects unknown pun names" {
  let source =
    #|fn bad_pun() -> Int {
    #|  let mut xs = [1, 2, 3]
    #|  let bogus = 1
    #|  let v = xs.mut_view(bogus~)
    #|  v.length()
    #|}
  expect_failure(
    source, "only takes 'start~' and 'end?' arguments in the subset, got 'bogus~'",
  )
}

///|
test "mut_view rejects a duplicate pun bound by a labelled form" {
  let source =
    #|fn dup_pun() -> Int {
    #|  let mut xs = [1, 2, 3, 4, 5]
    #|  let start = 1
    #|  let v = xs.mut_view(start~, start=1)
    #|  v.length()
    #|}
  expect_failure(source, "duplicate 'start~' argument")
}

///|
test "expr is Some(o) lowers to a Bool match" {
  let source =
    #|fn is_some(x : Option[Int]) -> Bool { x is Some(o) }
  assert_has(ir_of(source), "match_case")
  assert_has(ir_of(source), "match_test")
}

///|
test "expr is None and expr is Some(_) lower to Bool matches" {
  let none_source =
    #|fn is_none(x : Option[Int]) -> Bool { x is None }
  assert_has(ir_of(none_source), "match_case")
  let some_source =
    #|fn is_some_wild(x : Option[Int]) -> Bool { x is Some(_) }
  assert_has(ir_of(some_source), "match_case")
}

///|
test "expr is _ and expr is a binding fold to constant true" {
  let wild =
    #|fn is_any(x : Option[Int]) -> Bool { x is _ }
  assert_has(ir_of(wild), "ret i1 true")
  let binding =
    #|fn is_bind(x : Option[Int]) -> Bool { x is y }
  assert_has(ir_of(binding), "ret i1 true")
}

///|
test "is condition in if binds the pattern name in the then branch" {
  let source =
    #|fn unwrap_or(x : Option[Int]) -> Int {
    #|  if x is Some(o) { o } else { 0 }
    #|}
  assert_has(ir_of(source), "match_case")
  // The binding must not leak into the else branch.
  let leaked =
    #|fn leak(x : Option[Int]) -> Int {
    #|  if x is Some(o) { 1 } else { o }
    #|}
  expect_failure(leaked, "unknown variable 'o'")
}

///|
test "is condition without else yields Unit on the wildcard case" {
  let source =
    #|fn check(x : Option[Int]) -> Unit {
    #|  if x is Some(_) { }
    #|}
  assert_has(ir_of(source), "match_case")
  let wild_no_else =
    #|fn check_any(x : Option[Int]) -> Unit {
    #|  if x is _ { }
    #|}
  assert_has(ir_of(wild_no_else), "ret void")
}

///|
test "is with an enum constructor pattern lowers to a match" {
  let source =
    #|enum Shape {
    #|  Circle(Int)
    #|  Point
    #|}
    #|fn is_circle(s : Shape) -> Bool { s is Circle(r) }
  assert_has(ir_of(source), "match_case")
}

///|
test "is nested in let and if conditions" {
  let source =
    #|fn nested(x : Option[Int]) -> Int {
    #|  let b = x is Some(o)
    #|  if b { 1 } else { 0 }
    #|}
  assert_has(ir_of(source), "match_case")
  let in_if =
    #|fn nested_if(x : Option[Int], flag : Bool) -> Int {
    #|  if x is Some(_) && flag { 1 } else { 0 }
    #|}
  assert_has(ir_of(in_if), "match_case")
}
