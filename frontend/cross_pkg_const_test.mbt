///|
/// Cross-package constant folding in `const`/`let` initializers
/// (#381): a top-level `const`/`let` initializer may mention an
/// imported package's `pub const`/`pub let` (`@alias.NAME`, or a
/// `using @alias { NAME }` bare name). Extraction defers such
/// declarations (`raw_init`), and `check_program_with_imports`
/// folds them against the imported package's already-folded
/// literals plus local constants, in dependency order. The folded
/// literal joins the main package's constant table, so use sites
/// re-lookup the folded value exactly as for local constants.
let cross_pkg_const_source : String =
  #|pub const BASE : Int = 40
  #|pub const DERIVED : Int = BASE + 2
  #|pub const GREETING : String = "hi"
  #|pub const ENABLED : Bool = true
  #|pub const NEG : Int = -3
  #|pub const PI_F : Float = 2.5F
  #|pub const MARK : Char = 'k'
  #|pub const MAGIC_BYTE : Byte = b'Z'
  #|pub const MAGIC : Bytes = b"XY"
  #|pub let offset : Int = 6 * 7
  #|const SECRET : Int = 7
  #|pub fn use_derived() -> Int {
  #|  DERIVED
  #|}

///|
fn cross_pkg_ir(
  source : String,
  sources : Map[String, String],
) -> String raise Failure {
  @frontend.compile_ir_with_imports(source, sources).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn cross_pkg_failure(
  source : String,
  sources : Map[String, String],
) -> String raise Failure {
  let extracted : String? = try {
    let _ = @frontend.compile_ir_with_imports(source, sources)
    None
  } catch {
    FrontendError(message) => Some(message)
  }
  match extracted {
    Some(message) => message
    None =>
      fail("expected FrontendError, but compilation succeeded for:\n" + source)
  }
}

///|
test "cross_pkg_const: main const over qualified imported const folds" {
  let source =
    #|import { "pkg" @pkg }
    #|const ANSWER : Int = @pkg.BASE + 2
    #|fn use_answer() -> Int {
    #|  ANSWER
    #|}
  let ir = cross_pkg_ir(source, Map([("pkg", cross_pkg_const_source)]))
  assert_not_has(ir, "ANSWER")
  assert_has(ir, "i32 42")
}

///|
test "cross_pkg_const: derived imported const folds through its own dependency" {
  let source =
    #|import { "pkg" @pkg }
    #|const ANSWER : Int = @pkg.DERIVED * 2
    #|fn use_answer() -> Int {
    #|  ANSWER
    #|}
  let ir = cross_pkg_ir(source, Map([("pkg", cross_pkg_const_source)]))
  assert_not_has(ir, "ANSWER")
  assert_has(ir, "i32 84")
}

///|
test "cross_pkg_const: string and bool cross-package references fold" {
  let source =
    #|import { "pkg" @pkg }
    #|const LABEL : String = @pkg.GREETING + "!"
    #|const FLAG : Bool = !@pkg.ENABLED
    #|fn use_label() -> String {
    #|  LABEL
    #|}
    #|fn use_flag() -> Bool {
    #|  FLAG
    #|}
  let ir = cross_pkg_ir(source, Map([("pkg", cross_pkg_const_source)]))
  assert_not_has(ir, "LABEL")
  assert_not_has(ir, "FLAG")
  // "hi!" is UTF-16 units 104, 105, 33.
  assert_has(ir, "i32 3")
  assert_has(ir, "store i16 104")
  assert_has(ir, "store i16 105")
  assert_has(ir, "store i16 33")
  assert_has(ir, "i1 false")
}

///|
test "cross_pkg_const: negated imported constant folds" {
  let source =
    #|import { "pkg" @pkg }
    #|const DOWN : Int = -@pkg.BASE
    #|const UP : Int = -@pkg.NEG
    #|fn use_down() -> Int {
    #|  DOWN
    #|}
    #|fn use_up() -> Int {
    #|  UP
    #|}
  let ir = cross_pkg_ir(source, Map([("pkg", cross_pkg_const_source)]))
  assert_not_has(ir, "DOWN")
  assert_not_has(ir, "UP")
  assert_has(ir, "-40")
  assert_has(ir, "i32 3")
}

///|
test "cross_pkg_const: float, char, byte and bytes cross-package references fold" {
  let source =
    #|import { "pkg" @pkg }
    #|const F : Float = @pkg.PI_F
    #|const C : Char = @pkg.MARK
    #|const B : Byte = @pkg.MAGIC_BYTE
    #|const M : Bytes = @pkg.MAGIC
    #|fn use_f() -> Float {
    #|  F
    #|}
    #|fn use_c() -> Char {
    #|  C
    #|}
    #|fn use_b() -> Byte {
    #|  B
    #|}
    #|fn use_m() -> Bytes {
    #|  M
    #|}
  let ir = cross_pkg_ir(source, Map([("pkg", cross_pkg_const_source)]))
  assert_not_has(ir, "PI_F")
  assert_has(ir, "define float @use_f")
  // 'k' is code point 107, b'Z' is 90; Bytes elements are stored
  // as i8 (88, 89).
  assert_has(ir, "i32 107")
  assert_has(ir, "i32 90")
  assert_has(ir, "store i8 88")
  assert_has(ir, "store i8 89")
}

///|
test "cross_pkg_const: deferred const chains with local constants in dependency order" {
  let source =
    #|import { "pkg" @pkg }
    #|const LATER : Int = EARLIER + 1
    #|const ANSWER : Int = @pkg.BASE + LATER
    #|const EARLIER : Int = 2
    #|fn use_answer() -> Int {
    #|  ANSWER
    #|}
  let ir = cross_pkg_ir(source, Map([("pkg", cross_pkg_const_source)]))
  assert_not_has(ir, "ANSWER")
  assert_not_has(ir, "LATER")
  assert_has(ir, "i32 43")
}

///|
test "cross_pkg_const: deferred const referencing another deferred const folds" {
  let source =
    #|import { "pkg" @pkg }
    #|const SECOND : Int = FIRST + 1
    #|const FIRST : Int = @pkg.BASE + 1
    #|fn use_second() -> Int {
    #|  SECOND
    #|}
  let ir = cross_pkg_ir(source, Map([("pkg", cross_pkg_const_source)]))
  assert_not_has(ir, "SECOND")
  assert_has(ir, "i32 42")
}

///|
test "cross_pkg_const: using-bound imported const folds" {
  let source =
    #|import { "pkg" @pkg }
    #|using @pkg { BASE }
    #|const ANSWER : Int = BASE + 2
    #|fn use_answer() -> Int {
    #|  ANSWER
    #|}
  let ir = cross_pkg_ir(source, Map([("pkg", cross_pkg_const_source)]))
  assert_not_has(ir, "ANSWER")
  assert_has(ir, "i32 42")
}

///|
test "cross_pkg_const: local let over imported pub let folds" {
  let source =
    #|import { "pkg" @pkg }
    #|let shifted : Int = @pkg.offset + 1
    #|fn use_shifted() -> Int {
    #|  shifted
    #|}
  let ir = cross_pkg_ir(source, Map([("pkg", cross_pkg_const_source)]))
  assert_not_has(ir, "@__mb_top_let_shifted")
  assert_has(ir, "i32 43")
}

///|
test "cross_pkg_const: local const referencing imported pub let is rejected" {
  let message = cross_pkg_failure(
    (
      #|import { "pkg" @pkg }
      #|const ANSWER : Int = @pkg.offset + 1
      #|fn use_answer() -> Int {
      #|  ANSWER
      #|}
    ),
    Map([("pkg", cross_pkg_const_source)]),
  )
  assert_true(
    message.contains("unresolved constant reference".to_string_view()),
  )
}

///|
test "cross_pkg_const: cycle between deferred consts is rejected" {
  let message = cross_pkg_failure(
    (
      #|import { "pkg" @pkg }
      #|const A : Int = B + 1
      #|const B : Int = A + 1
      #|fn use_a() -> Int {
      #|  A
      #|}
    ),
    Map([("pkg", cross_pkg_const_source)]),
  )
  assert_true(
    message.contains("unresolved constant reference".to_string_view()),
  )
}

///|
test "cross_pkg_const: cycle through an imported constant is rejected" {
  let message = cross_pkg_failure(
    (
      #|import { "pkg" @pkg }
      #|const A : Int = @pkg.BASE + B
      #|const B : Int = A + 1
      #|fn use_a() -> Int {
      #|  A
      #|}
    ),
    Map([("pkg", cross_pkg_const_source)]),
  )
  assert_true(
    message.contains("unresolved constant reference".to_string_view()),
  )
}

///|
test "cross_pkg_const: reference to a non-pub imported constant is rejected" {
  let message = cross_pkg_failure(
    (
      #|import { "pkg" @pkg }
      #|const ANSWER : Int = @pkg.SECRET + 1
      #|fn use_answer() -> Int {
      #|  ANSWER
      #|}
    ),
    Map([("pkg", cross_pkg_const_source)]),
  )
  assert_true(
    message.contains("unresolved constant reference".to_string_view()),
  )
}

///|
test "cross_pkg_const: reference to an unimported package constant is rejected" {
  let message = cross_pkg_failure(
    (
      #|import { "pkg" @pkg }
      #|const ANSWER : Int = @other.BASE + 1
      #|fn use_answer() -> Int {
      #|  ANSWER
      #|}
    ),
    Map([("pkg", cross_pkg_const_source)]),
  )
  assert_true(
    message.contains("unresolved constant reference".to_string_view()),
  )
}

///|
test "cross_pkg_const: deferred const with a call initializer is rejected" {
  let message = cross_pkg_failure(
    (
      #|import { "pkg" @pkg }
      #|fn five() -> Int {
      #|  5
      #|}
      #|const ANSWER : Int = @pkg.BASE + five()
      #|fn use_answer() -> Int {
      #|  ANSWER
      #|}
    ),
    Map([("pkg", cross_pkg_const_source)]),
  )
  assert_true(
    message.contains("constant initializer supports only".to_string_view()),
  )
}

///|
test "cross_pkg_const: qualified int constant receiver to_string(radix=) lowers to the radix helper" {
  // census 74409:11 — `@int.MIN_VALUE.to_string(radix=16)`: a
  // qualified constant receiver parses as `Constr` with `Package`
  // extra info; the `to_string(radix~)` form must route through
  // `extract_to_string_radix` instead of the variant `reject_labelled`
  // path (constant folding happens at typecheck, after the `SVar`).
  let source =
    #|import { "pkg" @pkg }
    #|fn use_min() -> String {
    #|  @pkg.MIN_VALUE.to_string(radix=16)
    #|}
    #|fn use_max() -> String {
    #|  @pkg.MAX_VALUE.to_string(radix=16)
    #|}
  let ir = cross_pkg_ir(
    source,
    Map([
      (
        "pkg", "pub const MIN_VALUE = -2147483648\npub const MAX_VALUE = 2147483647",
      ),
    ]),
  )
  assert_has(ir, "call ptr @mb_int_to_string_radix")
}

///|
test "cross_pkg_const: qualified variant method with labelled argument is still rejected" {
  let source =
    #|import { "pkg" @pkg }
    #|fn use() -> Int {
    #|  @pkg.Wrapper::NoWrap.tag(x=1)
    #|}
  let message = cross_pkg_failure(
    source,
    Map([("pkg", "pub enum Wrapper { NoWrap }")]),
  )
  assert_true(
    message.contains(
      "labelled/optional arguments are not supported".to_string_view(),
    ),
  )
}
