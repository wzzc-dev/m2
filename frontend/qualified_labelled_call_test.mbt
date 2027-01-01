///|
test "qualified Type::method labelled call on a generic declaration" {
  // Core's `Array::shuffle` / `Array::shuffle_in_place` shape: a
  // generic `Type::method` called with a labelled function-value
  // parameter.
  let source =
    #|pub fn[T] Array::swap(self : Array[T], i : Int32, j : Int32) -> Unit {
    #|  let t = self[i]
    #|  self[i] = self[j]
    #|  self[j] = t
    #|}
    #|pub fn[T] Array::shuffle_in_place(
    #|  self : Array[T],
    #|  rand~ : (Int32) -> Int32,
    #|) -> Unit {
    #|  let n = self.length()
    #|  for i in n>..1 {
    #|    let j = rand(i + 1) % (i + 1)
    #|    self.swap(i, j)
    #|  }
    #|}
    #|pub fn[T] Array::shuffle(self : Array[T], rand~ : (Int32) -> Int32) -> Array[T] {
    #|  let new_arr = self.copy()
    #|  Array::shuffle_in_place(new_arr, rand~)
    #|  new_arr
    #|}
    #|fn rand1(upper : Int32) -> Int32 { upper }
    #|fn run() -> Array[Int32] {
    #|  let arr : Array[Int32] = [1, 2, 3, 4, 5, 6, 7]
    #|  let shuffled = Array::shuffle(arr, rand=fn(upper : Int32) { upper })
    #|  Array::shuffle_in_place(arr, rand=fn(upper : Int32) { upper })
    #|  shuffled
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @run()")
}

///|
test "imported Type::method labelled call with a defaulted parameter" {
  // Core's `@random.Rand::chacha8(seed=...)` shape: a qualified
  // call into an imported package whose parameter has a default.
  let dep =
    #|pub struct Rand { mut seed : Bytes }
    #|pub fn Rand::chacha8(
    #|  seed~ : Bytes = b"ABCDEFGHIJKLMNOPQRSTUVWXYZ123456",
    #|) -> Rand {
    #|  { seed: seed }
    #|}
    #|pub fn Rand::int(self : Rand) -> Int32 { self.seed.length() }
    #|
  let main =
    #|import { "moonbitlang/core/random" @random }
    #|fn rand1(upper : Int32) -> Int32 {
    #|  let rng = @random.Rand::chacha8(seed=b"ABCDEFGHIJKLMNOPQRSTUVWXYZ123456")
    #|  rng.int() % upper
    #|}
    #|fn run() -> Int32 { rand1(10) }
    #|
  let ir = @frontend.compile_ir_with_imports(main, Map([("moonbitlang/core/random", dep)])).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define i32 @run()")
  assert_has(ir, "define i32 @random__Rand__int")
}

///|
test "qualified labelled call with pun labels and defaults" {
  // Core's `Array::unsafe_make_and_blit_from_fixed(arr,
  // allocate_len=len, len~)` shape: a pun label supplies the
  // already-bound local.
  let source =
    #|fn[T] build(src : Array[T], allocate_len~ : Int32, len~ : Int32) -> Int32 {
    #|  allocate_len + len
    #|}
    #|fn use_it(xs : Array[Int], len : Int32) -> Int32 {
    #|  build(xs, allocate_len=len, len~)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @use_it(ptr %xs, i32 %len)")
}

///|
test "multiline qualified labelled call with a trailing pun" {
  // Core's `FixedArray::make_and_blit(..., allocate_len=len,
  // init=0, len~)` shape: the labelled arguments span lines and
  // the pun label is last.
  let source =
    #|fn[T] build(
    #|  src : Array[T],
    #|  allocate_len~ : Int32,
    #|  init~ : T,
    #|  len~ : Int32,
    #|  src_offset~ : Int32 = 0,
    #|) -> Int32 {
    #|  allocate_len + len + src_offset
    #|}
    #|fn use_it(xs : Array[Int]) -> Int32 {
    #|  let len = xs.length()
    #|  build(
    #|    xs,
    #|    allocate_len=len,
    #|    init=0,
    #|    len~,
    #|  )
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @use_it(ptr %xs)")
}

///|
test "qualified generic call with optional defaults referencing earlier parameters" {
  // Core's `Array::blit_to(src, dst, len=6)` / `Array::blit_to(src,
  // dst)` shape: `len~` defaults to `self.length()`, evaluated at
  // the call site against the receiver argument.
  let source =
    #|pub fn[A] Array::blit_to(
    #|  self : Array[A],
    #|  dst : Array[A],
    #|  len~ : Int32 = self.length(),
    #|  src_offset~ : Int32 = 0,
    #|  dst_offset~ : Int32 = 0,
    #|) -> Unit {
    #|  let _ = (dst, len, src_offset, dst_offset)
    #|}
    #|fn copy(src : Array[Int], dst : Array[Int]) -> Unit {
    #|  Array::blit_to(src, dst, len=2, src_offset=1, dst_offset=1)
    #|  Array::blit_to(src, dst, len=6)
    #|  Array::blit_to(src, dst)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @copy(ptr %src, ptr %dst)")
}

///|
test "#callsite(autofill(loc)) fills an omitted loc~ : SourceLoc" {
  // Core `debug::assert_eq` / `debug_inspect` / `json_inspect`
  // declare a `loc~ : SourceLoc` (and `debug_inspect` an
  // `args_loc~ : ArgsLoc`) that the compiler autofills at every
  // call site; the subset has no location values, so an omitted
  // `loc~` is filled with a `ResSourceLoc` null placeholder
  // instead of a "missing required labelled argument" error.
  // Both generic and non-generic declarations, positional and
  // labelled call shapes, route through the same gap fill.
  let generic =
    #|#callsite(autofill(loc))
    #|pub fn[T] assert_eq(a : T, b : T, msg? : String, loc~ : SourceLoc) -> Unit raise {
    #|  if a != b { abort("no") }
    #|}
    #|fn main() -> Int {
    #|  assert_eq(1, 2)
    #|  assert_eq(1, 2, msg="x")
    #|  0
    #|}
  let ir = ir_of(generic)
  assert_has(ir, "define i32 @main()")
  let _ = riscv_of(generic)
  let _ = aarch64_of(generic)
  let plain =
    #|#callsite(autofill(loc))
    #|pub fn spawn(f : (Int) -> Unit, loc~ : SourceLoc) -> Int {
    #|  f(1)
    #|  0
    #|}
    #|fn main() -> Int {
    #|  spawn(fn(x) { () })
    #|}
  let _ = ir_of(plain)
  let bad_loc =
    #|#callsite(autofill(loc))
    #|pub fn spawn(f : (Int) -> Unit, loc~ : SourceLoc) -> Int {
    #|  f(1)
    #|  0
    #|}
    #|fn main() -> Int {
    #|  spawn(fn(x) { () }, loc=42)
    #|}
  expect_failure(
    bad_loc, "argument 2 of call to 'spawn': expected SourceLoc, found Int",
  )
}
