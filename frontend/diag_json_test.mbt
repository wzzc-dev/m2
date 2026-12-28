///|
test "DIAG Json with True False variants" {
  let source =
    #|pub enum Json {
    #|  Null
    #|  True
    #|  False
    #|  Number(Double, repr~ : String?)
    #|  String(String)
    #|  Array(Array[Json])
    #|  Object(Map[String, Json])
    #|}
    #|
    #|pub fn make() -> Json { Null }
    #|pub fn is_true(j : Json) -> Bool {
    #|  match j {
    #|    True => true
    #|    _ => false
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "make")
}

///|
test "DIAG Json impl Eq" {
  let source =
    #|pub enum Json {
    #|  Null
    #|  True
    #|  False
    #|  Number(Double, repr~ : String?)
    #|  String(String)
    #|  Array(Array[Json])
    #|  Object(Map[String, Json])
    #|}
    #|
    #|pub impl Eq for Json with fn equal(a, b) {
    #|  match (a, b) {
    #|    (Null, Null) | (True, True) | (False, False) => true
    #|    (Number(a_num, ..), Number(b_num, ..)) => a_num == b_num
    #|    (String(a_str), String(b_str)) => a_str == b_str
    #|    (Array(a_arr), Array(b_arr)) => a_arr == b_arr
    #|    (Object(a_obj), Object(b_obj)) => a_obj == b_obj
    #|    _ => false
    #|  }
    #|}
    #|
    #|pub fn make() -> Json { Null }
  let ir = ir_of(source)
  assert_has(ir, "make")
}
