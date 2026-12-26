///|
/// Synthesized builtin `Hasher` (core `builtin/hasher.mbt`, xxHash32):
/// the constructor and `combine_*` / `finalize` methods dispatch
/// through the synthesized declarations when the program never
/// declares its own `Hasher`.
test "Hasher constructor and combine_int/finalize compile" {
  let source =
    #|fn hash_it(x : Int32) -> Int32 {
    #|  let mut h = Hasher()
    #|  h.combine_int(x)
    #|  h.finalize()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @hash_it")
  assert_has(ir, "Hasher__Hasher")
  assert_has(ir, "Hasher__combine_int")
  assert_has(ir, "Hasher__finalize")
}

///|
test "Hasher combine family compiles" {
  let source =
    #|fn hash_all() -> Int32 {
    #|  let mut h = Hasher(seed=7)
    #|  h.combine_uint(3U)
    #|  h.combine_int64(5L)
    #|  h.combine_uint64(6UL)
    #|  h.combine_bool(true)
    #|  h.combine_unit()
    #|  h.combine_byte(b'a')
    #|  h.combine_bytes(b"hello")
    #|  h.combine_string("hello")
    #|  h.combine_char('A')
    #|  h.combine_double(1.5)
    #|  h.finalize()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @hash_all")
  assert_has(ir, "Hasher__combine_uint")
  assert_has(ir, "Hasher__combine_int64")
  assert_has(ir, "Hasher__combine_uint64")
  assert_has(ir, "Hasher__combine_bool")
  assert_has(ir, "Hasher__combine_unit")
  assert_has(ir, "Hasher__combine_byte")
  assert_has(ir, "Hasher__combine_bytes")
  assert_has(ir, "Hasher__combine_string")
  assert_has(ir, "Hasher__combine_char")
  assert_has(ir, "Hasher__combine_double")
}
