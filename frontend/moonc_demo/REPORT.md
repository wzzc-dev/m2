# Stage-1 report: moonc protocol shim + single-package native loop

Measured against moon 0.1.20261126 (`~/.moon/bin/moon`) in
GeneratedC mode (`MOONBIT_NEW_NATIVE=0`, `MOON_CC=riscv64-linux-gnu-gcc`)
by wrapping the real `moonc` and `cc` and recording invocations.
The shim lives in `frontend/cmd/moonc/`; this demo is the acceptance
project. Run `verify.sh` to reproduce everything end to end.

## Measured protocol

`build-package` (normal; test variants add `-whitebox-test` /
`-blackbox-test -include-doctests`, `-no-mi`, `-test-mode`, and a
generated `__generated_driver_for_*_test.mbt` source):

```
moonc build-package -error-format json <src>... \
  -o <pkg>.core -pkg <name> -pkg-type executable|library \
  -i <dep>.mi:<alias>... -pkg-sources <name>:<dir>... \
  -target native -g -O0 -workspace-path <dir> -all-pkgs <dir>/all_pkgs.json
```

`gen-test-info` prints the test-info JSON (six groups keyed by file
basename: `tests`, `no_args_tests`, `with_args_tests`,
`with_bench_args_tests`, `async_tests`, `async_tests_with_args`):

```
moonc gen-test-info -json <src>... [-doctest-only FILE]... \
  -target native [-include-doctests]
```

`build-interface` was never invoked by moon in the probed flows
(build, test, whitebox/blackbox); the shim still implements it as an
empty `.mi` writer, and replacing a generated `.mi` with an empty file
did not disturb rebuilds.

`link-core` — crucially, in GeneratedC mode `-o` is a **`.c` file**,
not an object or binary. Moon then compiles and links it itself:

```
moonc link-core <dep>.core... <pkg>.core \
  -main <pkg> -o <pkg>.c -pkg-config-path <pkg>/moon.pkg \
  -pkg-sources <name>:<dir>... -target native -g -O0
# test mode adds:
#   -test-mode -exported_functions moonbit_test_driver_internal_execute,moonbit_test_driver_finish
#   (and inputs such as hello.core + hello.blackbox_test.core,
#    or hello.whitebox_test.core / hello.internal_test.core)
```

Moon's own `cc` steps for the generated file (measured):

```
riscv64-linux-gnu-gcc -o __moonbit_link_core__/main.o -I$MOON_HOME/include \
  -g -c -fwrapv -fno-strict-aliasing -ffp-contract=off -Og \
  -DMOONBIT_ALLOCATOR=MOONBIT_ALLOCATOR_SYSTEM <pkg>.c
riscv64-linux-gnu-gcc -o <pkg>.exe -g -Og \
  __moonbit_link_core__/main.o libruntime.a -lm
```

(libruntime.a is built from moon's own `~/.moon/lib/runtime/*.c` with
`-O2`; because the shim embeds the runtime sources itself, the
archive only supplies symbols the generated TU does not define.)

Official `.core` files are binary (`MCORE240123` magic). The shim
writes a self-describing text core (magic `MBMOONC-CORE1`: package,
target, test-mode, per-file test metadata, then `---ASM---` and the
MoonMIR assembly), and `link-core` skips every input that does not
start with that magic (checked by a cheap first-bytes probe, never
decoded as text).

## Shim design

- `build-package` concatenates the package sources (skipping
  `__generated_driver_for_*` files and `-doctest-only` /
  `.mbt.md` inputs) and calls the frontend's `*_assembly` /
  `test_*_assembly`; architecture comes from `MOON_CC`
  (riscv64 default).
- `link-core` emits one C translation unit: `#define
  MOONBIT_TRIAL_DELETION 1`, absolute-path `#include`s of the
  `moonbit-native-runtime` submodule sources
  (`runtime.c`, `env.c`, `dir.c`, `utf.c`) plus
  `frontend/runtime/mb_helpers.c`, each core's assembly as a
  top-level `__asm__` block, and a C `main` driver calling
  `mb_init_layouts_entry()`, `mb_init_top_lets()`, then the user
  entry (renamed `mb_user_main`). Test mode instead emits a driver
  that parses `argv[1]` selections (`file:start-end,...` joined by
  `/`) and prints the official `BEGIN/END MOON TEST RESULT` JSON
  blocks around each selected `mbtest_<index>`.
- Errors are reported as `moonc shim: <message>` on stderr with a
  non-zero exit (no JSON diagnostics in stage 1).

## Bugs found during bring-up (both fixed)

1. `stub.c::utf16_to_utf8` returned a buffer with no NUL terminator;
   `fopen` then scanned uninitialized heap, so whether a path
   "existed" depended on heap history (first seen as
   "link-core fails when an official core precedes the own core").
   The buffer now always reserves a terminator byte.
2. The frontend's assembly leaves the assembler in `.data`/`.bss`
   after the `moonbit_layout_table_data` table. Embedding it in a
   top-level `__asm__` therefore made the C compiler emit its next
   function into `.data`, and the assembler rejected cross-section
   `.uleb128` differences. Each `__asm__` block is now bookended
   with `.text`.

## Verification

- `verify.sh`: builds the shim with the real moon, copies the demo
  and shim outside the workspace (building from inside the repo
  with `MOONC_OVERRIDE` pointing at `_build/.../moonc.exe` creates
  a dependency cycle), builds with the shim, runs under
  `qemu-riscv64-static` (`QEMU_LD_PREFIX=/usr/riscv64-linux-gnu`),
  diffs against `expected.txt`, then runs
  `moon test --target native` (3/3 passed).
- Workspace `moon test --target native`: 952 passed.
- `frontend/verify_cross.sh`: exit 0, riscv64/aarch64 outputs match
  the 1079-line hand calculation.

Stage-1 scope only: single-package projects in the frontend subset
(no `#intrinsic`, prelude generics, async, FFI); no promise of
official core compilation.
