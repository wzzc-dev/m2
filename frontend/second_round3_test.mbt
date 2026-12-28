///|
/// Second-round-3 blockers: the `Iter2` type-level release (tuple
/// struct declaration accepted, `Iter2[X, Y]` degrades to an `Iter`
/// of pairs) and the inference / view-bridging small classes from
/// the second-round census: `expected`-type leakage into `if`
/// conditions, assignments, method receivers, `if` branches and
/// `unsafe_get` indices; `Bool::to_int`; `FixedArray::unsafe_get`;
/// `String::unsafe_get`; `StringView`/`BytesView` `start_offset`;
/// `Bytes`/`BytesView` slices; `BytesView == BytesView`;
/// container `==` across the headed/view families; `String` ->
/// `StringView` coercion; `FixedArray::make` in statement position;
/// `FixedArray` index writes through any binding.
test "iter2: tuple-struct declaration is accepted and Iter2 degrades to Iter of pairs" {
  let source =
    #|pub(all) struct Iter2[X, Y](Iter[(X, Y)])
    #|fn pairs(xs : Array[Int]) -> Int {
    #|  xs.iter2().collect().length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @pairs")
  assert_not_has(ir, "@Iter2")
}

///|
test "iter2: Iter2 with wrong arity is rejected" {
  expect_failure(
    (
      #|fn bad(xs : Iter2[Int]) -> Int { 0 }
    ),
    "Iter2",
  )
}

///|
test "iter2: non-Iter2 tuple struct is accepted as a positional struct" {
  // #496: positional struct declarations are extracted as structs
  // with fields named "0", "1", ...; only builtin/#valtype
  // spellings keep their dedicated handling.
  let source =
    #|struct Pair(Int, Int)
    #|fn bad(p : Pair) -> Int { p.0 + p.1 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @bad")
}

///|
test "bool to_int: Bool::to_int widens to Int 0/1" {
  let ir = ir_of(
    (
      #|fn score(ok : Bool) -> Int { ok.to_int() }
    ),
  )
  assert_has(ir, "zext i1")
}

///|
test "bool to_int: to_int on a Double is accepted" {
  // `Double::to_int` is a saturating builtin conversion
  // (`%f64_to_i32_saturate`).
  let ir = ir_of(
    (
      #|fn good(x : Double) -> Int { x.to_int() }
    ),
  )
  assert_has(ir, "define i32 @good")
}

///|
test "bool to_int: to_int16 on a Double is rejected" {
  expect_failure(
    (
      #|fn bad(x : Double) -> Int16 { x.to_int16() }
    ),
    "method call '.to_int16()' on a non-struct/non-enum value of type Double",
  )
}

///|
test "expected leak: if condition literal keeps Int type in a Double context" {
  let ir = ir_of(
    (
      #|fn scalbn(x : Double, exp : Int32) -> Double {
      #|  let mut n = exp
      #|  if n > 1023 {
      #|    n -= 1023
      #|  }
      #|  x * 2.0
      #|}
    ),
  )
  assert_has(ir, "icmp sgt i32")
}

///|
test "expected leak: augmented assignment RHS keeps the target type" {
  let ir = ir_of(
    (
      #|fn adjust(exp : Int32) -> Int32 {
      #|  let mut n = exp
      #|  if n < -1022 {
      #|    n += 1022 - 53
      #|  }
      #|  n
      #|}
    ),
  )
  assert_has(ir, "add i32")
}

///|
test "expected leak: method receiver literal keeps Int type" {
  let ir = ir_of(
    (
      #|fn bits(n : Int) -> Int {
      #|  0x3ff + n
      #|}
    ),
  )
  assert_has(ir, "add i32")
}

///|
test "expected leak: return None infers from the declared return type" {
  let ir = ir_of(
    (
      #|fn first(xs : Array[Int]) -> Int? {
      #|  if xs.length() == 0 {
      #|    return None
      #|  }
      #|  Some(xs[0])
      #|}
    ),
  )
  assert_has(ir, "define ptr @first")
}

///|
test "expected leak: if branches do not inherit the outer expected type" {
  let ir = ir_of(
    (
      #|fn clamp(index : Int, count : Int) -> Int {
      #|  if index < count {
      #|    index
      #|  } else {
      #|    0
      #|  }
      #|}
    ),
  )
  assert_has(ir, "define i32 @clamp")
}

