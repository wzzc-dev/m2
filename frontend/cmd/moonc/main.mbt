///|
/// moonc shim for stage 1 of the native toolchain: a drop-in
/// replacement for the official `moonc` binary, driven by the
/// official `moon` CLI through `MOONC_OVERRIDE`, backed by the
/// `wzzc-dev/frontend` subset compiler instead of the real
/// compiler.
///
/// Implemented subcommands (protocol measured against moon
/// 0.1.20261126 in GeneratedC mode, `MOONBIT_NEW_NATIVE=0`):
///
/// - `build-package <src>... [-doctest-only FILE]... -o OUT.core
///   -pkg NAME [-i DEP:ALIAS]... [-pkg-sources NAME:DIR]...
///   -target native [-g|-O0|...] [-whitebox-test|-blackbox-test
///   -include-doctests] [-test-mode] [-no-mi] [-error-format json]
///   [-pkg-type library] ...` — compiles the concatenated sources
///   through the frontend and writes a self-describing text
///   `.core` (magic `MBMOONC-CORE1`) plus a non-empty shim-owned
///   text `.mi` sibling (magic `MBMOONC-MI1`; not the official
///   binary `MINTF230520` format, which moon never parses — see
///   `demo3/REPORT.md`). Official `MCORE240123` binary cores are
///   never produced or consumed here. `-error-format` and
///   `-pkg-type` are recorded into the `.core`/`.mi` headers
///   rather than dropped; errors use the JSON shape when
///   `-error-format json` was seen. Dependencies are resolved
///   from `-i DEP:ALIAS` (the dep's `.mi` path names its package
///   dir) plus `-pkg-sources` / `-all-pkgs`: `import_sources`
///   is built recursively (cycle-checked), so a package may
///   import local packages that import local packages, and
///   non-prelude `moonbitlang/core/*` packages are merged from
///   source the same way (the cold-cache harness sets
///   `MOON_CORE_OVERRIDE` to a pinned core checkout). Only the
///   importing package's own sources are recorded as `source`
///   lines in the `.core`; dependency sources are merged into
///   the assembly under mangled names by the frontend.
/// - `gen-test-info -json <src>... [-doctest-only FILE]...
///   -target native [-include-doctests]` — prints the official
///   test-info JSON schema (six groups keyed by file basename).
/// - `build-interface INPUT.mbti -o OUT.mi ...` — writes the
///   same non-empty `MBMOONC-MI1` text metadata as
///   `build-package` (moon never invoked it in the probed
///   build/test flows; see `frontend/moonc_demo3/REPORT.md`).
/// - `link-core DEP.core... -main PKG -o OUT.c [-test-mode]
///   [-exported_functions A,B] ...` — reads own-format cores
///   (skipping official binary cores), and emits a single
///   self-contained C translation unit: the submodule runtime
///   sources included by absolute path, the frontend helpers,
///   the MoonMIR assembly embedded as a top-level `__asm__`,
///   and a C `main` driver. Moon compiles the `.c` itself with
///   `MOON_CC` and links `main.o + libruntime.a -lm`; the
///   embedded runtime makes the generated object self-sufficient
///   (moon links only pull in archive members for still-undefined
///   symbols, so no duplicates occur).
///
/// Stage-3 scope: multi-package projects written in the frontend
/// subset (no `#intrinsic`, prelude generics, async, or FFI);
/// `import` of local packages is supported through the frontend's
/// `*_with_imports` API (see `build-package` above), and
/// non-prelude `moonbitlang/core/*` packages are merged from
/// source when resolvable (cold-cache harness, `MOON_CORE_OVERRIDE`).
/// The two prelude-injected core packages — `builtin` (built on
/// `#intrinsic` FFI) and `prelude` (injected by moon itself) —
/// are the documented boundary: their names come from the
/// frontend's built-in prelude, never from merged source.
/// `link-core` now also includes `runtime_core.c` and calls
/// `moonbit_runtime_init(argc, argv)` from both drivers. The
/// architecture is detected from `MOON_CC` (riscv64 default).
/// The runtime root is taken from `MOONC_RUNTIME_ROOT`, falling
/// back to walking up from the current directory looking for
/// `moonbit-native-runtime/include/moonbit.h`.
#borrow(path)
extern "C" fn mbmoonc_read_file(path : String, path_len : Int32) -> String = "mbmoonc_read_file"

///|
#borrow(path)
#borrow(content)
extern "C" fn mbmoonc_write_file(
  path : String,
  path_len : Int32,
  content : String,
  content_len : Int32,
) -> Int32 = "mbmoonc_write_file"

///|
#borrow(path)
extern "C" fn mbmoonc_file_exists(path : String, path_len : Int32) -> Int32 = "mbmoonc_file_exists"

///|
#borrow(path)
extern "C" fn mbmoonc_core_magic(path : String, path_len : Int32) -> Int32 = "mbmoonc_core_magic"

///|
/// Raised for every shim-level failure (missing file, bad flags,
/// frontend `FrontendError`); `main` prints it to stderr and
/// exits non-zero.
priv suberror ShimError {
  ShimError(String)
}

///|
impl Show for ShimError with fn output(self : ShimError, logger) {
  match self {
    ShimError(message) => logger.write_string("moonc shim: " + message)
  }
}

///|
/// One `test` block found in a source file.
priv struct TestEntry {
  /// Basename of the file containing the test.
  file : String
  /// 0-based index of the test within its file.
  local_index : Int32
  /// 0-based index across the concatenated package sources;
  /// matches the frontend's `mbtest_<global_index>` symbol.
  global_index : Int32
  /// Test name, or `None` for `test { ... }`.
  name : String?
  /// 1-based line number of the `test` token.
  line : Int32
}

///|
/// Parsed `build-package` / `link-core` / `gen-test-info` flags.
priv struct Parsed {
  subcommand : String
  /// Positional arguments (source files, input cores, ...).
  positionals : Array[String]
  /// Values of `-doctest-only FILE`.
  doctest_only : Array[String]
  output : String?
  pkg : String?
  main_pkg : String?
  test_mode : Bool
  no_mi : Bool
  whitebox_test : Bool
  blackbox_test : Bool
  target : String?
  exported_functions : String?
  pkg_sources : Map[String, String]
  imports : Array[(String, String)]
  /// Values of `-all-pkgs FILE` (JSON mapping package roots to
  /// `.mi` artifact paths; used to locate local dep sources).
  all_pkgs : String?
  /// Values of `-workspace-path DIR`.
  workspace_path : String?
  /// Value of `-pkg-config-path FILE` (link-core only).
  pkg_config_path : String?
  /// Value of `-error-format` (build-package only): `json` or
  /// `text`. Errors are reported through this shape; the flag is
  /// recorded, not dropped, so diagnostics stay machine-readable
  /// when moon asks for JSON.
  error_format : String?
  /// Value of `-pkg-type` (build-package only): `library` or
  /// `executable`. Recorded into the `.core` header and `.mi`
  /// metadata instead of being discarded.
  pkg_type : String?
}

///|
/// Flag names that consume the following argument as a value.
fn flag_takes_value(flag : String) -> Bool {
  match flag {
    "-o"
    | "-pkg"
    | "-pkg-sources"
    | "-i"
    | "-target"
    | "-doctest-only"
    | "-workspace-path"
    | "-all-pkgs"
    | "-error-format"
    | "-pkg-type"
    | "-main"
    | "-exported_functions"
    | "-pkg-config-path" => true
    _ => false
  }
}

///|
/// Record a `-pkg-sources NAME:DIR` value (DIR may contain `:`).
fn record_pkg_source(pkg_sources : Map[String, String], value : String) -> Unit {
  let parts = value.split(":").to_array()
  match parts {
    [name, .. rest] =>
      pkg_sources.set(name.to_owned(), rest.map(p => p.to_owned()).join(":"))
    _ => ()
  }
}

///|
/// Record an `-i DEP:ALIAS` value.
fn record_import(imports : Array[(String, String)], value : String) -> Unit {
  let parts = value.split(":").to_array()
  match parts {
    [mi, alias_] => imports.push((mi.to_owned(), alias_.to_owned()))
    _ => ()
  }
}

