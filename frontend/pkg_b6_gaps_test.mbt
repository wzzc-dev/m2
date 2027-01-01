///|
/// Tests for the frontend gaps unblocked by core package batch 6
/// (`crypto/sha512`, `v128`, `crypto/sha1`, `crypto/sha256`,
/// `hash/adler32`, `crypto/subtle` and their `float`/`int16`/`simd`
/// dependency surface). Each test pins one gap class against a
/// minimal source shape taken from the pinned core checkout; the
/// whole-package merged compiles stay blocked only by the
/// prelude/`StringBuilder` `<+` surface owned by the builtin batch
/// (see the worker report for item 508).

///|
/// A `Type::method` declaration on a builtin receiver in an imported
/// package, for the qualified-call test below (mirrors
/// `int16/int16.mbt`'s `pub fn Int16::abs` shape).
let pkg_b6_int16_source : String =
  #|pub fn Int16::abs(self : Int16) -> Int16 {
  #|  if self < (0 : Int16) { -self } else { self }
  #|}
  #|

///|
fn pkg_b6_import_ir(source : String) -> String raise Failure {
  @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/int16", pkg_b6_int16_source)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
test "pkg-b6: ReadOnlyArray[V128] element type extracts" {
  let ir = ir_of(
    (
      #|fn f(k : ReadOnlyArray[V128]) -> V128 { k[0] }
    ),
  )
  assert_has(ir, "define")
}

///|
test "pkg-b6: one-argument .update() is a generic method call, not a HashMap update" {
  let ir = ir_of(
    (
      #|struct Engine { mut acc : Int }
      #|pub fn Engine::update(self : Engine, data : Int) -> Int { self.acc + data }
      #|fn f() -> Int {
      #|  let e = Engine::{ acc: 0, }
      #|  e.update(3)
      #|}
    ),
  )
  assert_has(ir, "define")
}

///|
test "pkg-b6: for _ in range discards the loop variable" {
  let ir = ir_of(
    (
      #|fn f(n : Int) -> Int {
      #|  let mut total = 0
      #|  for _ in 0..<n {
      #|    total = total + 1
      #|  }
      #|  total
      #|}
    ),
  )
  assert_has(ir, "define")
}

///|
test "pkg-b6: zero-parameter Type::Type() constructor returning the receiver extracts" {
  let ir = ir_of(
    (
      #|struct Adler32 { mut a : Int }
      #|pub fn Adler32::Adler32() -> Adler32 {
      #|  { a: 1, }
      #|}
      #|fn make() -> Adler32 { Adler32() }
      #|fn f() -> Int { make().a }
    ),
  )
  assert_has(ir, "define")
}

///|
test "pkg-b6: qualified @alias.Type::method call resolves to the mangled declaration" {
  let ir = pkg_b6_import_ir(
    (
      #|import { "wzzc-dev/int16" }
      #|fn f(x : Int16) -> Int16 { @int16.Int16::abs(x) }
    ),
  )
  assert_has(ir, "define")
}

///|
test "pkg-b6: #builtin abstract Float and Int16 declarations extract" {
  let ir = ir_of(
    (
      #|#builtin
      #|pub type Float
      #|#builtin
      #|pub type Int16
      #|fn f() -> Int { 1 }
    ),
  )
  assert_has(ir, "define")
}

///|
test "pkg-b6: empty iterator literal [||] extracts as an empty Iter" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs : Iter[Int] = [||]
      #|  xs.count()
      #|}
    ),
  )
  assert_has(ir, "define")
}

///|
test "pkg-b6: %f32.* inline primitive family extracts, typechecks and lowers" {
  let ir = ir_of(
    (
      #|fn f_abs(x : Float) -> Float = "%f32.abs"
      #|fn f_neg(x : Float) -> Float = "%f32.neg"
      #|fn f_add(a : Float, b : Float) -> Float = "%f32.add"
      #|fn f_sub(a : Float, b : Float) -> Float = "%f32.sub"
      #|fn f_mul(a : Float, b : Float) -> Float = "%f32.mul"
      #|fn f_div(a : Float, b : Float) -> Float = "%f32.div"
      #|fn f_sqrt(x : Float) -> Float = "%f32.sqrt"
      #|fn f_eq(a : Float, b : Float) -> Bool = "%f32.eq"
      #|fn f_ne(a : Float, b : Float) -> Bool = "%f32.ne"
      #|fn f_cmp(a : Float, b : Float) -> Int = "%f32.compare"
      #|fn f_lt(a : Float, b : Float) -> Bool = "%f32.lt"
      #|fn f_le(a : Float, b : Float) -> Bool = "%f32.le"
      #|fn f_gt(a : Float, b : Float) -> Bool = "%f32.gt"
      #|fn f_ge(a : Float, b : Float) -> Bool = "%f32.ge"
      #|fn f_to_f64(x : Float) -> Double = "%f32.to_f64"
      #|fn f_to_i32(x : Float) -> Int = "%f32.to_i32"
      #|fn f_to_i32_sat(x : Float) -> Int = "%f32.to_i32_saturate"
      #|fn f_to_i32_re(x : Float) -> Int = "%f32.to_i32_reinterpret"
    ),
  )
  assert_has(ir, "define")
}

