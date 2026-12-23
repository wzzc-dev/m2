# moonc_demo5

Stage-4b-1 acceptance demo for the `frontend/cmd/moonc` shim: a
builtin-subset package of all 13 `StringView` / `ReadOnlyArray`
C-class `#intrinsic` declarations from `moonbitlang/core/builtin`
(`%stringview.get`, `.length`, `.unsafe_get`, `.get_opt`,
`.view_opt`, `%stringview.code_units`, `%string.get_opt`,
`%string.view_opt`, `%string.code_units`, and `%readonlyarray.`
`get_opt` / `view` / `view_opt` / `clamped_view`), built through
the official `moon` CLI with `MOONC_OVERRIDE=<shim>` in GeneratedC
mode (`MOONBIT_NEW_NATIVE=0`, `MOON_CC=riscv64-linux-gnu-gcc`).

The frontend gains a `StringView` heap type `{ ptr str, i32 start,
i32 end }` (length = `end - start`) and a `ReadOnlyArray[T]` type
sharing the `FixedArray[T]` heap layout; `code_units` materializes
a fresh `i32`-slot array of the backing string's UTF-16 code units
and views the window over it. Every fallback body in `main.mbt` is
deliberately unrepresentable in the subset (`None` for `T?`,
`self`); the frontend synthesizes the body from the intrinsic name
and receiver instead. The demo calls intrinsics directly in their
`Type::method` spelling and through the user-facing forms
(`.at()`, `.length()`, `.get()`, `.get_view()`, `.code_units()`,
`.exact_view()`, `.clamped_view()`), including surrogate-pair cut
rejection for `get_view`.

Run `./verify.sh` to reproduce the whole loop: it builds the shim
with the real `moon`, copies this demo and the shim outside the
workspace (to avoid a dependency cycle), builds with
`MOONC_OVERRIDE=<shim>`, runs the binary under
`qemu-riscv64-static` and diffs against the hand-computed
`expected.txt`, then builds `main_diff.mbt` with official `moon`
(no `MOONC_OVERRIDE`) and diffs its output against the same
`expected.txt`. Official `moon` cannot compile `#intrinsic`
declarations in a user package (methods on foreign types are
rejected), so `main_diff.mbt` is the same user code with the
declarations stripped and `ReadOnlyArray` values built via
`ReadOnlyArray::from_array` (the core construction path).

Note: `main` is split into `check_string`, `check_string_view`
and `check_readonlyarray` helpers, like demo4. A single `main`
containing all of them trips a register-allocation infinite loop
in MoonMIR's graph coloring (see `MoonMIR/GraphColoring.mbt`
guard); the helpers keep each function below that threshold. The
print order is unchanged, so `expected.txt` is unaffected.

Boundary: same as demos 2–4 — the shim skips
`moonbitlang/core/*` imports and never compiles builtin/prelude
source; moon links its own prebuilt `builtin.core`/`prelude.core`
(warm cache). This demo proves the StringView / ReadOnlyArray
intrinsic synthesis and lowering through the shim, not that core
source compiles.
