///|
/// Iter-typed parameters: a bare `Iter[T]` parameter crosses the
/// function boundary as its heap-allocated next-closure. The callee
/// installs it as an `IterConstrCursor` in `iter_bindings`, so the
/// body consumes it with the ordinary cursor machinery (`for x in
/// it`, `it.next()`, `it.collect()`); the call site materializes the
/// argument (`Array.iter()`, an `Iter < | next` constructor, a
/// `[| ... |]` / `[||]` literal) into that closure and transfers
/// ownership exactly once.
test "Iter parameter summed from Array.iter()" {
  let ir = ir_of(
    (
      #|fn sum(it : Iter[Int]) -> Int {
      #|  let mut total = 0
      #|  for x in it {
      #|    total = total + x
      #|  }
      #|  total
      #|}
      #|fn main() -> Int {
      #|  sum([1, 2, 3, 4].iter())
      #|}
    ),
  )
  assert_has(ir, "define i32 @sum(ptr")
  assert_has(ir, "define i32 @main()")
  // The callee pulls through the installed cursor; the call site
  // materializes a next-closure (a `__closure_` helper).
  assert_has(ir, "iter_constr")
  assert_has(ir, "__closure_")
}

///|
test "Iter parameter consumed via collect()" {
  let ir = ir_of(
    (
      #|fn second(it : Iter[Int]) -> Int {
      #|  let xs = it.collect()
      #|  xs[1] * 10 + xs[2]
      #|}
      #|fn main() -> Int {
      #|  second([10, 20, 30].iter())
      #|}
    ),
  )
  assert_has(ir, "define i32 @second(ptr")
  assert_has(ir, "iter_collect_cond")
}

///|
test "Iter parameter consumed via next()" {
  let ir = ir_of(
    (
      #|fn first(it : Iter[Int]) -> Int {
      #|  match it.next() {
      #|    Some(v) => v
      #|    None => -1
      #|  }
      #|}
      #|fn main() -> Int {
      #|  first([7, 8, 9].iter())
      #|}
    ),
  )
  assert_has(ir, "define i32 @first(ptr")
  assert_has(ir, "iter_next_cond")
}

///|
test "bound Array Iter variable passed to an Iter parameter is rejected" {
  // A `let it = xs.iter()` binding is an `IterSourceCursor`, not a
  // next-closure, so it cannot be handed to a parameter yet; the
  // direct `xs.iter()` call shape (above) is the supported form.
  expect_failure(
    (
      #|fn sum(it : Iter[Int]) -> Int { it.count() }
      #|fn main() -> Int {
      #|  let xs = [1, 2, 3].iter()
      #|  sum(xs)
      #|}
    ),
    "Iter-typed parameter arguments bound to a non-constructor Iter are not yet supported",
  )
}

///|
test "Iter parameter called from an [| ... |] literal" {
  let ir = ir_of(
    (
      #|fn sum(it : Iter[Int]) -> Int {
      #|  let mut total = 0
      #|  for x in it {
      #|    total = total + x
      #|  }
      #|  total
      #|}
      #|fn main() -> Int {
      #|  sum([| 5, 6, 7 |])
      #|}
    ),
  )
  assert_has(ir, "define i32 @sum(ptr")
}

///|
test "Iter parameter called from an empty [||] literal" {
  let ir = ir_of(
    (
      #|fn count(it : Iter[Int]) -> Int { it.count() }
      #|fn main() -> Int { count([||]) }
    ),
  )
  assert_has(ir, "define i32 @count(ptr")
  assert_has(ir, "iter_count_cond")
}

///|
test "generic Iter parameter unifies the element type" {
  let ir = ir_of(
    (
      #|fn [T] collect_first(it : Iter[T]) -> Option[T] { it.next() }
      #|fn main() -> Int {
      #|  match collect_first([7, 8].iter()) {
      #|    Some(v) => v
      #|    None => -1
      #|  }
      #|}
    ),
  )
  assert_has(ir, "define ptr @collect_first__Int(ptr")
}

///|
test "Iter parameter passed through a function value" {
  let ir = ir_of(
    (
      #|fn apply(f : (Iter[Int]) -> Int, it : Iter[Int]) -> Int { f(it) }
      #|fn main() -> Int {
      #|  apply((it : Iter[Int]) => it.count(), [1, 2].iter())
      #|}
    ),
  )
  assert_has(ir, "define i32 @apply(ptr %f, ptr %it)")
}

///|
test "Iter return over an array parameter compiles" {
  let ir = ir_of(
    (
      #|fn f(xs : Array[Int]) -> Iter[Int] {
      #|  xs.iter()
      #|}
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

///|
test "Iter parameter of an unsupported shape is rejected at lowering" {
  // A range chain has no next-closure form yet; the call site must
  // fail loudly instead of materializing a wrong value.
  expect_failure(
    (
      #|fn sum(it : Iter[Int]) -> Int { it.count() }
      #|fn main() -> Int { sum(0..<3) }
    ),
    "Iter-typed parameter arguments of this shape are not yet supported",
  )
}
