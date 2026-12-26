///|
test "errors: parser diagnostics and invalid literals" {
  expect_failure("fn broken(x : Int) -> Int {", "parse error at")
  expect_failure("1 + 2", "parse error at")
  expect_failure(
    "fn bad() -> Int { 999999999999999999999999999999 }", "invalid integer literal",
  )
}

///|
test "errors: unsupported top-level declarations" {
  // Top-level `test` blocks are now accepted and ignored (they are
  // `moon test` units, not compiled code; see top_const_test.mbt).
  // Top-level `const` / `let` constants are supported when
  // annotated and foldable (see import_const_test.mbt); unannotated
  // constants whose initializer folds to a literal with a unique
  // type infer that type (see anno_infer_test.mbt); unannotated
  // non-literal initializers are still rejected.
  expect_failure(
    "let x = [1, 2]", "top-level constant 'x' needs an explicit type annotation",
  )
  expect_failure(
    "const X = [1]", "top-level constant 'X' needs an explicit type annotation",
  )
  expect_failure(
    "const X : Int = f(1)", "constant initializer must be a literal",
  )
  expect_failure("const X : Int = 1 / 2", "constant initializer supports only")
  expect_failure(
    "declare let x : Int", "'declare' top-level bindings are not supported",
  )
  // struct, enum, trait and impl declarations are now supported
  // (see structs_test.mbt / enums_test.mbt / traits_test.mbt); the
  // shapes below are still rejected.
  // Positional struct declarations (`struct S(Int)`) are
  // supported (#496); a `Variant` shape still rejects below.
  expect_failure(
    "struct S { f : Int\n f : Int }", "duplicate field 'f' in struct 'S'",
  )
  expect_failure("enum E { A; A }", "duplicate variant name 'A'")
  expect_failure("enum E { A; A }", "duplicate variant name 'A'")
  // A trait method whose first parameter is a fixed type
  // (`m(self : Int)`) is the return-keyed dispatch shape now
  // (see traits_test.mbt); an unannotated first parameter is
  // still rejected.
  // A trait method whose first parameter is a bare type without
  // a binder (the discard form) is accepted only when it carries
  // a type; `m(Self)` is the `Self`-keyed shape and extracts.
  let _bare_self = "trait T { m(Self) -> Int }"
  let _ = ir_of(_bare_self)
  expect_failure("impl T with f(self) { self }", "impl for unknown trait 'T'")
  // `import` / `using` are now supported (see import_test.mbt);
  // without an `import_sources` entry the import is rejected at
  // typecheck time, and a `using` of an unimported package is
  // rejected at extraction time.
  expect_failure(
    "import { \"pkg\" }", "no source provided for imported package 'pkg'",
  )
  expect_failure("using @pkg {}", "using of unimported package 'pkg'")
}

