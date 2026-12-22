///|
/// `Option[T]` is a built-in generic enum (`Some(T)` / `None`)
/// monomorphized like any user generic enum: one concrete instance
/// per distinct type argument (`Option__Int`, `Option__String`,
/// `Option__Array__Int`, ...), materialized only when used.
test "Option[Int] parameter and Some/None match" {
  let source =
    #|fn unwrap_or(x : Option[Int], fallback : Int) -> Int {
    #|  match x {
    #|    Some(v) => v
    #|    None => fallback
    #|  }
    #|}
    #|fn some_int() -> Int { unwrap_or(Some(41), 0) }
    #|fn none_int() -> Int { unwrap_or(None, 7) }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @unwrap_or(ptr %x, i32 %fallback)")
  assert_has(ir, "define void @mb_drop_Option__Int(ptr %p)")
  assert_not_has(ir, "define void @mb_drop_Option(ptr")
  assert_has(ir, "call void @mb_drop_Option__Int(ptr")
  assert_has(ir, "call ptr @mb_enum_make_raw(i32 0, i32 0, i32 4)")
  let riscv = riscv_of(source)
  assert_has(riscv, ".global mb_drop_Option__Int")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _mb_drop_Option__Int")
}

///|
test "Option[String] and Option[Array[Int]] monomorphize separately" {
  let source =
    #|fn first_len(x : Option[String]) -> Int {
    #|  match x {
    #|    Some(s) => s.length()
    #|    None => 0
    #|  }
    #|}
    #|fn first_of_arr(x : Option[Array[Int]]) -> Int {
    #|  match x {
    #|    Some(xs) => xs[0]
    #|    None => -1
    #|  }
    #|}
    #|fn make_some_string() -> Int { first_len(Some("hello")) }
    #|fn make_none_string() -> Int { first_len(None) }
    #|fn make_some_arr() -> Int { first_of_arr(Some([9, 8])) }
    #|fn make_none_arr() -> Int { first_of_arr(None) }
  let ir = ir_of(source)
  assert_has(ir, "define void @mb_drop_Option__String(ptr %p)")
  assert_has(ir, "define void @mb_drop_Option__Array__Int(ptr %p)")
  assert_not_has(ir, "@mb_drop_Option(ptr")
  assert_has(ir, "call void @mb_drop_Option__String(ptr")
  assert_has(ir, "call void @mb_drop_Option__Array__Int(ptr")
  let riscv = riscv_of(source)
  assert_has(riscv, ".global mb_drop_Option__String")
  assert_has(riscv, ".global mb_drop_Option__Array__Int")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _mb_drop_Option__Array__Int")
}

///|
test "Option in if branches infers from either side" {
  let source =
    #|fn find_neg(x : Int) -> Option[Int] {
    #|  if x > 0 { Some(x) } else { None }
    #|}
    #|fn find_pos(x : Int) -> Option[Int] {
    #|  if x > 0 { None } else { Some(x) }
    #|}
    #|fn use_both(x : Int) -> Int {
    #|  let mut total = 0
    #|  match find_neg(x) {
    #|    Some(v) => total = total + v
    #|    None => ()
    #|  }
    #|  match find_pos(x) {
    #|    Some(v) => total = total + v
    #|    None => ()
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @find_neg(i32 %x)")
  assert_has(ir, "define ptr @find_pos(i32 %x)")
  assert_has(ir, "define void @mb_drop_Option__Int(ptr %p)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Option as return type and let annotation" {
  let source =
    #|fn find(x : Int) -> Option[Int] {
    #|  if x > 0 { Some(x) } else { None }
    #|}
    #|fn use_find() -> Int {
    #|  let mut v : Option[Int] = find(41)
    #|  match v {
    #|    Some(n) => n
    #|    None => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @find(i32 %x)")
  assert_has(ir, "define void @mb_drop_Option__Int(ptr %p)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Option nesting and generic function over Option[T]" {
  let source =
    #|fn [T] wrap(x : T) -> Option[T] { Some(x) }
    #|fn [T] unwrap_or(x : Option[T], fallback : T) -> T {
    #|  match x {
    #|    Some(v) => v
    #|    None => fallback
    #|  }
    #|}
    #|fn pick_int() -> Int { unwrap_or(wrap(41), 0) }
    #|fn pick_bool() -> Int {
    #|  if unwrap_or(wrap(true), false) { 1 } else { 0 }
    #|}
    #|fn outer(x : Option[Option[Int]]) -> Int {
    #|  match x {
    #|    Some(inner) =>
    #|      match inner {
    #|        Some(v) => v
    #|        None => -1
    #|      }
    #|    None => -2
    #|  }
    #|}
    #|fn outer_some() -> Int { outer(Some(Some(33))) }
    #|fn outer_none() -> Int { outer(None) }
  let ir = ir_of(source)
  assert_has(ir, "define void @mb_drop_Option__Int(ptr %p)")
  assert_has(ir, "define void @mb_drop_Option__Bool(ptr %p)")
  assert_has(ir, "define void @mb_drop_Option__Option__Int(ptr %p)")
  assert_has(ir, "define ptr @wrap__Int(i32 %x)")
  assert_has(ir, "define i32 @unwrap_or__Int(ptr %x, i32 %fallback)")
  let riscv = riscv_of(source)
  assert_has(riscv, ".global mb_drop_Option__Option__Int")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _mb_drop_Option__Option__Int")
}

///|
test "Option inside Array, struct field and generic declaration" {
  let source =
    #|struct Holder {
    #|  maybe : Option[Int]
    #|}
    #|fn holder_value() -> Int {
    #|  let h = Holder::{ maybe: Some(17) }
    #|  match h.maybe {
    #|    Some(v) => v
    #|    None => 0
    #|  }
    #|}
    #|fn options_first(xs : Array[Option[Int]]) -> Int {
    #|  match xs[0] {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|fn options_first_some() -> Int { options_first([Some(3), None]) }
    #|fn options_first_none() -> Int { options_first([None, Some(4)]) }
  let ir = ir_of(source)
  assert_has(ir, "define void @mb_drop_Option__Int(ptr %p)")
  assert_has(ir, "define void @mb_drop_array_Option__Int(ptr %p)")
  assert_has(ir, "define void @mb_drop_Holder(ptr %p)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Option rejections: arity, bare name, user redeclaration" {
  expect_failure(
    "fn f(x : Option) -> Int { 1 }", "type 'Option' is generic and requires type arguments",
  )
  expect_failure(
    "fn f(x : Option[Int, Bool]) -> Int { 1 }", "type 'Option' expects 1 type argument(s), got 2",
  )
  expect_failure(
    "fn f(x : Option[Int]) -> Int { match x { Some(v) => v } }", "non-exhaustive match on 'Option__Int': variant 'None' is not covered",
  )
  expect_failure(
    "enum Option[T] { Some(T); None }\nfn f() -> Int { 1 }", "duplicate type definition 'Option'",
  )
  expect_failure(
    "enum Other { Some(Int) }\nfn f() -> Int { 1 }", "duplicate variant name 'Some'",
  )
  expect_failure(
    "fn f() -> Int { None }", "cannot infer type parameter 'T' of enum 'Option'",
  )
  // A bare `None` in a position with an expected type is fine.
  let ir = ir_of(
    "fn f() -> Int { let mut x : Option[Int] = None\n  match x { Some(v) => v; None => 5 } }",
  )
  assert_has(ir, "define void @mb_drop_Option__Int(ptr %p)")
}
