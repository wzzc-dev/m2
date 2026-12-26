///|
/// `#intrinsic` declarations: A/B-class mapping, receiver-strict
/// rejection, and fallback-body suppression. Synthesized
/// functions keep the declaration's fallback body out of the
/// pipeline entirely, so the sources below use bodies the subset
/// could never represent (`self.len`, `None` for `T?`).
test "intrinsic %array.length synthesizes a length body, fallback ignored" {
  let source =
    #|#intrinsic("%array.length")
    #|pub fn[T] Array::length(self : Array[T]) -> Int32 {
    #|  self.len
    #|}
    #|fn len_of(xs : Array[Int]) -> Int {
    #|  let xs = xs
    #|  xs.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Array__length__Int(ptr %self)")
  // The synthesized `SLength` body reads the header `meta` field
  // directly (no runtime helper).
  assert_not_has(ir, "mb_array_length")
}

///|
test "intrinsic %array.get synthesizes an index read" {
  let source =
    #|#intrinsic("%array.get")
    #|pub fn[T] Array::at(self : Array[T], index : Int32) -> T {
    #|  self[index]
    #|}
    #|fn at_of(xs : Array[Int], i : Int) -> Int {
    #|  xs[i]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Array__at__Int(ptr %self, i32 %index)")
}

///|
test "intrinsic %array.set writes through a parameter" {
  let source =
    #|#intrinsic("%array.set")
    #|pub fn[T] Array::set(self : Array[T], index : Int32, value : T) -> Unit {
    #|  ()
    #|}
    #|fn set_then_read(xs : Array[Int]) -> Int {
    #|  let mut xs = xs
    #|  xs.set(1, 99)
    #|  xs[1]
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define void @Array__set__Int(ptr %self, i32 %index, i32 %value)",
  )
}

///|
test "intrinsic %mutarrayview.set writes through a view parameter" {
  let source =
    #|#intrinsic("%mutarrayview.set")
    #|pub fn[T] MutArrayView::set(self : MutArrayView[T], index : Int32, value : T) -> Unit {
    #|  ()
    #|}
    #|fn set_then_read(xs : Array[Int]) -> Int {
    #|  let mut v = xs.mut_view()
    #|  v.set(0, 7)
    #|  xs[0]
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define void @MutArrayView__set__Int(ptr %self, i32 %index, i32 %value)",
  )
}

///|
test "intrinsic %arrayview.unsafe_get and %bytesview.unsafe_get" {
  let source =
    #|#intrinsic("%arrayview.unsafe_get")
    #|pub fn[T] ArrayView::unsafe_get(self : ArrayView[T], index : Int32) -> T {
    #|  self[index]
    #|}
    #|#intrinsic("%bytesview.unsafe_get")
    #|pub fn BytesView::unsafe_get(self : BytesView, index : Int32) -> Byte {
    #|  b'A'
    #|}
    #|fn read_view(xs : Array[Int]) -> Int {
    #|  let v = xs.exact_view(start=1)
    #|  v.unsafe_get(1)
    #|}
    #|fn read_bytes(bs : Bytes) -> Byte {
    #|  match bs.get_view(start=1) {
    #|    Some(view) => view.unsafe_get(0)
    #|    None => b'!'
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i32 @ArrayView__unsafe_get__Int(ptr %self, i32 %index)",
  )
  assert_has(ir, "define i32 @BytesView__unsafe_get(ptr %self, i32 %index)")
}

///|
test "intrinsic %array.view with labelled start and optional end" {
  let source =
    #|#intrinsic("%array.view")
    #|pub fn[T] Array::exact_view(self : Array[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T] {
    #|  self
    #|}
    #|fn window_len(xs : Array[Int]) -> Int {
    #|  let v = xs.exact_view(start=1, end=3)
    #|  v.length()
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define ptr @Array__exact_view__Int(ptr %self, i32 %start, ptr %end)",
  )
}

///|
test "intrinsic %arrayview.unsafe_view requires both bounds" {
  let source =
    #|#intrinsic("%arrayview.unsafe_view")
    #|pub fn[T] ArrayView::unsafe_view(self : ArrayView[T], start~ : Int32, end~ : Int32) -> ArrayView[T] {
    #|  self
    #|}
    #|fn window_len(xs : Array[Int]) -> Int {
    #|  let v = xs.exact_view()
    #|  let w = v.unsafe_view(start=1, end=3)
    #|  w.length()
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define ptr @ArrayView__unsafe_view__Int(ptr %self, i32 %start, i32 %end)",
  )
}

///|
test "intrinsic %array.get_opt returns Option" {
  let source =
    #|#intrinsic("%array.get_opt")
    #|pub fn[T] Array::get(self : Array[T], index : Int32) -> T? {
    #|  None
    #|}
    #|fn read_opt(xs : Array[Int]) -> Int {
    #|  match xs.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Array__get__Int(ptr %self, i32 %index)")
}

