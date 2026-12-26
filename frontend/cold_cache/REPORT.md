# Cold-cache acceptance harness — report

Measured against moon 0.1.20261126, repo HEAD `2dcf5a8`
(#486, generic impl on builtin containers). Reproduce with
`./verify.sh` (exit 0). All claims below were re-verified by
that script on the current tree.

## Official core source access

- Source: `https://github.com/moonbitlang/core.git`, pinned
  HEAD **`c08494f31adb8cffed2eea1ce6842c4568e29552`**
  (`chore: drop invalid as_free_fn attribute (#5366)`).
- Fetch: `frontend/cold_cache/fetch_core.sh` (clone/fetch +
  checkout + HEAD verification). Default destination
  `~/.cache/moonbit-native-cold-cache/core` — outside the
  repository, never committed. Override with `CORE_DIR`.
- Access mechanism: `MOON_CORE_OVERRIDE=<checkout>`. This is
  a **local source checkout**, not a `moon.work` member and
  not a submodule: adding core as a workspace member would
  make `moon` resolve it as a dependency of the *workspace*
  (whose root `moon.work` already lists the submodules), and
  a submodule would pin a second copy of the toolchain's own
  standard library. `MOON_CORE_OVERRIDE` is the mechanism
  moon itself provides for exactly this, and it is what the
  harness uses. The prebuilt `~/.moon/lib/core` bundle
  remains only a license/contrast baseline; no shim evidence
  in this harness is produced from it.

## Isolation: what actually works (measured, strace)

| Mechanism | Result |
|---|---|
| `MOON_HOME=<fresh>` | **Ineffective**: 345 `openat()` calls into `~/.moon/lib/core` during `moon build`. |
| `HOME=<fresh>` | **Ineffective**: 345 accesses to `~/.moon/lib/core`; only 1 to the fake home (`.moon/credentials.json`). |
| `MOON_TOOLCHAIN_ROOT=<fresh>` | Effective (errors: "Cannot load the standard-library module manifest"), but moves the whole toolchain, not just core. |
| `MOON_CORE_OVERRIDE=<checkout>` | **Effective**: 0 accesses to `~/.moon/lib/core`, 1254 to the checkout; empty directory fails loudly with "Cannot load the standard-library module manifest". |

`verify.sh` self-checks isolation before doing anything else:
(a) an empty `MOON_CORE_OVERRIDE` must fail with that
message; (b) under `strace`, a real build must show 0 real-home
core accesses and >0 checkout accesses. If either fails the
script exits 1 rather than pretending the cache is cold.
`unshare -rm` (user+mount namespace) was also probed and is
not permitted in this environment (`uid_map: Operation not
permitted`), and there is no passwordless sudo — so no
namespace fallback is claimed.

## Shim completions (frontend/cmd/moonc/main.mbt)

- `-error-format` / `-pkg-type` are parsed and recorded
  (previously parsed-but-dropped). `-pkg-type` lands in the
  `.core` header and `.mi`; errors print the JSON shape
  (`{"severity":"error","message":...}`) when
  `-error-format json` was passed.
- `.mi` is non-empty shim-owned text metadata
  (`MBMOONC-MI1`: pkg, pkg-type, target, test-mode, sources,
  merged deps) instead of an empty placeholder, in both
  `build-package` and `build-interface`. It is **not** the
  official binary `MINTF230520` format (that requires
  serializing the full type environment, out of subset
  reach); moon never parses `.mi` bytes (measured in
  demo3), so this is auditable metadata, not a compatibility
  claim.
- `link-core` does **not** `#include` `runtime_core.c` (see
  the boundary note below: its forward declarations
  conflict with `runtime.c` definitions in one TU); it
  records the `runtime_core.c` path in a comment in the
  generated `.c`, and the harness compiles it as its own
  object and links it in. Both generated drivers (`main`
  and the test driver) now call `moonbit_runtime_init(argc,
  argv)` before `mb_init_layouts_entry()`. Previously
  `main(void)` skipped it.
- `is_core_package` no longer blanket-skips
  `moonbitlang/core/*`. Only the two prelude-injected
  packages are exempted explicitly
  (`is_prelude_injected_core_package`): `builtin` (built on
  `#intrinsic` FFI, outside the subset) and `prelude`
  (injected by moon itself). Every other core package is
  resolved and merged from source through the same
  `-pkg-sources` / `-all-pkgs` / `-i` paths as local
  packages. `dep_dir_from_all_pkgs` now recovers core
  packages' source roots from their `artifact` path (the
  bundle or `MOON_CORE_OVERRIDE` checkout), not the
  importing project's workspace root.
- `build-package` falls back to the package's `moon.pkg`
  import block when no `.mbt` file carries one (official moon
  requires the `moon.pkg` form), prepending only the
  `import { ... }` block so the frontend sees the same
  imports the dependency collector does.

## Cold segment results (pinned core sources, shim build-package)

- `moonbitlang/core/byte` — **CONSISTENT**: `byte.mbt`
  compiles from source; `.core` carries `pkg`/`source`
  markers, `.mi` is non-empty.
- `moonbitlang/core/char` — **CONSISTENT**: `char_util.mbt`
  compiles from source.
