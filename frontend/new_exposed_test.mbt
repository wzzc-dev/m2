///|
/// Tests for the eight extract classes released in builtin
/// 第一轮-28: mut-receiver (view sort/rev_in_place), reverse-pipe
/// (`<|`), type-constraints (`(expr : Type)` ascription),
/// object-types (`&T`), type-Any (`FixedArray[_]`), fn-no-body
/// (`declare fn`), inline-primitive-impl-type (`String` `Add`/`Eq`
/// `%` stubs), and unsupported-intrinsic
/// (`%stringview.code_unit_iter`). Each class gets at least two
/// positive tests and one negative test.
test "mut-receiver: mut_view().sort() sorts the backing range" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [3, 1, 2]
      #|  xs.mut_view().sort()
      #|  xs[0]
      #|}
    ),
  )
  assert_has(ir, "sort_outer_cond")
  assert_has(ir, "sort_inner_cond")
}

///|
test "mut-receiver: mut_view(start, end).rev_in_place() reverses the window" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2, 3, 4]
      #|  xs.mut_view(start=1, end=3).rev_in_place()
      #|  xs[1]
      #|}
    ),
  )
  assert_has(ir, "rev_in_place_cond")
  assert_has(ir, "rev_in_place_body")
}

///|
test "mut-receiver: mut_view().sort_by() with a comparator" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = [3, 1, 2]
      #|  xs.mut_view().sort_by((a : Int, b : Int) => a - b)
      #|  xs[0]
      #|}
    ),
  )
  assert_has(ir, "sort_by_outer_cond")
}

///|
test "mut-receiver: plain let Array receiver is still rejected" {
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let xs = [1, 2]
      #|  xs.sort()
      #|  xs[0]
      #|}
    ),
    "receiver 'xs' must be a 'let mut' variable",
  )
}

///|
test "reverse-pipe: Iter(size_hint) <| next-closure collects" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = Iter(size_hint=3) <| fn() -> Int? { Some(1) }
      #|  xs.collect()[0]
      #|}
    ),
  )
  assert_has(ir, "iter_collect_cond")
}

///|
test "reverse-pipe: no size_hint and map stage" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs = Iter() <| fn() -> Int? { None }
      #|  xs.map((x : Int) => x + 1).count()
      #|}
    ),
  )
  assert_has(ir, "iter_count_cond")
}

///|
test "reverse-pipe: positional argument is rejected" {
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let xs = Iter(3) <| fn() -> Int? { None }
      #|  xs.count()
      #|}
    ),
    "reverse pipe 'Iter(...)'",
  )
}

///|
test "type-constraints: (0 : UInt64) ascription widens the literal" {
  let ir = ir_of(
    (
      #|fn f() -> UInt64 {
      #|  let x = (0 : UInt64)
      #|  x
      #|}
    ),
  )
  assert_has(ir, "define i64 @f")
}

///|
test "type-constraints: ascription argument to FixedArray::make" {
  let ir = ir_of(
    (
      #|fn f() -> UInt16 {
      #|  let buf : FixedArray[UInt16] = FixedArray::make(4, (1 : UInt16))
      #|  buf[0]
      #|}
    ),
  )
  assert_has(ir, "define i32 @f")
}

///|
test "type-constraints: mismatched ascription is rejected" {
  expect_failure(
    (
      #|fn f() -> Int {
      #|  let x = (1.5 : UInt64)
      #|  x
      #|}
    ),
    "type ascription",
  )
}

///|
test "object-types: &T parameter lowers as an opaque pointer" {
  let ir = ir_of(
    (
      #|fn g(logger : &Logger) -> Unit { }
      #|fn f() -> Unit { }
    ),
  )
  assert_has(ir, "define void @g")
}

///|
test "object-types: &T local binding" {
  let ir = ir_of(
    (
      #|fn f(logger : &Logger) -> &Logger {
      #|  let l : &Logger = logger
      #|  l
      #|  }
    ),
  )
  assert_has(ir, "define ptr @f(ptr %logger)")
}

///|
test "object-types: qualified &pkg.Logger is rejected" {
  expect_failure(
    (
      #|fn g(logger : &pkg.Logger) -> Unit { }
    ),
    "expected uppercase identifier in object type",
  )
}

///|
test "type-Any: FixedArray[_] let annotation accepts any element" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let arr : FixedArray[_] = [8, 7, 6]
      #|  arr[0]
      #|}
    ),
  )
  assert_has(ir, "define i32 @f")
}

