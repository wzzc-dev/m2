///|
test "struct fields with String and Array heap values lower and drop" {
  let source =
    #|struct Holder {
    #|  mut label : String
    #|  mut tags : Array[String]
    #|  count : Int
    #|}
    #|fn holder_label_len() -> Int {
    #|  let h = Holder::{ label: "abcd", tags: ["x", "yz"], count: 3 }
    #|  h.label.length()
    #|}
    #|fn holder_replace_label() -> Int {
    #|  let mut h = Holder::{ label: "ab", tags: ["x"], count: 1 }
    #|  h.label = "abcdef"
    #|  h.label.length() + h.count
    #|}
    #|fn holder_tags_len() -> Int {
    #|  let h = Holder::{ label: "a", tags: ["xx", "yyy"], count: 0 }
    #|  h.tags.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @holder_label_len()")
  assert_has(ir, "define i32 @holder_replace_label()")
  assert_has(ir, "define void @mb_drop_Holder(ptr %p)")
  assert_has(ir, "call void @mb_drop_Holder(ptr")
  let riscv = riscv_of(source)
  assert_has(riscv, ".global mb_drop_Holder")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _mb_drop_Holder")
}

///|
test "enum variant payloads with String and struct values" {
  let source =
    #|struct Inner {
    #|  x : Int
    #|}
    #|enum Msg {
    #|  Text(String)
    #|  Named(Inner, Int)
    #|  Empty
    #|}
    #|fn msg_text_len(m : Msg) -> Int {
    #|  match m {
    #|    Text(s) => s.length()
    #|    Named(inner, n) => inner.x + n
    #|    Empty => 0
    #|  }
    #|}
    #|fn msg_text() -> Int {
    #|  msg_text_len(Msg::Text("hello"))
    #|}
    #|fn msg_named() -> Int {
    #|  msg_text_len(Named(Inner::{ x: 10 }, 5))
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @msg_text()")
  assert_has(ir, "define i32 @msg_named()")
  assert_has(ir, "define void @mb_drop_Msg(ptr %p)")
  assert_has(ir, "define void @mb_drop_Inner(ptr %p)")
  assert_has(ir, "call void @mb_drop_Msg(ptr")
}

///|
test "nested struct field assignment drops the old heap value" {
  let source =
    #|struct Box {
    #|  mut inner : String
    #|}
    #|fn box_replace() -> Int {
    #|  let mut b = Box::{ inner: "a" }
    #|  b.inner = "abcd"
    #|  b.inner.length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @box_replace()")
  assert_has(ir, "call void @mb_decref(ptr")
  assert_has(ir, "call void @mb_drop_Box(ptr")
}

///|
test "unknown nested field types are rejected" {
  expect_failure(
    "struct Holder { label : Missing }\nfn f() -> Int { 0 }",
    "unknown type 'Missing'",
  )
  expect_failure(
    "enum E { A(Missing) }",
    "unknown type 'Missing'",
  )
}
