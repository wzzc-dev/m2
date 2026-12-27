///|
test "BigInt literal desugars through declared BigInt::from_int64" {
  let source =
    #|struct BigInt {
    #|  mut v : Int64
    #|}
    #|pub fn BigInt::from_int64(n : Int64) -> BigInt {
    #|  BigInt::{ v: n }
    #|}
    #|fn make_small() -> BigInt {
    #|  42N
    #|}
    #|fn make_negative() -> BigInt {
    #|  -42N
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @BigInt__from_int64(i64 %n)")
  assert_has(ir, "define ptr @make_small()")
  assert_has(ir, "call ptr @BigInt__from_int64(i64 42)")
  assert_has(ir, "call ptr @BigInt__from_int64(i64 -42)")
}

///|
test "BigInt literal without the declared constructor is rejected" {
  expect_failure(
    "fn f() -> Int { 1N }", "'BigInt' literal requires a declared 'BigInt::from_int64' in the subset",
  )
}
