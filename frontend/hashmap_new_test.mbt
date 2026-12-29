///|
/// `HashMap::new` / `HashSet::new` are associated functions whose
/// first parameter is data (`capacity~ : Int32`), not the receiver:
/// the receiver check accepts them when the return type is the
/// receiver container. The declaration lives in an imported
/// package, so the call resolves through the import index.

///|
test "HashMap::new associated function extracts and checks" {
  let dep_src =
    #|pub fn[K, V] HashMap::new(capacity~ : Int32 = 8) -> HashMap[K, V] {
    #|  HashMap([])
    #|}
  let main =
    #|import { "moonbitlang/core/hashmap" @hashmap }
    #|fn make() -> HashMap[Int, Int] {
    #|  @hashmap.HashMap::new(capacity=4)
    #|}
  let ir = @frontend.compile_ir_with_imports(
    main,
    Map([("moonbitlang/core/hashmap", dep_src)]),
  ).to_string()
  assert_has(ir, "define ptr @hashmap__HashMap__new__Int_Int(i32 %capacity)")
}

///|
test "HashSet::new associated function extracts and checks" {
  let dep_src =
    #|pub fn[T] HashSet::new(capacity~ : Int32 = 8) -> HashSet[T] {
    #|  HashSet([])
    #|}
  let main =
    #|import { "moonbitlang/core/hashset" @hashset }
    #|fn make() -> HashSet[Int] {
    #|  @hashset.HashSet::new(capacity=4)
    #|}
  let ir = @frontend.compile_ir_with_imports(
    main,
    Map([("moonbitlang/core/hashset", dep_src)]),
  ).to_string()
  assert_has(ir, "define ptr @hashset__HashSet__new__Int(i32 %capacity)")
}
