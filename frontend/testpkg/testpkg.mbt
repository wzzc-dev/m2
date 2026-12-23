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
