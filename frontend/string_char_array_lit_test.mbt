///|
test "char array literal in a String return context becomes a String" {
  let source =
    #|fn hex_digit(i : Byte) -> Char {
    #|  if i < 10 {
    #|    (i + b'0').to_char()
    #|  } else {
    #|    (i + b'a' - 10).to_char()
    #|  }
    #|}
    #|fn to_hex(b : Byte) -> String {
    #|  [hex_digit(b / 16), hex_digit(b % 16)]
    #|}
    #|fn main {
    #|  let _ = to_hex(b'\xee')
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "empty char array literal in a String context is the empty string" {
  let source =
    #|fn empty() -> String {
    #|  []
    #|}
    #|fn main {
    #|  let _ = empty()
    #|}
  let _ = ir_of(source)
}

///|
test "char array literal with a non-char element in a String context is rejected" {
  let source =
    #|fn bad() -> String {
    #|  ['a', 1]
    #|}
    #|fn main {
    #|  let _ = bad()
    #|}
  expect_failure(source, "string literal element")
}

///|
test "char array literal without a String context stays an Array[Char]" {
  let source =
    #|fn chars() -> Array[Char] {
    #|  ['a', 'b']
    #|}
    #|fn main {
    #|  let _ = chars()
    #|}
  let _ = ir_of(source)
}
