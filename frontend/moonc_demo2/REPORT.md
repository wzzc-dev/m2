# Stage-2 report: builtin/prelude minimal subset + intrinsic gap inventory

Measured against moon 0.1.20261126 (`~/.moon/bin/moon`) in
GeneratedC mode (`MOONBIT_NEW_NATIVE=0`,
`MOON_CC=riscv64-linux-gnu-gcc`) through the
`frontend/cmd/moonc` shim. `verify.sh` reproduces everything
end to end.

## What this round did

No shim or frontend change was needed for the minimal subset.
The subset was probed first (a scratch package through the
shim, then through `moon build` + `qemu-riscv64-static`);
every form below already lowered correctly, so this round
adds only the demo, its `verify.sh`, and this inventory.
`frontend/cmd/moonc/main.mbt`, `frontend/lower.mbt` and
`frontend/typecheck.mbt` are untouched.

## demo2: covered API and output vs expected

`frontend/moonc_demo2/` is a single executable package
(`wzzc-dev/moonc_demo2`, `preferred_target = "native"`).
`main` prints, in order:

- `Array[Int]`: literal, `.length()`, `xs[i]` get,
  `xs[i] = v` set, `.push(v)`, `.set(i, v)`, `.get(i)` ->
  `Option[Int]` (hit and miss).
- `String`: `"hello" + " " + "world"`, `.length()`,
  `==` / `!=`.
- Integer arithmetic: `+`, `-`, `*`, `/`, `%`, unary `-`,
  precedence, and the identity `100 / 7 * 7 + 100 % 7 == 100`.
- `println` of `String`, `Int` (via `.to_string()`) and
  `Bool` (via `.to_string()`).

`qemu-riscv64-static` output (21 lines) diffs clean against
`expected.txt`:

```
3
10
99
4
40
11
11
-1
hello world
11
true
false
true
true
13
14
6
2
-5
26
100
```

Three `test` blocks (array get/set/length, string add/eq/
length, integer arithmetic) run through the shim's test-mode
driver: `Total tests: 3, passed: 3, failed: 0`.

## Honest boundary (warm cache)

The shim never compiles `moonbitlang/core/*`: it skips those
imports in `collect_import_sources`
(`frontend/cmd/moonc/main.mbt:744`) and only embeds
own-format `MBMOONC-CORE1` cores; official binary cores are
skipped by magic probe at `link-core`. Moon links its own
prebuilt `builtin.core` / `prelude.core` from
`~/.moon/lib/core` (warm cache). A green `verify.sh`
therefore proves the **user-side subset lowering** through
the shim, not that builtin/prelude source compiles with the
frontend. `MOON_HOME` isolation was not used (it does not
take effect on this moon version), and no cold-cache claim
is made.

## Intrinsic gap inventory (stage-4 input)

Source of truth: `~/.moon/lib/core/builtin` +
`~/.moon/lib/core/prelude` (moon 0.1.20261126). The
`memory/intrinsic-inventory-20261223.md` file referenced in
the task did not exist in this environment, so the inventory
was recomputed directly from those sources; it reconciles
exactly with the stated figures. Counts: 43,293 non-test
lines (`*.mbt` excluding `*_test.mbt`, `*_bench_test.mbt`,
`*_wbtest.mbt`); 98 distinct `#intrinsic("...")` names, 111
occurrences (13 names occur twice, on two receiver types or
two `#cfg` variants). Prefix counts: `array` 12, `arrayview`
8, `bytes` 17, `bytesview` 8, `char` 1, `f64` 1,
`fixedarray` 9, `mutarrayview` 10, `readonlyarray` 4,
`string` 5, `stringview` 6, `v128` 17.

Classification is receiver-strict: **A — frontend already
has an equivalent** means a named frontend lowering covers
that intrinsic's user-facing method on that intrinsic's own
receiver type. **B — mappable to `moonbit_*`**: the runtime
already exports a `moonbit_*` / `mb_*` helper, so stage 4
needs only a mapping, not new runtime code. **C — needs a
new subsystem**: no equivalent exists and the intrinsic
needs new type/backend work (e.g. a 128-bit lane type,
`UninitializedArray`, byte-wise range helpers, or a
`StringView` / `ReadOnlyArray` type).

### A. Frontend already has an equivalent (36)

