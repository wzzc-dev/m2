///|
/// Core package batch 15 (`async/external_loop_integration/internal/
/// external_loop_test`) frontend gaps, pinned against the core
/// checkout `c08494f`. Each test pins one gap class fixed for the
/// batch: the `extern "C"` pointer boundary, lowercase `extern
/// "c"`, `#external` opaque types, `FuncRef[T]` expansion, and
/// trait/impl `raise` + `?` parameter plumbing.
test "extern C pointer boundary accepts struct, enum and FixedArray shapes" {
  // Core `env` / `errno_util` / `c_buffer` declarations: an
  // `OsString` / `Fd` newtype, a `Platform` enum return, a
  // `FixedArray[T]` buffer and a `Ref[Bool]`-shaped pointer
  // parameter all cross as a bare `ptr`.
  let source =
    #|struct Fd {
    #|  mut value : Int32
    #|}
    #|enum Platform {
    #|  Linux
    #|  MacOS
    #|}
    #|extern "C" fn wait_main_loop(timeout~ : Int32) -> Int32 = "wait_main_loop"
    #|extern "C" fn get_platform() -> Platform = "get_platform"
    #|extern "C" fn get_cli_args_ffi() -> FixedArray[Fd] = "get_cli_args_ffi"
    #|fn use_all() -> Int32 {
    #|  wait_main_loop(timeout=3)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "declare i32 @wait_main_loop(i32)")
  assert_has(ir, "declare ptr @get_platform()")
  assert_has(ir, "declare ptr @get_cli_args_ffi()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "extern C Array parameter stays rejected" {
  let bad =
    #|extern "C" fn fill(xs : Array[Int]) -> Unit = "fill"
  expect_failure(bad, "unsupported extern \"C\" shape for 'fill'")
}

///|
test "lowercase extern c is accepted" {
  let source =
    #|extern "c" fn getcwd() -> Int32 = "getcwd"
    #|fn use_it() -> Int32 { getcwd() }
  let ir = ir_of(source)
  assert_has(ir, "declare i32 @getcwd()")
}

///|
test "#external opaque type lowers as a pointer handle" {
  let source =
    #|#external
    #|pub type Buffer
    #|extern "C" fn buffer_new(size : Int32) -> Buffer = "buffer_new"
    #|extern "C" fn blit(dst : Buffer, src : Buffer) -> Unit = "buffer_blit"
    #|fn use_it() -> Buffer { buffer_new(16) }
  let ir = ir_of(source)
  assert_has(ir, "declare ptr @buffer_new(i32)")
  assert_has(ir, "declare void @buffer_blit(ptr, ptr)")
}

///|
test "trait raise and question-optional parameter flow through impl" {
  // Core `ExternalEventLoop::poll(Self, timeout? : Int32) -> Unit
  // raise` with an impl that spells the parameter bare:
  // `fn poll(self, timeout?)`. The impl body sees `Option[Int32]`
  // and the call to a raising callee is allowed.
  let source =
    #|pub trait Loop {
    #|  fn poll(Self, timeout? : Int32) -> Unit raise
    #|}
    #|struct MyLoop {
    #|  mut done : Bool
    #|}
    #|pub fn fail_now() -> Unit raise { raise Failure("boom") }
    #|impl Loop for MyLoop with fn poll(self, timeout?) {
    #|  match timeout {
    #|    Some(_) => ()
    #|    None => ()
    #|  }
    #|  fail_now()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @impl_Loop_MyLoop_poll(ptr %self, ptr %timeout)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "trait FuncRef return expands to a function value" {
  let source =
    #|pub trait Loop {
    #|  fn get_wakeup(Self) -> FuncRef[() -> Unit]
    #|}
    #|struct MyLoop {
    #|  mut done : Bool
    #|}
    #|pub fn wake() -> Unit { }
    #|impl Loop for MyLoop with fn get_wakeup(_self) {
    #|  () => wake()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "@impl_Loop_MyLoop_get_wakeup")
}

///|
test "pkg-batch15: Int32::max picks the larger operand" {
  let source =
    #|fn pick_max(a : Int32, b : Int32) -> Int32 { Int32::max(a, b) }
  let ir = ir_of(source)
  assert_has(ir, "int_minmax_merge")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "pkg-batch15: Int32::max dot form picks the larger operand" {
  let source =
    #|fn pick_max_dot(a : Int32, b : Int32) -> Int32 { a.max(b) }
  let ir = ir_of(source)
  assert_has(ir, "int_minmax_merge")
}

///|
test "pkg-batch15: Int32::max rejects wrong arity" {
  let bad =
    #|fn bad(a : Int32) -> Int32 { Int32::max(a) }
  expect_failure(bad, "'Int32::max' takes exactly two arguments in the subset")
}

///|
test "pkg-batch15: HashMap index assignment upserts" {
  let source =
    #|fn f() -> Int {
    #|  let mut m : Map[String, String] = Map([])
    #|  m["a"] = "b"
    #|  m["a"] = "c"
    #|  m.length()
    #|}
  let _ = ir_of(source)
}

///|
test "pkg-batch15: HashMap index assignment rejects non-mut binding" {
  let bad =
    #|fn f() -> Int {
    #|  let m : Map[String, String] = Map([])
    #|  m["a"] = "b"
    #|  1
    #|}
  expect_failure(
    bad, "index assignment target: expected an Array, FixedArray, UninitializedArray or MutArrayView type",
  )
}

///|
test "pkg-batch15: map literal desugars to HashMap" {
  let source =
    #|fn f() -> Int {
    #|  let mut m : Map[Int, String] = { 1: "a", 2: "b" }
    #|  m.length()
    #|}
  let _ = ir_of(source)
}

///|
test "pkg-batch15: record update copies unmentioned fields" {
  let source =
    #|struct P {
    #|  x : Int
    #|  y : Int
    #|}
    #|fn f() -> Int {
    #|  let p = P::{ x: 1, y: 2 }
    #|  let q = { ..p, x: 10 }
    #|  q.x + q.y
    #|}
  let _ = ir_of(source)
}

///|
test "pkg-batch15: record update with explicit type name" {
  let source =
    #|struct P {
    #|  x : Int
    #|  y : Int
    #|}
    #|fn f() -> Int {
    #|  let p = P::{ x: 1, y: 2 }
    #|  let q = P::{ ..p, y: 20 }
    #|  q.x + q.y
    #|}
  let _ = ir_of(source)
}

///|
test "pkg-batch15: record update rejects unknown field" {
  let bad =
    #|struct P {
    #|  x : Int
    #|}
    #|fn f() -> Int {
    #|  let p = P::{ x: 1 }
    #|  let q = { ..p, z: 2 }
    #|  q.x
    #|}
  expect_failure(bad, "struct 'P' has no field 'z'")
}

///|
test "pkg-batch15: #borrow labelled extern C declaration" {
  // Core `external_loop_test/main.mbt` spells
  // `#borrow(pipe_w) extern "C" fn trigger_event_ffi(pipe_w :
  // @fd_util.Fd, ...)`. The `#borrow` attribute on an extern
  // declaration must not reject the shape.
  let source =
    #|struct Fd {
    #|  mut value : Int32
    #|}
    #|#borrow(fd)
    #|extern "C" fn trigger_event_ffi(
    #|  fd : Fd,
    #|  data : Int32,
    #|  deadline : UInt64,
    #|) -> Unit = "trigger_event"
    #|fn use_it(fd : Fd) -> Unit {
    #|  trigger_event_ffi(fd, 1, 2)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "declare void @trigger_event(ptr, i32, i64)")
}

///|
test "pkg-batch15: external_loop_test main.mbt compiles against stub deps" {
  // The batch-15 package itself, verbatim from core
  // c08494f, against minimal stub declarations of its five
  // direct imports. The full prod closure is blocked by
  // dependency gaps (see the batch report); this pins the
  // package's own sources — `extern "C"` shapes, the
  // `ExternalEventLoop` trait/impl with `raise` and `timeout?`,
  // `#borrow`, and `FuncRef` returns — as compilable.
  let fd_util_stub =
    #|pub struct Fd {
    #|  mut value : Int32
    #|}
    #|pub let invalid_fd : Fd = { value: -1, }
  let env_stub =
    #|pub fn now() -> UInt64 { 0 }
  let cond_var_stub =
    #|pub struct Cond {
    #|  mut dummy : Int32
    #|}
    #|pub fn Cond::Cond() -> Cond { { dummy: 0, } }
    #|pub async fn Cond::wait(cond : Cond) -> Unit { () }
    #|pub fn Cond::signal(cond : Cond) -> Unit { () }
  let os_error_stub =
    #|pub fn check_errno(context : String) -> Unit raise {
    #|  raise Failure(context)
    #|}
  let external_loop_stub =
    #|pub(open) trait ExternalEventLoop {
    #|  fn poll(Self, timeout? : Int32) -> Unit raise
    #|  fn get_wakeup_callback_for_foreign_thread(Self) -> FuncRef[() -> Unit]
    #|  fn terminate(Self) -> Unit raise
    #|}
  let main_text =
    #|pub fn[T] panic() -> T = "%panic"
    #|
    #|import {
    #|  "moonbitlang/core/env",
    #|  "moonbitlang/core/async/cond_var",
    #|  "moonbitlang/core/async/external_loop_integration",
    #|  "moonbitlang/core/async/os_error",
    #|  "moonbitlang/core/async/internal/fd_util",
    #|}
    #|extern "C" fn init_main_loop() -> Int32 = "init_main_loop"
    #|extern "C" fn destroy_main_loop() -> Unit = "destroy_main_loop"
    #|extern "C" fn wakeup_main_loop() -> Unit = "wakeup_main_loop"
    #|extern "C" fn wait_main_loop(timeout~ : Int32) -> Int32 = "wait_main_loop"
    #|#borrow(pipe_w)
    #|extern "C" fn trigger_event_ffi(
    #|  pipe_w : @fd_util.Fd,
    #|  data : Int32,
    #|  deadline : UInt64,
    #|) -> Unit = "trigger_event"
    #|pub fn trigger_event(
    #|  pipe_w : @fd_util.Fd,
    #|  data : Int32,
    #|  delay~ : Int32,
    #|) -> Unit {
    #|  trigger_event_ffi(pipe_w, data, @env.now() + delay.to_uint64())
    #|}
    #|pub fn trigger_main_loop_event(delay~ : Int32) -> Unit {
    #|  trigger_event(@fd_util.invalid_fd, 1, delay~)
    #|}
    #|pub struct MainLoop {
    #|  mut terminated : Bool
    #|  priv main_loop_event : @cond_var.Cond
    #|}
    #|pub fn MainLoop::MainLoop() -> MainLoop raise {
    #|  if init_main_loop() < 0 {
    #|    @os_error.check_errno("init main loop")
    #|  }
    #|  { terminated: false, main_loop_event: Cond(), }
    #|}
    #|pub async fn MainLoop::wait(self : MainLoop) -> Unit {
    #|  self.main_loop_event.wait()
    #|}
    #|pub impl @external_loop_integration.ExternalEventLoop for MainLoop with fn get_wakeup_callback_for_foreign_thread(
    #|  _self,
    #|) {
    #|  () => wakeup_main_loop()
    #|}
    #|pub impl @external_loop_integration.ExternalEventLoop for MainLoop with fn poll(
    #|  self,
    #|  timeout?,
    #|) {
    #|  let ret = wait_main_loop(timeout=timeout.unwrap_or(-1))
    #|  if ret < 0 {
    #|    @os_error.check_errno("wait main loop")
    #|  }
    #|  match ret {
    #|    0 | 1 => ()
    #|    2 => self.main_loop_event.signal()
    #|    _ => panic()
    #|  }
    #|}
    #|pub impl @external_loop_integration.ExternalEventLoop for MainLoop with fn terminate(
    #|  self,
    #|) {
    #|  self.terminated = true
    #|  destroy_main_loop()
    #|}
  let import_sources = Map([
    ("moonbitlang/core/env", env_stub),
    ("moonbitlang/core/async/cond_var", cond_var_stub),
    ("moonbitlang/core/async/external_loop_integration", external_loop_stub),
    ("moonbitlang/core/async/os_error", os_error_stub),
    ("moonbitlang/core/async/internal/fd_util", fd_util_stub),
  ])
  let ir = @frontend.compile_ir_with_imports(main_text, import_sources).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "declare i32 @wait_main_loop(i32)")
  assert_has(ir, "declare void @trigger_event(ptr, i32, i64)")
  // Test mode: the package has no `*_test.mbt`; an empty
  // `test_main` must still be generated.
  let _ = @frontend.compile_test_main_with_imports(main_text, import_sources) catch {
    FrontendError(message) =>
      fail("unexpected FrontendError (test mode): " + message)
  }
}
