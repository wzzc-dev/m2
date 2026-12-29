///|
test "HashMap comprehension seed with let annotation" {
  let source =
    #|fn build() -> Int {
    #|  let source : HashMap[String, Int32] = HashMap(
    #|    [
    #|      for i in 0..<256 => (i.to_string(), i)
    #|    ],
    #|  )
    #|  source.length()
    #|}
  let _ = ir_of(source)
}