///|
test "errors: unsupported function declarations and modifiers" {
  // `async fn` is accepted now: it brackets the body with the
  // coroutine frame counters and marks the function as async.
  let ir = ir_of("async fn f(x : Int) -> Int { x }")
  assert_has(ir, "mb_async_enter")
  // `nocancel` is accepted now: it shields the innermost
  // coroutine frame so cancellation raises inside it are
  // suppressed.
  let ir2 = ir_of("fn f(x : Int) -> Int nocancel { x }")
  assert_has(ir2, "mb_async_shield")
  // `noraise` is accepted as a no-error declaration, bare `raise`
  // declares `Failure`, and named error types extract as their
  // declaration (see raise_try_test.mbt); an undeclared error
  // name is rejected at typecheck, and the `'?'` suffix is
  // rejected at extraction.
  expect_failure(
    "fn f() -> Int raise E { 1 }", "unknown type 'E' (no struct or enum declaration)",
  )
  // `raise E?` parses as an optional-type spelling (`E?`), so it
  // reaches typecheck as an unknown type rather than an extract
  // rejection.
  expect_failure(
    "fn f() -> Int raise E? { 1 }", "unknown type 'E?' (no struct or enum declaration)",
  )
  // Generic functions and trait constraints are supported (see
  // traits_test.mbt); a constraint naming an undeclared trait is
  // rejected. Multiple `+`-separated constraints are accepted and
  // checked independently (see small_classes_test.mbt).
  expect_failure(
    "fn [T : Show] show(x : T) -> T { x }\nfn f() -> Int { show(1) }", "has a constraint on type parameter 'T' requiring unknown trait 'Show'",
  )
  // Attributes are accepted and ignored (see attributes_test.mbt);
  // only unknown attribute names are rejected.
  let unknown_attr =
    #|#frobnicate(x)
    #|fn f() -> Int { 1 }
  expect_failure(
    unknown_attr, "unsupported attribute 'frobnicate' on function 'f'",
  )
  expect_failure(
    "fn Foo::bar(x : Int) -> Int { x }", "method 'Foo::bar' first parameter must be 'Foo'",
  )
  expect_failure(
    "fn f(x : Int) -> Int where { proof: true } { x }", "where clauses are not supported in the subset",
  )
  // `extern "C"` stubs lower to plain `declare`s (see
  // second_round4_test.mbt); only non-C embedded stubs stay
  // rejected below.
  let ir3 = ir_of("extern \"C\" fn foo(x : Int) = \"foo\"")
  assert_has(ir3, "declare void @foo(i32)")
  // A bare `declare fn` is now released as a no-body stub whose
  // body comes from a cfg-gated implementation (see
  // new_exposed_test.mbt); the remaining `DeclStubs` shapes stay
  // rejected.
  expect_failure(
    "fn foo() -> Int = \"embedded\"", "external/embedded function stubs are not supported in the subset",
  )
  expect_failure(
    "fn f(x) -> Int { 0 }", "parameter 'x' needs an explicit type annotation in the subset",
  )
  // A bare `_` positional binder (`fn f(_ : Int)`) binds under a
  // synthetic name and is accepted (see closures_test.mbt); the
  // parser's discard form (`fn f(_)`) is still rejected.
  expect_failure(
    "fn f(_) -> Int { 1 }", "discarded parameters are not supported in the subset",
  )
  expect_failure(
    "fn f(x : Int, x : Bool) -> Int { 0 }", "duplicate parameter 'x'",
  )
  // Labelled and optional parameters are supported on top-level
  // functions (see labelled_test.mbt); function literals stay
  // positional-only.
  expect_failure(
    "fn f() -> Int { let g = fn(x~ : Int) { x }; g(x=1) }", "labelled parameters are not supported in the subset",
  )
}

///|
test "errors: unsupported types in signatures" {
  // Array[String], Array[Array[Int]] and deeper nestings are now
  // supported with reference counting (see object-model-design.md).
  expect_failure(
    "fn f(x : Array[Unit]) -> Int { 0 }", "unsupported array element type in the subset, got Array[Unit]",
  )
  expect_failure(
    "fn f(x : Array[Int, Int]) -> Int { 0 }", "Array requires exactly one type argument in the subset",
  )
  // Tuple types are supported (see tuple_test.mbt); a single-element
  // tuple type is a parse error (grouped type with trailing comma).
  expect_failure("fn f(x : (Int,)) -> Int { 0 }", "parse error at")
  // `T?` is supported as sugar for `Option[T]` (see
  // option_top_impl_test.mbt).
  // Function types are now supported (see closures_test.mbt).
  // `fn f(x : _) -> Int` is released as a wildcard-typed parameter
  // and `&T` object types lower as opaque pointers (see
  // new_exposed_test.mbt); lowercase object names remain
  // rejected. `Array[_]` is accepted like `FixedArray[_]` (see
  // new_exposed_test.mbt).
  expect_failure(
    "fn f(x : &foo) -> Int { 0 }", "expected uppercase identifier in object type",
  )
}

