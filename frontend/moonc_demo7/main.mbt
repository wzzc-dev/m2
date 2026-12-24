///|
/// Stage-4b-3 acceptance demo for the `frontend/cmd/moonc` shim:
/// the 8 FixedArray blit-family `#intrinsic` declarations from
/// `moonbitlang/core/builtin` (`%fixedarray.fill` on `FixedArray`
/// and `UninitializedArray`, `%fixedarray.copy` on both,
/// `%fixedarray.make_with_blit` on `UninitializedArray`, and
/// `%fixedarray.make_with_init_blit` on both), built through the
/// official `moon` CLI with `MOONC_OVERRIDE` in GeneratedC mode.
/// Every fallback body below is deliberately unrepresentable in
/// the subset (`None` / `0` / `self`); the frontend synthesizes the
/// body from the intrinsic name and receiver instead. The demo
/// calls intrinsics directly in their `Type::method` spelling and
/// through the user-facing forms (`.fill()`, `.unsafe_blit()`,
/// `.unsafe_blit_fixed()`).
///
/// `UninitializedArray[T]` shares `FixedArray[T]`'s heap layout
/// (header `meta` = length, same payload constructors) and is a
/// distinct type only for identity, so `UninitializedArray` values
/// here are built from `FixedArray` sources via the blit intrinsics
/// themselves (there is no `%fixedarray.make_uninit` in the
/// subset) and read back through the `ua[i]` index syntax, which
/// the subset maps to `SIndexGet` like `FixedArray` indexing.
///
/// Official `moon` cannot compile `#intrinsic` declarations in a
/// user package (methods on foreign types are rejected), so
/// `verify.sh` runs the differential against `main_diff.mbt`: the
/// same user code with the intrinsic declarations stripped and the
/// blits expressed through the public checked forms
/// (`FixedArray::blit_to`, `FixedArray::make_and_blit`,
/// `UninitializedArray::make_and_blit`), whose result must match
/// `expected.txt` byte for byte.

// -- %fixedarray.fill (FixedArray) --

#intrinsic("%fixedarray.fill")
fn[T] FixedArray::unchecked_fill(self : FixedArray[T], start : Int32, value : T, len : Int32) -> Unit {
  0
}

// -- %fixedarray.fill (UninitializedArray) --

#intrinsic("%fixedarray.fill")
fn[T] UninitializedArray::unchecked_fill(self : UninitializedArray[T], start : Int32, value : T, len : Int32) -> Unit {
  0
}

// -- %fixedarray.copy (FixedArray) --

#intrinsic("%fixedarray.copy")
pub fn[A] FixedArray::unsafe_blit(dst : FixedArray[A], dst_offset : Int32, src : FixedArray[A], src_offset : Int32, len : Int32) -> Unit {
  0
}

// -- %fixedarray.copy (UninitializedArray <- FixedArray) --

#intrinsic("%fixedarray.copy")
fn[T] UninitializedArray::unsafe_blit_fixed(dst : UninitializedArray[T], dst_offset : Int32, src : FixedArray[T], src_offset : Int32, len : Int32) -> Unit {
  0
}

// -- %fixedarray.make_with_blit (UninitializedArray source) --

#intrinsic("%fixedarray.make_with_blit")
fn[T] UninitializedArray::unsafe_make_and_blit(src : UninitializedArray[T], allocate_len : Int32, src_offset : Int32, dst_offset : Int32, blit_len : Int32) -> UninitializedArray[T] {
  src
}

// -- %fixedarray.make_with_blit (FixedArray source) --

#intrinsic("%fixedarray.make_with_blit")
fn[T] UninitializedArray::unsafe_make_and_blit_from_fixed(src : FixedArray[T], allocate_len : Int32, src_offset : Int32, dst_offset : Int32, blit_len : Int32) -> UninitializedArray[T] {
  src
}

// -- %fixedarray.make_with_init_blit (UninitializedArray source) --

#intrinsic("%fixedarray.make_with_init_blit")
fn[T] UninitializedArray::unsafe_make_and_blit_with_init(src : UninitializedArray[T], allocate_len : Int32, init : T, src_offset : Int32, dst_offset : Int32, blit_len : Int32) -> UninitializedArray[T] {
  src
}

// -- %fixedarray.make_with_init_blit (FixedArray source) --

#intrinsic("%fixedarray.make_with_init_blit")
fn[T] FixedArray::unsafe_make_and_blit(src : FixedArray[T], allocate_len : Int32, init : T, src_offset : Int32, dst_offset : Int32, blit_len : Int32) -> FixedArray[T] {
  src
}

