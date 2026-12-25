#!/usr/bin/env bash
# Async prerequisites (#490) acceptance check: build the moonc
# shim with the real `moon`, then build this demo with
# `MOONC_OVERRIDE=<shim>` in GeneratedC mode, run the native
# x86_64 binary on this host, and diff against expected.txt.
# The demo exercises the four `%async.*` primitives (suspend /
# resume, run, capture_cancellation, raise_cancellation_signal),
# a `+ nocancel` shield, and `extern "C"` probes into
# `frontend/runtime/mb_async.c` (linked by the shim's link-core).
# Like the other demos, the shim and the demo are copied outside
# the workspace to avoid a dependency cycle.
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
  "$demo_dir/expected.txt" "$work_dir/"

export MOONC_OVERRIDE="$work_dir/moonc.exe"
export MOONBIT_NEW_NATIVE=0
export MOON_CC=/usr/bin/x86_64-linux-gnu-gcc
export MOONC_RUNTIME_ROOT="$repo_root"

# 3. Build the demo through the shim and run it on this host.
(cd "$work_dir" && moon build --target native)
actual="$work_dir/actual.txt"
"$work_dir/_build/native/debug/build/async_demo.exe" > "$actual"
diff -u "$demo_dir/expected.txt" "$actual"
printf 'async demo output matches expected.txt\n'
printf 'verify.sh: OK\n'
