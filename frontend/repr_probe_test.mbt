///|
test "enum variant with an Iter argument" {
  let ir = ir_of(
    "priv enum Frame {\n  Array(Array[Int], mut i~ : Int32)\n  Object(Iter[(String, Int)], mut first~ : Bool)\n}\n fn make(kvs : Iter[(String, Int)], first : Bool) -> Frame { Object(kvs, first) }",
  )
  assert_has(ir, "define")
}
