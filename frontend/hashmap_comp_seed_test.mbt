///|
test "HashMap comprehension seed with return-type annotation" {
  let source =
    #|fn filter_map() -> HashMap[String, Int32] {
    #|  HashMap([ for i in 0..<3 => ("key-\{i}", i) ])
    #|}
  let _ = ir_of(source)
}

///|
test "HashMap comprehension seed inferred from the tuple body" {
  let source =
    #|fn build() -> Int {
    #|  let m = HashMap([ for i in 0..<3 => (i, i * 2) ])
    #|  m.length()
    #|}
  let _ = ir_of(source)
}

///|
test "HashMap comprehension seed over a map with a guard" {
  let source =
    #|fn rebuild(m : HashMap[Int, Int]) -> HashMap[Int, Int] {
    #|  HashMap([ for k, v in m if v % 2 == 0 => (k, v) ])
    #|}
  let _ = ir_of(source)
}
