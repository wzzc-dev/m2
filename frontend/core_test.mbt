///|
/// Core-compatibility first step: `println`/`print`, `to_string`,
/// `parse_int`, `Array::push`/`append`/`map`/`filter` lower to the
/// extern C entry points in `runtime/runtime.c`.
test "println/print lower to mb_println_string / mb_print_string" {
  let source =
    #|fn greet() -> Unit {
    #|  println(42)
    #|  print("hi")
    #|  println(true)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call void @mb_println_string(ptr")
  assert_has(ir, "call void @mb_print_string(ptr")
  assert_has(ir, "call ptr @mb_int_to_string(i32 42)")
  assert_has(ir, "call ptr @mb_bool_to_string(i32")
  let riscv = riscv_of(source)
  assert_has(riscv, "call mb_println_string")
  assert_has(riscv, "call mb_print_string")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "bl _mb_println_string")
  assert_has(aarch64, "bl _mb_print_string")
}

///|
test "to_string and parse_int lower to runtime calls" {
  let source =
    #|fn int_to_string_len(n : Int) -> Int {
    #|  n.to_string().length()
    #|}
    #|fn bool_to_string_len(b : Bool) -> Int {
    #|  b.to_string().length()
    #|}
    #|fn string_to_string_len(s : String) -> Int {
    #|  s.to_string().length()
    #|}
    #|fn parse_int_len(s : String) -> Int {
    #|  parse_int(s)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @int_to_string_len(i32 %n)")
  assert_has(ir, "call ptr @mb_int_to_string(i32 %n)")
  assert_has(ir, "define i32 @bool_to_string_len(i1 %b)")
  assert_has(ir, "call ptr @mb_bool_to_string(i32")
  assert_has(ir, "define i32 @string_to_string_len(ptr %s)")
  assert_has(ir, "define i32 @parse_int_len(ptr %s)")
  assert_has(ir, "call i32 @mb_parse_int(ptr %s)")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "bl _mb_int_to_string")
  assert_has(aarch64, "bl _mb_parse_int")
}

///|
test "push and append lower to the runtime grow helpers" {
  let source =
    #|fn push_int() -> Int {
    #|  let mut xs = [1, 2]
    #|  xs.push(3)
    #|  xs.length()
    #|}
    #|fn append_int() -> Int {
    #|  let mut xs = [1, 2]
    #|  xs.append([3, 4])
    #|  xs.length()
    #|}
    #|fn push_string() -> Int {
    #|  let mut xs = ["a"]
    #|  xs.push("bb")
    #|  xs[1].length()
    #|}
    #|fn append_bool() -> Int {
    #|  let mut xs = [true]
    #|  xs.append([false, true])
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_array_push_int(ptr")
  assert_has(ir, "call ptr @mb_array_append_int(ptr")
  assert_has(ir, "call ptr @mb_array_push_ref(ptr")
  assert_has(ir, "call ptr @mb_array_append_bool(ptr")
  let riscv = riscv_of(source)
  assert_has(riscv, "call mb_array_push_int")
  assert_has(riscv, "call mb_array_append_int")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "bl _mb_array_push_ref")
  assert_has(aarch64, "bl _mb_array_append_bool")
}

///|
test "map and filter lower to index loops calling the closure" {
  let source =
    #|fn mapped_sum() -> Int {
    #|  let xs = [1, 2, 3]
    #|  let doubled = xs.map((x : Int) => x * 2)
    #|  doubled[0] + doubled[1] + doubled[2]
    #|}
    #|fn filtered_length() -> Int {
    #|  let xs = [1, 2, 3, 4, 5]
    #|  xs.filter((x : Int) => x % 2 == 0).length()
    #|}
    #|fn mapped_strings() -> Int {
    #|  let xs = [1, 22]
    #|  xs.map((x : Int) => x.to_string())[1].length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "map_cond_")
  assert_has(ir, "map_body_")
  assert_has(ir, "filter_cond_")
  assert_has(ir, "filter_body_")
  assert_has(ir, "filter_kept_")
  // The result of `map` is pre-allocated with the source length and
  // the closure is invoked through a pointer call.
  assert_has(ir, "call ptr @mb_array_make_raw(i32")
  assert_has(ir, "call ptr")
  let riscv = riscv_of(source)
  assert_has(riscv, "jalr")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "blr")
}

