#!/usr/bin/env bash
# Cold-cache differential harness for the moonc shim.
#
# The prebuilt official core under ~/.moon/lib/core must be
# unreachable during the cold-cache segment. MOON_HOME and HOME
# redirection were measured NOT to isolate it on moon
# 0.1.20261126 (strace: 345 openat() calls into
# ~/.moon/lib/core even with MOON_HOME=<fresh> or HOME=<fresh>).
# The verified isolation mechanism is MOON_CORE_OVERRIDE=<core
# source checkout>: with it, strace shows 0 accesses to
# ~/.moon/lib/core and N accesses to the checkout, and an
# empty directory makes moon fail loudly ("Cannot load the
# standard-library module manifest"). This script therefore:
#
#   1. fetches/pins the official core source (fetch_core.sh),
#   2. self-checks isolation (empty MOON_CORE_OVERRIDE must
#      fail; a fresh MOON_CORE_OVERRIDE build must never touch
#      ~/.moon/lib/core when strace is available),
#   3. builds the shim with the real moon,
#   4. COLD segment: drives the shim's `build-package` directly
#      against pinned core sources (byte, char) with
#      MOON_CORE_OVERRIDE set and a clean work dir — proving
#      those packages compile from source, not from a prebuilt
#      .core. `builtin` is expected to fail (frontend subset
#      lacks #intrinsic FFI; measured first error: top-level
#      constant 'ZERO' needs an explicit type annotation) and
#      is reported as BLOCKED, not hidden. Because moon builds
#      builtin first when MOON_CORE_OVERRIDE is set, an
#      end-to-end `moon build` through the shim cannot complete
#      in cold-cache mode until the frontend grows #intrinsic
#      support — recorded in REPORT.md, not papered over.
#   5. WARM differential: the fixture module (executable
#      importing moonbitlang/core/byte) is built through both
#      chains (official moonc, shim via MOONC_OVERRIDE) and the
#      binaries' stdout is diffed. This proves the shim chain
#      is correct end-to-end; the cold segment proves the core
#      packages themselves are source-compilable.
set -euo pipefail

harness_dir="$(cd "$(dirname "$0")" && pwd)"
repo_root="$(cd "$harness_dir/../.." && pwd)"
work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT
export QEMU_LD_PREFIX=/usr/riscv64-linux-gnu

CORE_HEAD="c08494f31adb8cffed2eea1ce6842c4568e29552"
core_dir="${CORE_DIR:-${COLD_CACHE_HOME:-$HOME/.cache/moonbit-native-cold-cache}/core}"
bash "$harness_dir/fetch_core.sh" "$core_dir" >/dev/null
echo "core source: $core_dir @ $CORE_HEAD"

# ---- 1. Isolation self-check -------------------------------------------
mkdir -p "$work_dir/empty-core"
fixture_src="$harness_dir/fixture"
cp -r "$fixture_src" "$work_dir/fixture-empty"
if (cd "$work_dir/fixture-empty" && MOON_CORE_OVERRIDE="$work_dir/empty-core" \
      MOONBIT_NEW_NATIVE=0 MOON_CC=riscv64-linux-gnu-gcc \
      timeout 180 moon build --target native >"$work_dir/empty.log" 2>&1); then
  echo "FAIL: build succeeded with empty MOON_CORE_OVERRIDE (isolation broken)" >&2
  exit 1
fi
grep -q 'Cannot load the standard-library module manifest' "$work_dir/empty.log" \
  || { echo "FAIL: empty-override build failed for unexpected reason:" >&2; head -5 "$work_dir/empty.log" >&2; exit 1; }
echo "isolation check (a): empty MOON_CORE_OVERRIDE fails loudly: OK"

if command -v strace >/dev/null; then
  cp -r "$fixture_src" "$work_dir/fixture-strace"
  (cd "$work_dir/fixture-strace" && strace -f -e trace=openat \
    -o "$work_dir/strace.log" env MOON_CORE_OVERRIDE="$core_dir" \
    MOONBIT_NEW_NATIVE=0 MOON_CC=riscv64-linux-gnu-gcc \
    timeout 300 moon build --target native >/dev/null 2>&1 || true)
  real_hits="$(grep -c "$HOME/.moon/lib/core" "$work_dir/strace.log" || true)"
  core_hits="$(grep -c "$core_dir" "$work_dir/strace.log" || true)"
  if [ "$real_hits" -ne 0 ] || [ "$core_hits" -eq 0 ]; then
    echo "FAIL: strace shows $real_hits real-home core accesses, $core_hits source-core accesses" >&2
    exit 1
  fi
  echo "isolation check (b): 0 accesses to ~/.moon/lib/core, $core_hits to source checkout: OK"
