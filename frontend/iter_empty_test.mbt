///|
test "Iter::empty desugars to SIterEmpty" {
  let source =
    #|fn main {
    #|  let it : Iter[Int32] = Iter::empty()
    #|  let mut count = 0
    #|  for x in it {
    #|    count += x
    #|  }
    #|  let _ = count
    #|}
  let _ = ir_of(source)
}

///|
test "Iter::empty rejects arguments" {
  let source =
    #|fn main {
    #|  let it : Iter[Int32] = Iter::empty(1)
    #|  let _ = it
    #|}
  expect_failure(source, "takes no arguments")
}
