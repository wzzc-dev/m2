///|
/// `type-decl-kind` (builtin 第一轮-23): four `TopTypeDef` shapes
/// that used to fall into the `only 'struct' and 'enum'` rejection.
/// `UninitializedArray` tuple structs and the `Failure` suberror are
/// accepted and ignored (their names resolve through the builtin
/// `extract_type` arm / the typecheck-synthesized `Failure` enum),
/// type aliases expand by substitution, and `FuncRef` declarations
/// are accepted while uses stay rejected. `InspectError` is left
/// rejected: its `raise` signatures need cross-function error
/// propagation the subset does not have.

///|
test "UninitializedArray tuple struct declaration is accepted and ignored" {
  // `uninitialized_array.mbt:16` verbatim; the field type is not
  // extracted, and `UninitializedArray[T]` resolves through the
  // builtin arm (here via a plain identity function).
  let source =
    #|struct UninitializedArray[T](FixedArray[UnsafeMaybeUninit[T]])
    #|fn id_uninit(xs : UninitializedArray[Int]) -> UninitializedArray[Int] { xs }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @id_uninit(ptr %xs)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "generic tuple structs are extracted; UninitializedArray stays ignored" {
  // #496: a generic positional struct is extracted and
  // constructed by position.
  let source =
    #|struct Pair[T](T, Int)
    #|fn first(p : Pair[Int]) -> Int { p.0 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @first")
  // The builtin `UninitializedArray` spelling keeps its
  // accept-and-ignore handling (its layout is a dedicated
  // `TyUninitializedArray`, not an extracted struct).
  let ignored =
    #|struct UninitializedArray[T](FixedArray[UnsafeMaybeUninit[T]], Int)
    #|fn f() -> Int { 1 }
  let _ = ir_of(ignored)
}

