#!/usr/bin/env bash
# Stage-4b-2 acceptance check for the moonc protocol shim
# (frontend/cmd/moonc): a builtin-subset package of all 24
# bytes/unsafe-class `#intrinsic` declarations
# (%bytes.unsafe_read_uint*, %bytes.unsafe_write_uint*,
# %bytes.unsafe_range_equal, the five view intrinsics,
# %bytesview.get_opt, %array.unsafe_* and
# %mutarrayview.unsafe_mut_view), built with the official `moon`
# CLI through MOONC_OVERRIDE=<shim> in GeneratedC mode
# (MOONBIT_NEW_NATIVE=0), run under qemu-riscv64-static, and
# diffed against the hand-computed expected.txt.
#
# Step 2 is the differential: official `moon` (no MOONC_OVERRIDE)
# builds `main_diff.mbt` — the same user code with the
# `#intrinsic` declarations stripped and the operations
# expressed through the public checked forms — and its output
# must match the same expected.txt byte for byte.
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
cp "$demo_dir/moon.mod" "$demo_dir/moon.pkg" "$demo_dir/main.mbt" \
  "$demo_dir/README.md" "$demo_dir/expected.txt" "$work_dir/"

export MOONC_OVERRIDE="$work_dir/moonc.exe"
export MOONBIT_NEW_NATIVE=0
export MOON_CC=/usr/bin/riscv64-linux-gnu-gcc
export MOONC_RUNTIME_ROOT="$repo_root"
export QEMU_LD_PREFIX=/usr/riscv64-linux-gnu

(cd "$work_dir" && moon build --target native)
actual="$work_dir/actual.txt"
qemu-riscv64-static "$work_dir/_build/native/debug/build/moonc_demo10.exe" > "$actual"
diff -u "$demo_dir/expected.txt" "$actual"
printf 'shim build: demo output matches expected.txt\n'

# 3. Differential: official moon, no MOONC_OVERRIDE. Same
# env, but the real compiler needs no runtime root override.
unset MOONC_OVERRIDE MOONC_RUNTIME_ROOT
cp "$demo_dir/moon.mod" "$demo_dir/moon.pkg" "$demo_dir/README.md" \
  "$demo_dir/expected.txt" "$diff_dir/"
cp "$demo_dir/main_diff.mbt" "$diff_dir/main.mbt"
(cd "$diff_dir" && moon build --target native)
diff_actual="$diff_dir/actual.txt"
qemu-riscv64-static "$diff_dir/_build/native/debug/build/moonc_demo10.exe" > "$diff_actual"
diff -u "$demo_dir/expected.txt" "$diff_actual"
printf 'official-moon differential (main_diff.mbt): output matches expected.txt\n'

# No `moon test` step: the package has no test blocks. The
# frontend unit tests for the intrinsic mapping live in
# frontend/intrinsic_test.mbt.
printf 'verify.sh: OK\n'
