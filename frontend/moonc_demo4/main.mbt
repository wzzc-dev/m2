///|
/// Stage-4 acceptance demo for the `frontend/cmd/moonc` shim: a
/// builtin-subset package of `#intrinsic` declarations covering
/// the 36 A-class and 2 B-class intrinsics, built through the
/// official `moon` CLI with `MOONC_OVERRIDE` in GeneratedC mode.
/// Every fallback body below is deliberately unrepresentable in
/// the subset (`self.len`, `None` for `T?`, `str`); the frontend
/// synthesizes the body from the intrinsic name and receiver
/// instead. The demo calls intrinsics directly in their
/// `Type::method` spelling and through the user-facing forms
/// (indexing, `.length()`, `.get()`, views, `.unsafe_*`,
/// `.substring()`, `contains` / `find`).
///
/// Note: `main` is split into `check_array`, `check_fixedarray`,
/// `check_bytes` and `check_string` helpers. A single `main`
/// containing all of them trips a register-allocation infinite
/// loop in MoonMIR's graph coloring (see `MoonMIR/GraphColoring.mbt`
/// guard); the helpers keep each function below that threshold.
/// The print order is unchanged, so `expected.txt` is unaffected.
///
/// Official `moon` cannot compile `#intrinsic` declarations in a
/// user package (methods on foreign types are rejected), so
/// `verify.sh` runs the differential against `main_diff.mbt`: the
/// same user code with the intrinsic declarations stripped and
/// replaced by an equivalent helper for the one intrinsic with
/// no user spelling (`%string.unsafe_range_equal`), whose result
/// must match `expected.txt` byte for byte.

// -- A class: Array / ArrayView / MutArrayView / FixedArray --

#intrinsic("%array.length")
pub fn[T] Array::length(self : Array[T]) -> Int32 {
  self.len
}

#intrinsic("%array.get")
pub fn[T] Array::at(self : Array[T], index : Int32) -> T {
  self[index]
}

#intrinsic("%array.get_opt")
pub fn[T] Array::get(self : Array[T], index : Int32) -> T? {
  None
}

#intrinsic("%array.set")
pub fn[T] Array::set(self : Array[T], index : Int32, value : T) -> Unit {
  ()
}

