///|
pub fn parse_smoke(source : String) -> Int32 {
  let (impls, reports) = @parser.parse_string(source)
  ignore(reports)
  impls.length()
}
