///|
/// `Array[Bytes]` (and the other counted heap-object element types)
/// extract and lower as reference-array elements, like
/// `Array[String]`: core `lexbuf` stores its chunks in an
/// `Array[Bytes]`.
test "Array[Bytes] field extracts and lowers as a ref array" {
  let source =
    #|priv struct Chunks {
    #|  mut chunks : Array[Bytes]
    #|  mut total : Int32
    #|}
    #|
    #|fn Chunks::Chunks() -> Chunks {
    #|  { chunks: [], total: 0 }
    #|}
    #|
    #|fn Chunks::push(self : Chunks, chunk : Bytes) -> Unit {
    #|  self.chunks.push(chunk)
    #|  self.total += chunk.length()
    #|}
    #|
    #|fn use_chunks(xs : Array[Byte], ys : Array[Byte]) -> Int32 {
    #|  let mut c = Chunks()
    #|  c.push(Bytes::from_array(xs))
    #|  c.push(Bytes::from_array(ys))
    #|  c.total
    #|}
  let ir = ir_of(source)
  assert_has(ir, "moonbit_make_ref_array_raw")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Array[Bytes] literal and index read back" {
  let source =
    #|fn first_len(xs : Array[Byte], ys : Array[Byte]) -> Int32 {
    #|  let chunks : Array[Bytes] = [Bytes::from_array(xs), Bytes::from_array(ys)]
    #|  chunks[0].length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "moonbit_make_ref_array_raw")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Array field clear empties the shell in place" {
  // `self.chunks.clear()` on a `mut Array[Bytes]` field (lexbuf):
  // the shell's `buf` is replaced with an empty ref payload and
  // `len` zeroed, with no store-back into the struct.
  let source =
    #|priv struct Chunks {
    #|  mut chunks : Array[Bytes]
    #|  mut total : Int32
    #|}
    #|
    #|fn Chunks::Chunks() -> Chunks {
    #|  { chunks: [], total: 0 }
    #|}
    #|
    #|fn Chunks::clear(self : Chunks) -> Unit {
    #|  self.chunks.clear()
    #|}
    #|
    #|fn use_chunks() -> Int32 {
    #|  let mut c = Chunks()
    #|  c.clear()
    #|  c.chunks.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "moonbit_make_ref_array_raw")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Array[BytesView] and Array[StringView] extract" {
  let source =
    #|priv struct Views {
    #|  mut bvs : Array[BytesView]
    #|  mut svs : Array[StringView]
    #|}
    #|
    #|fn Views::Views() -> Views {
    #|  { bvs: [], svs: [] }
    #|}
    #|
    #|fn use_views() -> Int32 {
    #|  let v = Views()
    #|  v.bvs.length() + v.svs.length()
    #|}
  let _ = ir_of(source)
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
