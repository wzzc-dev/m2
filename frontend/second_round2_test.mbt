///|
/// Second-round-2 blockers: opaque builtin impl self types
/// (`impl Show for SourceLoc`, `impl Show for Error`,
/// `impl Eq for V128`) and the `method-on-primitive` intrinsic
/// spellings whose `Type::method` declaration lives in another
/// file (`Double::abs`, `Double::reinterpret_as_uint64`,
/// `Int32::clz`, `UInt32::reinterpret_as_int`, ...). The
/// primitive-method table lowers these directly as `TEPrim`,
/// reusing the existing `check_prim` / lowering arms; `String`
/// `.char_length()` stays out of scope (a surrogate-pair loop,
/// not an intrinsic).
test "opaque impl: impl Show for SourceLoc keeps the opaque TySourceLoc layout" {
  let source =
    #|trait Show {
    #|  fn to_string(Self) -> String
    #|}
    #|impl Show for SourceLoc with fn to_string(self) {
    #|  "<loc>"
    #|}
    #|fn show_loc(loc : SourceLoc) -> String { loc.to_string() }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Show_SourceLoc_to_string(ptr %self)")
  assert_has(ir, "call ptr @impl_Show_SourceLoc_to_string(ptr %loc)")
}

///|
test "opaque impl: impl Show for Error resolves through TyError" {
  let source =
    #|trait Show {
    #|  fn to_string(Self) -> String
    #|}
    #|impl Show for Error with fn to_string(self) {
    #|  "error"
    #|}
    #|fn show_err(e : Error) -> String { e.to_string() }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Show_Error_to_string(ptr %self)")
  assert_has(ir, "call ptr @impl_Show_Error_to_string(ptr %e)")
}

///|
test "opaque impl: impl Eq for V128 resolves through TyV128" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|impl Eq for V128 with fn equal(self : V128, that : V128) -> Bool {
    #|  true
    #|}
    #|fn same(a : V128, b : V128) -> Bool { a.equal(b) }
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_V128_equal(ptr %self, ptr %that)")
  assert_has(ir, "call i1 @impl_Eq_V128_equal(ptr %a, ptr %b)")
}

///|
test "opaque impl: undeclared opaque self type is still rejected" {
  let source =
    #|trait Show {
    #|  fn to_string(Self) -> String
    #|}
    #|impl Show for Mystery with fn to_string(self) {
    #|  "?"
    #|}
  expect_failure(
    source, "impl self type 'Mystery' is not a declared struct or enum",
  )
}

///|
test "primitive method: Double::abs clears the sign bit" {
  let ir = ir_of(
    (
      #|fn abs_of(x : Double) -> Double { x.abs() }
    ),
  )
  assert_has(ir, "and i64 %0, 9223372036854775807")
}

///|
test "primitive method: Double::reinterpret_as_uint64 lowers to a bitcast" {
  let source =
    #|fn bits(x : Double) -> UInt64 { x.reinterpret_as_uint64() }
  let ir = ir_of(source)
  assert_has(ir, "bitcast double %x to i64")
}

///|
test "primitive method: Int64 literal receiver keeps Int64 under a Double annotation" {
  // `let x : Double = 0x...L.reinterpret_as_double()`: the
  // annotation must not retype the `L` literal into a Double
  // before the reinterpret.
  let source =
    #|let max_value : Double = 0x7FEFFFFFFFFFFFFFL.reinterpret_as_double()
    #|fn get_max() -> Double { max_value }
  let ir = ir_of(source)
  // The reinterpreted constant folds to the Double bit pattern.
  assert_has(ir, "store double 0x7FEFFFFFFFFFFFFF")
}

///|
test "primitive method: UInt64::reinterpret_as_double and Int64::reinterpret_as_double" {
  let ir = ir_of(
    (
      #|fn from_u64(x : UInt64) -> Double { x.reinterpret_as_double() }
    ),
  )
  assert_has(ir, "bitcast i64 %x to double")
  let ir2 = ir_of(
    (
      #|fn from_i64(x : Int64) -> Double { x.reinterpret_as_double() }
    ),
  )
  assert_has(ir2, "bitcast i64 %x to double")
}

///|
test "primitive method: Double::is_nan emits a single fcmp une" {
  let source =
    #|fn is_nan_of(x : Double) -> Bool { x.is_nan() }
  let ir = ir_of(source)
  assert_has(ir, "fcmp une double %x, %x")
}

///|
test "primitive method: Int32::clz lowers through mb_clz32" {
  let source =
    #|fn clz_of(x : Int32) -> Int { x.clz() }
  let ir = ir_of(source)
  assert_has(ir, "call i32 @mb_clz32(i32 %x)")
}

///|
test "primitive method: Int32::to_int64 widens" {
  let source =
    #|fn widen(x : Int) -> Int64 { x.to_int64() }
  let ir = ir_of(source)
  assert_has(ir, "sext i32 %x to i64")
}

///|
test "primitive method: UInt32::reinterpret_as_int reinterprets bits" {
  let source =
    #|fn as_int(x : UInt32) -> Int { x.reinterpret_as_int() }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @as_int(i32 %x)")
}

///|
test "primitive method: UInt32::land bitands two operands" {
  let source =
    #|fn both(a : UInt32, b : UInt32) -> UInt32 { a.land(b) }
  let ir = ir_of(source)
  assert_has(ir, "and i32 %a, %b")
}

///|
test "primitive method: StringView::str and BytesView::bytes lower through the view arms" {
  let ir = ir_of(
    (
      #|fn as_string(v : StringView) -> String { v.str() }
    ),
  )
  assert_has(ir, "define ptr @as_string(ptr %v)")
  let ir2 = ir_of(
    (
      #|fn as_bytes(v : BytesView) -> Bytes { v.bytes() }
    ),
  )
  assert_has(ir2, "define ptr @as_bytes(ptr %v)")
}

///|
test "primitive method: unknown method on a primitive keeps the method-call error" {
  expect_failure(
    (
      #|fn bad(x : Double) -> Double { x.no_such_method() }
    ),
    "method call '.no_such_method()' on a non-struct/non-enum value of type Double",
  )
}

///|
test "primitive method: wrong arity on a table entry is rejected" {
  expect_failure(
    (
      #|fn bad(a : UInt32, b : UInt32) -> UInt32 { a.land(b, b) }
    ),
    "method call '.land()' on a UInt value expects 1 argument(s), got 2",
  )
}

///|
test "primitive method: wrong argument type on a table entry is rejected" {
  expect_failure(
    (
      #|fn bad(a : UInt32, b : Int64) -> UInt32 { a.land(b) }
    ),
    "argument 1 of method 'land'",
  )
}

///|
test "primitive method: Int32::clz on a Double receiver is rejected" {
  expect_failure(
    (
      #|fn bad(x : Double) -> Int { x.clz() }
    ),
    "method call '.clz()' on a non-struct/non-enum value of type Double",
  )
}

///|
test "primitive method: BytesView::start and Int64::reinterpret_as_uint64" {
  let ir = ir_of(
    (
      #|fn start_of(v : BytesView) -> Int { v.start() }
    ),
  )
  assert_has(ir, "define i32 @start_of(ptr %v)")
  let ir2 = ir_of(
    (
      #|fn as_u64(x : Int64) -> UInt64 { x.reinterpret_as_uint64() }
    ),
  )
  assert_has(ir2, "define i64 @as_u64(i64 %x)")
}