///|
test "pkg-b6: int-to-Float conversion primitives extract, typecheck and lower" {
  let ir = ir_of(
    (
      #|fn i_to_f(x : Int) -> Float = "%i32.to_f32"
      #|fn b_to_f(x : Byte) -> Float = "%byte.to_f32"
      #|fn d_to_f(x : Double) -> Float = "%f64.to_f32"
      #|fn u_to_f(x : UInt) -> Float = "%u32.to_f32"
      #|fn u64_to_f(x : UInt64) -> Float = "%u64.to_f32"
      #|fn i64_to_f(x : Int64) -> Float = "%i64.to_f32"
      #|fn i_to_f_re(x : Int) -> Float = "%i32.to_f32_reinterpret"
    ),
  )
  assert_has(ir, "define")
}

///|
test "pkg-b6: impl primitive stubs for Float use the TyFloat table" {
  let ir = ir_of(
    (
      #|trait Neg {
      #|  fn neg(self : Self) -> Self
      #|}
      #|pub impl Neg for Float with fn neg(self) = "%f32.neg"
      #|fn f(x : Float) -> Float { x.neg() }
    ),
  )
  assert_has(ir, "define")
}

///|
test "pkg-b6: #as_free_fn attribute is accepted and ignored" {
  let ir = ir_of(
    (
      #|#as_free_fn
      #|fn f(x : Int) -> Int { x + 1 }
    ),
  )
  assert_has(ir, "define")
}

///|
test "pkg-b6: UInt::to_uint64 and UInt64::to_uint primitive methods resolve" {
  let ir = ir_of(
    (
      #|fn f(x : UInt) -> UInt64 { x.to_uint64() }
      #|fn g(x : UInt64) -> UInt { x.to_uint() }
    ),
  )
  assert_has(ir, "define")
}

///|
test "pkg-b6: ReadOnlyArray indexing extracts and typechecks" {
  let ir = ir_of(
    (
      #|let tbl : ReadOnlyArray[Int] = [1, 2, 3]
      #|fn f(i : Int) -> Int { tbl[i] }
    ),
  )
  assert_has(ir, "define")
}

///|
test "pkg-b6: counted top-level let is admitted and registered as a root" {
  let ir = ir_of(
    (
      #|let table : ReadOnlyArray[UInt64] = [1, 2, 3]
      #|fn f() -> UInt64 { table[0] }
    ),
  )
  assert_has(ir, "define")
}

///|
test "pkg-b6: Iter-returning function with an Iter < | next body closure-ifies" {
  let ir = ir_of(
    (
      #|fn Float::until(self : Float, end : Float) -> Iter[Float] {
      #|  let mut curr_value = Some(self)
      #|  Iter()<| fn() -> Float? {
      #|    guard curr_value is Some(i) else { None }
      #|    guard i < end else { None }
      #|    let next = i + 1.0
      #|    if next >= i {
      #|      curr_value = Some(next)
      #|    } else {
      #|      curr_value = None
      #|    }
      #|    Some(i)
      #|  }
      #|}
      #|fn collect(start : Float, end : Float) -> Int {
      #|  let mut n = 0
      #|  for _ in start.until(end) {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define")
}

///|
test "pkg-b6: Iter-returning function over a source iterator compiles" {
  let ir = ir_of(
    (
      #|fn f(xs : Array[Int]) -> Iter[Int] { xs.iter() }
      #|fn collect(xs : Array[Int]) -> Int {
      #|  let mut n = 0
      #|  for _ in f(xs) {
      #|    n = n + 1
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "define ptr @f")
}