///|
test "intrinsic %bytes.get_opt returns Option[Byte]" {
  let source =
    #|#intrinsic("%bytes.get_opt")
    #|pub fn Bytes::get(self : Bytes, index : Int32) -> Byte? {
    #|  None
    #|}
    #|fn read_opt(bs : Bytes) -> Byte {
    #|  match bs.get(0) {
    #|    Some(v) => v
    #|    None => b'!'
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Bytes__get(ptr %self, i32 %index)")
}

///|
test "intrinsic %string.substring maps to substring" {
  let source =
    #|#intrinsic("%string.substring")
    #|pub fn String::unsafe_substring(str : String, start~ : Int32, end~ : Int32) -> String {
    #|  str
    #|}
    #|fn sub(s : String) -> String {
    #|  s.substring(1, 4)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define ptr @String__unsafe_substring(ptr %str, i32 %start, i32 %end)",
  )
  assert_has(ir, "call ptr @mb_string_substring")
}

///|
test "intrinsic %char.to_string and %f64.to_string map to to_string" {
  let source =
    #|#intrinsic("%char.to_string")
    #|fn char_to_string(char : Char) -> String {
    #|  "x"
    #|}
    #|#intrinsic("%f64.to_string")
    #|pub fn Double::to_string(self : Double) -> String {
    #|  "0"
    #|}
    #|fn render(c : Char, d : Double) -> String {
    #|  char_to_string(c) + d.to_string()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @char_to_string(i32 %char)")
  assert_has(ir, "define ptr @Double__to_string(double %self)")
  assert_has(ir, "call ptr @mb_double_to_string")
}

///|
test "intrinsic %string.unsafe_range_equal calls mb_string_range_equal" {
  let source =
    #|#intrinsic("%string.unsafe_range_equal")
    #|pub fn String::unsafe_range_equal(self : String, start~ : Int32, other : String, other_start~ : Int32, len~ : Int32) -> Bool {
    #|  true
    #|}
    #|fn matches(s : String, other : String) -> Bool {
    #|  s.contains(other)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i1 @String__unsafe_range_equal(ptr %self, i32 %start, ptr %other, i32 %other_start, i32 %len)",
  )
  assert_has(ir, "call i1 @mb_string_range_equal")
}

///|
test "unknown intrinsic is rejected naming the intrinsic" {
  let src =
    #|#intrinsic("%nope.foo")
    #|fn nope() -> Int {
    #|  1
    #|}
    #|fn main() -> Int { 0 }
  expect_failure(src, "unsupported intrinsic '%nope.foo'")
}

///|
test "unmapped plain intrinsic with #borrow falls back to its declared body" {
  // Core's `encoding/utf8` declares plain-function intrinsics
  // (`%utf16.len_from_utf8`, ...) that only accelerate the
  // non-js backends; the subset has no mapping, so the declared
  // body must be used instead. The `#borrow` attribute marks
  // such fallback declarations; without it the same spelling
  // stays an error (see "unknown intrinsic is rejected").
  let src =
    #|#borrow(src)
    #|#intrinsic("%utf16.len_from_utf8")
    #|fn utf16_len_from_utf8(src : Bytes, src_offset : Int32, src_length : Int32) -> Int32 {
    #|  src.length()
    #|}
    #|fn main() -> Int32 { utf16_len_from_utf8(b"", 0, 0) }
  let ir = ir_of(src)
  assert_has(ir, "define i32 @utf16_len_from_utf8(")
}

///|
test "v128 intrinsic %v128.i8x16_splat synthesizes a V128 splat" {
  let source =
    #|#intrinsic("%v128.i8x16_splat")
    #|fn i8x16_splat(value : Byte) -> V128 {
    #|  0
    #|}
    #|fn main() -> Int {
    #|  let _ = i8x16_splat(b'A')
    #|  0
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @i8x16_splat(i32 %value)")
  // The result is a fresh V128 object under the "V128" layout id.
  assert_has(ir, "call ptr @mb_regular_make_raw")
}

///|
test "v128 intrinsic with a receiver is rejected naming the intrinsic" {
  let src =
    #|#intrinsic("%v128.i8x16_splat")
    #|pub fn V128::splat(value : Byte) -> V128 {
    #|  0
    #|}
    #|fn main() -> Int { 0 }
  expect_failure(
    src, "intrinsic '%v128.i8x16_splat' is a plain function in the subset, found receiver 'V128'",
  )
}

///|
test "v128 intrinsic with a wrong argument type is rejected" {
  let src =
    #|#intrinsic("%v128.i8x16_splat")
    #|fn i8x16_splat(value : Byte) -> V128 {
    #|  0
    #|}
    #|fn main() -> Int {
    #|  let _ = i8x16_splat("A")
    #|  0
    #|}
  expect_failure(
    src, "argument 1 of call to 'i8x16_splat': expected Byte, found String",
  )
}

