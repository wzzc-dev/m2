#!/usr/bin/env bash
# Batch-5 (#491) acceptance check for the moonc protocol shim:
# all 4 batch-5 `%v128.*` i8x16 index/counting `#intrinsic`
# declarations (`i8x16_shuffle`, `i8x16_swizzle`,
# `i8x16_relaxed_swizzle`, `i8x16_popcnt`), built with the
# official `moon` CLI through MOONC_OVERRIDE=<shim> in
# GeneratedC mode (MOONBIT_NEW_NATIVE=0), run under
# qemu-riscv64-static, and diffed against the expected.txt
# generated from an official-moon build of `main_diff.mbt`.
#
# Step 2 is the differential: official `moon` (no MOONC_OVERRIDE)
# builds `main_diff.mbt` — the same checks expressed through the
# public `@simd` functions from `moonbitlang/core/simd` — and its
# output must match the same expected.txt byte for byte.
#
# The demo and the built shim are copied outside the workspace
# before the MOONC_OVERRIDE build: pointing MOONC_OVERRIDE at
# an exe inside the workspace creates a dependency cycle (the
# shim exe is itself built from the workspace, so moon would
# rebuild the shim through the shim).
set -euo pipefail

demo_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$demo_dir/../.." && pwd)"
work_dir="$(mktemp -d)"
diff_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir" "$diff_dir"' EXIT

# 1. Build the shim with the real moon (no MOONC_OVERRIDE).
(cd "$repo_root" && moon build --target native frontend/cmd/moonc)
shim_src="$repo_root/_build/native/debug/build/wzzc-dev/frontend/cmd/moonc/moonc.exe"
cp "$shim_src" "$work_dir/moonc.exe"

# 2. Shim build: copy the demo outside the workspace.
# The shim step uses a `moon.pkg` without the
# `moonbitlang/core/simd` import: `main.mbt` declares every
# operation as a `%v128.*` `#intrinsic`, so the import is not
# needed there, and compiling the core `simd` package from
# source currently fails in its own `lanes.mbt:128` (qualified
# `@int16.Int16::` identifiers are outside the subset) — the
# same pre-existing failure demo10 hits at HEAD. The
# differential below still imports `@simd` and exercises the
# public functions.
cp "$demo_dir/moon.mod" "$demo_dir/main.mbt" \
  "$demo_dir/README.md" "$demo_dir/expected.txt" "$work_dir/"
printf 'pkgtype(kind: "executable")\n' > "$work_dir/moon.pkg"

export MOONC_OVERRIDE="$work_dir/moonc.exe"
export MOONBIT_NEW_NATIVE=0
export MOON_CC=/usr/bin/riscv64-linux-gnu-gcc
export MOONC_RUNTIME_ROOT="$repo_root"
export QEMU_LD_PREFIX=/usr/riscv64-linux-gnu

(cd "$work_dir" && moon build --target native)
actual="$work_dir/actual.txt"
qemu-riscv64-static "$work_dir/_build/native/debug/build/moonc_simd_batch5.exe" > "$actual"
diff -u "$demo_dir/expected.txt" "$actual"
printf 'shim build: demo output matches expected.txt\n'

# 3. Differential: official moon, no MOONC_OVERRIDE.
unset MOONC_OVERRIDE MOONC_RUNTIME_ROOT
cp "$demo_dir/moon.mod" "$demo_dir/moon.pkg" "$demo_dir/README.md" \
  "$demo_dir/expected.txt" "$diff_dir/"
cp "$demo_dir/main_diff.mbt" "$diff_dir/main.mbt"
(cd "$diff_dir" && moon build --target native)
diff_actual="$diff_dir/actual.txt"
qemu-riscv64-static "$diff_dir/_build/native/debug/build/moonc_simd_batch5.exe" > "$diff_actual"
diff -u "$demo_dir/expected.txt" "$diff_actual"
printf 'official-moon differential (main_diff.mbt): output matches expected.txt\n'

printf 'verify.sh: OK\n'
