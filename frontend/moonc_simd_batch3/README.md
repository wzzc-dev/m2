# moonc_simd_batch3

Batch-3 (#491) acceptance demo: the 21 memory `%v128.*` intrinsics
over `FixedArray[Byte]` declared with `#intrinsic`, run through the
shim and diffed against official moonc (`main_diff.mbt`, public
`@simd` functions). Lane values are observed through the batch-1
extractors as integers, so both builds print identical output.
Bounds accesses are unchecked (matching the pre-existing
`v128_load` / `v128_store_i16x8` arms); out-of-range `*_lane`
indices keep the value unchanged (loads) or perform no store.
Run `./verify.sh`.

Like batch 2, the shim build uses a `moon.pkg` without the
`moonbitlang/core/simd` import: compiling the core `simd` package
from source currently fails in its own `lanes.mbt:128` (qualified
`@int16.Int16::` identifiers are outside the subset), a
pre-existing failure at HEAD. The differential still imports
`@simd` and exercises the public functions.
