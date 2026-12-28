///|
test "hasher: synthesized Hasher combines and finalizes" {
  let ir = ir_of(
    (
      #|pub fn use_it() -> Int {
      #|  let h = Hasher(seed=0)
      #|  h.combine_int(42)
      #|  h.finalize()
      #|}
    ),
  )
  assert_has(ir, "define ptr @Hasher__Hasher(i32 %seed)")
  assert_has(ir, "define void @Hasher__combine_int(ptr %self, i32 %value)")
  assert_has(ir, "call void @Hasher__combine_int(ptr %4, i32 42)")
}

///|
test "hasher: combine_int64 splits the value into two consume4 steps" {
  let ir = ir_of(
    (
      #|pub fn use_it() -> Int {
      #|  let h = Hasher()
      #|  h.combine_int64(42L)
      #|  h.finalize()
      #|}
    ),
  )
  assert_has(ir, "define void @Hasher__combine_int64(ptr %self, i64 %value)")
  assert_has(ir, "define void @Hasher__consume4(ptr %self, i32 %input)")
}
