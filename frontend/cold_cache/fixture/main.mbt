///|
/// Cold-cache differential fixture: exercises a core package
/// (`moonbitlang/core/byte`) whose sources the frontend subset
/// compiles, plus the builtin prelude the shim supplies. Byte
/// constants are compared, not printed: `.to_string()` on
/// `Byte` is outside the frontend subset.
fn main {
  if @byte.MAX_VALUE == b'\xFF' {
    println("max-ok")
  } else {
    println("max-bad")
  }
  if @byte.MIN_VALUE == b'\x00' {
    println("min-ok")
  } else {
    println("min-bad")
  }
  println("cold-cache".length().to_string())
}
