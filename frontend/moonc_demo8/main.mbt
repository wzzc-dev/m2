///|
/// Stage-4b-2 acceptance demo for the `frontend/cmd/moonc` shim:
/// the 24 bytes/unsafe-class `#intrinsic` declarations from
/// `moonbitlang/core/builtin` — the six `%bytes.unsafe_read_uint*`
/// reads on `Bytes` plus the six private `fixedarray_read_*`
/// helpers, the six `%bytes.unsafe_write_uint*` writes on
/// `FixedArray[Byte]`, `%bytes.unsafe_range_equal`, the five view
/// intrinsics (`%bytes.view`, `%bytesview.view`,
/// `%bytes.clamped_view`, `%bytesview.clamped_view`,
/// `%bytesview.unsafe_view`), `%bytesview.get_opt`, and the five
/// Array/MutArrayView unsafe forms (`%array.unsafe_get`,
/// `%array.unsafe_set`, `%array.unsafe_view`,
/// `%array.unsafe_mut_view`, `%mutarrayview.unsafe_mut_view`).
/// Every fallback body below is deliberately unrepresentable in
/// the subset (`0` / `None` / `self`); the frontend synthesizes
/// the body from the intrinsic name and receiver instead.
///
/// Official `moon` cannot compile `#intrinsic` declarations in a
/// user package (methods on foreign types are rejected), so
/// `verify.sh` runs the differential against `main_diff.mbt`: the
/// same user code with the intrinsic declarations stripped and
/// the operations expressed through the public checked forms
/// (`BytesView::unsafe_read_*`, `Bytes::range_equal`, the
/// `exact_view` / `clamped_view` / `unsafe_view` /
/// `unsafe_mut_view` methods, `Array::unsafe_get` /
/// `Array::unsafe_set`, `BytesView::get`), whose result must
/// match `expected.txt` byte for byte.

// -- %bytes.unsafe_read_uint* (Bytes) --

#intrinsic("%bytes.unsafe_read_uint16_le")
pub fn Bytes::unsafe_read_uint16_le(bytes : Bytes, index : Int32) -> UInt16 {
  0
}

#intrinsic("%bytes.unsafe_read_uint16_be")
pub fn Bytes::unsafe_read_uint16_be(bytes : Bytes, index : Int32) -> UInt16 {
  0
}

#intrinsic("%bytes.unsafe_read_uint32_le")
pub fn Bytes::unsafe_read_uint32_le(bytes : Bytes, index : Int32) -> UInt32 {
  0
}

#intrinsic("%bytes.unsafe_read_uint32_be")
pub fn Bytes::unsafe_read_uint32_be(bytes : Bytes, index : Int32) -> UInt32 {
  0
}

#intrinsic("%bytes.unsafe_read_uint64_le")
pub fn Bytes::unsafe_read_uint64_le(bytes : Bytes, index : Int32) -> UInt64 {
  0
}

#intrinsic("%bytes.unsafe_read_uint64_be")
pub fn Bytes::unsafe_read_uint64_be(bytes : Bytes, index : Int32) -> UInt64 {
  0
}

// -- %bytes.unsafe_read_uint* (private fixedarray_read_* helpers) --

#intrinsic("%bytes.unsafe_read_uint16_le")
fn fixedarray_read_uint16_le(bytes : FixedArray[Byte], index : Int32) -> UInt16 {
  0
}

#intrinsic("%bytes.unsafe_read_uint16_be")
fn fixedarray_read_uint16_be(bytes : FixedArray[Byte], index : Int32) -> UInt16 {
  0
}

#intrinsic("%bytes.unsafe_read_uint32_le")
fn fixedarray_read_uint32_le(bytes : FixedArray[Byte], index : Int32) -> UInt32 {
  0
}

#intrinsic("%bytes.unsafe_read_uint32_be")
fn fixedarray_read_uint32_be(bytes : FixedArray[Byte], index : Int32) -> UInt32 {
  0
}

#intrinsic("%bytes.unsafe_read_uint64_le")
fn fixedarray_read_uint64_le(bytes : FixedArray[Byte], index : Int32) -> UInt64 {
  0
}

#intrinsic("%bytes.unsafe_read_uint64_be")
fn fixedarray_read_uint64_be(bytes : FixedArray[Byte], index : Int32) -> UInt64 {
  0
}

// -- %bytes.unsafe_write_uint* (FixedArray[Byte]) --

#intrinsic("%bytes.unsafe_write_uint16_le")
pub fn FixedArray::unsafe_write_uint16_le(bytes : FixedArray[Byte], index : Int32, value : UInt16) -> Unit {
  ()
}

#intrinsic("%bytes.unsafe_write_uint16_be")
pub fn FixedArray::unsafe_write_uint16_be(bytes : FixedArray[Byte], index : Int32, value : UInt16) -> Unit {
  ()
}

