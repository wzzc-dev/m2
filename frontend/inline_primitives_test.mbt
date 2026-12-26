///|
/// Inline `= "%name"` primitive stubs (the family table in
/// `extract_inline_prim_fun` / `extract_inline_prim_impl` and
/// `check_prim` / `lower_prim`): synthesized `SPrim` bodies lower
/// through the same helpers as the source-level constructs they
/// model. These tests assert the IR/assembly shapes for one
/// representative of each family, plus the precise rejection of
/// unknown names.
test "inline primitive %identity keeps the argument value" {
  let source =
    #|fn[T] identity(x : T) -> T = "%identity"
    #|fn use_identity(x : Int) -> Int {
    #|  identity(x)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @identity__Int(i32 %x)")
  // Identity is a plain return of the argument register.
  assert_has(ir, "ret i32 %x")
}

///|
test "inline primitive %i32_add lowers to an add" {
  let source =
    #|fn add_int(a : Int32, b : Int32) -> Int32 = "%i32_add"
    #|fn use_add(a : Int, b : Int) -> Int {
    #|  add_int(a, b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @add_int(i32 %a, i32 %b)")
  assert_has(ir, "%0 = add i32 %a, %b")
}

///|
test "inline primitive %i32_shl masks the shift amount" {
  let source =
    #|fn shl_int(a : Int32, n : Int32) -> Int32 = "%i32_shl"
    #|fn use_shl(a : Int, n : Int) -> Int {
    #|  shl_int(a, n)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @shl_int(i32 %a, i32 %n)")
  assert_has(ir, "and i32 %n, 31")
  assert_has(ir, "shl i32 %a,")
}

///|
test "inline primitive %i32.lt lowers to a signed icmp" {
  let source =
    #|fn lt_int(a : Int32, b : Int32) -> Bool = "%i32.lt"
    #|fn use_lt(a : Int, b : Int) -> Bool {
    #|  lt_int(a, b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @lt_int(i32 %a, i32 %b)")
  assert_has(ir, "icmp slt i32 %a, %b")
}

///|
test "inline primitive %f64_add lowers to an fadd" {
  let source =
    #|fn add_double(a : Double, b : Double) -> Double = "%f64_add"
    #|fn use_add(a : Double, b : Double) -> Double {
    #|  add_double(a, b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define double @add_double(double %a, double %b)")
  assert_has(ir, "fadd double %a, %b")
}

///|
test "inline primitive %i32_to_f64 lowers to sitofp" {
  let source =
    #|fn to_double(x : Int32) -> Double = "%i32_to_f64"
    #|fn use_to_double(x : Int) -> Double {
    #|  to_double(x)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define double @to_double(i32 %x)")
  assert_has(ir, "sitofp i32 %x to double")
}

///|
test "inline primitive %bytes_length reads the header meta" {
  let source =
    #|fn bytes_len(b : Bytes) -> Int32 = "%bytes_length"
    #|fn use_len(b : Bytes) -> Int {
    #|  bytes_len(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @bytes_len(ptr %b)")
  // The header meta is 8 bytes before the payload; the load goes
  // through the same two-step GEP as `TELength`.
  assert_has(ir, "getelementptr")
  assert_has(ir, "load i32,")
}

///|
test "inline primitive %bytes_get loads an i8 and zero-extends" {
  let source =
    #|fn bytes_get(b : Bytes, i : Int32) -> Byte = "%bytes_get"
    #|fn use_get(b : Bytes, i : Int) -> Byte {
    #|  bytes_get(b, i)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @bytes_get(ptr %b, i32 %i)")
  assert_has(ir, "load i8,")
  assert_has(ir, "zext i8")
}

///|
test "inline primitive %fixedarray.set stores through the payload" {
  let source =
    #|fn set_int(xs : FixedArray[Int32], i : Int32, v : Int32) -> Unit =
    #|  "%fixedarray.set"
    #|fn use_set(xs : FixedArray[Int], i : Int, v : Int) -> Unit {
    #|  set_int(xs, i, v)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @set_int(ptr %xs, i32 %i, i32 %v)")
  assert_has(ir, "store i32 %v,")
}

///|
test "inline primitive %println formats and calls mb_println_string" {
  let source =
    #|fn println_mono(s : String) -> Unit = "%println"
    #|fn use_println(s : String) -> Unit {
    #|  println_mono(s)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @println_mono(ptr %s)")
  assert_has(ir, "call void @mb_println_string(ptr")
}

