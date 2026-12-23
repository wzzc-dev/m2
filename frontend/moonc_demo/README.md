# moonc_demo

Stage-1 acceptance demo for the `frontend/cmd/moonc` shim: a single
executable package written only in the frontend subset. Build with
the official `moon` CLI through `MOONC_OVERRIDE`.

Run `./verify.sh` to reproduce the whole loop: it builds the shim
with the real `moon`, copies this demo and the shim outside the
workspace (to avoid a dependency cycle), builds with
`MOONC_OVERRIDE=<shim> MOONBIT_NEW_NATIVE=0
MOON_CC=/usr/bin/riscv64-linux-gnu-gcc`, runs the binary under
`qemu-riscv64-static` and diffs against `expected.txt`, then runs
`moon test --target native` (3 test blocks). Measured protocol
details and bring-up notes are in `REPORT.md`.
