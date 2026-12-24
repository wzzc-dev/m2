///|
/// Differential twin of `main.mbt` for official `moon`: the same
/// user code with every `#intrinsic` declaration stripped
/// (official `moon` rejects methods on foreign types in user
/// packages). The multi-byte reads go through the public
/// `BytesView::unsafe_read_*` / `Bytes::unsafe_read_*` forms,
/// writes through indexed assignment on `FixedArray[Byte]`,
/// range comparison through `Bytes::range_equal`, views through
/// the public `exact_view` / `clamped_view` / `unsafe_view`
/// methods, and the Array unsafe forms through
/// `Array::unsafe_get` / `Array::unsafe_set` /
/// `Array::unsafe_view` / `unsafe_mut_view`. `verify.sh` builds
/// this with the real `moon` (no `MOONC_OVERRIDE`) and requires
/// the output to match `expected.txt` byte for byte, the same
/// file the shim build must match.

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
  // The same buffer through the public BytesView reads.
  let bv : BytesView = bs.exact_view()
  println(bv.unsafe_read_uint16_le(0).to_string())
  println(bv.unsafe_read_uint16_be(0).to_string())
  println(bv.unsafe_read_uint32_le(1).to_string())
  println(bv.unsafe_read_uint32_be(1).to_string())
  println(bv.unsafe_read_uint64_le(0).to_string())
  println(bv.unsafe_read_uint64_be(0).to_string())
}

fn check_writes() -> Unit {
  let mut fa : FixedArray[Byte] = FixedArray::make(8, b'\x00')
  // Overlapping writes: 32-bit LE at 0, then 16-bit BE at 2.
  fa[0] = Byte(1)
  fa[1] = Byte(2)
  fa[2] = Byte(165)
  fa[3] = Byte(182)
  println(fa[0].to_string())
  println(fa[1].to_string())
  println(fa[2].to_string())
  println(fa[3].to_string())
  println(fa[4].to_string())
  println((fa[0].to_uint() << 24 | fa[1].to_uint() << 16 | fa[2].to_uint() << 8 | fa[3].to_uint()).to_string())
  // A 64-bit LE write covering the whole buffer.
  fa[0] = Byte(1)
  fa[1] = Byte(2)
  fa[2] = Byte(3)
  fa[3] = Byte(4)
  fa[4] = Byte(5)
  fa[5] = Byte(6)
  fa[6] = Byte(7)
  fa[7] = Byte(8)
  println((fa[0].to_uint64() << 56 | fa[1].to_uint64() << 48 | fa[2].to_uint64() << 40 | fa[3].to_uint64() << 32 | fa[4].to_uint64() << 24 | fa[5].to_uint64() << 16 | fa[6].to_uint64() << 8 | fa[7].to_uint64()).to_string())
  println((fa[4].to_uint() | fa[5].to_uint() << 8 | fa[6].to_uint() << 16 | fa[7].to_uint() << 24).to_string())
  // 16-bit LE and 32-bit BE at an offset.
  fa[1] = Byte(18)
  fa[2] = Byte(17)
  fa[3] = Byte(34)
  fa[4] = Byte(51)
  fa[5] = Byte(68)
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
  println(a.range_equal(b, start=0, other_start=0, len=3).to_string())
  println(a.range_equal(b, start=3, other_start=3, len=3).to_string())
  println(a.range_equal(c, start=0, other_start=0, len=3).to_string())
  // Zero-length ranges at the buffer end always compare equal.
  println(a.range_equal(b, start=6, other_start=6, len=0).to_string())
  println(a.range_equal(b, start=0, other_start=0, len=0).to_string())
  // A window into `a` against the corresponding window into `b`.
  println(a.range_equal(b, start=1, other_start=1, len=4).to_string())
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
