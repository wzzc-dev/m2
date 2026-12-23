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
/// A `pub` enum whose `Circle` / `Square` variant names collide
/// with the importing package's own `Shape`: variant names are
/// namespaced per package (`testpkg__Circle`, ...), so both can
/// coexist.
pub enum Shape {
  Circle(Int32)
  Square(Int32, Int32)
}

///|
/// A `pub` trait implemented for `Shape` in this package.
pub trait Area {
  fn area(self : Self) -> Int32
}

///|
impl Area for Shape with fn area(self) {
  match self {
    Circle(r) => r * 10
    Square(w, h) => w + h
  }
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
/// A generic `pub struct` with a generic `pub` impl: the importing
/// package instantiates `impl[T] Sized for Box[T]` per receiver
/// argument (`Box__Int`, `Box__String`).
pub struct Box[T] {
  pub v : T
}

///|
/// A `pub` trait implemented for every `Box[T]` instance.
pub trait Sized {
  fn rank(self : Self) -> Int32
}

///|
impl[T] Sized for Box[T] with fn rank(self) {
  42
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
/// A `pub` compile-time constant used as the base of a derived
/// constant and of importing packages' own `const` initializers.
pub const BASE : Int32 = 40

///|
/// A `pub` compile-time constant derived from another constant of
/// this package (`BASE + 2`): importing packages may reference it
/// from their own `const` initializers and get the folded literal.
pub const DERIVED : Int32 = BASE + 2

///|
/// A `pub` top-level `let` (lowercase, like every `let` binder):
/// treated like a constant in the subset — folded at each use
/// site, read-only in the importer.
pub let base_offset : Int32 = 6 * 7

///|
/// A private constant: not visible across packages.
const HIDDEN : Int32 = 999

///|
/// A private helper called by bare name from the `pub` functions
/// `use_base` and (indirectly, through the `shared` initializer)
/// `use_pub`'s sibling: the importing package must not call it
/// directly, but a merged `pub` function may.
fn base(x : Int32) -> Int32 {
  x + 1
}

///|
/// A degraded top-level `let` (non-foldable initializer: it calls
/// `base`) read by bare name from the `pub` function `use_base`.
/// The initializer is evaluated once by `mb_init_top_lets()`.
let shared : Int32 = base(39)

///|
/// A `pub` function calling the private `base` and reading the
/// `shared` `let` by bare name: extraction mangles both references
/// to `testpkg__base` / `testpkg__shared` and the merge links the
/// non-`pub` declarations on demand.
pub fn use_base(x : Int32) -> Int32 {
  base(x) + shared
}

///|
/// A `pub` function calling the `pub` sibling `double` by bare
/// name: same mangling, for the sibling-is-`pub` case.
pub fn use_pub(x : Int32) -> Int32 {
  double(x)
}
