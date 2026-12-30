///|
/// `lexmatch` / `lexscan` (parser `Expr::LexScan`) in the subset:
/// the regex literal compiles to flat `Int32` bytecode executed
/// by the `mb_lexmatch` backtracking VM in `runtime/mb_helpers.c`,
/// and case bodies run with `break` / `continue` wired to the
/// enclosing loops.
test "lexmatch: anchored literal with longest strategy lowers" {
  let source =
    #|fn classify(text : String) -> Int {
    #|  lexmatch text with longest {
    #|    re"^[0-9]+" => 1
    #|    re"^a" => 2
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @classify")
  assert_has(ir, "call i32 @mb_lexmatch(")
  assert_has(ir, "__mb_lex_prog_")
}

///|
test "lexmatch: never-returning catch-all unifies with the result type" {
  let source =
    #|fn[T] panic() -> T = "%panic"
    #|fn parse_int(text : String) -> Int {
    #|  lexmatch text with longest {
    #|    (re"^[0-9]+" as digits) => digits.to_owned().length()
    #|    _ => panic()
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @parse_int")
  assert_has(ir, "call i32 @mb_lexmatch(")
}

///|
test "lexmatch: first-match strategy and captures lower" {
  let source =
    #|fn split_at_plus(text : String) -> String {
    #|  lexmatch text {
    #|    (re"^[0-9]+" as left) + re"\+" + (re"[0-9]+" as right) => {
    #|      left.to_owned() + ":" + right.to_owned()
    #|    }
    #|    _ => ""
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @split_at_plus")
  assert_has(ir, "call i32 @mb_lexmatch(")
}

///|
test "lexmatch: single-char capture binds Char, multi-char binds StringView" {
  let source =
    #|fn first_digit(text : String) -> Int {
    #|  lexmatch text {
    #|    (re"^." as c) => c.to_int()
    #|    _ => -1
    #|  }
    #|}
  let _ = ir_of(source)
  // A multi-char capture used as a StringView must typecheck too.
  let view_source =
    #|fn whole_digits(text : String) -> Int {
    #|  lexmatch text {
    #|    (re"^[0-9]+" as digits) => digits.length()
    #|    _ => -1
    #|  }
    #|}
  let _ = ir_of(view_source)
}

///|
test "lexmatch: before and after bindings lower" {
  let source =
    #|fn around(text : String) -> String {
    #|  lexmatch text {
    #|    (re"ab", before=pre, after=suf) => pre.to_owned() + "|" + suf.to_owned()
    #|    _ => ""
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @around")
  assert_has(ir, "call i32 @mb_lexmatch(")
}

///|
test "lexmatch: case-insensitive group lowers" {
  let source =
    #|fn is_nan(text : String) -> Bool {
    #|  lexmatch text {
    #|    re"^(?i:nan)$" => true
    #|    _ => false
    #|  }
    #|}
  let _ = ir_of(source)
}

///|
test "lexmatch: POSIX classes lower" {
  let source =
    #|fn is_word(text : String) -> Bool {
    #|  lexmatch text {
    #|    re"^[[:word:]]+$" => true
    #|    _ => false
    #|  }
    #|}
  let _ = ir_of(source)
}

///|
test "lexmatch: quantified group and counted quantifier lower" {
  let source =
    #|fn match_repeated(text : String) -> Bool {
    #|  lexmatch text {
    #|    re"^(ab)+$" => true
    #|    re"^[0-9]{2,4}$" => true
    #|    _ => false
    #|  }
    #|}
  let _ = ir_of(source)
}

///|
test "lexmatch: missing catch-all is rejected" {
  let src =
    #|fn f(text : String) -> Int {
    #|  lexmatch text {
    #|    re"^a" => 1
    #|  }
    #|}
  expect_failure(src, "requires a catch-all case")
}

///|
test "lexmatch: catch-all must be last" {
  let src =
    #|fn f(text : String) -> Int {
    #|  lexmatch text {
    #|    _ => 0
    #|    re"^a" => 1
    #|  }
    #|}
  expect_failure(src, "must be the last case")
}

///|
test "lexmatch: \\d escape is rejected with POSIX guidance" {
  // The MoonBit source needs a single backslash before `d` in the
  // regex literal, so the `#|` string carries `\\d`.
  let src =
    #|fn f(text : String) -> Int {
    #|  lexmatch text {
    #|    re"^\d+$" => 1
    #|    _ => 0
    #|  }
    #|}
  expect_failure(
    src, "is not supported in regex literals; use a POSIX character class",
  )
}

///|
test "lexmatch: non-string scrutinee is rejected" {
  let src =
    #|fn f(n : Int) -> Int {
    #|  lexmatch n {
    #|    re"^a" => 1
    #|    _ => 0
    #|  }
    #|}
  expect_failure(src, "lexmatch scrutinee must be a String or StringView")
}

///|
test "lexscan: Scannable receiver lowers with cursor calls" {
  let source =
    #|trait Scannable {
    #|  fn scan_input(Self) -> StringView
    #|  fn scan_cursor(Self) -> Int32
    #|  fn set_scan_cursor(Self, Int32) -> Unit
    #|}
    #|priv struct Cursor {
    #|  mut offset : Int32
    #|  input : StringView
    #|}
    #|impl Scannable for Cursor with fn scan_input(self : Cursor) {
    #|  self.input
    #|}
    #|impl Scannable for Cursor with fn scan_cursor(self : Cursor) {
    #|  self.offset
    #|}
    #|impl Scannable for Cursor with fn set_scan_cursor(self : Cursor, cursor : Int32) {
    #|  self.offset = cursor
    #|}
    #|fn next_word(ctx : Cursor) -> Int {
    #|  lexscan ctx with longest {
    #|    re"^[ \t\r\n]*" + re"[{\[]" => 1
    #|    re"^." => 2
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @next_word")
  assert_has(ir, "call i32 @mb_lexmatch(")
  assert_has(ir, "call i32 @impl_Scannable_Cursor_scan_cursor(")
  assert_has(ir, "call void @impl_Scannable_Cursor_set_scan_cursor(")
}