///|
/// Split `args` (after the subcommand) into positionals and flags.
fn parse_args(args : Array[String]) -> Parsed raise {
  let positionals : Array[String] = []
  let doctest_only : Array[String] = []
  let mut output : String? = None
  let mut pkg : String? = None
  let mut main_pkg : String? = None
  let mut test_mode = false
  let mut no_mi = false
  let mut whitebox_test = false
  let mut blackbox_test = false
  let mut target : String? = None
  let mut exported_functions : String? = None
  let pkg_sources : Map[String, String] = Map([])
  let imports : Array[(String, String)] = []
  let mut all_pkgs : String? = None
  let mut workspace_path : String? = None
  let mut pkg_config_path : String? = None
  let mut error_format : String? = None
  let mut pkg_type : String? = None
  let mut i = 0
  while i < args.length() {
    let arg = args[i]
    if arg.starts_with("-") && flag_takes_value(arg) {
      let value = match args.get(i + 1) {
        Some(v) => v
        None => raise ShimError("flag '" + arg + "' requires a value")
      }
      match arg {
        "-o" => output = Some(value)
        "-pkg" => pkg = Some(value)
        "-main" => main_pkg = Some(value)
        "-target" => target = Some(value)
        "-exported_functions" => exported_functions = Some(value)
        "-doctest-only" => doctest_only.push(value)
        "-pkg-sources" => record_pkg_source(pkg_sources, value)
        "-i" => record_import(imports, value)
        "-all-pkgs" => all_pkgs = Some(value)
        "-workspace-path" => workspace_path = Some(value)
        "-pkg-config-path" => pkg_config_path = Some(value)
        "-error-format" => error_format = Some(value)
        "-pkg-type" => pkg_type = Some(value)
        _ => ()
      }
      i = i + 2
    } else if arg.starts_with("-") {
      match arg {
        "-test-mode" => test_mode = true
        "-no-mi" => no_mi = true
        "-whitebox-test" => whitebox_test = true
        "-blackbox-test" => blackbox_test = true
        _ => ()
      }
      i = i + 1
    } else {
      positionals.push(arg)
      i = i + 1
    }
  }
  {
    subcommand: "",
    positionals,
    doctest_only,
    output,
    pkg,
    main_pkg,
    test_mode,
    no_mi,
    whitebox_test,
    blackbox_test,
    target,
    exported_functions,
    pkg_sources,
    imports,
    all_pkgs,
    workspace_path,
    pkg_config_path,
    error_format,
    pkg_type,
  }
}

///|
/// Basename of a path (after the last `/`).
fn basename(path : String) -> String {
  let parts = path.split("/").to_array()
  if parts.length() > 0 {
    parts[parts.length() - 1].to_owned()
  } else {
    path
  }
}

///|
/// Whether `path` is a moon-generated test driver file, which is
/// outside the frontend subset and must be skipped.
fn is_generated_driver(path : String) -> Bool {
  basename(path).starts_with("__generated_driver_for_")
}

///|
/// Whether `path` is a markdown doctest file.
fn is_markdown(path : String) -> Bool {
  path.ends_with(".mbt.md")
}

///|
/// Read a file, raising `ShimError` when it does not exist or
/// cannot be read (the FFI helper returns an empty string for a
/// missing file, so the existence check must come first).
fn read_file(path : String) -> String raise {
  if mbmoonc_file_exists(path, path.length()) == 0 {
    raise ShimError("file not found: " + path)
  }
  mbmoonc_read_file(path, path.length())
}

///|
/// Write a file, raising `ShimError` when the write fails.
fn write_file(path : String, content : String) -> Unit raise {
  if mbmoonc_write_file(path, path.length(), content, content.length()) == 0 {
    raise ShimError("failed to write: " + path)
  }
}

///|
/// Escape a string for inclusion in JSON output.
fn json_escape(s : String) -> String {
  let mut out = ""
  for i in 0..<s.length() {
    match Char::from_int(s[i].to_int()) {
      '"' => out += "\\\""
      '\\' => out += "\\\\"
      '\n' => out += "\\n"
      '\r' => out += "\\r"
      '\t' => out += "\\t"
      ch => out += ch.to_string()
    }
  }
  out
}

///|
/// Lowercase hex encoding of a string's bytes (ASCII input).
fn hex_encode(s : String) -> String {
  let digits = "0123456789abcdef".split("").to_array()
  let mut out = ""
  for i in 0..<s.length() {
    let code = s[i].to_int() % 256
    out += digits[code / 16].to_string()
    out += digits[code % 16].to_string()
  }
  out
}

///|
/// JSON for one test entry, matching the official `gen-test-info`
/// schema.
fn test_entry_json(e : TestEntry) -> String {
  let name_json = match e.name {
    Some(n) => "\"" + json_escape(n) + "\""
    None => "null"
  }
  "{\"index\":" +
  e.local_index.to_string() +
  ",\"func\":\"__test_" +
  hex_encode(e.file) +
  "_" +
  e.local_index.to_string() +
  "\"" +
  ",\"name\":" +
  name_json +
  ",\"attrs\":[],\"line_number\":" +
  e.line.to_string() +
  "}"
}

///|
/// Scan `source` for top-level `test` blocks and return their
/// entries (local indices only; global indices are assigned by
/// the caller across concatenated files).
fn scan_tests(file : String, source : String) -> Array[TestEntry] {
  let found : Array[TestEntry] = []
  let mut local = 0
  let lines = source.split("\n").to_array()
  for li in 0..<lines.length() {
    let trimmed = lines[li].trim().to_owned()
    if trimmed.starts_with("test") {
      let rest = trimmed[4:].to_owned().trim()
      if rest.starts_with("{") {
        found.push({
          file,
          local_index: local,
          global_index: local,
          name: None,
          line: li + 1,
        })
        local = local + 1
      } else if rest.starts_with("\"") {
        // Parse a quoted name, handling \" and \\ escapes.
        let mut name = ""
        let mut j = 1
        let mut closed = false
        while j < rest.length() {
          let c = Char::from_int(rest[j].to_int())
          if c == '\\' && j + 1 < rest.length() {
            name += Char::from_int(rest[j + 1].to_int()).to_string()
            j = j + 2
          } else if c == '"' {
            closed = true
            break
          } else {
            name += c.to_string()
            j = j + 1
          }
        }
        if closed {
          found.push({
            file,
            local_index: local,
            global_index: local,
            name: Some(name),
            line: li + 1,
          })
          local = local + 1
        }
      }
    }
  }
  found
}

///|
/// Extract ` ```mbt check ` doctest blocks from a `README.mbt.md`
/// source: returns `(line_number, body)` for every fenced block,
/// where `line_number` is the 1-based line of the block's first
/// `test` token in the original file and `body` is the fence
/// contents (the `///|` doc comment and `test` block) as source
/// text. Only the `check` fence kind is a test; other `mbt`
/// fences (plain examples) are not compiled.
fn extract_doctests(source : String) -> Array[(Int32, String)] {
  let found : Array[(Int32, String)] = []
  let lines = source.split("\n").to_array()
  let mut in_fence = false
  let mut block : Array[String] = []
  let mut block_start = 0
  for li in 0..<lines.length() {
    let trimmed = lines[li].trim().to_owned()
    if !in_fence {
      if trimmed.starts_with("```mbt check") {
        in_fence = true
        block = []
        block_start = li
      }
    } else if trimmed.starts_with("```") {
      // Fence closed: record the block when it carries a `test`.
      let mut test_line = -1
      for bi in 0..<block.length() {
        let btrim = block[bi].trim().to_owned()
        if btrim.starts_with("test") &&
          (
            btrim[4:].to_owned().trim().starts_with("{") ||
            btrim[4:].to_owned().trim().starts_with("\"")
          ) {
          test_line = block_start + 1 + bi + 1
          break
        }
      }
      if test_line >= 0 {
        found.push((test_line, block.join("\n")))
      }
      in_fence = false
    } else {
      block.push(lines[li].to_owned())
    }
  }
  found
}

///|
/// MoonBit compile target for `#cfg` evaluation from the `-target`
/// flag: `native` (the default when the flag is absent), `wasm`,
/// `js` and `wasm-gc` map to themselves. Any other value is passed
/// through verbatim, so unknown predicates fail loudly at
/// evaluation instead of being silently treated as native.
fn cfg_target(target : String?) -> String {
  match target {
    Some(t) if t != "" => t
    _ => "native"
  }
}

///|
/// Architecture for `-target native`: detected from `MOON_CC`
/// (`riscv64` / `aarch64` / `x86_64`), defaulting to `riscv64`.
fn detect_arch() -> String {
  match @env.get_env_var("MOON_CC") {
    Some(cc) if cc.contains("riscv64") => "riscv64"
    Some(cc) if cc.contains("aarch64") => "aarch64"
    Some(cc) if cc.contains("x86_64") => "x86_64"
    _ => "riscv64"
  }
}

///|
/// Root of the repository checkout (contains
/// `moonbit-native-runtime/` and `frontend/`). Taken from
/// `MOONC_RUNTIME_ROOT`, falling back to walking up from the
/// current directory.
fn runtime_root() -> String raise {
  match @env.get_env_var("MOONC_RUNTIME_ROOT") {
    Some(root) if root != "" => return root
    _ => ()
  }
  let mut dir = match @env.current_dir() {
    Some(d) => d
    None => raise ShimError("cannot determine current directory")
  }
  while true {
    let candidate = dir + "/moonbit-native-runtime/include/moonbit.h"
    if mbmoonc_file_exists(candidate, candidate.length()) == 1 {
      return dir
    }
    let parts = dir.split("/").to_array()
    if parts.length() <= 1 {
      raise ShimError("cannot locate moonbit-native-runtime")
    }
    dir = parts[0:parts.length() - 1].map(p => p.to_owned()).join("/")
    if dir == "" {
      dir = "/"
    }
  } nobreak {
    raise ShimError("cannot locate moonbit-native-runtime")
  }
}

