///|
/// Task 6 probe: compile the pinned core production sources of
/// `async/internal/cancellable_queue`, `async/internal/coroutine`,
/// `async/semaphore` and `async/cond_var` through the frontend.
/// `set` / `deque` are minimal stubs: coroutine only uses their
/// type names and the `Set([])` / `Deque([])` constructors; the
/// full set/deque implementations are out of scope for #490.
/// `builtin` / `prelude` are prelude-injected (see
/// `empty_prelude_surface` in typecheck.mbt).
test "probe: cancellable_queue compiles from pinned core source" {
  let imports = Map([
    ("moonbitlang/core/set", set_stub()),
    ("moonbitlang/core/deque", deque_stub()),
  ])
  let _ = @frontend.compile_ir_with_imports(
    import_cancellable_queue() + "\n" + cq_src(),
    imports,
  )
}

///|
test "probe: coroutine compiles from pinned core source" {
  let imports = Map([
    ("moonbitlang/core/set", set_stub()),
    ("moonbitlang/core/deque", deque_stub()),
  ])
  let _ = @frontend.compile_ir_with_imports(
    import_coroutine() +
    "\n" +
    traits_stub() +
    "\n" +
    prim_src() +
    "\n" +
    co_src() +
    "\n" +
    sc_src(),
    imports,
  )
}

///|
test "probe: semaphore compiles from pinned core source" {
  let imports = Map([
    ("moonbitlang/core/set", set_stub()),
    ("moonbitlang/core/deque", deque_stub()),
    ("moonbitlang/core/async/internal/cancellable_queue", cq_src()),
    (
      "moonbitlang/core/async/internal/coroutine",
      import_coroutine() +
      "\n" +
      traits_stub() +
      "\n" +
      prim_src() +
      "\n" +
      co_src() +
      "\n" +
      sc_src(),
    ),
  ])
  let _ = @frontend.compile_ir_with_imports(
    import_semaphore() + "\n" + sem_src(),
    imports,
  )
}

///|
test "probe: cond_var compiles from pinned core source" {
  let imports = Map([
    ("moonbitlang/core/set", set_stub()),
    ("moonbitlang/core/deque", deque_stub()),
    ("moonbitlang/core/async/internal/cancellable_queue", cq_src()),
    (
      "moonbitlang/core/async/internal/coroutine",
      import_coroutine() +
      "\n" +
      traits_stub() +
      "\n" +
      prim_src() +
      "\n" +
      co_src() +
      "\n" +
      sc_src(),
    ),
  ])
  let _ = @frontend.compile_ir_with_imports(
    import_cond_var() + "\n" + cv_src(),
    imports,
  )
}

///|
fn traits_stub() -> String {
  (
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|  fn not_equal(Self, Self) -> Bool = _
    #|}
    #|
    #|struct Hasher {
    #|  mut value : Int32
    #|}
    #|
    #|fn Hasher::hash_combine(self : Hasher, value : Int32) -> Unit { }
    #|
    #|trait Hash {
    #|  fn hash_combine(Self, Hasher) -> Unit
    #|  fn hash(Self) -> Int32 = _
    #|}
    #|
    #|impl Hash for Int32 with fn hash_combine(self, hasher) {
    #|  hasher.hash_combine(self)
    #|}
    #|
    #|pub fn[T] panic() -> T = "%panic"
    #|
    #|pub fn[T] physical_equal(a : T, b : T) -> Bool = "%refeq"
  )
}

///|
fn set_stub() -> String {
  (
    #|pub struct Set[T] {
    #|  elems : Array[T]
    #|}
    #|
    #|pub fn [T] Set::Set(arr : Array[T]) -> Set[T] { Set::{ elems: arr } }
    #|
    #|pub fn [T] Set::insert(self : Set[T], key : T) -> Unit { }
    #|
    #|pub fn [T] Set::remove(self : Set[T], key : T) -> Unit { }
    #|
    #|pub fn [T] Set::iter(self : Set[T]) -> Iter[T] { Iter(size_hint=0)<| fn() { Some(self.elems[0]) } }
  )
}

///|
fn deque_stub() -> String {
  (
    #|pub struct Deque[T] {
    #|  elems : Array[T]
    #|}
    #|
    #|pub fn [T] Deque::Deque(arr : Array[T]) -> Deque[T] { Deque::{ elems: arr } }
    #|
    #|pub fn [T] Deque::push_back(self : Deque[T], value : T) -> Unit { }
    #|
    #|pub fn [T] Deque::pop_front(self : Deque[T]) -> T? { None }
    #|
    #|pub fn [T] Deque::length(self : Deque[T]) -> Int32 { 0 }
    #|
    #|pub fn [T] Deque::is_empty(self : Deque[T]) -> Bool { true }
  )
}

