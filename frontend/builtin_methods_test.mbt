///|
/// Ordinary `Type::method` declarations on builtin receivers
/// (`Bool::to_int`, `Int32::next_power_of_two`, ...). Unlike
/// `#intrinsic` declarations the body is extracted and checked
/// like an ordinary function, with `self` as the first parameter
/// and the qualified internal name `Type::method`; dot calls
/// dispatch through `ctx.builtin_methods` and qualified
/// `Type::method(x, ...)` calls route to the same declaration.
/// Receivers without a `Ty` representation (`SourceLocRepr`, ...)
/// keep the rejection; plain structs declared in the package
/// (`StringBuilder`, `Hasher`) dispatch through `builtin_methods`
/// like the scalar builtins.
test "Bool::to_int declaration, dot call and qualified call" {
  let source =
    #|pub fn Bool::to_int(self : Bool) -> Int32 {
    #|  if self {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|fn via_dot(b : Bool) -> Int {
    #|  b.to_int()
    #|}
    #|fn via_qualified(b : Bool) -> Int {
    #|  Bool::to_int(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Bool__to_int(i1 %self)")
  assert_has(ir, "call i32 @Bool__to_int(")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Int32 arithmetic method with a guard-style body" {
  let source =
    #|pub fn Int32::next_power_of_two(self : Int32) -> Int32 {
    #|  if self <= 1 {
    #|    1
    #|  } else if self <= 2 {
    #|    2
    #|  } else {
    #|    4
    #|  }
    #|}
    #|fn pow_of(n : Int) -> Int {
    #|  n.next_power_of_two()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Int32__next_power_of_two(i32 %self)")
  assert_has(ir, "call i32 @Int32__next_power_of_two(i32")
}

///|
test "generic Array method binds its element type from the receiver" {
  let source =
    #|pub fn[T] Array::double_first(self : Array[T]) -> T {
    #|  self[0]
    #|}
    #|fn first_of_ints(xs : Array[Int]) -> Int {
    #|  xs.double_first()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Array__double_first__Int(ptr %self)")
  assert_has(ir, "call i32 @Array__double_first__Int(ptr")
}

///|
test "String method with a body uses ordinary string lowering" {
  let source =
    #|pub fn String::shout(self : String) -> String {
    #|  self + "!"
    #|}
    #|fn greet(name : String) -> String {
    #|  name.shout()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @String__shout(ptr %self)")
  assert_has(ir, "@moonbit_add_string(")
}

///|
test "declared Bool::to_int wins over the dedicated Char conversion" {
  // `.to_int()` extracts to the dedicated `SCharToInt` form (Char
  // only); with a `Bool::to_int` declaration in the package the
  // call must dispatch to the declaration, not error.
  let source =
    #|pub fn Bool::to_int(self : Bool) -> Int32 {
    #|  if self {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|fn bool_to_int(b : Bool) -> Int {
    #|  b.to_int()
    #|}
    #|fn char_to_int(c : Char) -> Int {
    #|  c.to_int()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Bool__to_int(i1 %self)")
  // The Char call still uses the dedicated identity lowering.
  assert_has(ir, "define i32 @char_to_int")
}

///|
test "non-pub builtin method declarations are accepted too" {
  let source =
    #|fn Double::is_zero(self : Double) -> Bool {
    #|  self == 0.0
    #|}
    #|fn is_zero(d : Double) -> Bool {
    #|  d.is_zero()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @Double__is_zero(double %self)")
}

