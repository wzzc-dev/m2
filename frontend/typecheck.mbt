///|
/// Result type of a checked expression. `ResNever` marks expressions that
/// always terminate via `return`. `ResArray(elem)` / `ResString` are heap
/// objects represented by `ptr` in IR; `ResFn` is a closure object, also
/// a `ptr`. After monomorphization no `ResTy` mentions a type variable.
priv enum ResTy {
  ResInt
  /// Signed 64-bit integer (core `Int64`).
  ResInt64
  /// Unsigned 32-bit integer (core `UInt`).
  ResUInt
  /// Unsigned 64-bit integer (core `UInt64`).
  ResUInt64
  /// Signed 16-bit integer (core `Int16`).
  ResInt16
  /// Unsigned 16-bit integer (core `UInt16`).
  ResUInt16
  /// 8-bit unsigned integer (core `Byte`).
  ResByte
  /// Unicode scalar (core `Char`); an `i32` container holding the
  /// code point (`0..=0x10FFFF` excluding `0xD800..=0xDFFF`), not
  /// an arithmetic integer type.
  ResChar
  /// 32-bit floating point (core `Float`).
  ResFloat
  /// 64-bit floating point (core `Double`).
  ResDouble
  ResBool
  ResUnit
  ResNever
  ResArray(ResTy)
  /// Fixed-length array (core `FixedArray[T]`); same heap layout as
  /// `ResArray` (header `meta` = length) but a distinct type, so
  /// `Array[T]` and `FixedArray[T]` never unify. Index reads are
  /// bounds-checked against `meta`; writes go through `let mut`
  /// bindings only.
  ResFixedArray(ResTy)
  /// Read-only view into a section of an `Array[T]` (core
  /// `ArrayView[T]`); a counted heap object holding the backing
  /// array plus start/length (see `lower_view_drop`).
  ResArrayView(ResTy)
  /// Writable view into a section of an `Array[T]` (core
  /// `MutArrayView[T]`); same heap object shape as `ResArrayView`
  /// but writes pass through to the backing array (see
  /// `lower_mut_view_drop`).
  ResMutArrayView(ResTy)
  ResString
  /// Owned byte sequence (core `Bytes`); a counted heap object of
  /// `Byte` elements, distinct from `Array[Byte]`.
  ResBytes
  /// Read-only view into a section of a `Bytes` (core `BytesView`);
  /// a counted heap object `{ buf, start, length }` where `buf` is
  /// the backing `Bytes` (see `lower_bytes_get_view`).
  ResBytesView
  /// Read-only view into a section of a `String` (core `StringView`);
  /// a counted heap object `{ ptr str, i32 start, i32 end }` where
  /// `start`/`end` are UTF-16 code-unit offsets into the backing
  /// `String` (see `lower_string_get_view`).
  ResStringView
  /// 128-bit SIMD vector (core `V128`); a counted heap object of
  /// four `i32` words (`w0..w3`), no child objects. The `i8`
  /// lanes are the four bytes of each word (little-endian) and
  /// the `i16` lanes are the two 16-bit halves of each word;
  /// every op is a scalar simulation over the four words.
  ResV128
  /// Fixed-length immutable array (core `ReadOnlyArray[T]`); same
  /// heap layout as `ResFixedArray` (header `meta` = length) but a
  /// distinct type. Reinterprets to `FixedArray[T]` in core, so the
  /// view lowerings are shared with `ResFixedArray` / `ResArray`.
  ResReadOnlyArray(ResTy)
  /// Uninitialized array (core `UninitializedArray[T]`); same heap
  /// layout as `ResFixedArray` (header `meta` = length) but a
  /// distinct type. Slots may be uninitialized; only the blit/fill
  /// intrinsics and `unsafe_set` write them.
  ResUninitializedArray(ResTy)
  ResFn(Array[ResTy], ResTy)
  /// A `struct` heap object (named type, see `object-model-design.md`).
  ResStruct(String)
  /// An `enum` heap object (named type, see `object-model-design.md`).
  ResEnum(String)
  /// Association container (core `hashmap.HashMap[K, V]`, spelled
  /// `HashMap[K, V]` in the subset); a counted heap object holding
  /// two parallel arrays of keys and values.
  ResMap(ResTy, ResTy)
  /// Membership container (core `hashset.HashSet[T]`, spelled
  /// `HashSet[T]` in the subset); a counted heap object holding one
  /// array of elements.
  ResSet(ResTy)
  /// A tuple heap object: one counted payload slot per element,
  /// mirroring struct payloads (see `object-model-design.md`).
  ResTuple(Array[ResTy])
  /// Single-pass iterator (core `Iter[T]`). Expression-only: it can
  /// never be bound to a variable, passed, or returned (see
  /// `require_consumable_iter`), so every iterator is consumed
  /// exactly once by construction.
  ResIter(ResTy)
  /// The opaque error type (core `Error`); a placeholder heap-object
  /// `ptr` with no payload layout in the subset, never incref/decref'd
  /// (see `TyError`).
  ResError
  /// The opaque source-location type (core `SourceLoc`); a
  /// placeholder heap-object `ptr` with no payload layout in the
  /// subset, never incref/decref'd (see `TySourceLoc`).
  ResSourceLoc
  /// The wildcard type (parser `Type::Any`, `_`). Only reachable as
  /// a container element type from an annotation (`FixedArray[_]`);
  /// `SLet`'s annotation check treats it as matching any actual
  /// type, so it never materializes into a binding or a lowered
  /// value.
  ResAny
  /// A reference/object type `&T` (parser `Type::Object`), threaded
  /// as an opaque heap-object `ptr` like `ResError`/`ResSourceLoc`
  /// (see `TyObject`).
  ResObject(String)
}

///|
priv struct TypedMatchCase {
  pattern : SubPattern
  /// Checked `if <expr>` guard (`None` for unguarded cases);
  /// `ResBool`, evaluated after the pattern binds.
  guard_ : TypedExpr?
  body : TypedExpr
}

///|
priv enum TeKind {
  TEIntLit(Int32)
  /// `Int64` literal (`42L`).
  TEInt64Lit(Int64)
  /// `UInt` literal (`42U`).
  TEUIntLit(UInt32)
  /// `UInt64` literal (`42UL`).
  TEUInt64Lit(UInt64)
  /// `Float` literal (`2.25F`).
  TEFloatLit(Float)
  /// `Double` literal (`2.25`).
  TEDoubleLit(Double)
  TEBoolLit(Bool)
  TEUnitLit
  TEVar(String)
  TECall(String, Array[TypedExpr])
  TEBin(String, TypedExpr, TypedExpr)
  TEUn(String, TypedExpr)
  TELet(String, TypedExpr, TypedExpr)
  TELetDiscard(TypedExpr, TypedExpr)
  TEIf(TypedExpr, TypedExpr, TypedExpr?)
  TEMatch(TypedExpr, Array[TypedMatchCase])
  TEReturn(TypedExpr?)
  TESeq(Array[TypedExpr], TypedExpr)
  TEWhile(TypedExpr, TypedExpr, TypedExpr?, String?)
  TEFor(
    Array[(String, TypedExpr)],
    TypedExpr?,
    Array[(String, TypedExpr)],
    TypedExpr,
    TypedExpr?,
    String?,
    Bool,
  )
  TEForEach(
    String,
    TypedExpr,
    TypedExpr,
    TypedExpr,
    TypedExpr?,
    String?,
    Bool,
    Bool,
  )
  TELetMut(String, TypedExpr, TypedExpr)
  TEAssign(String, TypedExpr, String?)
  TEBreak(TypedExpr?, String?)
  TEContinue(Array[TypedExpr], String?)
  TELabelledBlock(String, TypedExpr)
  TEStringLit(Array[Int32])
  TEArrayLit(Array[TypedExpr])
  TEIndexGet(TypedExpr, TypedExpr)
  TEIndexSet(TypedExpr, TypedExpr, TypedExpr, String?)
  TELength(TypedExpr)
  /// `xs.push(v)` — requires `xs` to be a `let mut` binding of the
  /// same element type as `v`; result is Unit.
  TEPush(String, TypedExpr)
  /// `xs.append(other)` — requires `xs` to be a `let mut` binding
  /// whose element type matches `other`; result is Unit.
  TEAppend(String, TypedExpr)
  /// `xs.map(f)` — `f : (T) -> U` closure value; result Array[U].
  TEMap(TypedExpr, TypedExpr)
  /// `xs.filter(f)` — `f : (T) -> Bool` closure value; result Array[T].
  TEFilter(TypedExpr, TypedExpr)
  /// `x.to_string()` — Int/Bool/String -> String.
  TETostring(TypedExpr)
  /// `x.to_string(radix~)` — integer receiver and `Int32` radix
  /// -> String (radix validated to `2..=36` at runtime).
  TETostringRadix(TypedExpr, TypedExpr)
  /// `println(x)` / `print(x)` — Int/Bool/String -> Unit.
  TEPrint(TypedExpr, Bool)
  /// `assert_eq(a, b)` in a `test` block — Unit; traps when the
  /// operands differ (see `compile_test_main*`).
  TEAssertEq(TypedExpr, TypedExpr)
  /// `assert_true(x)` in a `test` block — Unit; traps when `x` is
  /// false.
  TEAssertTrue(TypedExpr)
  /// `assert_false(x)` in a `test` block — Unit; traps when `x` is
  /// true.
  TEAssertFalse(TypedExpr)
  /// `parse_int(s)` — String -> Int.
  TEParseInt(TypedExpr)
  /// `parse_int64(s)` — String -> Int64.
  TEParseInt64(TypedExpr)
  /// `parse_uint(s)` — String -> UInt.
  TEParseUInt(TypedExpr)
  /// `parse_uint64(s)` — String -> UInt64.
  TEParseUInt64(TypedExpr)
  /// `parse_double(s)` — String -> Double.
  TEParseDouble(TypedExpr)
  /// `getenv(key)` — core `env::get_env_var`: String -> `Option[String]`.
  TEGetenv(TypedExpr)
  /// `setenv(key, value)` — core `env::set_env_var`: Unit.
  TESetenv(TypedExpr, TypedExpr)
  /// `unsetenv(key)` — core `env::unset_env_var`: Unit.
  TEUnsetenv(TypedExpr)
  /// `read_file(path)` — synchronous subset of core `fs` (see
  /// `object-model-design.md` 2.7): String -> String raise.
  TEFileRead(TypedExpr)
  /// `write_file(path, data)` — synchronous subset of core `fs`:
  /// String x Bytes -> Unit raise.
  TEFileWrite(TypedExpr, TypedExpr)
  /// `file_exists(path)` — core `fs::exists` semantics (NotFound ->
  /// `false`): String -> Bool.
  TEFileExists(TypedExpr)
  /// `xs.get(i)` — `Option[T]` (`Some(elem)` / `None`).
  TEGet(TypedExpr, TypedExpr)
  /// `xs.set(i, v)` — `let mut` array or `MutArrayView` receiver;
  /// result Unit. The receiver type rides along (the lowering needs
  /// it to pick the `length` source / write path).
  TESet(String, ResTy, TypedExpr, TypedExpr)
  /// `xs.contains(v)` — `Eq` element types (Int/Bool/String); result Bool.
  TEContains(TypedExpr, TypedExpr)
  /// `xs.slice(start, end?)` — fresh `Array[T]` copy; result Array[T].
  TESlice(TypedExpr, TypedExpr, TypedExpr?)
  /// `xs.rev()` — fresh `Array[T]` in reverse order; result Array[T].
  TERev(TypedExpr)
  /// `xs.rev_in_place()` — `let mut` array receiver; result Unit.
  /// The element type rides along (the lowering needs it to pick
  /// the payload kind).
  TERevInPlace(String, ResTy)
  /// `v.rev_in_place()` — `MutArrayView[T]` receiver expression
  /// (e.g. `arr.mut_view(..).rev_in_place()`); result Unit. The
  /// checked receiver expression and the element type ride along.
  TERevInPlaceView(TypedExpr, ResTy)
  /// `xs.sort()` — `let mut` array receiver of `Compare` scalars;
  /// result Unit. The element type rides along.
  TESort(String, ResTy)
  /// `v.sort()` — `MutArrayView[T]` receiver expression (e.g.
  /// `self.mut_view().sort()`); result Unit. The checked receiver
  /// expression and the element type ride along.
  TESortView(TypedExpr, ResTy)
  /// `xs.sort_by(cmp)` — `let mut` array receiver of scalar elements;
  /// result Unit. The element type and the checked comparator
  /// (`(T, T) -> Int`, core's `Int32`) ride along.
  TESortBy(String, ResTy, TypedExpr)
  /// `v.sort_by(cmp)` — `MutArrayView[T]` receiver expression;
  /// result Unit. The checked receiver expression, element type and
  /// comparator ride along.
  TESortByView(TypedExpr, ResTy, TypedExpr)
  /// `xs.sort_by_key(map)` — `let mut` Array or FixedArray receiver of
  /// arbitrary element type; result Unit. The element type, the
  /// ordered-scalar key type and the checked key function
  /// (`(T) -> K`) ride along.
  TESortByKey(String, ResTy, ResTy, TypedExpr)
  /// `v.sort_by_key(map)` — `MutArrayView[T]` receiver expression;
  /// result Unit. The checked receiver expression, element type,
  /// key type and key function ride along.
  TESortByKeyView(TypedExpr, ResTy, ResTy, TypedExpr)
  /// `xs.copy()` — fresh `Array[T]` copy of every element; result
  /// Array[T].
  TECopy(TypedExpr)
  /// `xs.contains_all(other)` — every element of `other` occurs in
  /// `xs` (multiplicity ignored); result Bool.
  TEContainsAll(TypedExpr, TypedExpr)
  /// `FixedArray::make(len, init)` — `len` copies of `init`;
  /// `len <= 0` yields the empty array. The element type rides
  /// along (the lowering needs it to pick the payload kind).
  TEFixedArrayMake(TypedExpr, TypedExpr, ResTy)
  /// `UninitializedArray::make(len)` — `len` uninitialized slots;
  /// `len <= 0` yields the empty array. The element type rides
  /// along (the lowering needs it to pick the payload kind).
  TEUninitMake(TypedExpr, ResTy)
  /// `FixedArray::makei(len, f)` — element `i` is `f(i)` for
  /// `i` in `0..<len`; `len <= 0` yields the empty array. The
  /// element type rides along.
  TEFixedArrayMakei(TypedExpr, TypedExpr, ResTy)
  /// `Array::makei(len, f)` — element `i` is `f(i)` for
  /// `i` in `0..<len`; `len <= 0` yields the empty array. The
  /// element type rides along.
  TEArrayMakei(TypedExpr, TypedExpr, ResTy)
  /// `FixedArray::from_array(xs)` — independent copy of an
  /// `Array`/`ArrayView`/`MutArrayView`/`FixedArray` source.
  TEFixedArrayFromArray(TypedExpr, ResTy)
  /// `Array::from_fixed_array(xs)` — independent `Array[T]` copy of
  /// a `FixedArray[T]`.
  TEArrayFromFixedArray(TypedExpr, ResTy)
  /// `xs.is_empty()` — `length() == 0` (Array / FixedArray / views).
  TEIsEmpty(TypedExpr)
  /// `a.concat(b)` — fresh `Array[T]` with `a`'s then `b`'s elements;
  /// result Array[T].
  TEConcat(TypedExpr, TypedExpr)
  /// `xs[start:end]` — read-only `ArrayView[T]`; start/end are
  /// `None` for the defaults 0 / length.
  TEArrayView(TypedExpr, TypedExpr?, TypedExpr?)
  /// `xs.mut_view(start?, end?)` / `v.mut_view(start?, end?)` —
  /// writable `MutArrayView[T]`; start/end are `None` for the
  /// defaults 0 / length.
  TEMutArrayView(TypedExpr, TypedExpr?, TypedExpr?)
  /// `xs.exact_view(start?, end?)` / `v.exact_view(start?, end?)` —
  /// read-only `ArrayView[T]` into a sub-range of an `Array[T]`,
  /// `ArrayView[T]` or `MutArrayView[T]` (bounds relative to the
  /// receiver); start/end are `None` for the defaults 0 / length.
  TEExactView(TypedExpr, TypedExpr?, TypedExpr?)
  /// `v.get_view(start?, end?)` (core `ArrayView::get_view`) —
  /// `ArrayView[T]?`; `Some` when `0 <= start <= end <= length`,
  /// else `None` (never traps). start/end are `None` for the
  /// defaults 0 / length.
  TEArrayViewGetView(TypedExpr, TypedExpr?, TypedExpr?)
  /// `xs.get_view(start?, end?)` (core `Array::get_view`) —
  /// `ArrayView[T]?`; `Some` when `0 <= start <= end <= length`,
  /// else `None` (never traps). start/end are `None` for the
  /// defaults 0 / length.
  TEArrayGetView(TypedExpr, TypedExpr?, TypedExpr?)
  /// `v.clamped_view(start?, end?)` (core `ArrayView::clamped_view`)
  /// — a sub-view with `start`/`end` clamped into `[0, length]` and
  /// `hi = max(hi, lo)`; never traps. start/end are `None` for the
  /// defaults 0 / length.
  TEClampedView(TypedExpr, TypedExpr?, TypedExpr?)
  /// `xs.clamped_view(start?, end?)` (core `Array::clamped_view`) —
  /// a sub-view with `start`/`end` clamped into `[0, length]` and
  /// `hi = max(hi, lo)`; never traps. start/end are `None` for the
  /// defaults 0 / length.
  TEArrayClampedView(TypedExpr, TypedExpr?, TypedExpr?)
  /// `v.clamped_view(start?, end?)` (core
  /// `MutArrayView::clamped_view`) — a read-only sub-view with
  /// `start`/`end` clamped into `[0, length]` and `hi = max(hi, lo)`;
  /// never traps. start/end are `None` for the defaults 0 / length.
  TEMutClampedView(TypedExpr, TypedExpr?, TypedExpr?)
  /// `v.start_offset()` (core `ArrayView::start_offset` /
  /// `MutArrayView::start_offset`) — the view's absolute start index
  /// in the backing array.
  TEStartOffset(TypedExpr)
  /// `v.unsafe_get(index)` (core `ArrayView::unsafe_get` /
  /// `MutArrayView::unsafe_get`) — unchecked `buf[start + index]`
  /// load; no bounds check (out-of-bounds is UB).
  TEUnsafeGet(TypedExpr, TypedExpr)
  /// `v.unsafe_set(index, value)` (core `MutArrayView::unsafe_set`) —
  /// unchecked store at `buf[start + index]`; no bounds check.
  TEUnsafeSet(TypedExpr, TypedExpr, TypedExpr)
  /// `v.unsafe_view(start, end)` (core `ArrayView::unsafe_view` /
  /// `MutArrayView::unsafe_view` / `FixedArray::unsafe_view`) — an
  /// unchecked sub-view of length `end - start`; bounds are relative
  /// to the current view window (view receivers) or the FixedArray
  /// start. No bounds check.
  TEUnsafeView(TypedExpr, TypedExpr, TypedExpr)
  /// `v.unsafe_mut_view(start, end)` (core `Array::unsafe_mut_view` /
  /// `MutArrayView::unsafe_mut_view`) — an unchecked writable
  /// `MutArrayView[T]` sub-view; bounds are relative to the
  /// container (`Array`) or the current view window
  /// (`MutArrayView`). No bounds check.
  TEUnsafeMutView(TypedExpr, TypedExpr, TypedExpr)
  /// `v.blit_from_array(source, dst_offset?)` (core
  /// `MutArrayView::blit_from_array`) — copy every element of the
  /// `ArrayView` `source` into the `MutArrayView` receiver at
  /// relative offset `dst_offset` (`None` = 0). Result `Unit`.
  TEBlitFromArray(TypedExpr, TypedExpr, TypedExpr?)
  /// `#intrinsic("%fixedarray.fill")`: write `value` into
  /// `target[start .. start+len)` (`FixedArray` /
  /// `UninitializedArray` receiver). Result `Unit`.
  TEFixedArrayFill(TypedExpr, TypedExpr, TypedExpr, TypedExpr)
  /// `#intrinsic("%fixedarray.copy")`: copy `len` elements from
  /// `src[src_offset ..)` into `dst[dst_offset ..)` (`FixedArray`
  /// or `UninitializedArray` on either side). Result `Unit`.
  TEFixedArrayCopy(TypedExpr, TypedExpr, TypedExpr, TypedExpr, TypedExpr)
  /// `FixedArray::is_sorted(arr)` (core `builtin/array_sort.mbt`):
  /// adjacent-pair `prev <= next` scan over a `FixedArray` of a
  /// sortable scalar element type. Returns `Bool`.
  TEIsSorted(TypedExpr, ResTy)
  /// `#intrinsic("%fixedarray.make_with_blit")`: fresh
  /// `UninitializedArray` of `allocate_len` with `blit_len`
  /// elements blit from `src` (`UninitializedArray` or `FixedArray`
  /// source). Returns the fresh array.
  TEUninitMakeWithBlit(TypedExpr, TypedExpr, TypedExpr, TypedExpr, TypedExpr)
  /// Checked `UninitializedArray::make_and_blit`: like
  /// `TEUninitMakeWithBlit` but bounds-checked first (see
  /// `SUninitMakeAndBlit`). Arguments in checked order
  /// (`src, allocate_len, len, src_offset, dst_offset`).
  TEUninitMakeAndBlit(TypedExpr, TypedExpr, TypedExpr, TypedExpr, TypedExpr)
  /// `#intrinsic("%fixedarray.make_with_init_blit")`: fresh array
  /// of `allocate_len` filled with `init`, then `blit_len` elements
  /// blit from `src` (`UninitializedArray` source or, for the
  /// `FixedArray` receiver, `FixedArray` source). Returns the fresh
  /// array of the receiver's type.
  TEUninitMakeWithInitBlit(
    TypedExpr,
    TypedExpr,
    TypedExpr,
    TypedExpr,
    TypedExpr,
    TypedExpr,
  )
  /// `v.to_owned()` (core `ArrayView::to_owned`) — a fresh owned
  /// `Array[T]` holding the view's elements.
  TEToOwned(TypedExpr)
  /// Byte literal (`b'...'`).
  TEByteLit(Int32)
  /// Char literal (`'...'`, e.g. `'A'`, `'\u{4E2D}'`); the code
  /// point, `0..=0x10FFFF` excluding the surrogate range.
  TECharLit(Int32)
  /// Bytes literal (`b"..."`).
  TEBytesLit(Array[Int32])
  /// `Byte(x)` / `x.to_byte()` — `Int`/`Byte` -> `Byte`.
  TEByteConv(TypedExpr)
  /// `x.lnot()` — bitwise NOT within the operand's width; result
  /// has the operand's integer type.
  TELNot(TypedExpr)
  /// `x.to_char()` — `Int`/`UInt`/`Byte` code point -> `Char?`
  /// (`Some` when the value is a valid Unicode scalar).
  TECharFromInt(TypedExpr)
  /// `c.to_int()` — `Char` code point -> `Int` (identity on the
  /// `i32` container).
  TECharToInt(TypedExpr)
  /// `b.to_int()` — `Bool` -> `Int` (0/1, core `Bool::to_int`).
  TEBoolToInt(TypedExpr)
  /// `c.to_uint()` — `Char` code point -> `UInt` (identity on the
  /// `i32` container).
  TECharToUInt(TypedExpr)
  /// `Bytes::make(len, init)`.
  TEBytesMake(TypedExpr, TypedExpr)
  /// `Bytes::from_array(xs)` — `Array[Byte]` -> `Bytes`.
  TEBytesFromArray(TypedExpr)
  /// `s.to_bytes()` — `String` -> `Bytes` (UTF-16LE).
  TEStringToBytes(TypedExpr)
  /// `bs.to_array()` — `Bytes` -> `Array[Byte]`.
  TEBytesToArray(TypedExpr)
  /// `bs + other` — `Bytes` concatenation.
  TEBytesAdd(TypedExpr, TypedExpr)
  /// `Bytes::makei(len, f)` — element `i` is `f(i)` for `i` in
  /// `0..<len`; `len <= 0` yields an empty `Bytes`.
  TEBytesMakei(TypedExpr, TypedExpr)
  /// `bs.get_view(start?, end?)` — `BytesView?` window; `None` when
  /// `0 <= start <= end <= length` fails.
  TEBytesGetView(TypedExpr, TypedExpr?, TypedExpr?)
  /// `s.get_view(start?, end?)` (core `String::get_view`) —
  /// `StringView?` window over absolute UTF-16 code-unit offsets;
  /// `None` when the range is invalid or splits a surrogate pair.
  TEStringGetView(TypedExpr, TypedExpr?, TypedExpr?)
  /// `v.get_view(start?, end?)` (core `StringView::get_view`) —
  /// `StringView?` sub-window; `start`/`end` are relative to the
  /// receiver's window. `None` when invalid or splitting a pair.
  TEStringViewGetView(TypedExpr, TypedExpr?, TypedExpr?)
  /// `s.code_units()` / `v.code_units()` (core `String::code_units`
  /// / `StringView::code_units`) — `ArrayView[UInt16]` of the
  /// receiver's UTF-16 code units, materialized into a fresh
  /// `i32`-slot array (see `lower_string_code_units`).
  TEStringCodeUnits(TypedExpr)
  /// `v.code_unit_iter()` (core `StringView::code_unit_iter`, an
  /// `#intrinsic("%stringview.code_unit_iter")` declaration) —
  /// `Iter[UInt16]` over the view's UTF-16 code units; a chain root.
  TEStringViewIter(TypedExpr)
  /// `bs.subbytes(start, end?)` (frontend extension — core has no
  /// `subbytes`) — a fresh owned `Bytes` copy of `bs[start..end]`;
  /// out-of-bounds traps.
  TEBytesSubbytes(TypedExpr, TypedExpr, TypedExpr?)
  /// `s.contains(sub)` — result Bool.
  TEStringContains(TypedExpr, TypedExpr)
  /// `s.substring(start, end?)` — UTF-16 code units; result String.
  TESubstring(TypedExpr, TypedExpr, TypedExpr?)
  /// `s.unsafe_range_equal(start, other, other_start, len)` (core
  /// `String::unsafe_range_equal`) — `len` UTF-16 code units at
  /// `start` of `s` vs `other_start` of `other`; lowers to
  /// `mb_string_range_equal`. Result Bool.
  TEStringRangeEqual(TypedExpr, TypedExpr, TypedExpr, TypedExpr, TypedExpr)
  /// `bs.unsafe_range_equal(start, other, other_start, len)` (core
  /// `Bytes::unsafe_range_equal`) — `len` bytes at `start` of `bs`
  /// vs `other_start` of `other`; lowers to
  /// `mb_bytes_range_equal` (takes ownership of both, aborts out of
  /// range). Result Bool.
  TEBytesRangeEqual(TypedExpr, TypedExpr, TypedExpr, TypedExpr, TypedExpr)
  /// `s` viewed as a `StringView` over the whole string (core's
  /// implicit `String` -> `StringView` coercion, e.g. `impl
  /// ToStringView for String { self }`): the view takes ownership
  /// of the string's fresh owned reference. Result `StringView`.
  TEStringToView(TypedExpr)
  /// `a == b` / `a != b` on `BytesView` (core `Eq for BytesView`):
  /// length mismatch is `false`; otherwise byte-wise equality of
  /// the two windows' backing ranges. Lowers by extracting each
  /// view's `buf`/`start`/`length` and calling
  /// `mb_bytes_range_equal` on fresh owned references.
  TEBytesViewEq(TypedExpr, TypedExpr)
  /// `a == b` / `a != b` between two containers of the same scalar
  /// element type (`Array`, `FixedArray`, `ArrayView`,
  /// `MutArrayView`, `ReadOnlyArray` in any combination): length
  /// mismatch is `false`, otherwise element-wise equality. Result
  /// Bool.
  TEContainerEq(TypedExpr, TypedExpr)
  /// `bs.exact_view(start?, end?)` (core `Bytes::exact_view` /
  /// `BytesView::exact_view`) — bounds-checked `BytesView`
  /// sub-window; out-of-bounds traps.
  TEBytesExactView(TypedExpr, TypedExpr?, TypedExpr?)
  /// `bs.clamped_view(start?, end?)` (core `Bytes::clamped_view`) —
  /// clamped `BytesView` sub-window (length via `header_meta_ptr`,
  /// fresh owned reference transferred).
  TEBytesArrayClampedView(TypedExpr, TypedExpr?, TypedExpr?)
  /// `v.clamped_view(start?, end?)` (core
  /// `BytesView::clamped_view`) — clamped `BytesView` sub-window
  /// (rebased onto the backing `Bytes`, source view dropped).
  TEBytesClampedView(TypedExpr, TypedExpr?, TypedExpr?)
  /// `v.unsafe_view(start, end)` (core `BytesView::unsafe_view`) —
  /// unchecked `BytesView` sub-view (bounds relative to the
  /// current window). No bounds check.
  TEBytesUnsafeView(TypedExpr, TypedExpr, TypedExpr)
  /// `bs.unsafe_read_uint{16,32,64}_{be,le}(index)` (core
  /// `Bytes::unsafe_read_uint*` / `fixedarray_read_*` on
  /// `FixedArray[Byte]`) — unchecked multi-byte read; the kind
  /// string names the width and byte order (`"16le"`, ...).
  /// Result `UInt16` / `UInt` / `UInt64`.
  TEBytesReadInt(TypedExpr, TypedExpr, String)
  /// A `%v128.*` SIMD intrinsic call (core `builtin/simd.mbt`):
  /// the intrinsic name and the checked argument expressions, in
  /// declared order. Typecheck validates arity and argument
  /// types strictly per op; lowering simulates every op on the
  /// four `i32` words of the `V128` object. Result is `V128`,
  /// `Int` (bitmask), `Bool` (reductions) or `Unit` (store).
  TEV128(String, Array[TypedExpr])
  /// An inline `fn ... = "%name"` primitive (see `SPrim`): the
  /// primitive name and the checked argument expressions, in
  /// declared order. Typecheck computes the result type from the
  /// name and argument types (and, for `%identity`, the enclosing
  /// return type); lowering dispatches on (name, argument types,
  /// result type).
  TEPrim(String, Array[TypedExpr])
  /// `fa.unsafe_write_uint{16,32,64}_{be,le}(index, value)` (core
  /// `FixedArray::unsafe_write_uint*` on `FixedArray[Byte]`) —
  /// unchecked multi-byte write; the kind string names the width
  /// and byte order. Result Unit.
  TEBytesWriteInt(TypedExpr, TypedExpr, TypedExpr, String)
  /// `s.find(sub)` / `s.index_of(sub)` — first UTF-16 code-unit
  /// offset or `None`; result `Option[Int]`.
  TEStringFind(TypedExpr, TypedExpr)
  /// `s.split(sep)` — pieces collected into a fresh `Array[String]`.
  TEStringSplit(TypedExpr, TypedExpr)
  /// `s.trim(chars~?)` — fresh `String` with leading/trailing `chars`
  /// removed (default `chars` is `"\t\n\r "`); `None` = default.
  TEStringTrim(TypedExpr, TypedExpr?)
  /// `s.to_lower()` / `s.to_upper()` — ASCII-only case fold; result
  /// a fresh `String`.
  TEStringCase(TypedExpr, Bool)
  TEForEachArray(
    Array[String],
    TypedExpr,
    Array[(String, TypedExpr)],
    Array[(String, TypedExpr)],
    TypedExpr,
    TypedExpr?,
    String?,
  )
  /// A closure literal with its captured variables already resolved
  /// (name + type + mutable flag, in first-use order).
  TEClosure(Array[(String, Ty)], Ty, TypedExpr, Array[(String, Ty, Bool)])
  /// Call through a function value. The callee is evaluated first, then
  /// the arguments; the result type is the callee's return type.
  TECallExpr(TypedExpr, Array[TypedExpr])
  /// Effect operation call `Effect.op(args)`. `ret` is the declared
  /// operation return type. The first field of `args` is the operation
  /// argument value (for the one-argument operations of this subset).
  TEEffectCall(String, String, Array[TypedExpr], ResTy)
  /// `handle { body } with Effect { clauses }`. Each clause is lowered
  /// as a closure whose parameters are the operation binders and whose
  /// return type is the operation's return type; `resume(v)` inside a
  /// clause body is a `return v` from that closure function.
  TEHandle(TypedExpr, String, Array[TypedExpr])
  /// `try <body> catch { <cases> }`: `body` is checked with the
  /// innermost-`try` flag set (so `raise` and fallible `parse_*`
  /// calls are permitted); each catch case is a `TypedMatchCase`
  /// whose pattern is checked against the `Failure` (String)
  /// payload and whose body is checked in the *enclosing* `try`
  /// context (a raise inside a catch handler targets the next
  /// enclosing `try`, not this one). Lowering: the body runs with
  /// a per-`try` error-flag slot and a result slot; a raise inside
  /// the body sets the flag, stores the payload, and branches to
  /// the catch block, which matches the payload and joins the
  /// result slot with the body's value (see `lower_try`).
  TETry(TypedExpr, Array[TypedMatchCase])
  /// `raise <expr>` where `<expr>` is a `Failure` value. Lowering:
  /// store the payload into the innermost `try`'s payload slot, set
  /// its error flag, and branch to its catch block (or `mb_abort`
  /// when there is no enclosing `try` — typecheck rejects that
  /// case, so this is only a defensive path).
  TERaise(TypedExpr)
  /// `resume(value)` / `resume()` inside a handler clause body.
  TEResume(TypedExpr?)
  /// `T::{ field: expr, ... }` struct literal; `fields` are in
  /// declaration order with checked types.
  TEStructLit(String, Array[(String, TypedExpr)])
  /// `x.field` struct field read.
  TEField(TypedExpr, String, String)
  /// `x.field = v` / `x.field op= v`.
  TEFieldSet(TypedExpr, String, TypedExpr, String?)
  /// `Variant(args...)` enum construction; the enum type name is
  /// resolved at typecheck from the variant table.
  TEEnumConstr(String, String, Array[TypedExpr])
  /// `(e0, e1, ...)` tuple literal (arity >= 2).
  TETupleLit(Array[TypedExpr])
  /// `t.i` tuple field read.
  TETupleField(TypedExpr, Int32)
  /// `let pattern = rhs; body` with a destructuring pattern. The
  /// pattern is checked against `rhs`'s type and its bindings are
  /// in scope for `body`; the scrutinee value is dropped after the
  /// body (the pattern's owned bindings are dropped with it).
  TELetPattern(SubPattern, TypedExpr, TypedExpr)
  /// `x.method(args...)` trait method call, resolved to the impl
  /// function `impl_<Trait>_<Type>_<method>`.
  TEImplCall(String, TypedExpr, Array[TypedExpr])
  /// `HashMap([(k, v), ...])` constructor; `elements` are the
  /// checked seed tuples and `res` the full `ResMap` type (the
  /// element shapes ride along so lowering picks the right array
  /// kinds). The seed list is empty for `HashMap([])`.
  TEHashMapNew(Array[TypedExpr], ResTy)
  /// `HashSet([...])` constructor; `elements` are the checked seed
  /// values and `res` the full `ResSet` type.
  TEHashSetNew(Array[TypedExpr], ResTy)
  /// `m.set(k, v)` — `let mut` map receiver, upsert; result Unit.
  /// The key/value types ride along for lowering's array kinds.
  TEHashMapSet(String, ResTy, ResTy, TypedExpr, TypedExpr)
  /// `m.get(k)` — `Option[V]` (`Some(value)` / `None`).
  TEHashMapGet(TypedExpr, TypedExpr)
  /// `m.remove(k)` — `let mut` map receiver; result Unit.
  TEHashMapRemove(String, ResTy, ResTy, TypedExpr)
  /// `m.contains(k)` — result Bool.
  TEHashMapContains(TypedExpr, TypedExpr)
  /// `s.insert(v)` — `let mut` set receiver; result Unit.
  TEHashSetInsert(String, ResTy, TypedExpr)
  /// `s.remove(v)` — `let mut` set receiver; result Unit.
  TEHashSetRemove(String, ResTy, TypedExpr)
  /// `s.contains(v)` — result Bool.
  TEHashSetContains(TypedExpr, TypedExpr)
  /// `s.to_array()` — fresh `Array[T]` in insertion order.
  TEHashSetToArray(TypedExpr)
  /// `a.union(b)` / `a.intersection(b)` / `a.difference(b)` /
  /// `a.symmetric_difference(b)` — a fresh `HashSet[T]` (the first
  /// field is the operation name). Both operands are fresh-owned
  /// set references, released after the scan.
  TEHashSetAlgebra(String, TypedExpr, TypedExpr)
  /// `a.is_disjoint(b)` / `a.is_subset(b)` / `a.is_superset(b)` —
  /// result Bool (the first field is the predicate name).
  TEHashSetPredicate(String, TypedExpr, TypedExpr)
  /// `m.merge(other)` — a fresh map holding all entries of both
  /// maps, `other` winning on duplicate keys.
  TEHashMapMerge(TypedExpr, TypedExpr)
  /// `m.retain(f)` — `let mut` map receiver; `f : (K, V) -> Bool`
  /// decides keep/remove in place. Result Unit.
  TEHashMapRetain(String, ResTy, ResTy, TypedExpr)
  /// `s.retain(f)` — `let mut` set receiver; `f : (T) -> Bool`
  /// decides keep/remove in place. Result Unit.
  TEHashSetRetain(String, ResTy, TypedExpr)
  /// `m.clear()` / `s.clear()` — `let mut` container receiver;
  /// drops the current child array(s) and stores fresh empty ones.
  TEContainerClear(String, ResTy)
  /// `m.is_empty()` / `s.is_empty()` — result Bool (child array
  /// length zero).
  TEContainerIsEmpty(TypedExpr)
  /// `m.get_or_default(k, default)` — value when present, else the
  /// eager default value.
  TEHashMapGetOrDefault(TypedExpr, TypedExpr, TypedExpr)
  /// `m.update(k, f)` — `let mut` map receiver; `f : (V?) -> V?`
  /// decides insert/replace/remove. Result Unit.
  TEHashMapUpdate(String, ResTy, ResTy, TypedExpr, TypedExpr)
  /// `m.remove_and_get(k)` — `let mut` map receiver; result
  /// `Option[V]` (the removed value, or `None` on a miss).
  TEHashMapRemoveAndGet(String, ResTy, ResTy, TypedExpr)
  /// `m.get_or_init(k, init)` — `let mut` map receiver; `init :
  /// () -> V` runs only on a miss and its result is inserted.
  /// Result `V`.
  TEHashMapGetOrInit(String, ResTy, ResTy, TypedExpr, TypedExpr)
  /// `m.update_or_default(k, default, f)` — `let mut` map receiver;
  /// `f : (V) -> V` updates a hit, `default` is inserted on a miss.
  /// Result `Unit`.
  TEHashMapUpdateOrDefault(
    String,
    ResTy,
    ResTy,
    TypedExpr,
    TypedExpr,
    TypedExpr,
  )
  /// `m.each(f)` — `let mut` map receiver; `f : (K, V) -> Unit` is
  /// called once per entry. Result `Unit`.
  TEHashMapEach(String, ResTy, ResTy, TypedExpr)
  /// `m.filter(f)` — `f : (K, V) -> Bool` (`true` keeps); result a
  /// fresh `HashMap[K, V]`, the receiver unchanged.
  TEHashMapFilter(TypedExpr, ResTy, ResTy, TypedExpr)
  /// `m.to_array()` — fresh `Array[(K, V)]` in insertion order.
  TEHashMapToArray(TypedExpr, ResTy, ResTy)
  /// `HashMap::from_iter(iter)` — fresh `HashMap[K, V]` built from
  /// an `Iter[(K, V)]`; later pairs win on duplicate keys. The
  /// key/value types ride along (they come from `expected`).
  TEHashMapFromIter(TypedExpr, ResTy, ResTy)
  /// `m.copy()` — independent fresh map with the same entries.
  TEHashMapCopy(TypedExpr)
  /// `s.copy()` — independent fresh set with the same elements.
  TEHashSetCopy(TypedExpr)
  /// `m.iter()` (core `HashMap::iter`): lazy `Iter[(K, V)]` over
  /// the parallel key/value arrays. The receiver name rides along
  /// (a `let mut` variable; its current arrays are captured when
  /// the chain is drained).
  TEHashMapIter(String)
  /// `m.keys()` (core `HashMap::keys`): lazy `Iter[K]`.
  TEHashMapKeys(TypedExpr)
  /// `m.values()` (core `HashMap::values`): lazy `Iter[V]`.
  TEHashMapValues(TypedExpr)
  /// `s.iter()` (core `HashSet::iter`): lazy `Iter[T]` over the
  /// element array. The receiver name rides along.
  TEHashSetIter(String)
  /// `xs.iter()` (core `Array::iter`): lazy `Iter[T]` over the array.
  /// The child is `TEArrayIterChild`; lowering holds the array and
  /// walks it by index on demand.
  TEIter(TypedExpr)
  /// `Iter(size_hint=...) < | next` (core `Iter::Iter`): lazy
  /// `Iter[T]` driven by a zero-argument `() -> T?` closure. The
  /// `size_hint` (advisory, `Int`, evaluated once) and the element
  /// type ride along; lowering calls the closure per pull and
  /// discriminates the `Option` by header tag.
  TEIterConstr(TypedExpr?, TypedExpr, ResTy)
  /// `(expr : Type)` type ascription: transparent at lowering
  /// (the checked operand already has the ascribed type).
  TEAscribe(TypedExpr)
  /// `MutArrayView::rev_iter`): lazy `Iter[T]` over the view in
  /// reverse order. The receiver must be `ArrayView[T]` or
  /// `MutArrayView[T]`; lowering walks `buf[start + (len - 1 - idx)]`
  /// with `idx` counting up from 0.
  TEIterRev(TypedExpr)
  /// `xs.iter2()` (core `Array::iter2` / `ArrayView::iter2` /
  /// `MutArrayView::iter2` / `Bytes::iter2` / `BytesView::iter2` /
  /// `FixedArray::iter2`): lazy `Iter[(Int32, T)]` over the
  /// receiver, yielding the window-relative index (0-based) with
  /// each element. Degraded to a plain `Iter` of pairs: no `Iter2`
  /// type variant exists, so `Iter2::next`/`each` etc. are not
  /// supported. Lowering walks the backing payload by relative
  /// index and packs `(idx, elem)` into a tuple object.
  TEIter2(TypedExpr)
  /// `lo op hi` as a value (core `Int32::until` / `Int64::until`
  /// shape, unit step): lazy `Iter[Int]` or `Iter[Int64]`; the
  /// element type rides along so lowering picks the cursor width.
  /// Bounds evaluated once, `hi` exclusive unless `inclusive`,
  /// descending when `reverse`.
  TERange(TypedExpr, TypedExpr, Bool, Bool, ResTy)
  /// `it.map(f)` (core `Iter::map`, lazy): `Iter[U]`.
  TEIterMap(TypedExpr, TypedExpr)
  /// `it.filter(f)` (core `Iter::filter`, lazy): `Iter[T]`.
  TEIterFilter(TypedExpr, TypedExpr)
  /// `it.take(n)` (core `Iter::take`, lazy): `Iter[T]`; `n` is an
  /// `Int` expression lowered into a remaining-count slot.
  TEIterTake(TypedExpr, TypedExpr)
  /// `it.drop(n)` (core `Iter::drop`, lazy): `Iter[T]`; `n` is an
  /// `Int` expression lowered into a remaining-skip slot.
  TEIterDrop(TypedExpr, TypedExpr)
  /// `it.zip(other)` (core `Iter::zip`, lazy): `Iter[(X, Y)]`.
  TEIterZip(TypedExpr, TypedExpr)
  /// `it.concat(other)` (core `Iter::concat`, lazy): `Iter[T]`.
  TEIterConcat(TypedExpr, TypedExpr)
  /// `it.find_first(f)` (core `Iter::find_first`): `X?`, stops at
  /// the first satisfying element.
  TEIterFindFirst(TypedExpr, TypedExpr)
  /// `it.any(f)` (core `Iter::any`): `Bool`, short-circuits.
  TEIterAny(TypedExpr, TypedExpr)
  /// `it.all(f)` (core `Iter::all`): `Bool`, short-circuits.
  TEIterAll(TypedExpr, TypedExpr)
  /// `it.fold(init, f)` (core `Iter::fold`): left fold, `f :
  /// (R, X) -> R`; result type `R`.
  TEIterFold(TypedExpr, TypedExpr, TypedExpr)
  /// `it.take_while(f)` (core `Iter::take_while`, lazy): `f :
  /// (X) -> Bool`; the first failing element is consumed and
  /// iteration stops.
  TEIterTakeWhile(TypedExpr, TypedExpr)
  /// `it.drop_while(f)` (core `Iter::drop_while`, lazy): `f :
  /// (X) -> Bool`; the first failing element is yielded, later
  /// elements are yielded untested.
  TEIterDropWhile(TypedExpr, TypedExpr)
  /// `it.filter_map(f)` (core `Iter::filter_map`, lazy): `f :
  /// (X) -> Y?`; `Some` values are yielded, `None`s skipped.
  TEIterFilterMap(TypedExpr, TypedExpr)
  /// `it.flat_map(f)` (core `Iter::flat_map`, lazy): `f :
  /// (X) -> Iter[Y]`; each element's iterator is drained in turn
  /// before the outer iterator advances.
  TEIterFlatMap(TypedExpr, TypedExpr)
  /// `it.map_while(f)` (core `Iter::map_while`, lazy): `f :
  /// (X) -> Y?`; `Some` values are yielded, the first `None`
  /// consumes its element and locks iteration.
  TEIterMapWhile(TypedExpr, TypedExpr)
  /// `it.collect()` / `it.to_array()` (core `Iter::to_array`, alias
  /// `collect`): consume the iterator into a fresh `Array[T]`.
  TEIterCollect(TypedExpr)
  /// `it.count()` / `it.length()` (core `Iter::count`, alias
  /// `length`): consume the iterator, result `Int`.
  TEIterCount(TypedExpr)
  /// `it.next()` (core `Iter::next`, also `Iter2::next`): pull one
  /// element, result `Option[elem]`. Single pull, no cursor state
  /// retained: the chain expression is consumed in place.
  TEIterNext(TypedExpr)
  /// `it.each(f)` on an `Iter[(X, Y)]` (core `Iter2::each`): call
  /// `f : (X, Y) -> Unit` once per pair, splitting the pair into two
  /// arguments. Result `Unit`.
  TEIterEach(TypedExpr, TypedExpr)
}

///|
priv struct TypedExpr {
  kind : TeKind
  ty : ResTy
}

///|
/// Resolve a labelled/optional call against a callee signature.
/// `names` are the parameter names parallel to `sig.params` /
/// `sig.param_kinds`. Positional arguments fill `Positional`
/// parameters in order only; labelled arguments match by name
/// (any order). A `QuestionOptional` parameter's stored type is
/// the inner `T`; the body-visible type is `Option[T]`: an
/// omitted parameter is filled with `None`, `name=v` wraps the
/// value in `Some`, and `name?=v` (or the `name?` pun) passes
/// an `Option[T]` value as-is. Missing required `Labelled`
/// parameters, unknown or duplicate labels, and positionals
/// beyond the `Positional` parameters are rejected. The result
/// is one `(expr, kind, param_index)` per parameter, in
/// declaration order, where `kind` is `"positional"` (check the
/// expression against the parameter type), `"option_value"`
/// (check against `Option[T]`), `"option_wrap"` (check against
/// `T`, then wrap in `Some`), `"default"` (the stored default
/// expression, check against `T`) or `"none"` (synthesize
/// `None`).
fn resolve_labelled_args(
  names : Array[String],
  sig : FuncSig,
  positional : Array[SubExpr],
  labelled : Array[(String, SubExpr, Bool)],
  callee_desc : String,
  skip_receiver : Bool,
) -> Array[(SubExpr, String, Int32)] raise FrontendError {
  let resolved : Array[(SubExpr, String, Int32)] = []
  let used : Array[Bool] = []
  for _ in names {
    used.push(false)
  }
  // A builtin dot call's first parameter is the receiver itself,
  // supplied by the call site rather than by an argument: positionals
  // start at parameter 1 and parameter 0 counts as used, so the
  // gap-fill below does not demand a source argument for `self`.
  let mut pos_index = if skip_receiver { 1 } else { 0 }
  if skip_receiver {
    used[0] = true
  }
  for arg in positional {
    // Advance past labelled/optional parameters: positionals
    // never fill them.
    while pos_index < names.length() {
      match sig.param_kinds[pos_index] {
        Positional => break
        _ => pos_index = pos_index + 1
      }
    }
    if pos_index >= names.length() {
      raise FrontendError(
        "call to '\{callee_desc}' has too many positional arguments: expected at most \{positional.length()} positionals for the positional parameters",
      )
    }
    resolved.push((arg, "positional", pos_index))
    used[pos_index] = true
    pos_index = pos_index + 1
  }
  for (label, value, is_question) in labelled {
    let mut found : Int32? = None
    let mut i = 0
    while i < names.length() {
      if names[i] == label {
        found = Some(i)
      }
      i = i + 1
    }
    match found {
      None =>
        raise FrontendError(
          "call to '\{callee_desc}' has no parameter with label '\{label}~'",
        )
      Some(idx) => {
        if used[idx] {
          raise FrontendError(
            "call to '\{callee_desc}' supplies parameter '\{label}~' more than once",
          )
        }
        match sig.param_kinds[idx] {
          Positional =>
            raise FrontendError(
              "call to '\{callee_desc}': parameter '\{label}~' is not a labelled parameter",
            )
          Labelled => {
            if is_question {
              raise FrontendError(
                "call to '\{callee_desc}': parameter '\{label}~' does not take the '?' form",
              )
            }
            resolved.push((value, "positional", idx))
            used[idx] = true
          }
          Optional(_) => {
            if is_question {
              raise FrontendError(
                "call to '\{callee_desc}': parameter '\{label}~' does not take the '?' form",
              )
            }
            resolved.push((value, "positional", idx))
            used[idx] = true
          }
          QuestionOptional => {
            if is_question {
              resolved.push((value, "option_value", idx))
            } else {
              resolved.push((value, "option_wrap", idx))
            }
            used[idx] = true
          }
        }
      }
    }
  }
  // Fill the gaps in declaration order.
  let mut i = 0
  while i < names.length() {
    if !used[i] {
      match sig.param_kinds[i] {
        Positional =>
          raise FrontendError(
            "call to '\{callee_desc}' is missing positional argument '\{names[i]}'",
          )
        Labelled =>
          raise FrontendError(
            "call to '\{callee_desc}' is missing required labelled argument '\{names[i]}~'",
          )
        Optional(default) => resolved.push((default, "default", i))
        QuestionOptional => resolved.push((SEnumConstr("None", []), "none", i))
      }
      used[i] = true
    }
    i = i + 1
  }
  resolved.sort_by(fn(a, b) { compare(a.2, b.2) })
  resolved
}

///|

///|
/// Whether a signature declares any `Optional` / `QuestionOptional`
/// parameter (whose gaps `resolve_labelled_args` fills with the
/// stored default / `None`), so a positional-only call may still
/// need labelled-argument resolution.
fn has_optional_param(sig : FuncSig) -> Bool {
  sig.param_kinds.any(fn(kind) {
    match kind {
      Optional(_) | QuestionOptional => true
      _ => false
    }
  })
}

///|
/// Check the ordered arguments produced by `resolve_labelled_args`
/// against a callee's (already resolved) parameter types. Each
/// parameter type is re-resolved through `resolve_decl_ty` so a
/// `TyNamedArgs("Option", [T])` hint becomes the materialized
/// `TyEnum("Option__T")` instance (via `ensure_instance`) instead
/// of reaching `ty_to_res` unresolved. `QuestionOptional`
/// parameters are checked against the body-visible `Option[T]`
/// type; `option_wrap` values are wrapped in `Some`, `none`
/// entries synthesize a `None` constructor.
fn check_resolved_labelled_args(
  ordered : Array[(SubExpr, String, Int32)],
  sig : FuncSig,
  env : Map[String, Ty],
  mut_env : Map[String, Ty],
  loops : Array[JumpCtx],
  sigs : Map[String, FuncSig],
  ret_ty : Ty,
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  resume_ty : Ty?,
  ctx : CheckCtx,
  in_try : Bool,
  callee_desc : String,
) -> Array[TypedExpr] raise FrontendError {
  let typed_args : Array[TypedExpr] = []
  for (arg, kind, param_index) in ordered {
    let inner = resolve_decl_ty(sig.params[param_index], ctx)
    match kind {
      "positional" | "default" => {
        let typed = check_expr_mut_try(
          arg,
          env,
          mut_env,
          loops,
          sigs,
          ret_ty,
          generic,
          records,
          seen,
          effects,
          resume_ty,
          ctx,
          Some(ty_to_res(inner)),
          in_try,
        )
        expect_strict(
          typed.ty,
          inner,
          "argument \{param_index + 1} of call to '\{callee_desc}'",
        )
        typed_args.push(typed)
      }
      "option_value" => {
        let option_ty = TyNamedArgs("Option", [inner])
        let resolved_option = resolve_decl_ty(option_ty, ctx)
        let typed = check_expr_mut_try(
          arg,
          env,
          mut_env,
          loops,
          sigs,
          ret_ty,
          generic,
          records,
          seen,
          effects,
          resume_ty,
          ctx,
          Some(ty_to_res(resolved_option)),
          in_try,
        )
        expect_strict(
          typed.ty,
          resolved_option,
          "argument \{param_index + 1} of call to '\{callee_desc}'",
        )
        typed_args.push(typed)
      }
      "option_wrap" => {
        let typed = check_expr_mut_try(
          arg,
          env,
          mut_env,
          loops,
          sigs,
          ret_ty,
          generic,
          records,
          seen,
          effects,
          resume_ty,
          ctx,
          Some(ty_to_res(inner)),
          in_try,
        )
        expect_strict(
          typed.ty,
          inner,
          "argument \{param_index + 1} of call to '\{callee_desc}'",
        )
        let instance = instance_key("Option", [inner])
        typed_args.push(
          mk(TEEnumConstr(instance, "Some", [typed]), ResEnum(instance)),
        )
      }
      "none" => {
        let resolved_option = resolve_decl_ty(
          TyNamedArgs("Option", [inner]),
          ctx,
        )
        let instance = match resolved_option {
          TyEnum(name) => name
          _ => instance_key("Option", [inner])
        }
        typed_args.push(
          mk(TEEnumConstr(instance, "None", []), ResEnum(instance)),
        )
      }
      _ => ()
    }
  }
  typed_args
}

///|
/// A function's signature as collected for call checking. `params` and
/// `ret` may mention `TyVar`s for generic functions; `type_params` lists
/// the declared variables in declaration order.
priv struct FuncSig {
  type_params : Array[String]
  /// Trait constraints `(type parameter, trait name)`.
  constraints : Array[(String, String)]
  params : Array[Ty]
  /// Parameter names, parallel to `params` / `param_kinds`, for
  /// labelled-argument resolution.
  param_names : Array[String]
  /// Per-parameter binding kinds, parallel to `params` (see
  /// `SubParamKind`): a `QuestionOptional` parameter's `params`
  /// entry keeps the declared inner type `T` while the body sees
  /// `Option[T]`. Call resolution uses this to accept labelled
  /// arguments and fill defaults / `None`.
  param_kinds : Array[SubParamKind]
  ret : Ty
  /// Declared error type (`Some(TyNamed("Failure"))` for a `raise`
  /// clause, `None` otherwise). Calls to a function with `err_ty`
  /// set are only allowed inside a `try` (see `in_try` in
  /// `check_expr_mut`); a call outside a `try` is rejected.
  err_ty : Ty?
}

///|
priv struct TypedFunc {
  name : String
  params : Array[(String, Ty)]
  ret : Ty
  /// Whether the function declares an error type (`-> T raise` /
  /// `raise Failure`). Lowering installs a `raise_exit` handler for
  /// its whole body and call sites check the global raise flag after
  /// the call (see `lower_function` / `TECall` in lower.mbt).
  err_ty : Ty?
  /// `None` for a `declare fn` stub: lowering emits a default
  /// return (see `lower_function`).
  body : TypedExpr?
  /// The `#intrinsic` name for synthesized declarations, else
  /// `None`; lowering skips the dummy definition of a chain-root
  /// intrinsic (see `lower_function`).
  intrinsic : String?
}

///|

///|
/// A degraded top-level `let` (non-foldable initializer): its
/// declared type and checked initializer, in dependency order.
/// Lowering emits one global variable per entry and initializes
/// them from `mb_init_top_lets()`.
priv struct TopLet {
  name : String
  ty : ResTy
  init : TypedExpr
}

///|
priv struct TypedProgram {
  funcs : Array[TypedFunc]
  /// Degraded top-level `let`s in dependency order (empty when all
  /// top-level bindings fold to literals).
  top_lets : Array[TopLet]
  effects : Array[SubEffect]
  structs : Array[SubStruct]
  enums : Array[SubEnum]
  /// Distinct tuple element shapes (`ResTuple`s) reachable from
  /// signatures, declarations and checked bodies, in first-seen
  /// order. Lowering assigns one layout id and one drop helper per
  /// shape, keyed by `encode_ty_key` of the corresponding `Ty`.
  tuple_types : Array[ResTy]
  /// Distinct `HashMap[K, V]` / `HashSet[T]` instantiations
  /// (`ResMap` / `ResSet`s) reachable from signatures, declarations
  /// and checked bodies, in first-seen order. Lowering assigns one
  /// layout id and one drop helper per instantiation, keyed by
  /// `encode_ty_key` of the corresponding `Ty`.
  container_types : Array[ResTy]
  /// The source's top-level `test` blocks (in source order), as
  /// checked by `check_test_body` when the `compile_test_main*`
  /// entry points requested them; empty for `compile_ir*`, which
  /// ignores tests entirely. `lower_test_main` uses this only to
  /// print each test's name before calling its `mbtest_<i>`
  /// function.
  tests : Array[SubTest]
}

///|
fn ty_name(ty : Ty) -> String {
  match ty {
    TyInt => "Int"
    TyInt64 => "Int64"
    TyUInt => "UInt"
    TyUInt64 => "UInt64"
    TyInt16 => "Int16"
    TyUInt16 => "UInt16"
    TyByte => "Byte"
    TyChar => "Char"
    TyFloat => "Float"
    TyDouble => "Double"
    TyBool => "Bool"
    TyUnit => "Unit"
    TyArray(elem) => "Array[\{ty_name(elem)}]"
    TyFixedArray(elem) => "FixedArray[\{ty_name(elem)}]"
    TyArrayView(elem) => "ArrayView[\{ty_name(elem)}]"
    TyMutArrayView(elem) => "MutArrayView[\{ty_name(elem)}]"
    TyMap(key, value) => "HashMap[\{ty_name(key)}, \{ty_name(value)}]"
    TySet(elem) => "HashSet[\{ty_name(elem)}]"
    TyString => "String"
    TyBytes => "Bytes"
    TyBytesView => "BytesView"
    TyStringView => "StringView"
    TyV128 => "V128"
    TyReadOnlyArray(elem) => "ReadOnlyArray[\{ty_name(elem)}]"
    TyUninitializedArray(elem) => "UninitializedArray[\{ty_name(elem)}]"
    TyVar(name) => name
    TyStruct(name) => name
    TyEnum(name) => name
    TyNamed(name) => name
    TyNamedArgs(name, args) => {
      let arg_names : Array[String] = []
      for arg in args {
        arg_names.push(ty_name(arg))
      }
      "\{name}[\{arg_names.join(", ")}]"
    }
    TyFn(params, ret) => {
      let names : Array[String] = []
      for param in params {
        names.push(ty_name(param))
      }
      "(\{names}) -> \{ty_name(ret)}"
    }
    TyTuple(elems) => {
      let names : Array[String] = []
      for elem in elems {
        names.push(ty_name(elem))
      }
      "(\{names.join(", ")})"
    }
    TyIter(elem) => "Iter[\{ty_name(elem)}]"
    TyError => "Error"
    TySourceLoc => "SourceLoc"
    TyAny => "_"
    TyObject(name) => "&\{name}"
  }
}

///|
fn res_name(ty : ResTy) -> String {
  match ty {
    ResInt => "Int"
    ResInt64 => "Int64"
    ResUInt => "UInt"
    ResUInt64 => "UInt64"
    ResInt16 => "Int16"
    ResUInt16 => "UInt16"
    ResByte => "Byte"
    ResChar => "Char"
    ResFloat => "Float"
    ResDouble => "Double"
    ResBool => "Bool"
    ResUnit => "Unit"
    ResNever => "Never"
    ResArray(elem) => "Array[\{res_name(elem)}]"
    ResFixedArray(elem) => "FixedArray[\{res_name(elem)}]"
    ResArrayView(elem) => "ArrayView[\{res_name(elem)}]"
    ResMutArrayView(elem) => "MutArrayView[\{res_name(elem)}]"
    ResMap(key, value) => "HashMap[\{res_name(key)}, \{res_name(value)}]"
    ResSet(elem) => "HashSet[\{res_name(elem)}]"
    ResString => "String"
    ResBytes => "Bytes"
    ResBytesView => "BytesView"
    ResStringView => "StringView"
    ResV128 => "V128"
    ResReadOnlyArray(elem) => "ReadOnlyArray[\{res_name(elem)}]"
    ResUninitializedArray(elem) => "UninitializedArray[\{res_name(elem)}]"
    ResStruct(name) => name
    ResEnum(name) => name
    ResFn(params, ret) => {
      let names : Array[String] = []
      for param in params {
        names.push(res_name(param))
      }
      "(\{names}) -> \{res_name(ret)}"
    }
    ResTuple(elems) => {
      let names : Array[String] = []
      for elem in elems {
        names.push(res_name(elem))
      }
      "(\{names.join(", ")})"
    }
    ResIter(elem) => "Iter[\{res_name(elem)}]"
    ResError => "Error"
    ResSourceLoc => "SourceLoc"
    ResAny => "_"
    ResObject(name) => "&\{name}"
  }
}

///|
/// Whether `ty` may be a `HashMap` key in the subset: `Int` or
/// `String` (both implement core's `Hash` and `Eq`).
fn is_map_key_ty(ty : ResTy) -> Bool {
  match ty {
    ResInt | ResString => true
    _ => false
  }
}

///|
/// Whether `ty` may be a `HashMap` value in the subset: `Int` or
/// `String` (the only element shapes the lowering's key/value
/// parallel arrays can store).
fn is_map_value_ty(ty : ResTy) -> Bool {
  match ty {
    ResInt | ResString => true
    _ => false
  }
}

///|
/// Whether `ty` may be a `HashSet` element in the subset: `Int`,
/// `UInt` or `String` (all implement core's `Hash` and `Eq`).
fn is_set_elem_ty(ty : ResTy) -> Bool {
  match ty {
    ResInt | ResUInt | ResString => true
    _ => false
  }
}

///|
/// Validate a resolved `HashMap` instantiation: keys and values
/// are restricted to the shapes the subset's parallel-array
/// representation can store (see `is_map_key_ty` / `is_map_value_ty`).
fn validate_map_shape(key : ResTy, value : ResTy) -> Unit raise FrontendError {
  if !is_map_key_ty(key) {
    raise FrontendError(
      "'HashMap' keys must be Int or String in the subset, found \{res_name(key)}",
    )
  }
  if !is_map_value_ty(value) {
    raise FrontendError(
      "'HashMap' values must be Int or String in the subset, found \{res_name(value)}",
    )
  }
}

///|
/// Whether `ty` has a `Show` representation in the subset: the
/// scalar types (`Int`/`Int64`/`UInt`/`UInt64`/`Int16`/`UInt16`/
/// `Byte`/`Char`/`Float`/`Double`/`Bool`/`String`/`Bytes`) plus
/// `Array[T]` / `FixedArray[T]` whose element recursively has one.
/// `Unit`, tuples, structs, enums, views, maps/sets, functions and
/// iterators have no subset `Show` (core's `Unit` and tuple impls
/// and the `Bytes` escape are approximated only where the lowering
/// can produce them faithfully; see the `SToString` / `SPrint`
/// checks below). Shared by `x.to_string()` and `println`/`print`.
fn is_show_ty(ty : ResTy) -> Bool {
  match ty {
    ResInt
    | ResInt64
    | ResUInt
    | ResUInt64
    | ResInt16
    | ResUInt16
    | ResByte
    | ResChar
    | ResFloat
    | ResDouble
    | ResBool
    | ResString
    | ResBytes => true
    ResArray(elem) | ResFixedArray(elem) => is_show_ty(elem)
    _ => false
  }
}

///|
/// Validate a resolved `HashSet` instantiation (see `is_set_elem_ty`).
fn validate_set_shape(elem : ResTy) -> Unit raise FrontendError {
  if !is_set_elem_ty(elem) {
    raise FrontendError(
      "'HashSet' elements must be Int, UInt or String in the subset, found \{res_name(elem)}",
    )
  }
}

///|
fn ty_to_res(ty : Ty) -> ResTy raise FrontendError {
  match ty {
    TyInt => ResInt
    TyInt64 => ResInt64
    TyUInt => ResUInt
    TyUInt64 => ResUInt64
    TyInt16 => ResInt16
    TyUInt16 => ResUInt16
    TyByte => ResByte
    TyChar => ResChar
    TyFloat => ResFloat
    TyDouble => ResDouble
    TyBool => ResBool
    TyUnit => ResUnit
    TyArray(elem) => ResArray(ty_to_res(elem))
    TyFixedArray(elem) => ResFixedArray(ty_to_res(elem))
    TyArrayView(elem) => ResArrayView(ty_to_res(elem))
    TyMutArrayView(elem) => ResMutArrayView(ty_to_res(elem))
    TyMap(key, value) => {
      let key_res = ty_to_res(key)
      let value_res = ty_to_res(value)
      validate_map_shape(key_res, value_res)
      ResMap(key_res, value_res)
    }
    TySet(elem) => {
      let elem_res = ty_to_res(elem)
      validate_set_shape(elem_res)
      ResSet(elem_res)
    }
    TyString => ResString
    TyBytes => ResBytes
    TyBytesView => ResBytesView
    TyStringView => ResStringView
    TyV128 => ResV128
    TyReadOnlyArray(elem) => ResReadOnlyArray(ty_to_res(elem))
    TyUninitializedArray(elem) => ResUninitializedArray(ty_to_res(elem))
    TyStruct(name) => ResStruct(name)
    TyEnum(name) => ResEnum(name)
    TyNamed(name) =>
      raise FrontendError(
        "unresolved named type '\{name}': declaration was not resolved",
      )
    TyNamedArgs(name, _) =>
      raise FrontendError(
        "unresolved generic named type '\{name}': instantiation was not resolved",
      )
    TyVar(name) =>
      raise FrontendError(
        "unresolved type parameter '\{name}': generic function was not instantiated",
      )
    TyFn(params, ret) => {
      let converted : Array[ResTy] = []
      for param in params {
        converted.push(ty_to_res(param))
      }
      ResFn(converted, ty_to_res(ret))
    }
    TyTuple(elems) => {
      let converted : Array[ResTy] = []
      for elem in elems {
        converted.push(ty_to_res(elem))
      }
      ResTuple(converted)
    }
    TyIter(elem) => ResIter(ty_to_res(elem))
    TyError => ResError
    TySourceLoc => ResSourceLoc
    TyAny => ResAny
    TyObject(name) => ResObject(name)
  }
}

///|
fn res_to_ty(ty : ResTy) -> Ty raise FrontendError {
  match ty {
    ResInt => TyInt
    ResInt64 => TyInt64
    ResUInt => TyUInt
    ResUInt64 => TyUInt64
    ResInt16 => TyInt16
    ResUInt16 => TyUInt16
    ResByte => TyByte
    ResChar => TyChar
    ResFloat => TyFloat
    ResDouble => TyDouble
    ResBool => TyBool
    ResUnit => TyUnit
    ResArray(elem) => TyArray(res_to_ty(elem))
    ResFixedArray(elem) => TyFixedArray(res_to_ty(elem))
    ResArrayView(elem) => TyArrayView(res_to_ty(elem))
    ResMutArrayView(elem) => TyMutArrayView(res_to_ty(elem))
    ResMap(key, value) => TyMap(res_to_ty(key), res_to_ty(value))
    ResSet(elem) => TySet(res_to_ty(elem))
    ResString => TyString
    ResBytes => TyBytes
    ResBytesView => TyBytesView
    ResStringView => TyStringView
    ResV128 => TyV128
    ResReadOnlyArray(elem) => TyReadOnlyArray(res_to_ty(elem))
    ResUninitializedArray(elem) => TyUninitializedArray(res_to_ty(elem))
    ResStruct(name) => TyStruct(name)
    ResEnum(name) => TyEnum(name)
    ResFn(params, ret) => {
      let converted : Array[Ty] = []
      for param in params {
        converted.push(res_to_ty(param))
      }
      TyFn(converted, res_to_ty(ret))
    }
    ResTuple(elems) => {
      let converted : Array[Ty] = []
      for elem in elems {
        converted.push(res_to_ty(elem))
      }
      TyTuple(converted)
    }
    ResIter(elem) => TyIter(res_to_ty(elem))
    ResError => TyError
    ResSourceLoc => TySourceLoc
    ResAny => TyAny
    ResObject(name) => TyObject(name)
    ResNever =>
      raise FrontendError(
        "internal typecheck error: Never cannot be bound as a value",
      )
  }
}

///|
fn res_eq(a : ResTy, b : ResTy) -> Bool {
  // A wildcard (`_`) on either side matches any concrete type:
  // `FixedArray[_]` annotations accept any element type.
  match (a, b) {
    (ResAny, _) | (_, ResAny) => return true
    _ => ()
  }
  match a {
    ResInt =>
      match b {
        ResInt => true
        _ => false
      }
    ResInt64 =>
      match b {
        ResInt64 => true
        _ => false
      }
    ResUInt =>
      match b {
        ResUInt => true
        _ => false
      }
    ResUInt64 =>
      match b {
        ResUInt64 => true
        _ => false
      }
    ResInt16 =>
      match b {
        ResInt16 => true
        _ => false
      }
    ResUInt16 =>
      match b {
        ResUInt16 => true
        _ => false
      }
    ResByte =>
      match b {
        ResByte => true
        _ => false
      }
    ResChar =>
      match b {
        ResChar => true
        _ => false
      }
    ResFloat =>
      match b {
        ResFloat => true
        _ => false
      }
    ResDouble =>
      match b {
        ResDouble => true
        _ => false
      }
    ResBool =>
      match b {
        ResBool => true
        _ => false
      }
    ResUnit =>
      match b {
        ResUnit => true
        _ => false
      }
    ResNever =>
      match b {
        ResNever => true
        _ => false
      }
    ResArray(elem) =>
      match b {
        ResArray(other) => res_eq(elem, other)
        _ => false
      }
    ResFixedArray(elem) =>
      match b {
        ResFixedArray(other) => res_eq(elem, other)
        _ => false
      }
    ResArrayView(elem) =>
      match b {
        ResArrayView(other) => res_eq(elem, other)
        _ => false
      }
    ResMutArrayView(elem) =>
      match b {
        ResMutArrayView(other) => res_eq(elem, other)
        _ => false
      }
    ResMap(key, value) =>
      match b {
        ResMap(other_key, other_value) =>
          res_eq(key, other_key) && res_eq(value, other_value)
        _ => false
      }
    ResSet(elem) =>
      match b {
        ResSet(other) => res_eq(elem, other)
        _ => false
      }
    ResString =>
      match b {
        ResString => true
        _ => false
      }
    ResBytes =>
      match b {
        ResBytes => true
        _ => false
      }
    ResBytesView =>
      match b {
        ResBytesView => true
        _ => false
      }
    ResStringView =>
      match b {
        ResStringView => true
        _ => false
      }
    ResV128 =>
      match b {
        ResV128 => true
        _ => false
      }
    ResReadOnlyArray(elem) =>
      match b {
        ResReadOnlyArray(other) => res_eq(elem, other)
        _ => false
      }
    ResUninitializedArray(elem) =>
      match b {
        ResUninitializedArray(other) => res_eq(elem, other)
        _ => false
      }
    ResStruct(name) =>
      match b {
        ResStruct(other) => name == other
        _ => false
      }
    ResEnum(name) =>
      match b {
        ResEnum(other) => name == other
        _ => false
      }
    ResTuple(elems) =>
      match b {
        ResTuple(other) =>
          if elems.length() != other.length() {
            false
          } else {
            let mut equal = true
            let mut i = 0
            while i < elems.length() && equal {
              equal = res_eq(elems[i], other[i])
              i = i + 1
            }
            equal
          }
        _ => false
      }
    ResFn(params, ret) =>
      match b {
        ResFn(other_params, other_ret) =>
          if params.length() != other_params.length() {
            false
          } else {
            let mut equal = res_eq(ret, other_ret)
            let mut i = 0
            while i < params.length() && equal {
              equal = res_eq(params[i], other_params[i])
              i = i + 1
            }
            equal
          }
        _ => false
      }
    ResIter(elem) =>
      match b {
        ResIter(other) => res_eq(elem, other)
        _ => false
      }
    ResError =>
      match b {
        ResError => true
        _ => false
      }
    ResSourceLoc =>
      match b {
        ResSourceLoc => true
        _ => false
      }
    ResAny =>
      // A wildcard annotation element (`FixedArray[_]`) matches any
      // concrete type: the binding takes the RHS's concrete type.
      true
    ResObject(name) =>
      match b {
        ResObject(other) => name == other
        _ => false
      }
  }
}

///|
fn ty_eq(a : Ty, b : Ty) -> Bool {
  // A wildcard (`_`) on either side matches any concrete type.
  match (a, b) {
    (TyAny, _) | (_, TyAny) => return true
    _ => ()
  }
  match a {
    TyInt =>
      match b {
        TyInt => true
        _ => false
      }
    TyInt64 =>
      match b {
        TyInt64 => true
        _ => false
      }
    TyUInt =>
      match b {
        TyUInt => true
        _ => false
      }
    TyUInt64 =>
      match b {
        TyUInt64 => true
        _ => false
      }
    TyInt16 =>
      match b {
        TyInt16 => true
        _ => false
      }
    TyUInt16 =>
      match b {
        TyUInt16 => true
        _ => false
      }
    TyByte =>
      match b {
        TyByte => true
        _ => false
      }
    TyChar =>
      match b {
        TyChar => true
        _ => false
      }
    TyFloat =>
      match b {
        TyFloat => true
        _ => false
      }
    TyDouble =>
      match b {
        TyDouble => true
        _ => false
      }
    TyBool =>
      match b {
        TyBool => true
        _ => false
      }
    TyUnit =>
      match b {
        TyUnit => true
        _ => false
      }
    TyArray(elem) =>
      match b {
        TyArray(other) => ty_eq(elem, other)
        _ => false
      }
    TyFixedArray(elem) =>
      match b {
        TyFixedArray(other) => ty_eq(elem, other)
        _ => false
      }
    TyArrayView(elem) =>
      match b {
        TyArrayView(other) => ty_eq(elem, other)
        _ => false
      }
    TyMutArrayView(elem) =>
      match b {
        TyMutArrayView(other) => ty_eq(elem, other)
        _ => false
      }
    TyMap(key, value) =>
      match b {
        TyMap(other_key, other_value) =>
          ty_eq(key, other_key) && ty_eq(value, other_value)
        _ => false
      }
    TySet(elem) =>
      match b {
        TySet(other) => ty_eq(elem, other)
        _ => false
      }
    TyIter(elem) =>
      match b {
        TyIter(other) => ty_eq(elem, other)
        _ => false
      }
    TyString =>
      match b {
        TyString => true
        _ => false
      }
    TyBytes =>
      match b {
        TyBytes => true
        _ => false
      }
    TyBytesView =>
      match b {
        TyBytesView => true
        _ => false
      }
    TyStringView =>
      match b {
        TyStringView => true
        _ => false
      }
    TyV128 =>
      match b {
        TyV128 => true
        _ => false
      }
    TyError =>
      match b {
        TyError => true
        _ => false
      }
    TySourceLoc =>
      match b {
        TySourceLoc => true
        _ => false
      }
    TyAny =>
      // A wildcard type argument (`FixedArray[_]`) matches any type.
      true
    TyObject(name) =>
      match b {
        TyObject(other) => name == other
        _ => false
      }
    TyReadOnlyArray(elem) =>
      match b {
        TyReadOnlyArray(other) => ty_eq(elem, other)
        _ => false
      }
    TyUninitializedArray(elem) =>
      match b {
        TyUninitializedArray(other) => ty_eq(elem, other)
        _ => false
      }
    TyStruct(name) =>
      match b {
        TyStruct(other) => name == other
        _ => false
      }
    TyEnum(name) =>
      match b {
        TyEnum(other) => name == other
        _ => false
      }
    TyNamed(name) =>
      match b {
        TyNamed(other) => name == other
        _ => false
      }
    TyNamedArgs(name, args) =>
      match b {
        TyNamedArgs(other, other_args) =>
          if name != other || args.length() != other_args.length() {
            false
          } else {
            let mut equal = true
            let mut i = 0
            while i < args.length() && equal {
              equal = ty_eq(args[i], other_args[i])
              i = i + 1
            }
            equal
          }
        _ => false
      }
    TyVar(name) =>
      match b {
        TyVar(other) => name == other
        _ => false
      }
    TyFn(params, ret) =>
      match b {
        TyFn(other_params, other_ret) =>
          if params.length() != other_params.length() {
            false
          } else {
            let mut equal = ty_eq(ret, other_ret)
            let mut i = 0
            while i < params.length() && equal {
              equal = ty_eq(params[i], other_params[i])
              i = i + 1
            }
            equal
          }
        _ => false
      }
    TyTuple(elems) =>
      match b {
        TyTuple(other) =>
          if elems.length() != other.length() {
            false
          } else {
            let mut equal = true
            let mut i = 0
            while i < elems.length() && equal {
              equal = ty_eq(elems[i], other[i])
              i = i + 1
            }
            equal
          }
        _ => false
      }
  }
}

///|
/// Resolve a `TyNamed` against the program's struct/enum declarations.
/// The `Ty` returned is `TyStruct`/`TyEnum`; other types pass through.
/// Undeclared names are errors.
fn resolve_named_ty(
  ty : Ty,
  structs : Map[String, SubStruct],
  enums : Map[String, SubEnum],
  generic_structs : Map[String, SubStruct],
  generic_enums : Map[String, SubEnum],
) -> Ty raise FrontendError {
  match ty {
    TyNamed(name) =>
      if structs.contains(name) {
        TyStruct(name)
      } else if enums.contains(name) {
        TyEnum(name)
      } else if generic_structs.contains(name) || generic_enums.contains(name) {
        raise FrontendError(
          "type '\{name}' is generic and requires type arguments",
        )
      } else {
        raise FrontendError(
          "unknown type '\{name}' (no struct or enum declaration)",
        )
      }
    TyNamedArgs(name, args) => {
      // A generic struct/enum occurrence: the arguments must
      // already be concrete (resolved) here; a `TyVar` argument
      // means the enclosing generic declaration has not been
      // instantiated yet, which callers handle via `subst_ty`
      // first. The instance name is computed, not materialized:
      // `resolve_named_ty_with_generic` / `resolve_decl_ty` do
      // the materialization.
      let resolved_args : Array[Ty] = []
      for arg in args {
        resolved_args.push(
          resolve_named_ty(arg, structs, enums, generic_structs, generic_enums),
        )
      }
      if structs.contains(name) {
        TyStruct(instance_key(name, resolved_args))
      } else if enums.contains(name) {
        TyEnum(instance_key(name, resolved_args))
      } else {
        raise FrontendError(
          "unknown type '\{name}' (no struct or enum declaration)",
        )
      }
    }
    TyArray(elem) =>
      TyArray(
        resolve_named_ty(elem, structs, enums, generic_structs, generic_enums),
      )
    TyFixedArray(elem) =>
      TyFixedArray(
        resolve_named_ty(elem, structs, enums, generic_structs, generic_enums),
      )
    TyArrayView(elem) =>
      TyArrayView(
        resolve_named_ty(elem, structs, enums, generic_structs, generic_enums),
      )
    TyMutArrayView(elem) =>
      TyMutArrayView(
        resolve_named_ty(elem, structs, enums, generic_structs, generic_enums),
      )
    TyUninitializedArray(elem) =>
      TyUninitializedArray(
        resolve_named_ty(elem, structs, enums, generic_structs, generic_enums),
      )
    TyBytesView => TyBytesView
    TyStringView => TyStringView
    TyV128 => TyV128
    TyReadOnlyArray(elem) =>
      TyReadOnlyArray(
        resolve_named_ty(elem, structs, enums, generic_structs, generic_enums),
      )
    TyMap(key, value) =>
      TyMap(
        resolve_named_ty(key, structs, enums, generic_structs, generic_enums),
        resolve_named_ty(value, structs, enums, generic_structs, generic_enums),
      )
    TySet(elem) =>
      TySet(
        resolve_named_ty(elem, structs, enums, generic_structs, generic_enums),
      )
    TyFn(params, ret) => {
      let resolved : Array[Ty] = []
      for param in params {
        resolved.push(
          resolve_named_ty(
            param, structs, enums, generic_structs, generic_enums,
          ),
        )
      }
      TyFn(
        resolved,
        resolve_named_ty(ret, structs, enums, generic_structs, generic_enums),
      )
    }
    TyTuple(elems) => {
      let resolved : Array[Ty] = []
      for elem in elems {
        resolved.push(
          resolve_named_ty(elem, structs, enums, generic_structs, generic_enums),
        )
      }
      TyTuple(resolved)
    }
    TyIter(elem) =>
      TyIter(
        resolve_named_ty(elem, structs, enums, generic_structs, generic_enums),
      )
    TyAny => TyAny
    TyObject(name) => TyObject(name)
    _ => ty
  }
}

///|
/// Resolve a type occurrence that may mention a generic struct/enum
/// name. Bare names are resolved as before; `TyNamedArgs` requires
/// the name to be a generic declaration with matching arity and
/// materializes (and returns) the instance name. The arguments are
/// resolved recursively, so nested generics (`Box[Wrapper[Int]]`)
/// resolve inside-out.
fn resolve_named_ty_with_generic(
  ty : Ty,
  structs : Map[String, SubStruct],
  enums : Map[String, SubEnum],
  generic_structs : Map[String, SubStruct],
  generic_enums : Map[String, SubEnum],
) -> Ty raise FrontendError {
  match ty {
    TyNamedArgs(name, args) => {
      let (decl_params, is_struct) = match generic_structs.get(name) {
        Some(decl) => (decl.type_params, true)
        _ =>
          match generic_enums.get(name) {
            Some(decl) => (decl.type_params, false)
            _ => {
              if structs.contains(name) || enums.contains(name) {
                raise FrontendError(
                  "type '\{name}' is not generic and does not take type arguments",
                )
              }
              raise FrontendError(
                "unknown type '\{name}' (no struct or enum declaration)",
              )
            }
          }
      }
      if decl_params.length() != args.length() {
        raise FrontendError(
          "type '\{name}' expects \{decl_params.length()} type argument(s), got \{args.length()}",
        )
      }
      let resolved : Array[Ty] = []
      for arg in args {
        resolved.push(
          resolve_named_ty_with_generic(
            arg, structs, enums, generic_structs, generic_enums,
          ),
        )
      }
      // An argument that still mentions a type variable (a `TyVar`,
      // or a nested `TyNamedArgs` kept unmaterialized for the same
      // reason) belongs to a generic declaration that has not been
      // instantiated yet. Do not bake the variable into an instance
      // key (`Option__T`): `subst_ty` matches `TyVar`s, not the
      // encoded name, so the instance could never be substituted
      // back to a concrete type. Keep the `TyNamedArgs` form; the
      // caller's `instantiate`/`instantiate_func` substitution
      // followed by a second resolution materializes it.
      for resolved_arg in resolved {
        if ty_contains_var(resolved_arg) {
          return TyNamedArgs(name, resolved)
        }
      }
      if is_struct {
        TyStruct(instance_key(name, resolved))
      } else {
        TyEnum(instance_key(name, resolved))
      }
    }
    TyArray(elem) =>
      TyArray(
        resolve_named_ty_with_generic(
          elem, structs, enums, generic_structs, generic_enums,
        ),
      )
    TyFixedArray(elem) =>
      TyFixedArray(
        resolve_named_ty_with_generic(
          elem, structs, enums, generic_structs, generic_enums,
        ),
      )
    TyArrayView(elem) =>
      TyArrayView(
        resolve_named_ty_with_generic(
          elem, structs, enums, generic_structs, generic_enums,
        ),
      )
    TyMutArrayView(elem) =>
      TyMutArrayView(
        resolve_named_ty_with_generic(
          elem, structs, enums, generic_structs, generic_enums,
        ),
      )
    TyUninitializedArray(elem) =>
      TyUninitializedArray(
        resolve_named_ty_with_generic(
          elem, structs, enums, generic_structs, generic_enums,
        ),
      )
    TyBytesView => TyBytesView
    TyStringView => TyStringView
    TyV128 => TyV128
    TyReadOnlyArray(elem) =>
      TyReadOnlyArray(
        resolve_named_ty_with_generic(
          elem, structs, enums, generic_structs, generic_enums,
        ),
      )
    TyMap(key, value) =>
      TyMap(
        resolve_named_ty_with_generic(
          key, structs, enums, generic_structs, generic_enums,
        ),
        resolve_named_ty_with_generic(
          value, structs, enums, generic_structs, generic_enums,
        ),
      )
    TySet(elem) =>
      TySet(
        resolve_named_ty_with_generic(
          elem, structs, enums, generic_structs, generic_enums,
        ),
      )
    TyFn(params, ret) => {
      let resolved : Array[Ty] = []
      for param in params {
        resolved.push(
          resolve_named_ty_with_generic(
            param, structs, enums, generic_structs, generic_enums,
          ),
        )
      }
      TyFn(
        resolved,
        resolve_named_ty_with_generic(
          ret, structs, enums, generic_structs, generic_enums,
        ),
      )
    }
    TyTuple(elems) => {
      let resolved : Array[Ty] = []
      for elem in elems {
        resolved.push(
          resolve_named_ty_with_generic(
            elem, structs, enums, generic_structs, generic_enums,
          ),
        )
      }
      TyTuple(resolved)
    }
    TyIter(elem) =>
      TyIter(
        resolve_named_ty_with_generic(
          elem, structs, enums, generic_structs, generic_enums,
        ),
      )
    TyAny => TyAny
    TyObject(name) => TyObject(name)
    _ => resolve_named_ty(ty, structs, enums, generic_structs, generic_enums)
  }
}

///|
/// Resolve each type argument of a `TyNamedArgs` occurrence and
/// return the parallel `(name, resolved_args)` used to name and
/// materialize the instance.
fn resolve_ty_args(
  name : String,
  args : Array[Ty],
  structs : Map[String, SubStruct],
  enums : Map[String, SubEnum],
  generic_structs : Map[String, SubStruct],
  generic_enums : Map[String, SubEnum],
) -> Array[Ty] raise FrontendError {
  let resolved : Array[Ty] = []
  for arg in args {
    resolved.push(
      resolve_named_ty_with_generic(
        arg, structs, enums, generic_structs, generic_enums,
      ),
    )
  }
  resolved
}

///|
/// Substitute a generic struct declaration's type parameters with
/// concrete values, producing a concrete `SubStruct` named
/// `instance_key(base, values)`.
fn instantiate_struct_decl(decl : SubStruct, values : Array[Ty]) -> SubStruct {
  let fields : Array[SubStructField] = []
  for field in decl.fields {
    fields.push({
      name: field.name,
      ty: subst_ty(field.ty, decl.type_params, values),
      mut_: field.mut_,
    })
  }
  {
    name: instance_key(decl.name, values),
    type_params: [],
    fields,
    is_pub: decl.is_pub,
  }
}

///|
/// Substitute a generic enum declaration's type parameters with
/// concrete values, producing a concrete `SubEnum` named
/// `instance_key(base, values)`.
fn instantiate_enum_decl(decl : SubEnum, values : Array[Ty]) -> SubEnum {
  let variants : Array[SubVariant] = []
  for variant in decl.variants {
    let args : Array[Ty] = []
    for arg_ty in variant.args {
      args.push(subst_ty(arg_ty, decl.type_params, values))
    }
    variants.push({ name: variant.name, args, })
  }
  {
    name: instance_key(decl.name, values),
    type_params: [],
    variants,
    is_pub: decl.is_pub,
  }
}

///|
/// Materialize every generic struct/enum instance mentioned by the
/// program (function signatures, struct fields, variant arguments,
/// and transitively the fields/variants of instances themselves)
/// into the concrete `structs`/`enums` maps. The generic
/// declarations stay in `generic_structs`/`generic_enums` for
/// on-demand instantiation during typechecking; a `pending` queue
/// drives the fixpoint so nested generics (`Box[Wrapper[Int]]`)
/// materialize inside-out. Instances are appended to
/// `materialized_structs`/`materialized_enums` in discovery order
/// (after the base declarations) for lowering.
fn materialize_type_instances(
  structs : Map[String, SubStruct],
  enums : Map[String, SubEnum],
  generic_structs : Map[String, SubStruct],
  generic_enums : Map[String, SubEnum],
  program : SubProgram,
  materialized_structs : Array[SubStruct],
  materialized_enums : Array[SubEnum],
) -> Unit raise FrontendError {
  let seen : Map[String, Bool] = Map([])
  let pending : Array[(String, Bool, Array[Ty])] = []
  let mut pending_head = 0
  fn queue_instance(
    name : String,
    is_struct : Bool,
    values : Array[Ty],
  ) -> Unit {
    let key = instance_key(name, values)
    if !seen.contains(key) {
      seen.set(key, true)
      pending.push((name, is_struct, values))
    }
  }
  // Seed from every type occurrence that can mention a generic type.
  // Only concrete occurrences are seeded: generic function signatures
  // and generic declaration bodies mention `TyVar`s, whose bindings
  // are only known at instantiation sites (struct/enum literals and
  // generic calls), handled by `ensure_instance` / `SStructLit`.
  fn scan_ty(ty : Ty) -> Unit raise FrontendError {
    match ty {
      TyNamedArgs(name, args) => {
        for arg in args {
          scan_ty(arg)
        }
        // Skip occurrences still mentioning a type variable: the
        // enclosing generic declaration will be instantiated by its
        // own use site, and `ensure_instance` materializes the
        // nested instance then.
        if !ty_contains_var(ty) {
          let resolved = resolve_ty_args(
            name, args, structs, enums, generic_structs, generic_enums,
          )
          let is_struct = generic_structs.contains(name)
          queue_instance(name, is_struct, resolved)
        }
      }
      TyArray(elem) => scan_ty(elem)
      TyFixedArray(elem) => scan_ty(elem)
      TyArrayView(elem) => scan_ty(elem)
      TyMutArrayView(elem) => scan_ty(elem)
      TyBytesView => ()
      TyStringView => ()
      TyV128 => ()
      TyReadOnlyArray(elem) => scan_ty(elem)
      TyUninitializedArray(elem) => scan_ty(elem)
      TyFn(params, ret) => {
        for param in params {
          scan_ty(param)
        }
        scan_ty(ret)
      }
      TyTuple(elems) =>
        for elem in elems {
          scan_ty(elem)
        }
      _ => ()
    }
  }
  for func in program.funcs {
    for pair in func.params {
      scan_ty(pair.1)
    }
    scan_ty(func.ret)
  }
  for decl in program.structs {
    for field in decl.fields {
      scan_ty(field.ty)
    }
  }
  for decl in program.enums {
    for variant in decl.variants {
      for arg_ty in variant.args {
        scan_ty(arg_ty)
      }
    }
  }
  // Fixpoint: materializing an instance may mention further
  // generic types in its substituted fields/variants.
  while pending_head < pending.length() {
    let (name, is_struct, values) = pending[pending_head]
    pending_head = pending_head + 1
    if is_struct {
      let base = match generic_structs.get(name) {
        Some(decl) => decl
        None => continue
      }
      let instance = instantiate_struct_decl(base, values)
      structs.set(instance.name, instance)
      materialized_structs.push(instance)
      for field in instance.fields {
        scan_ty(field.ty)
      }
    } else {
      let base = match generic_enums.get(name) {
        Some(decl) => decl
        None => continue
      }
      let instance = instantiate_enum_decl(base, values)
      enums.set(instance.name, instance)
      materialized_enums.push(instance)
      for variant in instance.variants {
        for arg_ty in variant.args {
          scan_ty(arg_ty)
        }
      }
    }
  }
}

///|
/// On-demand instance materialization during typechecking: if the
/// `TyNamedArgs` occurrence is not yet in the concrete maps,
/// instantiate it (and, recursively, any generic types in its
/// substituted fields/variants). `structs`/`enums` are the shared
/// concrete maps; `materialized_structs`/`materialized_enums` are
/// the discovery-order arrays passed through `ctx`.
fn ensure_instance(
  name : String,
  is_struct : Bool,
  values : Array[Ty],
  ctx : CheckCtx,
) -> Unit raise FrontendError {
  let instance_name = instance_key(name, values)
  if is_struct {
    if ctx.structs.contains(instance_name) {
      return
    }
    let base = match ctx.generic_structs.get(name) {
      Some(decl) => decl
      None => return
    }
    let instance = instantiate_struct_decl(base, values)
    ctx.structs.set(instance_name, instance)
    ctx.materialized_structs.push(instance)
    for field in instance.fields {
      match field.ty {
        TyNamedArgs(n, args) => {
          let resolved = resolve_ty_args(
            n,
            args,
            ctx.structs,
            ctx.enums,
            ctx.generic_structs,
            ctx.generic_enums,
          )
          ensure_instance(n, ctx.generic_structs.contains(n), resolved, ctx)
        }
        TyArray(elem) => ensure_in_ty(elem, ctx)
        TyFixedArray(elem) => ensure_in_ty(elem, ctx)
        TyFn(params, ret) => {
          for param in params {
            ensure_in_ty(param, ctx)
          }
          ensure_in_ty(ret, ctx)
        }
        TyTuple(elems) =>
          for elem in elems {
            ensure_in_ty(elem, ctx)
          }
        _ => ()
      }
    }
  } else {
    if ctx.enums.contains(instance_name) {
      return
    }
    let base = match ctx.generic_enums.get(name) {
      Some(decl) => decl
      None => return
    }
    let instance = instantiate_enum_decl(base, values)
    ctx.enums.set(instance_name, instance)
    ctx.materialized_enums.push(instance)
    for variant in instance.variants {
      for arg_ty in variant.args {
        match arg_ty {
          TyNamedArgs(n, args) => {
            let resolved = resolve_ty_args(
              n,
              args,
              ctx.structs,
              ctx.enums,
              ctx.generic_structs,
              ctx.generic_enums,
            )
            ensure_instance(n, ctx.generic_structs.contains(n), resolved, ctx)
          }
          TyArray(elem) => ensure_in_ty(elem, ctx)
          TyFixedArray(elem) => ensure_in_ty(elem, ctx)
          TyFn(params, ret) => {
            for param in params {
              ensure_in_ty(param, ctx)
            }
            ensure_in_ty(ret, ctx)
          }
          TyTuple(elems) =>
            for elem in elems {
              ensure_in_ty(elem, ctx)
            }
          _ => ()
        }
      }
    }
  }
}

///|
/// Resolve a declaration field/variant type (raw `Ty` from a
/// concrete struct/enum declaration) against the ctx tables,
/// materializing any generic instance it mentions on demand.
/// The returned type is always `TyStruct`/`TyEnum`/`TyArray`/
/// `TyFn`/`TyInt`/`TyBool`/`TyString`/`TyUnit` (never `TyVar` or
/// `TyNamedArgs`), so callers can feed it straight to `ty_to_res`
/// or `expect_strict`.
fn resolve_decl_ty(ty : Ty, ctx : CheckCtx) -> Ty raise FrontendError {
  match ty {
    TyNamedArgs(name, args) => {
      let resolved = resolve_ty_args(
        name,
        args,
        ctx.structs,
        ctx.enums,
        ctx.generic_structs,
        ctx.generic_enums,
      )
      ensure_instance(name, ctx.generic_structs.contains(name), resolved, ctx)
      if ctx.generic_structs.contains(name) {
        TyStruct(instance_key(name, resolved))
      } else {
        TyEnum(instance_key(name, resolved))
      }
    }
    TyArray(elem) => TyArray(resolve_decl_ty(elem, ctx))
    TyFixedArray(elem) => TyFixedArray(resolve_decl_ty(elem, ctx))
    TyArrayView(elem) => TyArrayView(resolve_decl_ty(elem, ctx))
    TyMutArrayView(elem) => TyMutArrayView(resolve_decl_ty(elem, ctx))
    TyBytesView => TyBytesView
    TyStringView => TyStringView
    TyV128 => TyV128
    TyReadOnlyArray(elem) => TyReadOnlyArray(resolve_decl_ty(elem, ctx))
    TyUninitializedArray(elem) =>
      TyUninitializedArray(resolve_decl_ty(elem, ctx))
    TyMap(key, value) =>
      TyMap(resolve_decl_ty(key, ctx), resolve_decl_ty(value, ctx))
    TySet(elem) => TySet(resolve_decl_ty(elem, ctx))
    TyFn(params, ret) => {
      let resolved : Array[Ty] = []
      for param in params {
        resolved.push(resolve_decl_ty(param, ctx))
      }
      TyFn(resolved, resolve_decl_ty(ret, ctx))
    }
    TyTuple(elems) => {
      let resolved : Array[Ty] = []
      for elem in elems {
        resolved.push(resolve_decl_ty(elem, ctx))
      }
      TyTuple(resolved)
    }
    TyIter(elem) => TyIter(resolve_decl_ty(elem, ctx))
    _ =>
      resolve_named_ty(
        ty,
        ctx.structs,
        ctx.enums,
        ctx.generic_structs,
        ctx.generic_enums,
      )
  }
}

///|
/// On-demand instance materialization for a type occurrence that
/// may contain `TyNamedArgs` (used by `ensure_instance`).
fn ensure_in_ty(ty : Ty, ctx : CheckCtx) -> Unit raise FrontendError {
  match ty {
    TyNamedArgs(name, args) => {
      let resolved = resolve_ty_args(
        name,
        args,
        ctx.structs,
        ctx.enums,
        ctx.generic_structs,
        ctx.generic_enums,
      )
      ensure_instance(name, ctx.generic_structs.contains(name), resolved, ctx)
    }
    TyArray(elem) => ensure_in_ty(elem, ctx)
    TyFixedArray(elem) => ensure_in_ty(elem, ctx)
    TyArrayView(elem) => ensure_in_ty(elem, ctx)
    TyMutArrayView(elem) => ensure_in_ty(elem, ctx)
    TyBytesView => ()
    TyStringView => ()
    TyV128 => ()
    TyReadOnlyArray(elem) => ensure_in_ty(elem, ctx)
    TyUninitializedArray(elem) => ensure_in_ty(elem, ctx)
    TyMap(key, value) => {
      ensure_in_ty(key, ctx)
      ensure_in_ty(value, ctx)
    }
    TySet(elem) => ensure_in_ty(elem, ctx)
    TyFn(params, ret) => {
      for param in params {
        ensure_in_ty(param, ctx)
      }
      ensure_in_ty(ret, ctx)
    }
    TyTuple(elems) =>
      for elem in elems {
        ensure_in_ty(elem, ctx)
      }
    TyIter(elem) => ensure_in_ty(elem, ctx)
    _ => ()
  }
}

///|
/// Does `ty` mention the type variable `name`?
fn ty_mentions_var(ty : Ty, name : String) -> Bool {
  match ty {
    TyVar(n) => n == name
    TyArray(elem) => ty_mentions_var(elem, name)
    TyFixedArray(elem) => ty_mentions_var(elem, name)
    TyArrayView(elem) => ty_mentions_var(elem, name)
    TyMutArrayView(elem) => ty_mentions_var(elem, name)
    TyReadOnlyArray(elem) => ty_mentions_var(elem, name)
    TyUninitializedArray(elem) => ty_mentions_var(elem, name)
    TyMap(key, value) =>
      ty_mentions_var(key, name) || ty_mentions_var(value, name)
    TySet(elem) => ty_mentions_var(elem, name)
    TyNamedArgs(_, args) => {
      for arg in args {
        if ty_mentions_var(arg, name) {
          return true
        }
      }
      false
    }
    TyFn(params, ret) =>
      if ty_mentions_var(ret, name) {
        true
      } else {
        for param in params {
          if ty_mentions_var(param, name) {
            return true
          }
        }
        false
      }
    TyTuple(elems) => {
      for elem in elems {
        if ty_mentions_var(elem, name) {
          return true
        }
      }
      false
    }
    TyIter(elem) => ty_mentions_var(elem, name)
    _ => false
  }
}

///|
/// Does `ty` mention `Iter[...]` anywhere (including nested)?
fn ty_contains_iter(ty : Ty) -> Bool {
  match ty {
    TyIter(_) => true
    TyArray(elem) => ty_contains_iter(elem)
    TyFixedArray(elem) => ty_contains_iter(elem)
    TyArrayView(elem) => ty_contains_iter(elem)
    TyMutArrayView(elem) => ty_contains_iter(elem)
    TyReadOnlyArray(elem) => ty_contains_iter(elem)
    TyUninitializedArray(elem) => ty_contains_iter(elem)
    TyMap(key, value) => ty_contains_iter(key) || ty_contains_iter(value)
    TySet(elem) => ty_contains_iter(elem)
    TyNamedArgs(_, args) => {
      for arg in args {
        if ty_contains_iter(arg) {
          return true
        }
      }
      false
    }
    TyFn(params, ret) => {
      for param in params {
        if ty_contains_iter(param) {
          return true
        }
      }
      ty_contains_iter(ret)
    }
    TyTuple(elems) => {
      for elem in elems {
        if ty_contains_iter(elem) {
          return true
        }
      }
      false
    }
    _ => false
  }
}

///|
/// Does `ty` mention any type variable?
fn ty_contains_var(ty : Ty) -> Bool {
  match ty {
    TyVar(_) => true
    TyArray(elem) => ty_contains_var(elem)
    TyFixedArray(elem) => ty_contains_var(elem)
    TyArrayView(elem) => ty_contains_var(elem)
    TyMutArrayView(elem) => ty_contains_var(elem)
    TyBytesView => false
    TyStringView => false
    TyV128 => false
    TyReadOnlyArray(elem) => ty_contains_var(elem)
    TyUninitializedArray(elem) => ty_contains_var(elem)
    TyError => false
    TySourceLoc => false
    TyMap(key, value) => ty_contains_var(key) || ty_contains_var(value)
    TySet(elem) => ty_contains_var(elem)
    TyNamedArgs(_, args) => {
      for arg in args {
        if ty_contains_var(arg) {
          return true
        }
      }
      false
    }
    TyFn(params, ret) =>
      if ty_contains_var(ret) {
        true
      } else {
        for param in params {
          if ty_contains_var(param) {
            return true
          }
        }
        false
      }
    TyTuple(elems) => {
      for elem in elems {
        if ty_contains_var(elem) {
          return true
        }
      }
      false
    }
    TyIter(elem) => ty_contains_var(elem)
    _ => false
  }
}

///|
/// Unify a pattern type (which may contain `TyVar`s) with a concrete
/// actual type, recording `name -> actual` into `bindings`. A `TyVar`
/// already bound must agree; a second distinct binding is an error.
fn unify_ty(
  pattern : Ty,
  actual : Ty,
  bindings : Map[String, Ty],
  context : String,
) -> Unit raise FrontendError {
  match pattern {
    TyVar(name) =>
      match bindings.get(name) {
        Some(bound) =>
          if !ty_eq(bound, actual) {
            raise FrontendError(
              "\{context}: type parameter '\{name}' is already bound to \{ty_name(bound)}, cannot also be \{ty_name(actual)}",
            )
          }
        None => bindings.set(name, actual)
      }
    TyArray(elem) =>
      match actual {
        TyArray(other) => unify_ty(elem, other, bindings, context)
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    TyFixedArray(elem) =>
      match actual {
        TyFixedArray(other) => unify_ty(elem, other, bindings, context)
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    TyArrayView(elem) =>
      match actual {
        TyArrayView(other) => unify_ty(elem, other, bindings, context)
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    TyMutArrayView(elem) =>
      match actual {
        TyMutArrayView(other) => unify_ty(elem, other, bindings, context)
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    TyBytesView =>
      match actual {
        TyBytesView => ()
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    TyStringView =>
      match actual {
        TyStringView => ()
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    TyV128 =>
      match actual {
        TyV128 => ()
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    TyReadOnlyArray(elem) =>
      match actual {
        TyReadOnlyArray(other) => unify_ty(elem, other, bindings, context)
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    TyUninitializedArray(elem) =>
      match actual {
        TyUninitializedArray(other) => unify_ty(elem, other, bindings, context)
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    TyMap(key, value) =>
      match actual {
        TyMap(other_key, other_value) => {
          unify_ty(key, other_key, bindings, context)
          unify_ty(value, other_value, bindings, context)
        }
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    TySet(elem) =>
      match actual {
        TySet(other) => unify_ty(elem, other, bindings, context)
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    TyNamedArgs(name, args) =>
      // A generic struct/enum pattern (e.g. `Box[T]`) against a
      // concrete instance name (`Box__Int`): bind each `TyVar`
      // argument from the instance's encoded type arguments.
      match actual {
        TyStruct(instance_name) | TyEnum(instance_name) => {
          let decoded = decode_instance_key(instance_name)
          match decoded {
            Some((base, values)) if base == name &&
              values.length() == args.length() => {
              let mut i = 0
              while i < args.length() {
                unify_ty(args[i], values[i], bindings, context)
                i = i + 1
              }
            }
            _ =>
              raise FrontendError(
                "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
              )
          }
        }
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    TyFn(params, ret) =>
      match actual {
        TyFn(other_params, other_ret) => {
          if params.length() != other_params.length() {
            raise FrontendError(
              "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
            )
          }
          let mut i = 0
          while i < params.length() {
            unify_ty(params[i], other_params[i], bindings, context)
            i = i + 1
          }
          unify_ty(ret, other_ret, bindings, context)
        }
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    TyTuple(elems) =>
      match actual {
        TyTuple(other) => {
          if elems.length() != other.length() {
            raise FrontendError(
              "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
            )
          }
          let mut i = 0
          while i < elems.length() {
            unify_ty(elems[i], other[i], bindings, context)
            i = i + 1
          }
        }
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    _ =>
      if !ty_eq(pattern, actual) {
        raise FrontendError(
          "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
        )
      }
  }
}

///|
/// Check that every type parameter of `sig` was bound during inference.
fn require_all_bound(
  sig : FuncSig,
  bindings : Map[String, Ty],
  name : String,
) -> Unit raise FrontendError {
  for type_param in sig.type_params {
    if !bindings.contains(type_param) {
      raise FrontendError(
        "cannot infer type parameter '\{type_param}' of function '\{name}': no argument determines it",
      )
    }
  }
}

///|
/// The values bound so far for `names`, in parallel order; an unbound
/// parameter keeps its own `TyVar` as a placeholder value, so the
/// substitution is parallel with `names` and `subst_ty` leaves the
/// unbound variable's occurrences untouched.
fn partial_bindings_values(
  names : Array[String],
  bindings : Map[String, Ty],
) -> Array[Ty] {
  let values : Array[Ty] = []
  for name in names {
    match bindings.get(name) {
      Some(value) => values.push(value)
      None => values.push(TyVar(name))
    }
  }
  values
}

///|
fn instantiate(
  sig : FuncSig,
  bindings : Map[String, Ty],
  name : String,
) -> FuncSig raise FrontendError {
  require_all_bound(sig, bindings, name)
  let values : Array[Ty] = []
  for type_param in sig.type_params {
    values.push(bindings.get(type_param).unwrap())
  }
  let params : Array[Ty] = []
  for param in sig.params {
    params.push(subst_ty(param, sig.type_params, values))
  }
  {
    type_params: [],
    constraints: [],
    params,
    param_names: sig.param_names,
    param_kinds: sig.param_kinds,
    ret: subst_ty(sig.ret, sig.type_params, values),
    err_ty: match sig.err_ty {
      Some(ty) => Some(subst_ty(ty, sig.type_params, values))
      None => None
    },
  }
}

///|
/// The set of `impl` methods registered for a concrete self type: for
/// each trait, the methods with an impl for this type. A trait
/// constraint `T : Trait` on a generic call is satisfied when the
/// concrete type of `T` has at least one impl of `Trait` (the subset
/// has no `impl Trait for T` relation declarations and no
/// multi-method requirement tracking; each impl method is registered
/// independently, mirroring `impl_key` lookups at call sites).

///|
/// Base name under which an impl for `concrete` is registered in
/// `ctx.impls` (the receiver's bare name: `Byte` for `TyByte`,
/// `Array` for `TyArray(_)`, ...). `None` for types that cannot
/// carry a body impl in the subset (function types, tuples, ...).
fn impl_base_name(concrete : Ty) -> String? {
  match concrete {
    TyNamed(name) | TyStruct(name) | TyEnum(name) => Some(name)
    TyArray(_) => Some("Array")
    TyFixedArray(_) => Some("FixedArray")
    TyArrayView(_) => Some("ArrayView")
    TyMutArrayView(_) => Some("MutArrayView")
    TyReadOnlyArray(_) => Some("ReadOnlyArray")
    TyUninitializedArray(_) => Some("UninitializedArray")
    TyBool => Some("Bool")
    TyByte => Some("Byte")
    TyChar => Some("Char")
    TyUnit => Some("Unit")
    TyInt => Some("Int32")
    TyInt64 => Some("Int64")
    TyUInt => Some("UInt32")
    TyUInt64 => Some("UInt64")
    TyInt16 => Some("Int16")
    TyUInt16 => Some("UInt16")
    TyFloat => Some("Float")
    TyDouble => Some("Double")
    TyString => Some("String")
    TyStringView => Some("StringView")
    TyBytes => Some("Bytes")
    TyBytesView => Some("BytesView")
    TyError => Some("Error")
    TySourceLoc => Some("SourceLoc")
    TyTuple(_) =>
      // A concrete tuple keys by its encoded type (`Tuple2_Int_String`),
      // matching `impl_self_base`'s `TyTuple` arm.
      Some(encode_ty_key(concrete))
    _ => None
  }
}

///|
/// Whether a generic impl template's self type matches the concrete
/// type and its own impl-level constraints hold for the bindings
/// induced by the match (e.g. `impl[T : Eq] Eq for Array[T]`
/// satisfies `Eq` for `Array[Byte]` only when `Byte` itself has an
/// `Eq` impl). Shape matching is tried with `unify_ty`; a mismatch
/// or a failing nested constraint rejects the template.
fn template_matches_concrete(
  template : SubImpl,
  concrete : Ty,
  ctx : CheckCtx,
) -> Bool {
  let bindings : Map[String, Ty] = Map([])
  let matched = try {
    unify_ty(template.self_ty, concrete, bindings, "impl template self type")
    true
  } catch {
    FrontendError(_) => false
  }
  if !matched {
    return false
  }
  for (param, trait_name) in template.impl_constraints {
    match bindings.get(param) {
      Some(bound) =>
        if !type_has_trait_impl(ctx, bound, trait_name) {
          return false
        }
      None => return false
    }
  }
  true
}

///|
fn type_has_trait_impl(
  ctx : CheckCtx,
  concrete : Ty,
  trait_name : String,
) -> Bool {
  // Bindings from a receiver-type decode (`decode_instance_args`)
  // are `TyNamed` instance names (`Box__Int`); the impl table is
  // keyed by the same names, so accept `TyNamed` alongside the
  // resolved `TyStruct`/`TyEnum` shapes. Scalar and container
  // builtins key by their bare base name (`Byte`, `Array`, ...)
  // through `impl_base_name`.
  match impl_base_name(concrete) {
    Some(name) =>
      // Any impl of this trait for this type satisfies the constraint;
      // the impl table is keyed by (self type, method), so probe one
      // method of the trait (the subset requires at least one method
      // per impl, and every method of a trait has its own impl entry
      // when the trait is fully implemented).
      match ctx.traits.get(trait_name) {
        Some(trait_decl) => {
          for method in trait_decl.methods {
            if ctx.impls.contains(impl_key(name, method.name)) {
              return true
            }
            // A generic template for this trait and method whose
            // self type matches the concrete type also satisfies
            // the constraint.
            for template in ctx.impl_templates {
              if template.trait_name == trait_name &&
                template.method == method.name &&
                template_matches_concrete(template, concrete, ctx) {
                return true
              }
            }
          }
          false
        }
        None => false
      }
    None => false
  }
}

///|
/// Verify that every trait constraint of a generic function holds for
/// the concrete bindings inferred at a call site.
/// Validate a struct field / enum variant argument type: function
/// types are allowed (they are headed kind-3 closure environments,
/// the same representation as `Array` elements), as are named types
/// that resolve to a declaration and `Array[...]` of those. Type
/// variables are only allowed when they are declared type parameters
/// of the enclosing generic struct/enum declaration (validated by
/// `check_decl_type_vars`); unbound type variables are rejected.
fn check_heap_field_type(
  ty : Ty,
  structs : Map[String, SubStruct],
  enums : Map[String, SubEnum],
  generic_structs : Map[String, SubStruct],
  generic_enums : Map[String, SubEnum],
  context : String,
) -> Unit raise FrontendError {
  match ty {
    TyVar(name) =>
      raise FrontendError(
        "\{context} mentions unbound type parameter '\{name}' in the subset",
      )
    TyNamed(name) =>
      if !structs.contains(name) && !enums.contains(name) {
        raise FrontendError(
          "unknown type '\{name}' (no struct or enum declaration)",
        )
      }
    TyNamedArgs(name, args) => {
      // Generic declarations (including the built-in `Option[T]`)
      // live in the generic tables, not in `structs`/`enums`.
      let decl_params = match generic_structs.get(name) {
        Some(decl) => decl.type_params
        _ =>
          match generic_enums.get(name) {
            Some(decl) => decl.type_params
            _ =>
              match structs.get(name) {
                Some(decl) => decl.type_params
                _ =>
                  match enums.get(name) {
                    Some(decl) => decl.type_params
                    _ =>
                      raise FrontendError(
                        "unknown type '\{name}' (no struct or enum declaration)",
                      )
                  }
              }
          }
      }
      if decl_params.length() != args.length() {
        raise FrontendError(
          "type '\{name}' expects \{decl_params.length()} type argument(s), got \{args.length()}",
        )
      }
      for arg in args {
        check_heap_field_type(
          arg, structs, enums, generic_structs, generic_enums, context,
        )
      }
    }
    TyArray(elem) =>
      check_heap_field_type(
        elem, structs, enums, generic_structs, generic_enums, context,
      )
    TyError => ()
    TySourceLoc => ()
    TyMap(key, value) => {
      check_heap_field_type(
        key, structs, enums, generic_structs, generic_enums, context,
      )
      check_heap_field_type(
        value, structs, enums, generic_structs, generic_enums, context,
      )
    }
    TySet(elem) =>
      check_heap_field_type(
        elem, structs, enums, generic_structs, generic_enums, context,
      )
    TyFn(params, ret) => {
      for param in params {
        check_heap_field_type(
          param, structs, enums, generic_structs, generic_enums, context,
        )
      }
      check_heap_field_type(
        ret, structs, enums, generic_structs, generic_enums, context,
      )
    }
    TyTuple(elems) =>
      for elem in elems {
        check_heap_field_type(
          elem, structs, enums, generic_structs, generic_enums, context,
        )
      }
    _ => ()
  }
}

///|
/// Validate that every `TyVar` in a generic struct/enum declaration's
/// field/variant type is one of the declaration's declared type
/// parameters, and that a bare `TyNamed` of the declaration itself
/// (recursive, e.g. `struct Node[T] { next : Node }`) is rejected.
/// Type arguments of `TyNamedArgs` must name a generic declaration
/// with the right arity; concrete argument shapes are re-validated
/// per instantiation by `check_heap_field_type`.
fn check_decl_type_vars(
  ty : Ty,
  params : Array[String],
  structs : Map[String, SubStruct],
  enums : Map[String, SubEnum],
  generic_structs : Map[String, SubStruct],
  generic_enums : Map[String, SubEnum],
  context : String,
) -> Unit raise FrontendError {
  match ty {
    TyVar(name) =>
      if !params.contains(name) {
        raise FrontendError("\{context} mentions type parameter '\{name}'")
      }
    TyNamed(name) =>
      // In a generic declaration, a bare name that is not a declared
      // struct/enum (concrete or generic) is an unbound type
      // parameter spelled without brackets, e.g.
      // `struct Box[T] { mut v : U }`. Concrete declarations leave
      // unknown names to `check_heap_field_type`'s "unknown type"
      // diagnostic instead.
      if params.length() != 0 &&
        !structs.contains(name) &&
        !enums.contains(name) &&
        !generic_structs.contains(name) &&
        !generic_enums.contains(name) {
        raise FrontendError("\{context} mentions type parameter '\{name}'")
      }
    TyNamedArgs(name, args) => {
      let decl_params = match generic_structs.get(name) {
        Some(decl) => decl.type_params
        _ =>
          match generic_enums.get(name) {
            Some(decl) => decl.type_params
            _ =>
              match structs.get(name) {
                Some(decl) => decl.type_params
                _ =>
                  match enums.get(name) {
                    Some(decl) => decl.type_params
                    _ =>
                      raise FrontendError(
                        "unknown type '\{name}' (no struct or enum declaration)",
                      )
                  }
              }
          }
      }
      if decl_params.length() != args.length() {
        raise FrontendError(
          "type '\{name}' expects \{decl_params.length()} type argument(s), got \{args.length()}",
        )
      }
      for arg in args {
        check_decl_type_vars(
          arg, params, structs, enums, generic_structs, generic_enums, context,
        )
      }
    }
    TyArray(elem) =>
      check_decl_type_vars(
        elem, params, structs, enums, generic_structs, generic_enums, context,
      )
    TyMap(key, value) => {
      check_decl_type_vars(
        key, params, structs, enums, generic_structs, generic_enums, context,
      )
      check_decl_type_vars(
        value, params, structs, enums, generic_structs, generic_enums, context,
      )
    }
    TySet(elem) =>
      check_decl_type_vars(
        elem, params, structs, enums, generic_structs, generic_enums, context,
      )
    TyFn(fn_params, ret) => {
      for param in fn_params {
        check_decl_type_vars(
          param, params, structs, enums, generic_structs, generic_enums, context,
        )
      }
      check_decl_type_vars(
        ret, params, structs, enums, generic_structs, generic_enums, context,
      )
    }
    TyTuple(elems) =>
      for elem in elems {
        check_decl_type_vars(
          elem, params, structs, enums, generic_structs, generic_enums, context,
        )
      }
    TyIter(elem) =>
      check_decl_type_vars(
        elem, params, structs, enums, generic_structs, generic_enums, context,
      )
    _ => ()
  }
}

///|
fn check_constraints(
  constraints : Array[(String, String)],
  bindings : Map[String, Ty],
  name : String,
  ctx : CheckCtx,
) -> Unit raise FrontendError {
  for (param, trait_name) in constraints {
    if !ctx.traits.contains(trait_name) {
      raise FrontendError(
        "function '\{name}' has a constraint on type parameter '\{param}' requiring unknown trait '\{trait_name}'",
      )
    }
    let concrete = match bindings.get(param) {
      Some(ty) => ty
      None =>
        raise FrontendError(
          "cannot infer type parameter '\{param}' of function '\{name}': no argument determines it",
        )
    }
    if !type_has_trait_impl(ctx, concrete, trait_name) {
      raise FrontendError(
        "type '\{ty_name(concrete)}' does not implement trait '\{trait_name}' required by type parameter '\{param}' of function '\{name}'",
      )
    }
  }
}

///|
/// Instantiate a generic function and require its (instantiated)
/// parameters and return type to be concrete (no `TyVar` left).

///|
/// Bind type parameters that occur only in a generic function's
/// return type (never-returning `fn[T] panic() -> T` / `fn[T]
/// abort(msg) -> T`) from the `expected` result hint at the call
/// site. Without this, `require_all_bound` rejects every call: no
/// argument determines `T`, and the instantiation key the caller
/// records would otherwise be unbuildable. Only fires when the
/// unbound parameter appears in the return type and in no parameter
/// type; if the expected type does not mention it either, the
/// caller keeps the precise `cannot infer type parameter` error.
fn bind_ret_only_from_expected(
  sig : FuncSig,
  bindings : Map[String, Ty],
  expected : ResTy?,
) -> Unit raise FrontendError {
  match expected {
    Some(expected_ty) =>
      match expected_ty {
        ResNever | ResIter(_) => ()
        _ =>
          for type_param in sig.type_params {
            if !bindings.contains(type_param) &&
              !params_mention_var(sig.params, type_param) {
              match sig.ret {
                TyVar(ret_param) if ret_param == type_param =>
                  bindings.set(type_param, res_to_ty(expected_ty))
                _ => ()
              }
            }
          }
      }
    None => ()
  }
}

///|
fn params_mention_var(params : Array[Ty], name : String) -> Bool {
  for param in params {
    if ty_mentions_var(param, name) {
      return true
    }
  }
  false
}

///|
fn instantiate_concrete(
  sig : FuncSig,
  bindings : Map[String, Ty],
  name : String,
  ctx : CheckCtx,
) -> FuncSig raise FrontendError {
  let instantiated = instantiate(sig, bindings, name)
  // `instantiate` substitutes type parameters, but a generic
  // signature keeps `TyNamedArgs("Option", [T])`-style occurrences
  // unmaterialized (see `resolve_named_ty_with_generic`), so the
  // substituted `TyNamedArgs("Option", [Int])` must be resolved
  // into a concrete `TyEnum` before `ty_to_res` sees it.
  let resolved_params : Array[Ty] = []
  for param in instantiated.params {
    resolved_params.push(resolve_decl_ty(param, ctx))
  }
  let resolved_ret = resolve_decl_ty(instantiated.ret, ctx)
  let resolved_err_ty = match instantiated.err_ty {
    Some(ty) => Some(resolve_decl_ty(ty, ctx))
    None => None
  }
  for param in resolved_params {
    if ty_contains_var(param) {
      raise FrontendError(
        "function '\{name}' has an unconstrained type parameter in a parameter type",
      )
    }
  }
  if ty_contains_var(resolved_ret) {
    raise FrontendError(
      "function '\{name}' has an unconstrained type parameter in its return type",
    )
  }
  {
    type_params: [],
    constraints: [],
    params: resolved_params,
    param_names: sig.param_names,
    param_kinds: sig.param_kinds,
    ret: resolved_ret,
    err_ty: resolved_err_ty,
  }
}

///|
/// Whether `ty` is a scalar type `assert_eq` can compare in the
/// subset (the `Eq` scalars the lowering compares directly, plus
/// `String`): integer, float, Bool and String. Heap types, `Unit`
/// and `ResNever` are rejected.
fn is_assert_scalar(ty : ResTy) -> Bool {
  match ty {
    ResInt
    | ResInt64
    | ResUInt
    | ResUInt64
    | ResInt16
    | ResUInt16
    | ResByte
    | ResChar
    | ResFloat
    | ResDouble
    | ResBool
    | ResString => true
    _ => false
  }
}

///|
fn expect_strict(
  actual : ResTy,
  expected : Ty,
  context : String,
) -> Unit raise FrontendError {
  require_not_iter(actual, context)
  match actual {
    ResNever =>
      raise FrontendError(
        "\{context}: expected \{ty_name(expected)}, but the expression never returns (it always returns)",
      )
    _ => ()
  }
  if !res_eq(actual, ty_to_res(expected)) {
    raise FrontendError(
      "\{context}: expected \{ty_name(expected)}, found \{res_name(actual)}",
    )
  }
}

///|
fn expect_res(
  actual : ResTy,
  expected : ResTy,
  context : String,
) -> Unit raise FrontendError {
  require_not_iter(actual, context)
  match actual {
    ResNever =>
      raise FrontendError(
        "\{context}: expected \{res_name(expected)}, but the expression never returns (it always returns)",
      )
    _ => ()
  }
  if !res_eq(actual, expected) {
    raise FrontendError(
      "\{context}: expected \{res_name(expected)}, found \{res_name(actual)}",
    )
  }
}

///|
fn expect_bindable(
  actual : ResTy,
  context : String,
) -> Unit raise FrontendError {
  match actual {
    ResNever =>
      raise FrontendError(
        "\{context}: cannot bind or discard an expression that never returns",
      )
    _ => ()
  }
  // Iterators are single-pass expression values: binding (or
  // discarding) one would allow it to be consumed twice, silently
  // exhausting the second use. Consume it in place instead.
  require_not_iter(actual, context)
}

///|
fn expect_loose(
  actual : ResTy,
  expected : Ty,
  context : String,
) -> Unit raise FrontendError {
  match actual {
    ResNever => ()
    _ => {
      require_not_iter(actual, context)
      if !res_eq(actual, ty_to_res(expected)) {
        raise FrontendError(
          "\{context}: expected \{ty_name(expected)}, found \{res_name(actual)}",
        )
      }
    }
  }
}

///|
fn loose_unify(
  a : ResTy,
  b : ResTy,
  context : String,
) -> ResTy raise FrontendError {
  match a {
    ResNever => {
      require_not_iter(b, context)
      b
    }
    _ =>
      match b {
        ResNever => {
          require_not_iter(a, context)
          a
        }
        _ =>
          if res_eq(a, b) {
            // An Iter branch is an unconsumed iterator: it would have
            // to escape through the branch merge, which is forbidden.
            require_not_iter(a, context)
            a
          } else {
            raise FrontendError(
              "\{context}: branches have incompatible types \{res_name(a)} and \{res_name(b)}",
            )
          }
      }
  }
}

///|
fn mk(kind : TeKind, ty : ResTy) -> TypedExpr {
  { kind, ty, }
}

///|
/// Reject an `Iter` value where it would escape the expression that
/// produced it. Core `Iter[T]` is a mutable, single-pass type: once
/// consumed it is exhausted, so a bound iterator could be used twice
/// (silently yielding the second use empty). The subset forbids
/// binding, discarding, passing and returning iterators, which makes
/// single consumption structural: every iterator is consumed exactly
/// once by the `.collect()`/`.to_array()`/`.count()`/`.length()`
/// chain that terminates it.
fn is_res_iter_root(ty : ResTy) -> Bool {
  match ty {
    ResIter(_) => true
    _ => false
  }
}

///|
fn require_not_iter(ty : ResTy, context : String) -> Unit raise FrontendError {
  match ty {
    ResIter(_) =>
      raise FrontendError(
        "\{context}: Iter values are single-pass and cannot be bound, passed or returned in the subset; consume the iterator with '.collect()' or '.count()' instead",
      )
    _ => ()
  }
}

///|
/// Whether `ty` is a heap-object type managed by the reference-counting
/// runtime (`String` / `Array[...]` / struct / enum / function value).
/// Closure environments are headed kind-3 objects (see
/// `mb_closure_make_raw`), so `ResFn` values are incref/decref'd and
/// dropped through `mb_drop_closure_env` like any other counted type.
fn is_counted_ty(ty : ResTy) -> Bool {
  match ty {
    ResString
    | ResBytes
    | ResArray(_)
    | ResFixedArray(_)
    | ResArrayView(_)
    | ResMutArrayView(_)
    | ResBytesView
    | ResStringView
    | ResV128
    | ResReadOnlyArray(_)
    | ResUninitializedArray(_)
    | ResStruct(_)
    | ResEnum(_)
    | ResTuple(_)
    | ResMap(_, _)
    | ResSet(_)
    | ResFn(_, _) => true
    _ => false
  }
}

///|
fn require_int(actual : ResTy, op : String) -> Unit raise FrontendError {
  expect_strict(actual, TyInt, "operand of '\{op}'")
}

///|
/// Whether `ty` is any integer type of the subset (`Int`, `Int64`,
/// `UInt`, `UInt64`, `Int16`, `UInt16`). `Char` is a code point
/// container, not an arithmetic integer: it supports comparisons
/// but not `+`/`-`/`*`/`/`/`%`/shifts/bitwise ops.
/// Whether `ty` is one of the container families whose `==` the
/// subset lowers element-wise (headed arrays and their views).
fn is_container_ty(ty : ResTy) -> Bool {
  match ty {
    ResArray(_)
    | ResFixedArray(_)
    | ResArrayView(_)
    | ResMutArrayView(_)
    | ResReadOnlyArray(_) => true
    _ => false
  }
}

///|
/// Whether a container element type can be compared directly by
/// `==` in the subset's scalar lowering (integers, floats, Bool,
/// Char). Reference-typed elements would need per-element `Eq`
/// dispatch, which the subset does not model.
fn is_container_eq_elem(ty : ResTy) -> Bool {
  match ty {
    ResInt
    | ResInt64
    | ResUInt
    | ResUInt64
    | ResInt16
    | ResUInt16
    | ResByte
    | ResChar
    | ResFloat
    | ResDouble
    | ResBool => true
    _ => false
  }
}

///|
fn is_integer_ty(ty : ResTy) -> Bool {
  match ty {
    ResInt | ResInt64 | ResUInt | ResUInt64 | ResInt16 | ResUInt16 | ResByte =>
      true
    _ => false
  }
}

///|
/// Bit width of an integer type, or `0` for non-integer types.
fn int_width(ty : ResTy) -> Int32 {
  match ty {
    ResInt | ResUInt => 32
    ResInt64 | ResUInt64 => 64
    ResInt16 | ResUInt16 => 16
    ResByte => 8
    _ => 0
  }
}

///|
/// Require both operands of a binary operator to be the *same*
/// integer type (core performs no implicit numeric conversions).
/// A non-integer left operand keeps the historical `expect_strict`
/// phrasing ("operand of '<op>': expected Int, found ...") so
/// existing error-message tests keep their substrings.
fn require_same_integer(
  l : ResTy,
  r : ResTy,
  op : String,
) -> Unit raise FrontendError {
  if !is_integer_ty(l) {
    expect_strict(l, TyInt, "operand of '\{op}'")
  }
  if !is_integer_ty(r) {
    expect_strict(r, TyInt, "operand of '\{op}'")
  }
  if !res_eq(l, r) {
    raise FrontendError(
      "operator '\{op}' requires both operands to have the same integer type, found \{res_name(l)} and \{res_name(r)}",
    )
  }
}

///|
/// Whether `ty` is a floating-point type of the subset (`Float`,
/// `Double`).
fn is_float_ty(ty : ResTy) -> Bool {
  match ty {
    ResFloat | ResDouble => true
    _ => false
  }
}

///|
/// Require both operands of a binary operator to be the *same*
/// floating-point type (core performs no implicit numeric conversions).
fn require_same_float(
  l : ResTy,
  r : ResTy,
  op : String,
) -> Unit raise FrontendError {
  if !is_float_ty(l) || !is_float_ty(r) || !res_eq(l, r) {
    raise FrontendError(
      "operator '\{op}' requires both operands to have the same floating-point type, found \{res_name(l)} and \{res_name(r)}",
    )
  }
}

///|
/// Require the shift amount of a `<<`/`>>` to be `Int` (core
/// specifies the shift amount as `Int32` for all integer types).
fn require_shift_amount(ty : ResTy, op : String) -> Unit raise FrontendError {
  expect_strict(ty, TyInt, "shift amount of '\{op}'")
}

///|
/// Truncate a plain `Int` literal value to the 16-bit type of
/// `expected`, mirroring core's `Int16::from_int` / `UInt16` from-Int
/// conversions. Returns `None` when `expected` is not a 16-bit type.
fn trunc16_literal(value : Int32, expected : ResTy?) -> Int32? {
  match expected {
    Some(ResInt16) => Some(Int16::from_int(value).to_int())
    Some(ResUInt16) => Some(value.to_uint16().to_int())
    _ => None
  }
}

///|
/// Truncate a plain `Int` literal value to `Byte` (low 8 bits),
/// mirroring core's `Int32::to_byte`. Returns `None` when `expected`
/// is not `Byte`.
fn trunc8_literal(value : Int32, expected : ResTy?) -> Int32? {
  match expected {
    Some(ResByte) => Some(value & 0xFF)
    _ => None
  }
}

///|
/// Narrow a plain integer literal whose value does not fit in
/// `Int32` (`SIntWideLit` / `SIntOverflowLit`) to the typed literal
/// the `expected` context denotes. Only the contexts core accepts
/// for a bare literal are handled: `Int64` and `UInt64` take the
/// value directly (the `2^63` overflow sentinel is `Int64`
/// minimum / `2^63` respectively), `UInt` takes the low 32 bits
/// (core `UInt32` conversion of an integer literal), and
/// `Byte`/`Int16`/`UInt16` truncate to their width. Every other
/// context rejects the literal as out of `Int` range.
fn narrow_wide_literal(
  expr : SubExpr,
  expected : ResTy?,
) -> TypedExpr raise FrontendError {
  match (expr, expected) {
    (SIntWideLit(value), Some(ResInt64)) => mk(TEInt64Lit(value), ResInt64)
    (SIntWideLit(value), Some(ResUInt64)) => {
      if value < 0L {
        raise FrontendError(
          "integer literal '\{value}' is outside the UInt64 range",
        )
      }
      mk(TEUInt64Lit(value.to_uint64()), ResUInt64)
    }
    (SIntWideLit(value), Some(ResUInt)) =>
      mk(TEUIntLit(value.to_uint()), ResUInt)
    (SIntWideLit(value), Some(ResByte)) =>
      mk(TEByteLit((value & 255L).to_int()), ResByte)
    (SIntWideLit(value), Some(ResInt16)) =>
      mk(TEIntLit(Int16::from_int64(value).to_int()), ResInt16)
    (SIntWideLit(value), Some(ResUInt16)) =>
      mk(TEIntLit(value.to_uint16().to_int()), ResUInt16)
    (SIntOverflowLit, Some(ResInt64)) =>
      mk(TEInt64Lit(Int64(0) - 9223372036854775807L - 1L), ResInt64)
    (SIntOverflowLit, Some(ResUInt64)) =>
      mk(TEUInt64Lit(9223372036854775808UL), ResUInt64)
    (SIntUInt64Lit(value), Some(ResUInt64)) => mk(TEUInt64Lit(value), ResUInt64)
    _ =>
      raise FrontendError(
        "integer literal is outside the Int range; annotate it as Int64 or UInt64",
      )
  }
}

///|
/// Whether `expr` is a bare integer literal (including the
/// `Int64`/`UInt`/`UInt64` suffixed forms and the wide/overflow
/// plain forms) that a float comparison may coerce to the other
/// operand's float type.
fn is_integer_literal(expr : SubExpr) -> Bool {
  match expr {
    SIntLit(_)
    | SIntWideLit(_)
    | SIntOverflowLit
    | SIntUInt64Lit(_)
    | SInt64Lit(_)
    | SUIntLit(_)
    | SUInt64Lit(_) => true
    _ => false
  }
}

///|
/// The `Double` value of an integer literal expression. The
/// `2^63` overflow sentinel is the parser-folded `-9223372036854775808`
/// (negative), converted through `Int64` minimum.
fn int_literal_to_double(expr : SubExpr) -> Double raise FrontendError {
  match expr {
    SIntLit(value) => value.to_double()
    SIntWideLit(value) => value.to_double()
    SIntOverflowLit => (Int64(0) - 9223372036854775807L - 1L).to_double()
    SIntUInt64Lit(value) => value.to_double()
    SInt64Lit(value) => value.to_double()
    SUIntLit(value) => value.to_double()
    SUInt64Lit(value) => value.to_double()
    _ => raise FrontendError("not an integer literal")
  }
}

///|
/// Whether `elem` is an ordered scalar type whose elements the subset
/// can compare for `sort`: the integer widths, `Byte`, `Char`,
/// `Float` and `Double`. These are exactly the core `Compare`
/// implementations the frontend can order without a user comparator
/// (`Float` has no `Compare` in core — see the `sort` check — but
/// its `f32` container orders the same way as `Double`).
fn is_sortable_elem(elem : ResTy) -> Bool {
  match elem {
    ResInt
    | ResInt64
    | ResUInt
    | ResUInt64
    | ResInt16
    | ResUInt16
    | ResByte
    | ResChar
    | ResFloat
    | ResDouble => true
    _ => false
  }
}

///|
/// Element type of the `let mut` array binding `name`, for the
/// in-place `push`/`append` methods. `mut_env` only tracks bindings
/// whose alloca slot exists, so a missing entry means the receiver
/// is not a `let mut` array variable.

///|
/// `HashMap` shape of the `let mut` binding `name`, for the
/// in-place `set`/`remove` methods: returns `(key_ty, value_ty)`.
fn mut_map_ty(
  name : String,
  mut_env : Map[String, Ty],
  verb : String,
) -> (ResTy, ResTy) raise FrontendError {
  match mut_env.get(name) {
    Some(ty) =>
      match ty {
        TyMap(key, value) => (ty_to_res(key), ty_to_res(value))
        _ =>
          raise FrontendError(
            "'.\{verb}()' receiver '\{name}' must be a HashMap in the subset, found \{ty_name(ty)}",
          )
      }
    None =>
      raise FrontendError(
        "'.\{verb}()' receiver '\{name}' must be a 'let mut' variable in the subset",
      )
  }
}

///|
/// `HashSet` element type of the `let mut` binding `name`, for the
/// in-place `insert`/`remove` methods.
fn mut_set_ty(
  name : String,
  mut_env : Map[String, Ty],
  verb : String,
) -> ResTy raise FrontendError {
  match mut_env.get(name) {
    Some(ty) =>
      match ty {
        TySet(elem) => ty_to_res(elem)
        _ =>
          raise FrontendError(
            "'.\{verb}()' receiver '\{name}' must be a HashSet in the subset, found \{ty_name(ty)}",
          )
      }
    None =>
      raise FrontendError(
        "'.\{verb}()' receiver '\{name}' must be a 'let mut' variable in the subset",
      )
  }
}

///|
fn mut_array_elem_ty(
  name : String,
  mut_env : Map[String, Ty],
  verb : String,
) -> ResTy raise FrontendError {
  match mut_env.get(name) {
    Some(ty) =>
      match ty {
        TyArray(elem) => ty_to_res(elem)
        _ =>
          raise FrontendError(
            "'.\{verb}()' receiver '\{name}' must be an Array in the subset, found \{ty_name(ty)}",
          )
      }
    None =>
      raise FrontendError(
        "'.\{verb}()' receiver '\{name}' must be a 'let mut' variable in the subset",
      )
  }
}

///|
/// Element type of the `let mut` array binding `name`, for the
/// in-place `sort`/`sort_by`/`sort_by_key` methods: `Array` and
/// `FixedArray` receivers are both accepted (their heap layout is
/// identical, so the lowering is shared). The other `mut_array_elem_ty`
/// callers stay `Array`-only.
fn mut_sort_elem_ty(
  name : String,
  mut_env : Map[String, Ty],
  verb : String,
) -> ResTy raise FrontendError {
  match mut_env.get(name) {
    Some(ty) =>
      match ty {
        TyArray(elem) | TyFixedArray(elem) => ty_to_res(elem)
        _ =>
          raise FrontendError(
            "'.\{verb}()' receiver '\{name}' must be an Array or FixedArray in the subset, found \{ty_name(ty)}",
          )
      }
    None =>
      raise FrontendError(
        "'.\{verb}()' receiver '\{name}' must be a 'let mut' variable in the subset",
      )
  }
}

///|
fn require_bool(actual : ResTy, op : String) -> Unit raise FrontendError {
  expect_strict(actual, TyBool, "operand of '\{op}'")
}

///|
/// Whether a `let mut` variable is currently mutable (present in
/// `mut_env`) and therefore capturable by a closure by reference.
fn is_mutable_var(name : String, mut_env : Map[String, Ty]) -> Bool {
  mut_env.contains(name)
}

///|
/// A jump target currently being checked, innermost last: either a
/// loop (carrying its label, None for unlabelled loops) or a plain
/// labelled block `label~: { ... }`. `break`/`continue` resolve
/// against this stack so labelled jumps can skip nested loops and
/// blocks. A `continue` may only target a loop — targeting a plain
/// block is rejected, mirroring core (error 4112), as is an
/// unlabelled jump inside a labelled block (core error 4111).
priv struct JumpCtx {
  label : String?
  is_loop : Bool
  /// Binder names of a loop whose `continue` carries values
  /// (`for x = expr { ... continue v }`, `for x in xs; init { ...
  /// continue v }`); empty for loops without binders. Only loops
  /// record binders; plain labelled blocks keep the empty list.
  binders : Array[String]
}

///|
/// The target of a `continue` (the innermost loop, or the loop
/// with `name` for a labelled one), or None when there is none or
/// the nearest matching target is a plain labelled block. The
/// caller resolves the error first via `resolve_loop_target`.
fn find_continue_ctx(loops : Array[JumpCtx], label : String?) -> JumpCtx? {
  match label {
    None => innermost_jump_ctx(loops)
    Some(name) => {
      let mut found : JumpCtx? = None
      for target in loops {
        match target.label {
          Some(l) if l == name => found = Some(target)
          _ => ()
        }
      }
      found
    }
  }
}

///|
/// The innermost jump target, if any.
fn innermost_jump_ctx(loops : Array[JumpCtx]) -> JumpCtx? {
  if loops.length() == 0 {
    None
  } else {
    Some(loops[loops.length() - 1])
  }
}

///|
/// Whether `loops` contains a target (innermost-first) with `name`.
fn has_jump_target(loops : Array[JumpCtx], name : String) -> Bool {
  let mut found = false
  for target in loops {
    match target.label {
      Some(l) => if l == name { found = true }
      None => ()
    }
  }
  found
}

///|
/// Collect the types of every `break` targeting the innermost loop
/// (unlabelled) or the labelled target `label` inside `expr` (a
/// `TypedExpr` tree), descending through nested constructs but not
/// through shadowing labelled blocks or loops (a same-named inner
/// target captures its own breaks) and not through closures or
/// handler clauses (function boundaries). Used to unify a target's
/// break values with its fall-through value *before* the body is
/// checked, so each break value can be checked against the unified
/// type. Breaks whose value is `ResNever` (e.g. `break return ...`)
/// are skipped: they never produce a value.
fn collect_break_types(
  expr : TypedExpr,
  target : String?,
  out : Array[ResTy],
) -> Unit {
  fn sub(expr : TypedExpr) -> Unit {
    collect_break_types(expr, target, out)
  }
  fn subs(exprs : Array[TypedExpr]) -> Unit {
    for e in exprs {
      collect_break_types(e, target, out)
    }
  }
  fn opt(expr_opt : TypedExpr?) -> Unit {
    match expr_opt {
      Some(e) => collect_break_types(e, target, out)
      None => ()
    }
  }
  match expr.kind {
    TEBreak(value_opt, label) =>
      if label == target {
        match value_opt {
          Some(value) => if !res_eq(value.ty, ResNever) { out.push(value.ty) }
          None => out.push(ResUnit)
        }
      }
    TEContinue(values, _) =>
      for value in values {
        sub(value)
      }
    TEClosure(_, _, _, _) => ()
    TEHandle(body, _, _) => sub(body)
    TETry(body, cases) => {
      sub(body)
      for case_ in cases {
        opt(case_.guard_)
        sub(case_.body)
      }
    }
    TERaise(value) => sub(value)
    TELabelledBlock(inner_label, body) =>
      if Some(inner_label) != target {
        sub(body)
      }
    TEWhile(cond, body, else_opt, label) =>
      if label != target {
        sub(cond)
        sub(body)
        opt(else_opt)
      }
    TEFor(binders, cond_opt, steps, body, else_opt, label, _) =>
      if label != target {
        for (_, init) in binders {
          sub(init)
        }
        opt(cond_opt)
        for (_, step) in steps {
          sub(step)
        }
        sub(body)
        opt(else_opt)
      }
    TEForEach(_, lo, hi, body, else_opt, label, _, _) =>
      if label != target {
        sub(lo)
        sub(hi)
        sub(body)
        opt(else_opt)
      }
    TEForEachArray(
      _,
      iterable,
      init_pairs,
      continue_pairs,
      body,
      else_opt,
      label,
    ) =>
      if label != target {
        sub(iterable)
        for (_, init) in init_pairs {
          sub(init)
        }
        for (_, cont) in continue_pairs {
          sub(cont)
        }
        sub(body)
        opt(else_opt)
      }
    TECall(_, args) => subs(args)
    TEBin(_, lhs, rhs) => {
      sub(lhs)
      sub(rhs)
    }
    TEUn(_, operand) => sub(operand)
    TELet(_, rhs, body) => {
      sub(rhs)
      sub(body)
    }
    TELetDiscard(rhs, body) => {
      sub(rhs)
      sub(body)
    }
    TELetMut(_, rhs, body) => {
      sub(rhs)
      sub(body)
    }
    TELetPattern(_, rhs, body) => {
      sub(rhs)
      sub(body)
    }
    TEIf(cond, then_expr, else_opt) => {
      sub(cond)
      sub(then_expr)
      opt(else_opt)
    }
    TEMatch(scrutinee, cases) => {
      sub(scrutinee)
      for case_ in cases {
        opt(case_.guard_)
        sub(case_.body)
      }
    }
    TEReturn(value_opt) => opt(value_opt)
    TESeq(exprs, last_expr) => {
      subs(exprs)
      sub(last_expr)
    }
    TEAssign(_, rhs, _) => sub(rhs)
    TEArrayLit(elements) => subs(elements)
    TETupleLit(elements) => subs(elements)
    TEStructLit(_, fields) =>
      for (_, field_expr) in fields {
        sub(field_expr)
      }
    TEEnumConstr(_, _, arguments) => subs(arguments)
    TEImplCall(_, receiver, arguments) => {
      sub(receiver)
      subs(arguments)
    }
    TEIndexGet(array, index) => {
      sub(array)
      sub(index)
    }
    TEIndexSet(array, index, value, _) => {
      sub(array)
      sub(index)
      sub(value)
    }
    TEField(receiver, _, _) => sub(receiver)
    TEFieldSet(receiver, _, value, _) => {
      sub(receiver)
      sub(value)
    }
    TETupleField(receiver, _) => sub(receiver)
    TELength(target_expr) => sub(target_expr)
    TEPush(_, value) => sub(value)
    TEAppend(_, other) => sub(other)
    TEMap(target_expr, fun) => {
      sub(target_expr)
      sub(fun)
    }
    TEFilter(target_expr, fun) => {
      sub(target_expr)
      sub(fun)
    }
    TETostring(target_expr) => sub(target_expr)
    TETostringRadix(target_expr, radix_expr) => {
      sub(target_expr)
      sub(radix_expr)
    }
    TEPrint(target_expr, _) => sub(target_expr)
    TEAssertEq(lhs, rhs) => {
      sub(lhs)
      sub(rhs)
    }
    TEAssertTrue(target_expr) => sub(target_expr)
    TEAssertFalse(target_expr) => sub(target_expr)
    TEParseInt(target_expr) => sub(target_expr)
    TEParseInt64(target_expr) => sub(target_expr)
    TEParseUInt(target_expr) => sub(target_expr)
    TEParseUInt64(target_expr) => sub(target_expr)
    TEParseDouble(target_expr) => sub(target_expr)
    TEGetenv(target_expr) => sub(target_expr)
    TESetenv(key_expr, value_expr) => {
      sub(key_expr)
      sub(value_expr)
    }
    TEUnsetenv(target_expr) => sub(target_expr)
    TEFileRead(target_expr) => sub(target_expr)
    TEFileWrite(path_expr, data_expr) => {
      sub(path_expr)
      sub(data_expr)
    }
    TEFileExists(target_expr) => sub(target_expr)
    TEGet(target_expr, index) => {
      sub(target_expr)
      sub(index)
    }
    TESet(_, _, target_expr, value) => {
      sub(target_expr)
      sub(value)
    }
    TEContains(target_expr, value) => {
      sub(target_expr)
      sub(value)
    }
    TESlice(target_expr, start, end_opt) => {
      sub(target_expr)
      sub(start)
      opt(end_opt)
    }
    TERev(target_expr) => sub(target_expr)
    TERevInPlace(_, _) => ()
    TESort(_, _) => ()
    TERevInPlaceView(receiver, _) => sub(receiver)
    TESortView(receiver, _) => sub(receiver)
    TESortBy(_, _, cmp) => sub(cmp)
    TESortByView(receiver, _, cmp) => {
      sub(receiver)
      sub(cmp)
    }
    TESortByKey(_, _, _, map) => sub(map)
    TESortByKeyView(receiver, _, _, map) => {
      sub(receiver)
      sub(map)
    }
    TECopy(target_expr) => sub(target_expr)
    TEContainsAll(target_expr, other) => {
      sub(target_expr)
      sub(other)
    }
    TEFixedArrayMake(len, init, _) => {
      sub(len)
      sub(init)
    }
    TEUninitMake(len, _) => sub(len)
    TEFixedArrayMakei(len, fun, _) => {
      sub(len)
      sub(fun)
    }
    TEArrayMakei(len, fun, _) => {
      sub(len)
      sub(fun)
    }
    TEFixedArrayFromArray(target_expr, _) => sub(target_expr)
    TEArrayFromFixedArray(target_expr, _) => sub(target_expr)
    TEIsEmpty(target_expr) => sub(target_expr)
    TEConcat(target_expr, other) => {
      sub(target_expr)
      sub(other)
    }
    TEArrayView(target_expr, start, end_opt) => {
      sub(target_expr)
      opt(start)
      opt(end_opt)
    }
    TEMutArrayView(target_expr, start, end_opt) => {
      sub(target_expr)
      opt(start)
      opt(end_opt)
    }
    TEExactView(target_expr, start, end_opt) => {
      sub(target_expr)
      opt(start)
      opt(end_opt)
    }
    TEByteConv(target_expr) => sub(target_expr)
    TELNot(target_expr) => sub(target_expr)
    TECharFromInt(target_expr) => sub(target_expr)
    TECharToInt(target_expr) => sub(target_expr)
    TEBoolToInt(target_expr) => sub(target_expr)
    TECharToUInt(target_expr) => sub(target_expr)
    TEBytesMake(len, init) => {
      sub(len)
      sub(init)
    }
    TEBytesFromArray(target_expr) => sub(target_expr)
    TEStringToBytes(target_expr) => sub(target_expr)
    TEBytesToArray(target_expr) => sub(target_expr)
    TEBytesAdd(lhs, rhs) => {
      sub(lhs)
      sub(rhs)
    }
    TEBytesMakei(len, fun) => {
      sub(len)
      sub(fun)
    }
    TEBytesGetView(target, start_opt, end_opt) => {
      sub(target)
      opt(start_opt)
      opt(end_opt)
    }
    TEArrayViewGetView(target, start_opt, end_opt) => {
      sub(target)
      opt(start_opt)
      opt(end_opt)
    }
    TEArrayGetView(target, start_opt, end_opt) => {
      sub(target)
      opt(start_opt)
      opt(end_opt)
    }
    TEClampedView(target, start_opt, end_opt) => {
      sub(target)
      opt(start_opt)
      opt(end_opt)
    }
    TEArrayClampedView(target, start_opt, end_opt) => {
      sub(target)
      opt(start_opt)
      opt(end_opt)
    }
    TEMutClampedView(target, start_opt, end_opt) => {
      sub(target)
      opt(start_opt)
      opt(end_opt)
    }
    TEStartOffset(target) => sub(target)
    TEUnsafeGet(target, index) => {
      sub(target)
      sub(index)
    }
    TEUnsafeSet(target, index, value) => {
      sub(target)
      sub(index)
      sub(value)
    }
    TEUnsafeView(target, start, end) => {
      sub(target)
      sub(start)
      sub(end)
    }
    TEUnsafeMutView(target, start, end) => {
      sub(target)
      sub(start)
      sub(end)
    }
    TEBytesRangeEqual(target, start, other, other_start, len) => {
      sub(target)
      sub(start)
      sub(other)
      sub(other_start)
      sub(len)
    }
    TEStringToView(target_expr) => sub(target_expr)
    TEBytesViewEq(lhs, rhs) => {
      sub(lhs)
      sub(rhs)
    }
    TEContainerEq(lhs, rhs) => {
      sub(lhs)
      sub(rhs)
    }
    TEBytesExactView(target, start_opt, end_opt) => {
      sub(target)
      opt(start_opt)
      opt(end_opt)
    }
    TEBytesArrayClampedView(target, start_opt, end_opt) => {
      sub(target)
      opt(start_opt)
      opt(end_opt)
    }
    TEBytesClampedView(target, start_opt, end_opt) => {
      sub(target)
      opt(start_opt)
      opt(end_opt)
    }
    TEBytesUnsafeView(target, start, end) => {
      sub(target)
      sub(start)
      sub(end)
    }
    TEBytesReadInt(target, index, _) => {
      sub(target)
      sub(index)
    }
    TEV128(_, args) =>
      for arg in args {
        sub(arg)
      }
    TEPrim(_, args) =>
      for arg in args {
        sub(arg)
      }
    TEBytesWriteInt(target, index, value, _) => {
      sub(target)
      sub(index)
      sub(value)
    }
    TEBlitFromArray(target, source, dst_offset_opt) => {
      sub(target)
      sub(source)
      match dst_offset_opt {
        Some(dst_offset) => sub(dst_offset)
        None => ()
      }
    }
    TEFixedArrayFill(target, start, value, len) => {
      sub(target)
      sub(start)
      sub(value)
      sub(len)
    }
    TEIsSorted(target_expr, _) => sub(target_expr)
    TEFixedArrayCopy(dst, dst_offset, src, src_offset, len) => {
      sub(dst)
      sub(dst_offset)
      sub(src)
      sub(src_offset)
      sub(len)
    }
    TEUninitMakeWithBlit(src, allocate_len, src_offset, dst_offset, blit_len) => {
      sub(src)
      sub(allocate_len)
      sub(src_offset)
      sub(dst_offset)
      sub(blit_len)
    }
    TEUninitMakeAndBlit(src, allocate_len, len, src_offset, dst_offset) => {
      sub(src)
      sub(allocate_len)
      sub(len)
      sub(src_offset)
      sub(dst_offset)
    }
    TEUninitMakeWithInitBlit(
      src,
      allocate_len,
      init,
      src_offset,
      dst_offset,
      blit_len,
    ) => {
      sub(src)
      sub(allocate_len)
      sub(init)
      sub(src_offset)
      sub(dst_offset)
      sub(blit_len)
    }
    TEToOwned(target) => sub(target)
    TEBytesSubbytes(target, start, end_opt) => {
      sub(target)
      sub(start)
      opt(end_opt)
    }
    TEStringContains(target_expr, sub_expr) => {
      sub(target_expr)
      sub(sub_expr)
    }
    TESubstring(target_expr, start, end_opt) => {
      sub(target_expr)
      sub(start)
      opt(end_opt)
    }
    TEStringRangeEqual(target_expr, start, other, other_start, len) => {
      sub(target_expr)
      sub(start)
      sub(other)
      sub(other_start)
      sub(len)
    }
    TEStringGetView(target, start_opt, end_opt) => {
      sub(target)
      opt(start_opt)
      opt(end_opt)
    }
    TEStringViewGetView(target, start_opt, end_opt) => {
      sub(target)
      opt(start_opt)
      opt(end_opt)
    }
    TEStringCodeUnits(target_expr) => sub(target_expr)
    TEStringViewIter(target_expr) => sub(target_expr)
    TEStringFind(target_expr, sub_expr) => {
      sub(target_expr)
      sub(sub_expr)
    }
    TEStringSplit(target_expr, sep) => {
      sub(target_expr)
      sub(sep)
    }
    TEStringTrim(target_expr, chars_opt) => {
      sub(target_expr)
      opt(chars_opt)
    }
    TEStringCase(target_expr, _) => sub(target_expr)
    TEHashMapNew(elements, _) => subs(elements)
    TEHashSetNew(elements, _) => subs(elements)
    TEHashMapSet(_, _, _, key, value) => {
      sub(key)
      sub(value)
    }
    TEHashMapGet(target_expr, key) => {
      sub(target_expr)
      sub(key)
    }
    TEHashMapRemove(_, _, _, key) => sub(key)
    TEHashMapContains(target_expr, key) => {
      sub(target_expr)
      sub(key)
    }
    TEHashSetInsert(_, _, value) => sub(value)
    TEHashSetRemove(_, _, value) => sub(value)
    TEHashSetContains(target_expr, value) => {
      sub(target_expr)
      sub(value)
    }
    TEHashSetToArray(target_expr) => sub(target_expr)
    TEHashSetAlgebra(_, target_expr, other_expr) => {
      sub(target_expr)
      sub(other_expr)
    }
    TEHashSetPredicate(_, target_expr, other_expr) => {
      sub(target_expr)
      sub(other_expr)
    }
    TEHashMapMerge(target_expr, other_expr) => {
      sub(target_expr)
      sub(other_expr)
    }
    TEHashMapRetain(_, _, _, fun) => sub(fun)
    TEHashSetRetain(_, _, fun) => sub(fun)
    TEContainerClear(_, _) => ()
    TEContainerIsEmpty(target_expr) => sub(target_expr)
    TEHashMapGetOrDefault(target_expr, key, default) => {
      sub(target_expr)
      sub(key)
      sub(default)
    }
    TEHashMapUpdate(_, _, _, key, fun) => {
      sub(key)
      sub(fun)
    }
    TEHashMapRemoveAndGet(_, _, _, key) => sub(key)
    TEHashMapGetOrInit(_, _, _, key, fun) => {
      sub(key)
      sub(fun)
    }
    TEHashMapUpdateOrDefault(_, _, _, key, default, fun) => {
      sub(key)
      sub(default)
      sub(fun)
    }
    TEHashMapEach(_, _, _, fun) => sub(fun)
    TEHashMapFilter(target_expr, _, _, fun) => {
      sub(target_expr)
      sub(fun)
    }
    TEHashMapToArray(target_expr, _, _) => sub(target_expr)
    TEHashMapFromIter(target_expr, _, _) => sub(target_expr)
    TEHashMapCopy(target_expr) => sub(target_expr)
    TEHashSetCopy(target_expr) => sub(target_expr)
    TEHashMapIter(_) => ()
    TEHashMapKeys(target_expr) => sub(target_expr)
    TEHashMapValues(target_expr) => sub(target_expr)
    TEHashSetIter(_) => ()
    TEIter(target_expr) => sub(target_expr)
    TEIterConstr(hint, next, _) => {
      match hint {
        Some(h) => sub(h)
        None => ()
      }
      sub(next)
    }
    TEAscribe(inner) => sub(inner)
    TEIterRev(target_expr) => sub(target_expr)
    TEIter2(target_expr) => sub(target_expr)
    TERange(lo, hi, _, _, _) => {
      sub(lo)
      sub(hi)
    }
    TEIterMap(target_expr, fun) => {
      sub(target_expr)
      sub(fun)
    }
    TEIterFilter(target_expr, fun) => {
      sub(target_expr)
      sub(fun)
    }
    TEIterTake(target_expr, count) => {
      sub(target_expr)
      sub(count)
    }
    TEIterDrop(target_expr, count) => {
      sub(target_expr)
      sub(count)
    }
    TEIterZip(target_expr, other) => {
      sub(target_expr)
      sub(other)
    }
    TEIterConcat(target_expr, other) => {
      sub(target_expr)
      sub(other)
    }
    TEIterFindFirst(target_expr, fun) => {
      sub(target_expr)
      sub(fun)
    }
    TEIterAny(target_expr, fun) => {
      sub(target_expr)
      sub(fun)
    }
    TEIterAll(target_expr, fun) => {
      sub(target_expr)
      sub(fun)
    }
    TEIterFold(target_expr, init, fun) => {
      sub(target_expr)
      sub(init)
      sub(fun)
    }
    TEIterTakeWhile(target_expr, fun) => {
      sub(target_expr)
      sub(fun)
    }
    TEIterDropWhile(target_expr, fun) => {
      sub(target_expr)
      sub(fun)
    }
    TEIterFilterMap(target_expr, fun) => {
      sub(target_expr)
      sub(fun)
    }
    TEIterFlatMap(target_expr, fun) => {
      sub(target_expr)
      sub(fun)
    }
    TEIterMapWhile(target_expr, fun) => {
      sub(target_expr)
      sub(fun)
    }
    TEIterCollect(target_expr) => sub(target_expr)
    TEIterCount(target_expr) => sub(target_expr)
    TEIterNext(target_expr) => sub(target_expr)
    TEIterEach(target_expr, fun) => {
      sub(target_expr)
      sub(fun)
    }
    TECallExpr(callee, args) => {
      sub(callee)
      subs(args)
    }
    TEEffectCall(_, _, args, _) => subs(args)
    TEResume(value_opt) => opt(value_opt)
    TEIntLit(_)
    | TEInt64Lit(_)
    | TEUIntLit(_)
    | TEUInt64Lit(_)
    | TEFloatLit(_)
    | TEDoubleLit(_)
    | TEBoolLit(_)
    | TEUnitLit
    | TEVar(_)
    | TEStringLit(_)
    | TEByteLit(_)
    | TECharLit(_)
    | TEBytesLit(_) => ()
  }
}

///|
/// Resolve a `break`/`continue` against the enclosing jump-target
/// stack. Unlabelled jumps target the innermost *loop*; an
/// unlabelled jump whose innermost target is a plain labelled block
/// is rejected (core 4111), as is an unlabelled jump with no
/// enclosing loop. A labelled jump must match an enclosing target
/// (searched innermost-first, so inner shadowing wins); `continue`
/// may only match a loop — a label matching only a plain block is
/// rejected (core 4112).
fn resolve_loop_target(
  label : String?,
  loops : Array[JumpCtx],
  keyword : String,
) -> Unit raise FrontendError {
  match label {
    None =>
      match innermost_jump_ctx(loops) {
        None =>
          raise FrontendError(
            "'\{keyword}' outside a loop is not supported in the subset",
          )
        Some(target) =>
          if !target.is_loop {
            match target.label {
              Some(block_label) =>
                raise FrontendError(
                  "'\{keyword}' inside labelled block '\{block_label}~' must specify a label",
                )
              None =>
                raise FrontendError(
                  "'\{keyword}' inside a labelled block must specify a label",
                )
            }
          }
      }
    Some(name) =>
      match keyword {
        "continue" => {
          let mut found_loop = false
          let mut found_block = false
          for target in loops {
            match target.label {
              Some(l) =>
                if l == name {
                  if target.is_loop {
                    found_loop = true
                  } else {
                    found_block = true
                  }
                }
              None => ()
            }
          }
          if found_loop {
            ()
          } else if found_block {
            raise FrontendError(
              "'continue' label '\{name}' targets a labelled block, not a loop, in the subset",
            )
          } else {
            raise FrontendError(
              "'continue' label '\{name}' does not match any enclosing loop or block in the subset",
            )
          }
        }
        _ =>
          if !has_jump_target(loops, name) {
            raise FrontendError(
              "'break' label '\{name}' does not match any enclosing loop or block in the subset",
            )
          }
      }
  }
}

///|
/// Whether any `exprs` contains a `break target~` (see
/// `expr_contains_break_to`).
fn subexprs_contain_break_to(exprs : Array[SubExpr], target : String) -> Bool {
  for expr in exprs {
    if expr_contains_break_to(expr, target) {
      return true
    }
  }
  false
}

///|
/// Whether `expr` contains a `break target~` that would exit the
/// labelled block `target~` itself. Nested constructs that bind
/// `target~` again (a same-named labelled block or loop) shadow it,
/// so their bodies are skipped; closures and handler clauses are
/// function boundaries and are skipped too. Used only to reject a
/// valueless `break target~` in a non-`Unit` labelled block (core
/// requires a value there, and the extractor rejects valued
/// `break`s outright).
fn expr_contains_break_to(expr : SubExpr, target : String) -> Bool {
  match expr {
    SBreak(_, label) =>
      match label {
        Some(name) => name == target
        None => false
      }
    SContinue(values, _) => {
      let mut found = false
      for value in values {
        found = found || expr_contains_break_to(value, target)
      }
      found
    }
    SLabelledBlock(inner_label, body) =>
      if inner_label == target {
        false
      } else {
        expr_contains_break_to(body, target)
      }
    SClosure(_, _, _) => false
    SHandle(body, _, _) => expr_contains_break_to(body, target)
    SUserRaise(value) => expr_contains_break_to(value, target)
    STry(body, cases) => {
      let mut found = expr_contains_break_to(body, target)
      for case_ in cases {
        match case_.guard_ {
          Some(g) => found = found || expr_contains_break_to(g, target)
          None => ()
        }
        found = found || expr_contains_break_to(case_.body, target)
      }
      found
    }
    SWhile(cond, body, else_opt, label) =>
      if label == Some(target) {
        false
      } else {
        let mut found = expr_contains_break_to(cond, target) ||
          expr_contains_break_to(body, target)
        match else_opt {
          Some(else_expr) =>
            found = found || expr_contains_break_to(else_expr, target)
          None => ()
        }
        found
      }
    SFor(binders, cond_opt, steps, body, else_opt, label, _) =>
      if label == Some(target) {
        false
      } else {
        let mut found = false
        for (_, init) in binders {
          found = found || expr_contains_break_to(init, target)
        }
        match cond_opt {
          Some(cond) => found = found || expr_contains_break_to(cond, target)
          None => ()
        }
        for (_, step) in steps {
          found = found || expr_contains_break_to(step, target)
        }
        found = found || expr_contains_break_to(body, target)
        match else_opt {
          Some(else_expr) =>
            found = found || expr_contains_break_to(else_expr, target)
          None => ()
        }
        found
      }
    SForEach(_, lo, hi, body, else_opt, label, _, _) =>
      if label == Some(target) {
        false
      } else {
        let mut found = expr_contains_break_to(lo, target) ||
          expr_contains_break_to(hi, target) ||
          expr_contains_break_to(body, target)
        match else_opt {
          Some(else_expr) =>
            found = found || expr_contains_break_to(else_expr, target)
          None => ()
        }
        found
      }
    SForEachArray(
      _,
      iterable,
      init_pairs,
      continue_pairs,
      body,
      else_opt,
      label,
    ) =>
      if label == Some(target) {
        false
      } else {
        let mut found = expr_contains_break_to(iterable, target)
        for (_, init) in init_pairs {
          found = found || expr_contains_break_to(init, target)
        }
        for (_, cont) in continue_pairs {
          found = found || expr_contains_break_to(cont, target)
        }
        found = found || expr_contains_break_to(body, target)
        match else_opt {
          Some(else_expr) =>
            found = found || expr_contains_break_to(else_expr, target)
          None => ()
        }
        found
      }
    SVar(_)
    | SIntLit(_)
    | SIntWideLit(_)
    | SIntOverflowLit
    | SIntUInt64Lit(_)
    | SInt64Lit(_)
    | SUIntLit(_)
    | SUInt64Lit(_)
    | SFloatLit(_)
    | SDoubleLit(_)
    | SByteLit(_)
    | SCharLit(_)
    | SBytesLit(_)
    | SBoolLit(_)
    | SUnitLit
    | SStringLit(_)
    | SRevInPlace(_)
    | SSort(_)
    | SRevInPlaceView(_)
    | SSortView(_)
    | SClear(_)
    | SContainerIter(_) => false
    SSortBy(_, cmp) => expr_contains_break_to(cmp, target)
    SSortByView(receiver, cmp) =>
      expr_contains_break_to(receiver, target) ||
      expr_contains_break_to(cmp, target)
    SSortByKey(_, map) => expr_contains_break_to(map, target)
    SSortByKeyView(receiver, map) =>
      expr_contains_break_to(receiver, target) ||
      expr_contains_break_to(map, target)
    SCall(_, arguments) => subexprs_contain_break_to(arguments, target)
    SLabelledCall(_, positional, labelled) =>
      subexprs_contain_break_to(positional, target) ||
      subexprs_contain_break_to(labelled.map(fn(triple) { triple.1 }), target)
    SCallExpr(callee, arguments) =>
      expr_contains_break_to(callee, target) ||
      subexprs_contain_break_to(arguments, target)
    SBin(_, lhs, rhs) =>
      expr_contains_break_to(lhs, target) || expr_contains_break_to(rhs, target)
    SUn(_, operand) => expr_contains_break_to(operand, target)
    SLet(_, _, rhs, body) =>
      expr_contains_break_to(rhs, target) ||
      expr_contains_break_to(body, target)
    SLetMut(_, _, rhs, body) =>
      expr_contains_break_to(rhs, target) ||
      expr_contains_break_to(body, target)
    SLetDiscard(rhs, body) =>
      expr_contains_break_to(rhs, target) ||
      expr_contains_break_to(body, target)
    SLetPattern(_, rhs, body) =>
      expr_contains_break_to(rhs, target) ||
      expr_contains_break_to(body, target)
    SIf(cond, then_expr, else_opt) => {
      let mut found = expr_contains_break_to(cond, target) ||
        expr_contains_break_to(then_expr, target)
      match else_opt {
        Some(else_expr) =>
          found = found || expr_contains_break_to(else_expr, target)
        None => ()
      }
      found
    }
    SMatch(scrutinee, cases) => {
      if expr_contains_break_to(scrutinee, target) {
        return true
      }
      for case_ in cases {
        match case_.guard_ {
          Some(guard_expr) =>
            if expr_contains_break_to(guard_expr, target) {
              return true
            }
          None => ()
        }
        if expr_contains_break_to(case_.body, target) {
          return true
        }
      }
      false
    }
    SReturn(value_opt) =>
      match value_opt {
        Some(value) => expr_contains_break_to(value, target)
        None => false
      }
    SResume(value_opt) =>
      match value_opt {
        Some(value) => expr_contains_break_to(value, target)
        None => false
      }
    SSeq(exprs, last_expr) =>
      subexprs_contain_break_to(exprs, target) ||
      expr_contains_break_to(last_expr, target)
    SAssign(_, rhs, _) => expr_contains_break_to(rhs, target)
    SArrayLit(elements) => subexprs_contain_break_to(elements, target)
    SListComp(_, iterable, guard_opt, body) => {
      if expr_contains_break_to(iterable, target) {
        return true
      }
      match guard_opt {
        None => ()
        Some(GBool(guard_expr)) =>
          if expr_contains_break_to(guard_expr, target) {
            return true
          }
        Some(GIs(scrutinee, _)) =>
          if expr_contains_break_to(scrutinee, target) {
            return true
          }
      }
      expr_contains_break_to(body, target)
    }
    STupleLit(elements) => subexprs_contain_break_to(elements, target)
    SStructLit(_, fields) => {
      for (_, field_expr) in fields {
        if expr_contains_break_to(field_expr, target) {
          return true
        }
      }
      false
    }
    SAnonRecordLit(fields, _) => {
      for (_, field_expr) in fields {
        if expr_contains_break_to(field_expr, target) {
          return true
        }
      }
      false
    }
    SEnumConstr(_, arguments) => subexprs_contain_break_to(arguments, target)
    SMethodCall(receiver, _, arguments, labelled) =>
      expr_contains_break_to(receiver, target) ||
      subexprs_contain_break_to(arguments, target) ||
      subexprs_contain_break_to(labelled.map(fn(triple) { triple.1 }), target)
    SIndexGet(array, index) =>
      expr_contains_break_to(array, target) ||
      expr_contains_break_to(index, target)
    SIndexSet(array, index, value, _) =>
      expr_contains_break_to(array, target) ||
      expr_contains_break_to(index, target) ||
      expr_contains_break_to(value, target)
    SField(receiver, _) => expr_contains_break_to(receiver, target)
    SFieldSet(receiver, _, value, _) =>
      expr_contains_break_to(receiver, target) ||
      expr_contains_break_to(value, target)
    STupleField(receiver, _) => expr_contains_break_to(receiver, target)
    SLength(target_expr) => expr_contains_break_to(target_expr, target)
    SPush(target_expr, value) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(value, target)
    SAppend(target_expr, other) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(other, target)
    SMap(target_expr, fun) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(fun, target)
    SHashMapFilter(target_expr, fun) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(fun, target)
    SIter(target_expr) => expr_contains_break_to(target_expr, target)
    SIterConstr(size_hint, next) => {
      let hint_found = match size_hint {
        Some(hint) => expr_contains_break_to(hint, target)
        None => false
      }
      hint_found || expr_contains_break_to(next, target)
    }
    SAscribe(expr, _) => expr_contains_break_to(expr, target)
    SIterRev(target_expr) => expr_contains_break_to(target_expr, target)
    SIter2(target_expr) => expr_contains_break_to(target_expr, target)
    SRange(lo, hi, _, _) =>
      expr_contains_break_to(lo, target) || expr_contains_break_to(hi, target)
    SIterMap(target_expr, fun) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(fun, target)
    SIterFilter(target_expr, fun) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(fun, target)
    SIterTake(target_expr, count) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(count, target)
    SIterDrop(target_expr, count) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(count, target)
    SIterZip(target_expr, other) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(other, target)
    SIterConcat(target_expr, other) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(other, target)
    SIterFindFirst(target_expr, fun) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(fun, target)
    SIterAny(target_expr, fun) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(fun, target)
    SIterAll(target_expr, fun) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(fun, target)
    SIterFold(target_expr, init, fun) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(init, target) ||
      expr_contains_break_to(fun, target)
    SIterTakeWhile(target_expr, fun) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(fun, target)
    SIterDropWhile(target_expr, fun) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(fun, target)
    SIterFilterMap(target_expr, fun) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(fun, target)
    SIterFlatMap(target_expr, fun) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(fun, target)
    SIterMapWhile(target_expr, fun) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(fun, target)
    SIterCollect(target_expr) => expr_contains_break_to(target_expr, target)
    SIterCount(target_expr) => expr_contains_break_to(target_expr, target)
    SIterNext(target_expr) => expr_contains_break_to(target_expr, target)
    SIterEach(target_expr, fun) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(fun, target)
    SToString(target_expr) => expr_contains_break_to(target_expr, target)
    SToStringRadix(target_expr, radix_expr) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(radix_expr, target)
    SByteConv(target_expr) => expr_contains_break_to(target_expr, target)
    SLNot(target_expr) => expr_contains_break_to(target_expr, target)
    SCharFromInt(target_expr) => expr_contains_break_to(target_expr, target)
    SCharToInt(target_expr) => expr_contains_break_to(target_expr, target)
    SCharToUInt(target_expr) => expr_contains_break_to(target_expr, target)
    SBytesMake(len, init) =>
      expr_contains_break_to(len, target) ||
      expr_contains_break_to(init, target)
    SBytesFromArray(target_expr) => expr_contains_break_to(target_expr, target)
    SBytesMakei(len, fun) =>
      expr_contains_break_to(len, target) || expr_contains_break_to(fun, target)
    SGetView(target_expr, start_opt, end_opt) => {
      let mut found = expr_contains_break_to(target_expr, target)
      match start_opt {
        Some(start) => found = found || expr_contains_break_to(start, target)
        None => ()
      }
      match end_opt {
        Some(end) => found = found || expr_contains_break_to(end, target)
        None => ()
      }
      found
    }
    SClampedView(target_expr, start_opt, end_opt) => {
      let mut found = expr_contains_break_to(target_expr, target)
      match start_opt {
        Some(start) => found = found || expr_contains_break_to(start, target)
        None => ()
      }
      match end_opt {
        Some(end) => found = found || expr_contains_break_to(end, target)
        None => ()
      }
      found
    }
    SStartOffset(target_expr) => expr_contains_break_to(target_expr, target)
    SUnsafeGet(target_expr, index_expr) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(index_expr, target)
    SUnsafeSet(target_expr, index_expr, value_expr) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(index_expr, target) ||
      expr_contains_break_to(value_expr, target)
    SUnsafeView(target_expr, start_expr, end_expr) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(start_expr, target) ||
      expr_contains_break_to(end_expr, target)
    SUnsafeMutView(target_expr, start_expr, end_expr) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(start_expr, target) ||
      expr_contains_break_to(end_expr, target)
    SBytesRangeEqual(
      target_expr,
      start_expr,
      other_expr,
      other_start_expr,
      len_expr,
    ) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(start_expr, target) ||
      expr_contains_break_to(other_expr, target) ||
      expr_contains_break_to(other_start_expr, target) ||
      expr_contains_break_to(len_expr, target)
    SBytesReadInt(target_expr, index_expr, _) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(index_expr, target)
    SV128(_, arg_exprs) => {
      let mut found = false
      for arg_expr in arg_exprs {
        if expr_contains_break_to(arg_expr, target) {
          found = true
        }
      }
      found
    }
    SPrim(_, arg_exprs) => {
      let mut found = false
      for arg_expr in arg_exprs {
        if expr_contains_break_to(arg_expr, target) {
          found = true
        }
      }
      found
    }
    SBytesWriteInt(target_expr, index_expr, value_expr, _) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(index_expr, target) ||
      expr_contains_break_to(value_expr, target)
    SBlitFromArray(target_expr, source, dst_offset_opt) => {
      let mut found = expr_contains_break_to(target_expr, target) ||
        expr_contains_break_to(source, target)
      match dst_offset_opt {
        Some(dst_offset) =>
          found = found || expr_contains_break_to(dst_offset, target)
        None => ()
      }
      found
    }
    SFixedArrayFill(target_expr, start, value, len) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(start, target) ||
      expr_contains_break_to(value, target) ||
      expr_contains_break_to(len, target)
    SIsSorted(target_expr) => expr_contains_break_to(target_expr, target)
    SFixedArrayCopy(dst, dst_offset, src, src_offset, len) =>
      expr_contains_break_to(dst, target) ||
      expr_contains_break_to(dst_offset, target) ||
      expr_contains_break_to(src, target) ||
      expr_contains_break_to(src_offset, target) ||
      expr_contains_break_to(len, target)
    SUninitMakeWithBlit(src, allocate_len, src_offset, dst_offset, blit_len) =>
      expr_contains_break_to(src, target) ||
      expr_contains_break_to(allocate_len, target) ||
      expr_contains_break_to(src_offset, target) ||
      expr_contains_break_to(dst_offset, target) ||
      expr_contains_break_to(blit_len, target)
    SUninitMakeAndBlit(src, allocate_len, len, src_offset, dst_offset) =>
      expr_contains_break_to(src, target) ||
      expr_contains_break_to(allocate_len, target) ||
      expr_contains_break_to(len, target) ||
      expr_contains_break_to(src_offset, target) ||
      expr_contains_break_to(dst_offset, target)
    SUninitMakeWithInitBlit(
      src,
      allocate_len,
      init,
      src_offset,
      dst_offset,
      blit_len,
    ) =>
      expr_contains_break_to(src, target) ||
      expr_contains_break_to(allocate_len, target) ||
      expr_contains_break_to(init, target) ||
      expr_contains_break_to(src_offset, target) ||
      expr_contains_break_to(dst_offset, target) ||
      expr_contains_break_to(blit_len, target)
    STOOwned(target_expr) => expr_contains_break_to(target_expr, target)
    SBytesSubbytes(target_expr, start, end_opt) => {
      let mut found = expr_contains_break_to(target_expr, target) ||
        expr_contains_break_to(start, target)
      match end_opt {
        Some(end) => found = found || expr_contains_break_to(end, target)
        None => ()
      }
      found
    }
    SFixedArrayMake(len, init) =>
      expr_contains_break_to(len, target) ||
      expr_contains_break_to(init, target)
    SUninitMake(len) => expr_contains_break_to(len, target)
    STraitStaticCall(_, _, arguments) =>
      subexprs_contain_break_to(arguments, target)
    SFixedArrayMakei(len, fun) =>
      expr_contains_break_to(len, target) || expr_contains_break_to(fun, target)
    SArrayMakei(len, fun) =>
      expr_contains_break_to(len, target) || expr_contains_break_to(fun, target)
    SFixedArrayFromArray(target_expr) =>
      expr_contains_break_to(target_expr, target)
    SArrayFromFixedArray(target_expr) =>
      expr_contains_break_to(target_expr, target)
    SIsEmpty(target_expr) => expr_contains_break_to(target_expr, target)
    SStringToBytes(target_expr) => expr_contains_break_to(target_expr, target)
    SHashMapNew(seed) => expr_contains_break_to(seed, target)
    SHashSetNew(seed) => expr_contains_break_to(seed, target)
    SHashMapSet(_, key, value) =>
      expr_contains_break_to(key, target) ||
      expr_contains_break_to(value, target)
    SHashMapGet(target_expr, key) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(key, target)
    SContainerRemove(_, arg) => expr_contains_break_to(arg, target)
    SHashMapContains(target_expr, key) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(key, target)
    SHashSetInsert(_, value) => expr_contains_break_to(value, target)
    SHashSetContains(target_expr, value) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(value, target)
    SHashSetAlgebra(_, target_expr, other_expr) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(other_expr, target)
    SHashSetPredicate(_, target_expr, other_expr) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(other_expr, target)
    SHashMapMerge(target_expr, other_expr) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(other_expr, target)
    SContainerRetain(_, fun) => expr_contains_break_to(fun, target)
    SHashMapGetOrDefault(target_expr, key, default) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(key, target) ||
      expr_contains_break_to(default, target)
    SHashMapUpdate(_, key, fun) =>
      expr_contains_break_to(key, target) || expr_contains_break_to(fun, target)
    SHashMapRemoveAndGet(_, key) => expr_contains_break_to(key, target)
    SHashMapGetOrInit(_, key, fun) =>
      expr_contains_break_to(key, target) || expr_contains_break_to(fun, target)
    SHashMapUpdateOrDefault(_, key, default, fun) =>
      expr_contains_break_to(key, target) ||
      expr_contains_break_to(default, target) ||
      expr_contains_break_to(fun, target)
    SHashMapEach(_, fun) => expr_contains_break_to(fun, target)
    SHashMapFilter(target_expr, fun) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(fun, target)
    SHashMapToArray(target_expr) => expr_contains_break_to(target_expr, target)
    SHashMapFromIter(target_expr) => expr_contains_break_to(target_expr, target)
    SHashMapKeys(target_expr) => expr_contains_break_to(target_expr, target)
    SHashMapValues(target_expr) => expr_contains_break_to(target_expr, target)
    SPrint(target_expr, _) => expr_contains_break_to(target_expr, target)
    SAssertEq(lhs, rhs) =>
      expr_contains_break_to(lhs, target) || expr_contains_break_to(rhs, target)
    SAssertTrue(target_expr) => expr_contains_break_to(target_expr, target)
    SAssertFalse(target_expr) => expr_contains_break_to(target_expr, target)
    SParseInt(target_expr) => expr_contains_break_to(target_expr, target)
    SParseInt64(target_expr) => expr_contains_break_to(target_expr, target)
    SParseUInt(target_expr) => expr_contains_break_to(target_expr, target)
    SParseUInt64(target_expr) => expr_contains_break_to(target_expr, target)
    SParseDouble(target_expr) => expr_contains_break_to(target_expr, target)
    SGetenv(target_expr) => expr_contains_break_to(target_expr, target)
    SSetenv(key_expr, value_expr) =>
      expr_contains_break_to(key_expr, target) ||
      expr_contains_break_to(value_expr, target)
    SUnsetenv(target_expr) => expr_contains_break_to(target_expr, target)
    SFileRead(target_expr) => expr_contains_break_to(target_expr, target)
    SFileWrite(path_expr, data_expr) =>
      expr_contains_break_to(path_expr, target) ||
      expr_contains_break_to(data_expr, target)
    SFileExists(target_expr) => expr_contains_break_to(target_expr, target)
    SGet(target_expr, index) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(index, target)
    SSet(target_expr, index, value) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(index, target) ||
      expr_contains_break_to(value, target)
    SContains(target_expr, value) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(value, target)
    SSlice(target_expr, start, end_opt) => {
      let mut found = expr_contains_break_to(target_expr, target) ||
        expr_contains_break_to(start, target)
      match end_opt {
        Some(end) => found = found || expr_contains_break_to(end, target)
        None => ()
      }
      found
    }
    SRev(target_expr) => expr_contains_break_to(target_expr, target)
    SCopy(target_expr) => expr_contains_break_to(target_expr, target)
    SContainsAll(target_expr, other) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(other, target)
    SConcat(target_expr, other) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(other, target)
    SArrayView(target_expr, start_opt, end_opt) => {
      let mut found = expr_contains_break_to(target_expr, target)
      match start_opt {
        Some(start) => found = found || expr_contains_break_to(start, target)
        None => ()
      }
      match end_opt {
        Some(end) => found = found || expr_contains_break_to(end, target)
        None => ()
      }
      found
    }
    SMutArrayView(target_expr, start_opt, end_opt) => {
      let mut found = expr_contains_break_to(target_expr, target)
      match start_opt {
        Some(start) => found = found || expr_contains_break_to(start, target)
        None => ()
      }
      match end_opt {
        Some(end) => found = found || expr_contains_break_to(end, target)
        None => ()
      }
      found
    }
    SExactView(target_expr, start_opt, end_opt) => {
      let mut found = expr_contains_break_to(target_expr, target)
      match start_opt {
        Some(start) => found = found || expr_contains_break_to(start, target)
        None => ()
      }
      match end_opt {
        Some(end) => found = found || expr_contains_break_to(end, target)
        None => ()
      }
      found
    }
    SSubstring(target_expr, start, end_opt) => {
      let mut found = expr_contains_break_to(target_expr, target) ||
        expr_contains_break_to(start, target)
      match end_opt {
        Some(end) => found = found || expr_contains_break_to(end, target)
        None => ()
      }
      found
    }
    SStringFind(target_expr, sub) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(sub, target)
    SStringSplit(target_expr, sep) =>
      expr_contains_break_to(target_expr, target) ||
      expr_contains_break_to(sep, target)
    SStringTrim(target_expr, chars_opt) => {
      let mut found = expr_contains_break_to(target_expr, target)
      match chars_opt {
        Some(chars) => found = found || expr_contains_break_to(chars, target)
        None => ()
      }
      found
    }
    SStringCase(target_expr, _) => expr_contains_break_to(target_expr, target)
    SStringCodeUnits(target_expr) => expr_contains_break_to(target_expr, target)
    SStringViewIter(target_expr) => expr_contains_break_to(target_expr, target)
    SStringRangeEqual(s, start, other, other_start, len) => {
      let mut found = expr_contains_break_to(s, target)
      found = found || expr_contains_break_to(start, target)
      found = found || expr_contains_break_to(other, target)
      found = found || expr_contains_break_to(other_start, target)
      found = found || expr_contains_break_to(len, target)
      found
    }
    SRaise(_, _, args) => subexprs_contain_break_to(args, target)
  }
}

///|
/// Find an operation declaration inside an effect.
fn find_effect_op(effect : SubEffect, op : String) -> SubEffectOp? {
  for candidate in effect.ops {
    if candidate.name == op {
      return Some(candidate)
    }
  }
  None
}

///|
/// Program-level declaration tables shared by every
/// call: struct/enum declarations (by name), trait methods (by
/// trait), and impls indexed by (self type, method name).
priv struct CheckCtx {
  /// Top-level constants of the merged program, keyed by effective
  /// internal name (bare for local declarations, `<alias>__NAME`
  /// for imported ones). A bare `SVar` that names a constant folds
  /// to its initializer literal at the use site (see `check_expr_mut`).
  consts : Map[String, SubConstDecl]
  /// Concrete struct declarations, keyed by the (possibly
  /// monomorphized) name used by `TyStruct`: base declarations
  /// plus every `Box__Int`-style instance materialized by
  /// `materialize_type_instances`. Generic declarations with
  /// `type_params` are NOT in this map; they live in
  /// `generic_structs`.
  structs : Map[String, SubStruct]
  /// Concrete enum declarations, keyed by the (possibly
  /// monomorphized) name used by `TyEnum`. Generic declarations
  /// live in `generic_enums`.
  enums : Map[String, SubEnum]
  /// Generic struct declarations by base name.
  generic_structs : Map[String, SubStruct]
  /// Generic enum declarations by base name.
  generic_enums : Map[String, SubEnum]
  traits : Map[String, SubTrait]
  /// (self type name, method) -> impl declaration. Generic impl
  /// templates are keyed by their self type's *base* name
  /// (`Box`), so a lookup by a concrete instance name
  /// (`Box__Int`) misses and `find_impl` falls back to a template
  /// search over `impl_templates`.
  impls : Map[String, SubImpl]
  /// Generic impls (method-level `fn [A, ...]` and/or impl-level
  /// `impl[T] ... for Box[T]`) by lowered impl function name
  /// (template name); instantiated lazily at method call sites.
  generic_impls : Map[String, SubImpl]
  /// All generic impl templates (impl-level generic), in
  /// declaration order, for `find_impl`'s template search.
  impl_templates : Array[SubImpl]
  /// Instantiation requests for generic impls, recorded by method
  /// call sites: `(template function name, impl-level values
  /// then method-level values)`. Mutable through the shared
  /// Map/Array references.
  impl_records : Array[(String, Array[Ty])]
  /// Deduplication keys for `impl_records`.
  impl_seen : Map[String, Bool]
  /// All concrete enum declarations, for finding a variant by bare
  /// name. Rebuilt at the end of `check_program` so generic
  /// variants resolve to their materialized instances.
  mut enum_decls : Array[SubEnum]
  /// Whether any checked body built a `Failure` enum value through
  /// the bare-variant lookup (as opposed to `raise Failure`, which
  /// lowers to a string store). Set by the `SEnumConstr` lookup;
  /// `check_program` appends the synthesized `Failure` declaration
  /// to `concrete_enums` only when this is true, so programs that
  /// never build a `Failure` value keep their layout-table word
  /// offsets unchanged.
  mut failure_enum_used : Bool
  /// Concrete struct instances materialized by
  /// `materialize_type_instances` / `ensure_instance`, in
  /// discovery order (after the base declarations). `check_program`
  /// returns these in `TypedProgram.structs` for lowering.
  materialized_structs : Array[SubStruct]
  /// Concrete enum instances materialized by
  /// `materialize_type_instances` / `ensure_instance`, in
  /// discovery order (after the base declarations).
  materialized_enums : Array[SubEnum]
  /// Ordinary `Type::method` declarations on builtin receivers,
  /// keyed by `builtin_method_key(receiver, method)` (e.g.
  /// `Array::length`); the declaration keeps `self` as its first
  /// parameter. A dot call on a builtin-typed receiver resolves
  /// through this table and lowers as an ordinary call with the
  /// receiver as argument 0. Built before `ctx` so `check_program`
  /// can report duplicates like any other declaration.
  builtin_methods : Map[String, SubFunc]
}

///|
/// Key for `CheckCtx.builtin_methods`: the receiver's bare type
/// name plus the method name, e.g. `Array::length`. The receiver
/// is the *base* name (`Array`, not `Array__Int`), so a call on
/// any concrete instantiation of the container resolves to the
/// same declaration; generic methods are then instantiated from
/// the receiver's concrete element type at the call site.
fn builtin_method_key(receiver : String, method : String) -> String {
  receiver + "::" + method
}

///|
/// The builtin receiver base name of a resolved type, or `None`
/// for non-builtin types (struct/enum/tuple/function values use
/// the impl path). `ResArray`/`ResFixedArray`/etc. map to their
/// container base name; scalars map to their own spelling.
fn builtin_receiver_of(ty : ResTy) -> String? {
  match ty {
    ResBool => Some("Bool")
    ResByte => Some("Byte")
    ResChar => Some("Char")
    ResInt => Some("Int32")
    ResInt64 => Some("Int64")
    ResUInt => Some("UInt32")
    ResUInt64 => Some("UInt64")
    ResInt16 => Some("Int16")
    ResUInt16 => Some("UInt16")
    ResFloat => Some("Float")
    ResDouble => Some("Double")
    ResString => Some("String")
    ResStringView => Some("StringView")
    ResBytes => Some("Bytes")
    ResBytesView => Some("BytesView")
    ResArray(_) => Some("Array")
    ResFixedArray(_) => Some("FixedArray")
    ResArrayView(_) => Some("ArrayView")
    ResMutArrayView(_) => Some("MutArrayView")
    ResReadOnlyArray(_) => Some("ReadOnlyArray")
    ResUninitializedArray(_) => Some("UninitializedArray")
    ResError => Some("Error")
    ResSourceLoc => Some("SourceLoc")
    ResV128 => Some("V128")
    ResStruct(name) =>
      // `StringBuilder` and `Hasher` are plain structs whose
      // `Type::method` declarations dispatch through
      // `builtin_methods` like the scalar builtins; every other
      // struct uses the impl path.
      if name == "StringBuilder" || name == "Hasher" {
        Some(name)
      } else {
        None
      }
    ResEnum(instance_name) =>
      // `Result[T, E]` instances dispatch to `Result::method`
      // declarations; other enums use the impl path.
      match decode_instance_key(instance_name) {
        Some((base, values)) if base == "Result" && values.length() == 2 =>
          Some("Result")
        _ => None
      }
    _ => None
  }
}

///|
/// Typecheck a dot call on a builtin-typed receiver
/// (`true.to_int()`, `xs.push(1)`, `s.trim(...)`) against the
/// ordinary `Type::method` declaration registered in
/// `ctx.builtin_methods`. The receiver becomes argument 0 of a
/// plain `TECall`, so lowering is the ordinary function path.
/// Non-generic methods check the receiver and arguments strictly
/// against the declared signature; generic methods bind their
/// type parameters from the receiver (e.g. `Array[T]` on
/// `xs : Array[Int]` binds `T = Int`) and then from the
/// argument types, instantiate like a generic function call, and
/// record the instantiation for the worklist. The qualified
/// spelling `Type::method(x, ...)` goes through the ordinary
/// `SCall` path with the same declaration.
fn check_builtin_method_call(
  recv : String,
  method : String,
  receiver_typed : TypedExpr,
  arguments : Array[SubExpr],
  labelled : Array[(String, SubExpr, Bool)],
  env : Map[String, Ty],
  mut_env : Map[String, Ty],
  loops : Array[JumpCtx],
  sigs : Map[String, FuncSig],
  ret_ty : Ty,
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  resume_ty : Ty?,
  ctx : CheckCtx,
  expected : ResTy?,
  in_try : Bool,
) -> TypedExpr raise FrontendError {
  let func = match ctx.builtin_methods.get(builtin_method_key(recv, method)) {
    Some(func) => func
    None =>
      raise FrontendError(
        "method call '.\{method}()' on a non-struct/non-enum value of type \{res_name(receiver_typed.ty)}",
      )
  }
  // The declared signature (already resolved by `check_program`
  // into `sigs` under the qualified internal name).
  let raw_sig = match sigs.get(func.name) {
    Some(sig) => sig
    None =>
      raise FrontendError(
        "internal typecheck error: builtin method '\{func.name}' has no signature",
      )
  }
  // An associated function (first parameter is not the receiver
  // type — core `UInt32::trunc_double(val : Double)`,
  // `Array::unsafe_make_uninit(len : Int32)`) has no receiver
  // slot: dot calls never bind to it, since the receiver would
  // land in the data parameter. Only the qualified
  // `Type::method(...)` spelling calls it.
  if raw_sig.params.length() != 0 && !is_receiver_type(recv, raw_sig.params[0]) {
    raise FrontendError(
      "method call '.\{method}()' on a non-struct/non-enum value of type \{res_name(receiver_typed.ty)}",
    )
  }
  match raw_sig.err_ty {
    Some(_) =>
      if !in_try {
        raise FrontendError(
          "call to '\{func.name}' can raise 'Failure'; call it inside a 'try' block or a function declared with 'raise' in the subset",
        )
      }
    None => ()
  }
  // With labelled arguments the receiver is parameter 0 and the
  // rest of the signature is resolved by `resolve_labelled_args`
  // (positionals fill `Positional` parameters in order, labels
  // match by name, defaults / `None` fill the gaps). The
  // positional-only path below is unchanged.
  if labelled.length() != 0 || has_optional_param(raw_sig) {
    let ordered = resolve_labelled_args(
      raw_sig.param_names,
      raw_sig,
      arguments,
      labelled,
      raw_sig.param_names[0] + "." + method,
      true,
    )
    // The receiver slot (parameter 0) is the already-checked
    // receiver value, not a source argument.
    let rest : Array[(SubExpr, String, Int32)] = []
    for entry in ordered {
      if entry.2 != 0 {
        rest.push(entry)
      }
    }
    let checked_rest = check_resolved_labelled_args(
      rest,
      raw_sig,
      env,
      mut_env,
      loops,
      sigs,
      ret_ty,
      generic,
      records,
      seen,
      effects,
      resume_ty,
      ctx,
      in_try,
      raw_sig.param_names[0] + "." + method,
    )
    let typed_args : Array[TypedExpr] = [receiver_typed]
    for checked in checked_rest {
      typed_args.push(checked)
    }
    if typed_args.length() != raw_sig.params.length() {
      raise FrontendError(
        "internal typecheck error: labelled method call '\{method}' resolved to \{typed_args.length()} argument(s) for \{raw_sig.params.length()} parameter(s)",
      )
    }
    return mk(TECall(func.name, typed_args), ty_to_res(raw_sig.ret))
  }
  if arguments.length() + 1 != raw_sig.params.length() {
    raise FrontendError(
      "method '\{method}' of '\{recv}' expects \{raw_sig.params.length() - 1} argument(s), got \{arguments.length()}",
    )
  }
  if raw_sig.type_params.length() == 0 {
    expect_strict(
      receiver_typed.ty,
      raw_sig.params[0],
      "receiver of method '\{method}'",
    )
    let typed_args : Array[TypedExpr] = [receiver_typed]
    let mut index = 1
    for arg in arguments {
      let typed = check_expr_mut_try(
        arg,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        Some(ty_to_res(raw_sig.params[index])),
        in_try,
      )
      expect_strict(
        typed.ty,
        raw_sig.params[index],
        "argument \{index} of method '\{method}'",
      )
      typed_args.push(typed)
      index = index + 1
    }
    mk(TECall(func.name, typed_args), ty_to_res(raw_sig.ret))
  } else {
    // Generic method: bind the receiver's first parameter pattern
    // (e.g. `Array[T]`) against the receiver's concrete type, then
    // unify argument types against the remaining parameter patterns,
    // instantiate, and record the monomorphized instance.
    let bindings : Map[String, Ty] = Map([])
    unify_ty(
      raw_sig.params[0],
      res_to_ty(receiver_typed.ty),
      bindings,
      "receiver of method '\{method}'",
    )
    let typed_args : Array[TypedExpr] = [receiver_typed]
    let mut index = 1
    for arg in arguments {
      let typed = check_expr_mut_try(
        arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        ResNever =>
          raise FrontendError(
            "argument \{index} of method '\{method}': expected \{ty_name(raw_sig.params[index])}, but the expression never returns (it always returns)",
          )
        _ =>
          unify_ty(
            raw_sig.params[index],
            res_to_ty(typed.ty),
            bindings,
            "argument \{index} of method '\{method}'",
          )
      }
      typed_args.push(typed)
      index = index + 1
    }
    let sig = instantiate_concrete(raw_sig, bindings, func.name, ctx)
    check_constraints(raw_sig.constraints, bindings, func.name, ctx)
    let values : Array[Ty] = []
    for type_param in raw_sig.type_params {
      values.push(bindings.get(type_param).unwrap())
    }
    record_instantiation(records, seen, func.name, values)
    mk(TECall(instance_key(func.name, values), typed_args), ty_to_res(sig.ret))
  }
}

///|
/// Delegate a zero-argument dot call (`x.to_int()`) to a declared
/// `Recv::method` builtin method when one exists for the receiver's
/// type, returning `None` otherwise so the caller keeps its
/// dedicated form. Dedicated dot arms (`SCharToInt`, `SByteConv`,
/// `SToString`, ...) are extracted by method name alone and only
/// cover some receivers; a package that declares the method itself
/// (e.g. `Bool::to_int`, `Double::to_string`) expects its body to
/// run. Only no-argument methods are considered: dedicated arms
/// already reject arguments at extraction.
fn try_declared_builtin_method(
  method : String,
  receiver_typed : TypedExpr,
  env : Map[String, Ty],
  mut_env : Map[String, Ty],
  loops : Array[JumpCtx],
  sigs : Map[String, FuncSig],
  ret_ty : Ty,
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  resume_ty : Ty?,
  ctx : CheckCtx,
  expected : ResTy?,
  in_try : Bool,
) -> TypedExpr? raise FrontendError {
  match builtin_receiver_of(receiver_typed.ty) {
    Some(recv) =>
      if ctx.builtin_methods.contains(builtin_method_key(recv, method)) {
        Some(
          check_builtin_method_call(
            recv,
            method,
            receiver_typed,
            [],
            [],
            env,
            mut_env,
            loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            expected,
            in_try,
          ),
        )
      } else {
        None
      }
    None => None
  }
}

///|
/// The intrinsic behind a core `Type::method` primitive spelling
/// that the caller file does not itself declare (e.g.
/// `x.reinterpret_as_uint64()` on a `Double` in `double_round.mbt`,
/// whose declaration lives in `int64.mbt`). Returns `None` when
/// the (receiver, method) pair has no intrinsic spelling, so
/// callers keep their existing fallthrough / error. The receiver
/// names are the `builtin_receiver_of` spellings (`Int32`,
/// `UInt32`, ...). `String::char_length` is deliberately absent:
/// it is a UTF-16 surrogate-pair loop, not an intrinsic.
fn primitive_method_prim(
  receiver : String,
  method : String,
) -> (String, Array[ResTy], ResTy)? {
  match (receiver, method) {
    ("Double", "abs") => Some(("%f64.abs", [], ResDouble))
    ("Double", "reinterpret_as_uint64") =>
      Some(("%f64_to_i64_reinterpret", [], ResUInt64))
    ("Double", "reinterpret_as_int64") =>
      Some(("%f64_to_i64_reinterpret", [], ResInt64))
    ("Double", "is_nan") => Some(("%f64.is_nan", [], ResBool))
    ("Int32", "clz") => Some(("%i32_clz", [], ResInt))
    ("Int32", "to_int64") => Some(("%i32_to_i64", [], ResInt64))
    ("UInt32", "reinterpret_as_int") =>
      Some(("%u32.to_i32_reinterpret", [], ResInt))
    ("UInt32", "land") => Some(("%u32.bitand", [ResUInt], ResUInt))
    ("Int64", "reinterpret_as_double") =>
      Some(("%i64_to_f64_reinterpret", [], ResDouble))
    ("UInt64", "reinterpret_as_double") =>
      Some(("%i64_to_f64_reinterpret", [], ResDouble))
    ("StringView", "str") => Some(("%stringview.str", [], ResString))
    ("BytesView", "bytes") => Some(("%bytesview.bytes", [], ResBytes))
    ("BytesView", "start") => Some(("%bytesview.start", [], ResInt))
    ("Int64", "reinterpret_as_uint64") =>
      Some(("%i64.to_u64_reinterpret", [], ResUInt64))
    _ => None
  }
}

///|
/// Whether `method` is covered by `primitive_method_prim` for
/// some receiver (used to gate the hint-free receiver re-check
/// in `SMethodCall`).
fn is_primitive_method_name(method : String) -> Bool {
  match method {
    "abs"
    | "reinterpret_as_uint64"
    | "reinterpret_as_int64"
    | "reinterpret_as_int"
    | "reinterpret_as_double"
    | "is_nan"
    | "clz"
    | "to_int64"
    | "land"
    | "str"
    | "bytes"
    | "start" => true
    _ => false
  }
}

///|
/// Fallback for a dot call on a builtin receiver with no declared
/// `Type::method` and no body impl: when the method is a core
/// intrinsic spelling in `primitive_method_prim`, lower it
/// directly as a `TEPrim` (reusing `check_prim`'s / lowering's
/// existing arms), strictly checking the receiver type and each
/// argument type and arity. Returns `None` for pairs outside the
/// table so the caller keeps the `method call ... on a
/// non-struct/non-enum value` error. Labelled arguments are not
/// accepted here (none of the table entries takes any).
fn try_primitive_method(
  method : String,
  receiver_typed : TypedExpr,
  arguments : Array[SubExpr],
  labelled : Array[(String, SubExpr, Bool)],
  env : Map[String, Ty],
  mut_env : Map[String, Ty],
  loops : Array[JumpCtx],
  sigs : Map[String, FuncSig],
  ret_ty : Ty,
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  resume_ty : Ty?,
  ctx : CheckCtx,
  expected : ResTy?,
  in_try : Bool,
) -> TypedExpr? raise FrontendError {
  if labelled.length() != 0 {
    return None
  }
  let recv = match builtin_receiver_of(receiver_typed.ty) {
    Some(recv) => recv
    None => return None
  }
  let (prim, arg_tys, result_ty) = match primitive_method_prim(recv, method) {
    Some(entry) => entry
    None => return None
  }
  if arguments.length() != arg_tys.length() {
    raise FrontendError(
      "method call '.\{method}()' on a \{res_name(receiver_typed.ty)} value expects \{arg_tys.length()} argument(s), got \{arguments.length()}",
    )
  }
  let typed_args : Array[TypedExpr] = []
  let mut i = 0
  for arg in arguments {
    let typed = check_expr_mut_try(
      arg,
      env,
      mut_env,
      loops,
      sigs,
      ret_ty,
      generic,
      records,
      seen,
      effects,
      resume_ty,
      ctx,
      None,
      in_try,
    )
    expect_res(typed.ty, arg_tys[i], "argument \{i + 1} of method '\{method}'")
    typed_args.push(typed)
    i = i + 1
  }
  // The `%f64_to_i64_reinterpret` check_prim arm dispatches on
  // the declared `ret_ty`; here the table already fixed the
  // result, so the receiver is the only operand.
  let all_args : Array[TypedExpr] = [receiver_typed] + typed_args
  Some(mk(TEPrim(prim, all_args), result_ty))
}

///|
fn impl_key(self_name : String, method : String) -> String {
  self_name + "::" + method
}

///|
/// Whether a `TyTuple` impl template's self type matches the
/// concrete receiver dispatch key (`Tuple<n>_<elem>_...`): decode
/// the key, resolve nested generic arguments to instances, and
/// unify the template shape against the decoded type. A mismatch
/// (wrong arity, non-tuple key, unresolved name) is `false`.
fn tuple_template_matches(
  template : SubImpl,
  type_name : String,
  ctx : CheckCtx,
) -> Bool {
  match parse_ty_key(type_name, 0) {
    Some((decoded, end)) if end == type_name.length() =>
      try {
        unify_ty(
          template.self_ty,
          resolve_decl_ty(decoded, ctx),
          Map([]),
          "impl template self type",
        )
        true
      } catch {
        FrontendError(_) => false
      }
    _ => false
  }
}

///|
/// Resolve the impl for a method call on a concrete receiver type.
/// A concrete impl registered under `(type_name, method)` wins;
/// otherwise a generic template whose self type matches `type_name`
/// (a bare base name for a `TyNamed` self type, or an instance key
/// for `TyNamedArgs`) is returned. Generic templates are returned
/// as templates (still containing `TyVar`s); the caller binds them
/// from the receiver type and argument types.
fn find_impl(
  ctx : CheckCtx,
  type_name : String,
  method : String,
) -> SubImpl? raise FrontendError {
  match ctx.impls.get(impl_key(type_name, method)) {
    Some(impl_decl) => Some(impl_decl)
    None => {
      for template in ctx.impl_templates {
        if template.method != method {
          continue
        }
        match template.self_ty {
          TyNamed(base) if base == type_name => return Some(template)
          TyNamedArgs(base, _) =>
            if decode_instance_args(base, type_name) is Some(_) {
              return Some(template)
            }
          TyTuple(_) =>
            // A tuple template's dispatch key is the encoded self
            // type (`Tuple2_T0_T1`); the caller's key encodes the
            // concrete receiver (`Tuple2_Int_String`). Decode the
            // caller's key and unify against the template shape
            // (nested named arguments resolve to `TyEnum`/`TyStruct`
            // instances first, since `unify_ty` matches `TyNamedArgs`
            // only against those).
            if tuple_template_matches(template, type_name, ctx) {
              return Some(template)
            }
          _ => ()
        }
      }
      None
    }
  }
}

///|
fn find_variant(enum_decl : SubEnum, name : String) -> SubVariant? {
  for variant in enum_decl.variants {
    if variant.name == name {
      return Some(variant)
    }
  }
  None
}

///|
fn enum_declares_variant(enum_decl : SubEnum, name : String) -> Bool {
  find_variant(enum_decl, name).is_some()
}

///|
fn find_struct_field(decl : SubStruct, name : String) -> SubStructField? {
  for field in decl.fields {
    if field.name == name {
      return Some(field)
    }
  }
  None
}

///|
fn find_trait_method(trait_decl : SubTrait, name : String) -> SubTraitMethod? {
  for method in trait_decl.methods {
    if method.name == name {
      return Some(method)
    }
  }
  None
}

///|
/// Resolve `expected` (a declaration-level type, possibly
/// `TyNamedArgs` for a generic enum/struct occurrence) to the
/// concrete type used by pattern checking. Delegates to
/// `resolve_decl_ty`; kept as a named helper so the recursive
/// pattern checkers read uniformly.
fn resolve_pat_ty(expected : Ty, ctx : CheckCtx) -> Ty raise FrontendError {
  resolve_decl_ty(expected, ctx)
}

///|
/// Validate `pat` against `expected` (a concrete `Ty`: `TyInt`,
/// `TyBool`, `TyEnum`, `TyTuple`, `TyArray`, ...). Literal patterns
/// are only allowed against the matching scalar scrutinee type;
/// constructor patterns require an enum scrutinee of the right
/// variant; tuple patterns require a tuple of matching arity; array
/// patterns require an `Array[T]` and check the fixed prefix/suffix
/// elements against `T`. Wildcard and binding patterns match any
/// type. This is the single validation entry for both top-level
/// match cases and nested positions.
/// Whether two patterns bind the same set of names, order-insensitively.
fn same_pattern_bindings(a : SubPattern, b : SubPattern) -> Bool {
  let names_a : Array[String] = []
  let names_b : Array[String] = []
  collect_pattern_bindings(a, names_a)
  collect_pattern_bindings(b, names_b)
  if names_a.length() != names_b.length() {
    return false
  }
  for name in names_a {
    if !names_b.contains(name) {
      return false
    }
  }
  true
}

///|
/// Whether `units` (decoded UTF-16 code units) already occurs in
/// `seen`, comparing element-wise.
fn string_units_seen(seen : Array[Array[Int32]], units : Array[Int32]) -> Bool {
  for candidate in seen {
    if candidate.length() == units.length() {
      let mut equal = true
      let mut i = 0
      while i < units.length() {
        if candidate[i] != units[i] {
          equal = false
          break
        }
        i = i + 1
      }
      if equal {
        return true
      }
    }
  }
  false
}

///|
/// Validate one endpoint of a range pattern: a wildcard (unbounded)
/// or a literal of the same scalar family as the scrutinee (`Int`
/// literals for `Int`/`Int16`/`UInt16`/`Byte`, suffixed literals for
/// the 64-bit / `UInt` widths, `Char` literals for `Char`, `Float`
/// literals for `Float` and `Double` literals for `Double`). Mirrors
/// core, which requires constant bounds ("Bounds of range pattern
/// must be constant, named constant or wildcard"); Float/Double
/// bounds are a frontend extension (core rejects float ranges
/// outright), accepted here because the parser expresses them the
/// same way.
fn check_range_endpoint(
  pat : SubPattern,
  expected : Ty,
) -> Unit raise FrontendError {
  match pat {
    SPWild => ()
    SPFloatLit(_) =>
      match expected {
        TyFloat => ()
        _ =>
          raise FrontendError(
            "float range bound cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPDoubleLit(_) =>
      match expected {
        TyDouble => ()
        _ =>
          raise FrontendError(
            "double range bound cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPIntLit(_) =>
      match expected {
        TyInt | TyInt16 | TyUInt16 | TyByte => ()
        _ =>
          raise FrontendError(
            "integer range bound cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPInt64Lit(_) =>
      match expected {
        TyInt64 => ()
        _ =>
          raise FrontendError(
            "Int64 range bound cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPUIntLit(_) =>
      match expected {
        TyUInt => ()
        _ =>
          raise FrontendError(
            "UInt range bound cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPUInt64Lit(_) =>
      match expected {
        TyUInt64 => ()
        _ =>
          raise FrontendError(
            "UInt64 range bound cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPByteLit(_) =>
      match expected {
        TyByte => ()
        _ =>
          raise FrontendError(
            "byte range bound cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPCharLit(_) =>
      match expected {
        TyChar => ()
        _ =>
          raise FrontendError(
            "char range bound cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPBind(name) =>
      raise FrontendError(
        "range pattern bound '\{name}' must be a literal or '_' (named constants are not supported in the subset)",
      )
    _ =>
      raise FrontendError(
        "range pattern bounds must be integer, byte, char, float or double literals or '_'",
      )
  }
}

///|
fn check_pattern(
  pat : SubPattern,
  expected : Ty,
  ctx : CheckCtx,
) -> Unit raise FrontendError {
  match pat {
    SPWild | SPBind(_) => ()
    SPStringLit(_) =>
      match expected {
        TyString => ()
        _ =>
          raise FrontendError(
            "string literal pattern cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPBytesLit(_) =>
      match expected {
        TyBytes => ()
        _ =>
          raise FrontendError(
            "bytes literal pattern cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPRanged(lo, hi, _) =>
      match expected {
        TyInt
        | TyInt64
        | TyUInt
        | TyUInt64
        | TyInt16
        | TyUInt16
        | TyByte
        | TyChar
        | TyFloat
        | TyDouble => {
          check_range_endpoint(lo, expected)
          check_range_endpoint(hi, expected)
        }
        _ =>
          raise FrontendError(
            "range pattern cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPOr(branches) =>
      for branch in branches {
        check_pattern(branch, expected, ctx)
      }
    SPIntLit(value) =>
      match expected {
        TyInt | TyInt16 | TyUInt16 | TyByte => ()
        _ =>
          raise FrontendError(
            "integer literal pattern cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPInt64Lit(_) =>
      match expected {
        TyInt64 => ()
        _ =>
          raise FrontendError(
            "Int64 literal pattern cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPUIntLit(_) =>
      match expected {
        TyUInt => ()
        _ =>
          raise FrontendError(
            "UInt literal pattern cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPUInt64Lit(_) =>
      match expected {
        TyUInt64 => ()
        _ =>
          raise FrontendError(
            "UInt64 literal pattern cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPByteLit(_) =>
      match expected {
        TyByte => ()
        _ =>
          raise FrontendError(
            "byte literal pattern cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPCharLit(_) =>
      match expected {
        TyChar => ()
        _ =>
          raise FrontendError(
            "char literal pattern cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPBoolLit(_) =>
      match expected {
        TyBool => ()
        _ =>
          raise FrontendError(
            "boolean literal pattern cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPFloatLit(_) =>
      match expected {
        TyFloat => ()
        _ =>
          raise FrontendError(
            "float literal pattern cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPDoubleLit(_) =>
      match expected {
        TyDouble => ()
        _ =>
          raise FrontendError(
            "double literal pattern cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPConstr(variant, arg_pats) =>
      match expected {
        TyEnum(enum_name) => {
          let decl = match ctx.enums.get(enum_name) {
            Some(decl) => decl
            None =>
              raise FrontendError(
                "internal typecheck error: unknown enum '\{enum_name}'",
              )
          }
          let variant_decl = match find_variant(decl, variant) {
            Some(decl) => decl
            None =>
              raise FrontendError(
                "unknown variant '\{variant}' of enum '\{enum_name}'",
              )
          }
          if arg_pats.length() != variant_decl.args.length() {
            raise FrontendError(
              "variant '\{variant}' expects \{variant_decl.args.length()} argument pattern(s), got \{arg_pats.length()}",
            )
          }
          let mut j = 0
          for arg_pat in arg_pats {
            check_pattern(
              arg_pat,
              resolve_pat_ty(variant_decl.args[j], ctx),
              ctx,
            )
            j = j + 1
          }
        }
        _ =>
          raise FrontendError(
            "constructor pattern '\{variant}(...)' cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPTuple(subpats) =>
      match expected {
        TyTuple(elems) => {
          if subpats.length() != elems.length() {
            raise FrontendError(
              "tuple pattern with \{subpats.length()} element(s) cannot match a \{ty_name(expected)} scrutinee",
            )
          }
          let mut i = 0
          for subpat in subpats {
            check_pattern(subpat, elems[i], ctx)
            i = i + 1
          }
        }
        _ =>
          raise FrontendError(
            "tuple pattern cannot match a \{ty_name(expected)} scrutinee",
          )
      }
    SPArray(prefix, suffix, rest_name) =>
      match expected {
        TyArray(elem) => {
          let _ = rest_name
          for subpat in prefix {
            check_pattern(subpat, elem, ctx)
          }
          for subpat in suffix {
            check_pattern(subpat, elem, ctx)
          }
        }
        _ =>
          raise FrontendError(
            "array pattern cannot match a \{ty_name(expected)} scrutinee",
          )
      }
  }
}

///|
/// Bind the names introduced by `pat` into `env`, resolving nested
/// constructor/tuple/array patterns against `expected`. The pattern
/// must already have passed `check_pattern`; unexpected shapes are
/// internal errors.
fn bind_pattern(
  pat : SubPattern,
  expected : Ty,
  env : Map[String, Ty],
  ctx : CheckCtx,
) -> Unit raise FrontendError {
  match pat {
    SPBind(name) => env.set(name, expected)
    SPConstr(variant, arg_pats) =>
      match expected {
        TyEnum(enum_name) => {
          let decl = match ctx.enums.get(enum_name) {
            Some(decl) => decl
            None =>
              raise FrontendError(
                "internal typecheck error: unknown enum '\{enum_name}'",
              )
          }
          let variant_decl = match find_variant(decl, variant) {
            Some(decl) => decl
            None =>
              raise FrontendError(
                "internal typecheck error: unknown variant '\{variant}' of enum '\{enum_name}'",
              )
          }
          let mut j = 0
          for arg_pat in arg_pats {
            bind_pattern(
              arg_pat,
              resolve_pat_ty(variant_decl.args[j], ctx),
              env,
              ctx,
            )
            j = j + 1
          }
        }
        _ =>
          raise FrontendError(
            "internal typecheck error: constructor pattern against non-enum type",
          )
      }
    SPTuple(subpats) =>
      match expected {
        TyTuple(elems) => {
          let mut i = 0
          for subpat in subpats {
            bind_pattern(subpat, elems[i], env, ctx)
            i = i + 1
          }
        }
        _ =>
          raise FrontendError(
            "internal typecheck error: tuple pattern against non-tuple type",
          )
      }
    SPArray(prefix, suffix, rest_name) =>
      match expected {
        TyArray(elem) => {
          for subpat in prefix {
            bind_pattern(subpat, elem, env, ctx)
          }
          for subpat in suffix {
            bind_pattern(subpat, elem, env, ctx)
          }
          match rest_name {
            Some(name) => env.set(name, expected)
            None => ()
          }
        }
        _ =>
          raise FrontendError(
            "internal typecheck error: array pattern against non-array type",
          )
      }
    SPOr(branches) =>
      // Typecheck verified every branch binds the same names, so
      // binding from the first branch fixes the environment.
      bind_pattern(branches[0], expected, env, ctx)
    _ => ()
  }
}

///|
/// Whether `pat` binds any name (used for exhaustiveness reasoning
/// in match typechecking).
fn pattern_binds_name(pat : SubPattern) -> Bool {
  match pat {
    SPBind(_) => true
    SPConstr(_, arg_pats) => {
      for arg_pat in arg_pats {
        if pattern_binds_name(arg_pat) {
          return true
        }
      }
      false
    }
    SPTuple(subpats) => {
      for subpat in subpats {
        if pattern_binds_name(subpat) {
          return true
        }
      }
      false
    }
    SPArray(prefix, suffix, rest_name) =>
      match rest_name {
        Some(_) => true
        None => {
          for subpat in prefix {
            if pattern_binds_name(subpat) {
              return true
            }
          }
          for subpat in suffix {
            if pattern_binds_name(subpat) {
              return true
            }
          }
          false
        }
      }
    SPOr(branches) =>
      // All branches bind the same names (validated at check
      // time), so the first branch decides whether the pattern
      // binds anything.
      pattern_binds_name(branches[0])
    _ => false
  }
}

///|
/// Unify the types of every `break` targeting `label` (or the
/// innermost loop, for `None`) inside the already-checked `expr`
/// with the `fallthrough` type of the target itself. A target with
/// no breaks takes the fallthrough type; a target whose breaks are
/// all `Never` (no value produced) also takes the fallthrough type.
/// All other break types must be equal to each other and to the
/// fallthrough type (loose: a `Never` fallthrough does not
/// constrain the breaks, matching core, where the result type is
/// fixed by the breaks alone). Returns the unified result type.
fn unify_break_types(
  expr : TypedExpr,
  label : String?,
  fallthrough : ResTy,
  context : String,
) -> ResTy raise FrontendError {
  let break_types : Array[ResTy] = []
  collect_break_types(expr, label, break_types)
  let mut result : ResTy? = None
  for break_ty in break_types {
    match result {
      None => result = Some(break_ty)
      Some(current) =>
        if !res_eq(current, break_ty) {
          raise FrontendError(
            "\{context}: break values have incompatible types \{res_name(current)} and \{res_name(break_ty)}",
          )
        }
    }
  }
  match (result, fallthrough) {
    (Some(break_ty), ResNever) => break_ty
    (Some(break_ty), _) =>
      if res_eq(break_ty, fallthrough) {
        break_ty
      } else {
        raise FrontendError(
          "\{context}: break value of type \{res_name(break_ty)} does not match the fall-through value of type \{res_name(fallthrough)}",
        )
      }
    (None, _) => fallthrough
  }
}

///|
/// Check `expr` with an optional expected type. The expectation is
/// threaded through `let mut` right-hand sides (from the binding's
/// annotation) so that an empty array literal can take its element
/// type from the annotation instead of erroring; other expression
/// forms ignore it and are checked exactly as `check_expr_mut` does.
/// This is deliberately narrow: only the `SLetMut` annotation feeds
/// it, so no other inference changes.
fn check_expr_mut_with_expected(
  expr : SubExpr,
  env : Map[String, Ty],
  mut_env : Map[String, Ty],
  loops : Array[JumpCtx],
  sigs : Map[String, FuncSig],
  ret_ty : Ty,
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  resume_ty : Ty?,
  ctx : CheckCtx,
  expected : ResTy?,
) -> TypedExpr raise FrontendError {
  match (expr, expected) {
    (SArrayLit(elements), Some(ResArray(elem))) if elements.length() == 0 =>
      mk(TEArrayLit([]), ResArray(elem))
    (SArrayLit(elements), Some(ResFixedArray(elem))) if elements.length() == 0 =>
      mk(TEArrayLit([]), ResFixedArray(elem))
    (SArrayLit(elements), Some(ResReadOnlyArray(elem))) if elements.length() ==
      0 => mk(TEArrayLit([]), ResReadOnlyArray(elem))
    _ =>
      check_expr_mut(
        expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected,
      )
  }
}

///|
/// The resolved type of a bound Iter variable named `name` (in
/// `env` for a plain `let`, in `mut_env` for a `let mut`), or
/// `None` when the name is not a bound Iter.
fn iter_binding_ty(
  name : String,
  env : Map[String, Ty],
  mut_env : Map[String, Ty],
  ctx : CheckCtx,
) -> Ty? raise FrontendError {
  match env.get(name) {
    Some(ty) =>
      match resolve_decl_ty(ty, ctx) {
        TyIter(_) as resolved => Some(resolved)
        _ => None
      }
    None =>
      match mut_env.get(name) {
        Some(ty) =>
          match resolve_decl_ty(ty, ctx) {
            TyIter(_) as resolved => Some(resolved)
            _ => None
          }
        None => None
      }
  }
}

///|
/// `name.each(f)` on a `let mut` HashMap (the parser routes every
/// `SVar.each(f)` here; see `SHashMapEach` in `check_expr_mut`).
fn check_hashmap_each(
  name : String,
  fun : SubExpr,
  env : Map[String, Ty],
  mut_env : Map[String, Ty],
  loops : Array[JumpCtx],
  sigs : Map[String, FuncSig],
  ret_ty : Ty,
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  resume_ty : Ty?,
  ctx : CheckCtx,
  expected : ResTy?,
  in_try : Bool,
) -> TypedExpr raise FrontendError {
  let (key_ty, value_ty) = mut_map_ty(name, mut_env, "each")
  let fun_typed = check_expr_mut_try(
    fun,
    env,
    mut_env,
    loops,
    sigs,
    ret_ty,
    generic,
    records,
    seen,
    effects,
    resume_ty,
    ctx,
    Some(ResFn([key_ty, value_ty], ResUnit)),
    in_try,
  )
  match fun_typed.ty {
    ResFn(params, ret) =>
      if params.length() == 2 &&
        res_eq(params[0], key_ty) &&
        res_eq(params[1], value_ty) &&
        res_eq(ret, ResUnit) {
        mk(TEHashMapEach(name, key_ty, value_ty, fun_typed), ResUnit)
      } else {
        raise FrontendError(
          "'.each()' function must be a ( \{res_name(key_ty)}, \{res_name(value_ty)} ) -> Unit function, found \{res_name(fun_typed.ty)}",
        )
      }
    other =>
      raise FrontendError(
        "'.each()' function must be a function value, found \{res_name(other)}",
      )
  }
}

///|
/// `name.each(f)` on a bound Iter variable: the element must be a
/// 2-tuple (the degraded `Iter2` element shape); the callback is
/// checked with an expected `(X, Y) -> Unit` signature so
/// unannotated parameter types infer. `raise?` callbacks are not
/// supported, as for `SIterEach`.
fn check_bound_iter_each(
  name : String,
  fun : SubExpr,
  env : Map[String, Ty],
  mut_env : Map[String, Ty],
  loops : Array[JumpCtx],
  sigs : Map[String, FuncSig],
  ret_ty : Ty,
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  resume_ty : Ty?,
  ctx : CheckCtx,
  expected : ResTy?,
  in_try : Bool,
) -> TypedExpr raise FrontendError {
  let target_typed = check_expr_mut_try(
    SVar(name),
    env,
    mut_env,
    loops,
    sigs,
    ret_ty,
    generic,
    records,
    seen,
    effects,
    resume_ty,
    ctx,
    None,
    in_try,
  )
  let (first_ty, second_ty) = match target_typed.ty {
    ResIter(ResTuple([first, second])) => (first, second)
    ResIter(other) =>
      raise FrontendError(
        "'.each()' requires an iterator of pairs, found \{res_name(other)}",
      )
    _ =>
      raise FrontendError(
        "internal typecheck error: '.each()' receiver is not an Iter",
      )
  }
  let fun_typed = check_expr_mut_try(
    fun,
    env,
    mut_env,
    loops,
    sigs,
    ret_ty,
    generic,
    records,
    seen,
    effects,
    resume_ty,
    ctx,
    Some(ResFn([first_ty, second_ty], ResUnit)),
    in_try,
  )
  match fun_typed.ty {
    ResFn(params, ret) =>
      if params.length() == 2 &&
        res_eq(params[0], first_ty) &&
        res_eq(params[1], second_ty) &&
        res_eq(ret, ResUnit) {
        mk(TEIterEach(target_typed, fun_typed), ResUnit)
      } else {
        raise FrontendError(
          "'.each()' function must be a ( \{res_name(first_ty)}, \{res_name(second_ty)} ) -> Unit function, found \{res_name(fun_typed.ty)}",
        )
      }
    other =>
      raise FrontendError(
        "'.each()' function must be a function value, found \{res_name(other)}",
      )
  }
}

///|
/// Check an iterator-chain receiver: must be an `Iter[T]` (or
/// `ResNever` when the expression never returns).
fn check_iter_receiver(
  expr : SubExpr,
  env : Map[String, Ty],
  mut_env : Map[String, Ty],
  loops : Array[JumpCtx],
  sigs : Map[String, FuncSig],
  ret_ty : Ty,
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  resume_ty : Ty?,
  ctx : CheckCtx,
  expected : ResTy?,
  context : String,
) -> TypedExpr raise FrontendError {
  let typed = check_expr_mut(
    expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty,
    ctx, expected,
  )
  match typed.ty {
    ResIter(_) => typed
    ResNever => raise FrontendError("\{context}: expression never returns")
    other =>
      raise FrontendError(
        "\{context}: expected an Iter type, found \{res_name(other)}",
      )
  }
}

///|
/// Check an `Iter` predicate closure: `(X) -> Bool`.
fn check_iter_predicate(
  expr : SubExpr,
  env : Map[String, Ty],
  mut_env : Map[String, Ty],
  loops : Array[JumpCtx],
  sigs : Map[String, FuncSig],
  ret_ty : Ty,
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  resume_ty : Ty?,
  ctx : CheckCtx,
  expected : ResTy?,
  context : String,
  elem_ty : ResTy,
) -> TypedExpr raise FrontendError {
  let typed = check_expr_mut(
    expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty,
    ctx, expected,
  )
  match typed.ty {
    ResFn(params, ret) => {
      if params.length() != 1 ||
        !res_eq(params[0], elem_ty) ||
        !res_eq(ret, ResBool) {
        raise FrontendError(
          "\{context} must be a ( \{res_name(elem_ty)} ) -> Bool function, found \{res_name(typed.ty)}",
        )
      }
      typed
    }
    other =>
      raise FrontendError(
        "\{context} must be a function value, found \{res_name(other)}",
      )
  }
}

///|
fn check_expr_mut(
  expr : SubExpr,
  env : Map[String, Ty],
  mut_env : Map[String, Ty],
  loops : Array[JumpCtx],
  sigs : Map[String, FuncSig],
  ret_ty : Ty,
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  resume_ty : Ty?,
  ctx : CheckCtx,
  expected : ResTy?,
) -> TypedExpr raise FrontendError {
  check_expr_mut_try(
    expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty,
    ctx, expected, false,
  )
}

///|
/// Check an `SPrim` body (an inline `fn ... = "%name"` primitive
/// stub). The declared argument expressions are checked first; the
/// result type is then computed from the primitive name and the
/// argument types — never from the declared return type alone,
/// since names are reused across receivers (`%u64.shr` on `Int64`
/// is a logical shift, `%i32.lt` serves `Int32`/`Char`/`UInt16`).
/// `%identity` is the one exception: its result is the enclosing
/// return type (`ret_ty`, resolved through `ty_to_res`), because
/// core uses it for container reinterprets whose declared return
/// type differs from the argument type. Unknown names raise the
/// precise `unsupported inline primitive '%name'` diagnostic
/// (extraction already rejects them; this is defense in depth).
fn check_prim(
  name : String,
  arg_exprs : Array[SubExpr],
  ret_ty : Ty,
  env : Map[String, Ty],
  mut_env : Map[String, Ty],
  loops : Array[JumpCtx],
  sigs : Map[String, FuncSig],
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  resume_ty : Ty?,
  ctx : CheckCtx,
  expected : ResTy?,
  in_try : Bool,
) -> TypedExpr raise FrontendError {
  fn check_arg(expr : SubExpr, hint : ResTy?) -> TypedExpr raise FrontendError {
    check_expr_mut_try(
      expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty,
      ctx, hint, in_try,
    )
  }
  fn require_arity(n : Int32) -> Unit raise FrontendError {
    if arg_exprs.length() != n {
      raise FrontendError(
        "inline primitive '\{name}' takes exactly \{n} argument(s) in the subset, got \{arg_exprs.length()}",
      )
    }
  }
  fn same_int(
    a : TypedExpr,
    b : TypedExpr,
    what : String,
  ) -> Unit raise FrontendError {
    if !is_integer_ty(a.ty) {
      raise FrontendError(
        "inline primitive '\{name}' \{what}: expected an integer type, found \{res_name(a.ty)}",
      )
    }
    require_same_integer(a.ty, b.ty, name)
  }
  fn same_float(
    a : TypedExpr,
    b : TypedExpr,
    what : String,
  ) -> Unit raise FrontendError {
    if !is_float_ty(a.ty) {
      raise FrontendError(
        "inline primitive '\{name}' \{what}: expected a floating-point type, found \{res_name(a.ty)}",
      )
    }
    require_same_float(a.ty, b.ty, name)
  }
  let result = match name {
    "%identity" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      if arg.ty is ResNever {
        raise FrontendError(
          "inline primitive '\{name}': argument never returns",
        )
      }
      // The declared return type drives the result (container
      // reinterprets change the type, scalar identities keep it).
      // `ret_ty` may still mention `TyVar`s only when the enclosing
      // generic was not instantiated, which cannot happen for a
      // checked function body.
      mk(TEPrim(name, [arg]), ty_to_res(ret_ty))
    }
    "%ignore" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      mk(TEPrim(name, [arg]), ResUnit)
    }
    "%u64.mul_wide" => {
      // `#intrinsic("%u64.mul_wide")` (core `builtin/uint64.mbt` /
      // `crypto/ecdh/field_native.mbt`): the exact 128-bit product
      // of two `UInt64`s, returned as a two-field `{ lo, hi }`
      // struct. The declared return type names that struct (it is
      // a `TyNamed` until resolution); both operands must be
      // `UInt64` and the struct must be declared in the program
      // (checked by the resolution below, which turns `TyNamed`
      // into `TyStruct`).
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      if a.ty is ResNever || b.ty is ResNever {
        raise FrontendError(
          "inline primitive '\{name}': an operand never returns",
        )
      }
      if a.ty is ResUInt64 && b.ty is ResUInt64 {
        // `resolve_decl_ty` raises when the named return type is
        // not a declared struct/enum.
        let resolved = resolve_decl_ty(ret_ty, ctx)
        match resolved {
          TyStruct(_) => mk(TEPrim(name, [a, b]), ty_to_res(resolved))
          _ =>
            raise FrontendError(
              "inline primitive '\{name}' requires a struct return type, found \{ty_name(resolved)}",
            )
        }
      } else {
        raise FrontendError(
          "inline primitive '\{name}' requires UInt64 operands, found \{res_name(a.ty)} and \{res_name(b.ty)}",
        )
      }
    }
    "%println" | "%eprintln" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      if !is_show_ty(arg.ty) {
        raise FrontendError(
          "inline primitive '\{name}' only supports integer, Float, Double, Bool, String, Bytes, Array and FixedArray (of Show types) in the subset, found \{res_name(arg.ty)}",
        )
      }
      mk(TEPrim(name, [arg]), ResUnit)
    }
    "%bool_not" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResBool, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResBool)
    }
    "%bool_eq" | "%bool_compare" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      expect_res(a.ty, ResBool, "inline primitive '\{name}' first argument")
      expect_res(b.ty, ResBool, "inline primitive '\{name}' second argument")
      mk(
        TEPrim(name, [a, b]),
        if name == "%bool_eq" {
          ResBool
        } else {
          ResInt
        },
      )
    }
    "%bool_default" => {
      require_arity(0)
      mk(TEPrim(name, []), ResBool)
    }
    "%char_to_int" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResChar, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResInt)
    }
    "%char_from_int" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResInt, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResChar)
    }
    "%char_eq" | "%char_compare" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      expect_res(a.ty, ResChar, "inline primitive '\{name}' first argument")
      expect_res(b.ty, ResChar, "inline primitive '\{name}' second argument")
      mk(
        TEPrim(name, [a, b]),
        if name == "%char_eq" {
          ResBool
        } else {
          ResInt
        },
      )
    }
    "%char_default" => {
      require_arity(0)
      mk(TEPrim(name, []), ResChar)
    }
    "%byte_to_int" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResByte, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResInt)
    }
    "%byte_to_u16" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResByte, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResUInt16)
    }
    "%i32_neg" | "%i64_neg" | "%f64_neg" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      match name {
        "%i32_neg" =>
          expect_res(arg.ty, ResInt, "inline primitive '\{name}' argument")
        "%i64_neg" =>
          expect_res(arg.ty, ResInt64, "inline primitive '\{name}' argument")
        _ =>
          expect_res(arg.ty, ResDouble, "inline primitive '\{name}' argument")
      }
      mk(TEPrim(name, [arg]), arg.ty)
    }
    "%int.min" => {
      // `Int32::min(self, other)` (core `builtin/int.mbt`): the
      // smaller of two `Int32`s, both operands evaluated once.
      // Hint both operands as `Int` so plain integer literals
      // (which would otherwise infer `Int`) bind as `Int32`.
      require_arity(2)
      let a = check_arg(arg_exprs[0], Some(ResInt))
      let b = check_arg(arg_exprs[1], Some(ResInt))
      expect_res(a.ty, ResInt, "inline primitive '\{name}' first argument")
      expect_res(b.ty, ResInt, "inline primitive '\{name}' second argument")
      mk(TEPrim(name, [a, b]), ResInt)
    }
    "%i32_add" | "%i64_add" | "%f64_add" | "%u32.add" | "%u64.add" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      if name == "%f64_add" {
        same_float(a, b, "operands")
      } else {
        same_int(a, b, "operands")
      }
      mk(TEPrim(name, [a, b]), a.ty)
    }
    "%i32_sub" | "%i64_sub" | "%f64_sub" | "%u32.sub" | "%u64.sub" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      if name == "%f64_sub" {
        same_float(a, b, "operands")
      } else {
        same_int(a, b, "operands")
      }
      mk(TEPrim(name, [a, b]), a.ty)
    }
    "%i32_mul" | "%i64_mul" | "%f64_mul" | "%u32.mul" | "%u64.mul" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      if name == "%f64_mul" {
        same_float(a, b, "operands")
      } else {
        same_int(a, b, "operands")
      }
      mk(TEPrim(name, [a, b]), a.ty)
    }
    "%i32_div" | "%i64_div" | "%f64_div" | "%u32.div" | "%u64.div" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      if name == "%f64_div" {
        same_float(a, b, "operands")
      } else {
        same_int(a, b, "operands")
      }
      mk(TEPrim(name, [a, b]), a.ty)
    }
    "%i32_mod" | "%i64_mod" | "%u32.mod" | "%u64.mod" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      same_int(a, b, "operands")
      mk(TEPrim(name, [a, b]), a.ty)
    }
    "%i32_lnot" | "%i64_lnot" | "%u32.bitnot" | "%u64.bitnot" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      if !is_integer_ty(arg.ty) {
        raise FrontendError(
          "inline primitive '\{name}' argument: expected an integer type, found \{res_name(arg.ty)}",
        )
      }
      mk(TEPrim(name, [arg]), arg.ty)
    }
    "%i32_land" | "%i64_land" | "%u32.bitand" | "%u64.bitand" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      same_int(a, b, "operands")
      mk(TEPrim(name, [a, b]), a.ty)
    }
    "%i32_lor" | "%i64_lor" | "%u32.bitor" | "%u64.bitor" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      same_int(a, b, "operands")
      mk(TEPrim(name, [a, b]), a.ty)
    }
    "%i32_lxor" | "%i64_lxor" | "%u32.bitxor" | "%u64.bitxor" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      same_int(a, b, "operands")
      mk(TEPrim(name, [a, b]), a.ty)
    }
    "%i32_shl" | "%i64_shl" | "%u32.shl" | "%u64.shl" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      if !is_integer_ty(a.ty) {
        raise FrontendError(
          "inline primitive '\{name}' left operand: expected an integer type, found \{res_name(a.ty)}",
        )
      }
      require_shift_amount(b.ty, name)
      mk(TEPrim(name, [a, b]), a.ty)
    }
    // `%i64_shr` is arithmetic on `Int64`; `%u64.shr` is logical
    // on `UInt64` *and* on `Int64` (core's `Int64::lsr` spells it
    // with `%u64.shr`). The result type is the left operand's type;
    // lowering picks AShr/LShr from the result type and the name.
    "%i32_shr" | "%i64_shr" | "%u32.shr" | "%u64.shr" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      if !is_integer_ty(a.ty) {
        raise FrontendError(
          "inline primitive '\{name}' left operand: expected an integer type, found \{res_name(a.ty)}",
        )
      }
      require_shift_amount(b.ty, name)
      mk(TEPrim(name, [a, b]), a.ty)
    }
    "%i32_ctz" | "%i64_ctz" | "%u32.ctz" | "%u64.ctz" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      if !is_integer_ty(arg.ty) {
        raise FrontendError(
          "inline primitive '\{name}' argument: expected an integer type, found \{res_name(arg.ty)}",
        )
      }
      mk(TEPrim(name, [arg]), ResInt)
    }
    "%i32_clz" | "%i64_clz" | "%u32.clz" | "%u64.clz" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      if !is_integer_ty(arg.ty) {
        raise FrontendError(
          "inline primitive '\{name}' argument: expected an integer type, found \{res_name(arg.ty)}",
        )
      }
      mk(TEPrim(name, [arg]), ResInt)
    }
    "%i32_popcnt" | "%i64_popcnt" | "%u32.popcnt" | "%u64.popcnt" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      if !is_integer_ty(arg.ty) {
        raise FrontendError(
          "inline primitive '\{name}' argument: expected an integer type, found \{res_name(arg.ty)}",
        )
      }
      mk(TEPrim(name, [arg]), ResInt)
    }
    "%i32_eq" | "%i64_eq" | "%u32.eq" | "%u64.eq" | "%f64_eq" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      if name == "%f64_eq" {
        same_float(a, b, "operands")
      } else {
        same_int(a, b, "operands")
      }
      mk(TEPrim(name, [a, b]), ResBool)
    }
    "%i32_ne" | "%i64_ne" | "%u32.ne" | "%u64.ne" | "%f64_ne" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      if name == "%f64_ne" {
        same_float(a, b, "operands")
      } else {
        same_int(a, b, "operands")
      }
      mk(TEPrim(name, [a, b]), ResBool)
    }
    "%i32_compare"
    | "%i64_compare"
    | "%u32.compare"
    | "%u64.compare"
    | "%f64_compare"
    | "%char_compare" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      match name {
        "%f64_compare" => same_float(a, b, "operands")
        "%char_compare" => {
          expect_res(a.ty, ResChar, "inline primitive '\{name}' first argument")
          expect_res(
            b.ty,
            ResChar,
            "inline primitive '\{name}' second argument",
          )
        }
        _ => same_int(a, b, "operands")
      }
      mk(TEPrim(name, [a, b]), ResInt)
    }
    "%i32.lt" | "%i32.le" | "%i32.gt" | "%i32.ge" => {
      // Shared by `Int32`, `Char` and `UInt16` impls: signedness
      // comes from the argument type at lowering.
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      if res_eq(a.ty, ResChar) {
        expect_res(b.ty, ResChar, "inline primitive '\{name}' second argument")
      } else if res_eq(a.ty, ResUInt16) {
        expect_res(
          b.ty,
          ResUInt16,
          "inline primitive '\{name}' second argument",
        )
      } else {
        same_int(a, b, "operands")
      }
      mk(TEPrim(name, [a, b]), ResBool)
    }
    "%i64.lt" | "%i64.le" | "%i64.gt" | "%i64.ge" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      same_int(a, b, "operands")
      mk(TEPrim(name, [a, b]), ResBool)
    }
    "%u32.lt" | "%u32.le" | "%u32.gt" | "%u32.ge" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      same_int(a, b, "operands")
      mk(TEPrim(name, [a, b]), ResBool)
    }
    "%u64.lt" | "%u64.le" | "%u64.gt" | "%u64.ge" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      same_int(a, b, "operands")
      mk(TEPrim(name, [a, b]), ResBool)
    }
    "%f64.lt" | "%f64.le" | "%f64.gt" | "%f64.ge" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      same_float(a, b, "operands")
      mk(TEPrim(name, [a, b]), ResBool)
    }
    "%i32_is_pos" | "%i32_is_neg" | "%i32_is_non_pos" | "%i32_is_non_neg" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResInt, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResBool)
    }
    "%i32_default" => {
      require_arity(0)
      mk(TEPrim(name, []), ResInt)
    }
    "%i64_default" => {
      require_arity(0)
      mk(TEPrim(name, []), ResInt64)
    }
    "%f64_default" => {
      require_arity(0)
      mk(TEPrim(name, []), ResDouble)
    }
    "%i32_to_f64" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResInt, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResDouble)
    }
    "%i32_to_i64" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResInt, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResInt64)
    }
    "%i32_to_byte" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResInt, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResByte)
    }
    "%i32_to_u16" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResInt, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResUInt16)
    }
    "%i32.to_u32_reinterpret" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResInt, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResUInt)
    }
    "%i64_to_i32" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResInt64, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResInt)
    }
    "%i64_to_f64" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResInt64, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResDouble)
    }
    "%i64_to_f64_reinterpret" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      if !res_eq(arg.ty, ResInt64) && !res_eq(arg.ty, ResUInt64) {
        raise FrontendError(
          "inline primitive '\{name}' argument: expected Int64 or UInt64, found \{res_name(arg.ty)}",
        )
      }
      mk(TEPrim(name, [arg]), ResDouble)
    }
    "%i64_to_byte" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResInt64, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResByte)
    }
    "%i64_to_u16" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResInt64, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResUInt16)
    }
    "%i64.to_u64_reinterpret" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResInt64, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResUInt64)
    }
    "%u64.to_i64_reinterpret" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResUInt64, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResInt64)
    }
    "%u64.to_f64" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResUInt64, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResDouble)
    }
    "%u64.to_i32" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResUInt64, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResInt)
    }
    "%u64.to_u32" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResUInt64, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResUInt)
    }
    "%u32.to_u64" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResUInt, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResUInt64)
    }
    "%u32.to_f64" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResUInt, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResDouble)
    }
    "%u32.to_i32_reinterpret" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResUInt, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResInt)
    }
    "%u16_to_i32" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResUInt16, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResInt)
    }
    "%u16_to_byte" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResUInt16, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResByte)
    }
    "%u16_to_i64" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResUInt16, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResInt64)
    }
    "%f64.abs" | "%f64_sqrt" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResDouble, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResDouble)
    }
    "%f64.is_nan" => {
      // `Double::is_nan` (core `double.mbt`): a value is NaN iff
      // it is unordered with itself. Lowering emits a single
      // `fcmp une` on the receiver, so the operand is evaluated
      // exactly once.
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResDouble, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResBool)
    }
    "%f64_to_i32" | "%f64_to_i32_saturate" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResDouble, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResInt)
    }
    "%f64_to_i64" | "%f64_to_i64_saturate" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResDouble, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResInt64)
    }
    "%f64.to_u32" | "%f64.to_u32_saturate" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResDouble, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResUInt)
    }
    "%f64.to_u64" | "%f64.to_u64_saturate" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResDouble, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResUInt64)
    }
    "%f64_to_i64_reinterpret" => {
      // Shared by `Double::reinterpret_as_i64` (Int64) and
      // `Double::reinterpret_as_u64` (UInt64): dispatch on the
      // declared return type.
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResDouble, "inline primitive '\{name}' argument")
      let declared = match ret_ty {
        TyInt64 => ResInt64
        TyUInt64 => ResUInt64
        other =>
          raise FrontendError(
            "inline primitive '\{name}' must be declared with return type Int64 or UInt64, found \{ty_name(other)}",
          )
      }
      mk(TEPrim(name, [arg]), declared)
    }
    "%bytes_get" | "%bytes.unsafe_get" => {
      require_arity(2)
      let target = check_arg(arg_exprs[0], None)
      let index = check_arg(arg_exprs[1], None)
      expect_res(target.ty, ResBytes, "inline primitive '\{name}' target")
      require_int(index.ty, "inline primitive '\{name}' index")
      mk(TEPrim(name, [target, index]), ResByte)
    }
    "%bytes_length" => {
      require_arity(1)
      let target = check_arg(arg_exprs[0], None)
      expect_res(target.ty, ResBytes, "inline primitive '\{name}' target")
      mk(TEPrim(name, [target]), ResInt)
    }
    "%bytes_make" => {
      require_arity(2)
      let len = check_arg(arg_exprs[0], None)
      let init = check_arg(arg_exprs[1], None)
      require_int(len.ty, "inline primitive '\{name}' length")
      expect_res(init.ty, ResByte, "inline primitive '\{name}' initial value")
      mk(TEPrim(name, [len, init]), ResBytes)
    }
    "%bytes.equal" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      expect_res(a.ty, ResBytes, "inline primitive '\{name}' first argument")
      expect_res(b.ty, ResBytes, "inline primitive '\{name}' second argument")
      mk(TEPrim(name, [a, b]), ResBool)
    }
    "%bytesview.bytes" => {
      require_arity(1)
      let target = check_arg(arg_exprs[0], None)
      expect_res(target.ty, ResBytesView, "inline primitive '\{name}' target")
      mk(TEPrim(name, [target]), ResBytes)
    }
    "%bytesview.start" => {
      require_arity(1)
      let target = check_arg(arg_exprs[0], None)
      expect_res(target.ty, ResBytesView, "inline primitive '\{name}' target")
      mk(TEPrim(name, [target]), ResInt)
    }
    "%bytesview.end" => {
      require_arity(1)
      let target = check_arg(arg_exprs[0], None)
      expect_res(target.ty, ResBytesView, "inline primitive '\{name}' target")
      mk(TEPrim(name, [target]), ResInt)
    }
    "%bytesview.make_view" => {
      // `Bytes::unsafe_view`: the fresh view transfers the
      // receiver's owned reference into field 0; bounds are
      // absolute (relative to the Bytes start), unlike
      // `BytesView::unsafe_view` whose bounds are relative to the
      // current window.
      require_arity(3)
      let target = check_arg(arg_exprs[0], None)
      let start = check_arg(arg_exprs[1], None)
      let end = check_arg(arg_exprs[2], None)
      expect_res(target.ty, ResBytes, "inline primitive '\{name}' target")
      require_int(start.ty, "inline primitive '\{name}' start")
      require_int(end.ty, "inline primitive '\{name}' end")
      mk(TEPrim(name, [target, start, end]), ResBytesView)
    }
    "%string_length" => {
      require_arity(1)
      let target = check_arg(arg_exprs[0], None)
      expect_res(target.ty, ResString, "inline primitive '\{name}' target")
      mk(TEPrim(name, [target]), ResInt)
    }
    "%string_get" | "%string.unsafe_get" => {
      require_arity(2)
      let target = check_arg(arg_exprs[0], None)
      let index = check_arg(arg_exprs[1], None)
      expect_res(target.ty, ResString, "inline primitive '\{name}' target")
      require_int(index.ty, "inline primitive '\{name}' index")
      // `unsafe_charcode_at` spells the result `Int32`; `at` and
      // `unsafe_get` spell `UInt16`. The declared return type
      // drives the result (both are i32 containers; UInt16 results
      // are masked at lowering through the declared type).
      let declared = match ret_ty {
        TyUInt16 => ResUInt16
        _ => ResInt
      }
      mk(TEPrim(name, [target, index]), declared)
    }
    "%string_add" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      expect_res(a.ty, ResString, "inline primitive '\{name}' first argument")
      expect_res(b.ty, ResString, "inline primitive '\{name}' second argument")
      mk(TEPrim(name, [a, b]), ResString)
    }
    "%string_eq" => {
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      expect_res(a.ty, ResString, "inline primitive '\{name}' first argument")
      expect_res(b.ty, ResString, "inline primitive '\{name}' second argument")
      mk(TEPrim(name, [a, b]), ResBool)
    }
    "%fixedarray.get" | "%fixedarray.unsafe_get" => {
      require_arity(2)
      let target = check_arg(arg_exprs[0], None)
      let index = check_arg(arg_exprs[1], None)
      let elem = match target.ty {
        ResFixedArray(elem) | ResUninitializedArray(elem) => elem
        ResNever =>
          raise FrontendError(
            "inline primitive '\{name}' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "inline primitive '\{name}' target: expected FixedArray or UninitializedArray, found \{res_name(other)}",
          )
      }
      require_int(index.ty, "inline primitive '\{name}' index")
      mk(TEPrim(name, [target, index]), elem)
    }
    "%fixedarray.set" | "%fixedarray.unsafe_set" => {
      require_arity(3)
      let target = check_arg(arg_exprs[0], None)
      let index = check_arg(arg_exprs[1], None)
      let elem = match target.ty {
        ResFixedArray(elem) | ResUninitializedArray(elem) => elem
        ResNever =>
          raise FrontendError(
            "inline primitive '\{name}' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "inline primitive '\{name}' target: expected FixedArray or UninitializedArray, found \{res_name(other)}",
          )
      }
      require_int(index.ty, "inline primitive '\{name}' index")
      let value = check_arg(arg_exprs[2], Some(elem))
      expect_res(value.ty, elem, "inline primitive '\{name}' value")
      mk(TEPrim(name, [target, index, value]), ResUnit)
    }
    "%fixedarray.length" => {
      require_arity(1)
      let target = check_arg(arg_exprs[0], None)
      match target.ty {
        ResFixedArray(_) | ResUninitializedArray(_) => ()
        ResNever =>
          raise FrontendError(
            "inline primitive '\{name}' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "inline primitive '\{name}' target: expected FixedArray or UninitializedArray, found \{res_name(other)}",
          )
      }
      mk(TEPrim(name, [target]), ResInt)
    }
    "%fixedarray.make" => {
      require_arity(2)
      let len = check_arg(arg_exprs[0], None)
      require_int(len.ty, "inline primitive '\{name}' length")
      // The element type comes from the declared return type
      // (`FixedArray::make` is generic over T).
      let elem = match ret_ty {
        TyFixedArray(elem) => ty_to_res(elem)
        other =>
          raise FrontendError(
            "inline primitive '\{name}' must be declared with return type FixedArray[T], found \{ty_name(other)}",
          )
      }
      let init = check_arg(arg_exprs[1], Some(elem))
      expect_res(init.ty, elem, "inline primitive '\{name}' initial value")
      mk(TEPrim(name, [len, init]), ResFixedArray(elem))
    }
    "%fixedarray.make_uninit" => {
      require_arity(1)
      let len = check_arg(arg_exprs[0], None)
      require_int(len.ty, "inline primitive '\{name}' length")
      let elem = match ret_ty {
        TyUninitializedArray(elem) => ty_to_res(elem)
        other =>
          raise FrontendError(
            "inline primitive '\{name}' must be declared with return type UninitializedArray[T], found \{ty_name(other)}",
          )
      }
      mk(TEPrim(name, [len]), ResUninitializedArray(elem))
    }
    "%arrayview.buf" => {
      require_arity(1)
      let target = check_arg(arg_exprs[0], None)
      let elem = match target.ty {
        ResArrayView(elem) | ResMutArrayView(elem) => elem
        ResNever =>
          raise FrontendError(
            "inline primitive '\{name}' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "inline primitive '\{name}' target: expected ArrayView or MutArrayView, found \{res_name(other)}",
          )
      }
      mk(TEPrim(name, [target]), ResUninitializedArray(elem))
    }
    "%arrayview.start" | "%arrayview.end" => {
      require_arity(1)
      let target = check_arg(arg_exprs[0], None)
      match target.ty {
        ResArrayView(_) | ResMutArrayView(_) => ()
        ResNever =>
          raise FrontendError(
            "inline primitive '\{name}' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "inline primitive '\{name}' target: expected ArrayView or MutArrayView, found \{res_name(other)}",
          )
      }
      mk(TEPrim(name, [target]), ResInt)
    }
    "%arrayview.make_view" => {
      // Four receivers, two return kinds: `FixedArray` /
      // `ReadOnlyArray` / `UninitializedArray` / `Array` receivers
      // build an `ArrayView[T]` (transferring the container's
      // owned reference); an `UninitializedArray` receiver with
      // return type `MutArrayView[T]` builds a writable view.
      require_arity(3)
      let target = check_arg(arg_exprs[0], None)
      let start = check_arg(arg_exprs[1], None)
      let end = check_arg(arg_exprs[2], None)
      require_int(start.ty, "inline primitive '\{name}' start")
      require_int(end.ty, "inline primitive '\{name}' end")
      let elem = match target.ty {
        ResFixedArray(elem)
        | ResReadOnlyArray(elem)
        | ResUninitializedArray(elem)
        | ResArray(elem) => elem
        ResNever =>
          raise FrontendError(
            "inline primitive '\{name}' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "inline primitive '\{name}' target: expected FixedArray, ReadOnlyArray, UninitializedArray or Array, found \{res_name(other)}",
          )
      }
      let result = match ret_ty {
        TyMutArrayView(_) => ResMutArrayView(elem)
        _ => ResArrayView(elem)
      }
      mk(TEPrim(name, [target, start, end]), result)
    }
    "%stringview.str" => {
      require_arity(1)
      let target = check_arg(arg_exprs[0], None)
      expect_res(target.ty, ResStringView, "inline primitive '\{name}' target")
      mk(TEPrim(name, [target]), ResString)
    }
    "%stringview.start" | "%stringview.end" => {
      require_arity(1)
      let target = check_arg(arg_exprs[0], None)
      expect_res(target.ty, ResStringView, "inline primitive '\{name}' target")
      mk(TEPrim(name, [target]), ResInt)
    }
    "%stringview.make" => {
      require_arity(3)
      let target = check_arg(arg_exprs[0], None)
      let start = check_arg(arg_exprs[1], None)
      let end = check_arg(arg_exprs[2], None)
      expect_res(target.ty, ResString, "inline primitive '\{name}' target")
      require_int(start.ty, "inline primitive '\{name}' start")
      require_int(end.ty, "inline primitive '\{name}' end")
      mk(TEPrim(name, [target, start, end]), ResStringView)
    }
    "%v128.make" => {
      require_arity(2)
      let lo = check_arg(arg_exprs[0], None)
      let hi = check_arg(arg_exprs[1], None)
      expect_res(lo.ty, ResUInt64, "inline primitive '\{name}' lo argument")
      expect_res(hi.ty, ResUInt64, "inline primitive '\{name}' hi argument")
      mk(TEPrim(name, [lo, hi]), ResV128)
    }
    "%v128.lo" | "%v128.hi" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResV128, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResUInt64)
    }
    "%refeq" => {
      // `physical_equal`: identity for heap objects (pointer
      // equality), value equality for scalars. The generic is
      // instantiated, so both arguments have one concrete `ResTy`.
      require_arity(2)
      let a = check_arg(arg_exprs[0], None)
      let b = check_arg(arg_exprs[1], None)
      if !res_eq(a.ty, b.ty) {
        raise FrontendError(
          "inline primitive '\{name}' arguments must have the same type, found \{res_name(a.ty)} and \{res_name(b.ty)}",
        )
      }
      mk(TEPrim(name, [a, b]), ResBool)
    }
    "%string.unsafe_from_uint16_fixedarray" => {
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      match arg.ty {
        ResFixedArray(ResUInt16) => mk(TEPrim(name, [arg]), ResString)
        other =>
          raise FrontendError(
            "inline primitive '\{name}' expects a FixedArray[UInt16], found \{res_name(other)}",
          )
      }
    }
    "%abort" => {
      // Never-returning: aborts after printing the message. The
      // generic `fn[T] abort(msg : String) -> T` is instantiated at
      // each call site; `ResNever` unifies with any declared return
      // type (`expect_function_result` / `loose_unify`).
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      if arg.ty is ResNever {
        raise FrontendError(
          "inline primitive '\{name}': argument never returns",
        )
      }
      expect_res(arg.ty, ResString, "inline primitive '\{name}' message")
      mk(TEPrim(name, [arg]), ResNever)
    }
    "%panic" => {
      require_arity(0)
      mk(TEPrim(name, []), ResNever)
    }
    "%unsafe_is_unique_ref" => {
      // Borrows the reference without retaining it: only a counted
      // heap-object type has a refcount to query. Scalars (including
      // `Unit` / `ResNever`) are rejected instead of dereferencing
      // a non-pointer value.
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      if !is_counted_ty(arg.ty) {
        raise FrontendError(
          "inline primitive '\{name}' expects a counted heap-object type, found \{res_name(arg.ty)}",
        )
      }
      mk(TEPrim(name, [arg]), ResBool)
    }
    "%error.to_string" => {
      // `Error` is an opaque placeholder (`TyError`): the runtime
      // value carries no readable payload, so lowering returns a
      // fixed placeholder string. The signature is the acceptance
      // target here, not payload fidelity.
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResError, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResString)
    }
    "%loc_to_string" => {
      // `SourceLoc` is an opaque placeholder (`TySourceLoc`): the
      // frontend has no compiler-injected location values, so
      // lowering returns a fixed placeholder string. The
      // signature is the acceptance target here, not payload
      // fidelity.
      require_arity(1)
      let arg = check_arg(arg_exprs[0], None)
      expect_res(arg.ty, ResSourceLoc, "inline primitive '\{name}' argument")
      mk(TEPrim(name, [arg]), ResString)
    }
    _ =>
      raise FrontendError(
        "unsupported inline primitive '\{name}' in the subset",
      )
  }
  result
}

///|
/// Like `check_expr_mut`, with `in_try` recording whether the
/// current expression is lexically inside a `try` body (the
/// innermost enclosing `try` is the one that catches `raise` /
/// fallible `parse_*` failures). A `STry` checks its body with
/// `in_try = true` and its catch handlers with the *outer* value;
/// every other construct forwards `in_try` unchanged. The public
/// entry points call `check_expr_mut` (top level: `in_try = false`);
/// only the `STry` arm and the `SUserRaise` / `SCall` / `SParse*`
/// arms consult it.
fn check_expr_mut_try(
  expr : SubExpr,
  env : Map[String, Ty],
  mut_env : Map[String, Ty],
  loops : Array[JumpCtx],
  sigs : Map[String, FuncSig],
  ret_ty : Ty,
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  resume_ty : Ty?,
  ctx : CheckCtx,
  expected : ResTy?,
  in_try : Bool,
) -> TypedExpr raise FrontendError {
  match expr {
    SIntLit(value) =>
      // A plain literal in an `Int16`/`UInt16` context truncates to
      // 16 bits (core `Int16::from_int` / `UInt16` from-Int) and in a
      // `Byte` context to 8 bits (core `Int32::to_byte`); every other
      // context keeps the plain `Int` typing.
      match trunc16_literal(value, expected) {
        Some(truncated) =>
          mk(
            TEIntLit(truncated),
            match expected {
              Some(ResInt16) => ResInt16
              _ => ResUInt16
            },
          )
        None =>
          match trunc8_literal(value, expected) {
            Some(truncated) => mk(TEByteLit(truncated), ResByte)
            None =>
              match expected {
                // A plain literal in a `UInt` context converts to
                // `UInt32` (core's from-Int conversion), so
                // `0x27D4EB2F : UInt32` keeps its bit pattern.
                Some(ResUInt) => mk(TEUIntLit(value.to_uint()), ResUInt)
                // A plain literal in a `UInt64`/`Int64` context
                // widens (core's from-Int conversion), so an
                // ascribed `(0 : UInt64)` keeps its type.
                Some(ResUInt64) => mk(TEUInt64Lit(value.to_uint64()), ResUInt64)
                Some(ResInt64) => mk(TEInt64Lit(value.to_int64()), ResInt64)
                // A plain literal in a float context converts to
                // that float (the C6 comparison rewrite).
                Some(ResFloat) =>
                  mk(
                    TEFloatLit(Float::from_double(value.to_double())),
                    ResFloat,
                  )
                Some(ResDouble) => mk(TEDoubleLit(value.to_double()), ResDouble)
                _ => mk(TEIntLit(value), ResInt)
              }
          }
      }
    SIntWideLit(_) | SIntOverflowLit | SIntUInt64Lit(_) =>
      match expected {
        // A wide literal in a float context is the integer value
        // converted to that float (the C6 comparison rewrite).
        Some(ResFloat) =>
          mk(
            TEFloatLit(Float::from_double(int_literal_to_double(expr))),
            ResFloat,
          )
        Some(ResDouble) =>
          mk(TEDoubleLit(int_literal_to_double(expr)), ResDouble)
        _ => narrow_wide_literal(expr, expected)
      }
    SInt64Lit(value) =>
      match expected {
        Some(ResFloat) =>
          mk(TEFloatLit(Float::from_double(value.to_double())), ResFloat)
        Some(ResDouble) => mk(TEDoubleLit(value.to_double()), ResDouble)
        _ => mk(TEInt64Lit(value), ResInt64)
      }
    SUIntLit(value) =>
      match expected {
        Some(ResFloat) =>
          mk(TEFloatLit(Float::from_double(value.to_double())), ResFloat)
        Some(ResDouble) => mk(TEDoubleLit(value.to_double()), ResDouble)
        _ => mk(TEUIntLit(value), ResUInt)
      }
    SUInt64Lit(value) =>
      match expected {
        Some(ResFloat) =>
          mk(TEFloatLit(Float::from_double(value.to_double())), ResFloat)
        Some(ResDouble) => mk(TEDoubleLit(value.to_double()), ResDouble)
        _ => mk(TEUInt64Lit(value), ResUInt64)
      }
    SUIntLit(value) => mk(TEUIntLit(value), ResUInt)
    SUInt64Lit(value) => mk(TEUInt64Lit(value), ResUInt64)
    SFloatLit(value) => mk(TEFloatLit(value), ResFloat)
    // A plain decimal literal in a `Float` context is rounded to
    // `Float` (core has no separate Float literal syntax besides the
    // `F` suffix); every other context keeps `Double`.
    SDoubleLit(value) =>
      match expected {
        Some(ResFloat) => mk(TEFloatLit(Float::from_double(value)), ResFloat)
        _ => mk(TEDoubleLit(value), ResDouble)
      }
    SByteLit(value) => mk(TEByteLit(value), ResByte)
    SCharLit(value) => mk(TECharLit(value), ResChar)
    SBytesLit(bytes) => mk(TEBytesLit(bytes), ResBytes)
    SBoolLit(value) => mk(TEBoolLit(value), ResBool)
    SUnitLit => mk(TEUnitLit, ResUnit)
    SVar(name) =>
      match env.get(name) {
        Some(ty) => {
          let typed = mk(TEVar(name), ty_to_res(ty))
          // Core's implicit `String` -> `StringView` coercion: a
          // `String` value in a `StringView` expected position
          // (the `impl ToStringView for String` body `self`)
          // becomes a whole-string view, taking ownership of the
          // fresh owned reference.
          match (typed.ty, expected) {
            (ResString, Some(ResStringView)) =>
              mk(TEStringToView(typed), ResStringView)
            _ => typed
          }
        }
        None =>
          match ctx.consts.get(name) {
            Some(decl) =>
              match decl.init {
                Some(_) =>
                  // Degraded top-level `let`: a read loads the
                  // global variable initialized once by
                  // `mb_init_top_lets()` (see `lower_top_lets`).
                  // The initializer was checked in `check_program`;
                  // here the read takes the declared type.
                  mk(TEVar(name), ty_to_res(resolve_decl_ty(decl.ty, ctx)))
                None => {
                  // Top-level constant: fold to its initializer
                  // literal. The initializer was folded to a literal
                  // SubExpr at extraction time and its declared type
                  // was validated in `check_program`; here we simply
                  // re-check the literal against the declared type.
                  let folded = check_expr_mut_try(
                    decl.value,
                    env,
                    mut_env,
                    loops,
                    sigs,
                    ret_ty,
                    generic,
                    records,
                    seen,
                    effects,
                    resume_ty,
                    ctx,
                    Some(ty_to_res(resolve_decl_ty(decl.ty, ctx))),
                    in_try,
                  )
                  match folded.ty {
                    ResNever =>
                      raise FrontendError("constant '\{name}' has type Never")
                    _ => folded
                  }
                }
              }
            None => {
              if sigs.contains(name) {
                raise FrontendError(
                  "function '\{name}' is used as a value; use 'fn name' passed through a closure literal instead",
                )
              }
              raise FrontendError("unknown variable '\{name}'")
            }
          }
      }
    SCall(name, arguments) => {
      // A bare name that is not a top-level function may be a local
      // function value (e.g. `let add = make_adder(10); add(5)`); the
      // extractor cannot tell the difference, so fall back to a
      // function-value call when the name is a bound variable.
      // A local function value shadows a top-level function of the
      // same name (e.g. `let bump = () => ...` vs `fn bump(n : Int)`).
      match env.get(name) {
        Some(TyFn(_, _)) =>
          return check_expr_mut_try(
            SCallExpr(SVar(name), arguments),
            env,
            mut_env,
            loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            expected,
            in_try,
          )
        _ => ()
      }
      let raw_sig = match sigs.get(name) {
        Some(sig) => sig
        None =>
          match env.get(name) {
            Some(_) => raise FrontendError("unknown function '\{name}' in call")
            None => raise FrontendError("unknown function '\{name}' in call")
          }
      }
      // A function declared with `raise Failure` may raise; its
      // calls are only allowed inside a `try` body, which catches
      // the failure. (The subset has no cross-function error
      // propagation: a raising callee must be called under a `try`.)
      match raw_sig.err_ty {
        Some(_) =>
          if !in_try {
            raise FrontendError(
              "call to '\{name}' can raise 'Failure'; call it inside a 'try' block or a function declared with 'raise' in the subset",
            )
          }
        None => ()
      }
      // A callee with `Optional` / `QuestionOptional` parameters
      // may be called positionally with fewer arguments: the
      // missing trailing parameters are filled with their
      // defaults / `None` by `resolve_labelled_args`. (Extraction
      // only builds `SLabelledCall` when a labelled argument is
      // present; a plain `scaled(21)` stays an `SCall`.)
      if has_optional_param(raw_sig) && raw_sig.type_params.length() == 0 {
        let ordered = resolve_labelled_args(
          raw_sig.param_names,
          raw_sig,
          arguments,
          [],
          name,
          false,
        )
        let typed_args = check_resolved_labelled_args(
          ordered, raw_sig, env, mut_env, loops, sigs, ret_ty, generic, records,
          seen, effects, resume_ty, ctx, in_try, name,
        )
        mk(TECall(name, typed_args), ty_to_res(raw_sig.ret))
      } else {
        if arguments.length() != raw_sig.params.length() {
          raise FrontendError(
            "call to '\{name}' expects \{raw_sig.params.length()} argument(s), got \{arguments.length()}",
          )
        }
        if raw_sig.type_params.length() == 0 {
          let sig = raw_sig
          let typed_args : Array[TypedExpr] = []
          let mut index = 0
          for arg in arguments {
            let typed = check_expr_mut_try(
              arg,
              env,
              mut_env,
              loops,
              sigs,
              ret_ty,
              generic,
              records,
              seen,
              effects,
              resume_ty,
              ctx,
              Some(ty_to_res(sig.params[index])),
              in_try,
            )
            expect_strict(
              typed.ty,
              sig.params[index],
              "argument \{index + 1} of call to '\{name}'",
            )
            typed_args.push(typed)
            index = index + 1
          }
          mk(TECall(name, typed_args), ty_to_res(sig.ret))
        } else {
          // Generic call: typecheck arguments, unify their concrete
          // types against the parameter patterns, then instantiate.
          // Arguments are checked left to right, so an argument
          // checked after a binding argument (e.g. a closure
          // callback whose parameter type is the callee's `T`) sees
          // the bindings made so far: substitute them into the
          // declared parameter type and pass it as the `expected`
          // hint, letting `SClosure` fill unannotated parameters
          // from it. A parameter still mentioning an unbound
          // variable cannot be converted to a `ResTy`; fall back
          // to the enclosing hint.
          let bindings : Map[String, Ty] = Map([])
          let typed_args : Array[TypedExpr] = []
          let mut index = 0
          for arg in arguments {
            // Substitute the bindings made so far, then convert
            // the parameter type to a `ResTy` hint for the
            // argument. A still-unbound type variable in a
            // function-type parameter (`(T) -> K` with `T` bound
            // and `K` not) is left as `UNANNOTATED_PARAM` so the
            // closure's parameter can still fill from the bound
            // part; `unify_ty` against the checked argument then
            // binds the rest. A non-function parameter with an
            // unbound variable cannot hint at all.
            let substituted = subst_ty(
              raw_sig.params[index],
              raw_sig.type_params,
              partial_bindings_values(raw_sig.type_params, bindings),
            )
            let param_hint : ResTy? = match substituted {
              TyFn(param_tys, ret) => {
                let hint_params : Array[ResTy] = []
                let mut hint_ok = true
                for param_ty in param_tys {
                  let converted : ResTy? = Some(ty_to_res(param_ty)) catch {
                    _ => None
                  }
                  match converted {
                    Some(res) => hint_params.push(res)
                    None => hint_ok = false
                  }
                }
                // The return type may still mention an unbound
                // variable (`K` in `(T) -> K`); the closure
                // infers its return from the body, so a `Unit`
                // placeholder hint is harmless there.
                match hint_ok {
                  true => {
                    let ret_res : ResTy = ty_to_res(ret) catch { _ => ResUnit }
                    Some(ResFn(hint_params, ret_res))
                  }
                  false => expected
                }
              }
              _ =>
                match ty_contains_var(substituted) {
                  true => expected
                  false => {
                    let converted : ResTy? = Some(ty_to_res(substituted)) catch {
                      _ => None
                    }
                    match converted {
                      Some(res) => Some(res)
                      None => expected
                    }
                  }
                }
            }
            let typed = check_expr_mut_try(
              arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
              resume_ty, ctx, param_hint, in_try,
            )
            let context = "argument \{index + 1} of call to '\{name}'"
            match typed.ty {
              ResNever =>
                raise FrontendError(
                  "\{context}: expected \{ty_name(raw_sig.params[index])}, but the expression never returns (it always returns)",
                )
              _ => {
                let actual_ty = res_to_ty(typed.ty)
                unify_ty(raw_sig.params[index], actual_ty, bindings, context)
              }
            }
            typed_args.push(typed)
            index = index + 1
          }
          bind_ret_only_from_expected(raw_sig, bindings, expected)
          let sig = instantiate_concrete(raw_sig, bindings, name, ctx)
          check_constraints(raw_sig.constraints, bindings, name, ctx)
          // Record the instantiation so `check_program` typechecks and
          // lowers a monomorphized copy under `name__T1_T2`; the call
          // itself is rewritten to that instance.
          let values : Array[Ty] = []
          for type_param in raw_sig.type_params {
            values.push(bindings.get(type_param).unwrap())
          }
          record_instantiation(records, seen, name, values)
          mk(TECall(instance_key(name, values), typed_args), ty_to_res(sig.ret))
        }
      }
    }
    SLabelledCall(name, positional, labelled) => {
      let raw_sig = match sigs.get(name) {
        Some(sig) => sig
        None => raise FrontendError("unknown function '\{name}' in call")
      }
      match raw_sig.err_ty {
        Some(_) =>
          if !in_try {
            raise FrontendError(
              "call to '\{name}' can raise 'Failure'; call it inside a 'try' block or a function declared with 'raise' in the subset",
            )
          }
        None => ()
      }
      // Resolve the labelled call to one argument per parameter,
      // then check each against its parameter type (a
      // `QuestionOptional` parameter against `Option[T]`).
      let ordered = resolve_labelled_args(
        raw_sig.param_names,
        raw_sig,
        positional,
        labelled,
        name,
        false,
      )
      let typed_args = check_resolved_labelled_args(
        ordered, raw_sig, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
        effects, resume_ty, ctx, in_try, name,
      )
      mk(TECall(name, typed_args), ty_to_res(raw_sig.ret))
    }
    SCallExpr(callee, arguments) => {
      let callee_typed = check_expr_mut_try(
        callee, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let (param_tys, ret_res) = match callee_typed.ty {
        ResFn(params, ret) => (params, ret)
        ResNever =>
          raise FrontendError(
            "cannot call a value that never returns (it always returns)",
          )
        other =>
          raise FrontendError(
            "cannot call a value of type \{res_name(other)}; expected a function type",
          )
      }
      if arguments.length() != param_tys.length() {
        raise FrontendError(
          "call to a function value expects \{param_tys.length()} argument(s), got \{arguments.length()}",
        )
      }
      let typed_args : Array[TypedExpr] = []
      let mut index = 0
      for arg in arguments {
        let typed = check_expr_mut_try(
          arg,
          env,
          mut_env,
          loops,
          sigs,
          ret_ty,
          generic,
          records,
          seen,
          effects,
          resume_ty,
          ctx,
          Some(param_tys[index]),
          in_try,
        )
        expect_res(
          typed.ty,
          param_tys[index],
          "argument \{index + 1} of call to a function value",
        )
        typed_args.push(typed)
        index = index + 1
      }
      mk(TECallExpr(callee_typed, typed_args), ret_res)
    }
    SClosure(params, ret_opt, body) => {
      // The closure body is checked in the current environment extended
      // with its own parameters; `ret_ty` of the *enclosing* function is
      // not used: `return` inside a closure exits the closure itself.
      // When the return type is omitted it is inferred from the body's
      // type (unlike top-level functions, which default to `Unit`); a
      // `return` with a value inside an unannotated closure is then
      // checked against a `Unit` placeholder and rejected unless it is
      // `Unit`-valued, so value-returning closures should annotate.
      // Resolve declaration-level type annotations (generic named
      // types such as `Option[Int]` become materialized `TyEnum`
      // instances) before the body is checked; `ty_to_res` alone
      // rejects `TyNamedArgs`. An unannotated parameter carries
      // the `UNANNOTATED_PARAM` placeholder (see `extract_params`):
      // when the use site demands a concrete function type, the
      // corresponding parameter of that type fills the placeholder
      // (e.g. the `(T, T) -> Int32` callback of a generic sort
      // helper, once `T` is bound by an earlier argument). A
      // placeholder the expected type cannot fill stays as-is and
      // is rejected by `ty_to_res` below as an unresolved type
      // parameter.
      let expected_param_tys : Array[Ty]? = match expected {
        Some(ResFn(param_res, _)) => {
          let filled : Array[Ty] = []
          for param in param_res {
            filled.push(res_to_ty(param))
          }
          Some(filled)
        }
        _ => None
      }
      let resolved_params : Array[(String, Ty)] = []
      let mut param_index = 0
      for pair in params {
        let (param_name, param_ty) = pair
        let filled_ty = match (param_ty, expected_param_tys) {
          (TyVar(var_name), Some(filled)) if var_name == UNANNOTATED_PARAM &&
            param_index < filled.length() => filled[param_index]
          _ => param_ty
        }
        resolved_params.push((param_name, resolve_decl_ty(filled_ty, ctx)))
        param_index = param_index + 1
      }
      let body_env = env.copy()
      for pair in resolved_params {
        let (param_name, param_ty) = pair
        body_env.set(param_name, param_ty)
      }
      let annotated_ret = match ret_opt {
        Some(ty) => Some(resolve_decl_ty(ty, ctx))
        None => None
      }
      // An expected function type (e.g. the callback signature
      // demanded by `.update()`) projects to the body's expected
      // result type, so bare `None`/`Some` in the body infer the
      // `Option[V]` instance.
      let body_expected = match expected {
        Some(ResFn(_, ret)) => Some(ret)
        _ => expected
      }
      let body_typed = check_expr_mut_try(
        body,
        body_env,
        mut_env,
        loops,
        sigs,
        match annotated_ret {
          Some(ty) => ty
          None => TyUnit
        },
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        match annotated_ret {
          Some(ty) => Some(ty_to_res(ty))
          None => body_expected
        },
        // A closure is a function boundary: a `try` outside it does
        // not catch raises inside it (it may be called later, outside
        // the `try`), so the body is checked with `in_try = false`.
        false,
      )
      let ret_ty_ = match annotated_ret {
        Some(ty) => {
          expect_function_result(body_typed.ty, ty, "<closure>")
          ty
        }
        None =>
          match body_typed.ty {
            ResNever => TyUnit
            other => res_to_ty(other)
          }
      }
      // Captures: every free variable the body refers to that is bound
      // in the enclosing `env` (and not shadowed by a parameter). The
      // body was already typechecked against `body_env`; a second pass
      // over the untyped body collects free names.
      let param_names : Array[String] = []
      for pair in params {
        let (param_name, _) = pair
        param_names.push(param_name)
      }
      let free : Array[String] = []
      collect_free_vars(body, param_names, free)
      let captures : Array[(String, Ty, Bool)] = []
      for free_name in free {
        match env.get(free_name) {
          Some(ty) => {
            let mutable = is_mutable_var(free_name, mut_env)
            // Capturing a function-typed variable by value is fine; a
            // mutable capture is shared by reference (see lower).
            captures.push((free_name, ty, mutable))
          }
          None => ()
        }
      }
      let param_res : Array[ResTy] = []
      for pair in resolved_params {
        let (_, param_ty) = pair
        param_res.push(ty_to_res(param_ty))
      }
      mk(
        TEClosure(resolved_params, ret_ty_, body_typed, captures),
        ResFn(param_res, ty_to_res(ret_ty_)),
      )
    }
    SBin(op, lhs, rhs) =>
      match op {
        "+" => {
          let lhs_typed = check_expr_mut_try(
            lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          let rhs_typed = check_expr_mut_try(
            rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          match lhs_typed.ty {
            ResString => {
              expect_strict(rhs_typed.ty, TyString, "right operand of '+'")
              mk(TEBin(op, lhs_typed, rhs_typed), ResString)
            }
            ResBytes => {
              // `Bytes + Bytes` concatenates (core `Bytes::add`).
              expect_strict(rhs_typed.ty, TyBytes, "right operand of '+'")
              mk(TEBytesAdd(lhs_typed, rhs_typed), ResBytes)
            }
            ResFloat | ResDouble => {
              require_same_float(lhs_typed.ty, rhs_typed.ty, op)
              mk(TEBin(op, lhs_typed, rhs_typed), lhs_typed.ty)
            }
            _ => {
              require_same_integer(lhs_typed.ty, rhs_typed.ty, op)
              mk(TEBin(op, lhs_typed, rhs_typed), lhs_typed.ty)
            }
          }
        }
        "-" | "*" | "/" => {
          let lhs_typed = check_expr_mut_try(
            lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          let rhs_typed = check_expr_mut_try(
            rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          if is_float_ty(lhs_typed.ty) {
            require_same_float(lhs_typed.ty, rhs_typed.ty, op)
          } else {
            require_same_integer(lhs_typed.ty, rhs_typed.ty, op)
          }
          mk(TEBin(op, lhs_typed, rhs_typed), lhs_typed.ty)
        }
        "%" => {
          let lhs_typed = check_expr_mut_try(
            lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          let rhs_typed = check_expr_mut_try(
            rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          // `Float`/`Double` `%` is `frem` (truncated remainder,
          // sign of the dividend); integers keep the existing path.
          if is_float_ty(lhs_typed.ty) {
            require_same_float(lhs_typed.ty, rhs_typed.ty, op)
          } else {
            require_same_integer(lhs_typed.ty, rhs_typed.ty, op)
          }
          mk(TEBin(op, lhs_typed, rhs_typed), lhs_typed.ty)
        }
        "<<" | ">>" => {
          let lhs_typed = check_expr_mut_try(
            lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          // A shift amount is always an `Int`; it must not inherit
          // the enclosing type (e.g. a 16-bit LHS would coerce a
          // plain literal to that width).
          let rhs_typed = check_expr_mut_try(
            rhs,
            env,
            mut_env,
            loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            None,
            in_try,
          )
          if !is_integer_ty(lhs_typed.ty) {
            raise FrontendError(
              "operator '\{op}' requires an integer left operand, found \{res_name(lhs_typed.ty)}",
            )
          }
          require_shift_amount(rhs_typed.ty, op)
          mk(TEBin(op, lhs_typed, rhs_typed), lhs_typed.ty)
        }
        "&" | "|" | "^" => {
          let lhs_typed = check_expr_mut_try(
            lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          let rhs_typed = check_expr_mut_try(
            rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          require_same_integer(lhs_typed.ty, rhs_typed.ty, op)
          mk(TEBin(op, lhs_typed, rhs_typed), lhs_typed.ty)
        }
        "==" | "!=" => {
          let lhs_typed = check_expr_mut_try(
            lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          let rhs_typed = check_expr_mut_try(
            rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          match lhs_typed.ty {
            ResBool =>
              expect_strict(rhs_typed.ty, TyBool, "right operand of '\{op}'")
            ResString =>
              // `String` equality is code-unit equality (core `Eq`
              // for `String`); both operands must be `String`.
              expect_strict(rhs_typed.ty, TyString, "right operand of '\{op}'")
            ResFloat | ResDouble =>
              require_same_float(lhs_typed.ty, rhs_typed.ty, op)
            ResChar =>
              // `Char` compares by code point (core `Eq`/`Compare`
              // for `Char`); both operands must be `Char`.
              expect_strict(rhs_typed.ty, TyChar, "right operand of '\{op}'")
            ResBytesView =>
              // `BytesView == BytesView` (core `Eq for BytesView`):
              // window contents, not identity.
              expect_strict(
                rhs_typed.ty,
                TyBytesView,
                "right operand of '\{op}'",
              )
            ResArray(elem)
            | ResFixedArray(elem)
            | ResArrayView(elem)
            | ResMutArrayView(elem)
            | ResReadOnlyArray(elem) => {
              // Container equality across the headed/view families
              // (core `Eq` impls compare window contents): both
              // operands must be containers of the same element
              // type, and the element must be a scalar the subset
              // can compare directly (integer, float, Bool, Char).
              match rhs_typed.ty {
                ResArray(other)
                | ResFixedArray(other)
                | ResArrayView(other)
                | ResMutArrayView(other)
                | ResReadOnlyArray(other) =>
                  if !res_eq(elem, other) {
                    raise FrontendError(
                      "operator '\{op}' requires both operands to have the same element type, found \{res_name(lhs_typed.ty)} and \{res_name(rhs_typed.ty)}",
                    )
                  }
                _ =>
                  raise FrontendError(
                    "operator '\{op}' requires both operands to be containers, found \{res_name(lhs_typed.ty)} and \{res_name(rhs_typed.ty)}",
                  )
              }
              if !is_container_eq_elem(elem) {
                raise FrontendError(
                  "operator '\{op}' on containers with non-scalar elements is not supported in the subset, found \{res_name(lhs_typed.ty)}",
                )
              }
            }
            _ => {
              if !is_integer_ty(lhs_typed.ty) {
                raise FrontendError(
                  "operator '\{op}' requires Int or Bool operands, found \{res_name(lhs_typed.ty)} and \{res_name(rhs_typed.ty)}",
                )
              }
              if !is_integer_ty(rhs_typed.ty) {
                // Keep the historical phrasing for a Bool (or other
                // non-integer) right operand against an integer left.
                expect_strict(rhs_typed.ty, TyInt, "right operand of '\{op}'")
              }
              if !res_eq(lhs_typed.ty, rhs_typed.ty) {
                raise FrontendError(
                  "operator '\{op}' requires both operands to have the same integer type, found \{res_name(lhs_typed.ty)} and \{res_name(rhs_typed.ty)}",
                )
              }
            }
          }
          if res_eq(lhs_typed.ty, ResBytesView) {
            // `BytesView` equality is window-content equality;
            // `!=` is its negation. `TEBytesViewEq` always computes
            // `==`, so `!=` wraps it in a negation.
            let eq = mk(TEBytesViewEq(lhs_typed, rhs_typed), ResBool)
            if op == "!=" {
              mk(TEUn("!", eq), ResBool)
            } else {
              eq
            }
          } else if is_container_ty(lhs_typed.ty) {
            // Container equality (see the arm above): `TEContainerEq`
            // always computes `==`; `!=` negates it.
            let eq = mk(TEContainerEq(lhs_typed, rhs_typed), ResBool)
            if op == "!=" {
              mk(TEUn("!", eq), ResBool)
            } else {
              eq
            }
          } else {
            mk(TEBin(op, lhs_typed, rhs_typed), ResBool)
          }
        }
        "<" | "<=" | ">" | ">=" => {
          // Core coerces a numeric *literal* to the other operand's
          // type in a comparison (`self >= 2147483647` with
          // `self : Double`). Only literals are rewritten: check
          // the non-literal side first, then convert a literal
          // counterpart to its float type; a non-literal integer
          // operand keeps the same-type rule. The `2^63` overflow
          // sentinel (`-9223372036854775808`) converts through
          // `Int64` minimum.
          // Check the non-literal side first so a wide/overflow
          // literal on the other side is only checked once its
          // float type is known (checking it with `expected = None`
          // would reject it as out of `Int` range).
          let (lhs_typed, rhs_typed) = if is_integer_literal(rhs) &&
            !is_integer_literal(lhs) {
            let lt = check_expr_mut_try(
              lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
              resume_ty, ctx, expected, in_try,
            )
            let rt = if is_float_ty(lt.ty) {
              check_expr_mut_try(
                rhs,
                env,
                mut_env,
                loops,
                sigs,
                ret_ty,
                generic,
                records,
                seen,
                effects,
                resume_ty,
                ctx,
                Some(lt.ty),
                in_try,
              )
            } else {
              check_expr_mut_try(
                rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
                resume_ty, ctx, expected, in_try,
              )
            }
            (lt, rt)
          } else if is_integer_literal(lhs) && !is_integer_literal(rhs) {
            let rt = check_expr_mut_try(
              rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
              resume_ty, ctx, expected, in_try,
            )
            let lt = if is_float_ty(rt.ty) {
              check_expr_mut_try(
                lhs,
                env,
                mut_env,
                loops,
                sigs,
                ret_ty,
                generic,
                records,
                seen,
                effects,
                resume_ty,
                ctx,
                Some(rt.ty),
                in_try,
              )
            } else {
              check_expr_mut_try(
                lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
                resume_ty, ctx, expected, in_try,
              )
            }
            (lt, rt)
          } else {
            (
              check_expr_mut_try(
                lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
                resume_ty, ctx, expected, in_try,
              ),
              check_expr_mut_try(
                rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
                resume_ty, ctx, expected, in_try,
              ),
            )
          }
          if is_float_ty(lhs_typed.ty) {
            require_same_float(lhs_typed.ty, rhs_typed.ty, op)
          } else if res_eq(lhs_typed.ty, ResString) {
            // `String` ordering is core's shortlex order on UTF-16
            // code units (see `mb_string_compare`).
            expect_strict(rhs_typed.ty, TyString, "right operand of '\{op}'")
          } else if res_eq(lhs_typed.ty, ResChar) {
            // Ordered `Char` comparison by code point.
            expect_strict(rhs_typed.ty, TyChar, "right operand of '\{op}'")
          } else {
            require_same_integer(lhs_typed.ty, rhs_typed.ty, op)
          }
          mk(TEBin(op, lhs_typed, rhs_typed), ResBool)
        }
        "&&" | "||" => {
          let lhs_typed = check_expr_mut_try(
            lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          let rhs_typed = check_expr_mut_try(
            rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          require_bool(lhs_typed.ty, op)
          require_bool(rhs_typed.ty, op)
          mk(TEBin(op, lhs_typed, rhs_typed), ResBool)
        }
        _ =>
          raise FrontendError(
            "unsupported binary operator '\{op}' in the subset",
          )
      }
    SUn(op, operand) =>
      match op {
        "!" => {
          let typed = check_expr_mut_try(
            operand, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          require_bool(typed.ty, "!")
          mk(TEUn("!", typed), ResBool)
        }
        "-" => {
          let typed = check_expr_mut_try(
            operand, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          if !is_integer_ty(typed.ty) && !is_float_ty(typed.ty) {
            require_int(typed.ty, "-")
          }
          // Negation of an unsigned value wraps modulo 2^width,
          // exactly like `0 - x` in the same width.
          mk(TEUn("-", typed), typed.ty)
        }
        "+" => {
          let typed = check_expr_mut_try(
            operand, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          if !is_integer_ty(typed.ty) && !is_float_ty(typed.ty) {
            require_int(typed.ty, "+")
          }
          mk(TEUn("+", typed), typed.ty)
        }
        _ =>
          raise FrontendError(
            "unsupported unary operator '\{op}' in the subset",
          )
      }
    SStringLit(units) => mk(TEStringLit(units), ResString)
    SArrayLit(elements) => {
      if elements.length() == 0 {
        // `[]` as a `Bytes` value (core `Bytes::make`'s
        // `return []` for `len < 0`): an empty byte sequence.
        match expected {
          Some(ResBytes) => return mk(TEBytesLit([]), ResBytes)
          _ =>
            raise FrontendError(
              "empty array literal has no element type in the subset; annotate it with a 'let mut' type, e.g. 'let mut xs : Array[Int] = []', or give it a non-empty initial value",
            )
        }
      }
      // An expected `Array[elem]` type (from a call argument, a field
      // value or an annotation) guides the first element: a
      // parameterless variant such as `None` infers its enum
      // instantiation from `elem`, then the remaining elements are
      // checked against the established element type.
      let first_expected = match expected {
        Some(ResArray(elem))
        | Some(ResFixedArray(elem))
        | Some(ResReadOnlyArray(elem)) => Some(elem)
        _ => None
      }
      let first = check_expr_mut_try(
        elements[0],
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        first_expected,
        in_try,
      )
      let elem_ty = match first.ty {
        ResInt
        | ResInt64
        | ResUInt
        | ResUInt64
        | ResInt16
        | ResUInt16
        | ResByte
        | ResChar
        | ResFloat
        | ResDouble
        | ResBool
        | ResString
        | ResArray(_)
        | ResFixedArray(_)
        | ResStruct(_)
        | ResEnum(_)
        | ResTuple(_)
        | ResFn(_, _) => first.ty
        ResNever =>
          raise FrontendError("array literal element: expression never returns")
        other =>
          raise FrontendError(
            "array literal elements must be an integer, Float, Double, Bool, String, an Array, a FixedArray, a struct/enum value, a tuple or a function value in the subset, found \{res_name(other)}",
          )
      }
      let typed_elements : Array[TypedExpr] = [first]
      let mut element_index = 1
      while element_index < elements.length() {
        let element = elements[element_index]
        let typed = check_expr_mut_try(
          element,
          env,
          mut_env,
          loops,
          sigs,
          ret_ty,
          generic,
          records,
          seen,
          effects,
          resume_ty,
          ctx,
          Some(elem_ty),
          in_try,
        )
        expect_res(typed.ty, elem_ty, "array literal element")
        typed_elements.push(typed)
        element_index = element_index + 1
      }
      // An annotated `let mut xs : FixedArray[T] = [...]` makes the
      // literal a `FixedArray`; an annotated
      // `let ro : ReadOnlyArray[T] = [...]` makes it a `ReadOnlyArray`
      // (the value source core normally reaches via reinterpret);
      // every other context keeps `Array`. The heap layout is
      // identical, so lowering is shared.
      match expected {
        Some(ResFixedArray(_)) =>
          mk(TEArrayLit(typed_elements), ResFixedArray(elem_ty))
        Some(ResReadOnlyArray(_)) =>
          mk(TEArrayLit(typed_elements), ResReadOnlyArray(elem_ty))
        _ => mk(TEArrayLit(typed_elements), ResArray(elem_ty))
      }
    }
    SHashMapNew(seed) => {
      // The key/value types come from `expected` (a `let mut`
      // annotation or a function return type); the seed must be an
      // array literal of `(key, value)` tuples.
      let (key_ty, value_ty) = match expected {
        Some(ResMap(key_ty, value_ty)) => (key_ty, value_ty)
        Some(other) =>
          raise FrontendError(
            "'HashMap(...)' expects a HashMap type context, found \{res_name(other)}",
          )
        None =>
          raise FrontendError(
            "'HashMap(...)' needs a type annotation, e.g. 'let mut m : HashMap[Int, Int] = HashMap([])'",
          )
      }
      let res = ResMap(key_ty, value_ty)
      let typed_seed = match seed {
        SArrayLit(elements) => {
          let typed_elements : Array[TypedExpr] = []
          for element in elements {
            let typed = check_expr_mut_try(
              element,
              env,
              mut_env,
              loops,
              sigs,
              ret_ty,
              generic,
              records,
              seen,
              effects,
              resume_ty,
              ctx,
              Some(ResTuple([key_ty, value_ty])),
              in_try,
            )
            let pair = match typed.kind {
              TETupleLit([key_expr, value_expr]) => (key_expr, value_expr)
              _ =>
                raise FrontendError(
                  "'HashMap(...)' seed entries must be (key, value) tuples, found \{res_name(typed.ty)}",
                )
            }
            expect_res(pair.0.ty, key_ty, "'HashMap(...)' seed key")
            expect_res(pair.1.ty, value_ty, "'HashMap(...)' seed value")
            typed_elements.push(typed)
          }
          typed_elements
        }
        _ =>
          raise FrontendError(
            "'HashMap(...)' seed must be an array literal of (key, value) tuples in the subset",
          )
      }
      mk(TEHashMapNew(typed_seed, res), res)
    }
    SHashSetNew(seed) => {
      // The element type comes from `expected`; the seed must be an
      // array literal of element values.
      let elem_ty = match expected {
        Some(ResSet(elem_ty)) => elem_ty
        Some(other) =>
          raise FrontendError(
            "'HashSet(...)' expects a HashSet type context, found \{res_name(other)}",
          )
        None =>
          raise FrontendError(
            "'HashSet(...)' needs a type annotation, e.g. 'let mut s : HashSet[Int] = HashSet([])'",
          )
      }
      let res = ResSet(elem_ty)
      let typed_seed = match seed {
        SArrayLit(elements) => {
          let typed_elements : Array[TypedExpr] = []
          for element in elements {
            let typed = check_expr_mut_try(
              element,
              env,
              mut_env,
              loops,
              sigs,
              ret_ty,
              generic,
              records,
              seen,
              effects,
              resume_ty,
              ctx,
              Some(elem_ty),
              in_try,
            )
            expect_res(typed.ty, elem_ty, "'HashSet(...)' seed element")
            typed_elements.push(typed)
          }
          typed_elements
        }
        _ =>
          raise FrontendError(
            "'HashSet(...)' seed must be an array literal of element values in the subset",
          )
      }
      mk(TEHashSetNew(typed_seed, res), res)
    }
    // The extractor never produces these: `set`/`get`/`contains`
    // are extracted as the shared `SSet`/`SGet`/`SContains` forms
    // and dispatched on the resolved receiver type above.
    SHashMapSet(_, _, _) =>
      raise FrontendError(
        "internal typecheck error: unreachable HashMap set form",
      )
    SHashMapGet(_, _) =>
      raise FrontendError(
        "internal typecheck error: unreachable HashMap get form",
      )
    SHashMapContains(_, _) =>
      raise FrontendError(
        "internal typecheck error: unreachable HashMap contains form",
      )
    SHashSetContains(_, _) =>
      raise FrontendError(
        "internal typecheck error: unreachable HashSet contains form",
      )
    SContainerRemove(name, arg) =>
      match mut_env.get(name) {
        Some(TyMap(_, _)) => {
          let (key_ty, value_ty) = mut_map_ty(name, mut_env, "remove")
          let key_typed = check_expr_mut_try(
            arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          expect_res(key_typed.ty, key_ty, "argument of '.remove'")
          mk(TEHashMapRemove(name, key_ty, value_ty, key_typed), ResUnit)
        }
        Some(TySet(_)) => {
          let elem_ty = mut_set_ty(name, mut_env, "remove")
          let value_typed = check_expr_mut_try(
            arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          expect_res(value_typed.ty, elem_ty, "argument of '.remove'")
          mk(TEHashSetRemove(name, elem_ty, value_typed), ResUnit)
        }
        Some(ty) =>
          raise FrontendError(
            "'.remove()' receiver '\{name}' must be a HashMap or HashSet in the subset, found \{ty_name(ty)}",
          )
        None =>
          raise FrontendError(
            "'.remove()' receiver '\{name}' must be a 'let mut' variable in the subset",
          )
      }
    SHashSetInsert(name, value) => {
      let elem_ty = mut_set_ty(name, mut_env, "insert")
      let value_typed = check_expr_mut_try(
        value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      expect_res(value_typed.ty, elem_ty, "argument of '.insert'")
      mk(TEHashSetInsert(name, elem_ty, value_typed), ResUnit)
    }
    SClear(name) => {
      let res = match mut_env.get(name) {
        Some(TyMap(key, value)) => ResMap(ty_to_res(key), ty_to_res(value))
        Some(TySet(elem)) => ResSet(ty_to_res(elem))
        Some(ty) =>
          raise FrontendError(
            "'.clear()' receiver '\{name}' must be a HashMap or HashSet in the subset, found \{ty_name(ty)}",
          )
        None =>
          raise FrontendError(
            "'.clear()' receiver '\{name}' must be a 'let mut' variable in the subset",
          )
      }
      mk(TEContainerClear(name, res), ResUnit)
    }
    SHashMapGetOrDefault(target, key, default) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let (key_ty, value_ty) = match target_typed.ty {
        ResMap(key, value) => (key, value)
        ResNever =>
          raise FrontendError(
            "'.get_or_default()' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.get_or_default()' target: expected a HashMap type, found \{res_name(other)}",
          )
      }
      let key_typed = check_expr_mut_try(
        key, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      expect_res(key_typed.ty, key_ty, "argument of '.get_or_default'")
      let default_typed = check_expr_mut_try(
        default, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      expect_res(default_typed.ty, value_ty, "argument of '.get_or_default'")
      mk(
        TEHashMapGetOrDefault(target_typed, key_typed, default_typed),
        value_ty,
      )
    }
    SHashMapUpdate(name, key, fun) => {
      let (key_ty, value_ty) = mut_map_ty(name, mut_env, "update")
      ensure_instance("Option", false, [res_to_ty(value_ty)], ctx)
      let key_typed = check_expr_mut_try(
        key, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      expect_res(key_typed.ty, key_ty, "argument of '.update'")
      // Give the callback its expected signature up front: an
      // unannotated closure body that returns only `None` (or a
      // `match` whose cases all return `None`) cannot infer the
      // `Option[V]` result type on its own.
      let option_instance = instance_key("Option", [res_to_ty(value_ty)])
      let fun_typed = check_expr_mut_try(
        fun,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        Some(ResFn([ResEnum(option_instance)], ResEnum(option_instance))),
        in_try,
      )
      match fun_typed.ty {
        ResFn(params, ret) => {
          // The callback's parameter and result are `Option[V]`;
          // `instance_key` works on declaration-level `Ty`, so the
          // expected instances are spelled through `res_to_ty`.
          let current_instance = option_instance
          let result_instance = option_instance
          if params.length() != 1 ||
            !res_eq(params[0], ResEnum(current_instance)) ||
            !res_eq(ret, ResEnum(result_instance)) {
            raise FrontendError(
              "'.update()' function must be a ( Option[\{res_name(value_ty)}] ) -> Option[\{res_name(value_ty)}] function, found \{res_name(fun_typed.ty)}",
            )
          }
          mk(
            TEHashMapUpdate(name, key_ty, value_ty, key_typed, fun_typed),
            ResUnit,
          )
        }
        other =>
          raise FrontendError(
            "'.update()' function must be a function value, found \{res_name(other)}",
          )
      }
    }
    SHashMapRemoveAndGet(name, key) => {
      let (key_ty, value_ty) = mut_map_ty(name, mut_env, "remove_and_get")
      let key_typed = check_expr_mut_try(
        key, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      expect_res(key_typed.ty, key_ty, "argument of '.remove_and_get'")
      let instance_name = instance_key("Option", [res_to_ty(value_ty)])
      ensure_instance("Option", false, [res_to_ty(value_ty)], ctx)
      mk(
        TEHashMapRemoveAndGet(name, key_ty, value_ty, key_typed),
        ResEnum(instance_name),
      )
    }
    SHashMapGetOrInit(name, key, fun) => {
      let (key_ty, value_ty) = mut_map_ty(name, mut_env, "get_or_init")
      let key_typed = check_expr_mut_try(
        key, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      expect_res(key_typed.ty, key_ty, "argument of '.get_or_init'")
      // Give the initializer its expected signature up front: an
      // unannotated `() => ...` body cannot infer the result type
      // on its own.
      let fun_typed = check_expr_mut_try(
        fun,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        Some(ResFn([], value_ty)),
        in_try,
      )
      match fun_typed.ty {
        ResFn(params, ret) =>
          if params.length() == 0 && res_eq(ret, value_ty) {
            mk(
              TEHashMapGetOrInit(name, key_ty, value_ty, key_typed, fun_typed),
              value_ty,
            )
          } else {
            raise FrontendError(
              "'.get_or_init()' initializer must be a () -> \{res_name(value_ty)} function, found \{res_name(fun_typed.ty)}",
            )
          }
        other =>
          raise FrontendError(
            "'.get_or_init()' initializer must be a function value, found \{res_name(other)}",
          )
      }
    }
    SHashMapUpdateOrDefault(name, key, default, fun) => {
      let (key_ty, value_ty) = mut_map_ty(name, mut_env, "update_or_default")
      let key_typed = check_expr_mut_try(
        key, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      expect_res(key_typed.ty, key_ty, "argument of '.update_or_default'")
      let default_typed = check_expr_mut_try(
        default, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      expect_res(default_typed.ty, value_ty, "argument of '.update_or_default'")
      let fun_typed = check_expr_mut_try(
        fun,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        Some(ResFn([value_ty], value_ty)),
        in_try,
      )
      match fun_typed.ty {
        ResFn(params, ret) =>
          if params.length() == 1 &&
            res_eq(params[0], value_ty) &&
            res_eq(ret, value_ty) {
            mk(
              TEHashMapUpdateOrDefault(
                name, key_ty, value_ty, key_typed, default_typed, fun_typed,
              ),
              ResUnit,
            )
          } else {
            raise FrontendError(
              "'.update_or_default()' function must be a ( \{res_name(value_ty)} ) -> \{res_name(value_ty)} function, found \{res_name(fun_typed.ty)}",
            )
          }
        other =>
          raise FrontendError(
            "'.update_or_default()' function must be a function value, found \{res_name(other)}",
          )
      }
    }
    SHashMapEach(name, fun) =>
      // The parser routes every `SVar.each(f)` here (it cannot tell
      // a bound Iter variable from a `let mut` map). A bound Iter
      // (plain `let` or `let mut`, in `env` or `mut_env`) is an
      // `Iter[(X, Y)]` consumer: check it through the Iter branch;
      // anything else keeps the HashMap semantics.
      match iter_binding_ty(name, env, mut_env, ctx) {
        Some(_) =>
          check_bound_iter_each(
            name, fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
            effects, resume_ty, ctx, expected, in_try,
          )
        None =>
          check_hashmap_each(
            name, fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
            effects, resume_ty, ctx, expected, in_try,
          )
      }
    SHashMapFromIter(target) => {
      // The key/value types come from `expected` (a `let mut`
      // annotation or a function return type); the source must be
      // an `Iter[(K, V)]` chain.
      let (key_ty, value_ty) = match expected {
        Some(ResMap(key, value)) => (key, value)
        Some(other) =>
          raise FrontendError(
            "'HashMap::from_iter' expects a HashMap type context, found \{res_name(other)}",
          )
        None =>
          raise FrontendError(
            "'HashMap::from_iter' needs a type annotation, e.g. 'let mut m : HashMap[Int, Int] = HashMap::from_iter(iter)'",
          )
      }
      let target_typed = check_expr_mut_try(
        target,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        Some(ResIter(ResTuple([key_ty, value_ty]))),
        in_try,
      )
      match target_typed.ty {
        ResIter(ResTuple([k, v])) =>
          if res_eq(k, key_ty) && res_eq(v, value_ty) {
            mk(
              TEHashMapFromIter(target_typed, key_ty, value_ty),
              ResMap(key_ty, value_ty),
            )
          } else {
            raise FrontendError(
              "'HashMap::from_iter' argument: expected Iter[( \{res_name(key_ty)}, \{res_name(value_ty)} )], found \{res_name(target_typed.ty)}",
            )
          }
        ResNever =>
          raise FrontendError(
            "'HashMap::from_iter' argument: expression never returns",
          )
        other =>
          raise FrontendError(
            "'HashMap::from_iter' argument: expected an Iter type, found \{res_name(other)}",
          )
      }
    }
    SContainerIter(name) =>
      match mut_env.get(name) {
        Some(TyMap(key, value)) =>
          mk(
            TEHashMapIter(name),
            ResIter(ResTuple([ty_to_res(key), ty_to_res(value)])),
          )
        Some(TySet(elem)) => mk(TEHashSetIter(name), ResIter(ty_to_res(elem)))
        // A `let mut` `ArrayView` binding is an ordinary view
        // receiver, not a container: the drain takes a fresh owned
        // reference and drops it, like a plain `let` binding.
        Some(TyArrayView(elem)) =>
          mk(
            TEIter(mk(TEVar(name), ty_to_res(TyArrayView(elem)))),
            ResIter(ty_to_res(elem)),
          )
        // `MutArrayView::iter` (core `builtin/mutarrayview.mbt`):
        // same shape as the `ArrayView` case, over the writable
        // view's `{ buf, start, length }`; the drain drops the fresh
        // reference via `mb_drop_mut_array_view`.
        Some(TyMutArrayView(elem)) =>
          mk(
            TEIter(mk(TEVar(name), ty_to_res(TyMutArrayView(elem)))),
            ResIter(ty_to_res(elem)),
          )
        // Not a `let mut` container: a plain variable receiver is
        // the ordinary `Array::iter` case (the extractor routes
        // every `SVar` receiver here; non-`let mut` containers and
        // arrays land in `env`).
        _ =>
          match env.get(name) {
            Some(TyArray(elem)) =>
              mk(
                TEIter(mk(TEVar(name), ty_to_res(TyArray(elem)))),
                ResIter(ty_to_res(elem)),
              )
            // `String::iter` (core `builtin/string.mbt`): a lazy
            // `Iter[Char]` over Unicode code points, merging UTF-16
            // surrogate pairs into one `Char` (see `IterString` in
            // lowering). The receiver is a fresh owned reference from
            // `lower_as_value`, held by the drain for the whole pull
            // loop (the `let mut` slot itself is never written).
            Some(TyString) =>
              mk(TEIter(mk(TEVar(name), ResString)), ResIter(ResChar))
            // `ArrayView::iter` (core `builtin/arrayview.mbt`): lazy
            // `Iter[T]` over the view's `buf[start..start+length]`.
            // The receiver takes a fresh owned reference in setup
            // and is dropped by the drain (see `IterView` in
            // lowering).
            Some(TyArrayView(elem)) =>
              mk(
                TEIter(mk(TEVar(name), ty_to_res(TyArrayView(elem)))),
                ResIter(ty_to_res(elem)),
              )
            // `MutArrayView::iter` (core `builtin/mutarrayview.mbt`):
            // same shape as the `ArrayView` case, over the writable
            // view's `{ buf, start, length }`; the drain drops the
            // fresh reference via `mb_drop_mut_array_view`.
            Some(TyMutArrayView(elem)) =>
              mk(
                TEIter(mk(TEVar(name), ty_to_res(TyMutArrayView(elem)))),
                ResIter(ty_to_res(elem)),
              )
            Some(ty) =>
              raise FrontendError(
                "'.iter()' receiver '\{name}' must be an Array, HashMap, HashSet, String, ArrayView or MutArrayView in the subset, found \{ty_name(ty)}",
              )
            None =>
              raise FrontendError(
                "'.iter()' receiver '\{name}' must be an Array, HashMap, HashSet, String, ArrayView or MutArrayView in the subset",
              )
          }
      }
    SHashMapKeys(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        ResMap(key_ty, _) => mk(TEHashMapKeys(typed), ResIter(key_ty))
        ResNever =>
          raise FrontendError("'.keys()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.keys()' target: expected a HashMap type, found \{res_name(other)}",
          )
      }
    }
    SHashMapValues(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        ResMap(_, value_ty) => mk(TEHashMapValues(typed), ResIter(value_ty))
        ResNever =>
          raise FrontendError("'.values()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.values()' target: expected a HashMap type, found \{res_name(other)}",
          )
      }
    }
    SHashMapToArray(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        // `it.to_array()` on a bound Iter variable: the extract
        // routes `SVar` receivers to `SHashMapToArray`, so
        // dispatch on the type here and collect through the
        // binding's cursor.
        ResIter(elem) => mk(TEIterCollect(typed), ResArray(elem))
        ResMap(key_ty, value_ty) =>
          mk(
            TEHashMapToArray(typed, key_ty, value_ty),
            ResArray(ResTuple([key_ty, value_ty])),
          )
        ResSet(elem_ty) => mk(TEHashSetToArray(typed), ResArray(elem_ty))
        ResBytes => mk(TEBytesToArray(typed), ResArray(ResByte))
        ResNever =>
          raise FrontendError("'.to_array()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.to_array()' is only supported on HashMap, HashSet and Bytes in the subset, found \{res_name(other)}",
          )
      }
    }
    SHashSetAlgebra(op, target, other) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let elem_ty = match target_typed.ty {
        ResSet(elem) => elem
        ResNever =>
          raise FrontendError("'.\{op}()' target: expression never returns")
        other_ty =>
          raise FrontendError(
            "'.\{op}()' target: expected a HashSet type, found \{res_name(other_ty)}",
          )
      }
      let other_typed = check_expr_mut_try(
        other, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match other_typed.ty {
        ResSet(other_elem) =>
          if res_eq(other_elem, elem_ty) {
            mk(TEHashSetAlgebra(op, target_typed, other_typed), target_typed.ty)
          } else {
            raise FrontendError(
              "'.\{op}()' argument: expected HashSet[\{res_name(elem_ty)}], found \{res_name(other_typed.ty)}",
            )
          }
        ResNever =>
          raise FrontendError("'.\{op}()' argument: expression never returns")
        other_ty =>
          raise FrontendError(
            "'.\{op}()' argument: expected a HashSet type, found \{res_name(other_ty)}",
          )
      }
    }
    SHashSetPredicate(op, target, other) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let elem_ty = match target_typed.ty {
        ResSet(elem) => elem
        ResNever =>
          raise FrontendError("'.\{op}()' target: expression never returns")
        other_ty =>
          raise FrontendError(
            "'.\{op}()' target: expected a HashSet type, found \{res_name(other_ty)}",
          )
      }
      let other_typed = check_expr_mut_try(
        other, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match other_typed.ty {
        ResSet(other_elem) =>
          if res_eq(other_elem, elem_ty) {
            mk(TEHashSetPredicate(op, target_typed, other_typed), ResBool)
          } else {
            raise FrontendError(
              "'.\{op}()' argument: expected HashSet[\{res_name(elem_ty)}], found \{res_name(other_typed.ty)}",
            )
          }
        ResNever =>
          raise FrontendError("'.\{op}()' argument: expression never returns")
        other_ty =>
          raise FrontendError(
            "'.\{op}()' argument: expected a HashSet type, found \{res_name(other_ty)}",
          )
      }
    }
    SHashMapMerge(target, other) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let (key_ty, value_ty) = match target_typed.ty {
        ResMap(key, value) => (key, value)
        ResNever =>
          raise FrontendError("'.merge()' target: expression never returns")
        other_ty =>
          raise FrontendError(
            "'.merge()' target: expected a HashMap type, found \{res_name(other_ty)}",
          )
      }
      let other_typed = check_expr_mut_try(
        other, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match other_typed.ty {
        ResMap(other_key, other_value) =>
          if res_eq(other_key, key_ty) && res_eq(other_value, value_ty) {
            mk(TEHashMapMerge(target_typed, other_typed), target_typed.ty)
          } else {
            raise FrontendError(
              "'.merge()' argument: expected HashMap[\{res_name(key_ty)}, \{res_name(value_ty)}], found \{res_name(other_typed.ty)}",
            )
          }
        ResNever =>
          raise FrontendError("'.merge()' argument: expression never returns")
        other_ty =>
          raise FrontendError(
            "'.merge()' argument: expected a HashMap type, found \{res_name(other_ty)}",
          )
      }
    }
    SContainerRetain(name, fun) =>
      match mut_env.get(name) {
        Some(TyMap(key, value)) => {
          let key_res = ty_to_res(key)
          let value_res = ty_to_res(value)
          let fun_typed = check_expr_mut_try(
            fun,
            env,
            mut_env,
            loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            Some(ResFn([key_res, value_res], ResBool)),
            in_try,
          )
          match fun_typed.ty {
            ResFn(params, ret) =>
              if params.length() == 2 &&
                res_eq(params[0], key_res) &&
                res_eq(params[1], value_res) &&
                res_eq(ret, ResBool) {
                mk(
                  TEHashMapRetain(name, key_res, value_res, fun_typed),
                  ResUnit,
                )
              } else {
                raise FrontendError(
                  "'.retain()' predicate must be a ( \{res_name(key_res)}, \{res_name(value_res)} ) -> Bool function, found \{res_name(fun_typed.ty)}",
                )
              }
            other =>
              raise FrontendError(
                "'.retain()' predicate must be a function value, found \{res_name(other)}",
              )
          }
        }
        Some(TySet(elem)) => {
          let elem_res = ty_to_res(elem)
          let fun_typed = check_expr_mut_try(
            fun,
            env,
            mut_env,
            loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            Some(ResFn([elem_res], ResBool)),
            in_try,
          )
          match fun_typed.ty {
            ResFn(params, ret) =>
              if params.length() == 1 &&
                res_eq(params[0], elem_res) &&
                res_eq(ret, ResBool) {
                mk(TEHashSetRetain(name, elem_res, fun_typed), ResUnit)
              } else {
                raise FrontendError(
                  "'.retain()' predicate must be a ( \{res_name(elem_res)} ) -> Bool function, found \{res_name(fun_typed.ty)}",
                )
              }
            other =>
              raise FrontendError(
                "'.retain()' predicate must be a function value, found \{res_name(other)}",
              )
          }
        }
        Some(ty) =>
          raise FrontendError(
            "'.retain()' receiver '\{name}' must be a HashMap or HashSet in the subset, found \{ty_name(ty)}",
          )
        None =>
          raise FrontendError(
            "'.retain()' receiver '\{name}' must be a 'let mut' variable in the subset",
          )
      }
    SIndexGet(array, index) => {
      let array_typed = check_expr_mut_try(
        array, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let elem_ty = match array_typed.ty {
        ResArray(elem)
        | ResFixedArray(elem)
        | ResUninitializedArray(elem)
        | ResArrayView(elem)
        | ResMutArrayView(elem) => elem
        // `Bytes[i]` (core `Bytes::at`) yields a `Byte`; the lowering
        // reads the same `i8` payload as an array element. A
        // `BytesView` indexes the backing `Bytes` at `start + i`.
        ResBytes | ResBytesView => ResByte
        // `StringView[i]` (core `StringView::at`) yields the UTF-16
        // code unit at `start + i`; bounds-checked at lowering.
        ResStringView => ResUInt16
        ResNever =>
          raise FrontendError("indexing target: expression never returns")
        other =>
          raise FrontendError(
            "indexing target: expected an Array, FixedArray, ArrayView, MutArrayView, Bytes, BytesView or StringView type, found \{res_name(other)}",
          )
      }
      let index_typed = check_expr_mut_try(
        index,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      // A `Byte` index is accepted as its `i32` container value (core
      // `Bytes::at` takes an `Int`; a Byte's container already holds
      // the 0..255 index).
      match index_typed.ty {
        ResInt | ResByte => ()
        _ =>
          raise FrontendError(
            "operand of 'array index': expected Int, found \{res_name(index_typed.ty)}",
          )
      }
      mk(TEIndexGet(array_typed, index_typed), elem_ty)
    }
    SIndexSet(array, index, value, aug_op) => {
      let array_typed = check_expr_mut_try(
        array, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let elem_ty = match array_typed.ty {
        ResArray(elem) | ResFixedArray(elem) | ResMutArrayView(elem) => elem
        ResNever =>
          raise FrontendError(
            "index assignment target: expression never returns",
          )
        other =>
          raise FrontendError(
            "index assignment target: expected an Array, FixedArray or MutArrayView type, found \{res_name(other)}",
          )
      }
      // A writable view is written through a `let mut` binding only
      // (mirroring `Array::set`); a read-only `ArrayView` is rejected
      // above. Augmented writes (`v[i] += ...`) follow the same rule.
      // A `FixedArray` write is likewise restricted to a `let mut`
      // binding (core `FixedArray` is immutable by value; the subset
      // allows writes through a mutable binding, bounds-checked).
      // Exception: a synthesized `#intrinsic("%mutarrayview.set")`
      // writes through its `self` parameter — the intrinsic is a
      // standalone function, not a `let mut` binding, and the
      // lowering writes the view's backing buffer directly.
      match array_typed.ty {
        ResMutArrayView(_) =>
          match array {
            SVar(name) =>
              if !mut_env.contains(name) {
                raise FrontendError(
                  "index assignment target: MutArrayView '\{name}' must be a 'let mut' variable in the subset",
                )
              }
            _ =>
              raise FrontendError(
                "index assignment target: MutArrayView receiver must be a 'let mut' variable in the subset",
              )
          }
        ResFixedArray(_) =>
          // Core `FixedArray` values are mutable through any
          // binding (`let arr = FixedArray::make(...); arr[i] =
          // ...`); lowering writes the payload in place, so only
          // a variable receiver is required, not a `let mut` one.
          match array {
            SVar(_) => ()
            _ =>
              raise FrontendError(
                "index assignment target: FixedArray receiver must be a variable in the subset",
              )
          }
        _ => ()
      }
      let index_typed = check_expr_mut_try(
        index,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      require_int(index_typed.ty, "array index")
      match aug_op {
        None => {
          let value_typed = check_expr_mut_try(
            value,
            env,
            mut_env,
            loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            Some(elem_ty),
            in_try,
          )
          expect_res(value_typed.ty, elem_ty, "assigned array element")
          mk(TEIndexSet(array_typed, index_typed, value_typed, None), ResUnit)
        }
        Some(op) =>
          match op {
            "+" | "-" | "*" | "/" | "%" | "&" | "|" | "^" => {
              if !is_integer_ty(elem_ty) && !is_float_ty(elem_ty) {
                raise FrontendError(
                  "augmented index assignment '\{op}=' requires an integer or floating-point element type in the subset, found Array[\{res_name(elem_ty)}]",
                )
              }
              let value_typed = check_expr_mut_try(
                value,
                env,
                mut_env,
                loops,
                sigs,
                ret_ty,
                generic,
                records,
                seen,
                effects,
                resume_ty,
                ctx,
                Some(elem_ty),
                in_try,
              )
              if is_float_ty(elem_ty) {
                require_same_float(elem_ty, value_typed.ty, op)
              } else {
                require_same_integer(elem_ty, value_typed.ty, op)
              }
              mk(
                TEIndexSet(array_typed, index_typed, value_typed, Some(op)),
                ResUnit,
              )
            }
            "<<" | ">>" => {
              if !is_integer_ty(elem_ty) {
                raise FrontendError(
                  "augmented index assignment '\{op}=' requires an integer element type in the subset, found Array[\{res_name(elem_ty)}]",
                )
              }
              // Shift amounts are always `Int`.
              let value_typed = check_expr_mut_try(
                value,
                env,
                mut_env,
                loops,
                sigs,
                ret_ty,
                generic,
                records,
                seen,
                effects,
                resume_ty,
                ctx,
                None,
                in_try,
              )
              require_shift_amount(value_typed.ty, op)
              mk(
                TEIndexSet(array_typed, index_typed, value_typed, Some(op)),
                ResUnit,
              )
            }
            _ =>
              raise FrontendError(
                "augmented index assignment '\{op}=' is not supported in the subset",
              )
          }
      }
    }
    SLength(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        // `Iter::length` (alias of `count`): a bound Iter variable
        // drains through the binding's persistent cursor.
        ResIter(_) => mk(TEIterCount(typed), ResInt)
        ResArray(_)
        | ResFixedArray(_)
        | ResUninitializedArray(_)
        | ResArrayView(_)
        | ResMutArrayView(_)
        | ResReadOnlyArray(_)
        | ResString
        | ResBytes
        | ResBytesView
        | ResStringView
        | ResMap(_, _)
        | ResSet(_) => mk(TELength(typed), ResInt)
        _ =>
          raise FrontendError(
            "'.length()' is only supported on Array, FixedArray, ArrayView, MutArrayView, ReadOnlyArray, String, Bytes, BytesView, StringView, HashMap and HashSet in the subset, found \{res_name(typed.ty)}",
          )
      }
    }
    SPush(target, value) =>
      match target {
        SVar(name) => {
          let elem_ty = mut_array_elem_ty(name, mut_env, "push")
          let value_typed = check_expr_mut_try(
            value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          expect_res(value_typed.ty, elem_ty, "argument of '.push'")
          mk(TEPush(name, value_typed), ResUnit)
        }
        _ =>
          raise FrontendError(
            "'.push()' receiver must be a 'let mut' variable in the subset",
          )
      }
    SAppend(target, other) =>
      match target {
        SVar(name) => {
          let elem_ty = mut_array_elem_ty(name, mut_env, "append")
          let other_typed = check_expr_mut_try(
            other, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          expect_res(other_typed.ty, ResArray(elem_ty), "argument of '.append'")
          mk(TEAppend(name, other_typed), ResUnit)
        }
        _ =>
          raise FrontendError(
            "'.append()' receiver must be a 'let mut' variable in the subset",
          )
      }
    SMap(target, fun) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      // `it.map(f)` on a bound Iter variable: the extract routes
      // `SVar` receivers to `SMap`, so dispatch on the type here.
      match target_typed.ty {
        ResIter(elem) => {
          let fun_typed = check_expr_mut_try(
            fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          match fun_typed.ty {
            ResFn(params, ret) => {
              if params.length() != 1 || !res_eq(params[0], elem) {
                raise FrontendError(
                  "'.map()' function must take one \{res_name(elem)} argument, found \{res_name(fun_typed.ty)}",
                )
              }
              return mk(TEIterMap(target_typed, fun_typed), ResIter(ret))
            }
            other =>
              raise FrontendError(
                "'.map()' function must be a function value, found \{res_name(other)}",
              )
          }
        }
        _ => ()
      }
      let elem_ty = match target_typed.ty {
        ResArray(elem) => elem
        ResNever =>
          raise FrontendError("'.map()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.map()' target: expected an Array type, found \{res_name(other)}",
          )
      }
      let fun_typed = check_expr_mut_try(
        fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match fun_typed.ty {
        ResFn(params, ret) => {
          if params.length() != 1 || !res_eq(params[0], elem_ty) {
            raise FrontendError(
              "'.map()' function must take one \{res_name(elem_ty)} argument, found \{res_name(fun_typed.ty)}",
            )
          }
          mk(TEMap(target_typed, fun_typed), ResArray(ret))
        }
        other =>
          raise FrontendError(
            "'.map()' function must be a function value, found \{res_name(other)}",
          )
      }
    }
    SHashMapFilter(target, fun) => {
      // `xs.filter(f)` (Array, core `Array::filter`) vs
      // `m.filter(f)` (HashMap, core `HashMap::filter`, returns a
      // fresh map). The receiver type decides here.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        // `it.filter(f)` on a bound Iter variable: the extract
        // routes `SVar` receivers to `SHashMapFilter`, so dispatch
        // on the type here and produce the lazy Iter stage.
        ResIter(elem) => {
          let fun_typed = check_expr_mut_try(
            fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          match fun_typed.ty {
            ResFn(params, ret) => {
              if params.length() != 1 ||
                !res_eq(params[0], elem) ||
                !res_eq(ret, ResBool) {
                raise FrontendError(
                  "'.filter()' predicate must be a ( \{res_name(elem)} ) -> Bool function, found \{res_name(fun_typed.ty)}",
                )
              }
              mk(TEIterFilter(target_typed, fun_typed), ResIter(elem))
            }
            other =>
              raise FrontendError(
                "'.filter()' predicate must be a function value, found \{res_name(other)}",
              )
          }
        }
        ResArray(elem) => {
          let fun_typed = check_expr_mut_try(
            fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          match fun_typed.ty {
            ResFn(params, ret) => {
              if params.length() != 1 ||
                !res_eq(params[0], elem) ||
                !res_eq(ret, ResBool) {
                raise FrontendError(
                  "'.filter()' predicate must be a ( \{res_name(elem)} ) -> Bool function, found \{res_name(fun_typed.ty)}",
                )
              }
              mk(TEFilter(target_typed, fun_typed), ResArray(elem))
            }
            other =>
              raise FrontendError(
                "'.filter()' predicate must be a function value, found \{res_name(other)}",
              )
          }
        }
        ResMap(key_ty, value_ty) => {
          let fun_typed = check_expr_mut_try(
            fun,
            env,
            mut_env,
            loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            Some(ResFn([key_ty, value_ty], ResBool)),
            in_try,
          )
          match fun_typed.ty {
            ResFn(params, ret) =>
              if params.length() == 2 &&
                res_eq(params[0], key_ty) &&
                res_eq(params[1], value_ty) &&
                res_eq(ret, ResBool) {
                mk(
                  TEHashMapFilter(target_typed, key_ty, value_ty, fun_typed),
                  target_typed.ty,
                )
              } else {
                raise FrontendError(
                  "'.filter()' predicate must be a ( \{res_name(key_ty)}, \{res_name(value_ty)} ) -> Bool function, found \{res_name(fun_typed.ty)}",
                )
              }
            other =>
              raise FrontendError(
                "'.filter()' predicate must be a function value, found \{res_name(other)}",
              )
          }
        }
        ResNever =>
          raise FrontendError("'.filter()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.filter()' target: expected an Array or HashMap type, found \{res_name(other)}",
          )
      }
    }
    SAscribe(expr, ann) => {
      // `(expr : Type)`: check the operand against the ascribed
      // type (a plain literal in a `UInt64`/`Int64` context narrows
      // through the expected hint) and require the result to match.
      let ann_res = ty_to_res(resolve_decl_ty(ann, ctx))
      let typed = check_expr_mut_try(
        expr,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        Some(ann_res),
        in_try,
      )
      if !res_eq(typed.ty, ann_res) {
        raise FrontendError(
          "type ascription: expected \{res_name(ann_res)}, found \{res_name(typed.ty)}",
        )
      }
      mk(TEAscribe(typed), ann_res)
    }
    SIterConstr(size_hint, next) => {
      // `Iter(size_hint=...) < | next` (core `Iter::Iter`): the
      // next-closure is a zero-argument `() -> T?`; its `Option`
      // payload type fixes the element type `T`. The closure is
      // checked without an expected signature so `Some`/`None`
      // infer the instance from the body, like `SClosure`'s
      // unannotated return.
      let next_typed = check_expr_mut_try(
        next,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      let elem_ty = match next_typed.ty {
        ResFn(params, ret) =>
          if params.length() != 0 {
            raise FrontendError(
              "reverse pipe 'Iter(...)' next function must take no arguments, found \{res_name(next_typed.ty)}",
            )
          } else {
            match ret {
              ResEnum(instance_name) =>
                match decode_instance_key(instance_name) {
                  Some((base, values)) if base == "Option" &&
                    values.length() == 1 =>
                    ty_to_res(
                      resolve_named_ty_with_generic(
                        values[0],
                        ctx.structs,
                        ctx.enums,
                        ctx.generic_structs,
                        ctx.generic_enums,
                      ),
                    )
                  _ =>
                    raise FrontendError(
                      "reverse pipe 'Iter(...)' next function must return an Option, found \{res_name(ret)}",
                    )
                }
              _ =>
                raise FrontendError(
                  "reverse pipe 'Iter(...)' next function must return an Option, found \{res_name(ret)}",
                )
            }
          }
        other =>
          raise FrontendError(
            "reverse pipe 'Iter(...)' next function must be a function value, found \{res_name(other)}",
          )
      }
      let hint_typed = match size_hint {
        Some(hint) => {
          let typed = check_expr_mut_try(
            hint,
            env,
            mut_env,
            loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            None,
            in_try,
          )
          expect_res(
            typed.ty,
            ResInt,
            "reverse pipe 'Iter(...)' size_hint argument",
          )
          Some(typed)
        }
        None => None
      }
      mk(TEIterConstr(hint_typed, next_typed, elem_ty), ResIter(elem_ty))
    }
    SIter(target) => {
      // `xs.iter()` (core `Array::iter`): a lazy `Iter[T]` over the
      // array. The iterator is an expression-only value: it may not
      // be bound, passed or returned, so it is consumed exactly
      // once by construction (see `require_not_iter`).
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResArray(elem) => mk(TEIter(target_typed), ResIter(elem))
        // `String::iter` (core `builtin/string.mbt`): lazy
        // `Iter[Char]` over Unicode code points.
        ResString => mk(TEIter(target_typed), ResIter(ResChar))
        // `ArrayView::iter` (core `builtin/arrayview.mbt`): lazy
        // `Iter[T]` over the view's `buf[start..start+length]`.
        ResArrayView(elem) => mk(TEIter(target_typed), ResIter(elem))
        // `MutArrayView::iter` (core `builtin/mutarrayview.mbt`):
        // lazy `Iter[T]` over the writable view's
        // `buf[start..start+length]`.
        ResMutArrayView(elem) => mk(TEIter(target_typed), ResIter(elem))
        ResNever =>
          raise FrontendError("'.iter()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.iter()' target: expected an Array, String, ArrayView or MutArrayView type, found \{res_name(other)}",
          )
      }
    }
    SIterRev(target) => {
      // `v.rev_iter()` (core `ArrayView::rev_iter` /
      // `MutArrayView::rev_iter` / `Array::rev_iter` /
      // `BytesView::rev_iter`): lazy `Iter[T]` over the receiver in
      // reverse order. `Array` delegates to the view form in core,
      // `BytesView` yields `Byte`.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResArray(elem) => mk(TEIterRev(target_typed), ResIter(elem))
        ResArrayView(elem) => mk(TEIterRev(target_typed), ResIter(elem))
        ResMutArrayView(elem) => mk(TEIterRev(target_typed), ResIter(elem))
        ResBytesView => mk(TEIterRev(target_typed), ResIter(ResByte))
        ResNever =>
          raise FrontendError("'.rev_iter()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.rev_iter()' target: expected an Array, ArrayView, MutArrayView or BytesView type, found \{res_name(other)}",
          )
      }
    }
    SIter2(target) => {
      // `xs.iter2()` (core `Array::iter2` / `ArrayView::iter2` /
      // `MutArrayView::iter2` / `Bytes::iter2` / `BytesView::iter2`
      // / `FixedArray::iter2`): lazy `Iter[(Int32, T)]` yielding the
      // window-relative index (0-based) with each element. Degraded
      // to a plain `Iter` of pairs: there is no `Iter2` type
      // variant, so `Iter2::next`/`each`/etc. are not supported.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResArray(elem) =>
          mk(TEIter2(target_typed), ResIter(ResTuple([ResInt, elem])))
        ResArrayView(elem) =>
          mk(TEIter2(target_typed), ResIter(ResTuple([ResInt, elem])))
        ResMutArrayView(elem) =>
          mk(TEIter2(target_typed), ResIter(ResTuple([ResInt, elem])))
        ResFixedArray(elem) =>
          mk(TEIter2(target_typed), ResIter(ResTuple([ResInt, elem])))
        ResBytes =>
          mk(TEIter2(target_typed), ResIter(ResTuple([ResInt, ResByte])))
        ResBytesView =>
          mk(TEIter2(target_typed), ResIter(ResTuple([ResInt, ResByte])))
        ResNever =>
          raise FrontendError("'.iter2()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.iter2()' target: expected an Array, ArrayView, MutArrayView, FixedArray, Bytes or BytesView type, found \{res_name(other)}",
          )
      }
    }
    SRange(lo, hi, inclusive, reverse) => {
      // `lo..<hi` etc. as a value (core `Int32::until` /
      // `Int64::until` shape): a lazy `Iter[Int]` / `Iter[Int64]`
      // with a unit step; both bounds must have the same integer
      // type (`Int` or `Int64`) and are evaluated once by lowering.
      let lo_typed = check_expr_mut_try(
        lo, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty,
        ctx, expected, in_try,
      )
      let hi_typed = check_expr_mut_try(
        hi, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty,
        ctx, expected, in_try,
      )
      match (lo_typed.ty, hi_typed.ty) {
        (ResInt, ResInt) =>
          mk(
            TERange(lo_typed, hi_typed, inclusive, reverse, ResInt),
            ResIter(ResInt),
          )
        (ResInt64, ResInt64) =>
          mk(
            TERange(lo_typed, hi_typed, inclusive, reverse, ResInt64),
            ResIter(ResInt64),
          )
        _ =>
          raise FrontendError(
            "range start and end must both be Int or both be Int64, found \{res_name(lo_typed.ty)} and \{res_name(hi_typed.ty)}",
          )
      }
    }
    SIterMap(target, fun) => {
      // `it.map(f)` (core `Iter::map`): lazy adapter. The extractor
      // only routes chain receivers here; a non-Iter receiver is a
      // typecheck error, which also catches `xs.map` on an Array
      // reached through a non-chain expression.
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.map()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.map()' receiver is not an Iter",
          )
      }
      let fun_typed = check_expr_mut_try(
        fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match fun_typed.ty {
        ResFn(params, ret) => {
          if params.length() != 1 || !res_eq(params[0], elem_ty) {
            raise FrontendError(
              "'.map()' function must take one \{res_name(elem_ty)} argument, found \{res_name(fun_typed.ty)}",
            )
          }
          mk(TEIterMap(target_typed, fun_typed), ResIter(ret))
        }
        other =>
          raise FrontendError(
            "'.map()' function must be a function value, found \{res_name(other)}",
          )
      }
    }
    SIterFilter(target, fun) => {
      // `it.filter(f)` (core `Iter::filter`): lazy adapter.
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.filter()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.filter()' receiver is not an Iter",
          )
      }
      let fun_typed = check_expr_mut_try(
        fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match fun_typed.ty {
        ResFn(params, ret) => {
          if params.length() != 1 ||
            !res_eq(params[0], elem_ty) ||
            !res_eq(ret, ResBool) {
            raise FrontendError(
              "'.filter()' predicate must be a ( \{res_name(elem_ty)} ) -> Bool function, found \{res_name(fun_typed.ty)}",
            )
          }
          mk(TEIterFilter(target_typed, fun_typed), ResIter(elem_ty))
        }
        other =>
          raise FrontendError(
            "'.filter()' predicate must be a function value, found \{res_name(other)}",
          )
      }
    }
    SIterTake(target, count) => {
      // `it.take(n)` (core `Iter::take`, lazy): first `n` elements.
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.take()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.take()' receiver is not an Iter",
          )
      }
      let count_typed = check_expr_mut_try(
        count, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(count_typed.ty, "'.take()' count")
      mk(TEIterTake(target_typed, count_typed), ResIter(elem_ty))
    }
    SIterDrop(target, count) => {
      // `it.drop(n)` (core `Iter::drop`, lazy): skip first `n`.
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.drop()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.drop()' receiver is not an Iter",
          )
      }
      let count_typed = check_expr_mut_try(
        count, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(count_typed.ty, "'.drop()' count")
      mk(TEIterDrop(target_typed, count_typed), ResIter(elem_ty))
    }
    SIterZip(target, other) => {
      // `it.zip(other)` (core `Iter::zip`, lazy): element-wise pairs
      // until either side is exhausted.
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.zip()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.zip()' receiver is not an Iter",
          )
      }
      let other_typed = check_iter_receiver(
        other, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.zip()' argument",
      )
      let other_elem_ty = match other_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.zip()' argument is not an Iter",
          )
      }
      mk(
        TEIterZip(target_typed, other_typed),
        ResIter(ResTuple([elem_ty, other_elem_ty])),
      )
    }
    SIterConcat(target, other) => {
      // `it.concat(other)` (core `Iter::concat`, lazy): `self` then
      // `other`, both of the same element type.
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.concat()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.concat()' receiver is not an Iter",
          )
      }
      let other_typed = check_iter_receiver(
        other, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.concat()' argument",
      )
      match other_typed.ty {
        ResIter(other_elem) =>
          if res_eq(other_elem, elem_ty) {
            mk(TEIterConcat(target_typed, other_typed), ResIter(elem_ty))
          } else {
            raise FrontendError(
              "'.concat()' argument element type \{res_name(other_elem)} does not match the receiver element type \{res_name(elem_ty)}",
            )
          }
        _ =>
          raise FrontendError(
            "internal typecheck error: '.concat()' argument is not an Iter",
          )
      }
    }
    SIterFindFirst(target, fun) => {
      // `it.find_first(f)` (core `Iter::find_first`): first element
      // satisfying `f`, or `None`. Stops pulling at the hit.
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.find_first()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.find_first()' receiver is not an Iter",
          )
      }
      let fun_typed = check_iter_predicate(
        fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.find_first()' predicate", elem_ty,
      )
      ensure_instance("Option", false, [res_to_ty(elem_ty)], ctx)
      mk(
        TEIterFindFirst(target_typed, fun_typed),
        ResEnum("Option__" + encode_ty_key(res_to_ty(elem_ty))),
      )
    }
    SIterAny(target, fun) => {
      // `it.any(f)` (core `Iter::any`): short-circuits at the first
      // satisfying element.
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.any()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.any()' receiver is not an Iter",
          )
      }
      let fun_typed = check_iter_predicate(
        fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.any()' predicate", elem_ty,
      )
      mk(TEIterAny(target_typed, fun_typed), ResBool)
    }
    SIterAll(target, fun) => {
      // `it.all(f)` (core `Iter::all`): short-circuits at the first
      // failing element.
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.all()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.all()' receiver is not an Iter",
          )
      }
      let fun_typed = check_iter_predicate(
        fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.all()' predicate", elem_ty,
      )
      mk(TEIterAll(target_typed, fun_typed), ResBool)
    }
    SIterFold(target, init, fun) => {
      // `it.fold(init~, f)` (core `Iter::fold`): left fold with
      // `f : (R, X) -> R`, starting from `init`; result type `R`.
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.fold()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.fold()' receiver is not an Iter",
          )
      }
      let init_typed = check_expr_mut_try(
        init, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let acc_ty = init_typed.ty
      let fun_typed = check_expr_mut_try(
        fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match fun_typed.ty {
        ResFn(params, ret) => {
          if params.length() != 2 ||
            !res_eq(params[0], acc_ty) ||
            !res_eq(params[1], elem_ty) ||
            !res_eq(ret, acc_ty) {
            raise FrontendError(
              "'.fold()' function must take ( \{res_name(acc_ty)}, \{res_name(elem_ty)} ) and return \{res_name(acc_ty)}, found \{res_name(fun_typed.ty)}",
            )
          }
          mk(TEIterFold(target_typed, init_typed, fun_typed), acc_ty)
        }
        other =>
          raise FrontendError(
            "'.fold()' function must be a function value, found \{res_name(other)}",
          )
      }
    }
    SIterTakeWhile(target, fun) => {
      // `it.take_while(f)` (core `Iter::take_while`): lazy adapter;
      // `f : (X) -> Bool`, keeps elements while `f` holds.
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.take_while()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.take_while()' receiver is not an Iter",
          )
      }
      let fun_typed = check_expr_mut_try(
        fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match fun_typed.ty {
        ResFn(params, ret) => {
          if params.length() != 1 ||
            !res_eq(params[0], elem_ty) ||
            !res_eq(ret, ResBool) {
            raise FrontendError(
              "'.take_while()' function must take one \{res_name(elem_ty)} argument and return Bool, found \{res_name(fun_typed.ty)}",
            )
          }
          mk(TEIterTakeWhile(target_typed, fun_typed), ResIter(elem_ty))
        }
        other =>
          raise FrontendError(
            "'.take_while()' function must be a function value, found \{res_name(other)}",
          )
      }
    }
    SIterDropWhile(target, fun) => {
      // `it.drop_while(f)` (core `Iter::drop_while`): lazy adapter;
      // `f : (X) -> Bool`, skips elements while `f` holds.
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.drop_while()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.drop_while()' receiver is not an Iter",
          )
      }
      let fun_typed = check_expr_mut_try(
        fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match fun_typed.ty {
        ResFn(params, ret) => {
          if params.length() != 1 ||
            !res_eq(params[0], elem_ty) ||
            !res_eq(ret, ResBool) {
            raise FrontendError(
              "'.drop_while()' function must take one \{res_name(elem_ty)} argument and return Bool, found \{res_name(fun_typed.ty)}",
            )
          }
          mk(TEIterDropWhile(target_typed, fun_typed), ResIter(elem_ty))
        }
        other =>
          raise FrontendError(
            "'.drop_while()' function must be a function value, found \{res_name(other)}",
          )
      }
    }
    SIterFilterMap(target, fun) => {
      // `it.filter_map(f)` (core `Iter::filter_map`): lazy adapter;
      // `f : (X) -> Y?` (`ResEnum("Option__" + encode_ty_key(Y))`),
      // `Some` values are yielded and `None`s skipped.
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.filter_map()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.filter_map()' receiver is not an Iter",
          )
      }
      let fun_typed = check_expr_mut_try(
        fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match fun_typed.ty {
        ResFn(params, ret) => {
          if params.length() != 1 || !res_eq(params[0], elem_ty) {
            raise FrontendError(
              "'.filter_map()' function must take one \{res_name(elem_ty)} argument, found \{res_name(fun_typed.ty)}",
            )
          }
          let out_elem = match ret {
            ResEnum(name) =>
              if name.length() >= 8 && substring(name, 0, 8) == "Option__" {
                match substring(name, 8, name.length()) {
                  "Int" => Some(ResInt)
                  "Int64" => Some(ResInt64)
                  "UInt" => Some(ResUInt)
                  "UInt64" => Some(ResUInt64)
                  "Int16" => Some(ResInt16)
                  "UInt16" => Some(ResUInt16)
                  "Byte" => Some(ResByte)
                  "Char" => Some(ResChar)
                  "Float" => Some(ResFloat)
                  "Double" => Some(ResDouble)
                  "Bool" => Some(ResBool)
                  "String" => Some(ResString)
                  "Bytes" => Some(ResBytes)
                  _ => None
                }
              } else {
                None
              }
            _ => None
          }
          match out_elem {
            Some(y) => mk(TEIterFilterMap(target_typed, fun_typed), ResIter(y))
            None =>
              raise FrontendError(
                "'.filter_map()' function must return an Option type, found \{res_name(fun_typed.ty)}",
              )
          }
        }
        other =>
          raise FrontendError(
            "'.filter_map()' function must be a function value, found \{res_name(other)}",
          )
      }
    }
    SIterFlatMap(target, fun) => {
      // `it.flat_map(f)` (core `Iter::flat_map`): lazy adapter;
      // `f : (X) -> Iter[Y]`, each element's iterator is drained in
      // turn before the outer iterator advances. The closure body
      // must return an Iter chain expression (checked here; the
      // closure's `ResFn` result must be `ResIter`).
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.flat_map()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.flat_map()' receiver is not an Iter",
          )
      }
      let fun_typed = check_expr_mut_try(
        fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match fun_typed.ty {
        ResFn(params, ret) => {
          if params.length() != 1 || !res_eq(params[0], elem_ty) {
            raise FrontendError(
              "'.flat_map()' function must take one \{res_name(elem_ty)} argument, found \{res_name(fun_typed.ty)}",
            )
          }
          match ret {
            ResIter(y) => mk(TEIterFlatMap(target_typed, fun_typed), ResIter(y))
            _ =>
              raise FrontendError(
                "'.flat_map()' function must return an Iter type, found \{res_name(fun_typed.ty)}",
              )
          }
        }
        other =>
          raise FrontendError(
            "'.flat_map()' function must be a function value, found \{res_name(other)}",
          )
      }
    }
    SIterMapWhile(target, fun) => {
      // `it.map_while(f)` (core `Iter::map_while`): lazy adapter;
      // `f : (X) -> Y?` (`ResEnum("Option__" + encode_ty_key(Y))`),
      // `Some` values are yielded and the first `None` locks
      // iteration. Mirrors `SIterFilterMap`'s `Option` decoding, but
      // the output element type may be any concrete type, so the
      // payload is recovered generically through `decode_instance_key`
      // (which, unlike the scalar-only table in `filter_map`, also
      // covers `Array`/`String`/struct/enum/tuple payloads), then
      // materialized with `ensure_instance` so lowering has a drop
      // helper for the `Option` instance.
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.map_while()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.map_while()' receiver is not an Iter",
          )
      }
      let fun_typed = check_expr_mut_try(
        fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match fun_typed.ty {
        ResFn(params, ret) => {
          if params.length() != 1 || !res_eq(params[0], elem_ty) {
            raise FrontendError(
              "'.map_while()' function must take one \{res_name(elem_ty)} argument, found \{res_name(fun_typed.ty)}",
            )
          }
          let out_elem = match ret {
            ResEnum(name) =>
              match decode_instance_key(name) {
                Some((base, values)) if base == "Option" && values.length() == 1 =>
                  Some(
                    ty_to_res(
                      resolve_named_ty_with_generic(
                        values[0],
                        ctx.structs,
                        ctx.enums,
                        ctx.generic_structs,
                        ctx.generic_enums,
                      ),
                    ),
                  ) catch {
                    FrontendError(_) => None
                  }
                _ => None
              }
            _ => None
          }
          match out_elem {
            Some(y) => {
              ensure_instance("Option", false, [res_to_ty(y)], ctx)
              mk(TEIterMapWhile(target_typed, fun_typed), ResIter(y))
            }
            None =>
              raise FrontendError(
                "'.map_while()' function must return an Option type, found \{res_name(fun_typed.ty)}",
              )
          }
        }
        other =>
          raise FrontendError(
            "'.map_while()' function must be a function value, found \{res_name(other)}",
          )
      }
    }
    SIterCollect(target) => {
      // `it.collect()` / `it.to_array()` (core `Iter::to_array`,
      // alias `collect`): consume the iterator into a fresh Array.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResIter(elem) => mk(TEIterCollect(target_typed), ResArray(elem))
        ResNever =>
          raise FrontendError("'.collect()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.collect()' target: expected an Iter type, found \{res_name(other)}",
          )
      }
    }
    SIterCount(target) => {
      // `it.count()` / `it.length()` (core `Iter::count`, alias
      // `length`): consume the iterator and count its elements.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResIter(_) => mk(TEIterCount(target_typed), ResInt)
        ResNever =>
          raise FrontendError("'.count()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.count()' target: expected an Iter type, found \{res_name(other)}",
          )
      }
    }
    SIterNext(target) => {
      // `it.next()` (core `Iter::next` / `Iter2::next`): pull exactly
      // one element. The chain is consumed in place and no cursor
      // state is retained, so the result is an `Option[elem]`.
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.next()' on an iterator",
      )
      let elem_ty = match target_typed.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal typecheck error: '.next()' receiver is not an Iter",
          )
      }
      ensure_instance("Option", false, [res_to_ty(elem_ty)], ctx)
      mk(
        TEIterNext(target_typed),
        ResEnum("Option__" + encode_ty_key(res_to_ty(elem_ty))),
      )
    }
    SIterEach(target, fun) => {
      // `it.each(f)` (core `Iter2::each`, delegating to `Iter::each`
      // over the pair): `f : (X, Y) -> Unit` is called once per pair,
      // with the pair split into its two components. The element must
      // be a 2-tuple (the degraded `Iter2` element shape); the
      // callback is checked with an expected `(X, Y) -> Unit`
      // signature so unannotated parameter types infer. `raise?`
      // callbacks are not supported: closures have no `raise`
      // declaration in the subset and a `raise` in the body is
      // rejected by the closure boundary (`in_try = false`).
      let target_typed = check_iter_receiver(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, "'.each()' on an iterator",
      )
      let (first_ty, second_ty) = match target_typed.ty {
        ResIter(ResTuple([first, second])) => (first, second)
        ResIter(other) =>
          raise FrontendError(
            "'.each()' requires an iterator of pairs, found \{res_name(other)}",
          )
        _ =>
          raise FrontendError(
            "internal typecheck error: '.each()' receiver is not an Iter",
          )
      }
      let fun_typed = check_expr_mut_try(
        fun,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        Some(ResFn([first_ty, second_ty], ResUnit)),
        in_try,
      )
      match fun_typed.ty {
        ResFn(params, ret) =>
          if params.length() == 2 &&
            res_eq(params[0], first_ty) &&
            res_eq(params[1], second_ty) &&
            res_eq(ret, ResUnit) {
            mk(TEIterEach(target_typed, fun_typed), ResUnit)
          } else {
            raise FrontendError(
              "'.each()' function must be a ( \{res_name(first_ty)}, \{res_name(second_ty)} ) -> Unit function, found \{res_name(fun_typed.ty)}",
            )
          }
        other =>
          raise FrontendError(
            "'.each()' function must be a function value, found \{res_name(other)}",
          )
      }
    }
    SByteConv(argument) => {
      // `Byte(x)` is core's identity constructor for `Byte`; for any
      // other argument the subset reads it as `Int32::to_byte`
      // (low 8 bits). Only `Int` and `Byte` arguments are accepted.
      let typed = check_expr_mut_try(
        argument, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        ResInt | ResByte => mk(TEByteConv(typed), ResByte)
        _ =>
          match
            try_declared_builtin_method(
              "to_byte", typed, env, mut_env, loops, sigs, ret_ty, generic, records,
              seen, effects, resume_ty, ctx, expected, in_try,
            ) {
            Some(declared) => declared
            None =>
              raise FrontendError(
                "'Byte(...)' / '.to_byte()' only supports Int or Byte arguments in the subset, found \{res_name(typed.ty)}",
              )
          }
      }
    }
    SLNot(argument) => {
      // `x.lnot()` (core's bitwise NOT, e.g. `Int32::lnot`,
      // `Int16::lnot`): flips every bit within the operand's width
      // and keeps the operand's integer type. parser 0.4.10 has no
      // `~` prefix token, so this method is the only spelling.
      let typed = check_expr_mut_try(
        argument, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      if !is_integer_ty(typed.ty) {
        match
          try_declared_builtin_method(
            "lnot", typed, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
            effects, resume_ty, ctx, expected, in_try,
          ) {
          Some(declared) => return declared
          None =>
            raise FrontendError(
              "'.lnot()' only supports integer arguments in the subset, found \{res_name(typed.ty)}",
            )
        }
      }
      mk(TELNot(typed), typed.ty)
    }
    SCharFromInt(argument) => {
      // `x.to_char()` (core `Int32::to_char` / `UInt16::to_char` /
      // `Byte::to_char`): an `Int`/`UInt`/`Byte` code point becomes
      // `Char?` (`Some` when a valid Unicode scalar, `None`
      // otherwise). The result is an `Option[Char]` enum value.
      let typed = check_expr_mut_try(
        argument, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        ResInt | ResUInt | ResByte => {
          let instance_name = instance_key("Option", [TyChar])
          ensure_instance("Option", false, [TyChar], ctx)
          mk(TECharFromInt(typed), ResEnum(instance_name))
        }
        ResNever =>
          raise FrontendError("'.to_char()' argument: expression never returns")
        other =>
          match
            try_declared_builtin_method(
              "to_char", typed, env, mut_env, loops, sigs, ret_ty, generic, records,
              seen, effects, resume_ty, ctx, expected, in_try,
            ) {
            Some(declared) => declared
            None =>
              raise FrontendError(
                "'.to_char()' only supports Int, UInt and Byte arguments in the subset, found \{res_name(other)}",
              )
          }
      }
    }
    SCharToInt(argument) => {
      // `c.to_int()` (core `Char::to_int`): identity on the code
      // point container. `b.to_int()` (core `Bool::to_int`, a plain
      // `if self { 1 } else { 0 }` in core): 0/1 widening of the
      // `i1` value. A declared `Bool::to_int` in the package wins
      // over the built-in form (checked first, as for Char).
      let typed = check_expr_mut_try(
        argument, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        ResChar => mk(TECharToInt(typed), ResInt)
        ResBool =>
          match
            try_declared_builtin_method(
              "to_int", typed, env, mut_env, loops, sigs, ret_ty, generic, records,
              seen, effects, resume_ty, ctx, expected, in_try,
            ) {
            Some(declared) => declared
            None => mk(TEBoolToInt(typed), ResInt)
          }
        ResNever =>
          raise FrontendError("'.to_int()' argument: expression never returns")
        other =>
          match
            try_declared_builtin_method(
              "to_int", typed, env, mut_env, loops, sigs, ret_ty, generic, records,
              seen, effects, resume_ty, ctx, expected, in_try,
            ) {
            Some(declared) => declared
            None =>
              raise FrontendError(
                "'.to_int()' is only supported on Char and Bool in the subset, found \{res_name(other)}",
              )
          }
      }
    }
    SCharToUInt(argument) => {
      // `c.to_uint()` (core `Char::to_uint`): identity on the code
      // point container, reinterpreted as unsigned.
      let typed = check_expr_mut_try(
        argument, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        ResChar => mk(TECharToUInt(typed), ResUInt)
        ResNever =>
          raise FrontendError("'.to_uint()' argument: expression never returns")
        other =>
          match
            try_declared_builtin_method(
              "to_uint", typed, env, mut_env, loops, sigs, ret_ty, generic, records,
              seen, effects, resume_ty, ctx, expected, in_try,
            ) {
            Some(declared) => declared
            None =>
              raise FrontendError(
                "'.to_uint()' is only supported on Char in the subset, found \{res_name(other)}",
              )
          }
      }
    }
    SBytesMake(len, init) => {
      let len_typed = check_expr_mut_try(
        len,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      require_int(len_typed.ty, "'Bytes::make' length")
      let init_typed = check_expr_mut_try(
        init,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        Some(ResByte),
        in_try,
      )
      match init_typed.ty {
        ResByte => ()
        _ =>
          raise FrontendError(
            "'Bytes::make' initial value must be a Byte, found \{res_name(init_typed.ty)}",
          )
      }
      mk(TEBytesMake(len_typed, init_typed), ResBytes)
    }
    SBytesFromArray(argument) => {
      let typed = check_expr_mut_try(
        argument, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        ResArray(ResByte) => mk(TEBytesFromArray(typed), ResBytes)
        ResNever =>
          raise FrontendError(
            "'Bytes::from_array' argument: expression never returns",
          )
        other =>
          raise FrontendError(
            "'Bytes::from_array' requires an Array[Byte] in the subset, found \{res_name(other)}",
          )
      }
    }
    SBytesMakei(len, fun) => {
      // Core `Bytes::makei(len, f)`: element `i` is `f(i)`. The
      // closure must take an `Int` index and return a `Byte`
      // (core's `(Int32) -> Byte`); `len <= 0` yields an empty
      // `Bytes` without calling `f`.
      let len_typed = check_expr_mut_try(
        len,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      require_int(len_typed.ty, "'Bytes::makei' length")
      let fun_typed = check_expr_mut_try(
        fun,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      match fun_typed.ty {
        ResFn(params, ret) =>
          if params.length() == 1 {
            match params[0] {
              ResInt => ()
              _ =>
                raise FrontendError(
                  "'Bytes::makei' function must take an Int index, found \{res_name(params[0])}",
                )
            }
            match ret {
              ResByte => ()
              _ =>
                raise FrontendError(
                  "'Bytes::makei' function must return a Byte, found \{res_name(ret)}",
                )
            }
          } else {
            raise FrontendError(
              "'Bytes::makei' function must take exactly one argument, found \{res_name(fun_typed.ty)}",
            )
          }
        ResNever =>
          raise FrontendError(
            "'Bytes::makei' function: expression never returns",
          )
        other =>
          raise FrontendError(
            "'Bytes::makei' second argument must be a function value, found \{res_name(other)}",
          )
      }
      mk(TEBytesMakei(len_typed, fun_typed), ResBytes)
    }
    SGetView(target, start_opt, end_opt) => {
      // Core `Bytes::get_view(start~, end?)` / `BytesView::get_view`:
      // `BytesView?`; and `ArrayView::get_view(start~, end?)` /
      // `Array::get_view(start~, end?)`: `ArrayView[T]?`. `start`
      // defaults to 0, `end` to the receiver's length.
      // `MutArrayView` receivers are rejected.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let is_bytes = match target_typed.ty {
        ResBytes | ResBytesView => true
        ResArray(_) | ResArrayView(_) | ResReadOnlyArray(_) => false
        ResString | ResStringView => false
        ResFixedArray(_) => false
        ResNever =>
          raise FrontendError("'.get_view()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.get_view()' target: expected a Bytes, BytesView, Array, ArrayView, ReadOnlyArray, FixedArray, String or StringView type, found \{res_name(other)}",
          )
      }
      let start_typed = match start_opt {
        Some(start) => {
          let typed = check_expr_mut_try(
            start,
            env,
            mut_env,
            loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            None,
            in_try,
          )
          require_int(typed.ty, "'.get_view()' start")
          Some(typed)
        }
        None => None
      }
      let end_typed = match end_opt {
        Some(end) => {
          let typed = check_expr_mut_try(
            end,
            env,
            mut_env,
            loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            None,
            in_try,
          )
          require_int(typed.ty, "'.get_view()' end")
          Some(typed)
        }
        None => None
      }
      let (instance_name, typed_expr) = if is_bytes {
        let name = instance_key("Option", [TyBytesView])
        ensure_instance("Option", false, [TyBytesView], ctx)
        (name, TEBytesGetView(target_typed, start_typed, end_typed))
      } else {
        match target_typed.ty {
          ResString => {
            // Core `String::get_view`: `StringView?` over absolute
            // code-unit offsets.
            let name = instance_key("Option", [TyStringView])
            ensure_instance("Option", false, [TyStringView], ctx)
            (name, TEStringGetView(target_typed, start_typed, end_typed))
          }
          ResStringView => {
            // Core `StringView::get_view`: `StringView?` sub-window,
            // bounds relative to the receiver's window.
            let name = instance_key("Option", [TyStringView])
            ensure_instance("Option", false, [TyStringView], ctx)
            (name, TEStringViewGetView(target_typed, start_typed, end_typed))
          }
          _ => {
            let (elem, from_array) = match target_typed.ty {
              ResArray(elem) => (elem, true)
              ResReadOnlyArray(elem) => (elem, true)
              ResFixedArray(elem) => (elem, true)
              ResArrayView(elem) => (elem, false)
              _ =>
                raise FrontendError(
                  "'.get_view()' target: expected a Bytes, BytesView, Array, ArrayView, ReadOnlyArray, FixedArray, String or StringView type, found \{res_name(target_typed.ty)}",
                )
            }
            let ty = TyArrayView(res_to_ty(elem))
            let name = instance_key("Option", [ty])
            ensure_instance("Option", false, [ty], ctx)
            if from_array {
              (name, TEArrayGetView(target_typed, start_typed, end_typed))
            } else {
              (name, TEArrayViewGetView(target_typed, start_typed, end_typed))
            }
          }
        }
      }
      mk(typed_expr, ResEnum(instance_name))
    }
    SBytesSubbytes(target, start, end_opt) => {
      // Frontend extension (core has no `subbytes`): a fresh owned
      // `Bytes` copy of `target[start..end]`; `end` defaults to the
      // length; out-of-bounds traps at lowering.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResBytes => ()
        ResNever =>
          raise FrontendError("'.subbytes()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.subbytes()' target: expected a Bytes type, found \{res_name(other)}",
          )
      }
      let start_typed = check_expr_mut_try(
        start,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      require_int(start_typed.ty, "'.subbytes()' start")
      let end_typed = match end_opt {
        Some(end) => {
          let typed = check_expr_mut_try(
            end,
            env,
            mut_env,
            loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            None,
            in_try,
          )
          require_int(typed.ty, "'.subbytes()' end")
          Some(typed)
        }
        None => None
      }
      mk(TEBytesSubbytes(target_typed, start_typed, end_typed), ResBytes)
    }
    SStringToBytes(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        ResString => mk(TEStringToBytes(typed), ResBytes)
        ResNever =>
          raise FrontendError("'.to_bytes()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.to_bytes()' is only supported on String in the subset, found \{res_name(other)}",
          )
      }
    }
    SFixedArrayMake(len, init) => {
      // `FixedArray::make(len, init)`: `len` copies of `init`. The
      // element type comes from the `expected` `FixedArray[T]`
      // context (annotation / return type); without one it is
      // inferred from the initializer. A non-`FixedArray` outer
      // `expected` (e.g. `Unit` from a statement position) is not
      // a type context for this constructor and is ignored.
      let elem_ty = match expected {
        Some(ResFixedArray(elem)) => Some(elem)
        _ => None
      }
      let len_typed = check_expr_mut_try(
        len,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      require_int(len_typed.ty, "'FixedArray::make' length")
      let init_typed = check_expr_mut_try(
        init, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, elem_ty, in_try,
      )
      let elem_res = match elem_ty {
        Some(elem) => elem
        None => init_typed.ty
      }
      expect_res(init_typed.ty, elem_res, "initial value of 'FixedArray::make'")
      mk(
        TEFixedArrayMake(len_typed, init_typed, elem_res),
        ResFixedArray(elem_res),
      )
    }
    SUninitMake(len) => {
      // `UninitializedArray::make(len)`: `len` uninitialized
      // slots. The element type comes from the `expected`
      // `UninitializedArray[T]` context (annotation / return
      // type); without one there is nothing to infer from, so it
      // is rejected rather than guessed.
      let elem_ty = match expected {
        Some(ResUninitializedArray(elem)) => elem
        Some(other) =>
          raise FrontendError(
            "'UninitializedArray::make' expects an UninitializedArray type context, found \{res_name(other)}",
          )
        None =>
          raise FrontendError(
            "'UninitializedArray::make' requires an UninitializedArray type context to determine the element type",
          )
      }
      let len_typed = check_expr_mut_try(
        len,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      require_int(len_typed.ty, "'UninitializedArray::make' length")
      mk(TEUninitMake(len_typed, elem_ty), ResUninitializedArray(elem_ty))
    }
    SFixedArrayMakei(len, fun) => {
      // `FixedArray::makei(len, f)`: element `i` is `f(i)`. The
      // element type comes from the `expected` `FixedArray[T]`
      // context or from the function's own return type. A
      // non-`FixedArray` outer `expected` (statement position) is
      // not a type context here and is ignored.
      let elem_ty = match expected {
        Some(ResFixedArray(elem)) => Some(elem)
        _ => None
      }
      let len_typed = check_expr_mut_try(
        len,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      require_int(len_typed.ty, "'FixedArray::makei' length")
      let fun_typed = check_expr_mut_try(
        fun,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      let (param_ty, ret_ty_) = match fun_typed.ty {
        ResFn(params, ret) =>
          if params.length() == 1 {
            (params[0], ret)
          } else {
            raise FrontendError(
              "'FixedArray::makei' function must take exactly one argument, found \{res_name(fun_typed.ty)}",
            )
          }
        ResNever =>
          raise FrontendError(
            "'FixedArray::makei' function: expression never returns",
          )
        other =>
          raise FrontendError(
            "'FixedArray::makei' second argument must be a function value, found \{res_name(other)}",
          )
      }
      match param_ty {
        ResInt => ()
        _ =>
          raise FrontendError(
            "'FixedArray::makei' function must take an Int index, found \{res_name(param_ty)}",
          )
      }
      match elem_ty {
        Some(elem) =>
          expect_res(
            ret_ty_, elem, "return type of 'FixedArray::makei' function",
          )
        None => ()
      }
      mk(
        TEFixedArrayMakei(len_typed, fun_typed, ret_ty_),
        ResFixedArray(ret_ty_),
      )
    }
    SArrayMakei(len, fun) => {
      // `Array::makei(len, f)`: element `i` is `f(i)`. The
      // element type comes from the `expected` `Array[T]`
      // context or from the function's own return type. Core's
      // signature is `raise?`; the subset accepts only
      // non-raising closures, as for `FixedArray::makei`.
      let elem_ty = match expected {
        Some(ResArray(elem)) => Some(elem)
        // An unannotated `let` falls back to the enclosing
        // `expected` hint (e.g. the function return type), which
        // is not an `Array` context here — ignore it and infer
        // from the closure, as `FixedArray::makei` does for a
        // missing context.
        Some(_) => None
        None => None
      }
      let len_typed = check_expr_mut_try(
        len,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      require_int(len_typed.ty, "'Array::makei' length")
      let fun_typed = check_expr_mut_try(
        fun,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      let (param_ty, ret_ty_) = match fun_typed.ty {
        ResFn(params, ret) =>
          if params.length() == 1 {
            (params[0], ret)
          } else {
            raise FrontendError(
              "'Array::makei' function must take exactly one argument, found \{res_name(fun_typed.ty)}",
            )
          }
        ResNever =>
          raise FrontendError(
            "'Array::makei' function: expression never returns",
          )
        other =>
          raise FrontendError(
            "'Array::makei' second argument must be a function value, found \{res_name(other)}",
          )
      }
      match param_ty {
        ResInt => ()
        _ =>
          raise FrontendError(
            "'Array::makei' function must take an Int index, found \{res_name(param_ty)}",
          )
      }
      match elem_ty {
        Some(elem) =>
          expect_res(ret_ty_, elem, "return type of 'Array::makei' function")
        None => ()
      }
      mk(TEArrayMakei(len_typed, fun_typed, ret_ty_), ResArray(ret_ty_))
    }
    SFixedArrayFromArray(argument) => {
      let typed = check_expr_mut_try(
        argument, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        ResArray(elem)
        | ResFixedArray(elem)
        | ResArrayView(elem)
        | ResMutArrayView(elem) =>
          mk(TEFixedArrayFromArray(typed, elem), ResFixedArray(elem))
        ResNever =>
          raise FrontendError(
            "'FixedArray::from_array' argument: expression never returns",
          )
        other =>
          raise FrontendError(
            "'FixedArray::from_array' requires an Array, FixedArray, ArrayView or MutArrayView in the subset, found \{res_name(other)}",
          )
      }
    }
    SArrayFromFixedArray(argument) => {
      let typed = check_expr_mut_try(
        argument, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        ResFixedArray(elem) =>
          mk(TEArrayFromFixedArray(typed, elem), ResArray(elem))
        ResNever =>
          raise FrontendError(
            "'Array::from_fixed_array' argument: expression never returns",
          )
        other =>
          raise FrontendError(
            "'Array::from_fixed_array' requires a FixedArray in the subset, found \{res_name(other)}",
          )
      }
    }
    SIsEmpty(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        ResArray(_)
        | ResFixedArray(_)
        | ResArrayView(_)
        | ResMutArrayView(_)
        | ResBytes
        | ResBytesView => mk(TEIsEmpty(typed), ResBool)
        ResMap(_, _) | ResSet(_) => mk(TEContainerIsEmpty(typed), ResBool)
        ResNever =>
          raise FrontendError("'.is_empty()' target: expression never returns")
        other =>
          // A declared `Type::is_empty` on a builtin-receiver type
          // (e.g. `StringBuilder::is_empty`) wins over the
          // container-only dedicated form, mirroring `SToString`'s
          // declared-method fallback.
          match
            try_declared_builtin_method(
              "is_empty", typed, env, mut_env, loops, sigs, ret_ty, generic, records,
              seen, effects, resume_ty, ctx, expected, in_try,
            ) {
            Some(declared) => declared
            None =>
              raise FrontendError(
                "'.is_empty()' is only supported on Array, FixedArray, ArrayView, MutArrayView, Bytes, BytesView, HashMap and HashSet in the subset, found \{res_name(other)}",
              )
          }
      }
    }
    SToString(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match
        try_declared_builtin_method(
          "to_string", typed, env, mut_env, loops, sigs, ret_ty, generic, records,
          seen, effects, resume_ty, ctx, expected, in_try,
        ) {
        Some(declared) => declared
        None =>
          if is_show_ty(typed.ty) {
            mk(TETostring(typed), ResString)
          } else {
            // An opaque builtin receiver (`SourceLoc`, `Error`)
            // with a body `Show` impl (`impl Show for SourceLoc
            // with fn to_string(self)`) dispatches through the
            // impl path, like any other builtin impl.
            match builtin_receiver_of(typed.ty) {
              Some(recv) =>
                match find_impl(ctx, recv, "to_string") {
                  Some(impl_decl) if impl_decl.params.length() == 0 &&
                    impl_decl.type_params.length() == 0 &&
                    impl_decl.impl_type_params.length() == 0 => {
                    let call_ret : Ty = match impl_decl.ret {
                      TyUnit => {
                        let trait_decl = match
                          ctx.traits.get(impl_decl.trait_name) {
                          Some(decl) => decl
                          None =>
                            raise FrontendError(
                              "internal typecheck error: unknown trait '\{impl_decl.trait_name}'",
                            )
                        }
                        let trait_method = match
                          find_trait_method(trait_decl, impl_decl.method) {
                          Some(method_) => method_
                          None =>
                            raise FrontendError(
                              "internal typecheck error: trait '\{impl_decl.trait_name}' has no method '\{impl_decl.method}'",
                            )
                        }
                        let ret : Ty = trait_method.ret
                        ret
                      }
                      other => other
                    }
                    mk(
                      TEImplCall(impl_func_name(impl_decl), typed, []),
                      ty_to_res(resolve_decl_ty(call_ret, ctx)),
                    )
                  }
                  _ =>
                    raise FrontendError(
                      "'.to_string()' is only supported on integer, Float, Double, Bool, String, Bytes, Array and FixedArray (of Show types) in the subset, found \{res_name(typed.ty)}",
                    )
                }
              None =>
                raise FrontendError(
                  "'.to_string()' is only supported on integer, Float, Double, Bool, String, Bytes, Array and FixedArray (of Show types) in the subset, found \{res_name(typed.ty)}",
                )
            }
          }
      }
    }
    SToStringRadix(target, radix) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let radix_typed = check_expr_mut_try(
        radix,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        Some(ResInt),
        in_try,
      )
      expect_strict(radix_typed.ty, TyInt, "'.to_string(radix~)' radix")
      match typed.ty {
        ResInt
        | ResInt64
        | ResUInt
        | ResUInt64
        | ResInt16
        | ResUInt16
        | ResByte => mk(TETostringRadix(typed, radix_typed), ResString)
        other =>
          raise FrontendError(
            "'.to_string(radix~)' is only supported on Int, Int64, UInt, UInt64, Int16, UInt16 and Byte in the subset, found \{res_name(other)}",
          )
      }
    }
    SPrint(target, newline) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      if is_show_ty(typed.ty) {
        mk(TEPrint(typed, newline), ResUnit)
      } else {
        raise FrontendError(
          "'println'/'print' only support integer, Float, Double, Bool, String, Bytes, Array and FixedArray (of Show types) in the subset, found \{res_name(typed.ty)}",
        )
      }
    }
    SAssertEq(lhs, rhs) => {
      let lhs_typed = check_expr_mut_try(
        lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let rhs_typed = check_expr_mut_try(
        rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      if !is_assert_scalar(lhs_typed.ty) {
        raise FrontendError(
          "'assert_eq' only supports Int, Int64, UInt, UInt64, Int16, UInt16, Byte, Char, Float, Double, Bool and String in the subset, found \{res_name(lhs_typed.ty)}",
        )
      }
      if !res_eq(lhs_typed.ty, rhs_typed.ty) {
        raise FrontendError(
          "'assert_eq' requires both operands to have the same type, found \{res_name(lhs_typed.ty)} and \{res_name(rhs_typed.ty)}",
        )
      }
      mk(TEAssertEq(lhs_typed, rhs_typed), ResUnit)
    }
    SAssertTrue(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_bool(typed.ty, "'assert_true'")
      mk(TEAssertTrue(typed), ResUnit)
    }
    SAssertFalse(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_bool(typed.ty, "'assert_false'")
      mk(TEAssertFalse(typed), ResUnit)
    }
    SParseInt(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      if !in_try {
        raise FrontendError(
          "'parse_int' can fail with 'Failure'; call it inside a 'try' block or a function declared with 'raise' in the subset",
        )
      }
      match typed.ty {
        ResString => mk(TEParseInt(typed), ResInt)
        _ =>
          raise FrontendError(
            "'parse_int' expects a String argument in the subset, found \{res_name(typed.ty)}",
          )
      }
    }
    SParseInt64(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      if !in_try {
        raise FrontendError(
          "'parse_int64' can fail with 'Failure'; call it inside a 'try' block or a function declared with 'raise' in the subset",
        )
      }
      match typed.ty {
        ResString => mk(TEParseInt64(typed), ResInt64)
        _ =>
          raise FrontendError(
            "'parse_int64' expects a String argument in the subset, found \{res_name(typed.ty)}",
          )
      }
    }
    SParseUInt(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      if !in_try {
        raise FrontendError(
          "'parse_uint' can fail with 'Failure'; call it inside a 'try' block or a function declared with 'raise' in the subset",
        )
      }
      match typed.ty {
        ResString => mk(TEParseUInt(typed), ResUInt)
        _ =>
          raise FrontendError(
            "'parse_uint' expects a String argument in the subset, found \{res_name(typed.ty)}",
          )
      }
    }
    SParseUInt64(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      if !in_try {
        raise FrontendError(
          "'parse_uint64' can fail with 'Failure'; call it inside a 'try' block or a function declared with 'raise' in the subset",
        )
      }
      match typed.ty {
        ResString => mk(TEParseUInt64(typed), ResUInt64)
        _ =>
          raise FrontendError(
            "'parse_uint64' expects a String argument in the subset, found \{res_name(typed.ty)}",
          )
      }
    }
    SParseDouble(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      if !in_try {
        raise FrontendError(
          "'parse_double' can fail with 'Failure'; call it inside a 'try' block or a function declared with 'raise' in the subset",
        )
      }
      match typed.ty {
        ResString => mk(TEParseDouble(typed), ResDouble)
        _ =>
          raise FrontendError(
            "'parse_double' expects a String argument in the subset, found \{res_name(typed.ty)}",
          )
      }
    }
    SGetenv(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        ResString => {
          let instance_name = instance_key("Option", [res_to_ty(ResString)])
          ensure_instance("Option", false, [res_to_ty(ResString)], ctx)
          mk(TEGetenv(typed), ResEnum(instance_name))
        }
        _ =>
          raise FrontendError(
            "'getenv' expects a String argument in the subset, found \{res_name(typed.ty)}",
          )
      }
    }
    SSetenv(key, value) => {
      let key_typed = check_expr_mut_try(
        key, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let value_typed = check_expr_mut_try(
        value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match key_typed.ty {
        ResString =>
          match value_typed.ty {
            ResString => mk(TESetenv(key_typed, value_typed), ResUnit)
            _ =>
              raise FrontendError(
                "'setenv' expects String arguments in the subset, found \{res_name(key_typed.ty)} and \{res_name(value_typed.ty)}",
              )
          }
        _ =>
          raise FrontendError(
            "'setenv' expects String arguments in the subset, found \{res_name(key_typed.ty)} and \{res_name(value_typed.ty)}",
          )
      }
    }
    SUnsetenv(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        ResString => mk(TEUnsetenv(typed), ResUnit)
        _ =>
          raise FrontendError(
            "'unsetenv' expects a String argument in the subset, found \{res_name(typed.ty)}",
          )
      }
    }
    SFileRead(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      if !in_try {
        raise FrontendError(
          "'read_file' can fail with 'Failure'; call it inside a 'try' block or a function declared with 'raise' in the subset",
        )
      }
      match typed.ty {
        ResString => mk(TEFileRead(typed), ResString)
        _ =>
          raise FrontendError(
            "'read_file' expects a String argument in the subset, found \{res_name(typed.ty)}",
          )
      }
    }
    SFileWrite(path, data) => {
      let path_typed = check_expr_mut_try(
        path, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let data_typed = check_expr_mut_try(
        data, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      if !in_try {
        raise FrontendError(
          "'write_file' can fail with 'Failure'; call it inside a 'try' block or a function declared with 'raise' in the subset",
        )
      }
      match path_typed.ty {
        ResString =>
          match data_typed.ty {
            ResBytes => mk(TEFileWrite(path_typed, data_typed), ResUnit)
            _ =>
              raise FrontendError(
                "'write_file' expects a String path and Bytes data in the subset, found \{res_name(path_typed.ty)} and \{res_name(data_typed.ty)}",
              )
          }
        _ =>
          raise FrontendError(
            "'write_file' expects a String path and Bytes data in the subset, found \{res_name(path_typed.ty)} and \{res_name(data_typed.ty)}",
          )
      }
    }
    SFileExists(target) => {
      let typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match typed.ty {
        ResString => mk(TEFileExists(typed), ResBool)
        _ =>
          raise FrontendError(
            "'file_exists' expects a String argument in the subset, found \{res_name(typed.ty)}",
          )
      }
    }
    SGet(target, index) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResMap(key_ty, value_ty) => {
          let key_typed = check_expr_mut_try(
            index, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          expect_res(key_typed.ty, key_ty, "argument of '.get'")
          let instance_name = instance_key("Option", [res_to_ty(value_ty)])
          ensure_instance("Option", false, [res_to_ty(value_ty)], ctx)
          mk(TEHashMapGet(target_typed, key_typed), ResEnum(instance_name))
        }
        ResArray(elem)
        | ResFixedArray(elem)
        | ResArrayView(elem)
        | ResMutArrayView(elem) => {
          let elem_ty = elem
          let index_typed = check_expr_mut_try(
            index, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          match index_typed.ty {
            ResInt | ResByte => ()
            _ =>
              raise FrontendError(
                "operand of '.get()' index: expected Int, found \{res_name(index_typed.ty)}",
              )
          }
          let instance_name = instance_key("Option", [res_to_ty(elem_ty)])
          ensure_instance("Option", false, [res_to_ty(elem_ty)], ctx)
          mk(TEGet(target_typed, index_typed), ResEnum(instance_name))
        }
        ResBytes => {
          let elem_ty = ResByte
          let index_typed = check_expr_mut_try(
            index, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          match index_typed.ty {
            ResInt | ResByte => ()
            _ =>
              raise FrontendError(
                "operand of '.get()' index: expected Int, found \{res_name(index_typed.ty)}",
              )
          }
          let instance_name = instance_key("Option", [res_to_ty(elem_ty)])
          ensure_instance("Option", false, [res_to_ty(elem_ty)], ctx)
          mk(TEGet(target_typed, index_typed), ResEnum(instance_name))
        }
        // `String::get` / `StringView::get` (core `%string.get_opt`
        // / `%stringview.get_opt`): the UTF-16 code unit, `None`
        // out of range.
        ResString | ResStringView => {
          let index_typed = check_expr_mut_try(
            index, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          match index_typed.ty {
            ResInt | ResByte => ()
            _ =>
              raise FrontendError(
                "operand of '.get()' index: expected Int, found \{res_name(index_typed.ty)}",
              )
          }
          let instance_name = instance_key("Option", [TyUInt16])
          ensure_instance("Option", false, [TyUInt16], ctx)
          mk(TEGet(target_typed, index_typed), ResEnum(instance_name))
        }
        ResReadOnlyArray(elem) => {
          let index_typed = check_expr_mut_try(
            index, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          match index_typed.ty {
            ResInt | ResByte => ()
            _ =>
              raise FrontendError(
                "operand of '.get()' index: expected Int, found \{res_name(index_typed.ty)}",
              )
          }
          let instance_name = instance_key("Option", [res_to_ty(elem)])
          ensure_instance("Option", false, [res_to_ty(elem)], ctx)
          mk(TEGet(target_typed, index_typed), ResEnum(instance_name))
        }
        // `BytesView::get` (core `%bytesview.get_opt`): the byte
        // at `start + index`, `None` out of range. `lower_get`
        // already carries the ResBytesView some/none branch.
        ResBytesView => {
          let elem_ty = ResByte
          let index_typed = check_expr_mut_try(
            index, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          match index_typed.ty {
            ResInt | ResByte => ()
            _ =>
              raise FrontendError(
                "operand of '.get()' index: expected Int, found \{res_name(index_typed.ty)}",
              )
          }
          let instance_name = instance_key("Option", [res_to_ty(elem_ty)])
          ensure_instance("Option", false, [res_to_ty(elem_ty)], ctx)
          mk(TEGet(target_typed, index_typed), ResEnum(instance_name))
        }
        ResNever =>
          raise FrontendError("'.get()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.get()' target: expected an Array, FixedArray, ArrayView, MutArrayView, Bytes, BytesView, String, StringView, ReadOnlyArray or HashMap type, found \{res_name(other)}",
          )
      }
    }
    SSet(target, index, value) =>
      match target {
        SVar(name) => {
          // Dispatch on the `let mut` binding's type: a `HashMap`
          // takes a key and a value; an Array takes an index and an
          // element.
          let container_ty = match mut_env.get(name) {
            Some(ty) => ty
            None =>
              raise FrontendError(
                "'.set()' receiver '\{name}' must be a 'let mut' variable in the subset",
              )
          }
          match container_ty {
            TyMap(key_ty, value_ty) => {
              let key_res = ty_to_res(key_ty)
              let value_res = ty_to_res(value_ty)
              let key_typed = check_expr_mut_try(
                index, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, expected, in_try,
              )
              expect_res(key_typed.ty, key_res, "argument of '.set'")
              let value_typed = check_expr_mut_try(
                value, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, expected, in_try,
              )
              expect_res(value_typed.ty, value_res, "argument of '.set'")
              mk(
                TEHashMapSet(name, key_res, value_res, key_typed, value_typed),
                ResUnit,
              )
            }
            TyMutArrayView(elem) => {
              // Core `MutArrayView::set`: same shape as the Array
              // case, but the write passes through the view's
              // `{ buf, start, length }` object into the backing
              // array; the receiver must be `let mut`.
              let elem_res = ty_to_res(elem)
              let index_typed = check_expr_mut_try(
                index, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, expected, in_try,
              )
              require_int(index_typed.ty, "'.set()' index")
              let value_typed = check_expr_mut_try(
                value, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, expected, in_try,
              )
              expect_res(value_typed.ty, elem_res, "argument of '.set'")
              mk(
                TESet(name, ResMutArrayView(elem_res), index_typed, value_typed),
                ResUnit,
              )
            }
            TyFixedArray(elem) => {
              // Core `FixedArray::set`: same shape as the Array
              // case, but the write is bounds-checked against the
              // header `meta` (the lowering traps out of range).
              let elem_res = ty_to_res(elem)
              let index_typed = check_expr_mut_try(
                index, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, expected, in_try,
              )
              require_int(index_typed.ty, "'.set()' index")
              let value_typed = check_expr_mut_try(
                value, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, expected, in_try,
              )
              expect_res(value_typed.ty, elem_res, "argument of '.set'")
              mk(
                TESet(name, ResFixedArray(elem_res), index_typed, value_typed),
                ResUnit,
              )
            }
            TyBytes => {
              // Frontend extension (core has no `Bytes::set` -- core
              // `Bytes` is immutable): write through the `let mut`
              // binding's `i8` payload; out-of-bounds traps. A
              // `Byte` index is accepted as its `i32` container
              // value, like `Bytes[i]`.
              let index_typed = check_expr_mut_try(
                index, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, expected, in_try,
              )
              match index_typed.ty {
                ResInt | ResByte => ()
                _ =>
                  raise FrontendError(
                    "operand of 'array index': expected Int, found \{res_name(index_typed.ty)}",
                  )
              }
              let value_typed = check_expr_mut_try(
                value, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, expected, in_try,
              )
              expect_res(value_typed.ty, ResByte, "argument of '.set'")
              mk(TESet(name, ResBytes, index_typed, value_typed), ResUnit)
            }
            _ => {
              let elem_ty = mut_array_elem_ty(name, mut_env, "set")
              let index_typed = check_expr_mut_try(
                index, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, expected, in_try,
              )
              require_int(index_typed.ty, "'.set()' index")
              let value_typed = check_expr_mut_try(
                value, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, expected, in_try,
              )
              expect_res(value_typed.ty, elem_ty, "argument of '.set'")
              mk(
                TESet(name, ResArray(elem_ty), index_typed, value_typed),
                ResUnit,
              )
            }
          }
        }
        _ =>
          raise FrontendError(
            "'.set()' receiver must be a 'let mut' variable in the subset",
          )
      }
    SContains(target, value) => {
      // `contains` is shared by `Array::contains`,
      // `String::contains`, `HashMap::contains` and
      // `HashSet::contains`; dispatch on the receiver type.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResMap(key_ty, _) => {
          let key_typed = check_expr_mut_try(
            value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          expect_res(key_typed.ty, key_ty, "argument of '.contains'")
          mk(TEHashMapContains(target_typed, key_typed), ResBool)
        }
        ResSet(elem_ty) => {
          let elem_typed = check_expr_mut_try(
            value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          expect_res(elem_typed.ty, elem_ty, "argument of '.contains'")
          mk(TEHashSetContains(target_typed, elem_typed), ResBool)
        }
        ResString => {
          let sub_typed = check_expr_mut_try(
            value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          match sub_typed.ty {
            ResString => ()
            _ =>
              raise FrontendError(
                "'.contains()' argument must be a String in the subset, found \{res_name(sub_typed.ty)}",
              )
          }
          mk(TEStringContains(target_typed, sub_typed), ResBool)
        }
        ResArray(elem_ty)
        | ResFixedArray(elem_ty)
        | ResArrayView(elem_ty)
        | ResMutArrayView(elem_ty) => {
          match elem_ty {
            ResInt | ResBool | ResString | ResChar => ()
            _ =>
              raise FrontendError(
                "'.contains()' is only supported on Array[Int], Array[Bool], Array[String], FixedArray[Int], FixedArray[Bool], FixedArray[String] and the corresponding ArrayView/MutArrayView types in the subset, found \{res_name(target_typed.ty)}",
              )
          }
          let value_typed = check_expr_mut_try(
            value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          expect_res(value_typed.ty, elem_ty, "argument of '.contains'")
          mk(TEContains(target_typed, value_typed), ResBool)
        }
        ResNever =>
          raise FrontendError("'.contains()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.contains()' target: expected an Array, FixedArray, ArrayView, String, HashMap or HashSet, found \{res_name(other)}",
          )
      }
    }
    SSlice(target, start, end_opt) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let elem_ty = match target_typed.ty {
        ResArray(elem) => elem
        ResNever =>
          raise FrontendError("'.slice()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.slice()' target: expected an Array type, found \{res_name(other)}",
          )
      }
      let start_typed = check_expr_mut_try(
        start, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(start_typed.ty, "'.slice()' start")
      let end_typed = match end_opt {
        Some(end) => {
          let typed = check_expr_mut_try(
            end, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          require_int(typed.ty, "'.slice()' end")
          Some(typed)
        }
        None => None
      }
      mk(TESlice(target_typed, start_typed, end_typed), ResArray(elem_ty))
    }
    SRev(target) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let elem_ty = match target_typed.ty {
        ResArray(elem) => elem
        ResNever =>
          raise FrontendError("'.rev()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.rev()' target: expected an Array type, found \{res_name(other)}",
          )
      }
      mk(TERev(target_typed), ResArray(elem_ty))
    }
    SRevInPlace(name) => {
      let elem_ty = mut_array_elem_ty(name, mut_env, "rev_in_place")
      mk(TERevInPlace(name, elem_ty), ResUnit)
    }
    SSort(name) => {
      let elem_ty = mut_sort_elem_ty(name, mut_env, "sort")
      if !is_sortable_elem(elem_ty) {
        raise FrontendError(
          "'.sort()' is only supported on Int, Int64, UInt, UInt64, Int16, UInt16, Byte, Char, Float and Double arrays in the subset, found Array[\{res_name(elem_ty)}]",
        )
      }
      mk(TESort(name, elem_ty), ResUnit)
    }
    SSortBy(name, cmp) => {
      let elem_ty = mut_sort_elem_ty(name, mut_env, "sort_by")
      if !is_sortable_elem(elem_ty) {
        raise FrontendError(
          "'.sort_by()' is only supported on Int, Int64, UInt, UInt64, Int16, UInt16, Byte, Char, Float and Double arrays in the subset, found Array[\{res_name(elem_ty)}]",
        )
      }
      // The expected comparator signature projects onto inline
      // closure bodies (literal types such as `Some`/`None` would
      // infer the instance), but closure parameter annotations are
      // mandatory in the subset, so param shapes are checked here
      // from the checked function's type.
      let cmp_typed = check_expr_mut_try(
        cmp,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        Some(ResFn([elem_ty, elem_ty], ResInt)),
        in_try,
      )
      match cmp_typed.ty {
        ResFn(params, ret) =>
          if params.length() == 2 &&
            res_eq(params[0], elem_ty) &&
            res_eq(params[1], elem_ty) &&
            res_eq(ret, ResInt) {
            mk(TESortBy(name, elem_ty, cmp_typed), ResUnit)
          } else {
            raise FrontendError(
              "'.sort_by()' comparator must be a ( \{res_name(elem_ty)}, \{res_name(elem_ty)} ) -> Int function, found \{res_name(cmp_typed.ty)}",
            )
          }
        other =>
          raise FrontendError(
            "'.sort_by()' comparator must be a function value, found \{res_name(other)}",
          )
      }
    }
    SSortByKey(name, map) => {
      let elem_ty = mut_sort_elem_ty(name, mut_env, "sort_by_key")
      // The element type is unrestricted: the key function maps each
      // element to an ordered-scalar key. The key type cannot be
      // projected into the expected signature up front (it is
      // inferred from the checked function), so `expected` is None —
      // the same rationale as `sort_by`'s comparator check, minus the
      // return projection. Inline closure parameters are annotated
      // mandatorily, so the shape is checked from the result type.
      let map_typed = check_expr_mut_try(
        map,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      match map_typed.ty {
        ResFn(params, ret) =>
          if params.length() == 1 && res_eq(params[0], elem_ty) {
            if is_sortable_elem(ret) {
              mk(TESortByKey(name, elem_ty, ret, map_typed), ResUnit)
            } else {
              raise FrontendError(
                "'.sort_by_key()' key type must be Int, Int64, UInt, UInt64, Int16, UInt16, Byte, Char, Float or Double in the subset, found \{res_name(ret)}",
              )
            }
          } else {
            raise FrontendError(
              "'.sort_by_key()' key function must be a ( \{res_name(elem_ty)} ) -> Int, Int64, UInt, UInt64, Int16, UInt16, Byte, Char, Float or Double function, found \{res_name(map_typed.ty)}",
            )
          }
        other =>
          raise FrontendError(
            "'.sort_by_key()' key function must be a function value, found \{res_name(other)}",
          )
      }
    }
    SRevInPlaceView(receiver) => {
      let receiver_typed = check_expr_mut_try(
        receiver,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      match receiver_typed.ty {
        ResMutArrayView(elem) =>
          mk(TERevInPlaceView(receiver_typed, elem), ResUnit)
        ResNever =>
          raise FrontendError(
            "'.rev_in_place()' receiver: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.rev_in_place()' on a non-'let mut' receiver requires a MutArrayView type in the subset, found \{res_name(other)}",
          )
      }
    }
    SSortView(receiver) => {
      let receiver_typed = check_expr_mut_try(
        receiver,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      match receiver_typed.ty {
        ResMutArrayView(elem) =>
          if is_sortable_elem(elem) {
            mk(TESortView(receiver_typed, elem), ResUnit)
          } else {
            raise FrontendError(
              "'.sort()' is only supported on Int, Int64, UInt, UInt64, Int16, UInt16, Byte, Char, Float and Double arrays in the subset, found MutArrayView[\{res_name(elem)}]",
            )
          }
        ResNever =>
          raise FrontendError("'.sort()' receiver: expression never returns")
        other =>
          raise FrontendError(
            "'.sort()' on a non-'let mut' receiver requires a MutArrayView type in the subset, found \{res_name(other)}",
          )
      }
    }
    SSortByView(receiver, cmp) => {
      let receiver_typed = check_expr_mut_try(
        receiver,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      let elem_ty = match receiver_typed.ty {
        ResMutArrayView(elem) => elem
        ResNever =>
          raise FrontendError("'.sort_by()' receiver: expression never returns")
        other =>
          raise FrontendError(
            "'.sort_by()' on a non-'let mut' receiver requires a MutArrayView type in the subset, found \{res_name(other)}",
          )
      }
      if !is_sortable_elem(elem_ty) {
        raise FrontendError(
          "'.sort_by()' is only supported on Int, Int64, UInt, UInt64, Int16, UInt16, Byte, Char, Float and Double arrays in the subset, found MutArrayView[\{res_name(elem_ty)}]",
        )
      }
      let cmp_typed = check_expr_mut_try(
        cmp,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        Some(ResFn([elem_ty, elem_ty], ResInt)),
        in_try,
      )
      match cmp_typed.ty {
        ResFn(params, ret) =>
          if params.length() == 2 &&
            res_eq(params[0], elem_ty) &&
            res_eq(params[1], elem_ty) &&
            res_eq(ret, ResInt) {
            mk(TESortByView(receiver_typed, elem_ty, cmp_typed), ResUnit)
          } else {
            raise FrontendError(
              "'.sort_by()' comparator must be a ( \{res_name(elem_ty)}, \{res_name(elem_ty)} ) -> Int function, found \{res_name(cmp_typed.ty)}",
            )
          }
        other =>
          raise FrontendError(
            "'.sort_by()' comparator must be a function value, found \{res_name(other)}",
          )
      }
    }
    SSortByKeyView(receiver, map) => {
      let receiver_typed = check_expr_mut_try(
        receiver,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      let elem_ty = match receiver_typed.ty {
        ResMutArrayView(elem) => elem
        ResNever =>
          raise FrontendError(
            "'.sort_by_key()' receiver: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.sort_by_key()' on a non-'let mut' receiver requires a MutArrayView type in the subset, found \{res_name(other)}",
          )
      }
      let map_typed = check_expr_mut_try(
        map,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      match map_typed.ty {
        ResFn(params, ret) =>
          if params.length() == 1 && res_eq(params[0], elem_ty) {
            if is_sortable_elem(ret) {
              mk(
                TESortByKeyView(receiver_typed, elem_ty, ret, map_typed),
                ResUnit,
              )
            } else {
              raise FrontendError(
                "'.sort_by_key()' key type must be Int, Int64, UInt, UInt64, Int16, UInt16, Byte, Char, Float or Double in the subset, found \{res_name(ret)}",
              )
            }
          } else {
            raise FrontendError(
              "'.sort_by_key()' key function must be a ( \{res_name(elem_ty)} ) -> Int, Int64, UInt, UInt64, Int16, UInt16, Byte, Char, Float or Double function, found \{res_name(map_typed.ty)}",
            )
          }
        other =>
          raise FrontendError(
            "'.sort_by_key()' key function must be a function value, found \{res_name(other)}",
          )
      }
    }
    SCopy(target) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResArray(elem) => mk(TECopy(target_typed), ResArray(elem))
        ResMap(_, _) => mk(TEHashMapCopy(target_typed), target_typed.ty)
        ResSet(_) => mk(TEHashSetCopy(target_typed), target_typed.ty)
        ResNever =>
          raise FrontendError("'.copy()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.copy()' target: expected an Array, HashMap or HashSet type, found \{res_name(other)}",
          )
      }
    }
    SContainsAll(target, other) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let elem_ty = match target_typed.ty {
        ResArray(elem) | ResArrayView(elem) | ResMutArrayView(elem) => elem
        ResNever =>
          raise FrontendError(
            "'.contains_all()' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.contains_all()' target: expected an Array, ArrayView or MutArrayView type, found \{res_name(other)}",
          )
      }
      match elem_ty {
        ResInt | ResBool | ResString | ResChar => ()
        _ =>
          raise FrontendError(
            "'.contains_all()' is only supported on Array[Int], Array[Bool], Array[String] and the corresponding ArrayView/MutArrayView types in the subset, found \{res_name(target_typed.ty)}",
          )
      }
      let other_typed = check_expr_mut_try(
        other, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match other_typed.ty {
        ResArray(elem2) | ResArrayView(elem2) | ResMutArrayView(elem2) =>
          if !res_eq(elem2, elem_ty) {
            raise FrontendError(
              "'.contains_all()' argument must be an Array[\{res_name(elem_ty)}], found \{res_name(other_typed.ty)}",
            )
          }
        ResNever =>
          raise FrontendError(
            "'.contains_all()' argument: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.contains_all()' argument: expected an Array type, found \{res_name(other)}",
          )
      }
      mk(TEContainsAll(target_typed, other_typed), ResBool)
    }
    SConcat(target, other) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      // A `SVar` receiver reaches here as the array form; a bound
      // Iter (`it.concat(other)`) is dispatched on its type.
      match target_typed.ty {
        ResIter(elem) => {
          let other_typed = check_iter_receiver(
            other, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, "'.concat()' argument",
          )
          match other_typed.ty {
            ResIter(other_elem) =>
              if res_eq(other_elem, elem) {
                mk(TEIterConcat(target_typed, other_typed), ResIter(elem))
              } else {
                raise FrontendError(
                  "'.concat()' argument element type \{res_name(other_elem)} does not match the receiver element type \{res_name(elem)}",
                )
              }
            _ =>
              raise FrontendError(
                "internal typecheck error: '.concat()' argument is not an Iter",
              )
          }
        }
        _ => {
          let elem_ty = match target_typed.ty {
            ResArray(elem) => elem
            ResNever =>
              raise FrontendError(
                "'.concat()' target: expression never returns",
              )
            other =>
              raise FrontendError(
                "'.concat()' target: expected an Array type, found \{res_name(other)}",
              )
          }
          let other_typed = check_expr_mut_try(
            other, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          expect_res(other_typed.ty, ResArray(elem_ty), "argument of '.concat'")
          mk(TEConcat(target_typed, other_typed), ResArray(elem_ty))
        }
      }
    }
    SArrayView(target, start_opt, end_opt) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      // Core `_[_:_]` on `Bytes`/`BytesView` is the `BytesView`
      // clamped slice (e.g. `Bytes::find`'s `target[:]`): route to
      // the byte clamped-view nodes, which build a `BytesView`.
      // `Bytes` transfers its fresh owned reference; a `BytesView`
      // rebases onto the backing bytes.
      let is_bytes_slice = match target_typed.ty {
        ResBytes | ResBytesView => true
        _ => false
      }
      // Core `_[_:_]` alias of `clamped_view`: `MutArrayView` is
      // also a valid receiver (its result is still a read-only
      // `ArrayView[T]`, clamped against the current window).
      let elem_ty = match target_typed.ty {
        ResArray(elem) => elem
        ResFixedArray(elem) => elem
        ResArrayView(elem) => elem
        ResMutArrayView(elem) => elem
        ResBytes | ResBytesView => ResByte
        ResNever =>
          raise FrontendError("array view target: expression never returns")
        other =>
          raise FrontendError(
            "array view target: expected an Array, FixedArray, ArrayView, MutArrayView, Bytes or BytesView type, found \{res_name(other)}",
          )
      }
      let start_typed = match start_opt {
        Some(start) => {
          let typed = check_expr_mut_try(
            start, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          require_int(typed.ty, "array view start")
          Some(typed)
        }
        None => None
      }
      let end_typed = match end_opt {
        Some(end) => {
          let typed = check_expr_mut_try(
            end, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          require_int(typed.ty, "array view end")
          Some(typed)
        }
        None => None
      }
      if is_bytes_slice {
        match target_typed.ty {
          ResBytes =>
            mk(
              TEBytesArrayClampedView(target_typed, start_typed, end_typed),
              ResBytesView,
            )
          _ =>
            mk(
              TEBytesClampedView(target_typed, start_typed, end_typed),
              ResBytesView,
            )
        }
      } else {
        mk(
          TEArrayView(target_typed, start_typed, end_typed),
          ResArrayView(elem_ty),
        )
      }
    }
    SMutArrayView(target, start_opt, end_opt) => {
      // Core `Array::mut_view` / `MutArrayView::mut_view`. Both
      // sources are writable windows: an Array's fresh owned
      // reference transfers into the view, a MutArrayView rebases
      // onto the original backing array. Read-only ArrayView is
      // rejected: a writable window must not be derived from a
      // read-only one.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let elem_ty = match target_typed.ty {
        ResArray(elem) => elem
        ResFixedArray(elem) => elem
        ResMutArrayView(elem) => elem
        ResNever =>
          raise FrontendError("mut view target: expression never returns")
        other =>
          raise FrontendError(
            "mut view target: expected an Array, FixedArray or MutArrayView type, found \{res_name(other)}",
          )
      }
      let start_typed = match start_opt {
        Some(start) => {
          let typed = check_expr_mut_try(
            start, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          require_int(typed.ty, "mut view start")
          Some(typed)
        }
        None => None
      }
      let end_typed = match end_opt {
        Some(end) => {
          let typed = check_expr_mut_try(
            end, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          require_int(typed.ty, "mut view end")
          Some(typed)
        }
        None => None
      }
      mk(
        TEMutArrayView(target_typed, start_typed, end_typed),
        ResMutArrayView(elem_ty),
      )
    }
    SExactView(target, start_opt, end_opt) => {
      // Core `Array::exact_view` / `ArrayView::exact_view` /
      // `MutArrayView::exact_view` / `FixedArray::exact_view` (the
      // deprecated `view`/`sub` aliases land here too) and
      // `Bytes::exact_view` / `BytesView::exact_view` (`%bytes.view`
      // / `%bytesview.view`), plus `String::exact_view` /
      // `StringView::exact_view` (`%string.view` /
      // `%stringview.view`): a bounds-checked read-only window;
      // `start`/`end` are relative to the receiver (the array's own
      // indices for `Array`/`FixedArray`/`Bytes`, the current view's
      // window for the view kinds). Out-of-bounds traps at lowering.
      // Bytes receivers route to `TEBytesExactView` (result
      // `BytesView`); the shared `lower_view` skeleton handles both
      // with the matching layout key. String receivers stay on
      // `TEExactView` (result `StringView`): lowering dispatches
      // on the receiver type to the surrogate-aware string path.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let is_bytes = match target_typed.ty {
        ResBytes | ResBytesView => true
        _ => false
      }
      let is_string = match target_typed.ty {
        ResString | ResStringView => true
        _ => false
      }
      let elem_ty = match target_typed.ty {
        ResArray(elem) => elem
        ResFixedArray(elem) => elem
        ResReadOnlyArray(elem) => elem
        ResArrayView(elem) => elem
        ResMutArrayView(elem) => elem
        ResBytes | ResBytesView => ResByte
        ResString | ResStringView => ResUInt16
        ResNever =>
          raise FrontendError(
            "'.exact_view()' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.exact_view()' target: expected an Array, FixedArray, ArrayView, MutArrayView, ReadOnlyArray, Bytes, BytesView, String or StringView type, found \{res_name(other)}",
          )
      }
      let start_typed = match start_opt {
        Some(start) => {
          let typed = check_expr_mut_try(
            start, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          require_int(typed.ty, "'.exact_view()' start")
          Some(typed)
        }
        None => None
      }
      let end_typed = match end_opt {
        Some(end) => {
          let typed = check_expr_mut_try(
            end, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          require_int(typed.ty, "'.exact_view()' end")
          Some(typed)
        }
        None => None
      }
      if is_bytes {
        mk(TEBytesExactView(target_typed, start_typed, end_typed), ResBytesView)
      } else if is_string {
        mk(TEExactView(target_typed, start_typed, end_typed), ResStringView)
      } else {
        mk(
          TEExactView(target_typed, start_typed, end_typed),
          ResArrayView(elem_ty),
        )
      }
    }
    SClampedView(target, start_opt, end_opt) => {
      // Core `ArrayView::clamped_view` / `Array::clamped_view` /
      // `MutArrayView::clamped_view` / `FixedArray::clamped_view`:
      // a sub-view with `start`/`end` each clamped into `[0, length]`
      // and `hi = max(hi, lo)`; never traps. The receiver kind picks
      // the typed node: `Array`/`FixedArray` transfer their fresh
      // owned reference, the two view kinds rebase onto the backing
      // array and drop the source view.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      // `Bytes`/`BytesView` receivers (`%bytes.clamped_view` /
      // `%bytesview.clamped_view`) share the clamp math but build a
      // `BytesView` instead; `is_bytes` routes them to the byte
      // nodes below (length via `header_meta_ptr` for `Bytes`,
      // field 2 + rebase for `BytesView`).
      let is_bytes = match target_typed.ty {
        ResBytes | ResBytesView => true
        _ => false
      }
      let is_string = match target_typed.ty {
        ResString | ResStringView => true
        _ => false
      }
      let (elem_ty, from_array, from_mut) = match target_typed.ty {
        ResArray(elem) => (elem, true, false)
        // FixedArray / ReadOnlyArray share Array's headed layout, so
        // they route to the same TEArrayClampedView node:
        // `lower_array_clamped_view` reads the length via
        // `header_meta_ptr` and transfers the fresh owned reference
        // into the view.
        ResFixedArray(elem) => (elem, true, false)
        ResReadOnlyArray(elem) => (elem, true, false)
        ResArrayView(elem) => (elem, false, false)
        ResMutArrayView(elem) => (elem, false, true)
        ResBytes | ResBytesView => (ResByte, false, false)
        ResString | ResStringView => (ResUInt16, false, false)
        ResNever =>
          raise FrontendError(
            "'.clamped_view()' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.clamped_view()' target: expected an Array, FixedArray, ArrayView, MutArrayView, ReadOnlyArray, Bytes, BytesView, String or StringView type, found \{res_name(other)}",
          )
      }
      let start_typed = match start_opt {
        Some(start) => {
          let typed = check_expr_mut_try(
            start, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          require_int(typed.ty, "'.clamped_view()' start")
          Some(typed)
        }
        None => None
      }
      let end_typed = match end_opt {
        Some(end) => {
          let typed = check_expr_mut_try(
            end, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          require_int(typed.ty, "'.clamped_view()' end")
          Some(typed)
        }
        None => None
      }
      if is_string {
        mk(TEClampedView(target_typed, start_typed, end_typed), ResStringView)
      } else if is_bytes {
        match target_typed.ty {
          ResBytes =>
            mk(
              TEBytesArrayClampedView(target_typed, start_typed, end_typed),
              ResBytesView,
            )
          _ =>
            mk(
              TEBytesClampedView(target_typed, start_typed, end_typed),
              ResBytesView,
            )
        }
      } else {
        let typed_expr = if from_array {
          TEArrayClampedView(target_typed, start_typed, end_typed)
        } else if from_mut {
          TEMutClampedView(target_typed, start_typed, end_typed)
        } else {
          TEClampedView(target_typed, start_typed, end_typed)
        }
        mk(typed_expr, ResArrayView(elem_ty))
      }
    }
    SStartOffset(target) => {
      // Core `ArrayView::start_offset` / `MutArrayView::start_offset`:
      // the view's absolute start index in the backing array.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        // `StringView` and `BytesView` share the `{ buf, start,
        // end }` view layout, so the same field-1 load serves
        // their `start_offset()` too (core delegates to `start()`).
        ResArrayView(_) | ResMutArrayView(_) | ResStringView | ResBytesView =>
          ()
        ResNever =>
          raise FrontendError(
            "'.start_offset()' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.start_offset()' target: expected an ArrayView, MutArrayView, StringView or BytesView type, found \{res_name(other)}",
          )
      }
      mk(TEStartOffset(target_typed), ResInt)
    }
    SUnsafeGet(target, index) => {
      // Core `ArrayView::unsafe_get(index : Int32)` /
      // `MutArrayView::unsafe_get` / `BytesView::unsafe_get` /
      // `Array::unsafe_get` (`%array.unsafe_get`): unchecked load
      // at `buf[start + index]` (view receivers) or `buf[index]`
      // (`Array`), no bounds check (out-of-bounds is UB).
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      // `FixedArray::unsafe_get` / `UninitializedArray::unsafe_get`
      // (core intrinsic `%fixedarray.unsafe_get`): unchecked load
      // at `buf[index]`, lowered through the intrinsic's own
      // `TEPrim` arm.
      match target_typed.ty {
        ResFixedArray(elem) | ResUninitializedArray(elem) => {
          let index_typed = check_expr_mut_try(
            index, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          require_int(index_typed.ty, "'.unsafe_get()' index")
          return mk(
            TEPrim("%fixedarray.unsafe_get", [target_typed, index_typed]),
            elem,
          )
        }
        _ => ()
      }
      let elem_ty = match target_typed.ty {
        ResArray(elem) | ResArrayView(elem) | ResMutArrayView(elem) => elem
        ResBytesView => ResByte
        ResStringView | ResString => ResUInt16
        ResNever =>
          raise FrontendError(
            "'.unsafe_get()' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.unsafe_get()' target: expected an Array, ArrayView, MutArrayView, BytesView, String, StringView, FixedArray or UninitializedArray type, found \{res_name(other)}",
          )
      }
      // The index is an `Int` offset: it is checked without the
      // enclosing `expected` (the element type must not retype a
      // literal index, e.g. `str.unsafe_get(0)` in a `UInt16`
      // context).
      let index_typed = check_expr_mut_try(
        index,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      // A `Byte` index is accepted as its `i32` container value,
      // like `SIndexGet` / `SGet` (the `expected` hint can type a
      // numeric literal as `Byte` when the enclosing function
      // returns `Byte`).
      match index_typed.ty {
        ResInt | ResByte => ()
        _ =>
          raise FrontendError(
            "operand of ''.unsafe_get()' index': expected Int, found \{res_name(index_typed.ty)}",
          )
      }
      mk(TEUnsafeGet(target_typed, index_typed), elem_ty)
    }
    SUnsafeSet(target, index, value) => {
      // Core `MutArrayView::unsafe_set(index : Int32, value : T)` /
      // `Array::unsafe_set` (`%array.unsafe_set`): unchecked store
      // at `buf[start + index]` (view receiver) or `buf[index]`
      // (`Array`), no bounds check. Expression-level like `v[i] = x`
      // — any receiver expression is valid, no `let mut` slot
      // needed.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let elem_ty = match target_typed.ty {
        ResMutArrayView(elem) | ResArray(elem) => elem
        ResNever =>
          raise FrontendError(
            "'.unsafe_set()' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.unsafe_set()' target: expected an Array or MutArrayView type, found \{res_name(other)}",
          )
      }
      let index_typed = check_expr_mut_try(
        index, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(index_typed.ty, "'.unsafe_set()' index")
      let value_typed = check_expr_mut_try(
        value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      expect_res(value_typed.ty, elem_ty, "argument of '.unsafe_set'")
      mk(TEUnsafeSet(target_typed, index_typed, value_typed), ResUnit)
    }
    SUnsafeView(target, start, end) => {
      // Core `ArrayView::unsafe_view(start~ : Int32, end~ : Int32)` /
      // `MutArrayView::unsafe_view` / `FixedArray::unsafe_view` /
      // `Array::unsafe_view` (`%array.unsafe_view`) /
      // `BytesView::unsafe_view` (`%bytesview.unsafe_view`):
      // unchecked sub-view (both bounds required labelled, enforced
      // at extraction). Bounds are relative to the current view
      // window for view receivers, to the container start for
      // `Array` / `FixedArray` receivers. No bounds check at
      // lowering. A `BytesView` receiver routes to
      // `TEBytesUnsafeView` (result `BytesView`).
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let is_bytes_view = match target_typed.ty {
        ResBytesView => true
        _ => false
      }
      let elem_ty = match target_typed.ty {
        ResArray(elem)
        | ResArrayView(elem)
        | ResMutArrayView(elem)
        | ResFixedArray(elem) => elem
        ResBytesView => ResByte
        ResNever =>
          raise FrontendError(
            "'.unsafe_view()' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.unsafe_view()' target: expected an Array, ArrayView, MutArrayView, FixedArray or BytesView type, found \{res_name(other)}",
          )
      }
      let start_typed = check_expr_mut_try(
        start, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(start_typed.ty, "'.unsafe_view()' start")
      let end_typed = check_expr_mut_try(
        end, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(end_typed.ty, "'.unsafe_view()' end")
      if is_bytes_view {
        mk(
          TEBytesUnsafeView(target_typed, start_typed, end_typed),
          ResBytesView,
        )
      } else {
        mk(
          TEUnsafeView(target_typed, start_typed, end_typed),
          ResArrayView(elem_ty),
        )
      }
    }
    SUnsafeMutView(target, start, end) => {
      // Core `Array::unsafe_mut_view(start~ : Int32, end~ : Int32)` /
      // `MutArrayView::unsafe_mut_view`: unchecked writable
      // sub-view (both bounds required labelled, enforced at
      // extraction). Bounds are relative to the container for an
      // `Array` receiver, to the current view window for a
      // `MutArrayView` receiver. No bounds check at lowering.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let elem_ty = match target_typed.ty {
        ResArray(elem) | ResMutArrayView(elem) => elem
        ResNever =>
          raise FrontendError(
            "'.unsafe_mut_view()' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.unsafe_mut_view()' target: expected an Array or MutArrayView type, found \{res_name(other)}",
          )
      }
      let start_typed = check_expr_mut_try(
        start, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(start_typed.ty, "'.unsafe_mut_view()' start")
      let end_typed = check_expr_mut_try(
        end, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(end_typed.ty, "'.unsafe_mut_view()' end")
      mk(
        TEUnsafeMutView(target_typed, start_typed, end_typed),
        ResMutArrayView(elem_ty),
      )
    }
    SBlitFromArray(target, source, dst_offset_opt) => {
      // Core `MutArrayView::blit_from_array(source, dst_offset~)`:
      // copies every element of the read-only `source` view into the
      // writable receiver at relative offset `dst_offset` (default 0).
      // Receiver must be `MutArrayView[T]` and the source an
      // `ArrayView[T]` of the same element type; bounds are enforced
      // at lowering (trap via `mb_abort`).
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let elem_ty = match target_typed.ty {
        ResMutArrayView(elem) => elem
        ResNever =>
          raise FrontendError(
            "'.blit_from_array()' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.blit_from_array()' target: expected a MutArrayView type, found \{res_name(other)}",
          )
      }
      let source_typed = check_expr_mut_try(
        source, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match source_typed.ty {
        ResArrayView(src_elem) =>
          if !res_eq(src_elem, elem_ty) {
            raise FrontendError(
              "'.blit_from_array()' source: expected ArrayView[\{res_name(elem_ty)}], found ArrayView[\{res_name(src_elem)}]",
            )
          }
        ResNever =>
          raise FrontendError(
            "'.blit_from_array()' source: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.blit_from_array()' source: expected an ArrayView type, found \{res_name(other)}",
          )
      }
      let dst_offset_typed = match dst_offset_opt {
        Some(dst_offset) => {
          let typed = check_expr_mut_try(
            dst_offset, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
            effects, resume_ty, ctx, expected, in_try,
          )
          require_int(typed.ty, "'.blit_from_array()' dst_offset")
          Some(typed)
        }
        None => None
      }
      mk(TEBlitFromArray(target_typed, source_typed, dst_offset_typed), ResUnit)
    }
    SFixedArrayFill(target, start, value, len) => {
      // `#intrinsic("%fixedarray.fill")`: `FixedArray` /
      // `UninitializedArray` receiver; write `value` into
      // `target[start .. start+len)` unchecked (unsafe contract).
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let elem_ty = match target_typed.ty {
        ResFixedArray(elem) | ResUninitializedArray(elem) => elem
        ResNever =>
          raise FrontendError(
            "'%fixedarray.fill' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'%fixedarray.fill' target: expected a FixedArray or UninitializedArray type, found \{res_name(other)}",
          )
      }
      let start_typed = check_expr_mut_try(
        start, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(start_typed.ty, "'%fixedarray.fill' start")
      let value_typed = check_expr_mut_try(
        value,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        Some(elem_ty),
        in_try,
      )
      expect_res(value_typed.ty, elem_ty, "'%fixedarray.fill' value")
      let len_typed = check_expr_mut_try(
        len, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(len_typed.ty, "'%fixedarray.fill' len")
      mk(
        TEFixedArrayFill(target_typed, start_typed, value_typed, len_typed),
        ResUnit,
      )
    }
    SIsSorted(target) => {
      // `FixedArray::is_sorted(arr)` (core `builtin/array_sort.mbt`):
      // delegates to the `ArrayView` form — every adjacent pair
      // satisfies `prev <= next` under the element `Compare`
      // order. Only the sortable scalar element set (`sort`'s set)
      // is dispatched; generic `Compare` impls over user types
      // have no vtable in the subset.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResFixedArray(elem) =>
          if is_sortable_elem(elem) {
            mk(TEIsSorted(target_typed, elem), ResBool)
          } else {
            raise FrontendError(
              "'FixedArray::is_sorted' is only supported on Int, Int64, UInt, UInt64, Int16, UInt16, Byte, Char, Float and Double arrays in the subset, found FixedArray[\{res_name(elem)}]",
            )
          }
        ResNever =>
          raise FrontendError(
            "'FixedArray::is_sorted' argument: expression never returns",
          )
        other =>
          raise FrontendError(
            "'FixedArray::is_sorted' argument: expected a FixedArray type, found \{res_name(other)}",
          )
      }
    }
    SFixedArrayCopy(dst, dst_offset, src, src_offset, len) => {
      // `#intrinsic("%fixedarray.copy")` / `Array::unsafe_blit`:
      // bulk copy between array buffers unchecked. The destination
      // family decides the source family: an `Array` destination
      // (core `Array::unsafe_blit`, via `buffer().0`) requires an
      // `Array` source; `FixedArray` / `UninitializedArray`
      // destinations require a `FixedArray` / `UninitializedArray`
      // source — the families never mix.
      let dst_typed = check_expr_mut_try(
        dst, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let (elem_ty, dst_is_array) = match dst_typed.ty {
        ResArray(elem) => (elem, true)
        ResFixedArray(elem) | ResUninitializedArray(elem) => (elem, false)
        ResNever =>
          raise FrontendError(
            "'%fixedarray.copy' destination: expression never returns",
          )
        other =>
          raise FrontendError(
            "'%fixedarray.copy' destination: expected an Array, FixedArray or UninitializedArray type, found \{res_name(other)}",
          )
      }
      let dst_offset_typed = check_expr_mut_try(
        dst_offset, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(dst_offset_typed.ty, "'%fixedarray.copy' dst_offset")
      let src_typed = check_expr_mut_try(
        src, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match src_typed.ty {
        ResArray(src_elem) if dst_is_array =>
          if !res_eq(src_elem, elem_ty) {
            raise FrontendError(
              "'%fixedarray.copy' source: expected element type \{res_name(elem_ty)}, found \{res_name(src_elem)}",
            )
          }
        ResArray(_) =>
          raise FrontendError(
            "'%fixedarray.copy' source: expected a FixedArray or UninitializedArray type, found Array",
          )
        ResFixedArray(src_elem) | ResUninitializedArray(src_elem) =>
          if dst_is_array {
            raise FrontendError(
              "'%fixedarray.copy' source: expected an Array type, found \{res_name(src_typed.ty)}",
            )
          } else if !res_eq(src_elem, elem_ty) {
            raise FrontendError(
              "'%fixedarray.copy' source: expected element type \{res_name(elem_ty)}, found \{res_name(src_elem)}",
            )
          }
        ResNever =>
          raise FrontendError(
            "'%fixedarray.copy' source: expression never returns",
          )
        other =>
          raise FrontendError(
            "'%fixedarray.copy' source: expected an Array, FixedArray or UninitializedArray type, found \{res_name(other)}",
          )
      }
      let src_offset_typed = check_expr_mut_try(
        src_offset, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(src_offset_typed.ty, "'%fixedarray.copy' src_offset")
      let len_typed = check_expr_mut_try(
        len, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(len_typed.ty, "'%fixedarray.copy' len")
      mk(
        TEFixedArrayCopy(
          dst_typed, dst_offset_typed, src_typed, src_offset_typed, len_typed,
        ),
        ResUnit,
      )
    }
    SUninitMakeWithBlit(src, allocate_len, src_offset, dst_offset, blit_len) => {
      // `#intrinsic("%fixedarray.make_with_blit")`: fresh
      // `UninitializedArray` of `allocate_len`, blit `blit_len`
      // elements from `src` (`UninitializedArray` or `FixedArray`)
      // unchecked.
      let src_typed = check_expr_mut_try(
        src, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let elem_ty = match src_typed.ty {
        ResUninitializedArray(elem) | ResFixedArray(elem) => elem
        ResNever =>
          raise FrontendError(
            "'%fixedarray.make_with_blit' source: expression never returns",
          )
        other =>
          raise FrontendError(
            "'%fixedarray.make_with_blit' source: expected an UninitializedArray or FixedArray type, found \{res_name(other)}",
          )
      }
      let allocate_len_typed = check_expr_mut_try(
        allocate_len, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
        effects, resume_ty, ctx, expected, in_try,
      )
      require_int(
        allocate_len_typed.ty,
        "'%fixedarray.make_with_blit' allocate_len",
      )
      let src_offset_typed = check_expr_mut_try(
        src_offset, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(
        src_offset_typed.ty,
        "'%fixedarray.make_with_blit' src_offset",
      )
      let dst_offset_typed = check_expr_mut_try(
        dst_offset, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(
        dst_offset_typed.ty,
        "'%fixedarray.make_with_blit' dst_offset",
      )
      let blit_len_typed = check_expr_mut_try(
        blit_len, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(blit_len_typed.ty, "'%fixedarray.make_with_blit' blit_len")
      mk(
        TEUninitMakeWithBlit(
          src_typed, allocate_len_typed, src_offset_typed, dst_offset_typed, blit_len_typed,
        ),
        ResUninitializedArray(elem_ty),
      )
    }
    SUninitMakeAndBlit(src, allocate_len, len, src_offset, dst_offset) => {
      // Checked `UninitializedArray::make_and_blit`: the source
      // must be an `UninitializedArray` (a `FixedArray` source
      // keeps the unchecked spelling), and every argument must be
      // an integer; the bounds themselves are checked at lowering.
      let src_typed = check_expr_mut_try(
        src, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let elem_ty = match src_typed.ty {
        ResUninitializedArray(elem) => elem
        ResNever =>
          raise FrontendError(
            "'UninitializedArray::make_and_blit' source: expression never returns",
          )
        other =>
          raise FrontendError(
            "'UninitializedArray::make_and_blit' source: expected an UninitializedArray type, found \{res_name(other)}",
          )
      }
      let allocate_len_typed = check_expr_mut_try(
        allocate_len, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
        effects, resume_ty, ctx, expected, in_try,
      )
      require_int(
        allocate_len_typed.ty,
        "'UninitializedArray::make_and_blit' allocate_len",
      )
      let len_typed = check_expr_mut_try(
        len, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(len_typed.ty, "'UninitializedArray::make_and_blit' len")
      let src_offset_typed = check_expr_mut_try(
        src_offset, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(
        src_offset_typed.ty,
        "'UninitializedArray::make_and_blit' src_offset",
      )
      let dst_offset_typed = check_expr_mut_try(
        dst_offset, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(
        dst_offset_typed.ty,
        "'UninitializedArray::make_and_blit' dst_offset",
      )
      mk(
        TEUninitMakeAndBlit(
          src_typed, allocate_len_typed, len_typed, src_offset_typed, dst_offset_typed,
        ),
        ResUninitializedArray(elem_ty),
      )
    }
    SUninitMakeWithInitBlit(
      src,
      allocate_len,
      init,
      src_offset,
      dst_offset,
      blit_len,
    ) => {
      // `#intrinsic("%fixedarray.make_with_init_blit")`: fresh array
      // of `allocate_len` filled with `init`, then `blit_len`
      // elements blit from `src` unchecked. The `FixedArray`
      // receiver returns `FixedArray[T]`; the `UninitializedArray`
      // receiver returns `UninitializedArray[T]`.
      let src_typed = check_expr_mut_try(
        src, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let (elem_ty, ret_ty_) = match src_typed.ty {
        ResUninitializedArray(elem) => (elem, ResUninitializedArray(elem))
        ResFixedArray(elem) => (elem, ResFixedArray(elem))
        ResNever =>
          raise FrontendError(
            "'%fixedarray.make_with_init_blit' source: expression never returns",
          )
        other =>
          raise FrontendError(
            "'%fixedarray.make_with_init_blit' source: expected an UninitializedArray or FixedArray type, found \{res_name(other)}",
          )
      }
      let allocate_len_typed = check_expr_mut_try(
        allocate_len, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
        effects, resume_ty, ctx, expected, in_try,
      )
      require_int(
        allocate_len_typed.ty,
        "'%fixedarray.make_with_init_blit' allocate_len",
      )
      let init_typed = check_expr_mut_try(
        init,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        Some(elem_ty),
        in_try,
      )
      expect_res(
        init_typed.ty,
        elem_ty,
        "'%fixedarray.make_with_init_blit' init",
      )
      let src_offset_typed = check_expr_mut_try(
        src_offset, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(
        src_offset_typed.ty,
        "'%fixedarray.make_with_init_blit' src_offset",
      )
      let dst_offset_typed = check_expr_mut_try(
        dst_offset, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(
        dst_offset_typed.ty,
        "'%fixedarray.make_with_init_blit' dst_offset",
      )
      let blit_len_typed = check_expr_mut_try(
        blit_len, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(
        blit_len_typed.ty,
        "'%fixedarray.make_with_init_blit' blit_len",
      )
      mk(
        TEUninitMakeWithInitBlit(
          src_typed, allocate_len_typed, init_typed, src_offset_typed, dst_offset_typed,
          blit_len_typed,
        ),
        ret_ty_,
      )
    }
    STOOwned(target) => {
      // Core `ArrayView::to_owned`: materialize a fresh owned
      // `Array[T]` holding the view's elements. `MutArrayView` is
      // rejected.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let elem_ty = match target_typed.ty {
        ResArrayView(elem) => elem
        ResNever =>
          raise FrontendError("'.to_owned()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.to_owned()' target: expected an ArrayView type, found \{res_name(other)}",
          )
      }
      mk(TEToOwned(target_typed), ResArray(elem_ty))
    }
    SSubstring(target, start, end_opt) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResString => ()
        ResNever =>
          raise FrontendError("'.substring()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.substring()' target: expected a String, found \{res_name(other)}",
          )
      }
      let start_typed = check_expr_mut_try(
        start, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_int(start_typed.ty, "'.substring()' start")
      let end_typed = match end_opt {
        Some(end) => {
          let typed = check_expr_mut_try(
            end, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          require_int(typed.ty, "'.substring()' end")
          Some(typed)
        }
        None => None
      }
      mk(TESubstring(target_typed, start_typed, end_typed), ResString)
    }
    SStringFind(target, sub) => {
      // `find` is core's name; `index_of` is accepted as an alias
      // spelling in extraction. Both return `Option[Int]`.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      // `BytesView::find` / `Bytes::find` (core `bytes_find.mbt`):
      // a declared builtin-receiver method in this package wins
      // over the String-only intrinsic form; its body delegates to
      // `find_index`. A `Bytes` receiver reaches here through
      // `Bytes::find` only when the declaration is present, so a
      // missing declaration falls through to the String rejection.
      match target_typed.ty {
        ResBytes | ResBytesView => {
          let recv = match target_typed.ty {
            ResBytes => "Bytes"
            _ => "BytesView"
          }
          if ctx.builtin_methods.contains(builtin_method_key(recv, "find")) {
            return check_builtin_method_call(
              recv,
              "find",
              target_typed,
              [sub],
              [],
              env,
              mut_env,
              loops,
              sigs,
              ret_ty,
              generic,
              records,
              seen,
              effects,
              resume_ty,
              ctx,
              expected,
              in_try,
            )
          }
          raise FrontendError(
            "'.find()' target: expected a String, found \{res_name(target_typed.ty)}",
          )
        }
        _ => ()
      }
      match target_typed.ty {
        ResString => ()
        ResNever =>
          raise FrontendError("'.find()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.find()' target: expected a String, found \{res_name(other)}",
          )
      }
      let sub_typed = check_expr_mut_try(
        sub, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match sub_typed.ty {
        ResString => ()
        _ =>
          raise FrontendError(
            "'.find()' argument must be a String in the subset, found \{res_name(sub_typed.ty)}",
          )
      }
      let instance_name = instance_key("Option", [TyInt])
      ensure_instance("Option", false, [TyInt], ctx)
      mk(TEStringFind(target_typed, sub_typed), ResEnum(instance_name))
    }
    SStringSplit(target, sep) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResString => ()
        ResNever =>
          raise FrontendError("'.split()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.split()' target: expected a String, found \{res_name(other)}",
          )
      }
      let sep_typed = check_expr_mut_try(
        sep, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match sep_typed.ty {
        ResString => ()
        _ =>
          raise FrontendError(
            "'.split()' argument must be a String in the subset, found \{res_name(sep_typed.ty)}",
          )
      }
      mk(TEStringSplit(target_typed, sep_typed), ResArray(ResString))
    }
    SStringTrim(target, chars_opt) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResString => ()
        ResNever =>
          raise FrontendError("'.trim()' target: expression never returns")
        other =>
          raise FrontendError(
            "'.trim()' target: expected a String, found \{res_name(other)}",
          )
      }
      let chars_typed = match chars_opt {
        Some(chars) => {
          let typed = check_expr_mut_try(
            chars, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          match typed.ty {
            ResString => ()
            _ =>
              raise FrontendError(
                "'.trim()' 'chars~' argument must be a String in the subset, found \{res_name(typed.ty)}",
              )
          }
          Some(typed)
        }
        None => None
      }
      mk(TEStringTrim(target_typed, chars_typed), ResString)
    }
    SStringCase(target, to_lower) => {
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResString => ()
        ResNever =>
          raise FrontendError(
            "'.\{if to_lower { "to_lower" } else { "to_upper" }}()' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.\{if to_lower { "to_lower" } else { "to_upper" }}()' target: expected a String, found \{res_name(other)}",
          )
      }
      mk(TEStringCase(target_typed, to_lower), ResString)
    }
    SBytesRangeEqual(target, start, other, other_start, len) => {
      // Synthesized only for `#intrinsic("%bytes.unsafe_range_equal")`:
      // `mb_bytes_range_equal` compares `len` bytes at `start` /
      // `other_start` of the two `Bytes`, aborting out of range
      // (the intrinsic is `unsafe` in core). Both operands take
      // ownership (mirrors `SStringRangeEqual`).
      fn check_bytes(
        expr : SubExpr,
        what : String,
      ) -> TypedExpr raise FrontendError {
        let typed = check_expr_mut_try(
          expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
          resume_ty, ctx, expected, in_try,
        )
        match typed.ty {
          ResBytes => ()
          ResNever =>
            raise FrontendError(
              "'.unsafe_range_equal()' \{what}: expression never returns",
            )
          other =>
            raise FrontendError(
              "'.unsafe_range_equal()' \{what}: expected a Bytes, found \{res_name(other)}",
            )
        }
        typed
      }
      fn check_int(
        expr : SubExpr,
        what : String,
      ) -> TypedExpr raise FrontendError {
        let typed = check_expr_mut_try(
          expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
          resume_ty, ctx, expected, in_try,
        )
        require_int(typed.ty, "'.unsafe_range_equal()' \{what}")
        typed
      }
      let target_typed = check_bytes(target, "target")
      let start_typed = check_int(start, "start")
      let other_typed = check_bytes(other, "other")
      let other_start_typed = check_int(other_start, "other_start")
      let len_typed = check_int(len, "len")
      mk(
        TEBytesRangeEqual(
          target_typed, start_typed, other_typed, other_start_typed, len_typed,
        ),
        ResBool,
      )
    }
    SBytesReadInt(target, index, kind) => {
      // Synthesized only for `#intrinsic("%bytes.unsafe_read_uint*")`
      // declarations: unchecked multi-byte read from a `Bytes` or
      // `FixedArray[Byte]` payload. The kind string picks the
      // width / byte order; the result is the matching unsigned
      // scalar. No bounds check (unsafe contract).
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResBytes => ()
        ResFixedArray(elem) =>
          match elem {
            ResByte => ()
            _ =>
              raise FrontendError(
                "'.unsafe_read_uint*' target: expected a FixedArray[Byte], found FixedArray[\{res_name(elem)}]",
              )
          }
        ResNever =>
          raise FrontendError(
            "'.unsafe_read_uint*' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.unsafe_read_uint*' target: expected a Bytes or FixedArray[Byte], found \{res_name(other)}",
          )
      }
      // No `expected` hint: the enclosing function's result type
      // must not leak into the index literal.
      let index_typed = check_expr_mut_try(
        index,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      require_int(index_typed.ty, "'.unsafe_read_uint*' index")
      let res_ty = match kind {
        "16le" | "16be" => ResUInt16
        "32le" | "32be" => ResUInt
        _ => ResUInt64
      }
      mk(TEBytesReadInt(target_typed, index_typed, kind), res_ty)
    }
    SV128(intrinsic, arg_exprs) => {
      // Synthesized only for the 17 `%v128.*` `#intrinsic`
      // declarations (core `builtin/simd.mbt`): plain functions,
      // no receiver. Arity and argument types are validated
      // strictly per op; the `v128_load_i16x8` overload is
      // distinguished by the first argument's type (`String` vs
      // `FixedArray[UInt16]`).
      fn check_arg(
        expr : SubExpr,
        expected : ResTy,
        what : String,
      ) -> TypedExpr raise FrontendError {
        let typed = check_expr_mut_try(
          expr,
          env,
          mut_env,
          loops,
          sigs,
          ret_ty,
          generic,
          records,
          seen,
          effects,
          resume_ty,
          ctx,
          None,
          in_try,
        )
        expect_res(typed.ty, expected, "'\{intrinsic}' \{what}")
        typed
      }
      fn check_v128_arg(
        expr : SubExpr,
        what : String,
      ) -> TypedExpr raise FrontendError {
        check_arg(expr, ResV128, what)
      }
      fn require_arity(n : Int32) -> Unit raise FrontendError {
        if arg_exprs.length() != n {
          raise FrontendError(
            "'\{intrinsic}' takes exactly \{n} argument(s) in the subset, got \{arg_exprs.length()}",
          )
        }
      }
      match intrinsic {
        "%v128.i8x16_splat" => {
          require_arity(1)
          let arg = check_arg(arg_exprs[0], ResByte, "value")
          mk(TEV128(intrinsic, [arg]), ResV128)
        }
        "%v128.i16x8_splat" => {
          require_arity(1)
          let arg = check_arg(arg_exprs[0], ResUInt16, "value")
          mk(TEV128(intrinsic, [arg]), ResV128)
        }
        "%v128.v128_load" => {
          require_arity(2)
          let target = check_arg(arg_exprs[0], ResFixedArray(ResByte), "bytes")
          let offset = check_arg(arg_exprs[1], ResInt, "offset")
          mk(TEV128(intrinsic, [target, offset]), ResV128)
        }
        "%v128.v128_load_i16x8" => {
          require_arity(2)
          let target = check_expr_mut_try(
            arg_exprs[0],
            env,
            mut_env,
            loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            None,
            in_try,
          )
          match target.ty {
            ResString | ResFixedArray(ResUInt16) => ()
            ResNever =>
              raise FrontendError(
                "'\{intrinsic}' target: expression never returns",
              )
            other =>
              raise FrontendError(
                "'\{intrinsic}' target: expected a String or FixedArray[UInt16], found \{res_name(other)}",
              )
          }
          let offset = check_arg(arg_exprs[1], ResInt, "offset")
          mk(TEV128(intrinsic, [target, offset]), ResV128)
        }
        "%v128.v128_store_i16x8" => {
          require_arity(3)
          let target = check_arg(arg_exprs[0], ResFixedArray(ResUInt16), "data")
          let offset = check_arg(arg_exprs[1], ResInt, "offset")
          let value = check_v128_arg(arg_exprs[2], "value")
          mk(TEV128(intrinsic, [target, offset, value]), ResUnit)
        }
        "%v128.v128_and"
        | "%v128.v128_or"
        | "%v128.i16x8_add"
        | "%v128.i16x8_sub"
        | "%v128.i16x8_le_u"
        | "%v128.i8x16_eq"
        | "%v128.i16x8_eq" => {
          require_arity(2)
          let a = check_v128_arg(arg_exprs[0], "a")
          let b = check_v128_arg(arg_exprs[1], "b")
          mk(TEV128(intrinsic, [a, b]), ResV128)
        }
        "%v128.v128_any_true"
        | "%v128.i8x16_all_true"
        | "%v128.i16x8_all_true" => {
          require_arity(1)
          let arg = check_v128_arg(arg_exprs[0], "value")
          mk(TEV128(intrinsic, [arg]), ResBool)
        }
        "%v128.i8x16_bitmask" | "%v128.i16x8_bitmask" => {
          require_arity(1)
          let arg = check_v128_arg(arg_exprs[0], "value")
          mk(TEV128(intrinsic, [arg]), ResInt)
        }
        _ => raise FrontendError("unsupported intrinsic '\{intrinsic}'")
      }
    }
    SPrim(name, arg_exprs) =>
      check_prim(
        name, arg_exprs, ret_ty, env, mut_env, loops, sigs, generic, records, seen,
        effects, resume_ty, ctx, expected, in_try,
      )
    SBytesWriteInt(target, index, value, kind) => {
      // Synthesized only for `#intrinsic("%bytes.unsafe_write_uint*")`
      // declarations: unchecked multi-byte write into a
      // `FixedArray[Byte]` payload. The value's type must match
      // the width named by the kind string. No bounds check.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResFixedArray(elem) =>
          match elem {
            ResByte => ()
            _ =>
              raise FrontendError(
                "'.unsafe_write_uint*' target: expected a FixedArray[Byte], found FixedArray[\{res_name(elem)}]",
              )
          }
        ResNever =>
          raise FrontendError(
            "'.unsafe_write_uint*' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.unsafe_write_uint*' target: expected a FixedArray[Byte], found \{res_name(other)}",
          )
      }
      // No `expected` hint for the index; the width hint for the
      // value so plain literals truncate to `UInt16` (16-bit) or
      // keep their `UInt`/`UInt64` typing as the kind requires.
      let index_typed = check_expr_mut_try(
        index,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      require_int(index_typed.ty, "'.unsafe_write_uint*' index")
      let expected_ty = match kind {
        "16le" | "16be" => ResUInt16
        "32le" | "32be" => ResUInt
        _ => ResUInt64
      }
      let value_typed = check_expr_mut_try(
        value,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        Some(expected_ty),
        in_try,
      )
      expect_res(
        value_typed.ty,
        expected_ty,
        "argument of '.unsafe_write_uint*'",
      )
      mk(TEBytesWriteInt(target_typed, index_typed, value_typed, kind), ResUnit)
    }
    SStringRangeEqual(target, start, other, other_start, len) => {
      // Synthesized only for `#intrinsic("%string.unsafe_range_equal")`
      // declarations: `mb_string_range_equal` compares `len` UTF-16
      // code units at `start` / `other_start` of the two strings,
      // aborting out of range (the intrinsic is `unsafe` in core).
      fn check_string(
        expr : SubExpr,
        what : String,
      ) -> TypedExpr raise FrontendError {
        let typed = check_expr_mut_try(
          expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
          resume_ty, ctx, expected, in_try,
        )
        match typed.ty {
          ResString => ()
          ResNever =>
            raise FrontendError(
              "'.unsafe_range_equal()' \{what}: expression never returns",
            )
          other =>
            raise FrontendError(
              "'.unsafe_range_equal()' \{what}: expected a String, found \{res_name(other)}",
            )
        }
        typed
      }
      fn check_int(
        expr : SubExpr,
        what : String,
      ) -> TypedExpr raise FrontendError {
        let typed = check_expr_mut_try(
          expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
          resume_ty, ctx, expected, in_try,
        )
        require_int(typed.ty, "'.unsafe_range_equal()' \{what}")
        typed
      }
      let target_typed = check_string(target, "target")
      let start_typed = check_int(start, "start")
      let other_typed = check_string(other, "other")
      let other_start_typed = check_int(other_start, "other_start")
      let len_typed = check_int(len, "len")
      mk(
        TEStringRangeEqual(
          target_typed, start_typed, other_typed, other_start_typed, len_typed,
        ),
        ResBool,
      )
    }
    SStringCodeUnits(target) => {
      // Synthesized only for `#intrinsic("%string.code_units")` /
      // `#intrinsic("%stringview.code_units")`: a fresh `ArrayView[UInt16]`
      // over the code units of the whole backing string (materialized
      // into an `i32`-slot array at lowering, then viewed).
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResString | ResStringView => ()
        ResNever =>
          raise FrontendError(
            "'.code_units()' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.code_units()' target: expected a String or StringView, found \{res_name(other)}",
          )
      }
      mk(TEStringCodeUnits(target_typed), ResArrayView(ResUInt16))
    }
    SStringViewIter(target) => {
      // Synthesized only for `#intrinsic("%stringview.code_unit_iter")`:
      // a lazy `Iter[UInt16]` over the receiver's code units.
      let target_typed = check_expr_mut_try(
        target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      match target_typed.ty {
        ResStringView => mk(TEStringViewIter(target_typed), ResIter(ResUInt16))
        ResNever =>
          raise FrontendError(
            "'.code_unit_iter()' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.code_unit_iter()' target: expected a StringView, found \{res_name(other)}",
          )
      }
    }
    SLet(name, ann_opt, rhs, body) => {
      // A `let x : T = rhs` annotation drives the RHS `expected`
      // hint (anonymous record literals resolve through it) and
      // the RHS must match it strictly, mirroring `SLetMut`. An
      // unannotated `let` falls back to the enclosing `expected`
      // hint (e.g. the function return type for a body-position
      // binding), which keeps `UninitializedArray::make` and
      // anonymous record literals resolving as before.
      let ann_res : ResTy? = match ann_opt {
        Some(ann) => Some(ty_to_res(resolve_decl_ty(ann, ctx)))
        None => None
      }
      let rhs_typed = check_expr_mut_with_expected(
        rhs,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        match ann_res {
          Some(_) => ann_res
          None => expected
        },
      )
      match ann_res {
        Some(expected_ann) =>
          if !res_eq(rhs_typed.ty, expected_ann) {
            raise FrontendError(
              "annotation of 'let \{name}': expected \{res_name(expected_ann)}, found \{res_name(rhs_typed.ty)}",
            )
          }
        None => ()
      }
      // A bound `Iter` is allowed: the binding owns a persistent
      // cursor over the source (lowering builds it once in
      // `TELet` and cleans it up with the binding's scope), so
      // `for x in it` / `it.next()` / `it.collect()` pull from the
      // same single-pass state. A `ResNever` RHS still never
      // returns; an Iter RHS is bindable but not assignable (the
      // binding is immutable, so the cursor is never replaced).
      match rhs_typed.ty {
        ResNever =>
          raise FrontendError(
            "let '\{name}': cannot bind an expression that never returns",
          )
        _ => ()
      }
      let binding_ty = res_to_ty(rhs_typed.ty)
      let body_env = env.copy()
      body_env.set(name, binding_ty)
      // An immutable `let` shadows any outer `let mut` of the same name.
      let body_mut = mut_env.copy()
      body_mut.remove(name)
      let body_typed = check_expr_mut_try(
        body, body_env, body_mut, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      mk(TELet(name, rhs_typed, body_typed), body_typed.ty)
    }
    SLetPattern(pattern, rhs, body) => {
      let rhs_typed = check_expr_mut_try(
        rhs,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      let rhs_ty = res_to_ty(rhs_typed.ty)
      check_pattern(pattern, rhs_ty, ctx)
      // Destructuring binds only immutable names, so shadow every
      // name the pattern binds in `mut_env`.
      let body_env = env.copy()
      bind_pattern(pattern, rhs_ty, body_env, ctx)
      let body_mut = mut_env.copy()
      let bound_names : Array[String] = []
      collect_pattern_bindings(pattern, bound_names)
      for bound_name in bound_names {
        body_mut.remove(bound_name)
      }
      let body_typed = check_expr_mut_try(
        body, body_env, body_mut, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      mk(TELetPattern(pattern, rhs_typed, body_typed), body_typed.ty)
    }
    STupleLit(elements) => {
      let typed_elems : Array[TypedExpr] = []
      let res_elems : Array[ResTy] = []
      for element in elements {
        let typed = check_expr_mut_try(
          element,
          env,
          mut_env,
          loops,
          sigs,
          ret_ty,
          generic,
          records,
          seen,
          effects,
          resume_ty,
          ctx,
          None,
          in_try,
        )
        typed_elems.push(typed)
        res_elems.push(typed.ty)
      }
      mk(TETupleLit(typed_elems), ResTuple(res_elems))
    }
    STupleField(receiver, index) => {
      let receiver_typed = check_expr_mut_try(
        receiver,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      match receiver_typed.ty {
        ResTuple(elems) =>
          if index < 0 || index >= elems.length() {
            raise FrontendError(
              "tuple field index \{index} out of bounds for tuple of length \{elems.length()}",
            )
          } else {
            mk(TETupleField(receiver_typed, index), elems[index])
          }
        _ =>
          raise FrontendError(
            "tuple field access '\{index}' requires a tuple scrutinee, found \{res_name(receiver_typed.ty)}",
          )
      }
    }
    SLetDiscard(rhs, body) => {
      let rhs_typed = check_expr_mut_try(
        rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      expect_bindable(rhs_typed.ty, "discarded let binding")
      let body_typed = check_expr_mut_try(
        body, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      mk(TELetDiscard(rhs_typed, body_typed), body_typed.ty)
    }
    SIf(cond, then_expr, else_opt) => {
      // The condition is always `Bool`: the enclosing `expected`
      // (the if-expression's own result type, e.g. the function's
      // return type) must not leak into it — a numeric literal in
      // `n > 1023` would otherwise be coerced to the result type.
      let cond_typed = check_expr_mut_try(
        cond,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      require_bool(cond_typed.ty, "if condition")
      match else_opt {
        Some(else_expr) => {
          // When the enclosing context gave no expectation, a
          // parameterless variant in either branch (`if c { None }
          // else { Some(x) }`) needs the other branch's type to
          // infer its generic instantiation. Try the then-branch
          // first; if that fails, check the else-branch and retry
          // the then-branch guided by its type (the mirror image
          // guides the else-branch when the then-branch succeeded).
          // The then-branch is checked without the enclosing
          // `expected` first: it types a numeric literal against
          // the *other* branch (e.g. `if c { index } else { 0 }`
          // in a `UInt16` context must keep `0` as `Int` to match
          // `index`, not widen it to `UInt16`).
          let then_attempt : TypedExpr? = Some(
            check_expr_mut_try(
              then_expr,
              env,
              mut_env,
              loops,
              sigs,
              ret_ty,
              generic,
              records,
              seen,
              effects,
              resume_ty,
              ctx,
              None,
              in_try,
            ),
          ) catch {
            FrontendError(_) => None
          }
          match then_attempt {
            Some(then_typed) => {
              let else_expected = match then_typed.ty {
                ResNever => expected
                _ => Some(then_typed.ty)
              }
              let else_typed = check_expr_mut_try(
                else_expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, else_expected, in_try,
              )
              // A branch whose literal widened past the other
              // branch (e.g. `if c { 0 } else { 9223372036854775807L }`
              // in an `Int64` function: the unhinted `0` stayed
              // `Int` while the `L` literal is `Int64`) retries
              // the then-branch under the enclosing `expected`,
              // which types the literal to the shared width.
              if !res_eq(then_typed.ty, else_typed.ty) &&
                expected is Some(_) &&
                !res_eq(then_typed.ty, ResNever) &&
                !res_eq(else_typed.ty, ResNever) {
                let then_retried = check_expr_mut_try(
                  then_expr, env, mut_env, loops, sigs, ret_ty, generic, records,
                  seen, effects, resume_ty, ctx, expected, in_try,
                )
                if res_eq(then_retried.ty, else_typed.ty) {
                  return mk(
                    TEIf(cond_typed, then_retried, Some(else_typed)),
                    else_typed.ty,
                  )
                }
              }
              let result_ty = loose_unify(
                then_typed.ty,
                else_typed.ty,
                "if branches",
              )
              mk(TEIf(cond_typed, then_typed, Some(else_typed)), result_ty)
            }
            None => {
              let else_typed = check_expr_mut_try(
                else_expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, expected, in_try,
              )
              let then_expected = match else_typed.ty {
                ResNever => None
                _ => Some(else_typed.ty)
              }
              let then_typed = check_expr_mut_try(
                then_expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, then_expected, in_try,
              )
              let result_ty = loose_unify(
                then_typed.ty,
                else_typed.ty,
                "if branches",
              )
              mk(TEIf(cond_typed, then_typed, Some(else_typed)), result_ty)
            }
          }
        }
        None => {
          let then_typed = check_expr_mut_try(
            then_expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
            effects, resume_ty, ctx, expected, in_try,
          )
          match then_typed.ty {
            ResUnit => ()
            ResNever => ()
            _ =>
              raise FrontendError(
                "if without else must have Unit (or never-returning) then-branch, found \{res_name(then_typed.ty)}",
              )
          }
          mk(TEIf(cond_typed, then_typed, None), ResUnit)
        }
      }
    }
    SMatch(scrutinee, cases) => {
      if cases.length() == 0 {
        raise FrontendError("match requires at least one case")
      }
      let scrutinee_typed = check_expr_mut_try(
        scrutinee, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      // Convert the resolved scrutinee type back to a declaration-level
      // type so `check_pattern` validates every case uniformly.
      // Kinds with no testable pattern (Unit/function) are rejected
      // here; Float/Double support float/double literal and range
      // patterns, Bytes supports bytes literal patterns.
      let scrutinee_ty = match scrutinee_typed.ty {
        ResUnit =>
          raise FrontendError(
            "match in the subset only supports integer, Bool, String, Bytes, Float, Double, enum, tuple and Array scrutinees, found Unit",
          )
        ResFn(_, _) =>
          raise FrontendError(
            "match in the subset only supports integer, Bool, String, Bytes, Float, Double, enum, tuple and Array scrutinees, found a function type",
          )
        _ => res_to_ty(scrutinee_typed.ty)
      }
      let typed_cases : Array[TypedMatchCase] = []
      let mut result_ty : ResTy? = None
      let mut catch_all = false
      let seen_ints : Array[Int32] = []
      let seen_chars : Array[Int32] = []
      let seen_int64s : Array[Int64] = []
      let seen_uints : Array[UInt32] = []
      let seen_uint64s : Array[UInt64] = []
      let seen_bools : Array[Bool] = []
      let seen_strings : Array[Array[Int32]] = []
      let seen_bytes : Array[Array[Int32]] = []
      let seen_floats : Array[Float] = []
      let seen_doubles : Array[Double] = []
      let mut saw_true = false
      let mut saw_false = false
      let last_index = cases.length() - 1
      let seen_variants : Array[String] = []
      for i, case_ in cases {
        let pattern = case_.pattern
        check_pattern(pattern, scrutinee_ty, ctx)
        // Or-pattern branches must bind exactly the same names
        // (core: "Variable a is not bound in all patterns"), so the
        // body environment is well defined for whichever branch
        // matched. Range patterns bind nothing.
        match pattern {
          SPOr(branches) =>
            for branch in branches {
              if !same_pattern_bindings(branches[0], branch) {
                raise FrontendError(
                  "or-pattern branches must bind the same names in match",
                )
              }
            }
          _ => ()
        }
        // Duplicate / coverage bookkeeping only counts unguarded
        // cases: a guarded case may fail its guard and fall through,
        // so it neither duplicates nor covers anything.
        match case_.guard_ {
          None =>
            match pattern {
              SPConstr(variant, _) =>
                if seen_variants.contains(variant) {
                  raise FrontendError(
                    "duplicate pattern for variant '\{variant}' in match",
                  )
                } else {
                  seen_variants.push(variant)
                }
              SPIntLit(value) => {
                let normalized = match scrutinee_ty {
                  TyInt16 => Int16::from_int(value).to_int()
                  TyUInt16 => value.to_uint16().to_int()
                  TyByte => value & 0xFF
                  _ => value
                }
                if seen_ints.contains(normalized) {
                  raise FrontendError(
                    "duplicate integer literal pattern \{value} in match",
                  )
                }
                seen_ints.push(normalized)
              }
              SPByteLit(value) => {
                if seen_ints.contains(value) {
                  raise FrontendError(
                    "duplicate byte literal pattern \{value} in match",
                  )
                }
                seen_ints.push(value)
              }
              SPCharLit(value) => {
                if seen_chars.contains(value) {
                  raise FrontendError(
                    "duplicate char literal pattern \{value} in match",
                  )
                }
                seen_chars.push(value)
              }
              SPInt64Lit(value) => {
                if seen_int64s.contains(value) {
                  raise FrontendError(
                    "duplicate Int64 literal pattern \{value} in match",
                  )
                }
                seen_int64s.push(value)
              }
              SPUIntLit(value) => {
                if seen_uints.contains(value) {
                  raise FrontendError(
                    "duplicate UInt literal pattern \{value} in match",
                  )
                }
                seen_uints.push(value)
              }
              SPUInt64Lit(value) => {
                if seen_uint64s.contains(value) {
                  raise FrontendError(
                    "duplicate UInt64 literal pattern \{value} in match",
                  )
                }
                seen_uint64s.push(value)
              }
              SPBoolLit(value) => {
                if seen_bools.contains(value) {
                  raise FrontendError(
                    "duplicate boolean literal pattern in match",
                  )
                }
                seen_bools.push(value)
                if value {
                  saw_true = true
                } else {
                  saw_false = true
                }
              }
              SPStringLit(units) =>
                if string_units_seen(seen_strings, units) {
                  raise FrontendError(
                    "duplicate string literal pattern in match",
                  )
                } else {
                  seen_strings.push(units)
                }
              SPBytesLit(bytes) =>
                if string_units_seen(seen_bytes, bytes) {
                  raise FrontendError(
                    "duplicate bytes literal pattern in match",
                  )
                } else {
                  seen_bytes.push(bytes)
                }
              SPFloatLit(value) =>
                if seen_floats.contains(value) {
                  raise FrontendError(
                    "duplicate float literal pattern \{value} in match",
                  )
                } else {
                  seen_floats.push(value)
                }
              SPDoubleLit(value) =>
                if seen_doubles.contains(value) {
                  raise FrontendError(
                    "duplicate double literal pattern \{value} in match",
                  )
                } else {
                  seen_doubles.push(value)
                }
              SPWild | SPBind(_) => {
                if i != last_index {
                  raise FrontendError(
                    "unguarded wildcard/binding catch-all pattern must be the last case in match",
                  )
                }
                catch_all = true
              }
              _ => ()
            }
          Some(_) => ()
        }
        // Bind the pattern's names, then check the guard (if any)
        // and the body in the extended environment.
        let body_env = env.copy()
        bind_pattern(pattern, scrutinee_ty, body_env, ctx)
        let guard_typed = match case_.guard_ {
          Some(guard_expr) => {
            let typed = check_expr_mut_try(
              guard_expr,
              body_env,
              mut_env,
              loops,
              sigs,
              ret_ty,
              generic,
              records,
              seen,
              effects,
              resume_ty,
              ctx,
              None,
              in_try,
            )
            require_bool(typed.ty, "match guard")
            Some(typed)
          }
          None => None
        }
        // The first case body establishes the result type when the
        // enclosing context gave no expectation, so a later case
        // whose body is a parameterless variant (`None => ...` in a
        // nested `match inner { ... }`) infers from it.
        let case_expected = match expected {
          Some(_) => expected
          None =>
            match result_ty {
              Some(prev) =>
                match prev {
                  ResNever => None
                  _ => Some(prev)
                }
              None => None
            }
        }
        let body_typed = check_expr_mut_try(
          case_.body,
          body_env,
          mut_env,
          loops,
          sigs,
          ret_ty,
          generic,
          records,
          seen,
          effects,
          resume_ty,
          ctx,
          case_expected,
          in_try,
        )
        let next_ty = match result_ty {
          Some(prev) =>
            Some(loose_unify(prev, body_typed.ty, "match case bodies"))
          None => Some(body_typed.ty)
        }
        result_ty = next_ty
        typed_cases.push({ pattern, guard_: guard_typed, body: body_typed, })
      }
      if !catch_all {
        match scrutinee_ty {
          TyInt | TyInt64 | TyUInt | TyUInt64 | TyInt16 | TyUInt16 =>
            raise FrontendError(
              "match on \{ty_name(scrutinee_ty)} must end with a wildcard '_' or binding catch-all pattern",
            )
          TyBool =>
            if !(saw_true && saw_false) {
              raise FrontendError(
                "match on Bool must cover both true and false literals, or end with a wildcard/binding catch-all pattern",
              )
            }
          TyEnum(enum_name) => {
            let decl = match ctx.enums.get(enum_name) {
              Some(decl) => decl
              None =>
                raise FrontendError(
                  "internal typecheck error: unknown enum '\{enum_name}'",
                )
            }
            for variant in decl.variants {
              if !seen_variants.contains(variant.name) {
                raise FrontendError(
                  "non-exhaustive match on '\{enum_name}': variant '\{variant.name}' is not covered",
                )
              }
            }
          }
          TyTuple(_) =>
            raise FrontendError(
              "match on a tuple must end with a wildcard '_' or binding catch-all pattern",
            )
          TyArray(_) =>
            raise FrontendError(
              "match on an Array must end with a wildcard '_' or binding catch-all pattern",
            )
          TyByte | TyChar =>
            raise FrontendError(
              "match on \{ty_name(scrutinee_ty)} must end with a wildcard '_' or binding catch-all pattern",
            )
          TyString =>
            raise FrontendError(
              "match on String must end with a wildcard '_' or binding catch-all pattern",
            )
          TyBytes =>
            raise FrontendError(
              "match on Bytes must end with a wildcard '_' or binding catch-all pattern",
            )
          TyFloat =>
            raise FrontendError(
              "match on Float must end with a wildcard '_' or binding catch-all pattern",
            )
          TyDouble =>
            raise FrontendError(
              "match on Double must end with a wildcard '_' or binding catch-all pattern",
            )
          _ => ()
        }
      }
      let final_ty = match result_ty {
        Some(ty) => ty
        None => raise FrontendError("match requires at least one case")
      }
      mk(TEMatch(scrutinee_typed, typed_cases), final_ty)
    }
    SRaise(effect, op, args) => {
      let signature = match effects.get(effect) {
        Some(effect_decl) =>
          match find_effect_op(effect_decl, op) {
            Some(signature) => signature
            None =>
              raise FrontendError(
                "unknown operation '\{op}' of effect '\{effect}'",
              )
          }
        None => raise FrontendError("unknown effect '\{effect}'")
      }
      if args.length() != signature.params.length() {
        raise FrontendError(
          "effect operation '\{effect}.\{op}' expects \{signature.params.length()} argument(s), got \{args.length()}",
        )
      }
      let typed_args : Array[TypedExpr] = []
      let mut index = 0
      for arg in args {
        let typed = check_expr_mut_try(
          arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
          resume_ty, ctx, expected, in_try,
        )
        expect_strict(
          typed.ty,
          signature.params[index].1,
          "argument \{index + 1} of effect operation '\{effect}.\{op}'",
        )
        typed_args.push(typed)
        index = index + 1
      }
      mk(
        TEEffectCall(effect, op, typed_args, ty_to_res(signature.ret)),
        ty_to_res(signature.ret),
      )
    }
    SUserRaise(value) => {
      // `raise <Failure>` requires an enclosing `try` (the subset
      // has no cross-function error propagation) and a value of the
      // `Failure` type, i.e. a `String` (core `exception Failure`
      // carries a single `String` payload). `raise Failure("...")`
      // is sugar for the same `String` payload.
      if !in_try {
        raise FrontendError(
          "'raise' requires an enclosing 'try' block or a function declared with 'raise' in the subset",
        )
      }
      match value {
        SEnumConstr(variant, args) if variant == "Failure" =>
          if args.length() == 1 {
            let typed = check_expr_mut_try(
              args[0],
              env,
              mut_env,
              loops,
              sigs,
              ret_ty,
              generic,
              records,
              seen,
              effects,
              resume_ty,
              ctx,
              None,
              in_try,
            )
            match typed.ty {
              ResString => mk(TERaise(typed), ResNever)
              _ =>
                raise FrontendError(
                  "'raise Failure(...)' expects a String message in the subset, found \{res_name(typed.ty)}",
                )
            }
          } else {
            raise FrontendError(
              "'raise Failure(...)' takes exactly one String message in the subset",
            )
          }
        _ => {
          let typed = check_expr_mut_try(
            value,
            env,
            mut_env,
            loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            None,
            in_try,
          )
          match typed.ty {
            ResString => mk(TERaise(typed), ResNever)
            _ =>
              raise FrontendError(
                "'raise' expects a 'Failure' (String) value in the subset, found \{res_name(typed.ty)}",
              )
          }
        }
      }
    }
    STry(body, cases) => {
      // The body is checked with `in_try = true` (the innermost
      // `try` catches its `raise` / fallible `parse_*` calls);
      // catch handlers are checked with the *outer* `in_try`, so a
      // raise inside a handler targets the next enclosing `try`.
      let body_typed = check_expr_mut_try(
        body, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, true,
      )
      let typed_cases : Array[TypedMatchCase] = []
      let mut result_ty : ResTy? = None
      let mut catch_all = false
      let last_index = cases.length() - 1
      for i, case_ in cases {
        check_pattern(case_.pattern, TyString, ctx)
        match case_.pattern {
          SPWild | SPBind(_) =>
            if i != last_index {
              raise FrontendError(
                "unguarded wildcard/binding catch-all pattern must be the last case in try/catch",
              )
            }
          _ => ()
        }
        let body_env = env.copy()
        bind_pattern(case_.pattern, TyString, body_env, ctx)
        let guard_typed = match case_.guard_ {
          Some(guard_expr) => {
            let guard_typed = check_expr_mut_try(
              guard_expr,
              body_env,
              mut_env,
              loops,
              sigs,
              ret_ty,
              generic,
              records,
              seen,
              effects,
              resume_ty,
              ctx,
              None,
              in_try,
            )
            require_bool(guard_typed.ty, "try/catch guard")
            Some(guard_typed)
          }
          None => None
        }
        let case_expected = match expected {
          Some(_) => expected
          None =>
            match result_ty {
              Some(prev) =>
                match prev {
                  ResNever => None
                  _ => Some(prev)
                }
              None => None
            }
        }
        let typed_body = check_expr_mut_try(
          case_.body,
          body_env,
          mut_env,
          loops,
          sigs,
          ret_ty,
          generic,
          records,
          seen,
          effects,
          resume_ty,
          ctx,
          case_expected,
          in_try,
        )
        result_ty = match result_ty {
          Some(prev) =>
            Some(loose_unify(prev, typed_body.ty, "try/catch handler bodies"))
          None => Some(typed_body.ty)
        }
        match case_.pattern {
          SPWild | SPBind(_) => catch_all = true
          _ => ()
        }
        typed_cases.push({
          pattern: case_.pattern,
          guard_: guard_typed,
          body: typed_body,
        })
      }
      if !catch_all {
        raise FrontendError(
          "try/catch must end with a wildcard '_' or binding catch-all pattern",
        )
      }
      // Every handler body must produce the body's type (the `try`
      // expression's type is the body's type; a Never handler is
      // compatible, matching `loose_unify`).
      match body_typed.ty {
        ResNever => ()
        other =>
          for case_typed in typed_cases {
            match case_typed.body.ty {
              ResNever => ()
              _ =>
                if !res_eq(case_typed.body.ty, other) {
                  raise FrontendError(
                    "try/catch handler must return \{res_name(other)}, found \{res_name(case_typed.body.ty)}",
                  )
                }
            }
          }
      }
      mk(TETry(body_typed, typed_cases), body_typed.ty)
    }
    SHandle(body, effect, clauses) => {
      let effect_decl = match effects.get(effect) {
        Some(decl) => decl
        None => raise FrontendError("unknown effect '\{effect}' in 'handle'")
      }
      if clauses.length() == 0 {
        raise FrontendError("'handle ... with \{effect}' has no clauses")
      }
      // The body is checked with the enclosing environment; any raise
      // inside it (in this or nested functions) dispatches through the
      // handler stack at runtime.
      let body_typed = check_expr_mut_try(
        body, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let typed_clauses : Array[TypedExpr] = []
      for clause in clauses {
        let signature = match find_effect_op(effect_decl, clause.op) {
          Some(signature) => signature
          None =>
            raise FrontendError(
              "'handle' clause for unknown operation '\{clause.op}' of effect '\{effect}'",
            )
        }
        if clause.binders.length() != signature.params.length() {
          raise FrontendError(
            "handler clause for '\{effect}.\{clause.op}' binds \{clause.binders.length()} name(s), but the operation takes \{signature.params.length()}",
          )
        }
        // The handler clause body is a closure: parameters are the
        // operation binders, the return type is the operation's return
        // type, and `resume(v)` inside is a `return v` from that
        // closure. Free variables are captured like any closure.
        let clause_params : Array[(String, Ty)] = []
        let mut binder_index = 0
        for binder in clause.binders {
          clause_params.push((binder, signature.params[binder_index].1))
          binder_index = binder_index + 1
        }
        let clause_env = env.copy()
        for pair in clause_params {
          clause_env.set(pair.0, pair.1)
        }
        // The clause body is checked with `resume_ty` set to the
        // operation's return type, so `resume(v)` is checked against
        // it and lowers to a `return` from the clause function.
        let handler_typed = check_expr_mut_try(
          clause.body,
          clause_env,
          mut_env,
          loops,
          sigs,
          signature.ret,
          generic,
          records,
          seen,
          effects,
          Some(signature.ret),
          ctx,
          None,
          // Handler clauses are function boundaries too (see SClosure).
          false,
        )
        expect_function_result(
          handler_typed.ty,
          signature.ret,
          "handler clause for '\{effect}.\{clause.op}'",
        )
        // Rebuild as a TEClosure with the operation binders as params
        // and no captures recorded yet (computed by the caller via the
        // same free-variable analysis as ordinary closures).
        let free : Array[String] = []
        let param_names : Array[String] = []
        for pair in clause_params {
          param_names.push(pair.0)
        }
        collect_free_vars(clause.body, param_names, free)
        let captures : Array[(String, Ty, Bool)] = []
        for free_name in free {
          match env.get(free_name) {
            Some(ty) =>
              captures.push((free_name, ty, is_mutable_var(free_name, mut_env)))
            None => ()
          }
        }
        let clause_param_res : Array[ResTy] = []
        for pair in clause_params {
          clause_param_res.push(ty_to_res(pair.1))
        }
        typed_clauses.push(
          mk(
            TEClosure(clause_params, signature.ret, handler_typed, captures),
            ResFn(clause_param_res, ty_to_res(signature.ret)),
          ),
        )
      }
      mk(TEHandle(body_typed, effect, typed_clauses), body_typed.ty)
    }
    SResume(value_opt) =>
      match resume_ty {
        None =>
          raise FrontendError(
            "'resume' is only supported inside an effect handler clause",
          )
        Some(expected) =>
          match value_opt {
            Some(value) => {
              let typed = check_expr_mut_try(
                value,
                env,
                mut_env,
                loops,
                sigs,
                ret_ty,
                generic,
                records,
                seen,
                effects,
                resume_ty,
                ctx,
                None,
                in_try,
              )
              expect_loose(typed.ty, expected, "'resume' argument")
              mk(TEReturn(Some(typed)), ResNever)
            }
            None =>
              match expected {
                TyUnit => mk(TEReturn(None), ResNever)
                _ =>
                  raise FrontendError(
                    "'resume' without a value requires the operation to return Unit, got \{ty_name(expected)}",
                  )
              }
          }
      }
    SReturn(value_opt) =>
      match value_opt {
        Some(value) => {
          // Guide the value by the function's return type so a
          // parameterless variant (`return None` in a
          // `-> UInt16?` function) infers its enum instantiation.
          let typed = check_expr_mut_try(
            value,
            env,
            mut_env,
            loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            Some(ty_to_res(ret_ty)),
            in_try,
          )
          expect_loose(typed.ty, ret_ty, "return value")
          mk(TEReturn(Some(typed)), ResNever)
        }
        None => {
          match ret_ty {
            TyUnit => ()
            _ =>
              raise FrontendError(
                "bare 'return' is only valid in a function returning Unit (declared return type is \{ty_name(ret_ty)})",
              )
          }
          mk(TEReturn(None), ResNever)
        }
      }
    SSeq(exprs, last_expr) => {
      let typed_front : Array[TypedExpr] = []
      let mut front_never = false
      for expr in exprs {
        let typed = check_expr_mut_try(
          expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
          resume_ty, ctx, expected, in_try,
        )
        if res_eq(typed.ty, ResNever) {
          front_never = true
        }
        typed_front.push(typed)
      }
      let last_typed = check_expr_mut_try(
        last_expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let result_ty = if front_never { ResNever } else { last_typed.ty }
      mk(TESeq(typed_front, last_typed), result_ty)
    }
    SWhile(cond, body, else_opt, label) => {
      let cond_typed = check_expr_mut_try(
        cond, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      require_bool(cond_typed.ty, "while condition")
      let loop_ctx = { label, is_loop: true, binders: [], }
      let body_loops = loops.copy()
      body_loops.push(loop_ctx)
      let body_typed = check_expr_mut_try(
        body, env, mut_env, body_loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let else_typed = match else_opt {
        Some(else_expr) =>
          Some(
            check_expr_mut_try(
              else_expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
              effects, resume_ty, ctx, expected, in_try,
            ),
          )
        None => None
      }
      // Without a `nobreak` block the loop is Unit-valued and a
      // valued break is rejected (core 4110). With one, the loop
      // yields the nobreak value's type, unified with every break
      // targeting this loop (valueless breaks count as Unit).
      let result_ty = match else_typed {
        None => {
          let break_types : Array[ResTy] = []
          collect_break_types(body_typed, label, break_types)
          for break_ty in break_types {
            if !res_eq(break_ty, ResUnit) {
              raise FrontendError(
                "valued 'break' in a 'while' loop without a 'nobreak' block is not supported in the subset; add a 'nobreak' block or remove the break value",
              )
            }
          }
          ResUnit
        }
        Some(else_typed) =>
          unify_break_types(body_typed, label, else_typed.ty, "while loop")
      }
      mk(TEWhile(cond_typed, body_typed, else_typed, label), result_ty)
    }
    SFor(binder_exprs, cond_opt, step_exprs, body, else_opt, label, is_iterator) => {
      // Binders are checked progressively: each init expression may
      // see the binders before it (`for i = 0, j = i + 1; ...`).
      let binder_typed : Array[(String, TypedExpr)] = []
      let loop_env = env.copy()
      let loop_mut = mut_env.copy()
      for (name, init) in binder_exprs {
        let init_typed = check_expr_mut_try(
          init, loop_env, loop_mut, loops, sigs, ret_ty, generic, records, seen,
          effects, resume_ty, ctx, expected, in_try,
        )
        expect_bindable(init_typed.ty, "for loop variable '\{name}'")
        let binding_ty = res_to_ty(init_typed.ty)
        loop_env.set(name, binding_ty)
        loop_mut.set(name, binding_ty)
        binder_typed.push((name, init_typed))
      }
      let binder_names : Array[String] = []
      for (name, _) in binder_typed {
        binder_names.push(name)
      }
      let loop_ctx = { label, is_loop: true, binders: binder_names, }
      let body_loops = loops.copy()
      body_loops.push(loop_ctx)
      let cond_typed = match cond_opt {
        Some(cond) => {
          let typed = check_expr_mut_try(
            cond, loop_env, loop_mut, loops, sigs, ret_ty, generic, records, seen,
            effects, resume_ty, ctx, expected, in_try,
          )
          require_bool(typed.ty, "for condition")
          Some(typed)
        }
        None => None
      }
      let body_typed = check_expr_mut_try(
        body, loop_env, loop_mut, body_loops, sigs, ret_ty, generic, records, seen,
        effects, resume_ty, ctx, expected, in_try,
      )
      let step_typed : Array[(String, TypedExpr)] = []
      for (name, step) in step_exprs {
        let typed = check_expr_mut_try(
          step, loop_env, loop_mut, body_loops, sigs, ret_ty, generic, records, seen,
          effects, resume_ty, ctx, expected, in_try,
        )
        match loop_env.get(name) {
          Some(expected_ty) =>
            expect_strict(typed.ty, expected_ty, "step value for '\{name}'")
          None => ()
        }
        step_typed.push((name, typed))
      }
      let else_typed = match else_opt {
        Some(else_expr) =>
          Some(
            check_expr_mut_try(
              else_expr, loop_env, loop_mut, loops, sigs, ret_ty, generic, records,
              seen, effects, resume_ty, ctx, expected, in_try,
            ),
          )
        None => None
      }
      // Without a `nobreak` block the loop is Unit-valued and a
      // valued break is rejected (core 4110); with one, the loop
      // yields the nobreak value's type unified with every break
      // targeting this loop. The step is not checked for breaks:
      // typecheck already pushed the loop context there, so a
      // break in the step (core allows it) is collected too.
      let result_ty = match else_typed {
        None => {
          let break_types : Array[ResTy] = []
          collect_break_types(body_typed, label, break_types)
          for (_, step) in step_typed {
            collect_break_types(step, label, break_types)
          }
          for break_ty in break_types {
            if !res_eq(break_ty, ResUnit) {
              raise FrontendError(
                "valued 'break' in a 'for' loop without a 'nobreak' block is not supported in the subset; add a 'nobreak' block or remove the break value",
              )
            }
          }
          ResUnit
        }
        Some(else_typed) => {
          let step_values : Array[TypedExpr] = []
          for (_, step) in step_typed {
            step_values.push(step)
          }
          let probe = mk(TESeq([body_typed] + step_values, body_typed), ResUnit)
          unify_break_types(probe, label, else_typed.ty, "for loop")
        }
      }
      mk(
        TEFor(
          binder_typed, cond_typed, step_typed, body_typed, else_typed, label, is_iterator,
        ),
        result_ty,
      )
    }
    SForEach(name, lo, hi, body, else_opt, label, inclusive, reverse) => {
      // The parser only surfaces an `Infix` range here; the extractor
      // already rejected non-range expressions and non-variable patterns.
      let lo_typed = check_expr_mut_try(
        lo, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty,
        ctx, expected, in_try,
      )
      require_int(lo_typed.ty, "for x in ... range start")
      let hi_typed = check_expr_mut_try(
        hi, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty,
        ctx, expected, in_try,
      )
      require_int(hi_typed.ty, "for x in ... range end")
      let loop_env = env.copy()
      loop_env.set(name, TyInt)
      let loop_mut = mut_env.copy()
      loop_mut.set(name, TyInt)
      let loop_ctx = { label, is_loop: true, binders: [], }
      let body_loops = loops.copy()
      body_loops.push(loop_ctx)
      let body_typed = check_expr_mut_try(
        body, loop_env, loop_mut, body_loops, sigs, ret_ty, generic, records, seen,
        effects, resume_ty, ctx, expected, in_try,
      )
      let else_typed = match else_opt {
        Some(else_expr) =>
          Some(
            check_expr_mut_try(
              else_expr, loop_env, loop_mut, loops, sigs, ret_ty, generic, records,
              seen, effects, resume_ty, ctx, expected, in_try,
            ),
          )
        None => None
      }
      let result_ty = match else_typed {
        None => {
          let break_types : Array[ResTy] = []
          collect_break_types(body_typed, label, break_types)
          for break_ty in break_types {
            if !res_eq(break_ty, ResUnit) {
              raise FrontendError(
                "valued 'break' in a 'for x in ...' loop without a 'nobreak' block is not supported in the subset; add a 'nobreak' block or remove the break value",
              )
            }
          }
          ResUnit
        }
        Some(else_typed) =>
          unify_break_types(
            body_typed,
            label,
            else_typed.ty,
            "for x in ... loop",
          )
      }
      mk(
        TEForEach(
          name, lo_typed, hi_typed, body_typed, else_typed, label, inclusive, reverse,
        ),
        result_ty,
      )
    }
    SListComp(names, iterable, guard_opt, body) => {
      // Desugared, exactly as core elaborates a comprehension:
      //   let mut __comp_acc : Array[Elem] = []
      //   for names in iterable { if guard { __comp_acc.push(body) } }
      //   __comp_acc
      // The accumulator's element type is unknown until the body
      // is checked, so the body is checked first (in the loop-binder
      // environment, with the enclosing `expected` array element
      // type as its expectation) and the accumulator is then built
      // as a typed `TELetMut` wrapping a `TEForEachArray` loop
      // whose body pushes the already-checked element.
      let iterable_typed = check_expr_mut_try(
        iterable, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let binder_tys : Array[ResTy] = match iterable_typed.ty {
        ResNever =>
          raise FrontendError(
            "list comprehension iterable: expression never returns",
          )
        ResArray(elem)
        | ResFixedArray(elem)
        | ResReadOnlyArray(elem)
        | ResUninitializedArray(elem)
        | ResArrayView(elem)
        | ResMutArrayView(elem) =>
          match names.length() {
            1 => [elem]
            _ => [ResInt, elem]
          }
        ResBytes | ResBytesView =>
          match names.length() {
            1 => [ResByte]
            _ => [ResInt, ResByte]
          }
        ResString | ResStringView =>
          match names.length() {
            1 => [ResChar]
            _ => [ResInt, ResChar]
          }
        ResIter(elem) =>
          match names.length() {
            1 => [elem]
            _ =>
              raise FrontendError(
                "list comprehension over an Iter supports only a single loop variable in the subset",
              )
          }
        other =>
          raise FrontendError(
            "list comprehension iterable must be an Array, FixedArray, ReadOnlyArray, UninitializedArray, ArrayView, MutArrayView, Bytes, BytesView, String, StringView or Iter type, found \{res_name(other)}",
          )
      }
      let body_env = env.copy()
      for (name, binder_ty) in names.zip(binder_tys) {
        body_env.set(name, res_to_ty(binder_ty))
      }
      let body_loops = loops.copy()
      body_loops.push({ label: None, is_loop: true, binders: [], })
      let body_expected = match expected {
        Some(ResArray(elem)) => Some(elem)
        _ => None
      }
      // Fresh accumulator name: `__comp_acc` plus a suffix that
      // does not collide with any in-scope binding.
      let mut acc_name = "__comp_acc"
      let mut suffix = 0
      while env.contains(acc_name) || mut_env.contains(acc_name) {
        suffix = suffix + 1
        acc_name = "__comp_acc_\{suffix}"
      }
      // The body is checked once per guard shape, with the pattern
      // bindings added for `is` guards; a plain guard checks the
      // body in the loop-binder environment. The body check both
      // fixes the element type (when the enclosing context did not)
      // and supplies the pushed value.
      let (push_body, elem_ty) = match guard_opt {
        None => {
          let body_typed = check_expr_mut_try(
            body, body_env, mut_env, body_loops, sigs, ret_ty, generic, records,
            seen, effects, resume_ty, ctx, body_expected, in_try,
          )
          match body_typed.ty {
            ResNever =>
              raise FrontendError(
                "list comprehension body never returns; the element type cannot be inferred",
              )
            _ => ()
          }
          match body_expected {
            Some(elem) =>
              expect_res(body_typed.ty, elem, "list comprehension body")
            None => ()
          }
          (
            mk(TEPush(acc_name, body_typed), ResUnit),
            match body_expected {
              Some(elem) => elem
              None => body_typed.ty
            },
          )
        }
        Some(GBool(guard_expr)) => {
          let guard_typed = check_expr_mut_try(
            guard_expr,
            body_env,
            mut_env,
            body_loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            None,
            in_try,
          )
          require_bool(guard_typed.ty, "list comprehension guard")
          let body_typed = check_expr_mut_try(
            body, body_env, mut_env, body_loops, sigs, ret_ty, generic, records,
            seen, effects, resume_ty, ctx, body_expected, in_try,
          )
          match body_typed.ty {
            ResNever =>
              raise FrontendError(
                "list comprehension body never returns; the element type cannot be inferred",
              )
            _ => ()
          }
          match body_expected {
            Some(elem) =>
              expect_res(body_typed.ty, elem, "list comprehension body")
            None => ()
          }
          (
            mk(
              TEIf(guard_typed, mk(TEPush(acc_name, body_typed), ResUnit), None),
              ResUnit,
            ),
            match body_expected {
              Some(elem) => elem
              None => body_typed.ty
            },
          )
        }
        Some(GIs(scrutinee, pattern)) => {
          let scrutinee_typed = check_expr_mut_try(
            scrutinee,
            body_env,
            mut_env,
            body_loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            None,
            in_try,
          )
          let scrutinee_ty = match scrutinee_typed.ty {
            ResUnit =>
              raise FrontendError(
                "list comprehension 'is' guard: scrutinee has type Unit",
              )
            ResFn(_, _) =>
              raise FrontendError(
                "list comprehension 'is' guard: scrutinee has a function type",
              )
            _ => res_to_ty(scrutinee_typed.ty)
          }
          check_pattern(pattern, scrutinee_ty, ctx)
          match pattern {
            SPOr(branches) =>
              for branch in branches {
                if !same_pattern_bindings(branches[0], branch) {
                  raise FrontendError(
                    "or-pattern branches must bind the same names in list comprehension guard",
                  )
                }
              }
            _ => ()
          }
          let pat_env = body_env.copy()
          bind_pattern(pattern, scrutinee_ty, pat_env, ctx)
          let body_typed = check_expr_mut_try(
            body, pat_env, mut_env, body_loops, sigs, ret_ty, generic, records, seen,
            effects, resume_ty, ctx, body_expected, in_try,
          )
          match body_typed.ty {
            ResNever =>
              raise FrontendError(
                "list comprehension body never returns; the element type cannot be inferred",
              )
            _ => ()
          }
          match body_expected {
            Some(elem) =>
              expect_res(body_typed.ty, elem, "list comprehension body")
            None => ()
          }
          (
            mk(
              TEMatch(scrutinee_typed, [
                {
                  pattern,
                  guard_: None,
                  body: mk(TEPush(acc_name, body_typed), ResUnit),
                },
                { pattern: SPWild, guard_: None, body: mk(TEUnitLit, ResUnit), },
              ]),
              ResUnit,
            ),
            match body_expected {
              Some(elem) => elem
              None => body_typed.ty
            },
          )
        }
      }
      // The element type must be one the array literal / push paths
      // accept; reject the same shapes `SArrayLit` rejects.
      match elem_ty {
        ResInt
        | ResInt64
        | ResUInt
        | ResUInt64
        | ResInt16
        | ResUInt16
        | ResByte
        | ResChar
        | ResFloat
        | ResDouble
        | ResBool
        | ResString
        | ResArray(_)
        | ResFixedArray(_)
        | ResStruct(_)
        | ResEnum(_)
        | ResTuple(_)
        | ResFn(_, _) => ()
        _ =>
          raise FrontendError(
            "list comprehension element must be an integer, Float, Double, Bool, String, an Array, a FixedArray, a struct/enum value, a tuple or a function value in the subset, found \{res_name(elem_ty)}",
          )
      }
      let loop_typed = mk(
        TEForEachArray(names, iterable_typed, [], [], push_body, None, None),
        ResUnit,
      )
      let acc_typed = mk(TEArrayLit([]), ResArray(elem_ty))
      let final_typed = mk(
        TESeq([loop_typed], mk(TEVar(acc_name), ResArray(elem_ty))),
        ResArray(elem_ty),
      )
      mk(TELetMut(acc_name, acc_typed, final_typed), ResArray(elem_ty))
    }
    SForEachArray(
      names,
      iterable,
      init_pairs,
      continue_pairs,
      body,
      else_opt,
      label,
    ) => {
      let iterable_typed = check_expr_mut_try(
        iterable, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      // The binder types depend on the iterable kind: a one-pattern
      // form binds the element; a two-pattern form binds
      // (index, element) for containers, Bytes and String views,
      // but Iter only supports the one-pattern form.
      let binder_tys : Array[ResTy] = match iterable_typed.ty {
        ResNever =>
          raise FrontendError("for x in ... iterable: expression never returns")
        ResArray(elem)
        | ResFixedArray(elem)
        | ResReadOnlyArray(elem)
        | ResUninitializedArray(elem)
        | ResArrayView(elem)
        | ResMutArrayView(elem) =>
          match names.length() {
            1 => [elem]
            _ => [ResInt, elem]
          }
        ResBytes =>
          match names.length() {
            1 => [ResByte]
            _ => [ResInt, ResByte]
          }
        ResBytesView =>
          match names.length() {
            1 => [ResByte]
            _ => [ResInt, ResByte]
          }
        ResString =>
          match names.length() {
            1 => [ResChar]
            _ => [ResInt, ResChar]
          }
        ResStringView =>
          match names.length() {
            1 => [ResChar]
            _ => [ResInt, ResChar]
          }
        ResIter(elem) =>
          match names.length() {
            1 => [elem]
            _ =>
              raise FrontendError(
                "for x in ... over an Iter supports only a single loop variable in the subset",
              )
          }
        other =>
          raise FrontendError(
            "for x in ... iterable must be an Array, FixedArray, ReadOnlyArray, UninitializedArray, ArrayView, MutArrayView, Bytes, BytesView, String, StringView or Iter type, found \{res_name(other)}",
          )
      }
      // Init binders are checked progressively (each may see the
      // previous init binders) and are mutable, so the body and
      // continue expressions can assign them.
      let loop_env = env.copy()
      let loop_mut = mut_env.copy()
      let init_typed : Array[(String, TypedExpr)] = []
      for (name, init) in init_pairs {
        let typed = check_expr_mut_try(
          init, loop_env, loop_mut, loops, sigs, ret_ty, generic, records, seen,
          effects, resume_ty, ctx, expected, in_try,
        )
        expect_bindable(typed.ty, "for x in ... init variable '\{name}'")
        let binding_ty = res_to_ty(typed.ty)
        loop_env.set(name, binding_ty)
        loop_mut.set(name, binding_ty)
        init_typed.push((name, typed))
      }
      // Loop variables are read-only: they are not added to
      // loop_mut, so `name = ...` inside the body is rejected as
      // immutable assignment.
      for (name, binder_ty) in names.zip(binder_tys) {
        loop_env.set(name, res_to_ty(binder_ty))
      }
      let init_names : Array[String] = []
      for (name, _) in init_typed {
        init_names.push(name)
      }
      let loop_ctx = { label, is_loop: true, binders: init_names, }
      let body_loops = loops.copy()
      body_loops.push(loop_ctx)
      // The continue expressions run after each iteration and see
      // both the init binders and the loop variables.
      let continue_typed : Array[(String, TypedExpr)] = []
      for (name, cont) in continue_pairs {
        let typed = check_expr_mut_try(
          cont, loop_env, loop_mut, body_loops, sigs, ret_ty, generic, records, seen,
          effects, resume_ty, ctx, expected, in_try,
        )
        match loop_env.get(name) {
          Some(expected_ty) =>
            expect_strict(typed.ty, expected_ty, "continue value for '\{name}'")
          None => ()
        }
        continue_typed.push((name, typed))
      }
      let body_typed = check_expr_mut_try(
        body, loop_env, loop_mut, body_loops, sigs, ret_ty, generic, records, seen,
        effects, resume_ty, ctx, expected, in_try,
      )
      let else_typed = match else_opt {
        Some(else_expr) =>
          Some(
            check_expr_mut_try(
              else_expr, loop_env, loop_mut, loops, sigs, ret_ty, generic, records,
              seen, effects, resume_ty, ctx, expected, in_try,
            ),
          )
        None => None
      }
      let result_ty = match else_typed {
        None => {
          let break_types : Array[ResTy] = []
          collect_break_types(body_typed, label, break_types)
          for break_ty in break_types {
            if !res_eq(break_ty, ResUnit) {
              raise FrontendError(
                "valued 'break' in a 'for x in ...' loop without a 'nobreak' block is not supported in the subset; add a 'nobreak' block or remove the break value",
              )
            }
          }
          ResUnit
        }
        Some(else_typed) =>
          unify_break_types(
            body_typed,
            label,
            else_typed.ty,
            "for x in ... loop",
          )
      }
      mk(
        TEForEachArray(
          names, iterable_typed, init_typed, continue_typed, body_typed, else_typed,
          label,
        ),
        result_ty,
      )
    }
    SBreak(value_opt, label) => {
      resolve_loop_target(label, loops, "break")
      let value_typed = match value_opt {
        Some(value) =>
          Some(
            check_expr_mut_try(
              value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
              resume_ty, ctx, expected, in_try,
            ),
          )
        None => None
      }
      // A break value of `ResNever` (e.g. `break return ...`) never
      // produces a value; the enclosing target's unification skips
      // it. Other values must be bindable (not Iter).
      match value_typed {
        Some(value) =>
          if !res_eq(value.ty, ResNever) {
            expect_bindable(value.ty, "break value")
          }
        None => ()
      }
      mk(TEBreak(value_typed, label), ResNever)
    }
    SContinue(values, label) => {
      resolve_loop_target(label, loops, "continue")
      let values_typed : Array[TypedExpr] = []
      for value in values {
        let typed = check_expr_mut_try(
          value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
          resume_ty, ctx, expected, in_try,
        )
        expect_bindable(typed.ty, "continue value")
        values_typed.push(typed)
      }
      // A plain `continue` (no values) re-evaluates the loop
      // head / advances normally; only a valued continue must
      // supply exactly one value per loop binder.
      if values_typed.length() != 0 {
        match find_continue_ctx(loops, label) {
          Some(target) =>
            if values_typed.length() != target.binders.length() {
              raise FrontendError(
                "continue with \{values_typed.length()} value(s) does not match the enclosing loop's \{target.binders.length()} binder(s)",
              )
            }
          None => ()
        }
      }
      // Each value must match the binder it supplies, in order.
      match find_continue_ctx(loops, label) {
        Some(target) =>
          for (value_typed, binder_name) in values_typed.zip(target.binders) {
            match mut_env.get(binder_name) {
              Some(expected_ty) =>
                expect_strict(
                  value_typed.ty,
                  expected_ty,
                  "continue value for '\{binder_name}'",
                )
              None => ()
            }
          }
        None => ()
      }
      mk(TEContinue(values_typed, label), ResNever)
    }
    SLabelledBlock(label, body) => {
      // A plain labelled block is a `break` target (core: `break
      // label~` exits it); push it as a non-loop jump target so
      // `break label~` resolves and unlabelled jumps inside it are
      // rejected, mirroring core errors 4111/4112.
      let block_ctx = { label: Some(label), is_loop: false, binders: [], }
      let body_loops = loops.copy()
      body_loops.push(block_ctx)
      let body_typed = check_expr_mut_try(
        body, env, mut_env, body_loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      // The block's type is the unified type of the body fall-through
      // value and every `break label~` value (valueless breaks count
      // as Unit, so a valueless break in a non-Unit block is a type
      // error, mirroring core 4014).
      let result_ty = unify_break_types(
        body_typed,
        Some(label),
        body_typed.ty,
        "labelled block '\{label}~'",
      )
      mk(TELabelledBlock(label, body_typed), result_ty)
    }
    SLetMut(name, ann_opt, rhs, body) => {
      // The annotation (if any) participates in inference: it is
      // resolved before the RHS is checked, drives the element type
      // of an empty array literal, and the RHS must match it
      // strictly. Without it the binding type comes from the RHS.
      let ann_res : ResTy? = match ann_opt {
        Some(ann) => Some(ty_to_res(resolve_decl_ty(ann, ctx)))
        None => None
      }
      let rhs_typed = check_expr_mut_with_expected(
        rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, ann_res,
      )
      // A `let mut` Iter binding is accepted: the binding owns a
      // persistent cursor like a plain `let` (lowering builds it
      // once in `TELetMut` and cleans it up with the binding's
      // scope). Reassignment of an Iter binding is rejected by
      // `SAssign` below, since replacing a single-pass cursor would
      // have to drop the old cursor and build a fresh one, which
      // the `let mut` slot model does not represent.
      match rhs_typed.ty {
        ResNever =>
          raise FrontendError(
            "let mut '\{name}': cannot bind an expression that never returns",
          )
        _ => ()
      }
      match ann_res {
        Some(expected) =>
          if !res_eq(rhs_typed.ty, expected) {
            raise FrontendError(
              "annotation of 'let mut \{name}': expected \{res_name(expected)}, found \{res_name(rhs_typed.ty)}",
            )
          }
        None => ()
      }
      let binding_ty = res_to_ty(rhs_typed.ty)
      let body_env = env.copy()
      body_env.set(name, binding_ty)
      let body_mut = mut_env.copy()
      body_mut.set(name, binding_ty)
      let body_typed = check_expr_mut_try(
        body, body_env, body_mut, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      mk(TELetMut(name, rhs_typed, body_typed), body_typed.ty)
    }
    SAssign(name, rhs, aug_op) => {
      let target_ty = match mut_env.get(name) {
        Some(ty) => ty
        None => {
          if env.contains(name) || ctx.consts.contains(name) {
            // Top-level `const` / `let` bindings are read-only: the
            // global slot of a degraded `let` is written only by
            // `mb_init_top_lets()`, never by user code.
            raise FrontendError(
              "cannot assign to immutable variable '\{name}' in the subset; use 'let mut' to declare it",
            )
          }
          raise FrontendError("unknown variable '\{name}'")
        }
      }
      // An Iter binding (plain `let` or `let mut`) is a cursor, not
      // a value: it can never be reassigned, because the old cursor
      // would have to be dropped and a fresh one built. Reject
      // `it = ...` for any Iter-typed target (augmented forms fall
      // through to the integer/float check, which also rejects them).
      match ty_contains_iter(resolve_decl_ty(target_ty, ctx)) {
        true =>
          raise FrontendError(
            "cannot assign to Iter variable '\{name}' in the subset; Iter bindings are single-pass cursors and cannot be reassigned",
          )
        false => ()
      }
      match aug_op {
        None => {
          // Type the right-hand side against the target's own
          // type, not the enclosing `expected`: a literal in
          // `n = 1023` inside a `Double` function body must stay
          // `Int` (the then-branch inherits the if-expression's
          // expected type).
          let rhs_typed = check_expr_mut_try(
            rhs,
            env,
            mut_env,
            loops,
            sigs,
            ret_ty,
            generic,
            records,
            seen,
            effects,
            resume_ty,
            ctx,
            Some(ty_to_res(resolve_decl_ty(target_ty, ctx))),
            in_try,
          )
          expect_strict(rhs_typed.ty, target_ty, "assigned value to '\{name}'")
          mk(TEAssign(name, rhs_typed, None), ResUnit)
        }
        Some(op) =>
          match op {
            "+" | "-" | "*" | "/" | "%" | "&" | "|" | "^" => {
              let target_res = ty_to_res(resolve_decl_ty(target_ty, ctx))
              if !is_integer_ty(target_res) && !is_float_ty(target_res) {
                raise FrontendError(
                  "augmented assignment '\{op}=' requires an integer or floating-point variable in the subset, got '\{name}' of type \{ty_name(target_ty)}",
                )
              }
              // The right-hand side is typed against the target's
              // own type, not the enclosing `expected`: a numeric
              // literal in `n += 1022 - 53` inside a `Double`
              // function body must stay `Int`.
              let rhs_typed = check_expr_mut_try(
                rhs,
                env,
                mut_env,
                loops,
                sigs,
                ret_ty,
                generic,
                records,
                seen,
                effects,
                resume_ty,
                ctx,
                Some(target_res),
                in_try,
              )
              if is_float_ty(target_res) {
                require_same_float(target_res, rhs_typed.ty, op)
              } else {
                require_same_integer(target_res, rhs_typed.ty, op)
              }
              mk(TEAssign(name, rhs_typed, Some(op)), ResUnit)
            }
            "<<" | ">>" => {
              let target_res = ty_to_res(resolve_decl_ty(target_ty, ctx))
              if !is_integer_ty(target_res) {
                raise FrontendError(
                  "augmented assignment '\{op}=' requires an integer variable in the subset, got '\{name}' of type \{ty_name(target_ty)}",
                )
              }
              // Shift amounts are always `Int`.
              let rhs_typed = check_expr_mut_try(
                rhs,
                env,
                mut_env,
                loops,
                sigs,
                ret_ty,
                generic,
                records,
                seen,
                effects,
                resume_ty,
                ctx,
                None,
                in_try,
              )
              require_shift_amount(rhs_typed.ty, op)
              mk(TEAssign(name, rhs_typed, Some(op)), ResUnit)
            }
            _ =>
              raise FrontendError(
                "augmented assignment '\{op}=' is not supported in the subset",
              )
          }
      }
    }
    SAnonRecordLit(fields, loc) => {
      // Anonymous `{ field: expr, ... }` literals carry no type
      // name: resolve through the enclosing `expected` type. Only
      // a named struct expectation (`ResStruct`) can name the
      // target — generic instantiations are not expected-typed in
      // the subset, so those stay rejected. The resolved literal
      // is re-checked as an `SStructLit`, reusing the field-count,
      // duplicate and missing-field validation exactly.
      let type_name = match expected {
        Some(ResStruct(name)) => name
        _ =>
          raise FrontendError(
            "anonymous record literal has no expected struct type in the subset; use 'Type::{ ... }'",
          )
      }
      let _ = loc
      check_expr_mut_try(
        SStructLit(type_name, fields),
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        expected,
        in_try,
      )
    }
    SStructLit(type_name, fields) =>
      // A generic struct's instantiation is inferred from the field
      // values: check each field against the generic declaration's
      // pattern types, unify the `TyVar`s, then materialize the
      // instance and re-check the fields against its concrete
      // declaration. A non-generic struct checks exactly as before.
      match ctx.generic_structs.get(type_name) {
        Some(generic_decl) => {
          let bindings : Map[String, Ty] = Map([])
          let typed_fields : Array[(String, TypedExpr)] = []
          let used : Array[String] = []
          for (field_name, field_expr) in fields {
            if used.contains(field_name) {
              raise FrontendError(
                "duplicate field '\{field_name}' in struct '\{type_name}' literal",
              )
            }
            used.push(field_name)
            let field_decl = match find_struct_field(generic_decl, field_name) {
              Some(field_decl) => field_decl
              None =>
                raise FrontendError(
                  "struct '\{type_name}' has no field '\{field_name}'",
                )
            }
            let typed = check_expr_mut_try(
              field_expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
              effects, resume_ty, ctx, expected, in_try,
            )
            match typed.ty {
              ResNever =>
                raise FrontendError(
                  "field '\{field_name}' of struct '\{type_name}': expected \{ty_name(field_decl.ty)}, but the expression never returns (it always returns)",
                )
              _ =>
                unify_ty(
                  field_decl.ty,
                  res_to_ty(typed.ty),
                  bindings,
                  "field '\{field_name}' of struct '\{type_name}'",
                )
            }
            typed_fields.push((field_name, typed))
          }
          for field_decl in generic_decl.fields {
            if !used.contains(field_decl.name) {
              raise FrontendError(
                "struct '\{type_name}' literal is missing field '\{field_decl.name}'",
              )
            }
          }
          for type_param in generic_decl.type_params {
            if !bindings.contains(type_param) {
              raise FrontendError(
                "cannot infer type parameter '\{type_param}' of struct '\{type_name}': no field determines it",
              )
            }
          }
          let values : Array[Ty] = []
          for type_param in generic_decl.type_params {
            values.push(bindings.get(type_param).unwrap())
          }
          let instance_name = instance_key(type_name, values)
          ensure_instance(type_name, true, values, ctx)
          let instance = match ctx.structs.get(instance_name) {
            Some(decl) => decl
            None =>
              raise FrontendError(
                "internal typecheck error: missing struct instance '\{instance_name}'",
              )
          }
          // Re-check every field against the materialized instance so
          // errors name the concrete type, not the pattern.
          for (field_name, typed) in typed_fields {
            let field_decl = find_struct_field(instance, field_name).unwrap()
            expect_strict(
              typed.ty,
              resolve_decl_ty(field_decl.ty, ctx),
              "field '\{field_name}' of struct '\{instance_name}'",
            )
          }
          mk(TEStructLit(instance_name, typed_fields), ResStruct(instance_name))
        }
        None => {
          let decl = match ctx.structs.get(type_name) {
            Some(decl) => decl
            None =>
              if ctx.enums.contains(type_name) {
                raise FrontendError(
                  "cannot construct enum '\{type_name}' with a struct literal",
                )
              } else {
                raise FrontendError("unknown struct type '\{type_name}'")
              }
          }
          if fields.length() != decl.fields.length() {
            raise FrontendError(
              "struct '\{type_name}' expects \{decl.fields.length()} field(s), got \{fields.length()}",
            )
          }
          let typed_fields : Array[(String, TypedExpr)] = []
          let used : Array[String] = []
          for (field_name, field_expr) in fields {
            if used.contains(field_name) {
              raise FrontendError(
                "duplicate field '\{field_name}' in struct '\{type_name}' literal",
              )
            }
            used.push(field_name)
            let field_decl = match find_struct_field(decl, field_name) {
              Some(field_decl) => field_decl
              None =>
                raise FrontendError(
                  "struct '\{type_name}' has no field '\{field_name}'",
                )
            }
            let typed = check_expr_mut_try(
              field_expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
              effects, resume_ty, ctx, expected, in_try,
            )
            expect_strict(
              typed.ty,
              resolve_decl_ty(field_decl.ty, ctx),
              "field '\{field_name}' of struct '\{type_name}'",
            )
            typed_fields.push((field_name, typed))
          }
          for field_decl in decl.fields {
            if !used.contains(field_decl.name) {
              raise FrontendError(
                "struct '\{type_name}' literal is missing field '\{field_decl.name}'",
              )
            }
          }
          mk(TEStructLit(type_name, typed_fields), ResStruct(type_name))
        }
      }
    SField(receiver, field_name) => {
      let receiver_typed = check_expr_mut_try(
        receiver, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
        resume_ty, ctx, expected, in_try,
      )
      let type_name = match receiver_typed.ty {
        ResStruct(name) => name
        _ =>
          raise FrontendError(
            "field access '.\{field_name}' on a non-struct value of type \{res_name(receiver_typed.ty)}",
          )
      }
      let decl = match ctx.structs.get(type_name) {
        Some(decl) => decl
        None =>
          raise FrontendError(
            "internal typecheck error: unknown struct '\{type_name}'",
          )
      }
      let field_decl = match find_struct_field(decl, field_name) {
        Some(field_decl) => field_decl
        None =>
          raise FrontendError(
            "struct '\{type_name}' has no field '\{field_name}'",
          )
      }
      mk(
        TEField(receiver_typed, field_name, type_name),
        ty_to_res(resolve_decl_ty(field_decl.ty, ctx)),
      )
    }
    SFieldSet(receiver, field_name, value, aug_op) => {
      let variable = match receiver {
        SVar(name) => name
        _ =>
          raise FrontendError(
            "field assignment requires a variable receiver, e.g. 'p.field = value'",
          )
      }
      let target_ty = match mut_env.get(variable) {
        Some(ty) => ty
        None =>
          if env.contains(variable) {
            raise FrontendError(
              "cannot assign field '.\{field_name}' of immutable variable '\{variable}'; use 'let mut'",
            )
          } else {
            raise FrontendError("unknown variable '\{variable}'")
          }
      }
      let type_name = match target_ty {
        TyStruct(name) => name
        _ =>
          raise FrontendError(
            "field assignment '.\{field_name}' on a non-struct variable '\{variable}' of type \{ty_name(target_ty)}",
          )
      }
      let decl = match ctx.structs.get(type_name) {
        Some(decl) => decl
        None =>
          raise FrontendError(
            "internal typecheck error: unknown struct '\{type_name}'",
          )
      }
      let field_decl = match find_struct_field(decl, field_name) {
        Some(field_decl) => field_decl
        None =>
          raise FrontendError(
            "struct '\{type_name}' has no field '\{field_name}'",
          )
      }
      if !field_decl.mut_ {
        raise FrontendError(
          "field '\{field_name}' of struct '\{type_name}' is not mutable",
        )
      }
      match aug_op {
        None => {
          let value_typed = check_expr_mut_try(
            value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          expect_strict(
            value_typed.ty,
            resolve_decl_ty(field_decl.ty, ctx),
            "field '\{field_name}' of struct '\{type_name}'",
          )
          let receiver_typed = check_expr_mut_try(
            receiver, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
            effects, resume_ty, ctx, expected, in_try,
          )
          mk(TEFieldSet(receiver_typed, field_name, value_typed, None), ResUnit)
        }
        Some(op) =>
          match op {
            "+" | "-" | "*" | "/" | "%" | "&" | "|" | "^" => {
              let field_res = ty_to_res(resolve_decl_ty(field_decl.ty, ctx))
              if !is_integer_ty(field_res) {
                raise FrontendError(
                  "augmented field assignment '\{op}=' requires an integer field in the subset, got field '\{field_name}' of type \{ty_name(field_decl.ty)}",
                )
              }
              let value_typed = check_expr_mut_try(
                value, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, expected, in_try,
              )
              require_same_integer(field_res, value_typed.ty, op)
              let receiver_typed = check_expr_mut_try(
                receiver, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, expected, in_try,
              )
              mk(
                TEFieldSet(receiver_typed, field_name, value_typed, Some(op)),
                ResUnit,
              )
            }
            "<<" | ">>" => {
              let field_res = ty_to_res(resolve_decl_ty(field_decl.ty, ctx))
              if !is_integer_ty(field_res) {
                raise FrontendError(
                  "augmented field assignment '\{op}=' requires an integer field in the subset, got field '\{field_name}' of type \{ty_name(field_decl.ty)}",
                )
              }
              // Shift amounts are always `Int`.
              let value_typed = check_expr_mut_try(
                value,
                env,
                mut_env,
                loops,
                sigs,
                ret_ty,
                generic,
                records,
                seen,
                effects,
                resume_ty,
                ctx,
                None,
                in_try,
              )
              require_shift_amount(value_typed.ty, op)
              let receiver_typed = check_expr_mut_try(
                receiver, env, mut_env, loops, sigs, ret_ty, generic, records, seen,
                effects, resume_ty, ctx, expected, in_try,
              )
              mk(
                TEFieldSet(receiver_typed, field_name, value_typed, Some(op)),
                ResUnit,
              )
            }
            _ =>
              raise FrontendError(
                "augmented field assignment '\{op}=' is not supported in the subset",
              )
          }
      }
    }
    SEnumConstr(variant, arguments) => {
      // A generic enum's instantiation is inferred from the variant
      // arguments, exactly like a generic struct literal: unify the
      // argument types against the generic declaration's pattern
      // types, materialize the instance, then re-check against it.
      // A variant name in a generic declaration wins over a
      // materialized instance; the prefixed name (`alias__Wrap`
      // vs `Wrap`) keeps an imported generic enum distinct from a
      // local one with the same variant spelling.
      let mut generic_found : (String, SubVariant)? = None
      for enum_decl in ctx.generic_enums.values() {
        match find_variant(enum_decl, variant) {
          Some(variant_decl) =>
            generic_found = Some((enum_decl.name, variant_decl))
          None => ()
        }
      }
      match generic_found {
        Some((generic_name, generic_variant)) => {
          if arguments.length() != generic_variant.args.length() {
            raise FrontendError(
              "variant '\{variant}' expects \{generic_variant.args.length()} argument(s), got \{arguments.length()}",
            )
          }
          let bindings : Map[String, Ty] = Map([])
          let typed_args : Array[TypedExpr] = []
          let mut index = 0
          for arg in arguments {
            // Guide a nested generic constructor (`Some(Some(12))`)
            // by the corresponding type argument of the expected
            // instance: the outer `Some` expects `Option__Option__Int`,
            // so the inner `Some` expects `Option__Int`, not the
            // whole outer instance.
            let arg_expected = match (expected, generic_variant.args[index]) {
              (Some(ResEnum(instance_name)), TyVar(param_name)) =>
                match decode_instance_key(instance_name) {
                  Some((base, values)) if base == generic_name => {
                    let generic_decl = ctx.generic_enums
                      .get(generic_name)
                      .unwrap()
                    let mut slot : Int32? = None
                    let mut k = 0
                    for candidate in generic_decl.type_params {
                      if candidate == param_name {
                        slot = Some(k)
                      }
                      k = k + 1
                    }
                    match slot {
                      Some(s) if s < values.length() =>
                        // `decode_instance_key` yields declaration-level
                        // types (`TyNamedArgs` for nested generics);
                        // resolve to a concrete `TyEnum`/`TyStruct`
                        // before converting to `ResTy`.
                        Some(
                          ty_to_res(
                            resolve_named_ty_with_generic(
                              values[s],
                              ctx.structs,
                              ctx.enums,
                              ctx.generic_structs,
                              ctx.generic_enums,
                            ),
                          ),
                        ) catch {
                          FrontendError(_) => None
                        }
                      _ => None
                    }
                  }
                  _ => None
                }
              _ => None
            }
            let typed = check_expr_mut_try(
              arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
              resume_ty, ctx, arg_expected, in_try,
            )
            match typed.ty {
              ResNever =>
                raise FrontendError(
                  "argument \{index + 1} of variant '\{variant}': expected \{ty_name(generic_variant.args[index])}, but the expression never returns (it always returns)",
                )
              _ =>
                unify_ty(
                  generic_variant.args[index],
                  res_to_ty(typed.ty),
                  bindings,
                  "argument \{index + 1} of variant '\{variant}'",
                )
            }
            typed_args.push(typed)
            index = index + 1
          }
          let generic_decl = ctx.generic_enums.get(generic_name).unwrap()
          // A parameterless variant (`None`) determines no type
          // parameter from its arguments; when the enclosing context
          // already expects a concrete instance of this enum (a call
          // argument, a field value, an annotation, ...), decode the
          // expected instance name and bind the remaining parameters
          // from it. A `ResNever` argument already raised above, so
          // bindings are otherwise complete.
          match expected {
            Some(ResEnum(instance_name)) =>
              match decode_instance_key(instance_name) {
                Some((base, values)) if base == generic_name &&
                  values.length() == generic_decl.type_params.length() => {
                  let mut param_index = 0
                  for type_param in generic_decl.type_params {
                    if !bindings.contains(type_param) {
                      bindings.set(type_param, values[param_index])
                    }
                    param_index = param_index + 1
                  }
                }
                _ => ()
              }
            _ => ()
          }
          for type_param in generic_decl.type_params {
            if !bindings.contains(type_param) {
              raise FrontendError(
                "cannot infer type parameter '\{type_param}' of enum '\{generic_name}': no variant argument determines it",
              )
            }
          }
          let values : Array[Ty] = []
          for type_param in generic_decl.type_params {
            values.push(bindings.get(type_param).unwrap())
          }
          let instance_name = instance_key(generic_name, values)
          ensure_instance(generic_name, false, values, ctx)
          let instance = match ctx.enums.get(instance_name) {
            Some(decl) => decl
            None =>
              raise FrontendError(
                "internal typecheck error: missing enum instance '\{instance_name}'",
              )
          }
          let instance_variant = find_variant(instance, variant).unwrap()
          let mut index2 = 0
          for typed in typed_args {
            expect_strict(
              typed.ty,
              resolve_decl_ty(instance_variant.args[index2], ctx),
              "argument \{index2 + 1} of variant '\{variant}'",
            )
            index2 = index2 + 1
          }
          mk(
            TEEnumConstr(instance_name, variant, typed_args),
            ResEnum(instance_name),
          )
        }
        None => {
          let mut found : (String, SubVariant)? = None
          for enum_decl in ctx.enum_decls {
            if enum_decl.type_params.length() != 0 {
              continue
            }
            match find_variant(enum_decl, variant) {
              Some(variant_decl) => found = Some((enum_decl.name, variant_decl))
              None => ()
            }
          }
          let (enum_name, variant_decl) = match found {
            Some(pair) => pair
            None => raise FrontendError("unknown enum variant '\{variant}'")
          }
          if enum_name == "Failure" {
            ctx.failure_enum_used = true
          }
          if arguments.length() != variant_decl.args.length() {
            raise FrontendError(
              "variant '\{variant}' expects \{variant_decl.args.length()} argument(s), got \{arguments.length()}",
            )
          }
          let typed_args : Array[TypedExpr] = []
          let mut index = 0
          for arg in arguments {
            let typed = check_expr_mut_try(
              arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
              resume_ty, ctx, expected, in_try,
            )
            expect_strict(
              typed.ty,
              resolve_decl_ty(variant_decl.args[index], ctx),
              "argument \{index + 1} of variant '\{variant}'",
            )
            typed_args.push(typed)
            index = index + 1
          }
          mk(TEEnumConstr(enum_name, variant, typed_args), ResEnum(enum_name))
        }
      }
    }
    STraitStaticCall(trait_name, method, arguments) => {
      // Trait associated function in qualified form (`Hash::hash(v)`,
      // `Compare::compare(x, y)`): the first argument is the `Self`
      // value. Resolve it to the program's impl of `method` for the
      // first argument's type, exactly like a dot call on that value,
      // and lower through the same `TEImplCall`. Generic impls and
      // unannotated-parameter impls use the same filling as the dot
      // path; a generic impl template is rejected here (its type
      // arguments cannot be bound from a single argument position
      // without a receiver instantiation record).
      if !ctx.traits.contains(trait_name) {
        raise FrontendError(
          "static call '\{trait_name}::\{method}' requires unknown trait '\{trait_name}'",
        )
      }
      if arguments.length() == 0 {
        raise FrontendError(
          "static call '\{trait_name}::\{method}' requires a Self argument in the subset",
        )
      }
      let receiver_typed = check_expr_mut_try(
        arguments[0],
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        expected,
        in_try,
      )
      if receiver_typed.ty is ResNever {
        raise FrontendError(
          "static call '\{trait_name}::\{method}' Self argument: expression never returns",
        )
      }
      let self_base = match impl_base_name(res_to_ty(receiver_typed.ty)) {
        Some(base) => base
        None =>
          raise FrontendError(
            "static call '\{trait_name}::\{method}' is not supported for Self type \{res_name(receiver_typed.ty)} in the subset",
          )
      }
      let impl_decl = match find_impl(ctx, self_base, method) {
        Some(impl_decl) => impl_decl
        None =>
          raise FrontendError(
            "no impl of method '\{method}' for type '\{self_base}' of trait '\{trait_name}'",
          )
      }
      if impl_decl.trait_name != trait_name {
        raise FrontendError(
          "impl of '\{method}' for '\{self_base}' is for trait '\{impl_decl.trait_name}', not '\{trait_name}'",
        )
      }
      if impl_decl.type_params.length() != 0 ||
        impl_decl.impl_type_params.length() != 0 {
        raise FrontendError(
          "static call '\{trait_name}::\{method}' on a generic impl for '\{self_base}' is not supported in the subset",
        )
      }
      if arguments.length() != impl_decl.params.length() + 1 {
        raise FrontendError(
          "static call '\{trait_name}::\{method}' expects \{impl_decl.params.length() + 1} argument(s), got \{arguments.length()}",
        )
      }
      let filled_params = fill_unannotated_impl_params(
        impl_decl,
        ctx,
        if impl_decl.is_builtin || impl_decl.is_prim {
          impl_decl.self_ty
        } else {
          TyNamed(self_base)
        },
      )
      let typed_args : Array[TypedExpr] = []
      let mut index = 1
      while index < arguments.length() {
        let typed = check_expr_mut_try(
          arguments[index],
          env,
          mut_env,
          loops,
          sigs,
          ret_ty,
          generic,
          records,
          seen,
          effects,
          resume_ty,
          ctx,
          expected,
          in_try,
        )
        expect_strict(
          typed.ty,
          resolve_decl_ty(filled_params[index - 1].1, ctx),
          "argument \{index + 1} of static call '\{trait_name}::\{method}'",
        )
        typed_args.push(typed)
        index = index + 1
      }
      let call_ret = match impl_decl.ret {
        TyUnit => {
          let trait_decl = match ctx.traits.get(impl_decl.trait_name) {
            Some(decl) => decl
            None =>
              raise FrontendError(
                "internal typecheck error: unknown trait '\{impl_decl.trait_name}'",
              )
          }
          let trait_method = match
            find_trait_method(trait_decl, impl_decl.method) {
            Some(method_) => method_
            None =>
              raise FrontendError(
                "internal typecheck error: trait '\{impl_decl.trait_name}' has no method '\{impl_decl.method}'",
              )
          }
          match trait_method.ret {
            TyNamed(name) if name == "Self" =>
              if impl_decl.is_builtin || impl_decl.is_prim {
                impl_decl.self_ty
              } else {
                match impl_decl.self_ty {
                  TyTuple(_) => impl_decl.self_ty
                  _ => TyNamed(self_base)
                }
              }
            _ => trait_method.ret
          }
        }
        other => other
      }
      mk(
        TEImplCall(impl_func_name(impl_decl), receiver_typed, typed_args),
        ty_to_res(resolve_decl_ty(call_ret, ctx)),
      )
    }
    SMethodCall(receiver, method, arguments, labelled) => {
      // The receiver is typed without the enclosing `expected`:
      // the method result's type must not retype a numeric
      // literal inside the receiver expression (`(0x3ff + n)
      // .to_uint64()` must keep `n`'s `Int` type).
      let receiver_typed = check_expr_mut_try(
        receiver,
        env,
        mut_env,
        loops,
        sigs,
        ret_ty,
        generic,
        records,
        seen,
        effects,
        resume_ty,
        ctx,
        None,
        in_try,
      )
      // A builtin-typed receiver (`true.to_int()`, `xs.push(1)`)
      // dispatches to an ordinary `Type::method` declaration
      // registered in `ctx.builtin_methods`, with the receiver as
      // the first argument. This is checked before the struct/enum
      // impl path (builtin receivers never have impls in the
      // subset) and mirrors the direct-call machinery: non-generic
      // methods check arguments strictly; generic methods bind
      // their type parameters from the receiver and argument
      // types, then instantiate like a generic function call.
      // Dedicated dot forms (`length`, `push`, ...) are extracted
      // as their own `SubExpr` variants and never reach here.
      match builtin_receiver_of(receiver_typed.ty) {
        Some(recv) =>
          if ctx.builtin_methods.contains(builtin_method_key(recv, method)) {
            return check_builtin_method_call(
              recv, method, receiver_typed, arguments, labelled, env, mut_env, loops,
              sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx, expected,
              in_try,
            )
          }
        // No declared `Type::method` for this name: fall through
        // to the builtin impl path below (body impls on builtin
        // types, e.g. `Byte`'s `mul`). A declared method wins
        // over an impl of the same name, matching core where
        // `Type::method` declarations and trait impls are
        // distinct namespaces.
        None => ()
      }
      // No declared method: a core intrinsic spelling
      // (e.g. `.reinterpret_as_uint64()` whose declaration
      // lives in another file) still resolves through the
      // primitive-method table. Re-check the receiver with no
      // expected hint first: a surrounding `let x : Double =`
      // annotation must not retype an integer literal receiver
      // (the `SInt64Lit` expected arm) into the result type.
      // Only for table-covered method names: which receiver
      // types the table covers is only known after the
      // hint-free typing, and other dot calls keep the
      // hint-typed receiver exactly as before.
      let receiver_typed = if is_primitive_method_name(method) {
        check_expr_mut_try(
          receiver,
          env,
          mut_env,
          loops,
          sigs,
          ret_ty,
          generic,
          records,
          seen,
          effects,
          resume_ty,
          ctx,
          None,
          in_try,
        )
      } else {
        receiver_typed
      }
      // No declared method or body impl: a core intrinsic
      // spelling (e.g. `.reinterpret_as_uint64()` whose
      // declaration lives in another file) still resolves
      // through the primitive-method table.
      match
        try_primitive_method(
          method, receiver_typed, arguments, labelled, env, mut_env, loops, sigs,
          ret_ty, generic, records, seen, effects, resume_ty, ctx, expected, in_try,
        ) {
        Some(prim_call) => return prim_call
        None => ()
      }
      if labelled.length() != 0 {
        raise FrontendError(
          "labelled/optional arguments for impl method '\{method}' are not supported in the subset",
        )
      }
      let type_name = match receiver_typed.ty {
        ResStruct(name) => name
        ResEnum(name) => name
        ResTuple(_) =>
          // A tuple receiver dispatches through tuple impls keyed
          // by the encoded receiver type (`Tuple2_Int_String`).
          encode_ty_key(res_to_ty(receiver_typed.ty))
        _ =>
          match builtin_receiver_of(receiver_typed.ty) {
            // A builtin receiver with no declared `Type::method`
            // of this name dispatches through a body impl on the
            // builtin type (`impl Mul for Byte`), keyed by the
            // receiver's bare base name. Generic impls on
            // containers are rejected at extraction, so only
            // non-generic impls resolve here.
            Some(recv) if find_impl(ctx, recv, method) is Some(_) => recv
            _ =>
              raise FrontendError(
                "method call '.\{method}()' on a non-struct/non-enum value of type \{res_name(receiver_typed.ty)}",
              )
          }
      }
      // A field named like the callee that is itself a function value
      // (`h.f(5)` on a struct with a `(Int) -> Int` field `f`) is a
      // call through the field, not a trait method: fall back to a
      // function-value call when no impl exists and the field type
      // is a function type. An existing impl wins, as before.
      if find_impl(ctx, type_name, method) is None {
        match ctx.structs.get(type_name) {
          Some(decl) =>
            match find_struct_field(decl, method) {
              Some(field_decl) =>
                match resolve_decl_ty(field_decl.ty, ctx) {
                  TyFn(_, _) =>
                    return check_expr_mut_try(
                      SCallExpr(SField(receiver, method), arguments),
                      env,
                      mut_env,
                      loops,
                      sigs,
                      ret_ty,
                      generic,
                      records,
                      seen,
                      effects,
                      resume_ty,
                      ctx,
                      expected,
                      in_try,
                    )
                  _ => ()
                }
              None => ()
            }
          None => ()
        }
      }
      let impl_decl = match find_impl(ctx, type_name, method) {
        Some(impl_decl) => impl_decl
        None =>
          raise FrontendError(
            "no impl of method '\{method}' for type '\{type_name}'",
          )
      }
      if arguments.length() != impl_decl.params.length() {
        raise FrontendError(
          "method '\{method}' of '\{type_name}' expects \{impl_decl.params.length()} argument(s), got \{arguments.length()}",
        )
      }
      if impl_decl.type_params.length() == 0 &&
        impl_decl.impl_type_params.length() == 0 {
        // Unannotated parameters take their type from the trait
        // declaration, as in `check_impl_with_name`; the receiver
        // type names the self type a bare `Self` trait parameter
        // denotes.
        let filled_params = fill_unannotated_impl_params(
          impl_decl,
          ctx,
          if impl_decl.is_builtin || impl_decl.is_prim {
            impl_decl.self_ty
          } else {
            TyNamed(type_name)
          },
        )
        let typed_args : Array[TypedExpr] = []
        let mut index = 0
        for arg in arguments {
          let typed = check_expr_mut_try(
            arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          // Resolve before comparing: a named self type (e.g.
          // `Point`) is stored as `TyNamed` in the impl, which
          // `ty_to_res` does not accept directly.
          expect_strict(
            typed.ty,
            resolve_decl_ty(filled_params[index].1, ctx),
            "argument \{index + 1} of method '\{method}'",
          )
          typed_args.push(typed)
          index = index + 1
        }
        // The impl method's return type may be the `TyUnit`
        // placeholder when the impl header omitted `-> T`; resolve
        // against the trait declaration, as `check_impl` does.
        let call_ret = match impl_decl.ret {
          TyUnit => {
            let trait_decl = match ctx.traits.get(impl_decl.trait_name) {
              Some(decl) => decl
              None =>
                raise FrontendError(
                  "internal typecheck error: unknown trait '\{impl_decl.trait_name}'",
                )
            }
            let trait_method = match
              find_trait_method(trait_decl, impl_decl.method) {
              Some(method) => method
              None =>
                raise FrontendError(
                  "internal typecheck error: trait '\{impl_decl.trait_name}' has no method '\{impl_decl.method}'",
                )
            }
            match trait_method.ret {
              // A builtin `Self` return is the builtin `Ty` the
              // impl was extracted with, not a `TyNamed` spelling.
              // A tuple `Self` return is the tuple `Ty` itself.
              TyNamed(name) if name == "Self" =>
                if impl_decl.is_builtin {
                  impl_decl.self_ty
                } else {
                  match impl_decl.self_ty {
                    TyTuple(_) => impl_decl.self_ty
                    _ => TyNamed(type_name)
                  }
                }
              _ => trait_method.ret
            }
          }
          other => other
        }
        mk(
          TEImplCall(impl_func_name(impl_decl), receiver_typed, typed_args),
          ty_to_res(resolve_decl_ty(call_ret, ctx)),
        )
      } else {
        // Generic impl: bind the impl-level quantifier from the
        // receiver type (a `Box__Int` instance name decodes to the
        // self type's arguments), then unify argument types against
        // the method's parameter patterns for the method-level
        // quantifier, check trait constraints, and instantiate
        // (monomorphize) the impl body for the concrete type
        // arguments.
        let bindings : Map[String, Ty] = Map([])
        match impl_decl.self_ty {
          TyNamedArgs(base, self_args) =>
            match decode_instance_args(base, type_name) {
              Some(instance_args) =>
                if instance_args.length() == self_args.length() {
                  let mut i = 0
                  while i < self_args.length() {
                    unify_ty(
                      self_args[i],
                      instance_args[i],
                      bindings,
                      "receiver type '\{type_name}'",
                    )
                    i = i + 1
                  }
                }
              None => ()
            }
          // A generic builtin container self type (`impl[T] Trait
          // for Array[T]`): the receiver's concrete element type
          // binds the impl-level parameter directly through
          // `unify_ty` (`type_name` is the container base name, not
          // an instance key, so `decode_instance_args` cannot apply).
          TyArray(_)
          | TyFixedArray(_)
          | TyArrayView(_)
          | TyMutArrayView(_)
          | TyReadOnlyArray(_)
          | TyUninitializedArray(_) =>
            unify_ty(
              impl_decl.self_ty,
              res_to_ty(receiver_typed.ty),
              bindings,
              "receiver type '\{type_name}'",
            )
          TyTuple(_) =>
            // A tuple self type binds each impl-level parameter
            // from the corresponding receiver element.
            unify_ty(
              impl_decl.self_ty,
              res_to_ty(receiver_typed.ty),
              bindings,
              "receiver type '\{type_name}'",
            )
          _ => ()
        }
        let typed_args : Array[TypedExpr] = []
        let mut index = 0
        for arg in arguments {
          let typed = check_expr_mut_try(
            arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects,
            resume_ty, ctx, expected, in_try,
          )
          match typed.ty {
            ResNever =>
              raise FrontendError(
                "argument \{index + 1} of method '\{method}': expected \{ty_name(impl_decl.params[index].1)}, but the expression never returns (it always returns)",
              )
            _ => {
              let actual_ty = res_to_ty(typed.ty)
              unify_ty(
                impl_decl.params[index].1,
                actual_ty,
                bindings,
                "argument \{index + 1} of method '\{method}'",
              )
            }
          }
          typed_args.push(typed)
          index = index + 1
        }
        require_all_bound(
          {
            type_params: impl_decl.type_params + impl_decl.impl_type_params,
            constraints: impl_decl.constraints,
            params: [],
            param_names: [],
            param_kinds: [],
            ret: TyUnit,
            err_ty: None,
          },
          bindings,
          method,
        )
        check_constraints(impl_decl.constraints, bindings, method, ctx)
        check_constraints(impl_decl.impl_constraints, bindings, method, ctx)
        let method_values : Array[Ty] = []
        for type_param in impl_decl.type_params {
          method_values.push(bindings.get(type_param).unwrap())
        }
        let impl_values : Array[Ty] = []
        for type_param in impl_decl.impl_type_params {
          impl_values.push(bindings.get(type_param).unwrap())
        }
        let all_values = method_values + impl_values
        let instantiated = instantiate_impl(impl_decl, all_values)
        let base_name = impl_func_name(impl_decl)
        let key = impl_instance_name(impl_decl, impl_values, method_values)
        if !ctx.impl_seen.contains(key) {
          ctx.impl_seen.set(key, true)
          ctx.impl_records.push((base_name, all_values))
        }
        let call_ret = match instantiated.ret {
          TyUnit => {
            let trait_decl = match ctx.traits.get(impl_decl.trait_name) {
              Some(decl) => decl
              None =>
                raise FrontendError(
                  "internal typecheck error: unknown trait '\{impl_decl.trait_name}'",
                )
            }
            let trait_method = match
              find_trait_method(trait_decl, impl_decl.method) {
              Some(method) => method
              None =>
                raise FrontendError(
                  "internal typecheck error: trait '\{impl_decl.trait_name}' has no method '\{method}'",
                )
            }
            match
              subst_ty(
                trait_method.ret,
                impl_decl.type_params + impl_decl.impl_type_params,
                all_values,
              ) {
              // A builtin container self type keeps its real
              // container `Ty` (`TyArray(Int)`), not a `TyNamed`
              // spelling of the base name. A tuple `Self` return
              // is the instantiated tuple `Ty` itself.
              TyNamed(name) if name == "Self" =>
                if impl_decl.is_builtin {
                  instantiated.self_ty
                } else {
                  match instantiated.self_ty {
                    TyTuple(_) => instantiated.self_ty
                    _ => TyNamed(type_name)
                  }
                }
              other => other
            }
          }
          other => other
        }
        mk(
          TEImplCall(key, receiver_typed, typed_args),
          ty_to_res(resolve_decl_ty(call_ret, ctx)),
        )
      }
    }
  }
}

///|
fn expect_function_result(
  actual : ResTy,
  declared : Ty,
  name : String,
) -> Unit raise FrontendError {
  match actual {
    ResNever => ()
    _ => {
      require_not_iter(actual, "body of function '\{name}'")
      expect_loose(actual, declared, "body of function '\{name}'")
    }
  }
}

///|
/// Collect free variable names of `expr` into `out`, in first-use
/// order. `bound` lists names bound by enclosing `let`/`let mut`/
/// parameter/loop binders inside `expr`; names in `bound` are not free.
/// Only the forms that can bind a name are handled; everything else is
/// traversed structurally. This is used to compute closure captures
/// after the body has been typechecked.
/// Add every name bound by a constructor argument pattern (including
/// nested constructor patterns) to `bound`.
fn collect_pattern_bindings(pat : SubPattern, bound : Array[String]) -> Unit {
  match pat {
    SPBind(name) => bound.push(name)
    SPConstr(_, arg_pats) =>
      for arg_pat in arg_pats {
        collect_pattern_bindings(arg_pat, bound)
      }
    SPTuple(subpats) =>
      for subpat in subpats {
        collect_pattern_bindings(subpat, bound)
      }
    SPArray(prefix, suffix, rest_name) => {
      for subpat in prefix {
        collect_pattern_bindings(subpat, bound)
      }
      for subpat in suffix {
        collect_pattern_bindings(subpat, bound)
      }
      match rest_name {
        Some(name) => bound.push(name)
        None => ()
      }
    }
    SPOr(branches) =>
      // Every branch binds the same names; collect from the
      // first branch only, or each name would be recorded once
      // per branch.
      collect_pattern_bindings(branches[0], bound)
    _ => ()
  }
}

///|
/// Collect the variant names a pattern refers to (`SPConstr` heads,
/// recursively), for `merge_dependencies`: a mangled
/// `alias__Variant` head in a merged body signals a dependency on
/// the enum that declares it (see the `SEnumConstr` arm of
/// `collect_name_refs`).
fn collect_pattern_variant_refs(pat : SubPattern, out : Array[String]) -> Unit {
  match pat {
    SPConstr(variant, arg_pats) => {
      if !out.contains(variant) {
        out.push(variant)
      }
      for arg_pat in arg_pats {
        collect_pattern_variant_refs(arg_pat, out)
      }
    }
    SPTuple(subpats) =>
      for subpat in subpats {
        collect_pattern_variant_refs(subpat, out)
      }
    SPArray(prefix, suffix, _) => {
      for subpat in prefix {
        collect_pattern_variant_refs(subpat, out)
      }
      for subpat in suffix {
        collect_pattern_variant_refs(subpat, out)
      }
    }
    SPOr(branches) =>
      for branch in branches {
        collect_pattern_variant_refs(branch, out)
      }
    _ => ()
  }
}

///|
fn collect_free_vars(
  expr : SubExpr,
  bound : Array[String],
  out : Array[String],
) -> Unit {
  fn is_bound(name : String, bound : Array[String]) -> Bool {
    for candidate in bound {
      if candidate == name {
        return true
      }
    }
    false
  }
  fn record(name : String) -> Unit {
    if !is_bound(name, bound) && !out.contains(name) {
      out.push(name)
    }
  }
  fn with_bound(name : String, body : SubExpr) -> Unit {
    let extended = bound.copy()
    extended.push(name)
    collect_free_vars(body, extended, out)
  }
  match expr {
    SVar(name) => record(name)
    SListComp(names, iterable, guard_opt, body) => {
      collect_free_vars(iterable, bound, out)
      let extended = bound.copy()
      for name in names {
        extended.push(name)
      }
      match guard_opt {
        None => ()
        Some(GBool(guard_expr)) => collect_free_vars(guard_expr, extended, out)
        Some(GIs(scrutinee, pattern)) => {
          collect_free_vars(scrutinee, extended, out)
          let pat_bound = bound.copy()
          for name in names {
            pat_bound.push(name)
          }
          collect_pattern_bindings(pattern, pat_bound)
          collect_free_vars(body, pat_bound, out)
          return ()
        }
      }
      collect_free_vars(body, extended, out)
    }
    SCall(name, arguments) => {
      // A bare call name may be a local function value (e.g. `inner(x)`
      // inside a closure capturing `let inner = ...`). Record it as a
      // free variable; top-level function names are filtered out by the
      // caller's `env` lookup when captures are collected.
      record(name)
      for arg in arguments {
        collect_free_vars(arg, bound, out)
      }
    }
    STraitStaticCall(_, _, arguments) =>
      for arg in arguments {
        collect_free_vars(arg, bound, out)
      }
    SLabelledCall(name, positional, labelled) => {
      record(name)
      for arg in positional {
        collect_free_vars(arg, bound, out)
      }
      for triple in labelled {
        collect_free_vars(triple.1, bound, out)
      }
    }
    SCallExpr(callee, arguments) => {
      collect_free_vars(callee, bound, out)
      for arg in arguments {
        collect_free_vars(arg, bound, out)
      }
    }
    SBin(_, lhs, rhs) => {
      collect_free_vars(lhs, bound, out)
      collect_free_vars(rhs, bound, out)
    }
    SUn(_, operand) => collect_free_vars(operand, bound, out)
    SLet(name, _, rhs, body) => {
      collect_free_vars(rhs, bound, out)
      with_bound(name, body)
    }
    SLetMut(name, _, rhs, body) => {
      collect_free_vars(rhs, bound, out)
      with_bound(name, body)
    }
    SLetDiscard(rhs, body) => {
      collect_free_vars(rhs, bound, out)
      collect_free_vars(body, bound, out)
    }
    SIf(cond, then_expr, else_opt) => {
      collect_free_vars(cond, bound, out)
      collect_free_vars(then_expr, bound, out)
      match else_opt {
        Some(else_expr) => collect_free_vars(else_expr, bound, out)
        None => ()
      }
    }
    SMatch(scrutinee, cases) => {
      collect_free_vars(scrutinee, bound, out)
      for case_ in cases {
        let extended = bound.copy()
        collect_pattern_bindings(case_.pattern, extended)
        match case_.guard_ {
          Some(guard_expr) => collect_free_vars(guard_expr, extended, out)
          None => ()
        }
        collect_free_vars(case_.body, extended, out)
      }
    }
    SLetPattern(pattern, rhs, body) => {
      collect_free_vars(rhs, bound, out)
      let extended = bound.copy()
      collect_pattern_bindings(pattern, extended)
      collect_free_vars(body, extended, out)
    }
    STupleLit(elements) =>
      for element in elements {
        collect_free_vars(element, bound, out)
      }
    STupleField(receiver, _) => collect_free_vars(receiver, bound, out)
    SStructLit(_, fields) =>
      for (_, field_expr) in fields {
        collect_free_vars(field_expr, bound, out)
      }
    SAnonRecordLit(fields, _) =>
      for (_, field_expr) in fields {
        collect_free_vars(field_expr, bound, out)
      }
    SField(receiver, _) => collect_free_vars(receiver, bound, out)
    SFieldSet(receiver, _, value, _) => {
      collect_free_vars(receiver, bound, out)
      collect_free_vars(value, bound, out)
    }
    SEnumConstr(_, arguments) =>
      for arg in arguments {
        collect_free_vars(arg, bound, out)
      }
    SMethodCall(receiver, _, arguments, labelled) => {
      collect_free_vars(receiver, bound, out)
      for arg in arguments {
        collect_free_vars(arg, bound, out)
      }
      for triple in labelled {
        collect_free_vars(triple.1, bound, out)
      }
    }
    SRaise(_, _, args) =>
      for arg in args {
        collect_free_vars(arg, bound, out)
      }
    SHandle(body, _, clauses) => {
      collect_free_vars(body, bound, out)
      for clause in clauses {
        collect_free_vars(clause.body, bound, out)
      }
    }
    SUserRaise(value) => collect_free_vars(value, bound, out)
    STry(body, cases) => {
      collect_free_vars(body, bound, out)
      for case_ in cases {
        match case_.guard_ {
          Some(g) => collect_free_vars(g, bound, out)
          None => ()
        }
        collect_free_vars(case_.body, bound, out)
      }
    }
    SResume(value_opt) =>
      match value_opt {
        Some(value) => collect_free_vars(value, bound, out)
        None => ()
      }
    SReturn(value_opt) =>
      match value_opt {
        Some(value) => collect_free_vars(value, bound, out)
        None => ()
      }
    SSeq(exprs, last_expr) => {
      for front in exprs {
        collect_free_vars(front, bound, out)
      }
      collect_free_vars(last_expr, bound, out)
    }
    SWhile(cond, body, else_opt, _) => {
      collect_free_vars(cond, bound, out)
      collect_free_vars(body, bound, out)
      match else_opt {
        Some(else_expr) => collect_free_vars(else_expr, bound, out)
        None => ()
      }
    }
    SFor(binders, cond_opt, steps, body, else_opt, _, _) => {
      let extended = bound.copy()
      for (name, init) in binders {
        collect_free_vars(init, extended, out)
        extended.push(name)
      }
      match cond_opt {
        Some(cond) => collect_free_vars(cond, extended, out)
        None => ()
      }
      for (_, step) in steps {
        collect_free_vars(step, extended, out)
      }
      collect_free_vars(body, extended, out)
      match else_opt {
        Some(else_expr) => collect_free_vars(else_expr, extended, out)
        None => ()
      }
    }
    SForEach(name, lo, hi, body, else_opt, _, _, _) => {
      collect_free_vars(lo, bound, out)
      collect_free_vars(hi, bound, out)
      with_bound(name, body)
      match else_opt {
        Some(else_expr) => collect_free_vars(else_expr, bound, out)
        None => ()
      }
    }
    SForEachArray(
      names,
      iterable,
      init_pairs,
      continue_pairs,
      body,
      else_opt,
      _,
    ) => {
      collect_free_vars(iterable, bound, out)
      let extended = bound.copy()
      for (name, init) in init_pairs {
        collect_free_vars(init, extended, out)
        extended.push(name)
      }
      for name in names {
        extended.push(name)
      }
      for (_, cont) in continue_pairs {
        collect_free_vars(cont, extended, out)
      }
      collect_free_vars(body, extended, out)
      match else_opt {
        Some(else_expr) => collect_free_vars(else_expr, extended, out)
        None => ()
      }
    }
    SAssign(name, rhs, _) => {
      record(name)
      collect_free_vars(rhs, bound, out)
    }
    SLabelledBlock(_, body) => collect_free_vars(body, bound, out)
    SStringLit(_)
    | SBytesLit(_)
    | SIntLit(_)
    | SIntWideLit(_)
    | SIntOverflowLit
    | SIntUInt64Lit(_)
    | SInt64Lit(_)
    | SUIntLit(_)
    | SUInt64Lit(_)
    | SFloatLit(_)
    | SDoubleLit(_)
    | SByteLit(_)
    | SCharLit(_)
    | SBoolLit(_)
    | SUnitLit => ()
    SArrayLit(elements) =>
      for element in elements {
        collect_free_vars(element, bound, out)
      }
    SIndexGet(array, index) => {
      collect_free_vars(array, bound, out)
      collect_free_vars(index, bound, out)
    }
    SForEachArray(
      names,
      iterable,
      init_pairs,
      continue_pairs,
      body,
      else_opt,
      _,
    ) => {
      collect_free_vars(iterable, bound, out)
      let extended = bound.copy()
      for (name, init) in init_pairs {
        collect_free_vars(init, extended, out)
        extended.push(name)
      }
      for name in names {
        extended.push(name)
      }
      for (_, cont) in continue_pairs {
        collect_free_vars(cont, extended, out)
      }
      collect_free_vars(body, extended, out)
      match else_opt {
        Some(else_expr) => collect_free_vars(else_expr, extended, out)
        None => ()
      }
    }
    SIndexSet(array, index, value, _) => {
      collect_free_vars(array, bound, out)
      collect_free_vars(index, bound, out)
      collect_free_vars(value, bound, out)
    }
    SLength(target) => collect_free_vars(target, bound, out)
    SPush(target, value) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(value, bound, out)
    }
    SAppend(target, other) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(other, bound, out)
    }
    SMap(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SHashMapFilter(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SIter(target) => collect_free_vars(target, bound, out)
    SIterConstr(size_hint, next) => {
      match size_hint {
        Some(hint) => collect_free_vars(hint, bound, out)
        None => ()
      }
      collect_free_vars(next, bound, out)
    }
    SAscribe(expr, _) => collect_free_vars(expr, bound, out)
    SIterRev(target) => collect_free_vars(target, bound, out)
    SIter2(target) => collect_free_vars(target, bound, out)
    SRange(lo, hi, _, _) => {
      collect_free_vars(lo, bound, out)
      collect_free_vars(hi, bound, out)
    }
    SIterMap(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SIterFilter(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SIterTake(target, count) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(count, bound, out)
    }
    SIterDrop(target, count) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(count, bound, out)
    }
    SIterZip(target, other) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(other, bound, out)
    }
    SIterConcat(target, other) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(other, bound, out)
    }
    SIterFindFirst(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SIterAny(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SIterAll(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SIterFold(target, init, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(init, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SIterTakeWhile(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SIterDropWhile(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SIterFilterMap(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SIterFlatMap(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SIterMapWhile(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SIterCollect(target) => collect_free_vars(target, bound, out)
    SIterCount(target) => collect_free_vars(target, bound, out)
    SIterNext(target) => collect_free_vars(target, bound, out)
    SIterEach(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SToString(target) => collect_free_vars(target, bound, out)
    SToStringRadix(target, radix) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(radix, bound, out)
    }
    SByteConv(target) => collect_free_vars(target, bound, out)
    SLNot(target) => collect_free_vars(target, bound, out)
    SCharFromInt(target) => collect_free_vars(target, bound, out)
    SCharToInt(target) => collect_free_vars(target, bound, out)
    SCharToUInt(target) => collect_free_vars(target, bound, out)
    SBytesMake(len, init) => {
      collect_free_vars(len, bound, out)
      collect_free_vars(init, bound, out)
    }
    SBytesFromArray(target) => collect_free_vars(target, bound, out)
    SBytesMakei(len, fun) => {
      collect_free_vars(len, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SGetView(target, start_opt, end_opt) => {
      collect_free_vars(target, bound, out)
      match start_opt {
        Some(start) => collect_free_vars(start, bound, out)
        None => ()
      }
      match end_opt {
        Some(end) => collect_free_vars(end, bound, out)
        None => ()
      }
    }
    SClampedView(target, start_opt, end_opt) => {
      collect_free_vars(target, bound, out)
      match start_opt {
        Some(start) => collect_free_vars(start, bound, out)
        None => ()
      }
      match end_opt {
        Some(end) => collect_free_vars(end, bound, out)
        None => ()
      }
    }
    SStartOffset(target) => collect_free_vars(target, bound, out)
    SUnsafeGet(target, index) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(index, bound, out)
    }
    SUnsafeSet(target, index, value) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(index, bound, out)
      collect_free_vars(value, bound, out)
    }
    SUnsafeView(target, start, end) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(start, bound, out)
      collect_free_vars(end, bound, out)
    }
    SUnsafeMutView(target, start, end) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(start, bound, out)
      collect_free_vars(end, bound, out)
    }
    SBytesRangeEqual(target, start, other, other_start, len) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(start, bound, out)
      collect_free_vars(other, bound, out)
      collect_free_vars(other_start, bound, out)
      collect_free_vars(len, bound, out)
    }
    SBytesReadInt(target, index, _) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(index, bound, out)
    }
    SV128(_, arg_exprs) =>
      for arg_expr in arg_exprs {
        collect_free_vars(arg_expr, bound, out)
      }
    SPrim(_, arg_exprs) =>
      for arg_expr in arg_exprs {
        collect_free_vars(arg_expr, bound, out)
      }
    SBytesWriteInt(target, index, value, _) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(index, bound, out)
      collect_free_vars(value, bound, out)
    }
    SBlitFromArray(target, source, dst_offset_opt) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(source, bound, out)
      match dst_offset_opt {
        Some(dst_offset) => collect_free_vars(dst_offset, bound, out)
        None => ()
      }
    }
    SFixedArrayFill(target, start, value, len) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(start, bound, out)
      collect_free_vars(value, bound, out)
      collect_free_vars(len, bound, out)
    }
    SIsSorted(target_expr) => collect_free_vars(target_expr, bound, out)
    SFixedArrayCopy(dst, dst_offset, src, src_offset, len) => {
      collect_free_vars(dst, bound, out)
      collect_free_vars(dst_offset, bound, out)
      collect_free_vars(src, bound, out)
      collect_free_vars(src_offset, bound, out)
      collect_free_vars(len, bound, out)
    }
    SUninitMakeWithBlit(src, allocate_len, src_offset, dst_offset, blit_len) => {
      collect_free_vars(src, bound, out)
      collect_free_vars(allocate_len, bound, out)
      collect_free_vars(src_offset, bound, out)
      collect_free_vars(dst_offset, bound, out)
      collect_free_vars(blit_len, bound, out)
    }
    SUninitMakeAndBlit(src, allocate_len, len, src_offset, dst_offset) => {
      collect_free_vars(src, bound, out)
      collect_free_vars(allocate_len, bound, out)
      collect_free_vars(len, bound, out)
      collect_free_vars(src_offset, bound, out)
      collect_free_vars(dst_offset, bound, out)
    }
    SUninitMakeWithInitBlit(
      src,
      allocate_len,
      init,
      src_offset,
      dst_offset,
      blit_len,
    ) => {
      collect_free_vars(src, bound, out)
      collect_free_vars(allocate_len, bound, out)
      collect_free_vars(init, bound, out)
      collect_free_vars(src_offset, bound, out)
      collect_free_vars(dst_offset, bound, out)
      collect_free_vars(blit_len, bound, out)
    }
    STOOwned(target) => collect_free_vars(target, bound, out)
    SBytesSubbytes(target, start, end_opt) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(start, bound, out)
      match end_opt {
        Some(end) => collect_free_vars(end, bound, out)
        None => ()
      }
    }
    SFixedArrayMake(len, init) => {
      collect_free_vars(len, bound, out)
      collect_free_vars(init, bound, out)
    }
    SUninitMake(len) => collect_free_vars(len, bound, out)
    SFixedArrayMakei(len, fun) => {
      collect_free_vars(len, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SArrayMakei(len, fun) => {
      collect_free_vars(len, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SFixedArrayFromArray(target) => collect_free_vars(target, bound, out)
    SArrayFromFixedArray(target) => collect_free_vars(target, bound, out)
    SIsEmpty(target) => collect_free_vars(target, bound, out)
    SStringToBytes(target) => collect_free_vars(target, bound, out)
    SHashMapNew(seed) => collect_free_vars(seed, bound, out)
    SHashSetNew(seed) => collect_free_vars(seed, bound, out)
    SHashMapSet(name, key, value) => {
      record(name)
      collect_free_vars(key, bound, out)
      collect_free_vars(value, bound, out)
    }
    SHashMapGet(target, key) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(key, bound, out)
    }
    SContainerRemove(name, arg) => {
      record(name)
      collect_free_vars(arg, bound, out)
    }
    SHashMapContains(target, key) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(key, bound, out)
    }
    SHashSetInsert(name, value) => {
      record(name)
      collect_free_vars(value, bound, out)
    }
    SHashSetContains(target, value) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(value, bound, out)
    }
    SHashSetAlgebra(_, target, other) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(other, bound, out)
    }
    SHashSetPredicate(_, target, other) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(other, bound, out)
    }
    SHashMapMerge(target, other) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(other, bound, out)
    }
    SContainerRetain(name, fun) => {
      record(name)
      collect_free_vars(fun, bound, out)
    }
    SClear(name) => record(name)
    SHashMapGetOrDefault(target, key, default) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(key, bound, out)
      collect_free_vars(default, bound, out)
    }
    SHashMapUpdate(name, key, fun) => {
      record(name)
      collect_free_vars(key, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SHashMapRemoveAndGet(name, key) => {
      record(name)
      collect_free_vars(key, bound, out)
    }
    SHashMapGetOrInit(name, key, fun) => {
      record(name)
      collect_free_vars(key, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SHashMapUpdateOrDefault(name, key, default, fun) => {
      record(name)
      collect_free_vars(key, bound, out)
      collect_free_vars(default, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SHashMapEach(name, fun) => {
      record(name)
      collect_free_vars(fun, bound, out)
    }
    SHashMapFilter(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SHashMapToArray(target) => collect_free_vars(target, bound, out)
    SHashMapFromIter(target) => collect_free_vars(target, bound, out)
    SContainerIter(name) => record(name)
    SHashMapKeys(target) => collect_free_vars(target, bound, out)
    SHashMapValues(target) => collect_free_vars(target, bound, out)
    SPrint(target, _) => collect_free_vars(target, bound, out)
    SAssertEq(lhs, rhs) => {
      collect_free_vars(lhs, bound, out)
      collect_free_vars(rhs, bound, out)
    }
    SAssertTrue(target) => collect_free_vars(target, bound, out)
    SAssertFalse(target) => collect_free_vars(target, bound, out)
    SParseInt(target) => collect_free_vars(target, bound, out)
    SParseInt64(target) => collect_free_vars(target, bound, out)
    SParseUInt(target) => collect_free_vars(target, bound, out)
    SParseUInt64(target) => collect_free_vars(target, bound, out)
    SParseDouble(target) => collect_free_vars(target, bound, out)
    SGetenv(target) => collect_free_vars(target, bound, out)
    SSetenv(key, value) => {
      collect_free_vars(key, bound, out)
      collect_free_vars(value, bound, out)
    }
    SUnsetenv(target) => collect_free_vars(target, bound, out)
    SFileRead(target) => collect_free_vars(target, bound, out)
    SFileWrite(path, data) => {
      collect_free_vars(path, bound, out)
      collect_free_vars(data, bound, out)
    }
    SFileExists(target) => collect_free_vars(target, bound, out)
    SGet(target, index) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(index, bound, out)
    }
    SSet(target, index, value) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(index, bound, out)
      collect_free_vars(value, bound, out)
    }
    SContains(target, value) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(value, bound, out)
    }
    SSlice(target, start, end_opt) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(start, bound, out)
      match end_opt {
        Some(end) => collect_free_vars(end, bound, out)
        None => ()
      }
    }
    SRev(target) => collect_free_vars(target, bound, out)
    SRevInPlace(name) => record(name)
    SSort(name) => record(name)
    SRevInPlaceView(receiver) => collect_free_vars(receiver, bound, out)
    SSortView(receiver) => collect_free_vars(receiver, bound, out)
    SSortBy(name, cmp) => {
      record(name)
      collect_free_vars(cmp, bound, out)
    }
    SSortByView(receiver, cmp) => {
      collect_free_vars(receiver, bound, out)
      collect_free_vars(cmp, bound, out)
    }
    SSortByKey(name, map) => {
      record(name)
      collect_free_vars(map, bound, out)
    }
    SSortByKeyView(receiver, map) => {
      collect_free_vars(receiver, bound, out)
      collect_free_vars(map, bound, out)
    }
    SCopy(target) => collect_free_vars(target, bound, out)
    SContainsAll(target, other) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(other, bound, out)
    }
    SConcat(target, other) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(other, bound, out)
    }
    SArrayView(target, start_opt, end_opt) => {
      collect_free_vars(target, bound, out)
      match start_opt {
        Some(start) => collect_free_vars(start, bound, out)
        None => ()
      }
      match end_opt {
        Some(end) => collect_free_vars(end, bound, out)
        None => ()
      }
    }
    SMutArrayView(target, start_opt, end_opt) => {
      collect_free_vars(target, bound, out)
      match start_opt {
        Some(start) => collect_free_vars(start, bound, out)
        None => ()
      }
      match end_opt {
        Some(end) => collect_free_vars(end, bound, out)
        None => ()
      }
    }
    SExactView(target, start_opt, end_opt) => {
      collect_free_vars(target, bound, out)
      match start_opt {
        Some(start) => collect_free_vars(start, bound, out)
        None => ()
      }
      match end_opt {
        Some(end) => collect_free_vars(end, bound, out)
        None => ()
      }
    }
    SSubstring(target, start, end_opt) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(start, bound, out)
      match end_opt {
        Some(end) => collect_free_vars(end, bound, out)
        None => ()
      }
    }
    SStringFind(target, sub) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(sub, bound, out)
    }
    SStringSplit(target, sep) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(sep, bound, out)
    }
    SStringTrim(target, chars_opt) => {
      collect_free_vars(target, bound, out)
      match chars_opt {
        Some(chars) => collect_free_vars(chars, bound, out)
        None => ()
      }
    }
    SStringCase(target, _) => collect_free_vars(target, bound, out)
    SStringCodeUnits(target) => collect_free_vars(target, bound, out)
    SStringViewIter(target) => collect_free_vars(target, bound, out)
    SStringRangeEqual(s, start, other, other_start, len) => {
      collect_free_vars(s, bound, out)
      collect_free_vars(start, bound, out)
      collect_free_vars(other, bound, out)
      collect_free_vars(other_start, bound, out)
      collect_free_vars(len, bound, out)
    }
    SClosure(params, _, body) => {
      let extended = bound.copy()
      for pair in params {
        let (param_name, _) = pair
        extended.push(param_name)
      }
      collect_free_vars(body, extended, out)
    }
    SBreak(value_opt, _) =>
      match value_opt {
        Some(value) => collect_free_vars(value, bound, out)
        None => ()
      }
    SContinue(values, _) =>
      for value in values {
        collect_free_vars(value, bound, out)
      }
    SRaise(_, _, args) =>
      for arg in args {
        collect_free_vars(arg, bound, out)
      }
    SHandle(body, _, clauses) => {
      collect_free_vars(body, bound, out)
      for clause in clauses {
        collect_free_vars(clause.body, bound, out)
      }
    }
    SUserRaise(value) => collect_free_vars(value, bound, out)
    STry(body, cases) => {
      collect_free_vars(body, bound, out)
      for case_ in cases {
        match case_.guard_ {
          Some(g) => collect_free_vars(g, bound, out)
          None => ()
        }
        collect_free_vars(case_.body, bound, out)
      }
    }
    SResume(value_opt) =>
      match value_opt {
        Some(value) => collect_free_vars(value, bound, out)
        None => ()
      }
  }
}

///|
/// Rewrite a generic `SubFunc` with a concrete instantiation. The body
/// is shared verbatim; only the signature is substituted. `TyVar`s may
/// still appear inside the body only through nested generic calls,
/// which are instantiated at their call sites.
fn instantiate_func(func : SubFunc, values : Array[Ty]) -> SubFunc {
  let params : Array[(String, Ty)] = []
  for pair in func.params {
    let (name, param_ty) = pair
    params.push((name, subst_ty(param_ty, func.type_params, values)))
  }
  // Defaults are carried verbatim: a default expression is
  // checked against the (already substituted) parameter type at
  // each call site, and core builtin defaults are literals.
  let param_kinds = func.param_kinds
  {
    name: func.name,
    type_params: [],
    constraints: [],
    params,
    param_kinds,
    ret: subst_ty(func.ret, func.type_params, values),
    err_ty: match func.err_ty {
      Some(ty) => Some(subst_ty(ty, func.type_params, values))
      None => None
    },
    body: func.body,
    is_pub: func.is_pub,
    intrinsic: func.intrinsic,
    receiver: func.receiver,
  }
}

///|
/// Record one instantiation request during typechecking. The key is
/// derived from the concrete values, so repeated calls with the same
/// types collapse to one instance.
fn record_instantiation(
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  name : String,
  values : Array[Ty],
) -> Unit {
  let key = instance_key(name, values)
  if !seen.contains(key) {
    seen.set(key, true)
    records.push((name, key, values))
  }
}

///|
fn instance_key(name : String, values : Array[Ty]) -> String {
  let mut result = name + "__"
  let mut first = true
  for value in values {
    if !first {
      result = result + "_"
    }
    first = false
    result = result + encode_ty_key(value)
  }
  result
}

///|
/// Encode a concrete `Ty` as a single segment of an instance key.
/// `encode_ty_key` is injective over the concrete types that can
/// appear as a type argument and uses only identifier characters
/// (`[A-Za-z0-9_]`) so instance keys stay valid LLVM/MoonMIR symbol
/// names: `Int`/`Bool`/`String`/`Unit` are bare names, `Array[T]`
/// is `Array__<elem>` (`__` keeps `Array[Int]` distinct from a
/// hypothetical `Array_` prefix), and named types use their own
/// instance key (or bare name for a non-generic declaration).
/// `TyVar` is never encoded: instance keys are only built from
/// concrete values.
fn encode_ty_key(ty : Ty) -> String {
  match ty {
    TyInt => "Int"
    TyInt64 => "Int64"
    TyUInt => "UInt"
    TyUInt64 => "UInt64"
    TyInt16 => "Int16"
    TyUInt16 => "UInt16"
    TyByte => "Byte"
    TyChar => "Char"
    TyFloat => "Float"
    TyDouble => "Double"
    TyBool => "Bool"
    TyUnit => "Unit"
    TyString => "String"
    TyBytes => "Bytes"
    TyBytesView => "BytesView"
    TyStringView => "StringView"
    TyV128 => "V128"
    TyError => "Error"
    TySourceLoc => "SourceLoc"
    TyAny => "Any"
    TyObject(name) => "Object__" + name
    TyReadOnlyArray(elem) => "ReadOnlyArray__" + encode_ty_key(elem)
    TyUninitializedArray(elem) => "UninitializedArray__" + encode_ty_key(elem)
    TyArray(elem) => "Array__" + encode_ty_key(elem)
    TyFixedArray(elem) => "FixedArray__" + encode_ty_key(elem)
    TyArrayView(elem) => "ArrayView__" + encode_ty_key(elem)
    TyMutArrayView(elem) => "MutArrayView__" + encode_ty_key(elem)
    TyMap(key, value) =>
      "HashMap__" + encode_ty_key(key) + "_" + encode_ty_key(value)
    TySet(elem) => "HashSet__" + encode_ty_key(elem)
    TyStruct(name) | TyEnum(name) => name
    TyNamed(name) => name
    TyNamedArgs(name, args) => {
      let mut result = name + "__"
      let mut first = true
      for arg in args {
        if !first {
          result = result + "_"
        }
        first = false
        result = result + encode_ty_key(arg)
      }
      result
    }
    TyFn(params, ret) =>
      // Zero parameters encode as `Fn_<ret>` (a single `_`
      // separator); one or more encode as `Fn_<p1>_...<pn>__<ret>`
      // with a `__` separator before the return type, so the two
      // forms never collide.
      if params.length() == 0 {
        "Fn_" + encode_ty_key(ret)
      } else {
        let mut result = "Fn_"
        let mut first = true
        for param in params {
          if !first {
            result = result + "_"
          }
          first = false
          result = result + encode_ty_key(param)
        }
        result + "__" + encode_ty_key(ret)
      }
    TyTuple(elems) => {
      // `Tuple<n>_<elem>_<elem>` with the arity prefix so the
      // encoding stays injective under nesting
      // (`Tuple2_Tuple2_Int_Int_Int` for `((Int, Int), Int)`):
      // parsing knows exactly how many elements to consume.
      let mut result = "Tuple" + elems.length().to_string() + "_"
      let mut first = true
      for elem in elems {
        if !first {
          result = result + "_"
        }
        first = false
        result = result + encode_ty_key(elem)
      }
      result
    }
    TyVar(name) => name
    TyIter(elem) => "Iter__" + encode_ty_key(elem)
  }
}

///|

///|
/// Decode an instance key produced by `instance_key` into the base
/// type name and its type arguments. Returns `None` for names that
/// are not instance keys (no `__` separator) or whose arguments do
/// not parse back. The encoding is unambiguous because
/// `encode_ty_key` only uses `__` as the separator between segments
/// and brackets delimit nested encodings.

///|
/// Whether `s` starts with `prefix` at offset `pos`.
fn has_prefix_at(s : String, pos : Int32, prefix : String) -> Bool {
  if pos + prefix.length() > s.length() {
    return false
  }
  let mut k = 0
  while k < prefix.length() {
    if code_at(s, pos + k) != code_at(prefix, k) {
      return false
    }
    k = k + 1
  }
  true
}

///|
fn decode_instance_key(key : String) -> (String, Array[Ty])? {
  let sep = find_substring(key, "__")
  match sep {
    None => None
    Some(i) => {
      let base = substring(key, 0, i)
      let rest = substring(key, i + 2, key.length())
      if rest.length() == 0 {
        None
      } else {
        let args : Array[Ty] = []
        let mut pos = 0
        while pos < rest.length() {
          match parse_ty_key(rest, pos) {
            Some((parsed, next)) => {
              args.push(parsed)
              pos = next
              if pos < rest.length() && code_at(rest, pos) == 95 {
                pos = pos + 1
              }
            }
            None => return None
          }
        }
        Some((base, args))
      }
    }
  }
}

///|
/// First index of `needle` in `s`, or `None`.
fn find_substring(s : String, needle : String) -> Int32? {
  if needle.length() == 0 || s.length() < needle.length() {
    return None
  }
  let mut i = 0
  while i + needle.length() <= s.length() {
    let mut matched = true
    let mut k = 0
    while k < needle.length() {
      if code_at(s, i + k) != code_at(needle, k) {
        matched = false
      }
      k = k + 1
    }
    if matched {
      return Some(i)
    }
    i = i + 1
  }
  None
}

///|
/// Code point at index `i` of `s` (0 when out of range).
fn code_at(s : String, i : Int32) -> Int32 {
  match s.get(i) {
    Some(c) => c.to_int()
    None => 0
  }
}

///|
/// The characters of `s` in `[start, end)`.
fn substring(s : String, start : Int32, end : Int32) -> String {
  let mut out = ""
  let mut i = start
  while i < end && i < s.length() {
    out = out + Char::from_int(code_at(s, i)).to_string()
    i = i + 1
  }
  out
}

///|
/// Parse one `encode_ty_key` segment starting at `pos`, returning
/// the decoded type and the index just past it.
fn parse_ty_key(s : String, pos : Int32) -> (Ty, Int32)? {
  if has_prefix_at(s, pos, "Tuple") &&
    pos + 5 < s.length() &&
    code_at(s, pos + 5) >= 48 &&
    code_at(s, pos + 5) <= 57 {
    // `Tuple<n>_<elem>_...` (n >= 2); the arity prefix tells
    // how many elements to consume, so nested tuples parse back
    // unambiguously.
    let mut digits_end = pos + 5
    while digits_end < s.length() &&
          code_at(s, digits_end) >= 48 &&
          code_at(s, digits_end) <= 57 {
      digits_end = digits_end + 1
    }
    if digits_end == pos + 5 ||
      digits_end >= s.length() ||
      code_at(s, digits_end) != 95 {
      return None
    }
    let arity_str = substring(s, pos + 5, digits_end)
    let mut arity = 0
    for ch in arity_str.to_array() {
      arity = arity * 10 + (ch.to_int() - 48)
    }
    if arity < 2 {
      return None
    }
    let elems : Array[Ty] = []
    let mut next = digits_end + 1
    let mut i = 0
    while i < arity {
      match parse_ty_key(s, next) {
        Some((parsed, after)) => {
          elems.push(parsed)
          next = after
          i = i + 1
          if i < arity {
            if next < s.length() && code_at(s, next) == 95 {
              next = next + 1
            } else {
              return None
            }
          }
        }
        None => return None
      }
    }
    Some((TyTuple(elems), next))
  } else if has_prefix_at(s, pos, "MutArrayView__") {
    match parse_ty_key(s, pos + 15) {
      Some((elem, next)) => Some((TyMutArrayView(elem), next))
      None => None
    }
  } else if has_prefix_at(s, pos, "ArrayView__") {
    match parse_ty_key(s, pos + 11) {
      Some((elem, next)) => Some((TyArrayView(elem), next))
      None => None
    }
  } else if has_prefix_at(s, pos, "ReadOnlyArray__") {
    match parse_ty_key(s, pos + 16) {
      Some((elem, next)) => Some((TyReadOnlyArray(elem), next))
      None => None
    }
  } else if has_prefix_at(s, pos, "UninitializedArray__") {
    match parse_ty_key(s, pos + 22) {
      Some((elem, next)) => Some((TyUninitializedArray(elem), next))
      None => None
    }
  } else if has_prefix_at(s, pos, "Array__") {
    match parse_ty_key(s, pos + 7) {
      Some((elem, next)) => Some((TyArray(elem), next))
      None => None
    }
  } else if has_prefix_at(s, pos, "Fn_") {
    // `Fn_<p1>_...<pn>__<ret>` for `n >= 1` parameters, `Fn_<ret>`
    // for zero. Try the parameter form first (it requires a `__`
    // separator before the return type); fall back to the
    // zero-parameter form when no such separator exists.
    match parse_fn_params(s, pos + 3) {
      Some(pair) => Some(pair)
      None =>
        match parse_ty_key(s, pos + 3) {
          Some((ret, after)) => Some((TyFn([], ret), after))
          None => None
        }
    }
  } else {
    // A named type: either a bare name, or a nested instance key
    // (`Box__Int` as an argument of `Outer__Box__Int`). Try
    // progressively longer candidate words — each extension crosses
    // one `__` separator and one more word — until one decodes back
    // to itself under `instance_key`; otherwise the first word is a
    // bare name.
    let mut end = pos
    while true {
      match parse_bare_word(s, end) {
        Some((_, word_end)) => {
          let word = substring(s, pos, word_end)
          match decode_instance_key(word) {
            Some((base, values)) if instance_key(base, values) == word =>
              return Some((TyNamedArgs(base, values), word_end))
            _ => ()
          }
          if word_end + 1 < s.length() &&
            code_at(s, word_end) == 95 &&
            code_at(s, word_end + 1) == 95 {
            end = word_end + 2
          } else {
            end = word_end
            break
          }
        }
        None => return None
      }
    }
    let word = substring(s, pos, end)
    match word {
      "Int" => Some((TyInt, end))
      "Int64" => Some((TyInt64, end))
      "UInt" => Some((TyUInt, end))
      "UInt64" => Some((TyUInt64, end))
      "Int16" => Some((TyInt16, end))
      "UInt16" => Some((TyUInt16, end))
      "Byte" => Some((TyByte, end))
      "Float" => Some((TyFloat, end))
      "Double" => Some((TyDouble, end))
      "Bool" => Some((TyBool, end))
      "String" => Some((TyString, end))
      "Bytes" => Some((TyBytes, end))
      "BytesView" => Some((TyBytesView, end))
      "StringView" => Some((TyStringView, end))
      "V128" => Some((TyV128, end))
      "Unit" => Some((TyUnit, end))
      "Error" => Some((TyError, end))
      "SourceLoc" => Some((TySourceLoc, end))
      _ => Some((TyNamed(word), end))
    }
  }
}

///|
/// Parse `p1_..._pn__ret` (the part after `Fn_`) as a `TyFn` with
/// at least one parameter. `None` when the `__` separator before
/// the return type is missing, which distinguishes the
/// zero-parameter form `Fn_<ret>`.
fn parse_fn_params(s : String, pos : Int32) -> (Ty, Int32)? {
  let params : Array[Ty] = []
  let mut next = pos
  while true {
    match parse_ty_key(s, next) {
      Some((parsed, after)) => {
        params.push(parsed)
        next = after
        if next + 1 < s.length() &&
          code_at(s, next) == 95 &&
          code_at(s, next + 1) == 95 {
          next = next + 2
          break
        } else if next < s.length() && code_at(s, next) == 95 {
          next = next + 1
        } else {
          return None
        }
      }
      None => return None
    }
  }
  match parse_ty_key(s, next) {
    Some((ret, after)) => Some((TyFn(params, ret), after))
    None => None
  }
}

///|
/// Read the maximal run of non-`_` characters starting at `pos`,
/// returning the word and the index just past it. `None` when the
/// run is empty.
fn parse_bare_word(s : String, pos : Int32) -> (String, Int32)? {
  let mut end = pos
  while end < s.length() && code_at(s, end) != 95 {
    end = end + 1
  }
  if end == pos {
    None
  } else {
    Some((substring(s, pos, end), end))
  }
}

///|
fn check_one_func(
  func : SubFunc,
  sigs : Map[String, FuncSig],
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  ctx : CheckCtx,
) -> TypedFunc raise FrontendError {
  let env : Map[String, Ty] = Map([])
  let mut param_index = 0
  for pair in func.params {
    let (param_name, param_ty) = pair
    // A `QuestionOptional` parameter is body-visible as
    // `Option[T]`; `params` keeps the declared inner `T`.
    let resolved_ty = match func.param_kinds.get(param_index) {
      Some(QuestionOptional) => {
        // Materialize `Option[T]` (e.g. `Option__Int`) before the
        // body is checked: the `match` on the parameter resolves
        // constructor patterns against `ctx.enums`. `resolve_decl_ty`
        // on `TyNamedArgs("Option", ..)` does this via
        // `ensure_instance`; a bare `instance_key` does not.
        let inner = resolve_decl_ty(param_ty, ctx)
        let option_ty = resolve_decl_ty(TyNamedArgs("Option", [inner]), ctx)
        match option_ty {
          TyEnum(_) => option_ty
          _ =>
            raise FrontendError(
              "internal typecheck error: '?' parameter did not resolve to Option",
            )
        }
      }
      _ => resolve_decl_ty(param_ty, ctx)
    }
    env.set(param_name, resolved_ty)
    param_index = param_index + 1
  }
  let ret = resolve_decl_ty(func.ret, ctx)
  // A bound Iter is a local cursor only: it may not cross a
  // function boundary, so a `TyIter` anywhere in a parameter or
  // return type (including nested, e.g. `Array[Iter[Int]]`) is
  // rejected here (the `TyIter` form is accepted in annotations,
  // but only `let` bindings materialize it). Synthesized
  // `#intrinsic` declarations are the exception: their bodies
  // produce a chain-root Iter directly (e.g.
  // `#intrinsic("%stringview.code_unit_iter")` -> `Iter[UInt16]`),
  // and callers consume it as a chain root in place.
  if ty_contains_iter(ret) && func.intrinsic is None {
    raise FrontendError(
      "function '\{func.name}' has an Iter return type; Iter values are local cursors and cannot be returned in the subset",
    )
  }
  for (param_name, param_ty) in func.params {
    if ty_contains_iter(resolve_decl_ty(param_ty, ctx)) {
      raise FrontendError(
        "function '\{func.name}' has an Iter parameter '\{param_name}'; Iter values are local cursors and cannot be passed in the subset",
      )
    }
  }
  // Synthesized `#intrinsic` bodies write through their receiver
  // parameter (`%mutarrayview.set` -> `self[i] = v`); the receiver
  // is a parameter, not a `let mut` binding, but the `SIndexSet`
  // check below requires a `mut_env` entry for `MutArrayView`
  // receivers. Seed the receiver parameter only for intrinsic
  // functions — user functions keep the empty `mut_env` entry
  // point, so `v[i] = x` on a parameter stays rejected there.
  let mut_env : Map[String, Ty] = Map([])
  match func.intrinsic {
    Some(_) =>
      match func.params {
        [(first_name, _), ..] =>
          mut_env.set(first_name, env.get(first_name).unwrap())
        [] => ()
      }
    None => ()
  }
  // The return type is threaded as `expected` so a bare plain
  // integer literal in an `Int16`/`UInt16` return position truncates
  // (mirroring `Int16::from_int`); other expression forms ignore it.
  // A function declared with an error type (`-> T raise`) may `raise`
  // or call fallible functions anywhere in its own body: those
  // propagate through the global raise channel to the nearest
  // enclosing `try` at a call site (see lower.mbt), so the body is
  // checked with `in_try = true`.
  // A `declare fn` stub has no body to check: the signature has
  // already been registered (and the return type validated above),
  // and the body comes from a cfg-gated implementation elsewhere
  // in the package (or from a default return when no implementation
  // is extracted). The stub's `TypedFunc.body` stays `None`.
  let body : TypedExpr? = match func.body {
    Some(body_expr) => {
      let body_typed = check_expr_mut_try(
        body_expr,
        env,
        mut_env,
        [],
        sigs,
        ret,
        generic,
        records,
        seen,
        effects,
        None,
        ctx,
        Some(ty_to_res(ret)),
        func.err_ty is Some(_),
      )
      if func.intrinsic is Some(_) && is_res_iter_root(body_typed.ty) {
        // A synthesized `#intrinsic` body may produce a chain-root
        // Iter directly (e.g. `%stringview.code_unit_iter`); the
        // caller consumes it in place as a chain root, so the
        // single-pass binding guard does not apply to the body.
        if !res_eq(body_typed.ty, ty_to_res(ret)) {
          raise FrontendError(
            "body of function '\{func.name}': expected \{ty_name(ret)}, found \{res_name(body_typed.ty)}",
          )
        }
      } else {
        expect_function_result(body_typed.ty, ret, func.name)
      }
      Some(body_typed)
    }
    None => None
  }
  let resolved_params : Array[(String, Ty)] = []
  let mut rp_index = 0
  for pair in func.params {
    let (param_name, param_ty) = pair
    let resolved_ty = match func.param_kinds.get(rp_index) {
      Some(QuestionOptional) =>
        resolve_decl_ty(
          TyNamedArgs("Option", [resolve_decl_ty(param_ty, ctx)]),
          ctx,
        )
      _ => resolve_decl_ty(param_ty, ctx)
    }
    resolved_params.push((param_name, resolved_ty))
    rp_index = rp_index + 1
  }
  {
    name: func.name,
    params: resolved_params,
    ret,
    err_ty: func.err_ty,
    body,
    intrinsic: func.intrinsic,
  }
}

///|
/// Check one top-level `test` block body as a zero-parameter
/// `Unit` function named `mbtest_<index>` (see
/// `check_program`). The body is checked in an empty environment
/// with `in_try = false`: a test may call ordinary (non-raising)
/// functions and use `assert_eq` / `assert_true` / `assert_false`,
/// but may not `raise` or call a fallible function unguarded —
/// core's `moon test` reports a raised `Failure` as a test
/// failure, while the subset's `mb_abort` trap reports it as a
/// crash, so unguarded raises are rejected here rather than
/// trapped at run time.
fn check_test_body(
  test_decl : SubTest,
  index : Int32,
  sigs : Map[String, FuncSig],
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  ctx : CheckCtx,
) -> TypedFunc raise FrontendError {
  let name = "mbtest_" + index.to_string()
  let body = check_expr_mut_try(
    test_decl.body,
    Map([]),
    Map([]),
    [],
    sigs,
    TyUnit,
    generic,
    records,
    seen,
    effects,
    None,
    ctx,
    Some(ResUnit),
    false,
  )
  expect_function_result(body.ty, TyUnit, name)
  {
    name,
    params: [],
    ret: TyUnit,
    err_ty: None,
    body: Some(body),
    intrinsic: None,
  }
}

///|
/// Check one `impl` declaration: synthesize a `SubFunc` named
/// `impl_<Trait>_<Type>_<method>` whose first parameter is
/// `self : <self type>` and typecheck it like an ordinary function.
/// Base name of an impl's self type (`Box` for `Box[T]` and `Box`,
/// `TyNamed`/`TyNamedArgs` by extraction).
fn impl_self_base(impl_decl : SubImpl) -> String raise FrontendError {
  match impl_decl.self_ty {
    TyNamed(name) => name
    TyNamedArgs(name, _) => name
    TyStruct(name) | TyEnum(name) => name
    TyArray(_) => "Array"
    TyFixedArray(_) => "FixedArray"
    TyArrayView(_) => "ArrayView"
    TyMutArrayView(_) => "MutArrayView"
    TyReadOnlyArray(_) => "ReadOnlyArray"
    TyUninitializedArray(_) => "UninitializedArray"
    TyTuple(_) =>
      // A tuple self type has no base name; key the impl by the
      // encoded self type (`Tuple2_T0_T1` for a template,
      // `Tuple2_Int_String` once instantiated), which is
      // injective and round-trips through `parse_ty_key`.
      encode_ty_key(impl_decl.self_ty)
    other =>
      if impl_decl.is_prim || impl_decl.is_builtin {
        // Primitive / builtin self types key by their bare name
        // (`Int32`, `UInt16`, `Byte`, `String`, ...), matching
        // how trait method calls on builtins resolve
        // (`find_impl` / `builtin_methods`).
        prim_ty_name(other)
      } else {
        raise FrontendError(
          "internal typecheck error: impl self type is not a named type: \{ty_name(other)}",
        )
      }
  }
}

///|
/// Bare display name of a primitive / builtin `Ty` (`TyInt` ->
/// `Int32`, `TyUInt16` -> `UInt16`, `TyString` -> `String`, ...).
/// Raises for non-primitive types; callers gate on `is_prim` /
/// `is_builtin`.
fn prim_ty_name(ty : Ty) -> String raise FrontendError {
  match ty {
    TyBool => "Bool"
    TyByte => "Byte"
    TyChar => "Char"
    TyUnit => "Unit"
    TyInt => "Int32"
    TyInt64 => "Int64"
    TyUInt => "UInt32"
    TyUInt64 => "UInt64"
    TyInt16 => "Int16"
    TyUInt16 => "UInt16"
    TyFloat => "Float"
    TyDouble => "Double"
    TyString => "String"
    TyStringView => "StringView"
    TyBytes => "Bytes"
    TyBytesView => "BytesView"
    // Opaque builtin self types (`impl Show for Error` /
    // `impl Show for SourceLoc`) key by their bare name, like
    // the scalar builtins, so `find_impl` resolves trait
    // method calls on them.
    TyError => "Error"
    TySourceLoc => "SourceLoc"
    TyV128 => "V128"
    other =>
      raise FrontendError(
        "internal typecheck error: impl self type is not a primitive type: \{ty_name(other)}",
      )
  }
}

///|
/// Like `impl_self_base`, but a concrete instance spelling
/// (`TyNamed("Box__Int")` from `impl Greeter for Box[Int]`) resolves
/// to the generic declaration's base name (`Box`); `None` when the
/// name is a plain declaration or not an instance of a known generic
/// struct/enum.
fn impl_self_decl_base(
  impl_decl : SubImpl,
  generic_structs : Map[String, SubStruct],
  generic_enums : Map[String, SubEnum],
) -> String? {
  match impl_decl.self_ty {
    TyNamed(name) => {
      for (base, _) in generic_structs.iter() {
        if decode_instance_args(base, name) is Some(_) {
          return Some(base)
        }
      }
      for (base, _) in generic_enums.iter() {
        if decode_instance_args(base, name) is Some(_) {
          return Some(base)
        }
      }
      None
    }
    TyNamedArgs(name, _) => Some(name)
    _ => None
  }
}

///|
/// Concrete self-type name of an instantiated impl (a `TyNamed`
/// `Box__Int` once `instantiate_impl` has substituted the impl-level
/// parameters; `Box` for a concrete self type).
fn impl_self_name(impl_decl : SubImpl) -> String raise FrontendError {
  match impl_decl.self_ty {
    TyNamed(name) => name
    TyStruct(name) | TyEnum(name) => name
    TyTuple(_) =>
      // A concrete tuple self type has no instance name; its
      // dispatch key is the encoded self type.
      encode_ty_key(impl_decl.self_ty)
    other =>
      raise FrontendError(
        "internal typecheck error: impl self type is not concrete: \{ty_name(other)}",
      )
  }
}

///|
/// Substitute the impl's type parameters in a (method-level generic
/// or impl-level generic) impl declaration, producing a concrete impl
/// with the same trait. `values` are the method-level arguments
/// first, then the impl-level arguments; the self type, params and
/// return type are substituted with both lists (a `TyVar` in the
/// self type's arguments resolves through the impl-level list).
fn instantiate_impl(decl : SubImpl, values : Array[Ty]) -> SubImpl {
  let params : Array[(String, Ty)] = []
  for pair in decl.params {
    let (name, param_ty) = pair
    params.push(
      (
        name,
        subst_ty(param_ty, decl.type_params + decl.impl_type_params, values),
      ),
    )
  }
  // Collapse a substituted `TyNamedArgs` self type into the
  // concrete instance name (`Box__Int`): `subst_ty` keeps the
  // `TyNamedArgs` shape, but `check_impl_with_name` needs a
  // `TyNamed` self type to synthesize the `self` parameter.
  let substituted_self = subst_ty(
    decl.self_ty,
    decl.type_params + decl.impl_type_params,
    values,
  )
  let concrete_self = match substituted_self {
    TyNamedArgs(name, args) if !ty_contains_var(substituted_self) =>
      TyNamed(instance_key(name, args))
    _ => substituted_self
  }
  {
    trait_name: decl.trait_name,
    self_ty: concrete_self,
    method: decl.method,
    type_params: [],
    constraints: [],
    impl_type_params: [],
    impl_constraints: [],
    params,
    ret: subst_ty(decl.ret, decl.type_params + decl.impl_type_params, values),
    body: decl.body,
    is_prim: decl.is_prim,
    is_builtin: decl.is_builtin,
    self_binder_name: decl.self_binder_name,
    has_self_param: decl.has_self_param,
  }
}

///|
fn check_impl(
  impl_decl : SubImpl,
  sigs : Map[String, FuncSig],
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  ctx : CheckCtx,
) -> TypedFunc raise FrontendError {
  check_impl_with_name(
    impl_decl,
    impl_func_name(impl_decl),
    sigs,
    generic,
    records,
    seen,
    effects,
    ctx,
  )
}

///|

///|
/// Replace the `UNANNOTATED_PARAM` placeholder types of an impl
/// method's rest parameters with the corresponding trait method
/// parameter types, as written in the trait declaration. Generic
/// instances reach this function already substituted by
/// `instantiate_impl` for the impl's own parameters; a trait
/// parameter that still mentions a bound variable is rejected
/// downstream as an unresolved type parameter, like an inherited
/// return type that mentions one. Parameters that stay
/// unannotated (unknown trait, missing method, arity mismatch, or
/// a trait parameter that is itself the placeholder) are left
/// unchanged and rejected downstream.
fn fill_unannotated_impl_params(
  impl_decl : SubImpl,
  ctx : CheckCtx,
  self_ty : Ty,
) -> Array[(String, Ty)] {
  let mut needs_fill = false
  for pair in impl_decl.params {
    let (_, param_ty) = pair
    match param_ty {
      TyVar(name) if name == UNANNOTATED_PARAM => needs_fill = true
      _ => ()
    }
  }
  if !needs_fill {
    return impl_decl.params
  }
  let trait_decl = match ctx.traits.get(impl_decl.trait_name) {
    Some(decl) => decl
    None => return impl_decl.params
  }
  let trait_method = match find_trait_method(trait_decl, impl_decl.method) {
    Some(method) => method
    None => return impl_decl.params
  }
  if trait_method.params.length() != impl_decl.params.length() {
    return impl_decl.params
  }
  // The trait parameter type is taken as written: for a generic
  // impl instance, `instantiate_impl` has already substituted the
  // impl's own parameters, and a trait parameter that still
  // mentions a bound variable (a generic trait method) is
  // rejected downstream as an unresolved type parameter, exactly
  // like an inherited return type that mentions one. A bare `Self`
  // trait parameter (core's `fn equal(Self, Self)`) denotes the
  // impl's self type, as it does in inherited return types.
  let filled : Array[(String, Ty)] = []
  let mut i = 0
  for pair in impl_decl.params {
    let (name, param_ty) = pair
    match param_ty {
      TyVar(var_name) if var_name == UNANNOTATED_PARAM =>
        filled.push((name, subst_self_ty(trait_method.params[i].1, self_ty)))
      _ => filled.push(pair)
    }
    i = i + 1
  }
  filled
}

///|
/// Replace a bare `Self` type occurrence in a trait parameter type
/// with the impl's self type (`TyNamed("Self")` appears only as a
/// whole parameter type in the subset; nested `Self` spellings in
/// containers are not produced by `extract_type`).
fn subst_self_ty(ty : Ty, self_ty : Ty) -> Ty {
  match ty {
    TyNamed(name) if name == "Self" => self_ty
    _ => ty
  }
}

///|
fn check_impl_with_name(
  impl_decl : SubImpl,
  func_name : String,
  sigs : Map[String, FuncSig],
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  ctx : CheckCtx,
) -> TypedFunc raise FrontendError {
  // Primitive impls (`impl Trait for Primitive` stubs) and body
  // impls on builtin types keep the real builtin `Ty` as the
  // `self` parameter type; named impls use the concrete
  // `TyNamed` spelling of the self type.
  let self_ty = if impl_decl.is_prim || impl_decl.is_builtin {
    impl_decl.self_ty
  } else {
    match impl_decl.self_ty {
      TyTuple(_) =>
        // A tuple self type is already concrete after
        // instantiation; keep the `TyTuple` shape so `ty_to_res`
        // yields `ResTuple` (a `TyNamed` encoding would be
        // unresolved).
        impl_decl.self_ty
      _ => TyNamed(impl_self_name(impl_decl))
    }
  }
  // Fill unannotated parameters from the trait declaration: an
  // impl method may omit parameter annotations (core spells
  // `fn hash_combine(self, hasher)` bare), and the trait method's
  // corresponding parameter type then determines the parameter.
  // The trait lookup happens here, not at extraction, because the
  // trait may be declared after the impl in the same package (and
  // `extract_impl` runs in source order). A placeholder left over
  // because the trait is missing, the arity differs, or the trait
  // parameter is itself unannotated stays as `TyVar("$...")` and
  // is rejected by `check_one_func` as an unresolved type
  // parameter. Generic instances have already had their type
  // parameters substituted by `instantiate_impl`, so the
  // substitution here covers the remaining `type_params` /
  // `impl_type_params` of the (possibly generic) declaration.
  let filled_params = fill_unannotated_impl_params(impl_decl, ctx, self_ty)
  let params : Array[(String, Ty)] = []
  // A zero-parameter inline-primitive impl has no receiver
  // parameter at all; every other impl method binds the receiver
  // first, under the declared binder (or the synthetic `self`).
  if impl_decl.has_self_param {
    params.push((impl_decl.self_binder_name, self_ty))
  }
  for pair in filled_params {
    params.push(pair)
  }
  // The parser reports no return type on an impl method whose
  // header omits `-> T`; inherit it from the trait declaration
  // (extract_impl stored `TyUnit` as a placeholder in that case).
  // For a generic impl instance the trait method's return type must
  // be substituted with the instance's type arguments.
  let ret = match impl_decl.ret {
    TyUnit => {
      let trait_decl = match ctx.traits.get(impl_decl.trait_name) {
        Some(decl) => decl
        None =>
          raise FrontendError(
            "internal typecheck error: unknown trait '\{impl_decl.trait_name}'",
          )
      }
      let trait_method = match find_trait_method(trait_decl, impl_decl.method) {
        Some(method) => method
        None =>
          raise FrontendError(
            "internal typecheck error: trait '\{impl_decl.trait_name}' has no method '\{impl_decl.method}'",
          )
      }
      match trait_method.ret {
        TyNamed(name) if name == "Self" => self_ty
        _ => trait_method.ret
      }
    }
    other => other
  }
  let func : SubFunc = {
    name: func_name,
    type_params: [],
    constraints: [],
    params,
    param_kinds: {
      let kinds : Array[SubParamKind] = []
      for _ in params {
        kinds.push(Positional)
      }
      kinds
    },
    ret,
    err_ty: None,
    body: Some(impl_decl.body),
    is_pub: false,
    intrinsic: None,
    receiver: None,
  }
  check_one_func(func, sigs, generic, records, seen, effects, ctx)
}

///|
/// Lowered name for an impl method function. A concrete impl uses
/// `impl_<Trait>_<Type>_<method>`; a generic template uses the
/// self type's base name (`impl_<Trait>_<Base>_<method>`), and the
/// concrete instance of a generic template is named
/// `impl_<Trait>_<instance_key(Base, values)>_<method>` (plus
/// `__<M1>_<M2>` for method-level type arguments), built by
/// `impl_instance_name`.
fn impl_func_name(impl_decl : SubImpl) -> String raise FrontendError {
  "impl_" +
  impl_decl.trait_name +
  "_" +
  impl_self_base(impl_decl) +
  "_" +
  impl_decl.method
}

///|
/// Concrete instance name for a generic impl template:
/// `impl_<Trait>_<instance_key(Base, impl_values)>_<method>` with
/// `__<M1>_<M2>` appended when the impl method itself is generic
/// (`impl_<Trait>_<Type>_<method>__<M>` in the method-level case,
/// where `impl_values` is empty and the base is the concrete self
/// name).
fn impl_instance_name(
  decl : SubImpl,
  impl_values : Array[Ty],
  method_values : Array[Ty],
) -> String raise FrontendError {
  let self_segment = match decl.self_ty {
    TyTuple(_) =>
      // A tuple self type has no base name: encode the
      // instantiated tuple itself (`Tuple2_Int_String`), the
      // same key the receiver dispatch computes. `instance_key`
      // would append the values to the template encoding and
      // diverge from it.
      encode_ty_key(subst_ty(decl.self_ty, decl.impl_type_params, impl_values))
    _ =>
      match impl_values {
        [] => impl_self_base(decl)
        _ => instance_key(impl_self_base(decl), impl_values)
      }
  }
  let mut name = "impl_" +
    decl.trait_name +
    "_" +
    self_segment +
    "_" +
    decl.method
  if method_values.length() != 0 {
    name = name + "__" + encode_ty_key_list(method_values)
  }
  name
}

///|
/// `encode_ty_key` segments joined with `_` (the argument list of
/// an `instance_key` without its base prefix).
fn encode_ty_key_list(values : Array[Ty]) -> String {
  let mut result = ""
  let mut first = true
  for value in values {
    if !first {
      result = result + "_"
    }
    first = false
    result = result + encode_ty_key(value)
  }
  result
}

///|
/// Match a concrete instance name (`Box__Int`, `testpkg__Box__Int`,
/// `testpkg__Box__Array__Int`) against a generic base name (`Box`,
/// `testpkg__Box`): when the name is `base + "__" + args`, decode
/// the arguments with `parse_ty_key` (unlike `decode_instance_key`,
/// which splits on the first `__` and so cannot handle a mangled
/// package prefix) and return them; otherwise `None`.
fn decode_instance_args(base : String, name : String) -> Array[Ty]? {
  let prefix = base + "__"
  if name.length() <= prefix.length() {
    return None
  }
  let mut i = 0
  while i < prefix.length() {
    if code_at(name, i) != code_at(prefix, i) {
      return None
    }
    i = i + 1
  }
  let args : Array[Ty] = []
  let mut pos = prefix.length()
  while pos < name.length() {
    match parse_ty_key(name, pos) {
      Some((parsed, next)) => {
        args.push(parsed)
        pos = next
        if pos < name.length() && code_at(name, pos) == 95 {
          pos = pos + 1
        }
      }
      None => return None
    }
  }
  if args.length() == 0 {
    None
  } else {
    Some(args)
  }
}

///|
/// Monomorphization driver. Plain functions are typechecked first
/// against the full signature table (generic entries carry their
/// `TyVar` patterns). Each generic call site instantiates its callee
/// by unification in `check_expr_mut` and records the request; the
/// driver then typechecks the instantiated copy, which may itself
/// record further instantiations (recursion, nested generics). A
/// generic function with no call sites is dropped. Instances are
/// named `name__T1_T2` (e.g. `id__Int`, `head__Bool`).

///|
/// Built-in generic enum `Option[T]`: `Some(T)` / `None`, the same
/// shape as a user-declared `enum Wrapper[T]`. It is registered in
/// `generic_enums` by `check_program` before any declaration tables
/// are built, so `Option[T]` spellings flow through the ordinary
/// `TyNamedArgs` / monomorphization path (`Option__Int`,
/// `Option__String`, `Option__Array__Int`, ...) with no parser or
/// extractor change: the parser already reports `Option[T]` as
/// `Type::Name` with a `tys` argument list, identical to `Box[T]`.
/// User declarations named `Option`, or variants named `Some`/`None`,
/// are rejected as duplicates against this builtin.
fn builtin_option_decl() -> SubEnum {
  {
    name: "Option",
    type_params: ["T"],
    variants: [
      { name: "Some", args: [TyVar("T")], },
      { name: "None", args: [], },
    ],
    is_pub: false,
  }
}

///|
/// Built-in generic enum `Result[T, E]`: `Err(E)` / `Ok(T)`, the same
/// shape as a user-declared `enum`, in core's declaration order
/// (`builtin_types.mbt`, so the variant tags are `Err` = 0, `Ok` = 1).
/// It is registered in `generic_enums` by `check_program` alongside
/// `Option`, so `Result[T, E]` spellings flow through the ordinary
/// `TyNamedArgs` / monomorphization path (`Result__Int_String`, ...)
/// and the `Ok`/`Err` constructors and patterns reuse the generic
/// enum inference. User declarations named `Result`, or variants
/// named `Ok`/`Err`, are rejected as duplicates against this builtin.
fn builtin_result_decl() -> SubEnum {
  {
    name: "Result",
    type_params: ["T", "E"],
    variants: [
      { name: "Err", args: [TyVar("E")], },
      { name: "Ok", args: [TyVar("T")], },
    ],
    is_pub: false,
  }
}

///|
/// Built-in `Failure` exception (core `exception Failure`): a
/// single-variant enum whose one variant `Failure` carries a single
/// `String` payload (core's `Failure` is a suberror with a message).
/// It is registered in `generic_enums` under the name `Failure` so
/// `raise Failure` / `raise Failure("...")` resolve through the
/// ordinary enum path, and `TyNamed("Failure")` error types resolve
/// to `TyEnum("Failure")`. The variant name `Failure` is reserved
/// (user enums may not declare it). `Failure` values are only ever
/// constructed as the payload of `SUserRaise` and matched in
/// `STry` catch handlers, which special-case the `String` payload.
fn builtin_failure_decl() -> SubEnum {
  {
    name: "Failure",
    type_params: [],
    variants: [{ name: "Failure", args: [TyString], }],
    is_pub: false,
  }
}

///|
/// The visible surface of one imported package after resolving its
/// own imports recursively: the `pub` declarations merged under the
/// package's alias, plus the re-exported surface (`pub using`
/// bindings resolved through the package's imports) that an importing
/// package may see under this package's alias. Nested imports are
/// resolved bottom-up: a package's functions/constants may use its
/// own imports (qualified `@inner.name` or `using`-bound names),
/// but nothing from a nested import leaks into the importer unless
/// the intermediate package re-exports it with `pub using`.
priv struct ImportedSurface {
  /// Functions merged under `<alias>__<name>` (own `pub` functions
  /// only; nested imports are never merged directly).
  funcs : Array[SubFunc]
  /// `pub` struct/enum/trait declarations, already prefixed.
  structs : Array[SubStruct]
  enums : Array[SubEnum]
  traits : Array[SubTrait]
  /// `impl`s for merged self types/traits.
  impls : Array[SubImpl]
  /// `pub` top-level constants, already prefixed.
  consts : Array[SubConstDecl]
  /// Non-`pub` functions and constants of this package, already
  /// mangled under the import alias. They are never merged
  /// unconditionally: they stay invisible to the importing package,
  /// but a merged `pub` function of this package may call or read a
  /// bare sibling, so `merge_dependencies` pulls them in on demand
  /// (by mangled name) once a merged body references them. Kept
  /// separate from the visible arrays so `using` validation and
  /// re-exports only ever see the `pub` surface.
  private_funcs : Array[SubFunc]
  private_consts : Array[SubConstDecl]
  /// Non-`pub` struct/enum declarations, already prefixed. Same
  /// on-demand rule as `private_funcs`: a merged `pub` signature,
  /// field or body may name a private sibling type (e.g. a struct
  /// literal), so `merge_dependencies` pulls it in by mangled name
  /// when referenced from a merged declaration; the importing
  /// package itself can never name it.
  private_structs : Array[SubStruct]
  private_enums : Array[SubEnum]
  /// Re-exported functions: `(local_name, mangled_name)` for each
  /// `pub using @inner { f }` / `{ f as local }` of this package,
  /// where `mangled_name` is the nested package's merged name
  /// (`inner__f`). The nested declaration itself is merged by the
  /// top-level caller through `merge_reexports`.
  reexported_funcs : Array[(String, String)]
  /// Every `using @inner { ... }` (pub or not) of this package:
  /// `(local_name, mangled_name)`. Used by `merge_dependencies` to
  /// resolve references from this package's own function bodies
  /// that went through a plain `using` (bare names rewritten to
  /// mangled forms at extraction) — visibility of those names to
  /// the importer is still gated by `pub using` only.
  usings : Array[(String, String)]
  /// Re-exported constants: `(local_name, mangled_name)` for each
  /// `pub using @inner { CONST }` / `{ CONST as local }`.
  reexported_consts : Array[(String, String)]
  /// Re-exported types: `(local_name, mangled_name)` for each
  /// `pub using @inner { type T }` / `{ trait Tr }`.
  reexported_types : Array[(String, String)]
  /// Re-exported enum variants: `(local_name, mangled_name)` for
  /// each `pub using @inner { Variant }` / `{ Variant as local }`,
  /// where `mangled_name` is the nested package's variant name
  /// (`inner__Variant`). The owning enum is merged by the top-level
  /// caller through `merge_reexports`; the importer reaches the
  /// variant through its direct alias.
  reexported_variants : Array[(String, String)]
  /// Nested import surfaces, keyed by the nested import's alias.
  /// Kept so the top-level caller can merge declarations behind
  /// re-exports; never merged directly otherwise.
  nested : Map[String, ImportedSurface]
}

///|
/// Extract and resolve one imported package (`path`, alias `alias_`)
/// against `import_sources`, recursively resolving its own imports.
/// Returns the package's visible surface (see `ImportedSurface`).
/// The package is extracted under its own alias prefix, so its
/// declarations and internal references are renamed to
/// `<alias>__<name>`; nested imports are extracted under their own
/// prefixes by the recursive call, keeping the namespaces disjoint
/// (no transitive visibility: a nested import's `pub` declarations
/// are only visible here, never to the outer importer).
fn resolve_imported_package(
  path : String,
  alias_ : String,
  import_sources : Map[String, String],
  stack : Array[String],
  target : String,
) -> ImportedSurface raise FrontendError {
  if stack.contains(path) {
    raise FrontendError(
      "import cycle detected: package '\{path}' imports itself (via \{stack.join(" -> ")})",
    )
  }
  let src = match import_sources.get(path) {
    Some(s) => s
    None =>
      raise FrontendError(
        "no source provided for imported package '\{path}' (alias '\{alias_}')",
      )
  }
  let (imported, imported_ctx) = extract_program_with_prefix(
    src,
    Some(alias_),
    target,
  )
  if imported.effects.length() != 0 {
    raise FrontendError(
      "imported package '\{path}' declares effects; only `pub fn`, `pub struct`/`pub enum`, `pub trait` and `impl` declarations can be imported in the subset",
    )
  }
  // Resolve nested imports first (bottom-up). Their surfaces are
  // used only to (a) check that `using` bindings name real symbols
  // and (b) compute this package's re-export surface; their
  // declarations are never merged into the importer directly.
  let nested : Map[String, ImportedSurface] = Map([])
  for nested_imp in imported_ctx.imports {
    nested.set(
      nested_imp.alias_,
      resolve_imported_package(
        nested_imp.path,
        nested_imp.alias_,
        import_sources,
        stack + [path],
        target,
      ),
    )
  }
  // A using binding must name a symbol of the package it imports:
  // a function or constant for `Value`/`Const`, a type/trait for
  // `Type`/`Trait` (the latter checked by mangled name against the
  // nested surface, mirroring the previous behaviour where an
  // unknown type-using surfaced at typecheck).
  for using_ in imported_ctx.usings {
    let surface = nested.get(using_.pkg_alias).unwrap()
    let mangled = imported_name(using_.pkg_alias, using_.target_name)
    let mut found = false
    for func in surface.funcs {
      if func.name == mangled {
        found = true
      }
    }
    for decl in surface.consts {
      if decl.name == mangled {
        found = true
      }
    }
    for (local_name, _) in surface.reexported_funcs {
      if local_name == using_.target_name {
        found = true
      }
    }
    for (local_name, _) in surface.reexported_consts {
      if local_name == using_.target_name {
        found = true
      }
    }
    if !found {
      // A `pub` enum variant of the nested package: a value `using`
      // may name a variant, not only a function/constant.
      for decl in surface.enums {
        if enum_declares_variant(decl, mangled) {
          found = true
        }
      }
    }
    if !found {
      for (local_name, _) in surface.reexported_variants {
        if local_name == using_.target_name {
          found = true
        }
      }
    }
    if !found {
      raise FrontendError(
        "using '\{using_.local_name}' names unknown function, constant or variant '\{using_.target_name}' in package '\{using_.pkg_alias}'",
      )
    }
  }
  for using_ in imported_ctx.type_usings {
    let surface = nested.get(using_.pkg_alias).unwrap()
    let mangled = imported_name(using_.pkg_alias, using_.target_name)
    let mut found = false
    for decl in surface.structs {
      if decl.name == mangled {
        found = true
      }
    }
    for decl in surface.enums {
      if decl.name == mangled {
        found = true
      }
    }
    for decl in surface.traits {
      if decl.name == mangled {
        found = true
      }
    }
    for (local_name, _) in surface.reexported_types {
      if local_name == using_.target_name {
        found = true
      }
    }
    if !found {
      raise FrontendError(
        "using '\{using_.local_name}' names unknown type '\{using_.target_name}' in package '\{using_.pkg_alias}'",
      )
    }
  }
  // The package's own `pub` declarations, prefixed at extraction.
  // Non-`pub` functions/constants/types go into the private lists:
  // they are not part of the visible surface, but a merged `pub`
  // function of this package may reference them by bare name, so
  // `merge_dependencies` needs them (under their mangled names) to
  // link on demand.
  let funcs : Array[SubFunc] = []
  let private_funcs : Array[SubFunc] = []
  for func in imported.funcs {
    if func.is_pub {
      funcs.push(func)
    } else {
      private_funcs.push(func)
    }
  }
  let structs : Array[SubStruct] = []
  let private_structs : Array[SubStruct] = []
  for decl in imported.structs {
    if decl.is_pub {
      structs.push(decl)
    } else {
      private_structs.push(decl)
    }
  }
  let enums : Array[SubEnum] = []
  let private_enums : Array[SubEnum] = []
  for decl in imported.enums {
    if decl.is_pub {
      enums.push(decl)
    } else {
      private_enums.push(decl)
    }
  }
  let traits : Array[SubTrait] = []
  for decl in imported.traits {
    if decl.is_pub {
      traits.push(decl)
    }
  }
  let consts : Array[SubConstDecl] = []
  let private_consts : Array[SubConstDecl] = []
  for decl in imported.consts {
    if decl.is_pub {
      consts.push(decl)
    } else {
      private_consts.push(decl)
    }
  }
  // `impl`s: merged only when self type and trait are both merged
  // declarations of this package.
  let impls : Array[SubImpl] = []
  for decl in imported.impls {
    let self_name = impl_self_base(decl)
    let mut self_merged = false
    for candidate in structs {
      if candidate.name == self_name {
        self_merged = true
      }
    }
    for candidate in enums {
      if candidate.name == self_name {
        self_merged = true
      }
    }
    let mut trait_merged = false
    for candidate in traits {
      if candidate.name == decl.trait_name {
        trait_merged = true
      }
    }
    if self_merged && trait_merged {
      impls.push(decl)
    }
  }
  // Re-export surface: only `pub using` bindings are re-exported.
  // A re-exported function/constant keeps its nested mangled name
  // (the declaration itself is merged by the top-level caller
  // through `merge_reexports`); here we record the binding so the
  // importer can resolve `@this_alias.local` to the nested name.
  let reexported_funcs : Array[(String, String)] = []
  let reexported_consts : Array[(String, String)] = []
  let reexported_types : Array[(String, String)] = []
  let reexported_variants : Array[(String, String)] = []
  // Every value `using` binding of this package, for
  // `merge_dependencies`: bodies extracted with a plain
  // `using @inner { f }` reference the mangled `inner__f`, and
  // those dependencies must be linked even though the binding is
  // not re-exported.
  let all_usings : Array[(String, String)] = []
  for using_ in imported_ctx.usings {
    all_usings.push(
      (using_.local_name, imported_name(using_.pkg_alias, using_.target_name)),
    )
  }
  for using_ in imported_ctx.usings {
    if !using_.is_pub_using {
      continue
    }
    let mangled = imported_name(using_.pkg_alias, using_.target_name)
    // A `Value` binding may name a function, a constant or an enum
    // variant; record it in the matching re-export list so
    // `merge_reexports` can find the declaration. The lookup
    // checks the lists anyway.
    let surface = nested.get(using_.pkg_alias).unwrap()
    let mut is_variant = false
    for decl in surface.enums {
      if enum_declares_variant(decl, mangled) {
        is_variant = true
      }
    }
    for (local_name, _) in surface.reexported_variants {
      if local_name == using_.target_name {
        is_variant = true
      }
    }
    if is_variant {
      reexported_variants.push((using_.local_name, mangled))
      continue
    }
    let mut is_constant = false
    for decl in surface.consts {
      if decl.name == mangled {
        is_constant = true
      }
    }
    for (_, target) in surface.reexported_consts {
      if target == mangled {
        is_constant = true
      }
    }
    if is_constant {
      reexported_consts.push((using_.local_name, mangled))
    } else {
      reexported_funcs.push((using_.local_name, mangled))
    }
  }
  for using_ in imported_ctx.type_usings {
    if !using_.is_pub_using {
      continue
    }
    reexported_types.push(
      (using_.local_name, imported_name(using_.pkg_alias, using_.target_name)),
    )
  }
  {
    funcs,
    structs,
    enums,
    traits,
    impls,
    consts,
    private_funcs,
    private_consts,
    private_structs,
    private_enums,
    reexported_funcs,
    reexported_consts,
    reexported_types,
    reexported_variants,
    nested,
    usings: all_usings,
  }
}

///|
/// Merge every declaration reachable through `pub using` re-exports
/// of a direct import into the merged tables, exactly once, under
/// its original mangled name (e.g. `inner__f`). A re-exported name
/// resolves (at extraction) to the nested package's mangled name, so
/// the nested declaration must be present for the call/reference to
/// resolve. Re-exports of re-exports are followed recursively: if
/// the nested package itself re-exports a symbol, its target is
/// merged too. Own declarations of the nested packages are merged
/// only when they are the re-exported target; other nested `pub`
/// declarations stay invisible (no transitive visibility).
fn merge_reexports(
  surface : ImportedSurface,
  merged : Array[SubFunc],
  merged_structs : Array[SubStruct],
  merged_enums : Array[SubEnum],
  merged_traits : Array[SubTrait],
  merged_impls : Array[SubImpl],
  merged_consts : Array[SubConstDecl],
  seen_funcs : Map[String, Bool],
  seen_consts : Map[String, Bool],
  seen_types : Map[String, Bool],
  seen_impls : Map[String, Bool],
) -> Unit raise FrontendError {
  fn self_name_of(decl : SubImpl) -> String {
    match decl.self_ty {
      TyNamed(name) => name
      TyNamedArgs(name, _) => name
      TyStruct(name) | TyEnum(name) => name
      TyTuple(_) => encode_ty_key(decl.self_ty)
      _ => ""
    }
  }
  fn merge_func(func : SubFunc) -> Unit {
    if !seen_funcs.contains(func.name) {
      seen_funcs.set(func.name, true)
      merged.push(func)
    }
  }
  fn merge_const(decl : SubConstDecl) -> Unit {
    if !seen_consts.contains(decl.name) {
      seen_consts.set(decl.name, true)
      merged_consts.push(decl)
    }
  }
  fn merge_struct(decl : SubStruct) -> Unit {
    if !seen_types.contains(decl.name) {
      seen_types.set(decl.name, true)
      merged_structs.push(decl)
    }
  }
  fn merge_enum(decl : SubEnum) -> Unit {
    if !seen_types.contains(decl.name) {
      seen_types.set(decl.name, true)
      merged_enums.push(decl)
    }
  }
  fn merge_trait(decl : SubTrait) -> Unit {
    if !seen_types.contains(decl.name) {
      seen_types.set(decl.name, true)
      merged_traits.push(decl)
    }
  }
  fn merge_impl(decl : SubImpl) -> Unit {
    let key = impl_key(self_name_of(decl), decl.method)
    if !seen_impls.contains(key) {
      seen_impls.set(key, true)
      merged_impls.push(decl)
    }
  }
  // Resolve one re-exported name against a nested surface: an own
  // declaration whose mangled name equals `mangled` wins; otherwise
  // a further `pub using` re-export of that surface whose *local*
  // name equals `mangled` is followed to its target. Returns
  // `false` when the name is not in the surface (should not happen:
  // `resolve_imported_package` already validated the binding).
  fn resolve_in_surface(
    surface : ImportedSurface,
    mangled : String,
  ) -> Bool raise FrontendError {
    for func in surface.funcs {
      if func.name == mangled {
        merge_func(func)
        return true
      }
    }
    for decl in surface.consts {
      if decl.name == mangled {
        merge_const(decl)
        return true
      }
    }
    for decl in surface.structs {
      if decl.name == mangled {
        merge_struct(decl)
        return true
      }
    }
    for decl in surface.enums {
      if decl.name == mangled {
        merge_enum(decl)
        return true
      }
    }
    // A re-exported variant name resolves to the `pub` enum that
    // declares it (the declaration itself is merged, exactly like
    // a type re-export).
    for decl in surface.enums {
      if enum_declares_variant(decl, mangled) {
        merge_enum(decl)
        return true
      }
    }
    for decl in surface.traits {
      if decl.name == mangled {
        merge_trait(decl)
        return true
      }
    }
    for (local_name, target) in surface.reexported_funcs {
      if local_name == mangled {
        return resolve_in_surface(surface, target)
      }
    }
    for (local_name, target) in surface.reexported_consts {
      if local_name == mangled {
        return resolve_in_surface(surface, target)
      }
    }
    for (local_name, target) in surface.reexported_types {
      if local_name == mangled {
        return resolve_in_surface(surface, target)
      }
    }
    for (local_name, target) in surface.reexported_variants {
      if local_name == mangled {
        return resolve_in_surface(surface, target)
      }
    }
    false
  }
  for (_, mangled) in surface.reexported_funcs {
    let mut resolved = false
    for nested_surface in surface.nested.values() {
      if resolve_in_surface(nested_surface, mangled) {
        resolved = true
      }
    }
    if !resolved {
      raise FrontendError(
        "internal error: re-exported function '\{mangled}' not found in nested imports",
      )
    }
  }
  for (_, mangled) in surface.reexported_consts {
    let mut resolved = false
    for nested_surface in surface.nested.values() {
      if resolve_in_surface(nested_surface, mangled) {
        resolved = true
      }
    }
    if !resolved {
      raise FrontendError(
        "internal error: re-exported constant '\{mangled}' not found in nested imports",
      )
    }
  }
  for (_, mangled) in surface.reexported_types {
    let mut resolved = false
    for nested_surface in surface.nested.values() {
      if resolve_in_surface(nested_surface, mangled) {
        resolved = true
      }
    }
    if !resolved {
      raise FrontendError(
        "internal error: re-exported type '\{mangled}' not found in nested imports",
      )
    }
  }
  for (_, mangled) in surface.reexported_variants {
    let mut resolved = false
    for nested_surface in surface.nested.values() {
      if resolve_in_surface(nested_surface, mangled) {
        resolved = true
      }
    }
    if !resolved {
      raise FrontendError(
        "internal error: re-exported variant '\{mangled}' not found in nested imports",
      )
    }
  }
  // Impls of re-exported types: an `impl` whose self type is a
  // re-exported type becomes visible through the re-export (the
  // impl's visibility follows its self type / trait). Merge impls
  // of nested surfaces whose self type and trait were both merged.
  fn merge_nested_impls(surface : ImportedSurface) -> Unit {
    for decl in surface.impls {
      let self_name = self_name_of(decl)
      let mut self_merged = false
      for candidate in merged_structs {
        if candidate.name == self_name {
          self_merged = true
        }
      }
      for candidate in merged_enums {
        if candidate.name == self_name {
          self_merged = true
        }
      }
      let mut trait_merged = false
      for candidate in merged_traits {
        if candidate.name == decl.trait_name {
          trait_merged = true
        }
      }
      if self_merged && trait_merged {
        merge_impl(decl)
      }
    }
    for nested_surface in surface.nested.values() {
      merge_nested_impls(nested_surface)
    }
  }
  merge_nested_impls(surface)
}

///|
/// Collect every free name referenced by `expr`: `SVar` and `SCall`
/// heads that are not shadowed by a `let`/`let mut` binding, loop
/// variable, pattern binder or closure parameter. Used by
/// `merge_dependencies` to find the nested declarations a merged
/// function body depends on (a mangled `alias__name` reference is a
/// dependency on that declaration; a bare name is either a local
/// variable or a declaration of the same package, which is already
/// merged or rejected at typecheck).
fn collect_name_refs(
  expr : SubExpr,
  bound : Array[String],
  out : Array[String],
) -> Unit {
  fn is_bound(name : String, bound : Array[String]) -> Bool {
    for candidate in bound {
      if candidate == name {
        return true
      }
    }
    false
  }
  fn record(name : String) -> Unit {
    if !is_bound(name, bound) && !out.contains(name) {
      out.push(name)
    }
  }
  fn with_bound(name : String, body : SubExpr) -> Unit {
    let extended = bound.copy()
    extended.push(name)
    collect_name_refs(body, extended, out)
  }
  fn with_bounds(names : Array[String], body : SubExpr) -> Unit {
    let extended = bound.copy()
    for name in names {
      extended.push(name)
    }
    collect_name_refs(body, extended, out)
  }
  match expr {
    SVar(name) => record(name)
    SListComp(names, iterable, guard_opt, body) => {
      collect_name_refs(iterable, bound, out)
      let extended = bound.copy()
      for name in names {
        extended.push(name)
      }
      match guard_opt {
        None => ()
        Some(GBool(guard_expr)) => collect_name_refs(guard_expr, extended, out)
        Some(GIs(scrutinee, pattern)) => {
          collect_name_refs(scrutinee, extended, out)
          let pat_bound = extended.copy()
          collect_pattern_bindings(pattern, pat_bound)
          collect_name_refs(body, pat_bound, out)
          return ()
        }
      }
      collect_name_refs(body, extended, out)
    }
    SCall(name, arguments) => {
      record(name)
      for arg in arguments {
        collect_name_refs(arg, bound, out)
      }
    }
    STraitStaticCall(_, _, arguments) =>
      for arg in arguments {
        collect_name_refs(arg, bound, out)
      }
    SLabelledCall(name, positional, labelled) => {
      record(name)
      for arg in positional {
        collect_name_refs(arg, bound, out)
      }
      for triple in labelled {
        collect_name_refs(triple.1, bound, out)
      }
    }
    SCallExpr(callee, arguments) => {
      collect_name_refs(callee, bound, out)
      for arg in arguments {
        collect_name_refs(arg, bound, out)
      }
    }
    SBin(_, lhs, rhs) => {
      collect_name_refs(lhs, bound, out)
      collect_name_refs(rhs, bound, out)
    }
    SUn(_, operand) => collect_name_refs(operand, bound, out)
    SLet(name, _, rhs, body) => {
      collect_name_refs(rhs, bound, out)
      with_bound(name, body)
    }
    SLetMut(name, _, rhs, body) => {
      collect_name_refs(rhs, bound, out)
      with_bound(name, body)
    }
    SLetDiscard(rhs, body) => {
      collect_name_refs(rhs, bound, out)
      collect_name_refs(body, bound, out)
    }
    SIf(cond, then_expr, else_opt) => {
      collect_name_refs(cond, bound, out)
      collect_name_refs(then_expr, bound, out)
      match else_opt {
        Some(else_expr) => collect_name_refs(else_expr, bound, out)
        None => ()
      }
    }
    SMatch(scrutinee, cases) => {
      collect_name_refs(scrutinee, bound, out)
      for case_ in cases {
        collect_pattern_variant_refs(case_.pattern, out)
        let extended = bound.copy()
        collect_pattern_bindings(case_.pattern, extended)
        match case_.guard_ {
          Some(guard_expr) => collect_name_refs(guard_expr, extended, out)
          None => ()
        }
        collect_name_refs(case_.body, extended, out)
      }
    }
    SLetPattern(pattern, rhs, body) => {
      collect_pattern_variant_refs(pattern, out)
      collect_name_refs(rhs, bound, out)
      let extended = bound.copy()
      collect_pattern_bindings(pattern, extended)
      collect_name_refs(body, extended, out)
    }
    STupleLit(elements) =>
      for element in elements {
        collect_name_refs(element, bound, out)
      }
    STupleField(receiver, _) => collect_name_refs(receiver, bound, out)
    SStructLit(type_name, fields) => {
      record(type_name)
      for (_, field_expr) in fields {
        collect_name_refs(field_expr, bound, out)
      }
    }
    SAnonRecordLit(fields, _) =>
      for (_, field_expr) in fields {
        collect_name_refs(field_expr, bound, out)
      }
    SField(receiver, _) => collect_name_refs(receiver, bound, out)
    SFieldSet(receiver, _, value, _) => {
      collect_name_refs(receiver, bound, out)
      collect_name_refs(value, bound, out)
    }
    SEnumConstr(variant, arguments) => {
      record(variant)
      for arg in arguments {
        collect_name_refs(arg, bound, out)
      }
    }
    SMethodCall(receiver, _, arguments, labelled) => {
      collect_name_refs(receiver, bound, out)
      for arg in arguments {
        collect_name_refs(arg, bound, out)
      }
      for triple in labelled {
        collect_name_refs(triple.1, bound, out)
      }
    }
    SRaise(_, _, args) =>
      for arg in args {
        collect_name_refs(arg, bound, out)
      }
    SHandle(body, _, clauses) => {
      collect_name_refs(body, bound, out)
      for clause in clauses {
        collect_name_refs(clause.body, bound, out)
      }
    }
    SUserRaise(value) => collect_name_refs(value, bound, out)
    STry(body, cases) => {
      collect_name_refs(body, bound, out)
      for case_ in cases {
        match case_.guard_ {
          Some(g) => collect_name_refs(g, bound, out)
          None => ()
        }
        collect_name_refs(case_.body, bound, out)
      }
    }
    SResume(value_opt) =>
      match value_opt {
        Some(value) => collect_name_refs(value, bound, out)
        None => ()
      }
    SReturn(value_opt) =>
      match value_opt {
        Some(value) => collect_name_refs(value, bound, out)
        None => ()
      }
    SSeq(exprs, last_expr) => {
      for front in exprs {
        collect_name_refs(front, bound, out)
      }
      collect_name_refs(last_expr, bound, out)
    }
    SWhile(cond, body, else_opt, _) => {
      collect_name_refs(cond, bound, out)
      collect_name_refs(body, bound, out)
      match else_opt {
        Some(else_expr) => collect_name_refs(else_expr, bound, out)
        None => ()
      }
    }
    SFor(binders, cond_opt, steps, body, else_opt, _, _) => {
      let extended = bound.copy()
      for (name, init) in binders {
        collect_name_refs(init, extended, out)
        extended.push(name)
      }
      match cond_opt {
        Some(cond) => collect_name_refs(cond, extended, out)
        None => ()
      }
      for (_, step) in steps {
        collect_name_refs(step, extended, out)
      }
      collect_name_refs(body, extended, out)
      match else_opt {
        Some(else_expr) => collect_name_refs(else_expr, extended, out)
        None => ()
      }
    }
    SForEach(name, lo, hi, body, else_opt, _, _, _) => {
      collect_name_refs(lo, bound, out)
      collect_name_refs(hi, bound, out)
      with_bound(name, body)
      match else_opt {
        Some(else_expr) => collect_name_refs(else_expr, bound, out)
        None => ()
      }
    }
    SForEachArray(
      names,
      iterable,
      init_pairs,
      continue_pairs,
      body,
      else_opt,
      _,
    ) => {
      collect_name_refs(iterable, bound, out)
      let extended = bound.copy()
      for (name, init) in init_pairs {
        collect_name_refs(init, extended, out)
        extended.push(name)
      }
      for name in names {
        extended.push(name)
      }
      for (_, cont) in continue_pairs {
        collect_name_refs(cont, extended, out)
      }
      collect_name_refs(body, extended, out)
      match else_opt {
        Some(else_expr) => collect_name_refs(else_expr, extended, out)
        None => ()
      }
    }
    SAssign(name, rhs, _) => {
      record(name)
      collect_name_refs(rhs, bound, out)
    }
    SLabelledBlock(_, body) => collect_name_refs(body, bound, out)
    SStringLit(_)
    | SBytesLit(_)
    | SIntLit(_)
    | SIntWideLit(_)
    | SIntOverflowLit
    | SIntUInt64Lit(_)
    | SInt64Lit(_)
    | SUIntLit(_)
    | SUInt64Lit(_)
    | SFloatLit(_)
    | SDoubleLit(_)
    | SByteLit(_)
    | SCharLit(_)
    | SBoolLit(_)
    | SUnitLit => ()
    SArrayLit(elements) =>
      for element in elements {
        collect_name_refs(element, bound, out)
      }
    SForEachArray(
      names,
      iterable,
      init_pairs,
      continue_pairs,
      body,
      else_opt,
      _,
    ) => {
      collect_name_refs(iterable, bound, out)
      let extended = bound.copy()
      for (name, init) in init_pairs {
        collect_name_refs(init, extended, out)
        extended.push(name)
      }
      for name in names {
        extended.push(name)
      }
      for (_, cont) in continue_pairs {
        collect_name_refs(cont, extended, out)
      }
      collect_name_refs(body, extended, out)
      match else_opt {
        Some(else_expr) => collect_name_refs(else_expr, extended, out)
        None => ()
      }
    }
    SIndexSet(array, index, value, _) => {
      collect_name_refs(array, bound, out)
      collect_name_refs(index, bound, out)
      collect_name_refs(value, bound, out)
    }
    SLength(target) => collect_name_refs(target, bound, out)
    SPush(target, value) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(value, bound, out)
    }
    SAppend(target, other) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(other, bound, out)
    }
    SMap(target, fun) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SHashMapFilter(target, fun) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SIter(target) => collect_name_refs(target, bound, out)
    SIterConstr(size_hint, next) => {
      match size_hint {
        Some(hint) => collect_name_refs(hint, bound, out)
        None => ()
      }
      collect_name_refs(next, bound, out)
    }
    SAscribe(expr, _) => collect_name_refs(expr, bound, out)
    SIterRev(target) => collect_name_refs(target, bound, out)
    SIter2(target) => collect_name_refs(target, bound, out)
    SRange(lo, hi, _, _) => {
      collect_name_refs(lo, bound, out)
      collect_name_refs(hi, bound, out)
    }
    SIterMap(target, fun) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SIterFilter(target, fun) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SIterTake(target, count) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(count, bound, out)
    }
    SIterDrop(target, count) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(count, bound, out)
    }
    SIterZip(target, other) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(other, bound, out)
    }
    SIterConcat(target, other) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(other, bound, out)
    }
    SIterFindFirst(target, fun) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SIterAny(target, fun) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SIterAll(target, fun) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SIterFold(target, init, fun) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(init, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SIterTakeWhile(target, fun) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SIterDropWhile(target, fun) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SIterFilterMap(target, fun) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SIterFlatMap(target, fun) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SIterMapWhile(target, fun) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SIterCollect(target) => collect_name_refs(target, bound, out)
    SIterCount(target) => collect_name_refs(target, bound, out)
    SIterNext(target) => collect_name_refs(target, bound, out)
    SIterEach(target, fun) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SToString(target) => collect_name_refs(target, bound, out)
    SToStringRadix(target, radix) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(radix, bound, out)
    }
    SByteConv(target) => collect_name_refs(target, bound, out)
    SLNot(target) => collect_name_refs(target, bound, out)
    SCharFromInt(target) => collect_name_refs(target, bound, out)
    SCharToInt(target) => collect_name_refs(target, bound, out)
    SCharToUInt(target) => collect_name_refs(target, bound, out)
    SBytesMake(len, init) => {
      collect_name_refs(len, bound, out)
      collect_name_refs(init, bound, out)
    }
    SBytesFromArray(target) => collect_name_refs(target, bound, out)
    SBytesMakei(len, fun) => {
      collect_name_refs(len, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SGetView(target, start_opt, end_opt) => {
      collect_name_refs(target, bound, out)
      match start_opt {
        Some(start) => collect_name_refs(start, bound, out)
        None => ()
      }
      match end_opt {
        Some(end) => collect_name_refs(end, bound, out)
        None => ()
      }
    }
    SClampedView(target, start_opt, end_opt) => {
      collect_name_refs(target, bound, out)
      match start_opt {
        Some(start) => collect_name_refs(start, bound, out)
        None => ()
      }
      match end_opt {
        Some(end) => collect_name_refs(end, bound, out)
        None => ()
      }
    }
    SStartOffset(target) => collect_name_refs(target, bound, out)
    SUnsafeGet(target, index) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(index, bound, out)
    }
    SUnsafeSet(target, index, value) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(index, bound, out)
      collect_name_refs(value, bound, out)
    }
    SUnsafeView(target, start, end) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(start, bound, out)
      collect_name_refs(end, bound, out)
    }
    SUnsafeMutView(target, start, end) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(start, bound, out)
      collect_name_refs(end, bound, out)
    }
    SBytesRangeEqual(target, start, other, other_start, len) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(start, bound, out)
      collect_name_refs(other, bound, out)
      collect_name_refs(other_start, bound, out)
      collect_name_refs(len, bound, out)
    }
    SBytesReadInt(target, index, _) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(index, bound, out)
    }
    SV128(_, arg_exprs) =>
      for arg_expr in arg_exprs {
        collect_name_refs(arg_expr, bound, out)
      }
    SPrim(_, arg_exprs) =>
      for arg_expr in arg_exprs {
        collect_name_refs(arg_expr, bound, out)
      }
    SBytesWriteInt(target, index, value, _) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(index, bound, out)
      collect_name_refs(value, bound, out)
    }
    SBlitFromArray(target, source, dst_offset_opt) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(source, bound, out)
      match dst_offset_opt {
        Some(dst_offset) => collect_name_refs(dst_offset, bound, out)
        None => ()
      }
    }
    SFixedArrayFill(target, start, value, len) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(start, bound, out)
      collect_name_refs(value, bound, out)
      collect_name_refs(len, bound, out)
    }
    SIsSorted(target_expr) => collect_name_refs(target_expr, bound, out)
    SFixedArrayCopy(dst, dst_offset, src, src_offset, len) => {
      collect_name_refs(dst, bound, out)
      collect_name_refs(dst_offset, bound, out)
      collect_name_refs(src, bound, out)
      collect_name_refs(src_offset, bound, out)
      collect_name_refs(len, bound, out)
    }
    SUninitMakeWithBlit(src, allocate_len, src_offset, dst_offset, blit_len) => {
      collect_name_refs(src, bound, out)
      collect_name_refs(allocate_len, bound, out)
      collect_name_refs(src_offset, bound, out)
      collect_name_refs(dst_offset, bound, out)
      collect_name_refs(blit_len, bound, out)
    }
    SUninitMakeAndBlit(src, allocate_len, len, src_offset, dst_offset) => {
      collect_name_refs(src, bound, out)
      collect_name_refs(allocate_len, bound, out)
      collect_name_refs(len, bound, out)
      collect_name_refs(src_offset, bound, out)
      collect_name_refs(dst_offset, bound, out)
    }
    SUninitMakeWithInitBlit(
      src,
      allocate_len,
      init,
      src_offset,
      dst_offset,
      blit_len,
    ) => {
      collect_name_refs(src, bound, out)
      collect_name_refs(allocate_len, bound, out)
      collect_name_refs(init, bound, out)
      collect_name_refs(src_offset, bound, out)
      collect_name_refs(dst_offset, bound, out)
      collect_name_refs(blit_len, bound, out)
    }
    STOOwned(target) => collect_name_refs(target, bound, out)
    SBytesSubbytes(target, start, end_opt) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(start, bound, out)
      match end_opt {
        Some(end) => collect_name_refs(end, bound, out)
        None => ()
      }
    }
    SFixedArrayMake(len, init) => {
      collect_name_refs(len, bound, out)
      collect_name_refs(init, bound, out)
    }
    SUninitMake(len) => collect_name_refs(len, bound, out)
    SFixedArrayMakei(len, fun) => {
      collect_name_refs(len, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SArrayMakei(len, fun) => {
      collect_name_refs(len, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SFixedArrayFromArray(target) => collect_name_refs(target, bound, out)
    SArrayFromFixedArray(target) => collect_name_refs(target, bound, out)
    SIsEmpty(target) => collect_name_refs(target, bound, out)
    SStringToBytes(target) => collect_name_refs(target, bound, out)
    SHashMapNew(seed) => collect_name_refs(seed, bound, out)
    SHashSetNew(seed) => collect_name_refs(seed, bound, out)
    SHashMapSet(name, key, value) => {
      record(name)
      collect_name_refs(key, bound, out)
      collect_name_refs(value, bound, out)
    }
    SHashMapGet(target, key) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(key, bound, out)
    }
    SContainerRemove(name, arg) => {
      record(name)
      collect_name_refs(arg, bound, out)
    }
    SHashMapContains(target, key) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(key, bound, out)
    }
    SHashSetInsert(name, value) => {
      record(name)
      collect_name_refs(value, bound, out)
    }
    SHashSetContains(target, value) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(value, bound, out)
    }
    SHashSetAlgebra(_, target, other) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(other, bound, out)
    }
    SHashSetPredicate(_, target, other) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(other, bound, out)
    }
    SHashMapMerge(target, other) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(other, bound, out)
    }
    SContainerRetain(name, fun) => {
      record(name)
      collect_name_refs(fun, bound, out)
    }
    SHashMapUpdate(name, key, fun) => {
      record(name)
      collect_name_refs(key, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SHashMapGetOrInit(name, key, fun) => {
      record(name)
      collect_name_refs(key, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SHashMapUpdateOrDefault(name, key, default, fun) => {
      record(name)
      collect_name_refs(key, bound, out)
      collect_name_refs(default, bound, out)
      collect_name_refs(fun, bound, out)
    }
    SClear(name) => record(name)
    SHashMapGetOrDefault(target, key, default) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(key, bound, out)
      collect_name_refs(default, bound, out)
    }
    SHashMapRemoveAndGet(name, key) => {
      record(name)
      collect_name_refs(key, bound, out)
    }
    SContainerIter(name) => record(name)
    SHashMapKeys(target) => collect_name_refs(target, bound, out)
    SHashMapValues(target) => collect_name_refs(target, bound, out)
    SHashMapToArray(target) => collect_name_refs(target, bound, out)
    SHashMapFromIter(target) => collect_name_refs(target, bound, out)
    SHashMapEach(name, fun) => {
      record(name)
      collect_name_refs(fun, bound, out)
    }
    SContains(target, other) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(other, bound, out)
    }
    SSlice(target, start, end_opt) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(start, bound, out)
      match end_opt {
        Some(end) => collect_name_refs(end, bound, out)
        None => ()
      }
    }
    SRev(target) => collect_name_refs(target, bound, out)
    SRevInPlace(name) => record(name)
    SSort(name) => record(name)
    SRevInPlaceView(receiver) => collect_name_refs(receiver, bound, out)
    SSortView(receiver) => collect_name_refs(receiver, bound, out)
    SSortBy(name, cmp) => {
      record(name)
      collect_name_refs(cmp, bound, out)
    }
    SSortByView(receiver, cmp) => {
      collect_name_refs(receiver, bound, out)
      collect_name_refs(cmp, bound, out)
    }
    SSortByKey(name, map) => {
      record(name)
      collect_name_refs(map, bound, out)
    }
    SSortByKeyView(receiver, map) => {
      collect_name_refs(receiver, bound, out)
      collect_name_refs(map, bound, out)
    }
    SCopy(target) => collect_name_refs(target, bound, out)
    SContainsAll(target, other) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(other, bound, out)
    }
    SConcat(target, other) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(other, bound, out)
    }
    SArrayView(target, start_opt, end_opt) => {
      collect_name_refs(target, bound, out)
      match start_opt {
        Some(start) => collect_name_refs(start, bound, out)
        None => ()
      }
      match end_opt {
        Some(end) => collect_name_refs(end, bound, out)
        None => ()
      }
    }
    SMutArrayView(target, start_opt, end_opt) => {
      collect_name_refs(target, bound, out)
      match start_opt {
        Some(start) => collect_name_refs(start, bound, out)
        None => ()
      }
      match end_opt {
        Some(end) => collect_name_refs(end, bound, out)
        None => ()
      }
    }
    SExactView(target, start_opt, end_opt) => {
      collect_name_refs(target, bound, out)
      match start_opt {
        Some(start) => collect_name_refs(start, bound, out)
        None => ()
      }
      match end_opt {
        Some(end) => collect_name_refs(end, bound, out)
        None => ()
      }
    }
    SSubstring(target, start, end_opt) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(start, bound, out)
      match end_opt {
        Some(end) => collect_name_refs(end, bound, out)
        None => ()
      }
    }
    SStringFind(target, other) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(other, bound, out)
    }
    SGet(target, index) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(index, bound, out)
    }
    SSet(target, index, value) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(index, bound, out)
      collect_name_refs(value, bound, out)
    }
    SClosure(params, _, body) => {
      let names : Array[String] = []
      for (param_name, _) in params {
        names.push(param_name)
      }
      with_bounds(names, body)
    }
    SForEachArray(
      names,
      iterable,
      init_pairs,
      continue_pairs,
      body,
      else_opt,
      _,
    ) => {
      collect_name_refs(iterable, bound, out)
      let extended = bound.copy()
      for (name, init) in init_pairs {
        collect_name_refs(init, extended, out)
        extended.push(name)
      }
      for name in names {
        extended.push(name)
      }
      for (_, cont) in continue_pairs {
        collect_name_refs(cont, extended, out)
      }
      collect_name_refs(body, extended, out)
      match else_opt {
        Some(else_expr) => collect_name_refs(else_expr, extended, out)
        None => ()
      }
    }
    SStringSplit(target, sep) => {
      collect_name_refs(target, bound, out)
      collect_name_refs(sep, bound, out)
    }
    SStringTrim(target, chars_opt) => {
      collect_name_refs(target, bound, out)
      match chars_opt {
        Some(chars) => collect_name_refs(chars, bound, out)
        None => ()
      }
    }
    SStringCase(target, _) => collect_name_refs(target, bound, out)
    SStringCodeUnits(target) => collect_name_refs(target, bound, out)
    SStringViewIter(target) => collect_name_refs(target, bound, out)
    SStringRangeEqual(s, start, other, other_start, len) => {
      collect_name_refs(s, bound, out)
      collect_name_refs(start, bound, out)
      collect_name_refs(other, bound, out)
      collect_name_refs(other_start, bound, out)
      collect_name_refs(len, bound, out)
    }
    SForEachArray(
      names,
      iterable,
      init_pairs,
      continue_pairs,
      body,
      else_opt,
      _,
    ) => {
      collect_name_refs(iterable, bound, out)
      let extended = bound.copy()
      for (name, init) in init_pairs {
        collect_name_refs(init, extended, out)
        extended.push(name)
      }
      for name in names {
        extended.push(name)
      }
      for (_, cont) in continue_pairs {
        collect_name_refs(cont, extended, out)
      }
      collect_name_refs(body, extended, out)
      match else_opt {
        Some(else_expr) => collect_name_refs(else_expr, extended, out)
        None => ()
      }
    }
    SAssertTrue(target) => collect_name_refs(target, bound, out)
    SAssertFalse(target) => collect_name_refs(target, bound, out)
    SParseInt(target) => collect_name_refs(target, bound, out)
    SParseInt64(target) => collect_name_refs(target, bound, out)
    SParseUInt(target) => collect_name_refs(target, bound, out)
    SParseUInt64(target) => collect_name_refs(target, bound, out)
    SParseDouble(target) => collect_name_refs(target, bound, out)
    SGetenv(target) => collect_name_refs(target, bound, out)
    SSetenv(key, value) => {
      collect_name_refs(key, bound, out)
      collect_name_refs(value, bound, out)
    }
    SUnsetenv(target) => collect_name_refs(target, bound, out)
    SFileRead(target) => collect_name_refs(target, bound, out)
    SFileWrite(path, data) => {
      collect_name_refs(path, bound, out)
      collect_name_refs(data, bound, out)
    }
    SFileExists(target) => collect_name_refs(target, bound, out)
    SBreak(value_opt, _) =>
      match value_opt {
        Some(value) => collect_name_refs(value, bound, out)
        None => ()
      }
    SContinue(values, _) =>
      for value in values {
        collect_name_refs(value, bound, out)
      }
    _ => ()
  }
}

///|
/// Collect the head names of every named type in `ty`
/// (`TyNamed` / `TyNamedArgs` / `TyStruct` / `TyEnum`), plus the
/// nested type arguments. Used by `merge_dependencies` to pull in
/// types mentioned by a merged declaration's signature.
fn collect_ty_names(ty : Ty, out : Array[String]) -> Unit {
  match ty {
    TyNamed(name) | TyStruct(name) | TyEnum(name) =>
      if !out.contains(name) {
        out.push(name)
      }
    TyNamedArgs(name, args) => {
      if !out.contains(name) {
        out.push(name)
      }
      for arg in args {
        collect_ty_names(arg, out)
      }
    }
    TyArray(inner)
    | TyFixedArray(inner)
    | TyArrayView(inner)
    | TyMutArrayView(inner)
    | TySet(inner)
    | TyIter(inner) => collect_ty_names(inner, out)
    TyMap(key, value) => {
      collect_ty_names(key, out)
      collect_ty_names(value, out)
    }
    TyFn(params, ret) => {
      for param in params {
        collect_ty_names(param, out)
      }
      collect_ty_names(ret, out)
    }
    TyTuple(elements) =>
      for element in elements {
        collect_ty_names(element, out)
      }
    _ => ()
  }
}

///|
fn merge_dependencies(
  surface : ImportedSurface,
  merged : Array[SubFunc],
  merged_structs : Array[SubStruct],
  merged_enums : Array[SubEnum],
  merged_traits : Array[SubTrait],
  merged_impls : Array[SubImpl],
  merged_consts : Array[SubConstDecl],
  seen_funcs : Map[String, Bool],
  seen_consts : Map[String, Bool],
  seen_types : Map[String, Bool],
  seen_impls : Map[String, Bool],
) -> Unit {
  fn merge_func(func : SubFunc) -> Bool {
    if seen_funcs.contains(func.name) {
      false
    } else {
      seen_funcs.set(func.name, true)
      merged.push(func)
      true
    }
  }
  fn merge_const(decl : SubConstDecl) -> Bool {
    if seen_consts.contains(decl.name) {
      false
    } else {
      seen_consts.set(decl.name, true)
      merged_consts.push(decl)
      true
    }
  }
  fn merge_struct(decl : SubStruct) -> Bool {
    if seen_types.contains(decl.name) {
      false
    } else {
      seen_types.set(decl.name, true)
      merged_structs.push(decl)
      true
    }
  }
  fn merge_enum(decl : SubEnum) -> Bool {
    if seen_types.contains(decl.name) {
      false
    } else {
      seen_types.set(decl.name, true)
      merged_enums.push(decl)
      true
    }
  }
  fn merge_trait(decl : SubTrait) -> Bool {
    if seen_types.contains(decl.name) {
      false
    } else {
      seen_types.set(decl.name, true)
      merged_traits.push(decl)
      true
    }
  }
  fn self_name_of(decl : SubImpl) -> String {
    match decl.self_ty {
      TyNamed(name) => name
      TyNamedArgs(name, _) => name
      TyStruct(name) | TyEnum(name) => name
      TyTuple(_) => encode_ty_key(decl.self_ty)
      _ => ""
    }
  }
  fn merge_impl(decl : SubImpl) -> Bool {
    let key = impl_key(self_name_of(decl), decl.method)
    if seen_impls.contains(key) {
      false
    } else {
      seen_impls.set(key, true)
      merged_impls.push(decl)
      true
    }
  }
  // Impls of types pulled in by a dependency scan: an `impl` whose
  // self type and trait are both merged becomes part of the merged
  // program (mirrors the surface-level impl filter in
  // `resolve_imported_package`).
  fn merge_surface_impls(surface : ImportedSurface) -> Unit {
    for decl in surface.impls {
      let self_name = self_name_of(decl)
      let mut self_merged = false
      for candidate in merged_structs {
        if candidate.name == self_name {
          self_merged = true
        }
      }
      for candidate in merged_enums {
        if candidate.name == self_name {
          self_merged = true
        }
      }
      let mut trait_merged = false
      for candidate in merged_traits {
        if candidate.name == decl.trait_name {
          trait_merged = true
        }
      }
      if self_merged && trait_merged {
        let _ = merge_impl(decl)
      }
    }
    for nested_surface in surface.nested.values() {
      merge_surface_impls(nested_surface)
    }
  }
  // whose mangled name appears in a merged declaration's signature,
  // field, variant or method type, recursively. Bodies' value
  // references are handled by the value scan below; this covers
  // the type-only references a body cannot express (e.g. a nested
  // struct field type named in a signature).
  fn find_type(
    surface : ImportedSurface,
    name : String,
    type_queue : Array[Ty],
  ) -> Bool {
    for decl in surface.structs {
      if decl.name == name {
        if merge_struct(decl) {
          for field in decl.fields {
            type_queue.push(field.ty)
          }
        }
        return true
      }
    }
    // Non-`pub` sibling types named by a merged `pub` declaration's
    // signature or field: same on-demand rule as `find_decl`.
    for decl in surface.private_structs {
      if decl.name == name {
        if merge_struct(decl) {
          for field in decl.fields {
            type_queue.push(field.ty)
          }
        }
        return true
      }
    }
    for decl in surface.enums {
      if decl.name == name {
        if merge_enum(decl) {
          for variant in decl.variants {
            for arg_ty in variant.args {
              type_queue.push(arg_ty)
            }
          }
        }
        return true
      }
    }
    for decl in surface.private_enums {
      if decl.name == name {
        if merge_enum(decl) {
          for variant in decl.variants {
            for arg_ty in variant.args {
              type_queue.push(arg_ty)
            }
          }
        }
        return true
      }
    }
    for decl in surface.traits {
      if decl.name == name {
        if merge_trait(decl) {
          for method in decl.methods {
            for (_, param_ty) in method.params {
              type_queue.push(param_ty)
            }
            type_queue.push(method.ret)
          }
        }
        return true
      }
    }
    for nested_surface in surface.nested.values() {
      if find_type(nested_surface, name, type_queue) {
        return true
      }
    }
    false
  }
  // Worklist of declarations merged so far whose dependencies have
  // not been scanned yet. Each entry is a tag describing where its
  // references come from. Seeded with everything the surface itself
  // contributed (its own `pub` declarations, already merged by the
  // caller), plus re-exported declarations merged by
  // `merge_reexports`.
  let queue : Array[SubExpr] = []
  for func in surface.funcs {
    match func.body {
      Some(body) => queue.push(body)
      None => ()
    }
  }
  for decl in surface.impls {
    queue.push(decl.body)
  }
  // Degraded (non-foldable) `let` initializers of the surface's own
  // constants are expressions too: a private sibling helper called
  // only from an initializer must be linked as well.
  for decl in surface.consts {
    match decl.init {
      Some(init) => queue.push(init)
      None => ()
    }
  }
  // Scan the current merged tables: declarations merged by earlier
  // direct imports or by `merge_reexports` may also depend on this
  // surface's nested declarations. Only declarations whose name
  // contains `__` (imported, mangled) can reference a nested
  // declaration; the local package's own functions are extracted
  // without a prefix and reference only their own package.
  for func in merged {
    if func.name.contains("__") {
      match func.body {
        Some(body) => queue.push(body)
        None => ()
      }
    }
  }
  for decl in merged_impls {
    queue.push(decl.body)
  }
  // Look `name` up in `surface` and, recursively, in every nested
  // surface. Returns true when a declaration was newly merged
  // (its body, if any, is queued for the same scan). A declaration
  // already merged (seen_*) still counts as found, so the caller
  // does not need to distinguish "already there" from "not here".
  fn find_decl(surface : ImportedSurface, name : String) -> Bool {
    for func in surface.funcs {
      if func.name == name {
        if merge_func(func) {
          match func.body {
            Some(body) => queue.push(body)
            None => ()
          }
        }
        return true
      }
    }
    // Non-`pub` siblings of this package: merged only when a merged
    // body references them (an imported `pub` function calling a
    // private helper). Their own bodies are queued, so chains of
    // private helpers link transitively.
    for func in surface.private_funcs {
      if func.name == name {
        if merge_func(func) {
          match func.body {
            Some(body) => queue.push(body)
            None => ()
          }
        }
        return true
      }
    }
    for decl in surface.consts {
      if decl.name == name {
        let _ = merge_const(decl)
        match decl.init {
          Some(init) => queue.push(init)
          None => ()
        }
        return true
      }
    }
    for decl in surface.private_consts {
      if decl.name == name {
        let _ = merge_const(decl)
        match decl.init {
          Some(init) => queue.push(init)
          None => ()
        }
        return true
      }
    }
    for decl in surface.structs {
      if decl.name == name {
        let _ = merge_struct(decl)
        return true
      }
    }
    for decl in surface.private_structs {
      if decl.name == name {
        let _ = merge_struct(decl)
        return true
      }
    }
    // A variant head (`alias__Variant` from an `SEnumConstr` /
    // `SPConstr` in a merged body) names the enum that declares it,
    // under the same on-demand rule as a type name.
    for decl in surface.enums {
      if enum_declares_variant(decl, name) {
        let _ = merge_enum(decl)
        return true
      }
    }
    for decl in surface.private_enums {
      if enum_declares_variant(decl, name) {
        let _ = merge_enum(decl)
        return true
      }
    }
    for decl in surface.enums {
      if decl.name == name {
        let _ = merge_enum(decl)
        return true
      }
    }
    for decl in surface.private_enums {
      if decl.name == name {
        let _ = merge_enum(decl)
        return true
      }
    }
    for decl in surface.traits {
      if decl.name == name {
        let _ = merge_trait(decl)
        return true
      }
    }
    // A `pub using` re-export of this surface resolves to a nested
    // declaration under its original mangled name; follow it so a
    // body referencing the re-exported name links the declaration.
    // (The nested lookup below finds and merges it; a plain
    // `using` binding of this surface has no re-export entry, but
    // the mangled name is already the nested declaration's name,
    // so the nested lookup finds it directly.)
    for (_, target) in surface.reexported_funcs {
      if target == name {
        for nested_surface in surface.nested.values() {
          if find_decl(nested_surface, name) {
            return true
          }
        }
        return false
      }
    }
    for (_, target) in surface.reexported_consts {
      if target == name {
        for nested_surface in surface.nested.values() {
          if find_decl(nested_surface, name) {
            return true
          }
        }
        return false
      }
    }
    for (_, target) in surface.reexported_types {
      if target == name {
        for nested_surface in surface.nested.values() {
          if find_decl(nested_surface, name) {
            return true
          }
        }
        return false
      }
    }
    for nested_surface in surface.nested.values() {
      if find_decl(nested_surface, name) {
        return true
      }
    }
    false
  }
  let mut index = 0
  while index < queue.length() {
    let expr = queue[index]
    index = index + 1
    let refs : Array[String] = []
    collect_name_refs(expr, [], refs)
    for name in refs {
      // Not a declaration of this surface subtree (a local variable,
      // a same-package function, or a builtin): leave it to
      // typecheck.
      let _ = find_decl(surface, name)
    }
  }
  // Types referenced by merged declarations' signatures: pull in
  // struct/enum/trait declarations of the surface subtree whose
  // mangled name appears in a signature or field/variant type.
  // (Bodies already reference values; types in bodies surface via
  // `SStructLit` type names, which are resolved at typecheck, so a
  // signature scan plus a struct/enum field scan covers the cases
  // the value scan misses.)
  let type_queue : Array[Ty] = []
  for func in merged {
    if func.name.contains("__") {
      for (_, param_ty) in func.params {
        type_queue.push(param_ty)
      }
      type_queue.push(func.ret)
      for (_, trait_name) in func.constraints {
        type_queue.push(TyNamed(trait_name))
      }
    }
  }
  for decl in merged_impls {
    type_queue.push(decl.self_ty)
    type_queue.push(TyNamed(decl.trait_name))
    for (_, param_ty) in decl.params {
      type_queue.push(param_ty)
    }
    type_queue.push(decl.ret)
  }
  let mut type_index = 0
  while type_index < type_queue.length() {
    let ty = type_queue[type_index]
    type_index = type_index + 1
    let names : Array[String] = []
    collect_ty_names(ty, names)
    for name in names {
      let _ = find_type(surface, name, type_queue)
    }
  }
  // `impl`s whose self type and trait were pulled in by the scans
  // above (e.g. a nested type used in a merged signature) join the
  // merged program too.
  merge_surface_impls(surface)
}

///|
/// Typecheck `program` together with the imported packages given by
/// `import_sources` (module path -> source text). Each imported
/// package's `pub fn`s are merged into the same table under mangled
/// names (`<alias>__<name>`), so the importing package's qualified
/// `@alias.name(...)` and `using`-bound calls resolve against them
/// and monomorphized instances keep the alias prefix. `pub struct`
/// / `pub enum` declarations are merged the same way: extracted
/// under the import alias, so their names (and every reference to
/// them inside the imported package) become `alias__Name`, and
/// layout ids / drop helpers fall out of the merged declaration
/// order. `pub trait`s and every `impl` for a merged type are
/// merged too (the `impl`'s self type and trait name are already
/// prefixed at extraction), so imported types can carry their own
/// methods and the importing package can `impl` a local trait for
/// an imported type. `pub` top-level constants are merged the same
/// way and fold to their initializer literal at each use site.
/// Non-`pub` declarations are skipped, exactly like non-`pub`
/// functions: references to them resolve to unknown mangled names
/// and are rejected at the use site. Nested imports are resolved
/// bottom-up (`resolve_imported_package`): an imported package may
/// itself import, and its functions/constants may use those
/// imports, but nested symbols are NOT transitively visible to the
/// importer — only symbols re-exported with `pub using` are. Effects
/// are still rejected.

///|
/// Rewrite re-export alias names (`<alias>__<local>`) to the nested
/// mangled declaration names they re-export, in every body of a
/// function of the *importing* package. Extraction rewrote a
/// `using @alias { name }` binding (and a qualified `@alias.name`)
/// to `<alias>__name` before any surface existed; when `name` is a
/// `pub using` re-export, the declaration is merged under the
/// nested package's mangled name (e.g. `inner__inner_add`), not
/// under `<alias>__name`, so the name must be fixed up here, once
/// the surfaces are known. Only names not shadowed by a local binder
/// are rewritten (a parameter or `let` named like a mangled name is
/// impossible, but the binder tracking mirrors `collect_name_refs`
/// for safety). Type names are handled separately: they are
/// rewritten by `rewrite_ty_reexports` on the same table.
fn rewrite_reexport_refs(
  expr : SubExpr,
  bound : Array[String],
  table : Map[String, String],
) -> SubExpr {
  fn rewrite_name(name : String) -> String {
    if bound.contains(name) {
      name
    } else {
      table.get(name).unwrap_or(name)
    }
  }
  fn rewrite_each(exprs : Array[SubExpr]) -> Array[SubExpr] {
    let out : Array[SubExpr] = []
    for element in exprs {
      out.push(rewrite_reexport_refs(element, bound, table))
    }
    out
  }
  fn with_bound(name : String, body : SubExpr) -> SubExpr {
    let extended = bound.copy()
    extended.push(name)
    rewrite_reexport_refs(body, extended, table)
  }
  fn with_bounds(names : Array[String], body : SubExpr) -> SubExpr {
    let extended = bound.copy()
    for name in names {
      extended.push(name)
    }
    rewrite_reexport_refs(body, extended, table)
  }
  match expr {
    SVar(name) => SVar(rewrite_name(name))
    SListComp(names, iterable, guard_opt, body) => {
      let extended = bound.copy()
      for name in names {
        extended.push(name)
      }
      let body_bound = match guard_opt {
        Some(GIs(_, pattern)) => {
          let pat_bound = extended.copy()
          collect_pattern_bindings(pattern, pat_bound)
          pat_bound
        }
        _ => extended
      }
      let new_guard = match guard_opt {
        None => None
        Some(GBool(guard_expr)) =>
          Some(GBool(rewrite_reexport_refs(guard_expr, extended, table)))
        Some(GIs(scrutinee, pattern)) =>
          Some(GIs(rewrite_reexport_refs(scrutinee, extended, table), pattern))
      }
      SListComp(
        names,
        rewrite_reexport_refs(iterable, bound, table),
        new_guard,
        rewrite_reexport_refs(body, body_bound, table),
      )
    }
    SCall(name, arguments) => SCall(rewrite_name(name), rewrite_each(arguments))
    STraitStaticCall(trait_name, method, arguments) =>
      STraitStaticCall(trait_name, method, rewrite_each(arguments))
    SLabelledCall(name, positional, labelled) =>
      SLabelledCall(
        rewrite_name(name),
        rewrite_each(positional),
        labelled.map(fn(triple) {
          (triple.0, rewrite_reexport_refs(triple.1, bound, table), triple.2)
        }),
      )
    SCallExpr(callee, arguments) =>
      SCallExpr(
        rewrite_reexport_refs(callee, bound, table),
        rewrite_each(arguments),
      )
    SBin(op, lhs, rhs) =>
      SBin(
        op,
        rewrite_reexport_refs(lhs, bound, table),
        rewrite_reexport_refs(rhs, bound, table),
      )
    SUn(op, operand) => SUn(op, rewrite_reexport_refs(operand, bound, table))
    SLet(name, ann, rhs, body) =>
      SLet(
        name,
        ann,
        rewrite_reexport_refs(rhs, bound, table),
        with_bound(name, body),
      )
    SLetMut(name, ty, rhs, body) =>
      SLetMut(
        name,
        ty,
        rewrite_reexport_refs(rhs, bound, table),
        with_bound(name, body),
      )
    SLetDiscard(rhs, body) =>
      SLetDiscard(
        rewrite_reexport_refs(rhs, bound, table),
        rewrite_reexport_refs(body, bound, table),
      )
    SLetPattern(pattern, rhs, body) => {
      let extended = bound.copy()
      collect_pattern_bindings(pattern, extended)
      SLetPattern(
        pattern,
        rewrite_reexport_refs(rhs, bound, table),
        rewrite_reexport_refs(body, extended, table),
      )
    }
    SIf(cond, then_expr, else_opt) =>
      SIf(
        rewrite_reexport_refs(cond, bound, table),
        rewrite_reexport_refs(then_expr, bound, table),
        match else_opt {
          Some(else_expr) =>
            Some(rewrite_reexport_refs(else_expr, bound, table))
          None => None
        },
      )
    SMatch(scrutinee, cases) => {
      let new_cases : Array[SubMatchCase] = []
      for case_ in cases {
        let extended = bound.copy()
        collect_pattern_bindings(case_.pattern, extended)
        new_cases.push({
          pattern: case_.pattern,
          guard_: match case_.guard_ {
            Some(g) => Some(rewrite_reexport_refs(g, extended, table))
            None => None
          },
          body: rewrite_reexport_refs(case_.body, extended, table),
        })
      }
      SMatch(rewrite_reexport_refs(scrutinee, bound, table), new_cases)
    }
    SReturn(value_opt) =>
      SReturn(
        match value_opt {
          Some(value) => Some(rewrite_reexport_refs(value, bound, table))
          None => None
        },
      )
    SSeq(exprs, last_expr) =>
      SSeq(rewrite_each(exprs), rewrite_reexport_refs(last_expr, bound, table))
    SWhile(cond, body, else_opt, label) =>
      SWhile(
        rewrite_reexport_refs(cond, bound, table),
        rewrite_reexport_refs(body, bound, table),
        match else_opt {
          Some(else_expr) =>
            Some(rewrite_reexport_refs(else_expr, bound, table))
          None => None
        },
        label,
      )
    SFor(binders, cond_opt, steps, body, else_opt, label, is_iterator) => {
      let extended = bound.copy()
      let binder_pairs : Array[(String, SubExpr)] = []
      for (name, init) in binders {
        binder_pairs.push((name, rewrite_reexport_refs(init, extended, table)))
        extended.push(name)
      }
      let step_pairs : Array[(String, SubExpr)] = []
      for (name, step) in steps {
        step_pairs.push((name, rewrite_reexport_refs(step, extended, table)))
      }
      SFor(
        binder_pairs,
        match cond_opt {
          Some(cond) => Some(rewrite_reexport_refs(cond, extended, table))
          None => None
        },
        step_pairs,
        rewrite_reexport_refs(body, extended, table),
        match else_opt {
          Some(else_expr) =>
            Some(rewrite_reexport_refs(else_expr, extended, table))
          None => None
        },
        label,
        is_iterator,
      )
    }
    SForEach(name, lo, hi, body, else_opt, label, inclusive, reverse) => {
      let extended = bound.copy()
      extended.push(name)
      SForEach(
        name,
        rewrite_reexport_refs(lo, bound, table),
        rewrite_reexport_refs(hi, bound, table),
        rewrite_reexport_refs(body, extended, table),
        match else_opt {
          Some(else_expr) =>
            Some(rewrite_reexport_refs(else_expr, bound, table))
          None => None
        },
        label,
        inclusive,
        reverse,
      )
    }
    SAssign(name, rhs, aug) =>
      SAssign(rewrite_name(name), rewrite_reexport_refs(rhs, bound, table), aug)
    SLabelledBlock(label, body) =>
      SLabelledBlock(label, rewrite_reexport_refs(body, bound, table))
    SForEachArray(
      names,
      iterable,
      init_pairs,
      continue_pairs,
      body,
      else_opt,
      label,
    ) => {
      let extended = bound.copy()
      let init_out : Array[(String, SubExpr)] = []
      for (name, init) in init_pairs {
        init_out.push((name, rewrite_reexport_refs(init, extended, table)))
        extended.push(name)
      }
      for name in names {
        extended.push(name)
      }
      let continue_out : Array[(String, SubExpr)] = []
      for (name, cont) in continue_pairs {
        continue_out.push((name, rewrite_reexport_refs(cont, extended, table)))
      }
      SForEachArray(
        names,
        rewrite_reexport_refs(iterable, bound, table),
        init_out,
        continue_out,
        rewrite_reexport_refs(body, extended, table),
        match else_opt {
          Some(else_expr) =>
            Some(rewrite_reexport_refs(else_expr, extended, table))
          None => None
        },
        label,
      )
    }
    SArrayLit(elements) => SArrayLit(rewrite_each(elements))
    SIndexGet(array, index) =>
      SIndexGet(
        rewrite_reexport_refs(array, bound, table),
        rewrite_reexport_refs(index, bound, table),
      )
    SIndexSet(array, index, value, aug) =>
      SIndexSet(
        rewrite_reexport_refs(array, bound, table),
        rewrite_reexport_refs(index, bound, table),
        rewrite_reexport_refs(value, bound, table),
        aug,
      )
    SLength(target) => SLength(rewrite_reexport_refs(target, bound, table))
    SPush(target, value) =>
      SPush(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(value, bound, table),
      )
    SAppend(target, other) =>
      SAppend(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(other, bound, table),
      )
    SMap(target, fun) =>
      SMap(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SGet(target, index) =>
      SGet(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(index, bound, table),
      )
    SByteConv(target) => SByteConv(rewrite_reexport_refs(target, bound, table))
    SLNot(target) => SLNot(rewrite_reexport_refs(target, bound, table))
    SCharFromInt(target) =>
      SCharFromInt(rewrite_reexport_refs(target, bound, table))
    SCharToInt(target) =>
      SCharToInt(rewrite_reexport_refs(target, bound, table))
    SCharToUInt(target) =>
      SCharToUInt(rewrite_reexport_refs(target, bound, table))
    SBytesMake(len, init) =>
      SBytesMake(
        rewrite_reexport_refs(len, bound, table),
        rewrite_reexport_refs(init, bound, table),
      )
    SBytesFromArray(target) =>
      SBytesFromArray(rewrite_reexport_refs(target, bound, table))
    SBytesMakei(len, fun) =>
      SBytesMakei(
        rewrite_reexport_refs(len, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SGetView(target, start_opt, end_opt) =>
      SGetView(
        rewrite_reexport_refs(target, bound, table),
        match start_opt {
          Some(s) => Some(rewrite_reexport_refs(s, bound, table))
          None => None
        },
        match end_opt {
          Some(e) => Some(rewrite_reexport_refs(e, bound, table))
          None => None
        },
      )
    SClampedView(target, start_opt, end_opt) =>
      SClampedView(
        rewrite_reexport_refs(target, bound, table),
        match start_opt {
          Some(s) => Some(rewrite_reexport_refs(s, bound, table))
          None => None
        },
        match end_opt {
          Some(e) => Some(rewrite_reexport_refs(e, bound, table))
          None => None
        },
      )
    SStartOffset(target) =>
      SStartOffset(rewrite_reexport_refs(target, bound, table))
    SUnsafeGet(target, index) =>
      SUnsafeGet(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(index, bound, table),
      )
    SUnsafeSet(target, index, value) =>
      SUnsafeSet(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(index, bound, table),
        rewrite_reexport_refs(value, bound, table),
      )
    SUnsafeView(target, start, end) =>
      SUnsafeView(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(start, bound, table),
        rewrite_reexport_refs(end, bound, table),
      )
    SUnsafeMutView(target, start, end) =>
      SUnsafeMutView(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(start, bound, table),
        rewrite_reexport_refs(end, bound, table),
      )
    SBytesRangeEqual(target, start, other, other_start, len) =>
      SBytesRangeEqual(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(start, bound, table),
        rewrite_reexport_refs(other, bound, table),
        rewrite_reexport_refs(other_start, bound, table),
        rewrite_reexport_refs(len, bound, table),
      )
    SBytesReadInt(target, index, kind) =>
      SBytesReadInt(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(index, bound, table),
        kind,
      )
    SV128(intrinsic, arg_exprs) => {
      let rewritten : Array[SubExpr] = []
      for arg_expr in arg_exprs {
        rewritten.push(rewrite_reexport_refs(arg_expr, bound, table))
      }
      SV128(intrinsic, rewritten)
    }
    SPrim(name, arg_exprs) => {
      let rewritten : Array[SubExpr] = []
      for arg_expr in arg_exprs {
        rewritten.push(rewrite_reexport_refs(arg_expr, bound, table))
      }
      SPrim(name, rewritten)
    }
    SBytesWriteInt(target, index, value, kind) =>
      SBytesWriteInt(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(index, bound, table),
        rewrite_reexport_refs(value, bound, table),
        kind,
      )
    SBlitFromArray(target, source, dst_offset_opt) =>
      SBlitFromArray(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(source, bound, table),
        match dst_offset_opt {
          Some(d) => Some(rewrite_reexport_refs(d, bound, table))
          None => None
        },
      )
    SFixedArrayFill(target, start, value, len) =>
      SFixedArrayFill(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(start, bound, table),
        rewrite_reexport_refs(value, bound, table),
        rewrite_reexport_refs(len, bound, table),
      )
    SIsSorted(target_expr) =>
      SIsSorted(rewrite_reexport_refs(target_expr, bound, table))
    SFixedArrayCopy(dst, dst_offset, src, src_offset, len) =>
      SFixedArrayCopy(
        rewrite_reexport_refs(dst, bound, table),
        rewrite_reexport_refs(dst_offset, bound, table),
        rewrite_reexport_refs(src, bound, table),
        rewrite_reexport_refs(src_offset, bound, table),
        rewrite_reexport_refs(len, bound, table),
      )
    SUninitMakeWithBlit(src, allocate_len, src_offset, dst_offset, blit_len) =>
      SUninitMakeWithBlit(
        rewrite_reexport_refs(src, bound, table),
        rewrite_reexport_refs(allocate_len, bound, table),
        rewrite_reexport_refs(src_offset, bound, table),
        rewrite_reexport_refs(dst_offset, bound, table),
        rewrite_reexport_refs(blit_len, bound, table),
      )
    SUninitMakeAndBlit(src, allocate_len, len, src_offset, dst_offset) =>
      SUninitMakeAndBlit(
        rewrite_reexport_refs(src, bound, table),
        rewrite_reexport_refs(allocate_len, bound, table),
        rewrite_reexport_refs(len, bound, table),
        rewrite_reexport_refs(src_offset, bound, table),
        rewrite_reexport_refs(dst_offset, bound, table),
      )
    SUninitMakeWithInitBlit(
      src,
      allocate_len,
      init,
      src_offset,
      dst_offset,
      blit_len,
    ) =>
      SUninitMakeWithInitBlit(
        rewrite_reexport_refs(src, bound, table),
        rewrite_reexport_refs(allocate_len, bound, table),
        rewrite_reexport_refs(init, bound, table),
        rewrite_reexport_refs(src_offset, bound, table),
        rewrite_reexport_refs(dst_offset, bound, table),
        rewrite_reexport_refs(blit_len, bound, table),
      )
    STOOwned(target) => STOOwned(rewrite_reexport_refs(target, bound, table))
    SBytesSubbytes(target, start, end_opt) =>
      SBytesSubbytes(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(start, bound, table),
        match end_opt {
          Some(e) => Some(rewrite_reexport_refs(e, bound, table))
          None => None
        },
      )
    SFixedArrayMake(len, init) =>
      SFixedArrayMake(
        rewrite_reexport_refs(len, bound, table),
        rewrite_reexport_refs(init, bound, table),
      )
    SUninitMake(len) => SUninitMake(rewrite_reexport_refs(len, bound, table))
    SFixedArrayMakei(len, fun) =>
      SFixedArrayMakei(
        rewrite_reexport_refs(len, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SArrayMakei(len, fun) =>
      SArrayMakei(
        rewrite_reexport_refs(len, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SFixedArrayFromArray(target) =>
      SFixedArrayFromArray(rewrite_reexport_refs(target, bound, table))
    SArrayFromFixedArray(target) =>
      SArrayFromFixedArray(rewrite_reexport_refs(target, bound, table))
    SIsEmpty(target) => SIsEmpty(rewrite_reexport_refs(target, bound, table))
    SStringToBytes(target) =>
      SStringToBytes(rewrite_reexport_refs(target, bound, table))
    SHashMapNew(seed) => SHashMapNew(rewrite_reexport_refs(seed, bound, table))
    SHashSetNew(seed) => SHashSetNew(rewrite_reexport_refs(seed, bound, table))
    SHashMapSet(name, key, value) =>
      SHashMapSet(
        rewrite_name(name),
        rewrite_reexport_refs(key, bound, table),
        rewrite_reexport_refs(value, bound, table),
      )
    SHashMapGet(target, key) =>
      SHashMapGet(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(key, bound, table),
      )
    SContainerRemove(name, arg) =>
      SContainerRemove(
        rewrite_name(name),
        rewrite_reexport_refs(arg, bound, table),
      )
    SHashMapContains(target, key) =>
      SHashMapContains(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(key, bound, table),
      )
    SHashSetInsert(name, value) =>
      SHashSetInsert(
        rewrite_name(name),
        rewrite_reexport_refs(value, bound, table),
      )
    SHashSetContains(target, value) =>
      SHashSetContains(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(value, bound, table),
      )
    SHashSetAlgebra(op, target, other) =>
      SHashSetAlgebra(
        op,
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(other, bound, table),
      )
    SHashSetPredicate(op, target, other) =>
      SHashSetPredicate(
        op,
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(other, bound, table),
      )
    SHashMapMerge(target, other) =>
      SHashMapMerge(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(other, bound, table),
      )
    SContainerRetain(name, fun) =>
      SContainerRetain(
        rewrite_name(name),
        rewrite_reexport_refs(fun, bound, table),
      )
    SHashMapUpdate(name, key, fun) =>
      SHashMapUpdate(
        rewrite_name(name),
        rewrite_reexport_refs(key, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SHashMapGetOrInit(name, key, fun) =>
      SHashMapGetOrInit(
        rewrite_name(name),
        rewrite_reexport_refs(key, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SHashMapUpdateOrDefault(name, key, default, fun) =>
      SHashMapUpdateOrDefault(
        rewrite_name(name),
        rewrite_reexport_refs(key, bound, table),
        rewrite_reexport_refs(default, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SClear(name) => SClear(rewrite_name(name))
    SHashMapGetOrDefault(target, key, default) =>
      SHashMapGetOrDefault(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(key, bound, table),
        rewrite_reexport_refs(default, bound, table),
      )
    SHashMapRemoveAndGet(name, key) =>
      SHashMapRemoveAndGet(
        rewrite_name(name),
        rewrite_reexport_refs(key, bound, table),
      )
    SContainerIter(name) => SContainerIter(rewrite_name(name))
    SHashMapKeys(target) =>
      SHashMapKeys(rewrite_reexport_refs(target, bound, table))
    SHashMapValues(target) =>
      SHashMapValues(rewrite_reexport_refs(target, bound, table))
    SHashMapToArray(target) =>
      SHashMapToArray(rewrite_reexport_refs(target, bound, table))
    SHashMapFromIter(target) =>
      SHashMapFromIter(rewrite_reexport_refs(target, bound, table))
    SHashMapEach(name, fun) =>
      SHashMapEach(rewrite_name(name), rewrite_reexport_refs(fun, bound, table))
    SHashMapFilter(target, fun) =>
      SHashMapFilter(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SContains(target, other) =>
      SContains(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(other, bound, table),
      )
    SSlice(target, start, end_opt) =>
      SSlice(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(start, bound, table),
        match end_opt {
          Some(e) => Some(rewrite_reexport_refs(e, bound, table))
          None => None
        },
      )
    SRev(target) => SRev(rewrite_reexport_refs(target, bound, table))
    SRevInPlace(name) => SRevInPlace(rewrite_name(name))
    SSort(name) => SSort(rewrite_name(name))
    SRevInPlaceView(receiver) =>
      SRevInPlaceView(rewrite_reexport_refs(receiver, bound, table))
    SSortView(receiver) =>
      SSortView(rewrite_reexport_refs(receiver, bound, table))
    SSortBy(name, cmp) =>
      SSortBy(rewrite_name(name), rewrite_reexport_refs(cmp, bound, table))
    SSortByView(receiver, cmp) =>
      SSortByView(
        rewrite_reexport_refs(receiver, bound, table),
        rewrite_reexport_refs(cmp, bound, table),
      )
    SSortByKey(name, map) =>
      SSortByKey(rewrite_name(name), rewrite_reexport_refs(map, bound, table))
    SSortByKeyView(receiver, map) =>
      SSortByKeyView(
        rewrite_reexport_refs(receiver, bound, table),
        rewrite_reexport_refs(map, bound, table),
      )
    SCopy(target) => SCopy(rewrite_reexport_refs(target, bound, table))
    SContainsAll(target, other) =>
      SContainsAll(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(other, bound, table),
      )
    SConcat(target, other) =>
      SConcat(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(other, bound, table),
      )
    SArrayView(target, start_opt, end_opt) =>
      SArrayView(
        rewrite_reexport_refs(target, bound, table),
        match start_opt {
          Some(s) => Some(rewrite_reexport_refs(s, bound, table))
          None => None
        },
        match end_opt {
          Some(e) => Some(rewrite_reexport_refs(e, bound, table))
          None => None
        },
      )
    SMutArrayView(target, start_opt, end_opt) =>
      SMutArrayView(
        rewrite_reexport_refs(target, bound, table),
        match start_opt {
          Some(s) => Some(rewrite_reexport_refs(s, bound, table))
          None => None
        },
        match end_opt {
          Some(e) => Some(rewrite_reexport_refs(e, bound, table))
          None => None
        },
      )
    SExactView(target, start_opt, end_opt) =>
      SExactView(
        rewrite_reexport_refs(target, bound, table),
        match start_opt {
          Some(s) => Some(rewrite_reexport_refs(s, bound, table))
          None => None
        },
        match end_opt {
          Some(e) => Some(rewrite_reexport_refs(e, bound, table))
          None => None
        },
      )
    SSubstring(target, start, end_opt) =>
      SSubstring(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(start, bound, table),
        match end_opt {
          Some(e) => Some(rewrite_reexport_refs(e, bound, table))
          None => None
        },
      )
    SStringFind(target, other) =>
      SStringFind(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(other, bound, table),
      )
    SGet(target, index) =>
      SGet(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(index, bound, table),
      )
    SSet(target, index, value) =>
      SSet(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(index, bound, table),
        rewrite_reexport_refs(value, bound, table),
      )
    SIter(target) => SIter(rewrite_reexport_refs(target, bound, table))
    SIterConstr(size_hint, next) =>
      SIterConstr(
        match size_hint {
          Some(hint) => Some(rewrite_reexport_refs(hint, bound, table))
          None => None
        },
        rewrite_reexport_refs(next, bound, table),
      )
    SAscribe(expr, ty) =>
      SAscribe(rewrite_reexport_refs(expr, bound, table), ty)
    SIterRev(target) => SIterRev(rewrite_reexport_refs(target, bound, table))
    SIter2(target) => SIter2(rewrite_reexport_refs(target, bound, table))
    SRange(lo, hi, reverse, inclusive) =>
      SRange(
        rewrite_reexport_refs(lo, bound, table),
        rewrite_reexport_refs(hi, bound, table),
        reverse,
        inclusive,
      )
    SIterMap(target, fun) =>
      SIterMap(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SIterFilter(target, fun) =>
      SIterFilter(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SIterTake(target, count) =>
      SIterTake(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(count, bound, table),
      )
    SIterDrop(target, count) =>
      SIterDrop(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(count, bound, table),
      )
    SIterZip(target, other) =>
      SIterZip(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(other, bound, table),
      )
    SIterConcat(target, other) =>
      SIterConcat(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(other, bound, table),
      )
    SIterFindFirst(target, fun) =>
      SIterFindFirst(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SIterAny(target, fun) =>
      SIterAny(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SIterAll(target, fun) =>
      SIterAll(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SIterFold(target, init, fun) =>
      SIterFold(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(init, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SIterTakeWhile(target, fun) =>
      SIterTakeWhile(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SIterDropWhile(target, fun) =>
      SIterDropWhile(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SIterFilterMap(target, fun) =>
      SIterFilterMap(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SIterFlatMap(target, fun) =>
      SIterFlatMap(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SIterMapWhile(target, fun) =>
      SIterMapWhile(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SIterCollect(target) =>
      SIterCollect(rewrite_reexport_refs(target, bound, table))
    SIterCount(target) =>
      SIterCount(rewrite_reexport_refs(target, bound, table))
    SIterNext(target) => SIterNext(rewrite_reexport_refs(target, bound, table))
    SIterEach(target, fun) =>
      SIterEach(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(fun, bound, table),
      )
    SMethodCall(receiver, method, arguments, labelled) =>
      SMethodCall(
        rewrite_reexport_refs(receiver, bound, table),
        method,
        rewrite_each(arguments),
        labelled.map(fn(triple) {
          (triple.0, rewrite_reexport_refs(triple.1, bound, table), triple.2)
        }),
      )
    SStructLit(name, fields) => {
      let new_fields : Array[(String, SubExpr)] = []
      for (field_name, field_expr) in fields {
        new_fields.push(
          (field_name, rewrite_reexport_refs(field_expr, bound, table)),
        )
      }
      SStructLit(name, new_fields)
    }
    SAnonRecordLit(fields, loc) => {
      let new_fields : Array[(String, SubExpr)] = []
      for (field_name, field_expr) in fields {
        new_fields.push(
          (field_name, rewrite_reexport_refs(field_expr, bound, table)),
        )
      }
      SAnonRecordLit(new_fields, loc)
    }
    SField(receiver, field) =>
      SField(rewrite_reexport_refs(receiver, bound, table), field)
    SFieldSet(receiver, field, value, aug) =>
      SFieldSet(
        rewrite_reexport_refs(receiver, bound, table),
        field,
        rewrite_reexport_refs(value, bound, table),
        aug,
      )
    SEnumConstr(name, arguments) => SEnumConstr(name, rewrite_each(arguments))
    STupleLit(elements) => STupleLit(rewrite_each(elements))
    STupleField(receiver, index) =>
      STupleField(rewrite_reexport_refs(receiver, bound, table), index)
    SRaise(effect, op, args) => SRaise(effect, op, rewrite_each(args))
    SHandle(body, effect, clauses) => {
      let new_clauses : Array[SubHandlerClause] = []
      for clause in clauses {
        new_clauses.push({
          op: clause.op,
          binders: clause.binders,
          body: rewrite_reexport_refs(clause.body, bound, table),
        })
      }
      SHandle(rewrite_reexport_refs(body, bound, table), effect, new_clauses)
    }
    SUserRaise(value) => SUserRaise(rewrite_reexport_refs(value, bound, table))
    STry(body, cases) => {
      let new_cases : Array[SubMatchCase] = []
      for case_ in cases {
        new_cases.push({
          pattern: case_.pattern,
          guard_: match case_.guard_ {
            Some(g) => Some(rewrite_reexport_refs(g, bound, table))
            None => None
          },
          body: rewrite_reexport_refs(case_.body, bound, table),
        })
      }
      STry(rewrite_reexport_refs(body, bound, table), new_cases)
    }
    SResume(value_opt) =>
      SResume(
        match value_opt {
          Some(value) => Some(rewrite_reexport_refs(value, bound, table))
          None => None
        },
      )
    SToString(target) => SToString(rewrite_reexport_refs(target, bound, table))
    SToStringRadix(target, radix) =>
      SToStringRadix(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(radix, bound, table),
      )
    SPrint(target, is_println) =>
      SPrint(rewrite_reexport_refs(target, bound, table), is_println)
    SAssertEq(lhs, rhs) =>
      SAssertEq(
        rewrite_reexport_refs(lhs, bound, table),
        rewrite_reexport_refs(rhs, bound, table),
      )
    SAssertTrue(target) =>
      SAssertTrue(rewrite_reexport_refs(target, bound, table))
    SAssertFalse(target) =>
      SAssertFalse(rewrite_reexport_refs(target, bound, table))
    SParseInt(target) => SParseInt(rewrite_reexport_refs(target, bound, table))
    SParseInt64(target) =>
      SParseInt64(rewrite_reexport_refs(target, bound, table))
    SParseUInt(target) =>
      SParseUInt(rewrite_reexport_refs(target, bound, table))
    SParseUInt64(target) =>
      SParseUInt64(rewrite_reexport_refs(target, bound, table))
    SParseDouble(target) =>
      SParseDouble(rewrite_reexport_refs(target, bound, table))
    SGetenv(target) => SGetenv(rewrite_reexport_refs(target, bound, table))
    SSetenv(key, value) =>
      SSetenv(
        rewrite_reexport_refs(key, bound, table),
        rewrite_reexport_refs(value, bound, table),
      )
    SUnsetenv(target) => SUnsetenv(rewrite_reexport_refs(target, bound, table))
    SFileRead(target) => SFileRead(rewrite_reexport_refs(target, bound, table))
    SFileWrite(path, data) =>
      SFileWrite(
        rewrite_reexport_refs(path, bound, table),
        rewrite_reexport_refs(data, bound, table),
      )
    SFileExists(target) =>
      SFileExists(rewrite_reexport_refs(target, bound, table))
    SStringSplit(target, sep) =>
      SStringSplit(
        rewrite_reexport_refs(target, bound, table),
        rewrite_reexport_refs(sep, bound, table),
      )
    SStringTrim(target, chars_opt) =>
      SStringTrim(
        rewrite_reexport_refs(target, bound, table),
        match chars_opt {
          Some(c) => Some(rewrite_reexport_refs(c, bound, table))
          None => None
        },
      )
    SStringCase(target, flag) =>
      SStringCase(rewrite_reexport_refs(target, bound, table), flag)
    SStringCodeUnits(target) =>
      SStringCodeUnits(rewrite_reexport_refs(target, bound, table))
    SStringViewIter(target) =>
      SStringViewIter(rewrite_reexport_refs(target, bound, table))
    SStringRangeEqual(s, start, other, other_start, len) =>
      SStringRangeEqual(
        rewrite_reexport_refs(s, bound, table),
        rewrite_reexport_refs(start, bound, table),
        rewrite_reexport_refs(other, bound, table),
        rewrite_reexport_refs(other_start, bound, table),
        rewrite_reexport_refs(len, bound, table),
      )
    _ => expr
  }
}

///|
/// Rewrite re-export alias names in a type (`TyNamed` / `TyNamedArgs`
/// / `TyStruct` / `TyEnum` heads) through the same table used by
/// `rewrite_reexport_refs`. The extraction-time rewrite of
/// `using @alias { type T }` and `@alias.T` produces
/// `<alias>__T`; a `pub using` re-export merges the declaration under
/// the nested mangled name instead.

///|
/// Rewrite the variant spellings extraction left bare for the
/// importing package into the mangled variant names of the
/// imported packages. `variant_aliases` maps a local alias — a
/// `using @pkg { Variant as Alias }` binding's local name, or the
/// bare target name when the `using` was unrenamed — to the
/// mangled `pkg__Variant`; `qualified_variants` is the set of
/// mangled names (`pkg__Variant`) that are `pub` enum variants of
/// an imported package, so a `@pkg.Variant` reference extracted
/// as `SVar(pkg__Variant)` (a zero-argument constructor kept
/// ambiguous with a qualified constant until the surface was
/// known) becomes an `SEnumConstr`. `reexported_variant_forms`
/// maps a direct alias form (`mid__Variant`, from a `pub using`
/// re-export of a nested package) to the nested mangled name.
/// Construction with arguments extracted as `SEnumConstr(local, ...)`
/// / `SCall(local, ...)` (the `Constr` arms keep the written
/// spelling for a bare `using`-bound name) and `SPConstr` heads in
/// `match` / `try` / `let`-pattern positions all follow the same
/// tables. Bound variables shadow variant names, exactly as for
/// function names.
fn rewrite_variant_refs(
  expr : SubExpr,
  bound : Array[String],
  variant_aliases : Map[String, String],
  qualified_variants : Map[String, Bool],
  reexported_variant_forms : Map[String, String],
) -> SubExpr {
  fn resolve_variant_name(name : String) -> String {
    if bound.contains(name) {
      name
    } else {
      match reexported_variant_forms.get(name) {
        Some(target) => target
        None => variant_aliases.get(name).unwrap_or(name)
      }
    }
  }
  fn is_qualified_variant(name : String) -> Bool {
    qualified_variants.contains(name) && !bound.contains(name)
  }
  fn rewrite_each(exprs : Array[SubExpr]) -> Array[SubExpr] {
    let out : Array[SubExpr] = []
    for element in exprs {
      out.push(
        rewrite_variant_refs(
          element, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    }
    out
  }
  fn with_bound(name : String, body : SubExpr) -> SubExpr {
    let extended = bound.copy()
    extended.push(name)
    rewrite_variant_refs(
      body, extended, variant_aliases, qualified_variants, reexported_variant_forms,
    )
  }
  fn with_bounds(names : Array[String], body : SubExpr) -> SubExpr {
    let extended = bound.copy()
    for name in names {
      extended.push(name)
    }
    rewrite_variant_refs(
      body, extended, variant_aliases, qualified_variants, reexported_variant_forms,
    )
  }
  fn rewrite_pattern(pat : SubPattern) -> SubPattern {
    match pat {
      SPConstr(name, arg_pats) => {
        let new_args : Array[SubPattern] = []
        for arg_pat in arg_pats {
          new_args.push(rewrite_pattern(arg_pat))
        }
        SPConstr(resolve_variant_name(name), new_args)
      }
      SPTuple(subpats) => {
        let new_pats : Array[SubPattern] = []
        for subpat in subpats {
          new_pats.push(rewrite_pattern(subpat))
        }
        SPTuple(new_pats)
      }
      SPArray(prefix, suffix, rest_name) => {
        let new_prefix : Array[SubPattern] = []
        for subpat in prefix {
          new_prefix.push(rewrite_pattern(subpat))
        }
        let new_suffix : Array[SubPattern] = []
        for subpat in suffix {
          new_suffix.push(rewrite_pattern(subpat))
        }
        SPArray(new_prefix, new_suffix, rest_name)
      }
      SPOr(branches) => {
        let new_branches : Array[SubPattern] = []
        for branch in branches {
          new_branches.push(rewrite_pattern(branch))
        }
        SPOr(new_branches)
      }
      SPRanged(lo, hi, inclusive_hi) =>
        SPRanged(rewrite_pattern(lo), rewrite_pattern(hi), inclusive_hi)
      _ => pat
    }
  }
  fn rewrite_case(case_ : SubMatchCase) -> SubMatchCase {
    let extended = bound.copy()
    collect_pattern_bindings(case_.pattern, extended)
    {
      pattern: rewrite_pattern(case_.pattern),
      guard_: match case_.guard_ {
        Some(g) =>
          Some(
            rewrite_variant_refs(
              g, extended, variant_aliases, qualified_variants, reexported_variant_forms,
            ),
          )
        None => None
      },
      body: rewrite_variant_refs(
        case_.body,
        extended,
        variant_aliases,
        qualified_variants,
        reexported_variant_forms,
      ),
    }
  }
  fn rewrite_cases(cases : Array[SubMatchCase]) -> Array[SubMatchCase] {
    let out : Array[SubMatchCase] = []
    for case_ in cases {
      out.push(rewrite_case(case_))
    }
    out
  }
  match expr {
    SVar(name) =>
      if is_qualified_variant(name) {
        SEnumConstr(name, [])
      } else {
        SVar(name)
      }
    SListComp(names, iterable, guard_opt, body) => {
      let extended = bound.copy()
      for name in names {
        extended.push(name)
      }
      let body_bound = match guard_opt {
        Some(GIs(_, pattern)) => {
          let pat_bound = extended.copy()
          collect_pattern_bindings(pattern, pat_bound)
          pat_bound
        }
        _ => extended
      }
      let new_guard = match guard_opt {
        None => None
        Some(GBool(guard_expr)) =>
          Some(
            GBool(
              rewrite_variant_refs(
                guard_expr, extended, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            ),
          )
        Some(GIs(scrutinee, pattern)) =>
          Some(
            GIs(
              rewrite_variant_refs(
                scrutinee, extended, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
              rewrite_pattern(pattern),
            ),
          )
      }
      SListComp(
        names,
        rewrite_variant_refs(
          iterable, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        new_guard,
        rewrite_variant_refs(
          body, body_bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    }
    SCall(name, arguments) => {
      let resolved = resolve_variant_name(name)
      if resolved != name ||
        variant_aliases.contains(name) ||
        reexported_variant_forms.contains(name) {
        SEnumConstr(resolved, rewrite_each(arguments))
      } else {
        SCall(name, rewrite_each(arguments))
      }
    }
    STraitStaticCall(trait_name, method, arguments) =>
      STraitStaticCall(trait_name, method, rewrite_each(arguments))
    SLabelledCall(name, positional, labelled) =>
      SLabelledCall(
        name,
        rewrite_each(positional),
        labelled.map(fn(triple) {
          (
            triple.0,
            rewrite_variant_refs(
              triple.1,
              bound,
              variant_aliases,
              qualified_variants,
              reexported_variant_forms,
            ),
            triple.2,
          )
        }),
      )
    SCallExpr(callee, arguments) =>
      SCallExpr(
        rewrite_variant_refs(
          callee, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_each(arguments),
      )
    SBin(op, lhs, rhs) =>
      SBin(
        op,
        rewrite_variant_refs(
          lhs, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          rhs, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SUn(op, operand) =>
      SUn(
        op,
        rewrite_variant_refs(
          operand, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SLet(name, ann, rhs, body) =>
      SLet(
        name,
        ann,
        rewrite_variant_refs(
          rhs, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        with_bound(name, body),
      )
    SLetMut(name, ty, rhs, body) =>
      SLetMut(
        name,
        ty,
        rewrite_variant_refs(
          rhs, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        with_bound(name, body),
      )
    SLetDiscard(rhs, body) =>
      SLetDiscard(
        rewrite_variant_refs(
          rhs, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          body, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SLetPattern(pattern, rhs, body) => {
      let extended = bound.copy()
      collect_pattern_bindings(pattern, extended)
      SLetPattern(
        rewrite_pattern(pattern),
        rewrite_variant_refs(
          rhs, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          body, extended, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    }
    SIf(cond, then_expr, else_opt) =>
      SIf(
        rewrite_variant_refs(
          cond, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          then_expr, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        match else_opt {
          Some(else_expr) =>
            Some(
              rewrite_variant_refs(
                else_expr, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
      )
    SMatch(scrutinee, cases) =>
      SMatch(
        rewrite_variant_refs(
          scrutinee, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_cases(cases),
      )
    SReturn(value_opt) =>
      SReturn(
        match value_opt {
          Some(value) =>
            Some(
              rewrite_variant_refs(
                value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
      )
    SSeq(exprs, last_expr) =>
      SSeq(
        rewrite_each(exprs),
        rewrite_variant_refs(
          last_expr, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SWhile(cond, body, else_opt, label) =>
      SWhile(
        rewrite_variant_refs(
          cond, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          body, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        match else_opt {
          Some(else_expr) =>
            Some(
              rewrite_variant_refs(
                else_expr, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
        label,
      )
    SFor(binders, cond_opt, steps, body, else_opt, label, is_iterator) => {
      let extended = bound.copy()
      let binder_pairs : Array[(String, SubExpr)] = []
      for (name, init) in binders {
        binder_pairs.push(
          (
            name,
            rewrite_variant_refs(
              init, extended, variant_aliases, qualified_variants, reexported_variant_forms,
            ),
          ),
        )
        extended.push(name)
      }
      let step_pairs : Array[(String, SubExpr)] = []
      for (name, step) in steps {
        step_pairs.push(
          (
            name,
            rewrite_variant_refs(
              step, extended, variant_aliases, qualified_variants, reexported_variant_forms,
            ),
          ),
        )
      }
      SFor(
        binder_pairs,
        match cond_opt {
          Some(cond) =>
            Some(
              rewrite_variant_refs(
                cond, extended, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
        step_pairs,
        rewrite_variant_refs(
          body, extended, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        match else_opt {
          Some(else_expr) =>
            Some(
              rewrite_variant_refs(
                else_expr, extended, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
        label,
        is_iterator,
      )
    }
    SForEach(name, lo, hi, body, else_opt, label, inclusive, reverse) => {
      let extended = bound.copy()
      extended.push(name)
      SForEach(
        name,
        rewrite_variant_refs(
          lo, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          hi, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          body, extended, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        match else_opt {
          Some(else_expr) =>
            Some(
              rewrite_variant_refs(
                else_expr, extended, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
        label,
        inclusive,
        reverse,
      )
    }
    SAssign(name, rhs, aug) =>
      SAssign(
        name,
        rewrite_variant_refs(
          rhs, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        aug,
      )
    SLabelledBlock(label, body) =>
      SLabelledBlock(
        label,
        rewrite_variant_refs(
          body, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SBreak(value_opt, label) =>
      SBreak(
        match value_opt {
          Some(value) =>
            Some(
              rewrite_variant_refs(
                value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
        label,
      )
    SContinue(values, label) =>
      SContinue(
        values.map(fn(v) {
          rewrite_variant_refs(
            v, bound, variant_aliases, qualified_variants, reexported_variant_forms,
          )
        }),
        label,
      )
    SForEachArray(
      names,
      iterable,
      init_pairs,
      continue_pairs,
      body,
      else_opt,
      label,
    ) => {
      let extended = bound.copy()
      let init_out : Array[(String, SubExpr)] = []
      for (name, init) in init_pairs {
        init_out.push(
          (
            name,
            rewrite_variant_refs(
              init, extended, variant_aliases, qualified_variants, reexported_variant_forms,
            ),
          ),
        )
        extended.push(name)
      }
      for name in names {
        extended.push(name)
      }
      let continue_out : Array[(String, SubExpr)] = []
      for (name, cont) in continue_pairs {
        continue_out.push(
          (
            name,
            rewrite_variant_refs(
              cont, extended, variant_aliases, qualified_variants, reexported_variant_forms,
            ),
          ),
        )
      }
      SForEachArray(
        names,
        rewrite_variant_refs(
          iterable, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        init_out,
        continue_out,
        rewrite_variant_refs(
          body, extended, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        match else_opt {
          Some(else_expr) =>
            Some(
              rewrite_variant_refs(
                else_expr, extended, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
        label,
      )
    }
    SArrayLit(elements) => SArrayLit(rewrite_each(elements))
    SIndexGet(array, index) =>
      SIndexGet(
        rewrite_variant_refs(
          array, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          index, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIndexSet(array, index, value, aug) =>
      SIndexSet(
        rewrite_variant_refs(
          array, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          index, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        aug,
      )
    SLength(target) =>
      SLength(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SPush(target, value) =>
      SPush(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SAppend(target, other) =>
      SAppend(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          other, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SMap(target, fun) =>
      SMap(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SGet(target, index) =>
      SGet(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          index, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SByteConv(target) =>
      SByteConv(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SLNot(target) =>
      SLNot(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SCharFromInt(target) =>
      SCharFromInt(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SCharToInt(target) =>
      SCharToInt(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SCharToUInt(target) =>
      SCharToUInt(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SBytesMake(len, init) =>
      SBytesMake(
        rewrite_variant_refs(
          len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          init, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SBytesFromArray(target) =>
      SBytesFromArray(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SBytesMakei(len, fun) =>
      SBytesMakei(
        rewrite_variant_refs(
          len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SGetView(target, start_opt, end_opt) =>
      SGetView(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        match start_opt {
          Some(s) =>
            Some(
              rewrite_variant_refs(
                s, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
        match end_opt {
          Some(e) =>
            Some(
              rewrite_variant_refs(
                e, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
      )
    SClampedView(target, start_opt, end_opt) =>
      SClampedView(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        match start_opt {
          Some(s) =>
            Some(
              rewrite_variant_refs(
                s, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
        match end_opt {
          Some(e) =>
            Some(
              rewrite_variant_refs(
                e, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
      )
    SStartOffset(target) =>
      SStartOffset(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SUnsafeGet(target, index) =>
      SUnsafeGet(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          index, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SUnsafeSet(target, index, value) =>
      SUnsafeSet(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          index, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SUnsafeView(target, start, end) =>
      SUnsafeView(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          start, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          end, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SUnsafeMutView(target, start, end) =>
      SUnsafeMutView(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          start, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          end, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SBytesRangeEqual(target, start, other, other_start, len) =>
      SBytesRangeEqual(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          start, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          other, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          other_start, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SBytesReadInt(target, index, kind) =>
      SBytesReadInt(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          index, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        kind,
      )
    SV128(intrinsic, arg_exprs) => {
      let rewritten : Array[SubExpr] = []
      for arg_expr in arg_exprs {
        rewritten.push(
          rewrite_variant_refs(
            arg_expr, bound, variant_aliases, qualified_variants, reexported_variant_forms,
          ),
        )
      }
      SV128(intrinsic, rewritten)
    }
    SPrim(name, arg_exprs) => {
      let rewritten : Array[SubExpr] = []
      for arg_expr in arg_exprs {
        rewritten.push(
          rewrite_variant_refs(
            arg_expr, bound, variant_aliases, qualified_variants, reexported_variant_forms,
          ),
        )
      }
      SPrim(name, rewritten)
    }
    SBytesWriteInt(target, index, value, kind) =>
      SBytesWriteInt(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          index, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        kind,
      )
    SBlitFromArray(target, source, dst_offset_opt) =>
      SBlitFromArray(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          source, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        match dst_offset_opt {
          Some(d) =>
            Some(
              rewrite_variant_refs(
                d, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
      )
    SFixedArrayFill(target, start, value, len) =>
      SFixedArrayFill(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          start, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIsSorted(target_expr) =>
      SIsSorted(
        rewrite_variant_refs(
          target_expr, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SFixedArrayCopy(dst, dst_offset, src, src_offset, len) =>
      SFixedArrayCopy(
        rewrite_variant_refs(
          dst, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          dst_offset, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          src, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          src_offset, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SUninitMakeWithBlit(src, allocate_len, src_offset, dst_offset, blit_len) =>
      SUninitMakeWithBlit(
        rewrite_variant_refs(
          src, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          allocate_len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          src_offset, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          dst_offset, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          blit_len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SUninitMakeAndBlit(src, allocate_len, len, src_offset, dst_offset) =>
      SUninitMakeAndBlit(
        rewrite_variant_refs(
          src, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          allocate_len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          src_offset, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          dst_offset, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SUninitMakeWithInitBlit(
      src,
      allocate_len,
      init,
      src_offset,
      dst_offset,
      blit_len,
    ) =>
      SUninitMakeWithInitBlit(
        rewrite_variant_refs(
          src, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          allocate_len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          init, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          src_offset, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          dst_offset, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          blit_len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    STOOwned(target) =>
      STOOwned(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SBytesSubbytes(target, start, end_opt) =>
      SBytesSubbytes(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          start, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        match end_opt {
          Some(e) =>
            Some(
              rewrite_variant_refs(
                e, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
      )
    SFixedArrayMake(len, init) =>
      SFixedArrayMake(
        rewrite_variant_refs(
          len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          init, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SUninitMake(len) =>
      SUninitMake(
        rewrite_variant_refs(
          len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SFixedArrayMakei(len, fun) =>
      SFixedArrayMakei(
        rewrite_variant_refs(
          len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SArrayMakei(len, fun) =>
      SArrayMakei(
        rewrite_variant_refs(
          len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SFixedArrayFromArray(target) =>
      SFixedArrayFromArray(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SArrayFromFixedArray(target) =>
      SArrayFromFixedArray(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIsEmpty(target) =>
      SIsEmpty(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SStringToBytes(target) =>
      SStringToBytes(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashMapNew(seed) =>
      SHashMapNew(
        rewrite_variant_refs(
          seed, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashSetNew(seed) =>
      SHashSetNew(
        rewrite_variant_refs(
          seed, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashMapSet(name, key, value) =>
      SHashMapSet(
        name,
        rewrite_variant_refs(
          key, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashMapGet(target, key) =>
      SHashMapGet(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          key, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SContainerRemove(name, arg) =>
      SContainerRemove(
        name,
        rewrite_variant_refs(
          arg, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashMapContains(target, key) =>
      SHashMapContains(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          key, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashSetInsert(name, value) =>
      SHashSetInsert(
        name,
        rewrite_variant_refs(
          value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashSetContains(target, value) =>
      SHashSetContains(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashSetAlgebra(op, target, other) =>
      SHashSetAlgebra(
        op,
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          other, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashSetPredicate(op, target, other) =>
      SHashSetPredicate(
        op,
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          other, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashMapMerge(target, other) =>
      SHashMapMerge(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          other, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SContainerRetain(name, fun) =>
      SContainerRetain(
        name,
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashMapUpdate(name, key, fun) =>
      SHashMapUpdate(
        name,
        rewrite_variant_refs(
          key, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashMapGetOrInit(name, key, fun) =>
      SHashMapGetOrInit(
        name,
        rewrite_variant_refs(
          key, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashMapUpdateOrDefault(name, key, default, fun) =>
      SHashMapUpdateOrDefault(
        name,
        rewrite_variant_refs(
          key, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          default, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SClear(name) => SClear(name)
    SHashMapGetOrDefault(target, key, default) =>
      SHashMapGetOrDefault(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          key, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          default, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashMapRemoveAndGet(name, key) =>
      SHashMapRemoveAndGet(
        name,
        rewrite_variant_refs(
          key, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SContainerIter(name) => SContainerIter(name)
    SHashMapKeys(target) =>
      SHashMapKeys(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashMapValues(target) =>
      SHashMapValues(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashMapToArray(target) =>
      SHashMapToArray(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashMapFromIter(target) =>
      SHashMapFromIter(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashMapEach(name, fun) =>
      SHashMapEach(
        name,
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SHashMapFilter(target, fun) =>
      SHashMapFilter(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SSet(target, index, value) =>
      SSet(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          index, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SContains(target, value) =>
      SContains(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SSlice(target, start, end_opt) =>
      SSlice(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          start, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        match end_opt {
          Some(e) =>
            Some(
              rewrite_variant_refs(
                e, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
      )
    SRev(target) =>
      SRev(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SRevInPlace(name) => SRevInPlace(name)
    SSort(name) => SSort(name)
    SRevInPlaceView(receiver) =>
      SRevInPlaceView(
        rewrite_variant_refs(
          receiver, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SSortView(receiver) =>
      SSortView(
        rewrite_variant_refs(
          receiver, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SSortBy(name, cmp) =>
      SSortBy(
        name,
        rewrite_variant_refs(
          cmp, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SSortByView(receiver, cmp) =>
      SSortByView(
        rewrite_variant_refs(
          receiver, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          cmp, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SSortByKey(name, map) =>
      SSortByKey(
        name,
        rewrite_variant_refs(
          map, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SSortByKeyView(receiver, map) =>
      SSortByKeyView(
        rewrite_variant_refs(
          receiver, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          map, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SCopy(target) =>
      SCopy(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SContainsAll(target, other) =>
      SContainsAll(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          other, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SConcat(target, other) =>
      SConcat(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          other, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SArrayView(target, start_opt, end_opt) =>
      SArrayView(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        match start_opt {
          Some(s) =>
            Some(
              rewrite_variant_refs(
                s, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
        match end_opt {
          Some(e) =>
            Some(
              rewrite_variant_refs(
                e, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
      )
    SMutArrayView(target, start_opt, end_opt) =>
      SMutArrayView(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        match start_opt {
          Some(s) =>
            Some(
              rewrite_variant_refs(
                s, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
        match end_opt {
          Some(e) =>
            Some(
              rewrite_variant_refs(
                e, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
      )
    SExactView(target, start_opt, end_opt) =>
      SExactView(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        match start_opt {
          Some(s) =>
            Some(
              rewrite_variant_refs(
                s, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
        match end_opt {
          Some(e) =>
            Some(
              rewrite_variant_refs(
                e, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
      )
    SSubstring(target, start, end_opt) =>
      SSubstring(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          start, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        match end_opt {
          Some(e) =>
            Some(
              rewrite_variant_refs(
                e, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
      )
    SStringFind(target, needle) =>
      SStringFind(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          needle, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SStringSplit(target, sep) =>
      SStringSplit(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          sep, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SStringTrim(target, chars_opt) =>
      SStringTrim(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        match chars_opt {
          Some(c) =>
            Some(
              rewrite_variant_refs(
                c, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
      )
    SStringCase(target, upper) =>
      SStringCase(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        upper,
      )
    SStringRangeEqual(s, start, other, other_start, len) =>
      SStringRangeEqual(
        rewrite_variant_refs(
          s, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          start, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          other, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          other_start, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          len, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SStringCodeUnits(target) =>
      SStringCodeUnits(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SStringViewIter(target) =>
      SStringViewIter(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SToString(target) =>
      SToString(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SToStringRadix(target, radix) =>
      SToStringRadix(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          radix, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SPrint(target, is_println) =>
      SPrint(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        is_println,
      )
    SAssertEq(lhs, rhs) =>
      SAssertEq(
        rewrite_variant_refs(
          lhs, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          rhs, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SAssertTrue(target) =>
      SAssertTrue(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SAssertFalse(target) =>
      SAssertFalse(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SParseInt(target) =>
      SParseInt(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SParseInt64(target) =>
      SParseInt64(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SParseUInt(target) =>
      SParseUInt(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SParseUInt64(target) =>
      SParseUInt64(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SParseDouble(target) =>
      SParseDouble(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SGetenv(target) =>
      SGetenv(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SSetenv(target, value) =>
      SSetenv(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SUnsetenv(target) =>
      SUnsetenv(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SFileRead(target) =>
      SFileRead(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SFileWrite(target, data) =>
      SFileWrite(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          data, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SFileExists(target) =>
      SFileExists(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SMethodCall(receiver, method, arguments, labelled) =>
      SMethodCall(
        rewrite_variant_refs(
          receiver, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        method,
        rewrite_each(arguments),
        labelled.map(fn(triple) {
          (
            triple.0,
            rewrite_variant_refs(
              triple.1,
              bound,
              variant_aliases,
              qualified_variants,
              reexported_variant_forms,
            ),
            triple.2,
          )
        }),
      )
    SStructLit(name, fields) => {
      let new_fields : Array[(String, SubExpr)] = []
      for (field_name, field_expr) in fields {
        new_fields.push(
          (
            field_name,
            rewrite_variant_refs(
              field_expr, bound, variant_aliases, qualified_variants, reexported_variant_forms,
            ),
          ),
        )
      }
      SStructLit(name, new_fields)
    }
    SAnonRecordLit(fields, loc) => {
      let new_fields : Array[(String, SubExpr)] = []
      for (field_name, field_expr) in fields {
        new_fields.push(
          (
            field_name,
            rewrite_variant_refs(
              field_expr, bound, variant_aliases, qualified_variants, reexported_variant_forms,
            ),
          ),
        )
      }
      SAnonRecordLit(new_fields, loc)
    }
    SField(receiver, field) =>
      SField(
        rewrite_variant_refs(
          receiver, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        field,
      )
    SFieldSet(receiver, field, value, aug) =>
      SFieldSet(
        rewrite_variant_refs(
          receiver, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        field,
        rewrite_variant_refs(
          value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        aug,
      )
    SEnumConstr(name, arguments) =>
      SEnumConstr(resolve_variant_name(name), rewrite_each(arguments))
    STupleLit(elements) => STupleLit(rewrite_each(elements))
    STupleField(receiver, index) =>
      STupleField(
        rewrite_variant_refs(
          receiver, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        index,
      )
    SRaise(effect, op, args) => SRaise(effect, op, rewrite_each(args))
    SHandle(body, effect, clauses) => {
      let new_clauses : Array[SubHandlerClause] = []
      for clause in clauses {
        new_clauses.push({
          op: clause.op,
          binders: clause.binders,
          body: rewrite_variant_refs(
            clause.body,
            bound,
            variant_aliases,
            qualified_variants,
            reexported_variant_forms,
          ),
        })
      }
      SHandle(
        rewrite_variant_refs(
          body, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        effect,
        new_clauses,
      )
    }
    SUserRaise(value) =>
      SUserRaise(
        rewrite_variant_refs(
          value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    STry(body, cases) =>
      STry(
        rewrite_variant_refs(
          body, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_cases(cases),
      )
    SResume(value_opt) =>
      SResume(
        match value_opt {
          Some(value) =>
            Some(
              rewrite_variant_refs(
                value, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
      )
    SIter(target) =>
      SIter(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterConstr(size_hint, next) =>
      SIterConstr(
        match size_hint {
          Some(hint) =>
            Some(
              rewrite_variant_refs(
                hint, bound, variant_aliases, qualified_variants, reexported_variant_forms,
              ),
            )
          None => None
        },
        rewrite_variant_refs(
          next, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SAscribe(expr, ty) =>
      SAscribe(
        rewrite_variant_refs(
          expr, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        ty,
      )
    SIterRev(target) =>
      SIterRev(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIter2(target) =>
      SIter2(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SRange(lo, hi, inclusive, reverse) =>
      SRange(
        rewrite_variant_refs(
          lo, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          hi, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        inclusive,
        reverse,
      )
    SIterMap(target, fun) =>
      SIterMap(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterFilter(target, fun) =>
      SIterFilter(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterTake(target, n) =>
      SIterTake(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          n, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterDrop(target, n) =>
      SIterDrop(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          n, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterZip(target, other) =>
      SIterZip(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          other, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterConcat(target, other) =>
      SIterConcat(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          other, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterFindFirst(target, fun) =>
      SIterFindFirst(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterAny(target, fun) =>
      SIterAny(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterAll(target, fun) =>
      SIterAll(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterFold(target, init, fun) =>
      SIterFold(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          init, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterTakeWhile(target, fun) =>
      SIterTakeWhile(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterDropWhile(target, fun) =>
      SIterDropWhile(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterFilterMap(target, fun) =>
      SIterFilterMap(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterFlatMap(target, fun) =>
      SIterFlatMap(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterMapWhile(target, fun) =>
      SIterMapWhile(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterCollect(target) =>
      SIterCollect(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterCount(target) =>
      SIterCount(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterNext(target) =>
      SIterNext(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    SIterEach(target, fun) =>
      SIterEach(
        rewrite_variant_refs(
          target, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
        rewrite_variant_refs(
          fun, bound, variant_aliases, qualified_variants, reexported_variant_forms,
        ),
      )
    // Literals (and `SContinue`, handled above) carry no sub-expressions.
    _ => expr
  }
}

///|
fn rewrite_ty_reexports(ty : Ty, table : Map[String, String]) -> Ty {
  match ty {
    TyNamed(name) => TyNamed(table.get(name).unwrap_or(name))
    TyNamedArgs(name, args) => {
      let new_args : Array[Ty] = []
      for arg in args {
        new_args.push(rewrite_ty_reexports(arg, table))
      }
      TyNamedArgs(table.get(name).unwrap_or(name), new_args)
    }
    TyStruct(name) => TyStruct(table.get(name).unwrap_or(name))
    TyEnum(name) => TyEnum(table.get(name).unwrap_or(name))
    TyArray(inner) => TyArray(rewrite_ty_reexports(inner, table))
    TyFixedArray(inner) => TyFixedArray(rewrite_ty_reexports(inner, table))
    TyArrayView(inner) => TyArrayView(rewrite_ty_reexports(inner, table))
    TyMutArrayView(inner) => TyMutArrayView(rewrite_ty_reexports(inner, table))
    TySet(inner) => TySet(rewrite_ty_reexports(inner, table))
    TyIter(inner) => TyIter(rewrite_ty_reexports(inner, table))
    TyMap(key, value) =>
      TyMap(
        rewrite_ty_reexports(key, table),
        rewrite_ty_reexports(value, table),
      )
    TyFn(params, ret) => {
      let new_params : Array[Ty] = []
      for param in params {
        new_params.push(rewrite_ty_reexports(param, table))
      }
      TyFn(new_params, rewrite_ty_reexports(ret, table))
    }
    TyTuple(elements) => {
      let new_elements : Array[Ty] = []
      for element in elements {
        new_elements.push(rewrite_ty_reexports(element, table))
      }
      TyTuple(new_elements)
    }
    _ => ty
  }
}

///|
fn check_program_with_imports(
  program : SubProgram,
  import_sources : Map[String, String],
  ctx : ExtractCtx,
  check_tests : Bool,
) -> TypedProgram raise FrontendError {
  if ctx.imports.length() == 0 && import_sources.length() == 0 {
    return check_program(program, check_tests)
  }
  let merged : Array[SubFunc] = []
  let merged_structs : Array[SubStruct] = []
  let merged_enums : Array[SubEnum] = []
  let merged_traits : Array[SubTrait] = []
  let merged_impls : Array[SubImpl] = []
  let merged_consts : Array[SubConstDecl] = []
  let seen_funcs : Map[String, Bool] = Map([])
  let seen_consts : Map[String, Bool] = Map([])
  let seen_types : Map[String, Bool] = Map([])
  let seen_impls : Map[String, Bool] = Map([])
  // Re-export alias table for the importing package's own bodies:
  // `<direct alias>__<local>` -> nested mangled name, for every
  // `pub using` re-export of every direct import. Extraction rewrote
  // `using`/`@alias.name` references to the alias form before the
  // surfaces existed; `rewrite_reexport_refs` fixes them up below.
  let reexport_aliases : Map[String, String] = Map([])
  // Direct alias forms of re-exported variants: `@alias.Variant`
  // extracted as `SVar(alias__Variant)` (and `alias__Variant(...)`
  // as `SCall`) when the direct import re-exports the variant
  // through `pub using` from a nested package.
  let reexported_variant_forms : Map[String, String] = Map([])
  let resolved_surfaces : Map[String, ImportedSurface] = Map([])
  for imp in ctx.imports {
    let surface = resolve_imported_package(
      imp.path,
      imp.alias_,
      import_sources,
      [],
      ctx.target,
    )
    resolved_surfaces.set(imp.alias_, surface)
    for (local_name, target) in surface.reexported_funcs {
      let _ = reexport_aliases.set(
        imported_name(imp.alias_, local_name),
        target,
      )
    }
    for (local_name, target) in surface.reexported_consts {
      let _ = reexport_aliases.set(
        imported_name(imp.alias_, local_name),
        target,
      )
    }
    for (local_name, target) in surface.reexported_types {
      let _ = reexport_aliases.set(
        imported_name(imp.alias_, local_name),
        target,
      )
    }
    for (local_name, target) in surface.reexported_variants {
      let _ = reexported_variant_forms.set(
        imported_name(imp.alias_, local_name),
        target,
      )
    }
    for func in surface.funcs {
      if !seen_funcs.contains(func.name) {
        seen_funcs.set(func.name, true)
        merged.push(func)
      }
    }
    for decl in surface.structs {
      if !seen_types.contains(decl.name) {
        seen_types.set(decl.name, true)
        merged_structs.push(decl)
      }
    }
    for decl in surface.enums {
      if !seen_types.contains(decl.name) {
        seen_types.set(decl.name, true)
        merged_enums.push(decl)
      }
    }
    for decl in surface.traits {
      if !seen_types.contains(decl.name) {
        seen_types.set(decl.name, true)
        merged_traits.push(decl)
      }
    }
    for decl in surface.consts {
      if !seen_consts.contains(decl.name) {
        seen_consts.set(decl.name, true)
        merged_consts.push(decl)
      }
    }
    for decl in surface.impls {
      let key = impl_key(impl_self_base(decl), decl.method)
      if !seen_impls.contains(key) {
        seen_impls.set(key, true)
        merged_impls.push(decl)
      }
    }
    // Declarations behind this import's `pub using` re-exports are
    // visible under this import's alias; merge them (once) under
    // their nested mangled names.
    merge_reexports(
      surface, merged, merged_structs, merged_enums, merged_traits, merged_impls,
      merged_consts, seen_funcs, seen_consts, seen_types, seen_impls,
    )
    // Merged declarations (this surface's own `pub` ones and the
    // re-exports above) may reference nested imports' declarations;
    // those are merged too, but only when actually referenced.
    // Visibility stays non-transitive: the importer still cannot
    // name them directly.
    merge_dependencies(
      surface, merged, merged_structs, merged_enums, merged_traits, merged_impls,
      merged_consts, seen_funcs, seen_consts, seen_types, seen_impls,
    )
  }
  // A using binding must name a symbol of the package it imports
  // (checked by mangled name against the merged surface, including
  // re-exported symbols). The extraction-time rewrite of a
  // `using`-bound name produces `<pkg>__<target>`, so a re-export
  // whose *local* name is what the importer wrote (e.g.
  // `using @mid { inner_add }` for `pub using @inner { inner_add }`)
  // resolves when the re-export was recorded under that local name;
  // the declaration itself is merged by `merge_reexports` under its
  // nested mangled name, and the alias form is rewritten to it by
  // `rewrite_reexport_refs` below.
  // Local `using` aliases for imported enum variants: a
  // `using @pkg { Variant }` / `{ Variant as Alias }` binding is a
  // value binding (parser `UsingKind::Value`) whose target is a
  // variant of a `pub` enum of the imported package, not a function
  // or constant. Extraction keeps the written spelling in the body
  // (a bare `Variant(args)` stays `SEnumConstr(Variant, ...)`, a
  // zero-argument `Variant` may stay `SEnumConstr` or fall back to
  // `SVar`); `rewrite_variant_refs` maps the local alias to the
  // mangled `pkg__Variant` once the surfaces are known.
  let variant_aliases : Map[String, String] = Map([])
  // Mangled names of every `pub` enum variant of every direct
  // import: a `@pkg.Variant` reference extracted as `SVar(pkg__Variant)`
  // (kept ambiguous with a qualified constant) is a variant when
  // the name is in this set. Variants of a `pub using`-re-exported
  // enum resolve through the enum's mangled name, which is already
  // in the set (the re-export target is a nested `pub` enum).
  let qualified_variants : Map[String, Bool] = Map([])
  for surface in resolved_surfaces.values() {
    for decl in surface.enums {
      for variant in decl.variants {
        qualified_variants.set(variant.name, true)
      }
    }
  }
  for using_ in ctx.usings {
    let surface = match resolved_surfaces.get(using_.pkg_alias) {
      Some(s) => s
      None =>
        raise FrontendError("using of unimported package '\{using_.pkg_alias}'")
    }
    let mangled = imported_name(using_.pkg_alias, using_.target_name)
    let mut found = false
    for func in surface.funcs {
      if func.name == mangled {
        found = true
      }
    }
    for decl in surface.consts {
      if decl.name == mangled {
        found = true
      }
    }
    for (local_name, _) in surface.reexported_funcs {
      if local_name == using_.target_name {
        found = true
      }
    }
    for (local_name, _) in surface.reexported_consts {
      if local_name == using_.target_name {
        found = true
      }
    }
    if !found {
      // A `pub` enum variant of the imported package: a value
      // `using` may name a variant, not only a function/constant.
      for decl in surface.enums {
        if enum_declares_variant(decl, mangled) {
          found = true
          let _ = variant_aliases.set(using_.local_name, mangled)
        }
      }
    }
    if !found {
      raise FrontendError(
        "using '\{using_.local_name}' names unknown function, constant or variant '\{using_.target_name}' in package '\{using_.pkg_alias}'",
      )
    }
  }
  // A `using @alias { type T }` / `{ trait Tr }` binding must name
  // a merged type of the package (or a re-exported type).
  for using_ in ctx.type_usings {
    let surface = match resolved_surfaces.get(using_.pkg_alias) {
      Some(s) => s
      None =>
        raise FrontendError("using of unimported package '\{using_.pkg_alias}'")
    }
    let mangled = imported_name(using_.pkg_alias, using_.target_name)
    let mut found = false
    for decl in surface.structs {
      if decl.name == mangled {
        found = true
      }
    }
    for decl in surface.enums {
      if decl.name == mangled {
        found = true
      }
    }
    for decl in surface.traits {
      if decl.name == mangled {
        found = true
      }
    }
    for (local_name, _) in surface.reexported_types {
      if local_name == using_.target_name {
        found = true
      }
    }
    if !found {
      raise FrontendError(
        "using '\{using_.local_name}' names unknown type '\{using_.target_name}' in package '\{using_.pkg_alias}'",
      )
    }
  }
  // Private siblings pulled in on demand by `merge_dependencies`
  // must stay invisible to the importing package: a `pub` function
  // of an imported package may call them, but a main-package body
  // naming one directly is the same error as before this fix
  // (`unknown function 'testpkg__secret'` / `unknown variable
  // 'testpkg__HIDDEN'` / `unknown struct type 'testpkg__SecretStruct'`).
  // Collect every non-`pub` mangled name of every resolved surface
  // (recursively through nested imports) and reject main-package
  // references to them before the combined `check_program` would
  // happily resolve the merged declaration. Type-only references
  // surface through `collect_ty_names` on signatures / `SStructLit`
  // type names via the value scan below.
  let hidden_funcs : Map[String, Bool] = Map([])
  let hidden_consts : Map[String, Bool] = Map([])
  let hidden_types : Map[String, Bool] = Map([])
  fn collect_hidden(surface : ImportedSurface) -> Unit {
    for func in surface.private_funcs {
      hidden_funcs.set(func.name, true)
    }
    for decl in surface.private_consts {
      hidden_consts.set(decl.name, true)
    }
    for decl in surface.private_structs {
      hidden_types.set(decl.name, true)
    }
    for decl in surface.private_enums {
      hidden_types.set(decl.name, true)
    }
    for nested_surface in surface.nested.values() {
      collect_hidden(nested_surface)
    }
  }
  for surface in resolved_surfaces.values() {
    collect_hidden(surface)
  }
  if hidden_funcs.length() != 0 ||
    hidden_consts.length() != 0 ||
    hidden_types.length() != 0 {
    fn check_hidden_body(
      expr : SubExpr,
      bound : Array[String],
    ) -> Unit raise FrontendError {
      let refs : Array[String] = []
      collect_name_refs(expr, bound, refs)
      for name in refs {
        if hidden_funcs.contains(name) {
          raise FrontendError("unknown function '\{name}' in call")
        }
        if hidden_consts.contains(name) {
          raise FrontendError("unknown variable '\{name}'")
        }
        if hidden_types.contains(name) {
          raise FrontendError("unknown struct type '\{name}'")
        }
      }
    }
    fn check_hidden_ty(ty : Ty) -> Unit raise FrontendError {
      let names : Array[String] = []
      collect_ty_names(ty, names)
      for name in names {
        if hidden_types.contains(name) {
          raise FrontendError("unknown struct type '\{name}'")
        }
      }
    }
    for func in program.funcs {
      let bound : Array[String] = []
      for (param_name, _) in func.params {
        bound.push(param_name)
      }
      match func.body {
        Some(body) => check_hidden_body(body, bound)
        None => ()
      }
      for (_, param_ty) in func.params {
        check_hidden_ty(param_ty)
      }
      check_hidden_ty(func.ret)
    }
    for decl in program.impls {
      let bound : Array[String] = []
      for (param_name, _) in decl.params {
        bound.push(param_name)
      }
      check_hidden_body(decl.body, bound)
      for (_, param_ty) in decl.params {
        check_hidden_ty(param_ty)
      }
      check_hidden_ty(decl.ret)
      check_hidden_ty(decl.self_ty)
      check_hidden_ty(TyNamed(decl.trait_name))
    }
    for test_decl in program.tests {
      check_hidden_body(test_decl.body, [])
    }
    for decl in program.consts {
      check_hidden_ty(decl.ty)
      match decl.init {
        Some(init) => check_hidden_body(init, [])
        None => ()
      }
    }
  }
  // Rewrite re-export alias names in the importing package's own
  // functions (and impls) to the nested mangled declaration names
  // they re-export, then rewrite `using`-bound / qualified variant
  // spellings to the mangled variant names. Merged declarations
  // from imported packages are left untouched: they were extracted
  // under their own aliases.
  let rewritten_funcs : Array[SubFunc] = []
  for func in program.funcs {
    let params : Array[(String, Ty)] = []
    let param_names : Array[String] = []
    for (param_name, param_ty) in func.params {
      params.push(
        (param_name, rewrite_ty_reexports(param_ty, reexport_aliases)),
      )
      param_names.push(param_name)
    }
    rewritten_funcs.push({
      name: func.name,
      type_params: func.type_params,
      constraints: func.constraints,
      params,
      param_kinds: func.param_kinds,
      ret: rewrite_ty_reexports(func.ret, reexport_aliases),
      err_ty: match func.err_ty {
        Some(ty) => Some(rewrite_ty_reexports(ty, reexport_aliases))
        None => None
      },
      body: match func.body {
        Some(body) =>
          Some(
            rewrite_variant_refs(
              rewrite_reexport_refs(body, param_names, reexport_aliases),
              param_names,
              variant_aliases,
              qualified_variants,
              reexported_variant_forms,
            ),
          )
        None => None
      },
      is_pub: func.is_pub,
      intrinsic: func.intrinsic,
      receiver: func.receiver,
    })
  }
  let rewritten_impls : Array[SubImpl] = []
  for decl in program.impls {
    let params : Array[(String, Ty)] = []
    let param_names : Array[String] = []
    for (param_name, param_ty) in decl.params {
      params.push(
        (param_name, rewrite_ty_reexports(param_ty, reexport_aliases)),
      )
      param_names.push(param_name)
    }
    rewritten_impls.push({
      trait_name: decl.trait_name,
      self_ty: rewrite_ty_reexports(decl.self_ty, reexport_aliases),
      method: decl.method,
      type_params: decl.type_params,
      constraints: decl.constraints,
      impl_type_params: decl.impl_type_params,
      impl_constraints: decl.impl_constraints,
      params,
      ret: rewrite_ty_reexports(decl.ret, reexport_aliases),
      body: rewrite_variant_refs(
        rewrite_reexport_refs(decl.body, param_names, reexport_aliases),
        param_names,
        variant_aliases,
        qualified_variants,
        reexported_variant_forms,
      ),
      is_prim: decl.is_prim,
      is_builtin: decl.is_builtin,
      self_binder_name: decl.self_binder_name,
      has_self_param: decl.has_self_param,
    })
  }
  let rewritten_consts : Array[SubConstDecl] = []
  for decl in program.consts {
    rewritten_consts.push({
      name: decl.name,
      ty: rewrite_ty_reexports(decl.ty, reexport_aliases),
      value: decl.value,
      init: match decl.init {
        Some(init) =>
          Some(
            rewrite_variant_refs(
              rewrite_reexport_refs(init, [], reexport_aliases),
              [],
              variant_aliases,
              qualified_variants,
              reexported_variant_forms,
            ),
          )
        None => None
      },
      raw_init: decl.raw_init,
      is_pub: decl.is_pub,
      is_constant: decl.is_constant,
    })
  }
  let rewritten_tests : Array[SubTest] = []
  for test_decl in program.tests {
    rewritten_tests.push({
      name: test_decl.name,
      body: rewrite_variant_refs(
        rewrite_reexport_refs(test_decl.body, [], reexport_aliases),
        [],
        variant_aliases,
        qualified_variants,
        reexported_variant_forms,
      ),
    })
  }
  // Fold the importing package's deferred constants now that the
  // imported surfaces are known: a `const`/`let` whose initializer
  // mentions an imported package's constant (`@alias.NAME`) was
  // deferred at extraction (`raw_init` set) and is folded here
  // against the imported packages' folded literals plus the
  // importing package's own already-folded constants, in
  // dependency order. The folded literal replaces the placeholder
  // value, so use sites re-lookup the folded value through the
  // merged constant table exactly as for local constants.
  let folded_consts = fold_deferred_consts(
    rewritten_consts, resolved_surfaces, ctx,
  )
  // Imported packages' own `test` blocks are not part of the
  // imported surface (extraction drops them under a prefix), so the
  // combined program carries only the importing package's tests.
  let combined : SubProgram = {
    funcs: rewritten_funcs + merged,
    effects: program.effects,
    structs: program.structs + merged_structs,
    enums: program.enums + merged_enums,
    traits: program.traits + merged_traits,
    impls: rewritten_impls + merged_impls,
    consts: folded_consts + merged_consts,
    tests: rewritten_tests,
  }
  check_program(combined, check_tests)
}

///|
/// Fold the importing package's deferred top-level constants (see
/// `raw_init` on `SubConstDecl` and `fold_const_decls`): declarations
/// whose initializer mentions an imported package's constant were
/// deferred at extraction, because the imported package's folded
/// literal is only known after import resolution. `resolved_surfaces`
/// holds every direct import's visible surface; its `consts` are
/// already folded literals (each imported package is extracted with
/// `fold_const_decls` before its own imports are resolved, and a
/// `pub const`/`pub let` whose initializer is foldable is stored as
/// a single literal `SubExpr`). A deferred initializer is re-folded
/// here with `fold_const_expr_with_consts`, seeded with:
/// - every folded literal of a direct import's `pub` constants,
///   keyed by mangled name (`<alias>__<NAME>`) so qualified
///   references resolve through `fold_const_qualified_ref`;
/// - the folded values of the importing package's already-folded
///   declarations, keyed by bare name, so a deferred initializer
///   may reference a local constant (including one declared after
///   it) and a deferred declaration may reference an earlier
///   deferred one.
///
/// Visibility is enforced by construction: only `pub` constants of a
/// direct import are in the seed table, so a reference to a non-`pub`
/// constant, to a degraded `pub let` (whose `init` is `Some`, i.e. it
/// has no folded literal), to a constant of an unimported package, or
/// to a name the package does not export leaves the reference
/// unresolved and the declaration is rejected. A cycle between
/// deferred declarations, or between a deferred declaration and one
/// of its own dependencies, never makes progress and is likewise
/// rejected. A deferred `const` whose initializer turns out not to
/// be foldable (a call, division, float arithmetic, ...) is
/// rejected; a deferred `let` degrades to a global variable whose
/// initializer is extracted here, so `@alias.NAME` reads resolve
/// against the merged constant table at typecheck time.
fn fold_deferred_consts(
  consts : Array[SubConstDecl],
  resolved_surfaces : Map[String, ImportedSurface],
  ctx : ExtractCtx,
) -> Array[SubConstDecl] raise FrontendError {
  fn has_deferred(decls : Array[SubConstDecl]) -> Bool {
    for decl in decls {
      match decl.raw_init {
        Some(_) => return true
        None => ()
      }
    }
    false
  }
  if !has_deferred(consts) {
    return consts
  }
  // Seed: imported `pub` constants' folded literals, by mangled
  // name. Degraded `let`s (`init` is `Some`) have no folded literal
  // and are not seeded: a deferred initializer referencing one is
  // unresolved, hence rejected. `imported_consts` is the subset
  // visible to a `const` initializer: a `const` may only reference
  // other `const`s, never a `let` (imported or local).
  let imported : Map[String, SubExpr] = Map([])
  let imported_consts : Map[String, SubExpr] = Map([])
  for surface in resolved_surfaces.values() {
    for decl in surface.consts {
      match decl.init {
        None => {
          imported.set(decl.name, decl.value)
          if decl.is_constant {
            imported_consts.set(decl.name, decl.value)
          }
        }
        Some(_) => ()
      }
    }
  }
  let remaining : Array[(SubConstDecl, @syntax.Expr)] = []
  for decl in consts {
    match decl.raw_init {
      Some(raw_expr) => remaining.push((decl, raw_expr))
      None => ()
    }
  }
  // Folded values of the importing package's own declarations,
  // keyed by bare name. Pre-seeded with the declarations already
  // folded at extraction (they never carried `raw_init`), so a
  // deferred initializer can reference a local constant declared
  // anywhere in the package; deferred declarations are added as
  // they fold, so deferred-to-deferred references resolve in
  // dependency order. A deferred `let` that degrades is not added
  // (its value is not a literal).
  let local : Map[String, SubExpr] = Map([])
  let local_consts : Map[String, SubExpr] = Map([])
  for decl in consts {
    match decl.raw_init {
      None =>
        if decl.is_constant {
          local_consts.set(decl.name, decl.value)
        } else {
          match decl.init {
            None => local.set(decl.name, decl.value)
            Some(_) => ()
          }
        }
      Some(_) => ()
    }
  }
  let folded_values : Map[String, SubExpr] = Map([])
  // Folded deferred `const`s only (subset of `folded_values`):
  // a `const` may reference deferred `const`s but never a deferred
  // `let`, mirroring the local `folded_consts` table.
  let folded_const_values : Map[String, SubExpr] = Map([])
  let degraded : Map[String, @syntax.Expr] = Map([])
  while remaining.length() > 0 {
    let mut progress = false
    let mut i = 0
    while i < remaining.length() {
      let (decl, raw_expr) = remaining[i]
      // Visible table: imported literals under mangled names plus
      // local folded literals under bare names. A `const` may only
      // reference other `const`s (local and imported), a `let` may
      // reference any folded constant. Folded deferred declarations
      // are tracked separately for `const` vs `let` so a deferred
      // `const` never sees a deferred `let`'s value.
      let visible : Map[String, SubExpr] = Map([])
      if decl.is_constant {
        for (name, value) in imported_consts.to_array() {
          visible.set(name, value)
        }
        for (name, value) in local_consts.to_array() {
          visible.set(name, value)
        }
        for (name, value) in folded_const_values.to_array() {
          visible.set(name, value)
        }
      } else {
        for (name, value) in imported.to_array() {
          visible.set(name, value)
        }
        for (name, value) in local.to_array() {
          visible.set(name, value)
        }
        for (name, value) in folded_values.to_array() {
          visible.set(name, value)
        }
      }
      let outcome = fold_const_expr_with_consts(raw_expr, ctx, visible)
      match outcome {
        Folded(folded_value) => {
          folded_values.set(decl.name, folded_value)
          if decl.is_constant {
            folded_const_values.set(decl.name, folded_value)
          }
          let _ = remaining.remove(i)
          progress = true
        }
        NotFoldable => {
          // A `const` whose initializer is not foldable is
          // rejected; a `let` degrades to a global variable.
          if decl.is_constant {
            raise error_at(
              const_init_loc(raw_expr),
              const_not_foldable_message(raw_expr),
            )
          }
          degraded.set(decl.name, raw_expr)
          let _ = remaining.remove(i)
          progress = true
        }
        UnresolvedRef => i = i + 1
      }
    }
    if !progress {
      // No declaration could be folded: a cycle among the deferred
      // declarations, a reference to a non-`pub` / degraded /
      // unimported / unknown constant. A remaining `let` degrades
      // to a global variable (its initializer is checked and
      // initialized at runtime); a remaining `const` is rejected.
      let (decl, raw_expr) = remaining[0]
      if !decl.is_constant {
        degraded.set(decl.name, raw_expr)
        let _ = remaining.remove(0)
        continue
      }
      let visible : Map[String, SubExpr] = Map([])
      for (name, value) in imported_consts.to_array() {
        visible.set(name, value)
      }
      for (name, value) in local_consts.to_array() {
        visible.set(name, value)
      }
      for (name, value) in folded_const_values.to_array() {
        visible.set(name, value)
      }
      match first_unresolved_const_ref(raw_expr, visible) {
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
  let result : Array[SubConstDecl] = []
  for decl in consts {
    match decl.raw_init {
      Some(_) =>
        match degraded.get(decl.name) {
          Some(raw_expr) =>
            result.push({
              ..decl,
              value: SUnitLit,
              init: Some(extract_expr(raw_expr, ctx)),
              raw_init: None,
            })
          None =>
            result.push({
              ..decl,
              value: folded_values.get(decl.name).unwrap_or(SUnitLit),
              raw_init: None,
            })
        }
      None => result.push(decl)
    }
  }
  result
}

///|

///|
/// Check the initializers of degraded top-level `let`s (non-foldable
/// initializers) in an empty environment, against their declared
/// types, and return them in dependency order. A dependency is a
/// direct `TEVar` reference to another degraded `let` in the
/// initializer; folded constants and functions are not
/// dependencies. Cycles among degraded `let`s are rejected. A
/// degraded `let` of a reference-counted type (`String`, `Array`,
/// struct, enum, tuple, container, function value, ...) is rejected:
/// the global slot holding it has no runtime root registration, so
/// the cycle collector (`mb_collect_cycles`) could reclaim an object
/// still reachable only through the global. Scalar types only for
/// now (see `mb_init_top_lets` in lower.mbt).
fn check_top_lets(
  program : SubProgram,
  sigs : Map[String, FuncSig],
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  ctx : CheckCtx,
) -> Array[TopLet] raise FrontendError {
  let degraded : Array[SubConstDecl] = []
  for decl in program.consts {
    match decl.init {
      Some(_) => degraded.push(decl)
      None => ()
    }
  }
  if degraded.length() == 0 {
    return []
  }
  let checked : Map[String, TopLet] = Map([])
  for decl in degraded {
    let raw_init = match decl.init {
      Some(init) => init
      None =>
        raise FrontendError(
          "internal typecheck error: degraded constant '\{decl.name}' without an initializer",
        )
    }
    let res_ty = ty_to_res(resolve_decl_ty(decl.ty, ctx))
    if is_counted_ty(res_ty) {
      raise FrontendError(
        "top-level let '\{decl.name}' of reference-counted type \{res_name(res_ty)} is not supported in the subset; global variables holding counted objects have no runtime root registration",
      )
    }
    let init = check_expr_mut_try(
      raw_init,
      Map([]),
      Map([]),
      [],
      sigs,
      resolve_decl_ty(decl.ty, ctx),
      generic,
      records,
      seen,
      effects,
      None,
      ctx,
      Some(res_ty),
      false,
    )
    expect_strict(
      init.ty,
      decl.ty,
      "initializer of top-level let '\{decl.name}'",
    )
    checked.set(decl.name, { name: decl.name, ty: res_ty, init, })
  }
  // Dependency order: a `let` is emitted after every degraded `let`
  // its initializer directly reads. A cycle (or a self-reference)
  // leaves declarations unplaced and is rejected.
  let ordered : Array[TopLet] = []
  let placed : Map[String, Bool] = Map([])
  let remaining = degraded.copy()
  while remaining.length() > 0 {
    let mut progress = false
    let mut i = 0
    while i < remaining.length() {
      let decl = remaining[i]
      let top_let = checked.get(decl.name).unwrap()
      let mut ready = true
      for dep in top_let_dependencies(top_let.init) {
        if checked.contains(dep) && !placed.contains(dep) {
          ready = false
        }
      }
      if ready {
        ordered.push(top_let)
        placed.set(decl.name, true)
        let _ = remaining.remove(i)
        progress = true
      } else {
        i = i + 1
      }
    }
    if !progress {
      raise FrontendError(
        "top-level let '\{remaining[0].name}' has a dependency cycle in its initializer",
      )
    }
  }
  ordered
}

///|
/// The names of degraded `let`s directly read by a checked
/// initializer: every `TEVar` in the initializer tree. Folded
/// constants never reach this walk (they fold to literals at the
/// use site); local bindings introduced inside the initializer are
/// filtered out by the caller, which only treats names present in
/// the degraded-`let` table as dependencies.
fn top_let_dependencies(init : TypedExpr) -> Array[String] {
  let out : Array[String] = []
  fn walk(expr : TypedExpr) -> Unit {
    match expr.kind {
      TECall(_, args) =>
        for arg in args {
          walk(arg)
        }
      TEBin(_, lhs, rhs) => {
        walk(lhs)
        walk(rhs)
      }
      TEUn(_, operand) => walk(operand)
      TELet(_, rhs, body) => {
        walk(rhs)
        walk(body)
      }
      TELetDiscard(rhs, body) => {
        walk(rhs)
        walk(body)
      }
      TEIf(cond, then_expr, else_opt) => {
        walk(cond)
        walk(then_expr)
        match else_opt {
          Some(else_expr) => walk(else_expr)
          None => ()
        }
      }
      TEMatch(scrutinee, cases) => {
        walk(scrutinee)
        for case_ in cases {
          match case_.guard_ {
            Some(guard_expr) => walk(guard_expr)
            None => ()
          }
          walk(case_.body)
        }
      }
      TEReturn(value_opt) =>
        match value_opt {
          Some(value) => walk(value)
          None => ()
        }
      TESeq(exprs, last_expr) => {
        for front in exprs {
          walk(front)
        }
        walk(last_expr)
      }
      TEWhile(cond, body, else_opt, _) => {
        walk(cond)
        walk(body)
        match else_opt {
          Some(else_expr) => walk(else_expr)
          None => ()
        }
      }
      TEFor(binders, cond_opt, steps, body, else_opt, _, _) => {
        for (_, init) in binders {
          walk(init)
        }
        match cond_opt {
          Some(cond) => walk(cond)
          None => ()
        }
        for (_, step) in steps {
          walk(step)
        }
        walk(body)
        match else_opt {
          Some(else_expr) => walk(else_expr)
          None => ()
        }
      }
      TEForEach(_, lo, hi, body, else_opt, _, _, _) => {
        walk(lo)
        walk(hi)
        walk(body)
        match else_opt {
          Some(else_expr) => walk(else_expr)
          None => ()
        }
      }
      TEForEachArray(_, iterable, init_pairs, continue_pairs, body, else_opt, _) => {
        walk(iterable)
        for (_, init) in init_pairs {
          walk(init)
        }
        for (_, cont) in continue_pairs {
          walk(cont)
        }
        walk(body)
        match else_opt {
          Some(else_expr) => walk(else_expr)
          None => ()
        }
      }
      TELetMut(_, rhs, body) => {
        walk(rhs)
        walk(body)
      }
      TEAssign(_, rhs, _) => walk(rhs)
      TELabelledBlock(_, body) => walk(body)
      TEArrayLit(elements) =>
        for element in elements {
          walk(element)
        }
      TEIndexGet(array, index) => {
        walk(array)
        walk(index)
      }
      TEIndexSet(array, index, value, _) => {
        walk(array)
        walk(index)
        walk(value)
      }
      TELength(target) => walk(target)
      TEPush(_, value) => walk(value)
      TEAppend(_, other) => walk(other)
      TEMap(target, fun) => {
        walk(target)
        walk(fun)
      }
      TEFilter(target, fun) => {
        walk(target)
        walk(fun)
      }
      TETostring(target) => walk(target)
      TETostringRadix(target, radix) => {
        walk(target)
        walk(radix)
      }
      TEPrint(target, _) => walk(target)
      TEAssertEq(lhs, rhs) => {
        walk(lhs)
        walk(rhs)
      }
      TEAssertTrue(target) => walk(target)
      TEAssertFalse(target) => walk(target)
      TEParseInt(target) => walk(target)
      TEParseInt64(target) => walk(target)
      TEParseUInt(target) => walk(target)
      TEParseUInt64(target) => walk(target)
      TEParseDouble(target) => walk(target)
      TEGetenv(target) => walk(target)
      TESetenv(key, value) => {
        walk(key)
        walk(value)
      }
      TEUnsetenv(target) => walk(target)
      TEFileRead(target) => walk(target)
      TEFileWrite(path, data) => {
        walk(path)
        walk(data)
      }
      TEFileExists(target) => walk(target)
      TEGet(target, index) => {
        walk(target)
        walk(index)
      }
      TESet(_, _, target, value) => {
        walk(target)
        walk(value)
      }
      TEContains(target, value) => {
        walk(target)
        walk(value)
      }
      TESlice(target, start, end_opt) => {
        walk(target)
        walk(start)
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TERev(target) => walk(target)
      TECopy(target) => walk(target)
      TEContainsAll(target, other) => {
        walk(target)
        walk(other)
      }
      TEConcat(target, other) => {
        walk(target)
        walk(other)
      }
      TEArrayView(target, start_opt, end_opt) => {
        walk(target)
        match start_opt {
          Some(start) => walk(start)
          None => ()
        }
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEMutArrayView(target, start_opt, end_opt) => {
        walk(target)
        match start_opt {
          Some(start) => walk(start)
          None => ()
        }
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEExactView(target, start_opt, end_opt) => {
        walk(target)
        match start_opt {
          Some(start) => walk(start)
          None => ()
        }
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEByteConv(argument) => walk(argument)
      TELNot(argument) => walk(argument)
      TECharFromInt(argument) => walk(argument)
      TECharToInt(argument) => walk(argument)
      TEBoolToInt(argument) => walk(argument)
      TECharToUInt(argument) => walk(argument)
      TEBytesMake(len, init) => {
        walk(len)
        walk(init)
      }
      TEBytesFromArray(target) => walk(target)
      TEFixedArrayMake(len, init, _) => {
        walk(len)
        walk(init)
      }
      TEUninitMake(len, _) => walk(len)
      TEFixedArrayMakei(len, fun, _) => {
        walk(len)
        walk(fun)
      }
      TEArrayMakei(len, fun, _) => {
        walk(len)
        walk(fun)
      }
      TEFixedArrayFromArray(target, _) => walk(target)
      TEArrayFromFixedArray(target, _) => walk(target)
      TEIsEmpty(target) => walk(target)
      TEStringToBytes(target) => walk(target)
      TEBytesToArray(target) => walk(target)
      TEBytesAdd(lhs, rhs) => {
        walk(lhs)
        walk(rhs)
      }
      TEBytesMakei(len, fun) => {
        walk(len)
        walk(fun)
      }
      TEBytesGetView(target, start_opt, end_opt) => {
        walk(target)
        match start_opt {
          Some(start) => walk(start)
          None => ()
        }
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEArrayViewGetView(target, start_opt, end_opt) => {
        walk(target)
        match start_opt {
          Some(start) => walk(start)
          None => ()
        }
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEArrayGetView(target, start_opt, end_opt) => {
        walk(target)
        match start_opt {
          Some(start) => walk(start)
          None => ()
        }
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEClampedView(target, start_opt, end_opt) => {
        walk(target)
        match start_opt {
          Some(start) => walk(start)
          None => ()
        }
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEArrayClampedView(target, start_opt, end_opt) => {
        walk(target)
        match start_opt {
          Some(start) => walk(start)
          None => ()
        }
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEMutClampedView(target, start_opt, end_opt) => {
        walk(target)
        match start_opt {
          Some(start) => walk(start)
          None => ()
        }
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEStartOffset(target) => walk(target)
      TEUnsafeGet(target, index) => {
        walk(target)
        walk(index)
      }
      TEUnsafeSet(target, index, value) => {
        walk(target)
        walk(index)
        walk(value)
      }
      TEUnsafeView(target, start, end) => {
        walk(target)
        walk(start)
        walk(end)
      }
      TEBlitFromArray(target, source, dst_offset_opt) => {
        walk(target)
        walk(source)
        match dst_offset_opt {
          Some(dst_offset) => walk(dst_offset)
          None => ()
        }
      }
      TEFixedArrayFill(target, start, value, len) => {
        walk(target)
        walk(start)
        walk(value)
        walk(len)
      }
      TEIsSorted(target_expr, _) => walk(target_expr)
      TEFixedArrayCopy(dst, dst_offset, src, src_offset, len) => {
        walk(dst)
        walk(dst_offset)
        walk(src)
        walk(src_offset)
        walk(len)
      }
      TEUninitMakeWithBlit(src, allocate_len, src_offset, dst_offset, blit_len) => {
        walk(src)
        walk(allocate_len)
        walk(src_offset)
        walk(dst_offset)
        walk(blit_len)
      }
      TEUninitMakeAndBlit(src, allocate_len, len, src_offset, dst_offset) => {
        walk(src)
        walk(allocate_len)
        walk(len)
        walk(src_offset)
        walk(dst_offset)
      }
      TEUninitMakeWithInitBlit(
        src,
        allocate_len,
        init,
        src_offset,
        dst_offset,
        blit_len,
      ) => {
        walk(src)
        walk(allocate_len)
        walk(init)
        walk(src_offset)
        walk(dst_offset)
        walk(blit_len)
      }
      TEToOwned(target) => walk(target)
      TEBytesSubbytes(target, start, end_opt) => {
        walk(target)
        walk(start)
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEStringContains(target, sub) => {
        walk(target)
        walk(sub)
      }
      TESubstring(target, start, end_opt) => {
        walk(target)
        walk(start)
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEStringRangeEqual(target, start, other, other_start, len) => {
        walk(target)
        walk(start)
        walk(other)
        walk(other_start)
        walk(len)
      }
      TEBytesRangeEqual(target, start, other, other_start, len) => {
        walk(target)
        walk(start)
        walk(other)
        walk(other_start)
        walk(len)
      }
      TEStringToView(target) => walk(target)
      TEBytesViewEq(lhs, rhs) => {
        walk(lhs)
        walk(rhs)
      }
      TEContainerEq(lhs, rhs) => {
        walk(lhs)
        walk(rhs)
      }
      TEBytesExactView(target, start_opt, end_opt) => {
        walk(target)
        match start_opt {
          Some(start) => walk(start)
          None => ()
        }
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEBytesArrayClampedView(target, start_opt, end_opt) => {
        walk(target)
        match start_opt {
          Some(start) => walk(start)
          None => ()
        }
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEBytesClampedView(target, start_opt, end_opt) => {
        walk(target)
        match start_opt {
          Some(start) => walk(start)
          None => ()
        }
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEBytesUnsafeView(target, start, end) => {
        walk(target)
        walk(start)
        walk(end)
      }
      TEBytesReadInt(target, index, _) => {
        walk(target)
        walk(index)
      }
      TEV128(_, args) =>
        for arg in args {
          walk(arg)
        }
      TEPrim(_, args) =>
        for arg in args {
          walk(arg)
        }
      TEBytesWriteInt(target, index, value, _) => {
        walk(target)
        walk(index)
        walk(value)
      }
      TEUnsafeMutView(target, start, end) => {
        walk(target)
        walk(start)
        walk(end)
      }
      TEStringGetView(target, start_opt, end_opt) => {
        walk(target)
        match start_opt {
          Some(start) => walk(start)
          None => ()
        }
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEStringViewGetView(target, start_opt, end_opt) => {
        walk(target)
        match start_opt {
          Some(start) => walk(start)
          None => ()
        }
        match end_opt {
          Some(end) => walk(end)
          None => ()
        }
      }
      TEStringCodeUnits(target) => walk(target)
      TEStringViewIter(target) => walk(target)
      TEStringFind(target, sub) => {
        walk(target)
        walk(sub)
      }
      TEStringSplit(target, sep) => {
        walk(target)
        walk(sep)
      }
      TEStringTrim(target, chars_opt) => {
        walk(target)
        match chars_opt {
          Some(chars) => walk(chars)
          None => ()
        }
      }
      TEStringCase(target, _) => walk(target)
      TEClosure(_, _, body, _) => walk(body)
      TECallExpr(callee, args) => {
        walk(callee)
        for arg in args {
          walk(arg)
        }
      }
      TEEffectCall(_, _, args, _) =>
        for arg in args {
          walk(arg)
        }
      TEHandle(body, _, clauses) => {
        walk(body)
        for clause in clauses {
          walk(clause)
        }
      }
      TETry(body, cases) => {
        walk(body)
        for case_ in cases {
          match case_.guard_ {
            Some(g) => walk(g)
            None => ()
          }
          walk(case_.body)
        }
      }
      TERaise(value) => walk(value)
      TEResume(value_opt) =>
        match value_opt {
          Some(value) => walk(value)
          None => ()
        }
      TEStructLit(_, fields) =>
        for (_, field_expr) in fields {
          walk(field_expr)
        }
      TEField(receiver, _, _) => walk(receiver)
      TEFieldSet(receiver, _, value, _) => {
        walk(receiver)
        walk(value)
      }
      TEEnumConstr(_, _, args) =>
        for arg in args {
          walk(arg)
        }
      TETupleLit(elements) =>
        for element in elements {
          walk(element)
        }
      TETupleField(receiver, _) => walk(receiver)
      TELetPattern(_, rhs, body) => {
        walk(rhs)
        walk(body)
      }
      TEImplCall(_, receiver, args) => {
        walk(receiver)
        for arg in args {
          walk(arg)
        }
      }
      TEHashMapNew(elements, _) =>
        for element in elements {
          walk(element)
        }
      TEContinue(values, _) =>
        for value in values {
          walk(value)
        }
      TEHashSetNew(elements, _) =>
        for element in elements {
          walk(element)
        }
      TEHashMapSet(_, _, _, key, value) => {
        walk(key)
        walk(value)
      }
      TEHashMapGet(target, key) => {
        walk(target)
        walk(key)
      }
      TEHashMapRemove(_, _, _, key) => walk(key)
      TEHashMapContains(target, key) => {
        walk(target)
        walk(key)
      }
      TEHashSetInsert(_, _, value) => walk(value)
      TEHashSetRemove(_, _, value) => walk(value)
      TEHashSetContains(target, value) => {
        walk(target)
        walk(value)
      }
      TEHashSetToArray(target) => walk(target)
      TEHashSetAlgebra(_, target, other) => {
        walk(target)
        walk(other)
      }
      TEHashSetPredicate(_, target, other) => {
        walk(target)
        walk(other)
      }
      TEHashMapMerge(target, other) => {
        walk(target)
        walk(other)
      }
      TEHashMapRetain(_, _, _, fun) => walk(fun)
      TEHashSetRetain(_, _, fun) => walk(fun)
      TEContainerClear(_, _) => ()
      TEContainerIsEmpty(target) => walk(target)
      TEHashMapGetOrDefault(target, key, default) => {
        walk(target)
        walk(key)
        walk(default)
      }
      TEHashMapUpdate(_, _, _, key, fun) => {
        walk(key)
        walk(fun)
      }
      TEHashMapRemoveAndGet(_, _, _, key) => walk(key)
      TEHashMapGetOrInit(_, _, _, key, fun) => {
        walk(key)
        walk(fun)
      }
      TEHashMapUpdateOrDefault(_, _, _, key, default, fun) => {
        walk(key)
        walk(default)
        walk(fun)
      }
      TEHashMapEach(_, _, _, fun) => walk(fun)
      TEHashMapFilter(target, _, _, fun) => {
        walk(target)
        walk(fun)
      }
      TEHashMapToArray(target, _, _) => walk(target)
      TEHashMapFromIter(target, _, _) => walk(target)
      TEHashMapCopy(target) => walk(target)
      TEHashSetCopy(target) => walk(target)
      TEHashMapIter(_) => ()
      TEHashMapKeys(target) => walk(target)
      TEHashMapValues(target) => walk(target)
      TEHashSetIter(_) => ()
      TEIter(target) => walk(target)
      TEIterConstr(hint, next, _) => {
        match hint {
          Some(h) => walk(h)
          None => ()
        }
        walk(next)
      }
      TEAscribe(inner) => walk(inner)
      TEIterRev(target) => walk(target)
      TEIter2(target) => walk(target)
      TERange(lo, hi, _, _, _) => {
        walk(lo)
        walk(hi)
      }
      TEIterMap(target, fun) => {
        walk(target)
        walk(fun)
      }
      TEIterFilter(target, fun) => {
        walk(target)
        walk(fun)
      }
      TEIterTake(target, count) => {
        walk(target)
        walk(count)
      }
      TEIterDrop(target, count) => {
        walk(target)
        walk(count)
      }
      TEIterZip(target, other) => {
        walk(target)
        walk(other)
      }
      TEIterConcat(target, other) => {
        walk(target)
        walk(other)
      }
      TEIterFindFirst(target, fun) => {
        walk(target)
        walk(fun)
      }
      TEIterAny(target, fun) => {
        walk(target)
        walk(fun)
      }
      TEIterAll(target, fun) => {
        walk(target)
        walk(fun)
      }
      TEIterFold(target, init, fun) => {
        walk(target)
        walk(init)
        walk(fun)
      }
      TEIterTakeWhile(target, fun) => {
        walk(target)
        walk(fun)
      }
      TEIterDropWhile(target, fun) => {
        walk(target)
        walk(fun)
      }
      TEIterFilterMap(target, fun) => {
        walk(target)
        walk(fun)
      }
      TEIterFlatMap(target, fun) => {
        walk(target)
        walk(fun)
      }
      TEIterMapWhile(target, fun) => {
        walk(target)
        walk(fun)
      }
      TEIterCollect(target) => walk(target)
      TEIterCount(target) => walk(target)
      TEIterNext(target) => walk(target)
      TEIterEach(target, fun) => {
        walk(target)
        walk(fun)
      }
      TEVar(name) => out.push(name)
      TEIntLit(_)
      | TEInt64Lit(_)
      | TEUIntLit(_)
      | TEUInt64Lit(_)
      | TEFloatLit(_)
      | TEDoubleLit(_)
      | TEBoolLit(_)
      | TEUnitLit
      | TEStringLit(_)
      | TERevInPlace(_, _)
      | TESort(_, _)
      | TEByteLit(_)
      | TECharLit(_)
      | TEBytesLit(_) => ()
      TERevInPlaceView(receiver, _) => walk(receiver)
      TESortView(receiver, _) => walk(receiver)
      TESortBy(_, _, cmp) => walk(cmp)
      TESortByView(receiver, _, cmp) => {
        walk(receiver)
        walk(cmp)
      }
      TESortByKey(_, _, _, map) => walk(map)
      TESortByKeyView(receiver, _, _, map) => {
        walk(receiver)
        walk(map)
      }
      TEBreak(value_opt, _) =>
        match value_opt {
          Some(value) => walk(value)
          None => ()
        }
    }
  }
  walk(init)
  out
}

///|
fn check_program(
  program : SubProgram,
  check_tests : Bool,
) -> TypedProgram raise FrontendError {
  let effects : Map[String, SubEffect] = Map([])
  for effect in program.effects {
    effects.set(effect.name, effect)
  }
  // ---- struct / enum / trait / impl tables ----
  // Generic declarations (with `type_params`) are kept apart: only
  // concrete declarations and their materialized instances are
  // lowered. A generic declaration that is never instantiated is
  // dropped, exactly like an uncalled generic function.
  let structs : Map[String, SubStruct] = Map([])
  let generic_structs : Map[String, SubStruct] = Map([])
  for decl in program.structs {
    if structs.contains(decl.name) || generic_structs.contains(decl.name) {
      raise FrontendError("duplicate type definition '\{decl.name}'")
    }
    let field_names : Array[String] = []
    for field in decl.fields {
      if field_names.contains(field.name) {
        raise FrontendError(
          "duplicate field '\{field.name}' in struct '\{decl.name}'",
        )
      }
      field_names.push(field.name)
    }
    if decl.type_params.length() == 0 {
      structs.set(decl.name, decl)
    } else {
      generic_structs.set(decl.name, decl)
    }
  }
  let enums : Map[String, SubEnum] = Map([])
  let generic_enums : Map[String, SubEnum] = Map([])
  // Built-in `Option[T]` (see `builtin_option_decl`): registered
  // before user declarations so a user `Option` / `Some` / `None`
  // collides with it in the duplicate checks below.
  generic_enums.set("Option", builtin_option_decl())
  // Built-in `Result[T, E]` (see `builtin_result_decl`): registered
  // before user declarations so a user `Result` / `Ok` / `Err`
  // collides with it in the duplicate checks below.
  generic_enums.set("Result", builtin_result_decl())
  // Built-in `Failure` exception (see `builtin_failure_decl`):
  // a concrete enum so `raise Failure` / `raise Failure("...")`
  // and `raise Failure` signatures resolve; user `Failure` /
  // `Failure` variant declarations collide as duplicates.
  enums.set("Failure", builtin_failure_decl())
  let variant_owners : Map[String, String] = Map([])
  variant_owners.set("Some", "Option")
  variant_owners.set("None", "Option")
  variant_owners.set("Err", "Result")
  variant_owners.set("Ok", "Result")
  variant_owners.set("Failure", "Failure")
  for decl in program.enums {
    if enums.contains(decl.name) ||
      generic_enums.contains(decl.name) ||
      structs.contains(decl.name) ||
      generic_structs.contains(decl.name) {
      raise FrontendError("duplicate type definition '\{decl.name}'")
    }
    for variant in decl.variants {
      // Variant names are namespaced by package: imported
      // declarations arrive prefixed (`alias__Variant`), so two
      // packages may each declare `Circle` and the merged program
      // still sees distinct keys. The built-in variants
      // (`Some`/`None`/`Failure`) stay bare, so a user declaration
      // of one of them still collides here. Within one package the
      // names are unchanged, so a duplicate inside one declaration
      // (or across two declarations of the same package) still
      // errors, with the name as it appears in the merged program.
      if variant_owners.contains(variant.name) {
        raise FrontendError(
          "duplicate variant name '\{variant.name}' (already declared in enum '\{variant_owners.get(variant.name).unwrap_or("")}')",
        )
      }
      variant_owners.set(variant.name, decl.name)
      // Function types are allowed here too: a function value is a
      // headed kind-3 closure environment, like an `Array[...]` /
      // named struct/enum argument, and `check_heap_field_type`
      // (below) validates the full recursive shape. `TyVar`s and
      // `TyNamedArgs` are allowed for generic declarations; the
      // type-parameter validation below checks they are declared.
      for arg_ty in variant.args {
        match arg_ty {
          TyInt
          | TyBool
          | TyString
          | TyArray(_)
          | TyTuple(_)
          | TyMap(_, _)
          | TySet(_)
          | TyNamed(_)
          | TyNamedArgs(_, _)
          | TyVar(_)
          | TyFn(_, _) => ()
          _ =>
            raise FrontendError(
              "enum '\{decl.name}' variant '\{variant.name}' has unsupported argument type \{ty_name(arg_ty)}; enum variant arguments must be Int, Bool, String, Array[...], a tuple type, a function type or a named struct/enum type in the subset",
            )
        }
      }
    }
    if decl.type_params.length() == 0 {
      enums.set(decl.name, decl)
    } else {
      generic_enums.set(decl.name, decl)
    }
  }
  // Validate generic declaration bodies: every `TyVar` must be one
  // of the declaration's own type parameters, and every
  // `TyNamedArgs` must name a generic declaration with matching
  // arity. Concrete declarations are validated the same way with an
  // empty parameter list (a `TyVar` there is an error).
  for decl in program.structs {
    for field in decl.fields {
      check_decl_type_vars(
        field.ty,
        decl.type_params,
        structs,
        enums,
        generic_structs,
        generic_enums,
        "struct '\{decl.name}' field '\{field.name}'",
      )
    }
  }
  for decl in program.enums {
    for variant in decl.variants {
      for arg_ty in variant.args {
        check_decl_type_vars(
          arg_ty,
          decl.type_params,
          structs,
          enums,
          generic_structs,
          generic_enums,
          "enum '\{decl.name}' variant '\{variant.name}' argument",
        )
      }
    }
  }
  // Materialize every generic instance mentioned by function
  // signatures or (concrete) declaration bodies. Generic fields
  // mentioning `TyVar` are only reachable through instances, so
  // they are validated per instance below.
  let materialized_structs : Array[SubStruct] = []
  let materialized_enums : Array[SubEnum] = []
  materialize_type_instances(
    structs, enums, generic_structs, generic_enums, program, materialized_structs,
    materialized_enums,
  )
  // Validate struct field types now that all enums (including
  // materialized instances) are known. Heap-object fields (String,
  // Array[...], named struct/enum) are supported: struct/enum
  // objects carry a per-type drop helper that decrefs their
  // counted fields when the object reaches refcount zero
  // (see `lower_drop_helper`).
  for decl in program.structs {
    if decl.type_params.length() != 0 {
      continue
    }
    for field in decl.fields {
      let _ = resolve_named_ty_with_generic(
        field.ty,
        structs,
        enums,
        generic_structs,
        generic_enums,
      )
    }
  }
  // Struct/enum types reachable through a struct field or enum
  // variant argument must themselves be declared; `resolve_named_ty`
  // above already rejects unknown names. Function types are allowed
  // in field/variant positions: a function value is a headed kind-3
  // closure environment (the same representation as an `Array`
  // element), and the drop helpers already route it through
  // `mb_drop_closure_env`.
  for decl in program.structs {
    if decl.type_params.length() != 0 {
      continue
    }
    for field in decl.fields {
      check_heap_field_type(
        field.ty,
        structs,
        enums,
        generic_structs,
        generic_enums,
        "struct '\{decl.name}' field '\{field.name}'",
      )
    }
  }
  for decl in program.enums {
    if decl.type_params.length() != 0 {
      continue
    }
    for variant in decl.variants {
      for arg_ty in variant.args {
        check_heap_field_type(
          arg_ty,
          structs,
          enums,
          generic_structs,
          generic_enums,
          "enum '\{decl.name}' variant '\{variant.name}' argument",
        )
      }
    }
  }
  // Materialized instances are concrete by construction; validate
  // them the same way so an instance of a generic declaration with
  // an unknown nested type is still caught.
  for decl in materialized_structs {
    for field in decl.fields {
      // `TyNamedArgs` in a substituted instance (e.g. a field of
      // `Box[T]` written `Wrapper[T]`) is a concrete occurrence
      // whose instance must exist; `resolve_named_ty_with_generic`
      // names it (and `ensure`-style materialization already ran
      // during `materialize_type_instances` for the seeded set).
      let _ = resolve_named_ty_with_generic(
        field.ty,
        structs,
        enums,
        generic_structs,
        generic_enums,
      )
      check_heap_field_type(
        field.ty,
        structs,
        enums,
        generic_structs,
        generic_enums,
        "struct '\{decl.name}' field '\{field.name}'",
      )
    }
  }
  for decl in materialized_enums {
    for variant in decl.variants {
      for arg_ty in variant.args {
        let _ = resolve_named_ty_with_generic(
          arg_ty, structs, enums, generic_structs, generic_enums,
        )
        check_heap_field_type(
          arg_ty,
          structs,
          enums,
          generic_structs,
          generic_enums,
          "enum '\{decl.name}' variant '\{variant.name}' argument",
        )
      }
    }
  }
  let traits : Map[String, SubTrait] = Map([])
  for decl in program.traits {
    if traits.contains(decl.name) {
      raise FrontendError("duplicate trait definition '\{decl.name}'")
    }
    traits.set(decl.name, decl)
  }
  // Super-trait surface validation: every named super-trait must
  // be declared, and the chain must be acyclic. Sub-trait
  // constraints do not imply super-trait impls yet (#496), so
  // this is the only super-trait check the subset performs.
  for decl in program.traits {
    for super_name in decl.supers {
      if !traits.contains(super_name) {
        raise FrontendError(
          "trait '\{decl.name}' extends unknown super-trait '\{super_name}'",
        )
      }
    }
  }
  fn visit_super_chain(
    name : String,
    stack : Array[String],
  ) -> Unit raise FrontendError {
    if stack.contains(name) {
      raise FrontendError(
        "trait super-trait cycle detected: \{stack.join(" -> ")} -> \{name}",
      )
    }
    match traits.get(name) {
      Some(decl) =>
        for super_name in decl.supers {
          visit_super_chain(super_name, stack + [name])
        }
      None => ()
    }
  }
  for decl in program.traits {
    visit_super_chain(decl.name, [])
  }
  // Top-level constants: validate the declared type, the folded
  // initializer's type, and name uniqueness. The folded initializer
  // is a literal, so it is checked with an empty environment (no
  // local bindings); a constant's initializer never references
  // another constant in the subset (folding rejected non-literals).
  let const_table : Map[String, SubConstDecl] = Map([])
  for decl in program.consts {
    if const_table.contains(decl.name) {
      raise FrontendError("duplicate constant definition '\{decl.name}'")
    }
    const_table.set(decl.name, decl)
  }
  // Validate each constant's declared type (named types must be
  // declared) and that it resolves to a representable ResTy. The
  // initializer literal is type-checked against the declared type
  // at each use site (see `check_expr_mut` SVar folding); the
  // literal-only fold guarantees it is a single literal.
  for decl in program.consts {
    let _ = resolve_decl_ty(decl.ty, {
      consts: const_table,
      structs,
      enums,
      generic_structs,
      generic_enums,
      traits,
      impls: Map([]),
      generic_impls: Map([]),
      impl_templates: [],
      impl_records: [],
      impl_seen: Map([]),
      // `Failure` is a synthesized builtin, not a program
      // declaration, so it must be listed explicitly for variant
      // lookups (a bare `Failure("...")` construction outside a
      // `raise` resolves through this list).
      enum_decls: program.enums + [builtin_failure_decl()],
      materialized_structs: [],
      materialized_enums: [],
      builtin_methods: Map([]),
      failure_enum_used: false,
    })
  }
  let impls : Map[String, SubImpl] = Map([])
  let impl_func_names : Map[String, Bool] = Map([])
  for impl_decl in program.impls {
    // Primitive impls (`impl Trait for Primitive with fn m(...) =
    // "%name"`) skip the trait/declared-type validation: their
    // signatures are resolved explicitly at extraction
    // (`prim_impl_sig`/`prim_impl_ret`), and per-file builtin
    // compiles may not have the trait file in scope. They are
    // registered under the primitive's bare name so trait method
    // calls on primitives dispatch through `find_impl`.
    if impl_decl.is_prim {
      let key = impl_key(impl_self_base(impl_decl), impl_decl.method)
      if impls.contains(key) {
        raise FrontendError(
          "duplicate impl of method '\{impl_decl.method}' for type '\{impl_self_base(impl_decl)}'",
        )
      }
      impls.set(key, impl_decl)
      let lowered = impl_func_name(impl_decl)
      if impl_func_names.contains(lowered) {
        raise FrontendError("duplicate impl function '\{lowered}'")
      }
      impl_func_names.set(lowered, true)
      continue
    }
    let trait_decl = match traits.get(impl_decl.trait_name) {
      Some(decl) => decl
      None =>
        raise FrontendError("impl for unknown trait '\{impl_decl.trait_name}'")
    }
    let trait_method = match find_trait_method(trait_decl, impl_decl.method) {
      Some(method) => method
      None =>
        raise FrontendError(
          "trait '\{impl_decl.trait_name}' has no method '\{impl_decl.method}'",
        )
    }
    let self_base = impl_self_base(impl_decl)
    let decl_base = if impl_decl.is_builtin {
      // Builtin self types have no struct/enum declaration to
      // validate against; they are registered under their bare
      // builtin name instead.
      None
    } else {
      impl_self_decl_base(impl_decl, generic_structs, generic_enums)
    }
    // Tuple self types need no struct/enum declaration; every
    // other non-builtin self type must be declared.
    let needs_decl = match impl_decl.self_ty {
      TyTuple(_) => false
      _ => true
    }
    if !impl_decl.is_builtin &&
      needs_decl &&
      !structs.contains(self_base) &&
      !enums.contains(self_base) &&
      !generic_structs.contains(self_base) &&
      !generic_enums.contains(self_base) &&
      decl_base is None {
      raise FrontendError(
        "impl self type '\{self_base}' is not a declared struct or enum",
      )
    }
    // A generic impl's self type must be `TyNamedArgs` over the
    // generic declaration, with every argument mentioning an
    // impl-level quantifier parameter; a concrete impl's self type
    // must be `TyNamed`.
    match impl_decl.self_ty {
      TyNamed(name) =>
        if impl_decl.impl_type_params.length() != 0 {
          raise FrontendError(
            "impl of '\{impl_decl.trait_name}.\{impl_decl.method}' for '\{name}' declares impl type parameter(s) but the self type takes no type arguments",
          )
        }
      TyNamedArgs(name, args) => {
        if impl_decl.impl_type_params.length() == 0 {
          raise FrontendError(
            "impl of '\{impl_decl.trait_name}.\{impl_decl.method}' for '\{name}' takes type arguments but declares no impl type parameter(s)",
          )
        }
        let decl_params = match generic_structs.get(name) {
          Some(decl) => decl.type_params
          _ =>
            match generic_enums.get(name) {
              Some(decl) => decl.type_params
              _ =>
                raise FrontendError(
                  "impl self type '\{name}' is not a generic struct or enum",
                )
            }
        }
        if decl_params.length() != args.length() {
          raise FrontendError(
            "impl self type '\{name}' expects \{decl_params.length()} type argument(s), got \{args.length()}",
          )
        }
        for arg in args {
          check_decl_type_vars(
            arg,
            impl_decl.impl_type_params,
            structs,
            enums,
            generic_structs,
            generic_enums,
            "impl '\{impl_decl.trait_name}.\{impl_decl.method}' self type",
          )
        }
        // Every impl-level parameter must be determined by the
        // self type's arguments, otherwise no call site can infer
        // it from the receiver type.
        for param in impl_decl.impl_type_params {
          let mut determined = false
          for arg in args {
            if ty_mentions_var(arg, param) {
              determined = true
            }
          }
          if !determined {
            raise FrontendError(
              "impl type parameter '\{param}' of '\{impl_decl.trait_name}.\{impl_decl.method}' is not determined by the self type '\{ty_name(impl_decl.self_ty)}'",
            )
          }
        }
      }
      // A generic builtin container self type (`impl[T] Trait for
      // Array[T]`): the element argument may mention impl-level
      // quantifier parameters, and every impl-level parameter must
      // be determined by the self type so a call site can infer it
      // from the receiver's concrete element type.
      TyArray(elem)
      | TyFixedArray(elem)
      | TyArrayView(elem)
      | TyMutArrayView(elem)
      | TyReadOnlyArray(elem)
      | TyUninitializedArray(elem) =>
        if impl_decl.impl_type_params.length() == 0 {
          // Concrete container impl (`impl Trait for Array[Int]`)
          // with no quantifier: allowed, registered under the base
          // name like any other concrete builtin impl.
        } else {
          check_decl_type_vars(
            elem,
            impl_decl.impl_type_params,
            structs,
            enums,
            generic_structs,
            generic_enums,
            "impl '\{impl_decl.trait_name}.\{impl_decl.method}' self type",
          )
          for param in impl_decl.impl_type_params {
            if !ty_mentions_var(elem, param) {
              raise FrontendError(
                "impl type parameter '\{param}' of '\{impl_decl.trait_name}.\{impl_decl.method}' is not determined by the self type '\{ty_name(impl_decl.self_ty)}'",
              )
            }
          }
        }
      // A tuple self type (`(T0, T1)`): each element may mention
      // impl-level quantifier parameters, and every impl-level
      // parameter must be determined by some element so a call
      // site can infer it from the receiver's element types.
      TyTuple(elems) =>
        if impl_decl.impl_type_params.length() == 0 {
          // Concrete tuple impl (`impl Trait for (Int, String)`)
          // with no quantifier: allowed, registered under its
          // encoded self type like any other concrete impl.
        } else {
          for elem in elems {
            check_decl_type_vars(
              elem,
              impl_decl.impl_type_params,
              structs,
              enums,
              generic_structs,
              generic_enums,
              "impl '\{impl_decl.trait_name}.\{impl_decl.method}' self type",
            )
          }
          for param in impl_decl.impl_type_params {
            let mut determined = false
            for elem in elems {
              if ty_mentions_var(elem, param) {
                determined = true
              }
            }
            if !determined {
              raise FrontendError(
                "impl type parameter '\{param}' of '\{impl_decl.trait_name}.\{impl_decl.method}' is not determined by the self type '\{ty_name(impl_decl.self_ty)}'",
              )
            }
          }
        }
      _ => ()
    }
    for (param, trait_name) in impl_decl.impl_constraints {
      if !impl_decl.impl_type_params.contains(param) {
        raise FrontendError(
          "impl of '\{impl_decl.trait_name}.\{impl_decl.method}' constrains unknown impl type parameter '\{param}'",
        )
      }
      if !traits.contains(trait_name) {
        raise FrontendError(
          "impl of '\{impl_decl.trait_name}.\{impl_decl.method}' has an impl-level constraint on '\{param}' requiring unknown trait '\{trait_name}'",
        )
      }
    }
    if impl_decl.params.length() != trait_method.params.length() {
      raise FrontendError(
        "impl of '\{impl_decl.trait_name}.\{impl_decl.method}' for '\{self_base}' has \{impl_decl.params.length()} parameter(s), but the trait declares \{trait_method.params.length()}",
      )
    }
    if impl_decl.type_params.length() != trait_method.type_params.length() {
      raise FrontendError(
        "impl of '\{impl_decl.trait_name}.\{impl_decl.method}' for '\{self_base}' declares \{impl_decl.type_params.length()} type parameter(s), but the trait method declares \{trait_method.type_params.length()}",
      )
    }
    for (param, trait_name) in impl_decl.constraints {
      if !impl_decl.type_params.contains(param) {
        raise FrontendError(
          "impl of '\{impl_decl.trait_name}.\{impl_decl.method}' for '\{self_base}' constrains unknown type parameter '\{param}'",
        )
      }
      if !traits.contains(trait_name) {
        raise FrontendError(
          "impl of '\{impl_decl.trait_name}.\{impl_decl.method}' for '\{self_base}' has a constraint on '\{param}' requiring unknown trait '\{trait_name}'",
        )
      }
    }
    let key = impl_key(self_base, impl_decl.method)
    if impls.contains(key) {
      raise FrontendError(
        "duplicate impl of method '\{impl_decl.method}' for type '\{self_base}'",
      )
    }
    impls.set(key, impl_decl)
    // A concrete instance impl (`impl Greeter for Box[Int]`) lowers
    // to `impl_<Trait>_<instance name>_<method>`, not to the base
    // name `impl_func_name` would build; keep the two unique alike.
    let lowered = match impl_decl.self_ty {
      TyNamed(name) if decl_base is Some(_) =>
        "impl_" + impl_decl.trait_name + "_" + name + "_" + impl_decl.method
      _ => impl_func_name(impl_decl)
    }
    if impl_func_names.contains(lowered) {
      raise FrontendError("duplicate impl function '\{lowered}'")
    }
    impl_func_names.set(lowered, true)
  }
  let generic_impls : Map[String, SubImpl] = Map([])
  let impl_records : Array[(String, Array[Ty])] = []
  let impl_seen : Map[String, Bool] = Map([])
  let impl_templates : Array[SubImpl] = []
  for impl_decl in program.impls {
    if impl_decl.type_params.length() != 0 ||
      impl_decl.impl_type_params.length() != 0 {
      generic_impls.set(impl_func_name(impl_decl), impl_decl)
    }
    if impl_decl.impl_type_params.length() != 0 {
      impl_templates.push(impl_decl)
    }
  }
  // Register ordinary `Type::method` declarations on builtin
  // receivers (see `SubFunc.receiver`) for dot-call dispatch. The
  // declaration itself flows through the ordinary `sigs`/`plain`/
  // generic machinery below under its qualified internal name;
  // this table only maps `(receiver, method)` -> declaration so
  // `SMethodCall` can find it from a receiver's `ResTy`.
  let builtin_methods : Map[String, SubFunc] = Map([])
  for func in program.funcs {
    match func.receiver {
      Some(recv) => {
        // The declaration's internal name is `Recv::method`
        // (possibly alias-prefixed when imported); the method
        // name is the part after the last `::`.
        let parts = func.name.split("::").to_array()
        let method_name = parts[parts.length() - 1].to_owned()
        let key = builtin_method_key(recv, method_name)
        if builtin_methods.contains(key) {
          raise FrontendError("duplicate builtin method '\{key}'")
        }
        builtin_methods.set(key, func)
      }
      None => ()
    }
  }
  let ctx : CheckCtx = {
    consts: const_table,
    structs,
    enums,
    generic_structs,
    generic_enums,
    traits,
    impls,
    generic_impls,
    impl_templates,
    impl_records,
    impl_seen,
    // `Failure` is a synthesized builtin, not a program
    // declaration, so it must be listed explicitly for variant
    // lookups (a bare `Failure("...")` construction outside a
    // `raise` resolves through this list).
    enum_decls: program.enums + [builtin_failure_decl()],
    materialized_structs,
    materialized_enums,
    builtin_methods,
    failure_enum_used: false,
  }
  let sigs : Map[String, FuncSig] = Map([])
  let generic : Map[String, SubFunc] = Map([])
  let plain : Array[SubFunc] = []
  // A `declare fn` stub (body `None`) may be followed by a
  // cfg-gated implementation of the same name in the same package
  // (core `bytes_find.mbt`): the stub only registers the signature
  // (first occurrence wins) and the implementation is checked and
  // lowered instead. A stub alone lowers to a default return.
  let stub_names : Map[String, Bool] = Map([])
  let stubs : Array[SubFunc] = []
  let implemented_names : Map[String, Bool] = Map([])
  for func in program.funcs {
    if func.body is None {
      stub_names.set(func.name, true)
      if sigs.contains(func.name) {
        raise FrontendError("duplicate function definition '\{func.name}'")
      }
    } else if sigs.contains(func.name) && !stub_names.contains(func.name) {
      raise FrontendError("duplicate function definition '\{func.name}'")
    } else if sigs.contains(func.name) {
      // Implementation of a previously declared stub: keep the
      // stub's registered signature, check the body below.
      implemented_names.set(func.name, true)
    }
    let param_tys : Array[Ty] = []
    for pair in func.params {
      let (_, param_ty) = pair
      param_tys.push(
        resolve_named_ty_with_generic(
          param_ty, structs, enums, generic_structs, generic_enums,
        ),
      )
    }
    sigs.set(func.name, {
      type_params: func.type_params,
      constraints: func.constraints,
      params: param_tys,
      param_names: func.params.map(fn(pair) { pair.0 }),
      param_kinds: func.param_kinds,
      ret: resolve_named_ty_with_generic(
        func.ret,
        structs,
        enums,
        generic_structs,
        generic_enums,
      ),
      err_ty: match func.err_ty {
        Some(ty) =>
          Some(
            resolve_named_ty_with_generic(
              ty, structs, enums, generic_structs, generic_enums,
            ),
          )
        None => None
      },
    })
    if func.body is None {
      // Defer stub lowering until all declarations have been seen:
      // a later same-named implementation supersedes the stub.
      stubs.push(func)
    } else if func.type_params.length() == 0 {
      plain.push(func)
    } else {
      generic.set(func.name, func)
    }
  }
  // Lower a `declare fn` stub only when no implementation of the
  // same name followed it in the package.
  for stub in stubs {
    if !implemented_names.contains(stub.name) {
      plain.push(stub)
    }
  }
  let records : Array[(String, String, Array[Ty])] = []
  let seen : Map[String, Bool] = Map([])
  // `#intrinsic` declarations are builtin bindings: they are not
  // reachable through a named call in the subset (method-style
  // names carry `::`), so eagerly instantiate each generic
  // intrinsic once with `Int` so its synthesized body is checked
  // and emitted like every other builtin. Non-generic intrinsics
  // already flow through `plain` above. `record_instantiation`
  // deduplicates against real calls to the same instantiation.
  for func in program.funcs {
    if func.intrinsic is Some(_) && func.type_params.length() > 0 {
      let values : Array[Ty] = []
      for _ in 0..<func.type_params.length() {
        values.push(TyInt)
      }
      record_instantiation(records, seen, func.name, values)
    }
  }
  // Check the initializers of degraded top-level `let`s (non-foldable
  // initializers lowered to global variables) in an empty
  // environment, against their declared types, and order them by
  // dependency on other degraded `let`s. Function bodies are checked
  // afterwards, so generic instantiations discovered by initializers
  // flow through the same `records` worklist. A degraded `let` of a
  // reference-counted type is rejected: the global slot has no
  // runtime root registration, so the cycle collector could reclaim
  // a still-live object (see `mb_collect_cycles`).
  let top_lets = check_top_lets(
    program, sigs, generic, records, seen, effects, ctx,
  )
  let typed_funcs : Array[TypedFunc] = []
  for func in plain {
    typed_funcs.push(
      check_one_func(func, sigs, generic, records, seen, effects, ctx),
    )
  }
  // `test` blocks are checked only for the `compile_test_main*`
  // entry points (`check_tests`); the regular `compile_ir*` path
  // ignores them entirely (a test block is a `moon test` unit, not
  // compiled code). Each test becomes a zero-parameter `Unit`
  // function named `mbtest_<index>`; `lower_program` emits one
  // `test_main` calling them in source order. The check runs after
  // the plain functions so generic instantiations discovered by
  // test bodies flow through the worklist below.
  if check_tests {
    let mut test_index = 0
    for test_decl in program.tests {
      typed_funcs.push(
        check_test_body(
          test_decl, test_index, sigs, generic, records, seen, effects, ctx,
        ),
      )
      test_index = test_index + 1
    }
  }
  for impl_decl in program.impls {
    if impl_decl.type_params.length() == 0 &&
      impl_decl.impl_type_params.length() == 0 {
      typed_funcs.push(
        check_impl(impl_decl, sigs, generic, records, seen, effects, ctx),
      )
    }
    // Generic impls are checked lazily, once per instantiated type
    // argument combination, by the worklist below.
  }
  // Worklists over discovered instantiations. The cursors grow as
  // new records are appended while checking instances; an impl
  // instance body may itself call a generic function (appending to
  // `records`) and a generic function instance body may call a
  // generic impl method (appending to `ctx.impl_records`), so both
  // worklists run until both are drained.
  let mut cursor = 0
  let mut impl_cursor = 0
  while cursor < records.length() || impl_cursor < ctx.impl_records.length() {
    while cursor < records.length() {
      let (name, _key, values) = records[cursor]
      cursor = cursor + 1
      let base = match generic.get(name) {
        Some(func) => func
        None => continue
      }
      let instance = instantiate_func(base, values)
      // `instantiate_func` keeps the base name; rename to the instance
      // key so `lower` can resolve it and the C driver can call it.
      let renamed : SubFunc = {
        name: instance_key(name, values),
        type_params: [],
        constraints: [],
        params: instance.params,
        param_kinds: instance.param_kinds,
        ret: instance.ret,
        err_ty: instance.err_ty,
        body: instance.body,
        is_pub: instance.is_pub,
        intrinsic: instance.intrinsic,
        receiver: instance.receiver,
      }
      // Register the instance signature so nested calls to the same
      // generic from this body resolve against the concrete signature.
      let instance_param_tys : Array[Ty] = []
      for pair in renamed.params {
        let (_, param_ty) = pair
        instance_param_tys.push(param_ty)
      }
      sigs.set(renamed.name, {
        type_params: [],
        constraints: [],
        params: instance_param_tys,
        param_names: renamed.params.map(fn(pair) { pair.0 }),
        param_kinds: renamed.param_kinds,
        ret: renamed.ret,
        err_ty: renamed.err_ty,
      })
      typed_funcs.push(
        check_one_func(renamed, sigs, generic, records, seen, effects, ctx),
      )
    }
    // Worklist over generic impl instantiations discovered by method
    // call sites (see SMethodCall). Each instance is checked once.
    while impl_cursor < ctx.impl_records.length() {
      let (base_name, values) = ctx.impl_records[impl_cursor]
      impl_cursor = impl_cursor + 1
      let base = match ctx.generic_impls.get(base_name) {
        Some(decl) => decl
        None => continue
      }
      let instantiated = instantiate_impl(base, values)
      // The recorded values are method-level then impl-level; the
      // instance name splits them back apart.
      let method_values : Array[Ty] = []
      let mut i = 0
      while i < base.type_params.length() {
        method_values.push(values[i])
        i = i + 1
      }
      let impl_values : Array[Ty] = []
      while i < values.length() {
        impl_values.push(values[i])
        i = i + 1
      }
      let instance_name = impl_instance_name(base, impl_values, method_values)
      typed_funcs.push(
        check_impl_with_name(
          instantiated, instance_name, sigs, generic, records, seen, effects, ctx,
        ),
      )
    }
  }
  // Lower only concrete declarations: generic declarations never
  // reach lowering (they are instantiated on demand), and
  // materialized instances are appended in discovery order.
  let concrete_structs : Array[SubStruct] = []
  for decl in program.structs {
    if decl.type_params.length() == 0 {
      concrete_structs.push(decl)
    }
  }
  for decl in ctx.materialized_structs {
    concrete_structs.push(decl)
  }
  let concrete_enums : Array[SubEnum] = []
  for decl in program.enums {
    if decl.type_params.length() == 0 {
      concrete_enums.push(decl)
    }
  }
  for decl in ctx.materialized_enums {
    concrete_enums.push(decl)
  }
  // The synthesized `Failure` enum is not a program declaration,
  // but a bare `Failure("...")` construction (outside a `raise`)
  // lowers through the enum table like any other variant. Append
  // it only when some checked body actually built one (recorded
  // by the variant lookup in `ctx.failure_enum_used`; a `raise`
  // lowers to a string store, not an enum object): appending it
  // unconditionally would shift every layout-table word offset
  // and break the hardcoded offsets other tests pin.
  if ctx.failure_enum_used {
    concrete_enums.push(builtin_failure_decl())
  }
  // `enum_decls` (used by variant-name lookups) must list concrete
  // declarations only; rebuild it from the same set.
  ctx.enum_decls = concrete_enums
  let tuple_types = collect_tuple_types(
    concrete_structs, concrete_enums, typed_funcs,
  )
  let container_types = collect_container_types(
    concrete_structs, concrete_enums, typed_funcs,
  )
  {
    funcs: typed_funcs,
    top_lets,
    effects: program.effects,
    structs: concrete_structs,
    enums: concrete_enums,
    tuple_types,
    container_types,
    tests: if check_tests {
      program.tests
    } else {
      []
    },
  }
}

///|
/// Collect the distinct `HashMap[K, V]` / `HashSet[T]` instantiations
/// (`ResMap` / `ResSet`) reachable from struct fields, enum variant
/// arguments and every checked function body, in first-seen order.
/// Bodies are walked through the same recursive `add_ty` scan as
/// `collect_tuple_types`: a container type may occur only inside a
/// body (e.g. a `let mut` annotation), yet its layout id and drop
/// helper are still needed. Container shapes are validated by
/// `ty_to_res`, so a `ResMap`/`ResSet` reaching here is always one
/// the lowering can represent.
fn collect_container_types(
  structs : Array[SubStruct],
  enums : Array[SubEnum],
  funcs : Array[TypedFunc],
) -> Array[ResTy] {
  let out : Array[ResTy] = []
  fn add_ty(ty : ResTy) -> Unit {
    match ty {
      ResMap(key, value) => {
        for existing in out {
          if res_eq(existing, ty) {
            return
          }
        }
        out.push(ty)
        add_ty(key)
        add_ty(value)
      }
      ResSet(elem) => {
        for existing in out {
          if res_eq(existing, ty) {
            return
          }
        }
        out.push(ty)
        add_ty(elem)
      }
      ResArray(elem) => add_ty(elem)
      ResFixedArray(elem) => add_ty(elem)
      ResArrayView(elem) => add_ty(elem)
      ResMutArrayView(elem) => add_ty(elem)
      ResFn(params, ret) => {
        for param in params {
          add_ty(param)
        }
        add_ty(ret)
      }
      ResTuple(elems) =>
        for elem in elems {
          add_ty(elem)
        }
      ResIter(elem) => add_ty(elem)
      _ => ()
    }
  }
  fn add_ty_decl(ty : Ty) -> Unit {
    let res = Some(ty_to_res(resolve_decl_ty_safe(ty))) catch {
      FrontendError(_) => None
    }
    match res {
      Some(res_ty) => add_ty(res_ty)
      None => ()
    }
  }
  for struct_decl in structs {
    for field in struct_decl.fields {
      add_ty_decl(field.ty)
    }
  }
  for enum_decl in enums {
    for variant in enum_decl.variants {
      for arg_ty in variant.args {
        add_ty_decl(arg_ty)
      }
    }
  }
  for func in funcs {
    for pair in func.params {
      add_ty_decl(pair.1)
    }
    add_ty_decl(func.ret)
    fn walk(expr : TypedExpr) -> Unit {
      add_ty(expr.ty)
      match expr.kind {
        TECall(_, args) =>
          for arg in args {
            walk(arg)
          }
        TEBin(_, lhs, rhs) => {
          walk(lhs)
          walk(rhs)
        }
        TEUn(_, operand) => walk(operand)
        TELet(_, rhs, body) => {
          walk(rhs)
          walk(body)
        }
        TELetDiscard(rhs, body) => {
          walk(rhs)
          walk(body)
        }
        TEIf(cond, then_expr, else_opt) => {
          walk(cond)
          walk(then_expr)
          match else_opt {
            Some(else_expr) => walk(else_expr)
            None => ()
          }
        }
        TEMatch(scrutinee, cases) => {
          walk(scrutinee)
          for case_ in cases {
            match case_.guard_ {
              Some(guard_expr) => walk(guard_expr)
              None => ()
            }
            walk(case_.body)
          }
        }
        TEReturn(value_opt) =>
          match value_opt {
            Some(value) => walk(value)
            None => ()
          }
        TESeq(exprs, last_expr) => {
          for front in exprs {
            walk(front)
          }
          walk(last_expr)
        }
        TEWhile(cond, body, else_opt, _) => {
          walk(cond)
          walk(body)
          match else_opt {
            Some(else_expr) => walk(else_expr)
            None => ()
          }
        }
        TEFor(binders, cond_opt, steps, body, else_opt, _, _) => {
          for (_, init) in binders {
            walk(init)
          }
          match cond_opt {
            Some(cond) => walk(cond)
            None => ()
          }
          for (_, step) in steps {
            walk(step)
          }
          walk(body)
          match else_opt {
            Some(else_expr) => walk(else_expr)
            None => ()
          }
        }
        TEForEach(_, lo, hi, body, else_opt, _, _, _) => {
          walk(lo)
          walk(hi)
          walk(body)
          match else_opt {
            Some(else_expr) => walk(else_expr)
            None => ()
          }
        }
        TEForEachArray(
          _,
          iterable,
          init_pairs,
          continue_pairs,
          body,
          else_opt,
          _,
        ) => {
          walk(iterable)
          for (_, init) in init_pairs {
            walk(init)
          }
          for (_, cont) in continue_pairs {
            walk(cont)
          }
          walk(body)
          match else_opt {
            Some(else_expr) => walk(else_expr)
            None => ()
          }
        }
        TELetMut(_, rhs, body) => {
          walk(rhs)
          walk(body)
        }
        TEAssign(_, rhs, _) => walk(rhs)
        TELabelledBlock(_, body) => walk(body)
        TEArrayLit(elements) =>
          for element in elements {
            walk(element)
          }
        TEIndexGet(array, index) => {
          walk(array)
          walk(index)
        }
        TEIndexSet(array, index, value, _) => {
          walk(array)
          walk(index)
          walk(value)
        }
        TELength(target) => walk(target)
        TEPush(_, value) => walk(value)
        TEAppend(_, other) => walk(other)
        TEMap(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEFilter(target, fun) => {
          walk(target)
          walk(fun)
        }
        TETostring(target) => walk(target)
        TETostringRadix(target, radix) => {
          walk(target)
          walk(radix)
        }
        TEPrint(target, _) => walk(target)
        TEAssertEq(lhs, rhs) => {
          walk(lhs)
          walk(rhs)
        }
        TEAssertTrue(target) => walk(target)
        TEAssertFalse(target) => walk(target)
        TEParseInt(target) => walk(target)
        TEParseInt64(target) => walk(target)
        TEParseUInt(target) => walk(target)
        TEParseUInt64(target) => walk(target)
        TEParseDouble(target) => walk(target)
        TEGetenv(target) => walk(target)
        TESetenv(key, value) => {
          walk(key)
          walk(value)
        }
        TEUnsetenv(target) => walk(target)
        TEFileRead(target) => walk(target)
        TEFileWrite(path, data) => {
          walk(path)
          walk(data)
        }
        TEFileExists(target) => walk(target)
        TEGet(target, index) => {
          walk(target)
          walk(index)
        }
        TESet(_, _, target, value) => {
          walk(target)
          walk(value)
        }
        TEContains(target, value) => {
          walk(target)
          walk(value)
        }
        TESlice(target, start, end_opt) => {
          walk(target)
          walk(start)
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TERev(target) => walk(target)
        TECopy(target) => walk(target)
        TEContainsAll(target, other) => {
          walk(target)
          walk(other)
        }
        TEConcat(target, other) => {
          walk(target)
          walk(other)
        }
        TEArrayView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEMutArrayView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEExactView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEByteConv(argument) => walk(argument)
        TELNot(argument) => walk(argument)
        TECharFromInt(argument) => walk(argument)
        TECharToInt(argument) => walk(argument)
        TEBoolToInt(argument) => walk(argument)
        TECharToUInt(argument) => walk(argument)
        TEBytesMake(len, init) => {
          walk(len)
          walk(init)
        }
        TEBytesFromArray(target) => walk(target)
        TEFixedArrayMake(len, init, _) => {
          walk(len)
          walk(init)
        }
        TEUninitMake(len, _) => walk(len)
        TEFixedArrayMakei(len, fun, _) => {
          walk(len)
          walk(fun)
        }
        TEArrayMakei(len, fun, _) => {
          walk(len)
          walk(fun)
        }
        TEFixedArrayFromArray(target, _) => walk(target)
        TEArrayFromFixedArray(target, _) => walk(target)
        TEIsEmpty(target) => walk(target)
        TEStringToBytes(target) => walk(target)
        TEBytesToArray(target) => walk(target)
        TEBytesAdd(lhs, rhs) => {
          walk(lhs)
          walk(rhs)
        }
        TEBytesMakei(len, fun) => {
          walk(len)
          walk(fun)
        }
        TEBytesGetView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEArrayViewGetView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEArrayGetView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEClampedView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEArrayClampedView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEMutClampedView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEStartOffset(target) => walk(target)
        TEUnsafeGet(target, index) => {
          walk(target)
          walk(index)
        }
        TEUnsafeSet(target, index, value) => {
          walk(target)
          walk(index)
          walk(value)
        }
        TEUnsafeView(target, start, end) => {
          walk(target)
          walk(start)
          walk(end)
        }
        TEBlitFromArray(target, source, dst_offset_opt) => {
          walk(target)
          walk(source)
          match dst_offset_opt {
            Some(dst_offset) => walk(dst_offset)
            None => ()
          }
        }
        TEFixedArrayFill(target, start, value, len) => {
          walk(target)
          walk(start)
          walk(value)
          walk(len)
        }
        TEIsSorted(target_expr, _) => walk(target_expr)
        TEFixedArrayCopy(dst, dst_offset, src, src_offset, len) => {
          walk(dst)
          walk(dst_offset)
          walk(src)
          walk(src_offset)
          walk(len)
        }
        TEUninitMakeWithBlit(
          src,
          allocate_len,
          src_offset,
          dst_offset,
          blit_len,
        ) => {
          walk(src)
          walk(allocate_len)
          walk(src_offset)
          walk(dst_offset)
          walk(blit_len)
        }
        TEUninitMakeAndBlit(src, allocate_len, len, src_offset, dst_offset) => {
          walk(src)
          walk(allocate_len)
          walk(len)
          walk(src_offset)
          walk(dst_offset)
        }
        TEUninitMakeWithInitBlit(
          src,
          allocate_len,
          init,
          src_offset,
          dst_offset,
          blit_len,
        ) => {
          walk(src)
          walk(allocate_len)
          walk(init)
          walk(src_offset)
          walk(dst_offset)
          walk(blit_len)
        }
        TEToOwned(target) => walk(target)
        TEBytesSubbytes(target, start, end_opt) => {
          walk(target)
          walk(start)
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEStringContains(target, sub) => {
          walk(target)
          walk(sub)
        }
        TESubstring(target, start, end_opt) => {
          walk(target)
          walk(start)
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEStringRangeEqual(target, start, other, other_start, len) => {
          walk(target)
          walk(start)
          walk(other)
          walk(other_start)
          walk(len)
        }
        TEBytesRangeEqual(target, start, other, other_start, len) => {
          walk(target)
          walk(start)
          walk(other)
          walk(other_start)
          walk(len)
        }
        TEBytesViewEq(lhs, rhs) => {
          walk(lhs)
          walk(rhs)
        }
        TEContainerEq(lhs, rhs) => {
          walk(lhs)
          walk(rhs)
        }
        TEStringToView(target) => walk(target)
        TEBytesExactView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEBytesArrayClampedView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEBytesClampedView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEBytesUnsafeView(target, start, end) => {
          walk(target)
          walk(start)
          walk(end)
        }
        TEBytesReadInt(target, index, _) => {
          walk(target)
          walk(index)
        }
        TEV128(_, args) =>
          for arg in args {
            walk(arg)
          }
        TEPrim(_, args) =>
          for arg in args {
            walk(arg)
          }
        TEBytesWriteInt(target, index, value, _) => {
          walk(target)
          walk(index)
          walk(value)
        }
        TEUnsafeMutView(target, start, end) => {
          walk(target)
          walk(start)
          walk(end)
        }
        TEStringGetView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEStringViewGetView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEStringCodeUnits(target) => walk(target)
        TEStringViewIter(target) => walk(target)
        TEStringFind(target, sub) => {
          walk(target)
          walk(sub)
        }
        TEStringSplit(target, sep) => {
          walk(target)
          walk(sep)
        }
        TEStringTrim(target, chars_opt) => {
          walk(target)
          match chars_opt {
            Some(chars) => walk(chars)
            None => ()
          }
        }
        TEStringCase(target, _) => walk(target)
        TEClosure(_, _, body, _) => walk(body)
        TECallExpr(callee, args) => {
          walk(callee)
          for arg in args {
            walk(arg)
          }
        }
        TEEffectCall(_, _, args, _) =>
          for arg in args {
            walk(arg)
          }
        TEHandle(body, _, clauses) => {
          walk(body)
          for clause in clauses {
            walk(clause)
          }
        }
        TETry(body, cases) => {
          walk(body)
          for case_ in cases {
            match case_.guard_ {
              Some(g) => walk(g)
              None => ()
            }
            walk(case_.body)
          }
        }
        TERaise(value) => walk(value)
        TEResume(value_opt) =>
          match value_opt {
            Some(value) => walk(value)
            None => ()
          }
        TEStructLit(_, fields) =>
          for (_, field_expr) in fields {
            walk(field_expr)
          }
        TEField(receiver, _, _) => walk(receiver)
        TEFieldSet(receiver, _, value, _) => {
          walk(receiver)
          walk(value)
        }
        TEEnumConstr(_, _, args) =>
          for arg in args {
            walk(arg)
          }
        TETupleLit(elements) =>
          for element in elements {
            walk(element)
          }
        TETupleField(receiver, _) => walk(receiver)
        TELetPattern(_, rhs, body) => {
          walk(rhs)
          walk(body)
        }
        TEImplCall(_, receiver, args) => {
          walk(receiver)
          for arg in args {
            walk(arg)
          }
        }
        TEHashMapNew(elements, _) =>
          for element in elements {
            walk(element)
          }
        TEContinue(values, _) =>
          for value in values {
            walk(value)
          }
        TEHashSetNew(elements, _) =>
          for element in elements {
            walk(element)
          }
        TEHashMapSet(_, _, _, key, value) => {
          walk(key)
          walk(value)
        }
        TEHashMapGet(target, key) => {
          walk(target)
          walk(key)
        }
        TEHashMapRemove(_, _, _, key) => walk(key)
        TEHashMapContains(target, key) => {
          walk(target)
          walk(key)
        }
        TEHashSetInsert(_, _, value) => walk(value)
        TEHashSetRemove(_, _, value) => walk(value)
        TEHashSetContains(target, value) => {
          walk(target)
          walk(value)
        }
        TEHashSetToArray(target) => walk(target)
        TEHashSetAlgebra(_, target, other) => {
          walk(target)
          walk(other)
        }
        TEHashSetPredicate(_, target, other) => {
          walk(target)
          walk(other)
        }
        TEHashMapMerge(target, other) => {
          walk(target)
          walk(other)
        }
        TEHashMapRetain(_, _, _, fun) => walk(fun)
        TEHashSetRetain(_, _, fun) => walk(fun)
        TEContainerClear(_, _) => ()
        TEContainerIsEmpty(target) => walk(target)
        TEHashMapGetOrDefault(target, key, default) => {
          walk(target)
          walk(key)
          walk(default)
        }
        TEHashMapUpdate(_, _, _, key, fun) => {
          walk(key)
          walk(fun)
        }
        TEHashMapRemoveAndGet(_, _, _, key) => walk(key)
        TEHashMapGetOrInit(_, _, _, key, fun) => {
          walk(key)
          walk(fun)
        }
        TEHashMapUpdateOrDefault(_, _, _, key, default, fun) => {
          walk(key)
          walk(default)
          walk(fun)
        }
        TEHashMapEach(_, _, _, fun) => walk(fun)
        TEHashMapFilter(target, _, _, fun) => {
          walk(target)
          walk(fun)
        }
        TEHashMapToArray(target, _, _) => walk(target)
        TEHashMapFromIter(target, _, _) => walk(target)
        TEHashMapCopy(target) => walk(target)
        TEHashSetCopy(target) => walk(target)
        TEHashMapIter(_) => ()
        TEHashMapKeys(target) => walk(target)
        TEHashMapValues(target) => walk(target)
        TEHashSetIter(_) => ()
        TEIter(target) => walk(target)
        TEIterConstr(hint, next, _) => {
          match hint {
            Some(h) => walk(h)
            None => ()
          }
          walk(next)
        }
        TEAscribe(inner) => walk(inner)
        TEIterRev(target) => walk(target)
        TEIter2(target) => walk(target)
        TERange(lo, hi, _, _, _) => {
          walk(lo)
          walk(hi)
        }
        TEIterMap(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterFilter(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterTake(target, count) => {
          walk(target)
          walk(count)
        }
        TEIterDrop(target, count) => {
          walk(target)
          walk(count)
        }
        TEIterZip(target, other) => {
          walk(target)
          walk(other)
        }
        TEIterConcat(target, other) => {
          walk(target)
          walk(other)
        }
        TEIterFindFirst(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterAny(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterAll(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterFold(target, init, fun) => {
          walk(target)
          walk(init)
          walk(fun)
        }
        TEIterTakeWhile(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterDropWhile(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterFilterMap(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterFlatMap(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterMapWhile(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterCollect(target) => walk(target)
        TEIterCount(target) => walk(target)
        TEIterNext(target) => walk(target)
        TEIterEach(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIntLit(_)
        | TEInt64Lit(_)
        | TEUIntLit(_)
        | TEUInt64Lit(_)
        | TEFloatLit(_)
        | TEDoubleLit(_)
        | TEBoolLit(_)
        | TEUnitLit
        | TEVar(_)
        | TEStringLit(_)
        | TERevInPlace(_, _)
        | TESort(_, _)
        | TEByteLit(_)
        | TECharLit(_)
        | TEBytesLit(_) => ()
        TERevInPlaceView(receiver, _) => walk(receiver)
        TESortView(receiver, _) => walk(receiver)
        TESortBy(_, _, cmp) => walk(cmp)
        TESortByView(receiver, _, cmp) => {
          walk(receiver)
          walk(cmp)
        }
        TESortByKey(_, _, _, map) => walk(map)
        TESortByKeyView(receiver, _, _, map) => {
          walk(receiver)
          walk(map)
        }
        TEBreak(value_opt, _) =>
          match value_opt {
            Some(value) => walk(value)
            None => ()
          }
      }
    }
    match func.body {
      Some(body) => walk(body)
      None => ()
    }
  }
  out
}

///|
/// Best-effort resolution of a declaration-level `Ty` for
/// `collect_container_types`: declaration types still carry
/// `TyNamed`/`TyNamedArgs` occurrences, which `ty_to_res` rejects;
/// this local stand-in converts only the shapes the scan cares
/// about and falls back to the raw type otherwise. Container
/// occurrences inside bodies are found through `expr.ty`, so this
/// only matters for struct fields and variant arguments.
fn resolve_decl_ty_safe(ty : Ty) -> Ty {
  match ty {
    TyArray(elem) => TyArray(resolve_decl_ty_safe(elem))
    TyFixedArray(elem) => TyFixedArray(resolve_decl_ty_safe(elem))
    TyArrayView(elem) => TyArrayView(resolve_decl_ty_safe(elem))
    TyMutArrayView(elem) => TyMutArrayView(resolve_decl_ty_safe(elem))
    TyBytesView => TyBytesView
    TyStringView => TyStringView
    TyV128 => TyV128
    TyReadOnlyArray(elem) => TyReadOnlyArray(resolve_decl_ty_safe(elem))
    TyUninitializedArray(elem) =>
      TyUninitializedArray(resolve_decl_ty_safe(elem))
    TyMap(key, value) =>
      TyMap(resolve_decl_ty_safe(key), resolve_decl_ty_safe(value))
    TySet(elem) => TySet(resolve_decl_ty_safe(elem))
    TyFn(params, ret) => {
      let resolved : Array[Ty] = []
      for param in params {
        resolved.push(resolve_decl_ty_safe(param))
      }
      TyFn(resolved, resolve_decl_ty_safe(ret))
    }
    TyTuple(elems) => {
      let resolved : Array[Ty] = []
      for elem in elems {
        resolved.push(resolve_decl_ty_safe(elem))
      }
      TyTuple(resolved)
    }
    TyIter(elem) => TyIter(resolve_decl_ty_safe(elem))
    _ => ty
  }
}

///|
/// Collect the distinct `ResTuple` shapes reachable from struct
/// fields, enum variant arguments and every checked function body
/// (recursively through arrays, functions and nested tuples), in
/// first-seen order. Signatures alone are not enough: a tuple built
/// by a literal in a body may have no other declaration occurrence.
fn collect_tuple_types(
  structs : Array[SubStruct],
  enums : Array[SubEnum],
  funcs : Array[TypedFunc],
) -> Array[ResTy] {
  let out : Array[ResTy] = []
  fn add_ty(ty : ResTy) -> Unit {
    match ty {
      ResTuple(elems) => {
        for existing in out {
          if res_eq(existing, ty) {
            return
          }
        }
        out.push(ty)
        for elem in elems {
          add_ty(elem)
        }
      }
      ResArray(elem) => add_ty(elem)
      ResFixedArray(elem) => add_ty(elem)
      ResFn(params, ret) => {
        for param in params {
          add_ty(param)
        }
        add_ty(ret)
      }
      ResIter(elem) => add_ty(elem)
      _ => ()
    }
  }
  // Struct fields and enum variant arguments must be scanned too:
  // a tuple type may occur only in a declaration (e.g. a struct
  // field built through a parameter), never as a `TETupleLit`
  // node in a body, yet its drop helper is still needed.
  fn add_ty_decl(ty : Ty) -> Unit {
    match ty {
      TyTuple(elems) => {
        let res_elems : Array[ResTy] = []
        let mut ok = true
        for elem in elems {
          let res_elem : ResTy? = Some(ty_to_res(elem)) catch {
            FrontendError(_) => None
          }
          match res_elem {
            Some(res_ty) => res_elems.push(res_ty)
            None => ok = false
          }
        }
        if ok {
          add_ty(ResTuple(res_elems))
        }
      }
      TyArray(elem) => add_ty_decl(elem)
      TyNamedArgs(_, args) =>
        for arg in args {
          add_ty_decl(arg)
        }
      TyFn(params, ret) => {
        for param in params {
          add_ty_decl(param)
        }
        add_ty_decl(ret)
      }
      _ => ()
    }
  }
  for struct_decl in structs {
    for field in struct_decl.fields {
      add_ty_decl(field.ty)
    }
  }
  for enum_decl in enums {
    for variant in enum_decl.variants {
      for arg_ty in variant.args {
        add_ty_decl(arg_ty)
      }
    }
  }
  for func in funcs {
    for pair in func.params {
      add_ty_decl(pair.1)
    }
    add_ty_decl(func.ret)
    fn walk(expr : TypedExpr) -> Unit {
      add_ty(expr.ty)
      match expr.kind {
        TECall(_, args) =>
          for arg in args {
            walk(arg)
          }
        TEBin(_, lhs, rhs) => {
          walk(lhs)
          walk(rhs)
        }
        TEUn(_, operand) => walk(operand)
        TELet(_, rhs, body) => {
          walk(rhs)
          walk(body)
        }
        TELetDiscard(rhs, body) => {
          walk(rhs)
          walk(body)
        }
        TEIf(cond, then_expr, else_opt) => {
          walk(cond)
          walk(then_expr)
          match else_opt {
            Some(else_expr) => walk(else_expr)
            None => ()
          }
        }
        TEMatch(scrutinee, cases) => {
          walk(scrutinee)
          for case_ in cases {
            match case_.guard_ {
              Some(guard_expr) => walk(guard_expr)
              None => ()
            }
            walk(case_.body)
          }
        }
        TEReturn(value_opt) =>
          match value_opt {
            Some(value) => walk(value)
            None => ()
          }
        TESeq(exprs, last_expr) => {
          for front in exprs {
            walk(front)
          }
          walk(last_expr)
        }
        TEWhile(cond, body, else_opt, _) => {
          walk(cond)
          walk(body)
          match else_opt {
            Some(else_expr) => walk(else_expr)
            None => ()
          }
        }
        TEFor(binders, cond_opt, steps, body, else_opt, _, _) => {
          for (_, init) in binders {
            walk(init)
          }
          match cond_opt {
            Some(cond) => walk(cond)
            None => ()
          }
          for (_, step) in steps {
            walk(step)
          }
          walk(body)
          match else_opt {
            Some(else_expr) => walk(else_expr)
            None => ()
          }
        }
        TEForEach(_, lo, hi, body, else_opt, _, _, _) => {
          walk(lo)
          walk(hi)
          walk(body)
          match else_opt {
            Some(else_expr) => walk(else_expr)
            None => ()
          }
        }
        TEForEachArray(
          _,
          iterable,
          init_pairs,
          continue_pairs,
          body,
          else_opt,
          _,
        ) => {
          walk(iterable)
          for (_, init) in init_pairs {
            walk(init)
          }
          for (_, cont) in continue_pairs {
            walk(cont)
          }
          walk(body)
          match else_opt {
            Some(else_expr) => walk(else_expr)
            None => ()
          }
        }
        TELetMut(_, rhs, body) => {
          walk(rhs)
          walk(body)
        }
        TEAssign(_, rhs, _) => walk(rhs)
        TELabelledBlock(_, body) => walk(body)
        TEArrayLit(elements) =>
          for element in elements {
            walk(element)
          }
        TEIndexGet(array, index) => {
          walk(array)
          walk(index)
        }
        TEIndexSet(array, index, value, _) => {
          walk(array)
          walk(index)
          walk(value)
        }
        TELength(target) => walk(target)
        TEPush(_, value) => walk(value)
        TEAppend(_, other) => walk(other)
        TEMap(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEFilter(target, fun) => {
          walk(target)
          walk(fun)
        }
        TETostring(target) => walk(target)
        TETostringRadix(target, radix) => {
          walk(target)
          walk(radix)
        }
        TEPrint(target, _) => walk(target)
        TEAssertEq(lhs, rhs) => {
          walk(lhs)
          walk(rhs)
        }
        TEAssertTrue(target) => walk(target)
        TEAssertFalse(target) => walk(target)
        TEParseInt(target) => walk(target)
        TEParseInt64(target) => walk(target)
        TEParseUInt(target) => walk(target)
        TEParseUInt64(target) => walk(target)
        TEParseDouble(target) => walk(target)
        TEGetenv(target) => walk(target)
        TESetenv(key, value) => {
          walk(key)
          walk(value)
        }
        TEUnsetenv(target) => walk(target)
        TEFileRead(target) => walk(target)
        TEFileWrite(path, data) => {
          walk(path)
          walk(data)
        }
        TEFileExists(target) => walk(target)
        TEGet(target, index) => {
          walk(target)
          walk(index)
        }
        TESet(_, _, target, value) => {
          walk(target)
          walk(value)
        }
        TEContains(target, value) => {
          walk(target)
          walk(value)
        }
        TESlice(target, start, end_opt) => {
          walk(target)
          walk(start)
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TERev(target) => walk(target)
        TECopy(target) => walk(target)
        TEContainsAll(target, other) => {
          walk(target)
          walk(other)
        }
        TEConcat(target, other) => {
          walk(target)
          walk(other)
        }
        TEArrayView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEMutArrayView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEExactView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEByteConv(argument) => walk(argument)
        TELNot(argument) => walk(argument)
        TECharFromInt(argument) => walk(argument)
        TECharToInt(argument) => walk(argument)
        TEBoolToInt(argument) => walk(argument)
        TECharToUInt(argument) => walk(argument)
        TEBytesMake(len, init) => {
          walk(len)
          walk(init)
        }
        TEBytesFromArray(target) => walk(target)
        TEFixedArrayMake(len, init, _) => {
          walk(len)
          walk(init)
        }
        TEUninitMake(len, _) => walk(len)
        TEFixedArrayMakei(len, fun, _) => {
          walk(len)
          walk(fun)
        }
        TEArrayMakei(len, fun, _) => {
          walk(len)
          walk(fun)
        }
        TEFixedArrayFromArray(target, _) => walk(target)
        TEArrayFromFixedArray(target, _) => walk(target)
        TEIsEmpty(target) => walk(target)
        TEStringToBytes(target) => walk(target)
        TEBytesToArray(target) => walk(target)
        TEBytesAdd(lhs, rhs) => {
          walk(lhs)
          walk(rhs)
        }
        TEBytesMakei(len, fun) => {
          walk(len)
          walk(fun)
        }
        TEBytesGetView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEArrayViewGetView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEArrayGetView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEClampedView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEArrayClampedView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEMutClampedView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEStartOffset(target) => walk(target)
        TEUnsafeGet(target, index) => {
          walk(target)
          walk(index)
        }
        TEUnsafeSet(target, index, value) => {
          walk(target)
          walk(index)
          walk(value)
        }
        TEUnsafeView(target, start, end) => {
          walk(target)
          walk(start)
          walk(end)
        }
        TEBlitFromArray(target, source, dst_offset_opt) => {
          walk(target)
          walk(source)
          match dst_offset_opt {
            Some(dst_offset) => walk(dst_offset)
            None => ()
          }
        }
        TEFixedArrayFill(target, start, value, len) => {
          walk(target)
          walk(start)
          walk(value)
          walk(len)
        }
        TEIsSorted(target_expr, _) => walk(target_expr)
        TEFixedArrayCopy(dst, dst_offset, src, src_offset, len) => {
          walk(dst)
          walk(dst_offset)
          walk(src)
          walk(src_offset)
          walk(len)
        }
        TEUninitMakeWithBlit(
          src,
          allocate_len,
          src_offset,
          dst_offset,
          blit_len,
        ) => {
          walk(src)
          walk(allocate_len)
          walk(src_offset)
          walk(dst_offset)
          walk(blit_len)
        }
        TEUninitMakeAndBlit(src, allocate_len, len, src_offset, dst_offset) => {
          walk(src)
          walk(allocate_len)
          walk(len)
          walk(src_offset)
          walk(dst_offset)
        }
        TEUninitMakeWithInitBlit(
          src,
          allocate_len,
          init,
          src_offset,
          dst_offset,
          blit_len,
        ) => {
          walk(src)
          walk(allocate_len)
          walk(init)
          walk(src_offset)
          walk(dst_offset)
          walk(blit_len)
        }
        TEToOwned(target) => walk(target)
        TEBytesSubbytes(target, start, end_opt) => {
          walk(target)
          walk(start)
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEStringContains(target, sub) => {
          walk(target)
          walk(sub)
        }
        TESubstring(target, start, end_opt) => {
          walk(target)
          walk(start)
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEStringRangeEqual(target, start, other, other_start, len) => {
          walk(target)
          walk(start)
          walk(other)
          walk(other_start)
          walk(len)
        }
        TEBytesRangeEqual(target, start, other, other_start, len) => {
          walk(target)
          walk(start)
          walk(other)
          walk(other_start)
          walk(len)
        }
        TEBytesViewEq(lhs, rhs) => {
          walk(lhs)
          walk(rhs)
        }
        TEContainerEq(lhs, rhs) => {
          walk(lhs)
          walk(rhs)
        }
        TEStringToView(target) => walk(target)
        TEBytesExactView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEBytesArrayClampedView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEBytesClampedView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEBytesUnsafeView(target, start, end) => {
          walk(target)
          walk(start)
          walk(end)
        }
        TEBytesReadInt(target, index, _) => {
          walk(target)
          walk(index)
        }
        TEV128(_, args) =>
          for arg in args {
            walk(arg)
          }
        TEPrim(_, args) =>
          for arg in args {
            walk(arg)
          }
        TEBytesWriteInt(target, index, value, _) => {
          walk(target)
          walk(index)
          walk(value)
        }
        TEUnsafeMutView(target, start, end) => {
          walk(target)
          walk(start)
          walk(end)
        }
        TEStringGetView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEStringViewGetView(target, start_opt, end_opt) => {
          walk(target)
          match start_opt {
            Some(start) => walk(start)
            None => ()
          }
          match end_opt {
            Some(end) => walk(end)
            None => ()
          }
        }
        TEStringCodeUnits(target) => walk(target)
        TEStringViewIter(target) => walk(target)
        TEStringFind(target, sub) => {
          walk(target)
          walk(sub)
        }
        TEStringSplit(target, sep) => {
          walk(target)
          walk(sep)
        }
        TEStringTrim(target, chars_opt) => {
          walk(target)
          match chars_opt {
            Some(chars) => walk(chars)
            None => ()
          }
        }
        TEStringCase(target, _) => walk(target)
        TEClosure(_, _, body, _) => walk(body)
        TECallExpr(callee, args) => {
          walk(callee)
          for arg in args {
            walk(arg)
          }
        }
        TEEffectCall(_, _, args, _) =>
          for arg in args {
            walk(arg)
          }
        TEHandle(body, _, clauses) => {
          walk(body)
          for clause in clauses {
            walk(clause)
          }
        }
        TETry(body, cases) => {
          walk(body)
          for case_ in cases {
            match case_.guard_ {
              Some(g) => walk(g)
              None => ()
            }
            walk(case_.body)
          }
        }
        TERaise(value) => walk(value)
        TEResume(value_opt) =>
          match value_opt {
            Some(value) => walk(value)
            None => ()
          }
        TEStructLit(_, fields) =>
          for (_, field_expr) in fields {
            walk(field_expr)
          }
        TEField(receiver, _, _) => walk(receiver)
        TEFieldSet(receiver, _, value, _) => {
          walk(receiver)
          walk(value)
        }
        TEEnumConstr(_, _, args) =>
          for arg in args {
            walk(arg)
          }
        TETupleLit(elements) =>
          for element in elements {
            walk(element)
          }
        TETupleField(receiver, _) => walk(receiver)
        TELetPattern(_, rhs, body) => {
          walk(rhs)
          walk(body)
        }
        TEImplCall(_, receiver, args) => {
          walk(receiver)
          for arg in args {
            walk(arg)
          }
        }
        TEHashMapNew(elements, _) =>
          for element in elements {
            walk(element)
          }
        TEContinue(values, _) =>
          for value in values {
            walk(value)
          }
        TEHashSetNew(elements, _) =>
          for element in elements {
            walk(element)
          }
        TEHashMapSet(_, _, _, key, value) => {
          walk(key)
          walk(value)
        }
        TEHashMapGet(target, key) => {
          walk(target)
          walk(key)
        }
        TEHashMapRemove(_, _, _, key) => walk(key)
        TEHashMapContains(target, key) => {
          walk(target)
          walk(key)
        }
        TEHashSetInsert(_, _, value) => walk(value)
        TEHashSetRemove(_, _, value) => walk(value)
        TEHashSetContains(target, value) => {
          walk(target)
          walk(value)
        }
        TEHashSetToArray(target) => walk(target)
        TEHashSetAlgebra(_, target, other) => {
          walk(target)
          walk(other)
        }
        TEHashSetPredicate(_, target, other) => {
          walk(target)
          walk(other)
        }
        TEHashMapMerge(target, other) => {
          walk(target)
          walk(other)
        }
        TEHashMapRetain(_, _, _, fun) => walk(fun)
        TEHashSetRetain(_, _, fun) => walk(fun)
        TEContainerClear(_, _) => ()
        TEContainerIsEmpty(target) => walk(target)
        TEHashMapGetOrDefault(target, key, default) => {
          walk(target)
          walk(key)
          walk(default)
        }
        TEHashMapUpdate(_, _, _, key, fun) => {
          walk(key)
          walk(fun)
        }
        TEHashMapRemoveAndGet(_, _, _, key) => walk(key)
        TEHashMapGetOrInit(_, _, _, key, fun) => {
          walk(key)
          walk(fun)
        }
        TEHashMapUpdateOrDefault(_, _, _, key, default, fun) => {
          walk(key)
          walk(default)
          walk(fun)
        }
        TEHashMapEach(_, _, _, fun) => walk(fun)
        TEHashMapFilter(target, _, _, fun) => {
          walk(target)
          walk(fun)
        }
        TEHashMapToArray(target, _, _) => walk(target)
        TEHashMapFromIter(target, _, _) => walk(target)
        TEHashMapCopy(target) => walk(target)
        TEHashSetCopy(target) => walk(target)
        TEHashMapIter(_) => ()
        TEHashMapKeys(target) => walk(target)
        TEHashMapValues(target) => walk(target)
        TEHashSetIter(_) => ()
        TEIter(target) => walk(target)
        TEIterConstr(hint, next, _) => {
          match hint {
            Some(h) => walk(h)
            None => ()
          }
          walk(next)
        }
        TEAscribe(inner) => walk(inner)
        TEIterRev(target) => walk(target)
        TEIter2(target) => walk(target)
        TERange(lo, hi, _, _, _) => {
          walk(lo)
          walk(hi)
        }
        TEIterMap(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterFilter(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterTake(target, count) => {
          walk(target)
          walk(count)
        }
        TEIterDrop(target, count) => {
          walk(target)
          walk(count)
        }
        TEIterZip(target, other) => {
          walk(target)
          walk(other)
        }
        TEIterConcat(target, other) => {
          walk(target)
          walk(other)
        }
        TEIterFindFirst(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterAny(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterAll(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterFold(target, init, fun) => {
          walk(target)
          walk(init)
          walk(fun)
        }
        TEIterTakeWhile(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterDropWhile(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterFilterMap(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterFlatMap(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterMapWhile(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIterCollect(target) => walk(target)
        TEIterCount(target) => walk(target)
        TEIterNext(target) => walk(target)
        TEIterEach(target, fun) => {
          walk(target)
          walk(fun)
        }
        TEIntLit(_)
        | TEInt64Lit(_)
        | TEUIntLit(_)
        | TEUInt64Lit(_)
        | TEFloatLit(_)
        | TEDoubleLit(_)
        | TEBoolLit(_)
        | TEUnitLit
        | TEVar(_)
        | TEStringLit(_)
        | TERevInPlace(_, _)
        | TESort(_, _)
        | TEByteLit(_)
        | TECharLit(_)
        | TEBytesLit(_) => ()
        TERevInPlaceView(receiver, _) => walk(receiver)
        TESortView(receiver, _) => walk(receiver)
        TESortBy(_, _, cmp) => walk(cmp)
        TESortByView(receiver, _, cmp) => {
          walk(receiver)
          walk(cmp)
        }
        TESortByKey(_, _, _, map) => walk(map)
        TESortByKeyView(receiver, _, _, map) => {
          walk(receiver)
          walk(map)
        }
        TEBreak(value_opt, _) =>
          match value_opt {
            Some(value) => walk(value)
            None => ()
          }
      }
    }
    match func.body {
      Some(body) => walk(body)
      None => ()
    }
  }
  out
}
// marker test