///|
test "core calls reject unsupported receivers, arguments and shapes" {
  let bad_push =
    #|fn bad_push() -> Int {
    #|  let xs = [1, 2]
    #|  xs.push(3)
    #|  xs.length()
    #|}
  expect_failure(bad_push, "must be a 'let mut' variable")
  let bad_push_type =
    #|fn bad_push_type() -> Int {
    #|  let mut xs = [1, 2]
    #|  xs.push(true)
    #|  xs.length()
    #|}
  expect_failure(bad_push_type, "argument of '.push'")
  let bad_append_type =
    #|fn bad_append_type() -> Int {
    #|  let mut xs = [1, 2]
    #|  xs.append(["a"])
    #|  xs.length()
    #|}
  expect_failure(bad_append_type, "argument of '.append'")
  let bad_map =
    #|fn bad_map() -> Int {
    #|  let xs = [1, 2]
    #|  xs.map((x : Int, y : Int) => x + y)[0]
    #|}
  expect_failure(bad_map, "'.map()' function must take one Int argument")
  let bad_map_sig =
    #|fn bad_map_sig() -> Int {
    #|  let xs = [1, 2]
    #|  xs.map((x : Bool) => 1)[0]
    #|}
  expect_failure(bad_map_sig, "'.map()' function must take one Int argument")
  let bad_filter =
    #|fn bad_filter() -> Int {
    #|  let xs = [1, 2]
    #|  xs.filter((x : Int) => x)[0]
    #|}
  expect_failure(bad_filter, "'.filter()' predicate must be a")
  let bad_print =
    #|fn bad_print() -> Unit {
    #|  println([1, 2])
    #|}
  expect_failure(bad_print, "only support Int, Bool and String")
  let bad_parse =
    #|fn bad_parse() -> Int {
    #|  parse_int(42)
    #|}
  expect_failure(bad_parse, "'parse_int' expects a String argument")
  let bad_to_string =
    #|fn bad_to_string() -> Int {
    #|  [1, 2].to_string().length()
    #|}
  expect_failure(
    bad_to_string, "'.to_string()' is only supported on Int, Bool and String",
  )
  let bad_push_receiver =
    #|fn bad_push_receiver() -> Int {
    #|  [1, 2].push(3)
    #|  0
    #|}
  expect_failure(bad_push_receiver, "receiver must be a 'let mut' variable")
  let bad_method =
    #|fn bad_method() -> Int {
    #|  let xs = [1, 2]
    #|  xs.pop()
    #|  xs.length()
    #|}
  expect_failure(
    bad_method, "method call '.pop()' on a non-struct/non-enum value of type Array[Int]",
  )
}

///|
test "let mut annotation drives the empty array literal element type" {
  let source =
    #|fn empty_ints() -> Int {
    #|  let mut xs : Array[Int] = []
    #|  xs.push(3)
    #|  xs.push(4)
    #|  xs[0] + xs[1]
    #|}
    #|
    #|fn empty_strings() -> Int {
    #|  let mut ss : Array[String] = []
    #|  ss.push("ab")
    #|  ss[0].length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @empty_ints()")
  assert_has(ir, "define i32 @empty_strings()")
  assert_has(ir, "call ptr @mb_array_make_raw(i32 0)")
  assert_has(ir, "call ptr @mb_ref_array_make_raw(i32 0)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
  // A mismatching annotation is still rejected strictly.
  expect_failure(
    "fn f() -> Int {\n  let mut xs : Array[String] = [1]\n  0\n}", "annotation of 'let mut xs'",
  )
  // Without an annotation an empty literal still has no element type.
  expect_failure(
    "fn f() -> Int {\n  let mut xs = []\n  0\n}", "empty array literal has no element type",
  )
}
