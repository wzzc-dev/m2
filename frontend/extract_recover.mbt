///|
/// Multi-error discovery driver for the extract layer (item 489).
///
/// This is a DISCOVERY tool, not an acceptance gate. It parses the
/// source once and records every top-level declaration whose
/// extraction raises a `FrontendError`, continuing with the next
/// declaration, so every extract error in a file is surfaced in one
/// pass instead of one first-error-per-round. The implementation is
/// a mechanical copy of the strict extractor in
/// `extract_recover_impl.mbt`; the strict first-error path
/// (`extract_program*` / `compile_ir*`) is untouched and keeps its
/// exact semantics. Nothing in this file widens or narrows a raise
/// condition.
///
/// Mechanism, and why it is sound here:
/// - The source is parsed once; declaration spans and error line
///   numbers both refer to the *rewritten* text (`parse_effect_
///   declarations` strips `effect` declarations and folds `handle`
///   expressions), so the two stay consistent.
/// - A skipped declaration is a *placeholder* by omission: extraction
///   degrades unknown type / value names instead of raising
///   (`extract_type` falls back to `TyNamed`, `resolve_value_name`
///   returns the bare name), so later declarations extract fine
///   without the skipped one.
/// - File-level failures (parse errors, unbalanced `effect`/`handle`
///   syntax, `collect_import_ctx` rejects) cannot be localized to a
///   declaration; they are reported once as `file-level` findings
///   and the file counts as unprocessed.
/// - Only extract-layer errors are collected. The driver never calls
///   typecheck or lower, so valued-`break` / augmented-assignment
///   style errors (which only fire after extraction succeeds) are
///   deliberately out of scope and absent from the findings.

///|
/// One recovered-or-skipped declaration boundary.
pub struct RecoveredDecl {
  /// Index of the declaration in the parsed `Impl` list.
  index : Int32
  /// First line of the declaration span (1-based, rewritten text).
  start_line : Int32
  /// Last line of the declaration span (1-based, rewritten text).
  end_line : Int32
  /// `true` when the declaration extracted successfully in the
  /// final (all-skips-applied) pass; `false` when it was blanked.
  recovered : Bool
}

///|
/// One extract error discovered by the recovery loop.
pub struct RecoveredError {
  /// Normalized family: error message with the leading
  /// `line:col:` prefix and every quoted identifier stripped.
  family : String
  /// Source file the error belongs to, from the `sections` table
  /// passed to `extract_program_recover` (empty for single-file
  /// runs, where the caller knows the one file).
  file : String
  /// Line reported by the error, relative to `file` when
  /// `sections` was given (1-based), else in the rewritten text.
  line : Int32
  /// Column reported by the error (1-based).
  col : Int32
  /// The raw error text, exactly as raised.
  raw : String
  /// Index of the declaration that was blanked after this error.
  decl_index : Int32
  /// Declaration kind of the blanked declaration (`fn`, `impl`,
  /// `struct`, ...), used to split parameter families by context.
  decl_kind : String
}

///|
/// Result of running the recovery loop over one source unit.
pub struct RecoveredFile {
  /// Total top-level declarations parsed (including imports/usings).
  decl_count : Int32
  /// Declarations that extracted in the final pass.
  recovered_count : Int32
  /// Declarations blanked after an error.
  skipped_count : Int32
  /// Errors discovered, in discovery order (first-error order first).
  errors : Array[RecoveredError]
  /// Declarations, in source order.
  decls : Array[RecoveredDecl]
  /// `Some` when the file could not be processed at all
  /// (parse / pre-pass / import-collection failure).
  file_level_error : String?
}

///|
/// Declaration kind label for a parsed `Impl`.
fn recover_decl_kind(impl_ : @syntax.Impl) -> String {
  match impl_ {
    TopFuncDef(..) => "fn"
    TopTest(..) => "test"
    TopTypeDef(_) => "type"
    TopTrait(_) => "trait"
    TopImpl(..) => "impl"
    TopLetDef(..) => "let"
    TopExpr(..) => "expr"
    TopImport(..) => "import"
    TopUsing(..) => "using"
    TopImplRelation(..) => "impl-relation"
    TopExtend(..) => "extend"
    TopView(..) => "view"
  }
}

