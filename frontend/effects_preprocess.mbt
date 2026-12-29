///|
/// Source prepass for effect syntax that `moonbitlang/parser@0.4.10`
/// cannot parse: `effect` declarations and `handle { ... } with E { ... }`
/// expressions. The parser has no `effect`/`handle`/`resume` keywords at
/// all (only the `raise` error keyword), so the frontend rewrites the
/// source *before* handing it to the parser and records the effect
/// signatures here for the typechecker.
///
/// Rewrite rules (brace-matched, string/comment aware):
///   * `effect Name { op(p1 : T, ...) -> R ... }` is parsed into a
///     `SubEffect` and removed from the source.
///   * `handle { body } with E { clause* }` becomes a call
///     `__mb_handle(body, fn(p1, ...) => handler_body, ...)` per clause;
///     the extractor rebuilds an `SHandle` from it, and `resume(...)`
///     calls inside handler bodies become `SResume`.
///   * `raise E.op(args)` and bare `E.op(args)` are left alone: the
///     parser already produces `Raise(DotApply(...))` / `DotApply(...)`.
fn is_word_start(c : Int32) -> Bool {
  (c >= 97 && c <= 122) || (c >= 65 && c <= 90) || c == 95
}

///|
fn is_word_char(c : Int32) -> Bool {
  is_word_start(c) || (c >= 48 && c <= 57)
}

///|
fn is_space(c : Int32) -> Bool {
  c == 32 || c == 9 || c == 10 || c == 13
}

///|
/// Slice `s[start..end]` (code-unit indices) as a new String.
fn sub_str(s : String, start : Int32, end : Int32) -> String {
  let mut out = ""
  let mut i = start
  while i < end && i < s.length() {
    out = out + Char::from_int(s.get(i).unwrap().to_int()).to_string()
    i = i + 1
  }
  out
}

///|
/// First index of `needle` in `s`, or -1.
fn index_of(s : String, needle : String) -> Int32 {
  let mut i = 0
  while i + needle.length() <= s.length() {
    let mut matched = true
    let mut k = 0
    while k < needle.length() {
      if s.get(i + k) != needle.get(k) {
        matched = false
      }
      k = k + 1
    }
    if matched {
      return i
    }
    i = i + 1
  }
  -1
}

///|
/// Trim leading/trailing whitespace (space, tab, LF, CR) from a String.
fn trim_str(s : String) -> String {
  let mut start = 0
  while start < s.length() && is_space(s.get(start).unwrap().to_int()) {
    start = start + 1
  }
  let mut end = s.length()
  while end > start && is_space(s.get(end - 1).unwrap().to_int()) {
    end = end - 1
  }
  sub_str(s, start, end)
}

///|
/// Join `parts` with `sep`.
fn join_str(parts : Array[String], sep : String) -> String {
  let mut out = ""
  let mut first = true
  for part in parts {
    if !first {
      out = out + sep
    }
    first = false
    out = out + part
  }
  out
}

///|
/// Skip whitespace and line comments starting at `i`.
fn skip_ws(source : String, start_i : Int32) -> Int32 {
  let mut i = start_i
  let n = source.length()
  while i < n {
    match source.get(i) {
      Some(c) if is_space(c.to_int()) => i = i + 1
      Some(47) if source.get(i + 1) is Some(47) =>
        while i < n && source.get(i) != Some(10) {
          i = i + 1
        }
      _ => break
    }
  }
  i
}

///|
/// Read a word at `i` (after skipping whitespace); returns (word, next).
fn read_word(source : String, i : Int32) -> (String, Int32) {
  let start = skip_ws(source, i)
  let mut j = start
  while j < source.length() && is_word_char(source.get(j).unwrap_or(0).to_int()) {
    j = j + 1
  }
  (sub_str(source, start, j), j)
}

