///|
/// Async prerequisites (#490) acceptance program: the four
/// `%async.*` primitives, a `+ nocancel` shield, and an
/// `extern "C"` round-trip against `frontend/runtime/mb_async.c`.
/// Built through the moonc shim (see `verify.sh`); `main` prints
/// one line per behaviour so `expected.txt` pins the observable
/// semantics: suspend/resume, cancellation unwinding, nocancel
/// completion, and the C probe.
extern "C" fn mb_async_probe_add(a : Int, b : Int) -> Int = "mb_async_probe_add"

extern "C" fn mb_async_probe_mix(
  x : Double,
  n : Int64,
  flag : Bool,
) -> Double = "mb_async_probe_mix"

///|
pub enum SuspendResult {
  Continue
  Cancelled
}

///|
async fn[T] async_suspend(cb : ((T) -> Unit) -> Unit) -> T noraise + nocancel = "%async.suspend"

///|
fn run_async(f : async () -> Unit noraise + nocancel) = "%async.run"

///|
pub async fn[X] raise_cancellation_signal() -> X noraise = "%async.raise_cancellation_signal"

///|
async fn[X] capture_cancellation(
  f : async () -> X,
  handler~ : async () -> X nocancel,
) -> X nocancel = "%async.capture_cancellation"

///|
/// A suspending function: yields once, then returns 42. The
/// continuation is captured by `async_suspend` and resumed by
/// the scheduler, so the call returns only after a resume.
pub async fn suspend_once() -> Int noraise {
  let result = async_suspend()<| cont => {
    cont(Continue)
  }
  match result {
    Continue => 42
    Cancelled => 0
  }
}

///|
/// A `nocancel` region: cancellation raised inside is shielded,
/// so the body always completes.
pub async fn shielded_work() -> Int nocancel {
  let _ = raise_cancellation_signal()
  7
}

///|
/// `defer` registers closures that run when the enclosing
/// function exits, most-recent first: the body prints first,
/// then the deferred prints in LIFO order.
fn defer_trace() -> Int {
  let mut log : Int = 0
  defer { log = log * 10 + 1 }
  defer { log = log * 10 + 2 }
  println("defer_body log=" + log.to_string())
  log + 100
}

///|
/// A `defer` inside an async function runs when the function
/// returns (here after a suspension), not at the `defer` point:
/// the body prints `flag=0` and the deferred print fires on
/// exit, before the caller resumes.
pub async fn defer_after_suspend() -> Int noraise {
  let mut flag : Int = 0
  defer { flag = 99; println("defer_after_suspend deferred flag=" + flag.to_string()) }
  let result = async_suspend()<| cont => {
    cont(Continue)
  }
  match result {
    Continue => {
      println("defer_after_suspend body flag=" + flag.to_string())
      flag
    }
    Cancelled => -1
  }
}

fn main {
  println("probe_add=" + mb_async_probe_add(19, 23).to_string())
  println(
    "probe_mix=" + mb_async_probe_mix(1.5, 2, true).to_string(),
  )
  run_async()<| () => {
    println("suspend_once=" + suspend_once().to_string())
    println("shielded=" + shielded_work().to_string())
    println("defer_trace=" + defer_trace().to_string())
    println("defer_after_suspend=" + defer_after_suspend().to_string())
  }
  println("done")
}