- `moonbitlang/core/builtin` — **BLOCKED**: frontend subset
  lacks `#intrinsic` FFI. The harness's cold segment drives
  `builtin/double.mbt` alone and records "unsupported
  expression construct in the subset"; an earlier manual
  full-package probe hit a different first error (top-level
  constant 'ZERO' needing an explicit type annotation) —
  two different first errors on two different inputs, same
  root cause. Because moon builds `builtin` first when
  `MOON_CORE_OVERRIDE` is set, an end-to-end `moon build`
  through the shim cannot complete in cold-cache mode until
  the frontend grows `#intrinsic` support. This is recorded,
  not hidden: the harness asserts the block and prints the
  error.

## Warm differential (fixture: executable importing core/byte)

Both chains use `MOONBIT_NEW_NATIVE=0`, `MOON_CC=riscv64-linux-gnu-gcc`,
clean `_build` each, run under `qemu-riscv64-static`:

```
max-ok
min-ok
10
```

`diff` of stdout: **IDENTICAL**. (The fixture compares
`@byte.MAX_VALUE` / `@byte.MIN_VALUE` with `==` because
`.to_string()` on `Byte` is outside the frontend subset —
a pre-existing subset boundary, unrelated to this task.)

## runtime_core.c boundary

`runtime_core.c` cannot be `#include`d into `link-core`'s
single generated translation unit: its top-of-file forward
declarations use `void *` parameters where `runtime.c`
defines the same functions with `uint8_t *` parameters
(conflicting-types error in one TU; as separate TUs, as in
`frontend/verify_cross.sh`, it is fine). `link-core` therefore
records the `runtime_core.c` path in a comment and the
harness/verify scripts compile it as its own object and link
it in. The `moonbit_runtime_init` call, by contrast, is in
the generated driver and is fully exercised.

## Regression baselines (before and after this change)

- `moon test --target native` (frontend): **1189/1189**
  before and after.
- `frontend/verify_cross.sh`: three architectures,
  **1096 lines** acceptance + **4 lines** test runner, before
  and after.
- `frontend/moonc_demo3/verify.sh`: OK after (8/8 tests,
  internal + blackbox, whitebox/blackbox protocol checks).

## Batch 2 (item 509) — six-package acceptance

Pinned core `c08494f31adb8cffed2eea1ce6842c4568e29552`,
shim `build-package` against pinned core sources
(`MOON_CORE_OVERRIDE`, `-pkg-sources` dependency walk).

Library mode (library sources only):

- `moonbitlang/core/hash/fnv` — rc 0
- `moonbitlang/core/async/internal/io_buffer` — rc 0
- `moonbitlang/core/path/internal/ffi` — rc 0
- `moonbitlang/core/async/internal/bytes_util` — rc 0
- `moonbitlang/core/byte` — rc 0
- `moonbitlang/core/option` — rc 0

Whole-package test mode (library + `*_test.mbt`, `for "test"`
imports included):

- `moonbitlang/core/option` — rc 0
- `moonbitlang/core/byte` — rc 0
- `moonbitlang/core/async/internal/bytes_util` — rc 0
- `moonbitlang/core/async/internal/io_buffer` — rc 0
- `moonbitlang/core/path/internal/ffi` — rc 0
- `moonbitlang/core/hash/fnv` — rc 1 in the concatenated probe
  only (`fnv::sum32a uses unimported package 'fnv'`: the probe
  concatenates library and test files into one program with no
  import). The real blackbox path synthesizes the self-import
  from `-i <lib>.mi:fnv` and passes (see differential below).

Official `moonc` differential (`moon test --target native`,
riscv64, clean `_build`, official chain vs `MOONC_OVERRIDE`
shim chain):

- `hash/fnv` — official 5/5, shim 5/5
- `byte` — official 12/12, shim 12/12
- `option` — official 32/32, shim 32/32
- `async/internal/io_buffer` — official 0/0, shim 0/0
- `path/internal/ffi` — official 0/0, shim 0/0
- `async/internal/bytes_util` — not fixture-testable as a
  standalone module: official moon itself rejects importing
  the internal package `async/internal/test_util` from a
  non-core module ("internal visibility rules"). Verified by
  the whole-package test-mode probe above (rc 0); the
  `test_util` extern "C" call desugars to a no-op in the
  subset.

Regression baselines after this batch:

- `moon test --target native` (frontend): **1666/1666**
  (1654 baseline + 12 batch-2 pins).
- `frontend/verify_cross.sh`: exit 0.
- `frontend/cold_cache/verify.sh`: OK (isolation checks,
  cold segment byte/char, builtin recorded BLOCKED, warm
  differential identical).

## Remaining work

1. Frontend `#intrinsic` support — the only blocker to a
   cold-cache end-to-end `moon build` through the shim
   (builtin is built first under `MOON_CORE_OVERRIDE`).
2. Official binary `.mi` (`MINTF230520`) generation — needs
   type-environment serialization; out of subset reach.
3. More core packages in the cold segment (e.g. `cmp`,
   `bool`, `char` full set) as the subset grows; `cmp`
   currently fails on a type alias (`Reverse`), which is a
   subset gap, not a harness gap.