///|
fn import_cancellable_queue() -> String {
  (
    #|import {
    #|  "moonbitlang/core/builtin",
    #|}
  )
}

///|
fn import_coroutine() -> String {
  (
    #|import {
    #|  "moonbitlang/core/builtin",
    #|  "moonbitlang/core/set",
    #|  "moonbitlang/core/deque",
    #|}
  )
}

///|
fn import_semaphore() -> String {
  (
    #|import {
    #|  "moonbitlang/core/builtin",
    #|  "moonbitlang/core/async/internal/coroutine",
    #|  "moonbitlang/core/async/internal/cancellable_queue",
    #|}
  )
}

///|
fn import_cond_var() -> String {
  (
    #|import {
    #|  "moonbitlang/core/builtin",
    #|  "moonbitlang/core/async/internal/coroutine",
    #|  "moonbitlang/core/async/internal/cancellable_queue",
    #|}
  )
}

///|
fn cq_src() -> String {
  (
    #| // Copyright 2026 International Digital Economy Academy
    #| //
    #| // Licensed under the Apache License, Version 2.0 (the "License");
    #| // you may not use this file except in compliance with the License.
    #| // You may obtain a copy of the License at
    #| //
    #| //     http://www.apache.org/licenses/LICENSE-2.0
    #| //
    #| // Unless required by applicable law or agreed to in writing, software
    #| // distributed under the License is distributed on an "AS IS" BASIS,
    #| // WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
    #| // See the License for the specific language governing permissions and
    #| // limitations under the License.
    #|
    #| ///|
    #| /// The cancellable queue data structure is intrusive:
    #| /// it requires elements to provide mutable storage for
    #| /// an array index and a doubly linked list header.
    #| pub(open) trait Element {
    #|   fn get_index(Self) -> Int32
    #|   fn set_index(Self, Int32) -> Unit
    #|   fn get_next(Self) -> Int32
    #|   fn set_next(Self, Int32) -> Unit
    #|   fn get_prev(Self) -> Int32
    #|   fn set_prev(Self, Int32) -> Unit
    #|   fn is_queued(Self) -> Bool = _
    #| }
    #|
    #| ///|
    #| impl Element with fn is_queued(self) {
    #|   self.get_index() >= 0
    #| }
    #|
    #| ///|
    #| /// An intrusive queue with random removal support,
    #| /// useful for storing waiter set with cancellation support.
    #| struct Queue[X] {
    #|   // For internal use in `moonbitlang/async`, all elements should be `struct` type,
    #|   // hence `X?` does not need extra boxing here.
    #|   // Using `X?` allows us to release the memory occupied by empty cells immediately.
    #|   // All elements within `0..<len` should be `Some`
    #|   mut buf : FixedArray[X?]
    #|   mut len : Int32
    #|
    #|   // Index of the first element in the queue, updated when popping
    #|   mut head : Int32
    #|
    #|   // Index of the last element in the queue, updated when pushing
    #|   mut last : Int32
    #| }
    #|
    #| ///|
    #| /// Create an empty queue
    #| pub fn[X] Queue::Queue() -> Queue[X] {
    #|   { buf: [], len: 0, head: -1, last: -1, }
    #| }
    #|
    #| ///|
    #| /// Pop the oldest element from the queue, or `None` if the queue is empty
    #| pub fn[X : Element] Queue::pop(self : Queue[X]) -> X? {
    #|   guard self.len > 0 else { None }
    #|   guard! self.buf.unsafe_get(self.head) is Some(head)
    #|   self.remove(head)
    #|   Some(head)
    #| }
    #|
    #| ///|
    #| fn[X] Queue::enlarge_to(self : Queue[X], size : Int32) -> Unit {
    #|   let new_buf = FixedArray::make(size, None)
    #|   self.buf.blit_to(new_buf, src_offset=0, dst_offset=0, len=self.len)
    #|   self.buf = new_buf
    #| }
    #|
    #| ///|
    #| /// Add an element that is not currently in a queue.
    #| pub fn[X : Element] Queue::push(self : Queue[X], elem : X) -> Unit {
    #|   let capacity = self.buf.length()
    #|   if self.len >= capacity {
    #|     self.enlarge_to(if capacity < 16 { 16 } else { capacity * 2 })
    #|   }
    #|
    #|   elem.set_index(self.len)
    #|   elem.set_next(-1)
    #|   elem.set_prev(self.last)
    #|   self.buf.unsafe_set(self.len, Some(elem))
    #|   if self.last >= 0 {
    #|     guard! self.buf.unsafe_get(self.last) is Some(last)
    #|     last.set_next(self.len)
    #|   }
    #|   self.last = self.len
    #|   if self.head < 0 {
    #|     self.head = self.len
    #|   }
    #|   self.len += 1
    #| }
    #|
    #| ///|
    #| /// Remove an element currently in this queue. Its links are reset so it can
    #| /// be inserted again.
    #| pub fn[X : Element] Queue::remove(self : Queue[X], elem : X) -> Unit {
    #|   let index = elem.get_index()
    #|   let prev = elem.get_prev()
    #|   let next = elem.get_next()
    #|   if prev >= 0 {
    #|     guard! self.buf.unsafe_get(prev) is Some(prev)
    #|     prev.set_next(next)
    #|   }
    #|   if next >= 0 {
    #|     guard! self.buf.unsafe_get(next) is Some(next)
    #|     next.set_prev(prev)
    #|   }
    #|   if index == self.head {
    #|     self.head = next
    #|   }
    #|   if index == self.last {
    #|     self.last = prev
    #|   }
    #|   self.len -= 1
    #|   if index < self.len {
    #|     guard! self.buf.unsafe_get(self.len) is Some(last)
    #|     self.buf.unsafe_set(index, Some(last))
    #|     last.set_index(index)
    #|     if self.head == self.len {
    #|       self.head = index
    #|     }
    #|     if self.last == self.len {
    #|       self.last = index
    #|     }
    #|     let prev = last.get_prev()
    #|     let next = last.get_next()
    #|     if prev >= 0 {
    #|       guard! self.buf.unsafe_get(prev) is Some(prev)
    #|       prev.set_next(index)
    #|     }
    #|     if next >= 0 {
    #|       guard! self.buf.unsafe_get(next) is Some(next)
    #|       next.set_prev(index)
    #|     }
    #|   }
    #|   self.buf.unsafe_set(self.len, None)
    #|   elem.set_index(-1)
    #|   elem.set_prev(-1)
    #|   elem.set_next(-1)
    #| }
  )
}

