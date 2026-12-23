# moonc_demo3

Stage-3 acceptance demo for the `frontend/cmd/moonc` shim: a
three-package dependency graph (`lib` <- `mid` <- `app`) built
through the official `moon` CLI with `MOONC_OVERRIDE=<shim>` in
GeneratedC mode (`MOONBIT_NEW_NATIVE=0`,
`MOON_CC=/usr/bin/riscv64-linux-gnu-gcc`). Run `./verify.sh` to
reproduce: it builds the shim with the real `moon`, copies this
demo and the shim outside the workspace (to avoid a dependency
cycle), builds with the shim, runs under `qemu-riscv64-static`
and diffs against `expected.txt`, then runs
`moon test --target native` (internal + blackbox test blocks
across all three packages). Measured protocol details and the
`.mi` investigation are in `REPORT.md`.
