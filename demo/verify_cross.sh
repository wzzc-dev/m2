#!/usr/bin/env bash
set -euo pipefail

demo_dir="$(cd "$(dirname "$0")" && pwd)"
workspace_root="$(cd "$demo_dir/.." && pwd)"

asm_dir="$demo_dir/asm"
out_dir="$demo_dir/_build/cross"
mkdir -p "$asm_dir" "$out_dir"

# Run the MoonBit demo (MoonLLVM IR -> MoonMIR riscv64/aarch64 assembly).
(
  cd "$workspace_root"
  moon run --target native demo/cmd/main > "$out_dir/demo_output.txt"
)

awk '/^===== RISCV64 =====/{on=1; next} /^===== AARCH64 =====/{on=0} on{print}' \
  "$out_dir/demo_output.txt" > "$asm_dir/add_riscv64.s"
awk '/^===== AARCH64 =====/{on=1; next} on{print}' \
  "$out_dir/demo_output.txt" > "$asm_dir/add_aarch64.s"

# Assemble with the system cross C toolchain.
riscv64-linux-gnu-gcc -c "$asm_dir/add_riscv64.s" -o "$out_dir/add_riscv64.o"
aarch64-linux-gnu-gcc -c "$asm_dir/add_aarch64.s" -o "$out_dir/add_aarch64.o"

# Link with the C main statically (qemu-user-static has no dynamic library setup).
riscv64-linux-gnu-gcc -static "$demo_dir/c/main.c" "$out_dir/add_riscv64.o" \
  -o "$out_dir/add_riscv64"
aarch64-linux-gnu-gcc -static "$demo_dir/c/main.c" "$out_dir/add_aarch64.o" \
  -o "$out_dir/add_aarch64"

rv_output="$(qemu-riscv64-static "$out_dir/add_riscv64")"
a64_output="$(qemu-aarch64-static "$out_dir/add_aarch64")"
printf 'riscv64 add(40, 2) -> %s\n' "$rv_output"
printf 'aarch64 add(40, 2) -> %s\n' "$a64_output"

test "$rv_output" = "42"
test "$a64_output" = "42"