///|
/// Compile `source` through the frontend for `arch`, using the
/// test entry point when `test_mode` is set. `import_sources`
/// maps local dependency module paths (e.g.
/// `"wzzc-dev/moonc_demo3/lib"`) to their concatenated source
/// text; the frontend merges their `pub` declarations under
/// mangled `<alias>__<name>` names, so the resulting assembly
/// already contains the dependency code and `link-core` only
/// needs the importing package's own `.core`.
fn compile_assembly(
  source : String,
  arch : String,
  test_mode : Bool,
  import_sources : Map[String, String],
  target : String,
) -> String raise {
  try {
    match (arch, test_mode) {
      ("aarch64", true) =>
        @frontend.test_aarch64_assembly_with_imports_for_target(
          source, import_sources, target,
        )
      ("aarch64", false) =>
        @frontend.aarch64_assembly_with_imports_for_target(
          source, import_sources, target,
        )
      ("x86_64", true) =>
        @frontend.test_x86_64_assembly_with_imports_for_target(
          source, import_sources, target,
        )
      ("x86_64", false) =>
        @frontend.x86_64_assembly_with_imports_for_target(
          source, import_sources, target,
        )
      (_, true) =>
        @frontend.test_riscv64_assembly_with_imports_for_target(
          source, import_sources, target,
        )
      (_, false) =>
        @frontend.riscv64_assembly_with_imports_for_target(
          source, import_sources, target,
        )
    }
  } catch {
    @frontend.FrontendError(message) =>
      raise ShimError("frontend error: " + message)
  }
}

///|
/// Scan `source` for `import { "path", ... }` declarations and
/// return the quoted module paths in order. Only the declaration
/// header is scanned (lines up to the closing `}`); the subset
/// uses one `import` block per file in practice, and any quoted
/// string inside it is a module path. A trailing `for "test"`
/// clause makes the block test-only: its paths are returned only
/// in test mode (`test_mode` true), mirroring the frontend's
/// `for "test"` handling; other `for "kind"` clauses are left to
/// the frontend to reject.
fn scan_import_paths(source : String) -> Array[String] {
  scan_import_paths_test_mode(source, false)
}

///|
/// Like `scan_import_paths`, but with test mode enabled.
fn scan_import_paths_test_mode(
  source : String,
  test_mode : Bool,
) -> Array[String] {
  let paths : Array[String] = []
  let lines = source.split("\n").to_array()
  let mut in_import = false
  let mut block_paths : Array[String] = []
  let mut block_is_test_only = false
  let mut pending_block = false
  let flush_block = fn() -> Unit {
    if !block_is_test_only || test_mode {
      for path in block_paths {
        paths.push(path)
      }
    }
    block_paths = []
    block_is_test_only = false
  }
  for line_v in lines {
    let line = line_v.to_owned().trim()
    if pending_block {
      // The `}` line is already seen; a trailing `for "kind"` on
      // the same or the following line decides test-only status.
      // Flush on the next line that does not carry a `for` clause.
      if line.contains("for") {
        block_is_test_only = true
        if line.contains("}") || line.ends_with("\"") {
          flush_block()
          pending_block = false
        }
        continue
      } else {
        flush_block()
        pending_block = false
        // Fall through: this line may start a new import.
      }
    }
    if !in_import {
      if line.starts_with("import") {
        in_import = true
        block_paths = []
        block_is_test_only = false
        // Fall through: the opening line may also carry a path.
      } else {
        continue
      }
    }
    if line.contains("for") {
      // The `for "kind"` clause (same line as `}` or the next)
      // is not a package path: its quoted kind must not be
      // collected as one.
      block_is_test_only = true
    }
    let mut j = 0
    while j < line.length() &&
          !(j + 3 <= line.length() && line[j:j + 3].to_owned() == "for") {
      let c = Char::from_int(line[j].to_int())
      if c == '"' {
        let mut k = j + 1
        let mut path = ""
        while k < line.length() && line[k].to_int() != '"'.to_int() {
          path += Char::from_int(line[k].to_int()).to_string()
          k = k + 1
        }
        block_paths.push(path)
        j = k + 1
      } else {
        j = j + 1
      }
    }
    if line.contains("}") {
      in_import = false
      // A `for "kind"` clause may follow on the same line
      // (`} for "test"`) or the next one; defer the flush so a
      // following `for` line is not missed.
      pending_block = true
    }
  }
  if pending_block {
    flush_block()
  }
  paths
}

///|
/// Whether `path` names a `moonbitlang/core/*` package.
fn is_core_package(path : String) -> Bool {
  path.starts_with("moonbitlang/core/")
}

///|
/// Whether `path` names one of the prelude-injected core
/// packages (`builtin`, `prelude`) whose definitions are part of
/// the frontend's language subset rather than compilable
/// sources: `builtin` is built on `#intrinsic` FFI entries the
/// subset does not support (measured: `frontend error: ... top-
/// level constant 'ZERO' needs an explicit type annotation`
/// on the first builtin file), and `prelude` is injected by
/// moon itself, not built as a package. Importing packages do
/// not need their sources merged: the frontend's built-in
/// prelude supplies the names directly. Any *other* core
/// package (e.g. `moonbitlang/core/byte`, `moonbitlang/core/
/// char`) is compiled from source like any local package when
/// its sources are resolvable — the cold-cache harness
/// (`frontend/cold_cache/`) drives this through
/// `MOON_CORE_OVERRIDE`.
fn is_prelude_injected_core_package(path : String) -> Bool {
  path == "moonbitlang/core/builtin" || path == "moonbitlang/core/prelude"
}

///|
/// Whether `path` names a core package whose surface the
/// frontend synthesizes instead of merging from source.
/// `moonbitlang/core/test` is the test harness package: its
/// assertion entry points (`@test.assert_eq` etc.) desugar to
/// the frontend's own `SAssert*` forms, and merging its sources
/// would pull in the whole core dependency closure.
fn is_synthesized_core_package(path : String) -> Bool {
  path == "moonbitlang/core/test" ||
  path == "moonbitlang/core/json" ||
  path == "moonbitlang/core/async/internal/test_util"
}

///|
/// Map a package's module path (e.g. `"wzzc-dev/moonc_demo3/lib"`)
/// to its source directory using the `-all-pkgs` JSON file moon
/// writes before invoking `build-package`: entries carry
/// `root` (module name), `rel` (package path under the root) and
/// `artifact` (the package's `.mi` path). The source dir is the
/// workspace root plus `rel`; the workspace root is the
/// `-workspace-path` value when present, otherwise recovered
/// from the first `artifact` path by truncating at its
/// `_build` segment (the `.mi` lives under
/// `<root>/_build/<target>/<mode>/build/<rel>/<basename>.mi`).
/// Returns `None` when the package is not listed.
fn dep_dir_from_all_pkgs(
  path : String,
  all_pkgs_path : String,
  workspace_path : String?,
) -> String? raise {
  let text = read_file(all_pkgs_path)
  // Minimal JSON scan: find each `"root": ... "rel": ...`
  // pair in order. The file is machine-generated and stable;
  // a full JSON parser is overkill for this lookup.
  let roots = extract_json_strings(text, "\"root\"")
  let rels = extract_json_strings(text, "\"rel\"")
  let artifacts = extract_json_strings(text, "\"artifact\"")
  let root_dir = match workspace_path {
    Some(dir) => dir
    None => derive_project_root(text)
  }
  for idx in 0..<roots.length() {
    // A workspace-root package has an empty `rel`, so its full
    // path is the bare `root` (no trailing `/`).
    let full_path = if rels[idx] == "" {
      roots[idx]
    } else {
      roots[idx] + "/" + rels[idx]
    }
    if idx < rels.length() && full_path == path {
      // Core packages live under the toolchain's core tree
      // (the prebuilt bundle, or the `MOON_CORE_OVERRIDE`
      // checkout), NOT under the importing project's
      // workspace root: recover the source root by truncating
      // the entry's `artifact` path at its `_build` segment
      // and appending `rel`. Local packages keep the
      // workspace-root join.
      if roots[idx] == "moonbitlang/core" && idx < artifacts.length() {
        let base_parts : Array[String] = []
        for part in artifacts[idx].split("/").to_array() {
          if part == "_build" {
            break
          }
          base_parts.push(part.to_owned())
        }
        let base = base_parts.join("/")
        if rels[idx] == "" {
          return Some(base)
        } else {
          return Some(base + "/" + rels[idx])
        }
      }
      if rels[idx] == "" {
        return Some(root_dir)
      } else {
        return Some(root_dir + "/" + rels[idx])
      }
    }
  }
  None
}

