# moonc_simd_batch4

Batch-4 (#491) acceptance demo: the 47 cross-width `%v128.*`
intrinsics (extend / extmul / extadd_pairwise / narrow / dot
products / float<->int convert and saturating trunc), declared
with `#intrinsic`, run through the shim and diffed against
official moonc (`main_diff.mbt`, public `@simd` functions).
Lane values are observed through the batch-1 extractors as
integer bit patterns, so both builds print identical output.
`relaxed_trunc_*` shares the saturating `trunc_sat_*`
behaviour (NaN -> 0, overflow clamps), matching pinned core's
delegating fallbacks. Run `./verify.sh`.
