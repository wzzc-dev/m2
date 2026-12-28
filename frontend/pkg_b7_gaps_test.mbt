///|
/// Tests for the frontend gaps unblocked by core package batch 7
/// (`compress/flate` and its `buffer`/`debug`/`float`/`int16`/
/// `json`/`lexbuf`/`simd` dependency surface). Each test pins one
/// gap class against a minimal source shape taken from the pinned
/// core checkout; the whole-package merged compiles stay blocked
/// only by `lexscan`, `#derive` and `Iter`-typed parameters (see
/// the worker report for item 514).

///|
test "pkg-b7: Bytes, StringView and V128 are valid Array elements" {
  let _ = ir_of(
    (
      #|fn f(xs : Array[Bytes]) -> Int { xs.length() }
      #|fn g(xs : Array[StringView]) -> Int { xs.length() }
      #|fn h(xs : Array[V128]) -> Int { xs.length() }
      #|fn k(xs : FixedArray[Bytes]) -> Int { xs.length() }
      #|fn m(xs : ArrayView[StringView]) -> Int { xs.length() }
      #|fn n(xs : UninitializedArray[V128]) -> Int { xs.length() }
    ),
  )
}

///|
test "pkg-b7: Array::clear on a field receiver truncates the len shell" {
  let _ = ir_of(
    (
      #|struct Sink { mut chunks : Array[Int] }
      #|fn f(s : Sink) -> Int {
      #|  s.chunks.clear()
      #|  s.chunks.length()
      #|}
    ),
  )
}

///|
test "pkg-b7: UInt64::to_byte masks the low 8 bits" {
  let _ = ir_of(
    (
      #|fn f(w : UInt64) -> Byte {
      #|  w.to_byte()
      #|}
    ),
  )
}

///|
test "pkg-b7: u8_lane shape: if-selected UInt64 shifted and masked" {
  let _ = ir_of(
    (
      #|fn lo(v : V128) -> UInt64 = "%v128.lo"
      #|fn hi(v : V128) -> UInt64 = "%v128.hi"
      #|fn u8_lane(value : V128, lane : Int32) -> Byte {
      #|  let word = if lane < 8 { lo(value) } else { hi(value) }
      #|  ((word >> (lane % 8 * 8)) & 0xffUL).to_byte()
      #|}
    ),
  )
}

///|
test "pkg-b7: iterator-form for loop with valued break" {
  let _ = ir_of(
    (
      #|fn f(current : Int, required : Int) -> Int {
      #|  for space = current {
      #|    if space >= required { break space }
      #|    let next = space * 2
      #|    if next <= space { break required }
      #|    continue next
      #|  }
      #|}
    ),
  )
}

///|
test "pkg-b7: C-style for with no condition and valued break" {
  let _ = ir_of(
    (
      #|fn f(current : Int, required : Int) -> Int {
      #|  for space = current;; {
      #|    if space >= required { break space }
      #|    continue space * 2
      #|  }
      #|}
    ),
  )
}

///|
test "pkg-b7: Int32::max / Int32::min" {
  let _ = ir_of(
    (
      #|fn f(a : Int, b : Int) -> Int { a.max(b) }
      #|fn g(a : Int, b : Int) -> Int { a.min(b) }
    ),
  )
}

///|
test "pkg-b7: Int32::ctz and Int32::popcnt" {
  let _ = ir_of(
    (
      #|fn f(a : Int) -> Int { a.ctz() }
      #|fn g(a : Int) -> Int { a.popcnt() }
    ),
  )
}

///|
test "pkg-b7: UInt16 and Byte conversions to UInt / UInt16" {
  let _ = ir_of(
    (
      #|fn f(a : UInt16) -> UInt { a.to_uint() }
      #|fn g(a : UInt32) -> UInt16 { a.to_uint16() }
      #|fn h(a : Byte) -> UInt16 { a.to_uint16() }
      #|fn k(a : Int) -> UInt16 { a.to_uint16() }
    ),
  )
}