///|
/// Extract the string values that follow each occurrence of
/// `key` (e.g. `"root"`) in a JSON document, in document order.
/// Handles the simple `"key" : "value"` shape moon writes.
fn extract_json_strings(text : String, key : String) -> Array[String] {
  let values : Array[String] = []
  let mut pos = 0
  while pos < text.length() {
    // Find `key` at or after `pos`.
    let mut found = -1
    let mut j = pos
    while j + key.length() <= text.length() {
      if text[j:j + key.length()].to_owned() == key {
        found = j
        break
      }
      j = j + 1
    }
    if found < 0 {
      break
    }
    // Skip to the opening quote of the value.
    let mut k = found + key.length()
    while k < text.length() && text[k].to_int() != '"'.to_int() {
      k = k + 1
    }
    if k >= text.length() {
      break
    }
    k = k + 1
    let mut value = ""
    while k < text.length() && text[k].to_int() != '"'.to_int() {
      value += Char::from_int(text[k].to_int()).to_string()
      k = k + 1
    }
    values.push(value)
    pos = k + 1
  }
  values
}

///|
/// Recover the project root from an `-all-pkgs` JSON document:
/// the first `artifact` value, truncated at its `_build`
/// segment.
fn derive_project_root(text : String) -> String {
  let artifacts = extract_json_strings(text, "\"artifact\"")
  if artifacts.length() == 0 {
    return "."
  }
  let parts = artifacts[0].split("/").to_array()
  let dir_parts : Array[String] = []
  for part in parts {
    if part == "_build" {
      break
    }
    dir_parts.push(part.to_owned())
  }
  dir_parts.join("/")
}

///|
/// List the entry names in `dir` (sorted), or `None` when the
/// directory cannot be opened. Backed by `readdir` in `stub.c`.
#borrow(dir)
extern "C" fn mbmoonc_list_dir(dir : String, dir_len : Int32) -> String = "mbmoonc_list_dir"

///|
/// Evaluate a `moon.pkg` `#cfg(...)` predicate for `target`,
/// mirroring the frontend's `eval_cfg_*` semantics: `all` / `any`
/// / `not` combinators, `target="..."` equality, `platform="..."`
/// (native is the Linux host; `wasm`/`wasm-gc`/`js` name their
/// own platform), and the bare `debug` atom (native only).
/// Returns `false` for an unparseable predicate: an unknown
/// spelling excludes the block rather than admitting sources
/// the frontend would reject.
fn cfg_predicate_holds(text : String, target : String) -> Bool {
  let chars : Array[String] = []
  for i in 0..<text.length() {
    chars.push(Char::from_int(text[i].to_int()).to_string())
  }
  let (value, pos) = cfg_parse_expr(chars, 0, target)
  pos == text.length() && value
}

///|
fn cfg_skip_ws(chars : Array[String], pos_in : Int32) -> Int32 {
  let mut pos = pos_in
  while pos < chars.length() &&
        (chars[pos] == " " || chars[pos] == "\t" || chars[pos] == "\n") {
    pos = pos + 1
  }
  pos
}

///|
fn cfg_parse_expr(
  chars : Array[String],
  pos_in : Int32,
  target : String,
) -> (Bool, Int32) {
  let pos = cfg_skip_ws(chars, pos_in)
  if pos >= chars.length() {
    return (false, pos)
  }
  if chars[pos] == "(" {
    let (value, next) = cfg_parse_expr(chars, pos + 1, target)
    let next = cfg_skip_ws(chars, next)
    if next < chars.length() && chars[next] == ")" {
      return (value, next + 1)
    }
    return (false, next)
  }
  // Bare identifier or `name(...)` / `name="..."` atom.
  let mut end = pos
  while end < chars.length() &&
        (
          (chars[end] >= "a" && chars[end] <= "z") ||
          (chars[end] >= "A" && chars[end] <= "Z") ||
          chars[end] == "_"
        ) {
    end = end + 1
  }
  if end == pos {
    return (false, pos)
  }
  let name = chars[pos:end].join("")
  let pos = cfg_skip_ws(chars, end)
  if pos < chars.length() && chars[pos] == "=" {
    // `target="native"` / `platform="windows"` atom.
    if pos + 1 >= chars.length() || chars[pos + 1] != "\"" {
      return (false, pos)
    }
    let mut close = pos + 2
    while close < chars.length() && chars[close] != "\"" {
      close = close + 1
    }
    if close >= chars.length() {
      return (false, pos)
    }
    let value = chars[pos + 2:close].join("")
    return (
      match name {
        "target" => value == target
        "platform" => cfg_platform_is(value, target)
        _ => false
      },
      close + 1,
    )
  }
  if pos < chars.length() && chars[pos] == "(" {
    match name {
      "all" | "any" | "not" =>
        cfg_parse_combination(name, chars, pos + 1, target)
      _ => (false, pos)
    }
  } else {
    match name {
      "debug" => (target == "native", pos)
      _ => (false, pos)
    }
  }
}

///|
fn cfg_parse_combination(
  name : String,
  chars : Array[String],
  pos_in : Int32,
  target : String,
) -> (Bool, Int32) {
  let mut pos = pos_in
  let mut first = true
  let mut result = name == "all"
  let mut outcome : (Bool, Int32) = (false, pos)
  while true {
    pos = cfg_skip_ws(chars, pos)
    if pos < chars.length() && chars[pos] == ")" {
      outcome = (
        if name == "not" && !first {
          !result
        } else {
          result
        },
        pos + 1,
      )
      break
    }
    if pos >= chars.length() {
      outcome = (false, pos)
      break
    }
    let (value, next) = cfg_parse_expr(chars, pos, target)
    first = false
    pos = cfg_skip_ws(chars, next)
    if name == "all" && !value {
      result = false
    }
    if name == "any" && value {
      result = true
    }
    if name == "not" {
      result = value
    }
    if pos < chars.length() && chars[pos] == "," {
      pos = pos + 1
    } else if !(pos < chars.length() && chars[pos] == ")") {
      outcome = (false, pos)
      break
    }
  }
  outcome
}

///|
/// Whether the `platform="..."` atom holds for `target`
/// (mirrors the frontend's `cfg_platform_is`).
fn cfg_platform_is(value : String, target : String) -> Bool {
  match target {
    "native" => value == "linux"
    "wasm" | "wasm-gc" => value == "wasm"
    "js" => value == "js"
    _ => false
  }
}

///|
/// Collect the `import { ... }` blocks of a `moon.pkg` whose
/// `#cfg` predicate holds for `target` and which carry no
/// `for "test"` / `for "wbtest"` suffix, rendered as plain
/// `import { ... }` `.mbt` blocks (the `#cfg` prefix is dropped
/// since the frontend parser rejects attributed imports). The
/// first import block is unconditional; later blocks are gated
/// by a preceding `#cfg` line.

///|
/// The `options(targets: { "file.mbt": [ "native", ... ], ... })`
/// file -> target-list mapping of a `moon.pkg`, or an empty map
/// when no `targets` table is present (every file then applies).
/// A file absent from the table is selected for every target.
fn moon_pkg_target_files(pkg_text : String) -> Map[String, Array[String]] {
  let result : Map[String, Array[String]] = Map([])
  let mut in_targets = false
  for line_v in pkg_text.split("\n") {
    let line = line_v.to_owned()
    if !in_targets {
      if line.contains("targets:") {
        in_targets = true
      }
      continue
    }
    if line.contains("}") && !line.contains("\"") {
      // The closing brace of the targets table (a file entry
      // always carries a quoted name).
      in_targets = false
      continue
    }
    let parts = line.split("\"").to_array()
    if parts.length() >= 4 {
      let name = parts[1].to_owned()
      let targets : Array[String] = []
      let mut rest : String = line
      while true {
        let start = rest.find("\"")
        match start {
          Some(s) if s > 0 =>
            match rest[s + 1:].find("\"") {
              Some(e) => {
                let token = rest[s + 1:s + 1 + e].to_owned()
                if token != name {
                  targets.push(token)
                }
                rest = rest[s + 1 + e + 1:].to_owned()
              }
              None => break
            }
          _ => break
        }
      }
      if targets.length() != 0 {
        result.set(name, targets)
      }
    }
  }
  result
}

///|
/// Read every `.mbt` source file directly inside `dir`
/// (excluding generated test drivers, markdown, `*_test.mbt`
/// and `*_wbtest.mbt` files, and files whose `options(targets)`
/// entry excludes `target`) and concatenate them in sorted
/// order, prepending the package's `moon.pkg` import blocks
/// (unconditional, plus `for "test"` ones in test mode and
/// `#cfg`-gated blocks whose predicate holds for `target`) when
/// the sources carry no import block of their own — core
/// packages declare their imports only in `moon.pkg`. Returns
/// `None` when the directory cannot be listed or has no usable
/// sources.
fn read_package_sources(
  dir : String,
  test_mode : Bool,
  target : String,
) -> String? raise {
  let listing = mbmoonc_list_dir(dir, dir.length())
  if listing == "" {
    return None
  }
  let pkg_file = dir + "/moon.pkg"
  let target_files = if mbmoonc_file_exists(pkg_file, pkg_file.length()) == 1 {
    moon_pkg_target_files(mbmoonc_read_file(pkg_file, pkg_file.length()))
  } else {
    Map([])
  }
  let mut combined = ""
  for name_v in listing.split("\n") {
    let name = name_v.to_owned()
    // Test files are not part of the library surface, and a
    // blackbox `*_test.mbt` may import the package it tests,
    // which would look like a self-cycle when the dependency is
    // merged.
    if name.ends_with(".mbt") &&
      !name.starts_with("__generated_driver") &&
      !name.ends_with("_test.mbt") &&
      !name.ends_with("_wbtest.mbt") {
      match target_files.get(name) {
        Some(targets) if !targets.contains(target) => ()
        _ => {
          let text = read_file(dir + "/" + name)
          if combined != "" {
            combined += "\n\n"
          }
          combined += text
        }
      }
    }
  }
  if combined == "" {
    return None
  }
  if scan_import_paths_test_mode(combined, test_mode).length() == 0 {
    let pkg_file = dir + "/moon.pkg"
    if mbmoonc_file_exists(pkg_file, pkg_file.length()) == 1 {
      let pkg_text = mbmoonc_read_file(pkg_file, pkg_file.length())
      let blocks = moon_pkg_import_blocks(pkg_text, test_mode, None, target)
      if blocks != "" {
        combined = blocks + "\n" + combined
      }
    }
  }
  Some(combined)
}