///|
test "lexscan: non-Scannable receiver is rejected" {
  let src =
    #|priv struct Plain {
    #|  input : StringView
    #|}
    #|fn f(ctx : Plain) -> Int {
    #|  lexscan ctx {
    #|    re"^a" => 1
    #|    _ => 0
    #|  }
    #|}
  expect_failure(src, "does not implement 'Scannable'")
}

///|
test "lexscan: break and continue in case bodies reach enclosing loops" {
  let source =
    #|trait Scannable {
    #|  fn scan_input(Self) -> StringView
    #|  fn scan_cursor(Self) -> Int32
    #|  fn set_scan_cursor(Self, Int32) -> Unit
    #|}
    #|priv struct Cursor {
    #|  mut offset : Int32
    #|  input : StringView
    #|}
    #|impl Scannable for Cursor with fn scan_input(self : Cursor) {
    #|  self.input
    #|}
    #|impl Scannable for Cursor with fn scan_cursor(self : Cursor) {
    #|  self.offset
    #|}
    #|impl Scannable for Cursor with fn set_scan_cursor(self : Cursor, cursor : Int32) {
    #|  self.offset = cursor
    #|}
    #|fn scan_all(ctx : Cursor) -> Int {
    #|  let mut count = 0
    #|  while true {
    #|    lexscan ctx {
    #|      re"^[0-9]+" => {
    #|        count = count + 1
    #|        continue
    #|      }
    #|      _ => break count
    #|    }
    #|  } nobreak {
    #|    count
    #|  }
    #|}
  let _ = ir_of(source)
}

///|
test "lexmatch: regex alternation inside a literal compiles" {
  let source =
    #|fn pick(text : String) -> String {
    #|  lexmatch text {
    #|    (re"^(cat|dog)s?" as word) => word.to_owned()
    #|    _ => ""
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call i32 @mb_lexmatch(")
  assert_has(ir, "__mb_lex_prog_")
}

///|
test "lexmatch: top-level alternation in a literal compiles" {
  let source =
    #|fn pick(text : String) -> Int {
    #|  lexmatch text {
    #|    re"^red|blue" => 1
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call i32 @mb_lexmatch(")
}

///|
test "lexmatch: alternation under a quantifier compiles" {
  let source =
    #|fn pick(text : String) -> Int {
    #|  lexmatch text {
    #|    re"^(ab|cd)+$" => 1
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call i32 @mb_lexmatch(")
}

///|
/// The exact emitted bytecode for `re"^(cat|dog)s?"` under a
/// capture: the group splice, the `?` split's skip target (the
/// instruction after the relocated atom), and the closing
/// capture. Pinned because a `?` skip target landing on the atom
/// itself made the optional suffix loop forever / never skip.
test "lexmatch: alternation with optional suffix emits exact bytecode" {
  let source =
    #|fn pick(text : String) -> String {
    #|  lexmatch text {
    #|    (re"^(cat|dog)s?" as word) => word.to_owned()
    #|    _ => ""
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(
    ir,
    "[i32 9, i32 0, i32 5, i32 3, i32 6, i32 14, i32 0, i32 99, i32 0, " +
    "i32 97, i32 0, i32 116, i32 4, i32 20, i32 0, i32 100, i32 0, " +
    "i32 111, i32 0, i32 103, i32 3, i32 23, i32 25, i32 0, i32 115, " +
    "i32 9, i32 0, i32 10]",
  )
}

///|
/// A `*` loop jumps back to its SPLIT, not the atom: each
/// iteration must push a fresh exit frame, or the second
/// iteration falls through to the continuation and patterns
/// like `^[a-z]*$` reject every multi-character input.
test "lexmatch: star loop jumps back to the split" {
  let source =
    #|fn pick(text : String) -> Bool {
    #|  text =~ re"^[a-z]*$"
    #|}
  let ir = ir_of(source)
  assert_has(
    ir,
    "[i32 5, i32 3, i32 4, i32 13, i32 2, i32 0, i32 1, i32 97, " +
    "i32 122, i32 -1, i32 -1, i32 4, i32 1, i32 6, i32 10]",
  )
}

///|
/// A bare `?` at the start of a program: skip target is the
/// continuation right after the atom.
test "lexmatch: bare optional emits exact bytecode" {
  let source =
    #|fn pick(text : String) -> Int {
    #|  lexmatch text {
    #|    re"^a?" => 1
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "[i32 5, i32 3, i32 4, i32 6, i32 0, i32 97, i32 10]")
}

///|
/// An alternation that is the last thing in a group: the branch
/// JMPs and the split's second target land on the continuation
/// just past the group (the `from + length` boundary of
/// `shift_target`).
test "lexmatch: trailing alternation emits exact bytecode" {
  let source =
    #|fn pick(text : String) -> Int {
    #|  lexmatch text {
    #|    re"^(a|b)$" => 1
    #|    _ => 0
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(
    ir,
    "[i32 5, i32 3, i32 4, i32 8, i32 0, i32 97, i32 4, i32 10, " +
    "i32 0, i32 98, i32 6, i32 10]",
  )
}