///|
test "errors: unsupported expression constructs" {
  // String literals are now supported; returning one from an Int
  // function is a type error, not an extraction error.
  expect_failure(
    "fn f() -> Int { \"hello\" }", "body of function 'f': expected Int, found String",
  )
  expect_failure(
    // A bare decimal literal is now a Double literal; returning one from
    // an Int function is a type error, not an extraction error.
    "fn f() -> Int { 1.5 }", "body of function 'f': expected Int, found Double",
  )
  // `while`, C-style `for`, `let mut` and assignment are now supported; the
  // shapes below are the remaining unsupported variants.
  // The parser itself rejects `while ... else` in this position, so the
  // extractor's rejection is exercised only through the type-checker path;
  // assert the parser diagnostic instead.
  let while_else_source =
    #|fn f(x : Int) -> Unit {
    #|  while x > 0 { () } else { () }
    #|  ()
    #|}
  expect_failure(while_else_source, "parse error at")
  let for_each_source =
    #|fn f() -> Int {
    #|  for x in xs { x }
    #|  0
    #|}
  // `for x in xs` now iterates Array[Int]; an unbound iterable name is
  // rejected during type checking.
  expect_failure(for_each_source, "unknown variable 'xs'")
  let for_wrong_step_source =
    #|fn f() -> Unit {
    #|  for i = 0; i < 2; j = i + 1 { () }
    #|  ()
    #|}
  expect_failure(
    for_wrong_step_source, "for step 'j' does not match any init binding",
  )
  // Function literals are now supported (see closures_test.mbt);
  // an unannotated closure parameter is filled from the expected
  // function type when one is known, and rejected as an
  // unresolved type parameter when none is (see
  // remaining_classes_test.mbt).
  let closure_source =
    #|fn f() -> Int {
    #|  let g = fn(x) { x }
    #|  g(1)
    #|}
  expect_failure(
    closure_source, "unresolved type parameter '$unannotated_param'",
  )
  let assign_source =
    #|fn f(x : Int) -> Int {
    #|  x = 2
    #|  x
    #|}
  expect_failure(assign_source, "cannot assign to immutable variable 'x'")
  let mut_shadowing =
    #|fn f() -> Int {
    #|  let mut x = 1
    #|  let x = 2
    #|  x = 3
    #|  x
    #|}
  expect_failure(mut_shadowing, "cannot assign to immutable variable 'x'")
  expect_failure(
    "fn f() -> Int { let mut x = 1; x += true; x }", "operand of '+': expected Int, found Bool",
  )
  expect_failure(
    "fn f() -> Int { let mut b = true; b += 1; b }", "augmented assignment '+=' requires an integer or floating-point variable in the subset, got 'b' of type Bool",
  )
  expect_failure(
    "fn f() -> Int { let mut x = 1; x = true; x }", "assigned value to 'x': expected Int, found Bool",
  )
  expect_failure(
    "fn f() -> Int { let mut x = 1; while 1 { x = 2 }; x }", "operand of 'while condition': expected Bool, found Int",
  )
  expect_failure(
    "fn f() -> Int { (1, 2) }", "body of function 'f': expected Int, found (Int, Int)",
  )
  expect_failure(
    "fn f() -> Int { [1, 2] }", "body of function 'f': expected Int, found Array[Int]",
  )
  // Anonymous record literals resolve through an expected struct
  // type (see small_classes_test.mbt); without one they are
  // rejected.
  let record_source =
    #|fn f() -> Int {
    #|  let r = { x: 1 }
    #|  0
    #|}
  expect_failure(
    record_source, "anonymous record literal has no expected struct type",
  )
  // `raise Failure("x")` outside a `try` / `raise`-declared function
  // is rejected (see raise_try_test.mbt for the supported forms).
  expect_failure(
    "fn f() -> Int { raise Failure(\"x\") }", "'raise' requires an enclosing 'try' block",
  )
  expect_failure(
    "fn f() -> Int { try g() catch { _ => 0 } }", "unknown function 'g'",
  )
  expect_failure(
    "fn f(x : Int) -> Int { x |> y => { y } }", "pipeline right-hand side must be a function, a call or '_.method(...)' in the subset",
  )
  // A non-function right-hand side of `< |` now desugars as
  // `expr |> f` (the right side is the value fed to the function
  // on the left, e.g. `ignore < | perform_job_in_worker(...)` in
  // core); with no such `g` declared, the call itself is the
  // first error.
  expect_failure(
    (
      #|fn f(x : Int) -> Int {
      #|  g()<|1
      #|  x
      #|}
    ),
    "unknown function 'g' in call",
  )
  let labelled_call =
    #|fn g(x : Int) -> Int { x }
    #|fn f() -> Int { g(x=1) }
  // Labelled arguments on a positional parameter are rejected by
  // name (labelled parameters themselves are supported; see
  // labelled_test.mbt).
  expect_failure(labelled_call, "parameter 'x~' is not a labelled parameter")
}

