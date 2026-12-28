///|
/// Multi-error discovery driver for the extract layer (item 489).
///
/// Usage:
///   extract_census <jobs-dir> <out-tsv> <out-summary>
///
/// Reads the census job's concatenated `main.mbt` (with
/// `// __FILE__ <basename>` markers) and its `manifest.tsv`
/// (`<basename><TAB><marker-line>`), runs `extract_program_recover`
/// once over the whole concatenation, and writes:
/// - `<out-tsv>`: one row per distinct `(family, file, line)`:
///   `family<TAB>file<TAB>line<TAB>col<TAB>count`, where `file` and
///   `line` are relative to the source file (via the manifest),
///   not the concatenation.
/// - `<out-summary>`: overall coverage (declarations processed,
///   recovered vs skipped, file-level errors) plus a per-file
///   breakdown in first-occurrence order.
///
/// Merged mode is essential: the census compiles the whole closure
/// as one unit, so a `Type::method` declared in one file (e.g.
/// `Float::from_double` in `float.mbt`) resolves in another. A
/// per-file run reports those as spurious "unsupported" errors.
///
/// The driver is discovery-only: it never calls typecheck or lower,
/// so it reports extract-layer errors only. It reads only the
/// read-only job directory; outputs are the two paths given on the
/// command line (the task uses `/tmp/me489-*`).
#borrow(path)
extern "C" fn mbme489_read_file(path : String, path_len : Int32) -> String = "mbmoonc_read_file"

///|
#borrow(path)
#borrow(content)
extern "C" fn mbme489_write_file(
  path : String,
  path_len : Int32,
  content : String,
  content_len : Int32,
) -> Int32 = "mbmoonc_write_file"

///|
#borrow(path)
extern "C" fn mbme489_file_exists(path : String, path_len : Int32) -> Int32 = "mbmoonc_file_exists"

///|
fn read_file(path : String) -> String raise {
  if mbme489_file_exists(path, path.length()) == 0 {
    raise Failure("file not found: " + path)
  }
  mbme489_read_file(path, path.length())
}

///|
fn write_file(path : String, content : String) -> Unit raise {
  if mbme489_write_file(path, path.length(), content, content.length()) == 0 {
    raise Failure("failed to write: " + path)
  }
}

///|
/// Scan the concatenated source for `// __FILE__ <basename>`
/// markers and build the section table:
/// `(marker_line, file_name, first_offset)`, where `first_offset`
/// is 1 (the marker line is the first line of its file's section).
/// The markers in the text are authoritative: the harness's
/// `manifest.tsv` records section starts with an off-by-one/two
/// convention that does not line up with marker positions
/// uniformly, so it is used only as a cross-check, never as the
/// mapping source.
fn parse_sections(source : String) -> Array[(Int, String, Int)] {
  let sections : Array[(Int, String, Int)] = []
  let mut lnum = 0
  for line_v in source.split("\n") {
    lnum = lnum + 1
    let line = line_v.to_owned()
    if line.has_prefix("// __FILE__ ") {
      let name = line[12:].to_owned().trim().to_owned()
      if name != "" {
        sections.push((lnum, name, 1))
      }
    }
  }
  sections
}

fn tsv_escape(text : String) -> String {
  text
  .replace(old="\t", new=" ")
  .replace(old="\n", new=" ")
  .replace(old="\r", new=" ")
}

fn main {
  let args = @env.args()[1:].to_array()
  if args.length() != 3 {
    eprintln("usage: extract_census <jobs-dir> <out-tsv> <out-summary>")
    @env.exit(1)
  }
  let jobs_dir = args[0]
  let out_tsv = args[1]
  let out_summary = args[2]
  let source = read_file(jobs_dir + "/main.mbt").to_string())
  let _ = read_file(jobs_dir + "/manifest.tsv") // presence check
  let sections = parse_sections(source)
  let result = @frontend.extract_program_recover(
    source, "native", Map([]), Map([]), Map([]), sections,
  )
  // Dedup by (family, file, line), keeping first occurrence order
  // and counting every occurrence of the same key.
  let rows : Array[(String, String, Int, Int, Int)] = []
  for err in result.errors {
    let mut idx = -1
    let mut i = 0
    while i < rows.length() {
      let (family, file, line, _, _) = rows[i]
      if family == err.family && file == err.file && line == err.line {
        idx = i
      }
      i = i + 1
    }
    if idx >= 0 {
      let (family, file, line, col, count) = rows[idx]
      rows[idx] = (family, file, line, col, count + 1)
    } else {
      rows.push((err.family, err.file, err.line, err.col, 1))
    }
  }
  let mut tsv = "family\tfile\tline\tcol\tcount\n"
  for (family, file, line, col, count) in rows {
    tsv = tsv + tsv_escape(family) + "\t" + file + "\t" +
      line.to_string() + "\t" + col.to_string() + "\t" +
      count.to_string() + "\n"
  }
  write_file(out_tsv, tsv)
  let mut summary = ""
  let file_level_flag = match result.file_level_error {
    Some(_) => "1"
    None => "0"
  }
  summary = summary +
    "TOTAL\tdecls=" + result.decl_count.to_string() +
    "\trecovered=" + result.recovered_count.to_string() +
    "\tskipped=" + result.skipped_count.to_string() +
    "\tfile-level=" + file_level_flag +
    "\tfindings=" + rows.length().to_string() + "\n"
  match result.file_level_error {
    Some(message) => summary = summary + "FILE-LEVEL\t" + tsv_escape(message) + "\n"
    None => ()
  }
  // Per-file breakdown, in first-occurrence order of the errors.
  let seen : Array[String] = []
  for err in result.errors {
    if !seen.contains(err.file) {
      seen.push(err.file)
    }
  }
  for file in seen {
    let mut count = 0
    for err in result.errors {
      if err.file == file {
        count = count + 1
      }
    }
    summary = summary + "FILE\t" + file + "\terrors=" + count.to_string() + "\n"
  }
  write_file(out_summary, summary)
  println(
    "extract_census: " + result.decl_count.to_string() + " declarations, " +
    result.recovered_count.to_string() + " recovered, " +
    result.skipped_count.to_string() + " skipped, " +
    rows.length().to_string() + " findings",
  )
}
