///|
/// `inspect`'s `content~` accepts a multiline string literal
/// (`#|...|`) as well as a plain string: the constant-string fold
/// joins the literal parts (no holes in the expected output).
test "inspect content accepts a multiline string literal" {
  let source =
    #|test "multiline content" {
    #|  inspect(
    #|    "built",
    #|    content=(
    #|      #|1
    #|      #|2
    #|      #|3
    #|      #|
    #|    ),
    #|  )
    #|}
  let _ = ir_of(source)
}

///|
test "inspect content rejects a dynamic value" {
  expect_failure(
    (
      #|fn check(x : String) -> Unit {
      #|  inspect(x, content=x)
      #|}
    ),
    "'inspect' 'content~' must be a string literal in the subset",
  )
}
