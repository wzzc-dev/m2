///|
test "Bytes::to_unchecked_string with labelled offset and len dispatches through the declaration" {
  let source =
    #|pub fn Bytes::to_unchecked_string(
    #|  self : Bytes,
    #|  offset~ : Int32 = 0,
    #|  len? : Int32,
    #|) -> String {
    #|  match len {
    #|    Some(l) => if offset == 0 && l == 5 { "Hello" } else { "" }
    #|    None => ""
    #|  }
    #|}
    #|pub fn sub_string(bytes : Bytes) -> String {
    #|  bytes.to_unchecked_string(offset=0, len=5)
    #|}
    #|pub fn whole(bytes : Bytes) -> String {
    #|  bytes.to_unchecked_string()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Bytes__to_unchecked_string")
  assert_has(ir, "call ptr @Bytes__to_unchecked_string")
}

///|
test "Bytes::to_unchecked_string routes a call written before the declaration" {
  // The registration check reads the pre-seeded arity table, not
  // the declaration loop's `builtin_methods` (which only fills
  // once extraction reaches the declaration): a caller placed
  // before `Bytes::to_unchecked_string` must still dispatch
  // through the declaration.
  let source =
    #|pub fn sub_string(bytes : Bytes) -> String {
    #|  bytes.to_unchecked_string(offset=0, len=3)
    #|}
    #|pub fn Bytes::to_unchecked_string(
    #|  self : Bytes,
    #|  offset~ : Int32 = 0,
    #|  len? : Int32,
    #|) -> String {
    #|  match len {
    #|    Some(l) => if offset == 0 && l == 3 { "abc" } else { "" }
    #|    None => ""
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Bytes__to_unchecked_string")
  assert_has(ir, "call ptr @Bytes__to_unchecked_string")
}

///|
test "Bytes::to_unchecked_string labelled call without a local declaration routes through SMethodCall" {
  // The declaration lives in an imported package (merged by
  // typecheck); extraction alone must not reject the labelled
  // spelling. Single-package `ir_of` has no such declaration, so
  // typecheck rejects on the impl path — the point is the error
  // is the typecheck "impl method" one, not the extract-time
  // `'.to_unchecked_string()' takes no arguments` guard.
  let source =
    #|pub fn sub_string(bytes : Bytes) -> String {
    #|  bytes.to_unchecked_string(offset=0, len=3)
    #|}
  expect_failure(
    source, "labelled/optional arguments for impl method 'to_unchecked_string'",
  )
}

///|
test "String::substring labelled call without a local declaration routes through SMethodCall" {
  // The declaration lives in an imported package (merged by
  // typecheck); extraction alone must not reject the labelled
  // spelling. Single-package `ir_of` has no such declaration, so
  // typecheck rejects on the impl path — the point is the error
  // is the typecheck "impl method" one, not the extract-time
  // `'.substring()' takes one or two arguments` guard.
  let source =
    #|pub fn sub_string(s : String) -> String {
    #|  s.substring(start=1, end=3)
    #|}
  expect_failure(
    source, "labelled/optional arguments for impl method 'substring'",
  )
}

///|
test "Bytes::to_unchecked_string without a declaration lowers the zero-argument form" {
  let source =
    #|pub fn whole(bytes : Bytes) -> String {
    #|  bytes.to_unchecked_string()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_string_bytes_substring")
}

///|
test "Bytes::to_unchecked_string on an uppercase constant routes through the generic method chain" {
  // A bare uppercase constant parses as `Constr` with
  // `NoExtraInfo`, the same shape as a zero-argument enum variant.
  // The DotApply `Constr` branch must re-enter the generic method
  // chain for constants, or `HELLO_WORLD.to_unchecked_string(...)`
  // is rejected by the variant/effect-op path before the builtin
  // arms see the labelled arguments.
  let source =
    #|const HELLO_WORLD = b"H\x00e\x00l\x00l\x00o\x00"
    #|pub fn Bytes::to_unchecked_string(
    #|  self : Bytes,
    #|  offset~ : Int32 = 0,
    #|  len? : Int32,
    #|) -> String {
    #|  match len {
    #|    Some(l) => if offset == 0 && l == 5 { "Hello" } else { "" }
    #|    None => ""
    #|  }
    #|}
    #|pub fn sub_string() -> String {
    #|  HELLO_WORLD.to_unchecked_string(offset=0, len=5 * 2)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @Bytes__to_unchecked_string")
  assert_has(ir, "call ptr @Bytes__to_unchecked_string")
}

///|
test "Bytes::to_unchecked_string rejects positional arguments without a declaration" {
  let source =
    #|pub fn bad(bytes : Bytes) -> String {
    #|  bytes.to_unchecked_string(1)
    #|}
  expect_failure(
    source, "'.to_unchecked_string()' takes no arguments in the subset",
  )
}