///|
/// Find the index just past the matching closing brace for the opening
/// `{` at `open`. String and comment aware.
fn match_brace(source : String, open : Int32) -> Int32 raise FrontendError {
  let mut depth = 0
  let mut i = open
  let n = source.length()
  while i < n {
    match source.get(i) {
      Some(34) => {
        i = i + 1
        while i < n {
          match source.get(i) {
            Some(92) => i = i + 2
            Some(34) => {
              i = i + 1
              break
            }
            None => break
            _ => i = i + 1
          }
        }
      }
      Some(47) if source.get(i + 1) is Some(47) =>
        while i < n && source.get(i) != Some(10) {
          i = i + 1
        }
      Some(123) => {
        depth = depth + 1
        i = i + 1
      }
      Some(125) => {
        depth = depth - 1
        i = i + 1
        if depth == 0 {
          return i
        }
      }
      None => break
      _ => i = i + 1
    }
  }
  raise FrontendError("unbalanced braces in effect/handle syntax")
}

///|
/// Index just past the balanced `(...)` call starting at the `(` at
/// `open` (string/comment aware), or `open` itself if not a `(`.
fn match_paren(source : String, open : Int32) -> Int32 raise FrontendError {
  if source.get(open) != Some(40) {
    return open
  }
  let mut depth = 0
  let mut i = open
  let n = source.length()
  while i < n {
    match source.get(i) {
      Some(34) => {
        i = i + 1
        while i < n {
          match source.get(i) {
            Some(92) => i = i + 2
            Some(34) => {
              i = i + 1
              break
            }
            None => break
            _ => i = i + 1
          }
        }
      }
      Some(47) if source.get(i + 1) is Some(47) =>
        while i < n && source.get(i) != Some(10) {
          i = i + 1
        }
      Some(40) => {
        depth = depth + 1
        i = i + 1
      }
      Some(41) => {
        depth = depth - 1
        i = i + 1
        if depth == 0 {
          return i
        }
      }
      None => break
      _ => i = i + 1
    }
  }
  raise FrontendError("unbalanced parentheses in effect raise")
}

///|
/// Split `text` on top-level commas (paren/bracket/brace depth 0).
fn split_top_commas(text : String) -> Array[String] {
  let parts : Array[String] = []
  let mut depth_paren = 0
  let mut depth_bracket = 0
  let mut depth_brace = 0
  let mut start = 0
  let mut i = 0
  while i < text.length() {
    match text.get(i) {
      Some(40) => depth_paren = depth_paren + 1
      Some(41) => depth_paren = depth_paren - 1
      Some(91) => depth_bracket = depth_bracket + 1
      Some(93) => depth_bracket = depth_bracket - 1
      Some(123) => depth_brace = depth_brace + 1
      Some(125) => depth_brace = depth_brace - 1
      Some(44) if depth_paren == 0 && depth_bracket == 0 && depth_brace == 0 => {
        parts.push(sub_str(text, start, i))
        start = i + 1
      }
      _ => ()
    }
    i = i + 1
  }
  parts.push(sub_str(text, start, text.length()))
  parts
}

///|
/// Parse a type name token (`Int`, `Bool`, `Unit`, `String`) into `Ty`.
fn parse_simple_type(text : String) -> Ty raise FrontendError {
  match text {
    "Int" => TyInt
    "Bool" => TyBool
    "Unit" => TyUnit
    "String" => TyString
    _ =>
      raise FrontendError(
        "unsupported effect type '\{text}'; only Int, Bool, Unit and String are supported",
      )
  }
}

