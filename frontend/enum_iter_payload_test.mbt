///|
/// census 6fadea8: `priv enum WriteFrame { Object(Iter[(String, Json)], mut first~ : Bool) }`
/// in `json.mbt` — an enum variant carrying an `Iter[...]` payload.
/// The payload is stored as the Iter's heap next-closure; a
/// constructor pattern re-installs it as an `IterConstrCursor` so
/// `iterator.next()` pulls through it.
test "enum variant with Iter payload round-trips through next()" {
  let source =
    #|enum Frame {
    #|  Object(Iter[(String, Int)], Bool)
    #|}
    #|fn f(xs : Array[(String, Int)]) -> Int {
    #|  let frame = Object(xs.iter(), true)
    #|  match frame {
    #|    Object(it, _) => match it.next() {
    #|      Some((k, v)) => v
    #|      None => 0
    #|    }
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @f(ptr %xs)")
}

///|
test "enum variant with Iter payload is stored in an Array" {
  let source =
    #|enum Frame {
    #|  Object(Iter[(String, Int)], Bool)
    #|}
    #|fn f(xs : Array[(String, Int)]) -> Int {
    #|  let mut stack : Array[Frame] = []
    #|  stack.push(Object(xs.iter(), true))
    #|  match stack[0] {
    #|    Object(it, _) => match it.next() {
    #|      Some((k, v)) => v
    #|      None => 0
    #|    }
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @f(ptr %xs)")
}
