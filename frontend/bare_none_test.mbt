///|
test "bare None in match arms infers from the enclosing return type" {
  // Core's `Array::last` shape: the `[] => None` arm has no
  // variant argument, so `T` comes from the declared `A?`
  // return type; the `[.., last]` arm is an open suffix
  // pattern, exhaustive together with the `[]` arm.
  let source =
    #|pub fn[A] Array::last(self : Array[A]) -> A? {
    #|  match self {
    #|    [] => None
    #|    [.., last] => Some(last)
    #|  }
    #|}
    #|fn get_at(xs : Array[Int], index : Int) -> Int? {
    #|  let len = xs.length()
    #|  guard index >= 0 && index < len else { None }
    #|  Some(xs[index])
    #|}
    #|fn main() -> Int {
    #|  let xs = [10, 20, 30]
    #|  match Array::last(xs) {
    #|    Some(v) => v
    #|    None => match get_at(xs, 0) { Some(v) => v; None => 0 }
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Array__last__Int(ptr %self)")
  assert_has(ir, "define ptr @get_at(ptr %xs, i32 %index)")
}

///|
test "bare None in a closure infers from the expected function type" {
  let source =
    #|fn pick(xs : Array[Int]) -> Int? {
    #|  let f : (Int) -> Int? = fn(x) { if x > 0 { Some(x) } else { None } }
    #|  f(1)
    #|}
    #|fn run() -> Unit {
    #|  let f = fn(x : Int) -> Int? {
    #|    match x {
    #|      0 => None
    #|      _ => Some(x)
    #|    }
    #|  }
    #|  let _ = f(0)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @pick(ptr %xs)")
  assert_has(ir, "define void @run()")
}

///|
test "Option::map desugars through a match on the option" {
  let source =
    #|fn first_int(opt : Int?) -> Int? {
    #|  opt.map(x => x + 1)
    #|}
    #|fn main() -> Int {
    #|  match first_int(Some(41)) { Some(v) => v; None => 0 }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @first_int(ptr %opt)")
}

///|
test "iterator for loop break determines a deferred None binder" {
  // Core's `SortedMap::successor` shape: `best = None` has no
  // variant argument, so its element type is fixed by the first
  // `continue` value; the loop's type is unified from its
  // `break` values alone (no `nobreak` block).
  let source =
    #|struct Node {
    #|  key : Int
    #|  value : Int
    #|  left : Node?
    #|  right : Node?
    #|  height : Int32
    #|}
    #|fn successor(root : Node?, key : Int, inclusive~ : Bool) -> (Int, Int)? {
    #|  for x = root, best = None {
    #|    match x {
    #|      Some(node) => {
    #|        let cmp = node.key.compare(key)
    #|        if cmp == 0 && inclusive {
    #|          break Some((node.key, node.value))
    #|        } else if cmp > 0 {
    #|          continue node.left, Some(node)
    #|        } else {
    #|          continue node.right, best
    #|        }
    #|      }
    #|      None => break best.map(node => (node.key, node.value))
    #|    }
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @successor(ptr %root, i32 %key, i1 %inclusive)")
}

///|
test "iterator for loop break values must agree" {
  expect_failure(
    (
      #|fn f(x : Int) -> Int {
      #|  for i = x {
      #|    if i == 0 { break 1 } else { break "s" }
      #|  }
      #|}
    ),
    "for loop: break values have incompatible types",
  )
}

///|
test "open suffix array pattern without a zero-length arm stays non-exhaustive" {
  // `[a] => ... [.., last] => ...` still misses the empty array,
  // so the open suffix arm is not a catch-all without a `[]`
  // arm preceding it.
  expect_failure(
    (
      #|fn f(xs : Array[Int]) -> Int {
      #|  match xs {
      #|    [a] => a
      #|    [.., last] => last
      #|  }
      #|}
    ),
    "match on an Array must end with a wildcard '_' or binding catch-all pattern",
  )
}

test "deferred None binder without a continue value is rejected" {
  expect_failure(
    (
      #|fn f(root : Int?) -> Int? {
      #|  for x = root, best = None {
      #|    match x {
      #|      Some(_) => ()
      #|      None => ()
      #|    }
      #|  }
      #|}
    ),
    "type of 'for' loop variable 'best' cannot be determined",
  )
}
