///|
/// Byte / Bytes lowering smoke tests. The dual-arch acceptance rows in
/// `c/expected.txt` carry the hand-computed numeric expectations; these
/// tests pin the IR shape (normalization, unsigned compares, `i8`
/// payload addressing, runtime helper calls) and the rejection rules.
test "byte arithmetic normalizes to 8 bits" {
  // Constant operands fold in the IR printer, so use parameters to
  // keep the `and 255` mask visible.
  let ir = ir_of(
    (
      #|fn f(a : Byte, b : Byte) -> Byte {
      #|  a + b
      #|}
    ),
  )
  assert_has(ir, "add i32")
  assert_has(ir, "and i32 %")
  // Constant folding must still respect the 8-bit wrap.
  let folded = ir_of(
    (
      #|fn f() -> Byte {
      #|  b'\xFF' + b'\x02'
      #|}
    ),
  )
  assert_has(folded, "ret i32 1")
}

///|
test "byte literal and conversion lower to i32 constants" {
  let ir = ir_of(
    (
      #|fn f(x : Int) -> Byte {
      #|  x.to_byte()
      #|}
    ),
  )
  assert_has(ir, "and i32 %")
  let ir2 = ir_of(
    (
      #|fn f() -> Byte {
      #|  b'A'
      #|}
    ),
  )
  assert_has(ir2, "i32 65")
}

///|
test "byte comparison zero-extends (unsigned)" {
  let ir = ir_of(
    (
      #|fn f(a : Byte, b : Byte) -> Bool {
      #|  a < b
      #|}
    ),
  )
  assert_has(ir, "zext")
  assert_has(ir, "icmp ult")
}

///|
test "byte shift right is logical" {
  let ir = ir_of(
    (
      #|fn f(a : Byte) -> Byte {
      #|  a >> 1
      #|}
    ),
  )
  assert_has(ir, "lshr i32")
  assert_not_has(ir, "ashr i32")
}

///|
test "byte array literal uses int array allocation" {
  let ir = ir_of(
    (
      #|fn f() -> Array[Byte] {
      #|  [b'\x01', b'\x02']
      #|}
    ),
  )
  assert_has(ir, "mb_array_make_raw")
}

///|
test "bytes literal allocates an i8 payload" {
  let ir = ir_of(
    (
      #|fn f() -> Bytes {
      #|  b"Hi"
      #|}
    ),
  )
  assert_has(ir, "mb_bytes_make_raw")
  assert_has(ir, "store i8")
}

///|
test "bytes index load zero-extends" {
  let ir = ir_of(
    (
      #|fn f(bs : Bytes) -> Byte {
      #|  bs[0]
      #|}
    ),
  )
  assert_has(ir, "load i8")
  assert_has(ir, "zext")
}

///|
test "bytes length reads the header meta" {
  let ir = ir_of(
    (
      #|fn f(bs : Bytes) -> Int {
      #|  bs.length()
      #|}
    ),
  )
  assert_has(ir, "load i32")
}

///|
test "bytes concat calls the runtime helper" {
  let ir = ir_of(
    (
      #|fn f(a : Bytes, b : Bytes) -> Bytes {
      #|  a + b
      #|}
    ),
  )
  assert_has(ir, "mb_bytes_concat")
}

///|
test "bytes make / from_array / to_array / to_bytes helpers" {
  let ir_make = ir_of(
    (
      #|fn f() -> Bytes {
      #|  Bytes::make(3, b'\x07')
      #|}
    ),
  )
  assert_has(ir_make, "mb_bytes_make_raw")
  let ir_from = ir_of(
    (
      #|fn f(xs : Array[Byte]) -> Bytes {
      #|  Bytes::from_array(xs)
      #|}
    ),
  )
  assert_has(ir_from, "mb_bytes_make_raw")
  let ir_to = ir_of(
    (
      #|fn f(bs : Bytes) -> Array[Byte] {
      #|  bs.to_array()
      #|}
    ),
  )
  assert_has(ir_to, "mb_array_make_raw")
  let ir_tb = ir_of(
    (
      #|fn f(s : String) -> Bytes {
      #|  s.to_bytes()
      #|}
    ),
  )
  assert_has(ir_tb, "mb_bytes_make_raw")
}

///|
test "bytes get produces an Option[Byte]" {
  let ir = ir_of(
    (
      #|fn f(bs : Bytes) -> Int {
      #|  match bs.get(0) {
      #|    Some(v) => v.to_string().length()
      #|    None => 0
      #|  }
      #|}
    ),
  )
  assert_has(ir, "load i8")
  assert_has(ir, "Option__Byte")
}

///|
test "byte match accepts byte literal patterns" {
  let ir = ir_of(
    (
      #|fn f(b : Byte) -> Int {
      #|  match b {
      #|    b'\x00' => 0
      #|    b'\xFF' => 1
      #|    _ => 2
      #|  }
      #|}
    ),
  )
  assert_has(ir, "icmp eq i32")
}

///|
test "byte / bytes typing rejects bad shapes" {
  expect_failure(
    "fn f() -> Byte { 1.5.to_byte() }", "'Byte(...)' / '.to_byte()' only supports Int or Byte arguments",
  )
  expect_failure(
    "fn f(x : Int) -> Bytes { Bytes::make(2, x) }", "'Bytes::make' initial value must be a Byte",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Bytes { Bytes::from_array(xs) }", "'Bytes::from_array' requires an Array[Byte]",
  )
  expect_failure(
    "fn f(n : Int) -> Bytes { n.to_bytes() }", "'.to_bytes()' is only supported on String",
  )
  expect_failure(
    "fn f(s : String) -> Array[Byte] { s.to_array() }", "'.to_array()' is only supported on HashSet and Bytes in the subset",
  )
  expect_failure("fn f(bs : Bytes) -> Int { bs + 1 }", "right operand of '+'")
  expect_failure("fn f() -> Byte { b'AB' }", "invalid byte literal: AB")
  expect_failure(
    "fn f() -> Int { match 1 { b'\\x01' => 1\n  _ => 2 } }", "byte literal pattern cannot match",
  )
}

///|
test "byte integer context truncates plain literals" {
  let ir = ir_of(
    (
      #|fn f() -> Byte {
      #|  258
      #|}
    ),
  )
  assert_has(ir, "i32 2")
}

///|
test "riscv64 and aarch64 emit bytes runtime calls" {
  let source =
    #|fn f() -> Byte {
    #|  (b"ab" + b"c")[1]
    #|}
  assert_has(riscv_of(source), "mb_bytes_concat")
  assert_has(aarch64_of(source), "mb_bytes_concat")
}
