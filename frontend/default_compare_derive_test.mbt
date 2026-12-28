///|
test "#derive(Default) builds a struct from field defaults" {
  let source =
    #|pub(open) trait Default {
    #|  fn default() -> Self
    #|}
    #|pub impl Default for Int32 with fn default() { 0 }
    #|pub impl Default for Array[Int32] with fn default() { [] }
    #|#derive(Default)
    #|pub struct MX {
    #|  mm_num : Array[Int32]
    #|  n : Int32
    #|}
    #|pub fn make_mx() -> MX {
    #|  Default::default()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Default_MX_default")
  assert_has(ir, "call ptr @impl_Default_Array_default")
}

///|
test "#derive(Compare) compares struct fields left to right" {
  let source =
    #|pub(open) trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|pub(open) trait Compare: Eq {
    #|  fn compare(Self, Self) -> Int32
    #|}
    #|pub impl Compare for Int32 with fn compare(self, other) {
    #|  if self < other { -1 } else if self > other { 1 } else { 0 }
    #|}
    #|#derive(Compare)
    #|pub struct Key {
    #|  a : Int32
    #|  b : Int32
    #|}
    #|pub fn cmp_key(x : Key, y : Key) -> Int32 {
    #|  Compare::compare(x, y)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Compare_Key_compare")
  assert_has(ir, "call i32 @impl_Compare_Int32_compare")
}

///|
test "#derive(Default) dispatches through a dot call on the receiver" {
  let source =
    #|pub(open) trait Default {
    #|  fn default() -> Self
    #|}
    #|pub impl Default for Array[Int32] with fn default() { [] }
    #|pub impl Default for Int32 with fn default() { 0 }
    #|#derive(Default)
    #|pub struct MX {
    #|  mm_num : Array[Int32]
    #|  n : Int32
    #|}
    #|pub fn make_mx_via_dot(x : MX) -> MX {
    #|  x.default()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @impl_Default_MX_default()")
}