///|
test "v128 intrinsic with the wrong arity is rejected" {
  let src =
    #|#intrinsic("%v128.i8x16_splat")
    #|fn i8x16_splat(value : Byte) -> V128 {
    #|  0
    #|}
    #|#intrinsic("%v128.v128_and")
    #|fn v128_and(a : V128, b : V128) -> V128 {
    #|  a
    #|}
    #|fn main() -> Int {
    #|  let v = i8x16_splat(b'A')
    #|  let _ = v128_and(v)
    #|  0
    #|}
  expect_failure(src, "call to 'v128_and' expects 2 argument(s), got 1")
}

///|

///|
test "v128_load intrinsic resolves in the same package as the declaration" {
  // Core declares `v128_load` in `simd.mbt` and calls it from
  // `bitstring_v128.mbt`; within one compilation unit the
  // declaration is registered, so the call resolves.
  let src =
    #|#borrow(bytes)
    #|#intrinsic("%v128.v128_load")
    #|fn v128_load(bytes : FixedArray[Byte], offset : Int32) -> V128 {
    #|  bytes
    #|}
    #|fn use_it(bytes : FixedArray[Byte], offset : Int32) -> V128 {
    #|  v128_load(bytes, offset)
    #|}
  let _ = ir_of(src)
}

///|
test "v128_load_i16x8 accepts a String target and rejects other targets" {
  // A String target is the valid overload; this source must check.
  let src =
    #|#intrinsic("%v128.v128_load_i16x8")
    #|fn v128_load_i16x8(data : String, offset : Int32) -> V128 {
    #|  0
    #|}
    #|fn main() -> Int {
    #|  let xs = "abcdefgh"
    #|  let _ = v128_load_i16x8(xs, 0)
    #|  0
    #|}
  let _ = ir_of(src)
  // The String overload declaration rejects a FixedArray[UInt16]
  // target at the call site before the SV128 target check runs.
  let bad =
    #|#intrinsic("%v128.v128_load_i16x8")
    #|fn v128_load_i16x8(data : String, offset : Int32) -> V128 {
    #|  0
    #|}
    #|fn main() -> Int {
    #|  let mut xs : FixedArray[UInt16] = FixedArray::make(16, 0)
    #|  let _ = v128_load_i16x8(xs, 0)
    #|  0
    #|}
  expect_failure(
    bad, "argument 1 of call to 'v128_load_i16x8': expected String, found FixedArray[UInt16]",
  )
}

///|
test "intrinsic %array.unsafe_get reads directly from the container" {
  let source =
    #|#intrinsic("%array.unsafe_get")
    #|pub fn[T] Array::unsafe_get(self : Array[T], index : Int32) -> T {
    #|  self[index]
    #|}
    #|fn read_at(xs : Array[Int]) -> Int {
    #|  xs.unsafe_get(1)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Array__unsafe_get__Int(ptr %self, i32 %index)")
}

///|
test "intrinsic %bytesview.get_opt returns Option[Byte]" {
  let source =
    #|#intrinsic("%bytesview.get_opt")
    #|pub fn BytesView::get(self : BytesView, index : Int32) -> Byte? {
    #|  None
    #|}
    #|fn read_opt(bs : Bytes) -> Byte {
    #|  match bs.get_view(start=1) {
    #|    Some(view) => match view.get(0) {
    #|      Some(v) => v
    #|      None => b'!'
    #|    }
    #|    None => b'?'
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @BytesView__get(ptr %self, i32 %index)")
}

///|
test "wrong receiver for %array.get is rejected" {
  let src =
    #|#intrinsic("%array.get")
    #|pub fn String::get(self : String, index : Int32) -> Byte {
    #|  b'A'
    #|}
    #|fn main() -> Int { 0 }
  expect_failure(
    src, "intrinsic '%array.get' is only defined on Array, ArrayView, MutArrayView or BytesView",
  )
}

///|
test "BytesView type annotation is accepted" {
  let source =
    #|#intrinsic("%bytesview.length")
    #|pub fn BytesView::length(self : BytesView) -> Int32 {
    #|  0
    #|}
    #|fn view_len(bs : Bytes) -> Int {
    #|  match bs.get_view(start=1) {
    #|    Some(view) => view.length()
    #|    None => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @BytesView__length(ptr %self)")
}

///|
test "intrinsic callable in Type::method spelling" {
  let source =
    #|#intrinsic("%array.length")
    #|pub fn[T] Array::length(self : Array[T]) -> Int32 {
    #|  self.len
    #|}
    #|#intrinsic("%string.unsafe_range_equal")
    #|pub fn String::unsafe_range_equal(self : String, start~ : Int32, other : String, other_start~ : Int32, len~ : Int32) -> Bool {
    #|  true
    #|}
    #|fn len_of(xs : Array[Int]) -> Int {
    #|  Array::length(xs)
    #|}
    #|fn same_range(s : String, other : String) -> Bool {
    #|  String::unsafe_range_equal(s, 0, other, 0, 3)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Array__length__Int(ptr %self)")
  assert_has(ir, "call i1 @String__unsafe_range_equal(ptr")
}

