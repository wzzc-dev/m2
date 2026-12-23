#!/usr/bin/env bash
# Negative-path check for the `test` block runner: compile the
# intentionally failing program (frontend/examples.mbt::
# test_runner_failing_source) for both architectures, link it with
# c/test_main.c, and assert that qemu exits non-zero (mb_abort
# traps) after printing the first test's name and the failing
# test's name. Kept separate from verify_cross.sh so the failing
# program never enters the passing acceptance sequence.
set -euo pipefail

frontend_dir="$(cd "$(dirname "$0")" && pwd)"
workspace_root="$(cd "$frontend_dir/.." && pwd)"

asm_dir="$frontend_dir/asm"
out_dir="$frontend_dir/_build/cross"
mkdir -p "$asm_dir" "$out_dir"

(
  cd "$workspace_root"
  moon run --target native frontend/cmd/test_fail > "$out_dir/test_fail_output.txt"
)

awk '/^===== FAIL RISCV64 =====/{on=1; next} /^===== FAIL AARCH64 =====/{on=0} on{print}' \
  "$out_dir/test_fail_output.txt" > "$asm_dir/test_fail_riscv64.s"
awk '/^===== FAIL AARCH64 =====/{on=1; next} on{print}' \
  "$out_dir/test_fail_output.txt" > "$asm_dir/test_fail_aarch64.s"

riscv64-linux-gnu-gcc -c "$asm_dir/test_fail_riscv64.s" \
  -o "$out_dir/test_fail_riscv64.o"
aarch64-linux-gnu-gcc -c "$asm_dir/test_fail_aarch64.s" \
  -o "$out_dir/test_fail_aarch64.o"

riscv64-linux-gnu-gcc -static -DMOONBIT_TRIAL_DELETION=1 -I "$frontend_dir/runtime/moonbit-native-runtime/include" \
  "$frontend_dir/c/test_main.c" \
  "$frontend_dir/runtime/moonbit-native-runtime/runtime.c" \
  "$frontend_dir/runtime/moonbit-native-runtime/runtime_core.c" \
  "$frontend_dir/runtime/mb_helpers.c" \
  "$frontend_dir/runtime/moonbit-native-runtime/env.c" \
  "$frontend_dir/runtime/moonbit-native-runtime/dir.c" \
  "$frontend_dir/runtime/moonbit-native-runtime/utf.c" \
  "$out_dir/test_fail_riscv64.o" -lm -o "$out_dir/test_fail_riscv64"
aarch64-linux-gnu-gcc -static -DMOONBIT_TRIAL_DELETION=1 -I "$frontend_dir/runtime/moonbit-native-runtime/include" \
  "$frontend_dir/c/test_main.c" \
  "$frontend_dir/runtime/moonbit-native-runtime/runtime.c" \
  "$frontend_dir/runtime/moonbit-native-runtime/runtime_core.c" \
  "$frontend_dir/runtime/mb_helpers.c" \
  "$frontend_dir/runtime/moonbit-native-runtime/env.c" \
  "$frontend_dir/runtime/moonbit-native-runtime/dir.c" \
  "$frontend_dir/runtime/moonbit-native-runtime/utf.c" \
  "$out_dir/test_fail_aarch64.o" -lm -o "$out_dir/test_fail_aarch64"

check_trap() {
  local arch="$1" binary="$2" runner="$3"
  local output status
  set +e
  output="$("$runner" "$binary" 2>&1)"
  status=$?
  set -e
  printf '%s output:\n%s\n' "$arch" "$output"
  if [ "$status" -eq 0 ]; then
    printf 'FAIL: %s test run exited 0, expected a trap (non-zero exit)\n' "$arch" >&2
    exit 1
  fi
  printf '%s exited %s (expected non-zero)\n' "$arch" "$status"
  case "$output" in
    *"first passes"*"second fails"*) ;;
    *)
      printf 'FAIL: %s output did not print both test names:\n%s\n' "$arch" "$output" >&2
      exit 1
      ;;
  esac
  case "$output" in
    *"all tests passed"*)
      printf 'FAIL: %s printed "all tests passed" despite the failing test\n' "$arch" >&2
      exit 1
      ;;
  esac
}

check_trap riscv64 "$out_dir/test_fail_riscv64" qemu-riscv64-static
check_trap aarch64 "$out_dir/test_fail_aarch64" qemu-aarch64-static
printf 'failing test traps on both architectures (non-zero exit, failing name printed)\n'
