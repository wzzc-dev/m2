///|
/// Byte / Bytes lowering smoke tests. The dual-arch acceptance rows in
/// `c/expected.txt` carry the hand-computed numeric expectations; these
/// tests pin the IR shape (normalization, unsigned compares, `i8`
/// payload addressing, runtime helper calls) and the rejection rules.
///|
test "String::from_array encodes BMP chars as single UTF-16 units" {
  let source =
    #|fn from_chars_bmp() -> Int {
    #|  let s = String::from_array(['a', 'b', 'c'])
    #|  s.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "str_from_arr_count_cond")
  assert_has(ir, "str_from_arr_write_dispatch")
  assert_has(ir, "moonbit_make_string_raw")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "String::from_array accepts an ArrayView slice" {
  let source =
    #|fn from_chars_slice(chars : Array[Char], pos : Int) -> String {
    #|  String::from_array(chars[pos:])
    #|}
  let ir = ir_of(source)
  assert_has(ir, "str_from_arr_count_cond")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "String::from_array accepts a FixedArray" {
  let source =
    #|fn from_chars_fixed() -> Int {
    #|  let s = String::from_array(FixedArray::make(2, 'x'))
    #|  s.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "str_from_arr_count_cond")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "String::from_array rejects a non-Char container" {
  let source =
    #|fn from_ints() -> String {
    #|  String::from_array([1, 2, 3])
    #|}
  expect_failure(
    source,
    "'String::from_array' expects an Array, ArrayView, MutArrayView or FixedArray of Char",
  )
}

///|
test "BytesView numeric view pattern binds a big-endian u32" {
  // `bigint.mbt`'s `guard! input[...] is [u32be(word), ..]` shape.
  let source =
    #|fn read_u32be(v : BytesView) -> UInt {
    #|  match v {
    #|    [u32be(word), ..] => word
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @read_u32be(ptr %v)")
  assert_has(ir, "shl")
  assert_has(ir, "or")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "BytesView numeric view pattern tests a u16be range" {
  // `encoding/utf16.mbt`'s `u16be(0xD800..<=0xDBFF as higher)` shape.
  let source =
    #|fn is_high_surrogate(v : BytesView) -> Bool {
    #|  match v {
    #|    [u16be(0xD800..<=0xDBFF as higher), ..] => true
    #|    _ => false
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @is_high_surrogate(ptr %v)")
  assert_has(ir, "icmp")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "BytesView numeric view pattern binds a little-endian u64" {
  // `random_source.mbt`'s `[u32le(x), ..]` shape, widened to u64.
  let source =
    #|fn read_u64le(v : BytesView) -> UInt64 {
    #|  match v {
    #|    [u64le(word), ..] => word
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i64 @read_u64le(ptr %v)")
  assert_has(ir, "zext")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "BytesView numeric view pattern in a guard! on a slice" {
  // The exact census first-error shape from `bigint.mbt`: a `guard!`
  // `is [u32be(word), ..]` against a `BytesView` slice.
  let source =
    #|fn read_limbs(input : BytesView, len : Int) -> UInt {
    #|  for i in 0..<2 {
    #|    guard! input[len - 4 - i * 4:] is [u32be(word), ..]
    #|    return word
    #|  }
    #|  0
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @read_limbs(ptr %input, i32 %len)")
  assert_has(ir, "shl")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "BytesView numeric view pattern rejects a non-Byte scrutinee" {
  let source =
    #|fn bad(n : Int) -> UInt {
    #|  match n {
    #|    u32be(word) => word
    #|    _ => 0
    #|  }
    #|}
  expect_failure(source, "numeric view pattern 'u32be' cannot match a Int")
}

///|
test "bytesview data() is the bytes() alias" {
  let source =
    #|fn backing(v : BytesView) -> Bytes {
    #|  v.data()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @backing(ptr %v)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "UInt64::to_uint truncates to the low 32 bits" {
  // `UInt64::to_uint` (core `int64.mbt`): truncate.
  let source =
    #|fn trunc_u64(x : UInt64) -> UInt {
    #|  x.to_uint()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @trunc_u64(i64 %x)")
  assert_has(ir, "trunc i64")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "UInt32::to_uint64 zero-extends to UInt64" {
  // `UInt32::to_uint64` (core `intrinsics.mbt`): zero-extend.
  let source =
    #|fn widen_u32(x : UInt32) -> UInt64 {
    #|  x.to_uint64()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i64 @widen_u32(i32 %x)")
  assert_has(ir, "zext i32")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "byte unsigned widenings are container identities and zero-extends" {
  // `Byte::to_uint` (core `byte.mbt`): the container is already
  // the zero-extended value; `to_uint64` / `to_int64` zero-extend.
  let ir_uint = ir_of(
    (
      #|fn widen(b : Byte) -> UInt {
      #|  b.to_uint()
      #|}
    ),
  )
  assert_has(ir_uint, "define i32 @widen")
  let ir_u64 = ir_of(
    (
      #|fn widen64(b : Byte) -> UInt64 {
      #|  b.to_uint64()
      #|}
    ),
  )
  assert_has(ir_u64, "zext i32")
  let ir_i64 = ir_of(
    (
      #|fn widen_i64(b : Byte) -> Int64 {
      #|  b.to_int64()
      #|}
    ),
  )
  assert_has(ir_i64, "zext i32")
}

///|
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
test "byte comparison uses unsigned i32 predicate" {
  let ir = ir_of(
    (
      #|fn f(a : Byte, b : Byte) -> Bool {
      #|  a < b
      #|}
    ),
  )
  assert_has(ir, "icmp ult i32")
  assert_not_has(ir, "zext")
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
  assert_has(ir, "moonbit_make_int32_array_raw")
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
  assert_has(ir, "moonbit_make_bytes_raw")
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
test "bytes concat lowers to a generated copy loop over moonbit_make_bytes_raw" {
  let ir = ir_of(
    (
      #|fn f(a : Bytes, b : Bytes) -> Bytes {
      #|  a + b
      #|}
    ),
  )
  assert_has(ir, "call ptr @moonbit_make_bytes_raw")
  assert_has(ir, "bytes_add_loop")
  assert_has(ir, "bytes_add_lhs")
  assert_has(ir, "bytes_add_rhs")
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
  assert_has(ir_make, "moonbit_make_bytes_raw")
  let ir_from = ir_of(
    (
      #|fn f(xs : Array[Byte]) -> Bytes {
      #|  Bytes::from_array(xs)
      #|}
    ),
  )
  assert_has(ir_from, "moonbit_make_bytes_raw")
  // A slice of an `Array[Byte]` is an `ArrayView[Byte]`; the copy
  // is the same element loop, rebased through the view.
  let ir_from_view = ir_of(
    (
      #|fn f(xs : Array[Byte], lo : Int, hi : Int) -> Bytes {
      #|  Bytes::from_array(xs[lo:hi])
      #|}
    ),
  )
  assert_has(ir_from_view, "moonbit_make_bytes_raw")
  let ir_to = ir_of(
    (
      #|fn f(bs : Bytes) -> Array[Byte] {
      #|  bs.to_array()
      #|}
    ),
  )
  assert_has(ir_to, "moonbit_make_int32_array_raw")
  let ir_tb = ir_of(
    (
      #|fn f(s : String) -> Bytes {
      #|  s.to_bytes()
      #|}
    ),
  )
  assert_has(ir_tb, "moonbit_make_bytes_raw")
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
  assert_has(ir, "call ptr @mb_regular_make_raw_tagged(i32 0, i32 0, i32 4)")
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
    "fn f() -> Byte { 1.5.to_byte() }", "'Byte(...)' / '.to_byte()' only supports integer arguments in the subset, found Double",
  )
  expect_failure(
    "fn f(x : Int) -> Bytes { Bytes::make(2, x) }", "'Bytes::make' initial value must be a Byte",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Bytes { Bytes::from_array(xs) }", "'Bytes::from_array' requires an Array[Byte], ArrayView[Byte] or MutArrayView[Byte]",
  )
  expect_failure(
    "fn f(n : Int) -> Bytes { n.to_bytes() }", "'.to_bytes()' is only supported on String",
  )
  expect_failure(
    "fn f(s : String) -> Array[Byte] { s.to_array() }", "'.to_array()' is only supported on HashMap, HashSet and Bytes in the subset",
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
  assert_has(riscv_of(source), "moonbit_make_bytes_raw")
  assert_has(aarch64_of(source), "moonbit_make_bytes_raw")
}

///|
test "bytes is_empty covers Bytes and BytesView" {
  let ir = ir_of(
    (
      #|fn f(bs : Bytes) -> Bool {
      #|  bs.is_empty()
      #|}
    ),
  )
  assert_has(ir, "load i32")
  let ir_view = ir_of(
    (
      #|fn f(bs : Bytes) -> Int {
      #|  match bs.get_view(0) {
      #|    Some(v) => if v.is_empty() { 1 } else { 0 }
      #|    None => -1
      #|  }
      #|}
    ),
  )
  assert_has(
    ir_view, "call ptr @mb_regular_make_raw_tagged(i32 0, i32 0, i32 8)",
  )
  assert_has(ir_view, "moonbit_decref")
}

///|
test "bytes makei allocates and calls the init closure per index" {
  let ir = ir_of(
    (
      #|fn f() -> Bytes {
      #|  Bytes::makei(3, (i : Int) => (i + 65).to_byte())
      #|}
    ),
  )
  assert_has(ir, "moonbit_make_bytes_raw")
  assert_has(ir, "mb_regular_make_raw")
  assert_has(ir, "store i8")
  // The closure is dropped after the fill loop.
  assert_has(ir, "moonbit_decref")
}

///|
test "bytes get_view produces an Option[BytesView] with range checks" {
  let ir = ir_of(
    (
      #|fn f(bs : Bytes) -> Int {
      #|  match bs.get_view(1, 3) {
      #|    Some(v) => v.length()
      #|    None => -1
      #|  }
      #|}
    ),
  )
  assert_has(ir, "call ptr @mb_regular_make_raw_tagged(i32 0, i32 0, i32 8)")
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 ")
  // `get_view` borrows the backing Bytes without taking ownership.
  assert_has(ir, "moonbit_decref")
  let ir_default = ir_of(
    (
      #|fn f(bs : Bytes) -> Byte {
      #|  match bs.get_view(1) {
      #|    Some(v) => v[0]
      #|    None => b'?'
      #|  }
      #|}
    ),
  )
  assert_has(ir_default, "load i8")
  assert_has(ir_default, "zext")
}

///|
test "bytes subbytes copies a fresh range and traps out of range" {
  let ir = ir_of(
    (
      #|fn f(bs : Bytes) -> Bytes {
      #|  bs.subbytes(1, 3)
      #|}
    ),
  )
  assert_has(ir, "moonbit_make_bytes_raw")
  assert_has(ir, "store i8")
  assert_has(ir, "mb_abort")
  let ir_default = ir_of(
    (
      #|fn f(bs : Bytes) -> Int {
      #|  bs.subbytes(2).length()
      #|}
    ),
  )
  assert_has(ir_default, "moonbit_make_bytes_raw")
}

///|
test "bytes set writes an i8 payload slot and traps out of range" {
  let ir = ir_of(
    (
      #|fn f() -> Byte {
      #|  let mut bs = b"ab"
      #|  bs.set(0, b'Z')
      #|  bs[0]
      #|}
    ),
  )
  assert_has(ir, "store i8")
  assert_has(ir, "load i8")
  assert_has(ir, "mb_abort")
}

///|
test "bytes view indexing reads through the backing Bytes" {
  let ir = ir_of(
    (
      #|fn f(bs : Bytes) -> Byte {
      #|  match bs.get_view(2) {
      #|    Some(v) => v[0]
      #|    None => b'?'
      #|  }
      #|}
    ),
  )
  assert_has(ir, "load i8")
  assert_has(ir, "zext")
}

///|
test "bytes expansion typing rejects bad shapes" {
  expect_failure(
    "fn f(bs : Bytes) -> Bytes { bs.subbytes(0, 1.5) }", "operand of ''.subbytes()' end': expected Int, found Double",
  )
  expect_failure(
    "fn f(s : String) -> Bytes { s.subbytes(0) }", "'.subbytes()' target: expected a Bytes type",
  )
  expect_failure(
    "fn f(xs : Array[Int]) -> Int { let v = xs.mut_view(start=0)\n  match v.get_view(0) { Some(w) => 0\n    None => 1 } }",
    "'.get_view()' target: expected a Bytes, BytesView, Array, ArrayView, ReadOnlyArray, FixedArray, String or StringView type",
  )
  expect_failure(
    "fn f() -> Bytes { Bytes::makei(3, (i : Int) => i) }", "'Bytes::makei' function must return a Byte",
  )
  expect_failure(
    "fn f() -> Bytes { Bytes::makei(3, (i : Int, j : Int) => b'X') }", "'Bytes::makei' function must take exactly one argument",
  )
  expect_failure(
    "fn f(bs : Bytes) -> Int { bs.set(0, b'X')\n  bs[0] }", "'.set()' receiver 'bs' must be a 'let mut' variable in the subset",
  )
  expect_failure(
    "fn f() -> Int { let mut bs = b\"ab\"\n  bs.set(0, 65)\n  bs[0] }", "argument of '.set': expected Byte, found Int",
  )
  expect_failure(
    "fn f() -> Int { let mut bs = b\"ab\"\n  bs.set(true, b'X')\n  bs[0] }", "operand of 'array index': expected Int, found Bool",
  )
}

///|
test "riscv64 and aarch64 emit the bytes view / subbytes runtime calls" {
  let source =
    #|fn f(bs : Bytes) -> Int {
    #|  match bs.get_view(1) {
    #|    Some(v) => v.length()
    #|    None => bs.subbytes(0).length()
    #|  }
    #|}
  assert_has(riscv_of(source), "mb_regular_make_raw")
  assert_has(riscv_of(source), "moonbit_make_bytes_raw")
  assert_has(aarch64_of(source), "mb_regular_make_raw")
  assert_has(aarch64_of(source), "moonbit_make_bytes_raw")
}
