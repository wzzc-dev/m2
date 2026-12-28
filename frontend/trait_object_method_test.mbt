///|
/// A trait-object receiver (`&Logger::write_object`) extracts as a
/// `Type::method` whose first parameter is the object type, and dot
/// calls on a `ResObject` receiver dispatch through `builtin_methods`.
test "&Logger::write_object extracts as a trait-object Type::method" {
  let source =
    #|trait Logger {
    #|  fn write_string(Self, String) -> Unit
    #|}
    #|pub fn[Obj : Show] &Logger::write_object(self : &Logger, obj : Obj) -> Unit {
    #|  obj.output(self)
    #|}
  let _ = ir_of(source)
}

///|
test "&Logger::write_object rejects a non-object first parameter" {
  expect_failure(
    (
      #|trait Logger {
      #|  fn write_string(Self, String) -> Unit
      #|}
      #|pub fn &Logger::write_object(self : String, obj : String) -> Unit {
      #|  ()
      #|}
    ),
    "first parameter must be '&Logger'",
  )
}
