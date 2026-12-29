///|
/// census 0db2b3b: `priv enum Tree[A] { Node(FixedArray[Tree[A]], FixedArray[Int32]?) ; Leaf(FixedArray[A]) }`
/// in `immut/vector.mbt` — enum variants carrying `FixedArray[...]`
/// payloads (including a recursive generic instantiation). A
/// `FixedArray` is a counted `ptr` like `Array`, so the variant
/// gate and `check_heap_field_type` accept it recursively.
test "enum variant with FixedArray payload round-trips" {
  let source =
    #|enum Tree {
    #|  Node(FixedArray[Tree], FixedArray[Int32]?)
    #|  Leaf(FixedArray[Int])
    #|  Empty
    #|}
    #|fn f(t : Tree) -> Int {
    #|  match t {
    #|    Node(children, _) => children.length()
    #|    Leaf(xs) => xs[0]
    #|    Empty => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @f(ptr %t)")
}

///|
test "enum variant with generic FixedArray payload constructs and matches" {
  let source =
    #|enum Tree[T] {
    #|  Node(FixedArray[Tree[T]], FixedArray[Int32]?)
    #|  Leaf(FixedArray[T])
    #|  Empty
    #|}
    #|fn f() -> Int {
    #|  let leaf : FixedArray[Int] = [42]
    #|  let child : FixedArray[Tree[Int]] = [Leaf(leaf)]
    #|  let sizes : FixedArray[Int32] = [1]
    #|  let t = Node(child, Some(sizes))
    #|  match t {
    #|    Node(children, _) => match children[0] {
    #|      Leaf(xs) => xs[0]
    #|      _ => 0
    #|    }
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @f()")
}
