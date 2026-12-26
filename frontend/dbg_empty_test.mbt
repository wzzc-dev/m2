///|
test "dbg: generic struct literal with empty array field" {
  let source =
    #|pub struct Queue[T] {
    #|  buf : FixedArray[T]
    #|  len : Int32
    #|}
    #|fn use_it() -> Int {
    #|  let q : Queue[Int] = { buf: [], len: 0, }
    #|  q.len
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @use_it()")
}
