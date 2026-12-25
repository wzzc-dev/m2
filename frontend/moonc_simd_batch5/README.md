# moonc_simd_batch5

Batch-5 (#491) acceptance demo: the 4 i8x16 index / counting
`%v128.*` intrinsics (`i8x16_shuffle`, `i8x16_swizzle`,
`i8x16_relaxed_swizzle`, `i8x16_popcnt`) declared with
`#intrinsic`, run through the shim and diffed against official
moonc (`main_diff.mbt`, public `@simd` functions). Lane values
are observed through `i8x16_extract_lane_u` as integers, so
both builds print identical output. Run `./verify.sh`.

Boundary semantics follow the pinned core fallbacks
(`simd/simd_memory.mbt`, `simd/simd_int_arith.mbt` at
`c08494f`), verified against the official moon: `shuffle`
routes through `u8_lane`, whose `lane < 8 ? lo : hi` plus
`lane % 8` (MoonBit's Euclidean modulo) folds negative and
`>= 32` indices back into `0..31` instead of yielding zero
(`32 -> value[0]`, `-1 -> value[7]`, `36 -> other[4]`,
`1000 -> other[8]`); `swizzle` / `relaxed_swizzle` yield zero
for index bytes `>= 16` and are identical (core falls back
`relaxed_swizzle` to `swizzle` verbatim); `popcnt` counts set
bits per byte lane.

Like batch 3, the shim build uses a `moon.pkg` without the
`moonbitlang/core/simd` import: compiling the core `simd`
package from source currently fails in its own `lanes.mbt:128`
(qualified `@int16.Int16::` identifiers are outside the
subset), a pre-existing failure at HEAD. The differential
still imports `@simd` and exercises the public functions.