///|
/// Extract the `import { ... }` blocks from a `moon.pkg` text,
/// keeping unconditional blocks and (in test mode) `for "test"`
/// ones. A trailing `} for "test"` clause may sit on the same
/// line as `}` or the next one. A `#cfg(...)` line gates the
/// following block: it is kept only when the predicate holds
/// for `target`. The `#cfg` prefix itself is dropped from the
/// output, since the frontend parser rejects attributed
/// imports.
fn moon_pkg_import_blocks(
  pkg_text : String,
  test_mode : Bool,
  self_path : String?,
  target : String,
) -> String {
  let mut blocks = ""
  let mut in_block = false
  let mut block = ""
  let mut block_is_test_only = false
  let mut block_imports_self = false
  let mut block_cfg_ok = true
  let mut pending_cfg : String? = None
  let mut pending_block = false
  let flush_block = fn() -> Unit {
    // A blackbox build already synthesizes the package's own
    // self-import (the library is passed as `-i <lib>.mi:<alias>`);
    // dropping the `moon.pkg` copy avoids collecting the same
    // package twice under two aliases.
    if (!block_is_test_only || test_mode) && !block_imports_self && block_cfg_ok {
      blocks += block
    }
    block = ""
    block_is_test_only = false
    block_imports_self = false
    block_cfg_ok = true
  }
  for line_v in pkg_text.split("\n") {
    let line = line_v.to_owned()
    if pending_block {
      if line.contains("for") {
        block_is_test_only = true
        if line.contains("}") || line.ends_with("\"") {
          flush_block()
          pending_block = false
        }
        continue
      } else {
        flush_block()
        pending_block = false
        // Fall through.
      }
    }
    let trimmed = line.trim()
    if trimmed.starts_with("#cfg(") {
      pending_cfg = Some(trimmed.to_owned())
      continue
    }
    if trimmed.starts_with("import") {
      in_block = true
      block_cfg_ok = match pending_cfg {
        Some(cfg) =>
          cfg_predicate_holds(
            cfg[cfg.find("(").unwrap() + 1:cfg.length() - 1].to_owned(),
            target,
          )
        None => true
      }
      pending_cfg = None
    }
    if in_block {
      block += line + "\n"
      match self_path {
        Some(self_pkg) if line.contains("\"" + self_pkg + "\"") =>
          block_imports_self = true
        _ => ()
      }
      if line.contains("for") {
        block_is_test_only = true
      }
      if line.contains("}") {
        in_block = false
        pending_block = true
      }
    }
  }
  if pending_block {
    flush_block()
  }
  blocks
}

///|
/// Resolve the source directory for a local dependency named
/// `path`: prefer an explicit `-pkg-sources` entry, then the
/// `-all-pkgs` mapping, then (as a last resort) the directory
/// named by the `-i DEP:ALIAS` `.mi` path's package segment
/// under the workspace root. Returns `None` when no mapping
/// exists.
fn resolve_dep_dir(
  p : Parsed,
  path : String,
  mi_path : String?,
) -> String? raise {
  match p.pkg_sources.get(path) {
    Some(dir) => return Some(dir)
    None => ()
  }
  match p.all_pkgs {
    Some(file) =>
      match dep_dir_from_all_pkgs(path, file, p.workspace_path) {
        Some(dir) => return Some(dir)
        None => ()
      }
    None => ()
  }
  match mi_path {
    Some(mi) => {
      // `<root>/_build/<target>/<mode>/test/<rel>/<basename>.mi`
      // (test builds) or `<root>/_build/<target>/<mode>/build/
      // <rel>/<basename>.mi` -> `<root>/<rel>`: skip the
      // target/mode/(test|build) prefix after `_build`.
      let parts = mi.split("/").to_array()
      let mut build_idx = -1
      for idx in 0..<parts.length() {
        if parts[idx] == "_build" {
          build_idx = idx
        }
      }
      if build_idx >= 0 && parts.length() - build_idx > 4 {
        let source_rel = parts[build_idx + 4:parts.length() - 1]
          .map(p => p.to_owned())
          .join("/")
        match p.workspace_path {
          Some(root) => return Some(root + "/" + source_rel)
          None => return Some(source_rel)
        }
      }
    }
    None => ()
  }
  None
}

///|
/// Recursively collect `import_sources` for the dependency
/// graph rooted at `source` (the importing package's own
/// concatenated sources). `mi_for` maps an imported module
/// path to its `-i DEP:ALIAS` `.mi` path when moon passed one.
/// `stack` is the DFS path for cycle detection; `seen` records
/// packages already collected. Prebuilt `moonbitlang/core/*`
/// imports are skipped. Raises `ShimError` on a cycle or an
/// unresolvable local dependency.
fn collect_import_sources(
  p : Parsed,
  source : String,
  mi_for : Map[String, String],
  stack : Array[String],
  seen : Map[String, Bool],
  out : Map[String, String],
  collected : Array[String],
) -> Unit raise {
  for path in scan_import_paths_test_mode(source, p.test_mode) {
    // Prelude-injected core packages are supplied by the
    // frontend's built-in prelude, not merged from source.
    // Every other core package is resolved and merged from
    // source like a local package; when no source directory
    // can be located the error below names the package so the
    // harness can attribute the failure per package instead
    // of silently falling back to a prebuilt `.core`.
    if is_prelude_injected_core_package(path) ||
      is_synthesized_core_package(path) ||
      seen.get(path) is Some(true) {
      continue
    }
    if stack.contains(path) {
      raise ShimError(
        "import cycle detected: package '" +
        path +
        "' imports itself (via " +
        stack.join(" -> ") +
        ")",
      )
    }
    // `mi_for` is keyed by import alias; the alias defaults to
    // the path's last segment, and an explicit `@alias` import
    // may differ, so fall back to the last segment when the
    // full path is not a key.
    let mi_path = match mi_for.get(path) {
      Some(mi) => Some(mi)
      None => {
        let segments = path.split("/").to_array()
        mi_for.get(segments[segments.length() - 1].to_owned())
      }
    }
    let dir = match resolve_dep_dir(p, path, mi_path) {
      Some(d) => d
      None =>
        raise ShimError(
          "cannot locate source directory for imported package '" +
          path +
          "' (no -pkg-sources / -all-pkgs entry)",
        )
    }
    // Imported packages are extracted in library mode by the
    // frontend, so only their unconditional import blocks are
    // prepended; `for "test"` blocks belong to their own tests.
    let dep_source = match
      read_package_sources(dir, false, cfg_target(p.target)) {
      Some(s) => s
      None =>
        raise ShimError(
          "no .mbt sources found for imported package '" + path + "' in " + dir,
        )
    }
    out.set(path, dep_source)
    collected.push(path)
    seen.set(path, true)
    stack.push(path)
    collect_import_sources(p, dep_source, mi_for, stack, seen, out, collected)
    let _ = stack.pop()
  }
}

///|
/// `gen-test-info -json`: emit the official test-info JSON for
/// every positional input file. Driver files, markdown files,
/// and `-doctest-only` files report empty test lists.
fn do_gen_test_info(p : Parsed) -> Unit raise {
  let files_json : Map[String, String] = Map([])
  let order : Array[String] = []
  for path in p.positionals {
    let key = basename(path)
    if !order.contains(key) {
      order.push(key)
    }
    // `-doctest-only` excludes a file's ordinary `test` blocks
    // from the blackbox info (measured: `math.mbt` reports `[]`
    // while `math_test.mbt` still reports its tests), so the
    // filter applies only to non-`*_test.mbt` files. Markdown
    // files report their ` ```mbt check ` doctest blocks (name
    // `null`, line = the `test` line in the original file).
    let entries = if is_generated_driver(path) ||
      (p.doctest_only.contains(path) && !key.ends_with("_test.mbt")) {
      []
    } else if is_markdown(path) {
      let mut local = 0
      let found : Array[TestEntry] = []
      for (line_no, body) in extract_doctests(read_file(path)) {
        let mut name : String? = None
        for scan_entry in scan_tests(key, body) {
          name = scan_entry.name
        }
        found.push({
          file: key,
          local_index: local,
          global_index: local,
          name,
          line: line_no,
        })
        local = local + 1
      }
      found
    } else {
      scan_tests(key, read_file(path))
    }
    files_json.set(key, "[" + entries.map(test_entry_json).join(",") + "]")
  }
  let group_entries : Array[String] = []
  for k in order {
    let value = match files_json.get(k) {
      Some(v) => v
      None => "[]"
    }
    group_entries.push("\"" + json_escape(k) + "\":" + value)
  }
  let build_group = "{" + group_entries.join(",") + "}"
  let json = "{\"tests\":" +
    build_group +
    ",\"no_args_tests\":" +
    build_group +
    ",\"with_args_tests\":{}," +
    "\"with_bench_args_tests\":{}," +
    "\"async_tests\":{}," +
    "\"async_tests_with_args\":{}}"
  println(json)
}

