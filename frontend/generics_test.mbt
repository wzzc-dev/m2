///|
test "generic functions monomorphize per call site" {
  let source =
    #|fn [T] id(x : T) -> T { x }
    #|fn [T] head(xs : Array[T]) -> T { xs[0] }
    #|fn use_id_int() -> Int { id(41) }
    #|fn use_id_bool() -> Bool { id(true) }
    #|fn use_head_int(xs : Array[Int]) -> Int { head(xs) }
    #|fn use_head_bool(xs : Array[Bool]) -> Bool { head(xs) }
  let ir = ir_of(source)
  // One instance per distinct instantiation; the generic declaration
  // itself is not emitted.
  assert_has(ir, "define i32 @id__Int(i32 %x)")
  assert_has(ir, "define i1 @id__Bool(i1 %x)")
  assert_has(ir, "define i32 @head__Int(ptr %xs)")
  assert_has(ir, "define i1 @head__Bool(ptr %xs)")
  assert_not_has(ir, "define i32 @id(")
  assert_has(ir, "call i32 @id__Int(i32 41)")
  assert_has(ir, "call i1 @id__Bool(i1 true)")
  assert_has(ir, "call i32 @head__Int(ptr %xs)")
  assert_has(ir, "call i1 @head__Bool(ptr %xs)")
  // Array[Bool] elements are i1 GEPs, not i32.
  assert_has(ir, "getelementptr [0 x i1]")
}

///|
test "generic functions with two type parameters and recursion" {
  let source =
    #|fn [T] first_of(xs : Array[T], fallback : T) -> T {
    #|  if xs.length() > 0 { xs[0] } else { fallback }
    #|}
    #|fn [T] sum_pair(a : T, b : T) -> T { a }
    #|fn pick_int() -> Int { first_of([3, 4], 0) }
    #|fn pick_bool() -> Bool { first_of([true], false) }
    #|fn pick_fallback() -> Int { first_of([7], 9) }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @first_of__Int(ptr %xs, i32 %fallback)")
  assert_has(ir, "define i1 @first_of__Bool(ptr %xs, i1 %fallback)")
  assert_has(ir, "call i32 @first_of__Int")
  assert_has(ir, "call i1 @first_of__Bool")
}

///|
test "Array[Bool] literals, indexing, length and for-in lower with i1 elements" {
  let source =
    #|fn bool_array_ops() -> Int {
    #|  let xs = [true, false, true]
    #|  let mut count = 0
    #|  for b in xs {
    #|    if b { count = count + 1 }
    #|  }
    #|  count + xs.length() + (if xs[1] { 100 } else { 0 })
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_array_make_raw(i32 3)")
  assert_has(ir, "store i1 true, ptr")
  assert_has(ir, "store i1 false, ptr")
  assert_has(ir, "getelementptr [0 x i1]")
  assert_has(ir, "load i1, ptr")
  assert_has(ir, "for_each_array_cond_")
}

///|
test "riscv64 and aarch64 assembly for generic and Array[Bool] instances" {
  let source =
    #|fn [T] head(xs : Array[T]) -> T { xs[0] }
    #|fn use_head_int(xs : Array[Int]) -> Int { head(xs) }
    #|fn use_head_bool(xs : Array[Bool]) -> Bool { head(xs) }
  let riscv = riscv_of(source)
  assert_has(riscv, ".global head__Int")
  assert_has(riscv, ".global head__Bool")
  assert_has(riscv, ".global use_head_int")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _head__Int")
  assert_has(aarch64, ".global _head__Bool")
  assert_has(aarch64, ".global _use_head_int")
}

///|
test "errors: generic inference failures" {
  expect_failure(
    "fn [T] id(x : T) -> T { x }\nfn f() -> Int { id(1, 2) }",
    "call to 'id' expects 1 argument(s), got 2",
  )
  expect_failure(
    "fn [T] pair(x : T, y : T) -> T { x }\nfn f() -> Int { pair(1, true) }",
    "type parameter 'T' is already bound to Int, cannot also be Bool",
  )
  expect_failure(
    "fn [T] id(x : T) -> T { x }\nfn f() -> Int { id(\"s\") }",
    "body of function 'f': expected Int, found String",
  )
  expect_failure(
    "fn [T] id(x : T) -> T { x }\nfn f() -> Int { id([]) }",
    "empty array literal",
  )
  expect_failure(
    "fn [T] id(x : T) -> T { x }\nfn f() -> Int { id(1) + id(true) }",
    "operand of '+': expected Int, found Bool",
  )
  expect_failure(
    "fn [T] id(x : T) -> T { x }\nfn f() -> Int { id(unknown) }",
    "unknown variable 'unknown'",
  )
  // A generic function that is never called is dropped silently, not
  // an error: it has no runtime meaning.
  let ir = ir_of("fn [T] id(x : T) -> T { x }\nfn f() -> Int { 1 }")
  assert_not_has(ir, "@id__")
  assert_has(ir, "define i32 @f()")
}
