///|
/// Top-level constants referencing other constants and top-level
/// `test` declarations.
///
/// Core semantics (verified against `moon 0.1.20261126`):
/// `const` initializers must be constant expressions, which include
/// references to other `const`s (forward references allowed, cycles
/// rejected) and string `+` concatenation; `let` initializers may be
/// arbitrary expressions but `let` is not a constant, so a `const`
/// may not reference a `let`. The frontend folds all of the above
/// to a single literal at extraction time (`ast.mbt::fold_const_
/// decls`), so `test`/`const` references never reach typecheck.
/// `test` blocks have no expected value — they are `moon test`
/// units executed by `moon test`, not compiled code — so the
/// frontend accepts and ignores them (`TopTest(..) => ()`).
test "top_const: const referencing an earlier const folds" {
  let source =
    #|const BASE : Int = 40
    #|const TOTAL : Int = BASE + 2
    #|fn use_total() -> Int {
    #|  TOTAL
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "BASE")
  assert_not_has(ir, "TOTAL")
  assert_has(ir, "42")
}

///|
test "top_const: const referencing a later const folds (forward reference)" {
  let source =
    #|const TOTAL : Int = BASE + 2
    #|const BASE : Int = 40
    #|fn use_total() -> Int {
    #|  TOTAL
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "TOTAL")
  assert_has(ir, "42")
}

///|
test "top_const: chained const references fold transitively" {
  let source =
    #|const A : Int = 1
    #|const B : Int = A + 2
    #|const C : Int = B * 10
    #|fn use_c() -> Int {
    #|  C
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "C")
  assert_has(ir, "30")
}

///|
test "top_const: let constant may reference an earlier const" {
  let source =
    #|const BASE : Int = 40
    #|let derived : Int = BASE + 2
    #|fn use_derived() -> Int {
    #|  derived
    #|}
  let ir = ir_of(source)
  // The function name contains the constant's spelling; assert the
  // folded literal instead of the absence of the bare name.
  assert_has(ir, "i32 42")
}

///|
test "top_const: string const concatenation folds" {
  let source =
    #|const GREETING : String = "hello" + " " + "world"
    #|fn use_greeting() -> String {
    #|  GREETING
    #|}
  let ir = ir_of(source)
  // String literals are emitted as UTF-16 code-unit arrays, so the
  // folded value shows up as the code units of "hello world" rather
  // than the spelling itself.
  assert_not_has(ir, "GREETING")
  assert_has(ir, "i32 11")
  assert_has(ir, "store i16 104")
  assert_has(ir, "store i16 100")
}

///|
test "top_const: negated float const folds" {
  let source =
    #|const NEG : Float = -2.25F
    #|const NEG_D : Double = -2.25
    #|fn use_neg() -> Float {
    #|  NEG
    #|}
    #|fn use_neg_d() -> Double {
    #|  NEG_D
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "NEG")
  assert_not_has(ir, "NEG_D")
  assert_has(ir, "define float @use_neg")
  assert_has(ir, "define double @use_neg_d")
}

///|
test "top_const: const cycle is rejected" {
  expect_failure(
    "const A : Int = B\nconst B : Int = A\nfn use_a() -> Int { A }", "has an unresolved constant reference",
  )
}

///|
test "top_const: const referencing an unknown name is rejected" {
  expect_failure(
    "const A : Int = MISSING + 1\nfn use_a() -> Int { A }", "has an unresolved constant reference 'MISSING'",
  )
}

///|
test "top_const: const referencing a let is rejected (let is not a constant)" {
  expect_failure(
    "let base : Int = 1\nconst A : Int = base + 1\nfn use_a() -> Int { A }", "has an unresolved constant reference",
  )
}

