///|
/// Attributes and `#cfg` predicate evaluation. `#cfg` is evaluated
/// for the compile target (`compile_ir` defaults to native;
/// `compile_ir_for_target` selects wasm/js/wasm-gc). A declaration
/// whose predicate does not hold is skipped entirely — body,
/// indices and all — while compile-neutral attributes
/// (`#doc`, `#deprecated`, `#inline`, `#unsafe`, `#borrow`,
/// `#owned`, `#internal`, `#alias`, `#warnings`, `#locals`,
/// `#coverage.skip`, `#callsite`, `#valtype`, `#builtin`,
/// `#label_migration`, `#unsafe_cycle_free`,
/// `#must_implement_one`) are accepted and ignored. Unknown
/// attribute names are rejected by name.
fn ir_for_target(source : String, target : String) -> String raise Failure {
  @frontend.compile_ir_for_target(source, target).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn failure_for_target(source : String, target : String) -> String raise Failure {
  let extracted : String? = try {
    let _ = @frontend.compile_ir_for_target(source, target)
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
fn expect_failure_for_target(
  source : String,
  target : String,
  needle : String,
) -> Unit raise Failure {
  let message = failure_for_target(source, target)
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
test "#cfg target=native keeps the declaration, target=js drops it" {
  let source =
    #|#cfg(target="native")
    #|fn native_only() -> Int { 1 }
    #|fn main() -> Int { native_only() }
  let ir = ir_for_target(source, "native")
  assert_has(ir, "define i32 @native_only()")
  expect_failure_for_target(source, "js", "unknown function 'native_only'")
}

///|
test "#cfg target=js drops the declaration on native" {
  let source =
    #|#cfg(target="js")
    #|fn js_only() -> Int { 1 }
    #|fn main() -> Int { 1 }
  let ir = ir_for_target(source, "native")
  assert_not_has(ir, "define i32 @js_only()")
  let ir_js = ir_for_target(source, "js")
  assert_has(ir_js, "define i32 @js_only()")
}

///|
test "#cfg not(target=js) keeps the declaration on native, drops it on js" {
  let source =
    #|#cfg(not(target="js"))
    #|fn not_js() -> Int { 1 }
    #|fn main() -> Int { not_js() }
  let ir = ir_for_target(source, "native")
  assert_has(ir, "define i32 @not_js()")
  expect_failure_for_target(source, "js", "unknown function 'not_js'")
}

///|
test "#cfg any(target=native, target=wasm) selects native and wasm" {
  let source =
    #|#cfg(any(target="native", target="wasm"))
    #|fn native_or_wasm() -> Int { 1 }
    #|fn main() -> Int { native_or_wasm() }
  assert_has(ir_for_target(source, "native"), "define i32 @native_or_wasm()")
  assert_has(ir_for_target(source, "wasm"), "define i32 @native_or_wasm()")
  expect_failure_for_target(source, "js", "unknown function 'native_or_wasm'")
}

///|
test "#cfg not(any(...)) inverts the whole group" {
  let source =
    #|#cfg(not(any(target="native", target="wasm")))
    #|fn neither() -> Int { 1 }
    #|fn main() -> Int { 1 }
  let ir = ir_for_target(source, "native")
  assert_not_has(ir, "define i32 @neither()")
  let ir_js = ir_for_target(source, "js")
  assert_has(ir_js, "define i32 @neither()")
}

///|
test "#cfg all/or combine operands" {
  let source =
    #|#cfg(all(target="native", debug))
    #|fn native_debug() -> Int { 1 }
    #|#cfg(or(target="js", target="wasm"))
    #|fn js_or_wasm() -> Int { 3 }
    #|fn main() -> Int { 1 }
  let ir = ir_for_target(source, "native")
  assert_has(ir, "define i32 @native_debug()")
  assert_not_has(ir, "define i32 @js_or_wasm()")
  let ir_wasm = ir_for_target(source, "wasm")
  assert_not_has(ir_wasm, "define i32 @native_debug()")
  assert_has(ir_wasm, "define i32 @js_or_wasm()")
}

///|
test "#cfg infix and/or spellings are rejected, not silently accepted" {
  // The attribute grammar lexes `and`/`or` as infix operators, so
  // `#cfg(target="native" and debug)` has no parsed payload; the
  // frontend must say so instead of dropping the attribute.
  expect_failure_for_target(
    (
      #|#cfg(target="native" and debug)
      #|fn f() -> Int { 1 }
      #|fn main() -> Int { f() }
    ),
    "native",
    "#cfg attribute must carry a predicate",
  )
  expect_failure_for_target(
    (
      #|#cfg(target="js" or target="wasm")
      #|fn f() -> Int { 1 }
      #|fn main() -> Int { 1 }
    ),
    "native",
    "#cfg attribute must carry a predicate",
  )
}

///|
test "#cfg(false) always drops the declaration" {
  let source =
    #|#cfg(false)
    #|fn never() -> Int { 1 }
    #|fn main() -> Int { 1 }
  assert_not_has(ir_for_target(source, "native"), "define i32 @never()")
  assert_not_has(ir_for_target(source, "js"), "define i32 @never()")
}

///|
test "#cfg debug holds only for the native target" {
  let source =
    #|#cfg(debug)
    #|fn debug_only() -> Int { 1 }
    #|fn main() -> Int { 1 }
  assert_has(ir_for_target(source, "native"), "define i32 @debug_only()")
  assert_not_has(ir_for_target(source, "wasm"), "define i32 @debug_only()")
  assert_not_has(ir_for_target(source, "js"), "define i32 @debug_only()")
}

///|
test "#cfg target=wasm-gc is distinct from wasm" {
  let source =
    #|#cfg(any(target="js", target="wasm-gc"))
    #|fn gc_or_js() -> Int { 1 }
    #|fn main() -> Int { 1 }
  assert_not_has(ir_for_target(source, "native"), "define i32 @gc_or_js()")
  assert_not_has(ir_for_target(source, "wasm"), "define i32 @gc_or_js()")
  assert_has(ir_for_target(source, "wasm-gc"), "define i32 @gc_or_js()")
  assert_has(ir_for_target(source, "js"), "define i32 @gc_or_js()")
}

///|
test "#cfg on a const drops the declaration on other targets" {
  let source =
    #|#cfg(not(target="js"))
    #|const K : Int32 = 41
    #|fn main() -> Int { K + 1 }
  assert_has(ir_for_target(source, "native"), "ret i32 42")
  expect_failure_for_target(source, "js", "unknown enum variant 'K'")
}

///|
test "#cfg on a struct drops the type on other targets" {
  let source =
    #|#cfg(target="native")
    #|struct Point {
    #|  x : Int32
    #|  y : Int32
    #|}
    #|fn make_point() -> Point { Point::{ x: 1, y: 2 } }
    #|fn main() -> Int { 1 }
  assert_has(ir_for_target(source, "native"), "define ptr @make_point()")
  expect_failure_for_target(source, "js", "unknown type 'Point'")
}

///|
test "#cfg on an intrinsic drops the synthesized function on other targets" {
  let source =
    #|#cfg(target="native")
    #|#intrinsic("%array.length")
    #|pub fn[T] Array::length(self : Array[T]) -> Int32 { self.len }
    #|fn len_of(xs : Array[Int]) -> Int { Array::length(xs) }
    #|fn main() -> Int { 1 }
  assert_has(ir_for_target(source, "native"), "define i32 @Array__length__Int")
  expect_failure_for_target(source, "js", "unsupported 'Array::length'")
}

///|
test "#cfg on a test block drops it on other targets" {
  let source =
    #|#cfg(target="js")
    #|test "js only" { assert_true(true) }
    #|fn main() -> Int { 1 }
  let ir = ir_for_target(source, "native")
  assert_not_has(ir, "js only")
}

///|
test "malformed #cfg predicates are rejected, not silently accepted" {
  expect_failure_for_target(
    (
      #|#cfg(foo)
      #|fn f() -> Int { 1 }
      #|fn main() -> Int { f() }
    ),
    "native",
    "unsupported #cfg predicate 'foo'",
  )
  expect_failure_for_target(
    (
      #|#cfg
      #|fn f() -> Int { 1 }
      #|fn main() -> Int { f() }
    ),
    "native",
    "#cfg attribute must carry a predicate",
  )
  // Multi-prop and non-string `target=` payloads do not parse as
  // attribute payloads at all; both must surface as the `#cfg`
  // predicate error, never a silent accept.
  expect_failure_for_target(
    (
      #|#cfg(target="js", extra=1)
      #|fn f() -> Int { 1 }
      #|fn main() -> Int { f() }
    ),
    "native",
    "#cfg attribute must carry a predicate",
  )
  expect_failure_for_target(
    (
      #|#cfg(target=42)
      #|fn f() -> Int { 1 }
      #|fn main() -> Int { f() }
    ),
    "native",
    "#cfg attribute must carry a predicate",
  )
  expect_failure_for_target(
    (
      #|#cfg(not(target="js", target="wasm"))
      #|fn f() -> Int { 1 }
      #|fn main() -> Int { f() }
    ),
    "native",
    "#cfg 'not' takes exactly 1 operand",
  )
}

///|
test "common compile-neutral attributes are accepted on functions" {
  let source =
    #|#deprecated
    #|#inline
    #|#unsafe
    #|#borrow(x)
    #|#owned(x)
    #|#locals(f)
    #|#internal(experimental, "subject to breaking change without notice")
    #|#warnings("-deprecated")
    #|#coverage.skip
    #|#callsite(autofill(loc))
    #|#alias(old_name, deprecated)
    #|fn f(x : Int) -> Int { x + 1 }
    #|fn main() -> Int { f(1) }
  let ir = ir_for_target(source, "native")
  assert_has(ir, "define i32 @f(i32 %x)")
}

///|
test "attributes are accepted on struct, enum and trait" {
  let source =
    #|#alias(Iterator, deprecated)
    #|struct Pair {
    #|  a : Int32
    #|  b : Int32
    #|}
    #|#doc(hidden)
    #|enum Color {
    #|  Red
    #|  Green
    #|}
    #|#internal(experimental, "x")
    #|trait Named { fn name(self : Self) -> String }
    #|fn main() -> Int { 1 }
  assert_has(ir_of(source), "define i32 @main()")
}

///|
test "#valtype on a struct is accepted and ignored" {
  let source =
    #|#valtype
    #|priv struct FmaNum {
    #|  m : UInt64
    #|  e : Int32
    #|}
    #|fn main() -> Int { 1 }
  assert_has(ir_of(source), "define i32 @main()")
}

///|
test "#derive of accepted traits is accepted and ignored on struct and enum" {
  let source =
    #|#derive(Eq, @debug.Debug)
    #|struct Pair {
    #|  a : Int32
    #|  b : Int32
    #|}
    #|#derive(@debug.Debug, Hash, Show, @json.ToJson)
    #|enum Color {
    #|  Red
    #|  Green
    #|}
    #|fn main() -> Int { 1 }
  assert_has(ir_of(source), "define i32 @main()")
}

///|
test "#derive of an unsupported trait is rejected by name" {
  expect_failure(
    (
      #|#derive(Ord)
      #|struct S {
      #|  x : Int32
      #|}
      #|fn main() -> Int { 1 }
    ),
    "deriving 'Ord' on struct 'S' is not supported",
  )
  expect_failure(
    (
      #|#derive(@debug.Debug, @unknown.Custom)
      #|enum E {
      #|  A
      #|}
      #|fn main() -> Int { 1 }
    ),
    "deriving 'unknown.Custom' on enum 'E' is not supported",
  )
}

///|
test "derive(...) clause of an accepted trait is accepted, others rejected" {
  let source =
    #|struct S {
    #|  x : Int32
    #|} derive(Eq)
    #|fn main() -> Int { 1 }
  assert_has(ir_of(source), "define i32 @main()")
  expect_failure(
    (
      #|enum E {
      #|  A
      #|} derive(Ord)
      #|fn main() -> Int { 1 }
    ),
    "deriving 'Ord' on enum 'E' is not supported",
  )
}

///|
test "#cfg on a struct with an accepted attribute keeps both checks" {
  let source =
    #|#cfg(target="js")
    #|#valtype
    #|struct JsOnly {
    #|  x : Int32
    #|}
    #|#cfg(target="native")
    #|#frobnicate
    #|struct Bad {
    #|  x : Int32
    #|}
    #|fn main() -> Int { 1 }
  // On js, `Bad` is cfg-excluded so its unknown attribute never
  // fires; on native, `Bad` is kept and the unknown attribute
  // rejects it.
  assert_has(ir_for_target(source, "js"), "define i32 @main()")
  expect_failure_for_target(
    source, "native", "unsupported attribute 'frobnicate' on struct 'Bad'",
  )
}