#intrinsic("%bytes.unsafe_write_uint32_le")
pub fn FixedArray::unsafe_write_uint32_le(bytes : FixedArray[Byte], index : Int32, value : UInt32) -> Unit {
  ()
}

#intrinsic("%bytes.unsafe_write_uint32_be")
pub fn FixedArray::unsafe_write_uint32_be(bytes : FixedArray[Byte], index : Int32, value : UInt32) -> Unit {
  ()
}

#intrinsic("%bytes.unsafe_write_uint64_le")
pub fn FixedArray::unsafe_write_uint64_le(bytes : FixedArray[Byte], index : Int32, value : UInt64) -> Unit {
  ()
}

#intrinsic("%bytes.unsafe_write_uint64_be")
pub fn FixedArray::unsafe_write_uint64_be(bytes : FixedArray[Byte], index : Int32, value : UInt64) -> Unit {
  ()
}

// -- %bytes.unsafe_range_equal --

#intrinsic("%bytes.unsafe_range_equal")
pub fn Bytes::unsafe_range_equal(self : Bytes, start~ : Int32, other : Bytes, other_start~ : Int32, len~ : Int32) -> Bool {
  true
}

// -- view intrinsics --

#intrinsic("%bytes.view")
pub fn Bytes::exact_view(self : Bytes, start~ : Int32 = 0, end? : Int32) -> BytesView {
  self
}

#intrinsic("%bytesview.view")
pub fn BytesView::exact_view(self : BytesView, start~ : Int32 = 0, end? : Int32) -> BytesView {
  self
}

#intrinsic("%bytes.clamped_view")
pub fn Bytes::clamped_view(self : Bytes, start~ : Int32 = 0, end? : Int32) -> BytesView {
  self
}

#intrinsic("%bytesview.clamped_view")
pub fn BytesView::clamped_view(self : BytesView, start~ : Int32 = 0, end? : Int32) -> BytesView {
  self
}

#intrinsic("%bytesview.unsafe_view")
pub fn BytesView::unsafe_view(self : BytesView, start~ : Int32, end~ : Int32) -> BytesView {
  self
}

// -- %bytesview.get_opt --

#intrinsic("%bytesview.get_opt")
pub fn BytesView::get(self : BytesView, index : Int32) -> Byte? {
  None
}

// -- %array.unsafe_get / %array.unsafe_set / %array.unsafe_view --

#intrinsic("%array.unsafe_get")
pub fn[T] Array::unsafe_get(self : Array[T], idx : Int32) -> T {
  self[0]
}

#intrinsic("%array.unsafe_set")
pub fn[T] Array::unsafe_set(self : Array[T], idx : Int32, val : T) -> Unit {
  ()
}

#intrinsic("%array.unsafe_view")
pub fn[T] Array::unsafe_view(self : Array[T], start~ : Int32, end~ : Int32) -> ArrayView[T] {
  self[0:0]
}

#intrinsic("%array.unsafe_mut_view")
pub fn[T] Array::unsafe_mut_view(self : Array[T], start~ : Int32, end~ : Int32) -> MutArrayView[T] {
  self[0:0]
}

#intrinsic("%mutarrayview.unsafe_mut_view")
pub fn[T] MutArrayView::unsafe_mut_view(self : MutArrayView[T], start~ : Int32, end~ : Int32) -> MutArrayView[T] {
  self[0:0]
}

fn check_reads() -> Unit {
  // Bytes 0x01 0x02 0x03 0x04 0x05 0x06 0x07 0x08.
  let bs : Bytes = b"\x01\x02\x03\x04\x05\x06\x07\x08"
  println(bs.unsafe_read_uint16_le(0).to_string())
  println(bs.unsafe_read_uint16_be(0).to_string())
  println(bs.unsafe_read_uint32_le(0).to_string())
  println(bs.unsafe_read_uint32_be(0).to_string())
  println(bs.unsafe_read_uint64_le(0).to_string())
  println(bs.unsafe_read_uint64_be(0).to_string())
  // Offset reads: bytes 2..4 are 0x03 0x04.
  println(bs.unsafe_read_uint16_le(2).to_string())
  println(bs.unsafe_read_uint16_be(2).to_string())
  // The same buffer through the private FixedArray helpers.
  let mut fa : FixedArray[Byte] = FixedArray::make(8, b'\x00')
  fa[0] = Byte(1)
  fa[1] = Byte(2)
  fa[2] = Byte(3)
  fa[3] = Byte(4)
  fa[4] = Byte(5)
  fa[5] = Byte(6)
  fa[6] = Byte(7)
  fa[7] = Byte(8)
  println(fixedarray_read_uint16_le(fa, 0).to_string())
  println(fixedarray_read_uint16_be(fa, 0).to_string())
  println(fixedarray_read_uint32_le(fa, 1).to_string())
  println(fixedarray_read_uint32_be(fa, 1).to_string())
  println(fixedarray_read_uint64_le(fa, 0).to_string())
  println(fixedarray_read_uint64_be(fa, 0).to_string())
}