///|
test "inline primitive impl Add for Int32 synthesizes an add body" {
  let source =
    #|trait Add {
    #|  fn add(self : Self, other : Self) -> Self
    #|}
    #|impl Add for Int32 with fn add(self, other) = "%i32_add"
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Add_Int32_add(i32 %self, i32 %other)")
  assert_has(ir, "%0 = add i32 %self, %other")
}

///|
test "inline primitive %f64.to_u64 uses the mb_f64_to_u64 runtime helper" {
  // The riscv64 backend has no `FPToUI(64,64)` cast.
  let source =
    #|fn to_u64(x : Double) -> UInt64 = "%f64.to_u64"
    #|fn use_to_u64(x : Double) -> UInt64 {
    #|  to_u64(x)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i64 @to_u64(double %x)")
  assert_has(ir, "call i64 @mb_f64_to_u64(double %x)")
}

///|
test "inline primitive %refeq compares heap objects by pointer" {
  let source =
    #|fn same_string(a : String, b : String) -> Bool = "%refeq"
    #|fn use_same(a : String, b : String) -> Bool {
    #|  same_string(a, b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @same_string(ptr %a, ptr %b)")
  assert_has(ir, "icmp eq i64")
}

///|
test "inline primitive %refeq compares scalars by value" {
  let source =
    #|fn same_int(a : Int32, b : Int32) -> Bool = "%refeq"
    #|fn use_same(a : Int32, b : Int32) -> Bool {
    #|  same_int(a, b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @same_int(i32 %a, i32 %b)")
  assert_has(ir, "icmp eq i32 %a, %b")
}

///|
test "inline primitive %string.unsafe_from_uint16_fixedarray copies units" {
  let source =
    #|fn u16_to_string(buf : FixedArray[UInt16]) -> String =
    #|  "%string.unsafe_from_uint16_fixedarray"
    #|fn use_u16(buf : FixedArray[UInt16]) -> String {
    #|  u16_to_string(buf)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @u16_to_string(ptr %buf)")
  assert_has(ir, "call ptr @moonbit_make_string_raw(i32")
  // Two byte stores per unit (no `i16` store: `andi 65535` is
  // rejected by GAS).
  assert_has(ir, "store i8")
}

///|
test "inline primitive unknown name is rejected precisely" {
  let source =
    #|fn nope(x : Int32) -> Int32 = "%i32_nope"
  expect_failure(source, "unsupported inline primitive '%i32_nope'")
}

///|
test "inline primitive Type::method dispatches through the dot spelling" {
  // Core `UInt32::reinterpret_as_int(self : UInt32) -> Int32 =
  // "%u32.to_i32_reinterpret"`: the declaration registers for dot
  // calls like an ordinary `Type::method`, and the qualified
  // spelling routes to the same declaration.
  let source =
    #|pub fn UInt32::reinterpret_as_int(self : UInt32) -> Int32 =
    #|  "%u32.to_i32_reinterpret"
    #|fn via_dot(v : UInt32) -> Int {
    #|  v.reinterpret_as_int()
    #|}
    #|fn via_qualified(v : UInt32) -> Int {
    #|  UInt32::reinterpret_as_int(v)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @UInt32__reinterpret_as_int(i32 %self)")
  assert_has(ir, "call i32 @UInt32__reinterpret_as_int(i32 %v)")
}

///|
test "inline primitive Type::method dispatches through the dot spelling (Int64)" {
  // Core `UInt64::reinterpret_as_int64(self : UInt64) -> Int64 =
  // "%u64.to_i64_reinterpret"`.
  let source =
    #|pub fn UInt64::reinterpret_as_int64(self : UInt64) -> Int64 =
    #|  "%u64.to_i64_reinterpret"
    #|fn via_dot(v : UInt64) -> Int64 {
    #|  v.reinterpret_as_int64()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i64 @UInt64__reinterpret_as_int64(i64 %self)")
  assert_has(ir, "call i64 @UInt64__reinterpret_as_int64(i64 %v)")
}

