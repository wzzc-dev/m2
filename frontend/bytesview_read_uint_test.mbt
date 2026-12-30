///|
test "BytesView::unsafe_read_uint* declared methods route through the declaration" {
  // core `BytesView::unsafe_read_uint*` are ordinary `Type::method`
  // declarations (they delegate to `Bytes::unsafe_read_uint*`
  // through `bytes()` with `start() + index`), not the
  // `#intrinsic("%bytes.unsafe_read_uint*")` builtin. A dot call on
  // a BytesView receiver must resolve against the declaration
  // instead of the Bytes/FixedArray[Byte] intrinsic node.
  let source =
    #|#intrinsic("%bytes.unsafe_read_uint64_le")
    #|pub fn Bytes::unsafe_read_uint64_le(bytes : Bytes, index : Int32) -> UInt64 { 0 }
    #|pub fn BytesView::unsafe_read_uint64_le(bytes : BytesView, index : Int32) -> UInt64 {
    #|  bytes.bytes().unsafe_read_uint64_le(bytes.start() + index)
    #|}
    #|pub fn BytesView::bytes(self : BytesView) -> Bytes { b"" }
    #|pub fn BytesView::start(self : BytesView) -> Int32 { 0 }
    #|fn read_from_view(view : BytesView) -> UInt64 { view.unsafe_read_uint64_le(0) }
  let ir = ir_of(source)
  assert_has(ir, "define i64 @read_from_view(ptr %view)")
  assert_has(ir, "call i64 @BytesView__unsafe_read_uint64_le")
  assert_has(ir, "define i64 @BytesView__unsafe_read_uint64_le(ptr %bytes, i32 %index)")
}

///|
test "Bytes::unsafe_read_uint* on a Bytes receiver still uses the intrinsic" {
  let source =
    #|#intrinsic("%bytes.unsafe_read_uint32_le")
    #|pub fn Bytes::unsafe_read_uint32_le(bytes : Bytes, index : Int32) -> UInt32 { 0 }
    #|fn read_from_bytes(bs : Bytes) -> UInt32 { bs.unsafe_read_uint32_le(0) }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @read_from_bytes(ptr %bs)")
  assert_has(ir, "call i32 @mb_bytes_read_32le")
}