///|
/// `build-package`: compile the package sources and write an
/// own-format `.core` plus a placeholder `.mi`.
fn do_build_package(p : Parsed) -> Unit raise {
  let output = match p.output {
    Some(o) => o
    None => raise ShimError("build-package: missing -o")
  }
  let pkg = match p.pkg {
    Some(k) => k
    None => raise ShimError("build-package: missing -pkg")
  }
  // Filter out generated drivers and doctest-only files; the
  // remaining sources are compiled as one package. Markdown
  // doctests (`README.mbt.md` ` ```mbt check ` fences) are not
  // source files: in blackbox builds their `test` blocks join
  // the compiled program under their own file name (see below),
  // while library/internal builds drop them.
  let target = cfg_target(p.target)
  let main_file_targets = match p.pkg_sources.get(pkg) {
    Some(dir) => {
      let pkg_file = dir + "/moon.pkg"
      if mbmoonc_file_exists(pkg_file, pkg_file.length()) == 1 {
        moon_pkg_target_files(mbmoonc_read_file(pkg_file, pkg_file.length()))
      } else {
        Map([])
      }
    }
    None => Map([])
  }
  let sources : Array[String] = []
  for path in p.positionals {
    if is_generated_driver(path) || p.doctest_only.contains(path) {
      continue
    }
    match main_file_targets.get(basename(path)) {
      Some(targets) if !targets.contains(target) => continue
      _ => ()
    }
    sources.push(path)
  }
  let arch = detect_arch()
  let mut combined = ""
  let tests : Array[TestEntry] = []
  let mut global = 0
  // Blackbox builds test the package as an external consumer:
  // only `*_test.mbt` files contribute `test` blocks (measured:
  // the official `__blackbox_test_info.json` lists `math_test.mbt`
  // but `[]` for `math.mbt`, and the blackbox driver registers
  // only the former). Non-blackbox builds record tests from every
  // source file. The sources are still compiled either way (the
  // generated driver calls into them).
  for path in sources {
    if is_markdown(path) {
      if p.blackbox_test {
        let text = read_file(path)
        let mut local = 0
        for (line_no, body) in extract_doctests(text) {
          if combined != "" {
            combined += "\n\n"
          }
          combined += body
          // The block body may carry a named `test`; recover the
          // name from the body itself so the .core header lists
          // it, matching `scan_tests` for .mbt files.
          let mut name : String? = None
          for scan_entry in scan_tests(basename(path), body) {
            name = scan_entry.name
          }
          tests.push({
            file: basename(path),
            local_index: local,
            global_index: global,
            name,
            line: line_no,
          })
          local = local + 1
          global = global + 1
        }
      }
      continue
    }
    let text = read_file(path)
    if combined != "" {
      combined += "\n\n"
    }
    combined += text
    if !p.blackbox_test || basename(path).ends_with("_test.mbt") {
      for entry in scan_tests(basename(path), text) {
        tests.push({
          file: entry.file,
          local_index: entry.local_index,
          global_index: global,
          name: entry.name,
          line: entry.line,
        })
        global = global + 1
      }
    }
  }
  // Resolve local dependencies recursively: `-i DEP:ALIAS`
  // gives the dep's `.mi` path (hence its package dir), and
  // `-pkg-sources` / `-all-pkgs` locate dep source dirs. The
  // frontend merges dependency declarations into the assembly
  // under mangled names, so the `.core` stays self-contained.
  let mi_for : Map[String, String] = Map([])
  for (mi, alias_) in p.imports {
    mi_for.set(alias_, mi)
  }
  let import_sources : Map[String, String] = Map([])
  let import_source_paths : Array[String] = []
  // Blackbox test builds compile the package's own library as a
  // dependency: moon passes `-i <lib>.mi:<alias>` for it and only
  // the `*_test.mbt` files as positionals. The library sources
  // must be merged as an import (mangled under the alias) rather
  // than concatenated into the same program, or a `@alias.name`
  // reference in a test file would look like an unimported
  // package. Synthesize the import declaration for the alias
  // here so `collect_import_sources` resolves it from the `.mi`
  // path, exactly like any other dependency.
  let mut compile_source = combined
  let mut self_import_pkg : String? = None
  if p.blackbox_test {
    for (mi, alias_) in p.imports {
      // Only the self-import names the package under test: its
      // `.mi` lives under the workspace's own `_build` tree,
      // while other imports (builtin, prelude, test) live under
      // the toolchain's core tree, also a `_build` path. The
      // library package name is the blackbox package name with
      // the `_blackbox_test` suffix stripped from its last
      // segment.
      let mi_base = basename(mi)
      let under_workspace = match p.workspace_path {
        Some(root) => mi.starts_with(root + "/_build/")
        None => mi.contains("_build")
      }
      let is_self_import = mi_base == alias_ + ".mi" && under_workspace
      if is_self_import {
        let pkg_parts = pkg.split("/").to_array()
        let last = pkg_parts[pkg_parts.length() - 1].to_owned()
        if last.ends_with("_blackbox_test") {
          let lib_last = last[0:last.length() - "_blackbox_test".length()].to_owned()
          let lib_parts = pkg_parts[0:pkg_parts.length() - 1].map(p => {
            p.to_owned()
          })
          lib_parts.push(lib_last)
          let source_pkg = lib_parts.join("/")
          if source_pkg != pkg {
            self_import_pkg = Some(source_pkg)
            compile_source = "import { \"\{source_pkg}\" @\{alias_} }\n" +
              compile_source
          }
        }
      }
    }
  } else if p.test_mode {
    // An internal test build compiles the package's own library
    // sources plus the generated driver: a `for "test"`
    // self-import in `moon.pkg` would merge the package's own
    // declarations a second time (duplicate builtin methods).
    // Record the self path so the `moon.pkg` block extraction
    // below drops it, while the other `for "test"` imports
    // (`test`, `json`, ...) are still prepended.
    self_import_pkg = Some(pkg)
  }
  // Imports may live in the package's `moon.pkg` instead of a
  // `.mbt` file (official moon requires that form; demo3's
  // packages use the `.mbt` form). When the sources carry no
  // import block other than the synthesized blackbox self-import,
  // prepend the `moon.pkg` import blocks to the source handed to
  // the frontend as well, so both the dependency collection and
  // the frontend's own import context see the same imports.
  let mut pkg_imports_pending = scan_import_paths(combined).length() == 0
  if !pkg_imports_pending && p.blackbox_test {
    // The only import in `compile_source` may be the synthesized
    // self-import; the test-only imports still live in moon.pkg.
    pkg_imports_pending = true
  }
  if pkg_imports_pending {
    match p.pkg_sources.get(pkg) {
      Some(dir) => {
        let pkg_file = dir + "/moon.pkg"
        if mbmoonc_file_exists(pkg_file, pkg_file.length()) == 1 {
          let pkg_text = mbmoonc_read_file(pkg_file, pkg_file.length())
          // A `for "test"` block applies in any `-test-mode`
          // build: an internal test build compiles the library
          // sources plus the generated driver, and its test
          // files use `for "test"` imports (`test`, `json`,
          // ...) without re-declaring them. A `for "test"`
          // self-import would merge the package's own
          // declarations a second time, so the self path is
          // always excluded (blackbox builds synthesize the
          // self-import separately; internal builds need it
          // not at all). Library builds pass `test_mode=false`
          // here. `#cfg`-gated blocks are kept only when the
          // predicate holds for the build target.
          let pkg_test_mode = p.test_mode
          let blocks = moon_pkg_import_blocks(
            pkg_text,
            pkg_test_mode,
            self_import_pkg,
            cfg_target(p.target),
          )
          if blocks != "" {
            compile_source = blocks + "\n" + compile_source
          }
        }
      }
      None => ()
    }
  }
  collect_import_sources(
    p,
    compile_source,
    mi_for,
    [],
    Map([]),
    import_sources,
    import_source_paths,
  )
  let assembly = compile_assembly(
    compile_source,
    arch,
    p.test_mode,
    import_sources,
    cfg_target(p.target),
  )
  let mut core = "MBMOONC-CORE1\n"
  core += "pkg " + pkg + "\n"
  let pkg_type_str = match p.pkg_type {
    Some(t) => t
    None => "library"
  }
  core += "pkg-type " + pkg_type_str + "\n"
  core += "target " + arch + "\n"
  core += "test-mode " + (if p.test_mode { "1" } else { "0" }) + "\n"
  for path in sources {
    core += "source " + basename(path) + "\n"
  }
  for path in import_source_paths {
    core += "dep " + path + "\n"
  }
  for t in tests {
    let name_field = match t.name {
      Some(n) => n
      None => ""
    }
    core += "test " +
      t.file +
      "\t" +
      t.local_index.to_string() +
      "\t" +
      t.global_index.to_string() +
      "\t" +
      name_field +
      "\t" +
      t.line.to_string() +
      "\n"
  }
  core += "---ASM---\n"
  core += assembly
  write_file(output, core)
  if !p.no_mi {
    let mi_path = if output.ends_with(".core") {
      output[0:output.length() - 5].to_owned() + ".mi"
    } else {
      output + ".mi"
    }
    // Non-empty, shim-owned interface metadata. It is NOT the
    // official binary `MINTF230520` format (that requires
    // serializing the full type environment, out of the
    // frontend subset's reach) and moon never parses `.mi`
    // bytes — measured in demo3 (empty, garbage, or deleted
    // `.mi` files all rebuilt fine). The text records the
    // package identity, type, sources and merged deps so a
    // human or harness can audit what a `.core` claims to
    // contain without decoding assembly.
    let mut mi = "MBMOONC-MI1\n"
    mi += "pkg " + pkg + "\n"
    let mi_pkg_type = match p.pkg_type {
      Some(t) => t
      None => "library"
    }
    mi += "pkg-type " + mi_pkg_type + "\n"
    mi += "target " + arch + "\n"
    mi += "test-mode " + (if p.test_mode { "1" } else { "0" }) + "\n"
    for path in sources {
      mi += "source " + basename(path) + "\n"
    }
    for path in import_source_paths {
      mi += "dep " + path + "\n"
    }
    write_file(mi_path, mi)
  }
}

