///|
/// Minimal repro: `try!` around a raising call inside a closure
/// passed to a bench-like helper, lowered as a test body.
test "try! in closure over raising call" {
  let source =
    #|pub fn parse_it(v : String) -> String raise Failure {
    #|  if v == "bad" { raise Failure("bad") }
    #|  v
    #|}
    #|fn main() {
    #|  let f = fn() -> Int {
    #|    let s = try! parse_it("ok")
    #|    s.length()
    #|  }
    #|  let _ = f()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @main")
}

///|
/// `try!` around a raising call returning a tuple with a Map,
/// inside a closure capturing a parameter (the mime.test shape).
test "try! tuple+map return in capturing closure" {
  let source =
    #|suberror MimeError {
    #|  NoMediaType
    #|}
    #|pub fn parse_it(v : String) -> (String, Map[String, String]) raise MimeError {
    #|  if v == "bad" { raise NoMediaType }
    #|  ("text/plain", Map([("charset", "utf-8")]))
    #|}
    #|struct Bench { mut buffer : String }
    #|fn run(it : Bench, f : () -> Unit) -> Unit { f() }
    #|fn main() {
    #|  let it = Bench::{ buffer: "" }
    #|  run(it, fn() {
    #|    let (mt, params) = try! parse_it("text/plain")
    #|    let _ = (mt.length() + params.length())
    #|  })
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @main")
}