#intrinsic("%array.view")
pub fn[T] Array::exact_view(self : Array[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T] {
  self
}

#intrinsic("%array.view_opt")
pub fn[T] Array::get_view(self : Array[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T]? {
  None
}

#intrinsic("%array.clamped_view")
pub fn[T] Array::clamped_view(self : Array[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T] {
  self
}

#intrinsic("%array.mut_view")
pub fn[T] Array::mut_view(self : Array[T], start~ : Int32 = 0, end? : Int32) -> MutArrayView[T] {
  self
}

#intrinsic("%arrayview.length")
pub fn[T] ArrayView::length(self : ArrayView[T]) -> Int32 {
  self.len
}

#intrinsic("%arrayview.get")
pub fn[T] ArrayView::at(self : ArrayView[T], index : Int32) -> T {
  self[index]
}

#intrinsic("%arrayview.get_opt")
pub fn[T] ArrayView::get(self : ArrayView[T], index : Int32) -> T? {
  None
}

#intrinsic("%arrayview.view")
pub fn[T] ArrayView::exact_view(self : ArrayView[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T] {
  self
}

#intrinsic("%arrayview.view_opt")
pub fn[T] ArrayView::get_view(self : ArrayView[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T]? {
  None
}

#intrinsic("%arrayview.clamped_view")
pub fn[T] ArrayView::clamped_view(self : ArrayView[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T] {
  self
}

#intrinsic("%arrayview.unsafe_get")
pub fn[T] ArrayView::unsafe_get(self : ArrayView[T], index : Int32) -> T {
  self[index]
}

#intrinsic("%arrayview.unsafe_view")
pub fn[T] ArrayView::unsafe_view(self : ArrayView[T], start~ : Int32, end~ : Int32) -> ArrayView[T] {
  self
}

#intrinsic("%mutarrayview.length")
pub fn[T] MutArrayView::length(self : MutArrayView[T]) -> Int32 {
  self.len
}

#intrinsic("%mutarrayview.get")
pub fn[T] MutArrayView::at(self : MutArrayView[T], index : Int32) -> T {
  self[index]
}

#intrinsic("%mutarrayview.set")
pub fn[T] MutArrayView::set(self : MutArrayView[T], index : Int32, value : T) -> Unit {
  ()
}

#intrinsic("%mutarrayview.view")
pub fn[T] MutArrayView::exact_view(self : MutArrayView[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T] {
  self
}

#intrinsic("%mutarrayview.unsafe_get")
pub fn[T] MutArrayView::unsafe_get(self : MutArrayView[T], index : Int32) -> T {
  self[index]
}

#intrinsic("%mutarrayview.unsafe_set")
pub fn[T] MutArrayView::unsafe_set(self : MutArrayView[T], index : Int32, value : T) -> Unit {
  ()
}

#intrinsic("%mutarrayview.unsafe_view")
pub fn[T] MutArrayView::unsafe_view(self : MutArrayView[T], start~ : Int32, end~ : Int32) -> ArrayView[T] {
  self
}

#intrinsic("%mutarrayview.mut_view")
pub fn[T] MutArrayView::mut_view(self : MutArrayView[T], start~ : Int32 = 0, end? : Int32) -> MutArrayView[T] {
  self
}

#intrinsic("%mutarrayview.clamped_view")
pub fn[T] MutArrayView::clamped_view(self : MutArrayView[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T] {
  self
}

#intrinsic("%fixedarray.get_opt")
pub fn[T] FixedArray::get(self : FixedArray[T], idx : Int32) -> T? {
  None
}

#intrinsic("%fixedarray.view")
pub fn[T] FixedArray::exact_view(self : FixedArray[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T] {
  self
}

#intrinsic("%fixedarray.clamped_view")
pub fn[T] FixedArray::clamped_view(self : FixedArray[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T] {
  self
}

// -- A class: Bytes / BytesView --

#intrinsic("%bytes.get_opt")
pub fn Bytes::get(self : Bytes, index : Int32) -> Byte? {
  None
}

#intrinsic("%bytes.view_opt")
pub fn Bytes::get_view(self : Bytes, start~ : Int32 = 0, end? : Int32) -> BytesView? {
  None
}

#intrinsic("%bytesview.length")
pub fn BytesView::length(self : BytesView) -> Int32 {
  self.len
}

#intrinsic("%bytesview.get")
pub fn BytesView::at(self : BytesView, index : Int32) -> Byte {
  self[index]
}

#intrinsic("%bytesview.view_opt")
pub fn BytesView::get_view(self : BytesView, start~ : Int32 = 0, end? : Int32) -> BytesView? {
  None
}

#intrinsic("%bytesview.unsafe_get")
pub fn BytesView::unsafe_get(self : BytesView, index : Int32) -> Byte {
  b'A'
}

// -- A class: String / Char / Double --

#intrinsic("%string.substring")
pub fn String::unsafe_substring(str : String, start~ : Int32, end~ : Int32) -> String {
  str
}

#intrinsic("%char.to_string")
fn char_to_string(char : Char) -> String {
  "x"
}

#intrinsic("%f64.to_string")
pub fn Double::to_string(self : Double) -> String {
  "0"
}

// -- B class --

#intrinsic("%string.unsafe_range_equal")
pub fn String::unsafe_range_equal(self : String, start~ : Int32, other : String, other_start~ : Int32, len~ : Int32) -> Bool {
  true
}

fn check_array() {
  let xs = [10, 20, 30, 40]
  println(Array::length(xs).to_string())
  println(Array::at(xs, 2).to_string())
  println(xs[1].to_string())
  match Array::get(xs, 3) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  match xs.get(99) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  Array::set(xs, 0, 11)
  println(xs[0].to_string())
  let v = Array::exact_view(xs, 1, 3)
  println(ArrayView::length(v).to_string())
  println(ArrayView::at(v, 1).to_string())
  match Array::get_view(xs, 1, 2) {
    Some(w) => println(ArrayView::at(w, 0).to_string())
    None => println("none")
  }
  let c = Array::clamped_view(xs, 2, 99)
  println(ArrayView::length(c).to_string())
  let uv = ArrayView::unsafe_view(v, 0, 1)
  println(ArrayView::unsafe_get(uv, 0).to_string())
  let mv = Array::mut_view(xs, 1, 3)
  println(MutArrayView::length(mv).to_string())
  println(MutArrayView::at(mv, 0).to_string())
  MutArrayView::set(mv, 0, 99)
  println(xs[1].to_string())
  println(MutArrayView::unsafe_get(mv, 1).to_string())
  MutArrayView::unsafe_set(mv, 1, 88)
  println(xs[2].to_string())
  let mv2 = MutArrayView::mut_view(mv, 0, 1)
  println(MutArrayView::length(mv2).to_string())
  let me = MutArrayView::exact_view(mv, 0, 2)
  println(ArrayView::length(me).to_string())
  let uv2 = MutArrayView::unsafe_view(mv, 0, 2)
  println(ArrayView::length(uv2).to_string())
  let mcl = MutArrayView::clamped_view(mv, 1, 99)
  println(ArrayView::length(mcl).to_string())
}

fn check_fixedarray() {
  let fa = FixedArray::from_array([5, 6, 7])
  match FixedArray::get(fa, 1) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  let fview = FixedArray::exact_view(fa, 1, 3)
  println(ArrayView::length(fview).to_string())
  let fc = FixedArray::clamped_view(fa, 0, 99)
  println(ArrayView::length(fc).to_string())
}

fn check_bytes() {
  let bs = Bytes::from_array([b'A', b'B', b'C', b'D'])
  match Bytes::get(bs, 2) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  match Bytes::get_view(bs, 1, 3) {
    Some(bv) => {
      println(BytesView::length(bv).to_string())
      println(BytesView::at(bv, 0).to_string())
      println(BytesView::unsafe_get(bv, 1).to_string())
      match BytesView::get_view(bv, 1, 2) {
        Some(sub) => println(BytesView::length(sub).to_string())
        None => println("none")
      }
    }
    None => println("none")
  }
}

fn check_string() {
  let s = "hello world"
  println(String::unsafe_substring(s, 0, 5))
  println(s.substring(6, 11))
  println(char_to_string('A'))
  println(Double::to_string(1.5))
  println(String::unsafe_range_equal("hello", 0, "hello", 0, 5).to_string())
  println(String::unsafe_range_equal("hello", 0, "world", 0, 5).to_string())
  println("hello world".contains("world").to_string())
  match "hello world".find("wor") {
    Some(i) => println(i.to_string())
    None => println("none")
  }
}

fn main {
  check_array()
  check_fixedarray()
  check_bytes()
  check_string()
}
