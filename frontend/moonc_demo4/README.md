# moonc_demo4

Stage-4 acceptance demo for the `frontend/cmd/moonc` shim: a
builtin-subset package of all 38 A-class and B-class
`#intrinsic` declarations from `moonbitlang/core/builtin`
(the 36 A-class mappings onto existing lowerings plus the 2
B-class mappings onto `mb_string_range_equal` and
`mb_double_to_string`; the 60 C-class intrinsics are out of
scope), built through the official `moon` CLI with
`MOONC_OVERRIDE=<shim>` in GeneratedC mode
(`MOONBIT_NEW_NATIVE=0`, `MOON_CC=riscv64-linux-gnu-gcc`).

Every fallback body in `main.mbt` is deliberately
unrepresentable in the subset (`self.len`, `None` for `T?`,
`str`); the frontend synthesizes the body from the intrinsic
name and receiver instead. The demo calls intrinsics directly
in their `Type::method` spelling and through the user-facing
forms (indexing, `.length()`, `.get()`, views, `.unsafe_*`,
`.substring()`, `contains` / `find`).

Run `./verify.sh` to reproduce the whole loop: it builds the
shim with the real `moon`, copies this demo and the shim
outside the workspace (to avoid a dependency cycle), builds
with `MOONC_OVERRIDE=<shim>`, runs the binary under
`qemu-riscv64-static` and diffs against the hand-computed
`expected.txt`, then builds `main_diff.mbt` with official
`moon` (no `MOONC_OVERRIDE`) and diffs its output against the
same `expected.txt`. Official `moon` cannot compile
`#intrinsic` declarations in a user package (methods on
foreign types are rejected), so `main_diff.mbt` is the same
user code with the declarations stripped and
`%string.unsafe_range_equal` replaced by a plain helper.

Note: `main` is split into `check_array`, `check_fixedarray`,
`check_bytes` and `check_string` helpers. A single `main`
containing all of them trips a register-allocation infinite
loop in MoonMIR's graph coloring (see
`MoonMIR/GraphColoring.mbt` guard); the helpers keep each
function below that threshold. The print order is unchanged,
so `expected.txt` is unaffected.

Boundary: same as demos 2 and 3 — the shim skips
`moonbitlang/core/*` imports and never compiles
builtin/prelude source; moon links its own prebuilt
`builtin.core`/`prelude.core` (warm cache). This demo proves
the intrinsic synthesis and lowering through the shim, not
that core source compiles.