fn check_writes() -> Unit {
  let mut fa : FixedArray[Byte] = FixedArray::make(8, b'\x00')
  // Overlapping writes: 32-bit LE at 0, then 16-bit BE at 2.
  FixedArray::unsafe_write_uint32_le(fa, 0, 0x04030201U)
  FixedArray::unsafe_write_uint16_be(fa, 2, 0xA5B6)
  println(fa[0].to_string())
  println(fa[1].to_string())
  println(fa[2].to_string())
  println(fa[3].to_string())
  println(fa[4].to_string())
  println(fixedarray_read_uint32_be(fa, 0).to_string())
  // A 64-bit LE write covering the whole buffer.
  FixedArray::unsafe_write_uint64_le(fa, 0, 0x0807060504030201UL)
  println(fixedarray_read_uint64_be(fa, 0).to_string())
  println(fixedarray_read_uint32_le(fa, 4).to_string())
  // 16-bit LE and 32-bit BE at an offset.
  FixedArray::unsafe_write_uint16_le(fa, 1, 0x3412)
  FixedArray::unsafe_write_uint32_be(fa, 2, 0x11223344U)
  println(fa[1].to_string())
  println(fa[2].to_string())
  println(fa[3].to_string())
  println(fa[4].to_string())
  println(fa[5].to_string())
}

fn check_range_equal() -> Unit {
  let a : Bytes = b"abcdef"
  let b : Bytes = b"abcdef"
  let c : Bytes = b"bcdefg"
  // "abc" vs "abc"; "def" vs "def" shifted; "abc" vs "bcd".
  println(a.unsafe_range_equal(start=0, b, other_start=0, len=3).to_string())
  println(a.unsafe_range_equal(start=3, b, other_start=3, len=3).to_string())
  println(a.unsafe_range_equal(start=0, c, other_start=0, len=3).to_string())
  // Zero-length ranges at the buffer end always compare equal.
  println(a.unsafe_range_equal(start=6, b, other_start=6, len=0).to_string())
  println(a.unsafe_range_equal(start=0, b, other_start=0, len=0).to_string())
  // A window into `a` against the corresponding window into `b`.
  println(a.unsafe_range_equal(start=1, b, other_start=1, len=4).to_string())
}

fn check_views() -> Unit {
  let bs : Bytes = b"abcdef"
  // Bytes::exact_view then BytesView::exact_view (relative offsets).
  let v = bs.exact_view(start=1, end=5)
  println(v.length().to_string())
  println(v[0].to_string())
  println(v[3].to_string())
  let w = v.exact_view(start=1, end=3)
  println(w.length().to_string())
  println(w[0].to_string())
  // Boundary exact_view: whole buffer, and an empty view at the end.
  println(bs.exact_view().length().to_string())
  println(bs.exact_view(start=6, end=6).length().to_string())
  // Bytes::clamped_view clamps overshooting bounds.
  println(bs.clamped_view(start=4, end=99).length().to_string())
  println(bs.clamped_view(start=4, end=2).length().to_string())
  println(bs.clamped_view(start=-1, end=2).length().to_string())
  // BytesView::clamped_view clamps relative to the view.
  println(v.clamped_view(start=2, end=99).length().to_string())
  println(v.clamped_view(start=3, end=1).length().to_string())
  // BytesView::unsafe_view rebases onto the parent window.
  let u = v.unsafe_view(start=1, end=3)
  println(u.length().to_string())
  println(u[0].to_string())
  println(u[1].to_string())
  // BytesView::get: in range, then out of range.
  match v.get(0) {
    Some(byte) => println(byte.to_string())
    None => println("none")
  }
  match v.get(4) {
    Some(byte) => println(byte.to_string())
    None => println("none")
  }
}

fn check_arrays() -> Unit {
  let mut xs : Array[Int32] = [10, 20, 30, 40]
  // Array::unsafe_get / unsafe_set through the intrinsic forms.
  println(xs.unsafe_get(1).to_string())
  xs.unsafe_set(1, 99)
  println(xs[1].to_string())
  // Array::unsafe_view: an immutable window, then a writable
  // unsafe_mut_view through the same window.
  let av = xs.unsafe_view(start=1, end=3)
  println(av.length().to_string())
  println(av[0].to_string())
  println(av[1].to_string())
  let mut mv = xs.unsafe_mut_view(start=2, end=4)
  mv.unsafe_set(0, 77)
  println(xs[2].to_string())
  println(mv[0].to_string())
  // MutArrayView::unsafe_mut_view rebases a writable window.
  let mv2 = mv.unsafe_mut_view(start=1, end=2)
  mv2.unsafe_set(0, 88)
  println(xs[3].to_string())
  println(mv2[0].to_string())
}

fn main {
  check_reads()
  check_writes()
  check_range_equal()
  check_views()
  check_arrays()
}