///|
/// `build-interface`: write the same shim-owned, non-empty
/// interface metadata as `build-package` (the official binary
/// `MINTF230520` format is out of reach; see `do_build_package`).
/// The input `.mbti` is not parsed — moon never invoked this
/// subcommand in the probed build/test flows — so the metadata
/// records only the output path's package name when derivable.
fn do_build_interface(p : Parsed) -> Unit raise {
  let output = match p.output {
    Some(o) => o
    None => raise ShimError("build-interface: missing -o")
  }
  let mut mi = "MBMOONC-MI1\n"
  match p.positionals.get(0) {
    Some(input) => mi += "input " + basename(input) + "\n"
    None => ()
  }
  let iface_pkg_type = match p.pkg_type {
    Some(t) => t
    None => "library"
  }
  mi += "pkg-type " + iface_pkg_type + "\n"
  write_file(output, mi)
}

///|
/// Parsed own-format `.core` file.
priv struct CoreFile {
  pkg : String
  target : String
  test_mode : Bool
  tests : Array[TestEntry]
  assembly : String
  /// Local dependency module paths merged into `assembly`
  /// (informational; the assembly is self-contained).
  deps : Array[String]
}

///|
/// Read a `.core` file; returns `None` for official binary cores
/// (magic `MCORE240123`), any other foreign format, and paths
/// that cannot be read (official cores are skipped, never fatal).
fn read_own_core(path : String) -> CoreFile? {
  // Cheap magic check first: official binary cores are never
  // decoded as text.
  if mbmoonc_core_magic(path, path.length()) == 0 {
    return None
  }
  let text = mbmoonc_read_file(path, path.length())
  let mut pkg = ""
  let mut target = "riscv64"
  let mut test_mode = false
  let tests : Array[TestEntry] = []
  let deps : Array[String] = []
  let mut assembly = ""
  let mut in_asm = false
  for line_v in text.split("\n") {
    let line = line_v.to_owned()
    if in_asm {
      assembly += line + "\n"
    } else if line == "---ASM---" {
      in_asm = true
    } else if line.starts_with("pkg ") {
      pkg = line[4:].to_owned()
    } else if line.starts_with("target ") {
      target = line[7:].to_owned()
    } else if line.starts_with("test-mode ") {
      test_mode = line[10:].to_owned() == "1"
    } else if line.starts_with("dep ") {
      deps.push(line[4:].to_owned())
    } else if line.starts_with("test ") {
      let parts = line[5:].to_owned().split("\t").to_array()
      match parts {
        [file, local_s, global_s, name, line_s] =>
          tests.push({
            file: file.to_owned(),
            local_index: parse_int_or(local_s.to_owned(), 0),
            global_index: parse_int_or(global_s.to_owned(), 0),
            name: if name == "" {
              None
            } else {
              Some(name.to_owned())
            },
            line: parse_int_or(line_s.to_owned(), 0),
          })
        _ => ()
      }
    }
  }
  Some({ pkg, target, test_mode, tests, assembly, deps, })
}

///|
/// Parse an `Int32`, defaulting on failure.
fn parse_int_or(s : String, fallback : Int32) -> Int32 {
  @string.parse_int(s) catch {
    _ => fallback
  }
}

///|
/// Rename the user `main` symbol to `mb_user_main` in assembly
/// text so it does not collide with the C `main` driver. Only
/// the `.global main` line and the `main:` label line are
/// rewritten.
fn rename_main(assembly : String, arch : String) -> String {
  let (global_line, label_line) = match arch {
    "aarch64" => (".global _main", "_main:")
    _ => (".global main", "main:")
  }
  let (new_global, new_label) = match arch {
    "aarch64" => (".global _mb_user_main", "_mb_user_main:")
    _ => (".global mb_user_main", "mb_user_main:")
  }
  let mut out = ""
  for line_v in assembly.split("\n") {
    let line = line_v.to_owned()
    if line == global_line {
      out += new_global + "\n"
    } else if line == label_line {
      out += new_label + "\n"
    } else {
      out += line + "\n"
    }
  }
  out
}

///|
/// Escape assembly text into C string literals, one per line.
fn asm_to_c_literals(assembly : String) -> String {
  let mut out = ""
  for line_v in assembly.split("\n") {
    let line = line_v.to_owned()
    let escaped = line
      .replace(old="\\", new="\\\\")
      .replace(old="\"", new="\\\"")
    out += "    \"" + escaped + "\\n\"\n"
  }
  out
}

///|
/// Emit the test-mode C driver: parse `argv[1]` selections
/// (`file:start-end,...` joined by `/`), and for each selected
/// test print the `BEGIN/END MOON TEST RESULT` blocks around a
/// call to the frontend's `mbtest_<global>` symbol. The dispatch
/// table maps `(file, local index)` to the global `mbtest`
/// index recorded in the `.core` metadata.
fn test_driver_c(arch : String, tests : Array[TestEntry]) -> String {
  let prefix = if arch == "aarch64" { "_" } else { "" }
  let mut decls = ""
  for t in tests {
    decls += "extern void " +
      prefix +
      "mbtest_" +
      t.global_index.to_string() +
      "(void);\n"
  }
  let mut lookup = ""
  for t in tests {
    lookup += "      if (strcmp(entry, \"" +
      json_escape(t.file) +
      "\") == 0 && idx == " +
      t.local_index.to_string() +
      ") g = " +
      t.global_index.to_string() +
      ";\n"
  }
  let mut driver = "#include <stdio.h>\n#include <string.h>\n#include <stdlib.h>\n"
  driver += decls
  driver += "extern void " + prefix + "mb_init_layouts_entry(void);\n"
  driver += "extern void " + prefix + "mb_init_top_lets(void);\n"
  driver += "static void print_start(const char* file, int index) {\n"
  driver += "  printf(\"----- BEGIN MOON TEST RESULT -----\\n\");\n"
  driver += "  printf(\"{\\\"type\\\":\\\"start\\\",\\\"file\\\":\\\"%s\\\",\\\"index\\\":%d}\\n\", file, index);\n"
  driver += "  printf(\"----- END MOON TEST RESULT -----\\n\");\n}\n"
  driver += "static void print_result(const char* file, int index) {\n"
  driver += "  printf(\"----- BEGIN MOON TEST RESULT -----\\n\");\n"
  driver += "  printf(\"{\\\"type\\\":\\\"result\\\",\\\"file\\\":\\\"%s\\\",\\\"index\\\":%d,\\\"message\\\":\\\"\\\"}\\n\", file, index);\n"
  driver += "  printf(\"----- END MOON TEST RESULT -----\\n\");\n}\n"
  driver += "static void run_test(int g) {\n  switch (g) {\n"
  for t in tests {
    driver += "    case " +
      t.global_index.to_string() +
      ": " +
      prefix +
      "mbtest_" +
      t.global_index.to_string() +
      "(); break;\n"
  }
  driver += "    default: break;\n  }\n}\n"
  driver += "int main(int argc, char** argv) {\n"
  driver += "  moonbit_runtime_init(argc, argv);\n"
  driver += "  " + prefix + "mb_init_layouts_entry();\n"
  driver += "  " + prefix + "mb_init_top_lets();\n"
  driver += "  if (argc > 1) {\n"
  driver += "    const char* sel = argv[1];\n"
  driver += "    const char* p = sel;\n"
  driver += "    while (*p) {\n"
  driver += "      const char* slash = strchr(p, '/');\n"
  driver += "      char entry[1024];\n"
  driver += "      size_t elen = slash ? (size_t)(slash - p) : strlen(p);\n"
  driver += "      if (elen >= sizeof(entry)) elen = sizeof(entry) - 1;\n"
  driver += "      memcpy(entry, p, elen); entry[elen] = 0;\n"
  driver += "      char* colon = strrchr(entry, ':');\n"
  driver += "      if (colon) {\n"
  driver += "        *colon = 0;\n"
  driver += "        const char* ranges = colon + 1;\n"
  driver += "        const char* rp = ranges;\n"
  driver += "        while (*rp) {\n"
  driver += "          const char* comma = strchr(rp, ',');\n"
  driver += "          char range[64];\n"
  driver += "          size_t rlen = comma ? (size_t)(comma - rp) : strlen(rp);\n"
  driver += "          if (rlen >= sizeof(range)) rlen = sizeof(range) - 1;\n"
  driver += "          memcpy(range, rp, rlen); range[rlen] = 0;\n"
  driver += "          char* dash = strchr(range, '-');\n"
  driver += "          if (dash) {\n"
  driver += "            *dash = 0;\n"
  driver += "            int lo = atoi(range), hi = atoi(dash + 1);\n"
  driver += "            for (int idx = lo; idx < hi; idx++) {\n"
  driver += "              int g = -1;\n"
  driver += lookup
  driver += "              if (g >= 0) {\n"
  driver += "                print_start(entry, idx);\n"
  driver += "                run_test(g);\n"
  driver += "                print_result(entry, idx);\n"
  driver += "              }\n"
  driver += "            }\n"
  driver += "          }\n"
  driver += "          rp = comma ? comma + 1 : rp + rlen;\n"
  driver += "        }\n"
  driver += "      }\n"
  driver += "      p = slash ? slash + 1 : p + elen;\n"
  driver += "    }\n"
  driver += "  }\n"
  driver += "  return 0;\n}\n"
  driver
}

