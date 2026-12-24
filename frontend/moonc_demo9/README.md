# moonc_demo9

x86_64 acceptance demo for the `frontend/cmd/moonc` shim: a
single executable package using the minimal builtin/prelude
subset — `Array` get/set/length, `String` add/eq/length,
integer arithmetic, and `println` — built through the official
`moon` CLI with `MOONC_OVERRIDE=<shim>` in GeneratedC mode
(`MOONBIT_NEW_NATIVE=0`, `MOON_CC=x86_64-linux-gnu-gcc`).

Run `./verify.sh` to reproduce the whole loop: it builds the
shim with the real `moon`, copies this demo and the shim
outside the workspace (to avoid a dependency cycle), builds
with `MOONC_OVERRIDE=<shim>`, runs the binary under
`qemu-x86_64-static` and diffs against `expected.txt`, then
runs `moon test --target native` (3 test blocks) and finally
builds the same `main.mbt` with the official `moon` (no
`MOONC_OVERRIDE`) as a differential, which must produce the
same `expected.txt` output.

Boundary: the shim skips `moonbitlang/core/*` imports and
never compiles builtin/prelude source; moon links its own
prebuilt `builtin.core`/`prelude.core` (warm cache). This
demo proves the user-side subset lowering through the shim
on x86_64, not that core source compiles.
