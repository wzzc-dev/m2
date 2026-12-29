///|
test "array literal, index read/write, length lower to runtime calls and GEP" {
  let source =
    #|fn array_literal_sum() -> Int {
    #|  let xs = [10, 20, 30, 40]
    #|  xs[0] + xs[1] + xs[2] + xs[3]
    #|}
    #|fn array_index_assign(n : Int) -> Int {
    #|  let mut xs = [1, 2, 3, 4]
    #|  xs[0] = n
    #|  xs[1] += n
    #|  xs[2] = xs[2] * n
    #|  xs[0] + xs[1] + xs[2] + xs[3]
    #|}
    #|fn array_length(xs : Array[Int]) -> Int {
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @array_literal_sum()")
  assert_has(ir, "define i32 @array_index_assign(i32 %n)")
  assert_has(ir, "define i32 @array_length(ptr %xs)")
  assert_has(ir, "call ptr @moonbit_make_int32_array_raw(i32 4)")
  assert_has(ir, "getelementptr [0 x i32]")
  assert_has(ir, "store i32 10, ptr")
  assert_has(ir, "store i32 20, ptr")
  assert_has(ir, "store i32 30, ptr")
  assert_has(ir, "store i32 40, ptr")
  assert_has(ir, "load i32, ptr")
  assert_has(ir, "store i32 %n, ptr")
  // length reads the `len` field (field 1) of the `{ ptr, i32 }`
  // Array shell (#496), not the backing payload's header meta.
  // `Array` parameters live in a heap cell, so the GEP goes
  // through the loaded cell value.
  assert_has(ir, "getelementptr { ptr, i32 }, ptr %2, i32 0, i32 1")
  assert_has(ir, "call ptr @mb_regular_make_raw")
  assert_has(ir, "ret i32")
}

///|
test "string literal, length and concatenation lower to runtime calls" {
  let source =
    #|fn string_literal_length() -> Int {
    #|  "hello world".length()
    #|}
    #|fn string_concat_length(a : String, b : String) -> Int {
    #|  (a + b).length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @string_literal_length()")
  assert_has(ir, "define i32 @string_concat_length(ptr %a, ptr %b)")
  assert_has(ir, "call ptr @moonbit_make_string_raw(i32 11)")
  assert_has(ir, "getelementptr [0 x i16]")
  assert_has(ir, "store i16 104, ptr")
  assert_has(ir, "store i16 101, ptr")
  assert_has(ir, "call ptr @moonbit_add_string(ptr %a, ptr %b)")
}

///|
test "for x in xs lowers to an index loop over the header length" {
  let source =
    #|fn array_for_in_sum(xs : Array[Int]) -> Int {
    #|  let mut total = 0
    #|  for x in xs {
    #|    total = total + x
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "for_each_array_cond_")
  assert_has(ir, "for_each_array_body_")
  assert_has(ir, "for_each_array_step_")
  assert_has(ir, "for_each_array_merge_")
  assert_has(ir, "icmp slt i32")
}

///|
test "riscv64 and aarch64 assembly: runtime calls use expected symbol names" {
  let source =
    #|fn array_literal_sum() -> Int {
    #|  let xs = [10, 20, 30, 40]
    #|  xs[0] + xs[1] + xs[2] + xs[3]
    #|}
    #|fn string_literal_length() -> Int {
    #|  "hello".length()
    #|}
  let riscv = riscv_of(source)
  assert_has(riscv, ".global array_literal_sum")
  assert_has(riscv, "call moonbit_make_int32_array_raw")
  assert_has(riscv, ".global string_literal_length")
  assert_has(riscv, "call moonbit_make_string_raw")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _array_literal_sum")
  assert_has(aarch64, "bl _moonbit_make_int32_array_raw")
  assert_has(aarch64, ".global _string_literal_length")
  assert_has(aarch64, "bl _moonbit_make_string_raw")
}