///|
test "non-intrinsic attribute #owned is accepted and ignored" {
  let src =
    #|#owned(x)
    #|fn f(x : Int) -> Int { x }
    #|fn main() -> Int { f(1) }
  let ir = ir_of(src)
  assert_has(ir, "define i32 @f(i32 %x)")
}

///|
test "malformed #intrinsic without string payload is rejected" {
  let src =
    #|#intrinsic(array.length)
    #|fn f() -> Int { 1 }
    #|fn main() -> Int { f() }
  expect_failure(
    src, "#intrinsic attribute must carry exactly one string payload",
  )
}

///|
test "intrinsic %stringview.get, %stringview.length and %stringview.unsafe_get" {
  let source =
    #|#intrinsic("%stringview.get")
    #|pub fn StringView::at(self : StringView, index : Int32) -> UInt16 {
    #|  0
    #|}
    #|#intrinsic("%stringview.length")
    #|pub fn StringView::length(self : StringView) -> Int32 {
    #|  0
    #|}
    #|#intrinsic("%stringview.unsafe_get")
    #|pub fn StringView::unsafe_get(self : StringView, index : Int32) -> UInt16 {
    #|  0
    #|}
    #|#intrinsic("%string.view_opt")
    #|pub fn String::get_view(self : String, start~ : Int32 = 0, end? : Int32) -> StringView? {
    #|  None
    #|}
    #|fn unit_of(s : String) -> String {
    #|  match s.get_view(start=1, end=3) {
    #|    Some(view) => view.at(0).to_string()
    #|    None => "none"
    #|  }
    #|}
    #|fn len_of(s : String) -> Int {
    #|  match s.get_view(start=1, end=3) {
    #|    Some(view) => view.length()
    #|    None => 0
    #|  }
    #|}
    #|fn unsafe_of(s : String) -> String {
    #|  match s.get_view(start=1, end=3) {
    #|    Some(view) => view.unsafe_get(0).to_string()
    #|    None => "none"
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @StringView__at(ptr %self, i32 %index)")
  assert_has(ir, "define i32 @StringView__length(ptr %self)")
  assert_has(ir, "define i32 @StringView__unsafe_get(ptr %self, i32 %index)")
  assert_has(
    ir, "define ptr @String__get_view(ptr %self, i32 %start, ptr %end)",
  )
}

///|
test "intrinsic %string.get_opt and %stringview.get_opt return Option[UInt16]" {
  let source =
    #|#intrinsic("%string.get_opt")
    #|pub fn String::get(self : String, idx : Int32) -> UInt16? {
    #|  None
    #|}
    #|#intrinsic("%stringview.get_opt")
    #|pub fn StringView::get(self : StringView, idx : Int32) -> UInt16? {
    #|  None
    #|}
    #|fn unit_of(s : String) -> String {
    #|  match s.get(1) {
    #|    Some(v) => v.to_string()
    #|    None => "none"
    #|  }
    #|}
    #|fn view_unit_of(s : String) -> String {
    #|  match s.get_view(start=1) {
    #|    Some(view) => match view.get(0) {
    #|      Some(v) => v.to_string()
    #|      None => "none"
    #|    }
    #|    None => "no-view"
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @String__get(ptr %self, i32 %idx)")
  assert_has(ir, "define ptr @StringView__get(ptr %self, i32 %idx)")
}

///|
test "intrinsic %string.code_units and %stringview.code_units view a materialized array" {
  let source =
    #|#intrinsic("%string.code_units")
    #|pub fn String::code_units(self : String) -> ArrayView[UInt16] {
    #|  self
    #|}
    #|#intrinsic("%stringview.code_units")
    #|pub fn StringView::code_units(self : StringView) -> ArrayView[UInt16] {
    #|  self
    #|}
    #|fn first_unit(s : String) -> String {
    #|  s.code_units()[0].to_string()
    #|}
    #|fn view_unit(s : String) -> String {
    #|  match s.get_view(start=1, end=3) {
    #|    Some(view) => view.code_units()[0].to_string()
    #|    None => "no-view"
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @String__code_units(ptr %self)")
  assert_has(ir, "define ptr @StringView__code_units(ptr %self)")
}

