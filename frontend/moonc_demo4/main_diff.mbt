///|
/// Differential twin of `main.mbt` for official `moon`: the same
/// user code with every `#intrinsic` declaration stripped (official
/// `moon` rejects methods on foreign types in user packages) and
/// the one intrinsic with no user-facing spelling
/// (`%string.unsafe_range_equal`) replaced by a plain helper with
/// the same semantics. Everything else (`Array::length` etc. in
/// `Type::method` spelling) becomes the equivalent method call.
/// `verify.sh` builds this with the real `moon` (no
/// `MOONC_OVERRIDE`) and requires the output to match
/// `expected.txt` byte for byte, the same file the shim build
/// must match.
fn range_equal_equal(a : String, a_start : Int, b : String, b_start : Int, len : Int) -> Bool {
  let mut i = 0
  while i < len {
    if a[a_start + i] != b[b_start + i] {
      return false
    }
    i = i + 1
  }
  true
}

fn main {
  let xs = [10, 20, 30, 40]
  println(xs.length().to_string())
  println(xs[2].to_string())
  println(xs[1].to_string())
  match xs.get(3) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  match xs.get(99) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  xs.set(0, 11)
  println(xs[0].to_string())
  let v = xs.exact_view(start=1, end=3)
  println(v.length().to_string())
  println(v[1].to_string())
  match xs.get_view(start=1, end=2) {
    Some(w) => println(w[0].to_string())
    None => println("none")
  }
  let c = xs.clamped_view(start=2, end=99)
  println(c.length().to_string())
  let uv = v.unsafe_view(start=0, end=1)
  println(uv.unsafe_get(0).to_string())
  let mv = xs.mut_view(start=1, end=3)
  println(mv.length().to_string())
  println(mv[0].to_string())
  mv.set(0, 99)
  println(xs[1].to_string())
  println(mv.unsafe_get(1).to_string())
  mv.unsafe_set(1, 88)
  println(xs[2].to_string())
  let mv2 = mv.mut_view(start=0, end=1)
  println(mv2.length().to_string())
  let me = mv.exact_view(start=0, end=2)
  println(me.length().to_string())
  let uv2 = mv.unsafe_view(start=0, end=2)
  println(uv2.length().to_string())
  let mcl = mv.clamped_view(start=1, end=99)
  println(mcl.length().to_string())
  let fa = FixedArray::from_array([5, 6, 7])
  match fa.get(1) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  let fview = fa.exact_view(start=1, end=3)
  println(fview.length().to_string())
  let fc = fa.clamped_view(start=0, end=99)
  println(fc.length().to_string())
  let bs = Bytes::from_array([b'A', b'B', b'C', b'D'])
  match bs.get(2) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  match bs.get_view(start=1, end=3) {
    Some(bv) => {
      println(bv.length().to_string())
      println(bv[0].to_string())
      println(bv.unsafe_get(1).to_string())
      match bv.get_view(start=1) {
        Some(sub) => println(sub.length().to_string())
        None => println("none")
      }
    }
    None => println("none")
  }
  let s = "hello world"
  println(s.substring(start=0, end=5))
  println(s.substring(start=6, end=11))
  println('A'.to_string())
  println(1.5.to_string())
  println(range_equal_equal("hello", 0, "hello", 0, 5).to_string())
  println(range_equal_equal("hello", 0, "world", 0, 5).to_string())
  println("hello world".contains("world").to_string())
  match "hello world".find("wor") {
    Some(i) => println(i.to_string())
    None => println("none")
  }
}
