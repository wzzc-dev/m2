#!/usr/bin/env bash
set -euo pipefail

frontend_dir="$(cd "$(dirname "$0")" && pwd)"
workspace_root="$(cd "$frontend_dir/.." && pwd)"

asm_dir="$frontend_dir/asm"
out_dir="$frontend_dir/_build/cross"
mkdir -p "$asm_dir" "$out_dir"

# Emit LLVM IR plus MoonMIR riscv64 and aarch64 assembly from the acceptance
# subset program.
(
  cd "$workspace_root"
  moon run --target native frontend/cmd/main > "$out_dir/frontend_output.txt"
)

awk '/^===== RISCV64 =====/{on=1; next} /^===== AARCH64 =====/{on=0} on{print}' \
  "$out_dir/frontend_output.txt" > "$asm_dir/acceptance_riscv64.s"
awk '/^===== AARCH64 =====/{on=1; next} on{print}' \
  "$out_dir/frontend_output.txt" > "$asm_dir/acceptance_aarch64.s"

# Assemble with the system cross C toolchain.
riscv64-linux-gnu-gcc -c "$asm_dir/acceptance_riscv64.s" \
  -o "$out_dir/acceptance_riscv64.o"
aarch64-linux-gnu-gcc -c "$asm_dir/acceptance_aarch64.s" \
  -o "$out_dir/acceptance_aarch64.o"

# Link with the C main and the heap-object runtime statically
# (qemu-user-static has no dynamic library setup).
riscv64-linux-gnu-gcc -static "$frontend_dir/c/main.c" \
  "$frontend_dir/runtime/runtime.c" \
  "$out_dir/acceptance_riscv64.o" -lm -o "$out_dir/acceptance_riscv64"
aarch64-linux-gnu-gcc -static "$frontend_dir/c/main.c" \
  "$frontend_dir/runtime/runtime.c" \
  "$out_dir/acceptance_aarch64.o" -lm -o "$out_dir/acceptance_aarch64"

rv_output="$(qemu-riscv64-static "$out_dir/acceptance_riscv64")"
a64_output="$(qemu-aarch64-static "$out_dir/acceptance_aarch64")"
printf '%s\n' "$rv_output" > "$out_dir/riscv64_output.txt"
printf '%s\n' "$a64_output" > "$out_dir/aarch64_output.txt"

printf '===== riscv64 run output =====\n%s\n' "$rv_output"
printf '===== aarch64 run output =====\n%s\n' "$a64_output"

expected="$frontend_dir/c/expected.txt"
diff -u "$expected" "$out_dir/riscv64_output.txt"
diff -u "$expected" "$out_dir/aarch64_output.txt"
printf 'riscv64 and aarch64 outputs match hand calculation (%s lines)\n' \
  "$(wc -l < "$expected")"
