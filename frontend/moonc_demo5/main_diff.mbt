///|
/// Differential twin of `main.mbt` for official `moon`: the same
/// user code with every `#intrinsic` declaration stripped (official
/// `moon` rejects methods on foreign types in user packages).
/// `ReadOnlyArray` values come from `ReadOnlyArray::from_array`
/// over an `ArrayView`, the core construction path; everything else
/// is plain method calls. `verify.sh` builds this with the real
/// `moon` (no `MOONC_OVERRIDE`) and requires the output to match
/// `expected.txt` byte for byte, the same file the shim build
/// must match.
fn check_string() -> Unit {
  let s = "hello"
  match s.get(1) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  match s.get(99) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  match s.get(-1) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  let cu = s.code_units()
  println(cu.length().to_string())
  println(cu[0].to_string())
  println(cu[4].to_string())
  match s.get_view(start=1, end=4) {
    Some(view) => {
      println(view.length().to_string())
      println(view.at(0).to_string())
      println(view.at(2).to_string())
    }
    None => println("none")
  }
  match s.get_view(start=4, end=99) {
    Some(_) => println("some")
    None => println("none")
  }
  // Surrogate-pair cuts: "a🤣b" is the code units
  // [97, 55358, 56611, 98]; a cut on the trailing surrogate
  // (index 2) yields None, a cut on the leading surrogate is fine.
  let emoji = "a🤣b"
  match emoji.get(1) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  match emoji.get(2) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  match emoji.get_view(start=1, end=2) {
    Some(_) => println("some")
    None => println("none")
  }
  match emoji.get_view(start=1, end=3) {
    Some(view) => println(view.length().to_string())
    None => println("none")
  }
}

fn check_string_view() -> Unit {
  let s = "hello world"
  match s.get_view(start=0, end=5) {
    Some(view) => {
      match view.get_view(start=1, end=3) {
        Some(sub) => {
          println(sub.length().to_string())
          println(sub.at(0).to_string())
        }
        None => println("none")
      }
    }
    None => println("none")
  }
  match s.get_view(start=0, end=5) {
    Some(view) => {
      println(view.length().to_string())
      match view.get(1) {
        Some(v) => println(v.to_string())
        None => println("none")
      }
      match view.get(99) {
        Some(v) => println(v.to_string())
        None => println("none")
      }
      println(view.unsafe_get(2).to_string())
      let cu = view.code_units()
      println(cu.length().to_string())
      println(cu[0].to_string())
      println(cu[4].to_string())
      match view.get_view(start=2) {
        Some(sub) => {
          println(sub.length().to_string())
          println(sub.at(0).to_string())
        }
        None => println("none")
      }
      match view.get_view(start=4, end=99) {
        Some(_) => println("some")
        None => println("none")
      }
    }
    None => println("none")
  }
}

fn check_readonlyarray() -> Unit {
  let ro = ReadOnlyArray::from_array([10, 20, 30, 40])
  match ro.get(2) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  match ro.get(99) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  match ro.get(-1) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  let v = ro.exact_view(start=1, end=3)
  println(v.length().to_string())
  println(v[0].to_string())
  println(v[1].to_string())
  match ro.get_view(start=1, end=2) {
    Some(w) => println(w.length().to_string())
    None => println("none")
  }
  match ro.get_view(start=3, end=2) {
    Some(_) => println("some")
    None => println("none")
  }
  let c = ro.clamped_view(start=2, end=99)
  println(c.length().to_string())
  println(c[0].to_string())
  let c2 = ro.clamped_view(start=-5, end=1)
  println(c2.length().to_string())
  println(c2[0].to_string())
  let ro2 = ReadOnlyArray::from_array(["a", "bb", "ccc"])
  match ro2.get(1) {
    Some(v) => println(v)
    None => println("none")
  }
  let sv = ro2.exact_view(start=1, end=3)
  println(sv.length().to_string())
  println(sv[1])
}

fn main {
  check_string()
  check_string_view()
  check_readonlyarray()
}