///|
fn prim_src() -> String {
  (
    #| // Copyright 2026 International Digital Economy Academy
    #| //
    #| // Licensed under the Apache License, Version 2.0 (the "License");
    #| // you may not use this file except in compliance with the License.
    #| // You may obtain a copy of the License at
    #| //
    #| //     http://www.apache.org/licenses/LICENSE-2.0
    #| //
    #| // Unless required by applicable law or agreed to in writing, software
    #| // distributed under the License is distributed on an "AS IS" BASIS,
    #| // WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
    #| // See the License for the specific language governing permissions and
    #| // limitations under the License.
    #|
    #| ///|
    #| async fn[T] async_suspend(cb : ((T) -> Unit) -> Unit) -> T noraise + nocancel = "%async.suspend"
    #|
    #| ///|
    #| fn run_async(f : async () -> Unit noraise + nocancel) = "%async.run"
    #|
    #| ///|
    #| /// Raise the compiler-builtin cancellation signal,
    #| /// which propagates like an error and triggers `defer`/`errdefer` etc.
    #| pub async fn[X] raise_cancellation_signal() -> X noraise = "%async.raise_cancellation_signal"
    #|
    #| ///|
    #| async fn[X] capture_cancellation(
    #|   f : async () -> X,
    #|   handler~ : async () -> X nocancel,
    #| ) -> X nocancel = "%async.capture_cancellation"
  )
}

