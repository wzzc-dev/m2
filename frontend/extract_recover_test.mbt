///|
/// Recovery driver tests: the strict path still raises on the
/// first error, while `extract_program_recover` surfaces every
/// extract error in one pass and keeps the surviving declarations.
fn recover_of(source : String) -> @frontend.RecoveredFile {
  @frontend.extract_program_recover(
    source,
    "native",
    Map([]),
    Map([]),
    Map([]),
    [],
  )
}

///|
test "recover collects two typed-pattern errors in one pass" {
  // `let x : T = e` (and even `let (a, b) : T`) is unwrapped as an
  // annotation hint in the `Let` arm; only `match`/`case` patterns
  // reach the `Constraint` arm of `extract_pattern`.
  let source =
    #|fn ok() -> Int { 1 }
    #|fn bad1() -> Int {
    #|  match (1, 2) {
    #|    ((a, b) : (Int, Int)) => a + b
    #|  }
    #|}
    #|fn ok2() -> Int { 2 }
    #|fn bad2() -> Int {
    #|  match (3, 4) {
    #|    ((a, b) : (Int, Int)) => a - b
    #|  }
    #|}
  let result = recover_of(source)
  assert_eq(result.file_level_error, None)
  assert_eq(result.decl_count, 4)
  assert_eq(result.skipped_count, 2)
  assert_eq(result.recovered_count, 2)
  assert_eq(result.errors.length(), 2)
  for err in result.errors {
    assert_eq(err.family, "typed patterns are not supported in the subset")
    assert_eq(err.decl_kind, "fn")
  }
  // The strict entry point still raises on the first error only.
  let strict = try {
    let _ = @frontend.compile_ir(source)
    None
  } catch {
    FrontendError(message) => Some(message)
  }
  assert_true(strict.is_some())
  assert_true(strict.unwrap().contains("typed patterns"))
}

///|
test "recover blanks an impl method with a labelled parameter" {
  let source =
    #|struct Box { v : Int }
    #|impl Eq for Box with fn equal(self, other~ : Box) -> Bool { self.v == other.v }
    #|fn ok() -> Int { 1 }
  let result = recover_of(source)
  assert_eq(result.file_level_error, None)
  assert_eq(result.errors.length(), 1)
  assert_eq(
    result.errors[0].family,
    "labelled parameters are not supported in the subset",
  )
  assert_eq(result.errors[0].decl_kind, "impl")
  assert_eq(result.skipped_count, 1)
  assert_eq(result.recovered_count, 2)
}

///|
test "recover keeps a clean file untouched" {
  let source =
    #|fn add(a : Int, b : Int) -> Int { a + b }
    #|fn main() -> Int { add(1, 2) }
  let result = recover_of(source)
  assert_eq(result.file_level_error, None)
  assert_eq(result.errors.length(), 0)
  assert_eq(result.decl_count, 2)
  assert_eq(result.recovered_count, 2)
  assert_eq(result.skipped_count, 0)
}

///|
test "recover reports a parse error as file-level" {
  let result = recover_of("fn broken( {")
  assert_true(result.file_level_error.is_some())
  assert_eq(result.decl_count, 0)
  assert_eq(result.errors.length(), 0)
}

///|
test "recover family normalization strips identifiers and positions" {
  // A labelled-parameter error raised on two different names must
  // collapse to the same family label, with no line/col prefix.
  let source =
    #|struct Box { v : Int }
    #|impl Eq for Box with fn equal(self, other~ : Box) -> Bool { true }
    #|struct Pair { a : Int }
    #|impl Eq for Pair with fn equal(self, other~ : Pair) -> Bool { true }
  let result = recover_of(source)
  assert_eq(result.errors.length(), 2)
  assert_eq(result.errors[0].family, result.errors[1].family)
  assert_true(!result.errors[0].family.contains(":"))
  assert_true(result.errors[0].family.contains("labelled parameters"))
}
