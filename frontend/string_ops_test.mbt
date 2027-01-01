///|
/// String `find`/`index_of`, `split`, `trim`, `to_lower`/`to_upper`
/// lowering tests. The dual-arch acceptance rows in `c/expected.txt`
/// carry the hand-computed numeric expectations; these tests pin the
/// IR shape (runtime helper calls, `Option[Int]` materialization for
/// `find`) and the rejection rules. Core semantics were checked
/// against `moonbitlang/core` HEAD: `find` returns `Int?` (UTF-16
/// code units, empty needle matches at 0), `split` returns
/// `Iter[StringView]` here collected into `Array[String]`, `trim`
/// takes a labelled `chars~` (default `"\t\n\r "`) and returns a
/// `StringView` here materialized as a fresh `String`, and
/// `to_lower`/`to_upper` fold ASCII letters only.
test "String::find and index_of lower through mb_string_index_of" {
  let source =
    #|fn find_world() -> Int {
    #|  match "hello world".find("world") {
    #|    Some(i) => i
    #|    None => -1
    #|  }
    #|}
    #|fn find_missing() -> Int {
    #|  match "hello".index_of("z") {
    #|    Some(i) => i
    #|    None => -1
    #|  }
    #|}
    #|fn find_empty() -> Int {
    #|  match "hello".find("") {
    #|    Some(i) => i
    #|    None => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call i32 @mb_string_index_of(ptr")
  assert_has(ir, "call ptr @mb_regular_make_raw_tagged")
  assert_has(ir, "string_find_some")
  assert_has(ir, "string_find_none")
  assert_has(ir, "string_find_merge")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "String::split lowers through mb_string_split" {
  let source =
    #|fn split_csv() -> Int {
    #|  let parts = "a,b,c".split(",")
    #|  parts.length()
    #|}
    #|fn split_first() -> Int {
    #|  let parts = "a,b,c".split(",")
    #|  parts[0].length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_string_split(ptr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "String::trim lowers through mb_string_trim with default and labelled chars" {
  let source =
    #|fn trim_default() -> Int {
    #|  "  hello  ".trim().length()
    #|}
    #|fn trim_chars() -> Int {
    #|  "xyhelloxy".trim(chars="xy").length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_string_trim(ptr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "String::to_lower and to_upper lower through mb_string_case_fold" {
  let source =
    #|fn lower_len() -> Int {
    #|  "HeLLo".to_lower().length()
    #|}
    #|fn upper_len() -> Int {
    #|  "HeLLo".to_upper().length()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call ptr @mb_string_case_fold(ptr")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "StringView::find delegates through the declared method" {
  // `String::find` is `self[:].find(str)` in core; the
  // `StringView` receiver reaches `SStringFind` and must route
  // through the declared `StringView::find` body instead of the
  // String-only intrinsic rejection.
  let ir = ir_of(
    (
      #|pub fn StringView::find(self : StringView, str : StringView) -> Int32? {
      #|  Some(0)
      #|}
      #|pub fn String::find(self : String, str : StringView) -> Int32? {
      #|  self[:].find(str)
      #|}
      #|fn use_find(s : String, pat : StringView) -> Int32 {
      #|  match s.find(pat) {
      #|    Some(v) => v
      #|    None => -1
      #|  }
      #|}
    ),
  )
  assert_has(ir, "define ptr @String__find")
  assert_has(ir, "define ptr @StringView__find")
}

///|
test "match String case bodies coerce to a StringView expectation" {
  // Core `StringView::repeat`: `0 => ""` and `buf.to_string()`
  // produce `String` bodies in a `-> StringView` function; the
  // match arm now coerces them to whole-string views, mirroring
  // the function-body coercion, instead of failing the
  // `match case bodies` unification.
  let ir = ir_of(
    (
      #|fn StringView::repeat(self : StringView, n : Int32) -> StringView {
      #|  match n {
      #|    _..<0 => abort("negative repeat count")
      #|    0 => ""
      #|    1 => self
      #|    _ => {
      #|      let len = self.length()
      #|      let total = len * n
      #|      guard len == 0 || total / n == len else { abort("repeat result too large") }
      #|      let buf = StringBuilder(capacity=total)
      #|      let str = self.to_owned()
      #|      for _ in 0..<n { buf.write_string(str) }
      #|      buf.to_string()
      #|    }
      #|  }
      #|}
    ),
  )
  assert_has(ir, "define ptr @StringView__repeat")
  let _ = riscv_of(
    (
      #|fn StringView::repeat(self : StringView, n : Int32) -> StringView {
      #|  match n {
      #|    0 => ""
      #|    _ => self
      #|  }
      #|}
    ),
  )
  let _ = aarch64_of(
    (
      #|fn StringView::repeat(self : StringView, n : Int32) -> StringView {
      #|  match n {
      #|    0 => ""
      #|    _ => self
      #|  }
      #|}
    ),
  )
  // The established first-case type also counts: a `String` body
  // following a `StringView` body in a match whose enclosing
  // context gave no expectation (e.g. a nested match) coerces
  // the same way instead of failing `match case bodies`.
  let ir_nested = ir_of(
    (
      #|fn pick(n : Int32, v : StringView) -> StringView {
      #|  match n {
      #|    0 => ""
      #|    _ => v
      #|  }
      #|}
      #|fn pick_nested(n : Int32, m : Int32, v : StringView) -> StringView {
      #|  match n {
      #|    0 => match m { 0 => v; _ => "" }
      #|    _ => v
      #|  }
      #|}
    ),
  )
  assert_has(ir_nested, "define ptr @pick_nested")
}

test "if branches coerce String against a StringView expectation" {
  // Core `StringView::replace_all`: the outer `if old_len == 0`
  // then-branch is `buf.to_string()` (`String`) while the else
  // branch is a nested `if ... is Some { for ... nobreak {
  // buf.to_string() } } else { self }`. The `SIf` then-first path
  // used to check the then-branch unhinted and seed the else
  // branch with `Some(ResString)`, so the nested branches failed
  // with `match case bodies: branches have incompatible types
  // String and StringView`; the then-branch now wraps as a
  // whole-string view and the else branch is checked under the
  // enclosing `StringView` expectation.
  let source =
    (
      #|pub fn StringView::find(self : StringView, str : StringView) -> Int32? {
      #|  Some(0)
      #|}
      #|fn replace_all(self : StringView, old : StringView, new : StringView) -> StringView {
      #|  let len = self.length()
      #|  let buf = StringBuilder(capacity=len)
      #|  let old_len = old.length()
      #|  let new_owned = new.to_owned()
      #|  if old_len == 0 {
      #|    buf.write_string(new_owned)
      #|    buf.to_string()
      #|  } else {
      #|    let first_end = self.find(old)
      #|    if first_end is Some(end) {
      #|      for view = self, end = end {
      #|        buf.write_string(new_owned)
      #|        continue view, end
      #|      }
      #|      buf.to_string()
      #|    } else {
      #|      self
      #|    }
      #|  }
      #|}
    )
  let ir = ir_of(source)
  assert_has(ir, "define ptr @replace_all")
  let _ = riscv_of(
    (
      #|pub fn StringView::find(self : StringView, str : StringView) -> Int32? {
      #|  Some(0)
      #|}
      #|fn replace_all(s : StringView, old : StringView, new : StringView) -> StringView {
      #|  let len = s.length()
      #|  let buf = StringBuilder(capacity=len)
      #|  let old_len = old.length()
      #|  let new_owned = new.to_owned()
      #|  if old_len == 0 {
      #|    buf.write_string(new_owned)
      #|    buf.to_string()
      #|  } else {
      #|    let first_end = s.find(old)
      #|    if first_end is Some(end) {
      #|      buf.to_string()
      #|    } else {
      #|      s
      #|    }
      #|  }
      #|}
    ),
  )
  let _ = aarch64_of(
    (
      #|pub fn StringView::find(self : StringView, str : StringView) -> Int32? {
      #|  Some(0)
      #|}
      #|fn replace_all(s : StringView, old : StringView, new : StringView) -> StringView {
      #|  let len = s.length()
      #|  let buf = StringBuilder(capacity=len)
      #|  let old_len = old.length()
      #|  let new_owned = new.to_owned()
      #|  if old_len == 0 {
      #|    buf.write_string(new_owned)
      #|    buf.to_string()
      #|  } else {
      #|    let first_end = s.find(old)
      #|    if first_end is Some(end) {
      #|      buf.to_string()
      #|    } else {
      #|      s
      #|    }
      #|  }
      #|}
    ),
  )
  // A `StringView` branch against a `String` expectation stays an
  // error (the wrap is one-way).
  expect_failure(
    (
      #|fn f(s : StringView) -> String {
      #|  if true { s } else { "x" }
      #|}
    ),
    "if branches: branches have incompatible types StringView and String",
  )
}

test "new string operations reject bad receivers, arguments and shapes" {
  let bad_find_receiver =
    #|fn bad_find_receiver() -> Int {
    #|  match [1].find(1) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
  expect_failure(bad_find_receiver, "'.find()' target: expected a String")
  let bad_find_arg =
    #|fn bad_find_arg() -> Int {
    #|  match "hello".find(42) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
  expect_failure(bad_find_arg, "'.find()' argument must be a String")
  let bad_split_receiver =
    #|fn bad_split_receiver() -> Int {
    #|  [1].split(",").length()
    #|}
  expect_failure(bad_split_receiver, "'.split()' target: expected a String")
  let bad_split_arg =
    #|fn bad_split_arg() -> Int {
    #|  "hello".split(42).length()
    #|}
  expect_failure(bad_split_arg, "'.split()' argument must be a String")
  let bad_trim_receiver =
    #|fn bad_trim_receiver() -> Int {
    #|  [1].trim().length()
    #|}
  expect_failure(bad_trim_receiver, "'.trim()' target: expected a String")
  let bad_trim_arg =
    #|fn bad_trim_arg() -> Int {
    #|  "hello".trim(chars=42).length()
    #|}
  expect_failure(bad_trim_arg, "'.trim()' 'chars~' argument must be a String")
  let bad_case_receiver =
    #|fn bad_case_receiver() -> Int {
    #|  [1].to_lower().length()
    #|}
  expect_failure(bad_case_receiver, "'.to_lower()' target: expected a String")
  let bad_case_arg =
    #|fn bad_case_arg() -> Int {
    #|  "hello".to_upper(1).length()
    #|}
  expect_failure(bad_case_arg, "'.to_upper' takes no arguments")
}

///|
test "String comparisons lower through mb_string_compare" {
  let source =
    #|fn cmp_all(a : String, b : String) -> Int {
    #|  let eq = a == b
    #|  let ne = a != b
    #|  let lt = a < b
    #|  let le = a <= b
    #|  let gt = a > b
    #|  let ge = a >= b
    #|  if eq && ne && lt && le && gt && ge { 1 } else { 0 }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call i32 @mb_string_compare(ptr")
  // The i32 result is sign-extended before the icmp so the aarch64
  // backend (which widens i32 operands to 64-bit registers without
  // preserving sign) still sees -1 as negative.
  assert_has(ir, "sext i32 %")
  assert_has(ir, "icmp eq i64")
  assert_has(ir, "icmp ne i64")
  assert_has(ir, "icmp slt i64")
  assert_has(ir, "icmp sle i64")
  assert_has(ir, "icmp sgt i64")
  assert_has(ir, "icmp sge i64")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "String comparisons reject non-String operands" {
  expect_failure(
    "fn f(a : String, b : Int) -> Bool { a < b }", "right operand of '<': expected String, found Int",
  )
  expect_failure(
    "fn f(a : Int, b : String) -> Bool { a < b }", "operand of '<': expected Int, found String",
  )
  expect_failure(
    "fn f(a : String, b : Int) -> Bool { a == b }", "right operand of '==': expected String, found Int",
  )
}

///|
test "StringView == and != compare window contents through mb_string_range_equal" {
  // Core `Eq for StringView` compares window contents (length
  // first, then code units), not view identity.
  let source =
    #|fn eq_views(a : StringView, b : StringView) -> Bool {
    #|  a == b
    #|}
    #|fn ne_views(a : StringView, b : StringView) -> Bool {
    #|  a != b
    #|}
  let ir = ir_of(source)
  assert_has(ir, "call i1 @mb_string_range_equal(ptr")
  assert_has(ir, "stringview_eq_equal")
  assert_has(ir, "stringview_eq_diff")
  assert_has(ir, "stringview_eq_merge")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "StringView::contains delegates through the declared method" {
  // `String::contains` is `self[:].contains(str)` in core; the
  // `StringView` receiver reaches `SContains` and must route
  // through the declared `StringView::contains` body instead of
  // the String-only intrinsic rejection.
  let ir = ir_of(
    (
      #|pub fn StringView::contains(self : StringView, str : StringView) -> Bool {
      #|  true
      #|}
      #|pub fn String::contains(self : String, str : StringView) -> Bool {
      #|  self[:].contains(str)
      #|}
      #|fn use_contains(s : String, pat : StringView) -> Bool {
      #|  s.contains(pat)
      #|}
    ),
  )
  assert_has(ir, "define i1 @String__contains")
  assert_has(ir, "define i1 @StringView__contains")
}

///|
test "StringView array patterns bind Char elements and StringView rests" {
  // Core's `StringView::trim_start_with_chars` / `contains_any`
  // shapes: `[c, .. rest]` and `[.. rest, c]` decode one code
  // point (a surrogate pair consumes two UTF-16 units) into a
  // `Char`, and the rest binder is a remaining `StringView`.
  let source =
    #|fn trim_head(s : StringView) -> StringView {
    #|  for x = s {
    #|    match x {
    #|      [] as v => break v
    #|      [c, .. rest] as v =>
    #|        if c == ' ' {
    #|          continue rest
    #|        } else {
    #|          break v
    #|        }
    #|    }
    #|  }
    #|}
    #|fn trim_tail(s : StringView) -> StringView {
    #|  for x = s {
    #|    match x {
    #|      [] as v => break v
    #|      [.. rest, c] as v =>
    #|        if c == ' ' {
    #|          continue rest
    #|        } else {
    #|          break v
    #|        }
    #|    }
    #|  }
    #|}
    #|fn single_char(s : StringView) -> Bool {
    #|  match s {
    #|    [] => false
    #|    [c] => c == 'x'
    #|    _ => true
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @trim_head(ptr %s)")
  assert_has(ir, "define ptr @trim_tail(ptr %s)")
  assert_has(ir, "define i1 @single_char(ptr %s)")
  assert_has(ir, "sv_pat_pair")
  assert_has(ir, "sv_pat_back_pair")
  assert_has(ir, "sv_pat_meet_ok")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "StringView equality rejects a non-StringView right operand" {
  expect_failure(
    "fn f(a : StringView, b : String) -> Bool { a == b }",
    "right operand of '==': expected StringView, found String",
  )
  expect_failure(
    "fn f(a : StringView, b : Int) -> Bool { a != b }",
    "right operand of '!=': expected StringView, found Int",
  )
}
