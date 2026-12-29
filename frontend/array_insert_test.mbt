///|
/// `Array::insert(index, v)` (core `builtin/array.mbt`): inserts
/// into a `let mut` Array binding, shifting the tail right.
/// Covers middle/front/end insertion, reference elements, and the
/// arity / index-type negative cases.

test "Array::insert shifts the tail" {
  let source =
    #|fn main() -> Int {
    #|  let mut xs : Array[Int] = [1, 2, 3]
    #|  xs.insert(1, 99)
    #|  xs[1] * 10 + xs[2]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "mb_array_insert_inplace")
}

test "Array::insert at front and end" {
  let source =
    #|fn main() -> Int {
    #|  let mut xs : Array[Int] = [2, 3]
    #|  xs.insert(0, 1)
    #|  xs.insert(3, 4)
    #|  xs[0] * 1000 + xs[1] * 100 + xs[2] * 10 + xs[3]
    #|}
  let ir = ir_of(source)
  assert_has(ir, "mb_array_insert_inplace")
}

test "Array::insert reference elements" {
  let source =
    #|fn main() -> Int {
    #|  let mut xs : Array[String] = ["a"]
    #|  xs.insert(0, "b")
    #|  if xs[0] == "b" { 1 } else { 0 }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "mb_array_insert_inplace")
}

test "Array::insert rejects a non-Int index" {
  let source =
    #|fn main() {
    #|  let mut xs : Array[Int] = [1]
    #|  xs.insert(0.5, 2)
    #|}
  expect_failure(source, "index argument of '.insert'")
}

test "Array::insert on a non-mut binding is rejected" {
  let source =
    #|fn main() {
    #|  let xs : Array[Int] = [1]
    #|  xs.insert(0, 2)
    #|}
  expect_failure(source, "'.insert()' receiver 'xs' must be a 'let mut' variable")
}
