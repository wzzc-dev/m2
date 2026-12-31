///|
test "bytes spread prefix matches BOM bytes on BytesView and binds rest" {
  let source =
    #|fn drop_bom(bytes : BytesView) -> Int {
    #|  if bytes is [.. b"\xff\xfe", .. rest] {
    #|    rest.length()
    #|  } else {
    #|    0
    #|  }
    #|}
    #|fn main {
    #|  let bs = b"\xff\xfe\x00\x41"
    #|  let v : BytesView = bs[0:4]
    #|  let _ = drop_bom(v)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "bytes spread prefix in match on Bytes binds rest after the literal bytes" {
  let source =
    #|fn tail_len(bs : Bytes) -> Int {
    #|  match bs {
    #|    [.. b"\xfe\xff", .. rest] => rest.length()
    #|    _ => 0
    #|  }
    #|}
    #|fn main {
    #|  let _ = tail_len(b"\xfe\xff\x01\x02\x03")
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define")
}

///|
test "bytes spread prefix mixed with a fixed-width integer prefix" {
  let source =
    #|fn read_after_marker(bs : Bytes) -> Int {
    #|  match bs {
    #|    [u16be(code), .. b"\x00", .. rest] => rest.length()
    #|    _ => 0
    #|  }
    #|}
    #|fn main {
    #|  let _ = read_after_marker(b"\x00\x41\x00\x01\x02")
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define")
}

///|
test "aliased bitstring integer prefix binds the alias at the decoded type" {
  let source =
    #|fn decode_pair(v : BytesView) -> UInt16 {
    #|  match v {
    #|    [u16le(0xD800..<=0xDBFF as higher), u16le(0xDC00..<=0xDFFF as lower), .. rest] => higher + lower
    #|    _ => 0
    #|  }
    #|}
    #|fn main {
    #|  let bs = b"\x00\xd8\x00\xdc\x00\x41"
    #|  let v : BytesView = bs[0:6]
    #|  let _ = decode_pair(v)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "bytes spread in suffix is still rejected" {
  let source =
    #|fn walk(bs : Bytes) -> Int {
    #|  match bs {
    #|    [.. b"\xff", .., b"\x00"] => 1
    #|    _ => 0
    #|  }
    #|}
  expect_failure(source, "byte patterns with suffix are not supported")
}
