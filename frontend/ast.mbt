///|
/// Error type reported by the frontend public API.
pub suberror FrontendError {
  FrontendError(String)
}

///|
pub impl Show for FrontendError with fn output(self, logger) {
  let FrontendError(message) = self
  logger.write_string(message)
}

///|
/// Source types supported by the subset. `TyArray(elem)` is an array
/// whose element is `Int`, `Bool`, `String`, or another `TyArray` (any
/// nesting depth; reference elements are heap objects managed by
/// reference counting, see `object-model-design.md`); arrays and
/// `TyString` are heap objects (`ptr`
/// in IR) with an 8-byte `moonbit_object` header (see
/// `object-model-design.md`). `TyVar(name)` is a type parameter bound by
/// a function's `[...]` quantifier list; it only appears before generic
/// instantiation (monomorphization) and is substituted away before
/// typechecking. `TyFn(params, ret)` is a function type
/// `(P1, P2) -> R`; function values are represented as heap closure
/// objects (see `object-model-design.md`). The integer variants
/// `TyInt`/`TyInt64`/`TyUInt`/`TyUInt64`/`TyInt16`/`TyUInt16` map to
/// core `Int`/`Int32`, `Int64`, `UInt`/`UInt32`, `UInt64`, `Int16`
/// and `UInt16` (no `Int8` type exists in core); see the per-variant
/// notes below.
pub enum Ty {
  TyInt
  TyBool
  TyUnit
  /// Signed 64-bit integer (core `Int64`); `Int64` literals use the
  /// `L` suffix (`42L`).
  TyInt64
  /// Unsigned 32-bit integer (core `UInt`, the same type as `UInt32`);
  /// `UInt` literals use the `U` suffix (`42U`).
  TyUInt
  /// Unsigned 64-bit integer (core `UInt64`); literals use the `UL`
  /// suffix (`42UL`).
  TyUInt64
  /// Signed 16-bit integer (core `Int16`). No literal suffix exists;
  /// plain integer literals in an `Int16` context are truncated to
  /// 16 bits, mirroring `Int16::from_int`.
  TyInt16
  /// Unsigned 16-bit integer (core `UInt16`). No literal suffix
  /// exists; plain integer literals in a `UInt16` context are
  /// truncated to 16 bits.
  TyUInt16
  /// 8-bit unsigned integer (core `Byte`). Byte literals use the
  /// `b'...'` form (`b'A'`, `b'\xFF'`); plain integer literals in a
  /// `Byte` context are truncated to 8 bits, mirroring
  /// `Int32::to_byte`.
  TyByte
  /// Unicode scalar value (core `Char`); stored as the code point
  /// in an `i32` container, `0..=0x10FFFF` excluding the surrogate
  /// range `0xD800..=0xDFFF`. Char literals use the `'...'` form
  /// (`'A'`, `'\u{4E2D}'`, `'😀'`).
  TyChar
  /// 32-bit floating point (core `Float`). Literals use the `F`
  /// suffix (`2.25F`); a plain decimal literal (`2.25`) in a
  /// `Float` context is converted from the decimal text.
  TyFloat
  /// 64-bit floating point (core `Double`). Plain decimal literals
  /// (`2.25`) have type `Double`.
  TyDouble
  TyArray(Ty)
  /// Fixed-length array (core `FixedArray[T]`). Core spells it with
  /// a single type parameter and a runtime length (no `N` value
  /// parameter exists in core or in parser 0.4.10), so it shares
  /// `Array[T]`'s heap layout exactly (`meta` = length) and is a
  /// distinct type only for identity: `Array[T]` and `FixedArray[T]`
  /// never unify, and `FixedArray` has no `push`/`append`. Index
  /// reads/writes and `length` work on any binding (core
  /// `FixedArray` is immutable by value, but the subset treats it
  /// like `Array` for writes through `let mut` bindings only — see
  /// `SIndexSet`).
  TyFixedArray(Ty)
  /// Read-only view into a section of an `Array[T]` (core
  /// `ArrayView[T]`). Heap object holding the backing array plus
  /// start/length; reads pass through to the backing array.
  TyArrayView(Ty)
  /// Writable view into a section of an `Array[T]` (core
  /// `MutArrayView[T]`). Same heap object shape as `TyArrayView`
  /// (`{ buf, start, length }`) but writes pass through to the
  /// backing array; a distinct type so read-only views stay
  /// write-free.
  TyMutArrayView(Ty)
  /// Association container (core `moonbitlang/core` `hashmap.HashMap[K, V]`,
  /// spelled `HashMap[K, V]` in the subset). Heap object holding two
  /// parallel arrays (keys and values); keys are restricted to `Int`
  /// and `String` at typecheck. Mutations go through `let mut`
  /// bindings (`set`/`remove`); lookups (`get`/`contains`/`length`)
  /// work on any binding.
  TyMap(Ty, Ty)
  /// Membership container (core `hashset.HashSet[T]`, spelled
  /// `HashSet[T]` in the subset). Heap object holding one array of
  /// elements; elements are restricted to `Int`, `UInt` and `String`
  /// at typecheck. Mutations go through `let mut` bindings
  /// (`insert`/`remove`); lookups (`contains`/`length`/`to_array`)
  /// work on any binding.
  TySet(Ty)
  TyString
  /// Owned byte sequence (core `Bytes`); heap object of `Byte`
  /// elements, distinct from `Array[Byte]`.
  TyBytes
  /// Read-only view into a section of a `Bytes` (core `BytesView`);
  /// `{ ptr buf, i32 start, i32 length }` like `TyArrayView` but
  /// the payload is the backing `Bytes`' `i8` buffer.
  TyBytesView
  /// Read-only view into a section of a `String` (core `StringView`);
  /// `{ ptr str, i32 start, i32 end }` — `start`/`end` are UTF-16
  /// code-unit offsets into the backing `String` (whose payload is
  /// `uint16`), so the view's length is `end - start`, not a stored
  /// length field. `#valtype` in core: the view owns one reference
  /// to the string.
  TyStringView
  /// 128-bit SIMD vector (core `V128`); represented as a counted
  /// heap object holding four `i32` words (`w0..w3`), no child
  /// objects. The `i8` lanes are the four bytes of each word
  /// (little-endian, lane 0 in the lowest byte of `w0`) and the
  /// `i16` lanes are the two 16-bit halves of each word. All
  /// operations are scalar simulations over the four words.
  TyV128
  /// Fixed-length immutable array (core `ReadOnlyArray[T]`). Shares
  /// `FixedArray[T]`'s heap layout exactly (header `meta` = length,
  /// same payload constructors); distinct type only for identity,
  /// mirroring `TyFixedArray` vs `TyArray`. Reinterprets to
  /// `FixedArray[T]` in core (`%identity`), so the view intrinsics
  /// route through the same lowerings.
  TyReadOnlyArray(Ty)
  /// Uninitialized array (core `UninitializedArray[T]`). Shares
  /// `FixedArray[T]`'s heap layout exactly (header `meta` = length,
  /// same payload constructors); distinct type only for identity,
  /// mirroring `TyReadOnlyArray` vs `TyFixedArray`. Slots may hold
  /// garbage until written, so the subset only reads them through
  /// the `#intrinsic` blit/fill entry points or after `unsafe_set`.
  TyUninitializedArray(Ty)
  TyVar(String)
  TyFn(Array[Ty], Ty, Ty?)
  /// A named `struct` type (heap object, see `object-model-design.md`).
  TyStruct(String)
  /// A named `enum` type (heap object, see `object-model-design.md`).
  TyEnum(String)
  /// Single-pass iterator (core `Iter[T]`). A bound iterator
  /// (`let it : Iter[T] = xs.iter()`) is a persistent cursor over
  /// its source, consumed by `for x in it`, `.next()`, `.collect()`
  /// and friends; it may not appear in a function signature
  /// (parameters and return values are rejected at typecheck) and
  /// is never materialized as a heap value (see `SIter*`).
  TyIter(Ty)
  /// A named type whose kind (struct or enum) is resolved against the
  /// program's declarations at typecheck time.
  TyNamed(String)
  /// A named generic `struct`/`enum` type with explicit type
  /// arguments, e.g. `Box[Int]` or `Array[Box[T]]` (arguments may
  /// mention `TyVar`s inside generic declarations). Typecheck
  /// resolves it to `TyStruct`/`TyEnum` of a monomorphized instance
  /// name (`Box__Int`) once the arguments are concrete.
  TyNamedArgs(String, Array[Ty])
  /// Tuple type `(T0, T1, ...)` with two or more elements (the
  /// parser gives `(T,)` as a bare `T`, so arity 1 never occurs).
  /// Represented at runtime as a counted heap object whose payload
  /// is one slot per element, mirroring struct payloads.
  TyTuple(Array[Ty])
  /// The opaque error type (core `Error`, `builtin_types.mbt`).
  /// Placeholder representation in the subset: a heap-object `ptr`
  /// with no payload layout (values are only threaded through
  /// signatures, never constructed or inspected); `%error.to_string`
  /// and `raise`/`catch` payload handling are out of scope.
  TyError
  /// The opaque source-location type (core `SourceLoc`,
  /// `autoloc.mbt`). Placeholder representation in the subset: a
  /// heap-object `ptr` with no payload layout, like `TyError`
  /// (the compiler-injected location values have no construction
  /// entry point in the subset, so values are only threaded
  /// through signatures); `%loc_to_string` returns a fixed
  /// placeholder string, not a real file/line/column rendering.
  TySourceLoc
  /// A `#external` abstract type (core `c_buffer.Buffer`): an
  /// opaque foreign handle threaded as a heap-object `ptr` with
  /// no payload layout, like `TyError`/`TySourceLoc`. Only the
  /// effective internal name is recorded; values are only
  /// threaded through signatures and `extern "C"` boundaries,
  /// never constructed or inspected.
  TyExternal(String)
  /// The wildcard type (parser `Type::Any`, spelled `_` in type
  /// position). Only ever appears nested inside a generic container
  /// spelling (`FixedArray[_]`, `Array[_]`, ...); typecheck's
  /// `SLet` annotation check treats `ResAny` as matching any actual
  /// element type, and the binding keeps the concrete type of the
  /// RHS. A standalone `_` annotation (or `_` as a parameter/return
  /// type) has no concrete type to thread and is rejected there.
  TyAny
  /// A reference/object type `&T` (parser `Type::Object`). Only the
  /// reference is threaded in the subset: values are never
  /// constructed or field-accessed through it (the corpus `&Logger`
  /// parameters are only passed to functions or used as method
  /// receivers through the same opaque `ptr` representation as
  /// `TyError`). The named head is recorded for diagnostics; like
  /// `TyError` it is a placeholder heap-object `ptr` with no
  /// payload layout.
  TyObject(String)
}

///|
/// Patterns supported by `match` in the v1 subset. Nested patterns
/// (`SPTuple`, `SPArray`, `SPConstr` arguments) are recursive: a
/// literal, binding, wildcard, constructor, tuple or array pattern
/// may appear inside any of them, subject to the per-position rules
/// enforced by typecheck (see `check_pattern`).
priv enum SubPattern {
  SPIntLit(Int32)
  /// `Int64` literal pattern (`42L`); matches only an `Int64`
  /// scrutinee.
  SPInt64Lit(Int64)
  /// `UInt` literal pattern (`42U`); matches only a `UInt`
  /// scrutinee.
  SPUIntLit(UInt32)
  /// `UInt64` literal pattern (`42UL`); matches only a `UInt64`
  /// scrutinee.
  SPUInt64Lit(UInt64)
  /// Byte literal pattern (`b'...'`); matches only a `Byte`
  /// scrutinee.
  SPByteLit(Int32)
  /// Char literal pattern (`'...'`, e.g. `'A'`, `'\u{4E2D}'`);
  /// value is the Unicode scalar; matches only a `Char` scrutinee.
  SPCharLit(Int32)
  SPBoolLit(Bool)
  /// Float literal pattern (`2.25F`); matches only a `Float`
  /// scrutinee by ordered equality (`==`).
  SPFloatLit(Float)
  /// Double literal pattern (`2.25`); matches only a `Double`
  /// scrutinee by ordered equality (`==`).
  SPDoubleLit(Double)
  /// Bytes literal pattern (`b"..."`); matches only a `Bytes`
  /// scrutinee by exact byte-wise equality. Value is the decoded
  /// raw bytes, mirroring `SBytesLit`.
  SPBytesLit(Array[Int32])
  SPWild
  SPBind(String)
  /// `pat @ name` aliased pattern: the inner pattern matches and
  /// binds as usual, and `name` additionally binds the whole
  /// scrutinee value. (Parser `Pattern::Alias(pat, alias_)`.)
  SPAlias(SubPattern, String)
  /// `{ "k1": p1, "k2": p2, .. }` map pattern over a `Map[K, V]`
  /// scrutinee: each entry is `(key pattern, value pattern,
  /// match_absent)` where the key pattern is a literal of the map's
  /// key type, `match_absent` entries match when the key is absent
  /// (their value pattern is ignored); `is_closed` requires the
  /// map to hold exactly the listed keys.
  SPMap(Array[(SubPattern, SubPattern, Bool)], Bool)
  /// `{ field: pat, .. }` record pattern over a `struct` scrutinee:
  /// each entry is `(field name, pattern)`; a pun `field` becomes
  /// `(field, SPBind(field))`. `is_closed` (no `..` rest) requires
  /// the listed fields to be exactly the struct's fields.
  SPRecord(Array[(String, SubPattern)], Bool)
  /// `Variant(args...)` constructor pattern for an `enum` scrutinee.
  /// Argument patterns are arbitrary nested patterns. The third
  /// field carries labelled/optional patterns in source order as
  /// `(label, pattern, is_question_form)` triples; empty for a
  /// purely positional spelling.
  SPConstr(String, Array[SubPattern], Array[(String, SubPattern, Bool)])
  /// `(p0, p1, ...)` tuple pattern (arity >= 2; the parser gives a
  /// single-element `(p,)` as a plain `Var`/`Constant` pattern).
  SPTuple(Array[SubPattern])
  /// `[p0, p1, ...]` closed array pattern, or an open pattern
  /// `[p0, ..rest, pn]` / `[p0, .., pn]` when `rest` is `Some` /
  /// `None` (see `SPArray` below).
  SPArray(Array[SubPattern], Array[SubPattern], String?)
  /// `u16le(inner)` / `u16be(inner)` / `u32le(inner)` /
  /// `u32be(inner)` integer-literal pattern constructor over a
  /// `Bytes`/`Array[Byte]` scrutinee: the next two (resp. four)
  /// bytes read as a little-/big-endian `UInt16` (resp. `UInt`),
  /// which must match `inner` (typically a binder). Fields are
  /// `(little-endian, byte width, inner pattern)`.
  SPEndianPair(Bool, Int32, SubPattern)
  /// String literal pattern (`"..."`); matches a `String` scrutinee
  /// by exact code-unit equality. Value is the decoded UTF-16 code
  /// units, mirroring `SStringLit`.
  SPStringLit(Array[Int32])
  /// Range pattern, normalised so `lo` is always the lower bound and
  /// `hi` the upper bound: matches when `lo <= x` and `x <= hi`
  /// (`inclusive_hi`) or `x < hi` (otherwise). Endpoints are integer,
  /// char, byte or float/double literal patterns, or `SPWild`
  /// (unbounded on that side). Parser `RangeKind::Inclusive`
  /// (`lo..=hi`, `lo..<hi` maps via `Exclusive`) and
  /// `InclusiveReverse` (`hi>=..lo`) both set `inclusive_hi`;
  /// `Exclusive` (`lo..<hi`) and `ExclusiveReverse` (`hi>..lo`) clear
  /// it; the reverse kinds swap the parser's operand order during
  /// extraction. Float/Double ranges are a frontend extension: core
  /// rejects them ("Type Float is not supported by range pattern"),
  /// but the parser expresses them identically, so they lower to the
  /// same ordered `fcmp` predicates (NaN fails every ordered
  /// comparison and falls through to the next case).
  SPRanged(SubPattern, SubPattern, Bool)
  /// Or-pattern `p1 | p2 | ...` (parser `Pattern::Or`, flattened
  /// right-associatively). Every branch must bind the same set of
  /// names (checked by typecheck); lowering tries the branches in
  /// order and binds from the first branch on success.
  SPOr(Array[SubPattern])
}

///|
priv struct SubMatchCase {
  pattern : SubPattern
  /// `if <expr>` guard, evaluated (with the pattern's bindings in
  /// scope) only after the pattern matches; a false guard falls
  /// through to the next case. `None` for unguarded cases.
  guard_ : SubExpr?
  body : SubExpr
}

///|
/// The optional `if <guard>` clause of a list comprehension.
/// A plain expression (`GBool`) must be `Bool`; an `is` guard
/// (`GIs`) pattern-matches its scrutinee, and the pattern's
/// bindings are in scope in the comprehension body only on a
/// match. A `scrutinee is pat && rest` guard (`GIsAnd`) matches
/// like `GIs` and additionally requires `rest` (checked with the
/// pattern bindings in scope) to be `Bool`. Only the top-level
/// `&&` form counts: `x is P || y` stays a plain Bool guard,
/// since the body may be entered via the right operand where the
/// bindings are not in scope.
priv enum ListCompGuard {
  GBool(SubExpr)
  GIs(SubExpr, SubPattern)
  GIsAnd(SubExpr, SubPattern, SubExpr)
}

///|
/// Untyped subset AST, extracted from `moonbitlang/parser` syntax nodes.
priv enum SubExpr {
  SIntLit(Int32)
  /// Plain (no-suffix) integer literal whose value does not fit in
  /// `Int32` but fits in `Int64` (e.g. `9223372036854775807`,
  /// `0x9E3779B1`). The typechecker narrows it by context:
  /// `Int64`/`UInt`/`UInt64` declarations take the value directly,
  /// `Byte`/`Int16`/`UInt16` truncate, a float comparison converts
  /// it to the float operand's type, and every other context rejects
  /// it as out of `Int` range.
  SIntWideLit(Int64)
  /// The bare magnitude `9223372036854775808` (the parser folds
  /// `-9223372036854775808` into this text). Representable only as
  /// the negative of `Int64` minimum or as `2^63` in a `UInt64`
  /// declaration or a float comparison; rejected elsewhere.
  SIntOverflowLit
  /// Plain (no-suffix) integer literal above `Int64` maximum but
  /// within `UInt64` (e.g. `18446744073709551615`,
  /// `0xFFFFFFFFFFFFFFFF`); only a `UInt64` context accepts it.
  SIntUInt64Lit(UInt64)
  /// `Int64` literal (`42L`).
  SInt64Lit(Int64)
  /// `UInt` literal (`42U`).
  SUIntLit(UInt32)
  /// `UInt64` literal (`42UL`).
  SUInt64Lit(UInt64)
  /// `Float` literal (`2.25F`); the parser strips the `F` suffix.
  SFloatLit(Float)
  /// `Double` literal (`2.25`).
  SDoubleLit(Double)
  /// Byte literal (`b'...'`, e.g. `b'A'`, `b'\xFF'`); value in
  /// `[0, 255]`.
  SByteLit(Int32)
  /// Char literal (`'...'`, e.g. `'A'`, `'\u{4E2D}'`, `'😀'`);
  /// value is the Unicode scalar (code point), `0..=0x10FFFF`
  /// excluding the surrogate range `0xD800..=0xDFFF`.
  SCharLit(Int32)
  /// Bytes literal (`b"..."`); raw bytes (ASCII/UTF-8), already
  /// escape-decoded.
  SBytesLit(Array[Int32])
  SBoolLit(Bool)
  SUnitLit
  SVar(String)
  SCall(String, Array[SubExpr])
  /// A trait associated-function call in qualified form
  /// (`Hash::hash(value)`, `Compare::compare(x, y)`): the trait
  /// name, method name and arguments in source order. The first
  /// argument is the `Self` value (the receiver of the impl
  /// method); typecheck resolves it against the program's impls
  /// for that trait and method, like a dot call. Only traits
  /// whose associated functions take the `Self` value as a real
  /// argument are routed here; zero-argument associated functions
  /// (`Default::default`) keep the `unsupported` rejection.
  STraitStaticCall(String, String, Array[SubExpr])
  /// A call with labelled/optional arguments (`f(x, name=v, name~,
  /// name?=v)`): the positional arguments in order, then the
  /// labelled ones as `(label, value, is_question_form)` triples.
  /// `is_question_form` is true for the `name?` / `name?=v` spellings
  /// targeting a `?` parameter (the value is an `Option[T]` as-is);
  /// `name=` on a `?` parameter wraps the value in `Some` (see
  /// typecheck). Typecheck resolves the labels against the callee
  /// signature and rewrites to a plain `SCall` with defaults
  /// filled, so lowering never sees this form.
  SLabelledCall(String, Array[SubExpr], Array[(String, SubExpr, Bool)])
  SBin(String, SubExpr, SubExpr)
  SUn(String, SubExpr)
  /// `let name [: ann] = rhs; body` — the annotation (when present)
  /// is an `expected` hint for the RHS (anonymous record literals
  /// resolve through it) and a strict check on the RHS type.
  SLet(String, Ty?, SubExpr, SubExpr)
  SLetDiscard(SubExpr, SubExpr)
  SIf(SubExpr, SubExpr, SubExpr?)
  SMatch(SubExpr, Array[SubMatchCase])
  SReturn(SubExpr?)
  SSeq(Array[SubExpr], SubExpr)
  /// `defer expr; body`: `expr` is captured as a zero-argument
  /// closure at the defer point and runs (LIFO) when the enclosing
  /// function returns normally or via `return`.
  SDefer(SubExpr, SubExpr)
  /// `while cond { body } nobreak { else }?` (else is the `nobreak`
  /// block; present only when the loop yields a value — see
  /// typecheck. Without it the result is Unit; `else` rejected)
  SWhile(SubExpr, SubExpr, SubExpr?, String?)
  /// `while scrutinee is pattern { body } nobreak { else }?`: the
  /// scrutinee is re-evaluated at the loop head each iteration and
  /// the body runs (with the pattern's bindings in scope) only when
  /// the pattern matches; a non-match exits to the `nobreak` block
  /// (or Unit). `continue` re-evaluates the scrutinee.
  SWhileIs(SubExpr, SubPattern, SubExpr, SubExpr?, String?)
  /// `for binder = init, ...; cond?; step, ... { body } nobreak { else }?`
  /// (`is_iterator` marks the semicolon-less iterator form
  /// `for x = expr { body }`: no condition, no step block; the body
  /// falls through by re-evaluating the init expressions, while a
  /// valued `continue` supplies the new binder values. The `else`
  /// is the `nobreak` block; present only when the loop yields a
  /// value. Without it the result is Unit)
  SFor(
    Array[(String, SubExpr)],
    SubExpr?,
    Array[(String, SubExpr)],
    SubExpr,
    SubExpr?,
    String?,
    Bool,
  )
  /// `for name in lo op hi` where op is `..<`/`..=`/`..<=`/`>=..`/`>..`
  /// (lo/hi must both be Int; inclusive/reverse flags carry the
  /// operator's endpoint and direction semantics; `else` is the
  /// `nobreak` block, present only when the loop yields a value)
  SForEach(String, SubExpr, SubExpr, SubExpr, SubExpr?, String?, Bool, Bool)
  /// `let mut name (: Ty)? = rhs; body` — the annotation, if present,
  /// participates in type inference: it drives the empty-array-literal
  /// element type and is checked against the RHS type.
  SLetMut(String, Ty?, SubExpr, SubExpr)
  /// `name = rhs` or `name += rhs` etc. (augmented op name or None)
  SAssign(String, SubExpr, String?)
  /// `break value?` (label is a String?; a valued break yields the
  /// target block/loop's result, which must unify with the other
  /// break values and the fall-through value — see typecheck)
  SBreak(SubExpr?, String?)
  /// `continue` / `continue expr, ...` (label is a String?; values
  /// must match the enclosing loop's binder count in typecheck)
  SContinue(Array[SubExpr], String?)
  /// `label~: { body }` (LabelledBlock; body is lowered with the label bound)
  SLabelledBlock(String, SubExpr)
  /// String literal, already escape-decoded into UTF-16 code units.
  SStringLit(Array[Int32])
  /// `builder <+ template` (parser `TemplateWriting`): append the
  /// interpolated template to a `StringBuilder` receiver. `parts`
  /// are the template's elements in order — `SStringLit` fragments
  /// and `SToString` holes (the same desugaring as `extract_interp`).
  /// Typecheck requires a `StringBuilder` receiver; other
  /// receivers keep the rejection.
  STemplateWrite(SubExpr, Array[SubExpr])
  /// Function literal `fn(params) -> Ret { body }` or `(params) => body`.
  /// Parameters carry explicit annotations; the return type is optional
  /// (omitted means `Unit`). The body is an ordinary subset expression;
  /// free variables are captured at typecheck time.
  SClosure(Array[(String, Ty)], Ty?, Bool, SubExpr)
  /// Call of an arbitrary expression value `callee(args...)`. This is how
  /// closures are invoked; direct calls to top-level functions use
  /// `SCall` instead. (Top-level function names used as values are
  /// rewritten to `SClosure` of a zero-capture wrapper by the extractor.)
  SCallExpr(SubExpr, Array[SubExpr])
  /// Array literal `[e0, e1, ...]` (elements must all share one type:
  /// `Int`, `Bool`, `String`, or a nested `Array[...]`; no spread)
  SArrayLit(Array[SubExpr])
  /// Empty array iterator `[||]` (core `Iter::Iter` with an always-
  /// exhausted next closure): a lazy single-pass `Iter[T]` that
  /// immediately yields `None`. Its element type is fixed only by
  /// the expected type at the use site (e.g. a function declared
  /// `-> Iter[Float]`); without one it is rejected at typecheck.
  /// Modeled as `Iter < | () => None`, sharing `SIterConstr`.
  SIterEmpty
  /// Non-empty array iterator literal `[| e0, e1, ... |]`: a
  /// single-pass `Iter[T]` yielding the elements in order. The
  /// element type is inferred from the elements (or fixed by an
  /// expected `Iter[T]`); lowering materializes the elements as
  /// a fresh `Array[T]` and synthesizes a stateful next-closure
  /// over it (the same construction as `Iter[T]` parameters).
  SIterArrayLit(Array[SubExpr])
  /// `a[i]` (index read)
  SIndexGet(SubExpr, SubExpr)
  /// `a[i] = v` or `a[i] op= v` (index write; aug op name or None)
  SIndexSet(SubExpr, SubExpr, SubExpr, String?)
  /// `x.clear()` on a `let mut` array field: `x.field` as a
  /// `SField` receiver, clearing the `{ buf, len }` shell.
  SClearField(SubExpr, String)
  /// `xs.length()` / `s.length()` (zero-arg length method)
  SLength(SubExpr)
  /// `xs.push(v)` (core `Array::push`; receiver must be `let mut`)
  SPush(SubExpr, SubExpr)
  /// `xs.insert(index, v)` (core `Array::insert`; receiver must
  /// be `let mut`): inserts `v` at `index`, shifting later
  /// elements right.
  SArrayInsert(SubExpr, SubExpr, SubExpr)
  /// `xs.pop()` (core `Array::pop`; receiver must be a `let mut`
  /// `Array[T]` binding): removes and returns the last element as
  /// `Option[T]`, or `None` when the array is empty.
  SPop(SubExpr)
  /// `xs.append(other)` (core `Array::append`; receiver must be `let mut`)
  SAppend(SubExpr, SubExpr)
  /// `xs.map(f)` (core `Array::map`; f is a `(T) -> U` closure value)
  SMap(SubExpr, SubExpr)
  /// `xs.get(i)` (core `Array::get`: `Some(elem)` in bounds, `None`
  /// otherwise; never traps) or `bs.get(i)` (`Bytes::get`, same
  /// `Option[Byte]` result)
  SGet(SubExpr, SubExpr)
  /// `Byte(x)` (core `Byte::Byte` identity) or `x.to_byte()` (core
  /// `Int32::to_byte`: low 8 bits). Argument must be `Int` or
  /// `Byte`; result `Byte`.
  SByteConv(SubExpr)
  /// `x.lnot()` (core's bitwise NOT on every integer type): flips
  /// all bits within the operand's width. parser 0.4.10 has no `~`
  /// prefix token, so `.lnot()` is the only spelling.
  SLNot(SubExpr)
  /// `x.to_char()` (core `Int32::to_char` / `UInt16::to_char` /
  /// `Byte::to_char`): `Int`/`UInt`/`Byte` code point -> `Char?`
  /// (`Some` when the value is a valid Unicode scalar).
  SCharFromInt(SubExpr)
  /// `c.to_int()` (core `Char::to_int`): code point -> `Int`;
  /// identity on the `i32` container.
  SCharToInt(SubExpr)
  /// `c.to_uint()` (core `Char::to_uint`): code point -> `UInt`;
  /// identity on the `i32` container.
  SCharToUInt(SubExpr)
  /// `Bytes::make(len, init)` (core `Bytes::make`).
  SBytesMake(SubExpr, SubExpr)
  /// `Bytes::from_array(xs)` (core `Bytes::from_array` on
  /// `Array[Byte]`).
  SBytesFromArray(SubExpr)
  /// A bare `[e0, e1, ...]` literal in a `Bytes` expected context
  /// (core `float::to_be_bytes` / `to_le_bytes`): the elements are
  /// `Bytes::makei(len, f)` (core `Bytes::makei`; `len <= 0` yields
  /// an empty `Bytes`, otherwise element `i` is `f(i)`).
  SBytesMakei(SubExpr, SubExpr)
  /// `get_view(start~, end?)` (core `Bytes::get_view` /
  /// `BytesView::get_view` / `ArrayView::get_view` /
  /// `Array::get_view`): an option-returning window; `None` when
  /// `0 <= start <= end <= length` fails (unlike `exact_view`,
  /// never traps). `end` defaults to the length, `start` to 0.
  /// The receiver type decides at typecheck: Bytes/BytesView yield
  /// `BytesView?`, `Array[T]` / `ArrayView[T]` yield
  /// `ArrayView[T]?`; `MutArrayView` receivers are rejected.
  SGetView(SubExpr, SubExpr?, SubExpr?)
  /// `bs.subbytes(start, end?)` (frontend extension — core has no
  /// `subbytes`): a fresh owned `Bytes` copy of `bs[start..end]`
  /// (defaults: start 0, end the length; out-of-bounds traps).
  SBytesSubbytes(SubExpr, SubExpr, SubExpr?)
  /// `v.code_unit_iter()` (core `StringView::code_unit_iter`, an
  /// `#intrinsic("%stringview.code_unit_iter")` declaration) — lazy
  /// `Iter[UInt16]` over the view's UTF-16 code units. Synthesized
  /// only for that one `#intrinsic` declaration.
  SStringViewIter(SubExpr)
  /// `s.to_bytes()` (core `String::to_bytes`: UTF-16LE bytes).
  SStringToBytes(SubExpr)
  /// `xs.set(i, v)` (core `Array::set`; receiver must be `let mut`,
  /// out-of-bounds traps via `mb_abort`)
  SSet(SubExpr, SubExpr, SubExpr)
  /// `xs.contains(v)` (core `Array::contains`; `Eq` element types only)
  /// or `s.contains(sub)` (core `String::contains`; empty needle is
  /// true) — dispatched on the receiver type at typecheck.
  SContains(SubExpr, SubExpr)
  /// `xs.slice(start, end?)` — a fresh `Array[T]` copy of `xs[start..end]`
  /// (out-of-bounds traps via `mb_abort`)
  SSlice(SubExpr, SubExpr, SubExpr?)
  /// `xs.rev()` (core `Array::rev`) — a fresh `Array[T]` in reverse
  /// order; the receiver is unchanged.
  SRev(SubExpr)
  /// `xs.rev_in_place()` (core `Array::rev_in_place`; receiver must be
  /// `let mut`) — reverse in place, result `Unit`.
  SRevInPlace(String)
  /// `v.rev_in_place()` on a `MutArrayView[T]` receiver expression
  /// (core `MutArrayView::rev_in_place`, e.g. `arr.mut_view(..).rev_in_place()`):
  /// the view's backing range is reversed in place; result `Unit`.
  SRevInPlaceView(SubExpr)
  /// `xs.sort()` (core `Array::sort`; receiver must be `let mut`) —
  /// in-place ascending sort of `Compare` scalar elements, result
  /// `Unit`. (Frontend extension names `reverse`/`sort` are rejected;
  /// core has no such methods.)
  SSort(String)
  /// `v.sort()` on a `MutArrayView[T]` receiver expression (core
  /// `MutArrayView::sort`, e.g. `self.mut_view().sort()`): the view's
  /// backing range is sorted in place; result `Unit`.
  SSortView(SubExpr)
  /// `xs.sort_by(cmp)` (core `Array::sort_by`; receiver must be
  /// `let mut`) — in-place unstable sort ordered by the comparator
  /// `cmp : (T, T) -> Int` (negative/zero/positive means `<`/`=`/`>`),
  /// result `Unit`.
  SSortBy(String, SubExpr)
  /// `v.sort_by(cmp)` on a `MutArrayView[T]` receiver expression
  /// (core `MutArrayView::sort_by`): the view's backing range is
  /// sorted in place; result `Unit`.
  SSortByView(SubExpr, SubExpr)
  /// `xs.sort_by_key(map)` (core `Array::sort_by_key` /
  /// `FixedArray::sort_by_key`; receiver must be `let mut`) — in-place
  /// unstable sort ordered by the key `map : (T) -> K` (the element
  /// type is unrestricted; the key type is narrowed to ordered
  /// scalars in the subset), result `Unit`.
  SSortByKey(String, SubExpr)
  /// `v.sort_by_key(map)` on a `MutArrayView[T]` receiver expression
  /// (core `MutArrayView::sort_by_key`): the view's backing range is
  /// sorted in place; result `Unit`.
  SSortByKeyView(SubExpr, SubExpr)
  /// `xs.copy()` (core `Array::copy`) — a fresh `Array[T]` holding a
  /// copy of every element; reference elements are incref'd, not
  /// transferred.
  SCopy(SubExpr)
  /// `xs.contains_all(other)` — frontend extension (core has no such
  /// method): `true` when every element of `other` occurs in `xs`
  /// (multiplicity ignored, like a set membership check).
  SContainsAll(SubExpr, SubExpr)
  /// `a.concat(b)` — frontend extension (core has no `Array::concat`;
  /// the nearest core spelling is `a + b` via `Add` / `a.append(b)`)
  /// returning a fresh `Array[T]` with the elements of `a` then `b`.
  SConcat(SubExpr, SubExpr)
  /// `xs[start:end]` / `xs[start:]` / `xs[:end]` / `xs[:]` — a read-only
  /// `ArrayView[T]` into `xs[start..end]` (defaults: start 0, end the
  /// length; out-of-bounds traps via `mb_abort`)
  SArrayView(SubExpr, SubExpr?, SubExpr?)
  /// `xs.mut_view(start~, end?)` — a writable `MutArrayView[T]` into
  /// `xs[start..end]` (defaults: start 0, end the length;
  /// out-of-bounds traps via `mb_abort`)
  SMutArrayView(SubExpr, SubExpr?, SubExpr?)
  /// `v.exact_view(start~, end?)` (core `Array::exact_view` /
  /// `ArrayView::exact_view` / `MutArrayView::exact_view`) — a
  /// read-only `ArrayView[T]` into a sub-range of the receiver
  /// (bounds relative to the receiver; defaults: start 0, end the
  /// receiver's length; out-of-bounds traps via `mb_abort`)
  SExactView(SubExpr, SubExpr?, SubExpr?)
  /// `v.start_offset()` (core `ArrayView::start_offset` /
  /// `MutArrayView::start_offset`) — the view's absolute start index
  /// in the backing array. Receiver must be `ArrayView[T]` or
  /// `MutArrayView[T]` (`Array` rejected at typecheck).
  SStartOffset(SubExpr)
  /// `v.unsafe_get(index)` (core `ArrayView::unsafe_get` /
  /// `MutArrayView::unsafe_get`, `#unsafe`) — unchecked read at
  /// `buf[start + index]`; out-of-bounds is UB (no trap branch).
  /// Receiver must be `ArrayView[T]` or `MutArrayView[T]`.
  SUnsafeGet(SubExpr, SubExpr)
  /// `v.unsafe_set(index, value)` (core `MutArrayView::unsafe_set`,
  /// `#unsafe`) — unchecked write at `buf[start + index]`;
  /// out-of-bounds is UB (no trap branch). Receiver must be
  /// `MutArrayView[T]`; expression-level (no `let mut` slot needed).
  SUnsafeSet(SubExpr, SubExpr, SubExpr)
  /// `v.unsafe_view(start~, end~)` (core `ArrayView::unsafe_view` /
  /// `MutArrayView::unsafe_view` / `FixedArray::unsafe_view`,
  /// `#unsafe`) — unchecked sub-view; `start~`/`end~` are both
  /// required labelled arguments (positionals rejected at extraction).
  /// Bounds are relative to the current view window (view receivers)
  /// or the FixedArray start (FixedArray receiver).
  SUnsafeView(SubExpr, SubExpr, SubExpr)
  /// `v.unsafe_mut_view(start~, end~)` (core `Array::unsafe_mut_view`
  /// / `MutArrayView::unsafe_mut_view`, `#unsafe`) — unchecked
  /// writable sub-view; both bounds are required labelled arguments.
  /// Bounds are relative to the container (`Array`) or the current
  /// view window (`MutArrayView`).
  SUnsafeMutView(SubExpr, SubExpr, SubExpr)
  /// `v.blit_from_array(source, dst_offset~?)` (core
  /// `MutArrayView::blit_from_array`) — copy every element of the
  /// read-only `ArrayView` `source` into the writable receiver at
  /// relative offset `dst_offset` (default 0, represented as `None`).
  /// Overlap is handled as if the source were copied before writing
  /// (memmove order). Result `Unit`; bounds violations trap via
  /// `mb_abort`.
  SBlitFromArray(SubExpr, SubExpr, SubExpr?)
  /// `#intrinsic("%fixedarray.fill")` ranged fill: write `value` into
  /// `target[start .. start+len)` (core `FixedArray::unchecked_fill`
  /// and `UninitializedArray::unchecked_fill`). No bounds check
  /// (unsafe core contract); reference elements are incref'd per
  /// slot and any previously stored reference element is released.
  /// Result `Unit`.
  SFixedArrayFill(SubExpr, SubExpr, SubExpr, SubExpr)
  /// `FixedArray::fill(self, value, start~, end?)` (core
  /// `builtin/fixedarray.mbt`): guarded fill of
  /// `target[start .. end)` (`end` defaults to the length).
  /// Result `Unit`.
  SFixedArrayFillChecked(SubExpr, SubExpr, SubExpr, SubExpr?)
  /// `#intrinsic("%fixedarray.copy")`: bulk copy of `len` elements
  /// from `src[src_offset .. src_offset+len)` into
  /// `dst[dst_offset .. dst_offset+len)` (core
  /// `FixedArray::unsafe_blit`,
  /// `UninitializedArray::unsafe_blit_fixed` and
  /// `Array::unsafe_blit`, the latter delegating through
  /// `dst.buffer().0` / `src.buffer().0`). Memmove order when
  /// `dst` and `src` alias; no bounds check. Result `Unit`.
  SFixedArrayCopy(SubExpr, SubExpr, SubExpr, SubExpr, SubExpr)
  /// `FixedArray::blit_from_bytes(self, bytes_offset, src,
  /// src_offset, length)` (core `builtin/bytes.mbt`): guarded bulk
  /// copy of `length` bytes from `src` (`Bytes`) into a
  /// `FixedArray[Byte]` receiver; out-of-range ranges trap.
  /// Result `Unit`.
  SFixedArrayBlitFromBytes(SubExpr, SubExpr, SubExpr, SubExpr, SubExpr)
  /// `FixedArray::blit_from_bytesview(self, bytes_offset, src)`
  /// (core `builtin/bytes.mbt`): guarded bulk copy of the whole
  /// `BytesView` `src` into a `FixedArray[Byte]` receiver;
  /// out-of-range ranges trap. Result `Unit`.
  SFixedArrayBlitFromBytesView(SubExpr, SubExpr, SubExpr)
  /// `FixedArray::copy(self)` (core `builtin/fixedarray.mbt`):
  /// a fresh `FixedArray` holding a copy of every element.
  /// Result `FixedArray[T]`.
  /// `FixedArray::is_sorted(arr)` (core `builtin/array_sort.mbt`):
  /// `true` iff every adjacent pair satisfies `prev <= next` under
  /// the element `Compare` order (empty / singleton arrays are
  /// sorted). The element type must be one of the sortable scalar
  /// types (`sort`'s set); generic `Compare` impls over user
  /// types are not dispatched in the subset.
  SIsSorted(SubExpr)
  /// `#intrinsic("%fixedarray.make_with_blit")` with an
  /// `UninitializedArray[T]` source: allocate a fresh
  /// `UninitializedArray[T]` of `allocate_len` and blit `blit_len`
  /// elements from `src[src_offset ..)` into it at `dst_offset`
  /// (core `UninitializedArray::unsafe_make_and_blit` /
  /// `unsafe_make_and_blit_from_fixed`). The fresh payload is
  /// uninitialized outside the blit range; no bounds check.
  SUninitMakeWithBlit(SubExpr, SubExpr, SubExpr, SubExpr, SubExpr)
  /// Checked variant of `SUninitMakeWithBlit` (core
  /// `UninitializedArray::make_and_blit`): like the unsafe form,
  /// but the bounds are checked first — `allocate_len >= 0`,
  /// `len >= 0`, `src_offset >= 0` and `dst_offset >= 0`, and
  /// both ranges fit (`src_offset + len <= src.length()`,
  /// `dst_offset + len <= allocate_len`) — trapping via
  /// `mb_abort` when any check fails. Arguments are in the
  /// checked declaration's order (`src, allocate_len, len,
  /// src_offset, dst_offset`); the source must be an
  /// `UninitializedArray` (a `FixedArray` source keeps the
  /// unchecked spelling).
  SUninitMakeAndBlit(SubExpr, SubExpr, SubExpr, SubExpr, SubExpr)
  /// `#intrinsic("%fixedarray.make_with_init_blit")` with an
  /// `UninitializedArray[T]` source: allocate a fresh
  /// `UninitializedArray[T]` of `allocate_len`, fill it with `init`,
  /// then blit `blit_len` elements from `src[src_offset ..)` into
  /// it at `dst_offset` (core
  /// `UninitializedArray::unsafe_make_and_blit_with_init`).
  SUninitMakeWithInitBlit(SubExpr, SubExpr, SubExpr, SubExpr, SubExpr, SubExpr)
  /// Checked `FixedArray::make_and_blit(src, allocate_len~, init~,
  /// len~, src_offset~=0, dst_offset~=0)`: allocate a fresh
  /// `FixedArray[T]` of `allocate_len` filled with `init`, then
  /// blit `len` elements from `src[src_offset ..)` into it at
  /// `dst_offset`. The bounds are checked first (`allocate_len`,
  /// `len`, `src_offset` and `dst_offset` non-negative and both
  /// ranges fit) and trap via `mb_abort` when a check fails.
  /// Arguments are in the declaration's order (`src, allocate_len,
  /// init, len, src_offset, dst_offset`); the source must be a
  /// `FixedArray`.
  SFixedArrayMakeAndBlit(SubExpr, SubExpr, SubExpr, SubExpr, SubExpr, SubExpr)
  /// `v.clamped_view(start~, end?)` (core `ArrayView::clamped_view` /
  /// `Array::clamped_view` / `MutArrayView::clamped_view`) — a
  /// sub-view with `start`/`end` each clamped to `[0, length]` and
  /// `hi = max(hi, lo)`; never traps. Receiver must be `Array[T]`,
  /// `ArrayView[T]` or `MutArrayView[T]`.
  SClampedView(SubExpr, SubExpr?, SubExpr?)
  /// `v.to_owned()` (core `ArrayView::to_owned`) — a fresh owned
  /// `Array[T]` holding the view's elements (reference elements
  /// incref'd). Receiver must be `ArrayView[T]` (`MutArrayView`
  /// rejected at typecheck).
  STOOwned(SubExpr)
  /// `s.substring(start, end?)` (core `String::substring`, UTF-16 code
  /// units; out-of-bounds traps via `mb_abort`)
  SSubstring(SubExpr, SubExpr, SubExpr?)
  /// `s.find(sub)` / `s.index_of(sub)` (core `String::find` -> `Int?`,
  /// UTF-16 code units; `index_of` is the pre-rename alias spelling)
  SStringFind(SubExpr, SubExpr)
  /// `s.split(sep)` (core `String::split` -> `Iter[StringView]`, here
  /// collected into an `Array[String]`; empty separator splits into
  /// single UTF-16 code units)
  SStringSplit(SubExpr, SubExpr)
  /// `s.trim(chars~?)` (core `String::trim` -> `StringView`; here a
  /// fresh `String`, default `chars` is `"\t\n\r "`)
  SStringTrim(SubExpr, SubExpr?)
  /// `s.to_lower()` / `s.to_upper()` (core ASCII-only case fold)
  SStringCase(SubExpr, Bool)
  /// `s.unsafe_range_equal(start~, other, other_start~, len~)` (core
  /// `String::unsafe_range_equal`): compares `len` UTF-16 code units
  /// at offsets `start` / `other_start` of `s` / `other`. Synthesized
  /// only for `#intrinsic("%string.unsafe_range_equal")` declarations;
  /// lowers to `mb_string_range_equal`.
  SStringRangeEqual(SubExpr, SubExpr, SubExpr, SubExpr, SubExpr)
  /// `bs.unsafe_range_equal(start~, other, other_start~, len~)` (core
  /// `Bytes::unsafe_range_equal`): compares `len` bytes at offsets
  /// `start` / `other_start` of `bs` / `other`. Synthesized only
  /// for the `#intrinsic("%bytes.unsafe_range_equal")` declaration;
  /// lowers to `mb_bytes_range_equal` (out-of-bounds aborts).
  SBytesRangeEqual(SubExpr, SubExpr, SubExpr, SubExpr, SubExpr)
  /// `bs.unsafe_read_uint{16,32,64}_{be,le}(index)` (core
  /// `Bytes::unsafe_read_uint*` / private `FixedArray[Byte]`
  /// `fixedarray_read_*`, same `#intrinsic` names): unchecked
  /// multi-byte read; the kind string names the width and byte
  /// order (`"16le"`, `"32be"`, ...). Synthesized only for the
  /// `#intrinsic` declarations; lowers to an `mb_bytes_read_*`
  /// runtime call.
  SBytesReadInt(SubExpr, SubExpr, String)
  /// `fa.unsafe_write_uint{16,32,64}_{be,le}(index, value)` (core
  /// `FixedArray::unsafe_write_uint*` on `FixedArray[Byte]`):
  /// unchecked multi-byte write; the kind string names the width
  /// and byte order. Synthesized only for the `#intrinsic`
  /// declarations; lowers to an `mb_bytes_write_*` runtime call.
  SBytesWriteInt(SubExpr, SubExpr, SubExpr, String)
  /// `s.code_units()` (core `String::code_units`) / `v.code_units()`
  /// (core `StringView::code_units`): an `ArrayView[UInt16]` of the
  /// receiver's UTF-16 code units. Materialized by copying the
  /// backing string's `uint16` payload into a fresh `i32`-slot
  /// `Array[UInt16]` (the subset's `Array[UInt16]` storage), then
  /// viewing the `[start, end)` window — a `String` receiver views
  /// `[0, length)`, a `StringView` receiver views its own window.
  /// Synthesized only for the two `#intrinsic` declarations.
  SStringCodeUnits(SubExpr)
  /// A `%v128.*` SIMD intrinsic call (core `builtin/simd.mbt`):
  /// the intrinsic name and the argument expressions, in declared
  /// order. Synthesized only for the 17 plain-function
  /// `#intrinsic` declarations (`i8x16_splat`, `i16x8_splat`,
  /// `v128_load`, `v128_load_i16x8`, `v128_store_i16x8`,
  /// `v128_and`, `v128_or`, `v128_any_true`, `i16x8_add`,
  /// `i16x8_sub`, `i16x8_le_u`, `i8x16_eq`, `i16x8_eq`,
  /// `i8x16_bitmask`, `i16x8_bitmask`, `i8x16_all_true`,
  /// `i16x8_all_true`); typecheck validates arity and argument
  /// types strictly per op, lowering simulates every op on the
  /// four `i32` words of the `V128` object.
  SV128(String, Array[SubExpr])
  /// `x.to_string()` for `Int`/`Bool`/`String` (core `Show::to_string`)
  SToString(SubExpr)
  /// `x.to_string(radix~)` for integer receivers (core
  /// `Int::to_string` / `UInt::to_string` / `Int64::to_string` /
  /// `UInt64::to_string`): the radix expression is an `Int32`
  /// value, validated to `2..=36` at runtime by the helper.
  SToStringRadix(SubExpr, SubExpr)
  /// `println(x)` / `print(x)` for `Int`/`Bool`/`String` (core
  /// `println`/`print` via `println_mono`/`print_mono`)
  SPrint(SubExpr, Bool)
  /// `inspect(value)` / `inspect(value, content="...")`: the
  /// test-only `inspect` builtin. The value is formatted via
  /// `Show`; with `content~`, the formatted string must equal
  /// the expected string (as UTF-16 code units), else the test
  /// traps. `Some(expected)` for the content form, `None` for
  /// the print-only form.
  SInspect(SubExpr, SubExpr?)
  /// `assert_eq(a, b)` in a `test` block: both operands must be of
  /// one scalar type (`Int`/`Int64`/`UInt`/`UInt64`/`Int16`/
  /// `UInt16`/`Byte`/`Char`/`Float`/`Double`/`Bool`/`String`);
  /// a mismatch traps via `mb_abort` (see `compile_test_main`).
  SAssertEq(SubExpr, SubExpr)
  /// `assert_true(x)` in a `test` block: traps via `mb_abort` when
  /// `x` is false.
  SAssertTrue(SubExpr)
  /// `assert_false(x)` in a `test` block: traps via `mb_abort`
  /// when `x` is true.
  SAssertFalse(SubExpr)
  /// `parse_int(s)` (core `String::parse_int`, default `radix~ = 0`)
  SParseInt(SubExpr)
  /// `parse_int64(s)` (core `String::parse_int64`, default `radix~ = 0`)
  SParseInt64(SubExpr)
  /// `parse_uint(s)` (core `String::parse_uint`, default `radix~ = 0`)
  SParseUInt(SubExpr)
  /// `parse_uint64(s)` (core `String::parse_uint64`, default `radix~ = 0`)
  SParseUInt64(SubExpr)
  /// `parse_double(s)` (core `String::parse_double`)
  SParseDouble(SubExpr)
  /// `getenv(key)` — core `env::get_env_var` (runtime submodule
  /// `moonbit_rt_get_env_var`); `Some(value)` / `None`.
  SGetenv(SubExpr)
  /// `setenv(key, value)` — core `env::set_env_var`.
  SSetenv(SubExpr, SubExpr)
  /// `unsetenv(key)` — core `env::unset_env_var`.
  SUnsetenv(SubExpr)
  /// `read_file(path)` — synchronous subset of core `fs`
  /// (`mb_fs_read_file`); raises `Failure` on I/O error.
  SFileRead(SubExpr)
  /// `write_file(path, data)` — synchronous subset of core `fs`
  /// (`mb_fs_write_file`); raises `Failure` on I/O error.
  SFileWrite(SubExpr, SubExpr)
  /// `file_exists(path)` — core `fs::exists` semantics
  /// (`mb_fs_exists`); `NotFound` maps to `false`.
  SFileExists(SubExpr)
  /// `raise <expr>` — a user-level error raise. The value must be a
  /// `Failure` (a `String` payload, core `exception Failure`).
  /// Degraded to a jump to the innermost enclosing `STry` handler
  /// (or a trap when there is none); see `TETry` in typecheck.
  SUserRaise(SubExpr)
  /// `try <body> catch { <cases> } noraise { <noraise cases> }?` —
  /// the catch cases are match-like `SubMatchCase`s over the raised
  /// `Failure` value; the optional noraise cases run (with `Unit`
  /// as the scrutinee) when the body completes without raising.
  STry(SubExpr, Array[SubMatchCase], Array[SubMatchCase]?)
  /// `for p1, p2? in expr; init_name = init_expr, ...;
  /// continue_name = continue_expr, ... { body } nobreak { else }?`
  /// (names has one entry for the single-pattern form and two for
  /// the index/value form; init pairs are evaluated once before the
  /// first iteration, continue pairs are evaluated after each body
  /// iteration and after a plain `continue`; the `else` is the
  /// `nobreak` block, present only when the loop yields a value)
  SForEachArray(
    Array[String],
    SubExpr,
    Array[(String, SubExpr)],
    Array[(String, SubExpr)],
    SubExpr,
    SubExpr?,
    String?,
  )
  /// List comprehension `[ for patterns in expr if guard? => body ]`
  /// (the `is_iter` `|for …|` iterator form is rejected at
  /// extraction). `guard` is either a plain Bool expression
  /// (`Some(GBool(expr))`), a pattern guard `scrutinee is pat`
  /// (`Some(GIs(scrutinee, pattern))`), or a guarded pattern
  /// guard `scrutinee is pat && rest`
  /// (`Some(GIsAnd(scrutinee, pattern, rest))`): the pattern's
  /// bindings are in scope in `rest` and `body` only when it
  /// matches. Typecheck desugars this into a `let mut`
  /// accumulator + `SForEachArray` loop + `if`/`match` push, so
  /// lowering needs no comprehension path.
  SListComp(Array[String], SubExpr, ListCompGuard?, SubExpr)
  /// `raise Effect.op(args)` -- an effect operation call.
  SRaise(String, String, Array[SubExpr])
  /// `handle { body } with Effect { op(pats) => handler_body ... }`.
  /// Handler bodies are ordinary subset expressions; `resume(v)` inside
  /// a handler body is represented as `SResume`.
  SHandle(SubExpr, String, Array[SubHandlerClause])
  /// `resume(value)` inside a handler clause body.
  SResume(SubExpr?)
  /// `T::{ field: expr, ... }` struct literal. `fields` keep the
  /// source order; typecheck requires exactly the declared fields.
  SStructLit(String, Array[(String, SubExpr)])
  /// Anonymous record literal `{ field: expr, ... }` (no type name).
  /// Typecheck resolves it through the enclosing `expected` type
  /// (function return type, `let` annotation, match result type, or
  /// argument type) to a named struct and re-checks as an
  /// `SStructLit`; without a resolvable struct expectation it is
  /// rejected. `loc` is kept for that diagnostic.
  SAnonRecordLit(Array[(String, SubExpr)], @basic.Location)
  /// `{ base, field: expr, ... }` record update: a copy of `base`
  /// with the named fields replaced. The optional type name comes
  /// from the `Type::{ ... }` spelling; without one the struct
  /// type is inferred from the base expression.
  SRecordUpdate(SubExpr, String?, Array[(String, SubExpr)], @basic.Location)
  /// `x.field` (struct field read; also used for enum payload access
  /// only via `match` patterns, never directly).
  SField(SubExpr, String)
  /// `x.field = v` / `x.field op= v` (aug op name or None).
  SFieldSet(SubExpr, String, SubExpr, String?)
  /// `Variant(args...)` / `Variant` enum construction. The enum type
  /// name is recovered at typecheck from the variant table. The
  /// third field carries labelled/optional arguments in source
  /// order as `(label, value, is_question_form)` triples (see
  /// `extract_call_args`); empty for a purely positional spelling.
  SEnumConstr(String, Array[SubExpr], Array[(String, SubExpr, Bool)])
  /// `(e0, e1, ...)` tuple literal with two or more elements. The
  /// parser represents a single-element `(e,)` as a plain `Group`,
  /// so only arity >= 2 reaches here (see `extract_expr`).
  STupleLit(Array[SubExpr])
  /// `t.i` tuple field read (parser `Accessor::Index`).
  STupleField(SubExpr, Int32)
  /// `let pattern = rhs; body` where `pattern` is a destructuring
  /// pattern (tuple / constructor / array); a variable or `_`
  /// pattern keeps the dedicated `SLet` / `SLetDiscard` forms.
  SLetPattern(SubPattern, SubExpr, SubExpr)
  /// `HashMap([])` constructor (core `hashmap.HashMap::HashMap` /
  /// `from_array`): the key/value types come from the `expected`
  /// type (a `let mut` annotation or a function return type); a
  /// non-empty array literal of `(key, value)` tuples is seeded
  /// through the same path.
  SHashMapNew(SubExpr)
  /// `HashSet([])` constructor (core `hashset.HashSet::HashSet` /
  /// `from_array`): the element type comes from `expected`; a
  /// non-empty array literal is seeded through the same path.
  SHashSetNew(SubExpr)
  /// `FixedArray::make(len, init)` (core): a `FixedArray[T]` of
  /// `len` copies of `init`; `len <= 0` yields the empty array.
  /// The element type comes from `expected` (annotation or call
  /// context), falling back to the initializer's type.
  SFixedArrayMake(SubExpr, SubExpr)
  /// `UninitializedArray::make(len)` (core): an
  /// `UninitializedArray[T]` of `len` uninitialized slots;
  /// `len <= 0` yields the empty array. The element type comes
  /// from `expected` (annotation or call context) only — there is
  /// no initializer to infer from.
  SUninitMake(SubExpr)
  /// `FixedArray::unsafe_make_uninit_bytes(len)` (core): a
  /// `FixedArray[Byte]` of `len` uninitialized slots
  /// (`buffer_to_fixedarray(UninitializedArray::make(len))`, an
  /// identity reinterpretation of the same payload).
  SUninitBytesMake(SubExpr)
  /// `Array::unsafe_make_uninit(len)` (core): an `Array[T]` of
  /// `len` uninitialized slots, i.e. `{ buf: UninitializedArray::make(len), len }`;
  /// `len <= 0` yields the empty array. The element type comes
  /// from `expected` (annotation or call context) only.
  SArrayMakeUninit(SubExpr)
  /// `FixedArray::makei(len, f)` (core): element `i` is `f(i)` for
  /// `i` in `0..<len`; `len <= 0` yields the empty array. The
  /// function type comes from `expected` or from `f`'s own
  /// annotation.
  SFixedArrayMakei(SubExpr, SubExpr)
  /// `Array::makei(len, f)` (core): element `i` is `f(i)` for
  /// `i` in `0..<len`; `len <= 0` yields the empty array. The
  /// function type comes from `expected` or from `f`'s own
  /// annotation. Core's signature is `raise?`, but the subset
  /// only accepts non-raising closures (the same restriction as
  /// `FixedArray::makei`).
  SArrayMakei(SubExpr, SubExpr)
  /// `FixedArray::from_array(xs)` (core): an independent
  /// `FixedArray[T]` copy of an `Array[T]` (or `ArrayView` /
  /// `MutArrayView` / `FixedArray` source).
  SFixedArrayFromArray(SubExpr)
  /// `Array::from_fixed_array(xs)` (core): an independent
  /// `Array[T]` copy of a `FixedArray[T]`.
  SArrayFromFixedArray(SubExpr)
  /// `xs.is_empty()` (core `FixedArray::is_empty` / `Array::is_empty`):
  /// `length() == 0`.
  SIsEmpty(SubExpr)
  /// `m.set(k, v)` (core `HashMap::set`; receiver must be `let mut`,
  /// upsert semantics: an existing key replaces its value).
  SHashMapSet(String, SubExpr, SubExpr)
  /// `m.get(k)` (core `HashMap::get`: `Some(v)` / `None`).
  SHashMapGet(SubExpr, SubExpr)
  /// `c.remove(x)` (core `HashMap::remove` / `HashSet::remove`;
  /// receiver must be `let mut`; the binding type decides at
  /// typecheck).
  SContainerRemove(String, SubExpr)
  /// `m.contains(k)` (core `HashMap::contains`).
  SHashMapContains(SubExpr, SubExpr)
  /// `s.insert(v)` (core `HashSet::insert`; receiver must be `let mut`,
  /// duplicate inserts are a no-op).
  SHashSetInsert(String, SubExpr)
  /// `s.contains(v)` (core `HashSet::contains`).
  SHashSetContains(SubExpr, SubExpr)
  /// `a.union(b)` / `a.intersection(b)` / `a.difference(b)` /
  /// `a.symmetric_difference(b)` (core `HashSet` set algebra; the
  /// argument is a `HashSet[T]` expression, the result a fresh
  /// `HashSet[T]`). The first field is the operation name.
  SHashSetAlgebra(String, SubExpr, SubExpr)
  /// `a.is_disjoint(b)` / `a.is_subset(b)` / `a.is_superset(b)`
  /// (core `HashSet` predicates; result `Bool`). The first field is
  /// the predicate name.
  SHashSetPredicate(String, SubExpr, SubExpr)
  /// `m.merge(other)` (core `HashMap::merge`): a fresh map holding
  /// all entries of both maps, `other` winning on duplicate keys.
  SHashMapMerge(SubExpr, SubExpr)
  /// `c.retain(f)` (core `HashMap::retain` / `HashSet::retain`;
  /// receiver must be `let mut`; the binding type decides at
  /// typecheck. `true` keeps, `false` removes in place).
  SContainerRetain(String, SubExpr)
  /// `m.clear()` / `s.clear()` (core `HashMap::clear` /
  /// `HashSet::clear`; receiver must be `let mut`; typecheck
  /// dispatches on the binding type).
  SClear(String)
  /// `m.get_or_default(k, default)` (core `HashMap::get_or_default`:
  /// the default is an eager value, not a closure).
  SHashMapGetOrDefault(SubExpr, SubExpr, SubExpr)
  /// `m.update(k, f)` (core `HashMap::update`; `f : (V?) -> V?`,
  /// receiver must be `let mut`).
  SHashMapUpdate(String, SubExpr, SubExpr)
  /// `m.remove_and_get(k)` (core `HashMap::remove_and_get`;
  /// receiver must be `let mut`; result `Option[V]`).
  SHashMapRemoveAndGet(String, SubExpr)
  /// `m.get_or_init(k, init)` (core `HashMap::get_or_init`;
  /// `init : () -> V` is called only on a miss and inserted;
  /// receiver must be `let mut`; result `V`).
  SHashMapGetOrInit(String, SubExpr, SubExpr)
  /// `m.update_or_default(k, default, f)` (core
  /// `HashMap::update_or_default`; `f : (V) -> V` is applied to the
  /// current value on a hit, `default` is inserted on a miss without
  /// calling `f`; receiver must be `let mut`; result `Unit`).
  SHashMapUpdateOrDefault(String, SubExpr, SubExpr, SubExpr)
  /// `m.each(f)` (core `HashMap::each`; `f : (K, V) -> Unit` called
  /// once per entry; receiver must be `let mut`).
  SHashMapEach(String, SubExpr)
  /// `m.filter(f)` (core `HashMap::filter`; `f : (K, V) -> Bool`,
  /// `true` keeps; returns a fresh map, receiver unchanged).
  SHashMapFilter(SubExpr, SubExpr)
  /// `m.to_array()` (core `HashMap::to_array`): a fresh
  /// `Array[(K, V)]` in insertion order.
  SHashMapToArray(SubExpr)
  /// `HashMap::from_iter(iter)` (core `HashMap::from_iter`, a free
  /// function over `Iter[(K, V)]`): a fresh map, later pairs win on
  /// duplicate keys. The key/value types come from `expected`.
  SHashMapFromIter(SubExpr)
  /// `m.iter()` / `s.iter()` (core `HashMap::iter` /
  /// `HashSet::iter`): a lazy `Iter[(K, V)]` / `Iter[T]` over the
  /// container's child array(s). The receiver must be a `let mut`
  /// variable; typecheck dispatches on its type. Expression-only,
  /// like `SIter`.
  SContainerIter(String)
  /// `m.keys()` (core `HashMap::keys`): a lazy `Iter[K]`.
  SHashMapKeys(SubExpr)
  /// `m.values()` (core `HashMap::values`): a lazy `Iter[V]`.
  SHashMapValues(SubExpr)
  /// `x.method(args...)` trait method call (only when `x`'s type is a
  /// named struct/enum type; `length`/`push`/etc. stay dedicated).
  /// The labelled list (see `SLabelledCall`) is non-empty only for
  /// builtin `Type::method` calls; typecheck rejects it for impl
  /// methods.
  SMethodCall(SubExpr, String, Array[SubExpr], Array[(String, SubExpr, Bool)])
  /// `xs.iter()` (core `Array::iter`): a lazy single-pass `Iter[T]`
  /// over the array. Never bound or returned; consumed by
  /// `.map`/`.filter`/`.collect()`/`.count()`. (Also
  /// `ArrayView::iter` / `MutArrayView::iter` when the receiver is
  /// a view expression.)
  SIter(SubExpr)
  /// `Iter(size_hint=...) < | next` (core `Iter::Iter`, the
  /// reverse-pipe spelling): a lazy single-pass `Iter[T]` driven by
  /// a zero-argument `() -> T?` closure. `size_hint` is advisory
  /// only (evaluated once, validated as `Int`, ignored for
  /// exhaustion). The closure's `Option` payload type fixes `T`.
  SIterConstr(SubExpr?, SubExpr)
  /// `(expr : Type)` type ascription: the operand is checked
  /// against the annotation and must match it.
  SAscribe(SubExpr, Ty)
  /// `v.rev_iter()` (core `ArrayView::rev_iter` /
  /// `MutArrayView::rev_iter`): a lazy single-pass `Iter[T]` over
  /// the view in reverse order. `ArrayView[T]` or `MutArrayView[T]`
  /// (`Array` rejected at typecheck). Never bound or returned;
  /// consumed like `SIter`.
  SIterRev(SubExpr)
  /// `xs.iter2()` (core `Array::iter2` / `ArrayView::iter2` /
  /// `MutArrayView::iter2` / `Bytes::iter2` / `BytesView::iter2` /
  /// `FixedArray::iter2`): a lazy single-pass `Iter[(Int32, T)]`
  /// over the receiver, yielding the window-relative index (0-based)
  /// with each element. Degraded to a plain `Iter` of pairs (no
  /// `Iter2` type variant). Never bound or returned; consumed like
  /// `SIter`.
  SIter2(SubExpr)
  /// `lo..<hi` / `lo..=hi` / `lo>=..hi` / `lo>..hi` as a value (core
  /// `Int32::until` shape, unit step, `hi` exclusive unless
  /// `inclusive`): a lazy `Iter[Int]`. Bounds are evaluated once.
  SRange(SubExpr, SubExpr, Bool, Bool)
  /// `it.map(f)` on an `Iter[T]` (core `Iter::map`, lazy): returns
  /// `Iter[U]`. The receiver must be a chain expression, not a
  /// variable, so each iterator is consumed exactly once.
  SIterMap(SubExpr, SubExpr)
  /// `it.filter(f)` on an `Iter[T]` (core `Iter::filter`, lazy).
  SIterFilter(SubExpr, SubExpr)
  /// `it.take(n)` on an `Iter[T]` (core `Iter::take`, lazy): the
  /// first `n` elements (`n <= 0` yields none).
  SIterTake(SubExpr, SubExpr)
  /// `it.drop(n)` on an `Iter[T]` (core `Iter::drop`, lazy): skip
  /// the first `n` elements (`n <= 0` skips none).
  SIterDrop(SubExpr, SubExpr)
  /// `it.zip(other)` on an `Iter[T]` (core `Iter::zip`, lazy):
  /// element-wise pairs, stopping when either side is exhausted.
  SIterZip(SubExpr, SubExpr)
  /// `it.concat(other)` on an `Iter[T]` (core `Iter::concat`,
  /// lazy): `self`'s elements followed by `other`'s.
  SIterConcat(SubExpr, SubExpr)
  /// `it.find_first(f)` on an `Iter[T]` (core `Iter::find_first`):
  /// first element satisfying `f`, or `None`; stops pulling at the
  /// hit. (core has no `Iter::find`; the `find` spelling stays
  /// `String::find`.)
  SIterFindFirst(SubExpr, SubExpr)
  /// `it.any(f)` on an `Iter[T]` (core `Iter::any`): short-circuits
  /// at the first satisfying element.
  SIterAny(SubExpr, SubExpr)
  /// `it.all(f)` on an `Iter[T]` (core `Iter::all`): short-circuits
  /// at the first failing element.
  SIterAll(SubExpr, SubExpr)
  /// `it.fold(init~, f)` on an `Iter[T]` (core `Iter::fold`): left
  /// fold with `f : (R, X) -> R`; the initial value is a named
  /// `init~` argument in core.
  SIterFold(SubExpr, SubExpr, SubExpr)
  /// `it.take_while(f)` on an `Iter[T]` (core `Iter::take_while`,
  /// lazy): take elements while `f` holds; the first failing element
  /// is consumed and iteration stops.
  SIterTakeWhile(SubExpr, SubExpr)
  /// `it.drop_while(f)` on an `Iter[T]` (core `Iter::drop_while`,
  /// lazy): drop elements while `f` holds; the first failing
  /// element is yielded, later elements are yielded untested.
  SIterDropWhile(SubExpr, SubExpr)
  /// `it.filter_map(f)` on an `Iter[T]` (core `Iter::filter_map`,
  /// lazy): `f : (X) -> Y?`; `Some` values are yielded, `None`s
  /// skipped.
  SIterFilterMap(SubExpr, SubExpr)
  /// `it.flat_map(f)` on an `Iter[T]` (core `Iter::flat_map`, lazy):
  /// `f : (X) -> Iter[Y]`; each element's iterator is drained in
  /// turn before the outer iterator advances.
  SIterFlatMap(SubExpr, SubExpr)
  /// `it.map_while(f)` on an `Iter[T]` (core `Iter::map_while`,
  /// lazy): `f : (X) -> Y?`; `Some` values are yielded, the first
  /// `None` consumes its element and locks iteration.
  SIterMapWhile(SubExpr, SubExpr)
  /// `it.collect()` / `it.to_array()` on an `Iter[T]` (core
  /// `Iter::to_array`, alias `collect`): consumes the iterator and
  /// returns a fresh `Array[T]`.
  SIterCollect(SubExpr)
  /// `it.count()` / `it.length()` on an `Iter[T]` (core `Iter::count`,
  /// alias `length`): consumes the iterator and returns `Int`.
  SIterCount(SubExpr)
  /// `it.next()` on an `Iter[T]` (core `Iter::next`, also
  /// `Iter2::next`): pulls exactly one element, or `None` when the
  /// iterator is exhausted. The chain is consumed in place (no
  /// cursor state is retained), so this is a terminal: it may not
  /// be chained into another `Iter` operation.
  SIterNext(SubExpr)
  /// `it.each(f)` on an `Iter[(X, Y)]` (core `Iter2::each`, which
  /// delegates to `Iter::each` over the pair): calls `f` once per
  /// pair with the two components split, `f : (X, Y) -> Unit`.
  /// Terminal: consumes the iterator.
  SIterEach(SubExpr, SubExpr)
  /// An inline `fn ... = "%name"` primitive declaration (core
  /// `builtin`'s `= "%..."` stubs): the primitive name (including
  /// the leading `%`) and the declared argument expressions, in
  /// declared order. Synthesized only for the family table in
  /// `extract_inline_prim_fun` / `extract_inline_prim_impl`; the
  /// declared parameter names of the stub become `SVar`s here, so
  /// typecheck sees the declared signature and lowering dispatches
  /// on (name, argument types, result type) without re-deriving the
  /// declaration. Unknown names never reach here: extraction raises
  /// `unsupported inline primitive '%name'`.
  SPrim(String, Array[SubExpr])
}

///|
/// How one parameter is bound at a call site, parallel to
/// `SubFunc.params` / `SubImpl.params`. Positional parameters are
/// filled only by positional arguments, in order. A `Labelled`
/// parameter (`name~ : T`, no default) is filled only by a
/// `name=...` (or `name~` pun) argument and is required. An
/// `Optional` parameter (`name~ : T = default`) is likewise
/// label-bound but falls back to the stored default expression
/// when omitted. A `QuestionOptional` parameter (`name? : T`)
/// is label-bound, may be omitted (filled with `None`), and
/// inside the body sees an `Option[T]`: `name=v` wraps in
/// `Some`, `name?=v` passes an `Option[T]` as-is, and the
/// `name?` pun forwards a local `Option[T]` variable.
priv enum SubParamKind {
  Positional
  Labelled
  Optional(SubExpr)
  QuestionOptional
}

///|
priv struct SubHandlerClause {
  op : String
  binders : Array[String]
  body : SubExpr
}

///|
priv struct SubFunc {
  name : String
  /// Type parameter names declared by `fn [T, ...]`; empty for plain
  /// functions. Signatures may mention `TyVar` for these names.
  type_params : Array[String]
  /// Trait constraints `(type parameter, trait name)` declared as
  /// `[T : Trait, ...]`; checked at generic call sites.
  constraints : Array[(String, String)]
  params : Array[(String, Ty)]
  /// Per-parameter binding kind, parallel to `params` (see
  /// `SubParamKind`). All `Positional` for positional-only
  /// declarations (intrinsics, inline primitives, trait methods,
  /// impl methods); ordinary functions carry the real kinds so
  /// typecheck can resolve `SLabelledCall` arguments and fill
  /// defaults. For a `QuestionOptional` parameter the `params`
  /// entry keeps the declared inner type `T`; the body-visible
  /// type is `Option[T]`, computed from the kind.
  param_kinds : Array[SubParamKind]
  ret : Ty
  /// Declared error type: `Some(TyNamed("Failure"))` for a bare
  /// `raise` clause (`-> T raise`) or `raise Failure`; `None` when
  /// the function declares no error type (`NoErrorType`/`noraise`).
  /// Only `Failure` is supported in the subset; a function with
  /// `err_ty == Some(...)` may use `SUserRaise` / fallible
  /// `parse_*` calls and may be called only inside a `STry`
  /// (typecheck enforces the enclosing `try`).
  err_ty : Ty?
  /// `None` for a `declare fn` stub (see `extract_fun`'s
  /// `DeclNone` arm): the signature is registered and the body
  /// comes from a cfg-gated implementation elsewhere in the
  /// package, or from a default return when no implementation is
  /// extracted.
  body : SubExpr?
  /// Declared `pub` (cross-package visibility). Local functions
  /// ignore it; imported functions must be `pub` to be callable
  /// from the importing package (see `check_program_with_imports`).
  is_pub : Bool
  /// The intrinsic name (`"%array.get"`, ...) for a synthesized
  /// `#intrinsic` declaration (see `extract_intrinsic_fun`); `None`
  /// for ordinary functions. The body is already the mapped subset
  /// form, so typecheck/lower treat it like any other function; the
  /// name is retained for diagnostics and tests.
  intrinsic : String?
  /// Whether the body writes through the receiver parameter
  /// (synthesized by `check_impl_with_name` from `SubImpl`'s
  /// `self_mutable`): `check_one_func` seeds the receiver in
  /// `mut_env` so field/index writes through it typecheck.
  self_mutable : Bool
  /// Receiver type name (`"Bool"`, `"Array"`, ...) for an ordinary
  /// `Type::method` declaration on a builtin receiver (see
  /// `builtin_receiver_kind`); `None` for plain functions and for
  /// `#intrinsic` declarations (whose receiver is recoverable from
  /// the qualified internal name). Typecheck uses it to register
  /// the method under its receiver so dot calls (`x.method(...)`)
  /// resolve to this declaration with `self` as the first
  /// argument; lowering treats it like any other function.
  receiver : String?
  /// The C symbol for an `extern "C" fn ... = "symbol"`
  /// declaration, or `None` for a function with a MoonBit body.
  /// Lowering registers the declaration under the raw symbol
  /// name (no body, no mangling) and calls it directly; the
  /// signature is restricted to scalar shapes (see
  /// `check_extern_c_shape`).
  extern_symbol : String?
  /// Declared `async fn`: the function may suspend. Lowering
  /// treats it like an ordinary function whose returns are
  /// funnelled through `mb_async_finish` (see `lower_function`);
  /// the `async` marker itself has no IR shape.
  is_async : Bool
  /// Declared `+ nocancel`: the function must not be interrupted
  /// by cancellation. Recorded for the runtime shield checks in
  /// `mb_async.c`; no IR shape of its own.
  nocancel_ : Bool
}

///|
priv struct SubEffectOp {
  /// Operation name, e.g. `println`.
  name : String
  params : Array[(String, Ty)]
  ret : Ty
}

///|
priv struct SubEffect {
  /// Effect name, e.g. `Console`.
  name : String
  ops : Array[SubEffectOp]
}

///|
/// One field of a `struct` declaration.
priv struct SubStructField {
  name : String
  ty : Ty
  mut_ : Bool
  is_priv : Bool
}

///|
priv struct SubStruct {
  name : String
  /// Type parameter names declared by `struct Name[T, ...]`; empty
  /// for plain structs. Field types may mention `TyVar` for these
  /// names; typecheck monomorphizes generic structs per
  /// instantiation (`Box[T]` -> `Box__Int`).
  type_params : Array[String]
  fields : Array[SubStructField]
  /// Declared `pub` (cross-package visibility). Local declarations
  /// ignore it; imported declarations must be `pub` to be merged
  /// into the importing package's type table (see
  /// `check_program_with_imports`).
  is_pub : Bool
  /// Trait names named by `#derive(...)`, resolved to internal
  /// spellings (e.g. `Eq`, `debug__Debug`). Empty when the
  /// declaration derives nothing. Typecheck synthesizes the
  /// supported traits (`Eq` equality, `Hash` combining) and
  /// rejects use of an unsupported derived trait explicitly.
  deriving : Array[String]
}

///|
/// One variant of an `enum` declaration. `tag` is the value
/// stamped into the object header `meta` field: the declaration
/// index for untagged enums, the explicit `= N` value when every
/// variant of the enum carries one (validated at extraction).
priv struct SubVariant {
  name : String
  args : Array[Ty]
  tag : Int32
  /// Optional declaration labels for each argument (`Number(Double,
  /// repr~ : String?)`, `Object(kvs, first~ : Bool)`), empty for
  /// variants declared without labels. A construction or pattern
  /// spelling that omits a labelled argument falls back to its
  /// declared default (`None` for an option-typed label, else a
  /// type error); call sites pass the supplied labels through
  /// `labelled` on the `SEnumConstr`/`SPConstr` nodes.
  labels : Array[String?]
  /// Whether each argument is declared `mut` (`Array(arr,
  /// mut i~ : Int32)`): a pattern alias binding the whole variant
  /// value (`[.., Array(arr, i~) as frame]`) is mutable when any
  /// argument is, so `frame.i = ...` typechecks like a `let mut`
  /// binding.
  muts : Array[Bool]
}

///|
priv struct SubEnum {
  name : String
  /// Type parameter names declared by `enum Name[T, ...]`; empty
  /// for plain enums. Variant argument types may mention `TyVar`
  /// for these names; typecheck monomorphizes generic enums per
  /// instantiation (`Wrapper[T]` -> `Wrapper__Int`).
  type_params : Array[String]
  variants : Array[SubVariant]
  /// Declared `pub` (cross-package visibility). Local declarations
  /// ignore it; imported declarations must be `pub` to be merged
  /// into the importing package's type table (see
  /// `check_program_with_imports`).
  is_pub : Bool
  /// Trait names named by `#derive(...)`, resolved to internal
  /// spellings (see `SubStruct.deriving`).
  deriving : Array[String]
  /// Declared with `suberror` (a single-variant error enum whose
  /// sole constructor shares the type's name). A suberror value is
  /// a first-class spelling of the opaque `Error` channel, so
  /// generic-enum inference binds a `TyVar` slot to `TyError` (or
  /// to the suberror type) when the other side is the raw channel
  /// or a suberror value.
  is_suberror : Bool
}

///|
/// One method of a `trait` declaration. Generic methods
/// (`fn [A] m(...)`) carry their own type parameters and trait
/// constraints; `params` excludes `self`.
priv struct SubTraitMethod {
  name : String
  type_params : Array[String]
  constraints : Array[(String, String)]
  params : Array[(String, Ty)]
  ret : Ty
  /// Error channel of the method signature (`raise E` / `raise?`
  /// / bare `raise`), recorded so impl signatures can be checked
  /// against the trait's channel; `None` for `noraise` methods.
  err_ty : Ty?
  /// Whether the method takes a `Self` receiver as its first
  /// parameter. Associated functions without a receiver (`FromJson
  /// ::from_json(Json, DecodeContext) -> Self`) have
  /// `has_self = false` and keep every parameter in `params`.
  has_self : Bool
  /// Whether the method is declared `async fn` (core's `async/io`
  /// traits). Recorded for signature fidelity; call sites dispatch
  /// through the impl function, whose own `is_async` drives the
  /// `mb_async_enter`/`mb_async_exit` lowering.
  is_async : Bool
}

///|
priv struct SubTrait {
  name : String
  /// Super-traits named by `trait T : A, B { ... }`, resolved to
  /// their effective internal names (package-prefixed when
  /// extracted under an import alias). Surface-only: typecheck
  /// validates that each super-trait is declared and the chain is
  /// acyclic, but sub-trait constraints do not yet imply super-
  /// trait impls (that dispatch is #496's generic trait model).
  supers : Array[String]
  methods : Array[SubTraitMethod]
  /// Declared `pub` (cross-package visibility). Local declarations
  /// ignore it; imported declarations must be `pub` to be merged
  /// into the importing package's type table (see
  /// `check_program_with_imports`).
  is_pub : Bool
}

///|
/// One `impl Trait for Self with method(self, ...) { body }` block.
/// `self_ty` is the named type: `TyNamed` for a concrete self type,
/// or `TyNamedArgs` (e.g. `Box[T]`) for a generic impl whose
/// `impl_type_params` quantifier mentions the self type's arguments.
/// `params` excludes `self` (handled specially by typecheck/lowering
/// as `TEVar` binding). `type_params`/`constraints` come from the
/// method-level `fn [A : Trait, ...]` quantifier;
/// `impl_type_params`/`impl_constraints` come from the impl-level
/// `impl[T : Trait, ...]` quantifier, whose parameters must be
/// determined by the self type's arguments.
priv struct SubImpl {
  trait_name : String
  self_ty : Ty
  method : String
  type_params : Array[String]
  constraints : Array[(String, String)]
  impl_type_params : Array[String]
  impl_constraints : Array[(String, String)]
  params : Array[(String, Ty)]
  ret : Ty
  body : SubExpr
  /// True for an `impl Trait for Primitive with fn m(...) = "%name"`
  /// stub synthesized by `extract_inline_prim_impl`: the self type
  /// is a primitive `Ty` (not a named struct/enum) and the return
  /// type is resolved explicitly by `prim_impl_ret` rather than
  /// inherited from the trait declaration (per-file builtin
  /// compiles may not have the trait file in scope).
  is_prim : Bool
  /// True for a body impl on a builtin receiver type
  /// (`impl Mul for Byte`, `impl Show for String`): the self type
  /// is the real builtin `Ty` (not a named struct/enum) and the
  /// impl is still validated against the trait declaration like a
  /// named impl. `is_prim` is false: the body is checked, not a
  /// `%`-stub synthesis.
  is_builtin : Bool
  /// Name the body binds the receiver under: the first parameter's
  /// binder, or `self` for a zero-parameter impl method (`Default`).
  self_binder_name : String
  /// Whether the impl method declares a receiver parameter. A
  /// zero-parameter inline-primitive impl (`impl Default for Bool
  /// with fn default() = "%bool_default"`) has no receiver
  /// parameter at all, so typecheck must not synthesize a `self`
  /// parameter for it; a zero-parameter body impl (`Default`)
  /// still binds the synthetic `self` the body may refer to.
  has_self_param : Bool
  /// Whether the impl method declares a `Self` receiver parameter.
  /// Associated functions without a receiver (`FromJson::from_json`
  /// impls) have `has_self = false` and keep every parameter in
  /// `params`; `extract_impl` decides from the first parameter's
  /// binder/annotation and typecheck validates it against the trait
  /// declaration's `has_self`. Prim stubs always have a receiver.
  has_self : Bool
  /// Whether the impl method's body writes through its receiver
  /// (a `mut self` receiver in core: `StringBuilder`'s `Logger`
  /// impls, `Array`'s `Push` impl). Core infers the receiver's
  /// mutability from such writes, so typecheck seeds the receiver
  /// binding in `mut_env` when this is set, mirroring the
  /// `#intrinsic` receiver seed in `check_one_func`.
  self_mutable : Bool
  /// True for a blanket impl (`impl Trait with fn m(self) { ... }`,
  /// no `for` clause): the self type is the `Self` placeholder and
  /// typecheck instantiates the impl per concrete receiver at each
  /// call site.
  is_blanket : Bool
  /// True for a synthesized impl registered only as a trait
  /// satisfaction fact (e.g. `impl Logger for StringBuilder`):
  /// the impl is recorded in the impl table so `&Trait` parameters
  /// accept the receiver, but its body is never checked or
  /// lowered — the equivalent `Type::method` declarations serve
  /// dot-call dispatch instead.
  is_fact_only : Bool
}

///|

///|
/// One top-level `const NAME : T = expr` / `let name : T = expr`
/// declaration. `const` initializers are always constant-foldable
/// (literals, negated literals, `+`/`-`/`*` on integers, `!` on
/// booleans, string `+`, and references to other `const`s); the
/// folded value is stored in `value` as a SubExpr literal. A `let`
/// whose initializer folds the same way is stored identically.
/// A `let` whose initializer is not foldable (function calls,
/// division, float arithmetic, references to other non-folded
/// `let`s, ...) degrades to a global variable instead: `init`
/// holds the extracted initializer `SubExpr` (with `using` /
/// `@alias` / prefix rewriting applied) and `value` is a
/// placeholder `SUnitLit`. Typecheck checks `init` in an empty
/// environment and lowering initializes the global once, in
/// dependency order, from `mb_init_top_lets()`; reads load the
/// global. `is_pub` gates cross-package visibility: only `pub`
/// constants of an imported package are merged into the importing
/// package's table (under the `<alias>__<name>` mangling), mirroring
/// `pub fn` / `pub struct`. `is_constant` records the `const`
/// spelling versus the `let` spelling; `init` is `None` for `const`
/// declarations and for folded `let`s.
priv struct SubConstDecl {
  name : String
  ty : Ty
  value : SubExpr
  /// Extracted, non-foldable initializer of a degraded `let`.
  /// `None` for `const` declarations and folded `let`s.
  init : SubExpr?
  /// Raw (unextracted) initializer of a declaration deferred for
  /// cross-package folding: the initializer mentions an imported
  /// package's constant (`@alias.NAME`), whose folded literal is
  /// only known once the import is resolved in
  /// `check_program_with_imports`. `None` once folded (or for
  /// declarations that never needed deferral); `Some` only on
  /// declarations returned by `extract_program_with_prefix` for the
  /// importing package itself, resolved by
  /// `fold_deferred_consts` before the merged program is checked.
  raw_init : @syntax.Expr?
  is_pub : Bool
  is_constant : Bool
}

///|
priv struct SubProgram {
  funcs : Array[SubFunc]
  effects : Array[SubEffect]
  structs : Array[SubStruct]
  enums : Array[SubEnum]
  traits : Array[SubTrait]
  impls : Array[SubImpl]
  consts : Array[SubConstDecl]
  /// Top-level `test` blocks in source order (empty unless the
  /// source declares `test`s). `compile_ir*` ignores them (a test
  /// block is a `moon test` unit, not compiled code); only
  /// `compile_test_main*` typechecks and lowers them. Imported
  /// packages' tests are dropped at extraction under a prefix.
  tests : Array[SubTest]
}

///|
/// One top-level `test` block (parser `TopTest`): no expected
/// value, only a body expression. `name` is the optional test
/// name as decoded UTF-16 code units (`Some` for
/// `test "name" { ... }`, `None` for `test { ... }`); `params`
/// is always absent in the subset (parameterized and `async`
/// tests are rejected at extraction).
priv struct SubTest {
  name : Array[Int32]?
  body : SubExpr
}

///|
/// One imported package: the module path from `import { "..." }`
/// and the local package alias used in `@alias.name` qualified
/// references. The alias defaults to the last path segment when
/// the import has no explicit `@alias` (e.g. `"wzzc-dev/testpkg"`
/// yields alias `testpkg`).
priv struct SubImport {
  path : String
  alias_ : String
}

///|
/// One `using @pkg { name }` / `using @pkg { name as alias }`
/// binding: the local name under which the imported symbol is
/// visible and the original name in the source package. `Value`
/// bindings name either a function (rewritten at call heads) or a
/// top-level constant (rewritten at bare value references);
/// `Type`/`Trait` bindings live in `type_usings`.
priv struct SubUsing {
  pkg_alias : String
  local_name : String
  target_name : String
  /// `true` when the `using` is declared `pub using`: the binding
  /// is re-exported through this package, so an importing package
  /// can see it under this package's alias (e.g. `@mid.DeepConst`).
  /// A plain (non-`pub`) using is private to this package.
  is_pub_using : Bool
}

///|
/// Import context collected from the `import`/`using` top-level
/// declarations of one source unit. It is threaded through
/// extraction so qualified calls `@alias.name(...)` and
/// `using`-bound bare calls can be rewritten to the mangled
/// internal names (`<alias>__<name>`) that the typechecker and
/// lowerer resolve against the merged function table. The context
/// is empty for single-package sources (the historical default).
priv struct ExtractCtx {
  imports : Array[SubImport]
  usings : Array[SubUsing]
  /// `using @pkg { type T }` / `{ trait Tr }` bindings: bare
  /// type/trait spellings resolve through these to the mangled
  /// imported declaration (`<alias>__<name>`).
  type_usings : Array[SubUsing]
  /// Package alias prefix (`Some(alias)`) when extracting an
  /// imported package's own source for merging into the importing
  /// package: every type declaration of the imported package is
  /// renamed to `<alias>__<Name>` so it cannot collide with a local
  /// declaration. `None` for the importing package itself (bare
  /// names). Nested imports are allowed (each import is extracted
  /// under its own alias prefix), so a prefix is only ever set once
  /// per package: a nested import's own declarations keep their own
  /// prefix and never leak into the outer package's namespace.
  name_prefix : String?
  /// Names of local variables currently in scope at the extraction
  /// site (function parameters, `let`/`let mut` bindings, loop
  /// variables, closure parameters, match bindings). A bare
  /// identifier that matches one of these is a local reference and
  /// is never rewritten to a `using`-bound constant or a top-level
  /// constant name; only an unbound bare name resolves against the
  /// constant table. Maintained by `extract_expr` / `extract_case`
  /// / `extract_closure` as a stack with push/pop discipline.
  bound_names : Array[String]
  /// Receiver spelling of the `Type::method` declaration whose
  /// body is currently being extracted (`Some("Lexbuf")` inside
  /// `fn Lexbuf::read_line`), else `None`. `lexscan` uses it to
  /// recognize a lexbuf-family target (the `self` variable) and
  /// generate the compiler `__*` protocol instead of the
  /// `Scannable` protocol. Saved/restored by `extract_fun`.
  current_receiver : Ref[String?]
  /// Name of the receiver parameter of the `Type::method`
  /// declaration whose body is being extracted (the first
  /// parameter), set alongside `current_receiver`.
  current_receiver_param : Ref[String?]
  /// When extracting the body of a range `for` with an init block
  /// that is being desugared to an `SFor`, the init binder names in
  /// order; a valued `continue` targeting this loop is rewritten to
  /// an assignment of its value to the first init binder followed by
  /// a plain `continue` (the range binder's advance stays in the
  /// `SFor` step). `None` outside such a body; saved/restored at
  /// nested loops and closures.
  continue_init_names : Ref[Array[String]?]
  /// Counter for mangling the local variables of generated
  /// `=~` DFA matchers (`__re<N>_*`), so nested matches do not
  /// collide.
  regex_counter : Ref[Int32]
  /// Top-level constants of this package, keyed by effective
  /// internal name (`<alias>__NAME` when extracted under a prefix,
  /// else the bare name). Consulted by `resolve_value_name` so a
  /// bare constant reference inside the package folds to its
  /// initializer instead of an unknown variable. Filled by
  /// `extract_program_with_prefix` before any function is
  /// extracted; empty for packages without top-level constants.
  const_table : Map[String, SubConstDecl]
  /// Internal names of every `#intrinsic` declaration of this
  /// package, keyed by their `Type::method` spelling (e.g.
  /// `Array::length`). A call in that spelling resolves to the
  /// synthesized declaration, so a builtin-subset package can
  /// exercise an intrinsic directly (the user-facing spellings
  /// like `.length()` / `xs[i]` lower through dedicated forms).
  /// Filled by `extract_program_with_prefix` before any function
  /// is extracted.
  intrinsic_methods : Map[String, String]
  /// Internal names of every ordinary (non-`#intrinsic`)
  /// `Type::method` declaration on a builtin receiver of this
  /// package, keyed by their `Type::method` spelling (e.g.
  /// `Bool::to_int`). A call in that spelling resolves to the
  /// extracted declaration, so a builtin-subset package can call
  /// its own methods in either the dot or the qualified form.
  /// Filled by `extract_program_with_prefix` before any function
  /// is extracted.
  builtin_methods : Map[String, String]
  /// Positional parameter count of every `Type::method`
  /// declaration indexed in `builtin_methods`, keyed by the same
  /// `Type::method` spelling. A bare `Type::method` reference
  /// (a function value, not a call) desugars to a closure over
  /// that many synthetic parameters; the arity is the only
  /// declaration fact the desugar needs, since the parameter
  /// types come from the use site's expected function type.
  /// Filled alongside `builtin_methods`.
  builtin_method_arities : Map[String, Int32]
  /// `Type::method` declarations of direct imports, keyed by
  /// `alias__Type::method` (the `Dot(pkg, id)` head of an
  /// `@alias.Type::method` call folded to the bare type name by
  /// the `Method` arm). Pre-seeded by
  /// `extract_program_with_file_targets_imported` /
  /// `extract_program_with_prefix_imported` after the import
  /// surfaces are resolved; empty during the initial extraction
  /// of imported packages themselves.
  imported_methods : Map[String, String]
  /// Bare source names of every top-level function declared by this
  /// package (`TopFuncDef` binders, `pub` and non-`pub` alike).
  /// `resolve_using_name` consults it when extracting an imported
  /// package under a prefix: a bare call to a sibling function is a
  /// reference to this package's own declaration and must take the
  /// `<alias>__<name>` mangling, while built-in names (`println`,
  /// `assert_eq`, ...) and nested imports' `using` bindings keep
  /// their existing handling. Filled by
  /// `extract_program_with_prefix` before any function is
  /// extracted.
  local_funcs : Array[String]
  /// Bare names of traits declared by this package, filled in a
  /// first pass before any declaration is extracted. A bare trait
  /// name at an extraction site refers to the package's own trait
  /// when this set contains it, even when it shares a spelling
  /// with a prelude trait (`Eq`); otherwise prelude spellings stay
  /// bare. See `prefix_trait_name`.
  local_traits : Array[String]
  /// Mangled names (`<alias>__<Trait>`) of traits declared by the
  /// direct imports, filled from each import's source in a syntax
  /// pre-scan before any declaration is extracted. A qualified
  /// `@alias.Trait::method(...)` call routes to `STraitStaticCall`
  /// only when the name is here (see the `Method` arm of `Apply`).
  imported_traits : Array[String]
  /// Type aliases (`type Alias[T, ...] = Target`) of this package,
  /// keyed by alias name. `extract_type` expands a reference to an
  /// alias by substituting its type arguments into the stored target
  /// template. Filled by `extract_program_with_prefix` before any
  /// function is extracted, so uses may precede the declaration.
  type_aliases : Map[String, SubTypeAlias]
  /// `#alias` type-name aliases of this package, keyed by the
  /// alias spelling (`T` for `#alias(T) struct Bench`). A use
  /// resolves to the declared type's effective internal name.
  /// Filled by `extract_program_with_prefix` before any function
  /// is extracted, so uses may precede the declaration.
  type_name_aliases : Map[String, String]
  /// `#alias` type-name aliases declared by direct imports, keyed
  /// by the mangled alias name (`<alias>__T`) they resolve to at
  /// use sites. Seeded from the imports' own declarations, like
  /// `imported_external_types`.
  imported_type_name_aliases : Map[String, String]
  /// `#valtype` by-value tuple structs (`Umul128(UInt64, UInt64)`),
  /// keyed by effective internal name (`<alias>__Name` when extracted
  /// under a prefix, else the bare name) to the field types in
  /// declaration order. `extract_type` degrades a use to the plain
  /// `TyTuple` of those fields, and construction / destructuring
  /// desugar to the tuple forms; the declaration itself produces no
  /// type. Filled by `extract_program_with_prefix` before any
  /// function is extracted, so uses may precede the declaration.
  valtype_tuples : Map[String, Array[Ty]]
  /// Positional (tuple) struct declarations (`struct Pair(Int, Int)`
  /// / newtype `struct Meters(Int)`), keyed by effective internal
  /// name (`<alias>__Name` when extracted under a prefix, else the
  /// bare name) to their field count. They are extracted as
  /// ordinary record structs with positional field names `"0"`,
  /// `"1"`, ... (see `extract_struct_decl`), so construction
  /// desugars to `SStructLit` and `.i` / `._` access desugars to
  /// `SField`; this table lets the construction site find the
  /// declaration before any function is extracted. Filled by
  /// `extract_program_with_prefix` in a first pass, like
  /// `valtype_tuples`.
  tuple_structs : Map[String, Int32]
  /// `#external` abstract types, keyed by effective internal name
  /// (`<alias>__Name` when extracted under a prefix, else the bare
  /// name). `extract_type` degrades a use to `TyExternal` of the
  /// keyed name; the declaration itself produces no layout.
  external_types : Map[String, Unit]
  /// `#external` abstract types declared by direct imports, keyed
  /// by the mangled name (`<alias>__Name`) they resolve to at
  /// use sites. Seeded by `extract_program_with_prefix` from the
  /// imports' own first passes, so a use of an imported foreign
  /// handle degrades to `TyExternal` before its package is merged.
  imported_external_types : Map[String, Unit]
  /// Enum declarations of direct imports by mangled name, for
  /// `check_extern_c_shape`'s fully-tagged-enum test on a
  /// re-exported type (`pub using @types { type Platform }`).
  imported_enum_decls : Map[String, @syntax.TypeDecl]
  /// Enum declarations of this package by effective internal name,
  /// for `check_extern_c_shape`'s fully-tagged-enum test. Filled by
  /// `extract_program_with_prefix` before any function is extracted.
  enum_decls : Map[String, @syntax.TypeDecl]
  /// MoonBit compile target the source is being extracted for
  /// (`"native"`, `"wasm"`, `"js"` or `"wasm-gc"`). Used to
  /// evaluate `#cfg` predicates: a declaration guarded by a
  /// `#cfg` that does not hold for this target is skipped
  /// entirely (see `cfg_accepted`). The shim passes the
  /// `-target` value (`"native"` for native builds); the
  /// `compile_ir*`/`*_assembly*` entry points default to
  /// `"native"`.
  target : String
}

///|
fn location_text(loc : @basic.Location) -> String {
  let start = loc.start
  if start.fname != "" {
    "\{start.fname}:\{start.lnum}:\{start.column()}"
  } else {
    "\{start.lnum}:\{start.column()}"
  }
}

///|
fn error_at(loc : @basic.Location, message : String) -> FrontendError {
  FrontendError("\{location_text(loc)}: \{message}")
}

///|
/// A hidden binder name for the hoisted `hi` bound of a desugared
/// range `for ...; init` loop: derived from the range variable and
/// bumped with a suffix until it is not already in scope, so it can
/// never shadow (or be shadowed by) a user name.
fn fresh_range_hi_name(ctx : ExtractCtx, loop_var : String) -> String {
  let mut candidate = "__range_hi_\{loop_var}"
  let mut suffix = 1
  while ctx.bound_names.contains(candidate) {
    suffix = suffix + 1
    candidate = "__range_hi_\{loop_var}_\{suffix}"
  }
  candidate
}

///|
/// A fresh `__clamp_<base>` binding name for `extract_clamp` that
/// does not collide with any name bound in scope.
fn fresh_clamp_bound_name(ctx : ExtractCtx, base : String) -> String {
  let mut candidate = "__clamp_\{base}"
  let mut suffix = 1
  while ctx.bound_names.contains(candidate) {
    suffix = suffix + 1
    candidate = "__clamp_\{base}_\{suffix}"
  }
  candidate
}

///|
/// Flatten the left spine of an `&&` chain down to its leading
/// `expr is pat` (if any). Returns `(expr, pattern, operands)`
/// where `operands` is the list of chain operands after the `Is`
/// in source order (`Is && p1 && p2` yields `[p1, p2]`), so the
/// caller can extract every operand with the pattern bindings in
/// scope and fold them left-associatively. `None` when the spine
/// has no leading `Is` (plain boolean chains keep the ordinary
/// `SBin` path). Only `&&` chains are flattened: `||` bindings
/// never extend past the first operand.
fn flatten_and_spine(
  expr : @syntax.Expr,
) -> (@syntax.Expr, @syntax.Pattern, Array[@syntax.Expr])? raise FrontendError {
  match expr {
    Infix(op~, lhs~, rhs~, ..) =>
      if extract_long_ident(op.name) == "&&" {
        match flatten_and_spine(lhs) {
          Some((e, p, operands)) => {
            let all = operands.copy()
            all.push(rhs)
            Some((e, p, all))
          }
          None => match lhs {
            Is(expr~, pat~, ..) => Some((expr, pat, [rhs]))
            _ => None
          }
        }
      } else {
        None
      }
    Is(expr~, pat~, ..) => Some((expr, pat, []))
    _ => None
  }
}

///|
/// A hidden binder for the hoisted scrutinee of a desugared
/// `expr is pat && rhs` / `|| rhs` condition: bumped until it is
/// not already in scope, so it can never shadow (or be shadowed
/// by) a user name.
fn fresh_is_hidden_name(ctx : ExtractCtx) -> String {
  let mut candidate = "__is_hidden"
  let mut suffix = 1
  while ctx.bound_names.contains(candidate) {
    suffix = suffix + 1
    candidate = "__is_hidden_\{suffix}"
  }
  candidate
}

///|
/// A hidden binder for a discarded `for _ in ...` loop variable:
/// the iteration still needs a name to bind the counter to, but
/// the body must not see a usable `_` (a body reference to `_`
/// stays a free name, as in core). Derived and bumped until it is
/// not already in scope.
fn fresh_for_discard_name(ctx : ExtractCtx) -> String {
  let mut candidate = "__for_discard"
  let mut suffix = 1
  while ctx.bound_names.contains(candidate) {
    suffix = suffix + 1
    candidate = "__for_discard_\{suffix}"
  }
  candidate
}

///|
fn format_parse_report(report : @basic.Report) -> String {
  let loc = report.loc
  let start = loc.start
  let end_pos = loc.end
  let header = if start.fname != "" {
    "\{start.fname}:\{start.lnum}:\{start.column()}"
  } else {
    "\{start.lnum}:\{start.column()}"
  }
  "parse error at \{header}..\{end_pos.lnum}:\{end_pos.column()}: \{report.msg}"
}

///|
fn parse_impls(source : String) -> Array[@syntax.Impl] raise FrontendError {
  let (impls, reports) = @parser.parse_string(source)
  if reports.length() > 0 {
    raise FrontendError(format_parse_report(reports[0]))
  }
  impls.to_array()
}

///|
/// Parse a plain (no-suffix) integer literal payload. Values that
/// fit in `Int32` yield `SIntLit`; values beyond `Int32` but within
/// `Int64` yield `SIntWideLit` so the typechecker can narrow them
/// by context (`Int64`/`UInt`/`UInt64`/`Byte`/`Int16`/`UInt16`
/// declarations and float comparisons). Hex, binary and octal
/// payloads are accepted via `@string.parse_int64` (radix 0), which
/// infers the base from the `0x`/`0b`/`0o` prefix and rejects
/// magnitudes beyond `Int64`. The bare magnitude
/// `9223372036854775808` (which appears as the parser-folded text
/// of `-9223372036854775808`) is accepted as a sentinel: the
/// typechecker rewrites it in the two contexts that can use it
/// (a float comparison and a `UInt64` declaration), and rejects it
/// elsewhere as out of `Int` range.
fn parse_plain_int_literal(text : String) -> SubExpr raise FrontendError {
  // Hex, binary and octal payloads denote the raw bit pattern
  // (core's `0x80000000` is `Int` minimum, `-2147483648`, not
  // `2147483648`): parse them unsigned and reinterpret the low
  // 32 bits as `Int32` when they fit, so an unannotated
  // `const INT_MIN = 0x80000000` infers `Int` like the decimal
  // spelling. Wider patterns fall through to the `SIntWideLit` /
  // `SIntUInt64Lit` forms below.
  if text.has_prefix("0x") ||
    text.has_prefix("0X") ||
    text.has_prefix("0b") ||
    text.has_prefix("0B") ||
    text.has_prefix("0o") ||
    text.has_prefix("0O") {
    let bits = @string.parse_uint64(text) catch {
      e =>
        raise FrontendError(
          "invalid integer literal '\{text}': \{e.to_string()}",
        )
    }
    if bits <= 4294967295UL {
      return SIntLit(bits.to_int64().to_int())
    }
    if bits <= 9223372036854775807UL {
      return SIntWideLit(bits.to_int64())
    }
    return SIntUInt64Lit(bits)
  }
  let value = @string.parse_int64(text) catch {
    e =>
      if text == "9223372036854775808" {
        return SIntOverflowLit
      } else {
        // Above Int64 maximum: a plain literal in the upper half
        // of the UInt64 range (decimal or hex).
        let u = @string.parse_uint64(text) catch {
          _ =>
            raise FrontendError(
              "invalid integer literal '\{text}': \{e.to_string()}",
            )
        }
        if u <= 9223372036854775807UL {
          return SIntWideLit(u.to_int64())
        } else {
          return SIntUInt64Lit(u)
        }
      }
  }
  if value >= -2147483648L && value <= 2147483647L {
    SIntLit(value.to_int())
  } else if (
      text.has_prefix("0x") ||
      text.has_prefix("0X") ||
      text.has_prefix("0b") ||
      text.has_prefix("0o")
    ) &&
    value >= 0L &&
    value <= 0xFFFFFFFFL &&
    (value & 0xF) == 0L &&
    (value & 0xFFFF0000L) == 0xFFFF0000L {
    // A 32-bit all-ones high-half mask (`0xfffffff0`, `0xfffffc00`):
    // core writes alignment masks this way and the `Int` operand is
    // the mask's two's-complement value. Other 32-bit hex literals
    // stay wide so an unannotated `Int` use is rejected.
    SIntLit(
      if value >= 0x80000000L {
        (value - 0x100000000L).to_int()
      } else {
        value.to_int()
      },
    )
  } else {
    SIntWideLit(value)
  }
}

///|
/// Parse an `Int64` literal payload (`42L` / `-42L`; the parser
/// strips the suffix and folds the sign into the payload). A hex
/// payload (`0x…`) is parsed as a 64-bit bit pattern through
/// `@string.parse_uint64` and reinterpreted as `Int64`, so patterns
/// above `Int64` maximum (e.g. `0xFFEFFFFFFFFFFFFF`, the bits of
/// `-4503599627370497`) are accepted.
fn parse_int64_literal(text : String) -> Int64 raise FrontendError {
  if text.has_prefix("0x") || text.has_prefix("0X") {
    let bits = @string.parse_uint64(text) catch {
      e =>
        raise FrontendError(
          "invalid integer literal '\{text}': \{e.to_string()}",
        )
    }
    return bits.reinterpret_as_int64()
  }
  let value = @string.parse_int64(text) catch {
    e =>
      // INT64_MIN's magnitude overflows Int64, so the parser may
      // hand over a bare `9223372036854775808L` whose negation
      // (written `--9223372036854775808L`) still yields INT64_MIN.
      // Accept exactly that magnitude and let the typechecker
      // rewrite it as the negation of the smallest value.
      if text == "9223372036854775808" {
        Int64(0) - 9223372036854775807L - 1L
      } else {
        raise FrontendError(
          "invalid integer literal '\{text}': \{e.to_string()}",
        )
      }
  }
  value
}

///|
/// Parse a `UInt` literal payload (`42U`).
fn parse_uint_literal(text : String) -> UInt32 raise FrontendError {
  let value = @string.parse_uint(text) catch {
    e =>
      raise FrontendError("invalid integer literal '\{text}': \{e.to_string()}")
  }
  value
}

///|
/// Parse a `UInt64` literal payload (`42UL`).
fn parse_uint64_literal(text : String) -> UInt64 raise FrontendError {
  let value = @string.parse_uint64(text) catch {
    e =>
      raise FrontendError("invalid integer literal '\{text}': \{e.to_string()}")
  }
  value
}

///|
/// Parse a `Float` literal payload (`2.25F`; the parser strips the
/// `F` suffix). Core has no `parse_float`, so the decimal text is
/// parsed as a `Double` and rounded to `Float` — the same conversion
/// the typechecker applies to a plain decimal literal in a `Float`
/// context. A hex-float payload is parsed by `parse_hex_float`.
fn parse_float_literal(text : String) -> Float raise FrontendError {
  if is_hex_float_payload(text) {
    return Float::from_double(
      parse_hex_float(text) catch {
        FrontendError(message) => raise FrontendError(message)
      },
    )
  }
  let value = @string.parse_double(text) catch {
    e =>
      raise FrontendError("invalid float literal '\{text}': \{e.to_string()}")
  }
  Float::from_double(value)
}

///|
/// Parse a `Double` literal payload (`2.25`). A hex-float payload
/// (`0x1.0p1023`, `0x1.0p-1022`) is parsed by `parse_hex_float`.
fn parse_double_literal(text : String) -> Double raise FrontendError {
  if is_hex_float_payload(text) {
    return parse_hex_float(text) catch {
      FrontendError(message) => raise FrontendError(message)
    }
  }
  let value = @string.parse_double(text) catch {
    e =>
      raise FrontendError("invalid double literal '\{text}': \{e.to_string()}")
  }
  value
}

///|
/// Whether a literal payload is a hexadecimal floating-point
/// literal, allowing a leading sign (the parser folds `-0x1.0p63`
/// into the payload).
fn is_hex_float_payload(text : String) -> Bool {
  let start = if text.has_prefix("-") || text.has_prefix("+") { 1 } else { 0 }
  start + 1 < text.length() &&
  text[start] == 48 &&
  (text[start + 1] == 120 || text[start + 1] == 88)
}

///|
/// Parse a hexadecimal floating-point literal (`0xH.Hp±E`, C99
/// `hexadecimal floating constant`) into a `Double`, following the
/// IEEE 754 round-to-nearest-even rules:
///
/// - The mantissa is accumulated as a `UInt64`; at most 53
///   significant hex digits are kept, the remainder is tracked as
///   an exact sticky flag so the final rounding is exact for every
///   input whose retained part fits.
/// - The value is `mantissa * 2^(p - 4 * frac_digits)`. The binary
///   exponent is then adjusted by the position of the top set bit
///   of the mantissa; if the unbiased exponent exceeds 1023 the
///   result is ±Infinity, and if it falls below -1074 the result
///   is ±0 (a magnitude smaller than half the least subnormal).
/// - Subnormals (unbiased exponent in `[-1074, -1023)`) are
///   rounded by scaling the mantissa down by `2^(1022 - unbiased)`
///   with round-to-nearest-even against the shifted-out bits.
/// - The sign of the input is applied at the end by negation.
fn parse_hex_float(text : String) -> Double raise FrontendError {
  let invalid = FrontendError("invalid double literal '\{text}'")
  // The sign is folded into the payload by the parser (it hands
  // over e.g. "-0x1.0p63"), so it precedes the `0x` prefix.
  let mut negative = false
  let mut i = 0
  if i < text.length() {
    match text.get(i) {
      Some(45) => {
        negative = true
        i = i + 1
      }
      Some(43) => i = i + 1
      _ => ()
    }
  }
  if i + 1 >= text.length() {
    raise invalid
  }
  match (text.get(i), text.get(i + 1)) {
    (Some(48), Some(120) | Some(88)) => i = i + 2
    _ => raise invalid
  }
  // The value is `mantissa * 2^scale` where `mantissa` accumulates
  // the hex digits as an integer and `scale = p - 4 * frac_digits`.
  // At most 16 hex digits (64 bits) are kept; any further non-zero
  // digit sets `sticky` (the discarded tail is non-zero) without
  // changing the magnitude order, which is all the final
  // round-to-nearest-even decision needs.
  let mut mantissa : UInt64 = 0UL
  let mut kept = 0
  let mut frac_digits = 0
  let mut sticky = false
  let mut saw_digit = false
  let mut seen_point = false
  while i < text.length() {
    let code = match text.get(i) {
      Some(c) => c.to_int()
      None => break
    }
    if code == 46 {
      // '.'
      if seen_point {
        raise invalid
      }
      seen_point = true
      i = i + 1
      continue
    }
    if code == 112 || code == 80 {
      break
    }
    match hex_digit_value(code) {
      None => raise invalid
      Some(d) => {
        saw_digit = true
        if seen_point {
          frac_digits = frac_digits + 1
        }
        if kept < 16 {
          mantissa = mantissa * 16UL + d.to_uint64()
          kept = kept + 1
        } else if d != 0 {
          sticky = true
        }
        i = i + 1
      }
    }
  }
  if !saw_digit || i >= text.length() {
    raise invalid
  }
  // 'p' / 'P' exponent, required by the hex-float grammar.
  let mut j = i + 1
  let mut sign : Int64 = 1L
  if j < text.length() {
    match text.get(j) {
      Some(43) => j = j + 1
      Some(45) => {
        sign = -1L
        j = j + 1
      }
      _ => ()
    }
  }
  let mut exp_value : Int64 = 0
  let mut exp_digits = 0
  while j < text.length() {
    match text.get(j) {
      Some(c) if c >= 48 && c <= 57 => {
        exp_value = exp_value * 10L + (c - 48).to_int64()
        if exp_value > 100000L {
          exp_value = 100000L
        }
        exp_digits = exp_digits + 1
        j = j + 1
      }
      _ => break
    }
  }
  if exp_digits == 0 || j != text.length() {
    raise invalid
  }
  if mantissa == 0UL {
    return if negative { -0.0 } else { 0.0 }
  }
  let scale : Int64 = sign * exp_value - 4L * frac_digits.to_int64()
  // `unbiased` is the exponent of the most significant bit:
  // value = 1.f * 2^unbiased.
  let top_bit = 63 - count_leading_zeros_u64(mantissa)
  let unbiased : Int64 = scale + top_bit.to_int64()
  let result = if unbiased > 1023L {
    // Overflow: every value >= 2^1024 rounds to Infinity.
    build_double(0, 2047L, 0UL)
  } else if unbiased < -1075L {
    0.0
  } else if unbiased >= -1022L {
    // Normal range: round the mantissa to 53 significant bits by
    // shifting its top bit to position 52, then drop the implicit
    // leading 1.
    let shift = top_bit - 52
    let rounded = if shift > 0 {
      round_shift_right(mantissa, shift, sticky)
    } else {
      mantissa.shl(-shift)
    }
    if rounded >= 9007199254740992UL {
      // Rounding carried into bit 53: the value is exactly 2^53
      // in mantissa units, i.e. 2^(unbiased+1) with fraction 0.
      build_double(0, 1023L + unbiased + 1L, 0UL)
    } else {
      build_double(0, 1023L + unbiased, rounded - 4503599627370496UL)
    }
  } else {
    // Subnormal range: round `mantissa * 2^scale` to a multiple
    // of 2^-1074, i.e. shift right by `1074 - scale` bits. When
    // the shift is 64 or more, only an all-ones mantissa with a
    // sticky tail can round up to the smallest subnormal.
    let shift : Int32 = (-1074L - scale).to_int()
    if shift >= 64 {
      if shift == 64 && mantissa == 18446744073709551615UL && sticky {
        build_double(0, 0L, 1UL)
      } else {
        0.0
      }
    } else {
      let mant = round_shift_right(mantissa, shift, sticky)
      build_double(0, 0L, mant)
    }
  }
  if negative {
    -result
  } else {
    result
  }
}

///|
/// Round `mantissa >> shift` to the nearest integer, ties to
/// even; `sticky` reports a non-zero tail discarded beyond the
/// `UInt64` window, which breaks a tie upward.
fn round_shift_right(mantissa : UInt64, shift : Int32, sticky : Bool) -> UInt64 {
  let half = 1UL.shl(shift - 1)
  let remainder = mantissa & (1UL.shl(shift) - 1UL)
  let mut mant = mantissa.shr(shift)
  if remainder > half || (remainder == half && ((mant & 1UL) != 0UL || sticky)) {
    mant = mant + 1UL
  }
  mant
}

///|
/// Build a `Double` from its IEEE 754 fields: `biased` is the
/// 11-bit biased exponent (0 for subnormals, 2047 for Infinity)
/// and `fraction` is the 52-bit stored fraction.
fn build_double(_sign : Int32, biased : Int64, fraction : UInt64) -> Double {
  let bits : UInt64 = biased.to_uint64().shl(52) | fraction
  bits.reinterpret_as_double()
}

///|
/// Number of leading zero bits in a `UInt64` (64 when zero).
fn count_leading_zeros_u64(value : UInt64) -> Int32 {
  let mut count = 0
  let mut probe = value
  while count < 64 && (probe & 9223372036854775808UL) == 0UL {
    count = count + 1
    probe = probe.shl(1)
  }
  count
}

///|
fn extract_long_ident(id : @syntax.LongIdent) -> String raise FrontendError {
  match id {
    Ident(name~) => name
    // A qualified `@alias.name` long identifier (a package member
    // used where a name is expected, e.g. a `Type::method` receiver
    // or a top-level constant reference) mangles to
    // `alias__name`, like every other qualified reference.
    Dot(pkg~, id~) => imported_name(pkg, id)
    _ =>
      raise FrontendError(
        "qualified identifiers are not supported in the subset",
      )
  }
}

///|
/// Strip a package-alias prefix from a qualified `Type::method`
/// receiver name (`json__Json` -> `Json`) for lookup in
/// `ctx.builtin_methods` / `ctx.builtin_method_arities`: those
/// indexes are keyed by the bare `Type::method` spelling of the
/// declaring package, while a call from an importing package
/// spells the receiver qualified (`@json.Json::string`). The
/// resolved declaration's internal name already carries the
/// alias prefix, so the bare key is all the lookup needs.
fn builtin_receiver_key(type_name : String) -> String {
  let sep = type_name.find("__")
  match sep {
    Some(index) => type_name.substring(start=index + 2)
    None => type_name
  }
}

///|
/// UTF-16 code units of a `#|...| ` multiline-string text segment.
/// The lexer has already dedented and newline-joined the segment,
/// and multiline strings have no escape processing: every code
/// unit is literal.
fn string_units(text : String) -> Array[Int32] {
  let units : Array[Int32] = []
  let mut i = 0
  while i < text.length() {
    match text.get(i) {
      Some(code) => units.push(code.to_int())
      None => ()
    }
    i = i + 1
  }
  units
}

///|
/// Decode a parser string literal into UTF-16 code units. The parser
/// keeps the raw escape text (`"a\nb"` arrives as the characters
/// `a`, `\`, `n`, `b`); supported escapes are `\n`, `\t`, `\r`, `\\`,
/// `\"`, `\'`, `\0`, and `\u{XXXX}` (1-4 hex digits, one code unit).
/// Surrogate-pair escapes and unknown escapes are rejected.
fn decode_string_literal(
  text : String,
  loc : @basic.Location,
) -> Array[Int32] raise FrontendError {
  let units : Array[Int32] = []
  let mut i = 0
  while i < text.length() {
    match text.get(i) {
      None => raise error_at(loc, "string literal ended unexpectedly")
      Some(code) => {
        if code == 92 {
          // Backslash: escape sequence.
          i = i + 1
          match text.get(i) {
            None =>
              raise error_at(
                loc, "unterminated escape sequence in string literal",
              )
            Some(esc) =>
              match esc {
                110 => units.push(10)
                116 => units.push(9)
                114 => units.push(13)
                92 => units.push(92)
                34 => units.push(34)
                39 => units.push(39)
                48 => units.push(0)
                117 => {
                  // \uXXXX (exactly 4 hex digits) or \u{XXXX}
                  let mut j = i + 1
                  match text.get(j) {
                    Some(123) => ()
                    _ => {
                      // \uXXXX: fixed-width hex escape (core's
                      // `"\u001b"` ANSI sequences use this form).
                      let mut value : Int32 = 0
                      let mut digits = 0
                      while digits < 4 {
                        match text.get(j) {
                          Some(d0) => {
                            let d = d0.to_int()
                            match hex_digit_value(d) {
                              Some(digit) => value = value * 16 + digit
                              None =>
                                raise error_at(
                                  loc, "invalid hex digit in '\\u' escape in string literal",
                                )
                            }
                          }
                          None =>
                            raise error_at(
                              loc, "unterminated '\\u' escape in string literal",
                            )
                        }
                        j = j + 1
                        digits = digits + 1
                      }
                      units.push(value)
                      i = j
                      continue
                    }
                  }
                  j = j + 1
                  let mut value : Int32 = 0
                  let mut digits = 0
                  let mut closed = false
                  while j < text.length() {
                    match text.get(j) {
                      Some(125) => {
                        closed = true
                        break
                      }
                      Some(d) => {
                        let digit = match d {
                          48 => 0
                          49 => 1
                          50 => 2
                          51 => 3
                          52 => 4
                          53 => 5
                          54 => 6
                          55 => 7
                          56 => 8
                          57 => 9
                          97 => 10
                          98 => 11
                          99 => 12
                          100 => 13
                          101 => 14
                          102 => 15
                          65 => 10
                          66 => 11
                          67 => 12
                          68 => 13
                          69 => 14
                          70 => 15
                          _ =>
                            raise error_at(
                              loc, "invalid hex digit in '\\u{...}' escape",
                            )
                        }
                        value = value * 16 + digit
                        digits = digits + 1
                        if digits > 4 {
                          raise error_at(
                            loc, "'\\u{...}' escape must have at most 4 hex digits",
                          )
                        }
                        j = j + 1
                      }
                      None =>
                        raise error_at(loc, "unterminated '\\u{...}' escape")
                    }
                  }
                  if !closed {
                    raise error_at(loc, "unterminated '\\u{...}' escape")
                  }
                  if digits == 0 {
                    raise error_at(
                      loc, "'\\u{...}' escape must have at least one hex digit",
                    )
                  }
                  units.push(value)
                  i = j
                }
                _ =>
                  raise error_at(
                    loc, "unsupported escape sequence in string literal",
                  )
              }
          }
        } else {
          // A lone surrogate code unit is not a valid scalar; the parser
          // only ever produces BMP code units from source text, so accept
          // everything else verbatim.
          units.push(code.to_int())
        }
        i = i + 1
      }
    }
  }
  units
}

///|
/// Whether `value` is a valid Unicode scalar: `0..=0x10FFFF`
/// excluding the UTF-16 surrogate range `0xD800..=0xDFFF`
/// (core `Int32::to_char`'s validity test).
fn is_unicode_scalar(value : Int32) -> Bool {
  (value >= 0 && value <= 0xD7FF) || (value >= 0xE000 && value <= 0x10FFFF)
}

///|
/// Decode a parser `Char` literal body (the parser strips the
/// quotes) into a Unicode scalar (code point). The lexer accepts a
/// single character (a non-ASCII character arrives as a UTF-16
/// surrogate pair in the String, which must be recombined), the
/// simple escapes `\\ \' \" \` \n \t \b \r \f \/ ` and space,
/// `\xHH`, `\oOOO` (first digit `0`-`3`), `\uXXXX` and `\u{...}`.
/// Surrogate code points (`0xD800..=0xDFFF`), values above
/// `U+10FFFF` and lone surrogates are rejected, mirroring core's
/// scalar validity rule.
fn decode_char_literal(
  text : String,
  loc : @basic.Location,
) -> Int32 raise FrontendError {
  // `\u{...}` is the only form whose value may exceed 0xFFFF.
  if text.length() >= 3 && text.get(0) is Some(92) && text.get(1) is Some(117) {
    if text.get(2) is Some(123) {
      let mut j = 3
      let mut v : Int32 = 0
      let mut digits = 0
      let mut closed = false
      while j < text.length() {
        match text.get(j) {
          Some(125) => {
            closed = true
            break
          }
          Some(d) => {
            let digit = match d {
              48 => 0
              49 => 1
              50 => 2
              51 => 3
              52 => 4
              53 => 5
              54 => 6
              55 => 7
              56 => 8
              57 => 9
              97 => 10
              98 => 11
              99 => 12
              100 => 13
              101 => 14
              102 => 15
              65 => 10
              66 => 11
              67 => 12
              68 => 13
              69 => 14
              70 => 15
              _ => raise error_at(loc, "invalid hex digit in '\\u{...}' escape")
            }
            v = v * 16 + digit
            digits = digits + 1
            if v > 0x10FFFF {
              raise error_at(loc, "'\\u{...}' escape exceeds U+10FFFF")
            }
            j = j + 1
          }
          None => raise error_at(loc, "unterminated '\\u{...}' escape")
        }
      }
      if !closed {
        raise error_at(loc, "unterminated '\\u{...}' escape")
      }
      if digits == 0 {
        raise error_at(
          loc, "'\\u{...}' escape must have at least one hex digit",
        )
      }
      if j != text.length() - 1 {
        raise error_at(loc, "char literal must contain exactly one value")
      }
      if !is_unicode_scalar(v) {
        raise error_at(loc, "'\\u{...}' escape is not a valid Unicode scalar")
      }
      return v
    }
  }
  let mut i = 0
  let value = match text.get(i) {
    None => raise error_at(loc, "empty char literal")
    Some(c0) => {
      let c = c0.to_int()
      if c != 92 {
        // A single plain character: either one code unit, or a
        // UTF-16 surrogate pair for a code point above U+FFFF.
        if text.length() == 1 {
          c
        } else if text.length() == 2 && c >= 0xD800 && c <= 0xDBFF {
          match text.get(1) {
            Some(low0) =>
              if low0.to_int() >= 0xDC00 && low0.to_int() <= 0xDFFF {
                0x10000 + ((c - 0xD800) << 10) + (low0.to_int() - 0xDC00)
              } else {
                raise error_at(loc, "lone surrogate in char literal")
              }
            None => raise error_at(loc, "unterminated char literal")
          }
        } else {
          raise error_at(loc, "char literal must contain exactly one character")
        }
      } else {
        i = i + 1
        match text.get(i) {
          None =>
            raise error_at(loc, "unterminated escape sequence in char literal")
          Some(esc0) => {
            let esc = esc0.to_int()
            match esc {
              110 => 10
              116 => 9
              98 => 8
              114 => 13
              102 => 12
              92 => 92
              39 => 39
              34 => 34
              96 => 96
              47 => 47
              32 => 32
              48 => 0
              120 => {
                // \xHH
                let mut v : Int32 = 0
                let mut digits = 0
                while digits < 2 {
                  i = i + 1
                  match text.get(i) {
                    Some(d0) => {
                      let d = d0.to_int()
                      match hex_digit_value(d) {
                        Some(digit) => v = v * 16 + digit
                        None =>
                          raise error_at(
                            loc, "invalid hex digit in '\\x' escape in char literal",
                          )
                      }
                    }
                    None =>
                      raise error_at(
                        loc, "unterminated '\\x' escape in char literal",
                      )
                  }
                  digits = digits + 1
                }
                if i != text.length() - 1 {
                  raise error_at(
                    loc, "char literal must contain exactly one value",
                  )
                }
                v
              }
              111 => {
                // \oOOO, first digit 0-3
                let mut v : Int32 = 0
                let mut digits = 0
                while digits < 3 {
                  i = i + 1
                  match text.get(i) {
                    Some(d0) => {
                      let d = d0.to_int()
                      if d >= 48 && d <= 55 {
                        v = v * 8 + (d - 48)
                      } else {
                        raise error_at(
                          loc, "invalid octal digit in '\\o' escape in char literal",
                        )
                      }
                    }
                    None =>
                      raise error_at(
                        loc, "unterminated '\\o' escape in char literal",
                      )
                  }
                  digits = digits + 1
                }
                if i != text.length() - 1 {
                  raise error_at(
                    loc, "char literal must contain exactly one value",
                  )
                }
                if v > 255 {
                  raise error_at(
                    loc, "octal escape in char literal exceeds 255",
                  )
                }
                v
              }
              117 => {
                // \uXXXX (exactly 4 hex digits)
                let mut v : Int32 = 0
                let mut digits = 0
                while digits < 4 {
                  i = i + 1
                  match text.get(i) {
                    Some(d0) => {
                      let d = d0.to_int()
                      match hex_digit_value(d) {
                        Some(digit) => v = v * 16 + digit
                        None =>
                          raise error_at(
                            loc, "invalid hex digit in '\\u' escape in char literal",
                          )
                      }
                    }
                    None =>
                      raise error_at(
                        loc, "unterminated '\\u' escape in char literal",
                      )
                  }
                  digits = digits + 1
                }
                if i != text.length() - 1 {
                  raise error_at(
                    loc, "char literal must contain exactly one value",
                  )
                }
                v
              }
              _ =>
                raise error_at(
                  loc, "unsupported escape sequence in char literal",
                )
            }
          }
        }
      }
    }
  }
  if !is_unicode_scalar(value) {
    raise error_at(loc, "char literal is not a valid Unicode scalar")
  }
  value
}

///|
/// Value of one hex digit code unit, or `None` for non-hex digits.
fn hex_digit_value(d : Int32) -> Int32? {
  match d {
    48 => Some(0)
    49 => Some(1)
    50 => Some(2)
    51 => Some(3)
    52 => Some(4)
    53 => Some(5)
    54 => Some(6)
    55 => Some(7)
    56 => Some(8)
    57 => Some(9)
    97 => Some(10)
    98 => Some(11)
    99 => Some(12)
    100 => Some(13)
    101 => Some(14)
    102 => Some(15)
    65 => Some(10)
    66 => Some(11)
    67 => Some(12)
    68 => Some(13)
    69 => Some(14)
    70 => Some(15)
    _ => None
  }
}

///|
/// Decode one `b'...'` byte literal body (the parser strips the `b`
/// prefix and quotes) into a value in `[0, 255]`. The lexer accepts a
/// single ASCII character, `\xHH`, `\oOOO` (first digit `0`-`3`) and
/// the simple escapes `\\ \' \" \` \n \t \b \r \f \/ ` and space;
/// anything else (including `\u{...}`) is rejected.
fn decode_byte_literal(
  text : String,
  loc : @basic.Location,
) -> Int32 raise FrontendError {
  let mut i = 0
  match text.get(i) {
    None => raise error_at(loc, "empty byte literal")
    Some(c0) => {
      let c = c0.to_int()
      if c != 92 {
        // A single ASCII character (the lexer only accepts this form
        // for ASCII input).
        if text.length() != 1 {
          raise error_at(loc, "byte literal must contain exactly one character")
        }
        if c < 0 || c > 127 {
          raise error_at(loc, "byte literal character must be ASCII")
        }
        c
      } else {
        i = i + 1
        match text.get(i) {
          None =>
            raise error_at(loc, "unterminated escape sequence in byte literal")
          Some(esc0) => {
            let esc = esc0.to_int()
            match esc {
              110 => 10
              116 => 9
              98 => 8
              114 => 13
              102 => 12
              92 => 92
              39 => 39
              34 => 34
              96 => 96
              47 => 47
              32 => 32
              48 => 0
              120 => {
                // \xHH
                let mut value : Int32 = 0
                let mut digits = 0
                while digits < 2 {
                  i = i + 1
                  match text.get(i) {
                    Some(d0) => {
                      let d = d0.to_int()
                      match hex_digit_value(d) {
                        Some(digit) => value = value * 16 + digit
                        None =>
                          raise error_at(
                            loc, "invalid hex digit in '\\x' escape in byte literal",
                          )
                      }
                    }
                    None =>
                      raise error_at(
                        loc, "unterminated '\\x' escape in byte literal",
                      )
                  }
                  digits = digits + 1
                }
                if i != text.length() - 1 {
                  raise error_at(
                    loc, "byte literal must contain exactly one value",
                  )
                }
                value
              }
              111 => {
                // \oOOO, first digit 0-3
                let mut value : Int32 = 0
                let mut digits = 0
                while digits < 3 {
                  i = i + 1
                  match text.get(i) {
                    Some(d0) => {
                      let d = d0.to_int()
                      if d >= 48 && d <= 55 {
                        value = value * 8 + (d - 48)
                      } else {
                        raise error_at(
                          loc, "invalid octal digit in '\\o' escape in byte literal",
                        )
                      }
                    }
                    None =>
                      raise error_at(
                        loc, "unterminated '\\o' escape in byte literal",
                      )
                  }
                  digits = digits + 1
                }
                if i != text.length() - 1 {
                  raise error_at(
                    loc, "byte literal must contain exactly one value",
                  )
                }
                if value > 255 {
                  raise error_at(
                    loc, "octal escape in byte literal exceeds 255",
                  )
                }
                value
              }
              _ =>
                raise error_at(
                  loc, "unsupported escape sequence in byte literal",
                )
            }
          }
        }
      }
    }
  }
}

///|
/// Decode a parser `b"..."` bytes literal body (the parser strips
/// the `b"` prefix and closing quote) into raw byte values. Plain
/// characters contribute their UTF-8 encoding (so a non-ASCII
/// character becomes its UTF-8 bytes); escapes follow the lexer's
/// string set: the simple escapes, `\xHH`, `\oOOO`, `\uXXXX` and
/// `\u{...}` (the latter two encoded as UTF-8).
fn decode_bytes_literal(
  text : String,
  loc : @basic.Location,
) -> Array[Int32] raise FrontendError {
  let bytes : Array[Int32] = []
  let mut i = 0
  while i < text.length() {
    match text.get(i) {
      None => raise error_at(loc, "bytes literal ended unexpectedly")
      Some(code0) => {
        let code = code0.to_int()
        if code == 92 {
          i = i + 1
          match text.get(i) {
            None =>
              raise error_at(
                loc, "unterminated escape sequence in bytes literal",
              )
            Some(esc0) => {
              let esc = esc0.to_int()
              match esc {
                110 => bytes.push(10)
                116 => bytes.push(9)
                98 => bytes.push(8)
                114 => bytes.push(13)
                102 => bytes.push(12)
                92 => bytes.push(92)
                34 => bytes.push(34)
                39 => bytes.push(39)
                96 => bytes.push(96)
                47 => bytes.push(47)
                32 => bytes.push(32)
                48 => bytes.push(0)
                120 => {
                  // \xHH
                  let mut value : Int32 = 0
                  let mut digits = 0
                  while digits < 2 {
                    i = i + 1
                    match text.get(i) {
                      Some(d0) => {
                        let d = d0.to_int()
                        match hex_digit_value(d) {
                          Some(digit) => value = value * 16 + digit
                          None =>
                            raise error_at(
                              loc, "invalid hex digit in '\\x' escape in bytes literal",
                            )
                        }
                      }
                      None =>
                        raise error_at(
                          loc, "unterminated '\\x' escape in bytes literal",
                        )
                    }
                    digits = digits + 1
                  }
                  bytes.push(value)
                }
                111 => {
                  // \oOOO
                  let mut value : Int32 = 0
                  let mut digits = 0
                  while digits < 3 {
                    i = i + 1
                    match text.get(i) {
                      Some(d0) => {
                        let d = d0.to_int()
                        if d >= 48 && d <= 55 {
                          value = value * 8 + (d - 48)
                        } else {
                          raise error_at(
                            loc, "invalid octal digit in '\\o' escape in bytes literal",
                          )
                        }
                      }
                      None =>
                        raise error_at(
                          loc, "unterminated '\\o' escape in bytes literal",
                        )
                    }
                    digits = digits + 1
                  }
                  if value > 255 {
                    raise error_at(
                      loc, "octal escape in bytes literal exceeds 255",
                    )
                  }
                  bytes.push(value)
                }
                117 => {
                  // \uXXXX or \u{...}
                  let mut value : Int32 = 0
                  let mut j = i + 1
                  match text.get(j) {
                    Some(123) => {
                      j = j + 1
                      let mut digits = 0
                      let mut closed = false
                      while j < text.length() {
                        match text.get(j) {
                          Some(125) => {
                            closed = true
                            break
                          }
                          Some(d0) => {
                            let d = d0.to_int()
                            match hex_digit_value(d) {
                              Some(digit) => {
                                value = value * 16 + digit
                                digits = digits + 1
                              }
                              None =>
                                raise error_at(
                                  loc, "invalid hex digit in '\\u{...}' escape in bytes literal",
                                )
                            }
                          }
                          None =>
                            raise error_at(
                              loc, "unterminated '\\u{...}' escape in bytes literal",
                            )
                        }
                        j = j + 1
                      }
                      if !closed {
                        raise error_at(
                          loc, "unterminated '\\u{...}' escape in bytes literal",
                        )
                      }
                      if digits == 0 {
                        raise error_at(
                          loc, "'\\u{...}' escape in bytes literal must have at least one hex digit",
                        )
                      }
                      i = j
                    }
                    _ => {
                      let mut digits = 0
                      while digits < 4 {
                        j = j + 1
                        match text.get(j) {
                          Some(d0) => {
                            let d = d0.to_int()
                            match hex_digit_value(d) {
                              Some(digit) => value = value * 16 + digit
                              None =>
                                raise error_at(
                                  loc, "invalid hex digit in '\\u' escape in bytes literal",
                                )
                            }
                          }
                          None =>
                            raise error_at(
                              loc, "unterminated '\\u' escape in bytes literal",
                            )
                        }
                        digits = digits + 1
                      }
                      i = j
                    }
                  }
                  if value > 0x10FFFF {
                    raise error_at(
                      loc, "unicode escape in bytes literal exceeds U+10FFFF",
                    )
                  }
                  push_utf8(bytes, value)
                }
                _ =>
                  raise error_at(
                    loc, "unsupported escape sequence in bytes literal",
                  )
              }
            }
          }
          // Plain character: encode as UTF-8. Surrogate code units
          // (0xD800-0xDBFF) pair with the following unit into one
          // scalar; a lone surrogate is rejected.
        } else if code >= 0xD800 && code <= 0xDBFF {
          match text.get(i + 1) {
            Some(low0) if low0.to_int() >= 0xDC00 && low0.to_int() <= 0xDFFF => {
              let low = low0.to_int()
              let scalar = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
              push_utf8(bytes, scalar)
              i = i + 1
            }
            _ => raise error_at(loc, "lone surrogate in bytes literal")
          }
        } else if code >= 0xDC00 && code <= 0xDFFF {
          raise error_at(loc, "lone surrogate in bytes literal")
        } else {
          push_utf8(bytes, code)
        }
        i = i + 1
      }
    }
  }
  bytes
}

///|
/// Append the UTF-8 encoding of scalar `value` to `bytes`.
fn push_utf8(bytes : Array[Int32], value : Int32) -> Unit {
  if value < 0x80 {
    bytes.push(value)
  } else if value < 0x800 {
    bytes.push(0xC0 | (value >> 6))
    bytes.push(0x80 | (value & 0x3F))
  } else if value < 0x10000 {
    bytes.push(0xE0 | (value >> 12))
    bytes.push(0x80 | ((value >> 6) & 0x3F))
    bytes.push(0x80 | (value & 0x3F))
  } else {
    bytes.push(0xF0 | (value >> 18))
    bytes.push(0x80 | ((value >> 12) & 0x3F))
    bytes.push(0x80 | ((value >> 6) & 0x3F))
    bytes.push(0x80 | (value & 0x3F))
  }
}

///|
/// Extract a subset type. `type_params` is the enclosing
/// declaration's declared type parameters (a function or a generic
/// `struct`/`enum`): a bare name in that list becomes `TyVar`.
/// `Array[T]` accepts value elements (`Int`/`Bool`), reference
/// elements (`String` or a nested `Array[...]`), and a `TyVar`
/// element inside a generic declaration (substituted away by
/// monomorphization). `Arrow` types become `TyFn`. A named type with
/// type arguments (e.g. `Box[Int]`) becomes `TyNamedArgs`, resolved
/// at typecheck time against generic `struct`/`enum` declarations.

///|
/// Resolve a type spelling to its internal name. A bare `Name`
/// keeps its spelling (a local type, or an imported package's own
/// type when its source is extracted under `name_prefix`), unless a
/// `using @alias { type Name }` binding rewrites it to the mangled
/// imported name `alias__Name`; a qualified `@alias.Name` resolves
/// through the import context the same way. Unimported aliases are
/// rejected.
fn resolve_type_name(
  id : @syntax.LongIdent,
  ctx : ExtractCtx,
  loc : @basic.Location,
) -> String raise FrontendError {
  match id {
    Ident(name~) => {
      let mut found : String? = None
      for using_ in ctx.type_usings {
        if using_.local_name == name {
          found = Some(imported_name(using_.pkg_alias, using_.target_name))
        }
      }
      match found {
        Some(mangled) => mangled
        None => name
      }
    }
    Dot(pkg~, id~) => resolve_qualified_name(ctx, pkg, id, loc)
    _ =>
      raise error_at(
        loc, "qualified type names are not supported in the subset",
      )
  }
}

///|
/// Prefix applied to the name of a type declaration extracted
/// from an imported package (`alias__Name`); empty for the
/// importing package itself. The rename makes imported types
/// coexist with local declarations of the same spelling, and
/// every reference inside the imported package is renamed by the
/// same rule, so the merged program needs no per-package
/// namespace tracking downstream.
fn decl_type_prefix(ctx : ExtractCtx) -> String {
  match ctx.name_prefix {
    Some(alias_) => imported_name(alias_, "")
    None => ""
  }
}

///|
/// Whether `name` is one of the prelude traits declared in the
/// `builtin` package (`traits.mbt` / `operators.mbt`), which is
/// never merged into importing packages. Such trait names stay
/// bare at every extraction site (impl declarations, constraints,
/// super-traits) so `check_program`'s synthesized builtin trait
/// declarations match them; a user trait of the same spelling in
/// an imported package would be shadowed by the prelude one,
/// exactly as in core.
fn is_builtin_trait_name(name : String) -> Bool {
  match name {
    "Eq"
    | "Compare"
    | "Hash"
    | "Default"
    | "Logger"
    | "Show"
    | "Add"
    | "Sub"
    | "Mul"
    | "Div"
    | "Neg"
    | "Mod"
    | "BitAnd"
    | "BitOr"
    | "BitXOr"
    | "Shl"
    | "Shr" => true
    _ => false
  }
}

///|
/// Prefix a bare trait name at an extraction site: the extracting
/// package's own trait takes the package prefix under an import
/// alias, but a prelude trait stays bare (see
/// `is_builtin_trait_name`).
fn prefix_trait_name(ctx : ExtractCtx, name : String) -> String {
  if is_builtin_trait_name(name) && !ctx.local_traits.contains(name) {
    name
  } else {
    decl_type_prefix(ctx) + name
  }
}

///|
/// Prefix a bare named type reference (`Point` in `Circle(Point)`)
/// when extracting an imported package: the bare name is the
/// package's own type. Qualified references (`@alias.Point`) and
/// `using`-bound spellings are already mangled by
/// `resolve_type_name` and must not be prefixed again. Built-in
/// names are handled before this point in `extract_type`, and
/// `Self` is left alone (it is substituted by the trait/impl
/// machinery, which handles the prefixed self type).
fn prefix_named_type(name : String, ctx : ExtractCtx) -> String {
  if name == "Self" {
    return name
  }
  match ctx.name_prefix {
    Some(_) =>
      if name.contains("__") {
        name
      } else {
        decl_type_prefix(ctx) + name
      }
    None => name
  }
}

///|
/// Whether `name` is one of the built-in enum variants that live in
/// the global built-in table regardless of package: `Some`/`None`
/// (`Option`), `Ok`/`Err` (`Result`) and `Failure`. User
/// declarations of these names are rejected as duplicates at
/// typecheck, so they are never renamed by any namespace mangling.
fn is_builtin_variant(name : String) -> Bool {
  name == "Some" ||
  name == "None" ||
  name == "Ok" ||
  name == "Err" ||
  name == "Failure"
}

///|
/// The builtin primitive `Ty` for a mangled type name whose last
/// `__`-separated segment is a bare builtin scalar spelling
/// (`float__Float`, `int16__Int16`, `double__Double`). A qualified
/// spelling such as `@float.Float` resolves to `float__Float`
/// before `extract_type`'s builtin arms run, so the arm only sees
/// the bare name; this restores the same degradation for the
/// mangled form. `None` for any other head.
fn builtin_head_type(name : String) -> Ty? {
  let mut rest = name
  while true {
    match find_substring(rest, "__") {
      Some(pos) => rest = rest.substring(start=pos + 2, end=rest.length())
      None => break
    }
  }
  match rest {
    "Int" | "Int32" => Some(TyInt)
    "Int64" => Some(TyInt64)
    "UInt" | "UInt32" => Some(TyUInt)
    "UInt64" => Some(TyUInt64)
    "Int16" => Some(TyInt16)
    "UInt16" => Some(TyUInt16)
    "Byte" => Some(TyByte)
    "Char" => Some(TyChar)
    "Float" => Some(TyFloat)
    "Double" => Some(TyDouble)
    "Bool" => Some(TyBool)
    "Unit" => Some(TyUnit)
    _ => None
  }
}

///|
/// Prefix a variant name when extracting an imported package: the
/// variant becomes `<alias>__<Variant>` so imported variants
/// coexist with same-spelled local variants (variant names are no
/// longer globally unique; the qualified name `alias__Variant`
/// identifies the declaration). Built-in variants (`Some`/`None`/
/// `Failure`) keep their bare name, and names already carrying a
/// `__` prefix (a `using` rewrite or a qualified spelling) are not
/// prefixed twice.
fn prefix_variant_name(name : String, ctx : ExtractCtx) -> String {
  if is_builtin_variant(name) || name.contains("__") {
    return name
  }
  match ctx.name_prefix {
    Some(_) => decl_type_prefix(ctx) + name
    None => name
  }
}

///|
/// Resolve a variant name qualified by a type spelling
/// (`Enum::Variant` / `@alias.Enum::Variant` / `Shape::Circle`
/// after `using @alias { type Shape }`): the resolved type name
/// determines the namespace. A mangled imported type
/// (`alias__Enum`) maps to `alias__Variant`; a bare local type maps
/// to the bare variant. Built-in variants are never prefixed.
fn variant_name_for_type(type_name : String, variant : String) -> String {
  if is_builtin_variant(variant) {
    return variant
  }
  let pos = index_of(type_name, "__")
  if pos >= 0 {
    type_name.substring(start=0, end=pos + 2) + variant
  } else {
    variant
  }
}

///|
/// Resolve a `@pkg.Variant` constructor spelling (`Package(pkg)`
/// extra info) to its mangled variant name. The package must be
/// imported; an unimported alias is rejected like every other
/// qualified spelling. Built-in variants are never prefixed.
fn resolve_qualified_variant(
  ctx : ExtractCtx,
  pkg : String,
  variant : String,
  loc : @basic.Location,
) -> String raise FrontendError {
  let mut found = false
  for imp in ctx.imports {
    if imp.alias_ == pkg {
      found = true
    }
  }
  if !found {
    raise error_at(
      loc,
      "qualified constructor '\{pkg}::\{variant}' uses unimported package '\{pkg}' in the subset",
    )
  }
  if is_builtin_variant(variant) {
    variant
  } else {
    imported_name(pkg, variant)
  }
}

///|
fn extract_type(
  ty : @syntax.Type,
  type_params : Array[String],
  ctx : ExtractCtx,
) -> Ty raise FrontendError {
  match ty {
    Name(constr_id~, tys~, loc~) => {
      let name = resolve_type_name(constr_id.id, ctx, constr_id.loc)
      // A `#alias` type-name alias (`@bench.T` for `#alias(T)
      // struct Bench`) resolves to the declared type's effective
      // internal name before any builtin/declared lookup: the
      // alias spelling itself declares no type.
      let name = match ctx.type_name_aliases.get(name) {
        Some(target) => target
        None =>
          match ctx.imported_type_name_aliases.get(name) {
            Some(target) => target
            None => name
          }
      }
      if type_params.contains(name) {
        if tys.length() != 0 {
          raise error_at(
            loc,
            "type parameter '\{name}' does not take type arguments in the subset",
          )
        }
        return TyVar(name)
      }
      // A type alias (`type Tuple2[A, B] = (A, B)`) expands by
      // substituting its arguments into the registered target
      // template. Alias names never shadow builtin names (the
      // registration rejects them), so this check may sit before
      // the builtin match; qualified/using-mangled spellings never
      // match a registered bare alias name.
      match ctx.type_aliases.get(name) {
        Some(alias_) => {
          let elems = tys.to_array()
          if elems.length() != alias_.params.length() {
            raise error_at(
              loc,
              "type alias '\{name}' requires \{alias_.params.length()} type argument(s) in the subset, got \{elems.length()}",
            )
          }
          let values : Array[Ty] = []
          for arg in elems {
            values.push(extract_type(arg, type_params, ctx))
          }
          // A substituted `TyVar` that survives is a parameter the
          // enclosing context did not bind: the target template was
          // validated against the alias's own parameters, so a
          // leftover can only come from a use-site argument that
          // itself mentioned an unbound name. Reject it here
          // instead of leaking an unknown `TyVar` into typecheck.
          let expanded = subst_ty(alias_.target, alias_.params, values)
          let leftover : Array[String] = []
          collect_tyvars(expanded, leftover)
          for free in leftover {
            if !type_params.contains(free) {
              raise error_at(
                loc,
                "type alias '\{name}' mentions undeclared type parameter '\{free}' in the subset",
              )
            }
          }
          return expanded
        }
        None => ()
      }
      // A scalar type spelled through an import alias
      // (`@int16.Int16`, extracted under the `int16__Int16`
      // prefix) denotes the builtin scalar, not a package
      // declaration: fall through to the bare-name scalar arms.
      let name = match name {
        _ if name.contains("__") && (match last_segment(name) {
          "Int" | "Int32" | "Bool" | "Unit" | "Int64" | "UInt" | "UInt32" |
          "UInt64" | "Int16" | "UInt16" | "Byte" | "Char" | "Float" | "Double" => true
          _ => false
        }) => last_segment(name)
        _ => name
      }
      match name {
        // `FuncRef[T]` is accepted as a declaration but has no
        // `Ty` representation; uses keep the rejection (clearer
        // than the named-type fallback, which would look for a
        // declaration that was deliberately not extracted).
        "FuncRef" =>
          raise error_at(
            loc, "type 'FuncRef' has no representation in the subset",
          )
        "Int"
        | "Int32"
        | "Bool"
        | "Unit"
        | "Int64"
        | "UInt"
        | "UInt32"
        | "UInt64"
        | "Int16"
        | "UInt16"
        | "Byte"
        | "Char"
        | "Float"
        | "Double" => {
          if tys.length() != 0 {
            raise error_at(loc, "generic types are not supported in the subset")
          }
          match name {
            "Int" | "Int32" => TyInt
            "Bool" => TyBool
            "Unit" => TyUnit
            "Int64" => TyInt64
            "UInt" | "UInt32" => TyUInt
            "UInt64" => TyUInt64
            "Int16" => TyInt16
            "UInt16" => TyUInt16
            "Byte" => TyByte
            "Char" => TyChar
            "Float" => TyFloat
            _ => TyDouble
          }
        }
        "Array" => {
          let elems = tys.to_array()
          if elems.length() != 1 {
            raise error_at(
              loc,
              "Array requires exactly one type argument in the subset, got \{elems.length()}",
            )
          }
          let elem = extract_type(elems[0], type_params, ctx)
          match elem {
            // Function values are headed kind-3 RC objects, so they
            // store as reference-array elements like String/Array.
            TyInt
            | TyInt64
            | TyUInt
            | TyUInt64
            | TyInt16
            | TyUInt16
            | TyByte
            | TyChar
            | TyFloat
            | TyDouble
            | TyBool
            | TyString
            | TyStringView
            | TyBytes
            | TyBytesView
            | TyArray(_)
            | TyFixedArray(_)
            | TyArrayView(_)
            | TyMutArrayView(_)
            | TyReadOnlyArray(_)
            | TyUninitializedArray(_)
            | TyVar(_)
            | TyNamed(_)
            | TyNamedArgs(_, _)
            | TyStruct(_)
            | TyEnum(_)
            | TyTuple(_)
            | TyFn(_, _, _)
            | TyAny => TyArray(elem)
            other =>
              raise error_at(
                loc,
                "unsupported array element type in the subset, got Array[\{ty_name(other)}]",
              )
          }
        }
        "FixedArray" => {
          let elems = tys.to_array()
          if elems.length() != 1 {
            raise error_at(
              loc,
              "FixedArray requires exactly one type argument in the subset, got \{elems.length()}",
            )
          }
          let elem = extract_type(elems[0], type_params, ctx)
          match elem {
            TyInt
            | TyInt64
            | TyUInt
            | TyUInt64
            | TyInt16
            | TyUInt16
            | TyByte
            | TyChar
            | TyFloat
            | TyDouble
            | TyBool
            | TyString
            | TyBytes
            | TyBytesView
            | TyArray(_)
            | TyFixedArray(_)
            | TyArrayView(_)
            | TyMutArrayView(_)
            | TyReadOnlyArray(_)
            | TyUninitializedArray(_)
            | TyVar(_)
            | TyNamed(_)
            | TyNamedArgs(_, _)
            | TyStruct(_)
            | TyEnum(_)
            | TyTuple(_)
            | TyFn(_, _, _)
            | TyAny => TyFixedArray(elem)
            other =>
              raise error_at(
                loc,
                "unsupported FixedArray element type in the subset, got FixedArray[\{ty_name(other)}]",
              )
          }
        }
        "ArrayView" => {
          let elems = tys.to_array()
          if elems.length() != 1 {
            raise error_at(
              loc,
              "ArrayView requires exactly one type argument in the subset, got \{elems.length()}",
            )
          }
          let elem = extract_type(elems[0], type_params, ctx)
          match elem {
            TyInt
            | TyInt64
            | TyUInt
            | TyUInt64
            | TyInt16
            | TyUInt16
            | TyByte
            | TyChar
            | TyFloat
            | TyDouble
            | TyBool
            | TyString
            | TyBytes
            | TyBytesView
            | TyStringView
            | TyArray(_)
            | TyFixedArray(_)
            | TyArrayView(_)
            | TyMutArrayView(_)
            | TyReadOnlyArray(_)
            | TyUninitializedArray(_)
            | TyVar(_)
            | TyNamed(_)
            | TyNamedArgs(_, _)
            | TyStruct(_)
            | TyEnum(_)
            | TyTuple(_)
            | TyFn(_, _, _) => TyArrayView(elem)
            other =>
              raise error_at(
                loc,
                "unsupported ArrayView element type in the subset, got ArrayView[\{ty_name(other)}]",
              )
          }
        }
        "MutArrayView" => {
          let elems = tys.to_array()
          if elems.length() != 1 {
            raise error_at(
              loc,
              "MutArrayView requires exactly one type argument in the subset, got \{elems.length()}",
            )
          }
          let elem = extract_type(elems[0], type_params, ctx)
          match elem {
            TyInt
            | TyInt64
            | TyUInt
            | TyUInt64
            | TyInt16
            | TyUInt16
            | TyByte
            | TyChar
            | TyFloat
            | TyDouble
            | TyBool
            | TyString
            | TyStringView
            | TyBytes
            | TyBytesView
            | TyV128
            | TyArray(_)
            | TyFixedArray(_)
            | TyArrayView(_)
            | TyMutArrayView(_)
            | TyReadOnlyArray(_)
            | TyUninitializedArray(_)
            | TyVar(_)
            | TyNamed(_)
            | TyNamedArgs(_, _)
            | TyStruct(_)
            | TyEnum(_)
            | TyFn(_, _, _) => TyMutArrayView(elem)
            other =>
              raise error_at(
                loc,
                "unsupported MutArrayView element type in the subset, got MutArrayView[\{ty_name(other)}]",
              )
          }
        }
        "HashMap" | "Map" => {
          // Core `hashmap.HashMap[K, V]`; keys are restricted to
          // Int/String and values to Int/String at typecheck. The
          // bare `Map[K, V]` spelling is the builtin prelude alias
          // for the same linked hash map, so it degrades to the
          // same `TyMap` (cf. the `Map::from_iter` desugar).
          let elems = tys.to_array()
          if elems.length() != 2 {
            raise error_at(
              loc,
              "HashMap requires exactly two type arguments in the subset, got \{elems.length()}",
            )
          }
          TyMap(
            extract_type(elems[0], type_params, ctx),
            extract_type(elems[1], type_params, ctx),
          )
        }
        "HashSet" => {
          // Core `hashset.HashSet[T]`; elements are restricted to
          // Int/UInt/String at typecheck.
          let elems = tys.to_array()
          if elems.length() != 1 {
            raise error_at(
              loc,
              "HashSet requires exactly one type argument in the subset, got \{elems.length()}",
            )
          }
          TySet(extract_type(elems[0], type_params, ctx))
        }
        "Iter" => {
          // `Iter[T]` is accepted as a type annotation: a bound
          // iterator is a persistent cursor over its source (see
          // `TyIter` and the `TELet` lowering). It may still not
          // appear in a function signature (parameters and return
          // values are rejected at typecheck, where the typed
          // boundary is known).
          let elems = tys.to_array()
          if elems.length() != 1 {
            raise error_at(
              loc,
              "Iter requires exactly one type argument in the subset, got \{elems.length()}",
            )
          }
          TyIter(extract_type(elems[0], type_params, ctx))
        }
        "Iter2" => {
          // `Iter2[X, Y]` is the two-variable iterator spelling of
          // `Iter[(X, Y)]` (core `struct Iter2[X, Y](Iter[(X, Y)])`):
          // degraded to a plain `Iter` of pairs, exactly like the
          // `SIter2` chain root. The `Iter2::*` method declarations
          // keep the receiver rejection, so signatures mentioning
          // `Iter2` only surface through generic declarations that
          // are instantiated lazily; the degraded form keeps their
          // annotations resolvable instead of reporting `unknown
          // type 'Iter2'`.
          let elems = tys.to_array()
          if elems.length() != 2 {
            raise error_at(
              loc,
              "Iter2 requires exactly two type arguments in the subset, got \{elems.length()}",
            )
          }
          TyIter(
            TyTuple([
              extract_type(elems[0], type_params, ctx),
              extract_type(elems[1], type_params, ctx),
            ]),
          )
        }
        "String" => {
          if tys.length() != 0 {
            raise error_at(
              loc, "String does not take type arguments in the subset",
            )
          }
          TyString
        }
        "Error" => {
          // Core `Error` is a bare opaque type (see `TyError`); it
          // takes no type arguments. It is not resolved through the
          // named-type fallback, which would look for a declaration.
          if tys.length() != 0 {
            raise error_at(
              loc, "Error does not take type arguments in the subset",
            )
          }
          TyError
        }
        "SourceLoc" => {
          // Core `SourceLoc` is a bare opaque type (`pub(all) type
          // SourceLoc`, see `TySourceLoc`); it takes no type
          // arguments and is not resolved through the named-type
          // fallback, which would look for a declaration.
          if tys.length() != 0 {
            raise error_at(
              loc, "SourceLoc does not take type arguments in the subset",
            )
          }
          TySourceLoc
        }
        "Result" => {
          // Core `Result[T, E]` is a built-in generic enum, like
          // `Option[T]`: extract to the unresolved `TyNamedArgs`
          // form and let typecheck's built-in declaration (see
          // `builtin_result_decl`) monomorphize it.
          let elems = tys.to_array()
          if elems.length() != 2 {
            raise error_at(
              loc,
              "Result requires exactly two type arguments in the subset, got \{elems.length()}",
            )
          }
          let args : Array[Ty] = []
          for arg in elems {
            args.push(extract_type(arg, type_params, ctx))
          }
          TyNamedArgs("Result", args)
        }
        "Bytes" => {
          if tys.length() != 0 {
            raise error_at(
              loc, "Bytes does not take type arguments in the subset",
            )
          }
          TyBytes
        }
        "BytesView" => {
          if tys.length() != 0 {
            raise error_at(
              loc, "BytesView does not take type arguments in the subset",
            )
          }
          TyBytesView
        }
        "StringView" => {
          if tys.length() != 0 {
            raise error_at(
              loc, "StringView does not take type arguments in the subset",
            )
          }
          TyStringView
        }
        "V128" => {
          if tys.length() != 0 {
            raise error_at(
              loc, "V128 does not take type arguments in the subset",
            )
          }
          TyV128
        }
        "ReadOnlyArray" => {
          let elems = tys.to_array()
          if elems.length() != 1 {
            raise error_at(
              loc,
              "ReadOnlyArray requires exactly one type argument in the subset, got \{elems.length()}",
            )
          }
          let elem = extract_type(elems[0], type_params, ctx)
          match elem {
            TyInt
            | TyInt64
            | TyUInt
            | TyUInt64
            | TyInt16
            | TyUInt16
            | TyByte
            | TyChar
            | TyFloat
            | TyDouble
            | TyBool
            | TyString
            | TyStringView
            | TyBytes
            | TyBytesView
            | TyV128
            | TyArray(_)
            | TyFixedArray(_)
            | TyArrayView(_)
            | TyMutArrayView(_)
            | TyReadOnlyArray(_)
            | TyUninitializedArray(_)
            | TyVar(_)
            | TyNamed(_)
            | TyNamedArgs(_, _)
            | TyStruct(_)
            | TyEnum(_)
            | TyTuple(_)
            | TyFn(_, _, _) => TyReadOnlyArray(elem)
            other =>
              raise error_at(
                loc,
                "unsupported ReadOnlyArray element type in the subset, got ReadOnlyArray[\{ty_name(other)}]",
              )
          }
        }
        "UninitializedArray" => {
          let elems = tys.to_array()
          if elems.length() != 1 {
            raise error_at(
              loc,
              "UninitializedArray requires exactly one type argument in the subset, got \{elems.length()}",
            )
          }
          let elem = extract_type(elems[0], type_params, ctx)
          match elem {
            TyInt
            | TyInt64
            | TyUInt
            | TyUInt64
            | TyInt16
            | TyUInt16
            | TyByte
            | TyChar
            | TyFloat
            | TyDouble
            | TyBool
            | TyString
            | TyStringView
            | TyBytes
            | TyBytesView
            | TyArray(_)
            | TyFixedArray(_)
            | TyArrayView(_)
            | TyMutArrayView(_)
            | TyReadOnlyArray(_)
            | TyUninitializedArray(_)
            | TyVar(_)
            | TyNamed(_)
            | TyNamedArgs(_, _)
            | TyStruct(_)
            | TyEnum(_)
            | TyTuple(_)
            | TyFn(_, _, _) => TyUninitializedArray(elem)
            other =>
              raise error_at(
                loc,
                "unsupported UninitializedArray element type in the subset, got UninitializedArray[\{ty_name(other)}]",
              )
          }
        }
        _ =>
          // A qualified builtin scalar spelling (`@float.Float`,
          // `@int16.Int16`) resolves through `resolve_type_name`
          // to the mangled `alias__Float` before this match, so the
          // bare builtin arms above never see it. The head segment
          // is still a builtin primitive; degrade to the same `Ty`
          // as the bare spelling (no type arguments allowed).
          if tys.length() == 0 && builtin_head_type(name) is Some(_) {
            match builtin_head_type(name) {
              Some(ty_) => ty_
              None => TyNamed(prefix_named_type(name, ctx))
            }
          } else if tys.length() == 0 && (match last_segment(name) {
            "StringBuilder" | "Hasher" | "ArgsLoc" => true
            _ => false
          }) {
            // Synthesized builtin structs live under their bare
            // name; a qualified spelling (`test__StringBuilder`
            // from an imported package's struct field) degrades
            // to the bare spelling (typecheck's `resolve_named_ty`
            // also degrades mangled spellings of these names).
            TyNamed(last_segment(name))
          } else if ctx.external_types.contains(prefix_named_type(name, ctx)) ||
            ctx.imported_external_types.contains(name) {
            if tys.length() != 0 {
              raise error_at(
                loc,
                "'\{name}' does not take type arguments in the subset",
              )
            }
            TyExternal(prefix_named_type(name, ctx))
          } else {
            // A `#valtype` by-value tuple struct (`Umul128(UInt64,
          // UInt64)`) degrades to the plain `TyTuple` of its scalar
          // fields, registered in the first pass (`ctx.valtype_tuples`).
          // It takes no type arguments; construction and destructuring
          // desugar to the tuple forms at their own sites.
          if tys.length() == 0 {
            match ctx.valtype_tuples.get(prefix_named_type(name, ctx)) {
              Some(fields) => TyTuple(fields)
              None => TyNamed(prefix_named_type(name, ctx))
            }
          } else {
            let args : Array[Ty] = []
            for arg in tys.to_array() {
              args.push(extract_type(arg, type_params, ctx))
            }
            TyNamedArgs(prefix_named_type(name, ctx), args)
          }
          }
        }
    }
    Any(..) => TyAny
    Arrow(args~, res~, err~, is_async~, nocancel_~, loc~) => {
      // A `raise` clause makes the function type a raising one
      // (carried by `TyFn`'s flag); the specific error type is not
      // distinguished downstream, only that a call may raise.
      // `raise?` (MaybeError) is any-error propagation: the subset
      // carries only a raising flag, so it maps to the same
      // `Failure` channel as a bare `raise`.
      let raising = match err {
        NoErrorType | Noraise(..) => false
        ErrorType(..) | DefaultErrorType(..) | MaybeError(..) => true
      }
      // `async () -> X` / `+ nocancel` function types are accepted
      // (#490): the async marker has no distinct `Ty` shape in the
      // subset (calls lower as ordinary calls), and `nocancel`
      // only shields the runtime cancellation checks.
      let _ = is_async
      let _ = nocancel_
      let fn_err = match err {
        NoErrorType => None
        Noraise(..) => None
        DefaultErrorType(..) => Some(TyNamed("Failure"))
        ErrorType(ty~) =>
          match extract_type(ty, type_params, ctx) {
            TyNamed(name) => Some(TyNamed(name))
            TyVar(name) if type_params.contains(name) => Some(TyVar(name))
            // The builtin `Error` type (core `builtin/error.mbt`)
            // is the any-error channel, like `raise?`: it rides
            // the `Failure` channel in the subset.
            TyError => Some(TyNamed("Failure"))
            other =>
              raise error_at(
                loc,
                "only the 'Failure' error type or a user suberror type is supported in the subset, got \{ty_name(other)}",
              )
          }
        // `raise?` propagates any error type; like a bare `raise`
        // clause it rides the `Failure` channel.
        MaybeError(..) => Some(TyNamed("Failure"))
      }
      let param_tys : Array[Ty] = []
      for arg in args.to_array() {
        param_tys.push(extract_type(arg, type_params, ctx))
      }
      TyFn(param_tys, extract_type(res, type_params, ctx), fn_err)
    }
    Tuple(tys~, loc~) => {
      let elems : Array[Ty] = []
      for ty in tys.to_array() {
        elems.push(extract_type(ty, type_params, ctx))
      }
      if elems.length() < 2 {
        raise error_at(
          loc,
          "tuple types need at least two elements in the subset, got \{elems.length()}",
        )
      }
      TyTuple(elems)
    }
    Option(ty~, ..) =>
      // `T?` is syntactic sugar for `Option[T]`; extract it as the
      // same `TyNamedArgs("Option", ...)` the `Name` fallback arm
      // produces for `Option[T]`, so typecheck/lower need no change.
      TyNamedArgs("Option", [extract_type(ty, type_params, ctx)])
    Object(constr_id) =>
      match constr_id.id {
        @syntax.LongIdent::Ident(name~) => TyObject(name)
        _ =>
          raise FrontendError(
            "only named object types ('&T') are supported in the subset",
          )
      }
  }
}

///|
/// Substitute type parameters in `ty` using the parallel `names`/`values`
/// lists. Unbound variables are left unchanged.
fn subst_ty(ty : Ty, names : Array[String], values : Array[Ty]) -> Ty {
  match ty {
    TyVar(name) => {
      let mut index = 0
      for candidate in names {
        if candidate == name {
          return values[index]
        }
        index = index + 1
      }
      TyVar(name)
    }
    TyArray(elem) => TyArray(subst_ty(elem, names, values))
    TyFixedArray(elem) => TyFixedArray(subst_ty(elem, names, values))
    TyArrayView(elem) => TyArrayView(subst_ty(elem, names, values))
    TyMutArrayView(elem) => TyMutArrayView(subst_ty(elem, names, values))
    TyReadOnlyArray(elem) => TyReadOnlyArray(subst_ty(elem, names, values))
    TyUninitializedArray(elem) =>
      TyUninitializedArray(subst_ty(elem, names, values))
    TyBytesView => TyBytesView
    TyStringView => TyStringView
    TyV128 => TyV128
    TyMap(key, value) =>
      TyMap(subst_ty(key, names, values), subst_ty(value, names, values))
    TySet(elem) => TySet(subst_ty(elem, names, values))
    TyStruct(name) | TyEnum(name) | TyNamed(name) => {
      // A named type whose name is a bound type parameter is replaced
      // by its instantiation (named types are otherwise untouched).
      let mut index = 0
      for candidate in names {
        if candidate == name {
          return values[index]
        }
        index = index + 1
      }
      ty
    }
    TyNamedArgs(name, args) => {
      let substituted : Array[Ty] = []
      for arg in args {
        substituted.push(subst_ty(arg, names, values))
      }
      TyNamedArgs(name, substituted)
    }
    TyFn(params, ret, err_ty) => {
      let substituted : Array[Ty] = []
      for param in params {
        substituted.push(subst_ty(param, names, values))
      }
      TyFn(
        substituted,
        subst_ty(ret, names, values),
        match err_ty {
          Some(e) => Some(subst_ty(e, names, values))
          None => None
        },
      )
    }
    TyTuple(elems) => {
      let substituted : Array[Ty] = []
      for elem in elems {
        substituted.push(subst_ty(elem, names, values))
      }
      TyTuple(substituted)
    }
    TyIter(elem) => TyIter(subst_ty(elem, names, values))
    _ => ty
  }
}

///|
/// Collect the names and trait constraints declared by a
/// `fn [T, ...]` / `fn [T : Trait, ...]` quantifier list. `T : A + B`
/// pushes one `(T, trait)` pair per constraint (in source order), and
/// typecheck's `check_constraints` validates them independently. A
/// qualified `T : pkg::Trait` constraint resolves through the import
/// context to the mangled `pkg__Trait` name (like trait super-traits
/// and impl trait names); bare constraint names are left as written,
/// and `extract_impl` adds the package prefix for bare impl-level
/// names. Whether the trait is declared and whether a concrete
/// instantiation satisfies each constraint is checked at typecheck
/// time (generic call sites and impl bodies).
fn extract_quantifiers(
  quantifiers : @list.List[@syntax.TypeVarBinder],
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> (Array[String], Array[(String, String)]) raise FrontendError {
  let _ = loc
  let names : Array[String] = []
  let constraints : Array[(String, String)] = []
  for binder in quantifiers.to_array() {
    if names.contains(binder.name) {
      raise error_at(
        binder.name_loc,
        "duplicate type parameter '\{binder.name}'",
      )
    }
    for constraint in binder.constraints.to_array() {
      let trait_name = match constraint.trait_ {
        @syntax.Ident(name~) => name
        @syntax.Dot(pkg~, id~) =>
          resolve_qualified_name(ctx, pkg, id, constraint.loc)
      }
      constraints.push((binder.name, trait_name))
    }
    names.push(binder.name)
  }
  (names, constraints)
}

///|
/// Extract a parameter list, returning the `(name, type)` pairs
/// in declaration order and the parallel binding kinds. Used for
/// top-level functions; function literals keep the stricter
/// positional-only `extract_params` (labelled/optional closures
/// are not part of this round). Parameters must carry explicit
/// annotations and must not repeat a name; labelled (`name~`),
/// defaulted (`name~ : T = default`, parsed as `Optional`) and
/// question-optional (`name? : T`) spellings are accepted and
/// recorded in the kinds. A `QuestionOptional` parameter keeps
/// its declared inner type `T` here; the body-visible type is
/// `Option[T]`, computed from the kind at typecheck time. A
/// default expression is extracted with no parameters bound:
/// defaults in core builtin are literals, and a default
/// referencing an earlier parameter is rejected by the bound-name
/// check (the name is unbound at extraction).
fn extract_fun_params(
  parameters : @list.List[@syntax.Parameter],
  type_params : Array[String],
  what : String,
  ctx : ExtractCtx,
) -> (Array[(String, Ty)], Array[SubParamKind]) raise FrontendError {
  let params : Array[(String, Ty)] = []
  let kinds : Array[SubParamKind] = []
  let check_dup = fn(
    name : String,
    loc : @basic.Location,
  ) -> Unit raise FrontendError {
    if name == "_" {
      raise error_at(
        loc, "discarded parameter '_' is not supported in the subset",
      )
    }
    for pair in params {
      let (existing, _) = pair
      if existing == name {
        raise error_at(loc, "duplicate parameter '\{name}'")
      }
    }
  }
  for param in parameters.to_array() {
    match param {
      @syntax.Positional(binder~, ty~) => {
        let param_ty = match ty {
          Some(ty) => extract_type(ty, type_params, ctx)
          None =>
            raise error_at(
              binder.loc,
              "parameter '\{binder.name}' needs an explicit type annotation in the subset",
            )
        }
        check_dup(binder.name, binder.loc)
        params.push((binder.name, param_ty))
        kinds.push(Positional)
      }
      @syntax.Labelled(binder~, ty~) => {
        let param_ty = match ty {
          Some(ty) => extract_type(ty, type_params, ctx)
          None =>
            raise error_at(
              binder.loc,
              "labelled parameter '\{binder.name}' needs an explicit type annotation in the subset",
            )
        }
        check_dup(binder.name, binder.loc)
        params.push((binder.name, param_ty))
        kinds.push(Labelled)
      }
      @syntax.Optional(binder~, default~, ty~) => {
        let param_ty = match ty {
          Some(ty) => extract_type(ty, type_params, ctx)
          None =>
            raise error_at(
              binder.loc,
              "optional parameter '\{binder.name}' needs an explicit type annotation in the subset",
            )
        }
        check_dup(binder.name, binder.loc)
        params.push((binder.name, param_ty))
        kinds.push(Optional(extract_expr(default, ctx)))
      }
      @syntax.QuestionOptional(binder~, ty~) => {
        let param_ty = match ty {
          Some(ty) => extract_type(ty, type_params, ctx)
          None =>
            raise error_at(
              binder.loc,
              "optional parameter '\{binder.name}' needs an explicit type annotation in the subset",
            )
        }
        check_dup(binder.name, binder.loc)
        params.push((binder.name, param_ty))
        kinds.push(QuestionOptional)
      }
      @syntax.DiscardPositional(loc~, ..) =>
        raise error_at(
          loc, "discarded parameters are not supported in the subset",
        )
    }
  }
  let _ = what
  (params, kinds)
}

///|
/// Extract a parameter list. Used for function literals and impl
/// methods; parameters must not be discarded and must not repeat
/// a name. Labelled / optional parameters are accepted only when
/// `allow_labelled_optional` is set (impl methods of traits that
/// declare them, e.g. `BinaryReader::read_until`'s
/// `include_delimiter? : Bool`); a function literal's parameters
/// stay positional. An
/// unannotated parameter is kept with the `UNANNOTATED_PARAM`
/// placeholder type: impl methods resolve it against the trait
/// declaration in typecheck (`check_impl_with_name`), and
/// function literals resolve it against the expected function
/// type at the use site (`SClosure` in typecheck). Any
/// placeholder that survives is rejected there as an unresolved
/// type parameter. `what` distinguishes the two call sites in
/// diagnostics.
fn extract_params(
  parameters : @list.List[@syntax.Parameter],
  type_params : Array[String],
  what : String,
  ctx : ExtractCtx,
  allow_labelled_optional : Bool,
) -> Array[(String, Ty)] raise FrontendError {
  let params : Array[(String, Ty)] = []
  let mut discard_count = 0
  for param in parameters.to_array() {
    match param {
      @syntax.Positional(binder~, ty~) => {
        let param_ty = match ty {
          Some(ty) => extract_type(ty, type_params, ctx)
          None =>
            if what.starts_with("function literal") ||
              what.starts_with("impl method") {
              TyVar(UNANNOTATED_PARAM)
            } else {
              raise error_at(
                binder.loc,
                "parameter '\{binder.name}' needs an explicit type annotation in the subset",
              )
            }
        }
        // A discarded `_` parameter is accepted and bound under a
        // synthetic name: core spells impl methods over ignored
        // operands as `fn equal(_ : Unit, _ : Unit)` / `fn
        // compare(_, _)` and function literals as `(_, _) => ...`.
        // The body never refers to it, so any fresh name works;
        // the type still flows through the ordinary annotation /
        // trait-fill / expected-type path.
        let binder_name = if binder.name == "_" {
          discard_count = discard_count + 1
          "__discard_" + discard_count.to_string()
        } else {
          binder.name
        }
        for pair in params {
          let (existing, _) = pair
          if existing == binder_name {
            raise error_at(binder.loc, "duplicate parameter '\{binder_name}'")
          }
        }
        params.push((binder_name, param_ty))
      }
      // A discarded `_` parameter (the parser's `DiscardPositional`
      // form, e.g. `fn equal(_ : Unit, _ : Unit)`): bound under a
      // synthetic name; its type comes from the annotation or the
      // `UNANNOTATED_PARAM` placeholder, exactly like a named
      // parameter.
      @syntax.DiscardPositional(loc~, ty~) => {
        discard_count = discard_count + 1
        let param_ty = match ty {
          Some(ty) => extract_type(ty, type_params, ctx)
          None => TyVar(UNANNOTATED_PARAM)
        }
        params.push(("__discard_" + discard_count.to_string(), param_ty))
      }
      @syntax.Labelled(binder~, ty~) =>
        if allow_labelled_optional {
          // An unannotated labelled parameter keeps the
          // `UNANNOTATED_PARAM` placeholder, like a positional one:
          // impl methods resolve it against the trait declaration
          // in typecheck (`fill_unannotated_impl_params`).
          let param_ty = match ty {
            Some(ty) => extract_type(ty, type_params, ctx)
            None => TyVar(UNANNOTATED_PARAM)
          }
          for pair in params {
            let (existing, _) = pair
            if existing == binder.name {
              raise error_at(binder.loc, "duplicate parameter '\{binder.name}'")
            }
          }
          params.push((binder.name, param_ty))
        } else {
          raise error_at(
            binder.loc,
            "labelled parameters are not supported in the subset",
          )
        }
      @syntax.Optional(binder~, ty~) | @syntax.QuestionOptional(binder~, ty~) =>
        if allow_labelled_optional {
          // An unannotated optional parameter keeps the
          // `UNANNOTATED_PARAM` placeholder, like a positional one:
          // impl methods resolve it against the trait declaration
          // in typecheck (`fill_unannotated_impl_params`).
          let param_ty = match ty {
            Some(ty) => extract_type(ty, type_params, ctx)
            None => TyVar(UNANNOTATED_PARAM)
          }
          for pair in params {
            let (existing, _) = pair
            if existing == binder.name {
              raise error_at(binder.loc, "duplicate parameter '\{binder.name}'")
            }
          }
          params.push((binder.name, param_ty))
        } else {
          raise error_at(
            binder.loc,
            "optional parameters are not supported in the subset",
          )
        }
    }
  }
  let _ = what
  params
}

///|
/// Placeholder type variable for an unannotated parameter of an
/// impl method, resolved against the trait declaration's
/// corresponding parameter in `check_impl_with_name`. The name
/// cannot collide with a user type parameter: MoonBit type
/// parameters are plain identifiers, and a `$` is never part of
/// one. Any placeholder that survives to `check_one_func` (a
/// trait declaration the impl does not match, an arity mismatch)
/// is rejected as an unresolved type parameter.
pub const UNANNOTATED_PARAM : String = "$unannotated_param"

///|
/// Extract a `Constant` as a `SubExpr` literal (the key of a
/// `{ k: e }` map literal). Mirrors the `Constant` arm of
/// `extract_expr`; regex / `BigInt` constants have no `SubExpr`
/// form in the subset.
fn extract_constant_expr(c : @syntax.Constant, loc : @basic.Location) -> SubExpr raise FrontendError {
  match c {
    Int(text) =>
      parse_plain_int_literal(text) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
    Int64(text) => {
      let value = parse_int64_literal(text) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SInt64Lit(value)
    }
    UInt(text) => {
      let value = parse_uint_literal(text) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SUIntLit(value)
    }
    UInt64(text) => {
      let value = parse_uint64_literal(text) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SUInt64Lit(value)
    }
    Float(text) => {
      let value = parse_float_literal(text) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SFloatLit(value)
    }
    Double(text) => {
      let value = parse_double_literal(text) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SDoubleLit(value)
    }
    Bool(value) => SBoolLit(value)
    String(text) => SStringLit(decode_string_literal(text, loc))
    Byte(text) => {
      let value = decode_byte_literal(text, loc) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SByteLit(value)
    }
    Char(text) => {
      let value = decode_char_literal(text, loc) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SCharLit(value)
    }
    Bytes(text) => {
      let bytes = decode_bytes_literal(text, loc) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SBytesLit(bytes)
    }
    BigInt(text) => parse_plain_int_literal(text) catch {
      FrontendError(message) => raise error_at(loc, message)
    }
    _ =>
      raise error_at(
        loc, "only integer, byte, bytes, char, boolean and string literal keys are supported in the subset",
      )
  }
}

fn extract_pattern_constant(
  c : @syntax.Constant,
  loc : @basic.Location,
) -> SubPattern raise FrontendError {
  match c {
    Int(text) => {
      let parsed = parse_plain_int_literal(text) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      match parsed {
        SIntLit(value) => SPIntLit(value)
        _ =>
          raise error_at(
            loc,
            "integer literal pattern '\{text}' is outside the Int range",
          )
      }
    }
    Int64(text) => {
      let value = parse_int64_literal(text) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SPInt64Lit(value)
    }
    UInt(text) => {
      let value = parse_uint_literal(text) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SPUIntLit(value)
    }
    UInt64(text) => {
      let value = parse_uint64_literal(text) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SPUInt64Lit(value)
    }
    Byte(text) => {
      let value = decode_byte_literal(text, loc) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SPByteLit(value)
    }
    Char(text) => {
      let value = decode_char_literal(text, loc) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SPCharLit(value)
    }
    Bool(value) => SPBoolLit(value)
    String(text) => SPStringLit(decode_string_literal(text, loc))
    Float(text) => {
      let value = parse_float_literal(text) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SPFloatLit(value)
    }
    Double(text) => {
      let value = parse_double_literal(text) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SPDoubleLit(value)
    }
    Bytes(text) => {
      let bytes = decode_bytes_literal(text, loc) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      SPBytesLit(bytes)
    }
    BigInt(text) => {
      let parsed = parse_plain_int_literal(text) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      match parsed {
        SIntLit(value) => SPIntLit(value)
        _ =>
          raise error_at(
            loc,
            "integer literal pattern '\{text}' is outside the Int range",
          )
      }
    }
    _ =>
      raise error_at(
        loc, "only integer, byte, bytes, char, float, double, boolean and string literal patterns are supported",
      )
  }
}

///|
/// Extract one array-pattern item. A literal spread (`"ab"..`,
/// `b"ab"..`) expands to the string's code units / the bytes' byte
/// values as consecutive literal patterns, exactly like the
/// equivalent sequence of literal patterns; a constant spread
/// (`C(..)`, a named constant's value) is not materializable and
/// stays rejected. Returns the list of patterns the item expands
/// to so multi-unit spreads append every unit in order.
fn extract_array_pattern_items(
  item : @syntax.ArrayPattern,
  ctx : ExtractCtx,
) -> Array[SubPattern] raise FrontendError {
  match item {
    Pattern(pat) => [extract_pattern(pat, ctx)]
    StringSpread(str~, loc~) => {
      let units = decode_string_literal(str, loc)
      if units.length() == 0 {
        raise error_at(loc, "empty string spread in array pattern")
      }
      let out : Array[SubPattern] = []
      for unit in units {
        out.push(SPCharLit(unit))
      }
      out
    }
    BytesSpread(bytes~, loc~) => {
      let values = decode_bytes_literal(bytes, loc)
      if values.length() == 0 {
        raise error_at(loc, "empty bytes spread in array pattern")
      }
      let out : Array[SubPattern] = []
      for value in values {
        out.push(SPByteLit(value))
      }
      out
    }
    ConstSpread(binder~, ..) =>
      raise error_at(
        binder.loc,
        "constant spread elements in array patterns are not supported in the subset",
      )
  }
}

///|
fn extract_pattern(
  pattern : @syntax.Pattern,
  ctx : ExtractCtx,
) -> SubPattern raise FrontendError {
  match pattern {
    Constant(c~, loc~) => extract_pattern_constant(c, loc)
    Any(loc~) => {
      let _ = loc
      SPWild
    }
    Var(binder) => SPBind(binder.name)
    // `pattern @ name` (`Pattern::Alias`): the inner pattern
    // matches as usual and `name` binds the whole scrutinee.
    Alias(pat~, alias_~, ..) => SPAlias(extract_pattern(pat, ctx), alias_.name)
    Array(pats~, loc~) =>
      match pats {
        Closed(items) => {
          let extracted : Array[SubPattern] = []
          for item in items.to_array() {
            for pat in extract_array_pattern_items(item, ctx) {
              extracted.push(pat)
            }
          }
          SPArray(extracted, [], None)
        }
        Open(prefix, suffix, binder) => {
          let head : Array[SubPattern] = []
          for item in prefix.to_array() {
            for pat in extract_array_pattern_items(item, ctx) {
              head.push(pat)
            }
          }
          let tail : Array[SubPattern] = []
          for item in suffix.to_array() {
            for pat in extract_array_pattern_items(item, ctx) {
              tail.push(pat)
            }
          }
          let rest_name = match binder {
            Binder(b) => Some(b.name)
            BinderAs(b) => Some(b.name)
            Underscore | NoBinder => None
          }
          SPArray(head, tail, rest_name)
        }
      }
    Constraint(loc~, ..) =>
      raise error_at(loc, "typed patterns are not supported in the subset")
    Constr(constr~, args~, is_open~, loc~) => {
      // An open pattern (`Variant(..)`) binds only the leading
      // arguments and ignores the rest (e.g. `guard json is
      // Number(n, ..) && ...` in core `json/from_json.mbt`): it
      // extracts to an ordinary `SPConstr` carrying just the
      // leading argument patterns, which `resolve_variant_pattern_args`
      // / `order_lowered_pattern_args` already accept (unfilled
      // slots are skipped). Degrading it to `SPWild` loses the
      // variant test and the bindings, and trips the
      // catch-all-must-be-last rule when it heads a `&&` desugar.
      let _ = is_open
      // A qualified constructor pattern names its enum through
      // `extra_info`: `TypeName(@alias.Enum)` (local variant
      // spelling) or `TypeNameWithConstrPackage(type_name, pkg)`
      // (`@alias.Enum::Variant` / `@alias.Enum::@pkg.Variant`).
      // The variant is resolved by the enum it qualifies: a
      // qualified type spelling (`@alias.Enum::Variant`, or a bare
      // `Enum::Variant` after `using @alias { type Enum }`) picks
      // the namespace of the resolved type name; `@pkg.Variant`
      // names the package directly. A bare `Variant` keeps the
      // spelling it was written with (a `using @pkg { Variant }`
      // binding is rewritten to the mangled name later, once the
      // imported surface is known; an unbound bare name resolves
      // against the local namespace at typecheck).
      let name = match constr.extra_info {
        TypeName(type_name) => {
          let resolved = resolve_type_name(type_name.name, ctx, type_name.loc)
          variant_name_for_type(resolved, constr.name.name)
        }
        TypeNameWithConstrPackage(type_name~, pkg~) => {
          let resolved = resolve_type_name(type_name.name, ctx, type_name.loc)
          let _ = pkg
          variant_name_for_type(resolved, constr.name.name)
        }
        Package(pkg) =>
          resolve_qualified_variant(ctx, pkg, constr.name.name, loc)
        // A bare variant pattern: inside an imported package it is
        // the package's own variant, prefixed like the declaration;
        // in the importing package it keeps its spelling for the
        // surface-aware `using` rewrite.
        _ => prefix_variant_name(constr.name.name, ctx)
      }
      let arg_pats : Array[SubPattern] = []
      let labelled_pats : Array[(String, SubPattern, Bool)] = []
      match args {
        Some(arg_list) =>
          for arg in arg_list.to_array() {
            let pat = extract_pattern(arg.pat, ctx)
            match arg.kind {
              Positional => arg_pats.push(pat)
              Labelled(label) =>
                labelled_pats.push((label.name, pat, false))
              LabelledPun(label) =>
                labelled_pats.push((label.name, pat, false))
              LabelledOption(label~) =>
                labelled_pats.push((label.name, pat, true))
              LabelledOptionPun(label~) =>
                labelled_pats.push((label.name, pat, true))
            }
          }
        None => ()
      }
      // A `#valtype` tuple struct destructuring (`let Umul128(lo,
      // hi) = ...`) degrades to the plain tuple pattern of the same
      // arity; the declaration was registered in `ctx.valtype_tuples`.
      if ctx.valtype_tuples.contains(name) {
        let arity = ctx.valtype_tuples.get(name).unwrap().length()
        if arg_pats.length() != arity {
          raise error_at(
            loc,
            "'\{constr.name.name}' pattern expects \{arity} field(s) in the subset, got \{arg_pats.length()}",
          )
        }
        SPTuple(arg_pats)
      } else {
        SPConstr(name, arg_pats, labelled_pats)
      }
    }
    ConstrAny(type_name~, loc~) => {
      // `T::_`: any variant of `T`. A wildcard satisfies
      // exhaustiveness downstream, exactly like an open pattern.
      let _ = resolve_type_name(type_name.name, ctx, type_name.loc)
      SPWild
    }
    ConstrUnknown(type_name~, loc~) => {
      // `T::..`: any (current or future) variant of `T`.
      let _ = resolve_type_name(type_name.name, ctx, type_name.loc)
      SPWild
    }
    Or(pat1~, pat2~, loc~) => {
      let _ = loc
      let branches = [extract_pattern(pat1, ctx)]
      collect_or_branches(pat2, ctx, branches)
      SPOr(branches)
    }
    Tuple(pats~, loc~) => {
      let extracted : Array[SubPattern] = []
      for pat in pats.to_array() {
        extracted.push(extract_pattern(pat, ctx))
      }
      if extracted.length() < 2 {
        raise error_at(
          loc,
          "tuple patterns need at least two elements in the subset, got \{extracted.length()}",
        )
      }
      SPTuple(extracted)
    }
    Record(fields~, is_closed~, loc~) => {
      let entries : Array[(String, SubPattern)] = []
      for field in fields.to_array() {
        let sub = if field.is_pun {
          SPBind(field.label.name)
        } else {
          extract_pattern(field.pattern, ctx)
        }
        entries.push((field.label.name, sub))
      }
      SPRecord(entries, is_closed)
    }
    Map(elems~, is_closed~, loc~) => {
      let entries : Array[(SubPattern, SubPattern, Bool)] = []
      for elem in elems.to_array() {
        entries.push((
          extract_pattern_constant(elem.key, elem.key_loc),
          extract_pattern(elem.pat, ctx),
          elem.match_absent,
        ))
      }
      SPMap(entries, is_closed)
    }
    Range(lhs~, rhs~, kind~, loc~) => {
      // Normalise to (lower, upper, inclusive_hi). The parser gives
      // `a..=b` / `a..<b` as (a, b) with Inclusive / Exclusive, and
      // the reverse spellings `b>=..a` / `b>..a` as (b, a) with
      // InclusiveReverse / ExclusiveReverse; core's range patterns
      // are undirected intervals, so both forms denote the same set.
      let (lo_pat, hi_pat, inclusive_hi) = match kind {
        Inclusive =>
          (extract_pattern(lhs, ctx), extract_pattern(rhs, ctx), true)
        InclusiveMissingEqual =>
          // Legacy spelling only reachable through the untyped-CST
          // lowering (the handrolled parser never emits it); fmt
          // prints it as `..<=`, i.e. inclusive on both ends.
          (extract_pattern(lhs, ctx), extract_pattern(rhs, ctx), true)
        Exclusive =>
          (extract_pattern(lhs, ctx), extract_pattern(rhs, ctx), false)
        InclusiveReverse =>
          (extract_pattern(rhs, ctx), extract_pattern(lhs, ctx), true)
        ExclusiveReverse =>
          (extract_pattern(rhs, ctx), extract_pattern(lhs, ctx), false)
      }
      SPRanged(lo_pat, hi_pat, inclusive_hi)
    }
    With(loc~, ..) =>
      // `with` bindings are only handled by the `extract_case`
      // `Or`-branch split (see `extract_with_branch_case`), which
      // extracts the inner pattern directly. Any other position
      // (nested in a tuple/constructor/array pattern, or a bare
      // `with` case) has no sibling branch to supply the name, so
      // it is rejected rather than silently dropping the binding.
      raise error_at(
        loc, "pattern-with clauses are only supported as or-pattern branches in the subset",
      )
    SpecialConstr(binder~, args~, loc~) => {
      // Integer-literal pattern constructors (`u16le(x)`,
      // `u16be(x)`, `u32le(x)`, `u32be(x)`): core's `#pattern`
      // macros for little-/big-endian byte decoding. Each takes
      // exactly one positional inner pattern and matches a
      // two- (resp. four-) byte window (the element-pair form
      // `SPEndianPair`).
      let (little, width) = match binder.name {
        "u16le" => (true, 2)
        "u16be" => (false, 2)
        "u32le" => (true, 4)
        "u32be" => (false, 4)
        _ =>
          raise error_at(
            loc,
            "constructor patterns are not supported in the subset",
          )
      }
      {
        let arg_list = args.to_array()
        let kind_ok = match arg_list[0].kind {
          Positional => true
          _ => false
        }
        if arg_list.length() != 1 || !kind_ok {
          raise error_at(
            loc,
            "'\{binder.name}' pattern takes exactly one positional argument in the subset",
          )
        }
        SPEndianPair(little, width, extract_pattern(arg_list[0].pat, ctx))
      }
    }
  }
}

///|
/// Flatten a right-associative parser `Or` chain into `branches`,
/// extracting each leaf pattern in source order. A non-`Or` pattern
/// terminates the chain with itself.
fn collect_or_branches(
  pattern : @syntax.Pattern,
  ctx : ExtractCtx,
  branches : Array[SubPattern],
) -> Unit raise FrontendError {
  match pattern {
    Or(pat1~, pat2~, ..) => {
      branches.push(extract_pattern(pat1, ctx))
      collect_or_branches(pat2, ctx, branches)
    }
    _ => branches.push(extract_pattern(pattern, ctx))
  }
}

///|

///|
/// Names bound by a parser pattern, in source order. Used to
/// maintain `ExtractCtx.bound_names` while extracting a `let`
/// pattern or a `match` case body, so a bare constant reference
/// shadowed by a pattern binder is not rewritten.

///|
/// Append `more` onto `names` in place.
fn push_all_names(names : Array[String], more : Array[String]) -> Unit {
  for name in more {
    names.push(name)
  }
}

///|
fn pattern_bound_names(pattern : @syntax.Pattern) -> Array[String] {
  match pattern {
    Var(binder) => [binder.name]
    Array(pats~, ..) =>
      match pats {
        Closed(items) => {
          let names : Array[String] = []
          for item in items.to_array() {
            match item {
              Pattern(pat) => push_all_names(names, pattern_bound_names(pat))
              _ => ()
            }
          }
          names
        }
        Open(prefix, suffix, binder) => {
          let names : Array[String] = []
          for item in prefix.to_array() {
            match item {
              Pattern(pat) => push_all_names(names, pattern_bound_names(pat))
              _ => ()
            }
          }
          for item in suffix.to_array() {
            match item {
              Pattern(pat) => push_all_names(names, pattern_bound_names(pat))
              _ => ()
            }
          }
          match binder {
            Binder(b) => names.push(b.name)
            BinderAs(b) => names.push(b.name)
            _ => ()
          }
          names
        }
      }
    Constr(args~, ..) => {
      let names : Array[String] = []
      match args {
        Some(arg_list) =>
          for arg in arg_list.to_array() {
            push_all_names(names, pattern_bound_names(arg.pat))
          }
        None => ()
      }
      names
    }
    SpecialConstr(binder~, args~, ..) => {
      let _ = binder
      let names : Array[String] = []
      for arg in args.to_array() {
        push_all_names(names, pattern_bound_names(arg.pat))
      }
      names
    }
    Or(pat1~, pat2~, ..) =>
      pattern_bound_names(pat1) + pattern_bound_names(pat2)
    Tuple(pats~, ..) => {
      let names : Array[String] = []
      for pat in pats.to_array() {
        push_all_names(names, pattern_bound_names(pat))
      }
      names
    }
    _ => []
  }
}

///|
/// Desugar an interpolated string `"\{expr}..."` into left-nested
/// `SBin("+", ...)` concatenation: literal elements become
/// `SStringLit` (decoded with the same `decode_string_literal`
/// escape handling as plain string literals) and expression
/// elements become `SToString(extract_expr(...))`, so the result
/// uses exactly the existing `Show` approximation and `+`
/// concatenation. A lone literal (or empty) interpolation stays a
/// plain `SStringLit`. `Source` elements (source-position
/// markers) are not string content and are rejected, as are
/// empty interpolations with no elements.

///|
/// Extract the expression text of one `\{...}` interpolation hole.
/// The lexer leaves holes as `InterpElem::Source` (raw source text)
/// — the handrolled parser never turns them into `Expr` — so the
/// hole is parsed on its own, wrapped in a probe function body,
/// and extracted through the ordinary `extract_expr` path. That
/// keeps interpolation holes at full expression power (calls,
/// operators, nested interpolations) with no special-casing.
fn extract_interp_source(
  source : String,
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> SubExpr raise FrontendError {
  let probe = "fn __interp_probe() -> Unit { " + source + " }"
  let impls = parse_impls(probe) catch {
    FrontendError(message) =>
      raise error_at(
        loc,
        "interpolated string expression '\{source}' is not valid in the subset: \{message}",
      )
  }
  for impl_ in impls {
    match impl_ {
      @syntax.TopFuncDef(decl_body~, ..) =>
        match decl_body {
          @syntax.DeclBody(expr~) => return extract_expr(expr, ctx)
          _ => ()
        }
      _ => ()
    }
  }
  raise error_at(
    loc,
    "interpolated string expression '\{source}' is not valid in the subset",
  )
}

///|
fn extract_interp(
  elems : @list.List[@syntax.InterpElem],
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> SubExpr raise FrontendError {
  let mut result : SubExpr? = None
  for elem in elems.to_array() {
    let part = match elem {
      @syntax.Literal(repr~, loc~) =>
        SStringLit(decode_string_literal(repr, loc))
      @syntax.Expr(expr~, ..) => SToString(extract_expr(expr, ctx))
      // `Source` carries the raw text of one `\{...}` hole; parse
      // and extract it (see `extract_interp_source`).
      @syntax.Source({ source, loc: hole_loc, }) =>
        SToString(extract_interp_source(source, hole_loc, ctx))
    }
    result = match result {
      Some(acc) => Some(SBin("+", acc, part))
      None => Some(part)
    }
  }
  match result {
    Some(expr) => expr
    None => raise error_at(loc, "empty interpolated string in the subset")
  }
}

///|
/// Extract the `radix~` argument of a `.to_string(...)` call:
/// `None` for a no-argument call, `Some(radix)` for exactly one
/// labelled `radix~` argument. Positional, optional and
/// differently-labelled arguments are rejected (core's
/// `Int::to_string(radix~ : Int32 = 10)` takes only the labelled
/// form; an omitted argument means the decimal default).
fn extract_to_string_radix(
  args : @list.List[@syntax.Argument],
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> SubExpr? raise FrontendError {
  if args.length() == 0 {
    None
  } else if args.length() != 1 {
    raise error_at(
      loc, "'.to_string()' takes at most one labelled 'radix~' argument in the subset",
    )
  } else {
    match args.to_array()[0].kind {
      Labelled(label) | LabelledPun(label) =>
        if label.name != "radix" {
          raise error_at(
            loc, "'.to_string()' argument must be labelled 'radix~' in the subset",
          )
        } else {
          Some(extract_expr(args.to_array()[0].value, ctx))
        }
      _ =>
        raise error_at(
          loc, "'.to_string()' argument must be labelled 'radix~' in the subset",
        )
    }
  }
}

///|
/// Desugar `lhs |> rhs` by synthesizing the equivalent parser AST
/// and running it through the ordinary `extract_expr` paths, so a
/// piped call inherits every `Apply`/`DotApply` special case
/// (builtin spellings, enum constructors, `Type::method` forms,
/// labelled/optional arguments, `using`/qualified name resolution)
/// exactly as the direct spelling would. The parser accepts only
/// `f`, `f(args)`, `_.method(args)`, `Constructor` and
/// `Constructor(args)` on the right (the `Hole` is the piped
/// value's placeholder); chains are left-nested `Pipe`s, so the
/// recursion desugars them innermost first. `x |> f(a, b)` becomes
/// `f(x, a, b)` and `x |> f` becomes `f(x)`; `x |> _.m(a)` becomes
/// `x.m(a)`.
fn extract_pipe(
  lhs : @syntax.Expr,
  rhs : @syntax.Expr,
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> SubExpr raise FrontendError {
  match rhs {
    Ident(..) | Constr(..) | Method(..) =>
      extract_expr(
        @syntax.Apply(
          func=rhs,
          args=@list.cons({ value: lhs, kind: Positional, }, @list.List([])),
          loc~,
        ),
        ctx,
      )
    Apply(func~, args~, ..) =>
      extract_expr(
        @syntax.Apply(
          func~,
          args=@list.cons({ value: lhs, kind: Positional, }, args),
          loc~,
        ),
        ctx,
      )
    DotApply(self~, method_name~, args~, return_self~, ..) =>
      match self {
        Hole(..) => {
          if return_self {
            raise error_at(
              loc, "return-self method calls are not supported in the subset",
            )
          }
          extract_expr(
            @syntax.DotApply(
              self=lhs,
              method_name~,
              args~,
              return_self=false,
              loc~,
            ),
            ctx,
          )
        }
        _ =>
          raise error_at(
            loc, "pipeline method target must be '_.method(...)' in the subset",
          )
      }
    _ =>
      raise error_at(
        loc, "pipeline right-hand side must be a function, a call or '_.method(...)' in the subset",
      )
  }
}

///|
/// Whether a callee identifier names the `Iter` constructor
/// (bare `Iter` or a `Constr` spelling of it).
fn is_iter_constructor_name(id : @syntax.Var) -> Bool {
  match id.name {
    Ident(name~) => name == "Iter"
    _ => false
  }
}

///|
/// Whether a `Constr` callee names the `Iter` constructor.
fn is_iter_constr_name(c : @syntax.Constructor) -> Bool {
  c.name.name == "Iter"
}

///|
/// Desugar `lhs < | rhs` (the reverse pipe). Two forms:
///
/// - `Iter(size_hint=...) < | next` (core `Iter::Iter(f, size_hint?)`):
///   the left-hand side is the `Iter` constructor call and the
///   right-hand side is its first positional argument — the
///   opposite direction from `|>`, which prepends the left side as
///   an argument. `size_hint` is the only accepted argument
///   (labelled, at most one). The desugared `SIterConstr` is
///   checked by typecheck as a cursor root whose next-closure
///   returns `Option[T]`.
/// - General continuation form (#490): `expr < | fn(x) => ...`
///   desugars to `fn(expr)` — the right-hand side is a function
///   literal (or a function-valued expression) applied to the
///   left-hand side. This is the `%async.suspend` /
///   `%async.run` shape (`async_suspend() < | cont => { ... }`).
///   A non-function right-hand side keeps the rejection.
fn extract_rev_pipe(
  lhs : @syntax.Expr,
  rhs : @syntax.Expr,
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> SubExpr raise FrontendError {
  match lhs {
    Apply(func~, args~, ..) =>
      match func {
        // The `Iter(...) < | next` shape is recognized by the
        // callee name, not the rhs shape: its rhs is always a
        // function literal, same as the general continuation
        // form (#490). Only the `Iter` constructor desugars to
        // `SIterConstr`; every other call goes general.
        Ident(id~, ..) if is_iter_constructor_name(id) =>
          match args.to_array() {
            [] => SIterConstr(None, extract_expr(rhs, ctx))
            [arg] =>
              match arg.kind {
                Labelled(label, ..) if label.name == "size_hint" =>
                  SIterConstr(
                    Some(extract_expr(arg.value, ctx)),
                    extract_expr(rhs, ctx),
                  )
                Labelled(label, ..) =>
                  raise error_at(
                    loc,
                    "reverse pipe 'Iter(...)' accepts only a 'size_hint~' argument in the subset, found '\{label.name}~'",
                  )
                _ =>
                  raise error_at(
                    loc, "reverse pipe 'Iter(...)' accepts only a 'size_hint~' argument in the subset",
                  )
              }
            _ =>
              raise error_at(
                loc, "reverse pipe 'Iter(...)' accepts at most one 'size_hint~' argument in the subset",
              )
          }
        Constr(constr~, ..) if is_iter_constr_name(constr) =>
          match args.to_array() {
            [] => SIterConstr(None, extract_expr(rhs, ctx))
            [arg] =>
              match arg.kind {
                Labelled(label, ..) if label.name == "size_hint" =>
                  SIterConstr(
                    Some(extract_expr(arg.value, ctx)),
                    extract_expr(rhs, ctx),
                  )
                Labelled(label, ..) =>
                  raise error_at(
                    loc,
                    "reverse pipe 'Iter(...)' accepts only a 'size_hint~' argument in the subset, found '\{label.name}~'",
                  )
                _ =>
                  raise error_at(
                    loc, "reverse pipe 'Iter(...)' accepts only a 'size_hint~' argument in the subset",
                  )
              }
            _ =>
              raise error_at(
                loc, "reverse pipe 'Iter(...)' accepts at most one 'size_hint~' argument in the subset",
              )
          }
        _ => extract_rev_pipe_general(lhs, rhs, loc, ctx)
      }
    _ => extract_rev_pipe_general(lhs, rhs, loc, ctx)
  }
}

///|
/// General continuation reverse pipe: `call(...) < | fn(x) => body`
/// desugars to `call(..., fn(x) => body)` — the right-hand side
/// is appended as the last positional argument of the left-hand
/// call (the `%async.suspend` / `%async.run` shape:
/// `async_suspend() < | cont => { ... }`). Synthesizing the
/// `Apply` and re-extracting it lets the continuation inherit
/// every `Apply` special case. Only a function literal on the
/// right and a call on the left are accepted.
fn extract_rev_pipe_general(
  lhs : @syntax.Expr,
  rhs : @syntax.Expr,
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> SubExpr raise FrontendError {
  match rhs {
    Function(..) =>
      match lhs {
        Apply(func~, args~, ..) => {
          let all_args = args.to_array()
          all_args.push({ value: rhs, kind: Positional, })
          extract_expr(
            @syntax.Apply(func~, args=@list.List::from_array(all_args), loc~),
            ctx,
          )
        }
        _ =>
          raise error_at(
            loc, "reverse pipe left-hand side must be a call in the subset",
          )
      }
    _ =>
      raise error_at(
        loc, "reverse pipe right-hand side must be a function literal in the subset",
      )
  }
}

///|

///|
/// Extract one match case, expanding a top-level `Or` whose
/// branches carry `with` clauses into one case per branch. A
/// `with` binding becomes an `SLet` around the case body, so the
/// name is bound to the `with` expression exactly when that
/// branch matches (the other branches bind it from their own
/// pattern). A `With` without an enclosing `Or` (or an `Or`
/// branch that is not a `With`) is rejected: the `with` default
/// would have no sibling branch to supply the name.
fn extract_case(
  case_ : @syntax.Case,
  ctx : ExtractCtx,
) -> Array[SubMatchCase] raise FrontendError {
  match case_.pattern {
    @syntax.Or(pat1~, pat2~, loc~) => {
      let branches : Array[@syntax.Pattern] = [pat1]
      collect_or_patterns(pat2, branches)
      let mut has_with = false
      for branch in branches {
        match branch {
          @syntax.With(..) => has_with = true
          _ => ()
        }
      }
      if !has_with {
        [extract_single_case(case_, ctx)]
      } else {
        let cases : Array[SubMatchCase] = []
        for branch in branches {
          cases.push(extract_with_branch_case(case_, branch, loc, ctx))
        }
        cases
      }
    }
    @syntax.With(loc~, ..) =>
      raise error_at(
        loc, "pattern-with clauses are only supported inside an or-pattern in the subset",
      )
    _ => [extract_single_case(case_, ctx)]
  }
}

///|
/// Flatten a right-associative parser `Or` chain into `branches`,
/// in source order.
fn collect_or_patterns(
  pattern : @syntax.Pattern,
  branches : Array[@syntax.Pattern],
) -> Unit {
  match pattern {
    @syntax.Or(pat1~, pat2~, ..) => {
      branches.push(pat1)
      collect_or_patterns(pat2, branches)
    }
    _ => branches.push(pattern)
  }
}

///|
/// Extract one `Or` branch of a `with`-carrying case. A plain
/// branch keeps its own bindings; a `With` branch extracts its
/// inner pattern and wraps the case body in `SLet` bindings for
/// each `with` entry (in source order), so the bound name is
/// visible to the body and the guard exactly when this branch
/// matches.
fn extract_with_branch_case(
  case_ : @syntax.Case,
  branch : @syntax.Pattern,
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> SubMatchCase raise FrontendError {
  let (pattern, with_bindings) = match branch {
    @syntax.With(pat~, bindings~, ..) => {
      let extracted : Array[(String, SubExpr)] = []
      for (binder, expr) in bindings.to_array() {
        extracted.push((binder.name, extract_expr(expr, ctx)))
      }
      (extract_pattern(pat, ctx), extracted)
    }
    _ => (extract_pattern(branch, ctx), [])
  }
  let bound = pattern_bound_names(branch)
  for name in bound {
    ctx.bound_names.push(name)
  }
  let guard_ = match case_.guard_ {
    Some(guard_expr) => Some(extract_expr(guard_expr, ctx))
    None => None
  }
  let mut body = extract_expr(case_.body, ctx)
  // Wrap innermost-first so the first `with` entry is the outermost
  // binding, matching source order.
  let mut i = with_bindings.length()
  while i > 0 {
    i = i - 1
    let (name, value) = with_bindings[i]
    body = SLet(name, None, value, body)
  }
  let mut j = 0
  while j < bound.length() {
    let _ = ctx.bound_names.pop()
    j = j + 1
  }
  { pattern, guard_, body, }
}

///|
/// Extract a case whose pattern is not an `Or` with `with`
/// clauses: extract the pattern, bind its names while extracting
/// the guard and body, then restore the bound-name stack.
fn extract_single_case(
  case_ : @syntax.Case,
  ctx : ExtractCtx,
) -> SubMatchCase raise FrontendError {
  let pattern = extract_pattern(case_.pattern, ctx)
  let bound = pattern_bound_names(case_.pattern)
  for name in bound {
    ctx.bound_names.push(name)
  }
  let guard_ = match case_.guard_ {
    Some(guard_expr) => Some(extract_expr(guard_expr, ctx))
    None => None
  }
  let body = extract_expr(case_.body, ctx)
  let mut i = 0
  while i < bound.length() {
    let _ = ctx.bound_names.pop()
    i = i + 1
  }
  { pattern, guard_, body, }
}

///|
/// Extract a call's arguments, splitting positional arguments
/// from labelled / optional ones. `labelled` holds
/// `(label, value, is_question_form)` triples in source order:
/// `Labelled` / `LabelledPun` (`name=v` / `name~`) give
/// `is_question_form = false`, `LabelledOption` /
/// `LabelledOptionPun` (`name?=v` / `name?`) give `true` — the
/// parser fills a pun's value with an `Ident` of the label, so
/// `name~` / `name?` arrive as ordinary `Ident` expressions
/// here. Callers for the fixed-shape builtin forms keep
/// rejecting the labelled list; only the generic call paths
/// (`Apply`, `DotApply` fallthrough) route it into
/// `SLabelledCall` for signature resolution at typecheck time.
fn extract_call_args(
  args : @list.List[@syntax.Argument],
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> (Array[SubExpr], Array[(String, SubExpr, Bool)]) raise FrontendError {
  let positional : Array[SubExpr] = []
  let labelled : Array[(String, SubExpr, Bool)] = []
  for arg in args.to_array() {
    match arg.kind {
      Positional => positional.push(extract_expr(arg.value, ctx))
      Labelled(label) =>
        labelled.push((label.name, extract_expr(arg.value, ctx), false))
      LabelledPun(label) =>
        labelled.push((label.name, extract_expr(arg.value, ctx), false))
      LabelledOption(label~) =>
        labelled.push((label.name, extract_expr(arg.value, ctx), true))
      LabelledOptionPun(label~) =>
        labelled.push((label.name, extract_expr(arg.value, ctx), true))
    }
  }
  let _ = loc
  (positional, labelled)
}

///|
/// Reject a non-empty labelled list at a call site whose
/// builtin form only takes positional arguments.
fn reject_labelled(
  labelled : Array[(String, SubExpr, Bool)],
  loc : @basic.Location,
) -> Unit raise FrontendError {
  if labelled.length() != 0 {
    raise error_at(
      loc, "labelled/optional arguments are not supported in the subset",
    )
  }
}

///|
/// The fixed message for a synthesized `guard!` abort. `guard!`
/// carries no user-supplied message in the parser AST, so the
/// desugared `%abort` call uses this literal; it is the code-unit
/// sequence of `"guard! failed"`, matching `decode_string_literal`
/// output for that literal.
fn guard_bang_message() -> Array[Int32] {
  [103, 117, 97, 114, 100, 33, 32, 102, 97, 105, 108, 101, 100]
}

///|
/// Regex subset AST for `expr =~ re"..."` (`RegexMatch`): the
/// parser keeps each `re"..."` literal as raw source text, so the
/// subset parses it here. Only anchored full-string matches are
/// supported (`^...$`); the constructs are literals, character
/// classes, `.`, escapes (including `\d \s \w` and negations),
/// groups, alternation and greedy quantifiers (`* + ? {n,m}`).
/// Anything else (unanchored patterns, lookarounds, backreferences,
/// named captures) is rejected by name at extraction.
priv enum ReNode {
  REEmpty
  /// A single code unit.
  RChar(Int32)
  /// A character class: inclusive ranges, `negated` inverts.
  RClass(Array[(Int32, Int32)], Bool)
  /// `.` (any code unit except newline).
  RAny
  RConcat(Array[ReNode])
  RAlt(Array[ReNode])
  RStar(ReNode)
  RPlus(ReNode)
  RQuest(ReNode)
  /// `{min, max}`; `max` is `None` for unbounded.
  RRepeat(ReNode, Int32, Int32?)
}

priv struct ReParser {
  chars : Array[Int32]
  pos : Ref[Int32]
}

fn re_peek(p : ReParser) -> Int32? {
  if p.pos.val < p.chars.length() {
    Some(p.chars[p.pos.val])
  } else {
    None
  }
}

fn re_bump(p : ReParser) -> Int32? {
  let c = re_peek(p)
  match c {
    Some(_) => p.pos.val = p.pos.val + 1
    None => ()
  }
  c
}

fn re_err(loc : @basic.Location, msg : String) -> FrontendError {
  error_at(loc, "regex pattern is not supported in the subset: " + msg)
}

fn re_parse_escape(p : ReParser, loc : @basic.Location) -> Int32 raise FrontendError {
  // The backslash has already been consumed.
  match re_bump(p) {
    None => raise re_err(loc, "dangling '\\' at end of pattern")
    Some(c) =>
      match c {
        110 => 10 // n
        114 => 13 // r
        116 => 9 // t
        _ => c // any other escaped character stands for itself
      }
  }
}

fn re_class_escape(
  p : ReParser,
  loc : @basic.Location,
  ranges : Array[(Int32, Int32)],
) -> Unit raise FrontendError {
  // Backslash already consumed; appends class ranges for `\d \D
  // \s \S \w \W` or a single escaped code unit.
  match re_bump(p) {
    None => raise re_err(loc, "dangling '\\' in character class")
    Some(c) =>
      match c {
        100 => { // d
          ranges.push((48, 57))
        }
        68 => { // D
          ranges.push((0, 47))
          ranges.push((58, 65535))
        }
        115 => { // s
          ranges.push((9, 13))
          ranges.push((32, 32))
        }
        83 => { // S
          ranges.push((0, 8))
          ranges.push((14, 31))
          ranges.push((33, 65535))
        }
        119 => { // w
          ranges.push((48, 57))
          ranges.push((65, 90))
          ranges.push((95, 95))
          ranges.push((97, 122))
        }
        87 => { // W
          ranges.push((0, 47))
          ranges.push((58, 64))
          ranges.push((91, 94))
          ranges.push((96, 96))
          ranges.push((123, 65535))
        }
        _ => ranges.push((c, c))
      }
  }
}

fn re_parse_class(p : ReParser, loc : @basic.Location) -> ReNode raise FrontendError {
  // The opening `[` has already been consumed.
  let mut negated = false
  if re_peek(p) is Some(94) { // ^
    negated = true
    let _ = re_bump(p)
  }
  let ranges : Array[(Int32, Int32)] = []
  let mut first = true
  while true {
    match re_peek(p) {
      None => raise re_err(loc, "unterminated character class")
      Some(93) => { // ]
        if first {
          // A `]` as the first class character is a literal.
          ranges.push((93, 93))
          first = false
        } else {
          let _ = re_bump(p)
          break
        }
      }
      Some(92) => { // backslash
        let _ = re_bump(p)
        re_class_escape(p, loc, ranges)
        first = false
      }
      Some(c) => {
        let _ = re_bump(p)
        let next_is_bracket = match re_peek_at(p, p.pos.val + 1) {
          Some(93) => true
          _ => false
        }
        if re_peek(p) is Some(45) && !next_is_bracket { // -
          let _ = re_bump(p) // consume '-'
          let hi = match re_bump(p) {
            None => raise re_err(loc, "unterminated character class")
            Some(92) => re_parse_escape(p, loc)
            Some(h) => h
          }
          if hi < c {
            raise re_err(loc, "character class range is reversed")
          }
          ranges.push((c, hi))
        } else {
          ranges.push((c, c))
        }
        first = false
      }
    }
  }
  RClass(ranges, negated)
}

fn re_peek_at(p : ReParser, idx : Int32) -> Int32? {
  if idx >= 0 && idx < p.chars.length() {
    Some(p.chars[idx])
  } else {
    None
  }
}

/// Case-fold a `ReNode` for `(?i:...)`: ASCII letters become
/// two-way classes (and vice versa), so the folded node matches
/// both cases of every letter; non-letters pass through.
fn re_fold_ci(node : ReNode) -> ReNode {
  match node {
    RChar(c) if (c >= 65 && c <= 90) || (c >= 97 && c <= 122) =>
      if c >= 97 {
        RClass([(c, c), (c - 32, c - 32)], false)
      } else {
        RClass([(c, c), (c + 32, c + 32)], false)
      }
    RClass(ranges, negated) =>
      RClass(re_fold_ci_ranges(ranges), negated)
    RConcat(parts) => {
      let out : Array[ReNode] = []
      for part in parts {
        out.push(re_fold_ci(part))
      }
      RConcat(out)
    }
    RAlt(branches) => {
      let out : Array[ReNode] = []
      for branch in branches {
        out.push(re_fold_ci(branch))
      }
      RAlt(out)
    }
    RStar(inner) => RStar(re_fold_ci(inner))
    RPlus(inner) => RPlus(re_fold_ci(inner))
    RQuest(inner) => RQuest(re_fold_ci(inner))
    RRepeat(inner, min, max) => RRepeat(re_fold_ci(inner), min, max)
    _ => node
  }
}

fn re_fold_ci_ranges(ranges : Array[(Int32, Int32)]) -> Array[(Int32, Int32)] {
  let out : Array[(Int32, Int32)] = []
  for (lo, hi) in ranges {
    let mut c = lo
    while c <= hi {
      if (c >= 65 && c <= 90) || (c >= 97 && c <= 122) {
        out.push((c, c))
        if c >= 97 {
          out.push((c - 32, c - 32))
        } else {
          out.push((c + 32, c + 32))
        }
      } else {
        out.push((c, c))
      }
      c = c + 1
    }
  }
  out
}

fn re_parse_atom(p : ReParser, loc : @basic.Location) -> ReNode raise FrontendError {
  match re_bump(p) {
    None => raise re_err(loc, "unexpected end of pattern")
    Some(c) =>
      match c {
        40 => { // (
          if re_peek(p) is Some(63) { // ?
            // Only the case-insensitive group form is supported:
            // `(?i:pattern)` folds letters case-insensitively.
            // Bare `(?i)` (global flag) and other flags (`m`,
            // `s`, `u`, ...) are rejected by name.
            if re_peek_at(p, p.pos.val + 1) is Some(105) &&
              re_peek_at(p, p.pos.val + 2) is Some(58) {
              let _ = re_bump(p) // ?
              let _ = re_bump(p) // i
              let _ = re_bump(p) // :
              let inner = re_parse_alt(p, loc)
              match re_bump(p) {
                Some(41) => re_fold_ci(inner)
                _ => raise re_err(loc, "unterminated group")
              }
            } else {
              raise re_err(loc, "unsupported '(?...' group flag in pattern")
            }
          } else {
            let inner = re_parse_alt(p, loc)
            match re_bump(p) {
              Some(41) => inner
              _ => raise re_err(loc, "unterminated group")
            }
          }
        }
        91 => re_parse_class(p, loc) // [
        46 => RAny // .
        92 => { // backslash
          match re_bump(p) {
            None => raise re_err(loc, "dangling '\\' at end of pattern")
            Some(e) =>
              match e {
                100 | 68 | 115 | 83 | 119 | 87 => {
                  // \d \D \s \S \w \W outside a class: expand to
                  // a class node with the same ranges.
                  let ranges : Array[(Int32, Int32)] = []
                  match e {
                    100 => ranges.push((48, 57))
                    68 => {
                      ranges.push((0, 47))
                      ranges.push((58, 65535))
                    }
                    115 => {
                      ranges.push((9, 13))
                      ranges.push((32, 32))
                    }
                    83 => {
                      ranges.push((0, 8))
                      ranges.push((14, 31))
                      ranges.push((33, 65535))
                    }
                    119 => {
                      ranges.push((48, 57))
                      ranges.push((65, 90))
                      ranges.push((95, 95))
                      ranges.push((97, 122))
                    }
                    _ => {
                      ranges.push((0, 47))
                      ranges.push((58, 64))
                      ranges.push((91, 94))
                      ranges.push((96, 96))
                      ranges.push((123, 65535))
                    }
                  }
                  RClass(ranges, false)
                }
                _ => RChar(e)
              }
          }
        }
        42 | 43 | 63 | 123 => // quantifier with no atom
          raise re_err(loc, "quantifier '\{c.to_string()}' has no preceding atom")
        41 | 124 => raise re_err(loc, "unexpected '\{c.to_string()}'")
        94 => raise re_err(loc, "'^' anchor is only allowed at the start of a pattern")
        _ => RChar(c)
      }
  }
}

fn re_parse_quantified(p : ReParser, loc : @basic.Location) -> ReNode raise FrontendError {
  let atom = re_parse_atom(p, loc)
  match re_peek(p) {
    Some(42) => { // *
      let _ = re_bump(p)
      RStar(atom)
    }
    Some(43) => { // +
      let _ = re_bump(p)
      RPlus(atom)
    }
    Some(63) => { // ?
      let _ = re_bump(p)
      RQuest(atom)
    }
    Some(123) => { // {
      let _ = re_bump(p)
      let mut min = 0
      let mut min_digits = 0
      while true {
        match re_peek(p) {
          Some(c) if c >= 48 && c <= 57 => {
            min = min * 10 + (c - 48)
            min_digits = min_digits + 1
            let _ = re_bump(p)
          }
          _ => break
        }
      }
      if min_digits == 0 {
        raise re_err(loc, "malformed '{...}' quantifier")
      }
      match re_peek(p) {
        Some(44) => { // ,
          let _ = re_bump(p)
          let mut max = 0
          let mut max_digits = 0
          while true {
            match re_peek(p) {
              Some(c) if c >= 48 && c <= 57 => {
                max = max * 10 + (c - 48)
                max_digits = max_digits + 1
                let _ = re_bump(p)
              }
              _ => break
            }
          }
          match re_bump(p) {
            Some(125) => ()
            _ => raise re_err(loc, "unterminated '{...}' quantifier")
          }
          if max_digits == 0 {
            RRepeat(atom, min, None)
          } else {
            if max < min {
              raise re_err(loc, "quantifier range is reversed")
            }
            RRepeat(atom, min, Some(max))
          }
        }
        Some(125) => {
          let _ = re_bump(p)
          RRepeat(atom, min, Some(min))
        }
        _ => raise re_err(loc, "unterminated '{...}' quantifier")
      }
    }
    _ => atom
  }
}

fn re_parse_concat(p : ReParser, loc : @basic.Location) -> ReNode raise FrontendError {
  let parts : Array[ReNode] = []
  while true {
    match re_peek(p) {
      None | Some(41) | Some(124) => break
      _ => parts.push(re_parse_quantified(p, loc))
    }
  }
  match parts.length() {
    0 => REEmpty
    1 => parts[0]
    _ => RConcat(parts)
  }
}

fn re_parse_alt(p : ReParser, loc : @basic.Location) -> ReNode raise FrontendError {
  let branches : Array[ReNode] = []
  branches.push(re_parse_concat(p, loc))
  while re_peek(p) is Some(124) {
    let _ = re_bump(p)
    branches.push(re_parse_concat(p, loc))
  }
  if branches.length() == 1 {
    branches[0]
  } else {
    RAlt(branches)
  }
}

///|
/// Parse a `lexscan`/`lexmatch` case literal, reporting the
/// `^`/`$` anchors as flags instead of stripping them silently.
/// A leading `^` is reported via `anchored_start` (a `lexmatch`
/// case with it only tries the input start; a `lexscan` case is
/// always anchored by the cursor). A trailing `$` is reported
/// via `anchored_end` (the match must end at the input end).
/// Any other `^`/`$` in the body is rejected.
fn re_parse_scan_literal(
  lit : String,
  loc : @basic.Location,
) -> (ReNode, Bool, Bool) raise FrontendError {
  let chars = lit.code_units().map(fn(u) { u.to_int() })
  // Scan for `^`/`$` anchors, ignoring escaped characters and
  // anything inside a `[...]` class (there `^` negates and `$`
  // is a literal). Only a `^` at position 0 and a `$` at the
  // last position count as anchors; any other unescaped one
  // outside a class is rejected.
  let mut start = 0
  let mut end = chars.length()
  let mut anchored_start = false
  let mut anchored_end = false
  let mut in_class = false
  let mut i = 0
  while i < chars.length() {
    let c = chars[i]
    if c == 92 { // backslash: skip the escaped character
      i = i + 2
      continue
    }
    if in_class {
      if c == 93 { // ]
        in_class = false
      }
    } else if c == 91 { // [
      in_class = true
    } else if c == 94 { // ^
      if i == 0 {
        anchored_start = true
        start = 1
      } else {
        raise re_err(loc, "'^' anchor is only allowed at the start of a pattern")
      }
    } else if c == 36 { // $
      if i == chars.length() - 1 {
        anchored_end = true
        end = i
      } else {
        raise re_err(loc, "'$' anchor is only allowed at the end of a pattern")
      }
    }
    i = i + 1
  }
  let inner : Array[Int32] = []
  let mut j = start
  while j < end {
    inner.push(chars[j])
    j = j + 1
  }
  let p : ReParser = { chars: inner, pos: Ref(0) }
  let node = re_parse_alt(p, loc)
  if p.pos.val != p.chars.length() {
    raise re_err(loc, "trailing characters after pattern")
  }
  (node, anchored_start, anchored_end)
}

///|
/// Fold a `RegexPattern` tree of `Literal` leaves (joined by
/// `Sequence`) into one literal text. `Alternation`, `Alias`,
/// `Reference` and `BytesLiteral` are rejected: `=~` without
/// captures has no use for them, and `|` inside a single `re"..."`
/// literal covers alternation.
fn re_collect_literal(
  pat : @syntax.RegexPattern,
  loc : @basic.Location,
) -> String raise FrontendError {
  match pat {
    @syntax.Literal(lit~, ..) => lit
    @syntax.Sequence(pat1~, pat2~, ..) =>
      re_collect_literal(pat1, loc) + re_collect_literal(pat2, loc)
    @syntax.BytesLiteral(..) =>
      raise error_at(loc, "byte regex patterns are not supported in the subset")
    @syntax.Reference(..) =>
      raise error_at(loc, "regex pattern references are not supported in the subset")
    @syntax.Alternation(..) =>
      raise error_at(
        loc, "regex alternation outside a literal is not supported in the subset",
      )
    @syntax.Alias(..) =>
      raise error_at(loc, "aliased regex patterns are not supported in the subset")
  }
}

///|
/// Parse a `re"..."` literal into a subset regex AST. The pattern
/// must be anchored at both ends (`^...$`); the anchors are
/// stripped and the caller generates a full-string matcher.
fn re_parse_anchored(
  lit : String,
  loc : @basic.Location,
) -> ReNode raise FrontendError {
  let chars = lit.code_units().map(fn(u) { u.to_int() })
  if chars.length() < 2 || chars[0] != 94 || chars[chars.length() - 1] != 36 {
    raise re_err(loc, "pattern must be anchored with '^' and '$'")
  }
  let inner_chars : Array[Int32] = []
  let mut ci = 1
  while ci < chars.length() - 1 {
    inner_chars.push(chars[ci])
    ci = ci + 1
  }
  let p : ReParser = { chars: inner_chars, pos: Ref(0) }
  let node = re_parse_alt(p, loc)
  if p.pos.val != p.chars.length() {
    raise re_err(loc, "trailing characters after pattern")
  }
  node
}

priv enum ReNfaState {
  /// Epsilon transitions to the listed states.
  NEps(Array[Int32])
  /// Consume one code unit in `ranges` (inverted by `negated`),
  /// then go to `next`.
  NChar(Array[(Int32, Int32)], Bool, Int32)
  NAccept
}

priv struct ReFrag {
  start : Int32
  outs : Array[Int32]
}

fn re_new_state(states : Array[ReNfaState], s : ReNfaState) -> Int32 {
  states.push(s)
  states.length() - 1
}

fn re_patch(states : Array[ReNfaState], outs : Array[Int32], target : Int32) -> Unit {
  for out in outs {
    match states[out] {
      NEps(targets) => {
        let mut found = false
        for t in targets {
          if t == target {
            found = true
          }
        }
        if !found {
          targets.push(target)
        }
        states[out] = NEps(targets)
      }
      _ => ()
    }
  }
}

fn re_build(
  node : ReNode,
  states : Array[ReNfaState],
  loc : @basic.Location,
) -> ReFrag raise FrontendError {
  match node {
    REEmpty => {
      let s = re_new_state(states, NEps([]))
      return { start: s, outs: [s] }
    }
    RChar(c) => {
      let s = re_new_state(states, NEps([]))
      let m = re_new_state(states, NChar([(c, c)], false, -1))
      states[s] = NEps([m])
      return { start: s, outs: [m] }
    }
    RClass(ranges, negated) => {
      let s = re_new_state(states, NEps([]))
      let m = re_new_state(states, NChar(ranges, negated, -1))
      states[s] = NEps([m])
      return { start: s, outs: [m] }
    }
    RAny => {
      let s = re_new_state(states, NEps([]))
      let m = re_new_state(states, NChar([(0, 9), (11, 65535)], false, -1))
      states[s] = NEps([m])
      return { start: s, outs: [m] }
    }
    RConcat(parts) => {
      let mut frag : ReFrag? = None
      for part in parts {
        let f = re_build(part, states, loc)
        match frag {
          None => frag = Some(f)
          Some(prev) => {
            re_patch(states, prev.outs, f.start)
            frag = Some(ReFrag::{ start: prev.start, outs: f.outs })
          }
        }
      }
      return match frag {
        Some(f) => f
        None => { start: re_new_state(states, NEps([])), outs: [] }
      }
    }
    RAlt(branches) => {
      let s = re_new_state(states, NEps([]))
      let outs : Array[Int32] = []
      for branch in branches {
        let f = re_build(branch, states, loc)
        states[s] = match states[s] {
          NEps(targets) => {
            targets.push(f.start)
            NEps(targets)
          }
          _ => NEps([f.start])
        }
        for o in f.outs {
          outs.push(o)
        }
      }
      return { start: s, outs }
    }
    RStar(inner) => {
      let s = re_new_state(states, NEps([]))
      let f = re_build(inner, states, loc)
      re_patch(states, f.outs, f.start)
      states[s] = match states[s] {
        NEps(targets) => {
          targets.push(f.start)
          NEps(targets)
        }
        _ => NEps([f.start])
      }
      return { start: s, outs: [s] }
    }
    RPlus(inner) => {
      let f = re_build(inner, states, loc)
      re_patch(states, f.outs, f.start)
      return { start: f.start, outs: f.outs }
    }
    RQuest(inner) => {
      let s = re_new_state(states, NEps([]))
      let f = re_build(inner, states, loc)
      states[s] = match states[s] {
        NEps(targets) => {
          targets.push(f.start)
          NEps(targets)
        }
        _ => NEps([f.start])
      }
      let outs = [s]
      for o in f.outs {
        outs.push(o)
      }
      return { start: s, outs }
    }
    RRepeat(inner, min, max) => {
      // Expand bounded repetition by rebuilding the fragment; the
      // bound is capped so a pathological `{999}` cannot blow up
      // extraction.
      let max_exceeds = match max {
        Some(m) => m > 32
        None => false
      }
      if min > 32 || max_exceeds {
        raise re_err(loc, "quantifier bound exceeds 32")
      }
      let mut frag : ReFrag? = None
      let mut i = 0
      while i < min {
        let f = re_build(inner, states, loc)
        match frag {
          None => frag = Some(f)
          Some(prev) => {
            re_patch(states, prev.outs, f.start)
            frag = Some(ReFrag::{ start: prev.start, outs: f.outs })
          }
        }
        i = i + 1
      }
      match max {
        Some(m) => {
          let mut j = min
          while j < m {
            let f = re_build(inner, states, loc)
            let s = re_new_state(states, NEps([]))
            states[s] = match states[s] {
              NEps(targets) => {
                targets.push(f.start)
                NEps(targets)
              }
              _ => NEps([f.start])
            }
            let outs = [s]
            for o in f.outs {
              outs.push(o)
            }
            match frag {
              None => frag = Some(ReFrag::{ start: s, outs })
              Some(prev) => {
                re_patch(states, prev.outs, s)
                frag = Some(ReFrag::{ start: prev.start, outs })
              }
            }
            j = j + 1
          }
          match frag {
            Some(f) => f
            None => { start: re_new_state(states, NEps([])), outs: [] }
          }
        }
        None => {
          let f = re_build(inner, states, loc)
          let s = re_new_state(states, NEps([]))
          states[s] = match states[s] {
            NEps(targets) => {
              targets.push(f.start)
              NEps(targets)
            }
            _ => NEps([f.start])
          }
          match frag {
            None => { start: s, outs: [s] }
            Some(prev) => {
              re_patch(states, prev.outs, s)
              { start: prev.start, outs: [s] }
            }
          }
        }
      }
    }
  }
}

fn re_range_contains(ranges : Array[(Int32, Int32)], c : Int32) -> Bool {
  for (lo, hi) in ranges {
    if c >= lo && c <= hi {
      return true
    }
  }
  false
}

fn re_state_matches(state : ReNfaState, c : Int32) -> Bool {
  match state {
    NChar(ranges, negated, _) => re_range_contains(ranges, c) != negated
    _ => false
  }
}

fn re_closure(
  states : Array[ReNfaState],
  seed : Array[Int32],
) -> Array[Int32] {
  let set : Array[Int32] = []
  let stack = seed
  while stack.length() != 0 {
    let s = stack[stack.length() - 1]
    let _ = stack.pop()
    let mut seen = false
    for x in set {
      if x == s {
        seen = true
      }
    }
    if seen {
      continue
    }
    set.push(s)
    match states[s] {
      NEps(targets) => {
        for t in targets {
          stack.push(t)
        }
      }
      _ => ()
    }
  }
  // Sort for a canonical set encoding.
  let mut i = 0
  while i < set.length() {
    let mut j = i + 1
    while j < set.length() {
      if set[j] < set[i] {
        let tmp = set[i]
        set[i] = set[j]
        set[j] = tmp
      }
      j = j + 1
    }
    i = i + 1
  }
  set
}

fn re_set_key(set : Array[Int32]) -> String {
  let mut key = ""
  for s in set {
    key = key + s.to_string() + ","
  }
  key
}

priv struct ReDfaState {
  /// Sorted NFA state set.
  set : Array[Int32]
  accept : Bool
  /// `(lo, hi, target)` segments covering every code unit that
  /// moves to a live state; units outside all segments are dead.
  segments : Array[(Int32, Int32, Int32)]
}

fn re_move(
  states : Array[ReNfaState],
  set : Array[Int32],
  c : Int32,
) -> Array[Int32] {
  let targets : Array[Int32] = []
  for s in set {
    match states[s] {
      NChar(_, _, next) if next >= 0 && re_state_matches(states[s], c) =>
        targets.push(next)
      _ => ()
    }
  }
  if targets.length() == 0 {
    []
  } else {
    re_closure(states, targets)
  }
}

///|
/// Build a DFA (subset construction) from the NFA; returns the DFA
/// states in discovery order. The transition for each DFA state is
/// computed over all 65536 code units and merged into segments.
fn re_build_dfa(
  states : Array[ReNfaState],
  start : Int32,
  loc : @basic.Location,
) -> Array[ReDfaState] raise FrontendError {
  let initial = re_closure(states, [start])
  let dfa : Array[ReDfaState] = []
  let ids : Map[String, Int32] = Map([])
  let worklist : Array[Array[Int32]] = []
  ids.set(re_set_key(initial), 0)
  worklist.push(initial)
  let mut cursor = 0
  while cursor < worklist.length() {
    let set = worklist[cursor]
    cursor = cursor + 1
    let mut accept = false
    for s in set {
      if states[s] is NAccept {
        accept = true
      }
    }
    let segments : Array[(Int32, Int32, Int32)] = []
    let mut c : Int32 = 0
    while c <= 65535 {
      let target_set = re_move(states, set, c)
      if target_set.length() == 0 {
        c = c + 1
        continue
      }
      let key = re_set_key(target_set)
      let target_id = match ids.get(key) {
        Some(id) => id
        None => {
          ids.set(key, worklist.length())
          worklist.push(target_set)
          worklist.length() - 1
        }
      }
      // Merge with the previous segment when it ends at c - 1 and
      // targets the same DFA state.
      match segments[segments.length() - 1] {
        (lo, hi, t) if hi == c - 1 && t == target_id =>
          segments[segments.length() - 1] = (lo, c, target_id)
        _ => segments.push((c, c, target_id))
      }
      c = c + 1
    }
    if dfa.length() > 64 {
      raise re_err(loc, "pattern compiles to more than 64 DFA states")
    }
    dfa.push({ set: set, accept: accept, segments: segments })
  }
  dfa
}

///|
/// Predicate `pred(c)` for an `NChar` state: an OR chain of range
/// tests, inverted when `negated`.
fn re_pred_expr(ranges : Array[(Int32, Int32)], negated : Bool, c : SubExpr) -> SubExpr {
  let mut chain : SubExpr = SBoolLit(false)
  let mut i = 0
  while i < ranges.length() {
    match ranges[i] {
      (lo, hi) => {
        chain = SBin(
          "||",
          SBin(
            "&&",
            SBin(">=", c, SIntLit(lo)),
            SBin("<=", c, SIntLit(hi)),
          ),
          chain,
        )
      }
    }
    i = i + 1
  }
  if negated {
    SUn("!", chain)
  } else {
    chain
  }
}

///|
/// Generate the NFA longest-prefix matcher for one `lexscan` case:
/// returns the length (relative to `start`) of the longest match
/// of `node` at `input[start..]`, or `-1` when nothing matches.
/// `prefix` mangles the generated locals.
/// `target.__method(args...)` for the lexbuf compiler protocol.
fn lb_call(target : SubExpr, method : String, args : Array[SubExpr]) -> SubExpr {
  SMethodCall(target, method, args, [])
}

fn lexscan_gen_case(
  node : ReNode,
  input : SubExpr,
  start : SubExpr,
  len : SubExpr,
  prefix : String,
  loc : @basic.Location,
  lexbuf_target : SubExpr?,
) -> SubExpr raise FrontendError {
  let states : Array[ReNfaState] = []
  let frag = re_build(node, states, loc)
  let accept_id = re_new_state(states, NAccept)
  re_patch(states, frag.outs, accept_id)
  let initial = re_closure(states, [frag.start])
  let n = states.length()
  let best = prefix + "best"
  let pos = prefix + "pos"
  let cur = prefix + "cur"
  let next = prefix + "next"
  let c_var = prefix + "c"
  let k_var = prefix + "k"
  // Initial closure as an `Array[Bool]` literal.
  let initial_lit : Array[SubExpr] = []
  let mut i = 0
  while i < n {
    let mut in_set = false
    for s in initial {
      if s == i {
        in_set = true
      }
    }
    initial_lit.push(SBoolLit(in_set))
    i = i + 1
  }
  let mut initial_accept = false
  for s in initial {
    if s == accept_id {
      initial_accept = true
    }
  }
  // Move: for each `NChar` state, `if cur[i] && pred(c) { next[t] = true }`.
  let move_stmts : Array[SubExpr] = []
  let mut si = 0
  while si < n {
    match states[si] {
      NChar(ranges, negated, target) if target >= 0 =>
        move_stmts.push(
          SIf(
            SBin(
              "&&",
              SIndexGet(SVar(cur), SIntLit(si)),
              re_pred_expr(ranges, negated, SVar(c_var)),
            ),
            SIndexSet(SVar(next), SIntLit(target), SBoolLit(true), None),
            None,
          ),
        )
      _ => ()
    }
    si = si + 1
  }
  // Closure fixpoint: repeat `n` times, propagating `next[i]` along
  // epsilon edges.
  let closure_stmts : Array[SubExpr] = []
  let mut ei = 0
  while ei < n {
    match states[ei] {
      NEps(targets) =>
        for t in targets {
          closure_stmts.push(
            SIf(
              SIndexGet(SVar(next), SIntLit(ei)),
              SIndexSet(SVar(next), SIntLit(t), SBoolLit(true), None),
              None,
            ),
          )
        }
      _ => ()
    }
    ei = ei + 1
  }
  let closure_body = SSeq(
    closure_stmts,
    SAssign(k_var, SBin("+", SVar(k_var), SIntLit(1)), None),
  )
  let closure_loop = SWhile(
    SBin("<", SVar(k_var), SIntLit(n)),
    closure_body,
    None,
    None,
  )
  // Any-live check: break out of the scan loop when `next` is all
  // false.
  let mut any_chain : SubExpr = SBoolLit(false)
  let mut ai = n - 1
  while ai >= 0 {
    any_chain = SBin("||", SIndexGet(SVar(next), SIntLit(ai)), any_chain)
    ai = ai - 1
  }
  let char_read = match lexbuf_target {
    Some(lb) =>
      // Lexbuf protocol: read only while the absolute offset
      // `start + pos` is inside the buffered range; when it
      // reaches `__buffer_end`, refill (unless EOF) and retry.
      // A code unit at/past the buffer end after refill means
      // EOF, which stops the scan (`best` keeps its last value).
      SSeq(
        [
          SWhile(
            SBin(
              "&&",
              SBin(">=", SBin("+", start, SVar(pos)), lb_call(lb, "__buffer_end", [])),
              SUn("!", lb_call(lb, "__eof_reached", [])),
            ),
            SSeq(
              [
                // `__refill` requires the cursor at the buffer
                // end; a scan that is still looking ahead
                // advances it first (the cursor only moves
                // forward; a failed case resets it via
                // `__commit_to`).
                SIf(
                  SBin(
                    "<",
                    lb_call(lb, "__get_cursor", []),
                    SBin("+", start, SVar(pos)),
                  ),
                  lb_call(lb, "__advance", [
                    SBin("-", SBin("+", start, SVar(pos)), lb_call(lb, "__get_cursor", [])),
                  ]),
                  None,
                ),
                lb_call(lb, "__refill", []),
              ],
              SUnitLit,
            ),
            None,
            None,
          ),
          SIf(
            SBin(
              ">=",
              SBin("+", start, SVar(pos)),
              lb_call(lb, "__buffer_end", []),
            ),
            SBreak(None, None),
            None,
          ),
        ],
        lb_call(lb, "__unsafe_code_unit_at", [
          SBin("+", start, SVar(pos)),
        ]),
      )
    None => SPrim("%string_get", [input, SBin("+", start, SVar(pos))])
  }
  let loop_body = SLet(
    c_var,
    None,
    char_read,
    SLetMut(
      next,
      None,
      SArrayLit(repeat_bool_lit(false, n)),
      SSeq(
        [
          SSeq(move_stmts, SUnitLit),
          SLetMut(k_var, Some(TyInt), SIntLit(0), closure_loop),
          SIf(
            SIndexGet(SVar(next), SIntLit(accept_id)),
            SAssign(best, SBin("+", SVar(pos), SIntLit(1)), None),
            None,
          ),
          SAssign(cur, SVar(next), None),
          SAssign(pos, SBin("+", SVar(pos), SIntLit(1)), None),
          SIf(SUn("!", any_chain), SBreak(None, None), None),
        ],
        SUnitLit,
      ),
    ),
  )
  let scan_loop = SWhile(SBin("<", SVar(pos), len), loop_body, None, None)
  let init_accept = if initial_accept {
    SAssign(best, SIntLit(0), None)
  } else {
    SUnitLit
  }
  SLetMut(
    best,
    Some(TyInt),
    SIntLit(-1),
    SLetMut(
      pos,
      Some(TyInt),
      SIntLit(0),
      SLetMut(
        cur,
        None,
        SArrayLit(initial_lit),
        SSeq(
          [
            init_accept,
            scan_loop,
          ],
          SVar(best),
        ),
      ),
    ),
  )
}

fn repeat_bool_lit(value : Bool, count : Int32) -> Array[SubExpr] {
  let out : Array[SubExpr] = []
  let mut i = 0
  while i < count {
    out.push(SBoolLit(value))
    i = i + 1
  }
  out
}

///|
/// Generate the `SubExpr` for `lexscan target { ... }`: evaluate
/// every case's longest-prefix matcher over the `Scannable`
/// input, select a case (`first` matching, or `longest`), advance
/// the target's cursor to the end of the match, bind any whole-
/// pattern aliases, and run the selected case body.
/// `lexmatch target { ... }` (`streaming=false`) shares the same
/// selection machinery but targets a bare `String`/`StringView`
/// and searches for the leftmost match instead of matching at a
/// cursor; `before=`/`after=` bindings and per-case match starts
/// are only meaningful there.
fn lexscan_gen(
  target : SubExpr,
  cases : Array[@syntax.LexScanCase],
  strategy : String,
  streaming : Bool,
  loc : @basic.Location,
  counter : Int32,
  ctx : ExtractCtx,
) -> SubExpr raise FrontendError {
  let pfx = "__lx\{counter}_"
  let input_var = pfx + "input"
  let start_var = pfx + "start"
  let len_var = pfx + "len"
  // A lexbuf-family target (the `self` variable of a
  // `Lexbuf`/`AsyncLexbuf`/`BytesLexbuf`/`AsyncBytesLexbuf`
  // `Type::method`) does not go through `Scannable`: generated
  // code drives the compiler `__*` protocol directly. The
  // matcher reads code units through `__unsafe_code_unit_at`,
  // refilling as needed; no flat `input`/`len` snapshot exists.
  let lb : SubExpr? = match (streaming, ctx.current_receiver.val) {
    (true, Some(recv)) if
      recv == "Lexbuf" || recv == "AsyncLexbuf" ||
      recv == "BytesLexbuf" || recv == "AsyncBytesLexbuf" =>
      match (ctx.current_receiver_param.val, target) {
        (Some(param_name), SVar(name)) if name == param_name => Some(target)
        _ => None
      }
    _ => None
  }
  let input_call = match lb {
    Some(_) => SUnitLit
    None =>
      if streaming {
        SPrim("%stringview.str", [SMethodCall(target, "scan_input", [], [])])
      } else {
        SPrim("%lexmatch_input", [target])
      }
  }
  let start_call = match lb {
    Some(lb_) => SMethodCall(lb_, "__get_cursor", [], [])
    None =>
      if streaming {
        SMethodCall(target, "scan_cursor", [], [])
      } else {
        SIntLit(0)
      }
  }
  // One matcher per case (wildcards match length 0 without
  // scanning). Each case body is extracted lazily below so its
  // alias binder is in scope only while extracting it.
  let best_vars : Array[String] = []
  // For `lexmatch`, the absolute start of each case's match
  // (only used when `best >= 0`); `lexscan` always matches at
  // `start_var`, so these stay unbound there.
  let start_vars : Array[String] = []
  // Each non-wildcard case is a list of match phases
  // `(node, alias?, anchored_start, anchored_end, off_var,
  // phase_var)`; the offset variable is bound (before the case
  // body) to the phase's start relative to the case match start,
  // and the phase's matched length is kept in `phase_vars`.
  let case_phases : Array[Array[(ReNode, String?, Bool, Bool, String, String)]?] = []
  let case_spans : Array[Array[(String, Int32, Int32)]] = []
  let mut ci = 0
  while ci < cases.length() {
    let case = cases[ci]
    if !streaming {
      // Validate `before=`/`after=` bindings now (the body is
      // extracted lazily below): only these two labels, each
      // with a binder.
      for (label, binder) in case.bindings {
        if label.name != "before" && label.name != "after" {
          raise error_at(
            loc, "lexmatch binding '\{label.name}=' is not supported in the subset",
          )
        }
        match binder {
          None => raise error_at(loc, "lexmatch binding '\{label.name}=' needs a binder")
          _ => ()
        }
      }
    }
    match case.pat {
      @syntax.Wildcard(..) => {
        best_vars.push(pfx + "best" + ci.to_string())
        start_vars.push(pfx + "mstart" + ci.to_string())
        case_phases.push(None)
        case_spans.push([])
      }
      @syntax.Binder(binder) => {
        raise error_at(
          loc, "lexmatch/lexscan binder case '\{binder.name}' is not supported in the subset",
        )
      }
      @syntax.Pattern(pat) => {
        let (phases, spans) = lexscan_collect_pattern(pat, loc)
        best_vars.push(pfx + "best" + ci.to_string())
        start_vars.push(pfx + "mstart" + ci.to_string())
        let built : Array[(ReNode, String?, Bool, Bool, String, String)] = []
        let mut pi = 0
        while pi < phases.length() {
          let (node, alias, anchored_start, anchored_end) = phases[pi]
          built.push((
            node,
            alias,
            anchored_start,
            anchored_end,
            pfx + "off" + ci.to_string() + "_" + pi.to_string(),
            pfx + "phase" + ci.to_string() + "_" + pi.to_string(),
          ))
          pi = pi + 1
        }
        case_phases.push(Some(built))
        case_spans.push(spans)
      }
    }
    ci = ci + 1
  }
  // Build the body chain: for `first`, the first case with
  // `best >= 0` wins; for `longest`, the case whose `best` equals
  // the maximum (earliest on ties). The selected case advances
  // the cursor and binds its alias before its body runs.
  let mut body_chain : SubExpr? = None
  let mut k = cases.length() - 1
  while k >= 0 {
    let case = cases[k]
    let best_expr = match case_phases[k] {
      None => SIntLit(0)
      Some(_) => SVar(best_vars[k])
    }
    let cond = if strategy == "longest" {
      SBin("==", best_expr, SVar(pfx + "max_best"))
    } else {
      SBin(">=", best_expr, SIntLit(0))
    }
    // The case body, with its alias (if any) bound to the matched
    // substring. `lexscan` advances the target's cursor first,
    // like the real desugar; `lexmatch` has no cursor. A lexbuf
    // target commits through `__commit_to` (the matcher may have
    // refilled past the match end, so a plain `__advance` would
    // leave the cursor wrong); aliases are materialized from the
    // retained buffer before the commit.
    let advance = match lb {
      Some(lb_) =>
        SSeq(
          [
            lb_call(lb_, "__commit_to", [
              SBin("+", SVar(start_var), best_expr),
            ]),
          ],
          SUnitLit,
        )
      None =>
        if streaming {
          SMethodCall(
            target,
            "set_scan_cursor",
            [SBin("+", SVar(start_var), best_expr)],
            [],
          )
        } else {
          SUnitLit
        }
    }
    // Bind each alias span to its matched substring (all
    // aliases in scope together while the body is extracted).
    // `lexmatch` match starts are per-case; `lexscan` matches at
    // `start_var`.
    let base_var = if streaming { start_var } else { start_vars[k] }
    let alias_spans : Array[(String, String, String, String)] = []
    match case_phases[k] {
      Some(phases) => {
        for (name, a, b) in case_spans[k] {
          let (_, _, _, _, first_off, _) = phases[a]
          let (_, _, _, _, last_off, last_phase) = phases[b]
          alias_spans.push((name, first_off, last_off, last_phase))
        }
      }
      None => ()
    }
    // `before=` binds the text before the match, `after=` the
    // text after it (`lexmatch` only).
    let binding_spans : Array[(String, SubExpr)] = []
    if !streaming {
      for (label, binder) in case.bindings {
        match binder {
          Some(binder_) =>
            binding_spans.push((
              binder_.name,
              SPrim(
                "%stringview.make",
                [
                  SVar(input_var),
                  match label.name {
                    "before" => SIntLit(0)
                    _ => SBin("+", SVar(start_vars[k]), best_expr)
                  },
                  match label.name {
                    "before" => SVar(start_vars[k])
                    _ => SBin("+", SVar(len_var), SVar(start_var))
                  },
                ],
              ),
            ))
          None => ()
        }
      }
    }
    let bound_before = ctx.bound_names.length()
    for (name, _, _, _) in alias_spans {
      ctx.bound_names.push(name)
    }
    for (name, _) in binding_spans {
      ctx.bound_names.push(name)
    }
    let inner = extract_expr(case.body, ctx)
    while ctx.bound_names.length() > bound_before {
      let _ = ctx.bound_names.pop()
    }
    let mut body_expr = inner
    let mut ai = alias_spans.length() - 1
    while ai >= 0 {
      let (name, first_off, last_off, last_phase) = alias_spans[ai]
      let view_expr = match lb {
        Some(lb_) =>
          // Bytes lexbufs materialize `BytesView`s; the string
          // family materializes `StringView`s.
          lb_call(
            lb_,
            match ctx.current_receiver.val {
              Some("BytesLexbuf") | Some("AsyncBytesLexbuf") =>
                "__get_bytesview"
              _ => "__get_stringview"
            },
            [
              SBin("+", SVar(base_var), SVar(first_off)),
              SBin(
                "+",
                SBin("+", SVar(base_var), SVar(last_off)),
                SVar(last_phase),
              ),
            ],
          )
        None =>
          SPrim(
            "%stringview.make",
            [
              SVar(input_var),
              SBin("+", SVar(base_var), SVar(first_off)),
              SBin(
                "+",
                SBin("+", SVar(base_var), SVar(last_off)),
                SVar(last_phase),
              ),
            ],
          )
      }
      body_expr = SLet(name, None, view_expr, body_expr)
      ai = ai - 1
    }
    // Lexbuf targets: retain from the match start so refills during
    // the match keep the alias ranges buffered, and so `__commit_to`
    // has an active retention. Matchers never move the cursor (they
    // only look ahead through `__unsafe_code_unit_at`), so the
    // cursor is still at the match start here. The retention is
    // only needed when the case actually matched (`best >= 0`);
    // the body chain guards on that, so this runs exactly then.
    match lb {
      Some(lb_) =>
        body_expr = SSeq(
          [lb_call(lb_, "__retain_from_cursor", [])],
          body_expr,
        )
      None => ()
    }
    let mut bi = binding_spans.length() - 1
    while bi >= 0 {
      let (name, view_expr) = binding_spans[bi]
      body_expr = SLet(name, None, view_expr, body_expr)
      bi = bi - 1
    }
    let case_expr = if streaming {
      SSeq([advance], body_expr)
    } else {
      body_expr
    }
    // Every branch carries an `else` so the chain's type is the
    // case-body type; the innermost tail is `%panic` (never
    // reached: `first` always finds the wildcard/last case, and
    // `longest` always has a case attaining `max_best`).
    match body_chain {
      None => body_chain = Some(SIf(cond, case_expr, Some(SPrim("%panic", []))))
      Some(rest) => body_chain = Some(SIf(cond, case_expr, Some(rest)))
    }
    k = k - 1
  }
  let selected = match body_chain {
    Some(expr) => expr
    None => SUnitLit
  }
  // `max_best` for the `longest` strategy: the maximum of all
  // case lengths (wildcards count as 0).
  let max_init = if strategy == "longest" {
    let mut max_expr : SubExpr = SIntLit(-1)
    let mut m = 0
    while m < cases.length() {
      let best_expr = match case_phases[m] {
        None => SIntLit(0)
        Some(_) => SVar(best_vars[m])
      }
      max_expr = SIf(
        SBin(">", best_expr, max_expr),
        best_expr,
        Some(max_expr),
      )
      m = m + 1
    }
    SLetMut(pfx + "max_best", Some(TyInt), max_expr, selected)
  } else {
    selected
  }
  // Wrap: input, start, len, then one matcher per case, then the
  // selection. Each matcher is a `let` binding so the input/start
  // expressions are evaluated once.
  let mut wrapped : SubExpr = max_init
  let mut w = cases.length() - 1
  while w >= 0 {
    match case_phases[w] {
      Some(phases) => {
        let first_anchored_start = match phases[0] {
          (_, _, anchored_start, _, _, _) => anchored_start
        }
        let last_anchored_end = match phases[phases.length() - 1] {
          (_, _, _, anchored_end, _, _) => anchored_end
        }
        if streaming || first_anchored_start {
          // Anchored (or `lexscan`): the phase chain runs once,
          // from `start_var`. A `$`-anchored last phase must end
          // exactly at the input end (`len_var`).
          wrapped = lex_phase_chain(
            w,
            phases,
            last_anchored_end,
            input_var,
            SVar(start_var),
            len_var,
            start_vars[w],
            best_vars[w],
            pfx,
            loc,
            wrapped,
            lb,
          )
        } else {
          // `lexmatch` search: try every start until the whole
          // phase chain matches.
          wrapped = lexmatch_search(
            w,
            phases,
            last_anchored_end,
            input_var,
            len_var,
            start_vars[w],
            best_vars[w],
            pfx,
            loc,
            wrapped,
          )
        }
      }
      None =>
        wrapped = SLet(
          start_vars[w],
          Some(TyInt),
          SIntLit(0),
          SLet(best_vars[w], Some(TyInt), SIntLit(0), wrapped),
        )
    }
    w = w - 1
  }
  match lb {
    Some(_) =>
      SLet(start_var, Some(TyInt), start_call, wrapped)
    None =>
      SLet(
        input_var,
        None,
        input_call,
        SLet(
          start_var,
          Some(TyInt),
          start_call,
          SLet(
            len_var,
            None,
            SBin(
              "-",
              SPrim("%string_length", [SVar(input_var)]),
              SVar(start_var),
            ),
            wrapped,
          ),
        ),
      )
  }
}

///|
/// The phase chain for one anchored case (or a `lexscan` case):
/// bind each phase's longest-prefix match from `case_base` +
/// `consumed` over the remaining input, then bind `best_var` to
/// the total (or `-1` on failure / end-anchor miss) and
/// `start_var` to `case_base` (the match start, absolute).
fn lex_phase_chain(
  case_index : Int32,
  phases : Array[(ReNode, String?, Bool, Bool, String, String)],
  last_anchored_end : Bool,
  input_var : String,
  case_base : SubExpr,
  len_var : String,
  start_var : String,
  best_var : String,
  pfx : String,
  loc : @basic.Location,
  wrapped : SubExpr,
  lexbuf_target : SubExpr?,
) -> SubExpr raise FrontendError {
  let mut total_expr : SubExpr = SIntLit(0)
  let mut ti = phases.length() - 1
  while ti >= 0 {
    let (_, _, _, _, _, phase_var) = phases[ti]
    total_expr = SIf(
      SBin("<", SVar(phase_var), SIntLit(0)),
      SIntLit(-1),
      Some(SBin("+", SVar(phase_var), total_expr)),
    )
    ti = ti - 1
  }
  if last_anchored_end {
    // The last phase's end must be exactly the input end
    // (`len_var` counts from `start_var`; `case_base` is the
    // absolute match start). For a lexbuf target the end is
    // the buffer end at EOF.
    total_expr = match lexbuf_target {
      Some(lb) =>
        SIf(
          SBin(
            "&&",
            lb_call(lb, "__eof_reached", []),
            SBin(
              "==",
              SBin("+", case_base, total_expr),
              lb_call(lb, "__buffer_end", []),
            ),
          ),
          total_expr,
          Some(SIntLit(-1)),
        )
      None =>
        SIf(
          SBin(
            "==",
            SBin("+", case_base, total_expr),
            SPrim("%string_length", [SVar(input_var)]),
          ),
          total_expr,
          Some(SIntLit(-1)),
        )
    }
  }
  let mut body = SLet(best_var, None, total_expr, wrapped)
  let mut pi = phases.length() - 1
  while pi >= 0 {
    let (node, _, _, _, off_var, phase_var) = phases[pi]
    let consumed : SubExpr = match pi {
      0 => SIntLit(0)
      _ => {
        let mut sum : SubExpr = SIntLit(0)
        let mut j = 0
        while j < pi {
          let (_, _, _, _, _, pv) = phases[j]
          sum = SBin("+", sum, SVar(pv))
          j = j + 1
        }
        sum
      }
    }
    body = SLet(
      phase_var,
      None,
      lexscan_gen_case(
        node,
        SVar(input_var),
        SBin("+", case_base, consumed),
        match lexbuf_target {
          Some(_) => SIntLit(2147483647)
          None =>
            SBin(
              "-",
              SBin("-", SPrim("%string_length", [SVar(input_var)]), case_base),
              consumed,
            )
        },
        pfx + "case" + case_index.to_string() + "_" + pi.to_string() + "_",
        loc,
        lexbuf_target,
      ),
      SLet(off_var, Some(TyInt), consumed, body),
    )
    pi = pi - 1
  }
  SLet(start_var, None, case_base, body)
}

///|
/// The `lexmatch` search driver for one unanchored case: try
/// every start from `0` to `len` (the input length) until the
/// whole phase chain matches, then bind `start_var`/`best_var`
/// and run `wrapped`. The phase chain is rebuilt per candidate
/// start via `lex_phase_chain` with a fresh `SLet` scope, so the
/// search is a plain `while` over a mutable candidate.
fn lexmatch_search(
  case_index : Int32,
  phases : Array[(ReNode, String?, Bool, Bool, String, String)],
  last_anchored_end : Bool,
  input_var : String,
  len_var : String,
  start_var : String,
  best_var : String,
  pfx : String,
  loc : @basic.Location,
  wrapped : SubExpr,
) -> SubExpr raise FrontendError {
  let cand = pfx + "cand" + case_index.to_string()
  let found = pfx + "found" + case_index.to_string()
  let try_start = pfx + "try" + case_index.to_string()
  let try_best = pfx + "trybest" + case_index.to_string()
  // One candidate attempt: the phase chain binds `try_best`
  // (and throws away its `try_start`/`off`/`phase` bindings in
  // the scope), then records a hit.
  let attempt = lex_phase_chain(
    case_index,
    phases,
    last_anchored_end,
    input_var,
    SVar(cand),
    len_var,
    try_start,
    try_best,
    pfx,
    loc,
    SSeq(
      [
        SIf(
          SBin(">=", SVar(try_best), SIntLit(0)),
          SSeq(
            [
              SAssign(found, SBoolLit(true), None),
              SAssign(start_var, SVar(cand), None),
              SAssign(best_var, SVar(try_best), None),
            ],
            SUnitLit,
          ),
          None,
        ),
        SAssign(cand, SBin("+", SVar(cand), SIntLit(1)), None),
      ],
      SUnitLit,
    ),
    None,
  )
  let search_loop = SWhile(
    SBin(
      "&&",
      SUn("!", SVar(found)),
      SBin("<=", SVar(cand), SVar(len_var)),
    ),
    attempt,
    None,
    None,
  )
  // A miss leaves `start_var`/`best_var` at their sentinel
  // values (0 / -1); bind them as `let mut` so the loop body can
  // assign the hit.
  SLetMut(
    start_var,
    Some(TyInt),
    SIntLit(0),
    SLetMut(
      best_var,
      Some(TyInt),
      SIntLit(-1),
      SLetMut(
        cand,
        Some(TyInt),
        SIntLit(0),
        SLetMut(found, None, SBoolLit(false), SSeq([search_loop], wrapped)),
      ),
    ),
  )
}

///|
/// Collect a case pattern into match phases plus alias spans.
/// A `Sequence` concatenates the phases of its parts; each
/// `Alias` records a span `(name, first_phase, last_phase)` over
/// the phases of the pattern it directly wraps (a single phase,
/// or a whole sub-sequence). Each phase is a single `ReNode`
/// with its `^`/`$` anchor flags `(anchored_start, anchored_end)`;
/// phases run left to right, each continuing at the end of the
/// previous phase's match.
fn lexscan_collect_pattern(
  pat : @syntax.RegexPattern,
  loc : @basic.Location,
) -> (Array[(ReNode, String?, Bool, Bool)], Array[(String, Int32, Int32)]) raise FrontendError {
  match pat {
    @syntax.Alias(pat~, binder~, ..) => {
      let (phases, spans) = lexscan_collect_pattern(pat, loc)
      if phases.length() == 0 {
        raise error_at(loc, "lexscan alias wraps an empty pattern in the subset")
      }
      let out_spans : Array[(String, Int32, Int32)] = []
      for span in spans {
        out_spans.push(span)
      }
      out_spans.push((binder.name, 0, phases.length() - 1))
      (phases, out_spans)
    }
    @syntax.Sequence(pat1~, pat2~, ..) => {
      let (left, left_spans) = lexscan_collect_pattern(pat1, loc)
      let (right, right_spans) = lexscan_collect_pattern(pat2, loc)
      let out : Array[(ReNode, String?, Bool, Bool)] = []
      for phase in left {
        out.push(phase)
      }
      for phase in right {
        out.push(phase)
      }
      let out_spans : Array[(String, Int32, Int32)] = []
      for (name, a, b) in left_spans {
        out_spans.push((name, a, b))
      }
      for (name, a, b) in right_spans {
        out_spans.push((name, a + left.length(), b + left.length()))
      }
      (out, out_spans)
    }
    @syntax.Literal(lit~, ..) => {
      let (node, anchored_start, anchored_end) = re_parse_scan_literal(lit, loc)
      ([(node, None, anchored_start, anchored_end)], [])
    }
    @syntax.BytesLiteral(..) =>
      raise error_at(loc, "byte regex patterns are not supported in the subset")
    @syntax.Reference(..) =>
      raise error_at(loc, "regex pattern references are not supported in the subset")
    @syntax.Alternation(..) =>
      raise error_at(
        loc, "regex alternation outside a literal is not supported in the subset",
      )
  }
}

///|
/// Generate the `SubExpr` for `scrutinee =~ re"..."`: a DFA walk
/// over the scrutinee's code units, returning whether the whole
/// string is accepted. Binder names are mangled with a counter so
/// nested `=~` expressions do not collide.
fn re_gen_match(
  scrutinee : SubExpr,
  node : ReNode,
  loc : @basic.Location,
  counter : Int32,
) -> SubExpr raise FrontendError {
  let states : Array[ReNfaState] = []
  let frag = re_build(node, states, loc)
  let accept_id = re_new_state(states, NAccept)
  re_patch(states, frag.outs, accept_id)
  let dfa = re_build_dfa(states, frag.start, loc)
  let pfx = "__re\{counter}_"
  let state_var = pfx + "state"
  let pos_var = pfx + "pos"
  let len_var = pfx + "len"
  let ok_var = pfx + "ok"
  let c_var = pfx + "c"
  let cases : Array[SubMatchCase] = []
  let mut dfa_id = 0
  while dfa_id < dfa.length() {
    let dfa_state = dfa[dfa_id]
    let mut chain : SubExpr = SBoolLit(false)
    // Build the segment chain from the last segment backwards so
    // the first segment is the outermost test.
    let mut k = dfa_state.segments.length() - 1
    while k >= 0 {
      let (lo, hi, target) = dfa_state.segments[k]
      let step : SubExpr = SSeq(
        [
          SAssign(state_var, SIntLit(target), None),
          SAssign(pos_var, SBin("+", SVar(pos_var), SIntLit(1)), None),
        ],
        SUnitLit,
      )
      let cond = SBin(
        "&&",
        SBin(">=", SVar(c_var), SIntLit(lo)),
        SBin("<=", SVar(c_var), SIntLit(hi)),
      )
      chain = SIf(cond, step, Some(chain))
      k = k - 1
    }
    let body = SIf(chain, SUnitLit, Some(SAssign(ok_var, SBoolLit(false), None)))
    cases.push({ pattern: SPIntLit(dfa_id), guard_: None, body: body })
    dfa_id = dfa_id + 1
  }
  // Defensive catch-all: a state outside the DFA table cannot be
  // reached (transitions only target discovered states), but the
  // match must be exhaustive.
  cases.push({
    pattern: SPWild,
    guard_: None,
    body: SAssign(ok_var, SBoolLit(false), None),
  })
  // Accept check: `accept[state]`, generated as a nested if-chain
  // over the accept states (DFA ids are dense in discovery order).
  let mut accept_chain : SubExpr = SBoolLit(false)
  let mut a = dfa.length() - 1
  while a >= 0 {
    if dfa[a].accept {
      accept_chain = SIf(SBin("==", SVar(state_var), SIntLit(a)), SBoolLit(true), Some(accept_chain))
    }
    a = a - 1
  }
  let loop_body = SLet(
    c_var,
    None,
    SPrim("%string_get", [scrutinee, SVar(pos_var)]),
    SMatch(SVar(state_var), cases),
  )
  let while_expr = SWhile(
    SBin(
      "&&",
      SVar(ok_var),
      SBin("<", SVar(pos_var), SVar(len_var)),
    ),
    loop_body,
    None,
    None,
  )
  let with_len = SLetMut(
    len_var,
    None,
    SPrim("%string_length", [scrutinee]),
    SLetMut(
      ok_var,
      None,
      SBoolLit(true),
      SLetMut(
        state_var,
        Some(TyInt),
        SIntLit(0),
        SLetMut(
          pos_var,
          Some(TyInt),
          SIntLit(0),
          SSeq([while_expr], SBin("&&", SVar(ok_var), accept_chain)),
        ),
      ),
    ),
  )
  with_len
}

///|
/// The leftmost-search `=~` with `before=`/`after=` bindings, as
/// the condition of an `if`: try each candidate start (only `0`
/// when `^`-anchored, via `lex_phase_chain`; otherwise a
/// `lexmatch_search` leftmost scan, with a trailing `$` enforced
/// by the phase chain) and run `then_expr` when a match is found,
/// binding each `before=`/`after=` capture to the corresponding
/// substring of the scrutinee. `else_opt` runs on a miss. The
/// capture bindings are `SLet` nodes wrapping only the then
/// branch, so they are out of scope in the else branch. The
/// scrutinee is evaluated once into `input_var`; `len_var` holds
/// its full length.
fn re_gen_search_if(
  scrutinee : SubExpr,
  node : ReNode,
  anchored_start : Bool,
  anchored_end : Bool,
  bindings : Array[(String, String)],
  then_expr : SubExpr,
  else_opt : SubExpr?,
  loc : @basic.Location,
  counter : Int32,
) -> SubExpr raise FrontendError {
  let pfx = "__re\{counter}_"
  let input_var = pfx + "input"
  let len_var = pfx + "len"
  let start_var = pfx + "start"
  let best_var = pfx + "best"
  // Bind each capture over the matched span (absolute
  // coordinates): `before` is the text from 0 to the match
  // start, `after` the text from the match end to the input
  // end.
  let mut then_body = then_expr
  let mut bi = bindings.length() - 1
  while bi >= 0 {
    let (label, name) = bindings[bi]
    let view_expr = SPrim(
      "%stringview.make",
      [
        SVar(input_var),
        match label {
          "before" => SIntLit(0)
          _ => SBin("+", SVar(start_var), SVar(best_var))
        },
        match label {
          "before" => SVar(start_var)
          _ => SVar(len_var)
        },
      ],
    )
    then_body = SLet(name, None, view_expr, then_body)
    bi = bi - 1
  }
  let hit = SIf(
    SBin(">=", SVar(best_var), SIntLit(0)),
    then_body,
    else_opt,
  )
  let off_var = pfx + "off0"
  let phase_var = pfx + "phase0"
  let phases : Array[(ReNode, String?, Bool, Bool, String, String)] = [
    (node, None, anchored_start, anchored_end, off_var, phase_var),
  ]
  let searched = if anchored_start {
    lex_phase_chain(
      0, phases, anchored_end, input_var, SIntLit(0), len_var,
      start_var, best_var, pfx, loc, hit, None,
    )
  } else {
    lexmatch_search(
      0, phases, anchored_end, input_var, len_var, start_var,
      best_var, pfx, loc, hit,
    )
  }
  SLet(
    input_var,
    None,
    scrutinee,
    SLet(
      len_var,
      None,
      SPrim("%string_length", [SVar(input_var)]),
      searched,
    ),
  )
}

fn extract_clamp_desugar2(
  recv : @syntax.Expr,
  args : @list.List[@syntax.Argument],
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> SubExpr? raise FrontendError {
  if args.length() != 2 {
    return None
  }
  let mut min_expr : SubExpr? = None
  let mut max_expr : SubExpr? = None
  for arg in args.to_array() {
    match arg.kind {
      Labelled(label) =>
        match label.name {
          "min" =>
            if min_expr.is_some() {
              raise error_at(loc, "'.clamp()' takes duplicate 'min~' argument in the subset")
            } else {
              min_expr = Some(extract_expr(arg.value, ctx))
            }
          "max" =>
            if max_expr.is_some() {
              raise error_at(loc, "'.clamp()' takes duplicate 'max~' argument in the subset")
            } else {
              max_expr = Some(extract_expr(arg.value, ctx))
            }
          other =>
            raise error_at(
              loc, "'.clamp()' does not take a '\{other}~' argument in the subset",
            )
        }
      _ => return None
    }
  }
  match (min_expr, max_expr) {
    (Some(min_value), Some(max_value)) => {
      let receiver = extract_expr(recv, ctx)
      let min_name = fresh_clamp_bound_name(ctx, "min")
      let max_name = fresh_clamp_bound_name(ctx, "max")
      // Bind the receiver once into a hidden name: the chain
      // references it in both comparisons and the fallback
      // branch, and a non-trivial receiver must not be
      // re-evaluated. `guard! min <= max` precedes the chain,
      // exactly like the core declarations: a violated
      // precondition aborts.
      let self_name = fresh_clamp_bound_name(ctx, "self")
      Some(
        SLet(
          self_name,
          None,
          receiver,
          SLet(
            min_name,
            None,
            min_value,
            SLet(
              max_name,
              None,
              max_value,
              SIf(
                SBin("<=", SVar(min_name), SVar(max_name)),
                SIf(
                  SBin("<", SVar(self_name), SVar(min_name)),
                  SVar(min_name),
                  Some(
                    SIf(
                      SBin(">", SVar(self_name), SVar(max_name)),
                      SVar(max_name),
                      Some(SVar(self_name)),
                    ),
                  ),
                ),
                Some(SPrim("%abort", [SStringLit(guard_bang_message())])),
              ),
            ),
          ),
        ),
      )
    }
    _ => None
  }
}

///|
fn extract_expr(
  expr : @syntax.Expr,
  ctx : ExtractCtx,
) -> SubExpr raise FrontendError {
  match expr {
    Constant(c~, loc~) =>
      match c {
        Int(text) =>
          parse_plain_int_literal(text) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
        Int64(text) => {
          let value = parse_int64_literal(text) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          SInt64Lit(value)
        }
        UInt(text) => {
          let value = parse_uint_literal(text) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          SUIntLit(value)
        }
        UInt64(text) => {
          let value = parse_uint64_literal(text) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          SUInt64Lit(value)
        }
        Float(text) => {
          let value = parse_float_literal(text) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          SFloatLit(value)
        }
        Double(text) => {
          let value = parse_double_literal(text) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          SDoubleLit(value)
        }
        Bool(value) => SBoolLit(value)
        String(text) => SStringLit(decode_string_literal(text, loc))
        Byte(text) => {
          let value = decode_byte_literal(text, loc) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          SByteLit(value)
        }
        Char(text) => {
          let value = decode_char_literal(text, loc) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          SCharLit(value)
        }
        Bytes(text) => {
          let bytes = decode_bytes_literal(text, loc) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          SBytesLit(bytes)
        }
        Regex(text) =>
          raise error_at(
            loc, "regex literals are only supported in 'expr =~ re\"...\"' in the subset",
          )
        BytesRegex(text) =>
          raise error_at(
            loc, "bytes regex literals are not supported in the subset",
          )
        BigInt(text) => parse_plain_int_literal(text) catch {
          FrontendError(message) => raise error_at(loc, message)
        }
        _ =>
          raise error_at(
            loc, "only integer, byte, bytes, char, boolean and string literals are supported in the subset",
          )
      }
    Ident(id~, loc~) => {
      let _ = loc
      match id.name {
        Ident(name~) => SVar(resolve_value_name(ctx, name))
        Dot(pkg~, id~) => SVar(resolve_qualified_name(ctx, pkg, id, loc))
        _ =>
          raise error_at(
            id.loc,
            "qualified identifiers are not supported in the subset",
          )
      }
    }
    Apply(func~, args~, loc~) => {
      let (arguments, labelled) = extract_call_args(args, loc, ctx)
      // Labelled/optional arguments only make sense on a named
      // function or method declaration, whose signature typecheck
      // can resolve. Fixed-shape builtin spellings below keep
      // their positional checks; anything else with a labelled
      // argument routes to `SLabelledCall` (the callee's own
      // shape is re-examined there by name).
      match func {
        Ident(id~, ..) => {
          // Qualified call `@alias.name(args...)`: the parser
          // reports `Dot(alias, name)`; rewrite to the mangled
          // imported name (`alias__name`) so typecheck/lowering
          // resolve it against the merged function table. Bare
          // `using`-bound names rewrite the same way. The
          // prelude-injected `builtin` package is never merged
          // from source, so its `fail` spelling (core
          // `pub fn[T] fail(StringView, loc~ : SourceLoc) -> T
          // raise Failure`) desugars to a `%fail` prim here: the
          // message is printed and the program traps, and the
          // `loc~` argument is dropped (the subset has no
          // source-location values).
          match id.name {
            Dot(pkg~, id~) =>
              if pkg == "builtin" && id == "fail" {
                if arguments.length() != 1 {
                  raise error_at(
                    loc, "'@builtin.fail' takes exactly one message argument in the subset",
                  )
                }
                for (label, _, _) in labelled {
                  if label != "loc" {
                    raise error_at(
                      loc,
                      "'@builtin.fail' does not take a '\{label}~' argument in the subset",
                    )
                  }
                }
                return SPrim("%fail", arguments)
              }
            _ => ()
          }
          let name = match id.name {
            Dot(pkg~, id~) => resolve_qualified_name(ctx, pkg, id, loc)
            Ident(name~) => resolve_using_name(ctx, name)
            _ =>
              raise error_at(
                loc, "qualified identifiers are not supported in the subset",
              )
          }
          if name == "inspect" || name == "debug_inspect" ||
            name == "debug__debug_inspect" {
            // `inspect(value)` prints the value; `inspect(value,
            // content="expected")` asserts the Show formatting.
            // `debug_inspect` (core `debug/debug.mbt`) is the
            // `&Debug` analogue: its `to_repr` rendering agrees
            // with `Show` on the subset's scalar/container types
            // (integers, floats, bool, char, string, bytes, and
            // arrays of those), so it lowers through the same
            // `SInspect` node. Checked before the labelled-call
            // early return below: `content~` is an `SInspect`
            // argument, not a `SLabelledCall` parameter.
            if arguments.length() != 1 {
              raise error_at(
                loc, "'inspect' takes exactly one positional argument in the subset",
              )
            }
            // `content~` is an ordinary `String` expression
            // (a literal in most call sites, but a computed
            // string is accepted too); typecheck requires it
            // to be a `String`.
            let mut content : SubExpr? = None
            for (label_name, label_value, _) in labelled {
              if label_name != "content" {
                raise error_at(
                  loc, "'inspect' argument must be labelled 'content~' in the subset",
                )
              }
              match content {
                Some(_) =>
                  raise error_at(
                    loc, "'inspect' takes at most one 'content~' argument in the subset",
                  )
                None => content = Some(label_value)
              }
            }
            SInspect(arguments[0], content)
          } else if labelled.length() != 0 {
            return SLabelledCall(name, arguments, labelled)
          } else if name == "resume" {
            match arguments.length() {
              0 => SResume(None)
              1 => SResume(Some(arguments[0]))
              _ => raise error_at(loc, "'resume' takes at most one argument")
            }
          } else if name == "~+" {
            if arguments.length() != 1 {
              raise error_at(
                loc, "internal error: '~+' call without exactly one argument",
              )
            }
            // The parser represents unary `+x` as an internal `~+` call (see
            // `make_uplus` in the parser); surface it as a unary expression.
            SUn("+", arguments[0])
          } else if name == "__mb_handle" {
            extract_handle_call(arguments, loc)
          } else if name == "__mb_clause" {
            extract_mb_clause(arguments, loc)
          } else if name == "debug_assert" {
            // Core `debug_assert(thunk)` (builtin, never merged):
            // debug builds trap when the thunk returns false,
            // release builds drop it. The subset has no build-mode
            // distinction, so keep the debug behaviour: assert the
            // thunk's Bool result through the `SAssertTrue` path.
            if arguments.length() != 1 {
              raise error_at(
                loc, "'debug_assert' takes exactly one argument in the subset",
              )
            }
            SAssertTrue(SCallExpr(arguments[0], []))
          } else if name == "println" || name == "print" {
            if arguments.length() != 1 {
              raise error_at(
                loc, "'{name}' takes exactly one argument in the subset",
              )
            }
            SPrint(arguments[0], name == "println")
          } else if name == "assert_eq" {
            if arguments.length() != 2 {
              raise error_at(
                loc, "'assert_eq' takes exactly two arguments in the subset",
              )
            }
            SAssertEq(arguments[0], arguments[1])
          } else if name == "assert_true" {
            if arguments.length() != 1 {
              raise error_at(
                loc, "'assert_true' takes exactly one argument in the subset",
              )
            }
            SAssertTrue(arguments[0])
          } else if name == "assert_false" {
            if arguments.length() != 1 {
              raise error_at(
                loc, "'assert_false' takes exactly one argument in the subset",
              )
            }
            SAssertFalse(arguments[0])
          } else if name == "parse_int" {
            if arguments.length() != 1 {
              raise error_at(
                loc, "'parse_int' takes exactly one argument in the subset",
              )
            }
            SParseInt(arguments[0])
          } else if name == "parse_int64" {
            if arguments.length() != 1 {
              raise error_at(
                loc, "'parse_int64' takes exactly one argument in the subset",
              )
            }
            SParseInt64(arguments[0])
          } else if name == "parse_uint" {
            if arguments.length() != 1 {
              raise error_at(
                loc, "'parse_uint' takes exactly one argument in the subset",
              )
            }
            SParseUInt(arguments[0])
          } else if name == "parse_uint64" {
            if arguments.length() != 1 {
              raise error_at(
                loc, "'parse_uint64' takes exactly one argument in the subset",
              )
            }
            SParseUInt64(arguments[0])
          } else if name == "parse_double" {
            if arguments.length() != 1 {
              raise error_at(
                loc, "'parse_double' takes exactly one argument in the subset",
              )
            }
            SParseDouble(arguments[0])
          } else if name == "getenv" {
            if arguments.length() != 1 {
              raise error_at(
                loc, "'getenv' takes exactly one argument in the subset",
              )
            }
            SGetenv(arguments[0])
          } else if name == "setenv" {
            if arguments.length() != 2 {
              raise error_at(
                loc, "'setenv' takes exactly two arguments in the subset",
              )
            }
            SSetenv(arguments[0], arguments[1])
          } else if name == "unsetenv" {
            if arguments.length() != 1 {
              raise error_at(
                loc, "'unsetenv' takes exactly one argument in the subset",
              )
            }
            SUnsetenv(arguments[0])
          } else if name == "read_file" {
            if arguments.length() != 1 {
              raise error_at(
                loc, "'read_file' takes exactly one argument in the subset",
              )
            }
            SFileRead(arguments[0])
          } else if name == "write_file" {
            if arguments.length() != 2 {
              raise error_at(
                loc, "'write_file' takes exactly two arguments in the subset",
              )
            }
            SFileWrite(arguments[0], arguments[1])
          } else if name == "file_exists" {
            if arguments.length() != 1 {
              raise error_at(
                loc, "'file_exists' takes exactly one argument in the subset",
              )
            }
            SFileExists(arguments[0])
          } else if name == "Byte" {
            if arguments.length() != 1 {
              raise error_at(
                loc, "'Byte' takes exactly one argument in the subset",
              )
            }
            SByteConv(arguments[0])
          } else if name == "HashMap" || name == "Map" {
            // Core `hashmap.HashMap::HashMap` / `from_array`: one
            // array literal argument of `(key, value)` tuples. `Map`
            // is core's builtin alias for the same map.
            if arguments.length() != 1 {
              raise error_at(
                loc, "'\{name}' takes exactly one argument in the subset",
              )
            }
            SHashMapNew(arguments[0])
          } else if name == "HashSet" {
            // Core `hashset.HashSet::HashSet` / `from_array`: one
            // array literal argument.
            if arguments.length() != 1 {
              raise error_at(
                loc, "'HashSet' takes exactly one argument in the subset",
              )
            }
            SHashSetNew(arguments[0])
          } else {
            SCall(name, arguments)
          }
        }
        _ =>
          match func {
            Constr(constr~, ..) => {
              // A capitalized bare call `TypeName(args...)` whose
              // spelling is a declared `Type::TypeName` associated
              // function (e.g. `StringBuilder(capacity=16)`, parsed
              // as a constructor because the name is capitalized)
              // routes to the extracted declaration like the
              // `TypeName::TypeName` spelling, instead of falling
              // through to an enum-variant construction. The check
              // is on the bare receiver spelling, which the
              // `builtin_methods` index uses for every
              // `Type::method` declaration.
              let is_bare_ctor = match constr.extra_info {
                @syntax.NoExtraInfo => true
                _ => false
              }
              if is_bare_ctor &&
                ctx.builtin_methods.contains(
                  constr.name.name + "::" + constr.name.name,
                ) {
                if labelled.length() != 0 {
                  return SLabelledCall(
                    ctx.builtin_methods
                    .get(constr.name.name + "::" + constr.name.name)
                    .unwrap(),
                    arguments,
                    labelled,
                  )
                }
                return SCall(
                  ctx.builtin_methods
                  .get(constr.name.name + "::" + constr.name.name)
                  .unwrap(),
                  arguments,
                )
              }
              // A `@pkg.Variant(args...)` construction (`@ref.Ref(0)`)
              // parses as `Package(pkg)`; a `Type::Type` constructor
              // declaration of that package owns the spelling when
              // the variant name equals the type name. The import
              // pre-scan seeds the mangled `alias__Type::Type` key.
              match constr.extra_info {
                @syntax.Package(pkg) =>
                  if pkg != "builtin" {
                    let ctor_key =
                      pkg + "__" + constr.name.name + "::" + constr.name.name
                    if ctx.builtin_methods.contains(ctor_key) {
                      let internal = ctx.builtin_methods.get(ctor_key).unwrap()
                      if labelled.length() != 0 {
                        return SLabelledCall(internal, arguments, labelled)
                      }
                      return SCall(internal, arguments)
                    }
                  }
                _ => ()
              }
              // `TypeName::Variant(args)` / `@alias.Enum::Variant(args)`
              // carry the enum type in `extra_info`: the variant
              // resolves in the namespace of the resolved type name
              // (`@alias.Enum` -> `alias__Variant`). A bare
              // `Variant(args)` keeps its spelling: inside an
              // imported package it is prefixed like the declaration;
              // in the importing package a `using @pkg { Variant }`
              // binding is rewritten to the mangled name later, once
              // the imported surface is known, and an unbound bare
              // name resolves against the local namespace.
              let variant_name = match constr.extra_info {
                TypeName(type_name) =>
                  variant_name_for_type(
                    resolve_type_name(type_name.name, ctx, type_name.loc),
                    constr.name.name,
                  )
                TypeNameWithConstrPackage(type_name~, pkg~) => {
                  let _ = pkg
                  variant_name_for_type(
                    resolve_type_name(type_name.name, ctx, type_name.loc),
                    constr.name.name,
                  )
                }
                Package(pkg) =>
                  resolve_qualified_variant(ctx, pkg, constr.name.name, loc)
                _ => prefix_variant_name(constr.name.name, ctx)
              }
              // A `Type::method` declaration whose method name is
              // capitalized (`StringBuilder::StringBuilder`) is
              // parsed as a constructor, not a `Method`; when the
              // spelling is a declared builtin-receiver method,
              // route to the extracted function like the `Method`
              // arm does, instead of treating it as an enum variant.
              match constr.extra_info {
                TypeName(type_name) => {
                  let type_name_str = extract_long_ident(type_name.name) catch {
                    FrontendError(_) => ""
                  }
                  match
                    ctx.builtin_methods.get(
                      builtin_receiver_key(type_name_str) +
                      "::" +
                      constr.name.name,
                    ) {
                    Some(internal) => return SCall(internal, arguments)
                    None => ()
                  }
                  // A qualified `@alias.Type::Type(args...)`
                  // constructor (`@ref.Ref(42)`) parses as `TypeName`
                  // with the package dropped from the key above; the
                  // import pre-scan seeded the mangled
                  // `alias__Type::Type` key, which owns the spelling.
                  match
                    ctx.builtin_methods.get(
                      type_name_str + "::" + constr.name.name,
                    ) {
                    Some(internal) => return SCall(internal, arguments)
                    None => ()
                  }
                }
                // Core `Iter(f, size_hint=...)` parses as `Constr`
                // with `NoExtraInfo` (the builtin `Iter::Iter`
                // declaration is never merged, so the
                // `builtin_methods` lookup below misses it and the
                // call would fall through to enum construction).
                // Desugar to `SIterConstr`, like the reverse-pipe
                // `Iter(...) < | next` form.
                NoExtraInfo if constr.name.name == "Iter" => {
                  if arguments.length() != 1 {
                    raise error_at(
                      loc,
                      "'Iter' takes exactly one positional argument in the subset, got \{arguments.length()}",
                    )
                  }
                  let mut size_hint : SubExpr? = None
                  for (label_name, label_value, _) in labelled {
                    if label_name != "size_hint" {
                      raise error_at(
                        loc,
                        "'Iter' does not take a '\{label_name}~' argument in the subset",
                      )
                    }
                    if size_hint is Some(_) {
                      raise error_at(
                        loc, "'Iter' takes at most one 'size_hint~' argument in the subset",
                      )
                    }
                    size_hint = Some(label_value)
                  }
                  return SIterConstr(size_hint, arguments[0])
                }
                // A bare capitalized call (`Adler32()`, `StringBuilder()`)
                // parses as `Constr` with `NoExtraInfo`, not as a
                // `Type::method` — but a declared zero-parameter
                // `Type::Type()` constructor on a builtin receiver is
                // still a function call, not an enum variant. When the
                // constructor's own name matches a declared method
                // whose receiver is the same spelling, route to it;
                // otherwise fall through to enum construction.
                NoExtraInfo =>
                  match
                    ctx.builtin_methods.get(
                      constr.name.name + "::" + constr.name.name,
                    ) {
                    // A `Type::Type(args...)` constructor declaration
                    // (a bare capitalized call, e.g. `Ref(42)` /
                    // `Hasher(seed=...)`) is a function call, not an
                    // enum variant, whatever its arity: the qualified
                    // `Type::Type` declaration is the only owner of
                    // that spelling.
                    Some(internal) => return SCall(internal, arguments)
                    None => ()
                  }
                // A `@pkg.Variant(args...)` construction (`@ref.Ref(x)`)
                // parses as `Package(pkg)`; a `Type::Type` constructor
                // declaration of that package owns the spelling when
                // the variant name equals the type name, seeded under
                // the mangled key by the import pre-scan.
                Package(pkg) =>
                  if constr.name.name == variant_name {
                    match
                      ctx.builtin_methods.get(
                        pkg + "__" + constr.name.name + "::" +
                        constr.name.name,
                      ) {
                      Some(internal) => return SCall(internal, arguments)
                      None => ()
                    }
                  }
                _ => ()
              }
              // A `#valtype` tuple struct construction
              // (`Umul128(lo, hi)`) degrades to the plain tuple
              // literal of the same arity: the declaration was
              // registered in `ctx.valtype_tuples`, so a use with
              // the wrong arity is rejected here rather than
              // mis-typed as an enum construction.
              if ctx.valtype_tuples.contains(variant_name) {
                let arity = ctx.valtype_tuples
                  .get(variant_name)
                  .unwrap()
                  .length()
                if arguments.length() != arity {
                  raise error_at(
                    loc,
                    "'\{constr.name.name}' takes exactly \{arity} argument(s) in the subset",
                  )
                }
                STupleLit(arguments)
              } else if (match ctx.tuple_structs.get(variant_name) {
                  Some(_) => true
                  None => false
                }) {
                // Positional struct construction (`Pair(3, 4)` /
                // `Meters(42)`): desugar to a struct literal with
                // positional field names, matching the synthetic
                // fields `extract_struct_decl` registered. Generic
                // instantiations infer from the field values via
                // the ordinary `SStructLit` path.
                let arity = ctx.tuple_structs.get(variant_name).unwrap()
                if arguments.length() != arity {
                  raise error_at(
                    loc,
                    "'\{constr.name.name}' takes exactly \{arity} argument(s) in the subset",
                  )
                }
                let fields : Array[(String, SubExpr)] = []
                let mut index = 0
                for argument in arguments {
                  fields.push((index.to_string(), argument))
                  index = index + 1
                }
                SStructLit(variant_name, fields)
              } else if constr.name.name == "Byte" {
                // The parser treats capitalized calls as constructors
                // (see above); `Byte(x)` is the `Int32::to_byte`
                // conversion, like the `Ident` arm's `Byte` case.
                if arguments.length() != 1 {
                  raise error_at(
                    loc, "'Byte' takes exactly one argument in the subset",
                  )
                }
                SByteConv(arguments[0])
              } else if constr.name.name == "UInt16" {
                // `UInt16(x)` is the identity constructor (core
                // `builtin/uint16_char.mbt`): a `UInt16` argument
                // passes through, a `Char`/`Int32` argument
                // truncates to 16 bits. Both go through the
                // `.to_uint16()` prim dispatch.
                if arguments.length() != 1 {
                  raise error_at(
                    loc, "'UInt16' takes exactly one argument in the subset",
                  )
                }
                SMethodCall(arguments[0], "to_uint16", [], [])
              } else if constr.name.name == "UInt64" {
                // `UInt64(x)` is the identity constructor (core
                // `builtin/uint64.mbt`): a `UInt64` argument passes
                // through, a narrower integer argument widens. Both
                // go through the `.to_uint64()` prim dispatch.
                if arguments.length() != 1 {
                  raise error_at(
                    loc, "'UInt64' takes exactly one argument in the subset",
                  )
                }
                SMethodCall(arguments[0], "to_uint64", [], [])
              } else if (constr.name.name == "HashMap" ||
                  constr.name.name == "HashSet" ||
                  constr.name.name == "Map") &&
                arguments.length() == 1 &&
                (match arguments[0] {
                  SArrayLit(_) => true
                  _ => false
                }) {
                // `HashMap([...])` / `HashSet([...])` / `Map([...])`
                // constructors (the parser treats capitalized calls
                // as constructors; the `Ident` arm above is never
                // reached for them). `Map` is core's builtin alias
                // for the same parallel-arrays map, so it lowers to
                // the identical `SHashMapNew`. The literal-seed
                // guard keeps an enum variant of the same spelling
                // (`Map(xs)` in `debug`'s `Repr` enum, built from a
                // computed array) on the enum-construction path
                // below: a map constructor in the subset only ever
                // takes a literal seed.
                if constr.name.name == "HashSet" {
                  SHashSetNew(arguments[0])
                } else {
                  SHashMapNew(arguments[0])
                }
              } else if constr.name.name == "StringBuilder" {
                // The builtin `StringBuilder` constructor is spelled
                // bare (`StringBuilder()` / `StringBuilder(capacity=5)`)
                // but parses as a constructor; route it to the
                // synthesized qualified declaration instead of an
                // enum variant.
                match labelled {
                  [] => SCall("StringBuilder::StringBuilder", arguments)
                  _ =>
                    SLabelledCall(
                      "StringBuilder::StringBuilder", arguments, labelled,
                    )
                }
              } else {
                // `Variant(args...)` or `TypeName::Variant(args...)`
                // enum construction. Labelled/optional arguments
                // stay attached so typecheck can match them by name
                // against the variant's declared labels (a
                // positional-only variant rejects them).
                SEnumConstr(variant_name, arguments, labelled)
              }
            }
            Method(type_name~, method_name~, ..) => {
              // A `#intrinsic` declaration of this package (e.g.
              // `Array::length`) is callable in its `Type::method`
              // spelling: route to the synthesized function (the
              // instance key resolves the generic form at
              // typecheck, exactly like a bare call).
              let (type_name, qualified_pkg) = match type_name.name {
                Dot(pkg~, id~) => (id, Some(pkg))
                Ident(name~) => (name, None)
                _ =>
                  raise error_at(
                    loc, "qualified identifiers are not supported in the subset",
                  )
              }
              // A qualified `@alias.Type::method` call indexes the
              // bare `Type::method` spelling: the declaring
              // package's `builtin_methods` / `intrinsic_methods`
              // tables are keyed by the bare receiver name.
              let bare_receiver = builtin_receiver_key(type_name)
              match
                ctx.intrinsic_methods.get(
                  bare_receiver + "::" + method_name.name,
                ) {
                Some(internal) => return SCall(internal, arguments)
                None => ()
              }
              // An ordinary `Type::method` declaration on a builtin
              // receiver of this package (e.g. `Bool::to_int`,
              // `Int32::abs`): route to the extracted function with
              // the receiver value as the first argument, exactly
              // like the dot spelling. This takes precedence over
              // the constructor fallbacks below for the same
              // spelling (e.g. a declared `Bytes::from_array`).
              match
                ctx.builtin_methods.get(bare_receiver + "::" + method_name.name) {
                Some(internal) => return SCall(internal, arguments)
                None => ()
              }
              // An intrinsic `Type::method` on a scalar receiver
              // whose declaration lives in another package (e.g.
              // `Int16::to_int` from `int16`, called bare from an
              // importing test): the prim table covers the dot
              // spelling, and the qualified form lowers to the
              // same `SPrim` with the receiver as first argument.
              match primitive_method_prim(bare_receiver, method_name.name) {
                Some((prim, arg_tys, _)) =>
                  if labelled.length() != 0 ||
                    arguments.length() != arg_tys.length() + 1 {
                    raise error_at(
                      loc,
                      "qualified '\{bare_receiver}::\{method_name.name}' takes exactly \{arg_tys.length() + 1} positional argument(s) in the subset",
                    )
                  } else {
                    return SPrim(prim, arguments)
                  }
                None => ()
              }
              // A `Type::method` declaration of an imported package,
              // spelled `@alias.Type::method` in the importing
              // package's bodies. The `Dot(pkg, id)` head above was
              // folded to the bare type name, so the imported index
              // (filled by `check_program_with_imports` once the
              // import surfaces are resolved) is keyed by
              // `alias__Type::method`; try each direct import alias
              // in turn. Bare local `Type::method` spellings keep
              // the constructor fallbacks below.
              match qualified_pkg {
                Some(alias_) =>
                  match
                    ctx.imported_methods.get(
                      alias_ + "__" + type_name + "::" + method_name.name,
                    ) {
                    Some(internal) => return SCall(internal, arguments)
                    None => ()
                  }
                None => ()
              }
              // `Bytes::make` / `Bytes::from_array` -- core
              // constructors on the `Bytes` type (not effect
              // operations).
              if bare_receiver == "Bytes" {
                match method_name.name {
                  "make" => {
                    if arguments.length() != 2 {
                      raise error_at(
                        loc, "'Bytes::make' takes exactly two arguments in the subset",
                      )
                    }
                    SBytesMake(arguments[0], arguments[1])
                  }
                  "from_array" => {
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'Bytes::from_array' takes exactly one argument in the subset",
                      )
                    }
                    SBytesFromArray(arguments[0])
                  }
                  "from_iter" => {
                    // Core `Bytes::from_iter(iter)` is
                    // `Bytes::from_array(iter.collect())`.
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'Bytes::from_iter' takes exactly one argument in the subset",
                      )
                    }
                    SBytesFromArray(SIterCollect(arguments[0]))
                  }
                  "makei" => {
                    if arguments.length() != 2 {
                      raise error_at(
                        loc, "'Bytes::makei' takes exactly two arguments in the subset",
                      )
                    }
                    SBytesMakei(arguments[0], arguments[1])
                  }
                  _ =>
                    raise error_at(
                      loc,
                      "unsupported 'Bytes::\{method_name.name}' in the subset",
                    )
                }
              } else if bare_receiver == "HashMap" || bare_receiver == "Map" {
                // `Map` is core's builtin alias for the same parallel
                // arrays map (`builtin/linked_hash_map.mbt`), so
                // `Map::from_iter` lowers to the identical
                // `SHashMapFromIter` as `HashMap::from_iter`.
                match method_name.name {
                  "from_iter" => {
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'\{bare_receiver}::from_iter' takes exactly one argument in the subset",
                      )
                    }
                    SHashMapFromIter(arguments[0])
                  }
                  _ =>
                    raise error_at(
                      loc,
                      "unsupported '\{bare_receiver}::\{method_name.name}' in the subset",
                    )
                }
              } else if bare_receiver == "FixedArray" {
                match method_name.name {
                  "make" => {
                    if arguments.length() != 2 {
                      raise error_at(
                        loc, "'FixedArray::make' takes exactly two arguments in the subset",
                      )
                    }
                    SFixedArrayMake(arguments[0], arguments[1])
                  }
                  "makei" => {
                    if arguments.length() != 2 {
                      raise error_at(
                        loc, "'FixedArray::makei' takes exactly two arguments in the subset",
                      )
                    }
                    SFixedArrayMakei(arguments[0], arguments[1])
                  }
                  "unsafe_make_uninit_bytes" => {
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'FixedArray::unsafe_make_uninit_bytes' takes exactly one argument in the subset",
                      )
                    }
                    SUninitBytesMake(arguments[0])
                  }
                  "from_array" => {
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'FixedArray::from_array' takes exactly one argument in the subset",
                      )
                    }
                    SFixedArrayFromArray(arguments[0])
                  }
                  "from_iter" => {
                    // Core `FixedArray::from_iter(iter)` is
                    // `FixedArray::from_array(iter.collect())`.
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'FixedArray::from_iter' takes exactly one argument in the subset",
                      )
                    }
                    SFixedArrayFromArray(SIterCollect(arguments[0]))
                  }
                  "unsafe_blit" => {
                    // Core `FixedArray::unsafe_blit` (`%fixedarray.copy`):
                    // unchecked memmove-style bulk copy.
                    if arguments.length() != 5 {
                      raise error_at(
                        loc, "'FixedArray::unsafe_blit' takes exactly five arguments in the subset",
                      )
                    }
                    SFixedArrayCopy(
                      arguments[0],
                      arguments[1],
                      arguments[2],
                      arguments[3],
                      arguments[4],
                    )
                  }
                  "blit_to" => {
                    // Core `FixedArray::blit_to(self, dst, len~,
                    // src_offset~?, dst_offset~?)`: the qualified
                    // spelling of the dot form above.
                    let mut src : SubExpr? = None
                    let mut dst : SubExpr? = None
                    let mut len : SubExpr? = None
                    let mut src_offset : SubExpr? = None
                    let mut dst_offset : SubExpr? = None
                    for arg in args.to_array() {
                      match arg.kind {
                        Positional =>
                          match (src, dst) {
                            (None, _) =>
                              src = Some(extract_expr(arg.value, ctx))
                            (_, None) =>
                              dst = Some(extract_expr(arg.value, ctx))
                            _ =>
                              raise error_at(
                                loc, "'FixedArray::blit_to' takes exactly two positional arguments in the subset",
                              )
                          }
                        Labelled(label) =>
                          match label.name {
                            "len" => len = Some(extract_expr(arg.value, ctx))
                            "src_offset" =>
                              src_offset = Some(extract_expr(arg.value, ctx))
                            "dst_offset" =>
                              dst_offset = Some(extract_expr(arg.value, ctx))
                            _ =>
                              raise error_at(
                                loc,
                                "'FixedArray::blit_to' only takes 'len~', 'src_offset~' and 'dst_offset~' labelled arguments in the subset, got '\{label.name}~'",
                              )
                          }
                        _ =>
                          raise error_at(
                            loc, "labelled/optional arguments are not supported in the subset",
                          )
                      }
                    }
                    match (src, dst, len) {
                      (Some(src_expr), Some(dst_expr), Some(len_expr)) =>
                        SFixedArrayCopy(
                          dst_expr,
                          match dst_offset {
                            Some(offset) => offset
                            None => SIntLit(0)
                          },
                          src_expr,
                          match src_offset {
                            Some(offset) => offset
                            None => SIntLit(0)
                          },
                          len_expr,
                        )
                      _ =>
                        raise error_at(
                          loc, "'FixedArray::blit_to' requires two positional arguments and 'len~' in the subset",
                        )
                    }
                  }
                  "is_sorted" => {
                    // Core `FixedArray::is_sorted(arr)`
                    // (core `builtin/array_sort.mbt`): delegates to
                    // the `ArrayView` form, i.e. every adjacent
                    // pair satisfies `prev <= next` under the
                    // element `Compare` order. Lowered as an
                    // adjacent-pair scan over the `FixedArray`
                    // payload restricted to the sortable scalar
                    // element set (the same set `sort` accepts).
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'FixedArray::is_sorted' takes exactly one argument in the subset",
                      )
                    }
                    SIsSorted(arguments[0])
                  }
                  "make_and_blit" => {
                    // Core `FixedArray::make_and_blit(src,
                    // allocate_len~, init~, len~,
                    // src_offset~=0, dst_offset~=0)`: allocate a
                    // fresh `FixedArray[allocate_len]` filled with
                    // `init`, then blit `len` elements from `src`
                    // into it. Unlike the unsafe spellings the
                    // bounds are checked first (both ranges fit,
                    // all sizes non-negative). The source is the
                    // only positional argument; `allocate_len`,
                    // `init` and `len` are required labelled
                    // arguments, `src_offset` and `dst_offset`
                    // are optional labelled arguments defaulting
                    // to `0`. Duplicated or unknown labels keep
                    // the rejection.
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'FixedArray::make_and_blit' takes exactly one positional source argument in the subset",
                      )
                    }
                    let mut allocate_len : SubExpr? = None
                    let mut init : SubExpr? = None
                    let mut len : SubExpr? = None
                    let mut src_offset : SubExpr? = None
                    let mut dst_offset : SubExpr? = None
                    for (label, value, is_option) in labelled {
                      match label {
                        "allocate_len"
                        | "init"
                        | "len"
                        | "src_offset"
                        | "dst_offset" =>
                          if is_option {
                            raise error_at(
                              loc,
                              "'FixedArray::make_and_blit' does not take optional '\{label}?' arguments in the subset",
                            )
                          } else {
                            match label {
                              "allocate_len" =>
                                if allocate_len is Some(_) {
                                  raise error_at(
                                    loc, "duplicate 'allocate_len~' argument for 'FixedArray::make_and_blit' in the subset",
                                  )
                                } else {
                                  allocate_len = Some(value)
                                }
                              "init" =>
                                if init is Some(_) {
                                  raise error_at(
                                    loc, "duplicate 'init~' argument for 'FixedArray::make_and_blit' in the subset",
                                  )
                                } else {
                                  init = Some(value)
                                }
                              "len" =>
                                if len is Some(_) {
                                  raise error_at(
                                    loc, "duplicate 'len~' argument for 'FixedArray::make_and_blit' in the subset",
                                  )
                                } else {
                                  len = Some(value)
                                }
                              "src_offset" =>
                                if src_offset is Some(_) {
                                  raise error_at(
                                    loc, "duplicate 'src_offset~' argument for 'FixedArray::make_and_blit' in the subset",
                                  )
                                } else {
                                  src_offset = Some(value)
                                }
                              _ =>
                                if dst_offset is Some(_) {
                                  raise error_at(
                                    loc, "duplicate 'dst_offset~' argument for 'FixedArray::make_and_blit' in the subset",
                                  )
                                } else {
                                  dst_offset = Some(value)
                                }
                            }
                          }
                        _ =>
                          raise error_at(
                            loc,
                            "'FixedArray::make_and_blit' does not take a '\{label}~' argument in the subset",
                          )
                      }
                    }
                    match (allocate_len, init, len) {
                      (Some(allocate_len), Some(init), Some(len)) =>
                        SFixedArrayMakeAndBlit(
                          arguments[0],
                          allocate_len,
                          init,
                          len,
                          match src_offset {
                            Some(offset) => offset
                            None => SIntLit(0)
                          },
                          match dst_offset {
                            Some(offset) => offset
                            None => SIntLit(0)
                          },
                        )
                      _ =>
                        raise error_at(
                          loc, "'FixedArray::make_and_blit' requires 'allocate_len~', 'init~' and 'len~' arguments in the subset",
                        )
                    }
                  }
                  _ =>
                    raise error_at(
                      loc,
                      "unsupported 'FixedArray::\{method_name.name}' in the subset",
                    )
                }
              } else if bare_receiver == "Array" {
                match method_name.name {
                  "unsafe_make_uninit" => {
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'Array::unsafe_make_uninit' takes exactly one argument in the subset",
                      )
                    }
                    SArrayMakeUninit(arguments[0])
                  }
                  "makei" => {
                    if arguments.length() != 2 {
                      raise error_at(
                        loc, "'Array::makei' takes exactly two arguments in the subset",
                      )
                    }
                    SArrayMakei(arguments[0], arguments[1])
                  }
                  "from_fixed_array" => {
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'Array::from_fixed_array' takes exactly one argument in the subset",
                      )
                    }
                    SArrayFromFixedArray(arguments[0])
                  }
                  "unsafe_blit" => {
                    // Core `Array::unsafe_blit` (`builtin/array_block.mbt`):
                    // reads `dst.buffer().0` / `src.buffer().0` and
                    // delegates to `FixedArray::unsafe_blit` — no
                    // growth or reallocation, and the source must
                    // also be an `Array` (checked at typecheck).
                    // Five positional arguments in declaration order
                    // (dst, dst_offset, src, src_offset, len); the
                    // same `SFixedArrayCopy` node the
                    // `%fixedarray.copy` intrinsic spelling lowers
                    // through.
                    if arguments.length() != 5 {
                      raise error_at(
                        loc, "'Array::unsafe_blit' takes exactly five arguments in the subset",
                      )
                    }
                    SFixedArrayCopy(
                      arguments[0],
                      arguments[1],
                      arguments[2],
                      arguments[3],
                      arguments[4],
                    )
                  }
                  _ =>
                    raise error_at(
                      loc,
                      "unsupported 'Array::\{method_name.name}' in the subset",
                    )
                }
              } else if bare_receiver == "UninitializedArray" {
                // Core `UninitializedArray::make` (`%fixedarray.make_uninit`),
                // `unsafe_blit` / `unsafe_make_and_blit` (the
                // `%fixedarray.copy` / `%fixedarray.make_with_blit`
                // intrinsics). `unsafe_make_and_blit`'s source is an
                // `UninitializedArray` here (the `FixedArray` source
                // spelling is `unsafe_make_and_blit_from_fixed`).
                match method_name.name {
                  "make" => {
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'UninitializedArray::make' takes exactly one argument in the subset",
                      )
                    }
                    SUninitMake(arguments[0])
                  }
                  "unsafe_blit" => {
                    if arguments.length() != 5 {
                      raise error_at(
                        loc, "'UninitializedArray::unsafe_blit' takes exactly five arguments in the subset",
                      )
                    }
                    SFixedArrayCopy(
                      arguments[0],
                      arguments[1],
                      arguments[2],
                      arguments[3],
                      arguments[4],
                    )
                  }
                  "unsafe_make_and_blit" => {
                    if arguments.length() != 5 {
                      raise error_at(
                        loc, "'UninitializedArray::unsafe_make_and_blit' takes exactly five arguments in the subset",
                      )
                    }
                    SUninitMakeWithBlit(
                      arguments[0],
                      arguments[1],
                      arguments[2],
                      arguments[3],
                      arguments[4],
                    )
                  }
                  "unsafe_make_and_blit_with_init" => {
                    // Core `UninitializedArray::unsafe_make_and_blit_with_init`
                    // (`%fixedarray.make_with_init_blit`): allocate a
                    // fresh array of `allocate_len` filled with `init`,
                    // then blit `blit_len` elements from `src` into it
                    // at `dst_offset`, unchecked. Six positional
                    // arguments in declaration order (src,
                    // allocate_len, init, src_offset, dst_offset,
                    // blit_len); the same node the
                    // `%fixedarray.make_with_init_blit` intrinsic
                    // spelling already lowers through.
                    if arguments.length() != 6 {
                      raise error_at(
                        loc, "'UninitializedArray::unsafe_make_and_blit_with_init' takes exactly six arguments in the subset",
                      )
                    }
                    SUninitMakeWithInitBlit(
                      arguments[0],
                      arguments[1],
                      arguments[2],
                      arguments[3],
                      arguments[4],
                      arguments[5],
                    )
                  }
                  "unsafe_make_and_blit_from_fixed" => {
                    // Core `UninitializedArray::unsafe_make_and_blit_from_fixed`
                    // (`%fixedarray.make_with_blit`): the
                    // `unsafe_make_and_blit` form whose source is a
                    // `FixedArray[T]`; same five-argument order
                    // (src, allocate_len, src_offset, dst_offset,
                    // blit_len) and the same node — typecheck and
                    // lowering already accept a `FixedArray` source
                    // for `SUninitMakeWithBlit`.
                    if arguments.length() != 5 {
                      raise error_at(
                        loc, "'UninitializedArray::unsafe_make_and_blit_from_fixed' takes exactly five arguments in the subset",
                      )
                    }
                    SUninitMakeWithBlit(
                      arguments[0],
                      arguments[1],
                      arguments[2],
                      arguments[3],
                      arguments[4],
                    )
                  }
                  "unsafe_blit_fixed" => {
                    // Core `UninitializedArray::unsafe_blit_fixed`
                    // (`%fixedarray.copy`): like `unsafe_blit` but
                    // the source is a `FixedArray[T]`.
                    if arguments.length() != 5 {
                      raise error_at(
                        loc, "'UninitializedArray::unsafe_blit_fixed' takes exactly five arguments in the subset",
                      )
                    }
                    SFixedArrayCopy(
                      arguments[0],
                      arguments[1],
                      arguments[2],
                      arguments[3],
                      arguments[4],
                    )
                  }
                  "make_and_blit" => {
                    // Core `UninitializedArray::make_and_blit(src,
                    // allocate_len~, len~, src_offset~=0,
                    // dst_offset~=0)`: the checked variant of
                    // `unsafe_make_and_blit`. The source is the only
                    // positional argument; `allocate_len` and `len`
                    // are required labelled arguments, `src_offset`
                    // and `dst_offset` are optional labelled
                    // arguments defaulting to `0`. Duplicated or
                    // unknown labels keep the rejection.
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'UninitializedArray::make_and_blit' takes exactly one positional source argument in the subset",
                      )
                    }
                    let mut allocate_len : SubExpr? = None
                    let mut len : SubExpr? = None
                    let mut src_offset : SubExpr? = None
                    let mut dst_offset : SubExpr? = None
                    for (label, value, is_option) in labelled {
                      match label {
                        "allocate_len" | "len" | "src_offset" | "dst_offset" =>
                          if is_option {
                            raise error_at(
                              loc,
                              "'UninitializedArray::make_and_blit' does not take optional '\{label}?' arguments in the subset",
                            )
                          } else {
                            match label {
                              "allocate_len" =>
                                if allocate_len is Some(_) {
                                  raise error_at(
                                    loc, "duplicate 'allocate_len~' argument for 'UninitializedArray::make_and_blit' in the subset",
                                  )
                                } else {
                                  allocate_len = Some(value)
                                }
                              "len" =>
                                if len is Some(_) {
                                  raise error_at(
                                    loc, "duplicate 'len~' argument for 'UninitializedArray::make_and_blit' in the subset",
                                  )
                                } else {
                                  len = Some(value)
                                }
                              "src_offset" =>
                                if src_offset is Some(_) {
                                  raise error_at(
                                    loc, "duplicate 'src_offset~' argument for 'UninitializedArray::make_and_blit' in the subset",
                                  )
                                } else {
                                  src_offset = Some(value)
                                }
                              _ =>
                                if dst_offset is Some(_) {
                                  raise error_at(
                                    loc, "duplicate 'dst_offset~' argument for 'UninitializedArray::make_and_blit' in the subset",
                                  )
                                } else {
                                  dst_offset = Some(value)
                                }
                            }
                          }
                        _ =>
                          raise error_at(
                            loc,
                            "'UninitializedArray::make_and_blit' does not take a '\{label}~' argument in the subset",
                          )
                      }
                    }
                    match (allocate_len, len) {
                      (Some(allocate_len), Some(len)) =>
                        SUninitMakeAndBlit(
                          arguments[0],
                          allocate_len,
                          len,
                          match src_offset {
                            Some(offset) => offset
                            None => SIntLit(0)
                          },
                          match dst_offset {
                            Some(offset) => offset
                            None => SIntLit(0)
                          },
                        )
                      _ =>
                        raise error_at(
                          loc, "'UninitializedArray::make_and_blit' requires 'allocate_len~' and 'len~' arguments in the subset",
                        )
                    }
                  }
                  _ =>
                    raise error_at(
                      loc,
                      "unsupported 'UninitializedArray::\{method_name.name}' in the subset",
                    )
                }
              } else if bare_receiver == "UInt32" || bare_receiver == "UInt64" {
                // Core `UInt32::trunc_double` / `UInt64::trunc_double`
                // (deprecated inline primitives `%f64.to_u32` /
                // `%f64.to_u64`): unchecked Double -> integer
                // truncation, dispatched through the existing
                // `SPrim` / `check_prim` path. `UInt32::min` /
                // `UInt32::max` / `UInt64::min` / `UInt64::max`
                // desugar to the `%uint.*` / `%u64.*` primitives.
                match method_name.name {
                  "trunc_double" => {
                    if arguments.length() != 1 {
                      raise error_at(
                        loc,
                        "'\{type_name}::trunc_double' takes exactly one argument in the subset",
                      )
                    }
                    SPrim(
                      match type_name {
                        "UInt32" => "%f64.to_u32"
                        _ => "%f64.to_u64"
                      },
                      arguments,
                    )
                  }
                  "min" | "max" => {
                    if arguments.length() != 2 {
                      raise error_at(
                        loc,
                        "'\{type_name}::\{method_name.name}' takes exactly two arguments in the subset",
                      )
                    }
                    SPrim(
                      match (type_name, method_name.name) {
                        ("UInt32", "min") => "%uint.min"
                        ("UInt32", "max") => "%uint.max"
                        (_, "min") => "%u64.min"
                        _ => "%u64.max"
                      },
                      arguments,
                    )
                  }
                  _ =>
                    raise error_at(
                      loc,
                      "unsupported '\{type_name}::\{method_name.name}' in the subset",
                    )
                }
              } else if bare_receiver == "Int32" {
                // Core `Int32::min(self, other)` / `Int32::max`
                // (core `builtin/int.mbt`): the smaller / larger of
                // two `Int32`s. Desugared to the `%int.min` /
                // `%int.max` primitives so each operand is evaluated
                // once (an `SIf` rewrite would re-evaluate the
                // operands in the branches).
                match method_name.name {
                  "min" | "max" => {
                    if arguments.length() != 2 {
                      raise error_at(
                        loc,
                        "'Int32::\{method_name.name}' takes exactly two arguments in the subset",
                      )
                    }
                    SPrim(
                      match method_name.name {
                        "min" => "%int.min"
                        _ => "%int.max"
                      },
                      arguments,
                    )
                  }
                  // `Int32::to_uint16` / `to_int16` / `to_byte` /
                  // `to_int64` (core `builtin/intrinsics.mbt`,
                  // `builtin/int64.mbt`): inline-primitive stubs
                  // declared in the prelude-injected `builtin`
                  // package, so the qualified spelling desugars
                  // to the primitive directly.
                  "to_uint16" => {
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'Int32::to_uint16' takes exactly one argument in the subset",
                      )
                    }
                    SPrim("%i32_to_u16", arguments)
                  }
                  "to_int16" => {
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'Int32::to_int16' takes exactly one argument in the subset",
                      )
                    }
                    SPrim("%i32_to_i16", arguments)
                  }
                  "to_byte" => {
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'Int32::to_byte' takes exactly one argument in the subset",
                      )
                    }
                    SPrim("%i32_to_byte", arguments)
                  }
                  "to_int64" => {
                    if arguments.length() != 1 {
                      raise error_at(
                        loc, "'Int32::to_int64' takes exactly one argument in the subset",
                      )
                    }
                    SPrim("%i32_to_i64", arguments)
                  }
                  _ =>
                    raise error_at(
                      loc,
                      "unsupported 'Int32::\{method_name.name}' in the subset",
                    )
                }
              } else if bare_receiver == "Int64" {
                // Core `Int64::min` / `Int64::max` (core
                // `builtin/int64.mbt`): desugared to the `%i64.min`
                // / `%i64.max` primitives.
                match method_name.name {
                  "min" | "max" => {
                    if arguments.length() != 2 {
                      raise error_at(
                        loc,
                        "'Int64::\{method_name.name}' takes exactly two arguments in the subset",
                      )
                    }
                    SPrim(
                      match method_name.name {
                        "min" => "%i64.min"
                        _ => "%i64.max"
                      },
                      arguments,
                    )
                  }
                  _ =>
                    raise error_at(
                      loc,
                      "unsupported 'Int64::\{method_name.name}' in the subset",
                    )
                }
              } else if bare_receiver == "Double" {
                // Core `Double::min` / `Double::max` (core
                // `builtin/double_min_max.mbt`): the IEEE 754-2019
                // `minimum`/`maximum` (NaN propagates, `-0.0` sorts
                // below `0.0`). Declared in the prelude-injected
                // `builtin` package, which is never merged from
                // source, so the qualified spelling desugars to a
                // prim here; the dot spelling resolves through
                // `primitive_method_prim` at typecheck.
                match method_name.name {
                  "min" | "max" => {
                    if arguments.length() != 2 {
                      raise error_at(
                        loc,
                        "'Double::\{method_name.name}' takes exactly two arguments in the subset",
                      )
                    }
                    SPrim(
                      match method_name.name {
                        "min" => "%f64.min"
                        _ => "%f64.max"
                      },
                      arguments,
                    )
                  }
                  _ =>
                    raise error_at(
                      loc,
                      "unsupported 'Double::\{method_name.name}' in the subset",
                    )
                }
              } else if bare_receiver == "Float" {
                // `Float::reinterpret_from_int` /
                // `Float::reinterpret_from_uint` (core
                // `float/methods.mbt`): the bits of an integer
                // reinterpreted as a `Float`, via the i32
                // container. The `reinterpret_as_int` /
                // `reinterpret_as_uint` spellings are the reverse
                // direction; both desugar to `%f32.to_i32_reinterpret`.
                match method_name.name {
                  "reinterpret_from_int"
                  | "reinterpret_from_uint"
                  | "reinterpret_as_int"
                  | "reinterpret_as_uint" => {
                    if arguments.length() != 1 {
                      raise error_at(
                        loc,
                        "'Float::\{method_name.name}' takes exactly one argument in the subset",
                      )
                    }
                    SPrim("%f32.to_i32_reinterpret", arguments)
                  }
                  _ =>
                    raise error_at(
                      loc,
                      "unsupported 'Float::\{method_name.name}' in the subset",
                    )
                }
              } else if bare_receiver == "Hash" || bare_receiver == "Compare" ||
                bare_receiver == "FromJson" || bare_receiver == "ToJson" ||
                bare_receiver == "Debug" || bare_receiver == "Show" ||
                bare_receiver == "Eq" {
                // Trait associated functions dispatched through the
                // program's impls at typecheck: `Self`-first
                // (`Hash::hash(value)`, `Compare::compare(x, y)`,
                // `ToJson::to_json(value)`, `Debug::to_repr(value)`)
                // and associated functions without a receiver
                // (`FromJson::from_json(json, path)`). Typecheck
                // reads the trait declaration to tell the two
                // shapes apart. Zero-argument associated functions
                // (`Default::default`) have no `Self` value to
                // dispatch on and stay unsupported.
                if arguments.length() == 0 {
                  raise error_at(
                    loc,
                    "unsupported '\{type_name}::\{method_name.name}' in the subset",
                  )
                }
                STraitStaticCall(type_name, method_name.name, arguments)
              } else if qualified_pkg is Some(alias_) {
                // A qualified `@alias.Trait::method(...)` call on an
                // imported trait: the trait's declaration is merged
                // under its mangled name (`alias__Trait`), so the
                // static call carries that name and typecheck
                // dispatches on the program's impls exactly like the
                // bare prelude spellings above. A qualified
                // non-trait `Type::method` falls through to the
                // `unsupported` rejection.
                let trait_name = alias_ + "__" + type_name
                if !ctx.imported_traits.contains(trait_name) {
                  raise error_at(
                    loc,
                    "unsupported '\{type_name}::\{method_name.name}' in the subset",
                  )
                }
                if arguments.length() == 0 {
                  raise error_at(
                    loc,
                    "unsupported '\{type_name}::\{method_name.name}' in the subset",
                  )
                }
                STraitStaticCall(trait_name, method_name.name, arguments)
              } else if ctx.local_traits.contains(bare_receiver) {
                // A bare `Trait::method(...)` call on a trait
                // declared by this package (`BinaryReaderImpl::
                // get_controller(self)` in a `BinaryReader` default
                // impl): the declaration is registered under its
                // prefixed name (`decl_type_prefix` + name, e.g.
                // `io__BinaryReaderImpl` when extracted under an
                // import alias), so the static call carries that
                // name. A bare `Type::method` on a non-trait type
                // falls through to the `unsupported` rejection.
                let trait_name = decl_type_prefix(ctx) + bare_receiver
                if arguments.length() == 0 {
                  raise error_at(
                    loc,
                    "unsupported '\{type_name}::\{method_name.name}' in the subset",
                  )
                }
                STraitStaticCall(trait_name, method_name.name, arguments)
              } else {
                raise error_at(
                  loc,
                  "unsupported '\{type_name}::\{method_name.name}' in the subset",
                )
              }
            }
            Ident(id~) => {
              // `__mb_clause(op, fn...)` inside a `__mb_handle` call.
              // A qualified head (`@alias.name`) reaching this arm
              // (e.g. inside a prepass-rewritten body) is a call to
              // an imported function: rewrite to the mangled name.
              let fname = match id.name {
                Dot(pkg~, id~) => resolve_qualified_name(ctx, pkg, id, loc)
                Ident(name~) => resolve_using_name(ctx, name)
                _ =>
                  raise error_at(
                    loc, "qualified identifiers are not supported in the subset",
                  )
              }
              if fname == "__mb_clause" {
                extract_mb_clause(arguments, loc)
              } else if labelled.length() != 0 && fname.contains("__") {
                // Imported (mangled) function with labelled args:
                // resolve against its signature at typecheck.
                SLabelledCall(fname, arguments, labelled)
              } else if fname.contains("__") {
                SCall(fname, arguments)
              } else {
                SCallExpr(extract_expr(func, ctx), arguments)
              }
            }
            _ => SCallExpr(extract_expr(func, ctx), arguments)
          }
      }
    }
    Infix(op~, lhs~, rhs~, ..) => {
      let op_name = extract_long_ident(op.name) catch {
        FrontendError(message) => raise error_at(op.loc, message)
      }
      match op_name {
        // Range operators as a *value* (core `Int32::until` shape):
        // `lo..<hi` etc. produce a lazy `Iter[Int]`. The `for x in`
        // path handles the same operators separately (see `For`).
        "..<" | "..=" | "..<=" | ">=.." | ">.." => {
          let inclusive = match op_name {
            "..=" | "..<=" | ">=.." => true
            _ => false
          }
          let reverse = match op_name {
            ">=.." | ">.." => true
            _ => false
          }
          SRange(
            extract_expr(lhs, ctx),
            extract_expr(rhs, ctx),
            inclusive,
            reverse,
          )
        }
        "&&" | "||" =>
          // `expr is pat && rhs` (resp. `||`): the pattern's
          // bindings are in scope for `rhs` only when the test
          // succeeds, so hoist the scrutinee into a hidden binding
          // and route through a two-case match, mirroring the `If`
          // arm. A bare `_` / binding pattern matches everything,
          // so the right operand is unconditional. An `&&` chain
          // whose left operand is itself an `Is`-leading `&&`
          // (`json is Number(n, ..) && p1 && p2`) flattens to one
          // desugar: the bindings must stay in scope for every
          // later operand, not just the first one after the `Is`.
          match flatten_and_spine(lhs) {
            Some((is_expr, is_pat, operands)) =>
              match is_pat {
                Any(..) | Var(_) => SBin(
                  op_name, extract_expr(lhs, ctx), extract_expr(rhs, ctx),
                )
                _ => {
                  let scrutinee = extract_expr(is_expr, ctx)
                  let pattern = extract_pattern(is_pat, ctx)
                  let bound = pattern_bound_names(is_pat)
                  let hidden = fresh_is_hidden_name(ctx)
                  ctx.bound_names.push(hidden)
                  let (matched_body, unmatched_body) = match op_name {
                    "&&" => {
                      for name in bound {
                        ctx.bound_names.push(name)
                      }
                      // `operands` holds the chain operands between
                      // the `Is` and this `rhs` in source order;
                      // fold them left-associatively with `rhs`.
                      let mut matched : SubExpr? = None
                      for operand in operands {
                        matched = match matched {
                          Some(acc) => Some(
                            SBin("&&", acc, extract_expr(operand, ctx)),
                          )
                          None => Some(extract_expr(operand, ctx))
                        }
                      }
                      let matched = match matched {
                        Some(acc) => SBin("&&", acc, extract_expr(rhs, ctx))
                        None => extract_expr(rhs, ctx)
                      }
                      let mut i = 0
                      while i < bound.length() {
                        let _ = ctx.bound_names.pop()
                        i = i + 1
                      }
                      (matched, SBoolLit(false))
                    }
                    _ => (SBoolLit(true), extract_expr(rhs, ctx))
                  }
                  let _ = ctx.bound_names.pop()
                  SLet(
                    hidden,
                    None,
                    scrutinee,
                    SMatch(SVar(hidden), [
                      { pattern, guard_: None, body: matched_body, },
                      { pattern: SPWild, guard_: None, body: unmatched_body, },
                    ]),
                  )
                }
              }
            None => SBin(op_name, extract_expr(lhs, ctx), extract_expr(rhs, ctx))
          }
        _ => SBin(op_name, extract_expr(lhs, ctx), extract_expr(rhs, ctx))
      }
    }
    Unary(op~, expr~, ..) => {
      let op_name = extract_long_ident(op.name) catch {
        FrontendError(message) => raise error_at(op.loc, message)
      }
      SUn(op_name, extract_expr(expr, ctx))
    }
    If(cond~, ifso~, ifnot~, loc~) => {
      let _ = loc
      // An `is` condition binds the pattern's names in the then
      // branch (core: `if x is Some(o) { o } else { ... }`): lower
      // to a two-case match here instead of a plain `SIf`, whose
      // condition is checked independently of the branches. The
      // pattern's bindings are in scope for the then branch only
      // (mirroring `extract_case`); the else branch is extracted
      // without them.
      match cond {
        Is(expr~, pat~, ..) =>
          match pat {
            // A bare `_` / binding condition matches everything, so
            // the then branch is unconditional (a catch-all first
            // match case would trip the catch-all-must-be-last
            // rule); the else branch is dead but still extracted.
            Any(..) | Var(_) => {
              let _ = extract_expr(expr, ctx)
              extract_expr(ifso, ctx)
            }
            _ => {
              let scrutinee = extract_expr(expr, ctx)
              let pattern = extract_pattern(pat, ctx)
              let bound = pattern_bound_names(pat)
              for name in bound {
                ctx.bound_names.push(name)
              }
              let then_expr = extract_expr(ifso, ctx)
              let mut i = 0
              while i < bound.length() {
                let _ = ctx.bound_names.pop()
                i = i + 1
              }
              let else_expr = match ifnot {
                Some(e) => Some(extract_expr(e, ctx))
                None => None
              }
              SMatch(scrutinee, [
                { pattern, guard_: None, body: then_expr, },
                {
                  pattern: SPWild,
                  guard_: None,
                  body: match else_expr {
                    Some(e) => e
                    None => SUnitLit
                  },
                },
              ])
            }
          }
        // `expr is pat && rest`: the pattern bindings are in scope
        // for the then branch (when the whole condition holds) and
        // for `rest`, but not the else branch. Route through the
        // same two-case match the bare `Is` arm uses, with the
        // condition's `rest` as the matched case's guard and the
        // then branch as its body; the else branch is extracted
        // without the bindings. `||` keeps the plain `SIf` path:
        // the then branch may be entered via the right operand, so
        // the bindings are not uniformly in scope there.
        Infix(op~, lhs~, rhs~, ..) => {
          let is_op_name = extract_long_ident(op.name) catch {
            FrontendError(message) => raise error_at(op.loc, message)
          }
          match is_op_name {
            "&&" =>
              match flatten_and_spine(lhs) {
                Some((expr, pat, operands)) =>
                  match pat {
                    Any(..) | Var(_) => SIf(
                      extract_expr(cond, ctx),
                      extract_expr(ifso, ctx),
                      match ifnot {
                        Some(e) => Some(extract_expr(e, ctx))
                        None => None
                      },
                    )
                    _ => {
                      let scrutinee = extract_expr(expr, ctx)
                      let pattern = extract_pattern(pat, ctx)
                      let bound = pattern_bound_names(pat)
                      for name in bound {
                        ctx.bound_names.push(name)
                      }
                      // Fold every chain operand after the `Is`
                      // into the matched case's guard, so all of
                      // them see the pattern bindings (`if json is
                      // Number(n, ..) && p1 && p2 { ... n ... }`).
                      let mut guard_ : SubExpr? = None
                      for operand in operands {
                        guard_ = match guard_ {
                          Some(acc) => Some(SBin("&&", acc, extract_expr(operand, ctx)))
                          None => Some(extract_expr(operand, ctx))
                        }
                      }
                      let then_expr = extract_expr(ifso, ctx)
                      let mut i = 0
                      while i < bound.length() {
                        let _ = ctx.bound_names.pop()
                        i = i + 1
                      }
                      let else_expr = match ifnot {
                        Some(e) => Some(extract_expr(e, ctx))
                        None => None
                      }
                      SMatch(scrutinee, [
                        { pattern, guard_, body: then_expr, },
                        {
                          pattern: SPWild,
                          guard_: None,
                          body: match else_expr {
                            Some(e) => e
                            None => SUnitLit
                          },
                        },
                      ])
                    }
                  }
                None => SIf(
                  extract_expr(cond, ctx),
                  extract_expr(ifso, ctx),
                  match ifnot {
                    Some(e) => Some(extract_expr(e, ctx))
                    None => None
                  },
                )
              }
            _ => SIf(
              extract_expr(cond, ctx),
              extract_expr(ifso, ctx),
              match ifnot {
                Some(e) => Some(extract_expr(e, ctx))
                None => None
              },
            )
          }
        }
        // `expr =~ (re"...", before=x, after=y)`: a leftmost
        // search whose captures are in scope for the then branch
        // only. Extract the then branch with the binder names
        // pushed (the else branch is extracted without them),
        // then run `re_gen_search_if` around it. A `RegexMatch`
        // with no bindings keeps the plain `SIf` path below.
        RegexMatch(expr~, pat~, bindings~, loc~) if bindings.length() != 0 => {
          // Only `before=`/`after=` captures, each with a binder.
          let parsed : Array[(String, String)] = []
          for (label, binder) in bindings {
            if label.name != "before" && label.name != "after" {
              raise error_at(
                loc, "regex match binding '\{label.name}=' is not supported in the subset",
              )
            }
            match binder {
              Some(binder_) => parsed.push((label.name, binder_.name))
              None =>
                raise error_at(
                  loc,
                  "regex match binding '\{label.name}=' needs a binder in the subset",
                )
            }
          }
          let scrutinee = extract_expr(expr, ctx)
          let lit_text = re_collect_literal(pat, loc)
          let (node, anchored_start, anchored_end) =
            re_parse_scan_literal(lit_text, loc)
          for (_, name) in parsed {
            ctx.bound_names.push(name)
          }
          let then_expr = extract_expr(ifso, ctx)
          let mut pi = 0
          while pi < parsed.length() {
            let _ = ctx.bound_names.pop()
            pi = pi + 1
          }
          let else_opt = match ifnot {
            Some(e) => Some(extract_expr(e, ctx))
            None => None
          }
          ctx.regex_counter.val = ctx.regex_counter.val + 1
          re_gen_search_if(
            scrutinee, node, anchored_start, anchored_end, parsed,
            then_expr, else_opt, loc, ctx.regex_counter.val,
          )
        }
        _ =>
          SIf(
            extract_expr(cond, ctx),
            extract_expr(ifso, ctx),
            match ifnot {
              Some(e) => Some(extract_expr(e, ctx))
              None => None
            },
          )
      }
    }
    Match(expr~, cases~, loc~, ..) => {
      let _ = loc
      let extracted : Array[SubMatchCase] = []
      for case_ in cases.to_array() {
        for expanded in extract_case(case_, ctx) {
          extracted.push(expanded)
        }
      }
      SMatch(extract_expr(expr, ctx), extracted)
    }
    Is(expr~, pat~, loc~) => {
      // `expr is pat` is a single-pattern match yielding Bool:
      // desugar to `match expr { pat => true, _ => false }`. The
      // wildcard fallback makes exhaustiveness trivially hold; the
      // body is a literal, so no pattern bindings need scoping.
      // A bare `_` / binding pattern matches everything, so it
      // folds to the constant `true` (a catch-all first case would
      // trip the catch-all-must-be-last rule).
      let _ = loc
      match pat {
        Any(..) | Var(_) => SBoolLit(true)
        _ =>
          SMatch(extract_expr(expr, ctx), [
            {
              pattern: extract_pattern(pat, ctx),
              guard_: None,
              body: SBoolLit(true),
            },
            { pattern: SPWild, guard_: None, body: SBoolLit(false), },
          ])
      }
    }
    Guard(cond~, otherwise~, body~, exclamation~, guard_loc~, loc~) =>
      // `guard cond else { otherwise }; body` is `if cond { body }
      // else { otherwise }`; `guard! cond; body` is the same with an
      // aborting else. MoonBit `guard` conditions are pure Bool
      // expressions, but the core corpus also guards on `expr is pat`
      // (e.g. `guard self.next() is Some(x) else { None }`), whose
      // pattern bindings must be in scope for the body only: route
      // an `Is` condition through the same two-case match the `If`
      // arm uses, with the body as the then branch and the abort
      // synthesis (for `guard!`) as the else branch.
      match flatten_and_spine(cond) {
        Some((expr, pat, operands)) =>
          match pat {
            // A bare `_` / binding condition matches everything, so
            // the body is unconditional (a catch-all first match
            // case would trip the catch-all-must-be-last rule); the
            // else branch is dead but still extracted.
            Any(..) | Var(_) => {
              let _ = extract_expr(expr, ctx)
              extract_expr(body, ctx)
            }
            _ => {
              let scrutinee = extract_expr(expr, ctx)
              let pattern = extract_pattern(pat, ctx)
              let bound = pattern_bound_names(pat)
              for name in bound {
                ctx.bound_names.push(name)
              }
              // Fold the remaining `&&` operands into the matched
              // case's guard, then extract the body with the
              // bindings in scope (`guard json is Number(n, ..) &&
              // p1 && p2 else { ... }; ... n ...`).
              let mut guard_ : SubExpr? = None
              for operand in operands {
                guard_ = match guard_ {
                  Some(acc) => Some(SBin("&&", acc, extract_expr(operand, ctx)))
                  None => Some(extract_expr(operand, ctx))
                }
              }
              let then_expr = extract_expr(body, ctx)
              let mut i = 0
              while i < bound.length() {
                let _ = ctx.bound_names.pop()
                i = i + 1
              }
              let else_expr = match otherwise {
                Some(e) => extract_expr(e, ctx)
                None =>
                  // `guard! ... is pat` without `else`: fall back to
                  // the `guard!` abort below.
                  if exclamation {
                    SPrim("%abort", [SStringLit(guard_bang_message())])
                  } else {
                    SUnitLit
                  }
              }
              SMatch(scrutinee, [
                { pattern, guard_, body: then_expr, },
                { pattern: SPWild, guard_: None, body: else_expr, },
              ])
            }
          }
        None =>
          SIf(
            extract_expr(cond, ctx),
            extract_expr(body, ctx),
            match otherwise {
              Some(e) => Some(extract_expr(e, ctx))
              None =>
                // `guard! cond; body`: abort when the condition
                // fails. Synthesize the call as the `%abort` inline
                // primitive directly (the same node a declared
                // `fn abort(msg : String) -> T = "%abort"` produces,
                // whose typecheck arm yields `ResNever`), so the
                // `SIf` branches unify at any body type and lowering
                // traps via `mb_abort` with no new node or call
                // resolution. The message is a fixed string: the
                // parser carries no user message for `guard!`.
                // A non-exclamation `guard` without `else` never
                // occurs in core and has no defined fallback here.
                if exclamation {
                  Some(SPrim("%abort", [SStringLit(guard_bang_message())]))
                } else {
                  raise error_at(
                    guard_loc, "guard without 'else' requires 'guard!' in the subset",
                  )
                }
            },
          )
      }
    Let(pattern~, expr~, body~, loc~) => {
      // A type annotation on the binding (`let x : T = e`) parses
      // as `Constraint(Var(binder), ty)`: unwrap it and record the
      // annotation so typecheck can use it as an `expected` hint
      // (anonymous record literals resolve through it) and check
      // the RHS strictly against it.
      let (unwrapped, ann) = match pattern {
        Constraint(pat~, ty~) => (pat, Some(extract_type(ty, [], ctx)))
        _ => (pattern, None)
      }
      match unwrapped {
        Var(binder) => {
          let rhs = extract_expr(expr, ctx)
          ctx.bound_names.push(binder.name)
          let body_expr = extract_expr(body, ctx)
          let _ = ctx.bound_names.pop()
          SLet(binder.name, ann, rhs, body_expr)
        }
        Any(..) => SLetDiscard(extract_expr(expr, ctx), extract_expr(body, ctx))
        _ => {
          let rhs = extract_expr(expr, ctx)
          let pat = extract_pattern(unwrapped, ctx)
          for bound in pattern_bound_names(unwrapped) {
            ctx.bound_names.push(bound)
          }
          let body_expr = extract_expr(body, ctx)
          let mut i = 0
          while i < pattern_bound_names(unwrapped).length() {
            let _ = ctx.bound_names.pop()
            i = i + 1
          }
          SLetPattern(pat, rhs, body_expr)
        }
      }
    }
    Sequence(exprs~, last_expr~, loc~) => {
      let _ = loc
      let front : Array[SubExpr] = []
      for e in exprs.to_array() {
        front.push(extract_expr(e, ctx))
      }
      SSeq(front, extract_expr(last_expr, ctx))
    }
    Defer(expr~, body~, loc~) => {
      let _ = loc
      // `defer expr; body` registers `expr` to run when the
      // enclosing function exits; the body continues immediately.
      // `errdefer` (error-path only) has no distinct runtime in the
      // subset: it registers the same way and is rejected below.
      SDefer(extract_expr(expr, ctx), extract_expr(body, ctx))
    }
    ErrDefer(expr~, body~, loc~) => {
      let _ = expr
      let _ = body
      raise error_at(loc, "errdefer is not supported in the subset")
    }
    Return(return_value~, loc~) => {
      let _ = loc
      SReturn(
        match return_value {
          Some(e) => Some(extract_expr(e, ctx))
          None => None
        },
      )
    }
    Unit(..) => SUnitLit
    Group(expr~, ..) => extract_expr(expr, ctx)
    While(loop_cond~, loop_body~, while_else~, label~, loc~) => {
      let _ = loc
      // A `continue` inside a nested loop targets the inner loop,
      // not the desugared range loop.
      let saved_continue = ctx.continue_init_names.val
      ctx.continue_init_names.val = None
      // `while expr is pattern { body }` binds the pattern's names
      // in the body, so it cannot desugar to a Bool condition: the
      // scrutinee is re-tested at the loop head each iteration.
      // (A bare `_` / binding pattern always matches; keep it a
      // plain infinite `while true` loop.)
      let result = match loop_cond {
        Is(expr~, pat~, ..) =>
          match pat {
            Any(..) | Var(_) => {
              let _ = extract_expr(expr, ctx)
              SWhile(
                SBoolLit(true),
                extract_expr(loop_body, ctx),
                match while_else {
                  Some(else_expr) => Some(extract_expr(else_expr, ctx))
                  None => None
                },
                match label {
                  Some(l) => Some(l.name)
                  None => None
                },
              )
            }
            _ => {
              let scrutinee = extract_expr(expr, ctx)
              let pattern = extract_pattern(pat, ctx)
              let bound = pattern_bound_names(pat)
              for name in bound {
                ctx.bound_names.push(name)
              }
              let body_expr = extract_expr(loop_body, ctx)
              let mut i = 0
              while i < bound.length() {
                let _ = ctx.bound_names.pop()
                i = i + 1
              }
              SWhileIs(
                scrutinee,
                pattern,
                body_expr,
                match while_else {
                  Some(else_expr) => Some(extract_expr(else_expr, ctx))
                  None => None
                },
                match label {
                  Some(l) => Some(l.name)
                  None => None
                },
              )
            }
          }
        _ =>
          SWhile(
            extract_expr(loop_cond, ctx),
            extract_expr(loop_body, ctx),
            match while_else {
              Some(else_expr) => Some(extract_expr(else_expr, ctx))
              None => None
            },
            match label {
              Some(l) => Some(l.name)
              None => None
            },
          )
      }
      ctx.continue_init_names.val = saved_continue
      result
    }
    Function(func~, loc~) => extract_closure(func, loc, ctx)
    LetMut(binder~, ty~, expr~, body~, loc~) => {
      match binder.name {
        "_" =>
          raise error_at(
            loc, "discarded 'let mut _' bindings are not supported in the subset",
          )
        _ => ()
      }
      let rhs = extract_expr(expr, ctx)
      let ann = match ty {
        Some(a) => Some(extract_type(a, [], ctx))
        None => None
      }
      ctx.bound_names.push(binder.name)
      let body_expr = extract_expr(body, ctx)
      let _ = ctx.bound_names.pop()
      SLetMut(binder.name, ann, rhs, body_expr)
    }
    Assign(var_~, expr~, augmented_by~, loc~) => {
      let _ = loc
      let name = extract_long_ident(var_.name) catch {
        FrontendError(message) => raise error_at(var_.loc, message)
      }
      let aug_op = match augmented_by {
        Some(op_var) => {
          let op = extract_long_ident(op_var.name) catch {
            FrontendError(message) => raise error_at(op_var.loc, message)
          }
          Some(op)
        }
        None => None
      }
      SAssign(name, extract_expr(expr, ctx), aug_op)
    }
    Array(exprs~, is_iter~, loc~) =>
      if is_iter {
        // `[||]` (the empty iterator literal): desugar to the
        // always-exhausted `Iter` constructor. A non-empty literal
        // (`[| e0, e1 |]`) is an `Iter[T]` over its elements.
        if exprs.length() == 0 {
          SIterEmpty
        } else {
          let elements : Array[SubExpr] = []
          for e in exprs.to_array() {
            elements.push(extract_expr(e, ctx))
          }
          SIterArrayLit(elements)
        }
      } else {
        let elements : Array[SubExpr] = []
        for e in exprs.to_array() {
          elements.push(extract_expr(e, ctx))
        }
        SArrayLit(elements)
      }
    Tuple(exprs~, loc~) => {
      let elements : Array[SubExpr] = []
      for e in exprs.to_array() {
        elements.push(extract_expr(e, ctx))
      }
      if elements.length() < 2 {
        raise error_at(
          loc,
          "tuple literals need at least two elements in the subset, got \{elements.length()}",
        )
      }
      STupleLit(elements)
    }
    ArraySpread(elems~, is_iter~, loc~) => {
      // `[e1, ..xs, e2]` desugars to a left-associative `SConcat`
      // chain of single-element literals and spread arrays (each
      // `SConcat` allocates a fresh array, so the spread source is
      // never mutated).
      if is_iter {
        raise error_at(
          loc, "iterator spread literals are not supported in the subset",
        )
      }
      let mut acc : SubExpr? = None
      for elem in elems.to_array() {
        let segment = match elem {
          @syntax.Regular(expr) => SArrayLit([extract_expr(expr, ctx)])
          @syntax.Spread(expr~, ..) => extract_expr(expr, ctx)
        }
        match acc {
          None => acc = Some(segment)
          Some(prev) => acc = Some(SConcat(prev, segment))
        }
      }
      match acc {
        Some(expr) => expr
        None => SArrayLit([])
      }
    }
    Map(elems~, loc~) => {
      // A `{ k: e, ... }` map literal desugars to the `HashMap`
      // constructor seeded with `(key, value)` tuples (the same
      // `SHashMapNew` path as `HashMap([...])`); keys are constants
      // only, as in the parser's `MapExprElem`.
      let seed : Array[SubExpr] = []
      for elem in elems.to_array() {
        seed.push(
          STupleLit([extract_constant_expr(elem.key, elem.key_loc), extract_expr(elem.expr, ctx)]),
        )
      }
      SHashMapNew(SArrayLit(seed))
    }
    ListComprehension(kind~, guard_~, body~, is_iter~, loc~) => {
      if is_iter {
        raise error_at(
          loc, "iterator list comprehensions (|for …|) are not supported in the subset",
        )
      }
      let (names, iterable) = match kind {
        Foreach(patterns~, expr~, init~, continue_block~) => {
          if init.length() != 0 || continue_block.length() != 0 {
            raise error_at(
              loc, "list comprehensions do not support init or continue blocks in the subset",
            )
          }
          let patterns_list = patterns.to_array()
          if patterns_list.length() == 0 || patterns_list.length() > 2 {
            raise error_at(
              loc,
              "list comprehensions support one or two loop variables in the subset, got \{patterns_list.length()}",
            )
          }
          let names : Array[String] = []
          for pattern in patterns_list {
            let binder = match pattern {
              Var(binder) => binder
              _ =>
                raise error_at(
                  loc, "list comprehensions only support variable loop patterns in the subset",
                )
            }
            if binder.name == "_" {
              raise error_at(
                loc, "discarded list-comprehension variable '_' is not supported in the subset",
              )
            }
            names.push(binder.name)
          }
          (names, extract_expr(expr, ctx))
        }
        For(..) =>
          raise error_at(
            loc, "C-style 'for' list comprehensions are not supported in the subset",
          )
      }
      // The loop binders are in scope for the guard and the body,
      // but not for the iterable expression (extracted above).
      for name in names {
        ctx.bound_names.push(name)
      }
      let (guard_opt, body_expr) = match guard_ {
        None => (None, extract_expr(body, ctx))
        Some(guard_expr) =>
          match guard_expr {
            Is(expr~, pat~, ..) => {
              // Bind the pattern's names while extracting the body
              // (mirroring `extract_case`); the scrutinee itself is
              // extracted with only the loop binders in scope.
              let scrutinee = extract_expr(expr, ctx)
              let pattern = extract_pattern(pat, ctx)
              let bound = pattern_bound_names(pat)
              for name in bound {
                ctx.bound_names.push(name)
              }
              let body_expr = extract_expr(body, ctx)
              let mut i = 0
              while i < bound.length() {
                let _ = ctx.bound_names.pop()
                i = i + 1
              }
              (Some(GIs(scrutinee, pattern)), body_expr)
            }
            Infix(op~, lhs~, rhs~, ..) => {
              let is_op_name = extract_long_ident(op.name) catch {
                FrontendError(message) => raise error_at(op.loc, message)
              }
              let is_and = match is_op_name {
                "&&" => true
                _ => false
              }
              if is_and {
                match lhs {
                  Is(expr~, pat~, ..) => {
                    // `scrutinee is pat && rest`: bind the
                    // pattern's names while extracting both `rest`
                    // and the body; the scrutinee itself is
                    // extracted with only the loop binders in scope.
                    let scrutinee = extract_expr(expr, ctx)
                    let pattern = extract_pattern(pat, ctx)
                    let bound = pattern_bound_names(pat)
                    for name in bound {
                      ctx.bound_names.push(name)
                    }
                    let rest = extract_expr(rhs, ctx)
                    let body_expr = extract_expr(body, ctx)
                    let mut i = 0
                    while i < bound.length() {
                      let _ = ctx.bound_names.pop()
                      i = i + 1
                    }
                    (Some(GIsAnd(scrutinee, pattern, rest)), body_expr)
                  }
                  _ =>
                    (
                      Some(GBool(extract_expr(guard_expr, ctx))),
                      extract_expr(body, ctx),
                    )
                }
              } else {
                (
                  Some(GBool(extract_expr(guard_expr, ctx))),
                  extract_expr(body, ctx),
                )
              }
            }
            _ =>
              (
                Some(GBool(extract_expr(guard_expr, ctx))),
                extract_expr(body, ctx),
              )
          }
      }
      for _ in names {
        let _ = ctx.bound_names.pop()
      }
      SListComp(names, iterable, guard_opt, body_expr)
    }
    ArrayGet(array~, index~, loc~) => {
      let _ = loc
      SIndexGet(extract_expr(array, ctx), extract_expr(index, ctx))
    }
    ArrayGetSlice(array~, start_index~, end_index~, loc~) => {
      let _ = loc
      SArrayView(
        extract_expr(array, ctx),
        match start_index {
          Some(start) => Some(extract_expr(start, ctx))
          None => None
        },
        match end_index {
          Some(end) => Some(extract_expr(end, ctx))
          None => None
        },
      )
    }
    ArraySet(array~, index~, value~, loc~) => {
      let _ = loc
      SIndexSet(
        extract_expr(array, ctx),
        extract_expr(index, ctx),
        extract_expr(value, ctx),
        None,
      )
    }
    ArrayAugmentedSet(op~, array~, index~, value~, loc~) => {
      let _ = loc
      let op_name = extract_long_ident(op.name) catch {
        FrontendError(message) => raise error_at(op.loc, message)
      }
      SIndexSet(
        extract_expr(array, ctx),
        extract_expr(index, ctx),
        extract_expr(value, ctx),
        Some(op_name),
      )
    }
    DotApply(self~, method_name~, args~, return_self~, loc~) => {
      if return_self {
        raise error_at(
          loc, "return-self method calls are not supported in the subset",
        )
      }
      match self {
        Constr(constr~) => {
          // A method call on a bare top-level constant
          // (`MAX_EXPONENT_FAST_PATH.to_int()`): a constant parses
          // as `Constr` with `NoExtraInfo`, exactly like a
          // zero-argument enum variant, so without this guard the
          // call falls through to the effect-operation arm and
          // typecheck reports "unknown effect '<CONST>'". Resolve
          // the receiver through the same constant check as the
          // bare-`Constr` arm and extract a plain method call.
          match constr.extra_info {
            NoExtraInfo if
              !is_bound(ctx, constr.name.name) &&
              (ctx.const_table.contains(constr.name.name) ||
                using_binds_value(ctx, constr.name.name)) => {
              let (positional, labelled) = extract_call_args(args, loc, ctx)
              reject_labelled(labelled, loc)
              let resolved = resolve_value_name(ctx, constr.name.name)
              let receiver = if resolved == constr.name.name {
                match ctx.name_prefix {
                  Some(alias_) => SVar(imported_name(alias_, constr.name.name))
                  None => SVar(constr.name.name)
                }
              } else {
                SVar(resolved)
              }
              return SMethodCall(
                receiver,
                method_name.name,
                positional,
                [],
              )
            }
            _ => ()
          }
          // `.clamp(min~, max~)` on a qualified constant receiver
          // (`@int16.MIN_VALUE.clamp(...)`): the generic fallback
          // below rejects labelled arguments, and the variant
          // arms do not apply to a constant, so desugar here
          // before the variant match.
          if method_name.name == "clamp" {
            match extract_clamp_desugar2(self, args, loc, ctx) {
              Some(clamped) => return clamped
              None => ()
            }
          }
          // `Enum::Variant.method(args)` -- a method call on a
          // zero-argument enum variant (`@pkg.Wrapper::NoWrap.tag()`).
          // The parser reports `Enum::Variant` as a `Constr` whose
          // `extra_info` names the enum type, so it is not an effect
          // operation. (Variants with arguments go through `Apply`,
          // not `DotApply`.) The variant resolves in the namespace
          // of the resolved type name, like the bare-`Constr` arm.
          match constr.extra_info {
            TypeName(type_name) => {
              let (positional, labelled) = extract_call_args(args, loc, ctx)
              reject_labelled(labelled, loc)
              return SMethodCall(
                SEnumConstr(
                  variant_name_for_type(
                    resolve_type_name(type_name.name, ctx, type_name.loc),
                    constr.name.name,
                  ),
                  [],
                  [],
                ),
                method_name.name,
                positional,
                [],
              )
            }
            TypeNameWithConstrPackage(type_name~, pkg~) => {
              let _ = pkg
              let (positional, labelled) = extract_call_args(args, loc, ctx)
              reject_labelled(labelled, loc)
              return SMethodCall(
                SEnumConstr(
                  variant_name_for_type(
                    resolve_type_name(type_name.name, ctx, type_name.loc),
                    constr.name.name,
                  ),
                  [],
                  [],
                ),
                method_name.name,
                positional,
                [],
              )
            }
            Package(pkg) => {
              let (positional, labelled) = extract_call_args(args, loc, ctx)
              reject_labelled(labelled, loc)
              return SMethodCall(
                SEnumConstr(
                  resolve_qualified_variant(ctx, pkg, constr.name.name, loc),
                  [],
                  [],
                ),
                method_name.name,
                positional,
                [],
              )
            }
            _ => ()
          }
          // `Bytes::make` / `Bytes::from_array` -- core constructors
          // on the `Bytes` type (not effect operations).
          if constr.name.name == "Bytes" {
            match method_name.name {
              "make" => {
                if args.length() != 2 {
                  raise error_at(
                    loc, "'Bytes::make' takes exactly two arguments in the subset",
                  )
                }
                let positional : Array[SubExpr] = []
                for arg in args.to_array() {
                  match arg.kind {
                    Positional => positional.push(extract_expr(arg.value, ctx))
                    _ =>
                      raise error_at(
                        loc, "labelled/optional arguments are not supported in the subset",
                      )
                  }
                }
                return SBytesMake(positional[0], positional[1])
              }
              "from_array" => {
                if args.length() != 1 {
                  raise error_at(
                    loc, "'Bytes::from_array' takes exactly one argument in the subset",
                  )
                }
                let only = args.to_array()[0]
                match only.kind {
                  Positional =>
                    return SBytesFromArray(extract_expr(only.value, ctx))
                  _ =>
                    raise error_at(
                      loc, "labelled/optional arguments are not supported in the subset",
                    )
                }
              }
              "from_iter" => {
                // Core `Bytes::from_iter(iter)` is
                // `Bytes::from_array(iter.collect())`.
                if args.length() != 1 {
                  raise error_at(
                    loc, "'Bytes::from_iter' takes exactly one argument in the subset",
                  )
                }
                let only = args.to_array()[0]
                match only.kind {
                  Positional =>
                    return SBytesFromArray(
                      SIterCollect(extract_expr(only.value, ctx)),
                    )
                  _ =>
                    raise error_at(
                      loc, "labelled/optional arguments are not supported in the subset",
                    )
                }
              }
              "makei" => {
                if args.length() != 2 {
                  raise error_at(
                    loc, "'Bytes::makei' takes exactly two arguments in the subset",
                  )
                }
                let positional : Array[SubExpr] = []
                for arg in args.to_array() {
                  match arg.kind {
                    Positional => positional.push(extract_expr(arg.value, ctx))
                    _ =>
                      raise error_at(
                        loc, "labelled/optional arguments are not supported in the subset",
                      )
                  }
                }
                return SBytesMakei(positional[0], positional[1])
              }
              _ =>
                raise error_at(
                  loc,
                  "unsupported 'Bytes::\{method_name.name}' in the subset",
                )
            }
          }
          // `Effect.op(args)` -- an effect operation call (also used as
          // the payload of `raise`).
          let arguments : Array[SubExpr] = []
          for arg in args.to_array() {
            match arg.kind {
              Positional => arguments.push(extract_expr(arg.value, ctx))
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          }
          SRaise(constr.name.name, method_name.name, arguments)
        }
        _ =>
          if method_name.name == "length" {
            if args.length() != 0 {
              raise error_at(
                loc, "'.length()' takes no arguments in the subset",
              )
            }
            let receiver = extract_expr(self, ctx)
            // `Iter::length` (alias of `count`, consumes the iterator)
            // vs the container `.length()` of Array/String/... The
            // receiver shape decides, as for `map`/`filter` above.
            match receiver {
              SIter(_)
              | SIterRev(_)
              | SIter2(_)
              | SRange(_, _, _, _)
              | SIterMap(_, _)
              | SIterFilter(_, _)
              | SIterTake(_, _)
              | SIterDrop(_, _)
              | SIterZip(_, _)
              | SIterConcat(_, _)
              | SIterTakeWhile(_, _)
              | SIterDropWhile(_, _)
              | SIterFilterMap(_, _)
              | SIterFlatMap(_, _)
              | SIterMapWhile(_, _)
              | SContainerIter(_)
              | SHashMapKeys(_)
              | SHashMapValues(_) => SIterCount(receiver)
              // A `SVar` receiver may be a bound Iter (`it.length()`)
              // or a container (`xs.length()`); the receiver's
              // type decides at typecheck (`SLength` handles
              // `ResIter`).
              _ => SLength(receiver)
            }
          } else if method_name.name == "pop" {
            if args.length() != 0 {
              raise error_at(
                loc, "'.pop()' takes no arguments in the subset",
              )
            }
            SPop(extract_expr(self, ctx))
          } else if method_name.name == "collect" {
            if args.length() != 0 {
              raise error_at(
                loc, "'.collect()' takes no arguments in the subset",
              )
            }
            // `Iter::collect` (alias of `to_array`): consumes the
            // iterator into a fresh Array. Only meaningful on an
            // Iter chain; anything else is a typecheck error.
            SIterCollect(extract_expr(self, ctx))
          } else if method_name.name == "count" {
            if args.length() != 0 {
              raise error_at(loc, "'.count()' takes no arguments in the subset")
            }
            SIterCount(extract_expr(self, ctx))
          } else if method_name.name == "next" {
            if args.length() != 0 {
              raise error_at(loc, "'.next()' takes no arguments in the subset")
            }
            let receiver = extract_expr(self, ctx)
            // `Iter::next` / `Iter2::next`: chain receivers and
            // bound Iter variables (`let it = ...; it.next()`) both
            // route here; the receiver's type is checked at
            // typecheck, where a non-Iter receiver is rejected.
            match receiver {
              SIter(_)
              | SIterRev(_)
              | SIter2(_)
              | SRange(_, _, _, _)
              | SIterMap(_, _)
              | SIterFilter(_, _)
              | SIterTake(_, _)
              | SIterDrop(_, _)
              | SIterZip(_, _)
              | SIterConcat(_, _)
              | SIterTakeWhile(_, _)
              | SIterDropWhile(_, _)
              | SIterFilterMap(_, _)
              | SIterFlatMap(_, _)
              | SIterMapWhile(_, _)
              | SContainerIter(_)
              | SHashMapKeys(_)
              | SHashMapValues(_)
              | SVar(_) => SIterNext(receiver)
              _ =>
                raise error_at(
                  loc, "'.next()' on a non-iterator receiver is not supported in the subset",
                )
            }
          } else if method_name.name == "take" || method_name.name == "drop" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.{method_name.name}' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional => {
                let receiver = extract_expr(self, ctx)
                match receiver {
                  SIter(_)
                  | SIterRev(_)
                  | SIter2(_)
                  | SRange(_, _, _, _)
                  | SIterMap(_, _)
                  | SIterFilter(_, _)
                  | SIterTake(_, _)
                  | SIterDrop(_, _)
                  | SIterZip(_, _)
                  | SIterConcat(_, _)
                  | SIterTakeWhile(_, _)
                  | SIterDropWhile(_, _)
                  | SIterFilterMap(_, _)
                  | SIterFlatMap(_, _)
                  | SIterMapWhile(_, _)
                  | SContainerIter(_)
                  | SHashMapKeys(_)
                  | SHashMapValues(_)
                  | SVar(_) =>
                    match method_name.name {
                      "take" =>
                        SIterTake(receiver, extract_expr(only.value, ctx))
                      _ => SIterDrop(receiver, extract_expr(only.value, ctx))
                    }
                  _ =>
                    raise error_at(
                      loc, "'.{method_name.name}' on a non-iterator receiver is not supported in the subset",
                    )
                }
              }
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "zip" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.zip()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional => {
                let receiver = extract_expr(self, ctx)
                match receiver {
                  SIter(_)
                  | SIterRev(_)
                  | SIter2(_)
                  | SRange(_, _, _, _)
                  | SIterMap(_, _)
                  | SIterFilter(_, _)
                  | SIterTake(_, _)
                  | SIterDrop(_, _)
                  | SIterZip(_, _)
                  | SIterConcat(_, _)
                  | SIterTakeWhile(_, _)
                  | SIterDropWhile(_, _)
                  | SIterFilterMap(_, _)
                  | SIterFlatMap(_, _)
                  | SIterMapWhile(_, _)
                  | SContainerIter(_)
                  | SHashMapKeys(_)
                  | SHashMapValues(_)
                  | SVar(_) => SIterZip(receiver, extract_expr(only.value, ctx))
                  _ =>
                    raise error_at(
                      loc, "'.zip()' on a non-iterator receiver is not supported in the subset",
                    )
                }
              }
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "concat" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.concat()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional => {
                let receiver = extract_expr(self, ctx)
                match receiver {
                  SIter(_)
                  | SIterRev(_)
                  | SIter2(_)
                  | SRange(_, _, _, _)
                  | SIterMap(_, _)
                  | SIterFilter(_, _)
                  | SIterTake(_, _)
                  | SIterDrop(_, _)
                  | SIterZip(_, _)
                  | SIterConcat(_, _)
                  | SIterTakeWhile(_, _)
                  | SIterDropWhile(_, _)
                  | SIterFilterMap(_, _)
                  | SIterFlatMap(_, _)
                  | SIterMapWhile(_, _)
                  | SContainerIter(_)
                  | SHashMapKeys(_)
                  | SHashMapValues(_) =>
                    SIterConcat(receiver, extract_expr(only.value, ctx))
                  // A `SVar` receiver may be a bound Iter
                  // (`it.concat(other)`) or an Array variable
                  // (`xs.concat(ys)`); the array form carries the
                  // receiver and is dispatched on its type at
                  // typecheck (`SConcat` handles `ResIter`).
                  _ =>
                    // `Array::concat` (frontend extension, see
                    // `SConcat`): the array form.
                    SConcat(receiver, extract_expr(only.value, ctx))
                }
              }
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "find_first" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.find_first()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional => {
                let receiver = extract_expr(self, ctx)
                match receiver {
                  SIter(_)
                  | SIterRev(_)
                  | SIter2(_)
                  | SRange(_, _, _, _)
                  | SIterMap(_, _)
                  | SIterFilter(_, _)
                  | SIterTake(_, _)
                  | SIterDrop(_, _)
                  | SIterZip(_, _)
                  | SIterConcat(_, _)
                  | SIterTakeWhile(_, _)
                  | SIterDropWhile(_, _)
                  | SIterFilterMap(_, _)
                  | SIterFlatMap(_, _)
                  | SIterMapWhile(_, _)
                  | SContainerIter(_)
                  | SHashMapKeys(_)
                  | SHashMapValues(_)
                  | SVar(_) =>
                    SIterFindFirst(receiver, extract_expr(only.value, ctx))
                  _ =>
                    raise error_at(
                      loc, "'.find_first()' on a non-iterator receiver is not supported in the subset",
                    )
                }
              }
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "any" || method_name.name == "all" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.{method_name.name}' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional => {
                let receiver = extract_expr(self, ctx)
                match receiver {
                  SIter(_)
                  | SIterRev(_)
                  | SIter2(_)
                  | SRange(_, _, _, _)
                  | SIterMap(_, _)
                  | SIterFilter(_, _)
                  | SIterTake(_, _)
                  | SIterDrop(_, _)
                  | SIterZip(_, _)
                  | SIterConcat(_, _)
                  | SIterTakeWhile(_, _)
                  | SIterDropWhile(_, _)
                  | SIterFilterMap(_, _)
                  | SIterFlatMap(_, _)
                  | SIterMapWhile(_, _)
                  | SContainerIter(_)
                  | SHashMapKeys(_)
                  | SHashMapValues(_)
                  | SVar(_) =>
                    match method_name.name {
                      "any" => SIterAny(receiver, extract_expr(only.value, ctx))
                      _ => SIterAll(receiver, extract_expr(only.value, ctx))
                    }
                  _ => {
                    // A non-iterator-shaped receiver (`xs.all(...)`,
                    // `compacted.lines.all(...)`) is an Array/String/
                    // view in core; desugar through `.iter()` so
                    // typecheck sees an Iter. A bound Iter variable
                    // (`SVar`) stays bare above.
                    let iter_receiver = SIter(receiver)
                    match method_name.name {
                      "any" => SIterAny(iter_receiver, extract_expr(only.value, ctx))
                      _ => SIterAll(iter_receiver, extract_expr(only.value, ctx))
                    }
                  }
                }
              }
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "fold" {
            // core `Iter::fold(self, init~, f)`: the initial value
            // is a named `init~` argument and `f` the only
            // positional one. Accept `init=` spelling plus the
            // positional `fold(init, f)` spelling.
            let mut init_arg : SubExpr? = None
            let mut fun_arg : SubExpr? = None
            for arg in args.to_array() {
              match arg.kind {
                Labelled(label, ..) if label.name == "init" =>
                  init_arg = Some(extract_expr(arg.value, ctx))
                Positional =>
                  match fun_arg {
                    None => fun_arg = Some(extract_expr(arg.value, ctx))
                    _ =>
                      raise error_at(
                        loc, "'.fold()' takes at most one positional argument in the subset",
                      )
                  }
                _ =>
                  raise error_at(
                    loc, "'.fold()' takes an 'init~' argument and one function argument in the subset",
                  )
              }
            }
            match (init_arg, fun_arg) {
              (Some(init_expr), Some(fun_expr)) => {
                let receiver = extract_expr(self, ctx)
                match receiver {
                  SIter(_)
                  | SIterRev(_)
                  | SIter2(_)
                  | SRange(_, _, _, _)
                  | SIterMap(_, _)
                  | SIterFilter(_, _)
                  | SIterTake(_, _)
                  | SIterDrop(_, _)
                  | SIterZip(_, _)
                  | SIterConcat(_, _)
                  | SIterTakeWhile(_, _)
                  | SIterDropWhile(_, _)
                  | SIterFilterMap(_, _)
                  | SIterFlatMap(_, _)
                  | SIterMapWhile(_, _)
                  | SContainerIter(_)
                  | SHashMapKeys(_)
                  | SHashMapValues(_)
                  | SVar(_) => SIterFold(receiver, init_expr, fun_expr)
                  _ =>
                    raise error_at(
                      loc, "'.fold()' on a non-iterator receiver is not supported in the subset",
                    )
                }
              }
              _ =>
                raise error_at(
                  loc, "'.fold()' needs an 'init~' argument and one function argument in the subset",
                )
            }
          } else if method_name.name == "take_while" ||
            method_name.name == "drop_while" ||
            method_name.name == "filter_map" ||
            method_name.name == "flat_map" ||
            method_name.name == "map_while" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.{method_name.name}' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional => {
                let receiver = extract_expr(self, ctx)
                match receiver {
                  SIter(_)
                  | SIterRev(_)
                  | SIter2(_)
                  | SRange(_, _, _, _)
                  | SIterMap(_, _)
                  | SIterFilter(_, _)
                  | SIterTake(_, _)
                  | SIterDrop(_, _)
                  | SIterZip(_, _)
                  | SIterConcat(_, _)
                  | SIterTakeWhile(_, _)
                  | SIterDropWhile(_, _)
                  | SIterFilterMap(_, _)
                  | SIterFlatMap(_, _)
                  | SIterMapWhile(_, _)
                  | SContainerIter(_)
                  | SHashMapKeys(_)
                  | SHashMapValues(_)
                  | SVar(_) =>
                    match method_name.name {
                      "take_while" =>
                        SIterTakeWhile(receiver, extract_expr(only.value, ctx))
                      "drop_while" =>
                        SIterDropWhile(receiver, extract_expr(only.value, ctx))
                      "filter_map" =>
                        SIterFilterMap(receiver, extract_expr(only.value, ctx))
                      "map_while" =>
                        SIterMapWhile(receiver, extract_expr(only.value, ctx))
                      _ => SIterFlatMap(receiver, extract_expr(only.value, ctx))
                    }
                  _ =>
                    raise error_at(
                      loc, "'.{method_name.name}' on a non-iterator receiver is not supported in the subset",
                    )
                }
              }
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "push" || method_name.name == "append" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.{method_name.name}' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional =>
                match method_name.name {
                  "push" =>
                    SPush(
                      extract_expr(self, ctx),
                      extract_expr(only.value, ctx),
                    )
                  _ =>
                    SAppend(
                      extract_expr(self, ctx),
                      extract_expr(only.value, ctx),
                    )
                }
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "iter" {
            if args.length() != 0 {
              raise error_at(loc, "'.iter()' takes no arguments in the subset")
            }
            // `Array::iter` vs `HashMap::iter` / `HashSet::iter`:
            // the receiver shape decides here. A `let mut` variable
            // receiver may be a map or a set, so the container forms
            // carry the variable name and are dispatched on its type
            // at typecheck; every other receiver is an Array
            // expression (Iter values can never be bound).
            let receiver = extract_expr(self, ctx)
            match receiver {
              SVar(name) => SContainerIter(name)
              _ => SIter(receiver)
            }
          } else if method_name.name == "rev_iter" {
            if args.length() != 0 {
              raise error_at(
                loc, "'.rev_iter()' takes no arguments in the subset",
              )
            }
            // `ArrayView::rev_iter` (core `builtin/arrayview.mbt`) /
            // `MutArrayView::rev_iter` (core
            // `builtin/mutarrayview.mbt`): reverse iteration over a
            // view. The receiver type is checked at typecheck.
            SIterRev(extract_expr(self, ctx))
          } else if method_name.name == "iter2" {
            if args.length() != 0 {
              raise error_at(loc, "'.iter2()' takes no arguments in the subset")
            }
            // `Array::iter2` / `ArrayView::iter2` /
            // `MutArrayView::iter2` / `Bytes::iter2` /
            // `BytesView::iter2` / `FixedArray::iter2` (core):
            // index-value iteration, degraded to `Iter[(Int32, T)]`.
            // No container disambiguation is needed (no
            // `HashMap`/`HashSet::iter2`), so the receiver is kept
            // as an ordinary expression and dispatched on its type
            // at typecheck.
            SIter2(extract_expr(self, ctx))
          } else if method_name.name == "map" || method_name.name == "filter" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.{method_name.name}' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional => {
                let receiver = extract_expr(self, ctx)
                // `Array::map`/`filter` (eager, immediate Array) vs
                // `Iter::map`/`filter` (lazy, returns an Iter): the
                // receiver *shape* decides here. A chain receiver
                // (`xs.iter()`, `(0..<n)`, `it.map(...)`) produces an
                // Iter; anything else (a variable, a literal, a
                // call) is an Array expression. Checking the untyped
                // shape is exact: Iter values can never be bound to
                // a variable (typecheck rejects it), so no `SVar`
                // receiver can be an Iter.
                match receiver {
                  SIter(_)
                  | SIterRev(_)
                  | SIter2(_)
                  | SRange(_, _, _, _)
                  | SIterMap(_, _)
                  | SIterFilter(_, _)
                  | SIterTake(_, _)
                  | SIterDrop(_, _)
                  | SIterZip(_, _)
                  | SIterConcat(_, _)
                  | SIterTakeWhile(_, _)
                  | SIterDropWhile(_, _)
                  | SIterFilterMap(_, _)
                  | SIterFlatMap(_, _)
                  | SIterMapWhile(_, _)
                  | SContainerIter(_)
                  | SHashMapKeys(_)
                  | SHashMapValues(_) =>
                    match method_name.name {
                      "map" => SIterMap(receiver, extract_expr(only.value, ctx))
                      _ => SIterFilter(receiver, extract_expr(only.value, ctx))
                    }
                  _ =>
                    // A `SVar` receiver may be a bound Iter
                    // (`it.map(f)` / `it.filter(f)`) or a container;
                    // the receiver's type decides at typecheck
                    // (`SMap` / `SHashMapFilter` handle `ResIter`).
                    match method_name.name {
                      "map" => SMap(receiver, extract_expr(only.value, ctx))
                      // `HashMap::filter` vs `Array::filter`: the
                      // receiver's type decides at typecheck, so
                      // non-Iter `filter` receivers keep a distinct
                      // surface form.
                      _ =>
                        SHashMapFilter(receiver, extract_expr(only.value, ctx))
                    }
                }
              }
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "get" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.get()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional =>
                SGet(extract_expr(self, ctx), extract_expr(only.value, ctx))
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "contains" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.contains()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional =>
                SContains(
                  extract_expr(self, ctx),
                  extract_expr(only.value, ctx),
                )
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "set" {
            if args.length() != 2 {
              raise error_at(
                loc, "'.set()' takes exactly two arguments in the subset",
              )
            }
            let positional : Array[SubExpr] = []
            for arg in args.to_array() {
              match arg.kind {
                Positional => positional.push(extract_expr(arg.value, ctx))
                _ =>
                  raise error_at(
                    loc, "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
            SSet(extract_expr(self, ctx), positional[0], positional[1])
          } else if method_name.name == "get_view" {
            // core `Bytes::get_view(start~ : Int32 = 0, end? : Int32)`
            // / `BytesView::get_view`: the option-returning variant.
            // Accept the labelled `start~`/`end?` spelling (the only
            // core spelling) and positional arguments in `start`,
            // `end` order; both defaults are represented as `None`.
            let mut start : SubExpr? = None
            let mut end : SubExpr? = None
            let positional : Array[SubExpr] = []
            fn set_bound(
              name : String,
              value : SubExpr,
            ) -> Unit raise FrontendError {
              if name == "start" {
                if start is Some(_) {
                  raise error_at(
                    loc, "duplicate 'start~' argument for '.get_view()' in the subset",
                  )
                } else {
                  start = Some(value)
                }
              } else if end is Some(_) {
                raise error_at(
                  loc, "duplicate 'end?' argument for '.get_view()' in the subset",
                )
              } else {
                end = Some(value)
              }
            }
            for arg in args.to_array() {
              match arg.kind {
                Positional => positional.push(extract_expr(arg.value, ctx))
                Labelled(label, ..) =>
                  match label.name {
                    "start" | "end" =>
                      set_bound(label.name, extract_expr(arg.value, ctx))
                    _ =>
                      raise error_at(
                        loc,
                        "'.get_view()' only takes 'start~' and 'end?' arguments in the subset, got '\{label.name}~'",
                      )
                  }
                LabelledOption(label~, ..) =>
                  match label.name {
                    "start" | "end" =>
                      set_bound(label.name, extract_expr(arg.value, ctx))
                    _ =>
                      raise error_at(
                        loc,
                        "'.get_view()' only takes 'start~' and 'end?' arguments in the subset, got '\{label.name}?'",
                      )
                  }
                _ =>
                  raise error_at(
                    loc, "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
            if positional.length() > 2 {
              raise error_at(
                loc, "'.get_view()' takes at most two arguments in the subset",
              )
            }
            match positional.length() {
              1 =>
                if start is Some(_) {
                  raise error_at(
                    loc, "'.get_view()' takes both labelled 'start~' and positional arguments in the subset",
                  )
                } else {
                  start = Some(positional[0])
                }
              2 =>
                if start is Some(_) || end is Some(_) {
                  raise error_at(
                    loc, "'.get_view()' takes both labelled 'start~'/'end?' and positional arguments in the subset",
                  )
                } else {
                  start = Some(positional[0])
                  end = Some(positional[1])
                }
              _ => ()
            }
            SGetView(extract_expr(self, ctx), start, end)
          } else if method_name.name == "subbytes" {
            // Frontend extension (core has no `subbytes`): positional
            // `start`, optional positional `end`.
            if args.length() != 1 && args.length() != 2 {
              raise error_at(
                loc, "'.subbytes()' takes one or two arguments in the subset",
              )
            }
            let positional : Array[SubExpr] = []
            for arg in args.to_array() {
              match arg.kind {
                Positional => positional.push(extract_expr(arg.value, ctx))
                _ =>
                  raise error_at(
                    loc, "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
            match positional.length() {
              1 => SBytesSubbytes(extract_expr(self, ctx), positional[0], None)
              _ =>
                SBytesSubbytes(
                  extract_expr(self, ctx),
                  positional[0],
                  Some(positional[1]),
                )
            }
          } else if method_name.name == "mut_view" ||
            method_name.name == "exact_view" ||
            method_name.name == "clamped_view" ||
            method_name.name == "view" ||
            method_name.name == "sub" {
            // core: `mut_view(start~ : Int32 = 0, end? : Int32)` /
            // `exact_view(start~ : Int32 = 0, end? : Int32)`. `view`
            // and `sub` are deprecated aliases of `exact_view` (trap
            // semantics, not `clamped_view`) and share its argument
            // parsing. Accept the labelled `start~`/`end?` spelling
            // (the only core spelling) and positional arguments in
            // `start`, `end` order; both defaults are represented as
            // `None`.
            let mut start : SubExpr? = None
            let mut end : SubExpr? = None
            let positional : Array[SubExpr] = []
            fn set_bound(
              name : String,
              value : SubExpr,
            ) -> Unit raise FrontendError {
              if name == "start" {
                if start is Some(_) {
                  raise error_at(
                    loc,
                    "duplicate 'start~' argument for '.\{method_name.name}' in the subset",
                  )
                } else {
                  start = Some(value)
                }
              } else if end is Some(_) {
                raise error_at(
                  loc,
                  "duplicate 'end?' argument for '.\{method_name.name}' in the subset",
                )
              } else {
                end = Some(value)
              }
            }
            for arg in args.to_array() {
              match arg.kind {
                Positional => positional.push(extract_expr(arg.value, ctx))
                Labelled(label, ..) =>
                  match label.name {
                    "start" | "end" =>
                      set_bound(label.name, extract_expr(arg.value, ctx))
                    _ =>
                      raise error_at(
                        loc,
                        "'.{method_name.name}' only takes 'start~' and 'end?' arguments in the subset, got '\{label.name}~'",
                      )
                  }
                LabelledOption(label~, ..) =>
                  match label.name {
                    "start" | "end" =>
                      set_bound(label.name, extract_expr(arg.value, ctx))
                    _ =>
                      raise error_at(
                        loc,
                        "'.{method_name.name}' only takes 'start~' and 'end?' arguments in the subset, got '\{label.name}?'",
                      )
                  }
                LabelledPun(label) =>
                  // `start~`/`end~` pun: the parser fills the value
                  // with an Ident of the label, so it binds by name
                  // exactly like `Labelled`; unknown pun names are
                  // rejected with the same whitelist.
                  match label.name {
                    "start" | "end" =>
                      set_bound(label.name, extract_expr(arg.value, ctx))
                    _ =>
                      raise error_at(
                        loc,
                        "'.{method_name.name}' only takes 'start~' and 'end?' arguments in the subset, got '\{label.name}~'",
                      )
                  }
                _ =>
                  raise error_at(
                    loc, "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
            if positional.length() > 2 {
              raise error_at(
                loc, "'.{method_name.name}' takes at most two arguments in the subset",
              )
            }
            match positional.length() {
              1 =>
                if start is Some(_) {
                  raise error_at(
                    loc, "'.{method_name.name}' takes both labelled 'start~' and positional arguments in the subset",
                  )
                } else {
                  start = Some(positional[0])
                }
              2 =>
                if start is Some(_) || end is Some(_) {
                  raise error_at(
                    loc, "'.{method_name.name}' takes both labelled 'start~'/'end?' and positional arguments in the subset",
                  )
                } else {
                  start = Some(positional[0])
                  end = Some(positional[1])
                }
              _ => ()
            }
            match method_name.name {
              "mut_view" => SMutArrayView(extract_expr(self, ctx), start, end)
              "clamped_view" =>
                SClampedView(extract_expr(self, ctx), start, end)
              _ => SExactView(extract_expr(self, ctx), start, end)
            }
          } else if method_name.name == "blit_from_array" {
            // core `MutArrayView::blit_from_array(source,
            // dst_offset~ : Int32 = 0)`: exactly one positional
            // argument (the source view); `dst_offset` is labelled
            // only (default `None` = 0), duplicates / unknown labels
            // rejected.
            let mut source : SubExpr? = None
            let mut dst_offset : SubExpr? = None
            for arg in args.to_array() {
              match arg.kind {
                Positional =>
                  if source is Some(_) {
                    raise error_at(
                      loc, "'.blit_from_array()' takes exactly one positional source argument in the subset",
                    )
                  } else {
                    source = Some(extract_expr(arg.value, ctx))
                  }
                Labelled(label, ..) | LabelledOption(label~, ..) =>
                  if label.name != "dst_offset" {
                    raise error_at(
                      loc,
                      "'.blit_from_array()' only takes a 'dst_offset~' labelled argument in the subset, got '\{label.name}~'",
                    )
                  } else if dst_offset is Some(_) {
                    raise error_at(
                      loc, "duplicate 'dst_offset~' argument for '.blit_from_array()' in the subset",
                    )
                  } else {
                    dst_offset = Some(extract_expr(arg.value, ctx))
                  }
                _ =>
                  raise error_at(
                    loc, "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
            match source {
              Some(src) =>
                SBlitFromArray(extract_expr(self, ctx), src, dst_offset)
              None =>
                raise error_at(
                  loc, "'.blit_from_array()' takes exactly one positional source argument in the subset",
                )
            }
          } else if method_name.name == "blit_from_bytes" {
            // `FixedArray::blit_from_bytes(self, bytes_offset, src,
            // src_offset, length)`: exactly four positional
            // arguments; labelled arguments are rejected.
            if args.length() != 4 {
              raise error_at(
                loc, "'.blit_from_bytes()' takes exactly four arguments in the subset",
              )
            }
            let positional : Array[SubExpr] = []
            for arg in args.to_array() {
              match arg.kind {
                Positional => positional.push(extract_expr(arg.value, ctx))
                _ =>
                  raise error_at(
                    loc, "'.blit_from_bytes()' takes only positional arguments in the subset",
                  )
              }
            }
            SFixedArrayBlitFromBytes(
              extract_expr(self, ctx),
              positional[0],
              positional[1],
              positional[2],
              positional[3],
            )
          } else if method_name.name == "blit_from_bytesview" {
            // `FixedArray::blit_from_bytesview(self, bytes_offset,
            // src)`: exactly two positional arguments.
            if args.length() != 2 {
              raise error_at(
                loc, "'.blit_from_bytesview()' takes exactly two arguments in the subset",
              )
            }
            let positional : Array[SubExpr] = []
            for arg in args.to_array() {
              match arg.kind {
                Positional => positional.push(extract_expr(arg.value, ctx))
                _ =>
                  raise error_at(
                    loc, "'.blit_from_bytesview()' takes only positional arguments in the subset",
                  )
              }
            }
            SFixedArrayBlitFromBytesView(
              extract_expr(self, ctx),
              positional[0],
              positional[1],
            )
          } else if method_name.name == "slice" {
            if args.length() != 1 && args.length() != 2 {
              raise error_at(
                loc, "'.slice()' takes one or two arguments in the subset",
              )
            }
            let positional : Array[SubExpr] = []
            for arg in args.to_array() {
              match arg.kind {
                Positional => positional.push(extract_expr(arg.value, ctx))
                _ =>
                  raise error_at(
                    loc, "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
            match positional.length() {
              1 => SSlice(extract_expr(self, ctx), positional[0], None)
              _ =>
                SSlice(
                  extract_expr(self, ctx),
                  positional[0],
                  Some(positional[1]),
                )
            }
          } else if method_name.name == "rev" ||
            method_name.name == "rev_in_place" {
            if args.length() != 0 {
              raise error_at(
                loc,
                "'.\{method_name.name}' takes no arguments in the subset",
              )
            }
            let receiver = extract_expr(self, ctx)
            if method_name.name == "rev_in_place" {
              match receiver {
                SVar(name) => SRevInPlace(name)
                _ => SRevInPlaceView(receiver)
              }
            } else {
              SRev(receiver)
            }
          } else if method_name.name == "sort" {
            if args.length() != 0 {
              raise error_at(loc, "'.sort()' takes no arguments in the subset")
            }
            match extract_expr(self, ctx) {
              SVar(name) => SSort(name)
              receiver => SSortView(receiver)
            }
          } else if method_name.name == "sort_by" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.sort_by()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            let cmp = match only.kind {
              Positional => extract_expr(only.value, ctx)
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
            match extract_expr(self, ctx) {
              SVar(name) => SSortBy(name, cmp)
              receiver => SSortByView(receiver, cmp)
            }
          } else if method_name.name == "sort_by_key" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.sort_by_key()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            let map = match only.kind {
              Positional => extract_expr(only.value, ctx)
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
            match extract_expr(self, ctx) {
              SVar(name) => SSortByKey(name, map)
              receiver => SSortByKeyView(receiver, map)
            }
          } else if method_name.name == "blit_to" &&
            args.to_array().any(fn(arg) {
              match arg.kind {
                Labelled(label) | LabelledPun(label) => label.name == "len"
                _ => false
              }
            }) {
            // Core `FixedArray::blit_to(self, dst, len~, src_offset~?,
            // dst_offset~?)`: bounds-checked bulk copy, desugared to
            // the unchecked `SFixedArrayCopy` (dst, dst_offset, self,
            // src_offset, len) — the bounds guard is the caller's
            // responsibility in the subset, mirroring the
            // `unsafe_blit` spellings. `len~` is required; offsets
            // default to 0. `Array::blit_to` (which grows the
            // destination) stays rejected at typecheck: the copy
            // node requires a `FixedArray`/`UninitializedArray`
            // destination family here.
            let mut dst : SubExpr? = None
            let mut len : SubExpr? = None
            let mut src_offset : SubExpr? = None
            let mut dst_offset : SubExpr? = None
            for arg in args.to_array() {
              match arg.kind {
                Positional =>
                  if dst is Some(_) {
                    raise error_at(
                      loc, "'.blit_to()' takes exactly one positional 'dst' argument in the subset",
                    )
                  } else {
                    dst = Some(extract_expr(arg.value, ctx))
                  }
                Labelled(label) =>
                  match label.name {
                    "len" =>
                      if len is Some(_) {
                        raise error_at(
                          loc, "duplicate 'len~' argument for '.blit_to()' in the subset",
                        )
                      } else {
                        len = Some(extract_expr(arg.value, ctx))
                      }
                    "src_offset" =>
                      if src_offset is Some(_) {
                        raise error_at(
                          loc, "duplicate 'src_offset~' argument for '.blit_to()' in the subset",
                        )
                      } else {
                        src_offset = Some(extract_expr(arg.value, ctx))
                      }
                    "dst_offset" =>
                      if dst_offset is Some(_) {
                        raise error_at(
                          loc, "duplicate 'dst_offset~' argument for '.blit_to()' in the subset",
                        )
                      } else {
                        dst_offset = Some(extract_expr(arg.value, ctx))
                      }
                    _ =>
                      raise error_at(
                        loc,
                        "'.blit_to()' only takes 'len~', 'src_offset~' and 'dst_offset~' labelled arguments in the subset, got '\{label.name}~'",
                      )
                  }
                _ =>
                  raise error_at(
                    loc, "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
            match (dst, len) {
              (Some(dst_expr), Some(len_expr)) =>
                SFixedArrayCopy(
                  dst_expr,
                  match dst_offset {
                    Some(offset) => offset
                    None => SIntLit(0)
                  },
                  extract_expr(self, ctx),
                  match src_offset {
                    Some(offset) => offset
                    None => SIntLit(0)
                  },
                  len_expr,
                )
              _ =>
                raise error_at(
                  loc, "'.blit_to()' requires a positional 'dst' and 'len~' in the subset",
                )
            }
          } else if method_name.name == "copy" {
            if args.length() != 0 {
              raise error_at(loc, "'.copy()' takes no arguments in the subset")
            }
            SCopy(extract_expr(self, ctx))
          } else if method_name.name == "contains_all" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.contains_all()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional =>
                SContainsAll(
                  extract_expr(self, ctx),
                  extract_expr(only.value, ctx),
                )
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "substring" ||
            method_name.name == "unsafe_substring" {
            // `unsafe_substring(start~, end~)` (core `builtin/string.mbt`,
            // `#intrinsic("%string.substring")`) takes labelled
            // arguments; the plain `substring` takes positionals. Both
            // lower through `SSubstring` (the lowering's range check
            // passes for the in-bounds offsets callers supply).
            let mut start : SubExpr? = None
            let mut end : SubExpr? = None
            for arg in args.to_array() {
              match arg.kind {
                Positional =>
                  match start {
                    None => start = Some(extract_expr(arg.value, ctx))
                    Some(_) =>
                      match end {
                        None => end = Some(extract_expr(arg.value, ctx))
                        Some(_) =>
                          raise error_at(
                            loc,
                            "'.substring()' takes at most two arguments in the subset",
                          )
                      }
                  }
                Labelled(label) =>
                  match label.name {
                    "start" =>
                      if start is Some(_) {
                        raise error_at(
                          loc, "duplicate 'start~' argument for '.\{method_name.name}()' in the subset",
                        )
                      } else {
                        start = Some(extract_expr(arg.value, ctx))
                      }
                    "end" =>
                      if end is Some(_) {
                        raise error_at(
                          loc, "duplicate 'end~' argument for '.\{method_name.name}()' in the subset",
                        )
                      } else {
                        end = Some(extract_expr(arg.value, ctx))
                      }
                    _ =>
                      raise error_at(
                        loc,
                        "'.{method_name.name}()' only takes 'start~' and 'end~' labelled arguments in the subset, got '\{label.name}~'",
                      )
                  }
                _ =>
                  raise error_at(
                    loc, "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
            match start {
              Some(start_expr) =>
                SSubstring(
                  extract_expr(self, ctx),
                  start_expr,
                  end,
                )
              None =>
                raise error_at(
                  loc, "'.{method_name.name}()' requires a 'start' argument in the subset",
                )
            }
          } else if method_name.name == "find" || method_name.name == "index_of" {
            // `find` is core's current name; `index_of` is accepted as
            // an alias spelling (see `SStringFind`).
            if args.length() != 1 {
              raise error_at(
                loc, "'.{method_name.name}' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional =>
                SStringFind(
                  extract_expr(self, ctx),
                  extract_expr(only.value, ctx),
                )
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "split" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.split()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional =>
                SStringSplit(
                  extract_expr(self, ctx),
                  extract_expr(only.value, ctx),
                )
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "trim" {
            // `chars~` is a labelled argument in core; an unlabelled
            // positional argument is rejected, mirroring `contains`.
            if args.length() > 1 {
              raise error_at(
                loc, "'.trim()' takes at most one labelled 'chars~' argument in the subset",
              )
            }
            let mut chars : SubExpr? = None
            for arg in args.to_array() {
              match arg.kind {
                Positional =>
                  raise error_at(
                    loc, "'.trim()' argument must be labelled 'chars~' in the subset",
                  )
                Labelled(label) =>
                  if label.name != "chars" {
                    raise error_at(
                      loc, "'.trim()' argument must be labelled 'chars~' in the subset",
                    )
                  } else {
                    chars = Some(extract_expr(arg.value, ctx))
                  }
                _ =>
                  raise error_at(
                    loc, "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
            SStringTrim(extract_expr(self, ctx), chars)
          } else if method_name.name == "to_lower" ||
            method_name.name == "to_upper" {
            if args.length() != 0 {
              raise error_at(
                loc,
                "'.\{method_name.name}' takes no arguments in the subset",
              )
            }
            SStringCase(extract_expr(self, ctx), method_name.name == "to_lower")
          } else if method_name.name == "to_string" {
            match extract_to_string_radix(args, loc, ctx) {
              None => SToString(extract_expr(self, ctx))
              Some(radix) => SToStringRadix(extract_expr(self, ctx), radix)
            }
          } else if method_name.name == "to_bytes" {
            if args.length() != 0 {
              raise error_at(
                loc, "'.to_bytes()' takes no arguments in the subset",
              )
            }
            SStringToBytes(extract_expr(self, ctx))
          } else if method_name.name == "to_array" {
            if args.length() != 0 {
              raise error_at(
                loc, "'.to_array()' takes no arguments in the subset",
              )
            }
            let receiver = extract_expr(self, ctx)
            // `Iter::to_array` (consumes the iterator) vs
            // `HashSet::to_array` / `Bytes::to_array` /
            // `HashMap::to_array`: the receiver shape decides for
            // Iter chains; the rest is dispatched on the receiver
            // type at typecheck.
            match receiver {
              SIter(_)
              | SIterRev(_)
              | SIter2(_)
              | SRange(_, _, _, _)
              | SIterMap(_, _)
              | SIterFilter(_, _)
              | SIterTake(_, _)
              | SIterDrop(_, _)
              | SIterZip(_, _)
              | SIterConcat(_, _)
              | SIterTakeWhile(_, _)
              | SIterDropWhile(_, _)
              | SIterFilterMap(_, _)
              | SIterFlatMap(_, _)
              | SIterMapWhile(_, _)
              | SContainerIter(_)
              | SHashMapKeys(_)
              | SHashMapValues(_) => SIterCollect(receiver)
              // A `SVar` receiver may be a bound Iter
              // (`it.to_array()`) or a container; the type
              // decides at typecheck (`SHashMapToArray` handles
              // `ResIter`).
              _ => SHashMapToArray(receiver)
            }
          } else if method_name.name == "remove" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.remove()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional =>
                match extract_expr(self, ctx) {
                  SVar(name) =>
                    SContainerRemove(name, extract_expr(only.value, ctx))
                  // A non-variable receiver (a field access such as
                  // `self.waiters.remove(waiter)`) is a declared
                  // `Queue::remove` / `Type::remove` call, not the
                  // builtin HashMap/HashSet removal: fall through
                  // to the generic `SMethodCall` dispatch below.
                  _ => {
                    let (arguments, labelled) = extract_call_args(
                      args, loc, ctx,
                    )
                    SMethodCall(
                      extract_expr(self, ctx),
                      method_name.name,
                      arguments,
                      labelled,
                    )
                  }
                }
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "insert" {
            if args.length() == 2 {
              // `xs.insert(index, value)`: core `Array::insert`
              // on a `let mut` variable receiver. Non-variable
              // receivers are declared `Type::insert` calls and
              // fall through to the generic `SMethodCall`
              // dispatch below.
              let arr = args.to_array()
              match (arr[0].kind, arr[1].kind) {
                (Positional, Positional) =>
                  match extract_expr(self, ctx) {
                    SVar(_) =>
                      SArrayInsert(
                        extract_expr(self, ctx),
                        extract_expr(arr[0].value, ctx),
                        extract_expr(arr[1].value, ctx),
                      )
                    _ => {
                      let (arguments, labelled) = extract_call_args(
                        args, loc, ctx,
                      )
                      SMethodCall(
                        extract_expr(self, ctx),
                        method_name.name,
                        arguments,
                        labelled,
                      )
                    }
                  }
                _ =>
                  raise error_at(
                    loc,
                    "labelled/optional arguments are not supported in the subset",
                  )
              }
            } else if args.length() != 1 {
              raise error_at(
                loc, "'.insert()' takes one or two arguments in the subset",
              )
            } else {
              let only = args.to_array()[0]
              match only.kind {
                Positional =>
                  match extract_expr(self, ctx) {
                    SVar(name) =>
                      SHashSetInsert(name, extract_expr(only.value, ctx))
                    // A non-variable receiver (a field access such
                    // as `target.downstream.insert(coro)`) is a
                    // declared `Set::insert` / `Type::insert` call,
                    // not the builtin HashSet insertion: fall
                    // through to the generic `SMethodCall` dispatch
                    // below.
                    _ => {
                      let (arguments, labelled) = extract_call_args(
                        args, loc, ctx,
                      )
                      SMethodCall(
                        extract_expr(self, ctx),
                        method_name.name,
                        arguments,
                        labelled,
                      )
                    }
                  }
                _ =>
                  raise error_at(
                    loc,
                    "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
          } else if method_name.name == "clear" {
            if args.length() != 0 {
              raise error_at(loc, "'.clear()' takes no arguments in the subset")
            }
            match extract_expr(self, ctx) {
              SVar(name) => SClear(name)
              SField(recv, field) => SClearField(recv, field)
              _ =>
                raise error_at(
                  loc, "'.clear()' receiver must be a 'let mut' variable or field in the subset",
                )
            }
          } else if method_name.name == "keys" || method_name.name == "values" {
            if args.length() != 0 {
              raise error_at(
                loc, "'.{method_name.name}()' takes no arguments in the subset",
              )
            }
            let receiver = extract_expr(self, ctx)
            match method_name.name {
              "keys" => SHashMapKeys(receiver)
              _ => SHashMapValues(receiver)
            }
          } else if method_name.name == "get_or_default" {
            if args.length() != 2 {
              raise error_at(
                loc, "'.get_or_default()' takes exactly two arguments in the subset",
              )
            }
            let positional : Array[SubExpr] = []
            for arg in args.to_array() {
              match arg.kind {
                Positional => positional.push(extract_expr(arg.value, ctx))
                _ =>
                  raise error_at(
                    loc, "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
            SHashMapGetOrDefault(
              extract_expr(self, ctx),
              positional[0],
              positional[1],
            )
          } else if method_name.name == "update" && args.length() == 2 {
            // The HashMap form (`m.update(key, f)`) only applies
            // when the receiver is a `let mut` variable; a
            // one-argument user method named `update` (e.g.
            // `self.engine.update(data)` on a struct field) falls
            // through to the generic `SMethodCall` dispatch, which
            // resolves it through the receiver's impl. A two-
            // argument call on a non-variable receiver keeps the
            // HashMap shape error below.
            match extract_expr(self, ctx) {
              SVar(name) => {
                let positional : Array[SubExpr] = []
                for arg in args.to_array() {
                  match arg.kind {
                    Positional => positional.push(extract_expr(arg.value, ctx))
                    _ =>
                      raise error_at(
                        loc, "labelled/optional arguments are not supported in the subset",
                      )
                  }
                }
                SHashMapUpdate(name, positional[0], positional[1])
              }
              _ =>
                raise error_at(
                  loc, "'.update()' receiver must be a 'let mut' variable in the subset",
                )
            }
          } else if method_name.name == "remove_and_get" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.remove_and_get()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional =>
                match extract_expr(self, ctx) {
                  SVar(name) =>
                    SHashMapRemoveAndGet(name, extract_expr(only.value, ctx))
                  _ =>
                    raise error_at(
                      loc, "'.remove_and_get()' receiver must be a 'let mut' variable in the subset",
                    )
                }
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "get_or_init" {
            if args.length() != 2 {
              raise error_at(
                loc, "'.get_or_init()' takes exactly two arguments in the subset",
              )
            }
            let positional : Array[SubExpr] = []
            for arg in args.to_array() {
              match arg.kind {
                Positional => positional.push(extract_expr(arg.value, ctx))
                _ =>
                  raise error_at(
                    loc, "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
            match extract_expr(self, ctx) {
              SVar(name) =>
                SHashMapGetOrInit(name, positional[0], positional[1])
              _ =>
                raise error_at(
                  loc, "'.get_or_init()' receiver must be a 'let mut' variable in the subset",
                )
            }
          } else if method_name.name == "update_or_default" {
            if args.length() != 3 {
              raise error_at(
                loc, "'.update_or_default()' takes exactly three arguments in the subset",
              )
            }
            let positional : Array[SubExpr] = []
            for arg in args.to_array() {
              match arg.kind {
                Positional => positional.push(extract_expr(arg.value, ctx))
                _ =>
                  raise error_at(
                    loc, "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
            match extract_expr(self, ctx) {
              SVar(name) =>
                SHashMapUpdateOrDefault(
                  name,
                  positional[0],
                  positional[1],
                  positional[2],
                )
              _ =>
                raise error_at(
                  loc, "'.update_or_default()' receiver must be a 'let mut' variable in the subset",
                )
            }
          } else if method_name.name == "each" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.each()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional => {
                let receiver = extract_expr(self, ctx)
                // `Iter2::each` (via the degraded `Iter[(Int, T)]`
                // chain) vs `HashMap::each` (a `let mut` variable):
                // chain receivers are Iter by shape, as for
                // `map`/`filter`. An `SVar` receiver may be a bound
                // Iter (`let it = ...` / `let mut it = ...`) or a
                // `let mut` map; the receiver's type decides at
                // typecheck (`SHashMapEach` dispatches on `TyIter`).
                match receiver {
                  SIter(_)
                  | SIterRev(_)
                  | SIter2(_)
                  | SRange(_, _, _, _)
                  | SIterMap(_, _)
                  | SIterFilter(_, _)
                  | SIterTake(_, _)
                  | SIterDrop(_, _)
                  | SIterZip(_, _)
                  | SIterConcat(_, _)
                  | SIterTakeWhile(_, _)
                  | SIterDropWhile(_, _)
                  | SIterFilterMap(_, _)
                  | SIterFlatMap(_, _)
                  | SIterMapWhile(_, _)
                  | SContainerIter(_)
                  | SHashMapKeys(_)
                  | SHashMapValues(_) =>
                    SIterEach(receiver, extract_expr(only.value, ctx))
                  SVar(name) =>
                    SHashMapEach(name, extract_expr(only.value, ctx))
                  _ =>
                    raise error_at(
                      loc, "'.each()' receiver must be an iterator chain or a 'let mut' variable in the subset",
                    )
                }
              }
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "union" ||
            method_name.name == "intersection" ||
            method_name.name == "difference" ||
            method_name.name == "symmetric_difference" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.{method_name.name}()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional =>
                SHashSetAlgebra(
                  method_name.name,
                  extract_expr(self, ctx),
                  extract_expr(only.value, ctx),
                )
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "is_disjoint" ||
            method_name.name == "is_subset" ||
            method_name.name == "is_superset" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.{method_name.name}()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional =>
                SHashSetPredicate(
                  method_name.name,
                  extract_expr(self, ctx),
                  extract_expr(only.value, ctx),
                )
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "merge" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.merge()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional =>
                SHashMapMerge(
                  extract_expr(self, ctx),
                  extract_expr(only.value, ctx),
                )
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "retain" {
            if args.length() != 1 {
              raise error_at(
                loc, "'.retain()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional =>
                match extract_expr(self, ctx) {
                  SVar(name) =>
                    SContainerRetain(name, extract_expr(only.value, ctx))
                  _ =>
                    raise error_at(
                      loc, "'.retain()' receiver must be a 'let mut' variable in the subset",
                    )
                }
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "start_offset" {
            if args.length() != 0 {
              raise error_at(
                loc, "'.start_offset()' takes no arguments in the subset",
              )
            }
            SStartOffset(extract_expr(self, ctx))
          } else if method_name.name == "at" {
            // core `StringView::at(index : Int32)` (the `%stringview.get`
            // intrinsic): exactly one positional argument, bounds
            // checked at lowering; desugars to indexing, like
            // `Array::at` / `Bytes::at`.
            if args.length() != 1 {
              raise error_at(
                loc, "'.at()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional =>
                SIndexGet(
                  extract_expr(self, ctx),
                  extract_expr(only.value, ctx),
                )
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "code_units" {
            // core `String::code_units` / `StringView::code_units`:
            // no arguments; materialized at lowering.
            if args.length() != 0 {
              raise error_at(
                loc, "'.code_units()' takes no arguments in the subset",
              )
            }
            SStringCodeUnits(extract_expr(self, ctx))
          } else if method_name.name == "unsafe_range_equal" {
            // core `Bytes::unsafe_range_equal(self, start~, other,
            // other_start~, len~)`: labelled `start` / `other_start`
            // / `len`, with `other` the one positional argument
            // (interleaved in core's parameter order). Labelled
            // only, duplicates / unknown labels rejected.
            let mut start : SubExpr? = None
            let mut other : SubExpr? = None
            let mut other_start : SubExpr? = None
            let mut len : SubExpr? = None
            for arg in args.to_array() {
              match arg.kind {
                Labelled(label, ..) =>
                  match label.name {
                    "start" =>
                      if start is Some(_) {
                        raise error_at(
                          loc, "duplicate 'start~' argument for '.unsafe_range_equal()' in the subset",
                        )
                      } else {
                        start = Some(extract_expr(arg.value, ctx))
                      }
                    "other_start" =>
                      if other_start is Some(_) {
                        raise error_at(
                          loc, "duplicate 'other_start~' argument for '.unsafe_range_equal()' in the subset",
                        )
                      } else {
                        other_start = Some(extract_expr(arg.value, ctx))
                      }
                    "len" =>
                      if len is Some(_) {
                        raise error_at(
                          loc, "duplicate 'len~' argument for '.unsafe_range_equal()' in the subset",
                        )
                      } else {
                        len = Some(extract_expr(arg.value, ctx))
                      }
                    _ =>
                      raise error_at(
                        loc,
                        "'.unsafe_range_equal()' only takes 'start~', 'other_start~' and 'len~' labelled arguments in the subset, got '\{label.name}~'",
                      )
                  }
                Positional =>
                  if other is Some(_) {
                    raise error_at(
                      loc, "'.unsafe_range_equal()' takes exactly one positional 'other' argument in the subset",
                    )
                  } else {
                    other = Some(extract_expr(arg.value, ctx))
                  }
                _ =>
                  raise error_at(
                    loc, "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
            match (start, other, other_start, len) {
              (Some(s), Some(o), Some(os), Some(l)) =>
                SBytesRangeEqual(extract_expr(self, ctx), s, o, os, l)
              _ =>
                raise error_at(
                  loc, "'.unsafe_range_equal()' requires 'start~', a positional 'other', 'other_start~' and 'len~' in the subset",
                )
            }
          } else if method_name.name == "unsafe_get" {
            // core `ArrayView::unsafe_get(index : Int32)` /
            // `MutArrayView::unsafe_get`: exactly one positional
            // argument, no bounds check at lowering.
            if args.length() != 1 {
              raise error_at(
                loc, "'.unsafe_get()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional =>
                SUnsafeGet(
                  extract_expr(self, ctx),
                  extract_expr(only.value, ctx),
                )
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "unsafe_set" {
            // core `MutArrayView::unsafe_set(index : Int32, value : T)`:
            // exactly two positional arguments, no bounds check.
            if args.length() != 2 {
              raise error_at(
                loc, "'.unsafe_set()' takes exactly two arguments in the subset",
              )
            }
            let positional : Array[SubExpr] = []
            for arg in args.to_array() {
              match arg.kind {
                Positional => positional.push(extract_expr(arg.value, ctx))
                _ =>
                  raise error_at(
                    loc, "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
            SUnsafeSet(extract_expr(self, ctx), positional[0], positional[1])
          } else if method_name.name == "unsafe_view" {
            // core `ArrayView::unsafe_view(start~ : Int32, end~ : Int32)`
            // / `MutArrayView::unsafe_view` / `FixedArray::unsafe_view`:
            // both bounds are required labelled arguments (core has
            // no defaults, unlike `exact_view`); positional, unknown
            // or duplicate labels are rejected.
            let mut start : SubExpr? = None
            let mut end : SubExpr? = None
            for arg in args.to_array() {
              // `start~`/`end~` pun (`LabelledPun`, value is the
              // parser-filled Ident of the label) and `start=v`/
              // `end=v` (`Labelled`) both bind by name.
              let label_name = match arg.kind {
                Labelled(l, ..) => Some(l.name)
                LabelledPun(l) => Some(l.name)
                _ => None
              }
              match label_name {
                Some("start") =>
                  if start is Some(_) {
                    raise error_at(
                      loc, "duplicate 'start~' argument for '.unsafe_view()' in the subset",
                    )
                  } else {
                    start = Some(extract_expr(arg.value, ctx))
                  }
                Some("end") =>
                  if end is Some(_) {
                    raise error_at(
                      loc, "duplicate 'end~' argument for '.unsafe_view()' in the subset",
                    )
                  } else {
                    end = Some(extract_expr(arg.value, ctx))
                  }
                Some(other) =>
                  raise error_at(
                    loc,
                    "'.unsafe_view()' only takes 'start~' and 'end~' labelled arguments in the subset, got '\{other}~'",
                  )
                None =>
                  raise error_at(
                    loc, "'.unsafe_view()' takes only labelled 'start~'/'end~' arguments in the subset",
                  )
              }
            }
            match (start, end) {
              (Some(s), Some(e)) => SUnsafeView(extract_expr(self, ctx), s, e)
              _ =>
                raise error_at(
                  loc, "'.unsafe_view()' requires both 'start~' and 'end~' in the subset",
                )
            }
          } else if method_name.name == "unsafe_mut_view" {
            // core `Array::unsafe_mut_view(start~ : Int32, end~ : Int32)`
            // / `MutArrayView::unsafe_mut_view`: both bounds are
            // required labelled arguments (no defaults).
            let mut start : SubExpr? = None
            let mut end : SubExpr? = None
            for arg in args.to_array() {
              // As in `.unsafe_view()`: `start~`/`end~` puns and
              // `start=v`/`end=v` both bind by name.
              let label_name = match arg.kind {
                Labelled(l, ..) => Some(l.name)
                LabelledPun(l) => Some(l.name)
                _ => None
              }
              match label_name {
                Some("start") =>
                  if start is Some(_) {
                    raise error_at(
                      loc, "duplicate 'start~' argument for '.unsafe_mut_view()' in the subset",
                    )
                  } else {
                    start = Some(extract_expr(arg.value, ctx))
                  }
                Some("end") =>
                  if end is Some(_) {
                    raise error_at(
                      loc, "duplicate 'end~' argument for '.unsafe_mut_view()' in the subset",
                    )
                  } else {
                    end = Some(extract_expr(arg.value, ctx))
                  }
                Some(other) =>
                  raise error_at(
                    loc,
                    "'.unsafe_mut_view()' only takes 'start~' and 'end~' labelled arguments in the subset, got '\{other}~'",
                  )
                None =>
                  raise error_at(
                    loc, "'.unsafe_mut_view()' takes only labelled 'start~'/'end~' arguments in the subset",
                  )
              }
            }
            match (start, end) {
              (Some(s), Some(e)) =>
                SUnsafeMutView(extract_expr(self, ctx), s, e)
              _ =>
                raise error_at(
                  loc, "'.unsafe_mut_view()' requires both 'start~' and 'end~' in the subset",
                )
            }
          } else if method_name.name == "unsafe_read_uint16_le" ||
            method_name.name == "unsafe_read_uint16_be" ||
            method_name.name == "unsafe_read_uint32_le" ||
            method_name.name == "unsafe_read_uint32_be" ||
            method_name.name == "unsafe_read_uint64_le" ||
            method_name.name == "unsafe_read_uint64_be" {
            // core `Bytes::unsafe_read_uint*` (`#intrinsic`): exactly
            // one positional index; receiver validation at typecheck.
            if args.length() != 1 {
              raise error_at(
                loc, "'.unsafe_read_uint*()' takes exactly one argument in the subset",
              )
            }
            let only = args.to_array()[0]
            match only.kind {
              Positional =>
                SBytesReadInt(
                  extract_expr(self, ctx),
                  extract_expr(only.value, ctx),
                  bytes_int_kind("%bytes." + method_name.name),
                )
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          } else if method_name.name == "unsafe_write_uint16_le" ||
            method_name.name == "unsafe_write_uint16_be" ||
            method_name.name == "unsafe_write_uint32_le" ||
            method_name.name == "unsafe_write_uint32_be" ||
            method_name.name == "unsafe_write_uint64_le" ||
            method_name.name == "unsafe_write_uint64_be" {
            // core `FixedArray::unsafe_write_uint*` (`#intrinsic`):
            // positional index and value; receiver validation at
            // typecheck.
            if args.length() != 2 {
              raise error_at(
                loc, "'.unsafe_write_uint*()' takes exactly two arguments in the subset",
              )
            }
            let positional : Array[SubExpr] = []
            for arg in args.to_array() {
              match arg.kind {
                Positional => positional.push(extract_expr(arg.value, ctx))
                _ =>
                  raise error_at(
                    loc, "labelled/optional arguments are not supported in the subset",
                  )
              }
            }
            SBytesWriteInt(
              extract_expr(self, ctx),
              positional[0],
              positional[1],
              bytes_int_kind("%bytes." + method_name.name),
            )
          } else if method_name.name == "to_owned" {
            if args.length() != 0 {
              raise error_at(
                loc, "'.to_owned()' takes no arguments in the subset",
              )
            }
            STOOwned(extract_expr(self, ctx))
          } else if method_name.name == "fill" {
            // `FixedArray::fill(self, value, start~ = 0, end?)`
            // (core `builtin/fixedarray.mbt`): the first positional
            // argument is the value, `start~` / `end?` are labelled.
            // Other receivers (`Array::fill`, `String::fill`) fall
            // through to the generic `SMethodCall` arm.
            let (positional, labelled) = extract_call_args(args, loc, ctx)
            if positional.length() != 1 {
              raise error_at(
                loc, "'.fill()' takes exactly one positional argument in the subset",
              )
            }
            let mut start : SubExpr? = None
            let mut end : SubExpr? = None
            for (label, expr, is_option) in labelled {
              match label {
                "start" =>
                  if is_option {
                    raise error_at(
                      loc, "'.fill()' 'start~' must be a plain labelled argument in the subset",
                    )
                  } else if start.is_some() {
                    raise error_at(
                      loc, "duplicate 'start~' argument in '.fill()' in the subset",
                    )
                  } else {
                    start = Some(expr)
                  }
                "end" =>
                  if end.is_some() {
                    raise error_at(
                      loc, "duplicate 'end?' argument in '.fill()' in the subset",
                    )
                  } else {
                    end = Some(expr)
                  }
                _ =>
                  raise error_at(
                    loc,
                    "unsupported labelled argument '\{label}' in '.fill()' in the subset",
                  )
              }
            }
            SFixedArrayFillChecked(
              extract_expr(self, ctx),
              match start {
                Some(s) => s
                None => SIntLit(0)
              },
              positional[0],
              end,
            )
          } else if method_name.name == "is_empty" {
            if args.length() != 0 {
              raise error_at(
                loc, "'.is_empty()' takes no arguments in the subset",
              )
            }
            SIsEmpty(extract_expr(self, ctx))
          } else if method_name.name == "to_byte" {
            if args.length() != 0 {
              raise error_at(
                loc, "'.to_byte()' takes no arguments in the subset",
              )
            }
            SByteConv(extract_expr(self, ctx))
          } else if method_name.name == "lnot" {
            if args.length() != 0 {
              raise error_at(loc, "'.lnot()' takes no arguments in the subset")
            }
            SLNot(extract_expr(self, ctx))
          } else if method_name.name == "to_char" {
            if args.length() != 0 {
              raise error_at(
                loc, "'.to_char()' takes no arguments in the subset",
              )
            }
            SCharFromInt(extract_expr(self, ctx))
          } else if method_name.name == "to_int" {
            if args.length() != 0 {
              raise error_at(
                loc, "'.to_int()' takes no arguments in the subset",
              )
            }
            SCharToInt(extract_expr(self, ctx))
          } else if method_name.name == "to_uint" {
            if args.length() != 0 {
              raise error_at(
                loc, "'.to_uint()' takes no arguments in the subset",
              )
            }
            SCharToUInt(extract_expr(self, ctx))
          } else if method_name.name == "clamp" {
            // Scalar `.clamp(min~, max~)`: desugar to the
            // declaration body (bind min/max, guard `min <=
            // max`, then the if-chain) so labelled arguments
            // never reach the `SMethodCall` dispatch. A
            // non-`min~`/`max~` shape falls through unchanged.
            match extract_clamp_desugar2(self, args, loc, ctx) {
              Some(clamped) => clamped
              None => {
                let (arguments, labelled) = extract_call_args(args, loc, ctx)
                SMethodCall(
                  extract_expr(self, ctx),
                  method_name.name,
                  arguments,
                  labelled,
                )
              }
            }
          } else {
            // Trait method call on a struct/enum receiver, e.g.
            // `p.greet()`. Typecheck resolves the impl by the
            // receiver's concrete type. A call on a struct field
            // whose name is also a function value (`h.f(5)`) is
            // rejected at typecheck time when no impl exists, so
            // the extractor keeps it a method call here. Labelled
            // arguments route to `SMethodCall` with a non-empty
            // labelled list; typecheck resolves them only for
            // builtin `Type::method` declarations (impl methods
            // keep the positional rule).
            let (arguments, labelled) = extract_call_args(args, loc, ctx)
            SMethodCall(
              extract_expr(self, ctx),
              method_name.name,
              arguments,
              labelled,
            )
          }
      }
    }
    TemplateWriting(expr~, template~, is_conditional~, loc~) => {
      // `builder <+ "..."` (core `TemplateWriting` for `Logger`):
      // only the `StringBuilder` receiver is modeled — the
      // template's elements are extracted like an interpolated
      // string and typecheck appends them via `write_string` /
      // `write_char`. Conditional `<+?` forms and non-`StringBuilder`
      // receivers (e.g. `&Logger` trait objects) keep the
      // rejection, as before.
      if is_conditional {
        raise error_at(
          loc, "conditional template writing '<+?' is not supported in the subset",
        )
      }
      match template {
        Interp(elems~, ..) => {
          let parts : Array[SubExpr] = []
          for elem in elems.to_array() {
            let part = match elem {
              @syntax.Literal(repr~, loc~) =>
                SStringLit(decode_string_literal(repr, loc))
              @syntax.Expr(expr~, ..) => SToString(extract_expr(expr, ctx))
              @syntax.Source({ source, loc: hole_loc, }) =>
                SToString(extract_interp_source(source, hole_loc, ctx))
            }
            parts.push(part)
          }
          if parts.length() == 0 {
            raise error_at(loc, "empty template in '<+' in the subset")
          }
          STemplateWrite(extract_expr(expr, ctx), parts)
        }
        // A plain (non-interpolated) string template: one literal
        // part, e.g. `builder <+ "\r"`.
        Constant(c~, ..) =>
          match c {
            String(text) =>
              STemplateWrite(extract_expr(expr, ctx), [
                SStringLit(decode_string_literal(text, loc)),
              ])
            _ =>
              raise error_at(
                loc, "template writing '<+' requires an interpolated string template in the subset",
              )
          }
        // A `#|...|` multiline template (`logger <+ $|{val: \{x}}`
        // in core's `Show` impls): segments are already dedented
        // text, holes interpolate like a normal `Interp`. Each
        // segment becomes an `SStringLit` part and each hole an
        // `SToString` part, mirroring the `Interp` arm above.
        MultilineString(elems~, ..) => {
          let parts : Array[SubExpr] = []
          for elem in elems.to_array() {
            let part = match elem {
              @syntax.String(text) => SStringLit(string_units(text))
              @syntax.Interp(sub_elems) => {
                let mut hole : SubExpr? = None
                for sub in sub_elems.to_array() {
                  let sub_part = match sub {
                    @syntax.Literal(repr~, loc~) =>
                      SStringLit(decode_string_literal(repr, loc))
                    @syntax.Expr(expr~, ..) =>
                      SToString(extract_expr(expr, ctx))
                    @syntax.Source({ source, loc: hole_loc, }) =>
                      SToString(extract_interp_source(source, hole_loc, ctx))
                  }
                  hole = match hole {
                    Some(acc) => Some(SBin("+", acc, sub_part))
                    None => Some(sub_part)
                  }
                }
                match hole {
                  Some(h) => h
                  None =>
                    raise error_at(
                      loc, "empty interpolation in '<+' template in the subset",
                    )
                }
              }
            }
            parts.push(part)
          }
          if parts.length() == 0 {
            raise error_at(loc, "empty template in '<+' in the subset")
          }
          STemplateWrite(extract_expr(expr, ctx), parts)
        }
        _ =>
          raise error_at(
            loc, "template writing '<+' requires an interpolated string template in the subset",
          )
      }
    }
    MultilineString(elems~, loc~) => {
      // `#|...|`: the lexer delivers each text segment already
      // dedented and newline-joined, with `\{...}` holes as
      // `Interp` elements. Decode segments as plain text (no
      // escape processing — a backslash is literal) and rebuild
      // interpolations through the ordinary `extract_interp`
      // path, so a plain multiline string is a `SStringLit` and
      // one with holes concatenates like a normal `Interp`.
      let mut result : SubExpr? = None
      for elem in elems.to_array() {
        let part = match elem {
          String(text) => SStringLit(string_units(text))
          Interp(sub_elems) => extract_interp(sub_elems, loc, ctx)
        }
        result = match result {
          Some(acc) => Some(SBin("+", acc, part))
          None => Some(part)
        }
      }
      match result {
        Some(expr) => expr
        None => SStringLit([])
      }
    }
    Interp(elems~, loc~) => extract_interp(elems, loc, ctx)
    BytesInterp(loc~, ..) =>
      raise error_at(loc, "interpolated bytes are not supported in the subset")
    Constraint(expr~, ty~, ..) =>
      // Type ascription `(expr : Type)`: the annotation is a
      // declaration-level type; typecheck checks the operand
      // against it and requires the result to match.
      SAscribe(extract_expr(expr, ctx), extract_type(ty, [], ctx))
    Constr(constr~, loc~) =>
      // A bare uppercase identifier parses as `Constr` with
      // `NoExtraInfo`, not `Ident` — that is either a zero-argument
      // enum variant (`None`) or a top-level constant (`MAX_VALUE`).
      // Constants are told apart by the extraction-time table built
      // from this package's own `TopLetDef` declarations: a name in
      // `const_table` (this package's constants, already prefixed
      // when extracted under an import alias) or bound by a
      // `using @pkg { NAME }` is a constant reference, folded by
      // typecheck through `ctx.consts`. Everything else stays an
      // enum variant. `@alias.NAME` (`Package`) is a qualified
      // constant reference; `@alias.Enum::Variant` forms validate
      // the type against the import context, as in the `Apply` arm.
      match constr.extra_info {
        NoExtraInfo => {
          let name = constr.name.name
          if is_bound(ctx, name) ||
            ctx.const_table.contains(name) ||
            using_binds_value(ctx, name) {
            // `resolve_value_name` rewrites a `using`-bound name to
            // the imported package's mangled form. A local constant
            // keeps the spelling it was declared under: the bare
            // name when extracted without a prefix, or
            // `<alias>__NAME` when this package is extracted under
            // an import alias (the same mangling
            // `extract_const_decl` applied to the declaration, so
            // the reference matches the entry in `const_table`).
            let resolved = resolve_value_name(ctx, name)
            if resolved == name {
              match ctx.name_prefix {
                Some(alias_) => SVar(imported_name(alias_, name))
                None => SVar(name)
              }
            } else {
              SVar(resolved)
            }
          } else {
            // Zero-argument variant: inside an imported package the
            // bare name is prefixed like the declaration; a
            // `using`-bound name keeps its bare spelling for the
            // surface-aware rewrite in `check_program_with_imports`.
            SEnumConstr(prefix_variant_name(name, ctx), [], [])
          }
        }
        Package(pkg) =>
          // `@alias.Variant` / `@alias.CONST`: a variant when the
          // name is a `pub` enum variant of the imported package,
          // else a qualified constant reference. The decision needs
          // the imported surface, so the reference is kept as a
          // mangled `SVar` and rewritten by
          // `check_program_with_imports` (which rejects the name
          // when it is neither a variant nor a constant).
          SVar(resolve_qualified_name(ctx, pkg, constr.name.name, loc))
        TypeName(type_name) =>
          SEnumConstr(
            variant_name_for_type(
              resolve_type_name(type_name.name, ctx, type_name.loc),
              constr.name.name,
            ),
            [],
            [],
          )
        TypeNameWithConstrPackage(type_name~, pkg~) => {
          let _ = pkg
          SEnumConstr(
            variant_name_for_type(
              resolve_type_name(type_name.name, ctx, type_name.loc),
              constr.name.name,
            ),
            [],
            [],
          )
        }
      }
    Method(type_name~, method_name~, loc~) => {
      // A bare `TypeName::method` reference (a function value, not
      // a call) of a `Type::method` declaration of this package
      // desugars to a closure that forwards its arguments to the
      // qualified call, e.g. `FixedArray::join` becomes
      // `fn(__arg0, __arg1) { FixedArray::join(__arg0, __arg1) }`.
      // The synthetic parameters are unannotated, so their types
      // come from the use site's expected function type (see
      // `SClosure` in typecheck). A method of this package that is
      // not a declared `Type::method` (the `Bytes::make` /
      // `Bytes::from_array` constructors, trait associated
      // functions, undeclared spellings) keeps the rejection.
      let type_name_str = extract_long_ident(type_name.name) catch {
        FrontendError(message) => raise error_at(loc, message)
      }
      let key = builtin_receiver_key(type_name_str) + "::" + method_name.name
      match ctx.builtin_method_arities.get(key) {
        Some(arity) =>
          match ctx.builtin_methods.get(key) {
            Some(internal) => {
              let params : Array[(String, Ty)] = []
              let args : Array[SubExpr] = []
              let mut i = 0
              while i < arity {
                let param_name = "__arg" + i.to_string()
                params.push((param_name, TyVar(UNANNOTATED_PARAM)))
                args.push(SVar(param_name))
                i = i + 1
              }
              SClosure(params, None, false, SCall(internal, args))
            }
            None =>
              raise error_at(
                loc, "bare 'TypeName::method' reference is not supported in the subset",
              )
          }
        None =>
          raise error_at(
            loc, "bare 'TypeName::method' reference is not supported in the subset",
          )
      }
    }
    Record(type_name~, fields~, loc~, ..) => {
      let extracted : Array[(String, SubExpr)] = []
      for field in fields.to_array() {
        // A pun field (`{ x }`) carries the label as its own
        // expression (the parser fills `field.expr` with an `Ident`
        // of the label), so it extracts through the ordinary path.
        extracted.push((field.label.name, extract_expr(field.expr, ctx)))
      }
      match type_name {
        Some(tn) =>
          // A bare `T::{ ... }` literal inside an imported package is
          // a reference to this package's own struct: prefix it like
          // every other named-type reference (see `prefix_named_type`),
          // while `resolve_type_name` keeps handling `@alias.T` and
          // `using`-bound spellings (already mangled, skipped by the
          // `__` guard in `prefix_named_type`).
          SStructLit(
            prefix_named_type(resolve_type_name(tn.name, ctx, tn.loc), ctx),
            extracted,
          )
        None => SAnonRecordLit(extracted, loc)
      }
    }
    RecordUpdate(type_name~, record~, fields~, loc~) => {
      // `{ base, f: v, ... }` (optionally `T::{ base, f: v, ... }`):
      // a copy of `base` with the named fields replaced.
      let extracted : Array[(String, SubExpr)] = []
      for field in fields.to_array() {
        extracted.push((field.label.name, extract_expr(field.expr, ctx)))
      }
      SRecordUpdate(
        extract_expr(record, ctx),
        match type_name {
          Some(tn) =>
            Some(
              prefix_named_type(resolve_type_name(tn.name, ctx, tn.loc), ctx),
            )
          None => None
        },
        extracted,
        loc,
      )
    }
    Field(record~, accessor~, loc~) =>
      match accessor {
        Label(label) => SField(extract_expr(record, ctx), label.name)
        Index(tuple_index~, ..) => {
          if tuple_index < 0 {
            raise error_at(
              loc,
              "negative tuple field index '\{tuple_index}' is not supported in the subset",
            )
          }
          STupleField(extract_expr(record, ctx), tuple_index)
        }
        Newtype(..) =>
          // `x._` (parser `Accessor::Newtype`) reads the sole field
          // of a single-field positional struct (newtype); the
          // synthetic field name is `"0"`, so this is a plain field
          // read and typecheck rejects non-struct / multi-field
          // receivers.
          SField(extract_expr(record, ctx), "0")
      }
    Mutate(record~, accessor~, field~, augmented_by~, loc~) =>
      match accessor {
        Label(label) => {
          let aug_op = match augmented_by {
            Some(op_var) => {
              let op = extract_long_ident(op_var.name) catch {
                FrontendError(message) => raise error_at(op_var.loc, message)
              }
              Some(op)
            }
            None => None
          }
          SFieldSet(
            extract_expr(record, ctx),
            label.name,
            extract_expr(field, ctx),
            aug_op,
          )
        }
        Index(tuple_index~, ..) => {
          let _ = tuple_index
          raise error_at(
            loc, "tuple field assignment is not supported in the subset",
          )
        }
        Newtype(..) =>
          raise error_at(
            loc, "newtype field assignment is not supported in the subset",
          )
      }
    Raise(err_value~, loc~) => extract_raise(err_value, loc, ctx)
    Try(body~, catch_~, try_else~, has_try~, loc~) => {
      let _ = has_try
      let cases : Array[SubMatchCase] = []
      for case_ in catch_.to_array() {
        for expanded in extract_case(case_, ctx) {
          cases.push(expanded)
        }
      }
      if cases.length() == 0 {
        raise error_at(loc, "'try ... catch' needs at least one catch case")
      }
      let noraise_cases : Array[SubMatchCase]? = match try_else {
        Some(else_cases) => {
          let expanded_cases : Array[SubMatchCase] = []
          for case_ in else_cases.to_array() {
            for expanded in extract_case(case_, ctx) {
              expanded_cases.push(expanded)
            }
          }
          if expanded_cases.length() == 0 {
            raise error_at(loc, "'try ... noraise' needs at least one case")
          }
          Some(expanded_cases)
        }
        None => None
      }
      STry(extract_expr(body, ctx), cases, noraise_cases)
    }
    TryOperator(loc~, ..) =>
      raise error_at(loc, "'try!' is not supported in the subset")
    Pipe(lhs~, rhs~, loc~) => extract_pipe(lhs, rhs, loc, ctx)
    RevPipe(lhs~, rhs~, loc~) => extract_rev_pipe(lhs, rhs, loc, ctx)
    For(
      binders~,
      condition~,
      continue_block~,
      body~,
      for_else~,
      where_clause~,
      label~,
      loc~,
    ) => {
      match where_clause {
        Some(_) =>
          raise error_at(loc, "where clauses are not supported in the subset")
        None => ()
      }
      // The iterator form `for x = expr { body }` has no condition
      // and no continue block; the parser also accepts `for x = 0;;
      // { }` as the same shape. Anything with a condition or a
      // non-empty continue block is the C-style form.
      let binders_list = binders.to_array()
      let is_iterator = condition is None && continue_block.length() == 0
      let binder_pairs : Array[(String, SubExpr)] = []
      let bound_before = ctx.bound_names.length()
      let saved_continue = ctx.continue_init_names.val
      ctx.continue_init_names.val = None
      for (binder, init_expr) in binders_list {
        if binder.name == "_" {
          raise error_at(
            loc, "discarded for loop variable '_' is not supported in the subset",
          )
        }
        ctx.bound_names.push(binder.name)
        binder_pairs.push((binder.name, extract_expr(init_expr, ctx)))
      }
      let cond_expr = match condition {
        Some(c) => Some(extract_expr(c, ctx))
        None => None
      }
      let step_pairs : Array[(String, SubExpr)] = []
      if !is_iterator {
        for (step_binder, step_expr) in continue_block.to_array() {
          let mut found = false
          for (name, _) in binder_pairs {
            if name == step_binder.name {
              found = true
            }
          }
          if !found {
            raise error_at(
              loc,
              "for step '\{step_binder.name}' does not match any init binding",
            )
          }
          step_pairs.push((step_binder.name, extract_expr(step_expr, ctx)))
        }
      }
      let body_expr = extract_expr(body, ctx)
      let else_expr = match for_else {
        Some(e) => Some(extract_expr(e, ctx))
        None => None
      }
      ctx.continue_init_names.val = saved_continue
      while ctx.bound_names.length() > bound_before {
        let _ = ctx.bound_names.pop()
      }
      SFor(
        binder_pairs,
        cond_expr,
        step_pairs,
        body_expr,
        else_expr,
        match label {
          Some(l) => Some(l.name)
          None => None
        },
        is_iterator,
      )
    }
    ForEach(
      patterns~,
      expr~,
      init~,
      continue_block~,
      body~,
      else_block~,
      where_clause~,
      label~,
      loc~,
    ) => {
      match where_clause {
        Some(_) =>
          raise error_at(loc, "where clauses are not supported in the subset")
        None => ()
      }
      let patterns_list = patterns.to_array()
      if patterns_list.length() == 0 || patterns_list.length() > 2 {
        raise error_at(
          loc,
          "for x in ... supports one or two loop variables in the subset, got \{patterns_list.length()}",
        )
      }
      let pattern_names : Array[String] = []
      for pattern in patterns_list {
        // A discarded `_` loop variable still iterates: bind the
        // counter to a hidden name the body cannot spell, so the
        // loop runs the right number of times without exposing
        // the value.
        match pattern {
          Var(binder) if binder.name != "_" => pattern_names.push(binder.name)
          Var(_) | Any(..) => pattern_names.push(fresh_for_discard_name(ctx))
          _ =>
            raise error_at(
              loc, "for x in ... only supports variable patterns in the subset",
            )
        }
      }
      match expr {
        Infix(op~, lhs~, rhs~, ..) => {
          let op_name = extract_long_ident(op.name) catch {
            FrontendError(message) => raise error_at(op.loc, message)
          }
          match op_name {
            "..<" | "..=" | "..<=" | ">=.." | ">.." => {
              // Range iteration needs only integer bounds; the range
              // expression itself is consumed here (no SubExpr for it).
              // Inclusive operators include the `hi` endpoint; reverse
              // operators iterate downwards from `lo` to `hi`.
              let inclusive = match op_name {
                "..=" | "..<=" | ">=.." => true
                _ => false
              }
              let reverse = match op_name {
                ">=.." | ">.." => true
                _ => false
              }
              if pattern_names.length() != 1 {
                raise error_at(
                  loc, "range for loops support exactly one loop variable in the subset",
                )
              }
              if continue_block.length() != 0 {
                raise error_at(
                  loc, "range for loops do not support a continue block in the subset",
                )
              }
              let loop_name = match label {
                Some(l) => Some(l.name)
                None => None
              }
              let lo_expr = extract_expr(lhs, ctx)
              let hi_expr = extract_expr(rhs, ctx)
              let init_pairs : Array[(String, SubExpr)] = []
              let init_names : Array[String] = []
              let bound_before = ctx.bound_names.length()
              let saved_continue = ctx.continue_init_names.val
              ctx.continue_init_names.val = None
              for (binder, init_expr) in init.to_array() {
                ctx.bound_names.push(binder.name)
                init_pairs.push((binder.name, extract_expr(init_expr, ctx)))
                init_names.push(binder.name)
              }
              if init_pairs.length() == 0 {
                ctx.continue_init_names.val = saved_continue
                while ctx.bound_names.length() > bound_before {
                  let _ = ctx.bound_names.pop()
                }
                ctx.bound_names.push(pattern_names[0])
                let body_expr = extract_expr(body, ctx)
                let else_expr = match else_block {
                  Some(e) => Some(extract_expr(e, ctx))
                  None => None
                }
                let _ = ctx.bound_names.pop()
                SForEach(
                  pattern_names[0],
                  lo_expr,
                  hi_expr,
                  body_expr,
                  else_expr,
                  loop_name,
                  inclusive,
                  reverse,
                )
              } else {
                // Desugar range+init into a C-style `SFor`:
                //   for <range var> = lo, <hi binder> = hi,
                //       <init binders>...;
                //       <range var> <cmp> <hi binder>;
                //       <range var> = <range var> + 1 / - 1 {
                //     <body>
                //   } nobreak { <else> }
                // The hi bound is hoisted into a hidden binder so
                // it is evaluated once (as `SForEach` does). The
                // range binder keeps the plain `SVar` spelling; a
                // body `continue <expr>` is rewritten by the
                // `Continue` arm into `acc = <expr>` + plain
                // `continue`, so the step still advances the
                // range binder after the accumulator update.
                let hi_binder = fresh_range_hi_name(ctx, pattern_names[0])
                let binder_pairs : Array[(String, SubExpr)] = [
                  (pattern_names[0], lo_expr),
                  (hi_binder, hi_expr),
                ]
                for (name, init_e) in init_pairs {
                  binder_pairs.push((name, init_e))
                }
                let cmp_op = match (reverse, inclusive) {
                  (false, false) => "<"
                  (false, true) => "<="
                  (true, false) => ">"
                  (true, true) => ">="
                }
                let cond = SBin(cmp_op, SVar(pattern_names[0]), SVar(hi_binder))
                let step_op = if reverse { "-" } else { "+" }
                let steps : Array[(String, SubExpr)] = [
                  (
                    pattern_names[0],
                    SBin(step_op, SVar(pattern_names[0]), SIntLit(1)),
                  ),
                ]
                ctx.bound_names.push(pattern_names[0])
                ctx.bound_names.push(hi_binder)
                ctx.continue_init_names.val = Some(init_names)
                let body_expr = extract_expr(body, ctx)
                ctx.continue_init_names.val = saved_continue
                let else_expr = match else_block {
                  Some(e) => Some(extract_expr(e, ctx))
                  None => None
                }
                while ctx.bound_names.length() > bound_before {
                  let _ = ctx.bound_names.pop()
                }
                SFor(
                  binder_pairs,
                  Some(cond),
                  steps,
                  body_expr,
                  else_expr,
                  loop_name,
                  false,
                )
              }
            }
            _ =>
              raise error_at(
                loc,
                "for x in ... only supports integer range expressions (..<, ..=, ..<=, >=.., >..) in the subset, got '\{op_name}'",
              )
          }
        }
        _ => {
          // Non-range `for patterns in expr; init; continue_block`
          // { body }: the init expressions are evaluated once before
          // the first iteration and may see earlier init binders;
          // the continue names must match the init names exactly
          // (typecheck checks the value types). A `continue` inside
          // this body targets this loop, not an enclosing desugared
          // range loop, so clear the desugar flag while extracting.
          let saved_continue = ctx.continue_init_names.val
          ctx.continue_init_names.val = None
          let iter_expr = extract_expr(expr, ctx)
          let init_pairs : Array[(String, SubExpr)] = []
          let bound_before = ctx.bound_names.length()
          for (binder, init_expr) in init.to_array() {
            ctx.bound_names.push(binder.name)
            init_pairs.push((binder.name, extract_expr(init_expr, ctx)))
          }
          for name in pattern_names {
            ctx.bound_names.push(name)
          }
          let continue_pairs : Array[(String, SubExpr)] = []
          for (binder, continue_expr) in continue_block.to_array() {
            let mut found = false
            for (name, _) in init_pairs {
              if name == binder.name {
                found = true
              }
            }
            if !found {
              raise error_at(
                loc,
                "for x in ... continue '\{binder.name}' does not match any init binding",
              )
            }
            continue_pairs.push((binder.name, extract_expr(continue_expr, ctx)))
          }
          let body_expr = extract_expr(body, ctx)
          let else_expr = match else_block {
            Some(e) => Some(extract_expr(e, ctx))
            None => None
          }
          ctx.continue_init_names.val = saved_continue
          while ctx.bound_names.length() > bound_before {
            let _ = ctx.bound_names.pop()
          }
          SForEachArray(
            pattern_names,
            iter_expr,
            init_pairs,
            continue_pairs,
            body_expr,
            else_expr,
            match label {
              Some(l) => Some(l.name)
              None => None
            },
          )
        }
      }
    }
    Break(arg~, label~, loc~) => {
      let _ = loc
      SBreak(
        match arg {
          Some(value) => Some(extract_expr(value, ctx))
          None => None
        },
        match label {
          Some(l) => Some(l.name)
          None => None
        },
      )
    }
    Continue(args~, label~, loc~) => {
      let _ = loc
      // `continue` / `continue expr` / `continue expr1, expr2`: the
      // values are checked against the enclosing loop's binder
      // types in typecheck.
      let values : Array[SubExpr] = []
      for arg in args {
        values.push(extract_expr(arg, ctx))
      }
      let label_name = match label {
        Some(l) => Some(l.name)
        None => None
      }
      // Inside a desugared range `for ...; init` body, an
      // unlabelled valued `continue v1, v2, ...` supplies new values
      // for the init binders (exactly one per init binder, in
      // order): rewrite it to one `acc = v` assignment per init
      // binder followed by a plain `continue` so the `SFor` step
      // advances the range binder (a valued continue on the `SFor`
      // itself would have to supply every binder, range included).
      // A value count that does not match the init binder count is
      // left as-is; typecheck then reports it against the `SFor`
      // binders.
      match ctx.continue_init_names.val {
        Some(init_names) if values.length() != 0 &&
          values.length() == init_names.length() &&
          label_name is None => {
          let assigns : Array[SubExpr] = []
          for (name, value) in init_names.zip(values) {
            assigns.push(SAssign(name, value, None))
          }
          SSeq(assigns, SContinue([], None))
        }
        _ => SContinue(values, label_name)
      }
    }
    LabelledBlock(label~, body~, loc~) => {
      let _ = loc
      SLabelledBlock(label.name, extract_expr(body, ctx))
    }
    LetFn(name~, func~, body~, loc~) => {
      // A named inner function (`fn name(...) { ... }` as a
      // statement) with explicit parameter annotations and a
      // return-type annotation lowers to a closure binding: the
      // body may not call the inner function by name (recursion
      // is rejected by typecheck, which sees the binding only
      // after the closure is checked), and a generic or `raise`
      // inner function keeps the rejection. A non-`Lambda` kind
      // (e.g. an arrow-notation spelling) is rejected too.
      match func.kind {
        Lambda => ()
        Arrow =>
          raise error_at(
            loc, "arrow-kind inner functions are not supported in the subset",
          )
      }
      // The closure extraction enforces the same annotation rules
      // as a function literal; the return type may be omitted:
      // like a function literal, it defaults to `Unit` (core's
      // `fn run(_) { ... }` trampoline is unannotated), and a
      // discarded `_` parameter is accepted through
      // `extract_params`' inner-function branch.
      // The closure is checked before the name is bound, so a
      // recursive self-reference falls through to the free-name
      // check instead of capturing itself; the binding is in scope
      // for the continuation only, like `let`.
      let closure = extract_closure(func, loc, ctx)
      ctx.bound_names.push(name.name)
      let body_expr = extract_expr(body, ctx)
      let _ = ctx.bound_names.pop()
      SLet(name.name, None, closure, body_expr)
    }
    LexScan(streaming~, strategy~, expr~, cases~, loc~) => {
      // `lexscan target { ... }` over a `Scannable` value: each
      // case pattern is compiled to an NFA longest-prefix matcher
      // (see `lexscan_gen_case`); the default strategy takes the
      // first matching case, `with longest` takes the longest
      // match. `lexmatch` (non-streaming) targets a bare
      // `String`/`StringView` and searches for the leftmost
      // match; `before=`/`after=` bind the text around it.
      let strategy_name = match strategy {
        Some(label) =>
          if label.name == "longest" {
            "longest"
          } else {
            raise error_at(
              loc, "lexscan strategy '\{label.name}' is not supported in the subset",
            )
          }
        None => "first"
      }
      let target = extract_expr(expr, ctx)
      let case_list = cases.to_array()
      if case_list.length() == 0 {
        raise error_at(loc, "'lexscan' needs at least one case")
      }
      ctx.regex_counter.val = ctx.regex_counter.val + 1
      lexscan_gen(
        target, case_list, strategy_name, streaming, loc, ctx.regex_counter.val, ctx,
      )
    }
    RegexMatch(expr~, pat~, bindings~, loc~) => {
      // `expr =~ re"..."` over a `String`: without bindings only
      // the anchored full-string subset is supported (see
      // `re_parse_anchored`). With `before=`/`after=` bindings
      // this is a leftmost search (unanchored `^`/`$` respected,
      // see `re_gen_search`); the `If` arm intercepts the `if`
      // form so the bindings are in scope only in the then
      // branch, and a bare (non-`if`) captured match is rejected.
      if bindings.length() != 0 {
        raise error_at(
          loc,
          "regex match with named captures needs an 'if' condition in the subset",
        )
      }
      let scrutinee = extract_expr(expr, ctx)
      // `re"a" + re"b"` builds a `Sequence` of literals; fold it
      // back into one anchored literal text. `Alternation` and
      // `Alias` only make sense with captures, which `=~` rejects.
      let lit_text = re_collect_literal(pat, loc)
      let node = re_parse_anchored(lit_text, loc)
      ctx.regex_counter.val = ctx.regex_counter.val + 1
      re_gen_match(scrutinee, node, loc, ctx.regex_counter.val)
    }
    _ =>
      raise error_at(
        const_init_loc(expr),
        "unsupported expression construct in the subset: \{expr_variant_name(expr)}",
      )
  }
}

///|
/// Extract a function literal (`Expr::Function`). The subset supports
/// only non-generic, non-async literals whose parameters carry explicit
/// annotations; the return type may be omitted (then `Unit`).
fn extract_closure(
  func : @syntax.Func,
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> SubExpr raise FrontendError {
  // `async` / `+ nocancel` function literals are accepted (#490):
  // they lower as ordinary closures; the `%async.run` wrapper
  // marks its closure async via `lower_prim`.
  let _ = func.is_async
  let _ = func.nocancel_
  // A `raise` clause on a function literal makes it a raising
  // closure: the body is checked with `in_try = true` (like a
  // `raise`-declared top-level function) and the closure's call
  // sites check the raise flag. The error type itself is not
  // distinguished, only the raising flag.
  let raising = match func.error_type {
    NoErrorType | Noraise(..) => false
    // A bare `raise` clause (`DefaultErrorType`) is the parser's
    // default and is accepted like `NoErrorType`: closures carry
    // only the raising flag, not a distinguished error type.
    DefaultErrorType(..) => false
    // A named error type on a function literal is not carried
    // by `SClosure` (only the raising flag), so it is rejected
    // here; a bare `raise` clause is the parser default and is
    // accepted above.
    ErrorType(..) =>
      raise error_at(loc, "error types are not supported in the subset")
    // `raise?` on a literal makes it a raising closure, like a
    // bare `raise` declaration would.
    MaybeError(..) => true
  }
  // Handler clause closures generated by the `handle` prepass carry
  // unannotated parameters (`fn(msg, __cont_idx, __cont_val)`); their
  // types come from the effect operation signature at typecheck time.
  // Detect the marker parameter and bypass annotation enforcement.
  let mut is_clause = false
  for param in func.parameters.to_array() {
    match param {
      @syntax.Positional(binder~, ..) =>
        if binder.name == "__cont_idx" {
          is_clause = true
        }
      _ => ()
    }
  }
  let params = if is_clause {
    let untyped : Array[(String, Ty)] = []
    for param in func.parameters.to_array() {
      match param {
        @syntax.Positional(binder~, ..) => untyped.push((binder.name, TyUnit))
        _ => raise error_at(loc, "handler clause parameters must be positional")
      }
    }
    untyped
  } else {
    extract_params(func.parameters, [], "function literal", ctx, false)
  }
  let ret = match func.return_type {
    Some(ty) => Some(extract_type(ty, [], ctx))
    None => None
  }
  for (param_name, _) in params {
    ctx.bound_names.push(param_name)
  }
  // A closure is a function boundary: a `continue` inside it never
  // targets the desugared range loop outside.
  let saved_continue = ctx.continue_init_names.val
  ctx.continue_init_names.val = None
  let body = extract_expr(func.body, ctx)
  ctx.continue_init_names.val = saved_continue
  let mut i = 0
  while i < params.length() {
    let _ = ctx.bound_names.pop()
    i = i + 1
  }
  SClosure(params, ret, raising, body)
}

///|
/// Extract a function signature's error-type clause. A bare
/// `raise` clause (`ErrorType::DefaultErrorType`, core's default
/// error type) yields `Some(TyNamed("Failure"))`; an explicit
/// `raise <Name>` naming any named error type (`Failure`,
/// `InspectError`, a `suberror` extracted as an enum, ...) yields
/// `Some` of that name — typecheck only distinguishes "declares
/// an error type" from `None`, and `raise` sites accept the
/// single-`String`-payload variant shape through the `Failure`
/// channel. `NoErrorType` yields `None`; `noraise` is accepted
/// as `None` (it is the explicit absence of errors, not a
/// distinct subset feature). A `MaybeError` / `?` suffix and a
/// non-named error type are rejected.
fn extract_error_type(
  error_type : @syntax.ErrorType,
  type_params : Array[String],
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> Ty? raise FrontendError {
  match error_type {
    NoErrorType => None
    Noraise(loc~) => {
      let _ = loc
      None
    }
    DefaultErrorType(loc~) => {
      let _ = loc
      Some(TyNamed("Failure"))
    }
    ErrorType(ty~) =>
      match extract_type(ty, type_params, ctx) {
        TyNamed(name) => Some(TyNamed(name))
        other =>
          raise error_at(
            loc,
            "only a named error type is supported in the subset, got \{ty_name(other)}",
          )
      }
    // `raise?` (any-error propagation) rides the same `Failure`
    // channel as a bare `raise` clause.
    MaybeError(..) => Some(TyNamed("Failure"))
  }
}

///|
fn extract_fun(
  fun_decl : @syntax.FunDecl,
  decl_body : @syntax.DeclBody,
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> SubFunc raise FrontendError {
  // A `Type::method` declaration is accepted when `Type` is a
  // builtin receiver with a representation in the subset's type
  // system (see `builtin_receiver_name`): the declaration extracts
  // as an ordinary function named `Type::method` with `self` as
  // its first parameter, and `receiver` records the kind so
  // typecheck registers it for dot calls. Every other receiver
  // (user-defined types, builtin types without a `Ty` representation
  // such as `Hasher`, qualified receivers) keeps the rejection
  // below; struct/enum methods are spelled through `impl` blocks,
  // not `Type::method`, and are unaffected.
  let receiver = match fun_decl.type_name {
    Some(type_name) =>
      match builtin_receiver_name(type_name) {
        Some(recv) => Some(recv)
        None =>
          raise error_at(
            fun_decl.loc,
            "methods/impl blocks are not supported in the subset (receiver '\{extract_long_ident(type_name.name) catch { _ => "qualified" }}' is not a supported builtin type)",
          )
      }
    None => None
  }
  // `async fn` and `+ nocancel` are accepted and recorded on the
  // `SubFunc` (see `is_async` / `nocancel`): async functions lower
  // like ordinary functions whose returns funnel through
  // `mb_async_finish`, and nocancel only shields the runtime
  // cancellation checks. The `%async.*` primitives go through
  // `extract_inline_prim_fun` below.
  // An inline `fn ... = "%name"` primitive stub is intercepted
  // before parameter extraction: its parameters may be labelled or
  // optional (`start~` / `end~`), which the ordinary `extract_params`
  // rejects. `extract_inline_prim_fun` extracts the signature with
  // `extract_intrinsic_params` and synthesizes the `SPrim` body.
  match decl_body {
    DeclStubs(stubs) =>
      match inline_prim_name(stubs) {
        Some(name) => return extract_inline_prim_fun(fun_decl, name, loc, ctx)
        None => ()
      }
    _ => ()
  }
  let (type_params, constraints_raw) = extract_quantifiers(
    fun_decl.quantifiers,
    fun_decl.loc,
    ctx,
  )
  // A bare trait name in a function constraint is the extracting
  // package's own trait, prefixed like type declarations when the
  // package is imported under an alias (mirroring the impl-level
  // constraint handling in `extract_impl`).
  let constraints : Array[(String, String)] = []
  for (param, trait_name) in constraints_raw {
    // A qualified constraint trait already carries its `pkg__`
    // mangling from `extract_quantifiers`; only bare names are
    // this package's own traits.
    if trait_name.contains("__") {
      constraints.push((param, trait_name))
    } else {
      constraints.push((param, prefix_trait_name(ctx, trait_name)))
    }
  }
  // `#cfg` was already evaluated by the dispatch loop; other
  // attributes are accepted (ignored) or rejected by name.
  check_attrs_accepted(
    fun_decl.attrs,
    "function '\{fun_decl.name.name}'",
    fun_decl.loc,
  )
  let err_ty = extract_error_type(
    fun_decl.error_type,
    type_params,
    fun_decl.loc,
    ctx,
  )
  let (params, param_kinds) = match fun_decl.decl_params {
    Some(parameter_list) =>
      extract_fun_params(
        parameter_list,
        type_params,
        "function '\{fun_decl.name.name}'",
        ctx,
      )
    None => ([], [])
  }
  // Set by the `DeclStubs` arm below for `extern "C"` declarations;
  // read by the `SubFunc` literal at the end of this function.
  let mut extern_symbol : String? = None
  // A builtin `Type::method` is one of two shapes. A method
  // takes its receiver as its first parameter (whatever it is
  // named — core spells `Char::to_hex` with a `char` parameter,
  // not `self`); that parameter's declared type must be the
  // receiver type itself: a scalar receiver requires exactly its
  // `Ty`, a parameterized receiver requires the same container
  // with any element type. An associated function (`Type::make`
  // style, e.g. core `Array::unsafe_make_uninit(len : Int32)` or
  // `ReadOnlyArray::from_array(array : ArrayView[T])`) has no
  // receiver parameter: its first parameter is a data parameter,
  // so the receiver check is skipped when the declaration's
  // return type is the receiver type itself (or the receiver
  // container with any element type). Dot dispatch never reaches
  // an associated function (see `check_builtin_method_call`); it
  // is called only in the qualified `Type::method(...)` spelling.
  // A method with no parameters, or whose first parameter is a
  // different builtin type and whose return type is not the
  // receiver type, is rejected here rather than mis-dispatching.
  // A zero-parameter constructor (`Type::Type() -> Type`, e.g.
  // core `Adler32::Adler32()` / `Sha512::Sha512()`) is an
  // associated function with no data parameters: it is accepted
  // when its return type is the receiver type itself.
  match receiver {
    Some(recv) =>
      match params.get(0) {
        Some((_, self_ty)) =>
          if !is_receiver_type(recv, self_ty) {
            match fun_decl.return_type {
              Some(ret_syntax) =>
                match extract_type(ret_syntax, type_params, ctx) {
                  ret_ty if is_receiver_type(recv, ret_ty) => ()
                  _ =>
                    raise error_at(
                      fun_decl.loc,
                      "method '\{recv}::\{fun_decl.name.name}' first parameter must be '\{recv}' (got \{ty_name(self_ty)})",
                    )
                }
              None =>
                raise error_at(
                  fun_decl.loc,
                  "method '\{recv}::\{fun_decl.name.name}' first parameter must be '\{recv}' (got \{ty_name(self_ty)})",
                )
            }
          }
        None =>
          // A zero-parameter declaration is an associated
          // constructor (`Fnv32a::Fnv32a() -> Fnv32a`): allowed
          // when the return type is the receiver type itself;
          // otherwise the declaration cannot be a method.
          match fun_decl.return_type {
            Some(ret_syntax) =>
              match extract_type(ret_syntax, type_params, ctx) {
                ret_ty if is_receiver_type(recv, ret_ty) => ()
                _ =>
                  raise error_at(
                    fun_decl.loc,
                    "method '\{recv}::\{fun_decl.name.name}' requires a first parameter of type '\{recv}'",
                  )
              }
            None =>
              raise error_at(
                fun_decl.loc,
                "method '\{recv}::\{fun_decl.name.name}' requires a first parameter of type '\{recv}'",
              )
          }
      }
    None => ()
  }
  // Materialize `Self` / `Self[T]` at every position of a
  // receiver-shaped `Type::method` signature (parameters and the
  // return type, including nested positions such as `Array[Self]`)
  // to the receiver's own type, keeping the element arguments of
  // the `Self[...]` spelling (`Self[T]` -> `Array[T]`). The rest
  // of the pipeline only knows the concrete `Ty` variants. The
  // rewrite is gated on the first parameter being receiver-shaped:
  // an associated function's first parameter is a data parameter
  // and may spell a non-receiver type, and its `Self` occurrences
  // keep the ordinary rejection.
  let self_materialized = match receiver {
    Some(recv) =>
      match params.get(0) {
        Some((_, self_ty)) => is_receiver_type(recv, self_ty)
        None => false
      }
    None => false
  }
  let params = if self_materialized {
    match receiver {
      Some(recv) => {
        let rewritten : Array[(String, Ty)] = []
        for (param_name, param_ty) in params {
          rewritten.push((param_name, materialize_self_ty(param_ty, recv, decl_type_prefix(ctx))))
        }
        rewritten
      }
      None => params
    }
  } else {
    params
  }
  let ret = match fun_decl.return_type {
    Some(ty) => extract_type(ty, type_params, ctx)
    None => TyUnit
  }
  let ret = if self_materialized {
    match receiver {
      Some(recv) => materialize_self_ty(ret, recv, decl_type_prefix(ctx))
      None => ret
    }
  } else {
    ret
  }
  // An inline `fn ... = "%name"` primitive stub (core's
  // `builtin` declarations) is synthesized from the family table
  // in `extract_inline_prim_fun` (see the interception above, before
  // parameter extraction): its parameters are the declared names
  // (labelled/optional spellings included) and the body is
  // `SPrim(name, [SVar...])`. Non-`%` stubs keep the rejection.
  let body = match decl_body {
    DeclBody(expr~) => {
      // `lexscan` inside a lexbuf-family `Type::method` body
      // targets the receiver variable itself; record the receiver
      // so `lexscan_gen` can pick the compiler `__*` protocol.
      // Saved/restored so a nested declaration (e.g. a function
      // literal is not one, but the discipline is uniform) never
      // inherits a stale receiver.
      let saved_receiver = ctx.current_receiver.val
      let saved_param = ctx.current_receiver_param.val
      ctx.current_receiver.val = receiver
      ctx.current_receiver_param.val = match params.get(0) {
        Some((first_name, _)) => Some(first_name)
        None => None
      }
      for (param_name, _) in params {
        ctx.bound_names.push(param_name)
      }
      let body_expr = extract_expr(expr, ctx)
      ctx.current_receiver.val = saved_receiver
      ctx.current_receiver_param.val = saved_param
      let mut i = 0
      while i < params.length() {
        let _ = ctx.bound_names.pop()
        i = i + 1
      }
      Some(body_expr)
    }
    DeclStubs(stubs) =>
      match extern_c_symbol(stubs) {
        Some(symbol) => {
          // `extern "C" fn ... = "symbol"`: the signature is
          // registered under the raw C symbol and callers call it
          // directly; the body is supplied by the linked C code.
          // Only scalar shapes cross the boundary (see
          // `check_extern_c_shape`); anything else is an explicit
          // error here, never a silently wrong signature.
          check_extern_c_shape(fun_decl.name.name, params, ret, loc, ctx)
          extern_symbol = Some(symbol)
          None
        }
        None =>
          raise error_at(
            loc, "external/embedded function stubs are not supported in the subset",
          )
      }
    DeclNone =>
      // A `declare fn` stub (core `bytes_find.mbt`): the signature
      // is registered and callers may call it; the body is
      // supplied by a cfg-gated implementation elsewhere in the
      // package. When no implementation is extracted (e.g. a
      // per-file compile), the stub lowers to a default return.
      None
  }
  // A `Type::method` declaration on a builtin receiver keeps the
  // self parameter (first) and takes the qualified internal name
  // `Type::method` — like an `#intrinsic` declaration — so two
  // receivers may declare the same method name without colliding
  // and the qualified call spelling resolves through
  // `ctx.builtin_methods`. Plain functions keep the bare name.
  let bare_name = match receiver {
    Some(recv) => recv + "::" + fun_decl.name.name
    None => fun_decl.name.name
  }
  {
    // Extracted under a prefix, a function declaration takes the
    // mangled name (`<alias>__<name>`) here, like struct/enum/
    // trait/const declarations do: bare sibling references in
    // function bodies rewrite to the same mangled name through
    // `resolve_using_name` / `resolve_value_name`, so a merged
    // `pub` function can call a (possibly non-`pub`) sibling helper
    // without the merge having to rename declarations after the
    // fact. The importing package itself keeps bare names.
    name: match ctx.name_prefix {
      Some(alias_) => imported_name(alias_, bare_name)
      None => bare_name
    },
    type_params,
    constraints,
    params,
    param_kinds,
    ret,
    err_ty,
    body,
    is_pub: match fun_decl.vis {
      Pub(..) => true
      _ => false
    },
    intrinsic: None,
    self_mutable: false,
    receiver,
    extern_symbol,
    is_async: fun_decl.is_async is Some(_),
    nocancel_: fun_decl.nocancel_ is Some(_),
  }
}

///|
/// The builtin receiver of a `Type::method` declaration, or `None`
/// when `type_name` is not a bare builtin type the subset's type
/// system can represent. The supported receivers are exactly the
/// builtin types with a `Ty`/`ResTy` representation:
///
/// - scalar: `Bool`, `Byte`, `Char`, `Int`/`Int32`, `Int64`,
///   `UInt`/`UInt32`, `UInt64`, `Int16`, `UInt16`, `Float`,
///   `Double`
/// - containers: `String`, `StringView`, `Bytes`, `BytesView`
/// - parameterized: `Array`, `FixedArray`, `ArrayView`,
///   `MutArrayView`, `ReadOnlyArray`, `UninitializedArray`
///   (the element type comes from the `self` parameter, e.g.
///   `self : Array[T]`, through the ordinary generic machinery)
/// - `Result[T, E]` (the two type arguments come from the `self`
///   parameter, e.g. `self : Result[T, E]`) and the opaque `Error`
///   (a plain `TyError` self parameter) and the opaque `SourceLoc`
///   (a plain `TySourceLoc` self parameter)
/// - `StringBuilder`, a plain struct declared in the package
///   itself (`struct StringBuilder { ... }`): the self parameter
///   is its `TyStruct("StringBuilder")` spelling
///
/// Builtin types without a `Ty` representation (`Hasher`, ...)
/// and any qualified or user-defined receiver return `None` and
/// keep the `methods/impl blocks are not supported` rejection.
fn builtin_receiver_name(type_name : @syntax.TypeName) -> String? {
  match type_name.name {
    @syntax.Ident(name~) =>
      match name {
        "Bool"
        | "Byte"
        | "Char"
        | "Int"
        | "Int32"
        | "Int64"
        | "UInt"
        | "UInt32"
        | "UInt64"
        | "Int16"
        | "UInt16"
        | "Float"
        | "Double"
        | "String"
        | "StringView"
        | "Bytes"
        | "BytesView"
        | "Array"
        | "FixedArray"
        | "ArrayView"
        | "MutArrayView"
        | "ReadOnlyArray"
        | "UninitializedArray"
        // `Unit` impls (`impl Eq for Unit`, ...) need the same
        // head mapping as the other scalar builtins.
        | "Unit"
        | "Result"
        | "Error"
        | "SourceLoc"
        | "V128"
        // `StringBuilder` is a plain (non-generic) struct declared
        // in the package itself (`struct StringBuilder { mut val :
        // String }`); its methods extract like other builtin
        // receivers and dispatch through `builtin_methods` on the
        // concrete `ResStruct("StringBuilder")` receiver (see
        // `builtin_receiver_of`). The struct declaration itself is
        // ordinary, so no `Ty` variant is needed.
        | "StringBuilder"
        // `Hasher` is likewise a plain struct declared in the
        // package itself (`struct Hasher { mut acc : UInt32 }`);
        // its `Type::method` declarations (including the
        // associated `Hasher::Hasher(seed~)` constructor) extract
        // through the same path and dispatch on
        // `ResStruct("Hasher")`.
        | "Hasher" => Some(name)
        // User-defined struct/enum types also spell methods as
        // `Type::method` in core (`Coroutine::wake`, `Cond::wait`):
        // the declaration extracts as an ordinary function named
        // `Type::method` and dot calls dispatch through
        // `builtin_methods` only when such a declaration exists
        // (see `builtin_receiver_of`); every other struct keeps
        // the impl path.
        _ => Some(name)
      }
    _ => None
  }
}

///|
/// The `Ty` of a scalar builtin receiver (`Bool` -> `TyBool`,
/// `Int`/`Int32` -> `TyInt`, ...). Parameterized receivers are
/// handled by `receiver_ty_args`. A user-defined struct/enum
/// receiver falls through to `TyStruct(prefix + receiver)`:
/// `prefix` is the extracting package's declaration prefix
/// (`decl_type_prefix(ctx)`), matching how struct declarations
/// register in `ctx.structs`.
fn receiver_ty(receiver : String, prefix : String) -> Ty {
  match receiver {
    "Error" => TyError
    "SourceLoc" => TySourceLoc
    "V128" => TyV128
    // A plain struct declared in the package: the receiver's own
    // `TyStruct` spelling (the struct declaration is ordinary).
    "StringBuilder" => TyStruct("StringBuilder")
    "Hasher" => TyStruct("Hasher")
    // Synthesized suberror enums (`builtin_failure_decl` and
    // siblings): the bare enum spelling, like `Option`/`Result`.
    "Failure" | "InspectError" | "SnapshotError" | "BenchError" =>
      TyEnum(receiver)
    "Bool" => TyBool
    "Byte" => TyByte
    "Char" => TyChar
    "Unit" => TyUnit
    "Int" | "Int32" => TyInt
    "Int64" => TyInt64
    "UInt" | "UInt32" => TyUInt
    "UInt64" => TyUInt64
    "Int16" => TyInt16
    "UInt16" => TyUInt16
    "Float" => TyFloat
    "Double" => TyDouble
    "String" => TyString
    "StringView" => TyStringView
    "Bytes" => TyBytes
    "BytesView" => TyBytesView
    // A user-defined struct/enum receiver (`Buffer::write_char_utf8`):
    // the receiver's own `TyStruct` spelling (package-prefixed),
    // resolved later by typecheck like any other declared type.
    // (Was `TyUnit`, which typed every `Self` parameter of a user
    // struct method as Unit.)
    _ => TyStruct(prefix + receiver)
  }
}

///|
/// The `Ty` of a parameterized builtin receiver with the given
/// element arguments (`Array[T]`, `FixedArray[Byte]`, ...).
/// Scalar receivers ignore the arguments. A user-defined struct/
/// enum receiver falls through to `TyNamedArgs(prefix + receiver,
/// args)` (or `receiver_ty` when argument-free).
fn receiver_ty_args(receiver : String, args : Array[Ty], prefix : String) -> Ty {
  let elem = match args.get(0) {
    Some(elem) => elem
    None => TyInt
  }
  match receiver {
    "HashMap" | "Map" if args.length() == 2 => TyMap(args[0], args[1])
    // Synthesized generic enums keep their bare `TyNamedArgs`
    // spelling (matching `extract_type`); the fallthrough below
    // would prefix the head with the package alias.
    "Option" | "Result" => TyNamedArgs(receiver, args)
    "HashSet" => TySet(elem)
    "Array" => TyArray(elem)
    "FixedArray" => TyFixedArray(elem)
    "ArrayView" => TyArrayView(elem)
    "MutArrayView" => TyMutArrayView(elem)
    "ReadOnlyArray" => TyReadOnlyArray(elem)
    "UninitializedArray" => TyUninitializedArray(elem)
    // `Self[T, E]` on a `Result::method` declaration: keep both
    // type arguments in order.
    "Result" => TyNamedArgs("Result", args)
    // `Iter[T]` / `Iter2[X, Y]` self types degrade exactly like the
    // `extract_type` spellings (`TyIter`, `TyIter(TyTuple)`), so a
    // generic impl over `Iter[A]` resolves without a declaration.
    "Iter" => TyIter(elem)
    "Iter2" =>
      TyIter(
        TyTuple([
          match args.get(0) {
            Some(a) => a
            None => TyInt
          },
          match args.get(1) {
            Some(a) => a
            None => TyInt
          },
        ]),
      )
    // A user-defined struct/enum receiver: keep the declaration
    // name and its arguments so `resolve_decl_ty` materializes the
    // generic instance. A bare (argument-free) spelling is the
    // receiver's own `TyStruct` (a scalar head like `Int32` with
    // no arguments likewise goes through `receiver_ty`).
    _ =>
      if args.length() == 0 {
        receiver_ty(receiver, prefix)
      } else {
        TyNamedArgs(prefix + receiver, args)
      }
  }
}

///|
/// Materialize every `Self` / `Self[...]` occurrence in a
/// `Type::method` signature (parameters and return type, including
/// nested positions such as `Array[Self]` and `(Self, Self)`) to
/// the receiver's own type, keeping the element arguments of the
/// `Self[...]` spelling (`Self[T]` -> `Array[T]`, `Self` on a scalar
/// receiver -> its `Ty`). Only called once the first parameter has
/// been confirmed receiver-shaped (`is_receiver_type`): an
/// associated function's first parameter is a data parameter and
/// may spell a non-receiver type, so its `Self` occurrences keep
/// the ordinary rejection. The first parameter's existing
/// rewrite is the special case of this pass at position 0.
fn materialize_self_ty(ty : Ty, receiver : String, prefix : String) -> Ty {
  match ty {
    TyNamed(name) if name == "Self" => receiver_ty(receiver, prefix)
    TyNamedArgs(name, args) if name == "Self" =>
      receiver_ty_args(receiver, args, prefix)
    TyArray(elem) => TyArray(materialize_self_ty(elem, receiver, prefix))
    TyFixedArray(elem) => TyFixedArray(materialize_self_ty(elem, receiver, prefix))
    TyArrayView(elem) => TyArrayView(materialize_self_ty(elem, receiver, prefix))
    TyMutArrayView(elem) => TyMutArrayView(materialize_self_ty(elem, receiver, prefix))
    TyReadOnlyArray(elem) =>
      TyReadOnlyArray(materialize_self_ty(elem, receiver, prefix))
    TyUninitializedArray(elem) =>
      TyUninitializedArray(materialize_self_ty(elem, receiver, prefix))
    TyMap(key, value) =>
      TyMap(
        materialize_self_ty(key, receiver, prefix),
        materialize_self_ty(value, receiver, prefix),
      )
    TySet(elem) => TySet(materialize_self_ty(elem, receiver, prefix))
    TyNamedArgs(name, args) => {
      let substituted : Array[Ty] = []
      for arg in args {
        substituted.push(materialize_self_ty(arg, receiver, prefix))
      }
      TyNamedArgs(name, substituted)
    }
    TyFn(params, ret, err_ty) => {
      let substituted : Array[Ty] = []
      for param in params {
        substituted.push(materialize_self_ty(param, receiver, prefix))
      }
      TyFn(
        substituted,
        materialize_self_ty(ret, receiver, prefix),
        match err_ty {
          Some(e) => Some(materialize_self_ty(e, receiver, prefix))
          None => None
        },
      )
    }
    TyTuple(elems) => {
      let substituted : Array[Ty] = []
      for elem in elems {
        substituted.push(materialize_self_ty(elem, receiver, prefix))
      }
      TyTuple(substituted)
    }
    TyIter(elem) => TyIter(materialize_self_ty(elem, receiver, prefix))
    _ => ty
  }
}

///|
/// Whether a declared first-parameter type is the receiver type
/// itself for a builtin `Type::method`. Scalar receivers require
/// exactly their `Ty` (`Bool` -> `TyBool`, `Int`/`Int32` ->
/// `TyInt`, ...); parameterized receivers require the same
/// container (`Array[T]`, `FixedArray[Byte]`, ...), with any
/// element type — including a `TyVar` bound by the method's own
/// quantifier (`self : Array[T]` on `fn[T] Array::length`).
fn is_receiver_type(receiver : String, self_ty : Ty) -> Bool {
  // Core spells the receiver as `Self` / `Self[T]` (the alias for
  // the enclosing `Type::method` receiver); that is accepted here,
  // since the declaration's receiver is already known.
  match self_ty {
    TyNamed(name) if name == "Self" => return true
    TyNamedArgs(name, _) if name == "Self" => return true
    _ => ()
  }
  match receiver {
    "Bool" =>
      match self_ty {
        TyBool => true
        _ => false
      }
    "Byte" =>
      match self_ty {
        TyByte => true
        _ => false
      }
    "Char" =>
      match self_ty {
        TyChar => true
        _ => false
      }
    "Int" | "Int32" =>
      match self_ty {
        TyInt => true
        _ => false
      }
    "Int64" =>
      match self_ty {
        TyInt64 => true
        _ => false
      }
    "UInt" | "UInt32" =>
      match self_ty {
        TyUInt => true
        _ => false
      }
    "UInt64" =>
      match self_ty {
        TyUInt64 => true
        _ => false
      }
    "Int16" =>
      match self_ty {
        TyInt16 => true
        _ => false
      }
    "UInt16" =>
      match self_ty {
        TyUInt16 => true
        _ => false
      }
    "Float" =>
      match self_ty {
        TyFloat => true
        _ => false
      }
    "Double" =>
      match self_ty {
        TyDouble => true
        _ => false
      }
    "String" =>
      match self_ty {
        TyString => true
        _ => false
      }
    "StringView" =>
      match self_ty {
        TyStringView => true
        _ => false
      }
    "Bytes" =>
      match self_ty {
        TyBytes => true
        _ => false
      }
    "BytesView" =>
      match self_ty {
        TyBytesView => true
        _ => false
      }
    "Array" =>
      match self_ty {
        TyArray(_) => true
        _ => false
      }
    "FixedArray" =>
      match self_ty {
        TyFixedArray(_) => true
        _ => false
      }
    "ArrayView" =>
      match self_ty {
        TyArrayView(_) => true
        _ => false
      }
    "MutArrayView" =>
      match self_ty {
        TyMutArrayView(_) => true
        _ => false
      }
    "ReadOnlyArray" =>
      match self_ty {
        TyReadOnlyArray(_) => true
        _ => false
      }
    "UninitializedArray" =>
      match self_ty {
        TyUninitializedArray(_) => true
        _ => false
      }
    "Result" =>
      match self_ty {
        TyNamedArgs(name, args) if name == "Result" && args.length() == 2 =>
          true
        _ => false
      }
    "Error" =>
      match self_ty {
        TyError => true
        _ => false
      }
    "SourceLoc" =>
      match self_ty {
        TySourceLoc => true
        _ => false
      }
    "StringBuilder" =>
      match self_ty {
        // At extraction time the declared struct name is still
        // the unresolved `TyNamed` spelling; typecheck resolves
        // it to `TyStruct("StringBuilder")` before dispatch.
        TyStruct(name) if name == "StringBuilder" => true
        TyNamed(name) if name == "StringBuilder" => true
        _ => false
      }
    "Hasher" =>
      match self_ty {
        // Same `TyNamed` / `TyStruct` spellings as `StringBuilder`,
        // plus alias-prefixed spellings (`coroutine__Hasher` when
        // extracting an imported package).
        TyStruct(name) if name == "Hasher" || name.ends_with("__Hasher") => true
        TyNamed(name) if name == "Hasher" || name.ends_with("__Hasher") => true
        _ => false
      }
    // A user-defined struct/enum receiver (`Coroutine::wake`):
    // the parameter spells the declared type by name (still
    // unresolved `TyNamed` at extraction time). When extracting an
    // imported package the declaration-level spelling carries the
    // alias prefix (`crc64__Table`), while the receiver head is the
    // bare `Ident` name; any `__`-prefixed spelling whose tail is
    // the receiver matches.
    _ =>
      match self_ty {
        TyNamed(name) if receiver_matches_instance(name, receiver) => true
        TyStruct(name) if receiver_matches_instance(name, receiver) => true
        TyEnum(name) if receiver_matches_instance(name, receiver) => true
        TyNamedArgs(name, _) if receiver_matches_instance(name, receiver) =>
          true
        TyExternal(name) if receiver_matches_instance(name, receiver) => true
        _ => false
      }
  }
}

///|
/// Whether a declared type name (`TyNamed`/`TyStruct` spelling)
/// belongs to the `Type::method` receiver `receiver`: the bare
/// name, a `<prefix>__<recv>` import alias, or a monomorphized
/// instance key whose declaration name appears as a `__`-separated
/// prefix segment (`cancellable_queue__Queue__Waiter` belongs to
/// receiver `Queue`). Instance keys end in the type arguments, so
/// a plain `ends_with` test misses them.
fn receiver_matches_instance(name : String, receiver : String) -> Bool {
  if name == receiver {
    return true
  }
  // A monomorphized instance key carries the declaration name as
  // a middle segment (`cancellable_queue__Queue__Waiter` belongs
  // to receiver `Queue`), so any `__`-separated segment matching
  // the receiver counts, not only the final one.
  let mut rest = name
  while true {
    match find_substring(rest, "__") {
      Some(pos) => {
        if rest.substring(start=0, end=pos) == receiver {
          return true
        }
        rest = rest.substring(start=pos + 2, end=rest.length())
      }
      None => {
        if rest == receiver {
          return true
        }
        break
      }
    }
  }
  false
}

///|
/// Extract a `struct T { field: Type; ... }` declaration. Only the
/// named-record form with explicit field types is supported; `fn new`
/// constructors, tuple structs and `pub` visibility are rejected.
/// Generic structs `struct T [A, ...] { ... }` are accepted (the
/// parser's `TypeDecl.params` are name-only binders); field types
/// may mention the declared type parameters as `TyVar`s and are
/// monomorphized at typecheck time. Field types may also be named
/// struct/enum types (`TyNamed`/`TyNamedArgs`); they are resolved at
/// typecheck time.
fn extract_struct_decl(
  decl : @syntax.TypeDecl,
  ctx : ExtractCtx,
) -> SubStruct raise FrontendError {
  let type_params : Array[String] = []
  for binder in decl.params.to_array() {
    let binder_name = match binder.name {
      Some(name) => name
      None =>
        raise error_at(
          binder.loc,
          "unnamed type parameter in struct '\{decl.tycon}'",
        )
    }
    if type_params.contains(binder_name) {
      raise error_at(
        binder.loc,
        "duplicate type parameter '\{binder_name}' in struct '\{decl.tycon}'",
      )
    }
    type_params.push(binder_name)
  }
  if decl.is_declare {
    raise error_at(
      decl.loc,
      "declared struct '\{decl.tycon}' has no body in the subset",
    )
  }
  let deriving = deriving_traits(decl, ctx)
  check_attrs_accepted(decl.attrs, "struct '\{decl.tycon}'", decl.loc)
  match decl.components {
    Record(fields~, constr_decl~) => {
      match constr_decl {
        Some(_) =>
          raise error_at(
            decl.loc,
            "struct '\{decl.tycon}' with a 'fn new' constructor is not supported in the subset; use 'Type::{ field: value, ... }' literals",
          )
        None => ()
      }
      let extracted : Array[SubStructField] = []
      for field in fields.to_array() {
        // `priv` fields are kept in the declaration: a function of
        // the declaring package accesses them through the merged
        // `SubStruct` (its body was extracted under the same
        // prefix). Typecheck rejects direct field access from an
        // importing package for mangled types instead (see
        // `SField`/`SFieldSet`), so the layout stays whole.
        let ty = extract_type(field.ty, type_params, ctx)
        extracted.push({
          name: field.name.label,
          ty,
          mut_: field.mut_,
          is_priv: match field.vis {
            Priv(_) => true
            _ => false
          },
        })
      }
      {
        name: decl_type_prefix(ctx) + decl.tycon,
        type_params,
        fields: extracted,
        is_pub: match decl.type_vis {
          Pub(..) => true
          _ => false
        },
        deriving,
      }
    }
    TupleStruct(field_tys) => {
      // A `#valtype` tuple struct with a non-scalar field never
      // reaches here through the dispatch guard (all-scalar
      // spellings degrade to `TyTuple`); a remaining `#valtype`
      // spelling is by-value storage the subset does not model,
      // so it keeps the rejection.
      if has_attr_named(decl.attrs, "valtype") {
        raise error_at(
          decl.loc,
          "only 'struct' and 'enum' type declarations are supported in the subset, got '\{decl.tycon}'",
        )
      }
      // Positional struct (`struct Pair(Int, Int)`) / newtype
      // (`struct Meters(Int)`): extracted as an ordinary record
      // struct whose fields are named by position (`"0"`, `"1"`,
      // ...). Construction desugars to `SStructLit` with those
      // names and `.i` / `._` access desugars to `SField`, so
      // generic instantiation, layout and drop reuse the record
      // machinery unchanged. Positional fields are immutable.
      // `#valtype` tuple structs are filtered out before this
      // function is called (they degrade to `TyTuple`); the
      // builtin single-field spellings (`UninitializedArray`,
      // `Iter2`) are likewise accepted and ignored upstream.
      let extracted : Array[SubStructField] = []
      let mut index = 0
      for field_ty in field_tys.iter() {
        extracted.push({
          name: index.to_string(),
          ty: extract_type(field_ty, type_params, ctx),
          mut_: false,
          is_priv: false,
        })
        index = index + 1
      }
      {
        name: decl_type_prefix(ctx) + decl.tycon,
        type_params,
        fields: extracted,
        is_pub: match decl.type_vis {
          Pub(..) => true
          _ => false
        },
        deriving,
      }
    }
    _ =>
      raise error_at(
        decl.loc,
        "only named record structs and positional (tuple) structs are supported in the subset, got '\{decl.tycon}'",
      )
  }
}

///|
/// Extract an `enum T { Variant(args); ... }` declaration. Variants
/// take positional parameters only (no labelled parameters).
/// Generic enums `enum T [A, ...] { ... }` are accepted (the
/// parser's `TypeDecl.params` are name-only binders); variant
/// argument types may mention the declared type parameters as
/// `TyVar`s and are monomorphized at typecheck time.
///|
/// Parse an explicit variant tag spelling (`"0"`, `"42"`): a
/// decimal integer in `0..255` (the header `meta` low byte).
fn parse_variant_tag(text : String, loc : @basic.Location) -> Int32 raise FrontendError {
  if text.length() == 0 {
    raise error_at(loc, "explicit variant tag must be a decimal integer in the subset")
  }
  let mut value = 0
  for c in text.code_units() {
    let d = c.to_int()
    if d < 48 || d > 57 {
      raise error_at(
        loc,
        "explicit variant tag '\{text}' is not a decimal integer in the subset",
      )
    }
    value = value * 10 + (d - 48)
  }
  if value > 255 {
    raise error_at(loc, "explicit variant tag \{value} exceeds 255 in the subset")
  }
  value
}

///|
/// Whether `decl` is a `NoPayload` suberror (`pub suberror
/// PipeClosed`, core's shape for constructor-less errors).
fn is_nopayload_suberror(decl : @syntax.TypeDecl) -> Bool {
  if decl.is_declare || decl.params.length() != 0 {
    return false
  }
  match decl.components {
    Error(NoPayload) => true
    _ => false
  }
}

fn extract_enum_decl(
  decl : @syntax.TypeDecl,
  ctx : ExtractCtx,
) -> SubEnum raise FrontendError {
  let type_params : Array[String] = []
  for binder in decl.params.to_array() {
    let binder_name = match binder.name {
      Some(name) => name
      None =>
        raise error_at(
          binder.loc,
          "unnamed type parameter in enum '\{decl.tycon}'",
        )
    }
    if type_params.contains(binder_name) {
      raise error_at(
        binder.loc,
        "duplicate type parameter '\{binder_name}' in enum '\{decl.tycon}'",
      )
    }
    type_params.push(binder_name)
  }
  if decl.is_declare {
    raise error_at(
      decl.loc,
      "declared enum '\{decl.tycon}' has no body in the subset",
    )
  }
  // `#derive(...)` is recorded on the declaration (see
  // `deriving_traits`); `#visibility` / `#non_exhaustive` are
  // accepted and ignored (see `accepted_attr_names`).
  let deriving = deriving_traits(decl, ctx)
  check_attrs_accepted(decl.attrs, "enum '\{decl.tycon}'", decl.loc)
  // A `suberror` declaration (`Error(EnumPayload)`) extracts as
  // an ordinary enum: its variants are the error constructors,
  // and `raise`/`catch` handle the single-`String`-payload
  // shape through the `Failure` channel (see `SUserRaise`).
  // A `NoPayload` suberror (`pub suberror PipeClosed`) has no
  // constructor of its own: it extracts as a single-variant
  // `String`-payload enum named after the type, the same shape
  // as `builtin_string_suberror_decl`. `raise PipeClosed` then
  // stores the type name on the `Failure` channel, and a catch
  // pattern matching the type name unwraps to the payload.
  let is_suberror = match decl.components {
    Error(EnumPayload(_)) | Error(NoPayload) => true
    _ => false
  }
  if is_nopayload_suberror(decl) {
    return {
      name: decl_type_prefix(ctx) + decl.tycon,
      type_params: [],
      variants: [{
        name: decl_type_prefix(ctx) + decl.tycon,
        args: [TyString],
        tag: 0,
        labels: [None],
        muts: [false],
      }],
      is_pub: match decl.type_vis {
        Pub(..) => true
        _ => false
      },
      deriving: deriving_traits(decl, ctx),
      is_suberror: true,
    }
  }
  let constrs : @list.List[@syntax.ConstrDecl] = match decl.components {
    Variant(constrs) => constrs
    Error(EnumPayload(constrs)) => constrs
    _ =>
      raise error_at(
        decl.loc,
        "only 'enum T { ... }' variant declarations are supported in the subset, got '\{decl.tycon}'",
      )
  }
  // Explicit variant tags (`Linux = 0`) are supported only when
  // every variant carries one: the tag then replaces the
  // declaration index in the header `meta` field, so a partial
  // tagging would leave the untagged variants ambiguous. Tags
  // must be unique integers in `0..255` (the `meta` low byte).
  let mut variant_index = 0
  let mut any_tagged = false
  let mut all_tagged = true
  let tag_of : Array[Int32] = []
  for constr in constrs.to_array() {
    match constr.tag {
      Some((text, tag_loc)) => {
        any_tagged = true
        let value = parse_variant_tag(text, tag_loc)
        if tag_of.contains(value) {
          raise error_at(
            tag_loc,
            "duplicate variant tag \{value} in enum '\{decl.tycon}'",
          )
        }
        tag_of.push(value)
      }
      None => {
        all_tagged = false
        tag_of.push(variant_index)
      }
    }
    variant_index = variant_index + 1
  }
  if any_tagged && !all_tagged {
    raise error_at(
      decl.loc,
      "enum '\{decl.tycon}' mixes explicit and implicit variant tags in the subset",
    )
  }
  let variants : Array[SubVariant] = []
  let mut variant_index = 0
  for constr in constrs.to_array() {
    // Labelled variant parameters (`Number(Double, repr~ :
    // String?)`) are accepted: the label is surface-only, the
    // parameter is stored positionally (call/pattern sites with
    // labelled arguments are reordered by name at typecheck).
    // The label (or `None` for a positional parameter) is kept in
    // `labels` so a construction that omits an optional label
    // (`Object(object)` for `Object(Map, last_key~ : String)`) can
    // be filled from the declared type at typecheck.
    let args : Array[Ty] = []
    let labels : Array[String?] = []
    let muts : Array[Bool] = []
    match constr.args {
      None => ()
      Some(arg_list) =>
        for arg in arg_list.to_array() {
          args.push(extract_type(arg.ty, type_params, ctx))
          labels.push(match arg.label {
            Some(l) => Some(l.name)
            None => None
          })
          muts.push(arg.mut_)
        }
    }
    // Variant names are namespaced by package: extracting an
    // imported package prefixes each variant with the package
    // alias (`testpkg__Circle`), so a local `Circle` and an
    // imported `Circle` coexist. Built-in variants keep their
    // bare name. References inside the package are prefixed
    // the same way (`prefix_variant_name`).
    let tag = match tag_of.get(variant_index) {
      Some(value) => value
      None => variant_index
    }
    variants.push({
      name: prefix_variant_name(constr.name.name, ctx),
      args,
      tag,
      labels,
      muts,
    })
    variant_index = variant_index + 1
  }
  {
    name: decl_type_prefix(ctx) + decl.tycon,
    type_params,
    variants,
    is_pub: match decl.type_vis {
      Pub(..) => true
      _ => false
    },
    deriving,
    is_suberror,
  }
}

///|
/// Extract a `trait T { method(self : Self, ...) -> R; ... }`
/// declaration. Methods must take `self : Self` as the first parameter
/// and must not be generic or async.
fn extract_trait_decl(
  decl : @syntax.TraitDecl,
  ctx : ExtractCtx,
) -> SubTrait raise FrontendError {
  if decl.is_declare {
    raise error_at(
      decl.loc,
      "declared trait '\{decl.name.name}' has no body in the subset",
    )
  }
  // Super-traits are recorded, not rejected: `trait Compare:
  // Eq` is core's spelling of "a `Compare` impl also satisfies
  // `Eq`". The subset keeps the surface (existence + acyclicity
  // validated in typecheck); constraint implication stays with
  // #496's generic trait dispatch. A bare super-trait name is
  // this package's own trait (prefixed under an import alias);
  // a qualified `@alias.Trait` resolves through the import
  // context, mirroring `extract_impl`'s trait resolution.
  let supers : Array[String] = []
  for super in decl.supers.to_array() {
    let resolved = match super.trait_ {
      Ident(name~) => prefix_trait_name(ctx, name)
      Dot(pkg~, id~) => resolve_qualified_name(ctx, pkg, id, super.loc)
      _ =>
        raise error_at(
          super.loc,
          "qualified super-trait name is not supported in the subset",
        )
    }
    if resolved == decl_type_prefix(ctx) + decl.name.name {
      raise error_at(
        super.loc,
        "trait '\{decl.name.name}' cannot be its own super-trait",
      )
    }
    if supers.contains(resolved) {
      raise error_at(
        super.loc,
        "trait '\{decl.name.name}' lists super-trait '\{resolved}' twice",
      )
    }
    supers.push(resolved)
  }
  check_attrs_accepted(decl.attrs, "trait '\{decl.name.name}'", decl.loc)
  let methods : Array[SubTraitMethod] = []
  for method in decl.methods.to_array() {
    // Async trait methods are accepted: the `async` marker has no
    // distinct `Ty` shape and impl functions carry their own
    // `is_async` for lowering (see `SubTraitMethod.is_async`).
    match method.nocancel_ {
      Some(loc) =>
        raise error_at(
          loc, "nocancel trait methods are not supported in the subset",
        )
      None => ()
    }
    let (method_type_params, method_constraints) = extract_quantifiers(
      method.quantifiers,
      method.loc,
      ctx,
    )
    // Trait methods may declare an error channel (`raise E`,
    // bare `raise`, or `raise?`), as core's `FromJson::from_json`
    // does; it is recorded on the method so impl conformance can
    // be checked against it. The channel itself is not enforced
    // here: typecheck compares impl signatures.
    let err_ty = extract_error_type(
      method.error_type, method_type_params, method.loc, ctx,
    )
    // Trait methods may be spelled with bare `Self` parameters
    // (`fn equal(Self, Self) -> Bool`, core's operator traits) or
    // with named `self : Self` parameters. A bare `Self` arrives
    // as a `DiscardPositional` (the parser's discard form), so
    // extract them directly instead of going through
    // `extract_params`. Zero-parameter methods (`fn default() ->
    // Self`) are legal too: `self` is then implicit.
    let param_list = method.params.to_array()
    let params : Array[(String, Ty)] = []
    for param in param_list {
      match param {
        @syntax.Positional(binder~, ty~) =>
          match ty {
            Some(ty) =>
              params.push(
                (binder.name, extract_type(ty, method_type_params, ctx)),
              )
            None =>
              // An unannotated non-first trait parameter is kept
              // with the `UNANNOTATED_PARAM` placeholder: the
              // trait declaration itself stays as written (core
              // `fn hash_combine(Self, Hasher)` spells the second
              // parameter bare), and impl methods resolve their
              // own unannotated parameters against the trait in
              // typecheck. The first parameter must still be
              // `Self` (checked below), so a bare first parameter
              // keeps the explicit-annotation requirement.
              if params.length() == 0 {
                raise error_at(
                  binder.loc,
                  "trait method '\{method.name.name}' parameter '\{binder.name}' needs an explicit type annotation in the subset",
                )
              } else {
                params.push((binder.name, TyVar(UNANNOTATED_PARAM)))
              }
          }
        @syntax.DiscardPositional(loc~, ty~) => {
          // A bare type parameter (no binder): `Self` in core's
          // operator traits, but any named type may appear here
          // (`fn hash_combine(Self, Hasher)`), so extract the
          // annotation instead of assuming `Self`.
          let _ = loc
          match ty {
            Some(ty) =>
              params.push(("_", extract_type(ty, method_type_params, ctx)))
            None =>
              raise error_at(
                loc,
                "trait method '\{method.name.name}' parameters must carry a type in the subset",
              )
          }
        }
        // Labelled parameters (`offset~ : Int32`, core's
        // `BinaryReaderImpl::raw_read_impl`) are kept as ordinary
        // named parameters: impl conformance matches by position
        // and call sites pass them by label through the impl.
        @syntax.Labelled(binder~, ty~) => {
          match ty {
            Some(ty) =>
              params.push(
                (binder.name, extract_type(ty, method_type_params, ctx)),
              )
            None =>
              raise error_at(
                binder.loc,
                "trait method '\{method.name.name}' parameter '\{binder.name}' needs an explicit type annotation in the subset",
              )
          }
        }
        // Optional parameters (`include_delimiter? : Bool`) are
        // kept as ordinary named parameters: the trait surface
        // only needs the type for conformance, and call sites
        // supply or omit them through the impl's own signature.
        @syntax.Optional(binder~, ty~) | @syntax.QuestionOptional(binder~, ty~) => {
          match ty {
            Some(ty) =>
              params.push(
                (binder.name, extract_type(ty, method_type_params, ctx)),
              )
            None =>
              raise error_at(
                binder.loc,
                "trait method '\{method.name.name}' parameter '\{binder.name}' needs an explicit type annotation in the subset",
              )
          }
        }
        _ =>
          raise error_at(
            method.loc,
            "trait method '\{method.name.name}' parameters must be positional in the subset",
          )
      }
    }
    // The first parameter is a `Self` receiver when its type is
    // `Self`; otherwise the method is an associated function with
    // no receiver (`FromJson::from_json(Json, DecodeContext) ->
    // Self`), and every parameter is stored. A zero-parameter
    // method (`Default`) likewise stores no parameters.
    let has_self = if params.length() == 0 {
      false
    } else {
      match params[0].1 {
        TyNamed(name) => name == "Self"
        _ => false
      }
    }
    let rest : Array[(String, Ty)] = []
    let mut i = if has_self { 1 } else { 0 }
    while i < params.length() {
      rest.push(params[i])
      i = i + 1
    }
    let ret = match method.return_type {
      Some(ty) => extract_type(ty, method_type_params, ctx)
      None => TyUnit
    }
    methods.push({
      name: method.name.name,
      type_params: method_type_params,
      constraints: method_constraints,
      params: rest,
      ret,
      err_ty,
      has_self,
      is_async: method.is_async is Some(_),
    })
  }
  {
    name: decl_type_prefix(ctx) + decl.name.name,
    supers,
    methods,
    is_pub: match decl.vis {
      Pub(..) => true
      _ => false
    },
  }
}

///|
/// Extract `impl Trait for SelfType with method(self, ...) { body }`.
/// The `self` parameter must be the first one; its annotation, if
/// present, must name the impl's `SelfType`. The impl type must be a
/// named (struct/enum) type; primitive impls are rejected.
fn extract_impl(
  self_ty~ : @syntax.Type?,
  trait_~ : @syntax.TypeName,
  method_name~ : @syntax.Binder,
  quantifiers~ : @list.List[@syntax.TypeVarBinder],
  method_quantifiers~ : @list.List[@syntax.TypeVarBinder],
  params~ : @list.List[@syntax.Parameter],
  ret_ty~ : @syntax.Type?,
  body~ : @syntax.DeclBody,
  loc~ : @basic.Location,
  ctx : ExtractCtx,
) -> SubImpl raise FrontendError {
  let _ = loc
  let (impl_type_params, impl_constraints_raw) = extract_quantifiers(
    quantifiers, loc, ctx,
  )
  // Impl-level constraints name traits like method-level ones: a bare
  // trait name in an imported package is the package's own trait
  // (prefixed at extraction); a qualified constraint trait already
  // carries its `pkg__` mangling from `extract_quantifiers` and must
  // not be prefixed again.
  let impl_constraints : Array[(String, String)] = []
  for (param, trait_name) in impl_constraints_raw {
    if trait_name.contains("__") {
      impl_constraints.push((param, trait_name))
    } else {
      impl_constraints.push((param, prefix_trait_name(ctx, trait_name)))
    }
  }
  let (method_type_params, method_constraints) = extract_quantifiers(
    method_quantifiers, loc, ctx,
  )
  // Bare trait names are the importing package's own traits; when
  // extracting an imported package, its trait names take the
  // package prefix like type declarations do. A qualified trait
  // names an imported trait through the import context.
  let trait_name = match trait_.name {
    Ident(name~) => prefix_trait_name(ctx, name)
    Dot(pkg~, id~) => resolve_qualified_name(ctx, pkg, id, trait_.loc)
    _ =>
      raise error_at(
        trait_.loc,
        "qualified trait name is not supported in the subset",
      )
  }
  // The impl type is either a named (struct/enum) type (`T` or
  // `@alias.T`), a generic spelling `Base[T1, ...]` whose arguments
  // mention the impl-level quantifier parameters (e.g. `Box[T]`), or
  // a builtin receiver type (`Byte`, `String`, `Array[Int]`, ...)
  // carried through the `receiver_ty`/`receiver_ty_args` mapping.
  // In an imported package a bare base name is the package's own
  // type and takes the package prefix; builtin names never do.
  // Bare-name twin of `builtin_receiver_name`: the same set of
  // builtin receiver heads, spelled as plain `String`s.
  fn is_builtin_self_head(name : String) -> Bool {
    match name {
      "Bool"
      | "Byte"
      | "Char"
      | "Unit"
      | "Int"
      | "Int32"
      | "Int64"
      | "UInt"
      | "UInt32"
      | "UInt64"
      | "Int16"
      | "UInt16"
      | "Float"
      | "Double"
      | "String"
      | "StringView"
      | "Bytes"
      | "BytesView"
      | "Array"
      | "FixedArray"
      | "ArrayView"
      | "MutArrayView"
      | "ReadOnlyArray"
      | "UninitializedArray"
      // Opaque builtin types (`TyError`, `TySourceLoc`): their
      // declarations are accepted and ignored by
      // `is_builtin_abstract_type`, so an `impl Trait for Error`
      // / `impl Trait for SourceLoc` self type must resolve
      // through `receiver_ty` to the dedicated `Ty` instead of
      // being demanded as a declared struct/enum. They stay
      // opaque: no layout or construction is synthesized.
      | "Error"
      | "SourceLoc"
      // `V128` likewise has a dedicated `TyV128` and no layout
      // declaration; its `impl Eq`/`impl Show` self types resolve
      // through `receiver_ty` the same way.
      | "V128"
      | "Iter"
      | "Iter2"
      | "HashMap"
      | "Map"
      | "HashSet"
      // `Option`/`Result` are synthesized generic enums registered
      // under their bare names (`builtin_option_decl` /
      // `builtin_result_decl`), so an `impl[T] Trait for Option[T]`
      // / `Result[T, E]` in an imported package keeps the bare head
      // like the scalar builtins instead of taking the package
      // prefix (`debug__Result`), which no generic declaration
      // carries. `receiver_ty_args` maps them to the same
      // `TyNamedArgs` the ordinary `extract_type` path produces.
      | "Option"
      | "Result"
      // `StringBuilder`/`Hasher`/`ArgsLoc` are synthesized structs
      // registered under their bare names (`builtin_stringbuilder_decl`
      // / `builtin_hasher_decl` / `builtin_argsloc_decl`), so an
      // `impl Debug for StringBuilder` in an imported package keeps
      // the bare head instead of taking the package prefix
      // (`debug__StringBuilder`), which no struct declaration
      // carries. `receiver_ty_args` maps the argument-free spelling
      // to the same `TyStruct` the ordinary path produces.
      | "StringBuilder"
      | "Hasher"
      | "ArgsLoc"
      // Synthesized single-`String`-payload suberrors registered
      // under their bare names (`builtin_failure_decl` /
      // `builtin_inspect_error_decl` / `builtin_string_suberror_decl`),
      // so an `impl Debug for InspectError` in an imported package
      // keeps the bare head instead of taking the package prefix
      // (`debug__InspectError`), which no enum declaration carries.
      // `receiver_ty` maps them to `TyEnum` like the other bare
      // heads.
      | "Failure"
      | "InspectError"
      | "SnapshotError"
      | "BenchError" => true
      _ => false
    }
  }
  fn self_head_name(
    constr_id : @syntax.ConstrId,
  ) -> String raise FrontendError {
    match constr_id.id {
      Ident(name~) =>
        if is_builtin_self_head(name) {
          name
        } else {
          decl_type_prefix(ctx) + name
        }
      Dot(pkg~, id~) => {
        let resolved = resolve_qualified_name(ctx, pkg, id, constr_id.loc)
        // A builtin scalar spelled through an import alias
        // (`@int16.Int16`) denotes the builtin scalar, not a
        // package declaration: use the bare head so the builtin
        // receiver mapping applies.
        if resolved.contains("__") && is_builtin_self_head(last_segment(resolved)) {
          last_segment(resolved)
        } else {
          resolved
        }
      }
      _ =>
        raise error_at(
          loc, "impl type must be a named struct/enum type in the subset",
        )
    }
  }
  let (self_ty, is_builtin) = match self_ty {
    Some(ty) =>
      match ty {
        @syntax.Name(constr_id~, tys~, ..) => {
          let head = self_head_name(constr_id)
          if is_builtin_self_head(head) {
            // Builtin self types (`Byte`, `String`, `Array[Int]`, ...)
            // keep their real `Ty` instead of a `TyNamed` spelling.
            // A generic container self type (`impl[T] Trait for
            // Array[T]`) keeps the `TyVar` argument: `receiver_ty_args`
            // maps it to `TyArray(TyVar("T"))`, and typecheck binds
            // the impl-level parameter from the receiver's concrete
            // element type at each call site.
            let args : Array[Ty] = []
            for arg in tys.to_array() {
              args.push(extract_type(arg, impl_type_params, ctx))
            }
            (receiver_ty_args(head, args, ""), true)
          } else if tys.length() == 0 {
            if impl_type_params.length() != 0 {
              raise error_at(
                loc,
                "generic impl '\{method_name.name}' must give the impl type type arguments",
              )
            }
            // An opaque handle (`bench__Timestamp`): `extract_type`
            // degrades the same spelling to `TyExternal`, so the
            // impl self type must too — a `TyNamed` would demand a
            // declaration the type never has.
            if ctx.external_types.contains(head) ||
              ctx.imported_external_types.contains(head) {
              (TyExternal(head), false)
            } else {
              (TyNamed(head), false)
            }
          } else if impl_type_params.length() == 0 {
            // A concrete instance spelling (`impl Greeter for Box[Int]`)
            // with no impl-level quantifiers: collapse to the
            // instance name, exactly as generic-function
            // monomorphization names `Box__Int`. The impl is then a
            // plain concrete impl of that instance.
            let args : Array[Ty] = []
            for arg in tys.to_array() {
              args.push(extract_type(arg, [], ctx))
            }
            (TyNamed(instance_key(head, args)), false)
          } else {
            let args : Array[Ty] = []
            for arg in tys.to_array() {
              args.push(extract_type(arg, impl_type_params, ctx))
            }
            (TyNamedArgs(head, args), false)
          }
        }
        @syntax.Tuple(_) | @syntax.Option(_) =>
          // Non-named impl targets: a tuple self type (`(T0, T1)`)
          // extracts to `TyTuple` and an `X?` self type extracts
          // through the `T?` sugar to `TyNamedArgs("Option", ...)`,
          // both by the ordinary `extract_type` path. They are not
          // builtin/prim receivers; typecheck keys them by their
          // encoded self type.
          (extract_type(ty, impl_type_params, ctx), false)
        _ =>
          raise error_at(
            loc, "impl type must be a named struct/enum type in the subset",
          )
      }
    None =>
      // A blanket impl (`impl Trait with fn m(self) { ... }`): the
      // self type is the `Self` placeholder, instantiated per
      // concrete receiver by typecheck.
      (TyNamed("Self"), false)
  }
  let is_blanket = match self_ty {
    TyNamed(name) => name == "Self"
    _ => false
  }
  // The self type's arguments may only mention impl-level
  // quantifier parameters (validated against the base declaration
  // by typecheck); a bare `TyVar` argument is the common case
  // (`Box[T]`), and nested spellings (`Box[Array[T]]`) flow through
  // `extract_type` the same way.
  match self_ty {
    TyNamedArgs(_, args) =>
      for arg in args {
        match arg {
          TyVar(name) if !impl_type_params.contains(name) =>
            raise error_at(
              loc,
              "impl type argument mentions undeclared type parameter '\{name}'",
            )
          _ => ()
        }
      }
    TyTuple(elems) =>
      for elem in elems {
        match elem {
          TyVar(name) if !impl_type_params.contains(name) =>
            raise error_at(
              loc,
              "impl type argument mentions undeclared type parameter '\{name}'",
            )
          _ => ()
        }
      }
    _ => ()
  }
  // The first parameter is `self`; it may be unannotated (the parser
  // reports no type) or annotated with the impl type. A zero
  // parameter impl method (core's `Default::default()`) has no
  // `self` parameter at all; the synthetic `self` binding the
  // body sees is the receiver, bound below under the name
  // `self`. The remaining parameters go through the usual
  // annotated extraction.
  let param_list = params.to_array()
  // A first parameter whose binder name is `self` or starts with
  // `self_`/`self-` style prefixes (`_self`, `self2`) or is a
  // discard (`_`, including the parser's `DiscardPositional` form)
  // is treated as a receiver here: its annotation, when present,
  // is validated against the impl type below exactly as before,
  // so `_ : Int` on a `Unit` impl still fails loudly. Any other
  // first binder name keeps every parameter in `params` (including
  // the first): it may be a receiver spelled with a data name
  // (`fn not_equal(x, y)` for `fn not_equal(Self, Self)`) or a
  // data parameter of a no-self associated function
  // (`FromJson::from_json(json, path)`). The trait declaration
  // is authoritative: typecheck re-types the kept receiver entry
  // and synthesizes no receiver for no-self methods.
  let has_self = if param_list.length() == 0 {
    false
  } else {
    match param_list[0] {
      @syntax.Positional(binder~, ..) =>
        binder.name == "self" ||
        binder.name.starts_with("self_") ||
        binder.name.starts_with("_self") ||
        binder.name == "_"
      @syntax.DiscardPositional(..) => true
      _ => false
    }
  }
  let self_binder_name : String = if param_list.length() == 0 || !has_self {
    "self"
  } else {
    match param_list[0] {
      @syntax.Positional(binder~, ty~) => {
        // A discarded `_` receiver (`fn equal(_ : Unit, _ : Unit)`,
        // `fn compare(_, _)`): the receiver is still the first
        // parameter and is bound under the synthetic `self` name;
        // its annotation (if any) is validated as usual, and an
        // unannotated `_` receiver fills from the trait's first
        // parameter like the other unannotated rest parameters.
        let self_binder_name = if binder.name == "_" {
          "__discard_self"
        } else {
          binder.name
        }
        match ty {
          None => ()
          Some(ty) =>
            match ty {
              @syntax.Name(constr_id~, tys~, ..) => {
                let name = match constr_id.id {
                  Ident(name~) =>
                    if is_builtin_self_head(name) {
                      name
                    } else {
                      decl_type_prefix(ctx) + name
                    }
                  Dot(pkg~, id~) => {
                    let resolved = resolve_qualified_name(ctx, pkg, id, constr_id.loc)
                    // A builtin scalar spelled through an import
                    // alias (`@int16.Int16`) denotes the builtin
                    // scalar: compare through the bare head.
                    if resolved.contains("__") && is_builtin_self_head(last_segment(resolved)) {
                      last_segment(resolved)
                    } else {
                      resolved
                    }
                  }
                  _ =>
                    raise error_at(
                      binder.loc,
                      "impl method '\{method_name.name}' self annotation must name the impl type",
                    )
                }
                // A concrete self type must be spelled bare; a
                // generic self type must be spelled with the same
                // arguments. Builtin self types compare through
                // `extract_type` against the `Ty` the `for` clause
                // resolved to (a `Self` annotation stands for the
                // impl type itself).
                let expected = match (self_ty, name) {
                  (_, "Self") => self_ty
                  (TyNamed(self_name), _) => TyNamed(self_name)
                  (TyNamedArgs(self_name, _), _) => {
                    let args : Array[Ty] = []
                    for arg in tys.to_array() {
                      args.push(extract_type(arg, impl_type_params, ctx))
                    }
                    TyNamedArgs(self_name, args)
                  }
                  (_, _) => {
                    // Builtin self types (including a generic
                    // container self type `Array[T]`): extract with
                    // the impl-level quantifiers so a `TyVar` argument
                    // resolves against the impl type parameters.
                    let args : Array[Ty] = []
                    for arg in tys.to_array() {
                      args.push(extract_type(arg, impl_type_params, ctx))
                    }
                    receiver_ty_args(name, args, "")
                  }
                }
                if !ty_eq(self_ty, expected) {
                  raise error_at(
                    binder.loc,
                    "impl method '\{method_name.name}' self annotation must name the impl type, got '\{ty_name(expected)}'",
                  )
                }
              }
              _ => {
                // Non-named self annotations (a tuple annotation
                // `self : (T0, T1)` or an `X?` annotation) extract
                // through the ordinary `extract_type` path and must
                // equal the impl type exactly.
                let expected = extract_type(ty, impl_type_params, ctx)
                if !ty_eq(self_ty, expected) {
                  raise error_at(
                    binder.loc,
                    "impl method '\{method_name.name}' self annotation must name the impl type, got '\{ty_name(expected)}'",
                  )
                }
              }
            }
        }
        self_binder_name
      }
      // A discarded `_` receiver arrives as `DiscardPositional`
      // (the parser's discard form, as in trait declarations):
      // the receiver is the first parameter, bound under the
      // synthetic `__discard_self` name, and its annotation (if
      // any) is validated against the impl type like a named
      // receiver's.
      @syntax.DiscardPositional(loc~, ty~) => {
        let _ = loc
        match ty {
          None => ()
          Some(ty) => {
            let expected = extract_type(ty, impl_type_params, ctx)
            if !ty_eq(self_ty, expected) {
              raise error_at(
                loc,
                "impl method '\{method_name.name}' self annotation must name the impl type, got '\{ty_name(expected)}'",
              )
            }
          }
        }
        "__discard_self"
      }
      _ =>
        raise error_at(
          loc,
          "impl method '\{method_name.name}' must take 'self' as its first parameter",
        )
    }
  }
  let rest_list : Array[@syntax.Parameter] = []
  let mut i = if param_list.length() == 0 || !has_self { 0 } else { 1 }
  while i < param_list.length() {
    rest_list.push(param_list[i])
    i = i + 1
  }
  let rest_params = @list.List::from_array(rest_list)
  // Rest parameters and the return type may mention both the
  // impl-level and the method-level quantifiers (an impl method
  // body is checked per concrete self-type instance).
  let all_type_params = impl_type_params + method_type_params
  // Trait-declared labelled / optional parameters (`BinaryReader::
  // read_until`'s `include_delimiter?`, `BinaryReaderImpl::
  // raw_read_impl`'s `offset~`/`max_len~`) must extract: impl
  // conformance matches by position and the trait declaration
  // already records the types. Call sites supply or omit them
  // through the impl's own parameter list.
  let rest = extract_params(
    rest_params,
    all_type_params,
    "impl method '\{method_name.name}'",
    ctx,
    true,
  )
  let ret = match ret_ty {
    Some(ty) => extract_type(ty, all_type_params, ctx)
    None => TyUnit
  }
  // A `Self` return type substitutes the impl type. When the impl
  // method omits the return type the trait declaration's type is
  // inherited by typecheck (see `check_impl`); `TyUnit` is the
  // placeholder used until then.
  let ret = match ret {
    TyNamed(name) if name == "Self" => self_ty
    _ => ret
  }
  let body_expr = match body {
    DeclBody(expr~) => {
      if has_self {
        ctx.bound_names.push(self_binder_name)
      }
      for (param_name, _) in rest {
        ctx.bound_names.push(param_name)
      }
      let body_expr = extract_expr(expr, ctx)
      let mut i = 0
      while i < (if has_self { 1 } else { 0 }) + rest.length() {
        let _ = ctx.bound_names.pop()
        i = i + 1
      }
      body_expr
    }
    DeclStubs(_) =>
      raise error_at(
        loc, "external/embedded impl method stubs are not supported in the subset",
      )
    DeclNone =>
      raise error_at(
        loc,
        "impl method '\{method_name.name}' without a body is not supported in the subset",
      )
  }
  // Core infers `mut self` from writes through the receiver
  // (`self.val += str` in `StringBuilder`'s `Logger` impls): the
  // body extraction above bound the receiver under
  // `self_binder_name`, so scan the extracted body for a write
  // through that name and mark the receiver mutable for typecheck.
  let self_mutable = expr_writes_self(body_expr, self_binder_name)
  {
    trait_name,
    self_ty,
    method: method_name.name,
    type_params: method_type_params,
    constraints: method_constraints,
    impl_type_params,
    impl_constraints,
    params: rest,
    ret,
    body: body_expr,
    is_prim: false,
    is_builtin,
    self_binder_name,
    // A body impl always binds the receiver: a zero-parameter
    // `Default` body impl binds the synthetic `self` the body
    // may refer to. Only the inline-primitive path marks a
    // zero-parameter impl as receiver-less.
    has_self_param: true,
    has_self,
    self_mutable,
    is_blanket,
    is_fact_only: false,
  }
}

///|
/// Whether `expr` writes through the variable `name`: a field
/// assignment, an index assignment, or a plain assignment whose
/// receiver is exactly `name`. Nested closures are scanned too
/// (a captured receiver write still needs the mutable binding),
/// but `let`/`let mut`/`for` bindings that shadow `name` stop the
/// scan of their bodies. Used to infer a `mut self` receiver for
/// body impls (see `extract_impl`).
fn expr_writes_self(expr : SubExpr, name : String) -> Bool {
  match expr {
    SAssign(v, _, _) => v == name
    SFieldSet(recv, _, _, _) =>
      match recv {
        SVar(v) => v == name
        _ => false
      }
    SIndexSet(recv, _, _, _) =>
      match recv {
        SVar(v) => v == name
        _ => false
      }
    SSeq(exprs, last) =>
      exprs.iter().any(fn(e) { expr_writes_self(e, name) }) ||
      expr_writes_self(last, name)
    SLet(_, _, rhs, body) =>
      expr_writes_self(rhs, name) || expr_writes_self(body, name)
    SLetMut(_, _, rhs, body) =>
      expr_writes_self(rhs, name) || expr_writes_self(body, name)
    SClosure(_, _, _, body) => expr_writes_self(body, name)
    _ => false
  }
}

///|
/// Evaluate a `#cfg` predicate expression against the current
/// compile target. The predicate grammar mirrors official `moon`:
/// `target="..."` atoms (including `target="wasm-gc"`),
/// `platform="..."` atoms (see `eval_cfg_platform`), `debug`,
/// boolean literals, and the combinators `not(...)` / `any(...)` /
/// `all(...)` (plus the `and`/`or` spellings). `debug` holds for
/// the native target only in this frontend, which builds debug
/// native binaries by default; wasm/js builds are release.
/// Anything else — an unknown combinator, a bare ident other than
/// `debug`, a non-string `target=`/`platform=` payload — is an
/// explicit error, never a silent default.
fn eval_cfg_predicate(
  expr : @attribute.Expr,
  target : String,
  loc : @basic.Location,
) -> Bool raise FrontendError {
  match expr {
    @attribute.Ident(id) =>
      match id.name {
        "debug" => target == "native"
        _ =>
          raise error_at(
            loc,
            "unsupported #cfg predicate '\{id.name}' in the subset",
          )
      }
    @attribute.Bool(value) => value
    @attribute.Apply(id, props) =>
      match id.name {
        "not" => !eval_cfg_args(props, target, loc, "not", 1)
        "any" => eval_cfg_args(props, target, loc, "any", 0)
        "or" => eval_cfg_args(props, target, loc, "or", 0)
        "all" => eval_cfg_args(props, target, loc, "all", 0)
        "and" => eval_cfg_args(props, target, loc, "and", 0)
        "target" => eval_cfg_target_apply(props, target, loc)
        "platform" => eval_cfg_platform_apply(props, target, loc)
        _ =>
          raise error_at(
            loc,
            "unsupported #cfg predicate '\{id.name}' in the subset",
          )
      }
    @attribute.String(_) | @attribute.Array(_) =>
      raise error_at(loc, "unsupported #cfg predicate expression in the subset")
  }
}

///|
/// Evaluate one `#cfg` operand. Positional operands are predicate
/// expressions; the `target="..."` atom arrives as a `Labeled`
/// property (`#cfg(target="js")` parses to a single labelled
/// prop, not an `Apply`), so labelled operands are evaluated as
/// atoms directly. Any other labelled operand is an explicit
/// error.
fn eval_cfg_operand(
  prop : @attribute.Prop,
  target : String,
  loc : @basic.Location,
) -> Bool raise FrontendError {
  match prop {
    @attribute.Expr(e) => eval_cfg_predicate(e, target, loc)
    @attribute.Labeled(name, inner) =>
      if name == "target" {
        match inner {
          @attribute.String(value) => value == target
          _ =>
            raise error_at(
              loc, "#cfg 'target' takes exactly one string operand in the subset",
            )
        }
      } else if name == "platform" {
        match inner {
          @attribute.String(value) => cfg_platform_is(value, target)
          _ =>
            raise error_at(
              loc, "#cfg 'platform' takes exactly one string operand in the subset",
            )
        }
      } else {
        raise error_at(
          loc,
          "unsupported #cfg predicate '\{name}' in the subset",
        )
      }
  }
}

///|
/// Evaluate the operand list of a `#cfg` combinator. `not` takes
/// exactly one operand. `any`/`or` short-circuit on the first true
/// operand, `all`/`and` on the first false one, matching official
/// `moon`.
fn eval_cfg_args(
  props : @list.List[@attribute.Prop],
  target : String,
  loc : @basic.Location,
  combinator : String,
  arity : Int32,
) -> Bool raise FrontendError {
  let props_arr = props.to_array()
  if arity > 0 && props_arr.length() != arity {
    raise error_at(
      loc,
      "#cfg '\{combinator}' takes exactly \{arity} operand in the subset",
    )
  }
  if combinator == "any" || combinator == "or" {
    for prop in props_arr {
      if eval_cfg_operand(prop, target, loc) {
        return true
      }
    }
    false
  } else if combinator == "all" || combinator == "and" {
    for prop in props_arr {
      if !eval_cfg_operand(prop, target, loc) {
        return false
      }
    }
    true
  } else {
    match props_arr.get(0) {
      Some(prop) => eval_cfg_operand(prop, target, loc)
      None =>
        raise error_at(
          loc,
          "#cfg '\{combinator}' takes one positional operand in the subset",
        )
    }
  }
}

///|
/// Evaluate a `target(...)` application form (the usual
/// `target="..."` spelling arrives as a `Labeled` operand handled
/// by `eval_cfg_operand`): exactly one labelled `target` property
/// carrying a string literal, compared against the current compile
/// target.
fn eval_cfg_target_apply(
  props : @list.List[@attribute.Prop],
  target : String,
  loc : @basic.Location,
) -> Bool raise FrontendError {
  let props_arr = props.to_array()
  if props_arr.length() != 1 {
    raise error_at(
      loc, "#cfg 'target' takes exactly one string operand in the subset",
    )
  }
  match props_arr[0] {
    @attribute.Labeled(name, @attribute.String(value)) if name == "target" =>
      value == target
    _ =>
      raise error_at(
        loc, "#cfg 'target' takes exactly one string operand in the subset",
      )
  }
}

///|
/// Whether the current compile `target` is the host platform
/// named by `value` (`"windows"` / `"linux"` / `"macos"` /
/// `"wasm"` / `"js"`). The subset builds host binaries for the
/// native target only, on the Linux host this toolchain runs
/// on; `native` declarations gated on `platform="windows"` or
/// `platform="macos"` are excluded, and `not(platform="windows")`
/// holds. Non-native targets name their own platform, and any
/// other value never matches.
fn cfg_platform_is(value : String, target : String) -> Bool {
  match target {
    "native" => value == "linux"
    "wasm" | "wasm-gc" => value == "wasm"
    "js" => value == "js"
    _ => false
  }
}

///|
/// Evaluate a `platform(...)` application form (the usual
/// `platform="..."` spelling arrives as a `Labeled` operand
/// handled by `eval_cfg_operand`): exactly one labelled
/// `platform` property carrying a string literal.
fn eval_cfg_platform_apply(
  props : @list.List[@attribute.Prop],
  target : String,
  loc : @basic.Location,
) -> Bool raise FrontendError {
  let props_arr = props.to_array()
  if props_arr.length() != 1 {
    raise error_at(
      loc, "#cfg 'platform' takes exactly one string operand in the subset",
    )
  }
  match props_arr[0] {
    @attribute.Labeled(name, @attribute.String(value)) if name == "platform" =>
      cfg_platform_is(value, target)
    _ =>
      raise error_at(
        loc, "#cfg 'platform' takes exactly one string operand in the subset",
      )
  }
}

///|
/// Whether the host platform this frontend compiles for matches
/// the `platform="..."` atom. Only the `windows` distinction is
/// observable in core (every `#cfg(platform=...)` in core names
/// `"windows"`); the host is windows when the `MOON_CC` compiler
/// names a Windows toolchain (`x86_64-pc-windows`, `mingw`,
/// `windows`), and the non-windows platforms are one bucket here
/// because no core predicate separates them. An unrecognized
/// platform name is an explicit error, never a silent default.
fn eval_cfg_platform(
  value : String,
  loc : @basic.Location,
) -> Bool raise FrontendError {
  match value {
    "windows" => host_is_windows()
    "linux"
    | "darwin"
    | "macos"
    | "freebsd"
    | "netbsd"
    | "openbsd"
    | "android" => !host_is_windows()
    _ =>
      raise error_at(loc, "unsupported #cfg platform '\{value}' in the subset")
  }
}

///|
/// Whether the host platform selected by `MOON_CC` (the same
/// environment the shim's `detect_arch` reads) is Windows.
fn host_is_windows() -> Bool {
  match @env.get_env_var("MOON_CC") {
    Some(cc) =>
      cc.contains("windows") ||
      cc.contains("mingw") ||
      cc.contains("win32") ||
      cc.contains("win64")
    None => false
  }
}

///|
/// The predicate of the first `#cfg` attribute on a declaration
/// list, as a boolean for `target`. Declarations carry at most one
/// `#cfg` in practice; the first one decides. A `#cfg` whose
/// payload cannot be parsed (or is a bare `#cfg`) is an explicit
/// error, never a silent accept.
fn cfg_accepted(
  attrs : @list.List[@attribute.Attribute],
  target : String,
) -> Bool raise FrontendError {
  for attr in attrs.to_array() {
    // An unparseable `#cfg(...)` payload (e.g. the infix `and`/`or`
    // spellings, which the attribute grammar lexes as operators)
    // has no `parsed` form and `attr.name()` is `None`; detect it
    // from the raw text so it errors as a `#cfg` problem, not as a
    // generic unsupported attribute.
    if attr.name() == Some("cfg") ||
      attr.raw == "#cfg" ||
      attr.raw.starts_with("#cfg(") {
      match attr.parsed {
        Some(@attribute.Apply(_, props)) =>
          return eval_cfg_args(props, target, attr.loc, "cfg", 1)
        _ =>
          raise error_at(
            attr.loc,
            "#cfg attribute must carry a predicate in the subset",
          )
      }
    }
  }
  true
}

///|
/// Whether a `#cfg(...)` predicate written as raw text (the
/// `moon.pkg` spelling of a guarded import block, e.g.
/// `#cfg(any(target="native", target="wasm"))`) holds for
/// `target`. The raw text is parsed as a declaration attribute
/// through the same attribute parser the declaration path uses,
/// then evaluated by `cfg_accepted`; an unparseable or unknown
/// predicate raises, never silently accepts. The moonc shim
/// uses this to select `moon.pkg` import blocks per target
/// exactly as declarations are gated.
pub fn cfg_predicate_holds(raw : String, target : String) -> Bool raise FrontendError {
  let (impls, reports) = @parser.parse_string(
    raw + "\npub fn __cfg_probe() { }",
  )
  if reports.length() > 0 {
    raise FrontendError(format_parse_report(reports[0]))
  }
  for impl_ in impls.to_array() {
    match impl_ {
      @syntax.TopFuncDef(fun_decl~, ..) =>
        return cfg_accepted(fun_decl.attrs, target)
      _ => ()
    }
  }
  raise FrontendError("no declaration found to evaluate '\{raw}'")
}

///|
/// Validate the non-`#cfg` attributes of a declaration that
/// survived `#cfg` evaluation (the caller checks `cfg_accepted`
/// first and skips excluded declarations). Attributes are no
/// longer rejected wholesale: compile-neutral attributes
/// (`#doc`, `#deprecated`, `#internal`, `#inline`, `#warnings`,
/// `#coverage.skip`, `#label_migration`, `#locals`, `#borrow`,
/// `#owned`, `#unsafe`, `#callsite`, `#alias`, `#builtin`,
/// `#valtype`, `#unsafe_cycle_free`, `#must_implement_one`) are
/// accepted and ignored — they carry documentation, deprecation,
/// inlining hints, ownership or platform metadata with no effect
/// on the emitted code. An attribute name outside that set is an
/// explicit unsupported error naming the attribute, so a new
/// official attribute is never silently dropped. `#cfg` and
/// `#intrinsic` are handled by their own paths and pass here.
fn check_attrs_accepted(
  attrs : @list.List[@attribute.Attribute],
  what : String,
  loc : @basic.Location,
) -> Unit raise FrontendError {
  let _ = loc
  for attr in attrs.to_array() {
    match attr_full_name(attr) {
      Some(name) if name == "cfg" || name == "intrinsic" => ()
      Some(name) =>
        if !accepted_attr_names().contains(name) {
          raise error_at(
            attr.loc,
            "unsupported attribute '\{name}' on \{what} in the subset",
          )
        }
      None =>
        raise error_at(
          attr.loc,
          "unsupported attribute on \{what} in the subset",
        )
    }
  }
}

///|
/// Whether any attribute in `attrs` has the given full name (see
/// `attr_full_name`). `#derive(...)` arrives in `attrs`, not in
/// the parser's `deriving` field, so struct/enum extraction checks
/// both.
fn has_attr_named(
  attrs : @list.List[@attribute.Attribute],
  name : String,
) -> Bool {
  for attr in attrs.to_array() {
    if attr_full_name(attr) == Some(name) {
      return true
    }
  }
  false
}

///|
/// Trait names named by a type declaration's `#derive(...)`,
/// resolved to internal spellings (`Eq` stays `Eq`, `@debug.Debug`
/// becomes the import-aliased `debug__Debug` through
/// `resolve_type_name`). The parser fills `decl.deriving` for the
/// structured form; when it is empty, fall back to a `#derive`
/// attribute in `attrs` (its `Apply` props are `Ident` trait
/// spellings). Duplicates are dropped, order preserved.
fn deriving_traits(
  decl : @syntax.TypeDecl,
  ctx : ExtractCtx,
) -> Array[String] raise FrontendError {
  let out : Array[String] = []
  let push = fn(name : String) {
    if !out.contains(name) {
      out.push(name)
    }
  }
  for directive in decl.deriving.to_array() {
    push(resolve_type_name(directive.type_name.name, ctx, directive.loc))
  }
  if decl.deriving.length() == 0 {
    for attr in decl.attrs.to_array() {
      match attr.parsed {
        Some(@attribute.Apply(id, props)) if id.name == "derive" =>
          for prop in props.to_array() {
            match prop {
              @attribute.Expr(@attribute.Ident(tid)) =>
                // A qualified spelling (`@debug.Debug`) resolves
                // through the import context like a type name.
                push(
                  match tid.qual {
                    Some(qual) =>
                      resolve_type_name(
                        @syntax.LongIdent::Dot(pkg=qual, id=tid.name),
                        ctx,
                        attr.loc,
                      )
                    None => tid.name
                  },
                )
              _ => ()
            }
          }
        _ => ()
      }
    }
  }
  out
}

///|
/// Full (possibly qualified) name of an attribute: `coverage.skip`
/// for `#coverage.skip`, `valtype` for `#builtin.valtype` (whose
/// last segment is `valtype`). `attr.name()` drops the qualifier,
/// which would conflate `#coverage.skip` with a bare `#skip`. When
/// the parser cannot build a `parsed` form (e.g. `#label_migration`
/// with a bare-identifier `alias=size_hint` payload, which the
/// attribute grammar lexes as an operator), fall back to the first
/// dotted segment of `attr.raw` so the name still resolves against
/// the accepted set instead of hitting the generic rejection.
fn attr_full_name(attr : @attribute.Attribute) -> String? {
  match attr.parsed {
    Some(@attribute.Ident(id)) | Some(@attribute.Apply(id, _)) =>
      match id.qual {
        Some(qual) => Some(qual + "." + id.name)
        None => Some(id.name)
      }
    _ => attr_name_from_raw(attr.raw)
  }
}

///|
/// The first unlabelled string payload of an attribute named
/// `name` (e.g. `#alias(T)` -> `Some("T")`), `None` when the
/// attribute is absent, bare, or carries no string payload.
fn attr_first_string_arg(
  attrs : @list.List[@attribute.Attribute],
  name : String,
) -> String? {
  for attr in attrs.to_array() {
    match attr.parsed {
      Some(@attribute.Apply(id, props)) if id.name == name =>
        for prop in props.to_array() {
          match prop {
            @attribute.Expr(@attribute.String(value)) => return Some(value)
            _ => ()
          }
        }
      _ => ()
    }
  }
  None
}

///|
/// The attribute name from its raw spelling (`#label_migration(...)`
/// -> `label_migration`, `#coverage.skip` -> `coverage.skip`), used
/// when the parser left `parsed` unset. `None` for an empty or
/// malformed raw string.
fn attr_name_from_raw(raw : String) -> String? {
  let mut end = 1
  while end < raw.length() {
    match raw.get(end) {
      Some(40) | Some(10) | Some(32) | Some(9) => break
      _ => end = end + 1
    }
  }
  if end <= 1 {
    None
  } else {
    Some(raw.substring(start=1, end~))
  }
}

///|
/// Attribute names the subset accepts and ignores (see
/// `check_attrs_accepted`). Kept as one table so the accepted set
/// is auditable at a glance.
fn accepted_attr_names() -> Array[String] {
  [
    "doc", "deprecated", "internal", "inline", "warnings", "coverage.skip", "label_migration",
    "locals", "borrow", "owned", "unsafe", "callsite", "alias", "builtin", "builtin.valtype",
    "valtype", "unsafe_cycle_free", "must_implement_one", "as_free_fn",
    // `#non_exhaustive` marks an enum open to future variants:
    // matches carry an open `Variant(..)` catch-all (extracted as
    // `SPWild`), so exhaustiveness is waived there rather than by
    // the attribute itself. `#visibility` only restates API
    // visibility policy. `#derive` is recorded on the declaration
    // (see `deriving_traits`) and synthesized where the subset
    // supports it.
    "non_exhaustive", "visibility", "derive", "external",
  ]
}

///|
/// One type alias (`type Alias[T, ...] = Target`): the declared
/// parameter names and the target type with those names as `TyVar`s
/// (extracted once at registration, with the parameters in scope).
/// `extract_type` expands a use by substituting the use-site
/// arguments into the target template.
priv struct SubTypeAlias {
  params : Array[String]
  target : Ty
}

///|
/// Collect the distinct `TyVar` names occurring in `ty`, in
/// first-occurrence order. Used to reject alias targets that
/// mention a type parameter the alias did not declare.
fn collect_tyvars(ty : Ty, out : Array[String]) -> Unit {
  match ty {
    TyVar(name) => if !out.contains(name) { out.push(name) }
    TyArray(elem)
    | TyFixedArray(elem)
    | TyArrayView(elem)
    | TyMutArrayView(elem)
    | TyReadOnlyArray(elem)
    | TyUninitializedArray(elem)
    | TyIter(elem)
    | TySet(elem) => collect_tyvars(elem, out)
    TyMap(key, value) => {
      collect_tyvars(key, out)
      collect_tyvars(value, out)
    }
    TyNamedArgs(_, args) | TyTuple(args) =>
      for arg in args {
        collect_tyvars(arg, out)
      }
    TyFn(params, ret, err_ty) => {
      for param in params {
        collect_tyvars(param, out)
      }
      collect_tyvars(ret, out)
    }
    _ => ()
  }
}

///|
/// Reject a type-alias target that mentions an undeclared type
/// parameter. A declared parameter extracts as `TyVar`; any other
/// bare name extracts as a `TyNamed` / `TyNamedArgs` / `TyStruct`
/// / `TyEnum` head, which in an alias target means the author
/// wrote a name the alias did not bind (there is no named-type
/// declaration mechanism for aliases to refer to). Builtin and
/// container heads (`TyArray`, `TyTuple`, ...) are fine; the
/// recursion descends into every sub-type.
fn check_alias_target(
  ty : Ty,
  params : Array[String],
  bad : Ref[String?],
) -> Unit {
  if bad.val is Some(_) {
    return
  }
  match ty {
    TyVar(name) => if !params.contains(name) { bad.val = Some(name) }
    // A declared parameter extracts as `TyVar`, so any `TyNamed` /
    // `TyStruct` / `TyEnum` head here is an undeclared name.
    TyNamed(name) | TyStruct(name) | TyEnum(name) =>
      if !params.contains(name) {
        bad.val = Some(name)
      }
    // `TyNamedArgs` heads are the builtin generic enums (`Option`,
    // `Result`): allow those; any other head is an undeclared name.
    TyNamedArgs(name, args) => {
      if !is_builtin_type_name(name) && !params.contains(name) {
        bad.val = Some(name)
      }
      for arg in args {
        check_alias_target(arg, params, bad)
      }
    }
    TyArray(elem)
    | TyFixedArray(elem)
    | TyArrayView(elem)
    | TyMutArrayView(elem)
    | TyReadOnlyArray(elem)
    | TyUninitializedArray(elem)
    | TyIter(elem)
    | TySet(elem) => check_alias_target(elem, params, bad)
    TyMap(key, value) => {
      check_alias_target(key, params, bad)
      check_alias_target(value, params, bad)
    }
    TyTuple(elems) =>
      for elem in elems {
        check_alias_target(elem, params, bad)
      }
    TyFn(params_, ret, err_ty) => {
      for param in params_ {
        check_alias_target(param, params, bad)
      }
      check_alias_target(ret, params, bad)
    }
    _ => ()
  }
}

///|
/// Register one `Alias` type declaration in `ctx.type_aliases`,
/// extracting its target once with the declared parameters in
/// scope. A target that mentions a parameter the alias did not
/// declare, a duplicate parameter, or an alias whose name is a
/// builtin type or already registered is rejected. The extracted
/// target is stored as a template: uses substitute their
/// arguments into it (see `extract_type`).
fn register_type_alias(
  decl : @syntax.TypeDecl,
  target_ty : @syntax.Type,
  ctx : ExtractCtx,
) -> Unit raise FrontendError {
  let params : Array[String] = []
  for binder in decl.params.to_array() {
    let binder_name = match binder.name {
      Some(name) => name
      None =>
        raise error_at(
          binder.loc,
          "unnamed type parameter in alias '\{decl.tycon}'",
        )
    }
    if params.contains(binder_name) {
      raise error_at(
        binder.loc,
        "duplicate type parameter '\{binder_name}' in alias '\{decl.tycon}'",
      )
    }
    params.push(binder_name)
  }
  if decl.is_declare {
    raise error_at(
      decl.loc,
      "declared alias '\{decl.tycon}' has no body in the subset",
    )
  }
  // `#derive(...)` on an alias derives the traits of the aliased
  // type, which the subset treats as transparent: accepted and
  // ignored (no declaration of its own is synthesized).
  check_attrs_accepted(decl.attrs, "alias '\{decl.tycon}'", decl.loc)
  if is_builtin_abstract_type(decl.tycon) || is_builtin_type_name(decl.tycon) {
    raise error_at(
      decl.loc,
      "type alias '\{decl.tycon}' conflicts with a builtin type name in the subset",
    )
  }
  if ctx.type_aliases.contains(decl.tycon) {
    raise error_at(
      decl.loc,
      "duplicate type alias '\{decl.tycon}' in the subset",
    )
  }
  let target = extract_type(target_ty, params, ctx)
  // The template must be built only from the declared parameters
  // and builtin/container types: a bare name in the target that
  // is not a declared parameter extracts as a `TyNamed` (or a
  // `TyNamedArgs`/`TyStruct`/`TyEnum` head) and would otherwise
  // silently leak an undeclared type into every use. Recurse so
  // nested undeclared names are caught too.
  let bad : Ref[String?] = Ref(None)
  check_alias_target(target, params, bad)
  match bad.val {
    Some(name) =>
      raise error_at(
        decl.loc,
        "type alias '\{decl.tycon}' mentions undeclared type parameter '\{name}' in the subset",
      )
    None => ()
  }
  ctx.type_aliases.set(decl.tycon, { params, target, })
}

///|
/// Whether `name` is any of the builtin type names `extract_type`
/// resolves through its dedicated arms (including the generic
/// containers and the `TyNamedArgs` builtins `Option` / `Result` /
/// `HashMap` / `HashSet` / `Iter`). Aliases must not shadow these:
/// the builtin arms take precedence in `extract_type`, so a
/// shadowed alias would be silently dead. Mirrors the arm list of
/// `extract_type`'s `Name` match.
fn is_builtin_type_name(name : String) -> Bool {
  match name {
    "Int"
    | "Int32"
    | "Bool"
    | "Unit"
    | "Int64"
    | "UInt"
    | "UInt32"
    | "UInt64"
    | "Int16"
    | "UInt16"
    | "Byte"
    | "Char"
    | "Float"
    | "Double"
    | "Array"
    | "FixedArray"
    | "ArrayView"
    | "MutArrayView"
    | "ReadOnlyArray"
    | "UninitializedArray"
    | "HashMap"
    | "HashSet"
    | "Iter"
    | "Iter2"
    | "String"
    | "Error"
    | "SourceLoc"
    | "Result"
    | "Bytes"
    | "BytesView"
    | "StringView"
    | "V128"
    | "Option"
    | "FuncRef" => true
    _ => false
  }
}

///|
/// Whether `name` is a builtin type whose representation is a
/// dedicated `Ty` variant (or a `TyNamedArgs` instantiation
/// synthesized by typecheck): the bare `type X` /
/// `#builtin.valtype type X[T]` spelling of such a type in core
/// (see `builtin_types.mbt`, `arrayview.mbt`, `mutarrayview.mbt`)
/// carries no layout, so the declaration is accepted and ignored
/// — names are resolved through the `extract_type` builtin arms,
/// not through a declaration. `FuncRef[T]` is accepted at the
/// declaration level only: it has no `Ty` representation, so
/// `extract_type` rejects *uses* of it (see the `FuncRef` arm
/// there), but the declaration itself is harmless to skip, the
/// same as the other builtin spellings.
fn is_builtin_abstract_type(name : String) -> Bool {
  match name {
    "Unit"
    | "Bool"
    | "Byte"
    | "Char"
    | "Int"
    | "Int64"
    | "UInt"
    | "UInt16"
    | "UInt64"
    | "Int16"
    | "Float"
    | "Double"
    | "String"
    | "V128"
    | "Bytes"
    | "StringView"
    | "BytesView"
    | "FixedArray"
    | "ReadOnlyArray"
    | "ArrayView"
    | "MutArrayView"
    | "Error"
    | "SourceLoc"
    | "FuncRef" => true
    _ => false
  }
}

///|
/// Whether `decl` is a `#external` abstract type (core
/// `c_buffer.Buffer`): a bare `type Name` spelling carrying the
/// `#external` attribute, with no type parameters. Such types
/// are opaque foreign handles; the declaration is accepted and
/// ignored and uses degrade to `TyExternal`.
fn is_external_decl(decl : @syntax.TypeDecl) -> Bool {
  if decl.is_declare || decl.params.length() != 0 {
    return false
  }
  if !has_attr_named(decl.attrs, "external") {
    return false
  }
  match decl.components {
    @syntax.Abstract => true
    _ => false
  }
}

///|
/// Collect the bare (unqualified, argument-free) type names
/// appearing in a syntax `Type` into `out` — the opaque-abstract
/// candidates of an `extern "C"` signature (see the pre-pass in
/// `extract_program_with_prefix`). Only `Name` nodes with an
/// `Ident` constructor and no type arguments count: qualified
/// spellings (`@pkg.Type`) and parameterized uses (`Array[T]`)
/// are not bare abstract handles. Function/arrow and tuple types
/// recurse into their components.
fn collect_bare_type_names(
  ty : @syntax.Type,
  out : Array[String],
) -> Unit {
  match ty {
    Name(constr_id~, tys~, ..) =>
      match constr_id.id {
        Ident(name~) =>
          if tys.length() == 0 {
            out.push(name)
          }
        _ => ()
      }
    Tuple(tys~, ..) =>
      for elem in tys.to_array() {
        collect_bare_type_names(elem, out)
      }
    Arrow(args~, res~, ..) => {
      for arg in args.to_array() {
        collect_bare_type_names(arg, out)
      }
      collect_bare_type_names(res, out)
    }
    Option(ty~, ..) => collect_bare_type_names(ty, out)
    _ => ()
  }
}

///|
/// Whether a `TupleStruct` declaration is a `#valtype` by-value
/// tuple struct (core `double_ryu_nonjs.mbt`'s `priv struct
/// Umul128(UInt64, UInt64)` / `Pow5Pair` / `MulShiftAll64Result`):
/// every field is a scalar value type, so the name degrades to the
/// plain `TyTuple` of its fields (see `register_valtype_tuple_struct`
/// and the `ctx.valtype_tuples` lookup in `extract_type`). A
/// non-`#valtype` tuple struct, one with a type parameter, or one
/// with a non-scalar field keeps the rejection. The `priv` spelling
/// is irrelevant: registration is scoped to the extracting package
/// and degrades to a tuple, which carries no visibility of its own.
fn is_valtype_tuple_struct_decl(decl : @syntax.TypeDecl) -> Bool {
  if decl.params.length() != 0 {
    return false
  }
  if !has_attr_named(decl.attrs, "valtype") {
    return false
  }
  match decl.components {
    TupleStruct(fields) => {
      if fields.length() < 2 {
        return false
      }
      let mut all_scalar = true
      for field_ty in fields.iter() {
        if !is_valtype_scalar_field(field_ty) {
          all_scalar = false
          break
        }
      }
      all_scalar
    }
    _ => false
  }
}

///|
/// Whether a `TupleStruct` field type is one of the scalar value
/// types a `#valtype` tuple struct may hold (`UInt64` / `Int32` /
/// `Bool` / ...). Only bare scalar spellings qualify; containers,
/// named types and type parameters keep the declaration rejected.
fn is_valtype_scalar_field(ty : @syntax.Type) -> Bool {
  match ty {
    Name(constr_id~, tys~, ..) =>
      if tys.length() != 0 {
        false
      } else {
        match constr_id.id {
          @syntax.Ident(name~) =>
            match name {
              "Bool"
              | "Byte"
              | "Char"
              | "Int"
              | "Int32"
              | "Int64"
              | "UInt"
              | "UInt32"
              | "UInt64"
              | "Int16"
              | "UInt16"
              | "Float"
              | "Double" => true
              _ => false
            }
          _ => false
        }
      }
    _ => false
  }
}

///|
/// Whether a `TupleStruct` declaration is a builtin spelling whose
/// name `extract_type` already resolves through a dedicated arm:
/// the single-field tuple struct `struct UninitializedArray[T](...)`
/// in core's `uninitialized_array.mbt` names the `TyUninitializedArray`
/// type, so the declaration is accepted and ignored exactly like a
/// builtin `Abstract` spelling. Any other tuple struct has no
/// representation in the subset and keeps the rejection.
fn is_builtin_tuple_struct_decl(decl : @syntax.TypeDecl) -> Bool {
  // `Iter2[X, Y](Iter[(X, Y)])` (core `iterator.mbt`): a single-
  // field tuple struct wrapping an `Iter` of pairs. Like
  // `UninitializedArray` the declaration is accepted and ignored:
  // `extract_type` resolves `Iter2[X, Y]` through its dedicated arm
  // to the degraded `TyIter(TyTuple([X, Y]))`, and the `Iter2::*`
  // method declarations keep the receiver rejection (their bodies
  // read `self.0`, which has no representation on a degraded
  // `ResIter` receiver).
  if decl.tycon != "UninitializedArray" && decl.tycon != "Iter2" {
    return false
  }
  match decl.components {
    TupleStruct(fields) => fields.length() == 1
    _ => false
  }
}

///|
/// Register a `#valtype` by-value tuple struct in
/// `ctx.valtype_tuples`, keyed by its effective internal name, so
/// `extract_type` degrades a use to the plain `TyTuple` of the
/// field types. The declaration itself produces no type. A
/// duplicate registration (the same name declared twice) is
/// rejected; the first-occurrence order is source order.
fn register_valtype_tuple_struct(
  decl : @syntax.TypeDecl,
  ctx : ExtractCtx,
) -> Unit raise FrontendError {
  if decl.is_declare {
    raise error_at(
      decl.loc,
      "declared type '\{decl.tycon}' has no body in the subset",
    )
  }
  check_attrs_accepted(decl.attrs, "type '\{decl.tycon}'", decl.loc)
  let internal = decl_type_prefix(ctx) + decl.tycon
  if ctx.valtype_tuples.contains(internal) {
    raise error_at(decl.loc, "duplicate type definition '\{internal}'")
  }
  let fields : Array[Ty] = []
  match decl.components {
    TupleStruct(field_tys) =>
      for field_ty in field_tys.iter() {
        fields.push(extract_type(field_ty, [], ctx))
      }
    _ =>
      raise error_at(
        decl.loc,
        "only 'struct' and 'enum' type declarations are supported in the subset, got '\{decl.tycon}'",
      )
  }
  ctx.valtype_tuples.set(internal, fields)
}

///|
/// Whether `decl` is exactly the core builtin spelling of the
/// private abstract placeholder `priv type UnsafeMaybeUninit[_]`
/// (core `builtin/intrinsics.mbt`): a `priv` abstract type with a
/// single unnamed (`_`) type parameter and no body. It is only
/// ever used as the element type of the `UninitializedArray`
/// tuple-struct spelling (`struct UninitializedArray[T](...)`),
/// which `is_builtin_tuple_struct_decl` already accepts and
/// ignores, so the declaration itself carries no layout and is
/// accepted and ignored the same way. Any other shape — a
/// different name, visibility, parameter count, or a non-abstract
/// body — keeps the rejection.
fn is_builtin_unsafe_maybe_uninit_decl(decl : @syntax.TypeDecl) -> Bool {
  if decl.tycon != "UnsafeMaybeUninit" || decl.is_declare {
    return false
  }
  match decl.type_vis {
    @syntax.Priv(..) => ()
    _ => return false
  }
  let params = decl.params.to_array()
  if params.length() != 1 || params[0].name is Some(_) {
    return false
  }
  match decl.components {
    @syntax.Abstract => true
    _ => false
  }
}

///|
/// Whether `decl` is exactly the core builtin spelling of the
/// `Failure` suberror (`failure.mbt`):
/// `pub(all) suberror Failure { Failure(String) }`. Typecheck
/// registers that single-variant `String`-payload enum itself
/// (`builtin_failure_decl`), so the declaration is accepted and
/// ignored — extracting it would collide as a duplicate. Any
/// other shape (different visibility, a different constructor
/// name or payload, extra constructors) is not the builtin
/// spelling and keeps the rejection.
fn is_builtin_suberror_decl(decl : @syntax.TypeDecl) -> Bool {
  if decl.tycon != "Failure" || decl.is_declare {
    return false
  }
  match decl.type_vis {
    Pub(..) => ()
    _ => return false
  }
  match decl.components {
    Error(EnumPayload(constrs)) => {
      let variants = constrs.to_array()
      if variants.length() != 1 ||
        variants[0].name.name != "Failure" ||
        variants[0].tag is Some(_) {
        return false
      }
      match variants[0].args {
        Some(args) => {
          let params = args.to_array()
          params.length() == 1 && is_bare_type_name(params[0].ty, "String")
        }
        None => false
      }
    }
    _ => false
  }
}

///|
/// Whether `decl` is a user `suberror` the subset can degrade to
/// the string-channel `raise`: exactly one constructor, named
/// after the type (`Malformed` in `Malformed(StringView)`), with
/// exactly one heap payload argument (`String`, `StringView` or
/// `BytesView`). The declaration extracts as an ordinary
/// single-variant enum (see `extract_enum_decl`); `raise
/// Name(payload)` then lowers to a `String` channel store and
/// catch patterns bind the payload. Any other shape (multiple
/// constructors, a differently-named constructor, zero or
/// multiple arguments, a scalar payload) keeps the rejection.
fn is_user_suberror_decl(decl : @syntax.TypeDecl) -> Bool {
  if decl.is_declare || decl.params.length() != 0 {
    return false
  }
  match decl.components {
    Error(EnumPayload(constrs)) => {
      let variants = constrs.to_array()
      if variants.length() != 1 ||
        variants[0].name.name != decl.tycon ||
        variants[0].tag is Some(_) {
        return false
      }
      match variants[0].args {
        Some(args) => {
          let params = args.to_array()
          (params.length() == 1 && is_bare_type_name(params[0].ty, "String")) ||
          is_bare_type_name(params[0].ty, "StringView") ||
          is_bare_type_name(params[0].ty, "BytesView")
        }
        None => false
      }
    }
    _ => false
  }
}

///|
/// Whether `a` and `b` hold the same strings in the same order.
fn string_array_eq(a : Array[String], b : Array[String]) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut i = 0
  while i < a.length() {
    if a[i] != b[i] {
      return false
    }
    i = i + 1
  }
  true
}

///|
/// The declared type-parameter names of a type declaration, or
/// `None` when a parameter is unnamed.
fn decl_type_param_names(decl : @syntax.TypeDecl) -> Array[String]? {
  let names : Array[String] = []
  for binder in decl.params.to_array() {
    match binder.name {
      Some(name) => names.push(name)
      None => return None
    }
  }
  Some(names)
}

///|
/// Whether `ty` is the bare type name `expected` (a `Type::Name`
/// with no type arguments and no package qualifier).
fn is_bare_type_name(ty : @syntax.Type, expected : String) -> Bool {
  match ty {
    @syntax.Name(constr_id~, tys~, ..) => {
      if tys.length() != 0 {
        return false
      }
      match constr_id.id {
        Ident(name~) => name == expected
        _ => false
      }
    }
    _ => false
  }
}

///|
/// Whether a `Variant` constructor is exactly `name` with the
/// given bare type-argument spellings (no labels, no explicit
/// tag, no package qualifiers).
fn builtin_variant_shape(
  constr : @syntax.ConstrDecl,
  name : String,
  arg_names : Array[String],
) -> Bool {
  if constr.name.name != name || constr.tag is Some(_) {
    return false
  }
  match constr.args {
    None => arg_names.length() == 0
    Some(args) => {
      let params = args.to_array()
      if params.length() != arg_names.length() {
        return false
      }
      let mut i = 0
      while i < params.length() {
        if params[i].label is Some(_) ||
          !is_bare_type_name(params[i].ty, arg_names[i]) {
          return false
        }
        i = i + 1
      }
      true
    }
  }
}

///|
/// Whether `ty` is the generic type name `expected` applied to
/// exactly the given bare type-argument spellings.
fn is_generic_type_name(
  ty : @syntax.Type,
  expected : String,
  arg_names : Array[String],
) -> Bool {
  match ty {
    @syntax.Name(constr_id~, tys~, ..) =>
      match constr_id.id {
        Ident(name~) =>
          name == expected && tys.length() == arg_names.length() &&
          {
            let ty_arr = tys.to_array()
            let mut i = 0
            let mut ok = true
            while i < arg_names.length() {
              if !is_bare_type_name(ty_arr[i], arg_names[i]) {
                ok = false
              }
              i = i + 1
            }
            ok
          }
        _ => false
      }
    _ => false
  }
}

///|
/// Whether a `Variant` constructor has exactly one argument whose
/// type is the bare type name `expected` (a `Type::Name` with no
/// type arguments), with no label or explicit tag.
fn builtin_single_bare_variant(
  constr : @syntax.ConstrDecl,
  name : String,
  expected : String,
) -> Bool {
  if constr.name.name != name || constr.tag is Some(_) {
    return false
  }
  match constr.args {
    Some(args) => {
      let params = args.to_array()
      params.length() == 1 &&
      params[0].label is None &&
      is_bare_type_name(params[0].ty, expected)
    }
    None => false
  }
}

///|
/// Whether a `Variant` constructor is exactly `name` with no
/// arguments and no explicit tag.
fn builtin_noarg_variant(
  constr : @syntax.ConstrDecl,
  name : String,
) -> Bool {
  if constr.name.name != name || constr.tag is Some(_) {
    return false
  }
  match constr.args {
    None => true
    Some(args) => args.length() == 0
  }
}

///|
/// Whether a `Variant` constructor is exactly `name` with the
/// given bare type-argument spellings (no labels, no explicit
/// tag); used for the `Repr` leaves.
fn builtin_repr_variant(
  constr : @syntax.ConstrDecl,
  name : String,
  arg_names : Array[String],
) -> Bool {
  if constr.name.name != name || constr.tag is Some(_) {
    return false
  }
  match constr.args {
    None => arg_names.length() == 0
    Some(args) => {
      let params = args.to_array()
      if params.length() != arg_names.length() {
        return false
      }
      let mut i = 0
      let mut ok = true
      while i < params.length() {
        if params[i].label is Some(_) ||
          !is_bare_type_name(params[i].ty, arg_names[i]) {
          ok = false
        }
        i = i + 1
      }
      ok
    }
  }
}

///|
/// Whether a `Variant` constructor is exactly `name` with one
/// argument of type `Array[expected]` (no label, no explicit tag).
fn builtin_array_variant(
  constr : @syntax.ConstrDecl,
  name : String,
  expected : String,
) -> Bool {
  if constr.name.name != name || constr.tag is Some(_) {
    return false
  }
  match constr.args {
    Some(args) => {
      let params = args.to_array()
      params.length() == 1 &&
      params[0].label is None &&
      is_generic_type_name(params[0].ty, "Array", [expected])
    }
    None => false
  }
}

///|
/// Whether a `Variant` constructor is exactly `name` with one
/// argument of type `Map[key, value]` (no label, no explicit tag).
fn builtin_map_variant(
  constr : @syntax.ConstrDecl,
  name : String,
  key : String,
  value : String,
) -> Bool {
  if constr.name.name != name || constr.tag is Some(_) {
    return false
  }
  match constr.args {
    Some(args) => {
      let params = args.to_array()
      params.length() == 1 &&
      params[0].label is None &&
      is_generic_type_name(params[0].ty, "Map", [key, value])
    }
    None => false
  }
}

///|
/// Whether a `Variant` constructor is exactly `Number(Double,
/// repr~ : String?)`: the first argument is a bare `Double` and the
/// second is a `repr~`-labelled `String?`.
fn builtin_json_number_variant(constr : @syntax.ConstrDecl) -> Bool {
  if constr.name.name != "Number" || constr.tag is Some(_) {
    return false
  }
  match constr.args {
    Some(args) => {
      let params = args.to_array()
      if params.length() != 2 || params[0].label is Some(_) ||
        !is_bare_type_name(params[0].ty, "Double") {
        return false
      }
      let has_repr = match params[1].label {
        Some(label) => label.name == "repr"
        None => false
      }
      if !has_repr {
        return false
      }
      is_generic_type_name(params[1].ty, "String", ["String"])
    }
    None => false
  }
}

///|
/// Whether a `Variant` constructor is exactly `Enum(String,
/// Array[Repr])` (no labels, no explicit tag).
fn builtin_repr_enum_variant(constr : @syntax.ConstrDecl) -> Bool {
  if constr.name.name != "Enum" || constr.tag is Some(_) {
    return false
  }
  match constr.args {
    Some(args) => {
      let params = args.to_array()
      params.length() == 2 &&
      params[0].label is None &&
      is_bare_type_name(params[0].ty, "String") &&
      params[1].label is None &&
      is_generic_type_name(params[1].ty, "Array", ["Repr"])
    }
    None => false
  }
}

///|
/// Whether `decl` is exactly the core builtin spelling of `Repr`
/// (core `debug/repr.mbt`, declared without `pub`): 18 variants in
/// declaration order, each with bare / `Array[Repr]` / two-payload
/// shapes and no labels, tags or `deriving`. Accepted and ignored
/// like the `Option`/`Result`/`Json` spellings.
fn is_builtin_repr_decl(decl : @syntax.TypeDecl) -> Bool {
  if decl.is_declare || decl.deriving.length() != 0 {
    return false
  }
  match decl_type_param_names(decl) {
    Some(params) if params.length() == 0 =>
      match decl.components {
        Variant(constrs) => {
          let variants = constrs.to_array()
          variants.length() == 18 &&
          builtin_noarg_variant(variants[0], "UnitLit") &&
          builtin_repr_variant(variants[1], "Integer", ["String"]) &&
          builtin_repr_variant(variants[2], "DoubleLit", ["Double"]) &&
          builtin_repr_variant(variants[3], "FloatLit", ["Float"]) &&
          builtin_repr_variant(variants[4], "BoolLit", ["Bool"]) &&
          builtin_repr_variant(variants[5], "CharLit", ["Char"]) &&
          builtin_repr_variant(variants[6], "StringLit", ["String"]) &&
          builtin_array_variant(variants[7], "Tuple", "Repr") &&
          builtin_array_variant(variants[8], "Array", "Repr") &&
          builtin_array_variant(variants[9], "Record", "Repr") &&
          builtin_repr_enum_variant(variants[10]) &&
          builtin_array_variant(variants[11], "Map", "Repr") &&
          builtin_repr_variant(variants[12], "RecordField", ["String", "Repr"]) &&
          builtin_repr_variant(
            variants[13], "EnumLabeledArg", ["String", "Repr"],
          ) &&
          builtin_repr_variant(variants[14], "Opaque", ["String", "Repr"]) &&
          builtin_repr_variant(variants[15], "Literal", ["String"]) &&
          builtin_repr_variant(variants[16], "MapEntry", ["Repr", "Repr"]) &&
          builtin_noarg_variant(variants[17], "Omitted")
        }
        _ => false
      }
    _ => false
  }
}

///|
/// Whether `decl` is exactly the core builtin spelling of `Option`,
/// `Result` or `Json` (see `builtin_option_decl` /
/// `builtin_result_decl` / `builtin_json_decl` in typecheck.mbt):
/// `pub(all) enum Option[T] { None; Some(T) }`,
/// `pub(all) enum Result[T, E] { Err(E); Ok(T) }`, or
/// `pub(all) enum Json { Null; True; False; Number(Double,
/// repr~ : String?); String(String); Array(Array[Json]);
/// Object(Map[String, Json]) }`, with the parameters and
/// variants in core's declaration order. The declaration is
/// accepted and ignored — `check_program` registers the built-in
/// shape itself, so extracting it would collide as a duplicate.
/// Any other shape (reordered variants, renamed parameters, extra
/// variants, `deriving`) is not the builtin spelling and keeps the
/// ordinary extraction / duplicate rejection.
fn is_builtin_enum_decl(decl : @syntax.TypeDecl) -> Bool {
  if decl.is_declare || decl.deriving.length() != 0 {
    return false
  }
  match decl.type_vis {
    Pub(..) => ()
    _ => return false
  }
  match decl_type_param_names(decl) {
    None => false
    Some(params) =>
      match decl.components {
        Variant(constrs) => {
          let variants = constrs.to_array()
          match decl.tycon {
            "Option" =>
              string_array_eq(params, ["T"]) &&
              variants.length() == 2 &&
              builtin_variant_shape(variants[0], "None", []) &&
              builtin_variant_shape(variants[1], "Some", ["T"])
            "Result" =>
              string_array_eq(params, ["T", "E"]) &&
              variants.length() == 2 &&
              builtin_variant_shape(variants[0], "Err", ["E"]) &&
              builtin_variant_shape(variants[1], "Ok", ["T"])
            "Json" =>
              params.length() == 0 &&
              variants.length() == 7 &&
              builtin_variant_shape(variants[0], "Null", []) &&
              builtin_variant_shape(variants[1], "True", []) &&
              builtin_variant_shape(variants[2], "False", []) &&
              builtin_json_number_variant(variants[3]) &&
              builtin_single_bare_variant(variants[4], "String", "String") &&
              builtin_array_variant(variants[5], "Array", "Json") &&
              builtin_map_variant(variants[6], "Object", "String", "Json")
            _ => false
          }
        }
        _ => false
      }
  }
}

///|
fn extract_program(
  source : String,
) -> (SubProgram, ExtractCtx) raise FrontendError {
  extract_program_with_prefix(source, None, "native", Map([]), Map([]))
}

///|
/// Whether a file's `options(targets)` list (moon.pkg file-level
/// target gating, e.g. `["not", "js"]` or `["js"]`) includes
/// `target`. The list is a single predicate: a leading `"not"`
/// negates the rest (`["not", "js"]` holds for every target
/// except `js`), otherwise the list is a positive disjunction
/// (`["native", "llvm"]` holds for `native` and `llvm`). Atoms
/// follow the `#cfg` predicate semantics (`eval_cfg_predicate`):
/// `"debug"` holds only for the `native` target (this frontend
/// builds debug native binaries by default; wasm/js builds are
/// release) and `"release"` holds for every non-native target;
/// every other atom is compared against `target` as a string.
/// An empty list holds for every target.
fn file_targets_include(targets : Array[String], target : String) -> Bool {
  fn atom_holds(atom : String) -> Bool {
    match atom {
      "debug" => target == "native"
      "release" => target != "native"
      _ => atom == target
    }
  }
  match targets.get(0) {
    Some("not") => {
      for atom in targets[1:] {
        if atom_holds(atom) {
          return false
        }
      }
      true
    }
    _ => {
      for atom in targets {
        if atom_holds(atom) {
          return true
        }
      }
      false
    }
  }
}

///|
/// Drop the files of a `// __FILE__ <basename>`-delimited
/// concatenated source (the census / cold-cache harness splice
/// several package files into one text unit) whose
/// `options(targets)` list excludes `target`. Excluded files are
/// replaced by the same number of blank lines, so every surviving
/// declaration keeps its original line number and downstream
/// diagnostics still map to the concatenated text. A file with no
/// entry in `file_targets` is kept unconditionally, and a source
/// without any `// __FILE__` marker is returned unchanged, so
/// single-file compiles and ordinary concatenated sources behave
/// exactly as before. Only the main package is filtered here:
/// imported packages go through their own `moon.pkg` target
/// selection upstream and are extracted unchanged.
fn filter_source_by_file_targets(
  source : String,
  file_targets : Map[String, Array[String]],
  target : String,
) -> String {
  if file_targets.length() == 0 {
    return source
  }
  let segments : Array[(String?, Array[String])] = []
  let mut current_name : String? = None
  let mut current_lines : Array[String] = []
  for line in source.split("\n") {
    let owned = line.to_owned()
    if owned.has_prefix("// __FILE__ ") {
      segments.push((current_name, current_lines))
      current_name = Some(owned[12:].to_owned())
      // The marker line belongs to its file: keeping it in
      // `lines` makes an excluded file blank out exactly its own
      // line count (marker included), so surviving declarations
      // keep their original line numbers.
      current_lines = [owned]
    } else {
      current_lines.push(owned)
    }
  }
  segments.push((current_name, current_lines))
  // The first segment is the preamble before the first marker;
  // it has no file name and is always kept.
  let out : Array[String] = []
  for (name, lines) in segments {
    let keep = match name {
      None => true
      Some(file_name) =>
        match file_targets.get(file_name) {
          Some(targets) => file_targets_include(targets, target)
          None => true
        }
    }
    if keep {
      for line in lines {
        out.push(line)
      }
    } else {
      for _ in lines {
        out.push("")
      }
    }
  }
  out.join("\n")
}

///|
/// `extract_program_with_prefix` after applying
/// `filter_source_by_file_targets`: the main package's
/// `// __FILE__`-delimited files whose `options(targets)` list
/// excludes `target` are blanked out before parsing, so their
/// declarations never reach any pre-pass or the main loop. An
/// empty `file_targets` map is a no-op, keeping the historical
/// single-file behaviour.

///|
/// The main package's direct import declarations, parsed without
/// extracting any body: the compile entry points use this to build
/// the `alias__Type::method` index (`collect_imported_methods`)
/// before extracting the package, so `@alias.Type::method(...)`
/// calls resolve at extraction time. Applying
/// `filter_source_by_file_targets` first keeps `#cfg`-excluded
/// files out of the import list exactly as they are out of the
/// extraction.
fn import_decls_of(
  source : String,
  file_targets : Map[String, Array[String]],
  target : String,
) -> Array[SubImport] raise FrontendError {
  let (_, rewritten) = parse_effect_declarations(
    filter_source_by_file_targets(source, file_targets, target),
  )
  collect_import_ctx(parse_impls(rewritten)).imports
}

///|
fn extract_program_with_file_targets(
  source : String,
  file_targets : Map[String, Array[String]],
  target : String,
  import_sources : Map[String, String],
  imported_methods : Map[String, String],
) -> (SubProgram, ExtractCtx) raise FrontendError {
  extract_program_with_prefix(
    filter_source_by_file_targets(source, file_targets, target),
    None,
    target,
    import_sources,
    imported_methods,
  )
}

///|
/// Whether `name` is a local variable in scope at the extraction
/// site (see `ExtractCtx.bound_names`). A bound name shadows any
/// top-level constant of the same spelling.
fn is_bound(ctx : ExtractCtx, name : String) -> Bool {
  ctx.bound_names.contains(name)
}

///|
/// `extract_program` for an imported package's own source:
/// `prefix` is the import alias (`Some(alias)`) under which the
/// package is merged into the importing package. Type
/// declarations are renamed to `alias__Name` (and references to
/// them rewritten by `resolve_type_name` / `decl_type_prefix`),
/// so the merged program sees one flat namespace. The importing
/// package itself uses `None` (bare names).
fn extract_program_with_prefix(
  source : String,
  prefix : String?,
  target : String,
  import_sources : Map[String, String],
  imported_methods : Map[String, String],
) -> (SubProgram, ExtractCtx) raise FrontendError {
  let (effects, rewritten) = parse_effect_declarations(source)
  let impls = parse_impls(rewritten)
  let collected = collect_import_ctx(impls)
  let local_funcs : Array[String] = []
  for impl_ in impls {
    match impl_ {
      TopFuncDef(fun_decl~, ..) =>
        // A `#cfg`-excluded declaration is skipped everywhere, so
        // its name never enters the index either.
        if cfg_accepted(fun_decl.attrs, target) {
          local_funcs.push(fun_decl.name.name)
        }
      _ => ()
    }
  }
  // Index `#intrinsic` declarations by `Type::method` spelling so
  // calls in that spelling resolve to the synthesized function
  // (see the `Method` arm of `Apply`). The internal name carries
  // the alias prefix when extracting an imported package.
  let intrinsic_methods : Map[String, String] = Map([])
  for impl_ in impls {
    match impl_ {
      TopFuncDef(fun_decl~, ..) =>
        if cfg_accepted(fun_decl.attrs, target) {
          match intrinsic_attr_name_no_raise(fun_decl) {
            Some(_) =>
              match intrinsic_receiver_name_no_raise(fun_decl) {
                Some(recv) =>
                  intrinsic_methods.set(
                    recv + "::" + fun_decl.name.name,
                    match prefix {
                      Some(alias_) =>
                        imported_name(alias_, recv + "::" + fun_decl.name.name)
                      None => recv + "::" + fun_decl.name.name
                    },
                  )
                None => ()
              }
            None => ()
          }
        }
      _ => ()
    }
  }
  // Index ordinary (non-`#intrinsic`) `Type::method` declarations
  // on builtin receivers by `Type::method` spelling, mirroring the
  // intrinsic index above: a qualified call `Type::method(args...)`
  // resolves to the extracted declaration (self as the first
  // argument) instead of hitting the `unsupported 'Type::method'`
  // fallback. Declarations whose receiver is not a supported
  // builtin are skipped here; `extract_fun` still rejects them.
  let builtin_methods : Map[String, String] = Map([])
  let builtin_method_arities : Map[String, Int32] = Map([])
  for impl_ in impls {
    match impl_ {
      TopFuncDef(fun_decl~, ..) =>
        if cfg_accepted(fun_decl.attrs, target) {
          match intrinsic_attr_name_no_raise(fun_decl) {
            Some(_) => ()
            None =>
              match fun_decl.type_name {
                Some(type_name) =>
                  match builtin_receiver_name(type_name) {
                    Some(recv) => {
                      builtin_methods.set(
                        recv + "::" + fun_decl.name.name,
                        match prefix {
                          Some(alias_) =>
                            imported_name(
                              alias_,
                              recv + "::" + fun_decl.name.name,
                            )
                          None => recv + "::" + fun_decl.name.name
                        },
                      )
                      builtin_method_arities.set(
                        recv + "::" + fun_decl.name.name,
                        match fun_decl.decl_params {
                          Some(parameter_list) => parameter_list.length()
                          None => 0
                        },
                      )
                    }
                    None => ()
                  }
                None => ()
              }
          }
        }
      _ => ()
    }
  }
  // An importing package's bodies may call a `Type::method` of a
  // direct import in the qualified spelling (`@json.Json::string`)
  // or take one as a function value (`@path.Path::resolve`); the
  // tables above only index this package's own declarations.
  // Scan each direct import's source at the syntax level (just
  // enough to see `TopFuncDef` signatures) and seed the importing
  // package's tables with the import's ordinary `Type::method`
  // declarations under their mangled names, so call sites and
  // bare references resolve exactly as if the declaration were
  // local. A package with no source (prelude/builtin) contributes
  // nothing. `check_program_with_imports` still extracts the
  // import fully and merges its `pub` declarations; this scan
  // only builds the name index, and a malformed declaration is
  // reported by the real extraction, not here.
  let imported_traits : Array[String] = []
  for imp in collected.imports {
    match import_sources.get(imp.path) {
      Some(imp_src) => {
        let (_, imp_rewritten) = parse_effect_declarations(imp_src)
        let imp_impls = parse_impls(imp_rewritten)
        for impl_ in imp_impls {
          match impl_ {
            TopTrait(decl) =>
              if cfg_accepted(decl.attrs, target) {
                let trait_name = imp.alias_ + "__" + decl.name.name
                if !imported_traits.contains(trait_name) {
                  imported_traits.push(trait_name)
                }
              }
            TopFuncDef(fun_decl~, ..) =>
              if cfg_accepted(fun_decl.attrs, target) &&
                intrinsic_attr_name_no_raise(fun_decl) is None {
                match fun_decl.type_name {
                  Some(type_name) =>
                    match builtin_receiver_name(type_name) {
                      Some(recv) => {
                        let key = recv + "::" + fun_decl.name.name
                        if !builtin_methods.contains(key) {
                          builtin_methods.set(
                            key,
                            imported_name(imp.alias_, key),
                          )
                          builtin_method_arities.set(
                            key,
                            match fun_decl.decl_params {
                              Some(parameter_list) => parameter_list.length()
                              None => 0
                            },
                          )
                        }
                        // A `Type::Type(args...)` constructor of an
                        // imported package (`@ref.Ref(x)`) is spelled
                        // `Package(alias)` at the call site, not
                        // through the bare key; seed the mangled
                        // `alias__Type::Type` key too so the
                        // constructor arm routes to the extracted
                        // declaration instead of an enum variant.
                        if fun_decl.name.name == recv {
                          let qual_key = imp.alias_ + "__" + key
                          if !builtin_methods.contains(qual_key) {
                            builtin_methods.set(
                              qual_key,
                              imported_name(imp.alias_, key),
                            )
                          }
                        }
                      }
                      None => ()
                    }
                  None => ()
                }
              }
            _ => ()
          }
        }
      }
      None => ()
    }
  }
  let ctx : ExtractCtx = {
    imports: collected.imports,
    usings: collected.usings,
    type_usings: collected.type_usings,
    name_prefix: prefix,
    bound_names: [],
    current_receiver: Ref(None),
    current_receiver_param: Ref(None),
    continue_init_names: Ref(None),
    regex_counter: Ref(0),
    const_table: Map([]),
    local_funcs,
    local_traits: [],
    imported_traits,
    intrinsic_methods,
    builtin_methods,
    builtin_method_arities,
    imported_methods,
    type_aliases: Map([]),
    type_name_aliases: Map([]),
    imported_type_name_aliases: Map([]),
    valtype_tuples: Map([]),
    tuple_structs: Map([]),
    external_types: Map([]),
    imported_external_types: Map([]),
    imported_enum_decls: Map([]),
    enum_decls: Map([]),
    target,
  }
  // Trait declarations are collected in a first pass so a bare
  // trait name at any extraction site can tell a package-local
  // trait (prefixed like type declarations) from a prelude trait
  // of the same spelling (kept bare, see `prefix_trait_name`).
  for impl_ in impls {
    match impl_ {
      TopTrait(decl) =>
        if cfg_accepted(decl.attrs, target) {
          ctx.local_traits.push(decl.name.name)
        }
      _ => ()
    }
  }
  // `#valtype` tuple structs are collected in a first pass (like
  // type aliases) so a function may use one declared after it.
  // Each degrades to the plain `TyTuple` of its scalar fields;
  // `extract_type` consults `ctx.valtype_tuples` and construction /
  // destructuring desugar to the tuple forms.
  for impl_ in impls {
    match impl_ {
      TopTypeDef(decl) =>
        if cfg_accepted(decl.attrs, target) &&
          is_valtype_tuple_struct_decl(decl) {
          register_valtype_tuple_struct(decl, ctx)
        }
      _ => ()
    }
  }
  // Enum declarations are registered in a first pass so an
  // `extern "C"` signature can ask whether a `TyEnum` is a
  // fully-tagged, payload-free enum (crossing as an `i32`).
  for impl_ in impls {
    match impl_ {
      TopTypeDef(decl) =>
        if cfg_accepted(decl.attrs, target) {
          match decl.components {
            Variant(_) | Error(EnumPayload(_)) =>
              ctx.enum_decls.set(decl_type_prefix(ctx) + decl.tycon, decl)
            _ => ()
          }
        }
      _ => ()
    }
  }
  // `#external` abstract types are registered in a first pass so a
  // function may use one declared after it. The declaration itself
  // produces no layout; uses degrade to `TyExternal`.
  for impl_ in impls {
    match impl_ {
      TopTypeDef(decl) =>
        if cfg_accepted(decl.attrs, target) && is_external_decl(decl) {
          ctx.external_types.set(decl_type_prefix(ctx) + decl.tycon, ())
        }
      _ => ()
    }
  }
  // Bare parameterless abstract types (`type Timestamp`, core
  // `bench/monotonic_clock_native.mbt`) are opaque handles just
  // like `#external` ones: the only values are produced/consumed
  // through `extern "C"` stubs, so they degrade to `TyExternal`
  // the same way. This pass collects the bare type names that
  // appear in `extern "C"` signatures; the `TopTypeDef` arm below
  // then accepts an `Abstract` declaration whose name was
  // collected (and only those — a bare abstract type never
  // mentioned by an `extern "C"` stub keeps the struct/enum
  // rejection). Registering them here (before any function is
  // extracted) lets `extract_type` degrade uses to `TyExternal`
  // and `check_extern_c_shape` accept them.
  let opaque_abstract_names : Array[String] = []
  for impl_ in impls {
    match impl_ {
      TopFuncDef(fun_decl~, decl_body~, ..) =>
        if cfg_accepted(fun_decl.attrs, target) {
          match decl_body {
            DeclStubs(stubs) =>
              if extern_c_symbol(stubs) is Some(_) {
                match fun_decl.decl_params {
                  Some(parameter_list) =>
                    for param in parameter_list.to_array() {
                      match param {
                        @syntax.Positional(ty~, ..) | @syntax.Labelled(ty~, ..) |
                        @syntax.Optional(ty~, ..) | @syntax.QuestionOptional(ty~, ..) =>
                          match ty {
                            Some(t) => collect_bare_type_names(t, opaque_abstract_names)
                            None => ()
                          }
                        _ => ()
                      }
                    }
                  None => ()
                }
                match fun_decl.return_type {
                  Some(ret_ty) => collect_bare_type_names(ret_ty, opaque_abstract_names)
                  None => ()
                }
              }
            _ => ()
          }
        }
      _ => ()
    }
  }
  for name in opaque_abstract_names {
    ctx.external_types.set(decl_type_prefix(ctx) + name, ())
  }
  // Imported `#external` types are seeded the same way (the
  // import's own declaration is merged later by typecheck; here
  // only the name table is needed so `extract_type` degrades a
  // use to `TyExternal` and `check_extern_c_shape` accepts it).
  for imp in collected.imports {
    match import_sources.get(imp.path) {
      Some(imp_src) => {
        let (_, imp_rewritten) = parse_effect_declarations(imp_src)
        for impl_ in parse_impls(imp_rewritten) {
          match impl_ {
            TopTypeDef(decl) =>
              if cfg_accepted(decl.attrs, target) {
                match decl.components {
                  Variant(_) | Error(EnumPayload(_)) =>
                    ctx.imported_enum_decls.set(
                      imported_name(imp.alias_, decl.tycon),
                      decl,
                    )
                  _ => ()
                }
                if is_external_decl(decl) {
                  ctx.imported_external_types.set(
                    imported_name(imp.alias_, decl.tycon),
                    (),
                  )
                }
                // `#alias(Name)` on an imported declaration: a
                // use of the alias spelling (`@bench.T`) resolves
                // to the mangled declared name.
                match attr_first_string_arg(decl.attrs, "alias") {
                  Some(alias_) =>
                    match decl.components {
                      Record(..) | TupleStruct(_) | Variant(_) | Error(_) =>
                        ctx.imported_type_name_aliases.set(
                          imported_name(imp.alias_, alias_),
                          imported_name(imp.alias_, decl.tycon),
                        )
                      _ => ()
                    }
                  None => ()
                }
              }
            _ => ()
          }
        }
      }
      None => ()
    }
  }
  // Positional (tuple) struct declarations are collected in a
  // first pass so construction may precede the declaration: the
  // constructor site desugars `Name(args...)` to an `SStructLit`
  // only when the name is registered here. `#valtype` tuple structs
  // and the builtin single-field spellings keep their dedicated
  // handling and are not registered.
  for impl_ in impls {
    match impl_ {
      TopTypeDef(decl) =>
        if cfg_accepted(decl.attrs, target) {
          match decl.components {
            TupleStruct(fields) =>
              if !is_valtype_tuple_struct_decl(decl) &&
                !is_builtin_tuple_struct_decl(decl) {
                ctx.tuple_structs.set(
                  decl_type_prefix(ctx) + decl.tycon,
                  fields.length(),
                )
              }
            _ => ()
          }
        }
      _ => ()
    }
  }
  // Type aliases are collected in a first pass (like constants) so
  // a function may use an alias declared after it. Each target is
  // extracted once with the alias's own parameters in scope, then
  // checked for undeclared parameter references and alias-name
  // clashes; `extract_type` expands uses by substitution.
  for impl_ in impls {
    match impl_ {
      TopTypeDef(decl) =>
        if cfg_accepted(decl.attrs, target) {
          match decl.components {
            Alias(target_ty) => register_type_alias(decl, target_ty, ctx)
            _ => ()
          }
        }
      _ => ()
    }
  }
  // `#alias(Name)` type declarations (core `bench`: `#alias(T)
  // struct Bench`) register the alias spelling as another name
  // for the declared type, so a use (`@bench.T`) resolves to the
  // declared type's effective internal name. Collected before
  // any function is extracted; an alias colliding with a real
  // declaration or another alias is an error.
  for impl_ in impls {
    match impl_ {
      TopTypeDef(decl) =>
        if cfg_accepted(decl.attrs, target) {
          match attr_first_string_arg(decl.attrs, "alias") {
            Some(alias_) =>
              match decl.components {
                Record(..) | TupleStruct(_) | Variant(_) | Error(_) =>
                  match ctx.type_name_aliases.get(alias_) {
                    Some(_) =>
                      raise error_at(
                        decl.loc,
                        "duplicate #alias name '\{alias_}' in the subset",
                      )
                    None =>
                      ctx.type_name_aliases.set(
                        alias_, decl_type_prefix(ctx) + decl.tycon,
                      )
                  }
                _ => ()
              }
            None => ()
          }
        }
      _ => ()
    }
  }
  // Top-level constants are collected in a first pass (in source
  // order) so a function may reference a constant declared after it.
  // Initializers may reference other constants of the same package
  // (core `const` requires a constant expression, which includes
  // previously-or-later-declared `const`s), so first gather the
  // declarations without folding their initializers, then fold in
  // dependency order (`fold_const_decls` below).
  let raw_consts : Array[(SubConstDecl, @syntax.Expr)] = []
  for impl_ in impls {
    match impl_ {
      TopLetDef(
        binder~,
        ty~,
        expr~,
        vis~,
        is_constant~,
        loc~,
        attrs~,
        is_declare~,
      ) =>
        if cfg_accepted(attrs, target) {
          check_attrs_accepted(attrs, "constant '\{binder.name}'", loc)
          raw_consts.push(
            (
              extract_const_decl_header(
                binder, ty, vis, is_constant, is_declare, loc, expr, ctx,
              ),
              expr,
            ),
          )
        }
      _ => ()
    }
  }
  let folded_pairs = fold_const_decls(raw_consts, ctx)
  // The constant table maps each constant's effective internal name
  // (`<alias>__NAME` when extracted under a prefix, else the bare
  // name) to its declaration. `extract_expr` consults it to rewrite
  // bare and `@alias.NAME` references inside this package.
  let const_decls : Array[SubConstDecl] = []
  for (decl, _) in folded_pairs {
    const_decls.push(decl)
    ctx.const_table.set(decl.name, decl)
    // Bare source references use the declared (unprefixed) spelling;
    // record that key too so `extract_expr` finds the constant when
    // this package is extracted under an import alias.
    match ctx.name_prefix {
      Some(alias_) => {
        let _ = ctx.const_table.set(
          decl.name.substring(start=alias_.length() + 2),
          decl,
        )
      }
      None => ()
    }
  }
  // A declaration deferred for cross-package folding (its initializer
  // mentions an imported package's constant) carries its raw
  // initializer in `raw_init` and a placeholder value; record it in
  // the constant table too, so body references rewrite to the bare
  // name and fold against the deferred declaration once
  // `fold_deferred_consts` replaces it in the merged program.
  for decl in const_decls {
    match decl.raw_init {
      Some(_) => {
        ctx.const_table.set(decl.name, decl)
        match ctx.name_prefix {
          Some(alias_) => {
            let _ = ctx.const_table.set(
              decl.name.substring(start=alias_.length() + 2),
              decl,
            )
          }
          None => ()
        }
      }
      None => ()
    }
  }
  // Extract the initializers of degraded (non-foldable) `let`s now
  // that `const_table` is filled: `extract_expr` rewrites bare and
  // `@alias.NAME` references and resolves `using` bindings, and the
  // initializer may reference folded constants and other degraded
  // `let`s of this package (both are in the table by name).
  let extracted_consts : Array[SubConstDecl] = []
  for (decl, raw_init) in folded_pairs {
    match raw_init {
      Some(raw_expr) =>
        match decl.raw_init {
          // Deferred for cross-package folding: the raw initializer
          // is kept for `fold_deferred_consts`; its value stays a
          // placeholder until then.
          Some(_) => extracted_consts.push(decl)
          None =>
            extracted_consts.push({
              ..decl,
              init: Some(extract_expr(raw_expr, ctx)),
            })
        }
      None => extracted_consts.push(decl)
    }
  }
  let const_decls = extracted_consts
  let funcs : Array[SubFunc] = []
  let structs : Array[SubStruct] = []
  let enums : Array[SubEnum] = []
  let traits : Array[SubTrait] = []
  let impl_decls : Array[SubImpl] = []
  let tests : Array[SubTest] = []
  for impl_ in impls {
    match impl_ {
      TopFuncDef(fun_decl~, decl_body~, where_clause~, loc~) => {
        // A `#cfg` predicate that does not hold for the current
        // target drops the whole declaration (body, indices and
        // all) before any other validation.
        if !cfg_accepted(fun_decl.attrs, target) {
          continue
        }
        match where_clause {
          Some(where_loc) => {
            let _ = where_loc
            raise error_at(loc, "where clauses are not supported in the subset")
          }
          None => ()
        }
        match intrinsic_attr_name(fun_decl) {
          // `#intrinsic("%name")` declarations synthesize their body
          // from the A/B mapping table; the fallback body is never
          // extracted. Unknown and C-class names raise here, naming
          // the intrinsic.
          Some(intrinsic) =>
            funcs.push(
              extract_intrinsic_fun(fun_decl, decl_body, intrinsic, loc, ctx),
            )
          None => funcs.push(extract_fun(fun_decl, decl_body, loc, ctx))
        }
      }
      TopExpr(loc~, ..) =>
        raise error_at(
          loc, "top-level expressions are not supported in the subset",
        )
      // A `test` block is a `moon test` unit, not part of the
      // compiled program: the parser's `TopTest` has no expected
      // value, only a body expression (plus optional name/params).
      // `compile_ir*` ignores the collected tests — a source mixing
      // `fn` declarations with `test` blocks compiles exactly as if
      // the tests were absent (see `top_const_test.mbt`); only
      // `compile_test_main*` typechecks and lowers them (see
      // `test_runner.mbt`). Imported packages' tests are dropped
      // (they are not part of the imported surface, mirroring
      // `compile_ir_with_imports`). Parameterized and `async`
      // tests are dropped: a parameterized test receives a
      // framework-supplied fixture (e.g. a benchmark `T`) that
      // the subset's harness never constructs, and `async` tests
      // need an async runner. Both are reported as skipped by
      // the official toolchain in this build mode, so dropping
      // them keeps the package compiling without fabricating a
      // fixture.
      TopTest(expr~, name~, params~, is_async~, loc~, attrs~, ..) => {
        if !cfg_accepted(attrs, target) {
          continue
        }
        // `#skip(...)` tests are excluded by the official toolchain:
        // drop them entirely rather than extracting and running them.
        if has_attr_named(attrs, "skip") {
          continue
        }
        match is_async {
          Some(_) => continue
          None => ()
        }
        match params {
          Some(_) => continue
          None => ()
        }
        check_attrs_accepted(attrs, "test", loc)
        if prefix is None {
          let test_name = match name {
            Some((raw_name, _)) => Some(decode_string_literal(raw_name, loc))
            None => None
          }
          tests.push({ name: test_name, body: extract_expr(expr, ctx), })
        }
      }
      TopTypeDef(decl) =>
        if cfg_accepted(decl.attrs, target) {
          match decl.components {
            Record(..) => structs.push(extract_struct_decl(decl, ctx))
            // Tuple structs (`struct Name[T](fields...)` and
            // single-field newtypes) are extracted as structs with
            // fields named "0", "1", ... (#496). `#valtype` tuple
            // structs (degraded to plain tuples) and builtin tuple
            // structs (`UninitializedArray`, ...) keep their
            // dedicated accept-and-ignore arms below.
            TupleStruct(_) if !is_valtype_tuple_struct_decl(decl) &&
              !is_builtin_tuple_struct_decl(decl) =>
              structs.push(extract_struct_decl(decl, ctx))
            Variant(_) =>
              // The exact core spellings of the built-in `Option` /
              // `Result` / `Json` / `Repr` enums are accepted and
              // ignored: typecheck registers those shapes itself
              // (`builtin_option_decl` / `builtin_result_decl` /
              // `builtin_json_decl` / `builtin_repr_decl`), so
              // extracting them would collide as a duplicate. Other
              // shapes extract ordinarily and keep the duplicate
              // rejection.
              if is_builtin_enum_decl(decl) ||
                (decl.tycon == "Repr" && is_builtin_repr_decl(decl)) {
                ()
              } else {
                enums.push(extract_enum_decl(decl, ctx))
              }
            // A bare abstract type (`pub(all) type SourceLoc`,
            // `#builtin.valtype type ArrayView[T]`, ...) is the
            // spelling of a builtin type whose representation is a
            // dedicated `Ty` variant or a typecheck-synthesized
            // instantiation; the declaration itself carries no
            // layout, so it is accepted and ignored — names are
            // resolved through the `extract_type` builtin arms,
            // not through a declaration. `FuncRef[T]` is accepted
            // at the declaration level only (`extract_type` still
            // rejects uses of it, see its `FuncRef` arm). Any
            // other abstract type has no representation in the
            // subset.
            // The exact core spelling of the private placeholder
            // `priv type UnsafeMaybeUninit[_]` (core
            // `builtin/intrinsics.mbt`): accepted and ignored like
            // a builtin abstract spelling — it only ever names the
            // element type of the ignored `UninitializedArray`
            // tuple-struct declaration, so it carries no layout.
            // Other `priv type` / generic abstract spellings keep
            // the rejection.
            @syntax.Abstract if is_builtin_unsafe_maybe_uninit_decl(decl) => {
              if decl.is_declare {
                raise error_at(
                  decl.loc,
                  "declared type '\{decl.tycon}' has no body in the subset",
                )
              }
              check_attrs_accepted(decl.attrs, "type '\{decl.tycon}'", decl.loc)
            }
            @syntax.Abstract if is_external_decl(decl) => {
              if decl.is_declare {
                raise error_at(
                  decl.loc,
                  "declared type '\{decl.tycon}' has no body in the subset",
                )
              }
              check_attrs_accepted(decl.attrs, "type '\{decl.tycon}'", decl.loc)
            }
            // A bare parameterless abstract type named by an
            // `extern "C"` signature (collected in the pre-pass
            // above and registered in `ctx.external_types`): an
            // opaque handle like a `#external` type, accepted and
            // ignored — uses degrade to `TyExternal`. A bare
            // abstract type not named by any `extern "C"` stub
            // keeps the rejection below.
            @syntax.Abstract if ctx.external_types.contains(
              decl_type_prefix(ctx) + decl.tycon,
            ) =>
              check_attrs_accepted(
                decl.attrs, "type '\{decl.tycon}'", decl.loc,
              )
            @syntax.Abstract if is_builtin_abstract_type(decl.tycon) => {
              if decl.is_declare {
                raise error_at(
                  decl.loc,
                  "declared type '\{decl.tycon}' has no body in the subset",
                )
              }
              check_attrs_accepted(decl.attrs, "type '\{decl.tycon}'", decl.loc)
            }
            // A type alias (`type Tuple2[A, B] = (A, B)`) was
            // registered in the pre-pass above (`register_type_alias`);
            // the declaration itself produces no type, so it is
            // accepted and ignored here.
            Alias(_) => ()
            // A tuple struct whose name `extract_type` resolves
            // through a dedicated builtin arm (`UninitializedArray`,
            // the single-field tuple struct of
            // `uninitialized_array.mbt`) is accepted and ignored
            // exactly like a builtin `Abstract` spelling: the field
            // type is not extracted, names resolve through the
            // builtin arm. Other tuple structs have no
            // representation in the subset.
            TupleStruct(_) if is_builtin_tuple_struct_decl(decl) => {
              if decl.is_declare {
                raise error_at(
                  decl.loc,
                  "declared type '\{decl.tycon}' has no body in the subset",
                )
              }
              check_attrs_accepted(decl.attrs, "type '\{decl.tycon}'", decl.loc)
            }
            // A `#valtype` by-value tuple struct was registered in
            // the first pass (`register_valtype_tuple_struct`); the
            // declaration itself produces no type, so it is accepted
            // and ignored here. Uses degrade to the plain `TyTuple`
            // of its scalar fields.
            TupleStruct(_) if is_valtype_tuple_struct_decl(decl) => ()
            // The exact core spelling of the `Failure` suberror is
            // accepted and ignored: typecheck registers that shape
            // itself (`builtin_failure_decl`), so extracting it
            // would collide as a duplicate. Other `suberror`
            // declarations extract as ordinary enums
            // (`extract_enum_decl` handles `Error(EnumPayload)`):
            // their single-`String`-payload variants raise through
            // the `Failure` channel, and multi-variant shapes keep
            // the `SUserRaise` rejection at raise sites.
            Error(EnumPayload(_)) if is_builtin_suberror_decl(decl) =>
              check_attrs_accepted(
                decl.attrs,
                "suberror '\{decl.tycon}'",
                decl.loc,
              )
            Error(EnumPayload(_)) => enums.push(extract_enum_decl(decl, ctx))
            Error(NoPayload) if is_nopayload_suberror(decl) =>
              enums.push(extract_enum_decl(decl, ctx))
            _ =>
              raise error_at(
                decl.loc,
                "only 'struct' and 'enum' type declarations are supported in the subset, got '\{decl.tycon}'",
              )
          }
        }
      TopTrait(decl) =>
        if cfg_accepted(decl.attrs, target) {
          traits.push(extract_trait_decl(decl, ctx))
        }
      TopImpl(
        self_ty~,
        trait_~,
        method_name~,
        quantifiers~,
        method_quantifiers~,
        params~,
        ret_ty~,
        body~,
        loc~,
        attrs~,
        ..
      ) => {
        if !cfg_accepted(attrs, target) {
          continue
        }
        check_attrs_accepted(attrs, "impl '\{method_name.name}'", loc)
        // An `impl Trait for Primitive with fn m(...) = "%name"` stub
        // is synthesized from the family table in
        // `extract_inline_prim_impl` (self type from the primitive
        // name, parameters/return type from the per-op table keyed
        // on trait + method). Non-`%` stubs keep `extract_impl`'s
        // rejection.
        match body {
          DeclStubs(stubs) =>
            match inline_prim_name(stubs) {
              Some(name) =>
                impl_decls.push(
                  extract_inline_prim_impl(
                    self_ty~,
                    trait_~,
                    method_name~,
                    quantifiers,
                    method_quantifiers,
                    params~,
                    ret_ty~,
                    name,
                    loc,
                    ctx,
                  ),
                )
              None =>
                impl_decls.push(
                  extract_impl(
                    self_ty~,
                    trait_~,
                    method_name~,
                    quantifiers~,
                    method_quantifiers~,
                    params~,
                    ret_ty~,
                    body~,
                    loc~,
                    ctx,
                  ),
                )
            }
          _ =>
            impl_decls.push(
              extract_impl(
                self_ty~,
                trait_~,
                method_name~,
                quantifiers~,
                method_quantifiers~,
                params~,
                ret_ty~,
                body~,
                loc~,
                ctx,
              ),
            )
        }
      }
      // Import/using declarations were consumed by
      // `collect_import_ctx` above; they contribute no AST node
      // of their own (qualified and `using`-bound calls are
      // rewritten during expression extraction).
      TopImport(..) => ()
      TopUsing(..) => ()
      // A bare `impl Trait for T` relation declaration carries no
      // method bodies; it only permits implementations, which live
      // in the `with` blocks extracted as `TopImpl`. Ignore it like
      // `TopImport`/`TopUsing` (no attribute check).
      TopImplRelation(..) => ()
      // `pub extend T with Trait::{m1, m2}` is a relation-only
      // promotion: it names methods already implemented elsewhere
      // (a `TopImpl` in another file of the package) and carries
      // no method bodies. The impls are extracted from their own
      // declarations, so the promotion itself contributes nothing
      // to the program; ignore it like `TopImplRelation`.
      TopExtend(..) => ()
      // Top-level constants were collected in the first pass above.
      TopLetDef(..) => ()
      _ =>
        raise FrontendError("unsupported top-level declaration in the subset")
    }
  } nobreak {
    ()
  }
  (
    {
      funcs,
      effects,
      structs,
      enums,
      traits,
      impls: impl_decls,
      consts: const_decls,
      tests,
    },
    ctx,
  )
}

///|
/// Extract the header of a top-level `const NAME : T = expr` /
/// `let name : T = expr` declaration (`TopLetDef`): the effective
/// internal name, the declared type, visibility and the `const` /
/// `let` spelling. The initializer is folded separately by
/// `fold_const_decls` so initializers may reference other constants
/// of the same package in dependency order. When extracting an
/// imported package (`name_prefix = Some(alias)`), the effective
/// internal name is `<alias>__NAME` — the same mangling as `pub fn` /
/// `pub struct` — so `check_program_with_imports` can merge the
/// constant under a collision-free name and references inside the
/// package rewrite through `resolve_value_name`.
/// `declare` bindings (no initializer) and non-`pub`/`priv` handling
/// follow the function rule: `is_pub` is recorded, visibility
/// filtering happens at merge time. The returned declaration carries
/// a placeholder `SUnitLit` value that `fold_const_decls` replaces.
fn extract_const_decl_header(
  binder : @syntax.Binder,
  ty : @syntax.Type?,
  vis : @syntax.Visibility,
  is_constant : Bool,
  is_declare : Bool,
  loc : @basic.Location,
  expr : @syntax.Expr,
  ctx : ExtractCtx,
) -> SubConstDecl raise FrontendError {
  if is_declare {
    raise error_at(
      loc, "'declare' top-level bindings are not supported in the subset",
    )
  }
  if binder.name == "" {
    raise error_at(
      loc,
      "top-level binding '\{binder.name}' has no name in the subset",
    )
  }
  let name = match ctx.name_prefix {
    Some(alias_) => imported_name(alias_, binder.name)
    None => binder.name
  }
  let ty = match ty {
    Some(ann) => extract_type(ann, [], ctx)
    None =>
      // Unannotated top-level constants are accepted when the
      // initializer's type is uniquely determined by the folded
      // literal (`const ZERO = 0.0` -> `Double`); ambiguous shapes
      // (wide integer literals that fit several widths, enum
      // constructions, references to unannotated siblings) keep
      // the explicit-annotation requirement. The initializer is
      // folded here (a pure literal scan, no sibling resolution) so
      // the inferred type always matches the folded `value`
      // `fold_const_decls` stores; a non-literal initializer is
      // rejected by `fold_const_decls` as before.
      match infer_const_decl_type(expr, ctx) {
        Some(inferred) => inferred
        None =>
          raise error_at(
            loc,
            "top-level constant '\{binder.name}' needs an explicit type annotation in the subset",
          )
      }
  }
  {
    name,
    ty,
    value: SUnitLit,
    // Filled by `fold_const_decls` for a `let` whose initializer is
    // not constant-foldable; stays `None` for `const`s and folded
    // `let`s.
    init: None,
    raw_init: None,
    is_pub: match vis {
      Pub(..) => true
      _ => false
    },
    is_constant,
  }
}

///|
/// Infer the type of an unannotated top-level constant from its
/// initializer, folding the initializer the same way
/// `fold_const_decls` does and mapping the resulting literal to the
/// unique `Ty` it denotes. Returns `None` when the initializer does
/// not fold to a literal (calls, arrays, enum constructions,
/// references to sibling constants) or when the folded literal is
/// ambiguous (`SIntWideLit` / `SIntOverflowLit` / `SIntUInt64Lit`
/// fit several integer widths, so only an explicit annotation can
/// pin one). A `let` whose initializer is not foldable degrades to a
/// global variable, so its type must come from an annotation too.
fn infer_const_decl_type(
  expr : @syntax.Expr,
  ctx : ExtractCtx,
) -> Ty? raise FrontendError {
  match fold_const_expr_with_consts(expr, ctx, Map([])) {
    Folded(value) => ty_of_folded_literal(value)
    _ =>
      // `Folded` is the only shape whose type is determined by the
      // literal alone; `UnresolvedRef` (a sibling reference) and
      // `NotFoldable` (calls, arrays, ...) keep the rejection.
      None
  }
}

///|
/// The unique `Ty` denoted by a folded constant literal, or `None`
/// when the literal fits more than one type. `SIntLit` is always
/// `Int` (the parser's `parse_plain_int_literal` only produces it
/// for values in `Int32` range); wide/overflow/UInt64 spellings are
/// ambiguous between `Int64`/`UInt64`/`UInt`/`Byte`/`Int16`/
/// `UInt16` and are never inferred.
fn ty_of_folded_literal(value : SubExpr) -> Ty? {
  match value {
    SIntLit(_) => Some(TyInt)
    SInt64Lit(_) => Some(TyInt64)
    SUIntLit(_) => Some(TyUInt)
    SUInt64Lit(_) => Some(TyUInt64)
    SFloatLit(_) => Some(TyFloat)
    SDoubleLit(_) => Some(TyDouble)
    SBoolLit(_) => Some(TyBool)
    SByteLit(_) => Some(TyByte)
    SCharLit(_) => Some(TyChar)
    SStringLit(_) => Some(TyString)
    SBytesLit(_) => Some(TyBytes)
    _ => None
  }
}

///|
/// Fold the initializers of all top-level constants of one package
/// in dependency order, returning the declarations in source order.
/// Each folded declaration's `value` is a single literal `SubExpr`
/// (see `fold_const_expr_with_consts`), so typecheck/lowering never
/// see a computation. A declaration whose initializer references a
/// sibling constant is folded only after that sibling has been
/// folded, so forward references work. Core requires `const`
/// initializers to be constant expressions, and a `let` is not a
/// constant, so a `const` may only reference other `const`s — `let`
/// declarations are folded into a separate table visible only to
/// `let` initializers. A `const` whose initializer cannot be folded
/// (a cycle, an unknown name, a call, division, float arithmetic)
/// is rejected. A `let` whose initializer is not constant-foldable
/// degrades to a global variable instead: its raw initializer is
/// kept in `init` for `extract_expr` (which runs after the constant
/// table is filled, so references rewrite correctly) and
/// typecheck/lowering initialize it once from `mb_init_top_lets()`.
/// Folded values are keyed by the bare (unprefixed) source name,
/// since initializers always spell sibling references with the bare
/// name regardless of `name_prefix`. For the importing package
/// itself (`name_prefix = None`), a declaration whose initializer
/// mentions a qualified or `using`-bound constant of an imported
/// package is deferred (returned with `raw_init` set) instead of
/// rejected or degraded: the imported package's folded literal is
/// only known after import resolution, and `fold_deferred_consts`
/// folds it then. Imported packages extracted under a prefix do
/// not defer: their own imports are resolved only after extraction
/// (bottom-up in `resolve_imported_package`), so a qualified
/// constant reference inside an imported package's initializer is
/// still rejected as an unresolved constant reference.
fn fold_const_decls(
  raw : Array[(SubConstDecl, @syntax.Expr)],
  ctx : ExtractCtx,
) -> Array[(SubConstDecl, @syntax.Expr?)] raise FrontendError {
  let folded : Map[String, SubExpr] = Map([])
  let folded_consts : Map[String, SubExpr] = Map([])
  // `degraded` holds the raw initializers of `let`s that could not
  // be folded, keyed by bare name, in declaration order.
  let degraded : Map[String, @syntax.Expr] = Map([])
  // `deferred` holds the raw initializers of declarations (only
  // for the importing package itself) whose initializer mentions
  // an imported package's constant: folding needs the imported
  // package's folded literal, which is only known once the import
  // is resolved. They are returned with `raw_init` set so
  // `fold_deferred_consts` can fold them after import resolution.
  let deferred : Map[String, @syntax.Expr] = Map([])
  let remaining = raw.copy()
  while remaining.length() > 0 {
    let mut progress = false
    let mut i = 0
    while i < remaining.length() {
      let (decl, expr) = remaining[i]
      let visible = if decl.is_constant { folded_consts } else { folded }
      let outcome = fold_const_expr_with_consts(expr, ctx, visible)
      match outcome {
        Folded(folded_value) => {
          folded.set(const_bare_name(decl.name, ctx), folded_value)
          if decl.is_constant {
            folded_consts.set(const_bare_name(decl.name, ctx), folded_value)
          }
          let _ = remaining.remove(i)
          progress = true
        }
        NotFoldable =>
          // A `const` with a non-foldable initializer is rejected;
          // a `let` degrades to a global variable. An initializer
          // that mentions a qualified (`@alias.NAME`) or
          // `using`-bound constant reference of the importing
          // package is deferred instead: the imported literal is
          // not known yet.
          if ctx.name_prefix is None &&
            expr_has_cross_package_const_ref(expr, ctx) {
            deferred.set(const_bare_name(decl.name, ctx), expr)
            let _ = remaining.remove(i)
            progress = true
          } else if decl.is_constant {
            raise error_at(
              const_init_loc(expr),
              const_not_foldable_message(expr),
            )
          } else {
            degraded.set(const_bare_name(decl.name, ctx), expr)
            let _ = remaining.remove(i)
            progress = true
          }
        UnresolvedRef => i = i + 1
      }
    }
    if !progress {
      // No declaration could be folded: every remaining declaration
      // depends on an unknown name or on another remaining
      // declaration, i.e. a reference cycle (or a dangling
      // reference). A remaining `let` degrades to a global variable
      // (its initializer is checked and initialized at runtime, so
      // an unknown name or a cycle surfaces there); a remaining
      // `const` is rejected. An initializer that mentions a
      // qualified or `using`-bound constant reference of the
      // importing package is deferred instead: the reference may
      // resolve once the imported package is folded. A declaration
      // that only waits on a deferred sibling is deferred too
      // (the second pass re-checks dependency order, and a cycle
      // among the deferred declarations is still rejected there).
      // Without imports, nothing is deferred: a pure sibling cycle
      // keeps the historical diagnostic.
      let (decl, expr) = remaining[0]
      if ctx.name_prefix is None &&
        ctx.imports.length() > 0 &&
        (
          expr_has_cross_package_const_ref(expr, ctx) ||
          expr_mentions_deferred(remaining, expr, ctx)
        ) {
        deferred.set(const_bare_name(decl.name, ctx), expr)
        let _ = remaining.remove(0)
        continue
      }
      if !decl.is_constant {
        degraded.set(const_bare_name(decl.name, ctx), expr)
        let _ = remaining.remove(0)
        continue
      }
      let visible = folded_consts
      match first_unresolved_const_ref(expr, visible) {
        Some(name) =>
          raise FrontendError(
            "constant '\{decl.name}' has an unresolved constant reference '\{name}' (cycle or unknown constant)",
          )
        None =>
          raise FrontendError(
            "constant '\{decl.name}' has an unresolved constant reference (cycle or unknown constant)",
          )
      }
    }
  }
  let result : Array[(SubConstDecl, @syntax.Expr?)] = []
  for (decl, _) in raw {
    match degraded.get(const_bare_name(decl.name, ctx)) {
      Some(raw_expr) =>
        result.push(({ ..decl, value: SUnitLit, }, Some(raw_expr)))
      None =>
        match deferred.get(const_bare_name(decl.name, ctx)) {
          Some(raw_expr) =>
            result.push(
              ({ ..decl, value: SUnitLit, raw_init: Some(raw_expr), }, None),
            )
          None =>
            result.push(
              (
                {
                  ..decl,
                  value: folded
                  .get(const_bare_name(decl.name, ctx))
                  .unwrap_or(SUnitLit),
                },
                None,
              ),
            )
        }
    }
  }
  result
}

///|
/// The bare source spelling of a constant's effective internal name:
/// strips the `<alias>__` prefix applied when extracting an imported
/// package, returning the name as written in the source.

///|
/// The diagnostic for a `const` initializer that is not
/// constant-foldable, preserving the historical wording: a
/// top-level `+`/`-`/`*` shape reports the supported operator set,
/// anything else reports the literal requirement.
fn const_not_foldable_message(expr : @syntax.Expr) -> String {
  match expr {
    Infix(..) =>
      "constant initializer supports only '+', '-' and '*' on integer literals and '+' on string literals in the subset"
    _ =>
      "top-level constant initializer must be a literal, a negated literal, an integer '+', '-' or '*' expression, a string '+' expression, or a reference to another constant in the subset"
  }
}

///|
/// The source location of a top-level initializer expression, for
/// the `const` non-foldable diagnostic. Every `@syntax.Expr`
/// variant carries a `loc~` field.
fn const_init_loc(expr : @syntax.Expr) -> @basic.Location {
  match expr {
    Infix(loc~, ..) => loc
    Unary(loc~, ..) => loc
    Group(loc~, ..) => loc
    Ident(loc~, ..) => loc
    Constr(loc~, ..) => loc
    Constant(loc~, ..) => loc
    Apply(loc~, ..) => loc
    DotApply(loc~, ..) => loc
    Array(loc~, ..) => loc
    Tuple(loc~, ..) => loc
    If(loc~, ..) => loc
    While(loc~, ..) => loc
    For(loc~, ..) => loc
    Function(loc~, ..) => loc
    Let(loc~, ..) => loc
    LetFn(loc~, ..) => loc
    LetAnd(loc~, ..) => loc
    Sequence(loc~, ..) => loc
    Match(loc~, ..) => loc
    Record(loc~, ..) => loc
    RecordUpdate(loc~, ..) => loc
    Field(loc~, ..) => loc
    ArrayGet(loc~, ..) => loc
    ArrayGetSlice(loc~, ..) => loc
    ArraySet(loc~, ..) => loc
    ArrayAugmentedSet(loc~, ..) => loc
    ArraySpread(loc~, ..) => loc
    ListComprehension(loc~, ..) => loc
    MultilineString(loc~, ..) => loc
    Interp(loc~, ..) => loc
    BytesInterp(loc~, ..) => loc
    Constraint(loc~, ..) => loc
    LabelledBlock(loc~, ..) => loc
    Is(loc~, ..) => loc
    RegexMatch(loc~, ..) => loc
    Defer(loc~, ..) => loc
    ErrDefer(loc~, ..) => loc
    Guard(loc~, ..) => loc
    As(loc~, ..) => loc
    Mutate(loc~, ..) => loc
    LexScan(loc~, ..) => loc
    Pipe(loc~, ..) => loc
    RevPipe(loc~, ..) => loc
    Assign(loc~, ..) => loc
    Return(loc~, ..) => loc
    Raise(loc~, ..) => loc
    Break(loc~, ..) => loc
    Continue(loc~, ..) => loc
    ForEach(loc~, ..) => loc
    Try(loc~, ..) => loc
    TryOperator(loc~, ..) => loc
    Map(loc~, ..) => loc
    LetMut(loc~, ..) => loc
    Quantifier(loc~, ..) => loc
    Implies(loc~, ..) => loc
    ProofAssert(loc~, ..) => loc
    ProofLet(loc~, ..) => loc
    Unit(loc~, ..) => loc
    _ =>
      // Remaining variants (`Hole`, `Method`, ...) do not reach
      // this diagnostic in practice; fall back to a synthetic
      // location at the start of the file.
      {
        start: { fname: "", lnum: 1, bol: 0, cnum: 1, },
        end: { fname: "", lnum: 1, bol: 0, cnum: 1, },
      }
  }
}

///|
/// Variant tag of a syntax `Expr` for the unsupported-construct
/// diagnostic.
fn expr_variant_name(expr : @syntax.Expr) -> String {
  match expr {
    Constant(..) => "Constant"
    Ident(..) => "Ident"
    Apply(..) => "Apply"
    Infix(..) => "Infix"
    Unary(..) => "Unary"
    Array(..) => "Array"
    ArraySpread(..) => "ArraySpread"
    ListComprehension(..) => "ListComprehension"
    ArrayGet(..) => "ArrayGet"
    ArrayGetSlice(..) => "ArrayGetSlice"
    ArraySet(..) => "ArraySet"
    ArrayAugmentedSet(..) => "ArrayAugmentedSet"
    MultilineString(..) => "MultilineString"
    Interp(..) => "Interp"
    BytesInterp(..) => "BytesInterp"
    Constraint(..) => "Constraint"
    Constr(..) => "Constr"
    LabelledBlock(..) => "LabelledBlock"
    While(..) => "While"
    Function(..) => "Function"
    If(..) => "If"
    Guard(..) => "Guard"
    Is(..) => "Is"
    RegexMatch(..) => "RegexMatch"
    Defer(..) => "Defer"
    ErrDefer(..) => "ErrDefer"
    LetFn(..) => "LetFn"
    LetAnd(..) => "LetAnd"
    Let(..) => "Let"
    Sequence(..) => "Sequence"
    Tuple(..) => "Tuple"
    Record(..) => "Record"
    RecordUpdate(..) => "RecordUpdate"
    Field(..) => "Field"
    Method(..) => "Method"
    DotApply(..) => "DotApply"
    As(..) => "As"
    Mutate(..) => "Mutate"
    Match(..) => "Match"
    LexScan(..) => "LexScan"
    LetMut(..) => "LetMut"
    Pipe(..) => "Pipe"
    RevPipe(..) => "RevPipe"
    Assign(..) => "Assign"
    Hole(..) => "Hole"
    Return(..) => "Return"
    Raise(..) => "Raise"
    Quantifier(..) => "Quantifier"
    Implies(..) => "Implies"
    ProofAssert(..) => "ProofAssert"
    ProofLet(..) => "ProofLet"
    Unit(..) => "Unit"
    Break(..) => "Break"
    Continue(..) => "Continue"
    For(..) => "For"
    ForEach(..) => "ForEach"
    Try(..) => "Try"
    TryOperator(..) => "TryOperator"
    Map(..) => "Map"
    Group(..) => "Group"
    TemplateWriting(..) => "TemplateWriting"
    StaticAssert(..) => "StaticAssert"
  }
}

///|
fn const_bare_name(name : String, ctx : ExtractCtx) -> String {
  match ctx.name_prefix {
    Some(alias_) => name.substring(start=alias_.length() + 2)
    None => name
  }
}

///|
/// Outcome of trying to fold a constant initializer. `UnresolvedRef`
/// means a sibling constant has not been folded yet (retry in
/// dependency order); `NotFoldable` means the initializer is not a
/// constant expression at all (a call, division, float arithmetic,
/// ...), which `fold_const_decls` rejects for `const` and degrades
/// to a global variable for `let`.
priv enum ConstFoldOutcome {
  Folded(SubExpr)
  UnresolvedRef
  NotFoldable
}

///|
/// Fold a constant initializer to a single literal `SubExpr`. The
/// accepted grammar is deliberately small: a literal (integer,
/// Int64, UInt, UInt64, Float, Double, Bool, Byte, Char, String,
/// Bytes), a unary `-`/`!` on a folded literal, `+`/`-`/`*` on two
/// folded integer literals (including `Int64`/`UInt`/`UInt64`),
/// `+` on two folded `String` literals (core allows string
/// concatenation in `const` initializers), and a reference to a
/// sibling constant already present in `folded` (its folded literal
/// is substituted, so `const B : Int = A + 2` folds to a single
/// literal once `A` has been folded). Anything else — function
/// calls, references to other constants not yet folded (`UnresolvedRef`
/// so `fold_const_decls` can retry in dependency order), division,
/// float arithmetic — is `NotFoldable`, so the folded value is always
/// a compile-time constant the typechecker can validate and lowering
/// can emit as an immediate. `folded` is keyed by the bare source
/// name, since initializers always spell sibling references with the
/// bare name regardless of `name_prefix`.
fn fold_const_expr_with_consts(
  expr : @syntax.Expr,
  ctx : ExtractCtx,
  folded : Map[String, SubExpr],
) -> ConstFoldOutcome raise FrontendError {
  match expr {
    Constant(c~, loc~) =>
      match c {
        Int(text) =>
          Folded(
            parse_plain_int_literal(text) catch {
              FrontendError(message) => raise error_at(loc, message)
            },
          )
        Int64(text) => {
          let value = parse_int64_literal(text) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          Folded(SInt64Lit(value))
        }
        UInt(text) => {
          let value = parse_uint_literal(text) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          Folded(SUIntLit(value))
        }
        UInt64(text) => {
          let value = parse_uint64_literal(text) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          Folded(SUInt64Lit(value))
        }
        Float(text) => {
          let value = parse_float_literal(text) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          Folded(SFloatLit(value))
        }
        Double(text) => {
          let value = parse_double_literal(text) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          Folded(SDoubleLit(value))
        }
        Bool(value) => Folded(SBoolLit(value))
        String(text) => Folded(SStringLit(decode_string_literal(text, loc)))
        Byte(text) => {
          let value = decode_byte_literal(text, loc) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          Folded(SByteLit(value))
        }
        Char(text) => {
          let value = decode_char_literal(text, loc) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          Folded(SCharLit(value))
        }
        Bytes(text) => {
          let bytes = decode_bytes_literal(text, loc) catch {
            FrontendError(message) => raise error_at(loc, message)
          }
          Folded(SBytesLit(bytes))
        }
        _ => NotFoldable
      }
    Unary(op~, expr~, ..) => {
      let op_name = extract_long_ident(op.name) catch {
        FrontendError(message) => raise error_at(op.loc, message)
      }
      match fold_const_expr_with_consts(expr, ctx, folded) {
        UnresolvedRef => UnresolvedRef
        NotFoldable => NotFoldable
        Folded(inner) =>
          match (op_name, inner) {
            ("-", SIntLit(value)) => Folded(SIntLit(-value))
            ("-", SIntWideLit(value)) => Folded(SIntWideLit(-value))
            ("-", SInt64Lit(value)) => Folded(SInt64Lit(-value))
            ("-", SUIntLit(value)) => Folded(SUIntLit(value))
            ("-", SUInt64Lit(value)) => Folded(SUInt64Lit(value))
            ("-", SFloatLit(value)) => Folded(SFloatLit(-value))
            ("-", SDoubleLit(value)) => Folded(SDoubleLit(-value))
            ("!", SBoolLit(value)) => Folded(SBoolLit(!value))
            _ => NotFoldable
          }
      }
    }
    Infix(op~, lhs~, rhs~, ..) => {
      let op_name = extract_long_ident(op.name) catch {
        FrontendError(message) => raise error_at(op.loc, message)
      }
      match fold_const_expr_with_consts(lhs, ctx, folded) {
        UnresolvedRef => UnresolvedRef
        NotFoldable => NotFoldable
        Folded(left) =>
          match fold_const_expr_with_consts(rhs, ctx, folded) {
            UnresolvedRef => UnresolvedRef
            NotFoldable => NotFoldable
            Folded(right) =>
              match (op_name, left, right) {
                ("+", SIntLit(a), SIntLit(b)) => Folded(SIntLit(a + b))
                ("-", SIntLit(a), SIntLit(b)) => Folded(SIntLit(a - b))
                ("*", SIntLit(a), SIntLit(b)) => Folded(SIntLit(a * b))
                ("+", SInt64Lit(a), SInt64Lit(b)) => Folded(SInt64Lit(a + b))
                ("-", SInt64Lit(a), SInt64Lit(b)) => Folded(SInt64Lit(a - b))
                ("*", SInt64Lit(a), SInt64Lit(b)) => Folded(SInt64Lit(a * b))
                ("+", SUIntLit(a), SUIntLit(b)) => Folded(SUIntLit(a + b))
                ("-", SUIntLit(a), SUIntLit(b)) => Folded(SUIntLit(a - b))
                ("*", SUIntLit(a), SUIntLit(b)) => Folded(SUIntLit(a * b))
                ("+", SUInt64Lit(a), SUInt64Lit(b)) => Folded(SUInt64Lit(a + b))
                ("-", SUInt64Lit(a), SUInt64Lit(b)) => Folded(SUInt64Lit(a - b))
                ("*", SUInt64Lit(a), SUInt64Lit(b)) => Folded(SUInt64Lit(a * b))
                ("+", SStringLit(a), SStringLit(b)) => Folded(SStringLit(a + b))
                _ => NotFoldable
              }
          }
      }
    }
    Group(expr~, ..) => fold_const_expr_with_consts(expr, ctx, folded)
    Array(exprs~, is_iter~, ..) =>
      if is_iter {
        NotFoldable
      } else {
        // A literal array of folded elements (`let crc32_s0 :
        // ReadOnlyArray[UInt32] = [ ... ]`) folds to an `SArrayLit`
        // like a scalar literal: the declaration then keeps the
        // folded-literal path instead of degrading to a global
        // variable, which counted array types cannot use (no
        // runtime root registration). Elements may reference
        // already-folded constants; an unresolved reference
        // defers the whole array, a non-foldable element (a call)
        // rejects it.
        let folded_elems : Array[SubExpr] = []
        for e in exprs.to_array() {
          match fold_const_expr_with_consts(e, ctx, folded) {
            Folded(v) => folded_elems.push(v)
            UnresolvedRef => return UnresolvedRef
            NotFoldable => return NotFoldable
          }
        }
        Folded(SArrayLit(folded_elems))
      }
    Ident(id~, ..) =>
      match id.name {
        Ident(name~) =>
          // A `using @pkg { NAME }` binding takes priority over a
          // local constant of the same spelling (as in
          // `resolve_value_name`): resolve it to the imported
          // package's mangled name, present in `folded` only once
          // the imported literal is seeded by
          // `fold_deferred_consts`; at extraction time the lookup
          // misses and the declaration defers.
          match using_bound_const_value(ctx, name, folded) {
            Some(value) => Folded(value)
            None =>
              match fold_const_ref(name, folded) {
                Some(value) => Folded(value)
                None => UnresolvedRef
              }
          }
        Dot(pkg~, id~) =>
          match fold_const_qualified_ref(pkg, id, folded) {
            Some(value) => Folded(value)
            None => UnresolvedRef
          }
        _ => UnresolvedRef
      }
    Constr(constr~, ..) =>
      match constr.extra_info {
        Package(pkg) =>
          match fold_const_qualified_ref(pkg, constr.name.name, folded) {
            Some(value) => Folded(value)
            None => UnresolvedRef
          }
        _ =>
          match using_bound_const_value(ctx, constr.name.name, folded) {
            Some(value) => Folded(value)
            None =>
              match fold_const_ref(constr.name.name, folded) {
                Some(value) => Folded(value)
                None => UnresolvedRef
              }
          }
      }
    _ => NotFoldable
  }
}

///|
/// Resolve a qualified constant reference (`@alias.NAME`) in a
/// constant initializer to the folded literal recorded under
/// `<alias>__<NAME>` in `folded`, or `None` when no such entry is
/// present (the imported package has not been resolved yet, or the
/// name is not a folded constant of that package). `folded` is
/// keyed by mangled name for imported constants (see
/// `fold_deferred_consts`), so this helper looks the reference up
/// by its mangled spelling regardless of the current package's
/// own prefix.
fn fold_const_qualified_ref(
  alias_ : String,
  name : String,
  folded : Map[String, SubExpr],
) -> SubExpr? {
  folded.get(imported_name(alias_, name))
}

///|
/// Resolve a bare name bound by a `using @pkg { NAME }` binding
/// (`NAME` or `NAME as NAME`) in a constant initializer to the
/// folded literal of the imported constant, keyed by mangled name
/// in `folded`; `None` when the name is not `using`-bound or the
/// imported literal is not (yet) in `folded`. Mirrors the using
/// priority of `resolve_value_name`: a binding naming a function
/// or variant is not a constant and stays unresolved here, so a
/// deferred initializer referencing it is rejected by
/// `fold_deferred_consts` rather than silently folded.
fn using_bound_const_value(
  ctx : ExtractCtx,
  name : String,
  folded : Map[String, SubExpr],
) -> SubExpr? {
  for using_ in ctx.usings {
    if using_.local_name == name {
      return folded.get(imported_name(using_.pkg_alias, using_.target_name))
    }
  }
  None
}

///|
/// Whether `expr` mentions a bare constant reference naming a
/// declaration in `remaining` (the not-yet-folded declarations of
/// `fold_const_decls`), i.e. a sibling constant that is itself
/// waiting on an imported package's literal. Only the bare
/// `Ident`/`Constr` spellings count: a sibling spelled through a
/// `using` binding is already covered by
/// `expr_has_cross_package_const_ref`.
fn expr_mentions_deferred(
  remaining : Array[(SubConstDecl, @syntax.Expr)],
  expr : @syntax.Expr,
  ctx : ExtractCtx,
) -> Bool {
  fn is_remaining(name : String) -> Bool {
    for (decl, _) in remaining {
      if const_bare_name(decl.name, ctx) == name {
        return true
      }
    }
    false
  }
  match expr {
    Ident(id~, ..) =>
      match id.name {
        Ident(name~) => is_remaining(name)
        _ => false
      }
    Constr(constr~, ..) => is_remaining(constr.name.name)
    Unary(expr~, ..) => expr_mentions_deferred(remaining, expr, ctx)
    Infix(lhs~, rhs~, ..) =>
      expr_mentions_deferred(remaining, lhs, ctx) ||
      expr_mentions_deferred(remaining, rhs, ctx)
    Group(expr~, ..) => expr_mentions_deferred(remaining, expr, ctx)
    _ => false
  }
}

///|
/// Whether `expr` mentions a constant reference that only becomes
/// resolvable after import resolution: a qualified `@alias.NAME`
/// reference (lowercase `Ident` `Dot` or uppercase `Constr`
/// `Package`) naming one of `ctx`'s imports, or a bare name bound
/// by a `using @pkg { NAME }` binding of `ctx`. Used by
/// `fold_const_decls` to defer a declaration (instead of rejecting
/// or degrading it) when its initializer depends on an imported
/// package's folded literal; `fold_deferred_consts` re-folds such
/// initializers once the imported surfaces are known. A
/// `@alias.NAME` naming an unimported package, or a `using` binding
/// that turns out to name a function or variant rather than a
/// constant, is not deferred here: it surfaces as the usual
/// `unknown` error when the deferred initializer is re-folded.
fn expr_has_cross_package_const_ref(
  expr : @syntax.Expr,
  ctx : ExtractCtx,
) -> Bool {
  fn is_imported_alias(alias_ : String) -> Bool {
    for imp in ctx.imports {
      if imp.alias_ == alias_ {
        return true
      }
    }
    false
  }
  match expr {
    Ident(id~, ..) =>
      match id.name {
        Dot(pkg~, ..) => is_imported_alias(pkg)
        Ident(name~) => using_binds_value(ctx, name)
        _ => false
      }
    Constr(constr~, ..) =>
      match constr.extra_info {
        Package(pkg) => is_imported_alias(pkg)
        // A bare uppercase name parses as `Constr`, not `Ident`:
        // a `using`-bound constant of an imported package.
        _ => using_binds_value(ctx, constr.name.name)
      }
    Unary(expr~, ..) => expr_has_cross_package_const_ref(expr, ctx)
    Infix(lhs~, rhs~, ..) =>
      expr_has_cross_package_const_ref(lhs, ctx) ||
      expr_has_cross_package_const_ref(rhs, ctx)
    Group(expr~, ..) => expr_has_cross_package_const_ref(expr, ctx)
    _ => false
  }
}

///|
/// Resolve a bare constant reference in a constant initializer to
/// the folded literal of a sibling constant already in `folded`, or
/// `None` when the name is not folded yet (the declaration is folded
/// later in dependency order, or the name is unknown). Qualified
/// spellings (`@alias.NAME`) never reach this helper: `fold_const_
/// expr_with_consts` only calls it for bare `Ident`/`Constr` names.
fn fold_const_ref(name : String, folded : Map[String, SubExpr]) -> SubExpr? {
  folded.get(name)
}

///|
/// The first bare/uppercase name in `expr` that is not yet in
/// `folded`, if any; used to name the dangling reference in the
/// cycle diagnostic. Only called when no declaration could be
/// folded, so every remaining declaration has at least one such
/// reference (or a non-foldable shape, in which case `None`).
fn first_unresolved_const_ref(
  expr : @syntax.Expr,
  folded : Map[String, SubExpr],
) -> String? {
  match expr {
    Ident(id~, ..) =>
      match id.name {
        Ident(name~) => if folded.contains(name) { None } else { Some(name) }
        Dot(pkg~, id~) =>
          if folded.contains(imported_name(pkg, id)) {
            None
          } else {
            Some(imported_name(pkg, id))
          }
        _ => None
      }
    Constr(constr~, ..) =>
      match constr.extra_info {
        Package(pkg) =>
          if folded.contains(imported_name(pkg, constr.name.name)) {
            None
          } else {
            Some(imported_name(pkg, constr.name.name))
          }
        _ =>
          if folded.contains(constr.name.name) {
            None
          } else {
            Some(constr.name.name)
          }
      }
    Unary(expr~, ..) => first_unresolved_const_ref(expr, folded)
    Infix(lhs~, rhs~, ..) =>
      match first_unresolved_const_ref(lhs, folded) {
        Some(name) => Some(name)
        None => first_unresolved_const_ref(rhs, folded)
      }
    Group(expr~, ..) => first_unresolved_const_ref(expr, folded)
    _ => None
  }
}

///|
/// Collect the `import` / `using` declarations of one source unit
/// into an `ExtractCtx`. A first pass over the parsed impls: only
/// `TopImport` and `TopUsing` are handled here; every other
/// declaration is extracted by `extract_program` afterwards.
/// `import { "path" @alias }` binds `alias` (default: last path
/// segment) to `path`; `import { "path" @alias* }` and `for "kind"`
/// imports are rejected. `using @alias { name }` / `{ name as
/// local }` binds a `Value` function name or a `Const` top-level
/// constant; `type`/`trait` usings are recorded separately. `pub
/// using` re-exports the named symbols through this package (see
/// `check_program_with_imports`); usings of unimported packages are
/// rejected. Duplicate aliases or local names are rejected.
fn collect_import_ctx(
  impls : Array[@syntax.Impl],
) -> ExtractCtx raise FrontendError {
  let imports : Array[SubImport] = []
  let usings : Array[SubUsing] = []
  let type_usings : Array[SubUsing] = []
  for impl_ in impls {
    match impl_ {
      TopImport(kind~, packages~, loc~) => {
        match kind {
          Some(k) =>
            raise error_at(
              loc,
              "imports with a 'for \"\{k}\"' clause are not supported in the subset",
            )
          None => ()
        }
        for pkg in packages.to_array() {
          let alias_ = match pkg.alias_ {
            Some(a) =>
              if a.starts_with("*") {
                raise error_at(
                  pkg.loc,
                  "star imports are not supported in the subset",
                )
              } else {
                a
              }
            None => {
              let segments = pkg.path.split("/").to_array()
              let last = segments[segments.length() - 1].to_owned()
              if last == "" {
                raise error_at(
                  pkg.loc,
                  "import path '\{pkg.path}' has no package name segment",
                )
              }
              last
            }
          }
          for existing in imports {
            if existing.alias_ == alias_ {
              raise error_at(
                pkg.loc,
                "duplicate import alias '\{alias_}' in the subset",
              )
            }
            if existing.path == pkg.path && existing.alias_ != alias_ {
              raise error_at(
                pkg.loc,
                "duplicate import of package '\{pkg.path}' in the subset",
              )
            }
          }
          imports.push({ path: pkg.path, alias_, })
        }
      }
      TopUsing(pkg~, names~, vis~, loc~) => {
        // `pub using` re-exports the named symbols through this
        // package (core re-export semantics: an importing package of
        // this package sees the re-exported `pub` symbols under this
        // package's alias, e.g. `@mid.DeepConst`); `priv using` is
        // not part of the subset. The visibility is recorded so
        // `check_program_with_imports` can re-export only `pub`
        // bindings.
        let is_pub_using = match vis {
          Default => false
          Pub(..) => true
          Priv(..) =>
            raise error_at(
              loc, "'priv using' declarations are not supported in the subset",
            )
        }
        let mut found = false
        for existing in imports {
          if existing.alias_ == pkg.name {
            found = true
          }
        }
        if !found {
          raise error_at(
            loc,
            "using of unimported package '\{pkg.name}' in the subset",
          )
        }
        for (target, using_kind) in names.to_array() {
          let local_name = target.binder.name
          let target_name = match target.target {
            Some(t) => t.name
            None => local_name
          }
          match using_kind {
            Value => {
              for existing in usings {
                if existing.local_name == local_name {
                  raise error_at(
                    loc,
                    "duplicate using name '\{local_name}' in the subset",
                  )
                }
              }
              usings.push({
                pkg_alias: pkg.name,
                local_name,
                target_name,
                is_pub_using,
              })
            }
            // `using @alias { type T }` / `{ trait Tr }` bring a
            // `pub` type/trait into scope under its bare name. The
            // rewrite happens at the type/construct sites, not at
            // extraction of function calls: bare `T` spellings in
            // annotations are left as-is and resolved against the
            // merged tables, so a `using`-bound type name is a
            // local alias for the mangled declaration. Type usings
            // are recorded separately (see `SubUsing`); they are
            // not bare-call bindings. A `pub using { type T }`
            // re-exports the type the same way.
            Type | Trait => {
              for existing in type_usings {
                if existing.pkg_alias == pkg.name &&
                  existing.target_name == target_name {
                  raise error_at(
                    loc,
                    "duplicate using of '\{target_name}' from package '\{pkg.name}' in the subset",
                  )
                }
              }
              type_usings.push({
                pkg_alias: pkg.name,
                local_name,
                target_name,
                is_pub_using,
              })
            }
          }
        }
      }
      _ => ()
    }
  }
  {
    imports,
    usings,
    type_usings,
    name_prefix: None,
    bound_names: [],
    current_receiver: Ref(None),
    current_receiver_param: Ref(None),
    continue_init_names: Ref(None),
    regex_counter: Ref(0),
    const_table: Map([]),
    local_funcs: [],
    local_traits: [],
    imported_traits: [],
    intrinsic_methods: Map([]),
    builtin_methods: Map([]),
    builtin_method_arities: Map([]),
    imported_methods: Map([]),
    type_aliases: Map([]),
    type_name_aliases: Map([]),
    imported_type_name_aliases: Map([]),
    valtype_tuples: Map([]),
    tuple_structs: Map([]),
    external_types: Map([]),
    imported_external_types: Map([]),
    imported_enum_decls: Map([]),
    enum_decls: Map([]),
    target: "native",
  }
}

///|
/// The internal (mangled) name for a function imported from
/// package `alias_`: `alias__name`. Single-package functions keep
/// their bare name, so imported names never collide with local
/// ones (namespace isolation) and monomorphized instances keep
/// the alias prefix (`alias__id__Int`).
fn imported_name(alias_ : String, name : String) -> String {
  alias_ + "__" + name
}

///|
/// The intrinsic name declared by a function's `#intrinsic("%name")`
/// attribute, when one is present and well-formed. Returns `None`
/// when no `#intrinsic` attribute is present; raises when an
/// `#intrinsic` attribute exists but does not carry exactly one
/// string payload (a malformed intrinsic is an error, never
/// silently ignored). Other attributes (`#alias`, `#owned`, ...)
/// are not the caller's concern here.

///|
/// `None` for a malformed `#intrinsic` attribute: the call-site
/// index must never raise, since a malformed intrinsic is rejected
/// when the declaration itself is extracted (the `TopFuncDef` arm
/// calls `intrinsic_attr_name`, which raises there).
fn intrinsic_attr_name_no_raise(fun_decl : @syntax.FunDecl) -> String? {
  intrinsic_attr_name(fun_decl) catch {
    _ => None
  }
}

///|
/// `None` for a malformed `type_name` (e.g. a qualified
/// receiver): the call-site index must never raise, since the
/// declaration itself is rejected when extracted.
fn intrinsic_receiver_name_no_raise(fun_decl : @syntax.FunDecl) -> String? {
  intrinsic_receiver_name(fun_decl) catch {
    _ => None
  }
}

///|
fn intrinsic_attr_name(
  fun_decl : @syntax.FunDecl,
) -> String? raise FrontendError {
  for attr in fun_decl.attrs.to_array() {
    match attr.name() {
      Some("intrinsic") => {
        match attr.parsed {
          Some(@attribute.Apply(_, props)) => {
            let props_arr = props.to_array()
            if props_arr.length() == 1 {
              match props_arr[0] {
                @attribute.Expr(@attribute.String(value)) => return Some(value)
                _ => ()
              }
            }
          }
          _ => ()
        }
        raise error_at(
          attr.loc,
          "#intrinsic attribute must carry exactly one string payload in the subset",
        )
      }
      _ => ()
    }
  }
  None
}

///|
/// Receiver type name of a method-style declaration
/// (`Array::length`, `String::unsafe_substring`), or `None` for a
/// plain function (`char_to_string`). Only bare `Ident` type names
/// are supported in the intrinsic subset.
fn intrinsic_receiver_name(
  fun_decl : @syntax.FunDecl,
) -> String? raise FrontendError {
  match fun_decl.type_name {
    None => None
    Some(type_name) =>
      match type_name.name {
        @syntax.Ident(name~) => Some(name)
        _ =>
          raise error_at(
            type_name.loc,
            "intrinsic declarations on qualified receiver types are not supported in the subset",
          )
      }
  }
}

///|
/// Extract the declared parameters of an intrinsic declaration as
/// `(name, Ty)` pairs. Intrinsic signatures use the core spellings
/// the ordinary `extract_params` rejects: labelled `start~` and
/// optional `end?` / `start~ = 0` parameters. The defaulted and
/// optional spellings are both plain `TyInt` parameters here: the
/// synthesized body spells the "absent" case as `None` for the
/// view helpers and the declared default is only ever used by the
/// user-facing call forms, which already have their own lowering.
fn extract_intrinsic_params(
  parameters : @list.List[@syntax.Parameter],
  type_params : Array[String],
  ctx : ExtractCtx,
) -> (Array[(String, Ty)], Array[SubParamKind]) raise FrontendError {
  let params : Array[(String, Ty)] = []
  let kinds : Array[SubParamKind] = []
  for param in parameters.to_array() {
    match param {
      @syntax.Optional(binder~, default~, ty~) => {
        extract_intrinsic_param(binder, ty, type_params, params, ctx)
        kinds.push(Optional(extract_expr(default, ctx)))
      }
      @syntax.Positional(binder~, ty~) => {
        extract_intrinsic_param(binder, ty, type_params, params, ctx)
        kinds.push(Positional)
      }
      @syntax.Labelled(binder~, ty~) => {
        extract_intrinsic_param(binder, ty, type_params, params, ctx)
        kinds.push(Labelled)
      }
      @syntax.QuestionOptional(binder~, ty~) => {
        extract_intrinsic_param(binder, ty, type_params, params, ctx)
        kinds.push(QuestionOptional)
      }
      @syntax.DiscardPositional(loc~, ..) =>
        raise error_at(
          loc, "discarded parameters are not supported in the subset",
        )
    }
  }
  (params, kinds)
}

///|
fn extract_intrinsic_param(
  binder : @syntax.Binder,
  ty : @syntax.Type?,
  type_params : Array[String],
  params : Array[(String, Ty)],
  ctx : ExtractCtx,
) -> Unit raise FrontendError {
  let param_ty = match ty {
    Some(ty) => extract_type(ty, type_params, ctx)
    None =>
      raise error_at(
        binder.loc,
        "intrinsic parameter '\{binder.name}' needs an explicit type annotation in the subset",
      )
  }
  if binder.name == "_" {
    raise error_at(
      binder.loc,
      "discarded parameter '_' is not supported in the subset",
    )
  }
  for pair in params {
    let (existing, _) = pair
    if existing == binder.name {
      raise error_at(binder.loc, "duplicate parameter '\{binder.name}'")
    }
  }
  params.push((binder.name, param_ty))
}

///|
/// Build the synthesized body for an A/B-class intrinsic from its
/// declared parameter names. `start`/`end` are the names of the
/// first labelled bound parameter and its optional companion, when
/// the declaration spells them (`start~` / `end?`); a required
/// `end~` (e.g. `unsafe_view`, `unsafe_substring`) is a third
/// positional parameter. The mapping is receiver-strict: the same
/// intrinsic name on the wrong receiver type (e.g. `%array.unsafe_get`
/// on `Array`, `%bytesview.get_opt` on `BytesView`) is rejected, as
/// is every C-class and unknown name.
fn intrinsic_body(
  intrinsic : String,
  receiver : String?,
  params : Array[(String, Ty)],
  param_kinds : Array[SubParamKind],
  loc : @basic.Location,
) -> SubExpr raise FrontendError {
  // The view families below take an `end? : Int32` third parameter
  // when the declaration spells one. `check_one_func` makes such a
  // parameter body-visible as `Option[Int]`, so the synthesized body
  // must unwrap it instead of feeding the `Option` straight to the
  // `Int` `end` slot of the view node. `make_view` centralises that:
  // for a `QuestionOptional` third parameter it matches on the
  // parameter, building the view with the unwrapped bound on `Some`
  // and with no bound on `None`; any other third-parameter kind
  // (a required `end~` on `unsafe_view`, or no third parameter at
  // all) passes through directly. `start` is `Optional` (defaulted),
  // which stays plain `Int` in the body, so it never needs this.
  fn make_view(build : (SubExpr?) -> SubExpr) -> SubExpr {
    match params.length() {
      3 =>
        match param_kinds.get(2) {
          Some(QuestionOptional) =>
            SMatch(SVar(params[2].0), [
              {
                pattern: SPConstr("Some", [SPBind("__intrinsic_end")], []),
                guard_: None,
                body: build(Some(SVar("__intrinsic_end"))),
              },
              {
                pattern: SPConstr("None", [], []),
                guard_: None,
                body: build(None),
              },
            ])
          _ => build(Some(SVar(params[2].0)))
        }
      _ => build(None)
    }
  }
  // `%char.to_string` is a plain function (`char_to_string`), not a
  // method: it has no receiver. Every other intrinsic is
  // method-style; a plain function with any other name is rejected
  // here (before the receiver requirement) so the error names the
  // intrinsic, not the missing receiver.
  if intrinsic == "%char.to_string" {
    match receiver {
      None => return SToString(SVar(params[0].0))
      Some(recv) =>
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is a plain function in the subset, found receiver '\{recv}'",
        )
    }
  }
  // Core `fixedarray_read_*` are plain functions (no `Type::`
  // prefix) sharing the `%bytes.unsafe_read_uint*` intrinsic names;
  // they take `FixedArray[Byte]` as an ordinary first argument.
  // Dispatch them here, before the method-style receiver check.
  match intrinsic {
    "%bytes.unsafe_read_uint16_le"
    | "%bytes.unsafe_read_uint16_be"
    | "%bytes.unsafe_read_uint32_le"
    | "%bytes.unsafe_read_uint32_be"
    | "%bytes.unsafe_read_uint64_le"
    | "%bytes.unsafe_read_uint64_be" =>
      match receiver {
        None =>
          return SBytesReadInt(
            SVar(params[0].0),
            SVar(params[1].0),
            bytes_int_kind(intrinsic),
          )
        _ => ()
      }
    _ => ()
  }
  // `%u64.mul_wide` is a plain function (core `builtin/uint64.mbt`
  // `uint64_mul_wide` and `crypto/ecdh/field_native.mbt`
  // `umul_wide`): no `Type::` receiver, and the result is the
  // declared two-field `{ lo, hi }` struct. The body is the
  // `%u64.mul_wide` primitive; `check_prim` validates the UInt64
  // operands and the struct return type.
  if intrinsic == "%u64.mul_wide" {
    match receiver {
      None =>
        return SPrim("%u64.mul_wide", params.map(fn(pair) { SVar(pair.0) }))
      Some(recv) =>
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is a plain function in the subset, found receiver '\{recv}'",
        )
    }
  }
  // The `%v128.*` SIMD intrinsics are plain functions (core
  // `builtin/simd.mbt`): no `Type::` receiver. A receiver present
  // is an error, like `%char.to_string`.
  if is_v128_intrinsic(intrinsic) {
    match receiver {
      None => return SV128(intrinsic, params.map(fn(pair) { SVar(pair.0) }))
      Some(recv) =>
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is a plain function in the subset, found receiver '\{recv}'",
        )
    }
  }
  let receiver_name = match receiver {
    Some(name) => name
    None =>
      raise error_at(
        loc,
        "unsupported intrinsic '\{intrinsic}': only the 36 A-class, 2 B-class, 13 C-class, 8 FixedArray blit-class, 24 bytes/unsafe-class and supported v128-class intrinsics are supported in the subset",
      )
  }
  let is_receiver = (name : String) => receiver_name == name
  match intrinsic {
    "%array.get" | "%arrayview.get" | "%mutarrayview.get" | "%bytesview.get" => {
      if !is_receiver("Array") &&
        !is_receiver("ArrayView") &&
        !is_receiver("MutArrayView") &&
        !is_receiver("BytesView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array, ArrayView, MutArrayView or BytesView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SIndexGet(SVar(params[0].0), SVar(params[1].0))
    }
    "%array.set" | "%mutarrayview.set" => {
      if !is_receiver("Array") && !is_receiver("MutArrayView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array or MutArrayView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SIndexSet(SVar(params[0].0), SVar(params[1].0), SVar(params[2].0), None)
    }
    "%array.length"
    | "%arrayview.length"
    | "%mutarrayview.length"
    | "%bytesview.length" => {
      if !is_receiver("Array") &&
        !is_receiver("ArrayView") &&
        !is_receiver("MutArrayView") &&
        !is_receiver("BytesView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array, ArrayView, MutArrayView or BytesView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SLength(SVar(params[0].0))
    }
    "%array.get_opt"
    | "%arrayview.get_opt"
    | "%bytes.get_opt"
    | "%fixedarray.get_opt" => {
      if !is_receiver("Array") &&
        !is_receiver("ArrayView") &&
        !is_receiver("Bytes") &&
        !is_receiver("FixedArray") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array, ArrayView, Bytes or FixedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
      SGet(SVar(params[0].0), SVar(params[1].0))
    }
    "%arrayview.unsafe_get"
    | "%mutarrayview.unsafe_get"
    | "%bytesview.unsafe_get" => {
      if !is_receiver("ArrayView") &&
        !is_receiver("MutArrayView") &&
        !is_receiver("BytesView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on ArrayView, MutArrayView or BytesView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SUnsafeGet(SVar(params[0].0), SVar(params[1].0))
    }
    "%mutarrayview.unsafe_set" => {
      if !is_receiver("MutArrayView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on MutArrayView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SUnsafeSet(SVar(params[0].0), SVar(params[1].0), SVar(params[2].0))
    }
    "%array.view"
    | "%arrayview.view"
    | "%fixedarray.view"
    | "%mutarrayview.view" => {
      if !is_receiver("Array") &&
        !is_receiver("ArrayView") &&
        !is_receiver("FixedArray") &&
        !is_receiver("MutArrayView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array, ArrayView, FixedArray or MutArrayView in the subset, found receiver '\{receiver_name}'",
        )
      }
      make_view(end => {
        SExactView(SVar(params[0].0), Some(SVar(params[1].0)), end)
      })
    }
    "%array.view_opt"
    | "%arrayview.view_opt"
    | "%bytes.view_opt"
    | "%bytesview.view_opt"
    | "%fixedarray.view_opt" => {
      if !is_receiver("Array") &&
        !is_receiver("ArrayView") &&
        !is_receiver("Bytes") &&
        !is_receiver("BytesView") &&
        !is_receiver("FixedArray") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array, ArrayView, Bytes, BytesView or FixedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
      make_view(end => SGetView(SVar(params[0].0), Some(SVar(params[1].0)), end))
    }
    "%array.clamped_view"
    | "%arrayview.clamped_view"
    | "%fixedarray.clamped_view"
    | "%mutarrayview.clamped_view" => {
      if !is_receiver("Array") &&
        !is_receiver("ArrayView") &&
        !is_receiver("FixedArray") &&
        !is_receiver("MutArrayView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array, ArrayView, FixedArray or MutArrayView in the subset, found receiver '\{receiver_name}'",
        )
      }
      make_view(end => {
        SClampedView(SVar(params[0].0), Some(SVar(params[1].0)), end)
      })
    }
    "%array.mut_view" | "%mutarrayview.mut_view" => {
      if !is_receiver("Array") && !is_receiver("MutArrayView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array or MutArrayView in the subset, found receiver '\{receiver_name}'",
        )
      }
      make_view(end => {
        SMutArrayView(SVar(params[0].0), Some(SVar(params[1].0)), end)
      })
    }
    "%fixedarray.mut_view" => {
      // Core `FixedArray::mut_view(start~, end?)`: writable
      // `MutArrayView[T]` into the fixed array; shares the
      // `SMutArrayView` form with `%array.mut_view` (the source is
      // a headed container, so lowering transfers its fresh owned
      // reference exactly like `Array`).
      if !is_receiver("FixedArray") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on FixedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
      make_view(end => {
        SMutArrayView(SVar(params[0].0), Some(SVar(params[1].0)), end)
      })
    }
    "%string.view" | "%stringview.view" => {
      // Core `String::exact_view` / `StringView::exact_view`:
      // bounds-checked `StringView` with surrogate-pair rejection
      // at the cut; shares the `SExactView` form with the array
      // views (typecheck/lowering dispatch on the receiver).
      if !is_receiver("String") && !is_receiver("StringView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on String or StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
      make_view(end => {
        SExactView(SVar(params[0].0), Some(SVar(params[1].0)), end)
      })
    }
    "%string.clamped_view" | "%stringview.clamped_view" => {
      // Core `String::clamped_view` / `StringView::clamped_view`:
      // total clamping view with surrogate-pair snapping inward;
      // shares the `SClampedView` form with the array views
      // (typecheck/lowering dispatch on the receiver).
      if !is_receiver("String") && !is_receiver("StringView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on String or StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
      make_view(end => {
        SClampedView(SVar(params[0].0), Some(SVar(params[1].0)), end)
      })
    }
    "%arrayview.unsafe_view" | "%mutarrayview.unsafe_view" => {
      if !is_receiver("ArrayView") && !is_receiver("MutArrayView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on ArrayView or MutArrayView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SUnsafeView(SVar(params[0].0), SVar(params[1].0), SVar(params[2].0))
    }
    "%string.substring" => {
      if !is_receiver("String") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on String in the subset, found receiver '\{receiver_name}'",
        )
      }
      SSubstring(SVar(params[0].0), SVar(params[1].0), Some(SVar(params[2].0)))
    }
    "%f64.to_string" => {
      if !is_receiver("Double") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Double in the subset, found receiver '\{receiver_name}'",
        )
      }
      SToString(SVar(params[0].0))
    }
    "%string.unsafe_range_equal" => {
      if !is_receiver("String") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on String in the subset, found receiver '\{receiver_name}'",
        )
      }
      SStringRangeEqual(
        SVar(params[0].0),
        SVar(params[1].0),
        SVar(params[2].0),
        SVar(params[3].0),
        SVar(params[4].0),
      )
    }
    "%stringview.get" => {
      // Core `StringView::at`: bounds-checked code-unit read.
      if !is_receiver("StringView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SIndexGet(SVar(params[0].0), SVar(params[1].0))
    }
    "%stringview.length" => {
      if !is_receiver("StringView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SLength(SVar(params[0].0))
    }
    "%stringview.unsafe_get" => {
      if !is_receiver("StringView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SUnsafeGet(SVar(params[0].0), SVar(params[1].0))
    }
    "%string.get_opt" | "%stringview.get_opt" => {
      // Core `String::get` / `StringView::get`: `UInt16?` code-unit
      // read, `None` out of bounds.
      if !is_receiver("String") && !is_receiver("StringView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on String or StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SGet(SVar(params[0].0), SVar(params[1].0))
    }
    "%string.view_opt" | "%stringview.view_opt" => {
      // Core `String::get_view` / `StringView::get_view`: `StringView?`
      // sub-window with trailing-surrogate rejection at the cut.
      if !is_receiver("String") && !is_receiver("StringView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on String or StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
      make_view(end => SGetView(SVar(params[0].0), Some(SVar(params[1].0)), end))
    }
    "%string.code_units" | "%stringview.code_units" => {
      if !is_receiver("String") && !is_receiver("StringView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on String or StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SStringCodeUnits(SVar(params[0].0))
    }
    "%stringview.code_unit_iter" => {
      if !is_receiver("StringView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SStringViewIter(SVar(params[0].0))
    }
    "%bytesview.rev_iter" => {
      // Core `BytesView::rev_iter` (core `builtin/bytesview.mbt`):
      // the chain-root intrinsic spelling of the ordinary
      // `.rev_iter()` method. Desugared to the same `SIterRev`
      // node the dot spelling produces, so typecheck/lowering
      // (including the `ResByte` `i8` payload pull) are shared;
      // the intrinsic declaration itself becomes an Iter-returning
      // chain root via `intrinsic_receiver`.
      if !is_receiver("BytesView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on BytesView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SIterRev(SVar(params[0].0))
    }
    "%readonlyarray.get_opt" => {
      if !is_receiver("ReadOnlyArray") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on ReadOnlyArray in the subset, found receiver '\{receiver_name}'",
        )
      }
      SGet(SVar(params[0].0), SVar(params[1].0))
    }
    "%readonlyarray.view" => {
      if !is_receiver("ReadOnlyArray") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on ReadOnlyArray in the subset, found receiver '\{receiver_name}'",
        )
      }
      make_view(end => {
        SExactView(SVar(params[0].0), Some(SVar(params[1].0)), end)
      })
    }
    "%readonlyarray.view_opt" => {
      if !is_receiver("ReadOnlyArray") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on ReadOnlyArray in the subset, found receiver '\{receiver_name}'",
        )
      }
      make_view(end => SGetView(SVar(params[0].0), Some(SVar(params[1].0)), end))
    }
    "%readonlyarray.clamped_view" => {
      if !is_receiver("ReadOnlyArray") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on ReadOnlyArray in the subset, found receiver '\{receiver_name}'",
        )
      }
      make_view(end => {
        SClampedView(SVar(params[0].0), Some(SVar(params[1].0)), end)
      })
    }
    "%fixedarray.fill" => {
      // Core `FixedArray::unchecked_fill(self, start, value, len)`
      // and `UninitializedArray::unchecked_fill`: ranged fill.
      if !is_receiver("FixedArray") && !is_receiver("UninitializedArray") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on FixedArray or UninitializedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
      SFixedArrayFill(
        SVar(params[0].0),
        SVar(params[1].0),
        SVar(params[2].0),
        SVar(params[3].0),
      )
    }
    "%fixedarray.copy" => {
      // Core `FixedArray::unsafe_blit(dst, dst_offset, src,
      // src_offset, len)` and `UninitializedArray::unsafe_blit_fixed`
      // (same parameter order).
      if !is_receiver("FixedArray") && !is_receiver("UninitializedArray") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on FixedArray or UninitializedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
      SFixedArrayCopy(
        SVar(params[0].0),
        SVar(params[1].0),
        SVar(params[2].0),
        SVar(params[3].0),
        SVar(params[4].0),
      )
    }
    "%fixedarray.make_with_blit" => {
      // Core `UninitializedArray::unsafe_make_and_blit(src,
      // allocate_len, src_offset, dst_offset, blit_len)` and
      // `unsafe_make_and_blit_from_fixed` (same parameter order).
      if !is_receiver("UninitializedArray") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on UninitializedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
      SUninitMakeWithBlit(
        SVar(params[0].0),
        SVar(params[1].0),
        SVar(params[2].0),
        SVar(params[3].0),
        SVar(params[4].0),
      )
    }
    "%fixedarray.make_with_init_blit" => {
      // Core `UninitializedArray::unsafe_make_and_blit_with_init(src,
      // allocate_len, init, src_offset, dst_offset, blit_len)` and
      // `FixedArray::unsafe_make_and_blit` (same parameter order).
      if !is_receiver("UninitializedArray") && !is_receiver("FixedArray") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on FixedArray or UninitializedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
      SUninitMakeWithInitBlit(
        SVar(params[0].0),
        SVar(params[1].0),
        SVar(params[2].0),
        SVar(params[3].0),
        SVar(params[4].0),
        SVar(params[5].0),
      )
    }
    "%bytes.unsafe_read_uint16_le"
    | "%bytes.unsafe_read_uint16_be"
    | "%bytes.unsafe_read_uint32_le"
    | "%bytes.unsafe_read_uint32_be"
    | "%bytes.unsafe_read_uint64_le"
    | "%bytes.unsafe_read_uint64_be" => {
      // Core `Bytes::unsafe_read_uint*` (public) and the private
      // `fixedarray_read_*` on `FixedArray[Byte]` share these
      // intrinsic names; both payloads are `i8` buffers.
      if !is_receiver("Bytes") && !is_receiver("FixedArray") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Bytes or FixedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
      SBytesReadInt(
        SVar(params[0].0),
        SVar(params[1].0),
        bytes_int_kind(intrinsic),
      )
    }
    "%bytes.unsafe_write_uint16_le"
    | "%bytes.unsafe_write_uint16_be"
    | "%bytes.unsafe_write_uint32_le"
    | "%bytes.unsafe_write_uint32_be"
    | "%bytes.unsafe_write_uint64_le"
    | "%bytes.unsafe_write_uint64_be" => {
      // Core writes take `FixedArray[Byte]` (Bytes is immutable);
      // a `Bytes` receiver is rejected here.
      if !is_receiver("FixedArray") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on FixedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
      SBytesWriteInt(
        SVar(params[0].0),
        SVar(params[1].0),
        SVar(params[2].0),
        bytes_int_kind(intrinsic),
      )
    }
    "%bytes.unsafe_range_equal" => {
      if !is_receiver("Bytes") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Bytes in the subset, found receiver '\{receiver_name}'",
        )
      }
      SBytesRangeEqual(
        SVar(params[0].0),
        SVar(params[1].0),
        SVar(params[2].0),
        SVar(params[3].0),
        SVar(params[4].0),
      )
    }
    "%bytesview.get_opt" => {
      // Core `BytesView::get` -> `Byte?`; shares the `SGet` form
      // with the other `get_opt` intrinsics.
      if !is_receiver("BytesView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on BytesView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SGet(SVar(params[0].0), SVar(params[1].0))
    }
    "%bytes.view" | "%bytesview.view" => {
      // Core `Bytes::exact_view` / `BytesView::exact_view`: same
      // bounds-checked `SExactView` form as the array views.
      if !is_receiver("Bytes") && !is_receiver("BytesView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Bytes or BytesView in the subset, found receiver '\{receiver_name}'",
        )
      }
      make_view(end => {
        SExactView(SVar(params[0].0), Some(SVar(params[1].0)), end)
      })
    }
    "%bytes.clamped_view" | "%bytesview.clamped_view" => {
      if !is_receiver("Bytes") && !is_receiver("BytesView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Bytes or BytesView in the subset, found receiver '\{receiver_name}'",
        )
      }
      make_view(end => {
        SClampedView(SVar(params[0].0), Some(SVar(params[1].0)), end)
      })
    }
    "%bytesview.unsafe_view" => {
      if !is_receiver("BytesView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on BytesView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SUnsafeView(SVar(params[0].0), SVar(params[1].0), SVar(params[2].0))
    }
    "%array.unsafe_get" => {
      // Core `Array::unsafe_get`: shares the `SUnsafeGet` form;
      // bounds are relative to the container itself.
      if !is_receiver("Array") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array in the subset, found receiver '\{receiver_name}'",
        )
      }
      SUnsafeGet(SVar(params[0].0), SVar(params[1].0))
    }
    "%array.unsafe_set" => {
      if !is_receiver("Array") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array in the subset, found receiver '\{receiver_name}'",
        )
      }
      SUnsafeSet(SVar(params[0].0), SVar(params[1].0), SVar(params[2].0))
    }
    "%array.unsafe_view" => {
      // Core `Array::unsafe_view`: bounds relative to the
      // container; shares the `SUnsafeView` form.
      if !is_receiver("Array") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array in the subset, found receiver '\{receiver_name}'",
        )
      }
      SUnsafeView(SVar(params[0].0), SVar(params[1].0), SVar(params[2].0))
    }
    "%array.unsafe_mut_view" | "%mutarrayview.unsafe_mut_view" => {
      if !is_receiver("Array") && !is_receiver("MutArrayView") {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array or MutArrayView in the subset, found receiver '\{receiver_name}'",
        )
      }
      SUnsafeMutView(SVar(params[0].0), SVar(params[1].0), SVar(params[2].0))
    }
    _ =>
      raise error_at(
        loc,
        "unsupported intrinsic '\{intrinsic}' on receiver '\{receiver_name}': only the 36 A-class, 2 B-class, 13 C-class, 8 FixedArray blit-class, 24 bytes/unsafe-class and supported v128-class intrinsics are supported in the subset",
      )
  }
}

///|
/// Whether `intrinsic` is one of the supported `%v128.*` SIMD
/// names. Delegates to the signature table in `v128_table.mbt`
/// (the 17 #436 names plus the 92 #491 batch-1 names).
fn is_v128_intrinsic(intrinsic : String) -> Bool {
  v128_spec(intrinsic) is Some(_)
}

///|
/// Width/byte-order kind of a `%bytes.unsafe_read_uint*` /
/// `%bytes.unsafe_write_uint*` intrinsic name (`"16le"`, `"32be"`,
/// ...), used by `SBytesReadInt` / `SBytesWriteInt` to pick the
/// runtime helper.
fn bytes_int_kind(intrinsic : String) -> String {
  match intrinsic {
    "%bytes.unsafe_read_uint16_le" | "%bytes.unsafe_write_uint16_le" => "16le"
    "%bytes.unsafe_read_uint16_be" | "%bytes.unsafe_write_uint16_be" => "16be"
    "%bytes.unsafe_read_uint32_le" | "%bytes.unsafe_write_uint32_le" => "32le"
    "%bytes.unsafe_read_uint32_be" | "%bytes.unsafe_write_uint32_be" => "32be"
    "%bytes.unsafe_read_uint64_le" | "%bytes.unsafe_write_uint64_le" => "64le"
    _ => "64be"
  }
}

///|
/// Synthesize the `SubFunc` for a `#intrinsic` declaration whose
/// name is in the A/B tables, mapping it to the equivalent subset
/// expression form. The fallback body in the source is never
/// extracted (it references fields like `self.len` the subset
/// cannot represent). Unknown and C-class names are rejected with
/// the literal intrinsic name.
fn extract_intrinsic_fallback_body(
  expr : @syntax.Expr,
  params : Array[(String, Ty)],
  ctx : ExtractCtx,
) -> SubExpr raise FrontendError {
  for (param_name, _) in params {
    ctx.bound_names.push(param_name)
  }
  let body_expr = extract_expr(expr, ctx)
  let mut i = 0
  while i < params.length() {
    let _ = ctx.bound_names.pop()
    i = i + 1
  }
  body_expr
}

///|
fn extract_intrinsic_fun(
  fun_decl : @syntax.FunDecl,
  decl_body : @syntax.DeclBody,
  intrinsic : String,
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> SubFunc raise FrontendError {
  let receiver = intrinsic_receiver_name(fun_decl)
  check_attrs_accepted(
    fun_decl.attrs,
    "function '\{fun_decl.name.name}'",
    fun_decl.loc,
  )
  let (type_params, constraints) = extract_quantifiers(
    fun_decl.quantifiers,
    fun_decl.loc,
    ctx,
  )
  let (params, param_kinds) = match fun_decl.decl_params {
    Some(parameter_list) =>
      extract_intrinsic_params(parameter_list, type_params, ctx)
    None => ([], [])
  }
  // Fallback-body intrinsics: a declaration carrying a real
  // `DeclBody` is a portable reference implementation of the
  // intrinsic (core's `encoding/utf8` decoders and encoders —
  // `%utf16.len_from_utf8`, `%utf8.decode_into_utf16`,
  // `%utf8.decode_lossy_into_utf16`, `%utf8.len_from_utf16`,
  // `%utf8.encode_from_utf16`). The subset has no compiled
  // backend for those names, so the declared body is extracted
  // as an ordinary function and the `intrinsic` marker is kept
  // only for the dispatch checks below. Declarations without a
  // body (the `builtin` A/B/C families) keep the synthesized
  // mapping, and an unknown name with a body is still rejected
  // by `intrinsic_body`'s validation.
  let ret = intrinsic_return_type(
    intrinsic,
    receiver,
    params,
    fun_decl.loc,
    fun_decl,
    ctx,
  )
  let body = match decl_body {
    DeclBody(expr~) =>
      extract_intrinsic_fallback_body(expr, params, ctx)
    _ =>
      intrinsic_body(intrinsic, receiver, params, param_kinds, fun_decl.loc)
  }
  // Only chain-root (Iter-returning) intrinsics dispatch through
  // `builtin_methods`; see the `receiver` field below.
  let intrinsic_receiver : String? = match ret {
    TyIter(_) => receiver
    _ => None
  }
  {
    // Method-style intrinsics share bare names across receivers
    // (`Array::get` vs `ArrayView::get`), so the synthesized
    // function takes a qualified internal name; plain functions
    // (`char_to_string`) keep their bare name. Imported packages
    // take the alias prefix like ordinary functions.
    name: match ctx.name_prefix {
      Some(alias_) =>
        imported_name(
          alias_,
          match receiver {
            Some(recv) => recv + "::" + fun_decl.name.name
            None => fun_decl.name.name
          },
        )
      None =>
        match receiver {
          Some(recv) => recv + "::" + fun_decl.name.name
          None => fun_decl.name.name
        }
    },
    type_params,
    constraints,
    params,
    param_kinds,
    ret,
    err_ty: None,
    body: Some(body),
    is_pub: match fun_decl.vis {
      Pub(..) => true
      _ => false
    },
    intrinsic: Some(intrinsic),
    self_mutable: false,
    // Only chain-root intrinsics (Iter-returning, e.g.
    // `StringView::code_unit_iter`) dispatch through
    // `builtin_methods`: their synthesized body is consumed in
    // place by the iterator machinery. Other intrinsics keep
    // `receiver: None` so dot-notation calls keep going through
    // their synthesized bodies (`SToString` etc.) instead of
    // recursing into the declaration itself.
    receiver: intrinsic_receiver,
    extern_symbol: None,
    is_async: false,
    nocancel_: false,
  }
}

///|
/// The inline `= "%name"` primitive stub of a `DeclStubs`, or `None`
/// when the stub is not the plain `Embedded(None, CodeString(name))`
/// form with a `%`-prefixed name (`extern "C"`/`"js"` language
/// stubs, `Import` two-string stubs and multiline embedded code keep
/// the ordinary rejection). `StringLiteral` is `String`, and the
/// parser keeps the raw literal text (`%i32_add` arrives verbatim).
fn inline_prim_name(stubs : @syntax.FuncStubs) -> String? {
  match stubs {
    @syntax.Embedded(language~, code~) =>
      match language {
        None =>
          match code {
            @syntax.CodeString(name) =>
              if name.starts_with("%") {
                Some(name)
              } else {
                None
              }
            _ => None
          }
        Some(_) => None
      }
    _ => None
  }
}

///|
/// The C symbol of an `extern "C" fn ... = "symbol"` stub, or
/// `None` for any other stub shape. Only the plain
/// `Embedded("C", CodeString(symbol))` form qualifies: `"js"`
/// stubs, `Import` two-string stubs and multiline embedded code
/// keep the ordinary rejection. The symbol is taken verbatim —
/// the parser keeps the raw literal text (`"fma"` arrives as
/// `fma`) — and the declaration lowers to a direct external
/// reference under exactly that name.
fn extern_c_symbol(stubs : @syntax.FuncStubs) -> String? {
  match stubs {
    @syntax.Embedded(language~, code~) =>
      match language {
        Some("C") =>
          match code {
            @syntax.CodeString(symbol) => Some(symbol)
            _ => None
          }
        _ => None
      }
    _ => None
  }
}

///|
/// Whether `decl` is a payload-free enum whose variants all carry
/// explicit tags (`Platform { Linux = 0, ... }`): such an enum
/// crosses the C boundary as an `i32` of the tag, like the
/// scalar widths.
fn is_tagged_c_enum(decl : @syntax.TypeDecl?) -> Bool {
  match decl {
    Some(decl) =>
      match decl.components {
        Variant(constrs) | Error(EnumPayload(constrs)) => {
          let mut count = 0
          for constr in constrs.to_array() {
            match constr.tag {
              Some(_) if constr.args is None => ()
              _ => return false
            }
            count = count + 1
          }
          count != 0
        }
        _ => false
      }
    None => false
  }
}

///|
/// Whether an `extern "C"` parameter/return type crosses the C
/// boundary in this subset: the scalar widths (`Int`/`UInt`/
/// `Int16`/`UInt16`/`Byte`/`Char` -> `i32`, `Int64`/`UInt64` ->
/// `i64`, `Float` -> `f32`, `Double` -> `f64`, `Bool` -> `i1`,
/// `Unit` -> `void` on the return side), plus `#external`
/// abstract types (`TyExternal`, an opaque foreign handle
/// threaded as a raw `ptr` whose C representation is the
/// declaring package's business), plus the payload-buffer heap
/// types `Bytes`, `FixedArray[Byte]` and `String`, whose C
/// representation is the bare payload pointer (the call site
/// extracts it; see `extern_arg_value` in lower.mbt). Other
/// heap objects (containers, structs, enums, functions) and
/// generic/type parameters have no agreed C representation here,
/// so they are rejected explicitly instead of silently
/// miscompiling.
fn is_extern_c_scalar(ty : Ty, ctx : ExtractCtx) -> Bool {
  match ty {
    TyInt
    | TyUInt
    | TyInt16
    | TyUInt16
    | TyByte
    | TyChar
    | TyInt64
    | TyUInt64
    | TyFloat
    | TyDouble
    | TyBool
    | TyUnit => true
    TyExternal(name) =>
      ctx.external_types.contains(name) || ctx.imported_external_types.contains(name)
    TyBytes | TyString =>
      // Heap spellings whose payload is a plain C byte/word
      // buffer: `moonbit_bytes_t` / `moonbit_string_t` are raw
      // payload pointers in the runtime ABI, and the frontend's
      // heap objects already pass the payload pointer as their
      // value, so no call-site adaptation is needed.
      true
    TyFixedArray(elem) =>
      // Only `FixedArray[Byte]` (a byte buffer, same payload as
      // `Bytes`); other element types have no agreed C spelling.
      match elem {
        TyByte => true
        _ => false
      }
    TyStruct(name) if name.ends_with("__Ref") =>
      // A `Ref[T]` crosses as a pointer to its single `val`
      // field; the call site passes the field address (see
      // `extern_arg_value` in lower.mbt). The `__Ref` tail test
      // matches the monomorphized `ref__Ref__T` spelling.
      true
    TyNamed(name) if name.ends_with("__Ref") => true
    TyNamedArgs(name, _) if name.ends_with("__Ref") => true
    TyNamed(name) if name == "Ref" => true
    TyNamedArgs(name, _) if name == "Ref" => true
    TyEnum(name) =>
      is_tagged_c_enum(ctx.enum_decls.get(name)) ||
      is_tagged_c_enum(ctx.imported_enum_decls.get(name))
    // Extraction leaves named types as `TyNamed` (resolution to
    // `TyEnum` happens at typecheck); an imported enum is not in
    // this package's `enum_decls`, so the test only fires for
    // local declarations.
    TyNamed(name) =>
      is_tagged_c_enum(ctx.enum_decls.get(name)) ||
      is_tagged_c_enum(ctx.imported_enum_decls.get(name))
    _ => false
  }
}

///|
/// Reject an `extern "C"` declaration whose signature leaves the
/// scalar set. The diagnostic names the function and the
/// offending position so a core declaration needing a heap
/// representation (e.g. `extern "C" fn foo(s : String)`) fails
/// loudly at extraction rather than at link time.
fn check_extern_c_shape(
  name : String,
  params : Array[(String, Ty)],
  ret : Ty,
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> Unit raise FrontendError {
  for (param_name, param_ty) in params {
    if !is_extern_c_scalar(param_ty, ctx) {
      raise error_at(
        loc,
        "unsupported extern \"C\" shape for '\{name}': parameter '\{param_name}' has type \{ty_name(param_ty)} (only scalar, #external, Bytes, FixedArray[Byte] and String types cross the C boundary in the subset)",
      )
    }
  }
  if !is_extern_c_scalar(ret, ctx) {
    raise error_at(
      loc,
      "unsupported extern \"C\" shape for '\{name}': return type \{ty_name(ret)} (only scalar, #external, Bytes, FixedArray[Byte] and String types cross the C boundary in the subset)",
    )
  }
}

///|
/// The `Ty` of a builtin primitive self type by its core spelling
/// (`Int32`/`Int` -> `TyInt`, `UInt32`/`UInt` -> `TyUInt`, ...);
/// `None` for container spellings and non-primitive names.
fn prim_self_ty(name : String) -> Ty? {
  match name {
    "Bool" => Some(TyBool)
    "Byte" => Some(TyByte)
    "Char" => Some(TyChar)
    "Int" | "Int32" => Some(TyInt)
    "Int64" => Some(TyInt64)
    "UInt" | "UInt32" => Some(TyUInt)
    "UInt64" => Some(TyUInt64)
    "Int16" => Some(TyInt16)
    "UInt16" => Some(TyUInt16)
    "Float" => Some(TyFloat)
    "Double" => Some(TyDouble)
    // `String` is a builtin heap type, not a scalar primitive, but
    // its `Add`/`Eq` impls are inline primitives (`%string_add` /
    // `%string_eq`) handled by `check_prim` / lowering, so it is
    // accepted as an inline-primitive impl target.
    "String" => Some(TyString)
    // `Error` is an opaque builtin type, but its `ToJson` impl is
    // an inline primitive (`%error.to_json`), like `String`'s.
    "Error" => Some(TyError)
    _ => None
  }
}

///|
/// Extract an inline `fn ... = "%name"` primitive declaration as an
/// ordinary function whose body is `SPrim(name, [SVar...])` over the
/// declared parameters. The signature is the declared one (names
/// plus types, extracted by `extract_fun`); labelled/optional
/// parameters use `extract_intrinsic_params` like `#intrinsic`
/// declarations. The name must be in the family table
/// (`inline_prim_known`): unknown names raise
/// `unsupported inline primitive '%name'` here, never a synthesized
/// body.
fn extract_inline_prim_fun(
  fun_decl : @syntax.FunDecl,
  name : String,
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> SubFunc raise FrontendError {
  if !inline_prim_known(name) {
    raise error_at(loc, "unsupported inline primitive '\{name}' in the subset")
  }
  check_attrs_accepted(
    fun_decl.attrs,
    "function '\{fun_decl.name.name}'",
    fun_decl.loc,
  )
  let (type_params, constraints) = extract_quantifiers(
    fun_decl.quantifiers,
    fun_decl.loc,
    ctx,
  )
  let (params, param_kinds) = match fun_decl.decl_params {
    Some(parameter_list) =>
      extract_intrinsic_params(parameter_list, type_params, ctx)
    None => ([], [])
  }
  let ret = match fun_decl.return_type {
    Some(ty) => extract_type(ty, type_params, ctx)
    None => TyUnit
  }
  let recv = match fun_decl.type_name {
    Some(type_name) => builtin_receiver_name(type_name)
    None => None
  }
  // Materialize `Self` / `Self[...]` at every position of the
  // signature (parameters and return type) to the receiver's own
  // type, mirroring `extract_fun`: an inline primitive stub's
  // `self : Self` (core `SourceLoc::repr`) resolves only through
  // the known receiver. Without a receiver, `Self` stays
  // unresolved and typecheck rejects it.
  let params = match recv {
    Some(recv_) => {
      let rewritten : Array[(String, Ty)] = []
      for (param_name, param_ty) in params {
        rewritten.push((param_name, materialize_self_ty(param_ty, recv_, decl_type_prefix(ctx))))
      }
      rewritten
    }
    None => params
  }
  let ret = match recv {
    Some(recv_) => materialize_self_ty(ret, recv_, decl_type_prefix(ctx))
    None => ret
  }
  let args : Array[SubExpr] = []
  for pair in params {
    let (param_name, _) = pair
    args.push(SVar(param_name))
  }
  let bare_name = match recv {
    Some(recv) => recv + "::" + fun_decl.name.name
    None => fun_decl.name.name
  }
  {
    name: match ctx.name_prefix {
      Some(alias_) => imported_name(alias_, bare_name)
      None => bare_name
    },
    type_params,
    constraints,
    params,
    param_kinds,
    ret,
    err_ty: None,
    body: Some(SPrim(name, args)),
    is_pub: match fun_decl.vis {
      Pub(..) => true
      _ => false
    },
    // `intrinsic: Some(_)` only drives two behaviours in
    // typecheck: mut_env seeding for the receiver parameter (the
    // `SPrim` body never writes through it) and the generic
    // `Int` eager instantiation of #intrinsic declarations. Inline
    // primitives are ordinary functions (generic ones like
    // `fn[T] FixedArray::at` reach the same instantiation path as
    // user generics), so keep `None` here.
    intrinsic: None,
    self_mutable: false,
    // A `Type::method` inline primitive on a builtin receiver
    // registers for dot-call dispatch like an ordinary
    // `Type::method` (`check_builtin_method_call` requires the
    // first parameter to be the receiver, so associated inline
    // primitives such as `UInt32::trunc_double(val : Double)`
    // only ever resolve through the qualified spelling).
    receiver: recv,
    extern_symbol: None,
    is_async: fun_decl.is_async is Some(_),
    nocancel_: fun_decl.nocancel_ is Some(_),
  }
}

///|
/// Extract an `impl Trait for Primitive with fn m(...) = "%name"`
/// stub as a `SubImpl` whose body is `SPrim(name, [SVar...])`. The
/// impl method's parameters in core are unannotated (`self`,
/// `other`, `x`, `y`) and the return type is inherited from the
/// trait declaration (stored as `TyUnit`, like `extract_impl`'s
/// placeholder); the per-op table `prim_impl_sig` keyed on
/// (trait, method) supplies the parameter types relative to the
/// primitive self type. Impl-level type parameters are rejected
/// (no inline primitive is generic over its self type); the
/// method's quantifier is not present in core's primitive impls.
fn extract_inline_prim_impl(
  self_ty~ : @syntax.Type?,
  trait_~ : @syntax.TypeName,
  method_name~ : @syntax.Binder,
  quantifiers : @list.List[@syntax.TypeVarBinder],
  _method_quantifiers : @list.List[@syntax.TypeVarBinder],
  params~ : @list.List[@syntax.Parameter],
  ret_ty~ : @syntax.Type?,
  name : String,
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> SubImpl raise FrontendError {
  if !inline_prim_known(name) {
    raise error_at(loc, "unsupported inline primitive '\{name}' in the subset")
  }
  let (impl_type_params, _) = extract_quantifiers(quantifiers, loc, ctx)
  if impl_type_params.length() != 0 {
    raise error_at(
      loc,
      "generic impl of inline primitive '\{name}' is not supported in the subset",
    )
  }
  let self_ty = match self_ty {
    Some(ty) =>
      match ty {
        @syntax.Name(constr_id~, tys~, ..) =>
          match constr_id.id {
            Ident(name~) =>
              match tys.length() {
                0 =>
                  match prim_self_ty(name) {
                    Some(ty) => ty
                    None =>
                      raise error_at(
                        loc,
                        "inline primitive '\{name}' impl type must be a primitive type in the subset, got '\{name}'",
                      )
                  }
                _ =>
                  raise error_at(
                    loc,
                    "inline primitive '\{name}' impl type must be a primitive type in the subset",
                  )
              }
            _ =>
              raise error_at(
                loc,
                "inline primitive '\{name}' impl type must be a primitive type in the subset",
              )
          }
        _ =>
          raise error_at(
            loc,
            "inline primitive '\{name}' impl type must be a primitive type in the subset",
          )
      }
    None =>
      raise error_at(
        loc, "impl without a 'for' type is not supported in the subset",
      )
  }
  let trait_name = match trait_.name {
    Ident(name~) => prefix_trait_name(ctx, name)
    Dot(pkg~, id~) => resolve_qualified_name(ctx, pkg, id, trait_.loc)
    _ =>
      raise error_at(
        trait_.loc,
        "qualified trait name is not supported in the subset",
      )
  }
  let param_list = params.to_array()
  // A zero-parameter inline-primitive impl method is the
  // zero-argument trait shape (`impl Default for Bool with fn
  // default() = "%bool_default"`): the primitive is nullary and
  // there is no `self` parameter at all. `prim_impl_sig` returns
  // no rest types for `default` (and likewise for the other
  // zero-rest entries), so the arity check below still guards
  // every non-nullary op.
  let has_self_param = param_list.length() != 0
  // `prim_impl_sig` validates (trait, method) against the
  // primitive self type and returns the rest parameter types; the
  // declared names come from the source (unannotated).
  let rest_types = prim_impl_sig(trait_name, method_name.name, self_ty, loc)
  let rest : Array[(String, Ty)] = []
  let mut i = if has_self_param { 1 } else { 0 }
  while i < param_list.length() {
    match param_list[i] {
      @syntax.Positional(binder~, ty~) => {
        let _ = ty
        rest.push(
          (binder.name, rest_types[i - (if has_self_param { 1 } else { 0 })]),
        )
      }
      _ =>
        raise error_at(
          loc,
          "impl method '\{method_name.name}' parameters must be positional in the subset",
        )
    }
    i = i + 1
  }
  if rest.length() != rest_types.length() {
    raise error_at(
      loc,
      "impl method '\{method_name.name}' has \{rest.length()} parameter(s) after 'self', expected \{rest_types.length()}",
    )
  }
  let args : Array[SubExpr] = if has_self_param { [SVar("self")] } else { [] }
  for pair in rest {
    let (param_name, _) = pair
    args.push(SVar(param_name))
  }
  // The return type is resolved explicitly from the (trait,
  // method) pair (`prim_impl_ret`), not inherited from the trait
  // declaration: per-file builtin compiles may not have the
  // trait file in scope. A declared return type is ignored in
  // favour of the table (core's primitive impls all omit it).
  let _ = ret_ty
  let ret = prim_impl_ret(trait_name, method_name.name, self_ty, loc)
  {
    trait_name,
    self_ty,
    method: method_name.name,
    type_params: [],
    constraints: [],
    impl_type_params: [],
    impl_constraints: [],
    params: rest,
    ret,
    body: SPrim(name, args),
    is_prim: true,
    is_builtin: false,
    self_binder_name: "self",
    has_self_param,
    has_self: true,
    self_mutable: false,
    is_blanket: false,
    is_fact_only: false,
  }
}

///|
/// Whether `name` is in the inline-primitive family table
/// (`check_prim`'s dispatch in typecheck.mbt). Kept as an
/// explicit enumeration so extraction rejects unknown names with
/// the precise `unsupported inline primitive` diagnostic before
/// any signature work.
fn inline_prim_known(name : String) -> Bool {
  match name {
    "%identity"
    | "%ignore"
    | "%println"
    | "%eprintln"
    | "%bool_not"
    | "%bool_eq"
    | "%bool_compare"
    | "%bool_default"
    | "%char_to_int"
    | "%char_from_int"
    | "%char_eq"
    | "%char_compare"
    | "%char_default"
    | "%byte_to_int"
    | "%byte_to_u16"
    | "%byte_to_i16"
    | "%i64_to_i16"
    | "%i16_to_i64"
    | "%i16_to_i32"
    | "%i16_to_byte"
    | "%i32_neg"
    | "%i32_add"
    | "%i32_sub"
    | "%i32_mul"
    | "%i32_div"
    | "%i32_mod"
    | "%i32_lnot"
    | "%i32_land"
    | "%i32_lor"
    | "%i32_lxor"
    | "%i32_shl"
    | "%i32_shr"
    | "%i32_ctz"
    | "%i32_clz"
    | "%i32_popcnt"
    | "%i32_eq"
    | "%i32_ne"
    | "%i32_compare"
    | "%i32.lt"
    | "%i32.le"
    | "%i32.gt"
    | "%i32.ge"
    | "%i32_is_pos"
    | "%i32_is_neg"
    | "%i32_is_non_pos"
    | "%i32_is_non_neg"
    | "%i32_default"
    | "%i32_to_f64"
    | "%i32_to_i64"
    | "%i32_to_i16"
    | "%i32_to_byte"
    | "%i32_to_u16"
    | "%i32.to_u32_reinterpret"
    | "%i64_neg"
    | "%i64_add"
    | "%i64_sub"
    | "%i64_mul"
    | "%i64_div"
    | "%i64_mod"
    | "%i64_lnot"
    | "%i64_land"
    | "%i64_lor"
    | "%i64_lxor"
    | "%i64_shl"
    | "%i64_shr"
    | "%i64_ctz"
    | "%i64_clz"
    | "%i64_popcnt"
    | "%i64_eq"
    | "%i64_ne"
    | "%i64_compare"
    | "%i64.lt"
    | "%i64.le"
    | "%i64.gt"
    | "%i64.ge"
    | "%i64_default"
    | "%i64_to_i32"
    | "%i64_to_f64"
    | "%i64_to_f64_reinterpret"
    | "%i64_to_byte"
    | "%i64_to_u16"
    | "%i64_to_i16"
    | "%i64.to_u64_reinterpret"
    | "%u32.add"
    | "%u32.sub"
    | "%u32.mul"
    | "%u32.div"
    | "%u32.mod"
    | "%u32.eq"
    | "%u32.ne"
    | "%u32.compare"
    | "%u32.lt"
    | "%u32.le"
    | "%u32.gt"
    | "%u32.ge"
    | "%u32.bitand"
    | "%u32.bitor"
    | "%u32.bitxor"
    | "%u32.bitnot"
    | "%u32.shl"
    | "%u32.shr"
    | "%u32.clz"
    | "%u32.ctz"
    | "%u32.popcnt"
    | "%u32.to_u64"
    | "%u32.to_f64"
    | "%u32.to_i32_reinterpret"
    | "%u64.add"
    | "%u64.sub"
    | "%u64.mul"
    | "%u64.div"
    | "%u64.mod"
    | "%u64.eq"
    | "%u64.ne"
    | "%u64.compare"
    | "%u64.lt"
    | "%u64.le"
    | "%u64.gt"
    | "%u64.ge"
    | "%u64.bitand"
    | "%u64.bitor"
    | "%u64.bitxor"
    | "%u64.bitnot"
    | "%u64.shl"
    | "%u64.shr"
    | "%u64.clz"
    | "%u64.ctz"
    | "%u64.popcnt"
    | "%u64.to_f64"
    | "%u64.to_i32"
    | "%u64.to_u32"
    | "%u64.to_i64_reinterpret"
    | "%u16_to_i32"
    | "%u16_to_byte"
    | "%u16_to_i64"
    | "%f32.abs"
    | "%f32.sqrt"
    | "%f32.trunc"
    | "%f32.ceil"
    | "%f32.floor"
    | "%f32.neg"
    | "%f32.add"
    | "%f32.sub"
    | "%f32.mul"
    | "%f32.div"
    | "%f32.eq"
    | "%f32.ne"
    | "%f32.compare"
    | "%f32.lt"
    | "%f32.le"
    | "%f32.gt"
    | "%f32.ge"
    | "%f32.to_f64"
    | "%f64.to_f32"
    | "%i32.to_f32"
    | "%i64.to_f32"
    | "%u32.to_f32"
    | "%u64.to_f32"
    | "%f32.to_i32"
    | "%f32.to_i32_saturate"
    | "%f32.to_i32_reinterpret"
    | "%f32_default"
    | "%f32.is_nan"
    | "%f32.is_inf"
    | "%f32.is_pos_inf"
    | "%f32.is_neg_inf"
    | "%f32.is_finite"
    | "%f64.is_pos_inf"
    | "%f64.is_neg_inf"
    | "%f64.is_finite"
    | "%f64.abs"
    | "%f64.pow"
    | "%f64.is_inf"
    | "%f64.is_close"
    | "%f64_neg"
    | "%f64_add"
    | "%f64_sub"
    | "%f64_mul"
    | "%f64_div"
    | "%f64_sqrt"
    | "%f64_eq"
    | "%f64_ne"
    | "%f64_compare"
    | "%f64.lt"
    | "%f64.le"
    | "%f64.gt"
    | "%f64.ge"
    | "%f64_default"
    | "%f64_to_i32"
    | "%f64_to_i64"
    | "%f64_to_i32_saturate"
    | "%f64_to_i64_saturate"
    | "%f64.to_u32"
    | "%f64.to_u64"
    | "%f64.to_u32_saturate"
    | "%f64.to_u64_saturate"
    | "%f64_to_i64_reinterpret"
    | "%f32.abs"
    | "%f32.neg"
    | "%f32.add"
    | "%f32.sub"
    | "%f32.mul"
    | "%f32.div"
    | "%f32.sqrt"
    | "%f32.eq"
    | "%f32.ne"
    | "%f32.compare"
    | "%f32.lt"
    | "%f32.le"
    | "%f32.gt"
    | "%f32.ge"
    | "%f32.to_f64"
    | "%f32.to_i32"
    | "%f32.to_i32_reinterpret"
    | "%f32.to_i32_saturate"
    | "%i32.to_f32_reinterpret"
    | "%i32.to_f32"
    | "%byte.to_f32"
    | "%f64.to_f32"
    | "%u32.to_f32"
    | "%u64.to_f32"
    | "%i64.to_f32"
    | "%refeq"
    | "%string.unsafe_from_uint16_fixedarray"
    | "%bytes_get"
    | "%bytes.unsafe_get"
    | "%bytes_length"
    | "%bytes_make"
    | "%bytes.equal"
    | "%bytesview.bytes"
    | "%bytesview.start"
    | "%bytesview.end"
    | "%bytesview.make_view"
    | "%string_length"
    | "%string_get"
    | "%string.unsafe_get"
    | "%string_add"
    | "%string_eq"
    | "%fixedarray.get"
    | "%fixedarray.unsafe_get"
    | "%fixedarray.set"
    | "%fixedarray.unsafe_set"
    | "%fixedarray.length"
    | "%fixedarray.make"
    | "%fixedarray.make_uninit"
    | "%arrayview.buf"
    | "%arrayview.start"
    | "%arrayview.end"
    | "%arrayview.make_view"
    | "%stringview.str"
    | "%stringview.start"
    | "%stringview.end"
    | "%stringview.make"
    | "%lexmatch_input"
    | "%v128.make"
    | "%v128.lo"
    | "%v128.hi"
    | "%abort"
    | "%panic"
    | "%unsafe_is_unique_ref"
    | "%error.to_string"
    | "%error.to_repr"
    | "%error.to_json"
    | "%loc_to_string"
    | "%async.suspend"
    | "%async.run"
    | "%async.raise_cancellation_signal"
    | "%async.capture_cancellation" => true
    _ => false
  }
}

///|
/// The rest-parameter types of an `impl Trait for Primitive with
/// fn m(...) = "%name"` stub, keyed on (trait, method) and
/// validated against the primitive self type. Trait names arrive
/// already prefixed by `decl_type_prefix` for imported packages,
/// so the match strips the prefix by testing the last component:
/// bare names are the common case for the local package; the
/// comparison uses `ends_with` on `"." + method` style keys only
/// for trait matching, so an imported prefix cannot mask a wrong
/// trait. The self type is the primitive `Ty` itself (`TyInt`,
/// `TyInt64`, `TyUInt`, `TyUInt64`, `TyBool`, `TyChar`, `TyDouble`,
/// `TyUInt16`); an operation on the wrong self type (e.g. `Add`
/// for `Int32` spelled `%i64_add`) raises here.
fn prim_impl_sig(
  trait_name : String,
  method : String,
  self_ty : Ty,
  loc : @basic.Location,
) -> Array[Ty] raise FrontendError {
  // The trait name is the bare trait for the local package and
  // `alias__Add` style for imported packages (`decl_type_prefix`
  // prepends `alias + "__"`); compare the trailing segment.
  let mut base = trait_name
  let mut i = trait_name.length() - 2
  while i >= 0 {
    match (trait_name.get(i), trait_name.get(i + 1)) {
      (Some(95), Some(95)) => {
        base = trait_name.substring(start=i + 2)
        break
      }
      _ => ()
    }
    i = i - 1
  }
  let is_trait = (expected : String) => base == expected
  match (method, self_ty) {
    ("add", TyInt)
    | ("add", TyInt64)
    | ("add", TyUInt)
    | ("add", TyUInt64)
    | ("add", TyDouble)
    | ("add", TyFloat) if is_trait("Add") => [self_ty]
    ("sub", TyInt)
    | ("sub", TyInt64)
    | ("sub", TyUInt)
    | ("sub", TyUInt64)
    | ("sub", TyDouble)
    | ("sub", TyFloat) if is_trait("Sub") => [self_ty]
    ("mul", TyInt)
    | ("mul", TyInt64)
    | ("mul", TyUInt)
    | ("mul", TyUInt64)
    | ("mul", TyDouble)
    | ("mul", TyFloat) if is_trait("Mul") => [self_ty]
    ("div", TyInt)
    | ("div", TyInt64)
    | ("div", TyUInt)
    | ("div", TyUInt64)
    | ("div", TyDouble)
    | ("div", TyFloat) if is_trait("Div") => [self_ty]
    ("mod", TyInt) | ("mod", TyInt64) | ("mod", TyUInt) | ("mod", TyUInt64) if is_trait(
        "Mod",
      ) => [self_ty]
    ("neg", TyInt) | ("neg", TyInt64) | ("neg", TyDouble) | ("neg", TyFloat) if is_trait(
        "Neg",
      ) => []
    ("land", TyInt)
    | ("land", TyInt64)
    | ("land", TyUInt)
    | ("land", TyUInt64) if is_trait("BitAnd") => [self_ty]
    ("lor", TyInt) | ("lor", TyInt64) | ("lor", TyUInt) | ("lor", TyUInt64) if is_trait(
        "BitOr",
      ) => [self_ty]
    ("lxor", TyInt)
    | ("lxor", TyInt64)
    | ("lxor", TyUInt)
    | ("lxor", TyUInt64) if is_trait("BitXOr") => [self_ty]
    ("shl", TyInt) | ("shl", TyInt64) | ("shl", TyUInt) | ("shl", TyUInt64) if is_trait(
        "Shl",
      ) => [TyInt]
    ("shr", TyInt) | ("shr", TyInt64) | ("shr", TyUInt) | ("shr", TyUInt64) if is_trait(
        "Shr",
      ) => [TyInt]
    ("equal", TyInt)
    | ("equal", TyInt64)
    | ("equal", TyUInt)
    | ("equal", TyUInt64)
    | ("equal", TyDouble)
    | ("equal", TyFloat)
    | ("equal", TyBool)
    | ("equal", TyChar) if is_trait("Eq") => [self_ty]
    ("not_equal", TyInt)
    | ("not_equal", TyInt64)
    | ("not_equal", TyUInt)
    | ("not_equal", TyUInt64)
    | ("not_equal", TyDouble)
    | ("not_equal", TyFloat)
    | ("not_equal", TyChar) if is_trait("Eq") => [self_ty]
    ("compare", TyInt)
    | ("compare", TyInt64)
    | ("compare", TyUInt)
    | ("compare", TyUInt64)
    | ("compare", TyDouble)
    | ("compare", TyFloat)
    | ("compare", TyBool)
    | ("compare", TyChar) if is_trait("Compare") => [self_ty]
    ("lt", TyInt)
    | ("lt", TyInt64)
    | ("lt", TyUInt)
    | ("lt", TyUInt64)
    | ("lt", TyDouble)
    | ("lt", TyFloat)
    | ("lt", TyChar)
    | ("lt", TyUInt16) if is_trait("Compare") => [self_ty]
    ("le", TyInt)
    | ("le", TyInt64)
    | ("le", TyUInt)
    | ("le", TyUInt64)
    | ("le", TyDouble)
    | ("le", TyFloat)
    | ("le", TyChar)
    | ("le", TyUInt16) if is_trait("Compare") => [self_ty]
    ("gt", TyInt)
    | ("gt", TyInt64)
    | ("gt", TyUInt)
    | ("gt", TyUInt64)
    | ("gt", TyDouble)
    | ("gt", TyFloat)
    | ("gt", TyChar)
    | ("gt", TyUInt16) if is_trait("Compare") => [self_ty]
    ("ge", TyInt)
    | ("ge", TyInt64)
    | ("ge", TyUInt)
    | ("ge", TyUInt64)
    | ("ge", TyDouble)
    | ("ge", TyFloat)
    | ("ge", TyChar)
    | ("ge", TyUInt16) if is_trait("Compare") => [self_ty]
    ("default", TyInt)
    | ("default", TyInt64)
    | ("default", TyDouble)
    | ("default", TyBool)
    | ("default", TyChar) if is_trait("Default") => []
    ("to_json", TyError) if is_trait("ToJson") => []
    ("add", TyString) if is_trait("Add") => [TyString]
    ("equal", TyString) if is_trait("Eq") => [TyString]
    ("not_equal", TyString) if is_trait("Eq") => [TyString]
    _ =>
      raise error_at(
        loc,
        "inline primitive impl '\{trait_name}.\{method}' for \{ty_name(self_ty)} is not in the inline-primitive table",
      )
  }
}

///|
/// The return type of an `impl Trait for Primitive` inline-primitive
/// stub, resolved explicitly from (trait, method, self type) so
/// typecheck never has to inherit it from a trait declaration
/// (per-file builtin compiles may not have the trait file in
/// scope). Mirrors `prim_impl_sig`'s validation: the same
/// (method, self_ty) pairs, the same trait guards.
fn prim_impl_ret(
  trait_name : String,
  method : String,
  self_ty : Ty,
  loc : @basic.Location,
) -> Ty raise FrontendError {
  // Same trailing-segment comparison as `prim_impl_sig`.
  let mut base = trait_name
  let mut i = trait_name.length() - 2
  while i >= 0 {
    match (trait_name.get(i), trait_name.get(i + 1)) {
      (Some(95), Some(95)) => {
        base = trait_name.substring(start=i + 2)
        break
      }
      _ => ()
    }
    i = i - 1
  }
  let is_trait = (expected : String) => base == expected
  match (method, self_ty) {
    ("add", TyInt)
    | ("add", TyInt64)
    | ("add", TyUInt)
    | ("add", TyUInt64)
    | ("add", TyDouble)
    | ("add", TyFloat)
    | ("add", TyString) if is_trait("Add") => self_ty
    ("sub", TyInt)
    | ("sub", TyInt64)
    | ("sub", TyUInt)
    | ("sub", TyUInt64)
    | ("sub", TyDouble)
    | ("sub", TyFloat) if is_trait("Sub") => self_ty
    ("mul", TyInt)
    | ("mul", TyInt64)
    | ("mul", TyUInt)
    | ("mul", TyUInt64)
    | ("mul", TyDouble)
    | ("mul", TyFloat) if is_trait("Mul") => self_ty
    ("div", TyInt)
    | ("div", TyInt64)
    | ("div", TyUInt)
    | ("div", TyUInt64)
    | ("div", TyDouble)
    | ("div", TyFloat) if is_trait("Div") => self_ty
    ("mod", TyInt) | ("mod", TyInt64) | ("mod", TyUInt) | ("mod", TyUInt64) if is_trait(
        "Mod",
      ) => self_ty
    ("neg", TyInt) | ("neg", TyInt64) | ("neg", TyDouble) | ("neg", TyFloat) if is_trait(
        "Neg",
      ) => self_ty
    ("land", TyInt)
    | ("land", TyInt64)
    | ("land", TyUInt)
    | ("land", TyUInt64) if is_trait("BitAnd") => self_ty
    ("lor", TyInt) | ("lor", TyInt64) | ("lor", TyUInt) | ("lor", TyUInt64) if is_trait(
        "BitOr",
      ) => self_ty
    ("lxor", TyInt)
    | ("lxor", TyInt64)
    | ("lxor", TyUInt)
    | ("lxor", TyUInt64) if is_trait("BitXOr") => self_ty
    ("shl", TyInt) | ("shl", TyInt64) | ("shl", TyUInt) | ("shl", TyUInt64) if is_trait(
        "Shl",
      ) => self_ty
    ("shr", TyInt) | ("shr", TyInt64) | ("shr", TyUInt) | ("shr", TyUInt64) if is_trait(
        "Shr",
      ) => self_ty
    ("equal", TyInt)
    | ("equal", TyInt64)
    | ("equal", TyUInt)
    | ("equal", TyUInt64)
    | ("equal", TyDouble)
    | ("equal", TyFloat)
    | ("equal", TyBool)
    | ("equal", TyChar)
    | ("equal", TyString) if is_trait("Eq") => TyBool
    ("not_equal", TyInt)
    | ("not_equal", TyInt64)
    | ("not_equal", TyUInt)
    | ("not_equal", TyUInt64)
    | ("not_equal", TyDouble)
    | ("not_equal", TyFloat)
    | ("not_equal", TyChar)
    | ("not_equal", TyString) if is_trait("Eq") => TyBool
    ("compare", TyInt)
    | ("compare", TyInt64)
    | ("compare", TyUInt)
    | ("compare", TyUInt64)
    | ("compare", TyDouble)
    | ("compare", TyFloat)
    | ("compare", TyBool)
    | ("compare", TyChar) if is_trait("Compare") => TyInt
    ("lt", TyInt)
    | ("lt", TyInt64)
    | ("lt", TyUInt)
    | ("lt", TyUInt64)
    | ("lt", TyDouble)
    | ("lt", TyFloat)
    | ("lt", TyChar)
    | ("lt", TyUInt16) if is_trait("Compare") => TyBool
    ("le", TyInt)
    | ("le", TyInt64)
    | ("le", TyUInt)
    | ("le", TyUInt64)
    | ("le", TyDouble)
    | ("le", TyFloat)
    | ("le", TyChar)
    | ("le", TyUInt16) if is_trait("Compare") => TyBool
    ("gt", TyInt)
    | ("gt", TyInt64)
    | ("gt", TyUInt)
    | ("gt", TyUInt64)
    | ("gt", TyDouble)
    | ("gt", TyFloat)
    | ("gt", TyChar)
    | ("gt", TyUInt16) if is_trait("Compare") => TyBool
    ("ge", TyInt)
    | ("ge", TyInt64)
    | ("ge", TyUInt)
    | ("ge", TyUInt64)
    | ("ge", TyDouble)
    | ("ge", TyFloat)
    | ("ge", TyChar)
    | ("ge", TyUInt16) if is_trait("Compare") => TyBool
    ("default", TyInt)
    | ("default", TyInt64)
    | ("default", TyDouble)
    | ("default", TyBool)
    | ("default", TyChar) if is_trait("Default") => self_ty
    // The `Json` enum of the package declaring the impl (core
    // `json/to_json.mbt`): the opaque `Error` has no payload, so
    // the stub lowers to `String("Error")` (see `%error.to_json`).
    ("to_json", TyError) if is_trait("ToJson") => TyNamed("Json")
    _ =>
      raise error_at(
        loc,
        "inline primitive impl '\{trait_name}.\{method}' for \{ty_name(self_ty)} is not in the inline-primitive table",
      )
  }
}

///|
/// The declared return type of an A/B intrinsic, synthesized from
/// the mapping table (never extracted from the source spelling:
/// `Option[T]` is a `Type::Name` the extractor can build, but the
/// generic receiver's element type must be read from the receiver
/// parameter). Receiver-strict: a known name on the wrong receiver
/// is rejected here too, before the body mapping runs.
fn intrinsic_return_type(
  intrinsic : String,
  receiver : String?,
  params : Array[(String, Ty)],
  loc : @basic.Location,
  fun_decl : @syntax.FunDecl,
  ctx : ExtractCtx,
) -> Ty raise FrontendError {
  // `%char.to_string` is a plain function (no receiver); the
  // `fixedarray_read_*` helpers are plain functions too, sharing
  // the `%bytes.unsafe_read_uint*` intrinsic names. The body
  // mapping has already validated the name/receiver pair, so this
  // only dispatches.
  if intrinsic == "%char.to_string" {
    return TyString
  }
  // Fallback-body intrinsics (`encoding/utf8`'s `%utf16.*` /
  // `%utf8.*` family) declare their return type explicitly; the
  // body is extracted as an ordinary function, so the declared
  // type is the return type.
  if intrinsic == "%utf16.len_from_utf8" ||
    intrinsic == "%utf8.len_from_utf16" ||
    intrinsic == "%utf8.encode_from_utf16" ||
    intrinsic == "%utf8.decode_into_utf16" ||
    intrinsic == "%utf8.decode_lossy_into_utf16" {
    return match fun_decl.return_type {
      Some(ty) => extract_type(ty, [], ctx)
      None =>
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' needs an explicit return type in the subset",
        )
    }
  }
  // `%u64.mul_wide` is a plain function; its return type is the
  // declared two-field `{ lo, hi }` struct, extracted from the
  // declaration (`check_prim` resolves the `TyNamed` spelling
  // against the program's struct declarations).
  if intrinsic == "%u64.mul_wide" {
    match receiver {
      None => ()
      Some(recv) =>
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is a plain function in the subset, found receiver '\{recv}'",
        )
    }
    return match fun_decl.return_type {
      Some(ty) => extract_type(ty, [], ctx)
      None =>
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' needs an explicit return type in the subset",
        )
    }
  }
  // The `%v128.*` SIMD intrinsics are plain functions; the body
  // mapping has already validated the name and the absent
  // receiver. The return type comes from the signature table in
  // `v128_table.mbt` (the `load_i16x8` overload is distinguished
  // by argument type at typecheck).
  if is_v128_intrinsic(intrinsic) {
    match receiver {
      None => ()
      Some(recv) =>
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is a plain function in the subset, found receiver '\{recv}'",
        )
    }
    match v128_spec(intrinsic) {
      Some(spec) => return v128_ret_ty(spec.ret)
      None =>
        raise error_at(
          loc,
          "internal error: supported v128 intrinsic '\{intrinsic}' has no signature-table entry",
        )
    }
  }
  match intrinsic {
    "%bytes.unsafe_read_uint16_le" | "%bytes.unsafe_read_uint16_be" =>
      match receiver {
        None => return TyUInt16
        _ => ()
      }
    "%bytes.unsafe_read_uint32_le" | "%bytes.unsafe_read_uint32_be" =>
      match receiver {
        None => return TyUInt
        _ => ()
      }
    "%bytes.unsafe_read_uint64_le" | "%bytes.unsafe_read_uint64_be" =>
      match receiver {
        None => return TyUInt64
        _ => ()
      }
    _ => ()
  }
  let receiver_name = match receiver {
    Some(name) => name
    None =>
      raise error_at(
        loc,
        "intrinsic '\{intrinsic}' requires a method-style receiver in the subset",
      )
  }
  // Element / view type of the generic receiver (`Array[T]`,
  // `FixedArray[T]`, `ArrayView[T]`, `MutArrayView[T]`,
  // `ReadOnlyArray[T]`); `kind` selects the element itself,
  // `ArrayView[T]`, or `MutArrayView[T]`.
  fn elem_of(kind : String) -> Ty raise FrontendError {
    match params[0].1 {
      TyArray(t)
      | TyFixedArray(t)
      | TyArrayView(t)
      | TyMutArrayView(t)
      | TyReadOnlyArray(t)
      | TyUninitializedArray(t) =>
        if kind == "view" {
          TyArrayView(t)
        } else if kind == "mut_view" {
          TyMutArrayView(t)
        } else {
          t
        }
      other =>
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' receiver must be a generic array type in the subset, found \{ty_name(other)}",
        )
    }
  }
  match intrinsic {
    "%array.get" | "%arrayview.get" | "%mutarrayview.get" => elem_of("elem")
    "%bytesview.get" => TyByte
    "%array.set" | "%mutarrayview.set" => TyUnit
    "%array.length"
    | "%arrayview.length"
    | "%mutarrayview.length"
    | "%bytesview.length" => TyInt
    "%array.get_opt" | "%arrayview.get_opt" | "%fixedarray.get_opt" =>
      TyNamedArgs("Option", [elem_of("elem")])
    "%bytes.get_opt" => TyNamedArgs("Option", [TyByte])
    "%arrayview.unsafe_get" | "%mutarrayview.unsafe_get" => elem_of("elem")
    "%bytesview.unsafe_get" => TyByte
    "%mutarrayview.unsafe_set" => TyUnit
    "%array.view"
    | "%arrayview.view"
    | "%fixedarray.view"
    | "%mutarrayview.view" => elem_of("view")
    "%array.view_opt" | "%arrayview.view_opt" | "%fixedarray.view_opt" =>
      TyNamedArgs("Option", [elem_of("view")])
    "%bytes.view_opt" | "%bytesview.view_opt" =>
      TyNamedArgs("Option", [TyBytesView])
    "%string.view" | "%stringview.view" =>
      if receiver_name == "String" || receiver_name == "StringView" {
        TyStringView
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on String or StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%string.clamped_view" | "%stringview.clamped_view" =>
      if receiver_name == "String" || receiver_name == "StringView" {
        TyStringView
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on String or StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%array.clamped_view"
    | "%arrayview.clamped_view"
    | "%fixedarray.clamped_view"
    | "%mutarrayview.clamped_view" => elem_of("view")
    "%array.mut_view" | "%mutarrayview.mut_view" | "%fixedarray.mut_view" =>
      elem_of("mut_view")
    "%arrayview.unsafe_view" => elem_of("view")
    "%mutarrayview.unsafe_view" => elem_of("view")
    "%string.substring" =>
      if is_string_receiver(receiver) {
        TyString
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on String in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%f64.to_string" =>
      if is_double_receiver(receiver) {
        TyString
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Double in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%string.unsafe_range_equal" =>
      if is_string_receiver(receiver) {
        TyBool
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on String in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%stringview.get" | "%stringview.unsafe_get" =>
      if receiver_name == "StringView" {
        TyUInt16
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%stringview.length" =>
      if receiver_name == "StringView" {
        TyInt
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%string.get_opt" | "%stringview.get_opt" =>
      if receiver_name == "String" || receiver_name == "StringView" {
        TyNamedArgs("Option", [TyUInt16])
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on String or StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%string.view_opt" | "%stringview.view_opt" =>
      if receiver_name == "String" || receiver_name == "StringView" {
        TyNamedArgs("Option", [TyStringView])
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on String or StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%string.code_units" | "%stringview.code_units" =>
      if receiver_name == "String" || receiver_name == "StringView" {
        TyArrayView(TyUInt16)
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on String or StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%stringview.code_unit_iter" =>
      if receiver_name == "StringView" {
        TyIter(TyUInt16)
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on StringView in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%bytesview.rev_iter" =>
      if receiver_name == "BytesView" {
        TyIter(TyByte)
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on BytesView in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%readonlyarray.get_opt" =>
      if receiver_name == "ReadOnlyArray" {
        TyNamedArgs("Option", [elem_of("elem")])
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on ReadOnlyArray in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%readonlyarray.view" | "%readonlyarray.clamped_view" =>
      if receiver_name == "ReadOnlyArray" {
        elem_of("view")
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on ReadOnlyArray in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%readonlyarray.view_opt" =>
      if receiver_name == "ReadOnlyArray" {
        TyNamedArgs("Option", [elem_of("view")])
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on ReadOnlyArray in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%fixedarray.fill" | "%fixedarray.copy" =>
      if receiver_name == "FixedArray" || receiver_name == "UninitializedArray" {
        TyUnit
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on FixedArray or UninitializedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%fixedarray.make_with_blit" =>
      if receiver_name == "UninitializedArray" {
        TyUninitializedArray(elem_of("elem"))
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on UninitializedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%fixedarray.make_with_init_blit" =>
      if receiver_name == "UninitializedArray" {
        TyUninitializedArray(elem_of("elem"))
      } else if receiver_name == "FixedArray" {
        TyFixedArray(elem_of("elem"))
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on FixedArray or UninitializedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%bytes.unsafe_read_uint16_le" | "%bytes.unsafe_read_uint16_be" =>
      if receiver_name == "Bytes" || receiver_name == "FixedArray" {
        TyUInt16
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Bytes or FixedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%bytes.unsafe_read_uint32_le" | "%bytes.unsafe_read_uint32_be" =>
      if receiver_name == "Bytes" || receiver_name == "FixedArray" {
        TyUInt
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Bytes or FixedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%bytes.unsafe_read_uint64_le" | "%bytes.unsafe_read_uint64_be" =>
      if receiver_name == "Bytes" || receiver_name == "FixedArray" {
        TyUInt64
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Bytes or FixedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%bytes.unsafe_write_uint16_le"
    | "%bytes.unsafe_write_uint16_be"
    | "%bytes.unsafe_write_uint32_le"
    | "%bytes.unsafe_write_uint32_be"
    | "%bytes.unsafe_write_uint64_le"
    | "%bytes.unsafe_write_uint64_be" =>
      if receiver_name == "FixedArray" {
        TyUnit
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on FixedArray in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%bytes.unsafe_range_equal" =>
      if receiver_name == "Bytes" {
        TyBool
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Bytes in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%bytesview.get_opt" =>
      if receiver_name == "BytesView" {
        TyNamedArgs("Option", [TyByte])
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on BytesView in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%bytes.view"
    | "%bytesview.view"
    | "%bytes.clamped_view"
    | "%bytesview.clamped_view"
    | "%bytesview.unsafe_view" =>
      if receiver_name == "Bytes" || receiver_name == "BytesView" {
        TyBytesView
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Bytes or BytesView in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%array.unsafe_get" =>
      if receiver_name == "Array" {
        elem_of("elem")
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%array.unsafe_set" =>
      if receiver_name == "Array" {
        TyUnit
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%array.unsafe_view" =>
      if receiver_name == "Array" {
        elem_of("view")
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%array.unsafe_mut_view" | "%mutarrayview.unsafe_mut_view" =>
      if receiver_name == "Array" || receiver_name == "MutArrayView" {
        elem_of("mut_view")
      } else {
        raise error_at(
          loc,
          "intrinsic '\{intrinsic}' is only defined on Array or MutArrayView in the subset, found receiver '\{receiver_name}'",
        )
      }
    "%char.to_string" =>
      match receiver {
        None => TyString
        Some(recv) =>
          raise error_at(
            loc,
            "intrinsic '\{intrinsic}' is a plain function in the subset, found receiver '\{recv}'",
          )
      }
    _ =>
      raise error_at(
        loc,
        "unsupported intrinsic '\{intrinsic}' on receiver '\{receiver_name}': only the 36 A-class, 2 B-class, 13 C-class, 8 FixedArray blit-class, 24 bytes/unsafe-class and supported v128-class intrinsics are supported in the subset",
      )
  }
}

///|
fn is_string_receiver(receiver : String?) -> Bool {
  match receiver {
    Some("String") => true
    _ => false
  }
}

///|
fn is_double_receiver(receiver : String?) -> Bool {
  match receiver {
    Some("Double") => true
    _ => false
  }
}

///|
/// Resolve a qualified call head `@alias.name` against the import
/// context. Returns the mangled name, or raises when the alias is
/// not imported.
fn resolve_qualified_name(
  ctx : ExtractCtx,
  alias_ : String,
  name : String,
  loc : @basic.Location,
) -> String raise FrontendError {
  // `builtin` is the prelude package: its functions (`fail`,
  // `abort`, ...) are surface builtins resolved by bare name at
  // typecheck, never imported sources, so `@builtin.fail` is the
  // bare `fail` spelling even when the import block is skipped.
  if alias_ == "builtin" {
    return name
  }
  let mut found = false
  for imp in ctx.imports {
    if imp.alias_ == alias_ {
      found = true
    }
  }
  if !found {
    raise error_at(
      loc,
      "qualified call '\{alias_}::\{name}' uses unimported package '\{alias_}' in the subset",
    )
  }
  imported_name(alias_, name)
}

///|
/// Resolve a bare call name through the `using` bindings. A
/// `using`-bound name rewrites to the mangled imported name; a
/// bare call to a sibling function of this package rewrites to the
/// same mangled name (`<alias>__<name>`) when extracting under a
/// prefix, matching the declaration's own mangling in `extract_fun`
/// — without this, an imported `pub` function calling a bare
/// sibling (even a `pub` one) leaves an unresolvable bare `SCall`.
/// Unbound names are returned unchanged (local function, built-in).
fn resolve_using_name(ctx : ExtractCtx, name : String) -> String {
  if is_bound(ctx, name) {
    return name
  }
  for using_ in ctx.usings {
    if using_.local_name == name {
      // A `using` from a prelude-injected package (`builtin`,
      // `prelude`) keeps the bare name: those packages are never
      // merged from source, so their functions resolve by bare
      // name at typecheck (like `@builtin.fail`).
      for imp in ctx.imports {
        if imp.alias_ == using_.pkg_alias &&
          is_prelude_injected_core_package(imp.path) {
          return using_.target_name
        }
      }
      return imported_name(using_.pkg_alias, using_.target_name)
    }
  }
  match ctx.name_prefix {
    Some(alias_) =>
      if ctx.local_funcs.contains(name) {
        imported_name(alias_, name)
      } else {
        name
      }
    None => name
  }
}

///|
/// Whether a `using @pkg { name }` binding (possibly renamed with
/// `as`) brings `name` into scope. Call heads use `resolve_using_name`
/// and bare `Ident` values use `resolve_value_name`; a bare
/// uppercase `Constr` needs this existence test to decide whether it
/// is a constant reference or an enum variant (see the `Constr` arm
/// of `extract_expr`).
fn using_binds_value(ctx : ExtractCtx, name : String) -> Bool {
  for using_ in ctx.usings {
    if using_.local_name == name {
      return true
    }
  }
  false
}

///|
/// Resolve a bare value reference (`Ident`) to its effective
/// internal name. Cases, in priority order:
///
/// 1. A local variable in scope (`bound_names`) keeps its name: a
///    parameter or `let` binding shadows any constant.
/// 2. A `using @pkg { CONST }` binding rewrites to the mangled
///    imported name `pkg__CONST`.
/// 3. A top-level constant of this package takes its effective
///    internal name (`<alias>__NAME` when extracted under a prefix)
///    so typecheck folds it against `const_table`.
/// 4. A sibling top-level function of this package used as a value
///    (e.g. `let f = sibling`) takes the same mangled name under a
///    prefix, matching the declaration in `extract_fun`.
///
/// A `Dot(alias, name)` qualified reference (`@alias.CONST`) is
/// resolved by `resolve_qualified_name` at the call site; this
/// helper handles bare identifiers only.
fn resolve_value_name(ctx : ExtractCtx, name : String) -> String {
  if is_bound(ctx, name) {
    return name
  }
  for using_ in ctx.usings {
    if using_.local_name == name {
      // Prelude-injected packages are never merged from source:
      // keep the bare name (see `resolve_using_name`).
      for imp in ctx.imports {
        if imp.alias_ == using_.pkg_alias &&
          is_prelude_injected_core_package(imp.path) {
          return using_.target_name
        }
      }
      return imported_name(using_.pkg_alias, using_.target_name)
    }
  }
  match ctx.name_prefix {
    Some(alias_) =>
      if ctx.const_table.contains(name) || ctx.local_funcs.contains(name) {
        imported_name(alias_, name)
      } else {
        name
      }
    None => name
  }
}

///|
/// Extract `raise <expr>`: the parser gives `Raise(expr)`. An
/// effect-operation call (`raise Effect.op(args)`, i.e.
/// `Raise(DotApply(Constr(Effect), op, args))`) becomes `SRaise`;
/// anything else — `raise Failure("...")` or `raise <value>` —
/// becomes `SUserRaise` (a user-level error raise, typed against
/// the enclosing function's `raise Failure` clause by typecheck).
fn extract_raise(
  err_value : @syntax.Expr,
  loc : @basic.Location,
  ctx : ExtractCtx,
) -> SubExpr raise FrontendError {
  match err_value {
    DotApply(self~, method_name~, args~, return_self~, ..) => {
      if return_self {
        raise error_at(
          loc, "return-self effect calls are not supported in the subset",
        )
      }
      match self {
        Constr(constr~) => {
          let arguments : Array[SubExpr] = []
          for arg in args.to_array() {
            match arg.kind {
              Positional => arguments.push(extract_expr(arg.value, ctx))
              _ =>
                raise error_at(
                  loc, "labelled/optional arguments are not supported in the subset",
                )
            }
          }
          SRaise(constr.name.name, method_name.name, arguments)
        }
        _ => SUserRaise(extract_expr(err_value, ctx))
      }
    }
    _ => SUserRaise(extract_expr(err_value, ctx))
  }
}

///|
/// Extract a `__mb_clause(op, fn(bind0, ..., __cont_idx, __cont_val) =>
/// body)` call produced by the `handle` prepass into a `SClauseMarker`
/// placeholder encoded as a `SClosure` whose first parameter is named
/// `__op_<op>`. The `__mb_handle` extractor reads the op name back from
/// that marker parameter.
fn extract_mb_clause(
  arguments : Array[SubExpr],
  loc : @basic.Location,
) -> SubExpr raise FrontendError {
  if arguments.length() != 2 {
    raise error_at(loc, "internal error: '__mb_clause' expects (op, closure)")
  }
  let op_name = match arguments[0] {
    SStringLit(units) => {
      let mut name = ""
      for unit in units {
        name = name + Char::from_int(unit).to_string()
      }
      name
    }
    _ =>
      raise error_at(
        loc, "internal error: '__mb_clause' op was not a string literal",
      )
  }
  match arguments[1] {
    SClosure(params, ret_opt, raising, body) => {
      match ret_opt {
        Some(_) =>
          raise error_at(
            loc, "handler clause functions must not annotate a return type",
          )
        None => ()
      }
      if params.length() < 2 {
        raise error_at(
          loc, "handler clause functions take (binders..., __cont_idx, __cont_val)",
        )
      }
      let marked = params.copy()
      marked[0] = ("__op_" + op_name, marked[0].1)
      SClosure(marked, ret_opt, raising, body)
    }
    _ => raise error_at(loc, "handler clause must be a closure literal")
  }
}

///|
/// Extract a `__mb_handle(Effect, body, clause_0, ...)` call produced by
/// the `handle` prepass. Clause `i` is a closure literal whose first
/// parameter was renamed to `__op_<op>` by `extract_mb_clause`; the last
/// two parameters are the continuation index/value.
fn extract_handle_call(
  arguments : Array[SubExpr],
  loc : @basic.Location,
) -> SubExpr raise FrontendError {
  if arguments.length() < 3 {
    raise error_at(
      loc, "'handle' requires an effect name, a body and at least one handler clause",
    )
  }
  let effect_name = match arguments[0] {
    SStringLit(units) => {
      let mut name = ""
      for unit in units {
        name = name + Char::from_int(unit).to_string()
      }
      name
    }
    _ =>
      raise error_at(
        loc, "internal error: '__mb_handle' effect name was not a string literal",
      )
  }
  let body = arguments[1]
  let clauses : Array[SubHandlerClause] = []
  let clause_fns : Array[SubExpr] = []
  let mut clause_index = 2
  while clause_index < arguments.length() {
    clause_fns.push(arguments[clause_index])
    clause_index = clause_index + 1
  }
  for clause_fn in clause_fns {
    match clause_fn {
      SClosure(params, ret_opt, raising, clause_body) => {
        match ret_opt {
          Some(_) =>
            raise error_at(
              loc, "handler clause functions must not annotate a return type",
            )
          None => ()
        }
        if params.length() < 2 {
          raise error_at(
            loc, "handler clause functions take (binders..., __cont_idx, __cont_val)",
          )
        }
        let (first_name, _) = params[0]
        if !first_name.starts_with("__op_") {
          raise error_at(loc, "handler clause is missing its operation marker")
        }
        let op = sub_str(first_name, 5, first_name.length())
        let binders : Array[String] = []
        let mut index = 0
        while index < params.length() - 2 {
          let (binder_name, _) = params[index]
          binders.push(binder_name)
          index = index + 1
        }
        clauses.push({ op, binders, body: clause_body, })
      }
      _ => raise error_at(loc, "handler clauses must be closure literals")
    }
  }
  SHandle(body, effect_name, clauses)
}