///|
test "method on a receiver without a Ty representation is rejected" {
  // `StringBuilder` and `Hasher` are plain structs declared in
  // the package, so their `Type::method` declarations are
  // accepted through the ordinary struct path (covered in
  // stringbuilder_test.mbt and remaining_classes_test.mbt).
  // A receiver that is not a builtin type and not declared in
  // the package keeps the rejection.
  expect_failure(
    (
      #|pub fn SourceLocRepr::parse(repr : String) -> Int {
      #|  0
      #|}
    ),
    "method 'SourceLocRepr::parse' first parameter must be 'SourceLocRepr'",
  )
  // `Error` gained a `Ty` representation (`TyError`) in the
  // Result/Error round, so an `Error::method` declaration with a
  // body is now accepted; the `"%error.to_string"` primitive is
  // covered in inline_primitives_test.mbt.
  let ir = ir_of(
    (
      #|pub fn Error::to_string(self : Error) -> String {
      #|  ""
      #|}
      #|fn describe(e : Error) -> String { e.to_string() }
    ),
  )
  assert_has(ir, "define ptr @describe(ptr %e)")
}

///|
test "method whose first parameter is not the receiver is rejected" {
  expect_failure(
    (
      #|pub fn Bool::to_int(self : Int32) -> Int32 {
      #|  self
      #|}
    ),
    "first parameter must be 'Bool'",
  )
  expect_failure(
    (
      #|pub fn Array::first() -> Int32 {
      #|  0
      #|}
    ),
    "requires a first parameter of type 'Array'",
  )
}

///|
test "associated function with a non-receiver first parameter is accepted" {
  // Core `Array::unsafe_make_uninit(len : Int32) -> Array[T]` and
  // `ReadOnlyArray::from_array(array : ArrayView[T])`: the first
  // parameter is a data parameter, not the receiver; the
  // declaration is called only in the qualified spelling.
  let source =
    #|pub fn Bool::from_int(value : Int32) -> Bool {
    #|  value != 0
    #|}
    #|fn from_value(n : Int) -> Bool {
    #|  Bool::from_int(n)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @Bool__from_int(i32 %value)")
  assert_has(ir, "call i1 @Bool__from_int(i32 %n)")
  // A dot call on a Bool value never binds to the associated
  // function (the receiver would land in the data parameter).
  expect_failure(
    (
      #|pub fn Bool::from_int(value : Int32) -> Bool {
      #|  value != 0
      #|}
      #|fn bad(b : Bool) -> Bool {
      #|  b.from_int(1)
      #|}
    ),
    "method call '.from_int()' on a non-struct/non-enum value of type Bool",
  )
}

///|
test "method with a non-receiver first parameter and non-receiver return is rejected" {
  // The associated-function escape hatch requires the return type
  // to be the receiver type itself.
  expect_failure(
    (
      #|pub fn Bool::from_int(value : Int32) -> Int32 {
      #|  value
      #|}
    ),
    "first parameter must be 'Bool'",
  )
}

///|
test "three-argument set on a generic enum dispatches to Type::set" {
  // Core's `immut/vector` `Tree::set(self, index, shift, value)`:
  // a `set` with three arguments is a declared enum method, not
  // the two-argument container `SSet` form.
  let source =
    #|priv enum Tree[T] {
    #|  Leaf(Array[T])
    #|  Empty
    #|}
    #|fn[T] Tree::set(self : Tree[T], index : Int32, shift : Int32, value : T) -> Tree[T] {
    #|  match self {
    #|    Leaf(a) => Leaf([value])
    #|    Empty => Leaf([value])
    #|  }
    #|}
    #|fn store(t : Tree[Int32], i : Int32) -> Tree[Int32] {
    #|  t.set(i, 0, 1)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Tree__set__Int(ptr %self, i32 %index, i32 %shift, i32 %value)")
}

///|
test "two-positional-argument fold on a generic enum dispatches to Type::fold" {
  // Core's `immut/vector` `Tree::fold(self, acc, f)`: a `fold`
  // with two positional arguments is a declared enum method,
  // not the `init~`-labelled `SIterFold` form.
  let source =
    #|priv enum Tree[T] {
    #|  Leaf(Array[T])
    #|  Empty
    #|}
    #|fn[A, B] Tree::fold(self : Tree[A], acc : B, f : (B, A) -> B) -> B {
    #|  match self {
    #|    Leaf(a) => acc
    #|    Empty => acc
    #|  }
    #|}
    #|fn sum(t : Tree[Int32]) -> Int32 {
    #|  t.fold(0, (acc, x) => acc + x)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Tree__fold__Int_Int(ptr %self, i32 %acc, ptr %f)")
}

