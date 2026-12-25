#!/usr/bin/env bash
set -euo pipefail

frontend_dir="$(cd "$(dirname "$0")" && pwd)"
workspace_root="$(cd "$frontend_dir/.." && pwd)"

asm_dir="$frontend_dir/asm"
out_dir="$frontend_dir/_build/cross"
mkdir -p "$asm_dir" "$out_dir"

# Emit LLVM IR plus MoonMIR riscv64, aarch64 and x86_64 assembly from the
# acceptance subset program.
(
  cd "$workspace_root"
  moon run --target native frontend/cmd/main > "$out_dir/frontend_output.txt"
)

awk '/^===== RISCV64 =====/{on=1; next} /^===== AARCH64 =====/{on=0} on{print}' \
  "$out_dir/frontend_output.txt" > "$asm_dir/acceptance_riscv64.s"
awk '/^===== AARCH64 =====/{on=1; next} /^===== X86_64 =====/{on=0} on{print}' \
  "$out_dir/frontend_output.txt" > "$asm_dir/acceptance_aarch64.s"
awk '/^===== X86_64 =====/{on=1; next} on{print}' \
  "$out_dir/frontend_output.txt" > "$asm_dir/acceptance_x86_64.s"

# Assemble with the system cross C toolchain.
riscv64-linux-gnu-gcc -c "$asm_dir/acceptance_riscv64.s" \
  -o "$out_dir/acceptance_riscv64.o"
aarch64-linux-gnu-gcc -c "$asm_dir/acceptance_aarch64.s" \
  -o "$out_dir/acceptance_aarch64.o"
x86_64-linux-gnu-gcc -c "$asm_dir/acceptance_x86_64.s" \
  -o "$out_dir/acceptance_x86_64.o"

# Link with the C main, the official moonbit-native-runtime submodule
# (runtime.c / runtime_core.c, compiled with
# -DMOONBIT_TRIAL_DELETION=1 so cycle collection actually reclaims
# pure reference cycles), the frontend-only helpers in
# mb_helpers.c, and the env.c / dir.c / utf.c subset from the
# submodule (upstream fs.c is not linked — its entry points need the
# thread_pool job infrastructure, see object-model-design.md 2.8), statically
# (qemu-user-static has no dynamic library setup).
riscv64-linux-gnu-gcc -static -DMOONBIT_TRIAL_DELETION=1 -I "$workspace_root/moonbit-native-runtime/include" \
  "$frontend_dir/c/main.c" \
  "$workspace_root/moonbit-native-runtime/runtime.c" \
  "$workspace_root/moonbit-native-runtime/runtime_core.c" \
  "$frontend_dir/runtime/mb_helpers.c" \
  "$frontend_dir/runtime/mb_async.c" \
  "$workspace_root/moonbit-native-runtime/env.c" \
  "$workspace_root/moonbit-native-runtime/dir.c" \
  "$workspace_root/moonbit-native-runtime/utf.c" \
  "$out_dir/acceptance_riscv64.o" -lm -o "$out_dir/acceptance_riscv64"
aarch64-linux-gnu-gcc -static -DMOONBIT_TRIAL_DELETION=1 -I "$workspace_root/moonbit-native-runtime/include" \
  "$frontend_dir/c/main.c" \
  "$workspace_root/moonbit-native-runtime/runtime.c" \
  "$workspace_root/moonbit-native-runtime/runtime_core.c" \
  "$frontend_dir/runtime/mb_helpers.c" \
  "$frontend_dir/runtime/mb_async.c" \
  "$workspace_root/moonbit-native-runtime/env.c" \
  "$workspace_root/moonbit-native-runtime/dir.c" \
  "$workspace_root/moonbit-native-runtime/utf.c" \
  "$out_dir/acceptance_aarch64.o" -lm -o "$out_dir/acceptance_aarch64"
x86_64-linux-gnu-gcc -static -DMOONBIT_TRIAL_DELETION=1 -I "$workspace_root/moonbit-native-runtime/include" \
  "$frontend_dir/c/main.c" \
  "$workspace_root/moonbit-native-runtime/runtime.c" \
  "$workspace_root/moonbit-native-runtime/runtime_core.c" \
  "$frontend_dir/runtime/mb_helpers.c" \
  "$frontend_dir/runtime/mb_async.c" \
  "$workspace_root/moonbit-native-runtime/env.c" \
  "$workspace_root/moonbit-native-runtime/dir.c" \
  "$workspace_root/moonbit-native-runtime/utf.c" \
  "$out_dir/acceptance_x86_64.o" -lm -o "$out_dir/acceptance_x86_64"

rv_output="$(qemu-riscv64-static "$out_dir/acceptance_riscv64")"
a64_output="$(qemu-aarch64-static "$out_dir/acceptance_aarch64")"
x86_output="$(qemu-x86_64-static "$out_dir/acceptance_x86_64")"
printf '%s\n' "$rv_output" > "$out_dir/riscv64_output.txt"
printf '%s\n' "$a64_output" > "$out_dir/aarch64_output.txt"
printf '%s\n' "$x86_output" > "$out_dir/x86_64_output.txt"

printf '===== riscv64 run output =====\n%s\n' "$rv_output"
printf '===== aarch64 run output =====\n%s\n' "$a64_output"
printf '===== x86_64 run output =====\n%s\n' "$x86_output"

