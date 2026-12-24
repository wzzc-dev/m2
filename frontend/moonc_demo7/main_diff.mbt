///|
/// Differential twin of `main.mbt` for official `moon`: the same
/// user code with every `#intrinsic` declaration stripped (official
/// `moon` rejects methods on foreign types in user packages). The
/// blit-family operations go through the public checked forms:
/// `FixedArray::fill`, `FixedArray::blit_to`,
/// `UninitializedArray::make_and_blit` and
/// `FixedArray::make_and_blit`, plus `UninitializedArray::unsafe_blit`
/// (public, `#internal(unsafe)`) and indexed assignment. `verify.sh`
/// builds this with the real `moon` (no `MOONC_OVERRIDE`) and
/// requires the output to match `expected.txt` byte for byte, the
/// same file the shim build must match.

fn check_fill() -> Unit {
  let fa : FixedArray[Int32] = FixedArray::make(5, 0)
  fa.fill(9, start=1, end=3)
  println(fa[0].to_string())
  println(fa[1].to_string())
  println(fa[2].to_string())
  println(fa[3].to_string())
  println(fa[4].to_string())
  println(fa.length().to_string())
  fa.fill(3)
  println(fa[0].to_string())
  println(fa[4].to_string())
  let src : FixedArray[Int32] = [1, 2, 3, 4]
  let stage : UninitializedArray[Int32] = UninitializedArray::make(4)
  stage[0] = 1
  stage[1] = 2
  stage[2] = 3
  stage[3] = 4
  let ua : UninitializedArray[Int32] = UninitializedArray::make(4)
  UninitializedArray::unsafe_blit(ua, 0, stage, 0, 4)
  ua[1] = 99
  ua[2] = 99
  println(ua[0].to_string())
  println(ua[1].to_string())
  println(ua[2].to_string())
  println(ua[3].to_string())
  println(ua.length().to_string())
}

fn check_blit() -> Unit {
  let dst : FixedArray[Int32] = [0, 0, 0, 0, 0]
  let src : FixedArray[Int32] = [10, 20, 30]
  src.blit_to(dst, len=3, dst_offset=1)
  println(dst[0].to_string())
  println(dst[1].to_string())
  println(dst[2].to_string())
  println(dst[3].to_string())
  println(dst[4].to_string())
  let xs : FixedArray[Int32] = [1, 2, 3, 4, 5, 6]
  xs.blit_to(xs, len=3, src_offset=3, dst_offset=1)
  println(xs[0].to_string())
  println(xs[1].to_string())
  println(xs[2].to_string())
  println(xs[3].to_string())
  println(xs[4].to_string())
  println(xs[5].to_string())
  let ys : FixedArray[Int32] = [1, 2, 3, 4, 5, 6]
  ys.blit_to(ys, len=3, src_offset=0, dst_offset=3)
  println(ys[0].to_string())
  println(ys[1].to_string())
  println(ys[2].to_string())
  println(ys[3].to_string())
  println(ys[4].to_string())
  println(ys[5].to_string())
  let sdst : FixedArray[String] = ["a", "b", "c", "d"]
  let ssrc : FixedArray[String] = ["x", "y"]
  ssrc.blit_to(sdst, len=2, dst_offset=2)
  println(sdst[0])
  println(sdst[1])
  println(sdst[2])
  println(sdst[3])
}

fn check_make_with_blit() -> Unit {
  let src : FixedArray[Int32] = [7, 8, 9, 10]
  let stage : UninitializedArray[Int32] = UninitializedArray::make(4)
  stage[0] = 7
  stage[1] = 8
  stage[2] = 9
  stage[3] = 10
  let ua : UninitializedArray[Int32] = UninitializedArray::make(6)
  UninitializedArray::unsafe_blit(ua, 2, stage, 1, 3)
  println(ua.length().to_string())
  println(ua[2].to_string())
  println(ua[3].to_string())
  println(ua[4].to_string())
  let ua2 = UninitializedArray::make_and_blit(ua, allocate_len=5, len=3, src_offset=2, dst_offset=1)
  println(ua2.length().to_string())
  println(ua2[1].to_string())
  println(ua2[2].to_string())
  println(ua2[3].to_string())
  let fa = FixedArray::make_and_blit(src, allocate_len=6, init=42, len=3, src_offset=1, dst_offset=2)
  println(fa.length().to_string())
  println(fa[0].to_string())
  println(fa[1].to_string())
  println(fa[2].to_string())
  println(fa[3].to_string())
  println(fa[4].to_string())
  println(fa[5].to_string())
  let ua3 : UninitializedArray[Int32] = UninitializedArray::make(5)
  ua3[0] = 55
  ua3[1] = 55
  ua3[2] = 55
  ua3[3] = 55
  ua3[4] = 55
  UninitializedArray::unsafe_blit(ua3, 1, ua, 2, 3)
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
