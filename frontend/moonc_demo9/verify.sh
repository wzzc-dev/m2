#!/usr/bin/env bash
# x86_64 acceptance check for the moonc protocol shim
# (frontend/cmd/moonc): the minimal builtin/prelude subset
# (Array get/set/length, String add/eq/length, integer
# arithmetic, println), built with the official `moon` CLI
# through MOONC_OVERRIDE=<shim> in GeneratedC mode
# (MOONBIT_NEW_NATIVE=0), run under qemu-x86_64-static,
# diffed against expected.txt, then `moon test --target
# native` (3 test blocks) and an official-moon differential
# (same main.mbt, no MOONC_OVERRIDE) that must produce the
# same expected.txt output.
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
diff_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir" "$diff_dir"' EXIT

# 1. Build the shim with the real moon (no MOONC_OVERRIDE).
(cd "$repo_root" && moon build --target native frontend/cmd/moonc)
shim_src="$repo_root/_build/native/debug/build/wzzc-dev/frontend/cmd/moonc/moonc.exe"
cp "$shim_src" "$work_dir/moonc.exe"

# 2. Copy the demo outside the workspace.
cp "$demo_dir/moon.mod" "$demo_dir/moon.pkg" "$demo_dir/main.mbt" \
  "$demo_dir/README.md" "$demo_dir/expected.txt" "$work_dir/"

export MOONC_OVERRIDE="$work_dir/moonc.exe"
export MOONBIT_NEW_NATIVE=0
export MOON_CC=/usr/bin/x86_64-linux-gnu-gcc
export MOONC_RUNTIME_ROOT="$repo_root"

# 3. Build the demo through the shim and run it under qemu.
(cd "$work_dir" && moon build --target native)
actual="$work_dir/actual.txt"
qemu-x86_64-static "$work_dir/_build/native/debug/build/moonc_demo9.exe" > "$actual"
diff -u "$demo_dir/expected.txt" "$actual"
printf 'shim build: demo output matches expected.txt\n'

# 4. Run the test blocks through the shim.
(cd "$work_dir" && moon test --target native > "$work_dir/moon_test.txt" 2>&1)
grep -q 'Total tests: 3, passed: 3, failed: 0' "$work_dir/moon_test.txt"
printf 'moon test: 3 passed\n'

# 5. Differential: official moon, no MOONC_OVERRIDE, same
# user code via main_diff.mbt (the `let mut` bindings dropped:
# the shim's subset requires `let mut` for `.push()`, while
# the official compiler lints it as unused mutability).
# The real compiler needs no runtime root override.
unset MOONC_OVERRIDE MOONC_RUNTIME_ROOT
cp "$demo_dir/moon.mod" "$demo_dir/moon.pkg" "$demo_dir/README.md" \
  "$demo_dir/expected.txt" "$diff_dir/"
cp "$demo_dir/main_diff.mbt" "$diff_dir/main.mbt"
(cd "$diff_dir" && moon build --target native)
diff_actual="$diff_dir/actual.txt"
qemu-x86_64-static "$diff_dir/_build/native/debug/build/moonc_demo9.exe" > "$diff_actual"
diff -u "$demo_dir/expected.txt" "$diff_actual"
printf 'official-moon differential: output matches expected.txt\n'

printf 'verify.sh: OK\n'