///|
/// Parse one `op(params) -> Ret` (or `op(params) : Ret`) declaration line.
fn parse_effect_op(
  text : String,
  effect_name : String,
) -> SubEffectOp raise FrontendError {
  let open = index_of(text, "(")
  let close = index_of(text, ")")
  if open < 0 || close < 0 || close < open {
    raise FrontendError(
      "malformed effect operation '\{text}' in effect '\{effect_name}'",
    )
  }
  let name = trim_str(sub_str(text, 0, open))
  if name == "" {
    raise FrontendError(
      "effect operation without a name in effect '\{effect_name}'",
    )
  }
  let params_text = trim_str(sub_str(text, open + 1, close))
  let params : Array[(String, Ty)] = []
  if params_text != "" {
    for part in split_top_commas(params_text) {
      let trimmed = trim_str(part)
      if trimmed == "" {
        continue
      }
      let colon = index_of(trimmed, ":")
      if colon >= 0 {
        let pname = trim_str(sub_str(trimmed, 0, colon))
        let pty = parse_simple_type(
          trim_str(sub_str(trimmed, colon + 1, trimmed.length())),
        )
        params.push((pname, pty))
      } else {
        // Bare type (e.g. `println(String)`): unnamed parameter.
        params.push(
          ("__arg_" + params.length().to_string(), parse_simple_type(trimmed)),
        )
      }
    }
  }
  let rest = trim_str(sub_str(text, close + 1, text.length()))
  let ret = if rest == "" {
    TyUnit
  } else if rest.starts_with("->") {
    parse_simple_type(trim_str(sub_str(rest, 2, rest.length())))
  } else if rest.starts_with(":") {
    parse_simple_type(trim_str(sub_str(rest, 1, rest.length())))
  } else {
    raise FrontendError(
      "malformed effect operation return type '\{rest}' in effect '\{effect_name}'",
    )
  }
  { name, params, ret, }
}

///|
/// Parse `effect Name { ... }` starting at keyword `kw_start`; the
/// opening brace is at `brace`. Returns (effect, index past `}`).
fn parse_effect_decl(
  source : String,
  kw_start : Int32,
  brace : Int32,
) -> (SubEffect, Int32) raise FrontendError {
  let (name, after_name) = read_word(source, brace)
  if name == "" {
    raise FrontendError("effect declaration without a name")
  }
  let open = skip_ws(source, after_name)
  if source.get(open) != Some(123) {
    raise FrontendError("expected '{' after effect name '\{name}'")
  }
  let close = match_brace(source, open)
  let body = sub_str(source, open + 1, close - 1)
  let ops : Array[SubEffectOp] = []
  for line in body.split("\n") {
    let line = line.to_string()
    let trimmed = trim_str(line)
    if trimmed == "" {
      continue
    }
    // An op declaration may end with a comma or semicolon.
    let mut cleaned = ""
    for ch in trimmed {
      let code = ch.to_int()
      if code != 44 && code != 59 {
        cleaned = cleaned + ch.to_string()
      }
    }
    if trim_str(cleaned) == "" {
      continue
    }
    let op = parse_effect_op(trim_str(cleaned), name)
    for existing in ops {
      if existing.name == op.name {
        raise FrontendError(
          "duplicate operation '\{op.name}' in effect '\{name}'",
        )
      }
    }
    ops.push(op)
  }
  ({ name, ops, }, close)
}

///|
/// Parse one handler clause line of the form `op(bind0, bind1, ...) => body`
/// (body may span the rest of the clause block). Returns (op, binders, body,
/// next_index). The clause block is scanned from `start` up to the first
/// top-level `=>`.
fn parse_handler_clause(
  text : String,
  start : Int32,
) -> (String, Array[String], String, Int32) raise FrontendError {
  let (op, after_op) = read_word(text, start)
  if op == "" {
    raise FrontendError("handler clause without an operation name")
  }
  let open = skip_ws(text, after_op)
  if text.get(open) != Some(40) {
    raise FrontendError("expected '(' after handler clause operation '\{op}'")
  }
  // Find matching ')'.
  let mut depth = 0
  let mut i = open
  let mut close_paren = -1
  while i < text.length() {
    match text.get(i) {
      Some(40) => depth = depth + 1
      Some(41) => {
        depth = depth - 1
        if depth == 0 {
          close_paren = i
          break
        }
      }
      _ => ()
    }
    i = i + 1
  }
  if close_paren < 0 {
    raise FrontendError("unbalanced '(' in handler clause '\{op}'")
  }
  let binders_text = trim_str(sub_str(text, open + 1, close_paren))
  let binders : Array[String] = []
  if binders_text != "" {
    for part in split_top_commas(binders_text) {
      let name = trim_str(part)
      if name != "" {
        binders.push(name)
      }
    }
  }
  let arrow = skip_ws(text, close_paren + 1)
  if text.get(arrow) != Some(61) || text.get(arrow + 1) != Some(62) {
    raise FrontendError("expected '=>' in handler clause '\{op}'")
  }
  // The body runs until the next clause at depth 0, i.e. until a line
  // starting with an identifier followed by '(' and '=>' at brace depth
  // 0, or the end of the clause block. Since clauses are split by the
  // caller on `}` boundaries, here the body is the remainder of the
  // clause text (callers split clauses first).
  (
    op,
    binders,
    trim_str(sub_str(text, arrow + 2, text.length())),
    text.length(),
  )
}

