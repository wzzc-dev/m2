/* Coroutine runtime for the `%async.*` primitives (#490).
 *
 * Stackful design: each coroutine runs on its own ucontext stack
 * (glibc `makecontext`/`swapcontext`). `mb_async_suspend(cb)` saves
 * the current context, installs a `cont` closure into `cb`, and
 * swaps back to the scheduler; when the scheduler calls `cont`,
 * `mb_async_cont` stores the result and swaps back into the saved
 * context, so the suspending call returns the result. Async
 * function calls are ordinary direct calls on the coroutine stack,
 * so nested async calls suspend at any depth.
 *
 * Cancellation: a run frame records the base depth of async calls
 * and a `jmp_buf`. `mb_async_raise_cancellation_signal` longjmps to
 * the innermost frame's buffer; `mb_async_capture_cancellation`
 * installs a handler frame that catches it and runs the handler.
 * `mb_async_enter`/`mb_async_exit` bracket async functions so the
 * frame pops when the innermost async call returns; a `nocancel`
 * function calls `mb_async_shield`/`mb_async_unshield` around its
 * body so the raise check skips it.
 *
 * Limits: stacks are fixed 64 KiB (no growth); cancellation is a
 * single-threaded, flag-driven mechanism (no OS signals); a
 * coroutine that suspends inside a `mb_async_raise_cancellation`
 * longjmp path loses its C stack above the frame, matching the
 * official "cancellation unwinds" semantics at the subset level.
 */

#include <setjmp.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <ucontext.h>

/* Declarations for symbols defined in files #include'd before this
 * one in the `link-core` TU (`mb_helpers.c` and `moonbit.h`).
 * Declaring them here keeps the build warning-free and avoids the
 * implicit-int return that truncated the counted-allocator
 * pointer on 64-bit targets. */
void *mb_regular_make_raw(int32_t layout_index, int32_t size);
void moonbit_decref(void *obj);

/* ---- coroutine stacks ------------------------------------------- */

#define MB_ASYNC_STACK_SIZE (64 * 1024)

typedef struct MbAsyncFrame MbAsyncFrame;
struct MbAsyncFrame {
  MbAsyncFrame *prev;    /* enclosing run/capture frame */
  jmp_buf env;           /* cancellation target */
  int kind;              /* 0 = run, 1 = capture handler */
  void *handler;         /* closure ptr for kind == 1 */
  int depth_base;        /* async depth at frame entry */
  int shielded;          /* nocancel region inside this frame */
};

static MbAsyncFrame *mb_async_frames = NULL;
static int mb_async_depth = 0;
static int mb_async_cancelled = 0;

/* Current coroutine context state. */
static ucontext_t mb_async_saved;   /* context to resume into */
static ucontext_t mb_async_sched;   /* scheduler context */

void mb_async_enter(void) {
  mb_async_depth++;
}

void mb_async_exit(void) {
  /* Only the depth bookkeeping lives here: frame ownership is
   * unique to the trampoline (run frames) and
   * mb_async_capture_cancellation (capture frames), which pop
   * their own frame after the async call returns. Popping here
   * too would double-free the run frame. */
  if (mb_async_depth > 0) {
    mb_async_depth--;
  }
}

void mb_async_shield(void) {
  if (mb_async_frames != NULL) {
    mb_async_frames->shielded++;
  }
}

void mb_async_unshield(void) {
  if (mb_async_frames != NULL && mb_async_frames->shielded > 0) {
    mb_async_frames->shielded--;
  }
}

int mb_async_is_cancelled(void) {
  return mb_async_cancelled && (mb_async_frames == NULL ||
                                mb_async_frames->shielded == 0);
}

void mb_async_set_cancelled(int value) {
  mb_async_cancelled = value ? 1 : 0;
}

/* ---- suspension -------------------------------------------------- */

/* Continuation closure environment: { result_slot, saved_context }.
 * `mb_async_cont` is the fn_ptr stored as field 0 of this env. */
typedef struct {
  void **result_slot;
  ucontext_t *saved;
} MbAsyncContEnv;

static int mb_async_suspend_active; /* inside mb_async_suspend's cb call */
static int mb_async_suspend_resumed; /* cont called synchronously */

static void mb_async_cont(void *env_ptr, void *result) {
  /* The frontend calls fn_ptr(env, args) with env being the closure
   * object itself; our heap env lives in field 1. */
  MbAsyncContEnv *env = (MbAsyncContEnv *)((void **)env_ptr)[1];
  *env->result_slot = result;
  if (mb_async_suspend_active) {
    /* The scheduler resumed us synchronously, before the
     * coroutine context was saved: deliver the result and return;
     * mb_async_suspend returns without swapping out. */
    mb_async_suspend_resumed = 1;
    return;
  }
  swapcontext(&mb_async_sched, env->saved);
  /* Never returns: the scheduler resumes this coroutine by
   * calling cont again, which re-enters here. */
}