///|
test "fixedarray unsafe_get: FixedArray::unsafe_get lowers to a direct payload load" {
  let ir = ir_of(
    (
      #|fn at(xs : FixedArray[UInt16], i : Int) -> UInt16 {
      #|  xs.unsafe_get(i)
      #|}
    ),
  )
  assert_has(ir, "define i32 @at")
  assert_has(ir, "load i32")
}

///|
test "fixedarray unsafe_get: unsafe_get on an Int is rejected" {
  expect_failure(
    (
      #|fn bad(n : Int, i : Int) -> Int { n.unsafe_get(i) }
    ),
    "unsafe_get",
  )
}

///|
test "string unsafe_get: String::unsafe_get reads an absolute code unit" {
  let ir = ir_of(
    (
      #|fn unit(s : String, i : Int) -> UInt16 {
      #|  s.unsafe_get(i)
      #|}
    ),
  )
  assert_has(ir, "define i32 @unit")
}

///|
test "bytes unsafe_get: Bytes::unsafe_get reads an absolute byte" {
  let source =
    #|fn byte(b : Bytes, i : Int) -> Byte {
    #|  b.unsafe_get(i)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @byte")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "stringview start_offset: StringView::start_offset loads field 1" {
  let ir = ir_of(
    (
      #|fn off(v : StringView) -> Int {
      #|  v.start_offset()
      #|}
    ),
  )
  assert_has(ir, "define i32 @off")
}

///|
test "bytesview start_offset: BytesView::start_offset loads field 1" {
  let ir = ir_of(
    (
      #|fn off(v : BytesView) -> Int {
      #|  v.start_offset()
      #|}
    ),
  )
  assert_has(ir, "define i32 @off")
}

///|
test "bytes slice: Bytes[:] produces a BytesView" {
  let ir = ir_of(
    (
      #|fn view(bs : Bytes) -> BytesView {
      #|  bs[:]
      #|}
    ),
  )
  assert_has(ir, "define ptr @view")
  assert_has(ir, "mb_regular_make_raw")
}

///|
test "bytes slice: BytesView[1:2] rebases onto the backing bytes" {
  let ir = ir_of(
    (
      #|fn sub(v : BytesView) -> BytesView {
      #|  v[1:2]
      #|}
    ),
  )
  assert_has(ir, "moonbit_incref")
}

///|
test "bytesview eq: BytesView == BytesView compares window contents" {
  let ir = ir_of(
    (
      #|fn same(a : BytesView, b : BytesView) -> Bool {
      #|  a == b
      #|}
    ),
  )
  assert_has(ir, "mb_bytes_range_equal")
}

///|
test "container eq: FixedArray[Int] == Array[Int] compares element-wise" {
  let ir = ir_of(
    (
      #|fn same(a : FixedArray[Int], b : Array[Int]) -> Bool {
      #|  a == b
      #|}
    ),
  )
  assert_has(ir, "define i1 @same")
}

///|
test "container eq: mismatched element types are rejected" {
  expect_failure(
    (
      #|fn bad(a : FixedArray[Int], b : Array[String]) -> Bool { a == b }
    ),
    "same element type",
  )
}

///|
test "string to StringView: String coerces to StringView in expected position" {
  let ir = ir_of(
    (
      #|fn view(s : String) -> StringView {
      #|  s
      #|}
    ),
  )
  assert_has(ir, "define ptr @view")
  assert_has(ir, "mb_regular_make_raw")
}

///|
test "string to StringView: String in an Array expected position is rejected" {
  expect_failure(
    (
      #|fn bad(s : String) -> Array[Int] { s }
    ),
    "expected",
  )
}

///|
test "fixedarray make: statement-position FixedArray::make infers from init" {
  let ir = ir_of(
    (
      #|fn make() -> FixedArray[Int] {
      #|  let arr = FixedArray::make(10, 0)
      #|  arr
      #|}
    ),
  )
  assert_has(ir, "define ptr @make")
}

///|
test "fixedarray index set: writes through a let binding" {
  let ir = ir_of(
    (
      #|fn set() -> FixedArray[Int] {
      #|  let arr = FixedArray::make(3, 0)
      #|  arr[1] = 7
      #|  arr
      #|}
    ),
  )
  assert_has(ir, "define ptr @set")
}

///|
test "fixedarray index set: non-variable receiver is rejected" {
  expect_failure(
    (
      #|fn bad(xs : Array[FixedArray[Int]]) -> Unit {
      #|  xs[0][1] = 7
      #|}
    ),
    "FixedArray receiver must be a variable",
  )
}