///|
test "intrinsic %readonlyarray.get_opt, view, view_opt and clamped_view" {
  let source =
    #|#intrinsic("%readonlyarray.get_opt")
    #|pub fn[T] ReadOnlyArray::get(self : ReadOnlyArray[T], index : Int32) -> T? {
    #|  None
    #|}
    #|#intrinsic("%readonlyarray.view")
    #|pub fn[T] ReadOnlyArray::exact_view(self : ReadOnlyArray[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T] {
    #|  self
    #|}
    #|#intrinsic("%readonlyarray.view_opt")
    #|pub fn[T] ReadOnlyArray::get_view(self : ReadOnlyArray[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T]? {
    #|  None
    #|}
    #|#intrinsic("%readonlyarray.clamped_view")
    #|pub fn[T] ReadOnlyArray::clamped_view(self : ReadOnlyArray[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T] {
    #|  self
    #|}
    #|fn read_opt(ro : ReadOnlyArray[Int]) -> Int {
    #|  match ro.get(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|fn exact_len(ro : ReadOnlyArray[Int]) -> Int {
    #|  ro.exact_view(start=1, end=3).length()
    #|}
    #|fn view_opt_len(ro : ReadOnlyArray[Int]) -> Int {
    #|  match ro.get_view(start=1, end=2) {
    #|    Some(view) => view.length()
    #|    None => -1
    #|  }
    #|}
    #|fn clamped_len(ro : ReadOnlyArray[Int]) -> Int {
    #|  ro.clamped_view(start=2, end=99).length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @ReadOnlyArray__get__Int(ptr %self, i32 %index)")
  assert_has(
    ir, "define ptr @ReadOnlyArray__exact_view__Int(ptr %self, i32 %start, ptr %end)",
  )
  assert_has(
    ir, "define ptr @ReadOnlyArray__get_view__Int(ptr %self, i32 %start, ptr %end)",
  )
  assert_has(
    ir, "define ptr @ReadOnlyArray__clamped_view__Int(ptr %self, i32 %start, ptr %end)",
  )
}

///|
test "annotated ReadOnlyArray literal builds a FixedArray-shaped payload" {
  let source =
    #|fn first_of() -> Int {
    #|  let mut ro : ReadOnlyArray[Int32] = [10, 20, 30]
    #|  ro.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "moonbit_make_int32_array_raw")
}

///|
test "wrong receiver for %stringview.get is rejected" {
  let src =
    #|#intrinsic("%stringview.get")
    #|pub fn String::at(self : String, index : Int32) -> UInt16 {
    #|  0
    #|}
    #|fn main() -> Int { 0 }
  expect_failure(
    src, "intrinsic '%stringview.get' is only defined on StringView",
  )
}

///|
test "wrong receiver for %readonlyarray.get_opt is rejected" {
  let src =
    #|#intrinsic("%readonlyarray.get_opt")
    #|pub fn[T] Array::get(self : Array[T], index : Int32) -> T? {
    #|  None
    #|}
    #|fn main() -> Int { 0 }
  expect_failure(
    src, "intrinsic '%readonlyarray.get_opt' is only defined on ReadOnlyArray",
  )
}

///|
test "intrinsic %bytes.unsafe_read_uint* calls the mb_bytes_read_* helpers" {
  let source =
    #|#intrinsic("%bytes.unsafe_read_uint16_le")
    #|pub fn Bytes::unsafe_read_uint16_le(bytes : Bytes, index : Int32) -> UInt16 {
    #|  0
    #|}
    #|#intrinsic("%bytes.unsafe_read_uint32_be")
    #|pub fn Bytes::unsafe_read_uint32_be(bytes : Bytes, index : Int32) -> UInt32 {
    #|  0
    #|}
    #|#intrinsic("%bytes.unsafe_read_uint64_le")
    #|pub fn Bytes::unsafe_read_uint64_le(bytes : Bytes, index : Int32) -> UInt64 {
    #|  0
    #|}
    #|#intrinsic("%bytes.unsafe_read_uint16_be")
    #|fn fixedarray_read_uint16_be(bytes : FixedArray[Byte], index : Int32) -> UInt16 {
    #|  0
    #|}
    #|fn read_64(bs : Bytes) -> UInt64 { bs.unsafe_read_uint64_le(0) }
    #|fn read_32(bs : Bytes) -> UInt32 { bs.unsafe_read_uint32_be(0) }
    #|fn read_16(bs : Bytes, fa : FixedArray[Byte]) -> UInt16 {
    #|  bs.unsafe_read_uint16_le(0) + fixedarray_read_uint16_be(fa, 0)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i32 @Bytes__unsafe_read_uint16_le(ptr %bytes, i32 %index)",
  )
  assert_has(ir, "call i32 @mb_bytes_read_16le")
  assert_has(ir, "call i32 @mb_bytes_read_32be")
  assert_has(ir, "call i64 @mb_bytes_read_64le")
  assert_has(ir, "call i32 @mb_fixedarray_read_16be")
  assert_has(
    ir, "define i32 @fixedarray_read_uint16_be(ptr %bytes, i32 %index)",
  )
}

