///|
/// Little-endian bitstring constr patterns (`u16le`,
/// `v128le`) against a `BytesView` scrutinee, as used by core
/// `encoding/utf16.mbt`.
test "u16le pattern decodes a little-endian word from BytesView" {
  let source =
    #|fn read_half(v : BytesView) -> UInt16 {
    #|  match v {
    #|    [u16le(word), ..] => word
    #|    _ => 0
    #|  }
    #|}
    #|fn main {
    #|  let bs = b"\x34\x12\x78\x56"
    #|  let _ = read_half(bs[0:4])
    #|}
  let _ = ir_of(source)
}

///|
test "u32le pattern decodes a little-endian word from a slice" {
  let source =
    #|fn read_word(v : BytesView) -> UInt {
    #|  match v {
    #|    [u32le(word), ..] => word
    #|    _ => 0
    #|  }
    #|}
    #|fn main {
    #|  let bs = b"\x78\x56\x34\x12\x00"
    #|  let _ = read_word(bs[0:5])
    #|}
  let _ = ir_of(source)
}

///|
test "u64le pattern decodes a little-endian word from a slice" {
  let source =
    #|fn read_word(v : BytesView) -> UInt64 {
    #|  match v {
    #|    [u64le(word), ..] => word
    #|    _ => 0
    #|  }
    #|}
    #|fn main {
    #|  let bs = b"\x01\x02\x03\x04\x05\x06\x07\x08"
    #|  let _ = read_word(bs[0:8])
    #|}
  let _ = ir_of(source)
}

///|
test "v128le pattern binds a 16-byte vector from BytesView" {
  let source =
    #|fn read_block(v : BytesView) -> Int {
    #|  match v {
    #|    [v128le(block), ..] => 1
    #|    _ => 0
    #|  }
    #|}
    #|fn main {
    #|  let bs = b"\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10"
    #|  let _ = read_block(bs[0:16])
    #|}
  let _ = ir_of(source)
}
