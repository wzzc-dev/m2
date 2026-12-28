///|
/// `impl Eq for Bytes with fn equal(...) = "%bytes.equal"` is an
/// inline-primitive impl on a builtin heap type (like `String`):
/// it desugars to `SPrim("%bytes.equal")` and lowers through
/// `mb_bytes_equal`.
test "Bytes Eq inline primitive desugars to %bytes.equal" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|pub impl Eq for Bytes with fn equal(self : Bytes, other : Bytes) -> Bool =
    #|  "%bytes.equal"
    #|fn same(a : Bytes, b : Bytes) -> Bool {
    #|  a.equal(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_Bytes_equal(ptr %self, ptr %other)")
  assert_has(ir, "define i1 @same(ptr %a, ptr %b)")
  assert_has(ir, "call i1 @mb_bytes_equal(")
}
