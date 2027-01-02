///|
test "parse_array shape, push of a let-bound match value" {
  let source =
    #|enum Json {
    #|  JInt(Int)
    #|  JArray(Array[Json])
    #|}
    #|fn next_value() -> Json? {
    #|  Some(JInt(7))
    #|}
    #|fn parse_array() -> Json {
    #|  let vec = []
    #|  for ;; {
    #|    let value = match next_value() {
    #|      Some(value) => value
    #|      None => return Json::JArray(vec)
    #|    }
    #|    vec.push(value)
    #|    break Json::JArray(vec)
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @parse_array()")
  assert_has(ir, "mb_array_push_ref")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "let xs = [1, 2] then xs.push(3) still requires let mut" {
  let bad =
    #|fn bad_push() -> Int {
    #|  let xs = [1, 2]
    #|  xs.push(3)
    #|  xs.length()
    #|}
  expect_failure(bad, "must be a 'let mut' variable")
}

///|
test "literal push to let xs = []" {
  let source =
    #|fn collect() -> Array[Int32] {
    #|  let xs = []
    #|  xs.push(42)
    #|  xs.push(7)
    #|  xs
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @collect()")
  assert_has(ir, "mb_array_push")
}

///|
test "mismatched push argument is rejected" {
  let bad =
    #|fn bad() -> Unit {
    #|  let xs = []
    #|  xs.push(1)
    #|  xs.push("nope")
    #|}
  expect_failure(bad, "argument of '.push'")
}

///|
test "empty literal with no later push still errors" {
  let bad =
    #|fn bad() -> Unit {
    #|  let xs = []
    #|  let _ = xs.length()
    #|}
  expect_failure(bad, "empty array literal has no element type")
}

///|
test "let mut xs = [] with later push" {
  let source =
    #|fn collect_mut() -> Array[String] {
    #|  let mut xs = []
    #|  xs.push("a")
    #|  xs
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @collect_mut()")
}

///|
test "parameter push still requires let mut" {
  let bad =
    #|fn f(xs : Array[Int]) -> Int {
    #|  xs.push(1)
    #|  0
    #|}
  expect_failure(bad, "must be a 'let mut' variable")
}

///|
test "Tree::iter shape, pattern-bound tuple push inside a closure" {
  let source =
    #|enum Tree {
    #|  Leaf
    #|  Node(Tree, Int32, Tree)
    #|}
    #|fn walk(head : Tree) -> Array[(Int32, Tree)] {
    #|  let parents = []
    #|  let next = Iter(fn() {
    #|    match head {
    #|      Node(l, x, r) => {
    #|        parents.push((x, r))
    #|        Some(l)
    #|      }
    #|      Leaf => None
    #|    }
    #|  })
    #|  parents
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @walk(ptr")
}

///|
test "push of a pattern-bound value inside for ;;" {
  let source =
    #|fn collect_pairs() -> Array[(Int, Int)] {
    #|  let xs = []
    #|  for ;; {
    #|    match Some((1, 2)) {
    #|      Some(pair) => {
    #|        xs.push(pair)
    #|        break xs
    #|      }
    #|      None => break xs
    #|    }
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @collect_pairs()")
}

///|
test "unannotated push inside a map closure over an Array" {
  let source =
    #|fn run(input : Array[Int]) -> Unit {
    #|  let seen = []
    #|  let _ = input.map(x => {
    #|    seen.push(x)
    #|    x + 1
    #|  })
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @run(ptr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "unannotated push inside a filter predicate over an Array" {
  let source =
    #|fn run(input : Array[Int]) -> Unit {
    #|  let seen = []
    #|  let _ = input.filter(x => {
    #|    seen.push(x)
    #|    x > 0
    #|  })
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @run(ptr")
}

///|
test "unannotated push inside a map closure with an annotated parameter" {
  let source =
    #|fn run(input : Array[Int]) -> Unit {
    #|  let seen = []
    #|  let _ = input.map((x : Int) => {
    #|    seen.push(x)
    #|    x + 1
    #|  })
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @run(ptr")
}

///|
test "unannotated push inside an Array::each closure" {
  let source =
    #|pub fn[T] Array::each(self : Array[T], f : (T) -> Unit raise?) -> Unit raise? {
    #|  for v in self {
    #|    f(v)
    #|  }
    #|}
    #|fn run(view : Array[Int]) -> Unit raise? {
    #|  let seen = []
    #|  view.each(x => seen.push(x))
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @run(ptr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "unannotated push inside an ArrayView::each closure over a slice" {
  let source =
    #|pub fn[T] ArrayView::each(self : ArrayView[T], f : (T) -> Unit raise?) -> Unit raise? {
    #|  for v in self {
    #|    f(v)
    #|  }
    #|}
    #|fn run(view : Array[Int]) -> Unit raise? {
    #|  let seen = []
    #|  let v = view[1:4]
    #|  v.each(x => seen.push(x))
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @run(ptr")
}

///|
test "corpus Tree::iter shape, valued for loop with is guard" {
  // `let parents = []` element type comes from the `push` inside
  // the `Iter` next closure; `None if parents.pop() is Some((x, r))`
  // binds `x`/`r` from the guard into the case body.
  let source =
    #|pub fn[T] Array::push(self : Array[T], value : T) -> Unit {
    #|  let _ = self
    #|  let _ = value
    #|}
    #|pub fn[T] Array::pop(self : Array[T]) -> T? {
    #|  let _ = self
    #|  None
    #|}
    #|enum Tree {
    #|  Leaf(Int32)
    #|  Node(Tree, Int32, Tree)
    #|}
    #|fn iter(self : Tree) -> Iter[Int32] {
    #|  let parents = []
    #|  let mut head = Some(self)
    #|  Iter(fn() {
    #|    for v = head {
    #|      match v {
    #|        Some(Leaf(x)) => {
    #|          head = None
    #|          break Some(x)
    #|        }
    #|        Some(Node(l, x, r)) => {
    #|          parents.push((x, r))
    #|          continue Some(l)
    #|        }
    #|        None if parents.pop() is Some((x, r)) => {
    #|          head = Some(r)
    #|          break Some(x)
    #|        }
    #|        None => break None
    #|      }
    #|    }
    #|  })
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @iter(ptr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "nested constructor cases jointly cover an outer variant" {
  let source =
    #|enum Tree {
    #|  Leaf(Int32)
    #|  Node(Tree, Int32, Tree)
    #|}
    #|fn pick(t : Tree?) -> Int32 {
    #|  match t {
    #|    Some(Leaf(x)) => x
    #|    Some(Node(_, x, _)) => x
    #|    None => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @pick(ptr")
  let missing =
    #|enum Tree {
    #|  Leaf(Int32)
    #|  Node(Tree, Int32, Tree)
    #|}
    #|fn pick(t : Tree?) -> Int32 {
    #|  match t {
    #|    Some(Leaf(x)) => x
    #|    None => 0
    #|  }
    #|}
  expect_failure(
    missing,
    "non-exhaustive match on 'Option__Tree': variant 'Some' is not covered",
  )
}

///|
test "lone break None in a valued for loop still cannot infer T" {
  let source =
    #|fn f(head : Int?) -> Unit {
    #|  for v = head {
    #|    break None
    #|  }
    #|}
  expect_failure(
    source,
    "cannot infer type parameter 'T' of enum 'Option': no variant argument determines it",
  )
}

///|
test "Array::resize_buffer resets self.buf to an empty literal" {
  // The `[]` needs the field type (`UninitializedArray[T]`) as its
  // hint: the enclosing `expected` is the statement's `Unit`.
  let source =
    #|fn[T] Array::resize_buffer(self : Array[T], new_capacity : Int32) -> Unit {
    #|  let old_buf = self.buf
    #|  self.buf = []
    #|  let len = self.len
    #|  let new_buf = UninitializedArray::make_and_blit(old_buf, allocate_len=new_capacity, len=len)
    #|  self.buf = new_buf
    #|}
    #|pub fn force_resize_buffer() -> Unit {
    #|  let arr : Array[Int] = [0]
    #|  arr.resize_buffer(4)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @force_resize_buffer()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "empty array in a non-generic struct literal takes the field type" {
  // `{ buffer, summaries, }` is an anonymous record literal; the
  // `summaries : Array[Int]` field declaration fixes the binding.
  let source =
    #|struct Bench {
    #|  buffer : String
    #|  summaries : Array[Int]
    #|}
    #|fn make() -> Bench {
    #|  let buffer = ""
    #|  let summaries = []
    #|  { buffer, summaries, }
    #|}
    #|pub fn main() -> Unit { }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @make()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "unannotated push inside a declared Array::map call" {
  // When `Array::map` is declared, `SMap` dispatches through
  // `check_builtin_method_call`; the callback's `U` result type is
  // still unbound, so the parameter types are hinted as a partial
  // `ResFn` to fill the unannotated closure parameter.
  let source =
    #|pub fn[T, U] Array::map(self : Array[T], f : (T) -> U raise?) -> Array[U] raise? {
    #|  let arr = Array::unsafe_make_uninit(self.length())
    #|  for i, v in self {
    #|    arr.unsafe_set(i, f(v))
    #|  }
    #|  arr
    #|}
    #|fn run(input : Array[Int]) -> Unit raise? {
    #|  let seen = []
    #|  let _ = input.map(x => {
    #|    seen.push(x)
    #|    x + 1
    #|  })
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @run(ptr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "unannotated push inside a declared Array::map over a literal" {
  let source =
    #|pub fn[T, U] Array::map(self : Array[T], f : (T) -> U raise?) -> Array[U] raise? {
    #|  let arr = Array::unsafe_make_uninit(self.length())
    #|  for i, v in self {
    #|    arr.unsafe_set(i, f(v))
    #|  }
    #|  arr
    #|}
    #|fn run() -> Unit raise? {
    #|  let input = [4, 8, 3]
    #|  let seen = []
    #|  let _ = input.map(x => {
    #|    seen.push(x)
    #|    x + 1
    #|  })
    #|}
    #|pub fn main() -> Unit { }
  let ir = ir_of(source)
  assert_has(ir, "define void @run()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "push of a pattern-bound value inside for x in xs over an Array" {
  // The `Label(value)` binding's type comes from tentatively typing
  // the `for` iterable, so `labels` infers as `Array[String]`.
  let source =
    #|enum Obs {
    #|  Label(String)
    #|  Class(String, Bool)
    #|}
    #|fn record(observations : Array[Obs]) -> Array[String] {
    #|  let labels = []
    #|  for observation in observations {
    #|    match observation {
    #|      Label(value) => labels.push(value)
    #|      Class(_, _) => ()
    #|    }
    #|  }
    #|  labels
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @record(ptr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "unannotated push inside a declared Array::map_in_place call" {
  // `map_in_place` goes through `SMethodCall`, so the scan has to
  // rescan callback arguments with the receiver element type seeded.
  let source =
    #|pub fn[T] Array::map_in_place(self : Array[T], f : (T) -> T raise?) -> Unit raise? {
    #|  for i, v in self {
    #|    self[i] = f(v)
    #|  }
    #|}
    #|fn run() -> Unit raise? {
    #|  let input = [4, 8, 3]
    #|  let seen = []
    #|  input.map_in_place(x => {
    #|    seen.push(x)
    #|    x + 1
    #|  })
    #|  let _ = input
    #|  let _ = seen
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @run()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "unannotated push inside a declared Array::mapi call" {
  // Two-parameter callbacks over a single-element receiver expand
  // to `(Int32, T)` so the index and the element both typecheck.
  let source =
    #|pub fn[T, U] Array::mapi(self : Array[T], f : (Int32, T) -> U raise?) -> Array[U] raise? {
    #|  if self.is_empty() {
    #|    return []
    #|  }
    #|  let arr = Array::unsafe_make_uninit(self.length())
    #|  for i, v in self {
    #|    arr.unsafe_set(i, f(i, v))
    #|  }
    #|  arr
    #|}
    #|fn run() -> Unit raise? {
    #|  let input = [4, 8, 3]
    #|  let seen = []
    #|  let _ = input.mapi((i, x) => {
    #|    seen.push(x)
    #|    i + x + 1
    #|  })
    #|  let _ = seen
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @run()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "unannotated push inside an assert_eq operand over a declared Array::map call" {
  // The push hides inside an `assert_eq` operand, so the scan
  // descends through `SAssertEq` into both sides.
  let source =
    #|pub fn[T, U] Array::map(self : Array[T], f : (T) -> U raise?) -> Array[U] raise? {
    #|  let arr = Array::unsafe_make_uninit(self.length())
    #|  for i, v in self {
    #|    arr.unsafe_set(i, f(v))
    #|  }
    #|  arr
    #|}
    #|fn run() -> Unit raise? {
    #|  let input = [4, 8, 3]
    #|  let seen = []
    #|  assert_eq(
    #|    input.map(x => {
    #|      seen.push(x)
    #|      x + 1
    #|    }).length(),
    #|    3,
    #|  )
    #|  let _ = seen
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @run()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "empty array literal as an ArrayView argument of a declared constructor" {
  // `Map([], capacity=...)` passes the empty literal to an
  // `ArrayView[(K, V)]` parameter: the parameter's element type
  // fixes the literal, which lowers as an empty view.
  let source =
    #|struct Map[K, V] {
    #|  mut size : Int32
    #|}
    #|pub fn Map::Map(arr : ArrayView[(Bytes, Int32)], capacity? : Int32) -> Map[Bytes, Int32] {
    #|  let _ = arr.length()
    #|  abort("stub")
    #|}
    #|fn run() -> Unit {
    #|  let map : Map[Bytes, Int32] = Map([], capacity=1024)
    #|  let _ = map
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @run()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "empty array literal as a plain ArrayView parameter" {
  let source =
    #|fn f(xs : ArrayView[Int]) -> Int32 {
    #|  xs.length()
    #|}
    #|fn run() -> Unit {
    #|  let _ = f([])
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @run()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
