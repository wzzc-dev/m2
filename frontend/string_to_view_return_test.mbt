///|
test "String-returning expression coerces to a StringView function result" {
  let source =
    #|fn build() -> StringView {
    #|  "hello"
    #|}
    #|fn main {
    #|  let _ = build()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "StringBuilder::to_string result coerces to a StringView return" {
  let source =
    #|fn build() -> StringView {
    #|  let buf = StringBuilder()
    #|  buf.to_string()
    #|}
    #|fn main {
    #|  let _ = build()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define")
}

///|
test "annotated let of StringView accepts a String value" {
  let source =
    #|fn build() -> Int {
    #|  let v : StringView = "hello"
    #|  v.length()
    #|}
    #|fn main {
    #|  let _ = build()
    #|}
  let _ = ir_of(source)
}

///|
test "StringView return still rejects a non-String value" {
  let source =
    #|fn bad() -> StringView {
    #|  42
    #|}
    #|fn main {
    #|  let _ = bad()
    #|}
  expect_failure(source, "body of function 'bad': expected StringView, found Int")
}