///|
test "pkg-b7: Double conversions and is_finite" {
  let _ = ir_of(
    (
      #|fn f(a : Double) -> Int { a.to_int() }
      #|fn g(a : Double) -> Int64 { a.to_int64() }
      #|fn h(a : Double) -> UInt { a.to_uint() }
      #|fn k(a : Double) -> UInt64 { a.to_uint64() }
      #|fn m(a : Double) -> Bool { a.is_finite() }
    ),
  )
}

///|
test "pkg-b7: Float::from_* qualified conversions" {
  let _ = ir_of(
    (
      #|fn f(a : Int) -> Float { Float::from_int(a) }
      #|fn g(a : Double) -> Float { Float::from_double(a) }
      #|fn h(a : UInt) -> Float { Float::from_uint(a) }
      #|fn k(a : Int64) -> Float { Float::from_int64(a) }
    ),
  )
}

///|
test "pkg-b7: UInt64(x) identity constructor" {
  let _ = ir_of(
    (
      #|fn f() -> UInt64 { UInt64(0) }
      #|fn g() -> Int64 { Int64(0) }
    ),
  )
}

///|
test "pkg-b7: Int64/Int32/UInt32 to_int" {
  let _ = ir_of(
    (
      #|fn f(a : Int64) -> Int { a.to_int() }
      #|fn g(a : Int) -> Int { a.to_int() }
      #|fn h(a : UInt) -> Int { a.to_int() }
    ),
  )
}

///|
test "pkg-b7: UL literals in 32/16/8-bit contexts truncate" {
  let _ = ir_of(
    (
      #|fn f(a : UInt) -> UInt { a | 0xffUL }
      #|fn g(a : UInt16) -> UInt16 { a | 0xffUL }
      #|fn h(a : Byte) -> Byte { a & 0x0fUL }
      #|fn k(a : Int) -> Int { a & 0xffUL }
    ),
  )
}

///|
test "pkg-b7: String slice s[start:end] yields a StringView" {
  let _ = ir_of(
    (
      #|fn f(s : String) -> StringView { s[1:3] }
      #|fn g(s : StringView) -> StringView { s[:2] }
    ),
  )
}

///|
test "pkg-b7: impl Show for Float uses StringBuilder via an impl body" {
  let _ = ir_of(
    (
      #|impl Show for Float with fn to_string(self) -> String {
      #|  let builder = StringBuilder(capacity=16)
      #|  builder.write_string("f")
      #|  builder.to_string()
      #|}
    ),
  )
}

///|
test "pkg-b7: Hash::hash_combine impl synthesizes the Hasher" {
  let _ = ir_of(
    (
      #|pub fn Int16::to_int(self : Int16) -> Int = "%i16_to_i32"
      #|impl Hash for Int16 with fn hash_combine(self, hasher) {
      #|  hasher.combine_int(self.to_int())
      #|}
    ),
  )
}

///|
test "pkg-b7: qualified builtin scalar impl heads stay bare" {
  let _ = ir_of(
    (
      #|pub fn Int16::to_int(self : Int16) -> Int = "%i16_to_i32"
      #|pub fn Int16::reinterpret_from_int(x : Int) -> Int16 = "%i32_to_i16"
      #|impl Add for @int16.Int16 with fn add(self, other) -> @int16.Int16 {
      #|  Int16::reinterpret_from_int(self.to_int() + other.to_int())
      #|}
    ),
  )
}

///|
test "pkg-b7: Iter(f) direct call and empty iterator return spine" {
  let _ = ir_of(
    (
      #|fn f() -> Iter[Int] {
      #|  let mut n = Some(0)
      #|  Iter(() => {
      #|    match n {
      #|      Some(v) => { n = None; Some(v) }
      #|      None => None
      #|    }
      #|  })
      #|}
    ),
  )
}

///|
test "pkg-b7: valued continue in an iterator-form for loop" {
  let _ = ir_of(
    (
      #|fn f(n : Int) -> Int {
      #|  let mut total = 0
      #|  for i = 0 {
      #|    if i >= n { break total }
      #|    total += i
      #|    continue i + 1
      #|  }
      #|}
    ),
  )
}
