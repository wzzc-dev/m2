///|
/// Tuples are counted heap objects (one payload slot per element),
/// lowered like structs: `mb_struct_make_raw` with a per-shape
/// layout id, dropped through generated `mb_drop_tuple_<key>`
/// helpers. These tests pin the construction, field access,
/// destructuring, nested pattern and guard lowering.
test "tuple construction, field access and tuple parameter" {
  let source =
    #|fn make_pair(x : Int, y : Int) -> (Int, Int) { (x, y) }
    #|fn sum_pair(p : (Int, Int)) -> Int { p.0 + p.1 }
    #|fn use() -> Int { sum_pair(make_pair(20, 22)) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @make_pair(i32 %x, i32 %y)")
  assert_has(ir, "define i32 @sum_pair(ptr %p)")
  assert_has(ir, "define i32 @use()")
  assert_has(ir, "call ptr @mb_struct_make_raw(i32")
  assert_has(ir, "define void @mb_drop_tuple_Tuple2_Int_Int(ptr %p)")
  assert_has(ir, "call void @mb_drop_tuple_Tuple2_Int_Int(ptr")
  assert_has(ir, "define void @mb_register_layouts()")
  let riscv = riscv_of(source)
  assert_has(riscv, ".global mb_drop_tuple_Tuple2_Int_Int")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _mb_drop_tuple_Tuple2_Int_Int")
}

///|
test "tuple destructuring with let pattern" {
  let source =
    #|fn destructure() -> Int {
    #|  let (a, b) = (40, 2)
    #|  a + b
    #|}
    #|fn nested_destructure() -> Int {
    #|  let (Some(x), y) = (Some(10), 5)
    #|  x + y
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @destructure()")
  assert_has(ir, "define i32 @nested_destructure()")
  assert_has(ir, "call void @mb_drop_tuple_Tuple2_Int_Int(ptr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "nested Option tuple pattern and guard fall-through" {
  let source =
    #|fn nested_option(x : Option[(Int, Int)]) -> Int {
    #|  match x {
    #|    Some((a, b)) if a > b => a * 10 + b
    #|    Some((a, b)) => b * 10 + a
    #|    None => -1
    #|  }
    #|}
    #|fn first() -> Int { nested_option(Some((3, 1))) }
    #|fn second() -> Int { nested_option(Some((1, 3))) }
    #|fn none_case() -> Int { nested_option(None) }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @nested_option(ptr %x)")
  assert_has(ir, "define void @mb_drop_Option__Tuple2_Int_Int(ptr %p)")
  assert_has(ir, "define void @mb_drop_tuple_Tuple2_Int_Int(ptr %p)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "guard branch selection across multiple cases" {
  let source =
    #|fn classify(x : Int) -> Int {
    #|  match x {
    #|    n if n < 0 => -1
    #|    n if n < 10 => 0
    #|    n if n < 100 => 1
    #|    _ => 2
    #|  }
    #|}
    #|fn neg() -> Int { classify(-5) }
    #|fn small() -> Int { classify(5) }
    #|fn mid() -> Int { classify(50) }
    #|fn big() -> Int { classify(500) }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @classify(i32 %x)")
  assert_has(ir, "match_guard_body_")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "array literal patterns with rest binding" {
  let source =
    #|fn head_and_rest(xs : Array[Int]) -> Int {
    #|  match xs {
    #|    [head, ..rest] => head * 100 + rest.length()
    #|    [] => -1
    #|    _ => -2
    #|  }
    #|}
    #|fn pair_only(xs : Array[Int]) -> Int {
    #|  match xs {
    #|    [a, b] => a + b
    #|    _ => -1
    #|  }
    #|}
    #|fn tail_match(xs : Array[Int]) -> Int {
    #|  match xs {
    #|    [.., last] => last
    #|    _ => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @head_and_rest(ptr %xs)")
  assert_has(ir, "define i32 @pair_only(ptr %xs)")
  assert_has(ir, "define i32 @tail_match(ptr %xs)")
  assert_has(ir, "rest_cond")
  assert_has(ir, "call ptr @mb_array_make_raw(i32")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "tuple in struct field and enum variant argument" {
  let source =
    #|struct PairHolder {
    #|  mut p : (Int, Bool)
    #|}
    #|enum Wrap {
    #|  Wrapped((Int, Int))
    #|  Empty
    #|}
    #|fn holder_sum(h : PairHolder) -> Int {
    #|  if h.p.1 { h.p.0 } else { -h.p.0 }
    #|}
    #|fn wrap_sum(w : Wrap) -> Int {
    #|  match w {
    #|    Wrapped((a, b)) => a + b
    #|    Empty => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @holder_sum(ptr %h)")
  assert_has(ir, "define i32 @wrap_sum(ptr %w)")
  assert_has(ir, "define void @mb_drop_PairHolder(ptr %p)")
  assert_has(ir, "define void @mb_drop_Wrap(ptr %p)")
  assert_has(ir, "define void @mb_drop_tuple_Tuple2_Int_Int(ptr %p)")
  assert_has(ir, "define void @mb_drop_tuple_Tuple2_Int_Bool(ptr %p)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "tuple of counted elements drops elements and array of tuples" {
  let source =
    #|fn string_tuple() -> Int {
    #|  let t = ("hello", 42)
    #|  t.0.length() + t.1
    #|}
    #|fn tuple_array() -> Int {
    #|  let pairs = [(1, 2), (3, 4)]
    #|  pairs[0].0 + pairs[1].1
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @mb_drop_tuple_Tuple2_String_Int(ptr %p)")
  assert_has(ir, "define void @mb_drop_array_tuple_Tuple2_Int_Int(ptr %p)")
  assert_has(ir, "call void @mb_drop_array_tuple_Tuple2_Int_Int(ptr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "tuple pattern errors" {
  expect_failure(
    "fn f(t : (Int, Bool)) -> Int { match t { (a, b, c) => 0\n  _ => 1 } }", "tuple pattern with 3 element(s) cannot match a (Int, Bool) scrutinee",
  )
  expect_failure(
    "fn f(t : (Int, Bool)) -> Int { t.2 }", "tuple field index 2 out of bounds for tuple of length 2",
  )
  expect_failure(
    "fn f(x : Int) -> Int { match x { (a, b) => 0\n  _ => 1 } }", "tuple pattern cannot match a Int scrutinee",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { match xs { [a, b] => 0 } }", "match on an Array must end with a wildcard '_' or binding catch-all pattern",
  )
}
