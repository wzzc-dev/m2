///|
/// Stage-4b-1 acceptance demo for the `frontend/cmd/moonc` shim:
/// the 13 C-class `#intrinsic` declarations for `StringView` /
/// `ReadOnlyArray` (`%stringview.*`, `%string.code_units`,
/// `%stringview.code_units`, `%string.get_opt`, `%string.view_opt`,
/// `%readonlyarray.*`), built through the official `moon` CLI with
/// `MOONC_OVERRIDE` in GeneratedC mode. Every fallback body below
/// is deliberately unrepresentable in the subset (`None` for `T?`,
/// `self`); the frontend synthesizes the body from the intrinsic
/// name and receiver instead. The demo calls intrinsics directly
/// in their `Type::method` spelling and through the user-facing
/// forms (`.at()`, `.length()`, `.get()`, `.get_view()`,
/// `.code_units()`, `.exact_view()`, `.clamped_view()`).
///
/// `main` is split into `check_string`, `check_string_view` and
/// `check_readonlyarray` helpers, like demo4, to stay below the
/// MoonMIR graph-coloring threshold. The print order is unchanged,
/// so `expected.txt` is unaffected.
///
/// Official `moon` cannot compile `#intrinsic` declarations in a
/// user package (methods on foreign types are rejected), so
/// `verify.sh` runs the differential against `main_diff.mbt`: the
/// same user code with the intrinsic declarations stripped, whose
/// result must match `expected.txt` byte for byte.

// -- StringView --

#intrinsic("%stringview.get")
pub fn StringView::at(self : StringView, index : Int32) -> UInt16 {
  0
}

#intrinsic("%stringview.length")
pub fn StringView::length(self : StringView) -> Int32 {
  0
}

#intrinsic("%stringview.unsafe_get")
pub fn StringView::unsafe_get(self : StringView, index : Int32) -> UInt16 {
  0
}

#intrinsic("%stringview.get_opt")
pub fn StringView::get(self : StringView, idx : Int32) -> UInt16? {
  None
}

#intrinsic("%stringview.view_opt")
pub fn StringView::get_view(self : StringView, start~ : Int32 = 0, end? : Int32) -> StringView? {
  None
}

#intrinsic("%stringview.code_units")
pub fn StringView::code_units(self : StringView) -> ArrayView[UInt16] {
  self
}

// -- String: code-unit access and windows --

#intrinsic("%string.get_opt")
pub fn String::get(self : String, idx : Int32) -> UInt16? {
  None
}

#intrinsic("%string.view_opt")
pub fn String::get_view(self : String, start~ : Int32 = 0, end? : Int32) -> StringView? {
  None
}

#intrinsic("%string.code_units")
pub fn String::code_units(self : String) -> ArrayView[UInt16] {
  self
}

// -- ReadOnlyArray --

#intrinsic("%readonlyarray.get_opt")
pub fn[T] ReadOnlyArray::get(self : ReadOnlyArray[T], index : Int32) -> T? {
  None
}

#intrinsic("%readonlyarray.view")
pub fn[T] ReadOnlyArray::exact_view(self : ReadOnlyArray[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T] {
  self
}

#intrinsic("%readonlyarray.view_opt")
pub fn[T] ReadOnlyArray::get_view(self : ReadOnlyArray[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T]? {
  None
}

#intrinsic("%readonlyarray.clamped_view")
pub fn[T] ReadOnlyArray::clamped_view(self : ReadOnlyArray[T], start~ : Int32 = 0, end? : Int32) -> ArrayView[T] {
  self
}

fn check_string() -> Unit {
  let s = "hello"
  match String::get(s, 1) {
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
  let cu = String::code_units(s)
  println(cu.length().to_string())
  println(cu[0].to_string())
  println(cu[4].to_string())
  match String::get_view(s, 1, 4) {
    Some(view) => {
      println(StringView::length(view).to_string())
      println(StringView::at(view, 0).to_string())
      println(StringView::at(view, 2).to_string())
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
  match String::get(emoji, 1) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  match String::get(emoji, 2) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  match String::get_view(emoji, 1, 2) {
    Some(_) => println("some")
    None => println("none")
  }
  match String::get_view(emoji, 1, 3) {
    Some(view) => println(StringView::length(view).to_string())
    None => println("none")
  }
}

fn check_string_view() -> Unit {
  let s = "hello world"
  match String::get_view(s, 0, 5) {
    Some(view) => {
      match StringView::get_view(view, 1, 3) {
        Some(sub) => {
          println(StringView::length(sub).to_string())
          println(StringView::at(sub, 0).to_string())
        }
        None => println("none")
      }
    }
    None => println("none")
  }
  match s.get_view(start=0, end=5) {
    Some(view) => {
      println(StringView::length(view).to_string())
      match StringView::get(view, 1) {
        Some(v) => println(v.to_string())
        None => println("none")
      }
      match view.get(99) {
        Some(v) => println(v.to_string())
        None => println("none")
      }
      println(StringView::unsafe_get(view, 2).to_string())
      let cu = StringView::code_units(view)
      println(cu.length().to_string())
      println(cu[0].to_string())
      println(cu[4].to_string())
      match view.get_view(start=2) {
        Some(sub) => {
          println(StringView::length(sub).to_string())
          println(StringView::at(sub, 0).to_string())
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
  let mut ro : ReadOnlyArray[Int32] = [10, 20, 30, 40]
  match ReadOnlyArray::get(ro, 2) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  match ro.get(99) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  match ReadOnlyArray::get(ro, -1) {
    Some(v) => println(v.to_string())
    None => println("none")
  }
  let v = ReadOnlyArray::exact_view(ro, 1, 3)
  println(v.length().to_string())
  println(v[0].to_string())
  println(v[1].to_string())
  match ReadOnlyArray::get_view(ro, 1, 2) {
    Some(w) => println(w.length().to_string())
    None => println("none")
  }
  match ro.get_view(start=3, end=2) {
    Some(_) => println("some")
    None => println("none")
  }
  let c = ReadOnlyArray::clamped_view(ro, 2, 99)
  println(c.length().to_string())
  println(c[0].to_string())
  let c2 = ReadOnlyArray::clamped_view(ro, -5, 1)
  println(c2.length().to_string())
  println(c2[0].to_string())
  let mut ro2 : ReadOnlyArray[String] = ["a", "bb", "ccc"]
  match ReadOnlyArray::get(ro2, 1) {
    Some(v) => println(v)
    None => println("none")
  }
  let sv = ReadOnlyArray::exact_view(ro2, 1, 3)
  println(sv.length().to_string())
  println(sv[1])
}

fn main {
  check_string()
  check_string_view()
  check_readonlyarray()
}
