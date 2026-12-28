# extract_census (item 489, discovery only)

Multi-error discovery driver for the extract layer. Runs
`extract_program_recover` once over the census job's concatenated
`main.mbt` (with `// __FILE__` markers) and writes a deduplicated
findings TSV (`family, file, line, col, count`) plus a coverage
summary. It reports extract-layer errors only: no typecheck, no
lower, no fixes. The strict first-error path is untouched; the
recovery implementation is a mechanical copy of
`extract_program_with_prefix` in `frontend/extract_recover_impl.mbt`.

Usage:

    moon build --target native --release ./frontend/cmd/extract_census
    _build/native/release/build/wzzc-dev/frontend/cmd/extract_census/extract_census.exe \
        <jobs-dir> <out-tsv> <out-summary>

Outputs for the item-489 run go to `/tmp/me489-findings.tsv` and
`/tmp/me489-summary.tsv`. Findings are valid only against the base
hash recorded in `/tmp/multi-error-census-20261228.md`.
