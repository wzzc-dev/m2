///|
/// Two imported packages each declare a package-local
/// `struct HashMap[K, V]` with a `HashMap::contains` `Type::method`
/// (core's `hashmap` / `immut/hashmap`). The `builtin_methods`
/// registry keyed them on bare `HashMap` and raised
/// `duplicate builtin method 'HashMap::contains'`; the key must
/// carry the declaration's package prefix
/// (`hashmap__HashMap::contains` vs `immut__hashmap__HashMap::
/// contains`), matching what `builtin_receiver_of` reports for a
/// value of each package's struct. `HashMap` is a builtin *type
/// name* (`extract_type` maps it to `TyMap`) but each package
/// declares it as an ordinary struct, so the dedicated-receiver
/// bare-key rule must not apply.
let hashmap_pkg : String =
  #|struct HashMap[K, V] {
  #|  mut size : Int32
  #|}
  #|
  #|pub fn[K, V] HashMap::contains(self : HashMap[K, V], key : K) -> Bool {
  #|  true
  #|}
  #|
  #|pub fn use_hashmap(m : HashMap[Int32, Int32], key : Int32) -> Bool {
  #|  HashMap::contains(m, key)
  #|}

let immut_hashmap_pkg : String =
  #|struct HashMap[K, V] {
  #|  mut size : Int32
  #|}
  #|
  #|pub fn[K, V] HashMap::contains(self : HashMap[K, V], key : K) -> Bool {
  #|  true
  #|}
  #|
  #|pub fn use_immut_hashmap(m : HashMap[Int32, Int32], key : Int32) -> Bool {
  #|  HashMap::contains(m, key)
  #|}

test "two imported HashMap::contains do not collide" {
  let source =
    #|import { "wzzc-dev/hashmap" @hashmap }
    #|import { "wzzc-dev/immut/hashmap" @immut }
    #|
    #|fn use_both() -> Bool {
    #|  @hashmap.use_hashmap(HashMap([(1, 2)]), 1) &&
    #|    @immut.use_immut_hashmap(HashMap([(1, 2)]), 1)
    #|}
  let ir = @frontend.compile_ir_with_imports(
    source,
    Map([
      ("wzzc-dev/hashmap", hashmap_pkg),
      ("wzzc-dev/immut/hashmap", immut_hashmap_pkg),
    ]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "define i1 @use_both")
  assert_has(ir, "call i1 @hashmap__use_hashmap")
  assert_has(ir, "call i1 @immut__use_immut_hashmap")
  assert_has(ir, "hashmap__HashMap__contains")
  assert_has(ir, "immut__HashMap__contains")
}
