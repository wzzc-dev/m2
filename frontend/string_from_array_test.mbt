///|
test "String::from_array builds from Array[Char]" {
  let source =
    #|fn main {
    #|  let chars : Array[Char] = ['h', 'e', 'l', 'l', 'o']
    #|  let s = String::from_array(chars)
    #|  let _ = s.length()
    #|}
  let _ = ir_of(source)
}

///|
test "String::from_array rejects non-Char arrays" {
  let source =
    #|fn main {
    #|  let xs : Array[Int] = [1, 2]
    #|  let _ = String::from_array(xs)
    #|}
  expect_failure(source, "requires an Array[Char]")
}