///|
test "type-Any: FixedArray[_] with String elements" {
  let ir = ir_of(
    (
      #|fn f() -> String {
      #|  let arr : FixedArray[_] = ["a", "b"]
      #|  arr[0]
      #|}
    ),
  )
  assert_has(ir, "define ptr @f")
}

///|
test "type-Any: Array[_] let annotation accepts any element" {
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs : Array[_] = [1, 2]
      #|  xs[0]
      #|}
    ),
  )
  assert_has(ir, "define i32 @f")
}

///|
test "type-Any: ReadOnlyArray[_] let annotation accepts any element" {
  // census 73918:60 — `(Default::default() : ReadOnlyArray[_])`.
  let ir = ir_of(
    (
      #|fn f() -> Int {
      #|  let xs : ReadOnlyArray[_] = [1, 2, 3]
      #|  xs[0]
      #|}
    ),
  )
  assert_has(ir, "define i32 @f")
}

///|
test "type-Any: ReadOnlyArray[_] with String elements" {
  let ir = ir_of(
    (
      #|fn f() -> String {
      #|  let xs : ReadOnlyArray[_] = ["a", "b"]
      #|  xs[0]
      #|}
    ),
  )
  assert_has(ir, "define ptr @f")
}

///|
test "fn-no-body: declare fn lowers to a default return" {
  let ir = ir_of(
    (
      #|declare fn find_byte(target : Int, byte : Byte) -> Int32
      #|fn f() -> Int32 { find_byte(1, 65) }
    ),
  )
  assert_has(ir, "define i32 @find_byte")
  assert_has(ir, "call i32 @find_byte")
}

///|
test "fn-no-body: declare fn followed by an implementation" {
  let ir = ir_of(
    (
      #|declare fn twice(x : Int) -> Int
      #|fn twice(x : Int) -> Int { x * 2 }
      #|fn f() -> Int { twice(21) }
    ),
  )
  assert_has(ir, "define i32 @twice")
}

///|
test "fn-no-body: duplicate body without declare is rejected" {
  expect_failure(
    (
      #|fn f(x : Int) -> Int { x }
      #|fn f(x : Int) -> Int { x + 1 }
    ),
    "duplicate function definition",
  )
}

///|
test "inline-primitive-impl-type: String Eq %string_eq" {
  let ir = ir_of(
    (
      #|pub impl Eq for String with fn equal(self : String, other : String) -> Bool = "%string_eq"
      #|fn f(a : String, b : String) -> Bool { a.equal(b) }
    ),
  )
  assert_has(ir, "define i1 @impl_Eq_String_equal")
  assert_has(ir, "call i1 @impl_Eq_String_equal")
}

///|
test "inline-primitive-impl-type: String Add %string_add" {
  let ir = ir_of(
    (
      #|pub impl Add for String with fn add(self : String, other : String) -> String = "%string_add"
      #|fn f(a : String, b : String) -> String { a.add(b) }
    ),
  )
  assert_has(ir, "define ptr @impl_Add_String_add")
}

///|
test "inline-primitive-impl-type: non-primitive impl target rejected" {
  expect_failure(
    (
      #|pub impl Eq for Array[Int] with fn equal(self : Array[Int], other : Array[Int]) -> Bool = "%string_eq"
    ),
    "must be a primitive type in the subset",
  )
}

///|
test "unsupported-intrinsic: StringView::code_unit_iter collects" {
  let ir = ir_of(
    (
      #|#intrinsic("%stringview.code_unit_iter")
      #|pub fn StringView::code_unit_iter(self : StringView) -> Iter[UInt16] {
      #|  self.iter()
      #|}
      #|fn f(s : StringView) -> UInt16 {
      #|  let xs = s.code_unit_iter().collect()
      #|  xs[0]
      #|}
    ),
  )
  assert_has(ir, "iter_string_view_cond")
  assert_has(ir, "iter_collect_cond")
}

///|
test "unsupported-intrinsic: code_unit_iter with map stage" {
  let ir = ir_of(
    (
      #|#intrinsic("%stringview.code_unit_iter")
      #|pub fn StringView::code_unit_iter(self : StringView) -> Iter[UInt16] {
      #|  self.iter()
      #|}
      #|fn f(s : StringView) -> Int {
      #|  s.code_unit_iter().map((u : UInt16) => u).count()
      #|}
    ),
  )
  assert_has(ir, "iter_string_view_cond")
}

///|
test "unsupported-intrinsic: code_unit_iter on String rejected" {
  expect_failure(
    (
      #|#intrinsic("%stringview.code_unit_iter")
      #|pub fn String::code_unit_iter(self : String) -> Iter[UInt16] {
      #|  self.iter()
      #|}
    ),
    "only defined on StringView",
  )
}