| Intrinsic | Frontend equivalent |
|---|---|
| `%array.get`, `%arrayview.get`, `%mutarrayview.get`, `%bytesview.get` | `xs[i]` / `v[i]` (`TEIndexGet`; `Bytes`/`BytesView[i]` -> `Byte`) |
| `%array.set`, `%mutarrayview.set` | `xs[i] = v` / `v[i] = v`, `.set(i, v)` (`TEIndexSet`, `TESet`) |
| `%array.length`, `%arrayview.length`, `%mutarrayview.length`, `%bytesview.length` | `.length()` (`TELength`; view length from the stored `length` field) |
| `%array.get_opt`, `%arrayview.get_opt`, `%bytes.get_opt`, `%fixedarray.get_opt` | `.get(i)` -> `Option[T]` (`TEGet`; `BytesView` is rejected — probed: `'.get()' target: expected an Array, FixedArray, ArrayView, MutArrayView, Bytes or HashMap type, found BytesView`) |
| `%arrayview.unsafe_get`, `%mutarrayview.unsafe_get`, `%bytesview.unsafe_get` | `.unsafe_get(i)` (`TEUnsafeGet`; views only, no bounds check) |
| `%mutarrayview.unsafe_set` | `.unsafe_set(i, v)` (`TEUnsafeSet`) |
| `%array.view`, `%arrayview.view`, `%fixedarray.view`, `%mutarrayview.view` | `.exact_view(start~, end?)` (`TEExactView`, bounds-checked) |
| `%array.view_opt`, `%arrayview.view_opt`, `%bytes.view_opt`, `%bytesview.view_opt` | `.get_view(start~, end?)` -> `Option[ArrayView[T]]` / `Option[BytesView]` (`TEArrayGetView` / `TEArrayViewGetView` / `TEBytesGetView`) |
| `%array.clamped_view`, `%arrayview.clamped_view`, `%fixedarray.clamped_view`, `%mutarrayview.clamped_view` | `.clamped_view(start?, end?)` / `xs[start:end]` (`TEArrayClampedView`) |
| `%array.mut_view`, `%mutarrayview.mut_view` | `.mut_view(start?, end?)` (`TEMutArrayView`) |
| `%arrayview.unsafe_view`, `%mutarrayview.unsafe_view` | `.unsafe_view(start~, end~)` (`TEUnsafeView`; views / `FixedArray`) |
| `%string.substring` | `s[start~:end~]` -> `mb_string_substring` (`TESubstring`) |
| `%char.to_string` | `Char::to_string` (`lower_char_to_string`) |

Note the receiver asymmetry this creates for stage 4: the
frontend's view helpers take `ArrayView` / `MutArrayView` /
`FixedArray`, but the intrinsics above are also defined on
`Array` itself (`%array.unsafe_get`, `%array.unsafe_set`,
`%array.unsafe_view`, `%array.unsafe_mut_view`) — those
`Array`-receiver forms are class C, as are `%fixedarray.view_opt`
(`.get_view` rejects `FixedArray`), `%fixedarray.mut_view`
(`.mut_view` accepts only `Array` / `MutArrayView`), and the
`Bytes` / `BytesView` view intrinsics (`%bytes.view`,
`%bytes.clamped_view`, `%bytesview.view`,
`%bytesview.clamped_view`, `%bytesview.unsafe_view`).

### B. Mappable to `moonbit_*` (2)

| Intrinsic | Mapping |
|---|---|
| `%string.unsafe_range_equal` | `mb_string_range_equal` (`frontend/runtime/mb_helpers.c`, declared `lower.mbt:7174`) already used by `contains` / `find` lowering; map the intrinsic to the same helper. |
| `%f64.to_string` | `mb_double_to_string` (`frontend/runtime/mb_helpers.c:551`, `%.17g`), already used by `Double::to_string` (`lower.mbt:1460`). Core's Ryu shortest-round-trip formatting is a separate fidelity question, not a subsystem. |

### C. Needs a new subsystem (60)

