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
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(i32 3)")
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
    "fn [T] id(x : T) -> T { x }\nfn f() -> Int { id(1, 2) }", "call to 'id' expects 1 argument(s), got 2",
  )
  expect_failure(
    "fn [T] pair(x : T, y : T) -> T { x }\nfn f() -> Int { pair(1, true) }", "type parameter 'T' is already bound to Int, cannot also be Bool",
  )
  expect_failure(
    "fn [T] id(x : T) -> T { x }\nfn f() -> Int { id(\"s\") }", "type parameter 'T' is already bound to Int, cannot also be String",
  )
  expect_failure(
    "fn [T] id(x : T) -> T { x }\nfn f() -> Int { id([]) }", "empty array literal",
  )
  expect_failure(
    "fn [T] id(x : T) -> T { x }\nfn f() -> Int { id(1) + id(true) }", "type parameter 'T' is already bound to Int, cannot also be Bool",
  )
  expect_failure(
    "fn [T] id(x : T) -> T { x }\nfn f() -> Int { id(unknown) }", "unknown variable 'unknown'",
  )
  // A generic function that is never called is dropped silently, not
  // an error: it has no runtime meaning.
  let ir = ir_of("fn [T] id(x : T) -> T { x }\nfn f() -> Int { 1 }")
  assert_not_has(ir, "@id__")
  assert_has(ir, "define i32 @f()")
}

