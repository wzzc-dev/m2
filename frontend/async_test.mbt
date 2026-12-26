///|
/// Async prerequisites (#490): `#cfg` platform evaluation,
/// general `extern "C"` declarations, and the `%async.*`
/// primitives. The `#cfg` / extern / declaration-acceptance
/// tests are IR-text assertions through the usual helpers; the
/// executable behaviours (suspend/resume, cancellation, nocancel)
/// are exercised by `frontend/async_demo/` (x86_64 assembly
/// linked against `frontend/runtime/mb_async.c`).
fn ir_for_target_a(source : String, target : String) -> String raise Failure {
  @frontend.compile_ir_for_target(source, target).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn expect_failure_a(source : String, needle : String) -> Unit raise Failure {
  let message = failure_of(source)
  if !message.contains(needle.to_string_view()) {
    fail(
      "expected FrontendError containing:\n  " +
      needle +
      "\nactual message:\n  " +
      message,
    )
  }
}

///|
test "cfg: platform=windows is false on native, platform=linux true" {
  let source =
    #|#cfg(platform="windows")
    #|fn win_only() -> Int { 1 }
    #|#cfg(platform="linux")
    #|fn linux_only() -> Int { 2 }
    #|fn main() -> Int { linux_only() }
  let ir = ir_for_target_a(source, "native")
  assert_not_has(ir, "define i32 @win_only()")
  assert_has(ir, "define i32 @linux_only()")
}

///|
test "cfg: not(platform=windows) keeps, any/all combine platform atoms" {
  let source =
    #|#cfg(not(platform="windows"))
    #|fn not_win() -> Int { 1 }
    #|#cfg(all(target="native", not(platform="windows")))
    #|fn native_not_win() -> Int { 2 }
    #|#cfg(any(target="wasm", platform="windows"))
    #|fn wasm_or_win() -> Int { 3 }
    #|fn main() -> Int { not_win() + native_not_win() }
  let ir = ir_for_target_a(source, "native")
  assert_has(ir, "define i32 @not_win()")
  assert_has(ir, "define i32 @native_not_win()")
  assert_not_has(ir, "define i32 @wasm_or_win()")
}

///|
test "extern C: scalar declaration registers as external symbol" {
  let source =
    #|extern "C" fn mb_async_probe_add(a : Int, b : Int) -> Int = "mb_async_probe_add"
    #|fn use_probe(a : Int, b : Int) -> Int { mb_async_probe_add(a, b) }
  let ir = ir_of(source)
  assert_has(ir, "declare i32 @mb_async_probe_add(i32, i32)")
  assert_has(ir, "call i32 @mb_async_probe_add")
  assert_not_has(ir, "define i32 @mb_async_probe_add")
}

///|
test "extern C: Double/Int64/Bool scalar shapes register" {
  let source =
    #|extern "C" fn mb_async_probe_mix(x : Double, n : Int64, flag : Bool) -> Double = "mb_async_probe_mix"
    #|fn use_mix(x : Double, n : Int64, flag : Bool) -> Double { mb_async_probe_mix(x, n, flag) }
  let ir = ir_of(source)
  assert_has(ir, "declare double @mb_async_probe_mix(double, i64, i1)")
}

///|
test "extern C: Bytes return crosses the boundary as a heap pointer" {
  // Core's `async/test_programs/dump_env` declares
  // `extern "C" fn next_entry() -> Bytes`: the runtime-owned heap
  // representation is a single `ptr`, the same lowering already
  // uses for `Bytes` returns, so the declaration registers as a
  // plain `declare` and callers receive the heap object directly.
  let source =
    #|extern "C" fn next_entry() -> Bytes = "next_entry"
    #|fn use_next() -> Int { next_entry().length() }
  let ir = ir_of(source)
  assert_has(ir, "declare ptr @next_entry()")
  assert_has(ir, "call ptr @next_entry()")
}

///|
test "extern C: container argument is an explicit error, not a miscompile" {
  expect_failure_a(
    (
      #|extern "C" fn bad(xs : Array[Int]) -> Int = "bad"
      #|fn use_bad(xs : Array[Int]) -> Int { bad(xs) }
    ),
    "unsupported extern \"C\" shape",
  )
}

///|
test "async: async fn declaration is accepted and lowered as plain fn" {
  let source =
    #|async fn ping(x : Int) -> Int { x + 1 }
    #|fn main() -> Int { 0 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @ping(i32 %x)")
}

///|
test "async: nocancel function declaration is accepted" {
  let source =
    #|fn shielded(x : Int) -> Int nocancel { x * 2 }
    #|fn main() -> Int { shielded(1) }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @shielded(i32 %x)")
}

///|
test "async: %async.suspend primitive declaration registers" {
  let source =
    #|async fn[T] async_suspend(cb : ((T) -> Unit) -> Unit) -> T noraise + nocancel = "%async.suspend"
    #|fn main() -> Int { 0 }
  let ir = ir_of(source)
  assert_has(ir, "define")
}

///|
test "async: reverse pipe onto a call is accepted (suspend shape)" {
  // The lexer only tokenizes `<|` (no space); core sources are
  // formatted with `< |`, which the official parser normalizes
  // upstream of this frontend's parser entry.
  let source =
    #|fn do_suspend(cb : ((Int) -> Unit) -> Unit) -> Int { 0 }
    #|fn main() -> Int { do_suspend()<| cont => { cont(2) } }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @main()")
}

///|
test "async: generic suspend infers the result type from the continuation" {
  let source =
    #|enum SuspendResult {
    #|  Continue
    #|  Cancelled
    #|}
    #|async fn[T] async_suspend(cb : ((T) -> Unit) -> Unit) -> T noraise + nocancel = "%async.suspend"
    #|pub async fn suspend_once() -> Int noraise {
    #|  let result = async_suspend()<| cont => { cont(Continue) }
    #|  match result {
    #|    Continue => 42
    #|    Cancelled => 0
    #|  }
    #|}
    #|fn main() -> Int { 0 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @suspend_once()")
}

///|
test "blanket impl: instantiated per receiver type" {
  let source =
    #|trait Element {
    #|  fn get_index(Self) -> Int32
    #|  fn is_queued(Self) -> Bool
    #|}
    #|impl Element with fn is_queued(self) {
    #|  self.get_index() >= 0
    #|}
    #|struct Waiter { mut index : Int32 }
    #|impl Element for Waiter with fn get_index(self) {
    #|  self.index
    #|}
    #|struct Slot { mut index : Int32 }
    #|impl Element for Slot with fn get_index(self) {
    #|  self.index
    #|}
    #|fn use_both(w : Waiter, s : Slot) -> Bool {
    #|  w.is_queued() && s.is_queued()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @use_both")
  assert_has(ir, "impl_Element_Waiter_is_queued")
  assert_has(ir, "impl_Element_Slot_is_queued")
  assert_not_has(ir, "impl_Element_Self_is_queued")
}
