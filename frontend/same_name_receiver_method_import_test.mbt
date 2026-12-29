///|
/// Two imported packages each declare a package-private `Node`
/// struct with a `Node::update_height` `Type::method` (core's
/// `sorted_set` / `sorted_map`). The `builtin_methods` registry
/// is keyed by receiver + method, so a bare `Node::update_height`
/// key collides; the key must carry the declaration's package
/// prefix (`sorted_set__Node::update_height` vs
/// `sorted_map__Node::update_height`), matching what
/// `builtin_receiver_of` reports for a value of each type.
/// Builtin receivers keep the bare key.
let same_name_set_pkg : String =
  #|priv struct Node[V] {
  #|  mut height : Int32
  #|}
  #|
  #|fn[V] Node::update_height(self : Node[V]) -> Unit {
  #|  self.height = 1
  #|}
  #|
  #|pub fn bump_set() -> Int32 {
  #|  let n : Node[Int32] = Node::{ height: 0 }
  #|  n.update_height()
  #|  n.height
  #|}

let same_name_map_pkg : String =
  #|priv struct Node[K, V] {
  #|  mut height : Int32
  #|}
  #|
  #|fn[K, V] Node::update_height(self : Node[K, V]) -> Unit {
  #|  self.height = 2
  #|}
  #|
  #|pub fn bump_map() -> Int32 {
  #|  let n : Node[Int32, Int32] = Node::{ height: 0 }
  #|  n.update_height()
  #|  n.height
  #|}

test "same-named Node methods in two imported packages do not collide" {
  let source =
    #|import { "wzzc-dev/sorted_set" @set }
    #|import { "wzzc-dev/sorted_map" @map }
    #|
    #|fn use_both() -> Int32 {
    #|  @set.bump_set() + @map.bump_map()
    #|}
  let ir = @frontend.compile_ir_with_imports(
    source,
    Map([
      ("wzzc-dev/sorted_set", same_name_set_pkg),
      ("wzzc-dev/sorted_map", same_name_map_pkg),
    ]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define i32 @use_both")
  assert_has(ir, "call i32 @set__bump_set()")
  assert_has(ir, "call i32 @map__bump_map()")
  assert_has(ir, "call void @set__Node__update_height__Int")
  assert_has(ir, "call void @map__Node__update_height__Int_Int")
}
