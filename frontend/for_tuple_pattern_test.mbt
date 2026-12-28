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

///|
test "for tuple pattern accepts discard elements (census 60813:7)" {
  // `for (c, _) in cases` discards the second field; the field
  // index of the named binding is preserved.
  let source =
    #|fn sum_firsts(cases : Array[(Int, Int)]) -> Int {
    #|  let mut total = 0
    #|  for (c, _) in cases.iter() {
    #|    total += c
    #|  }
    #|  total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @sum_firsts")
  // A leading discard keeps the named field at index 1.
  let second =
    #|fn sum_seconds(cases : Array[(Int, Int)]) -> Int {
    #|  let mut total = 0
    #|  for (_, s) in cases.iter() {
    #|    total += s
    #|  }
    #|  total
    #|}
  let ir2 = ir_of(second)
  assert_has(ir2, "define i32 @sum_seconds")
}