///|
test "errors: unsupported operators" {
  // `&` and `<<` are now supported for integer operands; a
  // non-integer operand or a mixed integer pair is rejected.
  expect_failure(
    "fn f(a : Int, b : Bool) -> Int { a & b }", "operand of '&': expected Int, found Bool",
  )
  expect_failure(
    "fn f(a : Int, b : Int64) -> Int { a & b }", "operator '&' requires both operands to have the same integer type",
  )
  // The shift amount must be `Int`, even for 64-bit shifts.
  expect_failure(
    "fn f(a : Int64, b : Int64) -> Int64 { a << b }", "shift amount of '<<': expected Int, found Int64",
  )
}

///|
test "errors: unsupported patterns and match guards" {
  let constructor_pattern =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    Some(y) => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(
    constructor_pattern, "constructor pattern 'Some(...)' cannot match a Int scrutinee",
  )
  let tuple_pattern =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    (a, b) => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(tuple_pattern, "tuple pattern cannot match a Int scrutinee")
  let array_pattern =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    [a] => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(array_pattern, "array pattern cannot match a Int scrutinee")
  let record_pattern =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    { field: _ } => 1
    #|    _ => 2
    #|  }
    #|}
  // Record patterns are supported now (see match_patterns_test.mbt):
  // a record pattern against a non-struct scrutinee is still rejected.
  expect_failure(
    record_pattern, "record pattern cannot match a Int scrutinee",
  )
  // Map patterns are supported now (see match_patterns_test.mbt):
  // a map pattern against a non-`Map` scrutinee is still rejected.
  let map_pattern =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    { "k": _ } => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(map_pattern, "map pattern cannot match a Int scrutinee")
  // Range and or-patterns are supported now (see
  // match_patterns_test.mbt); only non-literal bounds and
  // inconsistently-binding or-branches are rejected.
  let range_bound_var =
    #|fn f(x : Int) -> Int {
    #|  let lo = 1
    #|  match x {
    #|    lo..<3 => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(
    range_bound_var, "range pattern bound 'lo' must be a literal or '_'",
  )
  let or_bind_mismatch =
    #|fn f(x : Option[Int]) -> Int {
    #|  match x {
    #|    Some(a) | None => a
    #|    Some(b) => b
    #|  }
    #|}
  expect_failure(
    or_bind_mismatch, "or-pattern branches must bind the same names in match",
  )
  // Aliased patterns are supported now (see match_patterns_test.mbt):
  // the inner pattern is tested as usual and the alias binds the
  // whole scrutinee.
  let alias_pattern =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    0 as y => y + 1
    #|    _ => 2
    #|  }
    #|}
  let _ = ir_of(alias_pattern)
  let typed_pattern =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    (y : Int) => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(
    typed_pattern, "typed patterns are not supported in the subset",
  )
  // String literal patterns are supported on `String` scrutinees
  // now (see match_patterns_test.mbt); a string literal against an
  // `Int` scrutinee is still rejected.
  let string_pattern =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    "a" => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(
    string_pattern, "string literal pattern cannot match a Int scrutinee",
  )
  let guarded =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    0 if x == 0 => 1
    #|    _ => 2
    #|  }
    #|}
  // Guards are supported (see tuple_test.mbt); a non-Bool guard is
  // rejected.
  let non_bool_guard =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    0 if x => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(
    non_bool_guard, "operand of 'match guard': expected Bool, found Int",
  )
  let tuple_let =
    #|fn f() -> Int {
    #|  let (a, b) = (1, 2)
    #|  0
    #|}
  // Destructuring `let` is supported; a pattern/RHS shape mismatch
  // is rejected instead.
  let tuple_let_bad =
    #|fn f() -> Int {
    #|  let (a, b, c) = (1, 2)
    #|  0
    #|}
  expect_failure(
    tuple_let_bad, "tuple pattern with 3 element(s) cannot match a (Int, Int) scrutinee",
  )
}

