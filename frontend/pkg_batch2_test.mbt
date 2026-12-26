///|
/// Core package batch 2 (`hash/fnv`, `async/internal/io_buffer`,
/// `path/internal/ffi`, `async/internal/bytes_util`, `byte`,
/// `option`) frontend gaps, pinned against the core checkout
/// `c08494f`. Each test pins one gap class fixed for the batch.
test "zero-parameter Type::method constructor on its own receiver" {
  // Core `Fnv32a::Fnv32a()` (hash/fnv) and `Buffer::new` shapes:
  // an associated function with no parameters whose return type
  // is the receiver itself.
  let source =
    #|struct Fnv32a {
    #|  mut state : UInt32
    #|}
    #|pub fn Fnv32a::Fnv32a() -> Fnv32a {
    #|  { state: 0x811c9dc5U, }
    #|}
    #|fn make() -> Fnv32a { Fnv32a::Fnv32a() }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Fnv32a__Fnv32a()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "zero-parameter Type::method on a non-receiver return is rejected" {
  let bad =
    #|struct Fnv32a {
    #|  mut state : UInt32
    #|}
    #|pub fn Fnv32a::other() -> UInt32 { 0U }
  expect_failure(bad, "requires a first parameter of type 'Fnv32a'")
}

///|
test "#as_free_fn attribute is accepted" {
  let source =
    #|struct Buffer {
    #|  mut len : Int32
    #|}
    #|#as_free_fn
    #|pub fn Buffer::new(size : Int32) -> Buffer {
    #|  { len: size, }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Buffer__new(i32 %size)")
}

///|
test "platform cfg predicate selects the native branch" {
  // Core `path/internal/ffi/is_windows.mbt` gates the constant on
  // `all(target="native", platform="windows")` vs
  // `all(target="native", not(platform="windows"))`.
  let source =
    #|#cfg(all(target="native", platform="windows"))
    #|pub const IS_WINDOWS = true
    #|#cfg(all(target="native", not(platform="windows")))
    #|pub const IS_WINDOWS = false
    #|fn is_win() -> Bool { IS_WINDOWS }
  let ir = ir_of(source)
  assert_has(ir, "define i1 @is_win()")
}

///|
test "inspect with content asserts the Show formatting" {
  let source =
    #|test "inspect content" {
    #|  inspect(255U, content="255")
    #|  inspect("hi", content="hi")
    #|}
  let module = @frontend.compile_test_main(source) catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  let text = module.to_string()
  assert_has(text, "define void @test_main()")
  assert_has(text, "define void @mbtest_0()")
}

///|
test "inspect without content lowers to a print" {
  let source =
    #|test "inspect bare" {
    #|  inspect(42)
    #|}
  let module = @frontend.compile_test_main(source) catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  let text = module.to_string()
  assert_has(text, "define void @test_main()")
  assert_has(text, "define void @mbtest_0()")
}

///|
test "inspect rejects a non-Show value" {
  let bad =
    #|test "inspect struct" {
    #|  inspect(make_point())
    #|}
    #|struct Point {
    #|  x : Int32
    #|}
    #|fn make_point() -> Point { { x: 1, } }
  let message : String? = try {
    let _ = @frontend.compile_test_main(bad)
    None
  } catch {
    FrontendError(message) => Some(message)
  }
  match message {
    Some(message) =>
      if !message.contains(
          "'inspect' only supports integer, Float, Double, Bool, String, Bytes, Array and FixedArray".to_string_view(),
        ) {
        fail("expected inspect non-Show rejection, got:\n  " + message)
      }
    None =>
      fail("expected FrontendError, but compilation succeeded for:\n" + bad)
  }
}