///|
fn co_src() -> String {
  (
    #| // Copyright 2026 International Digital Economy Academy
    #| //
    #| // Licensed under the Apache License, Version 2.0 (the "License");
    #| // you may not use this file except in compliance with the License.
    #| // You may obtain a copy of the License at
    #| //
    #| //     http://www.apache.org/licenses/LICENSE-2.0
    #| //
    #| // Unless required by applicable law or agreed to in writing, software
    #| // distributed under the License is distributed on an "AS IS" BASIS,
    #| // WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
    #| // See the License for the specific language governing permissions and
    #| // limitations under the License.
    #|
    #| ///|
    #| /// The result status of suspend operations or a coroutine.
    #| /// `Continue` indicates normal wake up, `Cancelled` indicates cancellation.
    #| pub enum SuspendResult {
    #|   Continue
    #|   Cancelled
    #| }
    #|
    #| ///|
    #| priv enum State {
    #|   Done
    #|   Fail(Error)
    #|   Cancelled
    #|   Running
    #|   Suspend((SuspendResult) -> Unit)
    #| }
    #|
    #| ///|
    #| /// A coroutine managed by the runtime
    #| pub struct Coroutine {
    #|   priv coro_id : Int32
    #|   priv mut state : State
    #|   priv mut shielded : Bool
    #|   priv mut cancelled : Bool
    #|   priv mut ready : Bool
    #|   priv downstream : @set.Set[Coroutine]
    #|   loc : SourceLoc
    #| }
    #|
    #| ///|
    #| pub impl Eq for Coroutine with fn equal(c1, c2) {
    #|   c1.coro_id == c2.coro_id
    #| }
    #|
    #| ///|
    #| pub impl Hash for Coroutine with fn hash_combine(self, hasher) {
    #|   Hash::hash_combine(self.coro_id, hasher)
    #| }
    #|
    #| ///|
    #| /// Wake a suspended coroutine
    #| pub fn Coroutine::wake(self : Coroutine) -> Unit {
    #|   // Only a suspended coroutine can be resumed: a running one observes
    #|   // `cancelled` at its next suspension point, and a finished one never runs
    #|   // again. Enqueueing either would leave a stale entry in `run_later`.
    #|   if !self.ready && self.state is Suspend(_) {
    #|     self.ready = true
    #|     scheduler.run_later.push_back(self)
    #|   }
    #| }
    #|
    #| ///|
    #| /// Check if current coroutine is being cancelled.
    #| pub fn is_being_cancelled() -> Bool {
    #|   let coro = current_coroutine()
    #|   coro.cancelled && !coro.shielded
    #| }
    #|
    #| ///|
    #| /// Check if current coroutine is being cancelled.
    #| /// If so, raise the cancellation signal and trigger resource cleanup.
    #| pub async fn check_cancellation() -> Unit noraise {
    #|   if is_being_cancelled() {
    #|     raise_cancellation_signal()
    #|   }
    #| }
    #|
    #| ///|
    #| /// Cancel a coroutine
    #| pub fn Coroutine::cancel(self : Coroutine) -> Unit {
    #|   self.cancelled = true
    #|   if !self.shielded {
    #|     self.wake()
    #|   }
    #| }
    #|
    #| ///|
    #| /// Pause current coroutine, and give other coroutines a chance to execute.
    #| /// Current coroutine will resume its execution on the next scheduler slice.
    #| /// Useful for integrating time consuming synchronous code with asynchronous code.
    #| pub async fn pause() -> Unit noraise {
    #|   guard! scheduler.curr_coro is Some(coro)
    #|   if coro.cancelled && !coro.shielded {
    #|     raise_cancellation_signal()
    #|   }
    #|   let result = async_suspend() <| cont => {
    #|     guard! coro.state is Running
    #|     coro.state = Suspend(cont)
    #|     coro.ready = true
    #|     scheduler.run_later.push_back(coro)
    #|   }
    #|   match result {
    #|     Continue => ()
    #|     Cancelled => raise_cancellation_signal()
    #|   }
    #| }
    #|
    #| ///|
    #| /// Helper for a non-cancellable `pause`, more efficient than `protect_from_cancel`
    #| pub async fn pause_nocancel() -> Unit noraise + nocancel {
    #|   guard! scheduler.curr_coro is Some(coro)
    #|   let shielded = coro.shielded
    #|   coro.shielded = true
    #|   defer {
    #|     coro.shielded = shielded
    #|   }
    #|   let result = async_suspend() <| cont => {
    #|     guard! coro.state is Running
    #|     coro.state = Suspend(cont)
    #|     coro.ready = true
    #|     scheduler.run_later.push_back(coro)
    #|   }
    #|   guard! result is Continue
    #| }
    #|
    #| ///|
    #| /// Suspend current coroutine.
    #| /// When `suspend_check_cancel` is cancelled, it return `Cancelled` immediately.
    #| /// Otherwise, `suspend_check_cancel` will not return until current coroutine is explicitly woken.
    #| /// In this case `Continue` will be returned.
    #| pub async fn suspend_check_cancel() -> SuspendResult noraise + nocancel {
    #|   guard! scheduler.curr_coro is Some(coro)
    #|   if coro.cancelled && !coro.shielded {
    #|     return Cancelled
    #|   }
    #|   async_suspend() <| cont => {
    #|     guard! coro.state is Running
    #|     coro.state = Suspend(cont)
    #|   }
    #| }
    #|
    #| ///|
    #| /// Suspend current coroutine.
    #| /// `suspend` will not return until it is cancelled or current coroutine is explicitly woken.
    #| pub async fn suspend() -> Unit noraise {
    #|   match suspend_check_cancel() {
    #|     Continue => ()
    #|     Cancelled => raise_cancellation_signal()
    #|   }
    #| }
    #|
    #| ///|
    #| /// Spawn a new coroutine running `f`
    #| #callsite(autofill(loc))
    #| pub fn spawn(f : async () -> Unit, loc~ : SourceLoc) -> Coroutine {
    #|   scheduler.coro_id += 1
    #|   let coro = {
    #|     state: Running,
    #|     ready: true,
    #|     shielded: false,
    #|     downstream: Set([]),
    #|     coro_id: scheduler.coro_id,
    #|     cancelled: false,
    #|     loc,
    #|   }
    #|   fn run(_) {
    #|     // The parameter (suspend result) is deliberately ignored here.
    #|     // We want to ensure the body of coroutine always get a chance to execute,
    #|     // even if cancelled immediately before starting.
    #|     // This way, the user can rely on `defer` at the start of coroutine body
    #|     // always getting triggered, which is useful for many programming patterns.
    #|     run_async() <| () => {
    #|       try capture_cancellation(f, handler=() => coro.state = Cancelled) catch {
    #|         err => coro.state = Fail(err)
    #|       } noraise {
    #|         _ if coro.state is Running => coro.state = Done
    #|         _ => ()
    #|       }
    #|       for coro in coro.downstream {
    #|         coro.wake()
    #|       }
    #|       scheduler.all_coros.remove(coro)
    #|     }
    #|   }
    #|
    #|   coro.state = Suspend(run)
    #|   scheduler.run_later.push_back(coro)
    #|   scheduler.all_coros.insert(coro)
    #|   coro
    #| }
    #|
    #| ///|
    #| /// Get the result of a coroutine.
    #| /// The coroutine must have completed its execution, successful or not.
    #| pub fn Coroutine::unwrap(self : Coroutine) -> SuspendResult raise {
    #|   match self.state {
    #|     Done => Continue
    #|     Cancelled => Cancelled
    #|     Fail(err) => raise err
    #|     Running | Suspend(_) => panic()
    #|   }
    #| }
    #|
    #| ///|
    #| /// Wait for the completion of a coroutine.
    #| /// If the coroutine fails, `.wait()` fail with the same error.
    #| pub async fn Coroutine::wait(target : Coroutine) -> SuspendResult {
    #|   guard! scheduler.curr_coro is Some(coro)
    #|   guard! !physical_equal(coro, target)
    #|   match target.state {
    #|     Done => return Continue
    #|     Cancelled => return Cancelled
    #|     Fail(err) => raise err
    #|     Running | Suspend(_) => ()
    #|   }
    #|   target.downstream.insert(coro)
    #|   defer target.downstream.remove(coro)
    #|   suspend()
    #|   target.unwrap()
    #| }
    #|
    #| ///|
    #| /// Check if a coroutine has already failed
    #| pub fn Coroutine::check_error(coro : Coroutine) -> Unit raise {
    #|   match coro.state {
    #|     Fail(err) => raise err
    #|     Done | Cancelled | Running | Suspend(_) => ()
    #|   }
    #| }
    #|
    #| ///|
    #| /// Run an asynchronous function,
    #| /// and make current coroutine non-cancellable while the function is running.
    #| pub async fn[X] protect_from_cancel(f : async () -> X) -> X nocancel {
    #|   guard! scheduler.curr_coro is Some(coro)
    #|   // When `coro.shielded` is `true`, the scheduler never cancel this coroutine,
    #|   // so `capture_cancellation` here is unnecessary, just for fixing the type
    #|   capture_cancellation(handler=() => panic()) <| () => {
    #|     if coro.shielded {
    #|       // already in a shield, do nothing
    #|       f()
    #|     } else {
    #|       coro.shielded = true
    #|       defer {
    #|         coro.shielded = false
    #|       }
    #|       f()
    #|     }
    #|   }
    #| }
    #|
    #| ///|
    #| /// Run an asynchronous function, and return `None` if it is cancelled.
    #| pub async fn[X] handle_cancellation(f : async () -> X) -> X? {
    #|   capture_cancellation(handler=() => None, () => Some(f()))
    #| }
  )
}

