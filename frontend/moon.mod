// Learn more about moon.mod configuration:
// https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html
//
// To add a dependency, run this command in your terminal:
//   moon add moonbitlang/parser
//
// Or manually declare it in `import`, for example:
// import {
//   "moonbitlang/parser@0.4.10",
// }

name = "wzzc-dev/frontend"

import {
  "Kaida-Amethyst/MoonLLVM@0.1.15",
  "Kaida-Amethyst/MoonMIR@0.1.0",
  "moonbitlang/lexer@0.4.5",
  "moonbitlang/parser@0.4.10",
}

version = "0.1.0"

readme = "README.md"

repository = ""

license = "Apache-2.0"

keywords = [ ]

preferred_target = "wasm"

description = "Minimal MoonBit subset frontend: moonbitlang/parser AST -> typecheck -> MoonLLVM IR -> MoonMIR assembly"