///|
test "intrinsic %bytes.unsafe_write_uint* requires a FixedArray receiver" {
  let source =
    #|#intrinsic("%bytes.unsafe_write_uint32_le")
    #|pub fn FixedArray::unsafe_write_uint32_le(bytes : FixedArray[Byte], index : Int32, value : UInt32) -> Unit {
    #|  ()
    #|}
    #|fn write_it(fa : FixedArray[Byte]) -> Unit {
    #|  FixedArray::unsafe_write_uint32_le(fa, 0, 0x04030201U)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define void @FixedArray__unsafe_write_uint32_le(ptr %bytes, i32 %index, i32 %value)",
  )
  assert_has(ir, "call void @mb_fixedarray_write_32le")
  let bad =
    #|#intrinsic("%bytes.unsafe_write_uint32_le")
    #|pub fn Bytes::unsafe_write_uint32_le(bytes : Bytes, index : Int32, value : UInt32) -> Unit {
    #|  ()
    #|}
    #|fn main() -> Int { 0 }
  expect_failure(
    bad, "intrinsic '%bytes.unsafe_write_uint32_le' is only defined on FixedArray",
  )
}

///|
test "intrinsic %bytes.unsafe_range_equal calls mb_bytes_range_equal" {
  let source =
    #|#intrinsic("%bytes.unsafe_range_equal")
    #|pub fn Bytes::unsafe_range_equal(self : Bytes, start~ : Int32, other : Bytes, other_start~ : Int32, len~ : Int32) -> Bool {
    #|  true
    #|}
    #|fn matches(a : Bytes, b : Bytes) -> Bool {
    #|  a.unsafe_range_equal(start=0, b, other_start=0, len=3)
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define i1 @Bytes__unsafe_range_equal(ptr %self, i32 %start, ptr %other, i32 %other_start, i32 %len)",
  )
  assert_has(ir, "call i1 @mb_bytes_range_equal")
}

///|
test "intrinsic %bytes.view / %bytesview.view build BytesView windows" {
  let source =
    #|#intrinsic("%bytes.view")
    #|pub fn Bytes::exact_view(self : Bytes, start~ : Int32 = 0, end? : Int32) -> BytesView {
    #|  self
    #|}
    #|#intrinsic("%bytesview.view")
    #|pub fn BytesView::exact_view(self : BytesView, start~ : Int32 = 0, end? : Int32) -> BytesView {
    #|  self
    #|}
    #|fn window_len(bs : Bytes) -> Int {
    #|  bs.exact_view(start=1, end=4).exact_view(start=1).length()
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define ptr @Bytes__exact_view(ptr %self, i32 %start, ptr %end)",
  )
  assert_has(
    ir, "define ptr @BytesView__exact_view(ptr %self, i32 %start, ptr %end)",
  )
}

///|
test "intrinsic %bytes.clamped_view and %bytesview.clamped_view" {
  let source =
    #|#intrinsic("%bytes.clamped_view")
    #|pub fn Bytes::clamped_view(self : Bytes, start~ : Int32 = 0, end? : Int32) -> BytesView {
    #|  self
    #|}
    #|#intrinsic("%bytesview.clamped_view")
    #|pub fn BytesView::clamped_view(self : BytesView, start~ : Int32 = 0, end? : Int32) -> BytesView {
    #|  self
    #|}
    #|fn window_len(bs : Bytes) -> Int {
    #|  bs.clamped_view(start=1, end=99).clamped_view(start=1).length()
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define ptr @Bytes__clamped_view(ptr %self, i32 %start, ptr %end)",
  )
  assert_has(
    ir, "define ptr @BytesView__clamped_view(ptr %self, i32 %start, ptr %end)",
  )
}

///|
test "intrinsic %bytesview.unsafe_view builds an unchecked BytesView" {
  let source =
    #|#intrinsic("%bytesview.unsafe_view")
    #|pub fn BytesView::unsafe_view(self : BytesView, start~ : Int32, end~ : Int32) -> BytesView {
    #|  self
    #|}
    #|fn window_len(bs : Bytes) -> Int {
    #|  match bs.get_view() {
    #|    Some(view) => view.unsafe_view(start=1, end=3).length()
    #|    None => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define ptr @BytesView__unsafe_view(ptr %self, i32 %start, i32 %end)",
  )
}

///|
test "intrinsic %array.unsafe_set writes directly from the container" {
  let source =
    #|#intrinsic("%array.unsafe_set")
    #|pub fn[T] Array::unsafe_set(self : Array[T], idx : Int32, val : T) -> Unit {
    #|  ()
    #|}
    #|fn set_then_read(xs : Array[Int]) -> Int {
    #|  xs.unsafe_set(1, 99)
    #|  xs[1]
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define void @Array__unsafe_set__Int(ptr %self, i32 %idx, i32 %val)",
  )
}

