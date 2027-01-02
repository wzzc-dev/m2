///|
/// The prelude re-exports `Buffer` (core `moonbitlang/core/buffer`)
/// as a bare name, but a package that only imports `json` (which
/// itself imports `buffer`) never imports the buffer package
/// directly. The bare spelling `Buffer(capacity=8)` and dot calls
/// on the result must still resolve to the real buffer
/// declarations, and `@buffer.Buffer(...)` inside an imported
/// package must route through its nested-import method index
/// instead of falling through to enum construction.
let buffer_pkg_fixture : String =
  #|struct Buffer {
  #|  mut data : FixedArray[Byte]
  #|  mut len : Int32
  #|}
  #|
  #|pub fn Buffer::Buffer(capacity~ : Int32 = 0) -> Buffer {
  #|  { data: FixedArray::make(capacity, b'\x00'), len: 0, }
  #|}
  #|
  #|pub fn Buffer::write_uint64_le(self : Buffer, value : UInt64) -> Unit {
  #|  let data = self.data
  #|  let offset = self.len
  #|  data.unsafe_set(offset, value.to_byte())
  #|  data.unsafe_set(offset + 1, (value >> 8).to_byte())
  #|  data.unsafe_set(offset + 2, (value >> 16).to_byte())
  #|  data.unsafe_set(offset + 3, (value >> 24).to_byte())
  #|  data.unsafe_set(offset + 4, (value >> 32).to_byte())
  #|  data.unsafe_set(offset + 5, (value >> 40).to_byte())
  #|  data.unsafe_set(offset + 6, (value >> 48).to_byte())
  #|  data.unsafe_set(offset + 7, (value >> 56).to_byte())
  #|  self.len += 8
  #|}
  #|
  #|pub fn Buffer::to_bytes(self : Buffer) -> Bytes {
  #|  Bytes::from_array(self.data[0:self.len])
  #|}

let json_pkg_fixture : String =
  #|import { "moonbitlang/core/buffer" }
  #|
  #|pub fn make_buffer() -> Bytes {
  #|  let buffer = @buffer.Buffer(capacity=4)
  #|  buffer.to_bytes()
  #|}

// A non-synthesized intermediate package: `moonbitlang/core/json`
// is synthesized by the frontend (its declarations never merge),
// so the qualified-constructor routing is exercised through this
// package instead.
let mid_pkg_fixture : String =
  #|import { "moonbitlang/core/buffer" }
  #|
  #|pub fn make_buffer() -> Bytes {
  #|  let buffer = @buffer.Buffer(capacity=4)
  #|  buffer.to_bytes()
  #|}

test "bare Buffer via a transitive import resolves to the buffer package" {
  let source =
    #|import { "moonbitlang/core/json" }
    #|
    #|fn to_le_bytes_local(self : Double) -> Bytes {
    #|  let buf = Buffer(capacity=8)
    #|  buf.write_uint64_le(self.reinterpret_as_uint64())
    #|  buf.to_bytes()
    #|}
  let ir = @frontend.compile_ir_with_imports(
    source,
    Map([
      ("moonbitlang/core/buffer", buffer_pkg_fixture),
      ("moonbitlang/core/json", json_pkg_fixture),
    ]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "to_le_bytes_local")
  assert_has(ir, "buffer__Buffer__Buffer")
  assert_has(ir, "buffer__Buffer__write_uint64_le")
  assert_has(ir, "buffer__Buffer__to_bytes")
}

test "qualified @buffer.Buffer inside an imported package merges the declarations" {
  let source =
    #|import { "wzzc-dev/mid" }
    #|
    #|fn f() -> Bytes { @mid.make_buffer() }
  let ir = @frontend.compile_ir_with_imports(
    source,
    Map([
      ("moonbitlang/core/buffer", buffer_pkg_fixture),
      ("wzzc-dev/mid", mid_pkg_fixture),
    ]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define ptr @f()")
  assert_has(ir, "mid__make_buffer")
  assert_has(ir, "buffer__Buffer__Buffer")
}

// Regression: `UInt64::to_byte` on a 64-bit value must truncate
// to the i32 container before the low-8-bits mask; masking an
// i64 value with an i32 constant is an IR type error.
test "UInt64::to_byte truncates to the low byte" {
  let source =
    #|struct Buffer {
    #|  mut data : FixedArray[Byte]
    #|  mut len : Int32
    #|}
    #|
    #|pub fn f(self : Buffer, value : UInt64) -> Unit {
    #|  self.data.unsafe_set(0, value.to_byte())
    #|}
  let _ = @frontend.compile_ir(source) catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}