///|
/// `(start_line, end_line)` of a declaration, from its parser
/// location. `TopTypeDef` carries no `loc` of its own; the
/// declaration's first field location is used instead.
fn recover_decl_span(impl_ : @syntax.Impl) -> (Int32, Int32) {
  match impl_ {
    TopTypeDef(decl) =>
      (decl.loc.start.lnum.to_int(), decl.loc.end.lnum.to_int())
    _ =>
      match recover_decl_loc(impl_) {
        Some(loc) => (loc.start.lnum.to_int(), loc.end.lnum.to_int())
        None => (0, 0)
      }
  }
}

///|
/// The parser `Location` of a declaration, or `None` for
/// `TopTypeDef` (handled by `recover_decl_span`).
fn recover_decl_loc(impl_ : @syntax.Impl) -> @basic.Location? {
  match impl_ {
    TopFuncDef(loc~, ..) => Some(loc)
    TopTest(loc~, ..) => Some(loc)
    TopLetDef(loc~, ..) => Some(loc)
    TopTrait(decl) => Some(decl.loc)
    TopImpl(loc~, ..) => Some(loc)
    TopExpr(loc~, ..) => Some(loc)
    TopImport(loc~, ..) => Some(loc)
    TopUsing(loc~, ..) => Some(loc)
    TopImplRelation(loc~, ..) => Some(loc)
    TopExtend(loc~, ..) => Some(loc)
    TopView(loc~, ..) => Some(loc)
    TopTypeDef(_) => None
  }
}

///|
/// Parse a `FrontendError` message of the form `line:col: msg` or
/// `fname:line:col: msg` into `(line, col, msg)`. Messages without a
/// leading position (file-level raises) yield `(0, 0, raw)`.
fn recover_parse_error(raw : String) -> (Int32, Int32, String) {
  // `line:col: msg` or `fname:line:col: msg`. Take the prefix from
  // the *front*: the message itself may contain `::` (e.g.
  // `unsupported 'String::make' in the subset`), so splitting from
  // the back would misread the last colon pair. The first two
  // colon-separated fields (or the last two of the first three when
  // a `fname:` prefix is present) are the position.
  let parts = raw.split(":").to_array()
  if parts.length() >= 2 {
    let first = parts[0].to_owned()
    let second = parts[1].to_owned()
    let line1 = @string.parse_int(first).to_int() catch { _ => -1 }
    let col1 = @string.parse_int(second).to_int() catch { _ => -1 }
    if line1 >= 0 && col1 >= 0 {
      // Message is everything after the second colon.
      let mut msg = ""
      let mut i = 2
      while i < parts.length() {
        if i > 2 {
          msg = msg + ":"
        }
        msg = msg + parts[i].to_owned()
        i = i + 1
      }
      return (line1, col1, msg.trim().to_owned())
    }
  }
  if parts.length() >= 3 {
    let line2 = @string.parse_int(parts[1].to_owned()).to_int() catch {
      _ => -1
    }
    let col2 = @string.parse_int(parts[2].to_owned()).to_int() catch { _ => -1 }
    if line2 >= 0 && col2 >= 0 {
      let mut msg = ""
      let mut i = 3
      while i < parts.length() {
        if i > 3 {
          msg = msg + ":"
        }
        msg = msg + parts[i].to_owned()
        i = i + 1
      }
      return (line2, col2, msg.trim().to_owned())
    }
  }
  (0, 0, raw)
}

///|
/// Normalize an error message into a family label: strip the
/// leading `line:col:` prefix, then replace every single- or
/// double-quoted identifier with `<id>` so the same construct
/// raised on different names collapses to one family (e.g.
/// `labelled parameters are not supported in the subset`).
fn recover_family(raw : String) -> String {
  let (_, _, msg) = recover_parse_error(raw)
  recover_strip_quoted(msg)
}

///|
fn recover_strip_quoted(msg : String) -> String {
  let mut out = ""
  let mut i = 0
  let mut in_quote = false
  while i < msg.length() {
    let ch = msg.get(i).unwrap().to_int()
    if ch == 39 || ch == 34 {
      if !in_quote {
        out = out + "<id>"
      }
      // Closing quote: emit nothing, leave quote mode.
      in_quote = !in_quote
    } else if !in_quote {
      out = out + Show::to_string(ch.unsafe_to_char())
    }
    i = i + 1
  }
  recover_collapse_spaces(out.trim().to_owned())
}

