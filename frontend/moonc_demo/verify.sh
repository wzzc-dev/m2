#!/usr/bin/env bash
# Stage-1 acceptance check for the moonc protocol shim
# (frontend/cmd/moonc): build the shim with the real `moon`,
# then build this demo with `MOONC_OVERRIDE=<shim>` in GeneratedC
# mode (`MOONBIT_NEW_NATIVE=0`), run the native binary under
# qemu-riscv64-static, diff against expected.txt, and run
# `moon test --target native` (3 test blocks).
#
# The demo and the built shim are copied outside the workspace
# before the MOONC_OVERRIDE build: pointing MOONC_OVERRIDE at
# an exe inside the workspace creates a dependency cycle
# (the shim exe is itself built from the workspace, so moon
# would rebuild the shim through the shim).
set -euo pipefail

demo_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$demo_dir/../.." && pwd)"
work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT

# 1. Build the shim with the real moon (no MOONC_OVERRIDE).
(cd "$repo_root" && moon build --target native frontend/cmd/moonc)
shim_src="$repo_root/_build/native/debug/build/wzzc-dev/frontend/cmd/moonc/moonc.exe"
cp "$shim_src" "$work_dir/moonc.exe"

# 2. Copy the demo outside the workspace.
cp "$demo_dir/moon.mod" "$demo_dir/moon.pkg" "$demo_dir/main.mbt" \
  "$demo_dir/README.md" "$demo_dir/expected.txt" "$work_dir/"

export MOONC_OVERRIDE="$work_dir/moonc.exe"
export MOONBIT_NEW_NATIVE=0
export MOON_CC=/usr/bin/riscv64-linux-gnu-gcc
export MOONC_RUNTIME_ROOT="$repo_root"
export QEMU_LD_PREFIX=/usr/riscv64-linux-gnu

# 3. Build the demo through the shim and run it under qemu.
(cd "$work_dir" && moon build --target native)
actual="$work_dir/actual.txt"
qemu-riscv64-static "$work_dir/_build/native/debug/build/moonc_demo.exe" > "$actual"
diff -u "$demo_dir/expected.txt" "$actual"
printf 'demo output matches expected.txt\n'

# 4. Run the test blocks through the shim.
(cd "$work_dir" && moon test --target native > "$work_dir/moon_test.txt" 2>&1)
grep -q 'Total tests: 3, passed: 3, failed: 0' "$work_dir/moon_test.txt"
printf 'moon test: 3 passed\n'
printf 'verify.sh: OK\n'
