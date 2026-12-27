///|
test "u32be pattern decodes big-endian word from Bytes" {
  let source =
    #|fn read_word(bs : Bytes) -> UInt {
    #|  match bs {
    #|    [u32be(word), ..] => word
    #|    _ => 0
    #|  }
    #|}
    #|fn main {
    #|  let _ = read_word(b"\x01\x02\x03\x04")
    #|}
  let _ = ir_of(source)
}

///|
test "u32be and u32be patterns on a BytesView slice" {
  let source =
    #|fn read_view(v : BytesView) -> UInt {
    #|  match v {
    #|    [u32be(hi), u32be(lo), ..] => hi + lo
    #|    _ => 0
    #|  }
    #|}
    #|fn main {
    #|  let bs = b"\x01\x02\x03\x04\x05\x06\x07\x08"
    #|  let v : BytesView = bs[0:8]
    #|  let _ = read_view(v)
    #|}
  let _ = ir_of(source)
}