///|
fn recover_collapse_spaces(text : String) -> String {
  let mut out = ""
  let mut last_space = false
  let mut i = 0
  while i < text.length() {
    let ch = text.get(i).unwrap().to_int()
    if ch == 32 {
      if !last_space {
        out = out + " "
        last_space = true
      }
    } else {
      out = out + Show::to_string(ch.unsafe_to_char())
      last_space = false
    }
    i = i + 1
  }
  out.trim().to_owned()
}

///|
/// Map a line in the concatenated source to a `(file, file_line)`
/// pair using the `sections` table: each entry is
/// `(first_line, file_name, first_line_offset)` where `first_line`
/// is the 1-based line of the `// __FILE__ <file_name>` marker in
/// the concatenated text and `first_line_offset` is the line
/// number of that marker's file content relative to the marker
/// (the marker itself is line 1 of the section). The last section
/// whose `first_line <= line` wins; lines before the first section
/// (the import preamble) map to `("", line)`.
fn recover_map_line(
  sections : Array[(Int32, String, Int32)],
  line : Int32,
) -> (String, Int32) {
  let mut found : (String, Int32) = ("", line)
  for (first_line, file_name, first_offset) in sections {
    if line >= first_line {
      found = (file_name, line - first_line + first_offset)
    } else {
      break
    }
  }
  found
}

///|
/// Run the extract layer over `source` with per-declaration
/// recovery (single parse, discovery only).
///
/// `target` selects `#cfg` evaluation; `import_sources`,
/// `imported_methods` and `imported_trait_non_receiver` are passed
/// through to the recovery implementation exactly as the strict
/// entry points do. `sections` maps lines of a `// __FILE__`-
/// delimited concatenation to their source files (see
/// `recover_map_line`); pass `[]` for a single file.
///
/// The strict first-error path (`extract_program*` /
/// `compile_ir*`) is untouched. This entry point parses once and
/// records every declaration that raises, continuing with the next
/// declaration, so one pass surfaces all extract errors in a file
/// instead of one first-error-per-round.
pub fn extract_program_recover(
  source : String,
  target : String,
  import_sources : Map[String, String],
  imported_methods : Map[String, String],
  imported_trait_non_receiver : Map[String, Bool],
  sections : Array[(Int32, String, Int32)],
) -> RecoveredFile {
  let state = recover_new_state()
  let outcome = extract_program_recover_impl(
    source, target, import_sources, imported_methods, imported_trait_non_receiver,
    state,
  )
  // Declaration spans/kinds are computed from a fresh parse of the
  // rewritten text; `parse_effect_declarations` is deterministic,
  // so the indices line up with the run above. If the header
  // already failed, the impl list is empty and no error can be
  // attributed to a declaration.
  let impls = try {
    let (_, rewritten) = parse_effect_declarations(source)
    parse_impls(rewritten)
  } catch {
    _ => []
  }
  let errors : Array[RecoveredError] = []
  for (decl_index, raw) in state.errors {
    let (line, col, _) = recover_parse_error(raw)
    let (file, file_line) = recover_map_line(sections, line)
    let kind = if decl_index >= 0 && decl_index < impls.length() {
      recover_decl_kind(impls[decl_index])
    } else {
      "unknown"
    }
    errors.push({
      family: recover_family(raw),
      file,
      line: file_line,
      col,
      raw,
      decl_index,
      decl_kind: kind,
    })
  }
  let decls : Array[RecoveredDecl] = []
  let skipped_map : Map[String, Bool] = Map([])
  for (decl_index, _) in state.errors {
    if decl_index >= 0 && decl_index < impls.length() {
      skipped_map.set(Show::to_string(decl_index), true)
    }
  }
  for i in 0..<impls.length() {
    let (start, end) = recover_decl_span(impls[i])
    decls.push({
      index: i,
      start_line: start,
      end_line: end,
      recovered: !skipped_map.contains(Show::to_string(i)),
    })
  }
  {
    decl_count: impls.length(),
    recovered_count: outcome.recovered_count,
    skipped_count: outcome.skipped_count,
    errors,
    decls,
    file_level_error: state.file_level.val,
  }
}