///|
fn sc_src() -> String {
  (
    #| // Copyright 2026 International Digital Economy Academy
    #| //
    #| // Licensed under the Apache License, Version 2.0 (the "License");
    #| // you may not use this file except in compliance with the License.
    #| // You may obtain a copy of the License at
    #| //
    #| //     http://www.apache.org/licenses/LICENSE-2.0
    #| //
    #| // Unless required by applicable law or agreed to in writing, software
    #| // distributed under the License is distributed on an "AS IS" BASIS,
    #| // WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
    #| // See the License for the specific language governing permissions and
    #| // limitations under the License.
    #|
    #| ///|
    #| struct Scheduler {
    #|   mut coro_id : Int32
    #|   mut curr_coro : Coroutine?
    #|   run_later : @deque.Deque[Coroutine]
    #|   all_coros : @set.Set[Coroutine]
    #| }
    #|
    #| ///|
    #| /// The global coroutine scheduler
    #| pub let scheduler : Scheduler = {
    #|   coro_id: 0,
    #|   curr_coro: None,
    #|   run_later: Deque([]),
    #|   all_coros: Set([]),
    #| }
    #|
    #| ///|
    #| /// Return current coroutine
    #| pub fn current_coroutine() -> Coroutine {
    #|   scheduler.curr_coro.unwrap()
    #| }
    #|
    #| ///|
    #| /// Check if there is any coroutine that can resume execution immediately
    #| pub fn has_immediately_ready_task() -> Bool {
    #|   !scheduler.run_later.is_empty()
    #| }
    #|
    #| ///|
    #| /// Perform a new round of scheduling by running all ready coroutines.
    #| /// While running these coroutines, new coroutines may get waken or spawned,
    #| /// these new coroutines will *not* get executed in this run of `reschedule`.
    #| /// This give the event loop a chance to check of completed IO operations
    #| /// and prevent starvation, even when there is always immediately ready coroutine.
    #| pub fn reschedule() -> Unit {
    #|   let n = scheduler.run_later.length()
    #|   for _ in 0..<n {
    #|     guard scheduler.run_later.pop_front() is Some(coro) else { break }
    #|     coro.ready = false
    #|     guard coro.state is Suspend(cont) else {  }
    #|     coro.state = Running
    #|     let last_coro = scheduler.curr_coro
    #|     scheduler.curr_coro = Some(coro)
    #|     if coro.cancelled && !coro.shielded {
    #|       cont(Cancelled)
    #|     } else {
    #|       cont(Continue)
    #|     }
    #|     scheduler.curr_coro = last_coro
    #|   }
    #| }
    #|
    #| ///|
    #| /// Return the list of all active coroutines
    #| pub fn all_coroutines() -> @set.Set[Coroutine] {
    #|   scheduler.all_coros
    #| }
  )
}