///|
test "errors: variables, function values and calls" {
  expect_failure("fn f() -> Int { x }", "unknown variable 'x'")
  expect_failure("fn f() -> Int { g(1) }", "unknown function 'g' in call")
  let function_value =
    #|fn g(x : Int) -> Int { x }
    #|fn f() -> Int {
    #|  let h = g
    #|  0
    #|}
  expect_failure(function_value, "function 'g' is used as a value")
  let arity =
    #|fn g(x : Int) -> Int { x }
    #|fn f() -> Int { g(1, 2) }
  expect_failure(arity, "call to 'g' expects 1 argument(s), got 2")
  let argument_type =
    #|fn g(x : Int) -> Int { x }
    #|fn f(b : Bool) -> Int { g(b) }
  expect_failure(
    argument_type, "argument 1 of call to 'g': expected Int, found Bool",
  )
  let duplicate =
    #|fn f() -> Int { 1 }
    #|fn f() -> Int { 2 }
  expect_failure(duplicate, "duplicate function definition 'f'")
  let unit_call =
    #|fn h() -> Unit { () }
    #|fn f() -> Int { h() }
  expect_failure(unit_call, "body of function 'f': expected Int, found Unit")
}

///|
test "errors: arithmetic, relational, logical and equality operands" {
  expect_failure(
    "fn f(a : Bool) -> Int { a + 1 }", "operand of '+': expected Int, found Bool",
  )
  expect_failure(
    "fn f(a : Int, b : Bool) -> Int { a + b }", "operand of '+': expected Int, found Bool",
  )
  expect_failure(
    "fn f(a : Bool, b : Bool) -> Bool { a < b }", "operand of '<': expected Int, found Bool",
  )
  expect_failure(
    "fn f(a : Int) -> Bool { a && true }", "operand of '&&': expected Bool, found Int",
  )
  expect_failure(
    "fn f(a : Int, b : Bool) -> Bool { a == b }", "right operand of '==': expected Int, found Bool",
  )
  expect_failure(
    "fn f(a : Bool) -> Bool { a == 1 }", "right operand of '==': expected Bool, found Int",
  )
  expect_failure(
    "fn f(a : Unit, b : Unit) -> Bool { a == b }", "operator '==' requires Int or Bool operands, found Unit and Unit",
  )
  expect_failure(
    "fn f(a : Int) -> Bool { !a }", "operand of '!': expected Bool, found Int",
  )
  expect_failure(
    "fn f(a : Bool) -> Int { -a }", "operand of '-': expected Int, found Bool",
  )
}