///|
test "top_const: const shift by a sibling const folds with width masking" {
  // Core semantics (measured against official `moon run`): the
  // shift count is masked to the operand's width (`1 << 32` is `1`
  // for `Int`/`UInt`, `1UL << 64` is `1`), signed right shift is
  // arithmetic, and the count's type does not affect the result.
  // `bigint.mbt`'s `const RADIX : UInt64 = 1 << RADIX_BIT_LEN` and
  // `immut/internal/path`'s `1 << SEGMENT_LENGTH` / `0xffffffffU
  // << (SEGMENT_LENGTH * SEGMENT_NUM)` are the motivating shapes.
  let source =
    #|const RADIX_BIT_LEN = 32
    #|const RADIX : UInt64 = 1 << RADIX_BIT_LEN
    #|const MASK : Int = (1 << 31) - 1
    #|const FULL : UInt = 0xffffffffU >> 155
    #|const NEG : Int64 = -8L >> 63
    #|fn use_radix() -> UInt64 { RADIX }
    #|fn use_mask() -> Int { MASK }
    #|fn use_full() -> UInt { FULL }
    #|fn use_neg() -> Int64 { NEG }
  let ir = ir_of(source)
  assert_has(ir, "4294967296")
  assert_has(ir, "2147483647")
  assert_has(ir, "31")
  assert_has(ir, "-1")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "top_const: const division and remainder fold with truncation semantics" {
  // Core semantics (measured against official `moon run`):
  // division truncates toward zero and the remainder takes the
  // dividend's sign (`32 / 5` is `6`, `-7 / 2` is `-3`, `-7 % 2`
  // is `-1`). `immut/internal/path`'s `const SEGMENT_NUM : Int32 =
  // 32 / SEGMENT_LENGTH` is the motivating shape. Division by
  // zero is an arithmetic error in official `const` evaluation, so
  // it stays rejected rather than folding.
  let source =
    #|const SEGMENT_LENGTH : Int32 = 5
    #|const SEGMENT_NUM : Int32 = 32 / SEGMENT_LENGTH
    #|const Q : Int = -7 / 2
    #|const R : Int = -7 % 2
    #|const UQ : UInt = 0xffffffffU / 3U
    #|const U64Q : UInt64 = 1UL << 32
    #|fn use_seg() -> Int32 { SEGMENT_NUM }
    #|fn use_q() -> Int { Q }
    #|fn use_r() -> Int { R }
    #|fn use_uq() -> UInt { UQ }
    #|fn use_u64() -> UInt64 { U64Q }
  let ir = ir_of(source)
  assert_has(ir, "6")
  assert_has(ir, "-3")
  assert_has(ir, "-1")
  assert_has(ir, "1431655765")
  assert_has(ir, "4294967296")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
  expect_failure(
    "const Z : Int = 1 / 0\nfn use_z() -> Int { Z }", "constant initializer supports only",
  )
}

///|
test "top_const: float arithmetic initializer is still rejected" {
  expect_failure(
    "const F : Float = 1.5F + 2.5F\nfn use_f() -> Float { F }", "constant initializer supports only",
  )
}

///|
test "top_const: a test block next to functions does not change the IR" {
  let with_test =
    #|const VALUE : Int = 40 + 2
    #|fn use_value() -> Int {
    #|  VALUE
    #|}
    #|test "value is 42" {
    #|  assert_eq(use_value(), 42)
    #|}
  let without_test =
    #|const VALUE : Int = 40 + 2
    #|fn use_value() -> Int {
    #|  VALUE
    #|}
  assert_eq(ir_of(with_test), ir_of(without_test))
}

///|
test "top_const: a source with only a test block compiles to a module with no user functions" {
  let ir = ir_of(
    (
      #|test "only a test" {
      #|  1 + 1
      #|}
    ),
  )
  // The runtime still emits its builtin helpers, but no function
  // from the source unit is generated.
  assert_not_has(ir, "@use_value")
  assert_not_has(ir, "@main")
}

///|
test "top_const: named and unnamed test blocks are accepted" {
  let source =
    #|fn add(a : Int, b : Int) -> Int {
    #|  a + b
    #|}
    #|test {
    #|  assert_eq(add(1, 2), 3)
    #|}
    #|test "named" {
    #|  assert_eq(add(3, 4), 7)
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @add")
}

///|
test "top_const: a test block in an imported package is ignored" {
  let imported =
    #|pub const LIMIT : Int = 10
    #|pub fn use_limit() -> Int {
    #|  LIMIT
    #|}
    #|test "limit is 10" {
    #|  assert_eq(use_limit(), 10)
    #|}
  let ir = @frontend.compile_ir_with_imports(
    (
      #|import { "pkg" @pkg }
      #|fn main_use() -> Int {
      #|  @pkg.use_limit()
      #|}
    ),
    Map([("pkg", imported)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "pkg__use_limit")
  assert_has(ir, "10")
}

///|
test "top_const: imported const referencing another imported const folds" {
  let imported =
    #|pub const BASE : Int = 40
    #|pub const TOTAL : Int = BASE + 2
    #|pub fn use_total() -> Int {
    #|  TOTAL
    #|}
  let ir = @frontend.compile_ir_with_imports(
    (
      #|import { "pkg" @pkg }
      #|fn main_use() -> Int {
      #|  @pkg.use_total()
      #|}
    ),
    Map([("pkg", imported)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_not_has(ir, "TOTAL")
  assert_has(ir, "42")
}

///|
test "top_let: non-foldable initializer degrades to a global variable" {
  let source =
    #|fn bump(x : Int) -> Int {
    #|  x + 1
    #|}
    #|let derived : Int = bump(41) * 2
    #|fn use_derived() -> Int {
    #|  derived
    #|}
  let ir = ir_of(source)
  // The initializer is evaluated once by `mb_init_top_lets()` and
  // stored into a zero-initialized global; reads load the slot.
  assert_has(ir, "@__mb_top_let_derived = internal global i32 zeroinitializer")
  assert_has(ir, "define void @mb_init_top_lets()")
  assert_has(ir, "store i32 %")
  assert_has(ir, "load i32, ptr @__mb_top_let_derived")
}

///|
test "top_let: initializer referencing a const and another let initializes in dependency order" {
  let source =
    #|fn bump(x : Int) -> Int {
    #|  x + 1
    #|}
    #|const BASE : Int = 40
    #|let first : Int = bump(BASE)
    #|let second : Int = first * 2
    #|fn use_second() -> Int {
    #|  second
    #|}
  let ir = ir_of(source)
  assert_has(ir, "@__mb_top_let_first = internal global i32 zeroinitializer")
  assert_has(ir, "@__mb_top_let_second = internal global i32 zeroinitializer")
  // `first` is stored before `second` reads it.
  assert_has(ir, "define void @mb_init_top_lets()")
  assert_has(ir, "store i32 %")
  assert_has(ir, "load i32, ptr @__mb_top_let_first")
}

///|
test "top_let: a let depending on a later let initializes in dependency order" {
  let source =
    #|fn bump(x : Int) -> Int {
    #|  x + 1
    #|}
    #|let later : Int = earlier + 1
    #|let earlier : Int = bump(41)
    #|fn use_later() -> Int {
    #|  later
    #|}
  let ir = ir_of(source)
  // Both degrade; `earlier` must be stored before `later` reads it.
  assert_has(ir, "@__mb_top_let_later = internal global i32 zeroinitializer")
  assert_has(ir, "@__mb_top_let_earlier = internal global i32 zeroinitializer")
  assert_has(ir, "define void @mb_init_top_lets()")
  assert_has(ir, "load i32, ptr @__mb_top_let_earlier")
}

///|
test "top_let: assignment to a degraded let is rejected" {
  expect_failure(
    "fn bump(x : Int) -> Int { x + 1 }\nlet derived : Int = bump(1)\nfn use_derived() -> Int { derived = 2; derived }",
    "cannot assign to immutable variable 'derived'",
  )
}

///|
test "top_let: assignment to a folded let is rejected" {
  expect_failure(
    "let x : Int = 1\nfn use_x() -> Int { x = 2; x }", "cannot assign to immutable variable 'x'",
  )
}

///|
test "top_let: reference-counted let initializer registers as a root" {
  // A call initializer degrades to a runtime global slot; counted
  // slot values are registered with `moonbit_push_root` (a
  // permanent root in the cycle collector) so they are never
  // reclaimed, and reads incref the slot value.
  let ir = ir_of(
    "fn mk() -> String { \"a\" }\nlet s : String = mk()\nfn use_s() -> String { s }",
  )
  assert_has(ir, "moonbit_push_root")
}

///|
test "top_let: dependency cycle between degraded lets is rejected" {
  expect_failure(
    "let a : Int = b + 1\nlet b : Int = a + 1\nfn use_a() -> Int { a }", "dependency cycle",
  )
}

///|
test "top_let: unknown name in a degraded initializer is rejected" {
  expect_failure(
    "let a : Int = missing + 1\nfn use_a() -> Int { a }", "unknown variable 'missing'",
  )
}

///|
test "top_let: foldable let still folds (no global emitted)" {
  let source =
    #|let folded : Int = 40 + 2
    #|fn use_folded() -> Int {
    #|  folded
    #|}
  let ir = ir_of(source)
  assert_not_has(ir, "@__mb_top_let_folded")
  // `mb_init_top_lets` is always emitted (a no-op when there are
  // no degraded `let`s) so C drivers can call it unconditionally.
  assert_has(ir, "define void @mb_init_top_lets()")
  assert_has(ir, "i32 42")
}

///|
test "top_let: imported pub let with a non-foldable initializer degrades under the alias" {
  // A call initializer is not constant-foldable, so `derived`
  // degrades to a global initialized by `mb_init_top_lets()`; the
  // importer reads it through the qualified `@pkg.derived`
  // reference, which resolves to the mangled `pkg__derived`
  // constant entry.
  let imported =
    #|pub fn base() -> Int { 5 }
    #|pub let derived : Int = base() / 2 + 2
  let ir = @frontend.compile_ir_with_imports(
    (
      #|import { "pkg" @pkg }
      #|fn main_use() -> Int {
      #|  @pkg.derived
      #|}
    ),
    Map([("pkg", imported)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(
    ir, "@__mb_top_let_pkg__derived = internal global i32 zeroinitializer",
  )
  assert_has(ir, "define void @mb_init_top_lets()")
  assert_has(ir, "load i32, ptr @__mb_top_let_pkg__derived")
}

///|
test "top_const: non-pub const referencing a const stays package-local" {
  let imported =
    #|const BASE : Int = 40
    #|pub const TOTAL : Int = BASE + 2
    #|pub fn use_total() -> Int {
    #|  TOTAL
    #|}
  let ir = @frontend.compile_ir_with_imports(
    (
      #|import { "pkg" @pkg }
      #|fn main_use() -> Int {
      #|  @pkg.use_total()
      #|}
    ),
    Map([("pkg", imported)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
  assert_has(ir, "42")
}