///|
test "Tuple2 alias expands to a tuple type" {
  // `extends.mbt:18`: a parameterized alias used in a signature.
  let source =
    #|type Tuple2[A, B] = (A, B)
    #|fn swap(p : Tuple2[Int, String]) -> Tuple2[String, Int] { (p.1, p.0) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @swap(ptr %p)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "Tuple3 alias and nested alias expansion" {
  let source =
    #|type Tuple2[A, B] = (A, B)
    #|type Tuple3[A, B, C] = (A, B, C)
    #|fn first3(t : Tuple3[Int, Bool, String]) -> Int { t.0 }
    #|fn nested(t : Tuple2[Tuple3[Int, Int, Int], Bool]) -> Int { t.0.1 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @first3(ptr %t)")
  assert_has(ir, "define i32 @nested(ptr %t)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "alias use before its declaration is accepted" {
  // Aliases are collected in a pre-pass, like constants.
  let source =
    #|fn head(p : Tuple2[Int, String]) -> Int { p.0 }
    #|type Tuple2[A, B] = (A, B)
  let ir = ir_of(source)
  assert_has(ir, "define i32 @head(ptr %p)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "alias over a package-local enum is accepted" {
  // The alias target names a type declared in the same package
  // (core `quickcheck/observation.mbt`: `type Observations =
  // Array[Observation]`); the named type is not a type parameter,
  // but it is a real declaration, not an undeclared name.
  let source =
    #|enum Observation {
    #|  Label(String)
    #|  Class(String, Bool)
    #|}
    #|type Observations = Array[Observation]
    #|fn count_obs(obs : Observations) -> Int { obs.length() }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @count_obs(ptr %obs)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
  // The same alias with the declaration after it.
  let forward =
    #|type Observations = Array[Observation]
    #|fn count_obs(obs : Observations) -> Int { obs.length() }
    #|enum Observation {
    #|  Label(String)
    #|  Class(String, Bool)
    #|}
  let ir2 = ir_of(forward)
  assert_has(ir2, "define i32 @count_obs(ptr %obs)")
  let _ = riscv_of(forward)
  let _ = aarch64_of(forward)
}

///|
test "alias over a package-local struct is accepted" {
  let source =
    #|struct Point { x : Int; y : Int }
    #|type Points = Array[Point]
    #|fn count_points(pts : Points) -> Int { pts.length() }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @count_points(ptr %pts)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "alias with wrong arity is rejected" {
  expect_failure(
    "type Tuple2[A, B] = (A, B)\nfn f(p : Tuple2[Int]) -> Int { 1 }", "type alias 'Tuple2' requires 2 type argument(s) in the subset, got 1",
  )
  expect_failure(
    "type Tuple2[A, B] = (A, B)\nfn f(p : Tuple2[Int, String, Bool]) -> Int { 1 }",
    "type alias 'Tuple2' requires 2 type argument(s) in the subset, got 3",
  )
}

///|
test "alias mentioning an undeclared type parameter is rejected" {
  expect_failure(
    "type Bad[A] = (A, C)\nfn f() -> Int { 1 }", "type alias 'Bad' mentions undeclared type parameter 'C' in the subset",
  )
}

///|
test "alias shadowing a builtin name is rejected" {
  expect_failure(
    "type Int = Int\nfn f() -> Int { 1 }", "type alias 'Int' conflicts with a builtin type name in the subset",
  )
  expect_failure(
    "type Array[T] = Array[T]\nfn f() -> Int { 1 }", "type alias 'Array' conflicts with a builtin type name in the subset",
  )
  expect_failure(
    "type Option[T] = Option[T]\nfn f() -> Int { 1 }", "type alias 'Option' conflicts with a builtin type name in the subset",
  )
}

///|
test "duplicate alias declaration is rejected" {
  expect_failure(
    "type Tuple2[A, B] = (A, B)\ntype Tuple2[A, B] = (B, A)\nfn f() -> Int { 1 }",
    "duplicate type alias 'Tuple2' in the subset",
  )
}

///|
test "alias with duplicate parameter is rejected" {
  expect_failure(
    "type Bad[A, A] = (A, A)\nfn f() -> Int { 1 }", "duplicate type parameter 'A' in alias 'Bad'",
  )
}

///|
test "Failure suberror declaration is accepted and ignored" {
  // `failure.mbt:37` verbatim (without the `raise Failure` helper
  // that needs cross-function error propagation): the declaration
  // is skipped, and `Failure` values still resolve through the
  // typecheck-synthesized enum, including `raise Failure` inside
  // a `try`.
  let source =
    #|pub(all) suberror Failure {
    #|  Failure(String)
    #|}
    #|fn fail_or_default(s : String) -> Int {
    #|  try {
    #|    if s.length() == 0 {
    #|      raise Failure("empty")
    #|    }
    #|    42
    #|  } catch {
    #|    _ => -1
    #|  }
    #|}
    #|fn make_failure(msg : String) -> Failure { Failure(msg) }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @fail_or_default(ptr %s)")
  assert_has(ir, "define ptr @make_failure(ptr %msg)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "non-builtin suberror declarations extract as enums" {
  // A `suberror` with any name extracts as an ordinary enum, so a
  // declaration and its single-`String`-payload constructor are
  // usable; redeclaring the builtin `Failure` still collides with
  // the prelude-injected declaration at typecheck.
  let ir = ir_of(
    "pub(all) suberror InspectError {\n  InspectError(String)\n}\nfn f() -> Int { 1 }",
  )
  assert_has(ir, "define i32 @f")
  expect_failure(
    "pub(all) suberror Failure {\n  Failure(Int)\n}\nfn f() -> Int { 1 }", "duplicate type definition 'Failure'",
  )
  expect_failure(
    "pub(all) suberror Failure {\n  Failure(String)\n  Other(String)\n}\nfn f() -> Int { 1 }",
    "duplicate type definition 'Failure'",
  )
}

///|
test "FuncRef declaration is accepted but uses are rejected" {
  // `builtin_types.mbt:111`: the declaration is harmless to skip,
  // but `FuncRef` has no `Ty` representation, so any use keeps a
  // rejection.
  let source =
    #|#builtin
    #|pub type FuncRef[T]
    #|fn f() -> Int { 1 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @f()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
  expect_failure(
    "#builtin\npub type FuncRef[T]\nfn g(cb : FuncRef[() -> Unit]) -> Int { 1 }",
    "type 'FuncRef' has no representation in the subset",
  )
}