///|
test "inline primitive associated Type::method takes the qualified spelling only" {
  // Core `UInt32::trunc_double(val : Double) -> UInt32 =
  // "%f64.to_u32"`: the first parameter is a data parameter, so a
  // dot call on a UInt32 value never binds to it.
  let source =
    #|pub fn UInt32::trunc_double(val : Double) -> UInt32 = "%f64.to_u32"
    #|fn via_qualified(x : Double) -> UInt32 {
    #|  UInt32::trunc_double(x)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @UInt32__trunc_double(double %val)")
  assert_has(ir, "call i32 @UInt32__trunc_double(double %x)")
  expect_failure(
    (
      #|pub fn UInt32::trunc_double(val : Double) -> UInt32 = "%f64.to_u32"
      #|fn bad(v : UInt32) -> UInt32 {
      #|  v.trunc_double(1.5)
      #|}
    ),
    "method call '.trunc_double()' on a non-struct/non-enum value of type UInt",
  )
}

///|
test "inline primitive %panic is never-returning and traps" {
  // Core `fn[T] panic() -> T = "%panic"`: instantiated per return
  // type, the body calls `moonbit_panic` and terminates the block
  // with a zero-value `ret` (unreachable).
  let source =
    #|fn[T] panic() -> T = "%panic"
    #|fn fail_int() -> Int { panic() }
    #|fn fail_string() -> String { panic() }
    #|fn branch(x : Bool) -> Int {
    #|  if x { panic() } else { 42 }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @panic__Int()")
  assert_has(ir, "define ptr @panic__String()")
  assert_has(ir, "call void @moonbit_panic()")
  assert_has(ir, "ret i32 0")
  assert_has(ir, "call i32 @panic__Int()")
  assert_has(ir, "define i32 @branch(i1 %x)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "inline primitive %panic in a Unit function binds T to Unit" {
  // The expected hint at the call site binds the return-only type
  // parameter, so a `Unit` function gets a `panic__Unit` instance
  // whose trap tail emits `ret void`.
  let source =
    #|fn[T] panic() -> T = "%panic"
    #|fn fail() {
    #|  panic()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @panic__Unit()")
  assert_has(ir, "call void @moonbit_panic()")
  assert_has(ir, "ret void")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "inline primitive %panic as a statement diverges the sequence" {
  let source =
    #|fn[T] panic() -> T = "%panic"
    #|fn fail() -> Int {
    #|  panic()
    #|  1
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call void @moonbit_panic()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "inline primitive %abort prints the message and traps" {
  // Core `fn[T] abort(msg : String) -> T = "%abort"`: the message is
  // printed to stderr via `mb_eprintln_string` (which decrefs it),
  // then the block terminates with a zero-value `ret`.
  let source =
    #|fn[T] abort(msg : String) -> T = "%abort"
    #|fn fail() -> Int { abort("boom") }
    #|fn fail_string() -> String { abort("bad") }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @abort__Int(ptr %msg)")
  assert_has(ir, "define ptr @abort__String(ptr %msg)")
  assert_has(ir, "call void @mb_eprintln_string(ptr")
  assert_has(ir, "call void @mb_abort()")
  assert_has(ir, "ret i32 0")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "inline primitive %abort rejects a non-String message" {
  expect_failure(
    (
      #|fn[T] abort(msg : String) -> T = "%abort"
      #|fn bad() -> Int { abort(42) }
    ),
    "argument 1 of call to 'abort': expected String, found Int",
  )
}

///|
test "inline primitive %unsafe_is_unique_ref borrows a variable without retaining" {
  // Core `fn[T] unsafe_is_unique_ref(value : T) -> Bool =
  // "%unsafe_is_unique_ref"`: a bare variable must be queried
  // without the incref a `TEVar` read would take, so the IR loads
  // the binding directly and never calls `moonbit_incref` for it.
  let source =
    #|fn[T] unsafe_is_unique_ref(value : T) -> Bool = "%unsafe_is_unique_ref"
    #|fn is_unique(xs : Array[Int]) -> Bool { unsafe_is_unique_ref(xs) }
    #|fn check(buf : FixedArray[Int]) -> Bool {
    #|  let mut copy = buf
    #|  unsafe_is_unique_ref(copy)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @unsafe_is_unique_ref__Array__Int(ptr %value)")
  assert_has(ir, "call i32 @moonbit_is_unique_ptr(ptr %value)")
  assert_not_has(ir, "call void @moonbit_incref(ptr %value)")
  assert_has(ir, "icmp ne i32")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "inline primitive %unsafe_is_unique_ref on a temporary queries then drops" {
  let source =
    #|fn[T] unsafe_is_unique_ref(value : T) -> Bool = "%unsafe_is_unique_ref"
    #|fn fresh() -> Bool {
    #|  let mut buf : FixedArray[Int] = FixedArray::make(2, 7)
    #|  unsafe_is_unique_ref(buf)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call i32 @moonbit_is_unique_ptr(ptr")
  assert_has(ir, "call void @moonbit_decref(ptr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "inline primitive %unsafe_is_unique_ref rejects scalars" {
  expect_failure(
    (
      #|fn[T] unsafe_is_unique_ref(value : T) -> Bool = "%unsafe_is_unique_ref"
      #|fn bad(x : Int) -> Bool { unsafe_is_unique_ref(x) }
    ),
    "inline primitive '%unsafe_is_unique_ref' expects a counted heap-object type, found Int",
  )
}

///|
test "inline primitive %error.to_string returns a placeholder String" {
  // Core `Error::to_string(self : Error) -> String =
  // "%error.to_string"`: `Error` is an opaque placeholder with no
  // readable payload, so the primitive returns a fixed `"Error"`
  // string. The signature, dot and qualified dispatch are the
  // acceptance target.
  let source =
    #|pub fn Error::to_string(self : Error) -> String = "%error.to_string"
    #|fn via_dot(e : Error) -> String { e.to_string() }
    #|fn via_qualified(e : Error) -> String { Error::to_string(e) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Error__to_string(ptr %self)")
  assert_has(ir, "call ptr @Error__to_string(ptr %e)")
  assert_has(ir, "call ptr @moonbit_make_string_raw(i32 5)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "inline primitive %error.to_string rejects a non-Error argument" {
  expect_failure(
    (
      #|pub fn Error::to_string(self : Error) -> String = "%error.to_string"
      #|fn bad(s : String) -> String { Error::to_string(s) }
    ),
    "argument 1 of call to 'Error::to_string': expected Error, found String",
  )
}

///|
test "inline primitive %loc_to_string returns a placeholder String" {
  // Core `SourceLoc::repr(self : Self) -> String =
  // "%loc_to_string"` (`autoloc.mbt`): `SourceLoc` is an opaque
  // placeholder with no compiler-injected location values, so the
  // primitive returns a fixed `"<loc>"` placeholder string. The
  // signature, dot and qualified dispatch are the acceptance
  // target; see stringbuilder_test.mbt for the `SourceLoc` type
  // representation itself.
  let source =
    #|pub fn SourceLoc::repr(self : Self) -> String = "%loc_to_string"
    #|fn via_dot(loc : SourceLoc) -> String { loc.repr() }
    #|fn via_qualified(loc : SourceLoc) -> String { SourceLoc::repr(loc) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @SourceLoc__repr(ptr %self)")
  assert_has(ir, "call ptr @SourceLoc__repr(ptr %loc)")
  assert_has(ir, "call ptr @moonbit_make_string_raw(i32 5)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "inline primitive %loc_to_string rejects a non-SourceLoc argument" {
  expect_failure(
    (
      #|pub fn SourceLoc::repr(self : Self) -> String = "%loc_to_string"
      #|fn bad(s : String) -> String { SourceLoc::repr(s) }
    ),
    "argument 1 of call to 'SourceLoc::repr': expected SourceLoc, found String",
  )
}

///|
test "inline primitive %error.to_json lowers to the String variant" {
  // Core `impl ToJson for Error with fn to_json(self) =
  // "%error.to_json"` (json dep): `Error` is an opaque placeholder
  // with no readable payload, so the primitive constructs the
  // declared enum's `String("Error")` variant. The return type is
  // inherited from the trait declaration.
  let source =
    #|pub(open) trait ToJson {
    #|  fn to_json(Self) -> Json
    #|}
    #|pub enum Json {
    #|  Null
    #|  String(String)
    #|}
    #|pub impl ToJson for Error with fn to_json(self) = "%error.to_json"
    #|fn via_impl(e : Error) -> Json { ToJson::to_json(e) }
  let ir = ir_of(source)
  assert_has(ir, "mb_regular_make_raw_tagged")
  assert_has(ir, "call ptr @moonbit_make_string_raw(i32 5)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
