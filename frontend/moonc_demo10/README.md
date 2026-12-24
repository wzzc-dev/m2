# moonc_demo10

Stage-4b acceptance demo for the `frontend/cmd/moonc` shim: a
builtin-subset package of all 17 `%v128.*` `#intrinsic`
declarations from `moonbitlang/core/builtin/simd.mbt` —
`i8x16_splat` / `i16x8_splat`, `v128_load`, both
`v128_load_i16x8` overloads (`String` and
`FixedArray[UInt16]`, distinguished by the first argument's
type), `v128_store_i16x8`, `v128_and` / `v128_or`,
`v128_any_true`, `i16x8_add` / `i16x8_sub` (16-bit wrapping per
lane), `i16x8_le_u`, `i8x16_eq` / `i16x8_eq`,
`i8x16_bitmask` / `i16x8_bitmask`, and `i8x16_all_true` /
`i16x8_all_true` — built through the official `moon` CLI with
`MOONC_OVERRIDE=<shim>` in GeneratedC mode
(`MOONBIT_NEW_NATIVE=0`, `MOON_CC=riscv64-linux-gnu-gcc`).

V128 is simulated with scalar i32 arithmetic only: a counted
heap object of four `i32` words. Byte lanes are little-endian
within each word; i16 lanes are the low/high 16-bit halves.
Lane extraction uses logical shifts and masks, repacking uses
masked shifts and ORs, comparisons produce `0xFF` / `0xFFFF`
lane masks, and the bitmasks / reductions combine the lane
sign bits / non-zero tests. No hardware vector instructions
are emitted. Every fallback body in `main.mbt` is deliberately
unrepresentable in the subset (`0` / `()`); the frontend
synthesizes the body from the intrinsic name instead.

Run `./verify.sh` to reproduce the whole loop: it builds the
shim, runs `main.mbt` under `qemu-riscv64-static`, diffs the
output against `expected.txt`, then runs the differential
against `main_diff.mbt` (the same checks with the public
`@simd` functions from `moonbitlang/core/simd`, plus scalar
reference helpers for the two builtin-only operations) and
requires the same output byte for byte.
