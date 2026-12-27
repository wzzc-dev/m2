///|
/// Batch-10 probe driver (worktree-local, mirrors
/// /tmp/core-census-20261225/src/frontend/cmd/census).
/// Reads a job dir: census <jobdir> <lib|test>, main.mbt plus
/// deps/<pkg>.mbt files. `file_targets` are read from
/// <jobdir>/file_targets.tsv (basename<TAB>comma-separated target
/// atoms) when present, so options(targets) gating can be applied
/// to the main package exactly as the frontend's
/// compile_ir_with_imports_for_target_with_files does.
/// Prints `OK` or `ERR ... STAGE message` (stage recovered from a
/// local prefix we add around the three frontend phases via the
/// with_files entry points' error rethrowing).
#borrow(path)
extern "C" fn mbcensus_read_file(path : String, path_len : Int32) -> String = "mbmoonc_read_file"

///|
#borrow(dir)
extern "C" fn mbcensus_list_dir(dir : String, dir_len : Int32) -> String = "mbmoonc_list_dir"

///|
fn load_file_targets(jobdir : String) -> Map[String, Array[String]] {
  let ft : Map[String, Array[String]] = Map([])
  let path = jobdir + "/file_targets.tsv"
  let text = mbcensus_read_file(path, path.length())
  if text != "" {
    for line_v in text.split("\n") {
      let line = line_v.to_owned()
      if line != "" {
        let parts = line.split("\t").to_array()
        if parts.length() == 2 {
          ft.set(
            parts[0].to_owned(),
            parts[1].split(",").map(p => p.to_owned()).to_array(),
          )
        }
      }
    }
  }
  ft
}

///|
fn main {
  let args = @env.args()[1:].to_array()
  if args.length() != 2 {
    eprintln("usage: census <jobdir> <lib|test>")
    @env.exit(2)
  }
  let jobdir = args[0]
  let mode = args[1]
  let main_text = mbcensus_read_file(
    jobdir + "/main.mbt",
    (jobdir + "/main.mbt").length(),
  )
  if main_text == "" {
    eprintln("ERR " + jobdir + " " + mode + " 0 IO main.mbt unreadable")
    @env.exit(1)
  }
  let import_sources : Map[String, String] = Map([])
  let listing = mbcensus_list_dir(jobdir + "/deps", (jobdir + "/deps").length())
  let mut dep_count = 0
  if listing != "" {
    for name_v in listing.split("\n") {
      let name = name_v.to_owned()
      if name.ends_with(".mbt") {
        let stem = name[0:name.length() - 4]
        let parts = stem.split("__").to_array()
        let path = parts[0] + "/" + parts[1] + "/" + parts[2:].join("/")
        let text = mbcensus_read_file(
          jobdir + "/deps/" + name,
          (jobdir + "/deps/" + name).length(),
        )
        import_sources.set(path.to_string(), text)
        dep_count = dep_count + 1
      }
    }
  }
  let file_targets = load_file_targets(jobdir)
  try {
    match mode {
      "lib" => {
        let _ = @frontend.compile_ir_with_imports_for_target_with_files(
          main_text, import_sources, "native", file_targets,
        )
        println("OK " + jobdir + " " + mode + " " + dep_count.to_string())
      }
      "test" => {
        let _ = @frontend.compile_test_main_with_imports_for_target_with_files(
          main_text, import_sources, "native", file_targets,
        )
        println("OK " + jobdir + " " + mode + " " + dep_count.to_string())
      }
      _ => {
        eprintln("bad mode " + mode)
        @env.exit(2)
      }
    }
  } catch {
    @frontend.FrontendError(message) => {
      eprintln(
        "ERR " +
        jobdir +
        " " +
        mode +
        " " +
        dep_count.to_string() +
        " " +
        message.replace(old="\n", new="\\n"),
      )
      @env.exit(1)
    }
    e => {
      eprintln(
        "ERR " +
        jobdir +
        " " +
        mode +
        " " +
        dep_count.to_string() +
        " unknown " +
        Show::to_string(e).replace(old="\n", new="\\n"),
      )
      @env.exit(1)
    }
  } noraise {
    _ => ()
  }
}