void mb_async_suspend(void *cb, void **result_slot) {
  MbAsyncContEnv env;
  env.result_slot = result_slot;
  env.saved = &mb_async_saved;
  /* Build a closure object { fn_ptr, env } on the heap and hand it
   * to cb. The closure layout is the frontend's { fn_ptr, env }
   * pair; the env itself is heap-allocated so the closure outlives
   * this frame. */
  MbAsyncContEnv *heap_env = (MbAsyncContEnv *)malloc(sizeof(*heap_env));
  *heap_env = env;
  /* The closure must be a counted object: the frontend increfs
   * function values when passing them (here, `cont(Continue)`
   * inside cb), and moonbit_incref reads the header 16 bytes
   * before the payload. Allocate via the frontend's counted
   * allocator so the header exists; layout 0 with no counted
   * children keeps the drop path a plain free. */
  void **closure = (void **)mb_regular_make_raw(0, 2 * (int32_t)sizeof(void *));
  closure[0] = (void *)mb_async_cont;
  closure[1] = heap_env;
  /* Invoke cb through its own closure layout: fn_ptr(env, cont).
   * cb may resume synchronously (a demo scheduler that calls
   * cont immediately); while that happens the coroutine context
   * has not been saved yet, so mb_async_cont just records the
   * result instead of swapping. */
  /* The closure object is its own environment: field 0 is the
   * fn pointer, fields 1.. are captures. Call fn_ptr(env, cont). */
  void *(*cb_fn)(void *, void *) = (void *(*)(void *, void *))((void **)cb)[0];
  mb_async_suspend_active = 1;
  mb_async_suspend_resumed = 0;
  cb_fn(cb, closure);
  mb_async_suspend_active = 0;
  if (!mb_async_suspend_resumed) {
    /* cb has installed the continuation (typically into a queue);
     * suspend until cont() swaps us back in. */
    swapcontext(&mb_async_saved, &mb_async_sched);
  }
  free(heap_env);
  moonbit_decref(closure);
}

/* ---- run / capture ------------------------------------------------ */

typedef struct {
  void *fn;      /* closure ptr of the async fn to run */
  MbAsyncFrame *frame;
} MbAsyncRunArg;

static void mb_async_run_trampoline(void *arg) {
  MbAsyncRunArg *run = (MbAsyncRunArg *)arg;
  MbAsyncFrame *f = (MbAsyncFrame *)malloc(sizeof(*f));
  memset(f, 0, sizeof(*f));
  f->prev = mb_async_frames;
  f->kind = 0;
  f->depth_base = mb_async_depth;
  mb_async_frames = f;
  /* Call the async fn closure: fn_ptr(env, no args). */
  void *(*fn_ptr)(void *) = (void *(*)(void *))((void **)run->fn)[0];
  if (setjmp(f->env) == 0) {
    fn_ptr(run->fn);
  }
  /* On longjmp (cancellation) or normal return, unwind the frame. */
  mb_async_frames = f->prev;
  free(f);
  free(run);
  /* Swap back to the scheduler: save this (discarded) trampoline
   * context into mb_async_saved and restore mb_async_sched, which
   * holds the resume point saved by mb_async_run's swapcontext. */
  swapcontext(&mb_async_saved, &mb_async_sched);
  _Exit(0);
}

void mb_async_run(void *fn) {
  MbAsyncRunArg *run = (MbAsyncRunArg *)malloc(sizeof(*run));
  run->fn = fn;
  ucontext_t *ctx = (ucontext_t *)malloc(sizeof(*ctx));
  getcontext(ctx);
  ctx->uc_stack.ss_sp = malloc(MB_ASYNC_STACK_SIZE);
  ctx->uc_stack.ss_size = MB_ASYNC_STACK_SIZE;
  ctx->uc_link = &mb_async_sched;
  makecontext(ctx, (void (*)(void))mb_async_run_trampoline, 1, run);
  swapcontext(&mb_async_sched, ctx);
  /* Resume here when the coroutine finishes or suspends. */
  free(ctx);
}

void mb_async_capture_cancellation(void *fn, void *handler) {
  MbAsyncFrame *f = (MbAsyncFrame *)malloc(sizeof(*f));
  memset(f, 0, sizeof(*f));
  f->prev = mb_async_frames;
  f->kind = 1;
  f->handler = handler;
  f->depth_base = mb_async_depth;
  mb_async_frames = f;
  void *(*fn_ptr)(void *) = (void *(*)(void *))((void **)fn)[0];
  if (setjmp(f->env) == 0) {
    fn_ptr(fn);
  } else {
    /* Cancelled: run the handler closure. */
    void *(*h_fn)(void *) = (void *(*)(void *))((void **)handler)[0];
    h_fn(handler);
  }
  mb_async_frames = f->prev;
  free(f);
}

void mb_async_raise_cancellation_signal(void) {
  if (mb_async_frames != NULL && mb_async_frames->shielded == 0 &&
      mb_async_depth >= mb_async_frames->depth_base) {
    longjmp(mb_async_frames->env, 1);
  }
  /* Shielded (nocancel) or outside any frame: no-op. */
}

/* Probe helpers used by the extern "C" round-trip tests. */
int mb_async_probe_add(int a, int b) {
  return a + b;
}

double mb_async_probe_mix(double x, int64_t n, int flag) {
  return x + (double)n + (flag ? 1.0 : 0.0);
}
