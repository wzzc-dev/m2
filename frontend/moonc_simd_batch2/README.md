# moonc_simd_batch2

Batch-2 (#491) acceptance demo: the 80 saturation/float `%v128.*` intrinsics declared with `#intrinsic`, run through the shim and diffed against official moonc (`main_diff.mbt`, public `@simd` functions). Float lanes are observed through `i32x4_extract_lane` / `i64x2_extract_lane` bit patterns (and a NaN mask check) so both builds print identical integers. Run `./verify.sh`.