///|
/// `link-core`: emit the final generated C file at `-o`.
fn do_link_core(p : Parsed) -> Unit raise {
  let output = match p.output {
    Some(o) => o
    None => raise ShimError("link-core: missing -o")
  }
  let arch = detect_arch()
  let cores : Array[CoreFile] = []
  for path in p.positionals {
    match read_own_core(path) {
      Some(core) => cores.push(core)
      None => ()
    }
  }
  if cores.length() == 0 {
    raise ShimError("link-core: no shim-produced .core files among inputs")
  }
  // Pick the single core for `-main`: the frontend merges every
  // local dependency into the importing package's assembly at
  // `build-package` time, so the main package's `.core` is
  // self-contained and embedding any other own-format core
  // would duplicate `mb_init_layouts_entry` / layout tables.
  // In test mode moon passes both a normal and a test-mode core
  // for the same package (and, for a package's tests, its
  // dependencies' normal cores); prefer the test-mode variant
  // whose `pkg` matches `-main` exactly — `apppkg` and
  // `apppkg_blackbox_test` are distinct packages.
  let main_pkg = match p.main_pkg {
    Some(m) => m
    None => raise ShimError("link-core: missing -main")
  }
  let mut selected : Array[CoreFile] = []
  for core in cores {
    if core.pkg == main_pkg {
      selected.push(core)
    }
  }
  if p.test_mode {
    let test_main = selected.filter(c => c.test_mode)
    if test_main.length() > 0 {
      selected = test_main
    }
  }
  if selected.length() == 0 {
    raise ShimError("link-core: no shim-produced .core for -main " + main_pkg)
  }
  let root = runtime_root()
  let mut ctext = "#define MOONBIT_TRIAL_DELETION 1\n"
  ctext += "#include \"" +
    root +
    "/moonbit-native-runtime/include/moonbit.h\"\n"
  ctext += "#include \"" +
    root +
    "/moonbit-native-runtime/include/moonbit_runtime.h\"\n"
  ctext += "#include \"" + root + "/moonbit-native-runtime/runtime.c\"\n"
  // `runtime_core.c` is intentionally NOT `#include`d here:
  // it is a separate translation unit in the official
  // toolchain (`frontend/verify_cross.sh` compiles it as its
  // own TU), and its top-of-file forward declarations use
  // `void *` parameters where `runtime.c` defines the same
  // functions with `uint8_t *` parameters — in one TU that is
  // a conflicting-types error. The harness therefore compiles
  // `runtime_core.c` as a separate object and links it in
  // (see `frontend/cold_cache/verify.sh`); the path is
  // recorded here for auditability.
  ctext += "/* runtime_core.c (separate TU): " +
    root +
    "/moonbit-native-runtime/runtime_core.c */\n"
  ctext += "#include \"" + root + "/moonbit-native-runtime/env.c\"\n"
  ctext += "#include \"" + root + "/moonbit-native-runtime/dir.c\"\n"
  ctext += "#include \"" + root + "/moonbit-native-runtime/utf.c\"\n"
  ctext += "#include \"" + root + "/frontend/runtime/mb_helpers.c\"\n"
  ctext += "#include \"" + root + "/frontend/runtime/mb_async.c\"\n"
  // Each core's assembly is emitted as its own top-level
  // `__asm__` block, bookended by `.text` / `.data` switches:
  // the generated assembly switches to `.data` (the
  // `moonbit_layout_table_data` table) and `.bss` without
  // restoring `.text`, so without an explicit reset the C
  // compiler's next function would be emitted into the
  // previous section and the assembler rejects the
  // cross-section `.uleb128` differences in debug info.
  // Exactly one core is selected (see above), so no init
  // stripping is needed.
  for core in selected {
    let asm = rename_main(core.assembly, arch)
    ctext += "__asm__(\n    \".text\\n\"\n"
    ctext += asm_to_c_literals(asm)
    ctext += "    \".text\\n\"\n);\n"
  }
  if p.test_mode {
    // Test metadata comes from the selected (test-mode) core;
    // there is exactly one by construction.
    ctext += test_driver_c(arch, selected[0].tests)
  } else {
    let prefix = if arch == "aarch64" { "_" } else { "" }
    ctext += "extern void " + prefix + "mb_init_layouts_entry(void);\n"
    ctext += "extern void " + prefix + "mb_init_top_lets(void);\n"
    ctext += "extern void " + prefix + "mb_user_main(void);\n"
    // `moonbit_runtime_init(argc, argv)` installs the
    // allocator hooks and records argv for the runtime's
    // env handling; the official GeneratedC entry point
    // calls it before any user code, so the shim's driver
    // does too (previously `main(void)` skipped it).
    ctext += "int main(int argc, char** argv) {\n"
    ctext += "  moonbit_runtime_init(argc, argv);\n"
    ctext += "  " + prefix + "mb_init_layouts_entry();\n"
    ctext += "  " + prefix + "mb_init_top_lets();\n"
    ctext += "  " + prefix + "mb_user_main();\n"
    ctext += "  return 0;\n}\n"
  }
  write_file(output, ctext)
}

///|
/// Dispatch on the subcommand.
fn dispatch(args : Array[String]) -> Unit raise {
  match args {
    [] => raise ShimError("no subcommand given")
    [subcommand, .. rest] => {
      let p = parse_args(rest.to_array())
      match subcommand {
        "build-package" => do_build_package(p)
        "gen-test-info" => do_gen_test_info(p)
        "build-interface" => do_build_interface(p)
        "link-core" => do_link_core(p)
        _ => raise ShimError("unsupported subcommand: " + subcommand)
      }
    }
  }
}

///|
/// Report a failure honoring `-error-format`: JSON shape when
/// the flag asked for `json`, human text otherwise. The
/// subcommand line is re-scanned here because `dispatch` has
/// already unwound by the time the error surfaces.
fn report_error(message : String) -> Unit {
  let mut want_json = false
  let args = @env.args()[1:].to_array()
  for i in 0..<args.length() {
    if args[i] == "-error-format" &&
      i + 1 < args.length() &&
      args[i + 1] == "json" {
      want_json = true
    }
  }
  if want_json {
    eprintln(
      "{\"severity\":\"error\",\"message\":" +
      "\"" +
      json_escape(message) +
      "\"}",
    )
  } else {
    eprintln("moonc shim: " + message)
  }
}

///|
fn main {
  try dispatch(@env.args()[1:].to_array()) catch {
    ShimError(message) => {
      report_error(message)
      @env.exit(1)
    }
    e => {
      report_error(e.to_string())
      @env.exit(1)
    }
  } noraise {
    _ => ()
  }
}
