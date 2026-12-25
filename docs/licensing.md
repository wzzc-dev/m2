# Licensing, attribution, and dependency pinning

Verified 2026-12-25 from the repository itself (submodule files,
`.mooncakes` checkouts, `gh` API). Where a fact could not be verified,
it is recorded as unverified below — nothing is guessed.

## License of this project

Original code in this repository (root documentation, `frontend/`,
`demo/`) is licensed under the **Apache License, Version 2.0**.
Root and `frontend/` each ship a `LICENSE` copied byte-for-byte from
`MoonLLVM/LICENSE` (verified identical to `MoonMIR/LICENSE` and
`either/LICENSE`; it differs from the core checkout's `LICENSE` only
in the Appendix copyright placeholder, which is left as `[yyyy]`
`[name of copyright owner]` in the project copies).

`frontend/moon.mod` declares `license = "Apache-2.0"`.

## Third-party components

See the root `NOTICE` and `frontend/NOTICE` for the full attribution
list. Summary:

| Component | Provenance | License | Status |
|---|---|---|---|
| MoonLLVM | fork of moonbitlang/MoonLLVM (`wzzc-dev/MoonLLVM`) | Apache-2.0 | **Modified** — 88 files vs `upstream/master` `c544958`; see `MoonLLVM/MODIFICATIONS.md` |
| MoonMIR | fork of moonbitlang/MoonMIR (`wzzc-dev/MoonMIR`) | Apache-2.0 | **Modified** — 29 files vs `upstream/master` `ca528b4`, incl. new x86_64 backend (#430); see `MoonMIR/MODIFICATIONS.md` |
| either | fork of moonbit-community/either (`wzzc-dev/either`) | Apache-2.0 | Unmodified at pin `3795d9d` (0 commits ahead of upstream master) |
| moonbit-native-runtime | moonbitlang/moonbit-native-runtime | Apache-2.0 | Unmodified upstream checkout, pin `4d24a89` |
| moonbitlang/parser | registry 0.4.10 | Apache-2.0 | `LICENSE` file present in `.mooncakes` checkout |
| moonbitlang/lexer | registry 0.4.5 | Apache-2.0 | `license = "Apache-2.0"` in `.mooncakes` `moon.mod` |
| moonbitlang/moon_config | registry 0.4.6 | Apache-2.0 | transitive dep of parser; `license` in `.mooncakes` `moon.mod` |
| moonbitlang/x | registry 0.5.10 (members pin 0.5.6) | Apache-2.0 | transitive dep; `license` in `.mooncakes` `moon.mod` |
| moonbit-community/prettyprinter | registry 0.4.12 | **UNVERIFIED** | see below |
| moonbitlang/core | external checkout via `MOON_CORE_OVERRIDE` | Apache-2.0 + NOTICE | pinned `c08494f`; NOTICE reproduced in `licenses/core-NOTICE.txt` |

Note on the MoonLLVM upstream: the task audit named
`Kaida-Amethyst/MoonLLVM` as upstream, but the submodule's `upstream`
remote is `moonbitlang/MoonLLVM` (verified with `git -C MoonLLVM
remote -v`); `Kaida-Amethyst/*` is only the *registry* naming used in
`moon.mod` import declarations (`Kaida-Amethyst/MoonLLVM@0.1.15`,
`Kaida-Amethyst/MoonMIR@0.1.0`, `Kaida-Amethyst/either@...` in the
submodules' own `moon.mod` files). No `Kaida-Amethyst/MoonMIR`
repository exists on GitHub (404). The actual upstreams are therefore
`moonbitlang/MoonLLVM` and `moonbitlang/MoonMIR`, and the fork diffs
were measured against those.

### prettyprinter — unresolved

`gh api repos/moonbit-community/prettyprinter` returns
`"license": null` (no detected license), and the `.mooncakes`
checkout ships no `LICENSE`/`NOTICE` file — only a
`license = "Apache-2.0"` declaration in its `moon.mod`. The
declaration is not corroborated by the upstream repository. Until
the upstream license is confirmed, prettyprinter must be treated as
license-unverified in redistribution decisions. It is only a
transitive dependency of `moonbitlang/parser` and is not imported
directly by any package in this workspace (verified by grep over
`*.mbt`/`*.pkg`/`*.mod` excluding `_build` and `.mooncakes`).

### MoonBit core NOTICE

The pinned core checkout (`moonbitlang/core` @ `c08494f`) ships a
`NOTICE` covering adaptations from fdlibm, V8, Go, musl (Arm /
Rich Felker), FreeBSD, Cephes, and Orson Peters' UTF-8 DFA. The text
is reproduced **verbatim** (not paraphrased) in
`licenses/core-NOTICE.txt`, copied from
`~/.cache/moonbit-native-cold-cache/core/NOTICE` at HEAD `c08494f`.

### C bridge headers — not applied (scope)

`frontend/runtime/mb_helpers.c`, `frontend/c/main.c` and
`frontend/c/test_main.c` are author-written (all added by `wzzc-dev`
in commits `f70ce00`, `998484d`, `f16b81f`). No SPDX/copyright header
was added to them in this documentation-only pass, because `.c`
files are out of scope. The header to apply (when a source-touching
pass is approved) is:

```c
// Copyright (c) 2026 wzzc-dev
// SPDX-License-Identifier: Apache-2.0
```

No headers were added to upstream-derived C files; none exist under
`frontend/` — the C runtime used at link time is the
`moonbit-native-runtime` submodule (Apache-2.0), which already
carries its own `LICENSE`.

## Dependency pinning (no `moon.lock` exists)

There is no lockfile mechanism in this toolchain: `moon --help`
lists no `lock` subcommand (`moon lock` errors with "no such
subcommand"), and `.mooncakes/.moon-lock` is an empty (0-byte)
lock *file*, not a dependency lock. Dependencies are pinned by:

1. **Git submodule pins** — exact commits recorded as gitlinks:
   `MoonLLVM` `e354751`, `MoonMIR` `d830cd2`, `either` `3795d9d`,
   `moonbit-native-runtime` `4d24a89` (measured with
   `git submodule status`).
2. **`moon.work` workspace members** — `./MoonMIR`, `./MoonLLVM`,
   `./either`, `./demo`, `./frontend`, `./frontend/testpkg`. Local
   members override same-named registry packages, so the fork
   checkouts above (not the registry versions named in `moon.mod`)
   are what gets built.
3. **Registry versions in `moon.mod` / `moon.pkg`** — exact versions
   (e.g. `moonbitlang/parser@0.4.10`, `moonbitlang/lexer@0.4.5`)
   resolved into `.mooncakes/`; these are not a lockfile, but the
   versions are fixed text in the module manifests.
4. **MoonBit core via `MOON_CORE_OVERRIDE`** — a local checkout of
   `moonbitlang/core` pinned at
   `c08494f31adb8cffed2eea1ce6842c4568e29552`, fetched and verified
   by `frontend/cold_cache/fetch_core.sh`. It is deliberately kept
   outside the repository (default
   `~/.cache/moonbit-native-cold-cache/core`) and is never committed.

## PSSL (official moonbit-compiler) — not vendored

Verified 2026-12-25: no official `moonbit-compiler` (PSSL) source is
present in this repository. `git submodule status` lists only the
four submodules above; grep for `pssl` / `moonbit-compiler` over
`*.mbt`, `*.md`, `*.c`, `*.h` (excluding `_build` and `.mooncakes`)
finds no vendored compiler source — the frontend is built on
`moonbitlang/parser` AST only.

## Upstream PR status (verified 2026-12-25, `gh pr list`)

All OPEN:

- moonbitlang/MoonLLVM: #3, #6, #7, #8, #14
- moonbitlang/MoonMIR: #3, #6, #7, #8
- moonbit-community/either: #3

Subjects for the fork-related ones: MoonLLVM #14 "fix: resolve
current toolchain warnings, preserving LLVM formatting"; MoonMIR #6
"fix: restore current-toolchain compatibility and fix aarch64 ELF
loadaddr", #7 "fix: add def x live_out edges to interference graph",
#8 "fix(aarch64): emit 32-bit compares for i32 ICmp".