///|
test "BytesView data start_offset length unsafe_get" {
  let source =
    #|fn first_byte(view : BytesView) -> Byte { view.unsafe_get(0) }
    #|fn backing(view : BytesView) -> Bytes { view.data() }
    #|fn offset(view : BytesView) -> Int32 { view.start_offset() }
    #|fn view_len(view : BytesView) -> Int32 { view.length() }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @first_byte(ptr %view)")
  assert_has(ir, "define ptr @backing(ptr %view)")
  assert_has(ir, "define i32 @offset(ptr %view)")
  assert_has(ir, "define i32 @view_len(ptr %view)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Bytes unsafe_get reads a byte at an absolute index" {
  let source =
    #|fn byte_at(bytes : Bytes, index : Int32) -> Byte {
    #|  bytes.unsafe_get(index)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @byte_at(ptr %bytes, i32 %index)")
}

///|
test "Byte to_uint64 and popcnt" {
  let source =
    #|fn wide(b : Byte) -> UInt64 { b.to_uint64() }
    #|fn bits(b : Byte) -> Int32 { b.popcnt() }
  let ir = ir_of(source)
  assert_has(ir, "define i64 @wide(i32 %b)")
  assert_has(ir, "define i32 @bits(i32 %b)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Byte to_int and to_uint on a Byte receiver" {
  let source =
    #|fn as_int(b : Byte) -> Int32 { b.to_int() }
    #|fn as_uint(b : Byte) -> UInt32 { b.to_uint() }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @as_int(i32 %b)")
  assert_has(ir, "define i32 @as_uint(i32 %b)")
}

///|
test "struct literal field takes its declared type for nested inference" {
  // `FixedArray::make(size, 0)` inside a struct literal: the
  // element type of the literal `0` must come from the field's
  // declared `FixedArray[Byte]`, not the enclosing expectation.
  let source =
    #|struct Buffer {
    #|  mut buf : FixedArray[Byte]
    #|  mut len : Int32
    #|}
    #|fn new_buffer(size : Int32) -> Buffer {
    #|  { buf: FixedArray::make(size, 0), len: 0, }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @new_buffer(i32 %size)")
}

///|
test "Type::method receiver field assignment with a non-self name" {
  // Core `Buffer::clear(buf : Buffer)`: the receiver parameter is
  // named `buf`, not `self`; field writes through it must lower.
  let source =
    #|struct Buffer {
    #|  mut buf : FixedArray[Byte]
    #|  mut start : Int32
    #|  mut len : Int32
    #|}
    #|pub fn Buffer::clear(buf : Buffer) -> Unit {
    #|  buf.buf = []
    #|  buf.start = 0
    #|  buf.len = 0
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @Buffer__clear(ptr %buf)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Type::method receiver field assignment with self" {
  let source =
    #|struct Counter {
    #|  mut value : Int32
    #|}
    #|pub fn Counter::reset(self : Counter) -> Unit {
    #|  self.value = 0
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @Counter__reset(ptr %self)")
}

///|
test "struct parameter field assignment reaches the shared heap object" {
  // Batch 1: a struct-typed parameter is a local binding whose
  // heap object is shared with the caller, so writing through a
  // `mut` field is accepted (cell-allocated at lowering).
  let source =
    #|struct Point {
    #|  mut x : Int32
    #|}
    #|fn reset(p : Point) -> Unit {
    #|  p.x = 0
    #|}
    #|fn main_point() -> Int32 {
    #|  let mut p = Point::{ x: 7 }
    #|  reset(p)
    #|  p.x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @reset(ptr %p)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "builtin StringBuilder constructor and append methods" {
  let source =
    #|fn render() -> String {
    #|  let builder = StringBuilder()
    #|  builder.write_char('x')
    #|  builder.write_string("hi")
    #|  builder.to_string()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @StringBuilder__StringBuilder(i32 %capacity)")
  assert_has(ir, "define void @StringBuilder__write_char(ptr %self, i32 %ch)")
  assert_has(ir, "define ptr @render()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "builtin StringBuilder with capacity argument" {
  let source =
    #|fn sized() -> String {
    #|  let builder = StringBuilder(capacity=16)
    #|  builder.to_string()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @sized()")
}

///|
test "template writing appends to a StringBuilder" {
  let source =
    #|fn render(code : UInt32) -> String {
    #|  let builder = StringBuilder()
    #|  builder <+ "\\x\{code.to_string(radix=16)}"
    #|  builder <+ "\\r"
    #|  builder.to_string()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @render(i32 %code)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "template writing on a non-StringBuilder receiver is rejected" {
  let bad =
    #|fn write_demo(logger : &Logger, msg : String) -> Unit {
    #|  logger <+ "value: \{msg}"
    #|}
  expect_failure(
    bad, "template writing '<+' requires a 'StringBuilder' receiver in the subset, found &Logger",
  )
}

///|
test "FixedArray blit_to dot form" {
  let source =
    #|fn copy_into(
    #|  src : FixedArray[Byte],
    #|  dst : FixedArray[Byte],
    #|  len : Int32,
    #|) -> Unit {
    #|  src.blit_to(dst, len=len, src_offset=1)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @copy_into(ptr %src, ptr %dst, i32 %len)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "FixedArray blit_to qualified form" {
  let source =
    #|fn copy_into(
    #|  src : FixedArray[Byte],
    #|  dst : FixedArray[Byte],
    #|  len : Int32,
    #|) -> Unit {
    #|  FixedArray::blit_to(src, dst, len=len)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @copy_into(ptr %src, ptr %dst, i32 %len)")
}

///|
test "empty array literal takes a FixedArray field type" {
  let source =
    #|struct Buffer {
    #|  mut buf : FixedArray[Byte]
    #|}
    #|pub fn Buffer::clear(buf : Buffer) -> Unit {
    #|  buf.buf = []
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @Buffer__clear(ptr %buf)")
}

///|
test "Option unwrap_or and unwrap_or_else synthesize a match" {
  // Core `builtin/option.mbt` methods are not merged; the subset
  // desugars them on `Option[T]` receivers.
  let source =
    #|fn pick(x : Int?, fallback : Int) -> Int { x.unwrap_or(fallback) }
    #|fn pick_lazy(x : Int?, make : () -> Int) -> Int { x.unwrap_or_else(make) }
    #|fn pick_default(x : Int?) -> Int { x.unwrap_or_default() }
    #|fn some() -> Int { Some(3).unwrap_or(0) }
    #|fn none() -> Int { None.unwrap_or_else(() => 7) }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @pick(ptr %x, i32 %fallback)")
  assert_has(ir, "define i32 @some()")
  assert_has(ir, "define i32 @none()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Option map, bind, filter and map_or desugar" {
  let source =
    #|fn doubled(x : Int?) -> Int? { x.map(v => v * 2) }
    #|fn chained(x : Int?) -> Int? { x.bind(v => Some(v + 1)) }
    #|fn kept(x : Int?) -> Int? { x.filter(v => v > 0) }
    #|fn or_default(x : Int?) -> Int { x.map_or(0, v => v * 10) }
    #|fn or_lazy(x : Int?) -> Int { x.map_or_else(() => 5, v => v) }
    #|fn flat(x : Int??) -> Int? { x.flatten() }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @doubled(ptr %x)")
  assert_has(ir, "define ptr @chained(ptr %x)")
  assert_has(ir, "define i32 @or_default(ptr %x)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Option compare dispatches through scalar Compare prims" {
  let source =
    #|fn cmp(x : Int?, y : Int?) -> Int { x.compare(y) }
    #|fn lt(x : Int, y : Int) -> Bool { x < y }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @cmp(ptr %x, ptr %y)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Option iter pulls once through a consumed flag" {
  let source =
    #|fn total(x : Int?) -> Int {
    #|  let mut acc = 0
    #|  x.iter().each(v => { acc = acc + v })
    #|  acc
    #|}
  let ir = ir_of(source)
  assert_has(ir, "iter_each_cond")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Option equality compares tags and payloads" {
  let source =
    #|fn same(x : Int?, y : Int?) -> Bool { x == y }
    #|fn diff(x : Int?, y : Int?) -> Bool { x != y }
  let ir = ir_of(source)
  assert_has(ir, "define i1 @same(ptr %x, ptr %y)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "bare None in a let infers its element type from a method use" {
  let source =
    #|fn flag() -> Int {
    #|  let none = Option::None
    #|  let some = Option::Some(42)
    #|  none.compare(some)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @flag()")
}

///|
test "inspect with a multi-line content folds string literals" {
  let source =
    #|test "multiline inspect" {
    #|  inspect(42, content=(
    #|    #|42
    #|    #|
    #|  ))
    #|}
  let module = @frontend.compile_test_main(source) catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  let text = module.to_string()
  assert_has(text, "define void @mbtest_0()")
}

///|
test "StringBuilder used only in a test block is emitted" {
  let source =
    #|test "builder in test" {
    #|  let exb = StringBuilder(capacity=0)
    #|  exb.reset()
    #|  inspect(exb, content="")
    #|}
  let module = @frontend.compile_test_main(source) catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  let text = module.to_string()
  assert_has(text, "define void @mbtest_0()")
  assert_has(text, "StringBuilder__StringBuilder")
}

///|
test "unwrap_or_error catch binds the Failure message" {
  let source =
    #|test "or error" {
    #|  assert_eq(
    #|    (None : String?).unwrap_or_error(Failure::Failure("boom")) catch {
    #|      Failure(err) => err
    #|    },
    #|    "boom",
    #|  )
    #|  assert_eq(
    #|    Some("ok").unwrap_or_error(Failure::Failure("boom")) catch {
    #|      Failure(err) => err
    #|    },
    #|    "ok",
    #|  )
    #|}
  let module = @frontend.compile_test_main(source) catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  let text = module.to_string()
  assert_has(text, "define void @mbtest_0()")
}

///|
test "ignore discards a value" {
  let source =
    #|fn use_ignore(x : Int?) -> Unit {
    #|  x.unwrap() |> ignore
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @use_ignore(ptr %x)")
}

///|
test "multi-line string keeps the trailing newline of each line" {
  // The lexer emits one element per `#|` line (the closing `#|`
  // yields an empty final element); every line except the last
  // contributes a trailing `'\n'`, so `#|42` + closing `#|` is
  // the three-code-unit string `"42\n"`, not `"42"`.
  let source =
    #|fn length_of_ml() -> Int32 {
    #|  let s = #|42
    #|  #|
    #|  s.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @length_of_ml()")
  // The literal is built with length 3 ("42\n") via the string
  // runtime helper, not the two-code-unit "42" of the old bug.
  assert_has(ir, "call ptr @moonbit_make_string_raw(i32 3")
}

///|
test "json_inspect spreads a Some payload only, None pushes nothing" {
  // `Some` is variant 0 and `None` variant 1 (declaration
  // order); the spread must push the payload only when the tag
  // is 0.
  let source =
    #|import { "moonbitlang/core/json" } for "test"
    #|
    #|test "spread" {
    #|  let some_value : Int32? = Some(10)
    #|  let none_value : Int32? = None
    #|  @json.json_inspect([1, 2, 3, ..some_value, ..none_value, 4, 5], content=[
    #|    1, 2, 3, 10, 4, 5,
    #|  ])
    #|}
  let module = @frontend.compile_test_main(source) catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  let text = module.to_string()
  assert_has(text, "define void @mbtest_0()")
  assert_has(text, "json_inspect_some")
}