///|
test "two-argument contains on a generic enum dispatches to Type::contains" {
  // Core's `immut/hashset` `Node::contains(self, key, path)`: a
  // `contains` with two arguments is a declared enum method, not
  // the single-argument `SContains` form.
  let source =
    #|priv enum Node[T] {
    #|  Leaf(T)
    #|  Empty
    #|}
    #|fn[T] Node::contains(self : Node[T], key : T, path : Int32) -> Bool {
    #|  match self {
    #|    Leaf(v) => path == 0
    #|    Empty => false
    #|  }
    #|}
    #|fn check(n : Node[Int32], k : Int32) -> Bool {
    #|  n.contains(k, 0)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @Node__contains__Int(ptr %self, i32 %key, i32 %path)")
}

///|
test "method on a user-defined struct type is accepted" {
  // #490: user-defined struct receivers dispatch like builtins.
  let source =
    #|struct Point {
    #|  x : Int32
    #|}
    #|pub fn Point::get_x(self : Point) -> Int32 {
    #|  self.x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Point__get_x(ptr %self)")
}

///|
test "two-argument get on a generic enum dispatches to Type::get" {
  // Core's `immut/vector` `Tree::get(self, index, shift)`: a `get`
  // with two arguments is a declared enum method, not the
  // single-argument container `SGet` form.
  let source =
    #|priv enum Tree[T] {
    #|  Leaf(Array[T])
    #|  Empty
    #|}
    #|fn[T] Tree::get(self : Tree[T], index : Int32, shift : Int32) -> T {
    #|  match self {
    #|    Leaf(a) => a[index]
    #|    Empty => abort("oob")
    #|  }
    #|}
    #|fn lookup(t : Tree[Int32], i : Int32) -> Int32 {
    #|  t.get(i, 0)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Tree__get__Int(ptr %self, i32 %index, i32 %shift)")
}

///|
test "each on a field receiver dispatches to declared Type::each" {
  // Core's `immut/vector` `Vector::each` body is
  // `self.tree.each(f)`: a field-access receiver is a declared
  // enum method, not an iterator chain or a `let mut` variable.
  let source =
    #|priv enum Tree[T] {
    #|  Leaf(Array[T])
    #|  Empty
    #|}
    #|fn[A] Tree::each(self : Tree[A], f : (A) -> Unit raise?) -> Unit raise? {
    #|  ()
    #|}
    #|struct Vector[A] {
    #|  tree : Tree[A]
    #|}
    #|pub fn[A] Vector::each(self : Vector[A], f : (A) -> Unit raise?) -> Unit raise? {
    #|  self.tree.each(f)
    #|}
    #|pub fn walk(v : Vector[Int32], f : (Int32) -> Unit raise?) -> Unit raise? {
    #|  Vector::each(v, f)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "@Tree__each__Int(")
  assert_has(ir, "call void @Tree__each__Int(ptr")
}

test "unknown method on a builtin receiver is rejected at typecheck" {
  expect_failure(
    (
      #|fn bad(b : Bool) -> Int {
      #|  b.no_such_method()
      #|}
    ),
    "method call '.no_such_method()' on a non-struct/non-enum value of type Bool",
  )
}

///|
test "builtin method body calling another builtin method" {
  let source =
    #|pub fn Bool::to_int(self : Bool) -> Int32 {
    #|  if self {
    #|    1
    #|  } else {
    #|    0
    #|  }
    #|}
    #|pub fn Bool::to_int64(self : Bool) -> Int64 {
    #|  if self {
    #|    1L
    #|  } else {
    #|    0L
    #|  }
    #|}
    #|fn as_int64(b : Bool) -> Int64 {
    #|  b.to_int64()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i64 @Bool__to_int64(i1 %self)")
  assert_has(ir, "call i64 @Bool__to_int64(")
}