fn check_fill() -> Unit {
  // Ranged fill on a FixedArray: [0,0,0,0,0] -> [0,9,9,0,0].
  let mut fa : FixedArray[Int32] = FixedArray::make(5, 0)
  FixedArray::unchecked_fill(fa, 1, 9, 2)
  println(fa[0].to_string())
  println(fa[1].to_string())
  println(fa[2].to_string())
  println(fa[3].to_string())
  println(fa[4].to_string())
  println(fa.length().to_string())
  // Fill the whole array from 0.
  FixedArray::unchecked_fill(fa, 0, 3, 5)
  println(fa[0].to_string())
  println(fa[4].to_string())
  // Fill an UninitializedArray obtained from a blit (see below).
  let mut src : FixedArray[Int32] = [1, 2, 3, 4]
  let mut ua = UninitializedArray::unsafe_make_and_blit_from_fixed(src, 4, 0, 0, 4)
  UninitializedArray::unchecked_fill(ua, 1, 99, 2)
  println(ua[0].to_string())
  println(ua[1].to_string())
  println(ua[2].to_string())
  println(ua[3].to_string())
  println(ua.length().to_string())
}

fn check_blit() -> Unit {
  // FixedArray <- FixedArray, non-aliasing.
  let mut dst : FixedArray[Int32] = [0, 0, 0, 0, 0]
  let mut src : FixedArray[Int32] = [10, 20, 30]
  FixedArray::unsafe_blit(dst, 1, src, 0, 3)
  println(dst[0].to_string())
  println(dst[1].to_string())
  println(dst[2].to_string())
  println(dst[3].to_string())
  println(dst[4].to_string())
  // Overlapping, destination before source: forward walk.
  let mut xs : FixedArray[Int32] = [1, 2, 3, 4, 5, 6]
  FixedArray::unsafe_blit(xs, 1, xs, 3, 3)
  println(xs[0].to_string())
  println(xs[1].to_string())
  println(xs[2].to_string())
  println(xs[3].to_string())
  println(xs[4].to_string())
  println(xs[5].to_string())
  // Overlapping, destination after source: backward walk.
  let mut ys : FixedArray[Int32] = [1, 2, 3, 4, 5, 6]
  FixedArray::unsafe_blit(ys, 3, ys, 0, 3)
  println(ys[0].to_string())
  println(ys[1].to_string())
  println(ys[2].to_string())
  println(ys[3].to_string())
  println(ys[4].to_string())
  println(ys[5].to_string())
  // String elements: counted references must incref/drop correctly.
  let mut sdst : FixedArray[String] = ["a", "b", "c", "d"]
  let mut ssrc : FixedArray[String] = ["x", "y"]
  FixedArray::unsafe_blit(sdst, 2, ssrc, 0, 2)
  println(sdst[0])
  println(sdst[1])
  println(sdst[2])
  println(sdst[3])
}

fn check_make_with_blit() -> Unit {
  // UninitializedArray <- FixedArray, with a leading gap.
  let mut src : FixedArray[Int32] = [7, 8, 9, 10]
  let ua = UninitializedArray::unsafe_make_and_blit_from_fixed(src, 6, 1, 2, 3)
  println(ua.length().to_string())
  println(ua[2].to_string())
  println(ua[3].to_string())
  println(ua[4].to_string())
  // UninitializedArray <- UninitializedArray.
  let ua2 = UninitializedArray::unsafe_make_and_blit(ua, 5, 2, 1, 3)
  println(ua2.length().to_string())
  println(ua2[1].to_string())
  println(ua2[2].to_string())
  println(ua2[3].to_string())
  // make_with_init_blit on a FixedArray source.
  let fa = FixedArray::unsafe_make_and_blit(src, 6, 42, 1, 2, 3)
  println(fa.length().to_string())
  println(fa[0].to_string())
  println(fa[1].to_string())
  println(fa[2].to_string())
  println(fa[3].to_string())
  println(fa[4].to_string())
  println(fa[5].to_string())
  // make_with_init_blit on an UninitializedArray source.
  let ua3 = UninitializedArray::unsafe_make_and_blit_with_init(ua, 5, 55, 2, 1, 3)
  println(ua3.length().to_string())
  println(ua3[0].to_string())
  println(ua3[1].to_string())
  println(ua3[2].to_string())
  println(ua3[3].to_string())
  println(ua3[4].to_string())
}

fn main {
  check_fill()
  check_blit()
  check_make_with_blit()
}
