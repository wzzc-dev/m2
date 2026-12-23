# Stage-3 report: multi-package shim — `.mi` investigation, dependency graph, test modes

Measured against moon 0.1.20261126 (`~/.moon/bin/moon`) in
GeneratedC mode (`MOONBIT_NEW_NATIVE=0`) with `MOONC_OVERRIDE`
pointing at a logging wrapper around the real `moonc` and
`MOON_CC` at a logging wrapper around
`riscv64-linux-gnu-gcc`. The probe project was a two-package
module (`mathpkg` library + `apppkg` executable importing it),
plus a third variant with a `*_test.mbt` file. Reproduce
everything with `./verify.sh`.

## `.mi` investigation (the deciding experiment)

**`build-interface` was never invoked** — 0 calls across cold
(`_build` removed) and warm rebuilds of `moon build --target
native` and `moon test --target native`, in both probe
variants. `build-package` writes the `.mi` itself.

**The official `.mi` is a binary type-serialization format**
(`MINTF230520` magic, followed by compressed type tables and
package-name strings), not text. Generating a compatible one
would require serializing the full type environment — out of
the frontend subset's reach.

**moon does not parse `.mi` contents.** With the real moonc
producing artifacts, each of the following still rebuilt and
linked successfully:

- replacing `mathpkg.mi` with an empty file, then deleting
  only `apppkg`'s artifacts and rebuilding;
- replacing it with garbage bytes (`GARBAGE NOT A MI FILE`);
- deleting the `.mi` files entirely, then rebuilding both
  `moon build` and `moon test`.

Moon's build graph depends on the `.mi` *path* (passed as
`-i DEP:ALIAS` to the dependent's `build-package`) and on
file timestamps, never on its bytes. Therefore the shim keeps
writing an **empty placeholder `.mi`** — this is now an
evidence-backed decision, not a stage-1 guess. `build-interface`
is implemented as an empty `.mi` writer for protocol
completeness; it is never called in the probed flows.

Honesty note on "cold cache": the probe isolated `MOON_HOME`
to a fresh directory, but moon still read its prebuilt core
from `~/.moon/lib/core` and runtime from `~/.moon/lib/runtime`
(the isolated `MOON_HOME` was populated from those on first
use). The `.mi` conclusions above do not depend on this: they
were established by direct tampering with generated `.mi`
files in an otherwise normal build.

## Dependency graph (shim `build-package`)

Measured invocation (test flow, `mid` importing `lib`):

```
moonc build-package -error-format json mid/mid.mbt \
  -o .../mid/mid.core -pkg wzzc-dev/moonc_demo3/mid \
  -pkg-type library \
  -i .../lib/lib.mi:lib \
  -i .../builtin/builtin.mi:moonbitlang/core/builtin \
  -i .../prelude/prelude.mi:prelude \
  -pkg-sources wzzc-dev/moonc_demo3/mid:<root>/mid \
  -target native -g -O0 -workspace-path <root> \
  -all-pkgs <root>/_build/native/debug/build/all_pkgs.json
```

`-pkg-sources` carries only the *current* package, so the
shim resolves local dependency source dirs by, in order:
(1) an explicit `-pkg-sources` entry, (2) the `-all-pkgs`
JSON (`root` + `rel` → `<workspace-path>/<rel>`), (3) the
`-i DEP:ALIAS` `.mi` path's `_build/.../build/<rel>/`
segment. It then recursively reads each dependency's `.mbt`
files (excluding generated drivers and `*_test.mbt`), checks
for import cycles with a DFS stack, and passes the collected
map to the frontend's `*_with_imports` API, which merges
`pub` declarations under mangled `<alias>__<name>` names.
The `.core` is therefore self-contained; the `dep` lines in
the `.core` header record what was merged. Prebuilt
`moonbitlang/core/*` imports are skipped — their `.core`s
are never decoded, and the shim's embedded runtime supplies
what the subset needs (warm-cache linking of official
prebuilt `.core`s is expected and recorded here).

## `link-core` multi-package selection

Measured: `link-core` receives *all* prebuilt core packages
plus the local ones (`mathpkg.core`, `mathpkg.blackbox_test.core`,
`apppkg.core`, `apppkg.internal_test.core`, ...) with
`-main <pkg>` naming the target. The shim now selects the
single own-format core whose `pkg` matches `-main` exactly
(`apppkg` ≠ `apppkg_blackbox_test`), preferring the
test-mode variant when `-test-mode` is set, and embeds only
it — dependency code is already merged into it, so embedding
a second core would duplicate `mb_init_layouts_entry` and
layout tables. (Stage 1 embedded every test-mode core and
stripped init functions from later ones; that logic is gone.)

## Test modes

Measured `moon test --target native` flow:

- **internal** (`-test-mode`, with a generated
  `__generated_driver_for_internal_test.mbt`): every source
  file's `test` blocks are registered. The shim records all
  `test` blocks in the `.core` and its C driver prints the
  `BEGIN/END MOON TEST RESULT` JSON blocks around each
  `mbtest_<global>`.
- **blackbox** (`-blackbox-test -include-doctests -test-mode`,
  package renamed `<pkg>_blackbox_test`): only `*_test.mbt`
  files contribute tests; the package's ordinary sources are
  passed as `-doctest-only` (their tests report `[]` in
  `__blackbox_test_info.json`). The shim mirrors this: in
  blackbox builds only `*_test.mbt` files record test
  metadata, and `gen-test-info` reports `*_test.mbt` tests
  even under `-doctest-only`.
- **whitebox** (`-whitebox-test -test-mode`): never observed
  from `moon test` in this moon version (0 occurrences in
  every logged flow); the shim handles it exactly like
  internal mode (all source files' tests recorded), and
  `verify.sh` drives it explicitly to pin the behavior.

## Demo

`frontend/moonc_demo3/`: module `wzzc-dev/moonc_demo3` with
`lib` (add/fib/square + a private helper) ← `mid`
(add_squared/fib_plus, imports `lib`) ← `app` (executable,
imports `mid`). This covers a two-level transitive dependency
chain. `app` prints `49`, `62`, `9` (hand-computed:
`(3+4)²=49`, `fib(10)+7=55+7=62`, `(1+2)²=9`). Tests:
`lib` 3 internal + 1 blackbox, `mid` 2 internal + 1
blackbox, `app` 1 internal (no `*_test.mbt`, hence no
blackbox test) — `Total tests: 8, passed: 8`.

`verify.sh` builds the shim with the real `moon`, copies the
demo and shim outside the workspace (avoiding the
dependency-cycle trap from stage 1), builds with
`MOONC_OVERRIDE=<shim> MOONBIT_NEW_NATIVE=0
MOON_CC=/usr/bin/riscv64-linux-gnu-gcc`, runs under
`qemu-riscv64-static`, diffs against `expected.txt`, runs
`moon test --target native`, and additionally drives the
shim directly for `-whitebox-test` and `-blackbox-test`
shapes.

## Verification

- `frontend/moonc_demo3/verify.sh`: OK (output matches,
  `Total tests: 8, passed: 8`, whitebox/blackbox shim checks
  pass).
- `frontend/moonc_demo/verify.sh` (stage-1 regression): OK,
  3 passed.
- Workspace `moon test --target native`: 952 passed.
- `frontend/verify_cross.sh`: exit 0, riscv64/aarch64 outputs
  match the 1079-line hand calculation.
- `moon fmt --check`: passes.

Scope remains the frontend subset: no `#intrinsic`, no
prelude-generics or async sources compiled by the shim;
`moonbitlang/core/*` packages are consumed as prebuilt
`.core`s only.
