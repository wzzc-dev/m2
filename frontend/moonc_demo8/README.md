# moonc_demo8

Stage-4b-2 acceptance demo for the `frontend/cmd/moonc` shim: a
builtin-subset package of all 24 bytes/unsafe-class `#intrinsic`
declarations from `moonbitlang/core/builtin` — the six
`%bytes.unsafe_read_uint*` reads on `Bytes` plus the six private
`fixedarray_read_*` helpers on `FixedArray[Byte]`, the six
`%bytes.unsafe_write_uint*` writes on `FixedArray[Byte]`,
`%bytes.unsafe_range_equal`, the five view intrinsics
(`%bytes.view`, `%bytesview.view`, `%bytes.clamped_view`,
`%bytesview.clamped_view`, `%bytesview.unsafe_view`),
`%bytesview.get_opt`, and the five Array/MutArrayView unsafe
forms (`%array.unsafe_get`, `%array.unsafe_set`,
`%array.unsafe_view`, `%array.unsafe_mut_view`,
`%mutarrayview.unsafe_mut_view`) — built through the official
`moon` CLI with `MOONC_OVERRIDE=<shim>` in GeneratedC mode
(`MOONBIT_NEW_NATIVE=0`, `MOON_CC=riscv64-linux-gnu-gcc`).

Multi-byte reads and writes go through byte-wise `mb_bytes_*`
runtime helpers (no unaligned loads), mirroring core's fallback
bodies; `unsafe_range_equal` goes through the memcmp-style
`mb_bytes_range_equal` helper, which aborts on out-of-range
ranges like the checked `range_equal`. The view intrinsics reuse
the existing bounds-checked / clamping / unchecked view
lowerings. Every fallback body in `main.mbt` is deliberately
unrepresentable in the subset (`0` / `None` / `self`); the
frontend synthesizes the body from the intrinsic name and
receiver instead.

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
public checked forms (`BytesView::unsafe_read_*`,
`Bytes::range_equal`, `exact_view` / `clamped_view` /
`unsafe_view` / `unsafe_mut_view`, `Array::unsafe_get` /
`Array::unsafe_set`).

Boundary: same as demos 2–7 — the shim skips
`moonbitlang/core/*` imports and never compiles builtin/prelude
source; moon links its own prebuilt `builtin.core`/`prelude.core`
(warm cache). This demo proves the bytes/unsafe intrinsic
synthesis and lowering through the shim, not that core source
compiles.