///|
fn sem_src() -> String {
  (
    #| // Copyright 2026 International Digital Economy Academy
    #| //
    #| // Licensed under the Apache License, Version 2.0 (the "License");
    #| // you may not use this file except in compliance with the License.
    #| // You may obtain a copy of the License at
    #| //
    #| //     http://www.apache.org/licenses/LICENSE-2.0
    #| //
    #| // Unless required by applicable law or agreed to in writing, software
    #| // distributed under the License is distributed on an "AS IS" BASIS,
    #| // WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
    #| // See the License for the specific language governing permissions and
    #| // limitations under the License.
    #|
    #| ///|
    #| priv struct Waiter {
    #|   // `None` indicates that the waiter is cancelled
    #|   coro : @coroutine.Coroutine
    #|   mut index : Int32
    #|   mut prev : Int32
    #|   mut next : Int32
    #| }
    #|
    #| ///|
    #| impl @cancellable_queue.Element for Waiter with fn get_index(self) {
    #|   self.index
    #| }
    #|
    #| ///|
    #| impl @cancellable_queue.Element for Waiter with fn set_index(self, value) {
    #|   self.index = value
    #| }
    #|
    #| ///|
    #| impl @cancellable_queue.Element for Waiter with fn get_next(self) {
    #|   self.next
    #| }
    #|
    #| ///|
    #| impl @cancellable_queue.Element for Waiter with fn set_next(self, value) {
    #|   self.next = value
    #| }
    #|
    #| ///|
    #| impl @cancellable_queue.Element for Waiter with fn get_prev(self) {
    #|   self.prev
    #| }
    #|
    #| ///|
    #| impl @cancellable_queue.Element for Waiter with fn set_prev(self, value) {
    #|   self.prev = value
    #| }
    #|
    #| ///|
    #| extend Waiter with @cancellable_queue.Element::{is_queued}
    #|
    #| ///|
    #| /// A semaphore data structure useful for synchronization between tasks
    #| struct Semaphore {
    #|   size : Int32
    #|   mut value : Int32
    #|   waiters : @cancellable_queue.Queue[Waiter]
    #| }
    #|
    #| ///|
    #| /// Create a semaphore of size `size`,
    #| /// the initial value of the semaphore
    #| /// will be set to `initial_value` (`size` by default)
    #| #alias(new, deprecated)
    #| pub fn Semaphore::Semaphore(
    #|   size : Int32,
    #|   initial_value~ : Int32 = size,
    #| ) -> Semaphore {
    #|   if size <= 0 {
    #|     abort("size of semaphore must be positive")
    #|   }
    #|   guard! initial_value >= 0 && initial_value <= size
    #|   { value: initial_value, size, waiters: Queue(), }
    #| }
    #|
    #| ///|
    #| /// Release a unit of resource back to the semaphore. This function never blocks.
    #| /// If there are waiters currently blocked on the semaphore,
    #| /// the first waiter will be woken to acquire the resource.
    #| ///
    #| /// `release` must be called after a successful `acquire`,
    #| /// in strictly one-to-one manner.
    #| /// If the value of the semaphore exceed its size,
    #| /// `release` will abort immediately.
    #| pub fn Semaphore::release(self : Semaphore) -> Unit {
    #|   if self.value >= self.size {
    #|     abort("semaphore: too many release")
    #|   }
    #|   if self.waiters.pop() is Some(waiter) {
    #|     waiter.coro.wake()
    #|   } else {
    #|     self.value += 1
    #|   }
    #| }
    #|
    #| ///|
    #| /// Acquire one unit of resource from the semaphore.
    #| /// If no resource is available,
    #| /// `acquire` will block and wait until any resource is available.
    #| /// If there are multiple tasks both waiting for the same resource,
    #| /// new resource will be delivered in a first-come-first-serve manner.
    #| ///
    #| /// `acquire` itself never fail, and will wait indefinitely.
    #| /// However, since `acquire` is a blocking point,
    #| /// the task running `acquire` may be cancelled,
    #| /// in this case, an cancellation will be raised from `acquire`.
    #| pub async fn Semaphore::acquire(self : Semaphore) -> Unit noraise {
    #|   if self.value > 0 {
    #|     self.value -= 1
    #|   } else {
    #|     let waiter = {
    #|       coro: @coroutine.current_coroutine(),
    #|       index: -1,
    #|       next: -1,
    #|       prev: -1,
    #|     }
    #|     self.waiters.push(waiter)
    #|     match @coroutine.suspend_check_cancel() {
    #|       Continue => ()
    #|       Cancelled if !waiter.is_queued() =>
    #|         // In the rare case where:
    #|         //
    #|         // - `release` wake up a waiter, the piece of resource is assigned to that waiter
    #|         // - the waiter is immediately cancelled after woken up by `release`,
    #|         //   but before the waiter's coroutine actually resumes execution
    #|         //
    #|         // we must swallow the cancellation signal,
    #|         // as otherwise the piece of resource will be gone forever.
    #|         ()
    #|       Cancelled => {
    #|         self.waiters.remove(waiter)
    #|         @coroutine.raise_cancellation_signal()
    #|       }
    #|     }
    #|   }
    #| }
    #|
    #| ///|
    #| /// Try to acquire one unit of resource from the semaphore.
    #| /// If resource is successfully acquired, `true` is returned,
    #| /// Otherwise, `false` is returned immediately without blocking.
    #| pub fn Semaphore::try_acquire(self : Semaphore) -> Bool {
    #|   if self.value > 0 {
    #|     self.value -= 1
    #|     true
    #|   } else {
    #|     false
    #|   }
    #| }
  )
}