expected="$frontend_dir/c/expected.txt"
diff -u "$expected" "$out_dir/riscv64_output.txt"
diff -u "$expected" "$out_dir/aarch64_output.txt"
diff -u "$expected" "$out_dir/x86_64_output.txt"
printf 'riscv64, aarch64 and x86_64 outputs match hand calculation (%s lines)\n' \
  "$(wc -l < "$expected")"

# --- test block runner -------------------------------------------------
# Emit MoonMIR riscv64, aarch64 and x86_64 assembly for the `test`
# block acceptance program (with the generated `test_main` entry
# point).
(
  cd "$workspace_root"
  moon run --target native frontend/cmd/test_main > "$out_dir/test_output.txt"
)

awk '/^===== TEST RISCV64 =====/{on=1; next} /^===== TEST AARCH64 =====/{on=0} on{print}' \
  "$out_dir/test_output.txt" > "$asm_dir/test_runner_riscv64.s"
awk '/^===== TEST AARCH64 =====/{on=1; next} /^===== TEST X86_64 =====/{on=0} on{print}' \
  "$out_dir/test_output.txt" > "$asm_dir/test_runner_aarch64.s"
awk '/^===== TEST X86_64 =====/{on=1; next} on{print}' \
  "$out_dir/test_output.txt" > "$asm_dir/test_runner_x86_64.s"

# Assemble with the system cross C toolchain.
riscv64-linux-gnu-gcc -c "$asm_dir/test_runner_riscv64.s" \
  -o "$out_dir/test_runner_riscv64.o"
aarch64-linux-gnu-gcc -c "$asm_dir/test_runner_aarch64.s" \
  -o "$out_dir/test_runner_aarch64.o"
x86_64-linux-gnu-gcc -c "$asm_dir/test_runner_x86_64.s" \
  -o "$out_dir/test_runner_x86_64.o"

# Link with the test C driver, the official
# moonbit-native-runtime submodule and frontend helpers (same as the
# acceptance link above), statically (qemu-user-static has no
# dynamic library setup).
riscv64-linux-gnu-gcc -static -DMOONBIT_TRIAL_DELETION=1 -I "$workspace_root/moonbit-native-runtime/include" \
  "$frontend_dir/c/test_main.c" \
  "$workspace_root/moonbit-native-runtime/runtime.c" \
  "$workspace_root/moonbit-native-runtime/runtime_core.c" \
  "$frontend_dir/runtime/mb_helpers.c" \
  "$frontend_dir/runtime/mb_async.c" \
  "$workspace_root/moonbit-native-runtime/env.c" \
  "$workspace_root/moonbit-native-runtime/dir.c" \
  "$workspace_root/moonbit-native-runtime/utf.c" \
  "$out_dir/test_runner_riscv64.o" -lm -o "$out_dir/test_runner_riscv64"
aarch64-linux-gnu-gcc -static -DMOONBIT_TRIAL_DELETION=1 -I "$workspace_root/moonbit-native-runtime/include" \
  "$frontend_dir/c/test_main.c" \
  "$workspace_root/moonbit-native-runtime/runtime.c" \
  "$workspace_root/moonbit-native-runtime/runtime_core.c" \
  "$frontend_dir/runtime/mb_helpers.c" \
  "$frontend_dir/runtime/mb_async.c" \
  "$workspace_root/moonbit-native-runtime/env.c" \
  "$workspace_root/moonbit-native-runtime/dir.c" \
  "$workspace_root/moonbit-native-runtime/utf.c" \
  "$out_dir/test_runner_aarch64.o" -lm -o "$out_dir/test_runner_aarch64"
x86_64-linux-gnu-gcc -static -DMOONBIT_TRIAL_DELETION=1 -I "$workspace_root/moonbit-native-runtime/include" \
  "$frontend_dir/c/test_main.c" \
  "$workspace_root/moonbit-native-runtime/runtime.c" \
  "$workspace_root/moonbit-native-runtime/runtime_core.c" \
  "$frontend_dir/runtime/mb_helpers.c" \
  "$frontend_dir/runtime/mb_async.c" \
  "$workspace_root/moonbit-native-runtime/env.c" \
  "$workspace_root/moonbit-native-runtime/dir.c" \
  "$workspace_root/moonbit-native-runtime/utf.c" \
  "$out_dir/test_runner_x86_64.o" -lm -o "$out_dir/test_runner_x86_64"

test_rv_output="$(qemu-riscv64-static "$out_dir/test_runner_riscv64")"
test_a64_output="$(qemu-aarch64-static "$out_dir/test_runner_aarch64")"
test_x86_output="$(qemu-x86_64-static "$out_dir/test_runner_x86_64")"
printf '%s\n' "$test_rv_output" > "$out_dir/test_riscv64_output.txt"
printf '%s\n' "$test_a64_output" > "$out_dir/test_aarch64_output.txt"
printf '%s\n' "$test_x86_output" > "$out_dir/test_x86_64_output.txt"

printf '===== riscv64 test run output =====\n%s\n' "$test_rv_output"
printf '===== aarch64 test run output =====\n%s\n' "$test_a64_output"
printf '===== x86_64 test run output =====\n%s\n' "$test_x86_output"

test_expected="$frontend_dir/c/test_expected.txt"
diff -u "$test_expected" "$out_dir/test_riscv64_output.txt"
diff -u "$test_expected" "$out_dir/test_aarch64_output.txt"
diff -u "$test_expected" "$out_dir/test_x86_64_output.txt"
printf 'test runner outputs match hand calculation (%s lines)\n' \
  "$(wc -l < "$test_expected")"