///|
test "intrinsic %array.unsafe_view and unsafe_mut_view build views" {
  let source =
    #|#intrinsic("%array.unsafe_view")
    #|pub fn[T] Array::unsafe_view(self : Array[T], start~ : Int32, end~ : Int32) -> ArrayView[T] {
    #|  self
    #|}
    #|#intrinsic("%array.unsafe_mut_view")
    #|pub fn[T] Array::unsafe_mut_view(self : Array[T], start~ : Int32, end~ : Int32) -> MutArrayView[T] {
    #|  self
    #|}
    #|#intrinsic("%mutarrayview.unsafe_mut_view")
    #|pub fn[T] MutArrayView::unsafe_mut_view(self : MutArrayView[T], start~ : Int32, end~ : Int32) -> MutArrayView[T] {
    #|  self
    #|}
    #|fn view_lens(xs : Array[Int]) -> Int {
    #|  let v = xs.unsafe_view(start=1, end=3)
    #|  let mv = xs.unsafe_mut_view(start=0, end=2)
    #|  v.length() + mv.unsafe_mut_view(start=1, end=2).length()
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define ptr @Array__unsafe_view__Int(ptr %self, i32 %start, i32 %end)",
  )
  assert_has(
    ir, "define ptr @Array__unsafe_mut_view__Int(ptr %self, i32 %start, i32 %end)",
  )
  assert_has(
    ir, "define ptr @MutArrayView__unsafe_mut_view__Int(ptr %self, i32 %start, i32 %end)",
  )
}

///|
test "intrinsic %string.view and %stringview.view lower exact string views" {
  let source =
    #|#intrinsic("%string.view")
    #|pub fn String::exact_view(self : String, start~ : Int32 = 0, end? : Int32) -> StringView {
    #|  self
    #|}
    #|#intrinsic("%stringview.view")
    #|pub fn StringView::exact_view(self : StringView, start~ : Int32 = 0, end? : Int32) -> StringView {
    #|  self
    #|}
    #|fn len_of(s : String) -> Int {
    #|  s.exact_view(start=1, end=3).length()
    #|}
    #|fn sub_len_of(s : String) -> Int {
    #|  let v = s.exact_view(start=1, end=5)
    #|  v.exact_view(start=1, end=3).length()
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define ptr @String__exact_view(ptr %self, i32 %start, ptr %end)",
  )
  assert_has(
    ir, "define ptr @StringView__exact_view(ptr %self, i32 %start, ptr %end)",
  )
  // Out-of-range and surrogate-split cuts trap via mb_abort.
  assert_has(ir, "string_exact_view_trap")
  assert_has(ir, "stringview_exact_view_trap")
  assert_has(ir, "string_exact_view_probe_start")
  assert_has(ir, "stringview_exact_view_probe_end")
  assert_has(ir, "call void @mb_abort()")
  // The StringView arm increfs the backing string and drops the source.
  assert_has(ir, "call void @moonbit_incref(ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
}

///|
test "intrinsic %string.clamped_view and %stringview.clamped_view clamp and snap" {
  let source =
    #|#intrinsic("%string.clamped_view")
    #|pub fn String::clamped_view(self : String, start~ : Int32 = 0, end? : Int32) -> StringView {
    #|  self
    #|}
    #|#intrinsic("%stringview.clamped_view")
    #|pub fn StringView::clamped_view(self : StringView, start~ : Int32 = 0, end? : Int32) -> StringView {
    #|  self
    #|}
    #|fn len_of(s : String) -> Int {
    #|  s.clamped_view(start=1, end=100).length()
    #|}
    #|fn sub_len_of(s : String) -> Int {
    #|  let v = s.clamped_view(start=1)
    #|  v.clamped_view(end=2).length()
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define ptr @String__clamped_view(ptr %self, i32 %start, ptr %end)",
  )
  assert_has(
    ir, "define ptr @StringView__clamped_view(ptr %self, i32 %start, ptr %end)",
  )
  // Clamping probes the surrogate pair at each cut (snap inward).
  assert_has(ir, "string_clamped_view_start_probe")
  assert_has(ir, "string_clamped_view_end_probe")
  assert_has(ir, "stringview_clamped_view_start_probe")
  assert_has(ir, "stringview_clamped_view_end_probe")
  // Clamped views never trap: the synthesized `end?` unwrap is a
  // match on the `Option`, and its trap arm is the generic
  // `match_trap` block emitted by the match lowering (not a view
  // bounds trap); the view itself clamps instead of aborting.
  assert_not_has(ir, "string_clamped_view_start_trap")
  assert_not_has(ir, "string_clamped_view_end_trap")
  assert_has(ir, "call void @moonbit_incref(ptr")
  // The over-range start branches to its own block that branches to
  // the merge, so the PHI incoming value is well-formed.
  assert_has(ir, "string_clamped_view_start_over")
  assert_has(ir, "string_clamped_view_start_merge")
  assert_has(ir, "stringview_clamped_view_start_over")
  assert_has(ir, "stringview_clamped_view_start_merge")
}

