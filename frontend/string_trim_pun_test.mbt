///|
/// `String::trim` forwards `chars~` as a pun (`self[:].trim(chars~)`)
/// and `StringView::trim` accepts a `StringView` receiver and
/// `StringView` chars; both spellings route through `SStringTrim`.
test "trim accepts a chars~ pun on a StringView receiver" {
  let source =
    #|pub fn String::trim(
    #|  self : String,
    #|  chars~ : StringView = "\t\n\r ",
    #|) -> String {
    #|  self[:].trim(chars~)
    #|}
    #|fn main {
    #|  inspect("hello".trim(chars="h"), content="ello")
    #|  inspect("  hello  ".trim(), content="hello")
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @String__trim")
  assert_has(ir, "call ptr @mb_string_trim")
}

///|
test "bounded String slice is still rejected" {
  expect_failure(
    (
      #|fn main {
      #|  let _ = "hello"[1:3]
      #|}
    ),
    "bounded String slices are not supported in the subset",
  )
}
