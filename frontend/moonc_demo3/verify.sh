#!/usr/bin/env bash
# Stage-3 acceptance check for the moonc protocol shim
# (frontend/cmd/moonc): a three-package dependency graph
# (lib <- mid <- app) built with the official `moon` CLI through
# MOONC_OVERRIDE=<shim> in GeneratedC mode (MOONBIT_NEW_NATIVE=0),
# run under qemu-riscv64-static, diffed against expected.txt,
# then `moon test --target native` (internal + blackbox test
# blocks across all three packages).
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
trap 'rm -rf "$work_dir"' EXIT

# 1. Build the shim with the real moon (no MOONC_OVERRIDE).
(cd "$repo_root" && moon build --target native frontend/cmd/moonc)
shim_src="$repo_root/_build/native/debug/build/wzzc-dev/frontend/cmd/moonc/moonc.exe"
cp "$shim_src" "$work_dir/moonc.exe"

# 2. Copy the demo outside the workspace.
cp -r "$demo_dir/lib" "$demo_dir/mid" "$demo_dir/app" \
  "$demo_dir/moon.mod" "$demo_dir/README.md" "$demo_dir/expected.txt" \
  "$work_dir/"

export MOONC_OVERRIDE="$work_dir/moonc.exe"
export MOONBIT_NEW_NATIVE=0
export MOON_CC=/usr/bin/riscv64-linux-gnu-gcc
export MOONC_RUNTIME_ROOT="$repo_root"
export QEMU_LD_PREFIX=/usr/riscv64-linux-gnu

# 3. Build the demo through the shim and run it under qemu.
(cd "$work_dir" && moon build --target native)
actual="$work_dir/actual.txt"
qemu-riscv64-static "$work_dir/_build/native/debug/build/app/app.exe" > "$actual"
diff -u "$demo_dir/expected.txt" "$actual"
printf 'demo output matches expected.txt\n'

# 4. Run the test blocks through the shim. Expected counts
# (hand calculation):
#   lib: 3 internal (lib.mbt) + 1 blackbox (lib_test.mbt)
#   mid: 2 internal (mid.mbt) + 1 blackbox (mid_test.mbt)
#   app: 1 internal (main.mbt); app has no *_test.mbt, so no
#        blackbox test for it
#   total: 8
(cd "$work_dir" && moon test --target native > "$work_dir/moon_test.txt" 2>&1)
grep -q 'Total tests: 8, passed: 8, failed: 0' "$work_dir/moon_test.txt"
printf 'moon test: 8 passed (3 packages: internal + blackbox)\n'

# 5. Explicit test-mode checks: drive the shim directly for the
# three protocol shapes moon uses (internal `-test-mode`,
# blackbox `-blackbox-test -include-doctests`, and the
# `-whitebox-test` variant moon reserves for whitebox runs).
# Each must produce a test-mode .core with the right test set.
shim="$work_dir/moonc.exe"
"$shim" build-package -error-format json "$work_dir/lib/lib.mbt" \
  -o "$work_dir/whitebox.core" -pkg wzzc-dev/moonc_demo3/lib \
  -pkg-type executable -target native -g -O0 -no-mi -test-mode \
  -whitebox-test -workspace-path "$work_dir"
grep -q '^test lib.mbt	0	0	lib add' "$work_dir/whitebox.core"
printf 'whitebox (-whitebox-test -test-mode): internal tests recorded\n'

"$shim" build-package -error-format json "$work_dir/lib/lib_test.mbt" \
  -o "$work_dir/blackbox.core" -pkg wzzc-dev/moonc_demo3/lib_blackbox_test \
  -pkg-type executable -target native -g -O0 -no-mi -test-mode \
  -blackbox-test -include-doctests -workspace-path "$work_dir" \
  -i "$work_dir/lib/lib.mi:lib" \
  -pkg-sources wzzc-dev/moonc_demo3/lib:"$work_dir/lib"
grep -q '^test lib_test.mbt	0	0	lib add from outside' "$work_dir/blackbox.core"
printf 'blackbox (-blackbox-test -include-doctests): only *_test.mbt tests recorded\n'

printf 'verify.sh: OK\n'
