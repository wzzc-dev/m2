///|
/// Second-round-1 merged-oracle blockers: file-level target
/// gating for `// __FILE__`-delimited concatenated sources
/// (duplicate `StringBuilder` declarations split by
/// `options(targets)`) and trait super-trait surface support
/// (`trait Compare: Eq`). Default (no-`for`) trait impls and
/// `&Logger::` method blocks are deliberately NOT covered here:
/// they need #496's generic trait dispatch model and keep their
/// extract rejection (see the negative tests below pinning that
/// boundary).
fn ir_for_files(
  source : String,
  file_targets : Map[String, Array[String]],
  target : String,
) -> String raise Failure {
  @frontend.compile_ir_with_imports_for_target_with_files(
    source,
    Map([]),
    target,
    file_targets,
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn failure_for_files(
  source : String,
  file_targets : Map[String, Array[String]],
  target : String,
) -> String raise Failure {
  let extracted : String? = try {
    let _ = @frontend.compile_ir_with_imports_for_target_with_files(
      source,
      Map([]),
      target,
      file_targets,
    )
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
fn expect_failure_for_files(
  source : String,
  file_targets : Map[String, Array[String]],
  target : String,
  needle : String,
) -> Unit raise Failure {
  let message = failure_for_files(source, file_targets, target)
  if !message.contains(needle.to_string_view()) {
    fail(
      "expected FrontendError containing:\n  " +
      needle +
      "\nactual message:\n  " +
      message,
    )
  }
}

///|
fn stringbuilder_source() -> String {
  (
    #|// __FILE__ stringbuilder_buffer.mbt
    #|struct StringBuilder {
    #|  mut data : UninitializedArray[UInt16]
    #|  mut len : Int32
    #|}
    #|fn buffer_make() -> StringBuilder {
    #|  let data : UninitializedArray[UInt16] = UninitializedArray::make(4)
    #|  { data, len: 0, }
    #|}
    #|// __FILE__ stringbuilder_concat.mbt
    #|struct StringBuilder {
    #|  mut val : String
    #|}
    #|fn concat_make() -> StringBuilder {
    #|  { val: "", }
    #|}
    #|// __FILE__ use.mbt
    #|fn main() -> Int {
    #|  1
    #|}
  )
}

///|
fn stringbuilder_targets() -> Map[String, Array[String]] {
  Map([
    ("stringbuilder_buffer.mbt", ["not", "js"]),
    ("stringbuilder_concat.mbt", ["js"]),
  ])
}

///|
test "file targets: native keeps the not-js file and drops the js-only one" {
  let ir = ir_for_files(
    stringbuilder_source(),
    stringbuilder_targets(),
    "native",
  )
  assert_has(ir, "define ptr @buffer_make()")
  assert_not_has(ir, "define ptr @concat_make()")
}

///|
test "file targets: js keeps the js-only file and drops the not-js one" {
  let ir = ir_for_files(stringbuilder_source(), stringbuilder_targets(), "js")
  assert_has(ir, "define ptr @concat_make()")
  assert_not_has(ir, "define ptr @buffer_make()")
}

///|
test "file targets: unfiltered concatenation still collides on the duplicate type" {
  expect_failure_for_files(
    stringbuilder_source(),
    Map([]),
    "native",
    "duplicate type definition 'StringBuilder'",
  )
}

///|
test "file targets: a file with no targets entry is kept for every target" {
  let source =
    #|// __FILE__ gated.mbt
    #|fn gated_only() -> Int { 1 }
    #|// __FILE__ plain.mbt
    #|fn plain_only() -> Int { 2 }
    #|fn main() -> Int { plain_only() }
  let ir = ir_for_files(source, Map([("gated.mbt", ["js"])]), "native")
  assert_has(ir, "define i32 @plain_only()")
  assert_not_has(ir, "define i32 @gated_only()")
  let ir_js = ir_for_files(source, Map([("gated.mbt", ["js"])]), "js")
  assert_has(ir_js, "define i32 @gated_only()")
}

///|
test "file targets: a positive disjunction keeps any listed target" {
  let source =
    #|// __FILE__ native_only.mbt
    #|fn native_only() -> Int { 1 }
    #|fn main() -> Int { 1 }
  let targets = Map([("native_only.mbt", ["native", "llvm"])])
  assert_has(
    ir_for_files(source, targets, "native"),
    "define i32 @native_only()",
  )
  assert_has(ir_for_files(source, targets, "llvm"), "define i32 @native_only()")
  assert_not_has(
    ir_for_files(source, targets, "wasm"),
    "define i32 @native_only()",
  )
}

///|
test "file targets: excluding a file preserves line numbers of survivors" {
  let source =
    #|// __FILE__ excluded.mbt
    #|#cfg(foo)
    #|fn excluded_only() -> Int { 1 }
    #|// __FILE__ kept.mbt
    #|#cfg(foo)
    #|fn kept_only() -> Int { 2 }
    #|fn main() -> Int { kept_only() }
  // The excluded file's malformed `#cfg` must not surface, and the
  // kept file's error must report its original concatenated line
  // (5), not the line it would have after compaction (2).
  expect_failure_for_files(
    source,
    Map([("excluded.mbt", ["js"])]),
    "native",
    "5:1: unsupported #cfg predicate 'foo'",
  )
}

///|
test "file targets: debug/release atoms follow #cfg semantics" {
  let source =
    #|// __FILE__ assert_debug.mbt
    #|fn debug_only() -> Int { 1 }
    #|// __FILE__ assert_release.mbt
    #|fn release_only() -> Int { 2 }
    #|fn main() -> Int { 1 }
  let targets = Map([
    ("assert_debug.mbt", ["debug"]),
    ("assert_release.mbt", ["not", "debug"]),
  ])
  let native_ir = ir_for_files(source, targets, "native")
  assert_has(native_ir, "define i32 @debug_only()")
  assert_not_has(native_ir, "define i32 @release_only()")
  let js_ir = ir_for_files(source, targets, "js")
  assert_has(js_ir, "define i32 @release_only()")
  assert_not_has(js_ir, "define i32 @debug_only()")
}

///|
test "super-trait: a sub-trait extending a declared trait compiles" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|trait Compare: Eq {
    #|  fn compare(Self, Self) -> Int32
    #|}
    #|struct Point { x : Int32 }
    #|impl Eq for Point with fn equal(self, other) -> Bool {
    #|  self.x == other.x
    #|}
    #|impl Compare for Point with fn compare(self, other) -> Int32 {
    #|  self.x - other.x
    #|}
    #|fn use_compare(a : Point, b : Point) -> Int32 {
    #|  a.compare(b)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "impl_Compare_Point_compare")
}

///|
test "super-trait: chained super-traits compile" {
  let source =
    #|trait Base {
    #|  fn base(self : Self) -> Int
    #|}
    #|trait Mid: Base {
    #|  fn mid(self : Self) -> Int
    #|}
    #|trait Leaf: Mid {
    #|  fn leaf(self : Self) -> Int
    #|}
    #|fn main() -> Int { 1 }
  let _ = ir_of(source)
}

///|
test "super-trait: an unknown super-trait is rejected" {
  let source =
    #|trait Compare: Missing {
    #|  fn compare(Self, Self) -> Int32
    #|}
    #|fn main() -> Int { 1 }
  expect_failure(source, "extends unknown super-trait 'Missing'")
}

///|
test "super-trait: a super-trait cycle is rejected" {
  let source =
    #|trait A: B {
    #|  fn a(self : Self) -> Int
    #|}
    #|trait B: A {
    #|  fn b(self : Self) -> Int
    #|}
    #|fn main() -> Int { 1 }
  expect_failure(source, "trait super-trait cycle detected")
}

///|
test "super-trait: a trait cannot extend itself" {
  let source =
    #|trait Selfish: Selfish {
    #|  fn go(self : Self) -> Int
    #|}
    #|fn main() -> Int { 1 }
  expect_failure(source, "cannot be its own super-trait")
}

///|
test "default trait impl without a 'for' type is a blanket impl" {
  // A blanket impl is instantiated per concrete receiver on first
  // use, so a bare `impl Eq with ...` compiles and dispatches.
  let ir = ir_of(
    (
      #|trait Eq {
      #|  fn equal(Self, Self) -> Bool
      #|  fn not_equal(Self, Self) -> Bool = _
      #|}
      #|impl Eq with fn not_equal(x, y) {
      #|  !(x == y)
      #|}
      #|fn main() -> Int { 1 }
    ),
  )
  assert_has(ir, "define i32 @main()")
}

///|
test "method block on a user-defined receiver with a wrong first parameter is rejected" {
  // #490: user-defined struct/enum receivers dispatch like the
  // builtins; a first parameter that does not spell the receiver
  // type keeps the rejection. A trait-object receiver spells
  // itself `&Logger`, which the error message now keeps verbatim.
  let source =
    #|pub fn &Logger::write_object(self : Int, obj : Int) -> Unit {
    #|  ()
    #|}
    #|fn main() -> Int { 1 }
  expect_failure(
    source, "method '&Logger::write_object' first parameter must be '&Logger'",
  )
}