///|
fn cv_src() -> String {
  (
    #| // Copyright 2026 International Digital Economy Academy
    #| //
    #| // Licensed under the Apache License, Version 2.0 (the "License");
    #| // you may not use this file except in compliance with the License.
    #| // You may obtain a copy of the License at
    #| //
    #| //     http://www.apache.org/licenses/LICENSE-2.0
    #| //
    #| // Unless required by applicable law or agreed to in writing, software
    #| // distributed under the License is distributed on an "AS IS" BASIS,
    #| // WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
    #| // See the License for the specific language governing permissions and
    #| // limitations under the License.
    #|
    #| ///|
    #| priv struct Waiter {
    #|   coro : @coroutine.Coroutine
    #|   /// For intrusive cancellable queue
    #|   mut index : Int32
    #|   mut next : Int32
    #|   mut prev : Int32
    #| }
    #|
    #| ///|
    #| impl @cancellable_queue.Element for Waiter with fn get_index(self) {
    #|   self.index
    #| }
    #|
    #| ///|
    #| impl @cancellable_queue.Element for Waiter with fn set_index(self, value) {
    #|   self.index = value
    #| }
    #|
    #| ///|
    #| impl @cancellable_queue.Element for Waiter with fn get_next(self) {
    #|   self.next
    #| }
    #|
    #| ///|
    #| impl @cancellable_queue.Element for Waiter with fn set_next(self, value) {
    #|   self.next = value
    #| }
    #|
    #| ///|
    #| impl @cancellable_queue.Element for Waiter with fn get_prev(self) {
    #|   self.prev
    #| }
    #|
    #| ///|
    #| impl @cancellable_queue.Element for Waiter with fn set_prev(self, value) {
    #|   self.prev = value
    #| }
    #|
    #| ///|
    #| extend Waiter with @cancellable_queue.Element::{is_queued}
    #|
    #| ///|
    #| /// A condition variable that can be used for synchronization between tasks.
    #| #valtype
    #| struct Cond {
    #|   waiters : @cancellable_queue.Queue[Waiter]
    #| }
    #|
    #| ///|
    #| /// Create a new condition variable.
    #| #alias(new, deprecated)
    #| pub fn Cond::Cond() -> Cond {
    #|   { waiters: Queue(), }
    #| }
    #|
    #| ///|
    #| /// Wait for the condition to get signaled.
    #| /// `wait` itself never fail, and will wait indefinitely.
    #| /// However, since `wait` is a blocking point,
    #| /// the task running `wait` may be cancelled,
    #| /// in this case, an cancellation will be raised from `wait`.
    #| pub async fn Cond::wait(cond : Cond) -> Unit noraise {
    #|   let coro = @coroutine.current_coroutine()
    #|   let waiter = { coro, index: -1, next: -1, prev: -1, }
    #|   cond.waiters.push(waiter)
    #|   match @coroutine.suspend_check_cancel() {
    #|     Continue => ()
    #|     Cancelled if !waiter.is_queued() =>
    #|       // In the rare case where:
    #|       //
    #|       // - `signal` wake up a waiter, the piece of resource is assigned to that waiter
    #|       // - the waiter is immediately cancelled after woken up by `signal`,
    #|       //   but before the waiter's coroutine actually resumes execution
    #|       //
    #|       // we must swallow the cancellation signal,
    #|       // as otherwise the signal will be gone forever.
    #|       // So we set `woken = true` after waking up a waiter,
    #|       // and use this flag to protect against dangerous cancellation.
    #|       ()
    #|     Cancelled => {
    #|       cond.waiters.remove(waiter)
    #|       @coroutine.raise_cancellation_signal()
    #|     }
    #|   }
    #| }
    #|
    #| ///|
    #| /// Issue a single signal through the condition variable,
    #| /// waking up the first task waiting for the condition variable.
    #| /// If no task is waiting for the condition variable, nothing will happen.
    #| pub fn Cond::signal(cond : Cond) -> Unit {
    #|   if cond.waiters.pop() is Some(waiter) {
    #|     waiter.coro.wake()
    #|   }
    #| }
    #|
    #| ///|
    #| /// Send a broadcast signal to the condition variable,
    #| /// waking up all tasks waiting for the condition variable.
    #| /// If no task is waiting for the condition variable, nothing will happen.
    #| pub fn Cond::broadcast(cond : Cond) -> Unit {
    #|   while cond.waiters.pop() is Some(waiter) {
    #|     waiter.coro.wake()
    #|   }
    #| }
  )
}
