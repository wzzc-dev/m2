///|
/// Add two integers. Exported as `pub` so the frontend acceptance
/// program can call it via `@testpkg.add` / `using @testpkg { add }`.
pub fn add(a : Int32, b : Int32) -> Int32 {
  a + b
}

///|
/// Double an integer. Exported as `pub` for the same reason.
pub fn double(x : Int32) -> Int32 {
  x * 2
}

///|
/// A private helper: it must NOT be callable from the importing
/// package. The frontend rejects calls to it (visibility check).
fn secret(x : Int32) -> Int32 {
  x + 1000
}

///|
/// Generic identity exported as `pub`; exercises cross-package
/// monomorphization (`testpkg__id__Int` style instance names).
pub fn[T] id(x : T) -> T {
  x
}

///|
/// A `pub` struct with a `pub`/`pub mut`/`priv` field mix: the
/// importing package may construct it and read/write the `pub`
/// fields; the `priv` field is dropped from the merged declaration.
pub struct Coord {
  pub x : Int32
  pub mut y : Int32
  priv cache : Int32
}

///|
/// A `pub` enum whose variant carries a `Coord` payload.
pub enum Figure {
  Disk(Coord)
  Blank
}

///|
/// A `pub` trait implemented for `Coord` in this package.
pub trait Sizable {
  fn size(self : Self) -> Int32
}

///|
impl Sizable for Coord with fn size(self) {
  self.x + self.y
}

///|
/// Sum of a `Coord`'s coordinates; exercises an imported `pub fn`
/// taking an imported `pub struct` argument.
pub fn origin_sum(p : Coord) -> Int32 {
  p.x + p.y
}

///|
/// Nudge a `Coord`'s mutable `y` coordinate; exercises a `pub mut`
/// field write inside the defining package.
pub fn nudge(p : Coord, dy : Int32) -> Unit {
  p.y = p.y + dy
}

///|
/// The current `y` coordinate after a nudge, for the `nudge` test.
pub fn y_of(p : Coord) -> Int32 {
  p.y
}

///|
/// A generic `pub struct`; the importing package instantiates it
/// as `@testpkg.Crate[Int]` and reads the `pub` field.
pub struct Crate[T] {
  pub mut v : T
}

///|
/// Rewrite a `Crate`'s mutable payload; exercises a `pub mut` field
/// write on a generic struct.
pub fn[T] replace_box(b : Crate[T], v : T) -> Unit {
  b.v = v
}

///|
/// A private struct: not visible across packages.
struct SecretStruct {
  x : Int32
}

///|
/// A `pub` compile-time constant: importing packages read it
/// through `@testpkg.MAX_VALUE` / `using @testpkg { MAX_VALUE }`,
/// folded to the literal at each use site.
pub const MAX_VALUE : Int32 = 100

///|
/// A `pub` top-level `let` (lowercase, like every `let` binder):
/// treated like a constant in the subset — folded at each use
/// site, read-only in the importer.
pub let base_offset : Int32 = 6 * 7

///|
/// A private constant: not visible across packages.
const HIDDEN : Int32 = 999
