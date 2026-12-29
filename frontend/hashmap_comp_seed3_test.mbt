///|
test "HashMap comprehension seed rebuilt from a map without annotation" {
  let source =
    #|fn rebuild(m : HashMap[Int32, Int32], keep : Int32) -> Int {
    #|  let rebuilt = HashMap([ for k, v in m if k < keep => (k, v) ])
    #|  rebuilt.length()
    #|}
  let _ = ir_of(source)
}

///|
test "HashMap comprehension seed from range without annotation" {
  let source =
    #|fn build() -> Int {
    #|  let m = HashMap([ for i in 0..<10000 => (i, i) ])
    #|  m.length()
    #|}
  let _ = ir_of(source)
}