test "two-argument .insert() on a FixedArray dispatches to declared Type::insert" {
  // Core `immut/hashmap` `Node::add` calls
  // `Branch(children.insert(idx, child))` where `children` is a
  // `FixedArray[Node]`: a two-argument `insert` is the declared
  // `FixedArray::insert`, not the single-argument `HashSet::insert`.
  let source =
    #|struct Node {
    #|  value : Int
    #|}
    #|pub fn FixedArray::insert(
    #|  self : FixedArray[Node], index : Int, value : Node,
    #|) -> FixedArray[Node] {
    #|  self
    #|}
    #|pub fn insert_child(children : FixedArray[Node], idx : Int, child : Node) -> FixedArray[Node] {
    #|  children.insert(idx, child)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @insert_child(ptr %children, i32 %idx, ptr %child)")
  assert_has(ir, "call ptr @FixedArray__insert(ptr")
}

test "two-argument .union() on a FixedArray dispatches to declared Type::merge" {
  // Core `immut/hashmap` `HashMap::merge`'s inner `go` calls
  // `children1.union(children2, go)`: a two-argument `union` on a
  // `FixedArray` is the declared `FixedArray::merge` (aliased
  // `union`), not the single-argument `HashSet` algebra form.
  let source =
    #|struct Node {
    #|  value : Int
    #|}
    #|#alias(union)
    #|pub fn FixedArray::merge(
    #|  self : FixedArray[Node], other : FixedArray[Node], f : (Node, Node) -> Node,
    #|) -> FixedArray[Node] {
    #|  self
    #|}
    #|pub fn merge_children(a : FixedArray[Node], b : FixedArray[Node]) -> FixedArray[Node] {
    #|  a.union(b, (x : Node, y : Node) => x)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @merge_children(ptr %a, ptr %b)")
  assert_has(ir, "call ptr @FixedArray__merge(ptr")
}

