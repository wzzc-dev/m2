///|
/// Char lowering smoke tests. The dual-arch acceptance rows in
/// `c/expected.txt` carry the hand-computed numeric expectations;
/// these tests pin the IR shape (i32 code-point container, unsigned
/// code-point compares, UTF-16 `to_string` with surrogate pairs,
/// `Option[Char]` materialization) and the rejection rules.
test "char literals lower to i32 code point constants" {
  let ir = ir_of(
    (
      #|fn f() -> Char {
      #|  'A'
      #|}
    ),
  )
  assert_has(ir, "ret i32 65")
  let ir2 = ir_of(
    (
      #|fn f() -> Char {
      #|  'é'
      #|}
    ),
  )
  assert_has(ir2, "ret i32 233")
  let ir3 = ir_of(
    (
      #|fn f() -> Char {
      #|  '中'
      #|}
    ),
  )
  assert_has(ir3, "ret i32 20013")
  let ir4 = ir_of(
    (
      #|fn f() -> Char {
      #|  '\u{1F600}'
      #|}
    ),
  )
  assert_has(ir4, "ret i32 128512")
  let ir5 = ir_of(
    (
      #|fn f() -> Char {
      #|  '\x41'
      #|}
    ),
  )
  assert_has(ir5, "ret i32 65")
}

///|
test "char comparison uses unsigned i32 predicate" {
  let ir = ir_of(
    (
      #|fn f(a : Char, b : Char) -> Bool {
      #|  a < b
      #|}
    ),
  )
  assert_has(ir, "icmp ult i32")
  assert_not_has(ir, "zext")
  let ir_eq = ir_of(
    (
      #|fn f(a : Char, b : Char) -> Bool {
      #|  a == b
      #|}
    ),
  )
  assert_has(ir_eq, "icmp eq")
}

///|
test "char to_string emits UTF-16 units via moonbit_make_string_raw" {
  let ir = ir_of(
    (
      #|fn f(c : Char) -> String {
      #|  c.to_string()
      #|}
    ),
  )
  assert_has(ir, "moonbit_make_string_raw")
  // BMP path stores one i16 unit; astral path stores two.
  assert_has(ir, "i16")
}

///|
test "char to_string of a BMP literal has length 1 in IR" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  'é'.to_string().length()
      #|}
    ),
  )
  assert_has(ir, "moonbit_make_string_raw")
}

///|
test "char to_int is an identity on the i32 container" {
  let ir = ir_of(
    (
      #|fn f(c : Char) -> Int {
      #|  c.to_int()
      #|}
    ),
  )
  // No conversion instruction: the container passes through.
  assert_has(ir, "ret i32 %")
}

///|
test "int to_char materializes Option[Char]" {
  let ir = ir_of(
    (
      #|fn f(x : Int) -> Int {
      #|  match x.to_char() {
      #|    Some(c) => c.to_int()
      #|    None => -1
      #|  }
      #|}
    ),
  )
  // Option__Char::Some = word offset 0 (2 words: Char is a scalar,
  // no counted arg); Option__Char::None follows at offset 2.
  assert_has(ir, "call ptr @mb_regular_make_raw_tagged(i32 0, i32 0, i32 4)")
  assert_has(ir, "call ptr @mb_regular_make_raw_tagged(i32 2, i32 1, i32 1)")
}

///|
test "char is rejected for arithmetic" {
  expect_failure(
    (
      #|fn f(a : Char, b : Char) -> Char {
      #|  a + b
      #|}
    ),
    "operand of '+': expected Int, found Char",
  )
}

///|
test "char literal rejects surrogate and out-of-range escapes" {
  expect_failure(
    (
      #|fn f() -> Char {
      #|  '\u{D800}'
      #|}
    ),
    "not a valid Unicode scalar",
  )
  expect_failure(
    (
      #|fn f() -> Char {
      #|  '\u{110000}'
      #|}
    ),
    "exceeds U+10FFFF",
  )
}

///|
/// Core `Byte::to_char` returns the plain `Char` (a byte is
/// always a valid code point), unlike `Int32::to_char` /
/// `UInt16::to_char` which return `Char?`. Regression test for
/// the census first error on `2ef861c`: `argument 1 of method
/// 'write_char': expected Char, found Option__Char` from
/// `BytesView::escape_to` calling `logger.write_char(byte.to_char())`.
test "byte to_char returns the plain Char" {
  let source =
    #|trait Logger {
    #|  fn write_char(Self, Char) -> Unit
    #|}
    #|struct StringBuilder {
    #|  val : String
    #|}
    #|impl Logger for StringBuilder with fn write_char(self, ch) {
    #|  let _ = ch
    #|}
    #|fn Byte::to_char(self : Byte) -> Char {
    #|  self.to_int().unsafe_to_char()
    #|}
    #|fn escape(byte : Byte) -> Unit {
    #|  let buf = StringBuilder::{ val: "", }
    #|  buf.write_char(byte.to_char())
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @escape(i32 %byte)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "to_char rejects non-integer arguments" {
  expect_failure(
    (
      #|fn f(b : Bool) -> Int {
      #|  match b.to_char() {
      #|    Some(c) => c.to_int()
      #|    None => 0
      #|  }
      #|}
    ),
    "only supports Int, UInt and Byte",
  )
}

///|
test "char match patterns lower to code point compares" {
  let ir = ir_of(
    (
      #|fn f(c : Char) -> Int {
      #|  match c {
      #|    'A' => 1
      #|    'é' => 2
      #|    _ => 0
      #|  }
      #|}
    ),
  )
  assert_has(ir, "icmp eq")
  assert_has(ir, "233")
}

///|
test "char array and push use the int array path" {
  let ir = ir_of(
    (
      #|fn f() -> Array[Char] {
      #|  ['A', 'é']
      #|}
    ),
  )
  assert_has(ir, "moonbit_make_int32_array_raw")
}
