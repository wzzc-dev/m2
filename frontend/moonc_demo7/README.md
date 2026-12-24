# moonc_demo7

Stage-4b-3 acceptance demo for the `frontend/cmd/moonc` shim: a
builtin-subset package of all 8 FixedArray blit-family
`#intrinsic` declarations from `moonbitlang/core/builtin`
(`%fixedarray.fill` on `FixedArray` and `UninitializedArray`,
`%fixedarray.copy` on `FixedArray` and `UninitializedArray`,
`%fixedarray.make_with_blit` on `UninitializedArray`, and
`%fixedarray.make_with_init_blit` on both), built through the
official `moon` CLI with `MOONC_OVERRIDE=<shim>` in GeneratedC
mode (`MOONBIT_NEW_NATIVE=0`, `MOON_CC=riscv64-linux-gnu-gcc`).

`UninitializedArray[T]` shares `FixedArray[T]`'s heap layout
exactly (header `meta` = length, same payload constructors) and
is a distinct type only for identity, mirroring `ReadOnlyArray`
vs `FixedArray`. The blit lowering reuses `blit_from_array`'s
memmove direction branch (forward when the destination starts
before the source, backward otherwise) and its per-step
incref / drop-overwritten-slot rule, except that a fresh
`make_with_blit` destination never reads its uninitialized slots
(`drop_old=false`), and a `FixedArray` `fill` target drops the
overwritten reference while an `UninitializedArray` target does
not (its slots may still hold garbage). Every fallback body in
`main.mbt` is deliberately unrepresentable in the subset
(`None` / `0` / `self`); the frontend synthesizes the body from
the intrinsic name and receiver instead.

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
declarations stripped and the operations expressed through the
public checked forms (`FixedArray::fill` /
`UninitializedArray::fill`, `FixedArray::blit_to`,
`UninitializedArray::unsafe_blit` /
`unsafe_blit_fixed`, `UninitializedArray::make_and_blit`,
`FixedArray::make_and_blit`).

Boundary: same as demos 2–5 — the shim skips
`moonbitlang/core/*` imports and never compiles builtin/prelude
source; moon links its own prebuilt `builtin.core`/`prelude.core`
(warm cache). This demo proves the FixedArray blit-family
intrinsic synthesis and lowering through the shim, not that core
source compiles.
