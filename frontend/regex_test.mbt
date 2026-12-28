///|
test "regex: lexmatch with literal and wildcard cases lowers" {
  let ir = ir_of(
    (
      #|pub fn classify(s : String) -> Int {
      #|  lexmatch s {
      #|    re"foo" => 1
      #|    re"bar" => 2
      #|    _ => 0
      #|  }
      #|}
    ),
  )
  assert_has(ir, "define i32 @classify(ptr %s)")
  assert_has(ir, "call ptr @regex_match_case(")
  assert_has(ir, "define ptr @regex_match_case(")
}

///|
test "regex: lexmatch with longest and named capture alias" {
  let ir = ir_of(
    (
      #|pub fn split_name(s : String) -> String {
      #|  lexmatch s with longest {
      #|    (re"([a-z]+):" as name, after=rest) => rest.to_owned()
      #|    _ => ""
      #|  }
      #|}
    ),
  )
  assert_has(ir, "define ptr @split_name(ptr %s)")
  assert_has(ir, "call ptr @regex_match_case(")
}

///|
test "regex: =~ search form lowers through the engine" {
  let ir = ir_of(
    (
      #|pub fn is_ident(s : String) -> Bool {
      #|  s =~ re"^[a-z_][a-zA-Z0-9_]*$"
      #|}
    ),
  )
  assert_has(ir, "define i1 @is_ident(ptr %s)")
  assert_has(ir, "call ptr @regex_match_case(")
}

///|
test "regex: lexmatch on StringView scrutinee materializes it" {
  let ir = ir_of(
    (
      #|pub fn first_digit(v : StringView) -> Bool {
      #|  lexmatch v {
      #|    re"[0-9]+" => true
      #|    _ => false
      #|  }
      #|}
    ),
  )
  assert_has(ir, "define i1 @first_digit(ptr %v)")
  assert_has(ir, "call ptr @regex_match_case(")
}

///|
test "regex: unsupported lookahead is rejected at extraction" {
  let err = failure_of(
    (
      #|pub fn bad(s : String) -> Bool {
      #|  s =~ re"foo(?=bar)"
      #|}
    ),
  )
  assert_true(err.contains("lookahead"))
}