fi

# ---- 2. Build the shim with the real moon -------------------------------
(cd "$repo_root" && moon build --target native frontend/cmd/moonc >/dev/null)
shim="$work_dir/moonc.exe"
cp "$repo_root/_build/native/debug/build/wzzc-dev/frontend/cmd/moonc/moonc.exe" "$shim"

# ---- 3. COLD segment: shim build-package against pinned core sources ---
echo "--- cold segment: shim build-package from core sources ---"
MOONC_RUNTIME_ROOT="$repo_root" "$shim" build-package -error-format json \
  "$core_dir/byte/byte.mbt" -o "$work_dir/byte.core" \
  -pkg moonbitlang/core/byte -pkg-type library -target native -O0 \
  -i "$work_dir/builtin.mi:moonbitlang/core/builtin" \
  >"$work_dir/byte.log" 2>&1
grep -q '^pkg moonbitlang/core/byte$' "$work_dir/byte.core" \
  && grep -q '^source byte.mbt$' "$work_dir/byte.core" \
  && echo "moonbitlang/core/byte: CONSISTENT (shim compiled byte.mbt from pinned source)" \
  || { echo "FAIL: byte.core missing pkg/source markers" >&2; exit 1; }
grep -q '^pkg moonbitlang/core/byte$' "$work_dir/byte.mi" \
  && echo "moonbitlang/core/byte .mi: non-empty MBMOONC-MI1 metadata: OK"

MOONC_RUNTIME_ROOT="$repo_root" "$shim" build-package -error-format json \
  "$core_dir/char/char_util.mbt" -o "$work_dir/char.core" \
  -pkg moonbitlang/core/char -pkg-type library -target native -O0 \
  >"$work_dir/char.log" 2>&1
grep -q '^pkg moonbitlang/core/char$' "$work_dir/char.core" \
  && echo "moonbitlang/core/char: CONSISTENT (shim compiled char_util.mbt from pinned source)" \
  || { echo "FAIL: char.core missing pkg marker" >&2; exit 1; }

if MOONC_RUNTIME_ROOT="$repo_root" "$shim" build-package -error-format json \
    "$core_dir/builtin/double.mbt" -o "$work_dir/builtin.core" \
    -pkg moonbitlang/core/builtin -pkg-type library -target native -O0 \
    >"$work_dir/builtin.log" 2>&1; then
  echo "moonbitlang/core/builtin: CONSISTENT (unexpected success)" >&2
else
  echo "moonbitlang/core/builtin: BLOCKED (frontend subset lacks #intrinsic FFI)"
  head -1 "$work_dir/builtin.log"
fi

# ---- 4. WARM differential: official vs shim -----------------------------
run_chain() { # $1=name $2=override-or-empty
  local name="$1" override="$2"
  local dir="$work_dir/fixture-$name"
  cp -r "$fixture_src" "$dir"
  local envs=(MOONBIT_NEW_NATIVE=0 MOON_CC=riscv64-linux-gnu-gcc)
  [ -n "$override" ] && envs+=(MOONC_OVERRIDE="$override" MOONC_RUNTIME_ROOT="$repo_root")
  (cd "$dir" && env "${envs[@]}" timeout 600 moon build --target native \
    >"$work_dir/$name.build.log" 2>&1)
  local exe
  exe="$(find "$dir/_build" -name '*.exe' -type f | head -1)"
  [ -n "$exe" ] || { echo "FAIL: $name chain produced no .exe" >&2; tail -20 "$work_dir/$name.build.log" >&2; exit 1; }
  qemu-riscv64-static "$exe" >"$work_dir/$name.output" 2>&1
}
run_chain official ""
run_chain shim "$shim"
if diff -u "$work_dir/official.output" "$work_dir/shim.output" >"$work_dir/diff.txt"; then
  echo "differential: official vs shim stdout IDENTICAL"
  cat "$work_dir/shim.output"
else
  echo "differential: stdout DIFFERS" >&2
  cat "$work_dir/diff.txt" >&2
  exit 1
fi
echo "cold_cache verify.sh: OK"
