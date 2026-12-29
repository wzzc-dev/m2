///|
/// census 53266: `priv enum H { A(Char) }` in `char_test.mbt` —
/// the variant-argument gate only accepted `TyInt`/`TyBool` and a
/// few heap shapes, rejecting every other scalar payload (Char,
/// the int families, Float/Double, Bytes). Scalars are inline
/// words in lowering, so they are payload-safe like `TyInt`.
test "enum variant with Char payload compiles" {
  let source =
    #|enum H {
    #|  A(Char)
    #|}
    #|fn f(h : H) -> Int {
    #|  match h {
    #|    A(c) => c.to_int()
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @f(ptr %h)")
}

///|
test "enum variants with int and float payloads compile" {
  let source =
    #|enum E {
    #|  I(Int64)
    #|  U(UInt32)
    #|  F(Float)
    #|  D(Double)
    #|  B(Bytes)
    #|}
    #|fn f(e : E) -> Int {
    #|  match e {
    #|    I(v) => if v > 0 { 1 } else { 0 }
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @f(ptr %e)")
}