test "#alias spelling resolves to the aliased Type::method declaration" {
  // Core `immut/vector` declares `pub fn[A] Vector::Vector`
  // with `#alias(from_array)`: `Vector::from_array(values)`
  // must extract as a call to the aliased declaration.
  let source =
    #|struct Vector[A] {
    #|  items : Array[A]
    #|}
    #|#alias(from_array)
    #|pub fn[A] Vector::Vector(arr : ArrayView[A]) -> Vector[A] {
    #|  { items: Array::make(arr.length(), arr[0]) }
    #|}
    #|pub fn from_arr(xs : Array[Int]) -> Vector[Int] {
    #|  Vector::from_array(xs[0:2])
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Vector__Vector__Int(")
  assert_has(ir, "call ptr @Vector__Vector__Int(")
  assert_not_has(ir, "from_array")
}

test "multi-argument .push() on a user enum dispatches to declared Type::push" {
  // Core `immut/priority_queue` `PriorityQueue::push` calls
  // `self.node.push(value, path(size))`: a two-argument `push`
  // on an enum receiver is a declared `Node::push`, not the
  // single-argument container push.
  let source =
    #|priv enum Node[A] {
    #|  Empty
    #|  Leaf(A)
    #|}
    #|fn[A] Node::push(self : Node[A], value : A, path : Int) -> Node[A] {
    #|  Leaf(value)
    #|}
    #|struct Queue[A] {
    #|  node : Node[A]
    #|  size : Int
    #|}
    #|pub fn[A] Queue::push(self : Queue[A], value : A) -> Queue[A] {
    #|  { node: self.node.push(value, self.size + 1), size: self.size + 1 }
    #|}
    #|pub fn push_it(q : Queue[Int]) -> Queue[Int] {
    #|  Queue::push(q, 7)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @push_it(ptr %q)")
  assert_has(ir, "call ptr @Node__push__Int(")
}

///|
/// A `Type::method` declaration qualified by an imported package
/// (`@list.List::union_with` in core's `immut/hashmap`): the
/// receiver is the imported enum, spelled `Self[...]` in the
/// signature. The declaration extracts under the mangled receiver
/// name (`list__List::union_with`), `Self[...]` materializes to
/// the imported spelling, and dot calls on an imported-generic
/// enum instance dispatch through `builtin_methods` (the
/// `ResEnum` arm strips the encoded type arguments from the
/// mangled instance name before taking the bare receiver).
let builtin_methods_list_bare_source : String =
  #|pub enum List[A] {
  #|  Nil
  #|  More(A, List[A])
  #|}
  #|

///|
test "qualified @list.List::union_with declaration dispatches dot calls" {
  let ir = @frontend.compile_ir_with_imports(
    (
      #|import { "wzzc-dev/list" }
      #|pub fn[A] @list.List::measure(self : Self[A]) -> Int {
      #|  match self {
      #|    @list.Nil => 0
      #|    @list.More(_, tail) => 1 + tail.measure()
      #|  }
      #|}
      #|fn f(xs : @list.List[Int]) -> Int { xs.measure() }
    ),
    Map([("wzzc-dev/list", builtin_methods_list_bare_source)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define i32 @list__List__measure__Int")
  assert_has(ir, "call i32 @list__List__measure__Int")
  assert_not_has(ir, "wzzc_dev__List")
}

///|
test "labelled fold on a declared Type::fold dispatches to the declaration" {
  // Core `immut/sorted_set` `SortedSet::fold(self, init~, f)`
  // recurses with `right.fold(init=f(...), f)`: the function
  // argument is spelled by name (`f`), not positionally, so the
  // fixed-shape `SIterFold` arm cannot represent it.
  let source =
    #|pub enum Tree[A] {
    #|  Empty
    #|  Node(Tree[A], A, Tree[A])
    #|}
    #|pub fn[A, B] Tree::fold(
    #|  self : Tree[A],
    #|  init~ : B,
    #|  f : (B, A) -> B raise?,
    #|) -> B raise? {
    #|  match self {
    #|    Empty => init
    #|    Node(left, value, right) => right.fold(init=f(left.fold(init~, f), value), f)
    #|  }
    #|}
    #|pub fn sum(t : Tree[Int], f : (Int, Int) -> Int raise?) -> Int raise? {
    #|  t.fold(init=0, f)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @Tree__fold__Int_Int")
  assert_has(ir, "call i32 @Tree__fold__Int_Int")
}

///|
test "dot ctz on a struct field without a UInt32::ctz declaration" {
  // Core `immut/internal/sparse_array` `Bitset::first_idx`
  // calls `self.0.ctz()`. The declaration lives in the main
  // package, so a dep package extracts it as a generic
  // `SMethodCall` and the primitive table must cover it.
  let source =
    #|pub struct Bitset(UInt32)
    #|
    #|pub fn Bitset::first_idx(self : Bitset) -> Int32 {
    #|  self.0.ctz()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "mb_ctz32")
}

///|
test "dot bit counts on UInt32, UInt64 and Int64" {
  // The `ctz`/`clz`/`popcnt` primitive-table entries for the
  // 64-bit families and `UInt32`, previously only `Int32`
  // was covered.
  let source =
    #|fn ctz32(x : UInt32) -> Int32 {
    #|  x.ctz()
    #|}
    #|
    #|fn clz64(x : UInt64) -> Int32 {
    #|  x.clz()
    #|}
    #|
    #|fn popcnt64(x : Int64) -> Int32 {
    #|  x.popcnt()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "mb_ctz32")
  assert_has(ir, "mb_clz64")
  assert_has(ir, "mb_popcnt64")
}
