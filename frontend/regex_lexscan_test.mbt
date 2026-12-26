///|
test "anchored regex subset compiles" {
  let ir = ir_of(
    #|fn is_key(s : String) -> Bool { s =~ re"^[a-z_][a-zA-Z0-9_]*$" }
    #|fn digits(s : String) -> Bool { s =~ re"^[0-9]{1,4}$" }
    #|fn either(s : String) -> Bool { s =~ re"^(ab|cd)+$" }
    #|fn exact(s : String) -> Bool { s =~ re"^ab{2}$" }
    ,
  )
  assert_has(ir, "define i1 @is_key")
  assert_has(ir, "define i1 @digits")
  assert_has(ir, "define i1 @either")
  assert_has(ir, "define i1 @exact")
}

///|
test "lexscan with alias and wildcard compiles" {
  let ir = ir_of(
    #|struct Scanner { input : StringView; mut offset : Int32 }
    #|trait Scannable {
    #|  fn scan_input(Self) -> StringView
    #|  fn scan_cursor(Self) -> Int32
    #|  fn set_scan_cursor(Self, Int32) -> Unit
    #|}
    #|impl Scannable for Scanner with fn scan_input(self) { self.input }
    #|impl Scannable for Scanner with fn scan_cursor(self) { self.offset }
    #|impl Scannable for Scanner with fn set_scan_cursor(self, cursor) {
    #|  self.offset = cursor
    #|}
    #|fn word(s : Scanner) -> StringView? {
    #|  lexscan s {
    #|    re"^[a-z]+" as w => Some(w)
    #|    _ => None
    #|  }
    #|}
    ,
  )
  assert_has(ir, "define")
}

///|
test "lexscan with longest strategy compiles" {
  let ir = ir_of(
    #|struct Scanner { input : StringView; mut offset : Int32 }
    #|trait Scannable {
    #|  fn scan_input(Self) -> StringView
    #|  fn scan_cursor(Self) -> Int32
    #|  fn set_scan_cursor(Self, Int32) -> Unit
    #|}
    #|impl Scannable for Scanner with fn scan_input(self) { self.input }
    #|impl Scannable for Scanner with fn scan_cursor(self) { self.offset }
    #|impl Scannable for Scanner with fn set_scan_cursor(self, cursor) {
    #|  self.offset = cursor
    #|}
    #|fn longest(s : Scanner) -> StringView? {
    #|  lexscan s with longest {
    #|    re"^[a-z]+" as w => Some(w)
    #|    re"^[a-z][a-z]*" as w => Some(w)
    #|    _ => None
    #|  }
    #|}
    ,
  )
  assert_has(ir, "define")
}

///|
test "lexscan with concatenated patterns compiles" {
  let ir = ir_of(
    #|struct Scanner { input : StringView; mut offset : Int32 }
    #|trait Scannable {
    #|  fn scan_input(Self) -> StringView
    #|  fn scan_cursor(Self) -> Int32
    #|  fn set_scan_cursor(Self, Int32) -> Unit
    #|}
    #|impl Scannable for Scanner with fn scan_input(self) { self.input }
    #|impl Scannable for Scanner with fn scan_cursor(self) { self.offset }
    #|impl Scannable for Scanner with fn set_scan_cursor(self, cursor) {
    #|  self.offset = cursor
    #|}
    #|fn num(s : Scanner) -> StringView? {
    #|  lexscan s {
    #|    (re"-?[0-9]+" + re"(\.[0-9]+)?") as n => Some(n)
    #|    _ => None
    #|  }
    #|}
    ,
  )
  assert_has(ir, "define")
}

///|
test "lexmatch searches and binds before and after compiles" {
  let ir = ir_of(
    #|fn split_at(s : StringView) -> (StringView, StringView) {
    #|  lexmatch s {
    #|    (re"@", before=ui, after=hp) => (ui, hp)
    #|    _ => (s, s)
    #|  }
    #|}
    ,
  )
  assert_has(ir, "define")
}

///|
test "lexmatch anchored case-insensitive end-anchored compiles" {
  let ir = ir_of(
    #|fn parse_bool(s : StringView) -> Bool {
    #|  lexmatch s with longest {
    #|    re"^(true|TRUE|True|t|T|1)$" => true
    #|    re"^(?i:nan)$" => false
    #|    _ => false
    #|  }
    #|}
    ,
  )
  assert_has(ir, "define")
}

///|
test "lexmatch hex prefix with after binding compiles" {
  let ir = ir_of(
    #|fn hex_prefix(s : StringView) -> StringView {
    #|  lexmatch s with longest {
    #|    (re"^0[xX]", after=rest) => rest
    #|    _ => s
    #|  }
    #|}
    ,
  )
  assert_has(ir, "define")
}

///|
test "Array of Bytes field and literal compiles" {
  let ir = ir_of(
    #|struct Holder { mut chunks : Array[Bytes] }
    #|fn fill() -> Int {
    #|  let mut chunks : Array[Bytes] = []
    #|  chunks.push(b"ab")
    #|  chunks.length()
    #|}
    ,
  )
  assert_has(ir, "define")
}

///|
test "record patterns with pun, explicit and rest compile" {
  let ir = ir_of(
    #|struct NumResult { value : Double; repr : String? }
    #|fn pick(r : NumResult) -> Double {
    #|  let { value, repr } = r
    #|  match repr {
    #|    Some(s) => value + s.length().to_double()
    #|    None => value
    #|  }
    #|}
    #|fn first_only(r : NumResult) -> Double {
    #|  match r {
    #|    { value: v, .. } => v
    #|  }
    #|}
    ,
  )
  assert_has(ir, "define")
}