///|
/// Split a handler clause block into individual clause texts at top-level
/// boundaries: a new clause begins when, at brace depth 0, a line starts
/// with an identifier followed by `(` ... `)` `=>`.
fn split_handler_clauses(block : String) -> Array[String] {
  let clauses : Array[String] = []
  let mut start = 0
  let mut depth = 0
  let mut i = 0
  let n = block.length()
  while i < n {
    match block.get(i) {
      Some(123) => depth = depth + 1
      Some(125) => depth = depth - 1
      Some(10) if depth == 0 => {
        // Look ahead: is the next non-space word followed by '('?
        let mut j = i + 1
        while j < n && is_space(block.get(j).unwrap_or(0).to_int()) {
          j = j + 1
        }
        if j < n && is_word_start(block.get(j).unwrap_or(0).to_int()) {
          let mut k = j
          while k < n && is_word_char(block.get(k).unwrap_or(0).to_int()) {
            k = k + 1
          }
          let mut m = k
          while m < n && is_space(block.get(m).unwrap_or(0).to_int()) {
            m = m + 1
          }
          if m < n && block.get(m) is Some(40) {
            let clause = trim_str(sub_str(block, start, i))
            if clause != "" {
              clauses.push(clause)
            }
            start = j
          }
        }
      }
      _ => ()
    }
    i = i + 1
  }
  let tail = trim_str(sub_str(block, start, n))
  if tail != "" {
    clauses.push(tail)
  }
  clauses
}

///|
/// Rewrite `handle { body } with Effect { clauses }` starting at keyword
/// `kw_start` (index of `handle`). Returns (rewritten_call, next_index).
/// The call shape is `__mb_handle(body, fn(bind0, ..., __cont_idx, __cont_val) => clause_body, ...)`
/// where the binder list of a clause is the *first* clause parameter and
/// the continuation names are appended last. The extractor turns the
/// first parameter name into the operation name via a separate marker:
/// each clause function is wrapped as `fn(__op_<op>, binders...) => body`
/// is not possible (the op is not a value), so instead the clause
/// function takes the op binders first and the continuation pair last;
/// the op name is recovered from the `__mb_clause_<op>` wrapper name.
fn rewrite_handle(
  source : String,
  kw_start : Int32,
) -> (String, Int32) raise FrontendError {
  let open_body = skip_ws(source, kw_start + 6)
  if source.get(open_body) != Some(123) {
    raise FrontendError(
      "expected '{' after 'handle', found code unit " +
        source.get(open_body).map(fn(u) { u.to_string() }).unwrap_or("EOF") +
        " (handle at index " + kw_start.to_string() + ")",
    )
  }
  let close_body = match_brace(source, open_body)
  let raw_body = trim_str(sub_str(source, open_body + 1, close_body - 1))
  // Recursively preprocess the body so nested `handle`s and
  // statement-position `raise`s inside it are rewritten too.
  let (nested_effects, body) = parse_effect_declarations(raw_body)
  if nested_effects.length() != 0 {
    raise FrontendError("effect declarations are only allowed at top level")
  }
  let (with_kw, after_with) = read_word(source, close_body)
  if with_kw != "with" {
    raise FrontendError(
      "expected 'with' after 'handle { ... }', got '\{with_kw}'",
    )
  }
  let (effect_name, after_effect) = read_word(source, after_with)
  if effect_name == "" {
    raise FrontendError("expected an effect name after 'handle { ... } with'")
  }
  let open_clauses = skip_ws(source, after_effect)
  if source.get(open_clauses) != Some(123) {
    raise FrontendError(
      "expected '{' after effect name '\{effect_name}' in 'handle ... with'",
    )
  }
  let close_clauses = match_brace(source, open_clauses)
  let clauses_block = sub_str(source, open_clauses + 1, close_clauses - 1)
  let clause_texts = split_handler_clauses(clauses_block)
  if clause_texts.length() == 0 {
    raise FrontendError("'handle ... with \{effect_name}' has no clauses")
  }
  let parts : Array[String] = ["{" + body + "}"]
  for clause_text in clause_texts {
    let (op, binders, raw_clause_body, _) = parse_handler_clause(clause_text, 0)
    let (nested_effects, clause_body) = parse_effect_declarations(
      raw_clause_body,
    )
    if nested_effects.length() != 0 {
      raise FrontendError("effect declarations are only allowed at top level")
    }
    let params : Array[String] = []
    for binder in binders {
      params.push(binder)
    }
    params.push("__cont_idx")
    params.push("__cont_val")
    let fn_params = join_str(params, ", ")
    parts.push("__mb_clause(\"\{op}\", fn(\{fn_params}) { \{clause_body} })")
  }
  (
    "__mb_handle(\"\{effect_name}\", " + join_str(parts, ", ") + ")",
    close_clauses,
  )
}

