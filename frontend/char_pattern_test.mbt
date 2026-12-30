///|
test "char literal patterns match an Int scrutinee by code unit" {
  // Core's quickcheck shape: `Array[Int]` holds UTF-16 code
  // units, so `match other[pos] { 'a' => ... }` compares the
  // code unit directly.
  let source =
    #|fn swap_unit(units : Array[Int], pos : Int) -> Int {
    #|  match units[pos] {
    #|    'a' => 98
    #|    'b' => 97
    #|    '😀' => 128513
    #|    _ => 0
    #|  }
    #|}
    #|fn swap_char(c : Char) -> Char {
    #|  match c {
    #|    'a' => 'b'
    #|    'b' => 'a'
    #|    _ => 'x'
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @swap_unit(ptr %units, i32 %pos)")
  assert_has(ir, "define i32 @swap_char(i32 %c)")
}

///|
test "char literal pattern still rejects other scrutinee types" {
  let source =
    #|fn f(n : Int64) -> Int {
    #|  match n {
    #|    'a' => 1
    #|    _ => 0
    #|  }
    #|}
  expect_failure(
    source,
    "char literal pattern cannot match a Int64 scrutinee",
  )
}