///|
test "intrinsic %fixedarray.view_opt returns Option[ArrayView] without trapping" {
  let source =
    #|#intrinsic("%fixedarray.view_opt")
    #|pub fn[T] FixedArray::get_view(self : FixedArray[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T]? {
    #|  None
    #|}
    #|fn len_of(xs : FixedArray[Int]) -> Int {
    #|  match xs.get_view(start=1, end=3) {
    #|    Some(v) => v.length()
    #|    None => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define ptr @FixedArray__get_view__Int(ptr %self, i32 %start, ptr %end)",
  )
  // The option-returning lowering never traps out of range.
  assert_has(ir, "array_get_view_some")
  assert_has(ir, "array_get_view_none")
  assert_not_has(ir, "array_get_view_trap")
}

///|
test "intrinsic %fixedarray.mut_view builds a MutArrayView from a FixedArray" {
  let source =
    #|#intrinsic("%fixedarray.mut_view")
    #|pub fn[T] FixedArray::mut_view(self : FixedArray[T], start~ : Int32 = 0, end? : Int32) -> MutArrayView[T] {
    #|  self
    #|}
    #|fn len_of(xs : FixedArray[Int]) -> Int {
    #|  xs.mut_view(start=1, end=3).length()
    #|}
  let ir = ir_of(source)
  assert_has(
    ir, "define ptr @FixedArray__mut_view__Int(ptr %self, i32 %start, ptr %end)",
  )
  // Bounds-checked like the other mut_view forms.
  assert_has(ir, "view_trap")
  assert_has(ir, "call void @mb_abort()")
}

///|
test "intrinsic %u64.mul_wide computes a 128-bit product into a struct" {
  let source =
    #|struct UInt64MulWide {
    #|  lo : UInt64
    #|  hi : UInt64
    #|}
    #|#intrinsic("%u64.mul_wide")
    #|fn uint64_mul_wide(a : UInt64, b : UInt64) -> UInt64MulWide {
    #|  { lo: a * b, hi: 0 }
    #|}
    #|fn hi_of(a : UInt64, b : UInt64) -> UInt64 {
    #|  let p = uint64_mul_wide(a, b)
    #|  p.hi
    #|}
    #|fn lo_of(a : UInt64, b : UInt64) -> UInt64 {
    #|  uint64_mul_wide(a, b).lo
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @uint64_mul_wide(i64 %a, i64 %b)")
  // The 32-bit limb decomposition and the `hi` accumulation.
  assert_has(ir, "and i64")
  assert_has(ir, "lshr i64")
  assert_has(ir, "mul i64")
  // The result is materialized as a counted struct object.
  assert_has(ir, "call ptr @mb_regular_make_raw(i32")
  assert_has(ir, "call void @moonbit_decref(ptr")
}

///|
test "intrinsic %u64.mul_wide rejects non-UInt64 operands" {
  let source =
    #|struct UInt64MulWide {
    #|  lo : UInt64
    #|  hi : UInt64
    #|}
    #|#intrinsic("%u64.mul_wide")
    #|fn uint64_mul_wide(a : UInt64, b : UInt64) -> UInt64MulWide {
    #|  { lo: a * b, hi: 0 }
    #|}
    #|fn bad(a : UInt64, one : Int) -> UInt64 {
    #|  uint64_mul_wide(a, one).hi
    #|}
  expect_failure(
    source, "argument 2 of call to 'uint64_mul_wide': expected UInt64, found Int",
  )
}

///|
test "intrinsic Int16 conversions narrow and widen like the UInt16 family" {
  // Core's `int16.mbt` declares these as one-line intrinsics;
  // `%i16_to_i32` / `%i16_to_byte` are identities through the
  // sign-normalized i32 payload, `%i16_to_i64` sign-extends, and
  // the `to_i16` prims mask through `normalize_int16`.
  let source =
    #|pub fn Int16::to_int(self : Int16) -> Int = "%i16_to_i32"
    #|
    #|pub fn Int16::to_int64(self : Int16) -> Int64 = "%i16_to_i64"
    #|
    #|pub fn Int16::to_byte(self : Int16) -> Byte = "%i16_to_byte"
    #|
    #|pub fn Int16::from_int(self : Int32) -> Int16 = "%i32_to_i16"
    #|
    #|pub fn Int16::from_int64(self : Int64) -> Int16 = "%i64_to_i16"
    #|
    #|pub fn Int16::from_byte(self : Byte) -> Int16 = "%byte_to_i16"
    #|
    #|fn widen(x : Int16) -> Int {
    #|  x.to_int()
    #|}
    #|
    #|fn widen64(x : Int16) -> Int64 {
    #|  x.to_int64()
    #|}
    #|
    #|fn narrow(x : Int) -> Int16 {
    #|  Int16::from_int(x)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Int16__to_int(i32 %self)")
  assert_has(ir, "define i64 @Int16__to_int64(i32 %self)")
  assert_has(ir, "sext i32")
  assert_has(ir, "define i32 @Int16__from_int(i32 %self)")
  assert_has(ir, "define i32 @Int16__from_int64(i64 %self)")
  assert_has(ir, "define i32 @Int16__from_byte(i32 %self)")
  assert_has(ir, "and i32")
}
