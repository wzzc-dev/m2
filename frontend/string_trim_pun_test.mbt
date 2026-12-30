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
/// Bounded String slices are core's `String::clamped_view` /
/// `StringView::clamped_view` alias: `s[a:b]` clamps the range
/// into the string (never traps), snapping a cut that would split
/// a surrogate pair inward, and yields a `StringView`. The
/// unguarded `s[:]` still takes the whole-string `StringView`
/// fast path.
test "bounded String slices route to the clamped StringView" {
  let source =
    #|fn main {
    #|  let v = "hello"[1:3]
    #|  let w = "hello"[:2]
    #|  let x = "hello"[3:]
    #|  let _ = v.to_owned()
    #|  let _ = w.to_owned()
    #|  let _ = x.to_owned()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_regular_make_raw")
}
