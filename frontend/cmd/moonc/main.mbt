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
/// string inside it is a module path.
fn scan_import_paths(source : String) -> Array[String] {
  let paths : Array[String] = []
  let lines = source.split("\n").to_array()
  let mut in_import = false
  for line_v in lines {
    let line = line_v.to_owned().trim()
    if !in_import {
      if line.starts_with("import") {
        in_import = true
        // Fall through: the opening line may also carry a path.
      } else {
        continue
      }
    }
    let mut j = 0
    while j < line.length() {
      let c = Char::from_int(line[j].to_int())
      if c == '"' {
        let mut k = j + 1
        let mut path = ""
        while k < line.length() && line[k].to_int() != '"'.to_int() {
          path += Char::from_int(line[k].to_int()).to_string()
          k = k + 1
        }
        // The `for "test"` / `for "wbtest"` suffix quotes a build
        // kind, not a package path.
        if !((line.contains("for") && path == "test") || path == "wbtest") {
          paths.push(path)
        }
        j = k + 1
      } else {
        j = j + 1
      }
    }
    if line.contains("}") {
      in_import = false
    }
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
/// Whether `dir` is a readable directory containing at least one
/// `.mbt` file (the shape of a package source directory). Used to
/// disambiguate candidate source roots from `-all-pkgs` entries.
fn dir_has_mbt(dir : String) -> Bool {
  let listing = mbmoonc_list_dir(dir, dir.length())
  if listing == "" {
    return false
  }
  for name_v in listing.split("\n") {
    if name_v.to_owned().ends_with(".mbt") {
      return true
    }
  }
  false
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
///
/// Core (`moonbitlang/core/*`) packages need care: moon points
/// `-workspace-path` at the *core checkout* when
/// `MOON_CORE_OVERRIDE` is set (cold-cache mode), but at the
/// importing *project* root in a warm build, while the entry's
/// `artifact` lives under the project's `_build/.mooncakes/...`
/// in both cases. Neither join is universally right, so core
/// candidates are probed in order — `-workspace-path`/`rel`
/// first, then the artifact's pre-`_build` prefix plus `rel`
/// (the prebuilt-bundle layout) — and the first directory that
/// actually contains `.mbt` sources wins.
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
    if idx < rels.length() && roots[idx] + "/" + rels[idx] == path {
      if roots[idx] == "moonbitlang/core" {
        let join = fn(base : String) -> String {
          if rels[idx] == "" {
            base
          } else {
            base + "/" + rels[idx]
          }
        }
        let workspace_candidate = join(root_dir)
        if dir_has_mbt(workspace_candidate) {
          return Some(workspace_candidate)
        }
        if idx < artifacts.length() {
          let base_parts : Array[String] = []
          for part in artifacts[idx].split("/").to_array() {
            if part == "_build" {
              break
            }
            base_parts.push(part.to_owned())
          }
          let artifact_candidate = join(base_parts.join("/"))
          if dir_has_mbt(artifact_candidate) {
            return Some(artifact_candidate)
          }
        }
        // No candidate held sources: keep the historical
        // artifact-prefix answer so the downstream error names
        // the package and the (wrong) directory it probed.
        if idx < artifacts.length() {
          let base_parts : Array[String] = []
          for part in artifacts[idx].split("/").to_array() {
            if part == "_build" {
              break
            }
            base_parts.push(part.to_owned())
          }
          return Some(join(base_parts.join("/")))
        }
        return Some(workspace_candidate)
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
/// Read every `.mbt` source file directly inside `dir`
/// (excluding generated test drivers and markdown files) and
/// concatenate them in sorted order. Returns `None` when the
/// directory cannot be listed or has no usable sources.

///|
/// Whether a `#cfg(...)` predicate on an `import` block holds for
/// `target`. Handles the forms core packages use: `target="x"`,
/// `any(...)`, `not(...)`, `all(...)`. Unknown predicates are
/// treated as false (the block is skipped) rather than merged.
fn cfg_predicate_holds(expr : String, target : String) -> Bool {
  let trimmed = expr.trim()
  if trimmed.starts_with("any(") && trimmed.ends_with(")") {
    let inner = trimmed[4:trimmed.length() - 1]
    for part in inner.split(",") {
      if cfg_predicate_holds(part.to_owned(), target) {
        return true
      }
    }
    return false
  }
  if trimmed.starts_with("not(") && trimmed.ends_with(")") {
    return !cfg_predicate_holds(
      trimmed[4:trimmed.length() - 1].to_owned(),
      target,
    )
  }
  if trimmed.starts_with("all(") && trimmed.ends_with(")") {
    let inner = trimmed[4:trimmed.length() - 1]
    for part in inner.split(",") {
      if !cfg_predicate_holds(part.to_owned(), target) {
        return false
      }
    }
    return true
  }
  if trimmed.starts_with("target=") {
    let value = trimmed[7:].trim()
    let value = if value.starts_with("\"") && value.ends_with("\"") {
      value[1:value.length() - 1]
    } else {
      value
    }
    return value == target
  }
  false
}

///|
/// The `import { ... }` blocks of a package's `moon.pkg` whose
/// `#cfg` guard (if any) holds for `target`, joined with blank
/// lines; `for "test"` / `for "wbtest"` blocks are skipped in
/// library merges (they only apply to test builds). `""` when the
/// package has no `moon.pkg` / no matching block. Core packages
/// declare their imports only here, never in `.mbt` sources, so a
/// merged dependency source without the block hides every nested
/// import from `collect_import_sources` and from the frontend's
/// import context.
fn moon_pkg_import_blocks(
  dir : String,
  target : String,
  mode : String,
) -> String {
  let pkg_file = dir + "/moon.pkg"
  if mbmoonc_file_exists(pkg_file, pkg_file.length()) == 0 {
    return ""
  }
  let pkg_text = mbmoonc_read_file(pkg_file, pkg_file.length())
  let blocks : Array[String] = []
  let mut current : String? = None
  let mut cfg_ok = true
  for line_v in pkg_text.split("\n") {
    let line = line_v.to_owned()
    let trimmed = line.trim()
    if trimmed.starts_with("#cfg(") {
      // `#cfg(...)` always ends the line; the predicate is the
      // text between the first `(` and the last `)`.
      let mut open = -1
      let mut i = 0
      while i < line.length() {
        if line.get(i).unwrap().to_int() == 40 && open < 0 {
          open = i
        }
        i = i + 1
      }
      let close = line.length() - 1
      if open >= 0 && close > open {
        cfg_ok = cfg_predicate_holds(line[open + 1:close].to_owned(), target)
      } else {
        cfg_ok = false
      }
      continue
    }
    if current is Some(_) {
      match current {
        Some(c) => current = Some(c + line + "\n")
        None => ()
      }
      if trimmed.contains("}") {
        match current {
          Some(c) => blocks.push(c)
          None => ()
        }
        current = None
      }
      continue
    }
    if trimmed.starts_with("import") && cfg_ok {
      current = Some(line + "\n")
    }
  }
  let mut result = ""
  for block in blocks {
    // `import { ... } for "test"` / `for "wbtest"` blocks are
    // test-only: they must not leak into a library merge, but a
    // test-mode build of the package itself needs them (its test
    // files name those aliases). Dependency merges keep the
    // library semantics: their own test imports are never
    // needed, and `collect_import_ctx` rejects `for` clauses
    // when a block slips through a non-test merge.
    if block.contains("for \"test\"") {
      if mode != "test" && mode != "wbtest" {
        continue
      }
    }
    if block.contains("for \"wbtest\"") && mode != "wbtest" {
      continue
    }
    if result != "" {
      result += "\n"
    }
    result += block
  }
  result
}

///|
/// Whether a file's `options(targets)` list from `moon.pkg`
/// includes `target`. Only the `targets: { "file": [ ... ] }`
/// table is consulted; entries use plain target names plus
/// `"not"` negations, e.g. `["native", "llvm"]` or
/// `["not", "js"]`. Files absent from the table are included.
fn file_target_included(dir : String, file : String, target : String) -> Bool {
  let pkg_file = dir + "/moon.pkg"
  if mbmoonc_file_exists(pkg_file, pkg_file.length()) == 0 {
    return true
  }
  let pkg_text = mbmoonc_read_file(pkg_file, pkg_file.length())
  let mut in_targets = false
  for line_v in pkg_text.split("\n") {
    let line = line_v.to_owned()
    if line.trim().starts_with("targets:") {
      in_targets = true
      continue
    }
    if in_targets {
      if line.trim().starts_with(")") {
        break
      }
      if line.trim().starts_with("\"" + file + "\":") {
        // Collect the bracketed target list on this line: a
        // leading `"not"` negates the rest, so `["not", "js"]`
        // includes every target except `js` — a target matching
        // no atom of a negated list is included, not excluded.
        let mut negate = false
        let mut hit = false
        for tok in line.split("\"").to_array() {
          let t = tok.to_owned().trim()
          if t == "not" {
            negate = true
          } else if t == target {
            hit = true
          }
        }
        return if negate { !hit } else { hit }
      }
    }
  }
  true
}

///|
fn read_package_sources(dir : String, target : String) -> String? raise {
  let listing = mbmoonc_list_dir(dir, dir.length())
  if listing == "" {
    return None
  }
  let mut combined = ""
  for name_v in listing.split("\n") {
    let name = name_v.to_owned()
    // `*_test.mbt` / `*_wbtest.mbt` files are test-only: they
    // are not part of the library surface, and a blackbox
    // `*_test.mbt` may import the package it tests, which would
    // look like a self-cycle when the dependency is merged.
    if name.ends_with(".mbt") &&
      !name.starts_with("__generated_driver") &&
      !name.ends_with("_test.mbt") &&
      !name.ends_with("_wbtest.mbt") &&
      file_target_included(dir, name, target) {
      let text = read_file(dir + "/" + name)
      if combined != "" {
        combined += "\n\n"
      }
      combined += text
    }
  }
  // Prepend the package's `moon.pkg` import blocks so nested
  // dependencies are discoverable (see `moon_pkg_import_blocks`).
  let block = moon_pkg_import_blocks(dir, target, "lib")
  if block != "" {
    combined = block + "\n" + combined
  }
  if combined == "" {
    None
  } else {
    Some(combined)
  }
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
      // `<root>/_build/<target>/<mode>/build/<rel>/<basename>.mi`
      // -> `<root>/<rel>`.
      let parts = mi.split("/").to_array()
      let rel_parts : Array[String] = []
      let mut seen_build = false
      for part in parts {
        if part == "_build" {
          seen_build = true
          continue
        }
        if seen_build {
          rel_parts.push(part.to_owned())
        }
      }
      if rel_parts.length() > 1 {
        let source_rel = rel_parts[0:rel_parts.length() - 1].join("/")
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
  for path in scan_import_paths(source) {
    // Prelude-injected core packages are supplied by the
    // frontend's built-in prelude, not merged from source.
    // Every other core package is resolved and merged from
    // source like a local package; when no source directory
    // can be located the error below names the package so the
    // harness can attribute the failure per package instead
    // of silently falling back to a prebuilt `.core`.
    if is_prelude_injected_core_package(path) || seen.get(path) is Some(true) {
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
    let dir = match resolve_dep_dir(p, path, mi_for.get(path)) {
      Some(d) => d
      None =>
        raise ShimError(
          "cannot locate source directory for imported package '" +
          path +
          "' (no -pkg-sources / -all-pkgs entry)",
        )
    }
    let dep_source = match
      read_package_sources(
        dir,
        match p.target {
          Some(t) if t != "" => t
          _ => "native"
        },
      ) {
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
    // filter applies only to non-`*_test.mbt` files.
    let entries = if is_generated_driver(path) ||
      is_markdown(path) ||
      (p.doctest_only.contains(path) && !key.ends_with("_test.mbt")) {
      []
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
  // Filter out generated drivers, markdown, and doctest-only
  // files; the remaining sources are compiled as one package.
  let sources : Array[String] = []
  let build_target = match p.target {
    Some(t) if t != "" => t
    _ => "native"
  }
  for path in p.positionals {
    if is_generated_driver(path) ||
      is_markdown(path) ||
      p.doctest_only.contains(path) {
      continue
    }
    // `options(targets)` in the package's `moon.pkg` gates
    // individual files (e.g. `field_native.mbt` vs
    // `field_portable.mbt`); moon passes both, but only the
    // target-matching one belongs in the build. The directory
    // is derived from the first positional's path, which is
    // enough: all sources of a package live in one directory.
    let parts = path.split("/").to_array()
    let dir = if parts.length() > 1 {
      let mut prefix = ""
      for i in 0..<(parts.length() - 1) {
        if i > 0 {
          prefix += "/"
        }
        prefix += parts[i].to_owned()
      }
      prefix
    } else {
      ""
    }
    if dir != "" && !file_target_included(dir, basename(path), build_target) {
      continue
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
  // Imports may live in the package's `moon.pkg` instead of a
  // `.mbt` file (official moon requires that form; demo3's
  // packages use the `.mbt` form). When the sources carry no
  // import block, prepend the `moon.pkg` import block to the
  // source handed to the frontend as well, so both the
  // dependency collection and the frontend's own import
  // context see the same imports.
  let mut compile_source = combined
  if scan_import_paths(combined).length() == 0 {
    match p.pkg_sources.get(pkg) {
      Some(dir) => {
        let block = moon_pkg_import_blocks(
          dir,
          match p.target {
            Some(t) if t != "" => t
            _ => "native"
          },
          if p.whitebox_test {
            "wbtest"
          } else if p.test_mode {
            "test"
          } else {
            "lib"
          },
        )
        if block != "" {
          compile_source = block + "\n" + combined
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