| Intrinsic(s) | Why |
|---|---|
| `%v128.*` (17) — `i8x16_splat`, `i16x8_splat`, `i16x8_add`, `i16x8_sub`, `i16x8_eq`, `i16x8_le_u`, `i8x16_eq`, `i16x8_all_true`, `i8x16_all_true`, `v128_and`, `v128_or`, `v128_any_true`, `i16x8_bitmask`, `i8x16_bitmask`, `v128_load`, `v128_load_i16x8`, `v128_store_i16x8` | No `V128` type, no 128-bit lane representation, no MoonMIR vector instructions in the backends. Needs a new value type + codegen. |
| `%bytes.unsafe_read_uint16/32/64_{be,le}`, `%bytes.unsafe_write_uint16/32/64_{be,le}` (12) | No byte-wise multi-byte load/store helpers in `mb_helpers.c`; needs new runtime helpers (or scalar lowering through `unsafe_get`/`unsafe_set`). |
| `%bytes.unsafe_range_equal` (2 occurrences) | Only the string variant exists (`mb_string_range_equal`); the byte-range variant is unimplemented. |
| `%string.code_units`, `%stringview.code_units` (2) | No `StringView` type at all in the frontend (`ResStringView` absent); needs a string-view type + code-unit view lowering. |
| `%string.get_opt`, `%string.view_opt` (2) | `String::get` -> `Option[UInt16]` (code-unit access) and `String::get_view` -> `StringView?` are unimplemented; both need the string-view / code-unit path. |
| `%stringview.*` (5) — `get`, `get_opt`, `length`, `unsafe_get`, `view_opt` (plus `code_units`, counted above) | All receivers are `StringView`, which does not exist in the frontend. |
| `%array.unsafe_get`, `%array.unsafe_set`, `%array.unsafe_view`, `%array.unsafe_mut_view`, `%mutarrayview.unsafe_mut_view` (5) | The checked / view-receiver forms exist, but the unchecked `Array`-receiver forms and `unsafe_mut_view` (unchecked `MutArrayView` construction) are unimplemented. |
| `%fixedarray.view_opt`, `%fixedarray.mut_view` (2) | `.get_view` rejects `FixedArray`; `.mut_view` accepts only `Array` / `MutArrayView` (receiver gaps noted in class A). |
| `%bytesview.get_opt` (1) | `BytesView::get` -> `Option[Byte]` is rejected by `SGet` (probed above); the `BytesView` `.get()` branch is missing. |
| `%bytes.view`, `%bytes.clamped_view`, `%bytesview.view`, `%bytesview.clamped_view`, `%bytesview.unsafe_view` (5) | `Bytes` / `BytesView` `.exact_view` / `.clamped_view` / `.unsafe_view` are unimplemented (only `.get_view` and indexing exist). |
| `%fixedarray.fill` (1) | `FixedArray::unchecked_fill(start, value, len)` (ranged, offset fill) is unimplemented; the frontend's fill loops only cover whole-array `FixedArray::make` / `makei` (fill from 0). |
| `%fixedarray.copy` (2 occurrences) | `FixedArray::unsafe_blit` / `UninitializedArray::unsafe_blit_fixed` — bulk copy with ownership transfer; the frontend has only `MutArrayView::blit_from_array` (view-to-view). |
| `%fixedarray.make_with_blit`, `%fixedarray.make_with_init_blit` (2 each) | `UninitializedArray::unsafe_make_and_blit` — allocation of an uninitialized array; there is no `UninitializedArray` type in the frontend. |
| `%readonlyarray.*` (4) — `clamped_view`, `get_opt`, `view`, `view_opt` | No `ReadOnlyArray` type in the frontend at all; adding it is a new type, not a mapping. |

Class totals: A 36 + B 2 + C 60 = 98. Where a name occurs
twice (e.g. `%fixedarray.copy` on `FixedArray` and
`UninitializedArray`), it is counted once, in the class of
its primary receiver; the occurrence split is noted in the
table.

## Regression results

- `frontend/moonc_demo2/verify.sh`: OK (output matches
  `expected.txt`; `Total tests: 3, passed: 3`).
- `frontend/moonc_demo/verify.sh` (stage-1 regression): OK,
  3 passed.
- `frontend/moonc_demo3/verify.sh` (stage-3 regression): OK,
  8 passed, whitebox/blackbox shim checks pass.
- Workspace `moon test --target native`: `Total tests: 952,
  passed: 952, failed: 0`. (No frontend files were changed
  this round, so the count is unchanged from #428.)
- `frontend/verify_cross.sh`: exit 0, riscv64/aarch64
  outputs match the 1079-line hand calculation.
- `moon fmt --check`: passes.
- No submodule was modified; `git log --oneline -3` is
  unchanged: `7c15ddb` / `1f9695b` / `f5c05f2`.
