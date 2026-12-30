///|
test "if with literal branches widens to the enclosing return type" {
  // core `Bool::to_int64` / `to_uint64` / `to_uint16` bodies are
  // plain `if self { 1 } else { 0 }` literals; the then-branch
  // checked unhinted stays `Int` and the else-branch follows it,
  // so the result must be re-checked under the return type.
  let source =
    #|pub fn Bool::to_int64(self : Bool) -> Int64 {
    #|  if self { 1 } else { 0 }
    #|}
    #|pub fn Bool::to_uint64(self : Bool) -> UInt64 {
    #|  if self { 1 } else { 0 }
    #|}
    #|pub fn Bool::to_uint16(self : Bool) -> UInt16 {
    #|  if self { 1 } else { 0 }
    #|}
    #|fn to_float(flag : Bool) -> Float {
    #|  if flag { 1 } else { 0 }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i64 @Bool__to_int64(i1 %self)")
  assert_has(ir, "define i64 @Bool__to_uint64(i1 %self)")
  assert_has(ir, "define i32 @Bool__to_uint16(i1 %self)")
  assert_has(ir, "define float @to_float(i1 %flag)")
}

///|
test "if literal branches keep their natural type without a wider expectation" {
  let source =
    #|fn pick(flag : Bool) -> Int {
    #|  if flag { 1 } else { 0 }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @pick(i1 %flag)")
}