///|
test "errors: returns, bodies and let bindings that never return" {
  expect_failure(
    "fn f() -> Int { true }", "body of function 'f': expected Int, found Bool",
  )
  expect_failure(
    "fn f() -> Unit { 1 }", "body of function 'f': expected Unit, found Int",
  )
  expect_failure(
    "fn f() -> Int { return true }", "return value: expected Int, found Bool",
  )
  expect_failure(
    "fn f() -> Int { return }", "bare 'return' is only valid in a function returning Unit (declared return type is Int)",
  )
  let never_let =
    #|fn f() -> Int {
    #|  let x = if true { return 1 } else { return 2 }
    #|  x
    #|}
  expect_failure(
    never_let, "let 'x': cannot bind an expression that never returns",
  )
  let never_discard =
    #|fn f() -> Int {
    #|  let _ = if true { return 1 } else { return 2 }
    #|  0
    #|}
  expect_failure(
    never_discard, "discarded let binding: cannot bind or discard an expression that never returns",
  )
}

///|
test "errors: if conditions and branches" {
  expect_failure(
    "fn f(x : Int) -> Int { if x { 1 } else { 2 } }", "operand of 'if condition': expected Bool, found Int",
  )
  expect_failure(
    "fn f() -> Int { if true { 1 } }", "if without else must have Unit (or never-returning) then-branch, found Int",
  )
  expect_failure(
    "fn f(x : Bool) -> Int { if x { 1 } else { true } }", "if branches: branches have incompatible types Int and Bool",
  )
  expect_failure(
    "fn f(x : Bool) -> Int { if x { () } else { 1 } }", "if branches: branches have incompatible types Unit and Int",
  )
  expect_failure(
    "fn f(u : Unit) -> Int { if u { 1 } else { 2 } }", "operand of 'if condition': expected Bool, found Unit",
  )
}

///|
test "errors: match shape, exhaustiveness and patterns" {
  expect_failure(
    "fn f(x : Int) -> Int { match x { } }", "match requires at least one case",
  )
  // A `Unit` scrutinee is accepted (the only shape `check_pattern`
  // admits is a wildcard/binding); the catch-all body runs
  // unconditionally.
  let ir = ir_of("fn f(u : Unit) -> Int { match u { _ => 1 } }")
  assert_has(ir, "define i32 @f")
  let int_bool_pattern =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    true => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(
    int_bool_pattern, "boolean literal pattern cannot match a Int scrutinee",
  )
  let bool_int_pattern =
    #|fn f(b : Bool) -> Int {
    #|  match b {
    #|    0 => 1
    #|    _ => 2
    #|  }
    #|}
  expect_failure(
    bool_int_pattern, "integer literal pattern cannot match a Bool scrutinee",
  )
  let duplicate_int =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    0 => 1
    #|    0 => 2
    #|    _ => 3
    #|  }
    #|}
  expect_failure(duplicate_int, "duplicate integer literal pattern 0 in match")
  let duplicate_bool =
    #|fn f(b : Bool) -> Int {
    #|  match b {
    #|    true => 1
    #|    true => 2
    #|    false => 3
    #|  }
    #|}
  expect_failure(duplicate_bool, "duplicate boolean literal pattern in match")
  let wild_not_last =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    _ => 1
    #|    0 => 2
    #|  }
    #|}
  expect_failure(
    wild_not_last, "unguarded wildcard/binding catch-all pattern must be the last case in match",
  )
  let binding_not_last =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    y => 1
    #|    0 => 2
    #|  }
    #|}
  expect_failure(
    binding_not_last, "unguarded wildcard/binding catch-all pattern must be the last case in match",
  )
  let int_non_exhaustive =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    0 => 1
    #|    1 => 2
    #|  }
    #|}
  expect_failure(
    int_non_exhaustive, "match on Int must end with a wildcard '_' or binding catch-all pattern",
  )
  let bool_non_exhaustive =
    #|fn f(b : Bool) -> Int {
    #|  match b {
    #|    true => 1
    #|  }
    #|}
  expect_failure(
    bool_non_exhaustive, "match on Bool must cover both true and false literals, or end with a wildcard/binding catch-all pattern",
  )
  let case_type_mismatch =
    #|fn f(x : Int) -> Int {
    #|  match x {
    #|    0 => 1
    #|    _ => true
    #|  }
    #|}
  expect_failure(
    case_type_mismatch, "match case bodies: branches have incompatible types Int and Bool",
  )
}