///| Check that `source` spells the given byte codes starting at `start`.
fn matches_word(source : String, start : Int32, codes : Array[Int]) -> Bool {
  let mut idx = 0
  while idx < codes.length() {
    match source.get(start + idx) {
      Some(c) if c.to_int() == codes[idx] => ()
      _ => return false
    }
    idx = idx + 1
  }
  true
}

///|
/// Main prepass driver: strip `effect` declarations (recording their
/// signatures) and rewrite `handle { ... } with E { ... }` into
/// `__mb_handle` calls. Returns (effects, rewritten_source).
fn parse_effect_declarations(
  source : String,
) -> (Array[SubEffect], String) raise FrontendError {
  let effects : Array[SubEffect] = []
  let out : Array[String] = []
  let mut i = 0
  let n = source.length()
  while i < n {
    // Compile-neutral attributes that the `@syntax` parser does
    // not accept in the positions core uses them: `#deprecated(...)`
    // before a declaration and `#trust_unsafe` between statements
    // in a test block. Both are accepted and ignored by
    // `check_attrs_accepted`, so strip such attribute lines here
    // (paren-balanced, string-aware) and let the declaration /
    // statement parse normally; `#cfg`, `#intrinsic`, `#external`
    // and the other semantic attributes are left untouched.
    if source.get(i) is Some(35) &&
      (matches_word(source, i + 1, [100, 101, 112, 114, 101, 99, 97, 116, 101, 100]) ||
        matches_word(source, i + 1, [116, 114, 117, 115, 116, 95, 117, 110, 115, 97, 102, 101])) {
      // Only at line start (modulo leading spaces/tabs): an
      // attribute mid-line is not one of these.
      let mut prev = i - 1
      while prev >= 0 &&
          (source.get(prev) is Some(32) || source.get(prev) is Some(9)) {
        prev = prev - 1
      }
      if prev < 0 || source.get(prev) is Some(10) {
        let mut j = i + 1
        while j < n && is_word_char(source.get(j).unwrap_or(0).to_int()) {
          j = j + 1
        }
        while j < n && (source.get(j) is Some(32) || source.get(j) is Some(9)) {
          j = j + 1
        }
        // End index just past the attribute: through the closing
        // paren when parenthesised, else through the line end.
        let mut k = j
        if source.get(j) is Some(40) {
          let mut depth = 0
          while k < n {
            match source.get(k) {
              Some(34) => {
                let mut m = k + 1
                while m < n {
                  match source.get(m) {
                    Some(92) => m = m + 2
                    Some(34) => {
                      m = m + 1
                      break
                    }
                    None => break
                    _ => m = m + 1
                  }
                }
                k = m
              }
              Some(40) => {
                depth = depth + 1
                k = k + 1
              }
              Some(41) => {
                depth = depth - 1
                k = k + 1
                if depth == 0 {
                  break
                }
              }
              None => break
              _ => k = k + 1
            }
          }
        }
        // Drop through the end of the line (and its newline).
        while k < n && !(source.get(k) is Some(10)) {
          k = k + 1
        }
        if k < n {
          k = k + 1
        }
        i = k
        continue
      }
    }
    match source.get(i) {
      Some(34) => {
        // Double-quoted string (escape-aware): copy verbatim.
        let mut j = i + 1
        while j < n {
          match source.get(j) {
            Some(92) => j = j + 2
            Some(34) => {
              j = j + 1
              break
            }
            None => break
            _ => j = j + 1
          }
        }
        out.push(sub_str(source, i, j))
        i = j
      }
      Some(47) if source.get(i + 1) is Some(47) => {
        let mut j = i
        while j < n && source.get(j) != Some(10) {
          j = j + 1
        }
        out.push(sub_str(source, i, j))
        i = j
      }
      Some(c) if is_word_start(c.to_int()) &&
        (i == 0 || !is_word_char(source.get(i - 1).unwrap_or(0).to_int())) => {
        let mut j = i
        while j < n && is_word_char(source.get(j).unwrap_or(0).to_int()) {
          j = j + 1
        }
        let word = sub_str(source, i, j)
        if word == "effect" {
          let (effect, next) = parse_effect_decl(source, i, j)
          for existing in effects {
            if existing.name == effect.name {
              raise FrontendError(
                "duplicate effect declaration '\{effect.name}'",
              )
            }
          }
          effects.push(effect)
          i = next
          continue
        }
        if word == "handle" {
          // `handle` is a reserved word in this prepass only when
          // it opens a handler expression (`handle { ... } with E
          // { ... }`). A plain identifier named `handle` (a
          // parameter or local variable, e.g. `handle : IoHandle`
          // or a bare `handle` value) is copied verbatim — and so
          // is a `for handle in ... { ... }` loop, whose next
          // non-space char is also `{`. Only a `{`-block whose
          // matching `}` is followed by the `with` keyword is a
          // handler.
          let after = skip_ws(source, j)
          if source.get(after) is Some(123) {
            let close = match_brace(source, after) catch {
              FrontendError(_) => -1
            }
            let (next_word, _) = read_word(source, close)
            if next_word == "with" {
              let (rewritten, next) = rewrite_handle(source, i)
              out.push(rewritten)
              i = next
              continue
            }
          }
          // Not a handler: fall through and copy the word verbatim.
          // (Do not call `rewrite_handle` here — a plain `handle`
          // identifier would raise "expected '{' after 'handle'".)
        }
        if word == "raise" {
          // Statement-position `raise E.op(args)` -> `let _ = E.op(args)`.
          // The parser only accepts `raise` as a lone expression, so the
          // rewrite normalises statement-position raises into the
          // bare-call form the extractor recognises. A `raise` after
          // `{` or `;` is a statement; a `raise` after `-> Type` is an
          // error-type annotation and is left alone.
          let mut prev = i - 1
          while prev >= 0 && is_space(source.get(prev).unwrap_or(0).to_int()) {
            prev = prev - 1
          }
          let at_statement = prev < 0 ||
            source.get(prev) is Some(123) ||
            source.get(prev) is Some(59) ||
            source.get(prev) is Some(10)
          // Only rewrite qualified `E.op(...)` calls; a bare `raise X`
          // is left for the extractor's diagnostic.
          let mut dot_scan = skip_ws(source, j)
          while dot_scan < source.length() &&
                is_word_char(source.get(dot_scan).unwrap_or(0).to_int()) {
            dot_scan = dot_scan + 1
          }
          let is_qualified = dot_scan < source.length() &&
            source.get(dot_scan) is Some(46)
          // Effect operations are raised on an effect type name, which
          // starts with an uppercase letter (`Ask.ask()`, `Console.println`).
          // A lowercase receiver is a value (`raise err.wrap_context(...)`,
          // `raise x.op(...)`): a real user raise, not an effect
          // operation, and the keyword must be preserved.
          let recv_start = skip_ws(source, j)
          let is_effect_receiver = recv_start < source.length() &&
            source.get(recv_start).unwrap_or(0).to_int() >= 65 &&
            source.get(recv_start).unwrap_or(0).to_int() <= 90
          if at_statement && is_qualified && is_effect_receiver {
            // A raise that is the last expression of its block (next
            // non-space char after the call is `}`) keeps the `raise`
            // form: the parser accepts a lone `raise` as the final
            // expression, and wrapping it in `let _` would discard
            // the operation's value and type the block as Unit.
            let mut after_op = skip_ws(source, dot_scan + 1)
            while after_op < source.length() &&
                  is_word_char(source.get(after_op).unwrap_or(0).to_int()) {
              after_op = after_op + 1
            }
            let mut after_call = skip_ws(source, after_op)
            if after_call < source.length() &&
              source.get(after_call) is Some(40) {
              after_call = match_paren(source, after_call)
            }
            let after_raise = skip_ws(source, after_call)
            // End of string counts as last: `rewrite_handle` strips the
            // body braces before recursing into the body text.
            let is_last = after_raise >= source.length() ||
              source.get(after_raise) is Some(125)
            if is_last {
              out.push(word)
              i = j
              continue
            }
            out.push("let _ = ")
            i = skip_ws(source, j)
            continue
          }
          if is_qualified && is_effect_receiver {
            // `let _ = raise E.op(args)` (or a similar `= raise ...`
            // position): drop the keyword so the bare call form
            // extracts as an effect call.
            out.push("")
            i = skip_ws(source, j)
            continue
          }
          out.push(word)
          i = j
          continue
        }
        out.push(word)
        i = j
      }
      _ => {
        out.push(sub_str(source, i, i + 1))
        i = i + 1
      }
    }
  }
  let joined = join_str(out, "")
  // TEMP DIAGNOSTIC: count #deprecated before/after for this call.
  {
    let mut cnt_in = 0
    let mut cnt_out = 0
    let mut q = 0
    while q + 11 <= source.length() {
      if sub_str(source, q, q + 11) == "#deprecated" {
        cnt_in += 1
        q += 11
      } else {
        q += 1
      }
    }
    q = 0
    while q + 11 <= joined.length() {
      if sub_str(joined, q, q + 11) == "#deprecated" {
        cnt_out += 1
        q += 11
      } else {
        q += 1
      }
    }
    if cnt_in != 0 || cnt_out != 0 {
      eprintln("DBG DEPR in=\{cnt_in} out=\{cnt_out} src_len=\{source.length()}")
    }
  }
  // TEMP DIAGNOSTIC: report any surviving #deprecated.
  {
    let mut idx = 0
    let mut limit = 0
    while idx < joined.length() && limit < 5 {
      limit += 1
      let mut found : Int = -1
      let mut q = idx
      while q + 11 <= joined.length() {
        if sub_str(joined, q, q + 11) == "#deprecated" {
          found = q
          break
        }
        q += 1
      }
      if found < 0 {
        break
      }
      let lo = if found > 80 { found - 80 } else { 0 }
      let hi = if found + 120 < joined.length() { found + 120 } else { joined.length() }
      eprintln("DBG SURVIVE at=\{found} lo=\{lo} hi=\{hi}")
      eprintln("DBG SURVIVE-CTX[\{sub_str(joined, lo, hi)}]")
      idx = found + 11
    }
  }
  (effects, joined)
}
