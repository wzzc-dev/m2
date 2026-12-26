test "lexmatch-basic" {
  let source =
    #|pub fn parse(s : String) -> StringView? {
    #|  lexmatch s {
    #|    re"^[0-9]+" as digits => Some(digits)
    #|    _ => None
    #|  }
    #|}
  let _ = ir_of(source)
}

test "lexscan-scannable-impl" {
  let source =
    #|struct Parser {
    #|  input : StringView
    #|  mut offset : Int32
    #|}
    #|pub trait Scannable {
    #|  fn scan_input(Self) -> StringView
    #|  fn scan_cursor(Self) -> Int32
    #|  fn set_scan_cursor(Self, Int32) -> Unit
    #|}
    #|pub impl Scannable for Parser with fn scan_input(self) {
    #|  self.input
    #|}
    #|pub impl Scannable for Parser with fn scan_cursor(self) {
    #|  self.offset
    #|}
    #|pub impl Scannable for Parser with fn set_scan_cursor(self, cursor) {
    #|  self.offset = cursor
    #|}
    #|pub fn Parser::word(self : Parser) -> StringView? {
    #|  lexscan self {
    #|    re"^[a-z]+" as word => Some(word)
    #|    _ => None
    #|  }
    #|}
    #|fn main() -> Int32 { 0 }
  let _ = ir_of(source)
}

test "lexscan-protocol-shape" {
  let source =
    #|struct Lexbuf {
    #|  mut cursor : Int32
    #|  mut retained_from : Int32
    #|  mut eof : Bool
    #|}
    #|pub fn Lexbuf::__get_cursor(self : Lexbuf) -> Int32 { self.cursor }
    #|pub fn Lexbuf::__buffer_end(self : Lexbuf) -> Int32 { 0 }
    #|pub fn Lexbuf::__eof_reached(self : Lexbuf) -> Bool { self.eof }
    #|pub fn Lexbuf::__unsafe_code_unit_at(self : Lexbuf, position : Int32) -> Int32 { 0 }
    #|pub fn Lexbuf::__advance(self : Lexbuf, count : Int32) -> Unit { self.cursor += count }
    #|pub fn Lexbuf::__retain_from_cursor(self : Lexbuf) -> Unit { self.retained_from = self.cursor }
    #|pub fn Lexbuf::__get_stringview(self : Lexbuf, start : Int32, end : Int32) -> StringView { "".get_view().unwrap() }
    #|pub fn Lexbuf::__commit_to(self : Lexbuf, position : Int32) -> Unit { self.cursor = position }
    #|pub fn Lexbuf::__refill(self : Lexbuf) -> Unit { self.eof = true }
    #|pub fn Lexbuf::read_line(self : Lexbuf) -> StringView? {
    #|  lexscan self {
    #|    (re"^[^\n]*" as line) + re"\n" => Some(line)
    #|    _ => None
    #|  }
    #|}
    #|fn main() -> Int32 { 0 }
  let _ = ir_of(source)
}
