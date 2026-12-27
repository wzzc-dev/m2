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
    #|fn parse_int_len(s : String) -> Int raise {
    #|  parse_int(s)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @int_to_string_len(i32 %n)")
  assert_has(ir, "call ptr @mb_int_to_string(i32 %n)")
  assert_has(ir, "define i32 @bool_to_string_len(i1 %b)")
  assert_has(ir, "call ptr @mb_bool_to_string(i32")
  assert_has(ir, "define i32 @string_to_string_len(ptr %s)")
  assert_has(ir, "define i32 @parse_int_len(ptr %s)")
  // `parse_int` in a `raise`-declared function lowers to the
  // fallible `*_try` entry (see raise_try_test.mbt).
  assert_has(ir, "call i32 @mb_parse_int_try")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "bl _mb_int_to_string")
  assert_has(aarch64, "bl _mb_parse_int_try")
}

///|
/// `Array` / `FixedArray` / `Bytes` `to_string` and `println`
/// use the static `Show` approximation: the IR builds
/// `[e0, e1, ...]` / `b"..."` with `moonbit_add_string` fragments
/// and per-element `mb_*_to_string` calls, recursing into nested
/// arrays. The dual-arch acceptance rows in `c/expected.txt`
/// carry the hand-computed lengths.
test "Array, FixedArray and Bytes to_string / println lower to moonbit_add_string loops" {
  let source =
    #|fn array_int_to_string_len() -> Int {
    #|  [1, 2, 3].to_string().length()
    #|}
    #|fn array_string_to_string_len() -> Int {
    #|  ["a", "bb"].to_string().length()
    #|}
    #|fn array_nested_to_string_len() -> Int {
    #|  [[1, 2], [3]].to_string().length()
    #|}
    #|fn bytes_to_string_len() -> Int {
    #|  b"a\x01".to_string().length()
    #|}
    #|fn println_array() -> Unit {
    #|  println([1, 2])
    #|}
  let ir = ir_of(source)
  // Array formatting loop with a separator branch and recursive
  // element formatting through the same `moonbit_add_string` path.
  assert_has(ir, "show_array_cond")
  assert_has(ir, "show_array_sep")
  assert_has(ir, "call ptr @moonbit_add_string(ptr")
  assert_has(ir, "call ptr @mb_int_to_string(i32")
  // Bytes formatting walks the `i8` payload with an escape branch.
  assert_has(ir, "show_bytes_cond")
  assert_has(ir, "show_bytes_escape")
  assert_has(ir, "show_bytes_plain")
  // `println` of an array still ends in the runtime printer.
  assert_has(ir, "call void @mb_println_string(ptr")
  let riscv = riscv_of(source)
  assert_has(riscv, "call moonbit_add_string")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "bl _moonbit_add_string")
  assert_has(aarch64, "bl _mb_println_string")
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
  assert_has(ir, "call void @mb_array_push_inplace")
  assert_has(ir, "call void @mb_array_append_inplace")
  let riscv = riscv_of(source)
  assert_has(riscv, "call mb_array_push_inplace")
  assert_has(riscv, "call mb_array_append_inplace")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, "bl _mb_array_push_inplace")
  assert_has(aarch64, "bl _mb_array_append_inplace")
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
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(i32")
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
  // A plain `let` array binding backs push through a heap cell.
  let _ = ir_of(bad_push)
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
  // `println` of an array with a non-Show element is rejected:
  // `Array[(Int) -> Int]` has no `Show` in the subset.
  let bad_print =
    #|fn bad_print() -> Unit {
    #|  println([(x : Int) => x])
    #|}
  expect_failure(
    bad_print, "'println'/'print' only support integer, Float, Double, Bool, String, Bytes, Array and FixedArray (of Show types) in the subset, found Array[([Int]) -> Int]",
  )
  let bad_parse =
    #|fn bad_parse() -> Int raise {
    #|  parse_int(42)
    #|}
  expect_failure(bad_parse, "'parse_int' expects a String argument")
  // `to_string` on a `Unit` value is rejected.
  let bad_to_string =
    #|fn bad_to_string() -> Int {
    #|  ().to_string().length()
    #|}
  expect_failure(
    bad_to_string, "'.to_string()' is only supported on integer, Float, Double, Bool, String, Bytes, Array and FixedArray (of Show types) in the subset, found Unit",
  )
  let bad_push_receiver =
    #|fn bad_push_receiver() -> Int {
    #|  [1, 2].push(3)
    #|  0
    #|}
  // An array literal receiver is backed by a heap cell like a
  // plain `let` binding, so the push lowers.
  let _ = ir_of(bad_push_receiver)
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
test "Array::get lowers to a bounds check producing Option[T]" {
  let source =
    #|fn get_first(xs : Array[Int]) -> Int {
    #|  match xs.get(0) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|fn get_string_len(xs : Array[String]) -> Int {
    #|  match xs.get(1) {
    #|    Some(s) => s.length()
    #|    None => 0
    #|  }
    #|}
    #|fn get_first_int() -> Int { get_first([10, 20, 30]) }
    #|fn get_oob() -> Int { get_first([1]) }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @get_first(ptr %xs)")
  // Option__Int::Some = word offset 0 (2 words: Int is a scalar,
  // no counted arg), Option__Int::None = 2. Option__String::Some
  // follows at offset 4 (3 words: 1 counted arg).
  assert_has(ir, "call ptr @mb_regular_make_raw_tagged(i32 0, i32 0, i32 4)")
  assert_has(ir, "call ptr @mb_regular_make_raw_tagged(i32 2, i32 1, i32 1)")
  assert_has(ir, "icmp slt")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Array::set lowers to an in-place store with an mb_abort trap" {
  let source =
    #|fn set_int() -> Int {
    #|  let mut xs = [1, 2, 3]
    #|  xs.set(1, 20)
    #|  xs[1]
    #|}
    #|fn set_string() -> Int {
    #|  let mut xs = ["a", "bb"]
    #|  xs.set(0, "ccc")
    #|  xs[0].length()
    #|}
    #|fn set_bool() -> Int {
    #|  let mut xs = [true]
    #|  xs.set(0, false)
    #|  if xs[0] { 1 } else { 0 }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call void @mb_abort()")
  assert_has(ir, "icmp slt")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Array::contains lowers to a scan loop" {
  let source =
    #|fn has_int() -> Int {
    #|  if [1, 2, 3].contains(2) { 1 } else { 0 }
    #|}
    #|fn has_string() -> Int {
    #|  if ["aa", "bb"].contains("bb") { 1 } else { 0 }
    #|}
    #|fn has_empty() -> Int {
    #|  let mut xs : Array[Int] = []
    #|  if xs.contains(1) { 1 } else { 0 }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "contains_cond_")
  assert_has(ir, "contains_body_")
  assert_has(ir, "contains_found_")
  assert_has(ir, "contains_miss_")
  assert_has(ir, "call i1 @mb_string_range_equal(ptr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Array::slice lowers to a fresh-array copy loop" {
  let source =
    #|fn slice_int() -> Int {
    #|  [1, 2, 3, 4, 5].slice(1, 4)[0] + [1, 2, 3, 4, 5].slice(1, 4)[2]
    #|}
    #|fn slice_to_end() -> Int {
    #|  [1, 2, 3].slice(1).length()
    #|}
    #|fn slice_empty() -> Int {
    #|  [1, 2, 3].slice(2, 2).length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "slice_cond_")
  assert_has(ir, "slice_body_")
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(i32")
  assert_has(ir, "call void @mb_abort()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "String::contains and String::substring lower to runtime helpers" {
  let source =
    #|fn has_sub() -> Int {
    #|  if "hello world".contains("world") { 1 } else { 0 }
    #|}
    #|fn has_missing() -> Int {
    #|  if "hello".contains("z") { 1 } else { 0 }
    #|}
    #|fn sub_len() -> Int {
    #|  "hello world".substring(6, 11).length()
    #|}
    #|fn sub_to_end() -> Int {
    #|  "hello".substring(1).length()
    #|}
    #|fn sub_empty() -> Int {
    #|  "hello".substring(3, 3).length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "scontains_cond_")
  assert_has(ir, "call i1 @mb_string_range_equal(ptr")
  assert_has(ir, "call ptr @mb_string_substring(ptr")
  assert_has(ir, "call void @mb_abort()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "new core calls reject bad receivers, arguments and shapes" {
  let bad_get_receiver =
    #|fn bad_get_receiver() -> Int {
    #|  let x = 42
    #|  match x.get(0) {
    #|    Some(v) => v
    #|    None => 0
    #|  }
    #|}
  expect_failure(
    bad_get_receiver, "'.get()' target: expected an Array, FixedArray, ArrayView, MutArrayView, Bytes, BytesView, String, StringView, ReadOnlyArray or HashMap type",
  )
  let bad_get_index =
    #|fn bad_get_index() -> Int {
    #|  match [1].get(true) {
    #|    Some(v) => v
    #|    None => 0
    #|  }
    #|}
  expect_failure(bad_get_index, "'.get()' index")
  let bad_set_receiver =
    #|fn bad_set_receiver() -> Int {
    #|  let xs = [1, 2]
    #|  xs.set(0, 9)
    #|  xs[0]
    #|}
  // A plain `let` array binding backs `.set()` through a heap cell.
  let _ = ir_of(bad_set_receiver)
  let bad_set_type =
    #|fn bad_set_type() -> Int {
    #|  let mut xs = [1, 2]
    #|  xs.set(0, true)
    #|  xs[0]
    #|}
  expect_failure(bad_set_type, "argument of '.set'")
  let bad_contains_type =
    #|fn bad_contains_type() -> Int {
    #|  if [1, 2].contains("x") { 1 } else { 0 }
    #|}
  expect_failure(bad_contains_type, "argument of '.contains'")
  let bad_contains_elem =
    #|fn bad_contains_elem() -> Int {
    #|  if [[1]].contains([1]) { 1 } else { 0 }
    #|}
  expect_failure(
    bad_contains_elem, "'.contains()' is only supported on Array[Int], Array[Bool], Array[String], FixedArray[Int], FixedArray[Bool], FixedArray[String] and the corresponding ArrayView/MutArrayView types in the subset",
  )
  let bad_slice_receiver =
    #|fn bad_slice_receiver() -> Int {
    #|  "hello".slice(1).length()
    #|}
  expect_failure(
    bad_slice_receiver, "'.slice()' target: expected an Array type",
  )
  let bad_string_contains_arg =
    #|fn bad_string_contains_arg() -> Int {
    #|  if "hello".contains(42) { 1 } else { 0 }
    #|}
  expect_failure(
    bad_string_contains_arg, "'.contains()' argument must be a String",
  )
  let bad_substring_receiver =
    #|fn bad_substring_receiver() -> Int {
    #|  [1].substring(0).length()
    #|}
  expect_failure(
    bad_substring_receiver, "'.substring()' target: expected a String",
  )
  let bad_pop =
    #|fn bad_pop() -> Int {
    #|  let xs = [1, 2]
    #|  xs.pop()
    #|  xs.length()
    #|}
  expect_failure(
    bad_pop, "method call '.pop()' on a non-struct/non-enum value of type Array[Int]",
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
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(i32 0)")
  assert_has(ir, "call ptr @moonbit_make_ref_array_raw(i32 0)")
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
