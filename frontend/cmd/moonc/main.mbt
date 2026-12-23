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
///   -include-doctests] [-test-mode] [-no-mi] ...` — compiles the
///   concatenated sources through the frontend and writes a
///   self-describing text `.core` (magic `MBMOONC-CORE1`) plus a
///   placeholder `.mi` sibling. Official `MCORE240123` binary
///   cores are never produced or consumed here.
/// - `gen-test-info -json <src>... [-doctest-only FILE]...
///   -target native [-include-doctests]` — prints the official
///   test-info JSON schema (six groups keyed by file basename).
/// - `build-interface INPUT.mbti -o OUT.mi ...` — writes an empty
///   placeholder `.mi` (moon does not parse `.mi` contents in the
///   probed flows).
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
/// Stage-1 scope: single-package projects written in the frontend
/// subset (no `#intrinsic`, prelude generics, async, or FFI);
/// `import` of other packages is rejected by the frontend. The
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
/// Architecture for `-target native`: detected from `MOON_CC`
/// (`riscv64` / `aarch64`), defaulting to `riscv64`.
fn detect_arch() -> String {
  match @env.get_env_var("MOON_CC") {
    Some(cc) if cc.contains("riscv64") => "riscv64"
    Some(cc) if cc.contains("aarch64") => "aarch64"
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
/// test entry point when `test_mode` is set.
fn compile_assembly(
  source : String,
  arch : String,
  test_mode : Bool,
) -> String raise {
  try {
    match (arch, test_mode) {
      ("aarch64", true) => @frontend.test_aarch64_assembly(source)
      ("aarch64", false) => @frontend.aarch64_assembly(source)
      (_, true) => @frontend.test_riscv64_assembly(source)
      (_, false) => @frontend.riscv64_assembly(source)
    }
  } catch {
    @frontend.FrontendError(message) =>
      raise ShimError("frontend error: " + message)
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
    let entries = if is_generated_driver(path) ||
      is_markdown(path) ||
      p.doctest_only.contains(path) {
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
  for path in p.positionals {
    if is_generated_driver(path) ||
      is_markdown(path) ||
      p.doctest_only.contains(path) {
      continue
    }
    sources.push(path)
  }
  let arch = detect_arch()
  let mut combined = ""
  let tests : Array[TestEntry] = []
  let mut global = 0
  for path in sources {
    let text = read_file(path)
    if combined != "" {
      combined += "\n\n"
    }
    combined += text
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
  let assembly = compile_assembly(combined, arch, p.test_mode)
  let mut core = "MBMOONC-CORE1\n"
  core += "pkg " + pkg + "\n"
  core += "target " + arch + "\n"
  core += "test-mode " + (if p.test_mode { "1" } else { "0" }) + "\n"
  for path in sources {
    core += "source " + basename(path) + "\n"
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
    write_file(mi_path, "")
  }
}

///|
/// `build-interface`: write a placeholder `.mi` at `-o`.
fn do_build_interface(p : Parsed) -> Unit raise {
  let output = match p.output {
    Some(o) => o
    None => raise ShimError("build-interface: missing -o")
  }
  write_file(output, "")
}

///|
/// Parsed own-format `.core` file.
priv struct CoreFile {
  pkg : String
  target : String
  test_mode : Bool
  tests : Array[TestEntry]
  assembly : String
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
  Some({ pkg, target, test_mode, tests, assembly, })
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
/// Strip the `mb_init_layouts_entry` and `mb_init_top_lets`
/// function bodies (and their `.global` lines) from assembly, so
/// only the first embedded core provides them.
fn strip_init_functions(assembly : String, arch : String) -> String {
  let init_labels = match arch {
    "aarch64" => ["_mb_init_layouts_entry:", "_mb_init_top_lets:"]
    _ => ["mb_init_layouts_entry:", "mb_init_top_lets:"]
  }
  let init_globals = match arch {
    "aarch64" => [".global _mb_init_layouts_entry", ".global _mb_init_top_lets"]
    _ => [".global mb_init_layouts_entry", ".global mb_init_top_lets"]
  }
  let mut out = ""
  let mut skipping = false
  for line_v in assembly.split("\n") {
    let line = line_v.to_owned()
    if init_globals.contains(line) {
      continue
    }
    if init_labels.contains(line) {
      skipping = true
      continue
    }
    if skipping {
      // Function bodies are indented; a column-0 label ends them.
      if line != "" &&
        !line.starts_with(" ") &&
        !line.starts_with("\t") &&
        line.ends_with(":") {
        skipping = false
      } else {
        continue
      }
    }
    out += line + "\n"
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
  // In test mode prefer test-mode cores (moon passes both a
  // normal core and a test-mode core for the same package);
  // embedding only the test-mode core avoids duplicate init
  // symbols.
  let test_cores = cores.filter(c => c.test_mode)
  let selected = if p.test_mode && test_cores.length() > 0 {
    test_cores
  } else {
    cores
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
  ctext += "#include \"" + root + "/moonbit-native-runtime/env.c\"\n"
  ctext += "#include \"" + root + "/moonbit-native-runtime/dir.c\"\n"
  ctext += "#include \"" + root + "/moonbit-native-runtime/utf.c\"\n"
  ctext += "#include \"" + root + "/frontend/runtime/mb_helpers.c\"\n"
  // Each core's assembly is emitted as its own top-level
  // `__asm__` block, bookended by `.text` / `.data` switches:
  // the generated assembly switches to `.data` (the
  // `moonbit_layout_table_data` table) and `.bss` without
  // restoring `.text`, so without an explicit reset the C
  // compiler's next function would be emitted into the
  // previous section and the assembler rejects the
  // cross-section `.uleb128` differences in debug info.
  let mut first = true
  for core in selected {
    let mut asm = core.assembly
    if !first {
      asm = strip_init_functions(asm, arch)
    }
    asm = rename_main(asm, arch)
    ctext += "__asm__(\n    \".text\\n\"\n"
    ctext += asm_to_c_literals(asm)
    ctext += "    \".text\\n\"\n);\n"
    first = false
  }
  if p.test_mode {
    // Test metadata comes from the first selected (test-mode)
    // core; the demo has exactly one.
    ctext += test_driver_c(arch, selected[0].tests)
  } else {
    let prefix = if arch == "aarch64" { "_" } else { "" }
    ctext += "extern void " + prefix + "mb_init_layouts_entry(void);\n"
    ctext += "extern void " + prefix + "mb_init_top_lets(void);\n"
    ctext += "extern void " + prefix + "mb_user_main(void);\n"
    ctext += "int main(void) {\n"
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
fn main {
  try dispatch(@env.args()[1:].to_array()) catch {
    ShimError(message) => {
      eprintln("moonc shim: " + message)
      @env.exit(1)
    }
    e => {
      eprintln("moonc shim: " + e.to_string())
      @env.exit(1)
    }
  } noraise {
    _ => ()
  }
}