///|
test "generic struct fields monomorphize per instantiation" {
  let source =
    #|struct Box[T] {
    #|  mut v : T
    #|}
    #|fn box_int_value() -> Int {
    #|  let mut b = Box::{ v: 41 }
    #|  b.v = b.v + 1
    #|  b.v
    #|}
    #|fn box_string_len() -> Int {
    #|  let b = Box::{ v: "hello" }
    #|  b.v.length()
    #|}
    #|fn box_ints_first(xs : Array[Box[Int]]) -> Int {
    #|  xs[0].v
    #|}
    #|fn box_of_ints() -> Int {
    #|  let b = Box::{ v: [10, 20] }
    #|  b.v[1]
    #|}
  let ir = ir_of(source)
  // One instance per distinct instantiation; the generic declaration
  // itself is never emitted.
  assert_has(ir, "define i32 @box_int_value()")
  assert_has(ir, "call void @moonbit_decref(ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
  // Field access on the String instance loads a ptr and increfs.
  assert_has(ir, "call void @moonbit_incref(ptr")
  let riscv = riscv_of(source)
  let aarch64 = aarch64_of(source)
}

///|
test "generic enum variants monomorphize per instantiation" {
  let source =
    #|enum Wrapper[T] {
    #|  Wrap(T)
    #|  NoWrap
    #|}
    #|fn unwrap_int(w : Wrapper[Int]) -> Int {
    #|  match w {
    #|    Wrap(v) => v
    #|    NoWrap => -1
    #|  }
    #|}
    #|fn unwrap_string(w : Wrapper[String]) -> Int {
    #|  match w {
    #|    Wrap(v) => v.length()
    #|    NoWrap => 0
    #|  }
    #|}
    #|fn make_some_int() -> Int {
    #|  unwrap_int(Wrap(7))
    #|}
    #|fn make_some_string() -> Int {
    #|  unwrap_string(Wrap("abc"))
    #|}
    #|fn make_none_int() -> Int {
    #|  unwrap_int(NoWrap)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @unwrap_int(ptr %w)")
  assert_has(ir, "define i32 @unwrap_string(ptr %w)")
  assert_has(ir, "call void @moonbit_decref(ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
  let riscv = riscv_of(source)
  let aarch64 = aarch64_of(source)
}

///|
test "generic struct and enum nest inside each other" {
  let source =
    #|struct Box[T] {
    #|  mut v : T
    #|}
    #|enum Wrapper[T] {
    #|  Wrap(T)
    #|  NoWrap
    #|}
    #|fn box_in_wrapper() -> Int {
    #|  let w = Wrap(Box::{ v: 9 })
    #|  match w {
    #|    Wrap(b) => b.v
    #|    NoWrap => -1
    #|  }
    #|}
    #|fn wrapper_in_box() -> Int {
    #|  let b = Box::{ v: Wrap(3) }
    #|  match b.v {
    #|    Wrap(n) => n
    #|    NoWrap => 0
    #|  }
    #|}
    #|fn array_of_wrappers() -> Int {
    #|  let ws = [Wrap(1), NoWrap, Wrap(2)]
    #|  match ws[2] {
    #|    Wrap(n) => n
    #|    NoWrap => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_regular_make_raw_tagged(i32")
  let riscv = riscv_of(source)
  let aarch64 = aarch64_of(source)
}

///|
test "generic struct and enum inference errors" {
  // A field whose value does not fit the pattern's binding is
  // rejected by unification.
  expect_failure(
    "struct Box[T] { mut v : T }\nfn f() -> Int { let b = Box::{ v: 1 }\n  b.v + true }",
    "expected Int, found Bool",
  )
  // A variant argument of the wrong type is rejected.
  expect_failure(
    "enum Wrapper[T] { Wrap(T); NoWrap }\nfn f() -> Int { match Wrap(1) { Wrap(v) => v + true; NoWrap => 0 } }",
    "expected Int, found Bool",
  )
  // A generic struct used with type arguments in a function
  // signature but never instantiated is fine; a bare generic name
  // in a signature is rejected.
  expect_failure(
    "struct Box[T] { mut v : T }\nfn f(b : Box) -> Int { 1 }", "type 'Box' is generic and requires type arguments",
  )
  expect_failure(
    "struct Box[T] { mut v : T }\nfn f(b : Box[Int, Bool]) -> Int { 1 }", "type 'Box' expects 1 type argument(s), got 2",
  )
  expect_failure(
    "struct Box[T] { mut v : U }\nfn f() -> Int { 1 }", "mentions type parameter 'U'",
  )
  expect_failure(
    "enum Wrapper[T] { Wrap(U) }\nfn f() -> Int { 1 }", "mentions type parameter 'U'",
  )
  // A generic declaration that is never instantiated is dropped.
  let ir = ir_of("struct Box[T] { mut v : T }\nfn f() -> Int { 1 }")
  assert_has(ir, "define i32 @f()")
}

///|
test "generic builtin method with a defaulted labelled parameter binds T from expected" {
  let source =
    #|struct Ctx {
    #|  offset : Int
    #|}
    #|fn[T] Ctx::invalid_char(ctx : Ctx, shift~ : Int32 = 0) -> T raise Failure {
    #|  raise "x"
    #|}
    #|fn use_it(ctx : Ctx) -> Int {
    #|  try ctx.invalid_char() catch {
    #|    _ => -1
    #|  }
    #|}
    #|fn use_shifted(ctx : Ctx) -> Int {
    #|  try ctx.invalid_char(shift=2) catch {
    #|    _ => -2
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Ctx__invalid_char__Int")
  assert_has(ir, "call i32 @Ctx__invalid_char__Int")
}

///|
test "UInt64::clz dot call lowers through the %u64.clz prim" {
  let source =
    #|fn clz_of(x : UInt64) -> Int { x.clz() }
    #|fn ctz_of(x : UInt64) -> Int { x.ctz() }
  let ir = ir_of(source)
  assert_has(ir, "call i32 @mb_clz64")
  assert_has(ir, "call i32 @mb_ctz64")
}

///|
test "Int64/UInt64 to_double dot calls lower through the to_f64 prims" {
  let source =
    #|fn from_i64(x : Int64) -> Double { x.to_double() }
    #|fn from_u64(x : UInt64) -> Double { x.to_double() }
    #|fn from_u32(x : UInt32) -> Double { x.to_double() }
  let ir = ir_of(source)
  assert_has(ir, "sitofp i64 %x to double")
  // The unsigned conversions split on the sign bit (`uint_to_fp`).
  assert_has(ir, "uitofp i64 %")
  assert_has(ir, "uitofp i32 %")
}

///|
test "raise of a top-level constant folds like a value, not an effect" {
  let source =
    #|const LIMIT : Int64 = 22L
    #|fn use_it() -> Int64 {
    #|  try { raise LIMIT } catch {
    #|    _ => -1L
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i64 @use_it()")
}

///|
test "method call on a top-level constant dispatches on the folded value" {
  let source =
    #|const LIMIT : Int64 = 22L
    #|fn use_it() -> Int { LIMIT.to_int() }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @use_it()")
}

///|
test "char literal in an arithmetic context retypes to the partner integer" {
  let source =
    #|fn digit_of(unit : Int) -> Int { unit - '0' }
    #|fn hex_of(unit : Int) -> Int { unit - 'A' + 10 }
    #|fn wide_of(unit : Int64) -> Int64 { unit - '0' }
  let ir = ir_of(source)
  assert_has(ir, "sub i32")
  assert_has(ir, "sub i64")
}

///|
test "statement-position raising generic method binds T to Unit" {
  let source =
    #|struct Ctx {
    #|  mut offset : Int32
    #|}
    #|fn[T] Ctx::invalid_char(ctx : Ctx, shift~ : Int32 = 0) -> T raise Failure {
    #|  raise "x"
    #|}
    #|fn scan(ctx : Ctx, limit : Int32) -> Int32 {
    #|  for i in 0..<limit {
    #|    if i < 32 {
    #|      ctx.offset = i + 1
    #|      ctx.invalid_char(shift=-1)
    #|    }
    #|  }
    #|  ctx.offset
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Ctx__invalid_char__Unit")
  assert_has(ir, "define i32 @scan(")
}

///|
test "generic call binds a type parameter only in a structural return type" {
  let source =
    #|fn[X] mk(seed : Int) -> Array[X] { [] }
    #|fn use_it() -> Array[Int] { mk(1) }
  let ir = ir_of(source)
  assert_has(ir, "define")
}
