///|
/// `for (k, v) in iter` destructures a tuple element into two
/// binders at the head of the loop body (core `hashmap.mbt`'s
/// `from_iter` / `fold` bodies).

///|
test "for tuple pattern over an Iter of pairs" {
  let source =
    #|fn sum_pairs(pairs : Array[(Int, Int)]) -> Int {
    #|  let mut total = 0
    #|  for (k, v) in pairs.iter() {
    #|    total += k + v
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @sum_pairs")
}

///|
test "for tuple pattern with a non-variable element is rejected" {
  expect_failure(
    "fn f(pairs : Array[(Int, Int)]) -> Int { for (k, 1) in pairs.iter() { k } }",
    "for x in ... tuple patterns support only variable elements",
  )
}
