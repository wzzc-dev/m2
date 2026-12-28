///|
/// Single-parse recovery implementation for the extract layer
/// (item 489, discovery driver only).
///
/// `extract_program_recover_impl` is a mechanical copy of
/// `extract_program_with_prefix` in `ast.mbt`, with exactly three
/// kinds of change and nothing else:
///
/// 1. The file-level header (`parse_effect_declarations`,
///    `parse_impls`, `collect_import_ctx`) becomes `try/catch`: a
///    failure there yields `file_level_error` instead of raising.
/// 2. Every pre-pass and main-loop iteration over `impls` becomes a
///    per-declaration `try/catch`: a `FrontendError` is recorded
///    against that declaration (`recover_note`) and iteration
///    continues with the next declaration. `fold_const_decls` is
///    folded by retry (see `recover_fold_const_decls`), because one
///    bad `const` raises for the whole file.
/// 3. `continue` in the main loop was replaced by `done_one`
///    flags, and the return value is a `RecoverOutcome` instead of
///    the `(SubProgram, ExtractCtx)` pair.
///
/// The strict entry points in `ast.mbt` are untouched: they keep
/// first-error semantics exactly. This file only *discovers*
/// errors; it never fixes a family. The result is a best-effort
/// `SubProgram` over the declarations that extracted, which the
/// driver discards; only the recorded errors and counts matter.

///|
/// Mutable recovery state threaded through the copy of the strict
/// extractor. `errors` accumulates `(decl_index, raw_message)` in
/// discovery order; `file_level` is set when the file-level header
/// cannot be processed at all. `decl_indices` is populated by the
/// public wrapper after the run so spans/kinds can be resolved
/// outside this file.
pub struct RecoverState {
  /// `(decl_index, raw error message)` in discovery order.
  /// `decl_index == -1` marks a constant-table / initializer
  /// error that `fold_const_decls` retries could not attribute to
  /// a single declaration (see `recover_fold_const_decls`).
  errors : Array[(Int32, String)]
  /// `Some` when the file-level header failed.
  file_level : Ref[String?]
}

///|
fn recover_new_state() -> RecoverState {
  { errors: [], file_level: Ref(None), }
}

///|
/// Empty outcome for a file-level header failure; the driver only
/// reads `recovered_count`/`skipped_count` and the state, so the
/// program body is a placeholder.
fn recover_empty_outcome() -> RecoverOutcome {
  RecoverOutcome::{
    program: SubProgram::{
      funcs: [],
      effects: [],
      structs: [],
      enums: [],
      traits: [],
      impls: [],
      consts: [],
      tests: [],
    },
    recovered_count: 0,
    skipped_count: 0,
  }
}

///|
/// Result of a single-parse recovery run.
priv struct RecoverOutcome {
  /// Best-effort program over the declarations that extracted.
  /// The driver discards this; only counts and errors matter.
  program : SubProgram
  /// Number of declarations that extracted (main-loop arms that
  /// did not raise).
  recovered_count : Int32
  /// Number of declarations skipped because they raised.
  skipped_count : Int32
}

///|
/// Record one declaration-level error in discovery order.
fn recover_note(
  state : RecoverState,
  decl_index : Int32,
  message : String,
) -> Unit {
  state.errors.push((decl_index, message))
}

///|
/// Fold `raw_consts` one declaration at a time by retrying the
/// strict `fold_const_decls` over the surviving subset.
///
/// `fold_const_decls` is a whole-file fixed point: a single bad
/// `const` (non-foldable initializer, reference cycle) raises for
/// the whole set, so a per-declaration try/catch around it is
/// impossible. Instead, on failure we locate the offending
/// declaration from the error position (the initializer location
/// for non-foldable initializers, the declaration's own span
/// otherwise), record it once, drop it, and retry. Declarations
/// that depend on a dropped one then fail in turn and are dropped
/// the same way, so each declaration is reported at most once.
/// Returns the strict folder's output over the survivors; when
/// nothing folds cleanly, returns `[]` (the file is still
/// processed for its other declarations).
fn recover_fold_const_decls(
  raw_consts : Array[(SubConstDecl, @syntax.Expr)],
  ctx : ExtractCtx,
  recover : RecoverState,
  impls : Array[@syntax.Impl],
) -> Array[(SubConstDecl, @syntax.Expr?)] {
  let pending = raw_consts.copy()
  let mut result : Array[(SubConstDecl, @syntax.Expr?)] = []
  let mut done = false
  while !done {
    if pending.length() == 0 {
      done = true
    } else {
      try {
        result = fold_const_decls(pending, ctx)
        done = true
      } catch {
        FrontendError(message) => {
          let (line, _, _) = recover_parse_error(message)
          match recover_fold_drop_index(pending, impls, line) {
            Some(idx) => {
              recover_note(recover, idx, message)
              let _ = pending.remove(idx)
            }
            None => {
              // Unattributable (e.g. a cycle message naming the
              // constant without a usable position): drop the
              // first pending declaration, which is the one the
              // strict folder inspects first on a no-progress
              // pass, and keep going. The message is recorded
              // once against that declaration.
              recover_note(
                recover,
                recover_decl_index_for_const(pending[0], impls),
                message,
              )
              let _ = pending.remove(0)
            }
          }
        }
        e => {
          recover_note(recover, -1, Show::to_string(e))
          done = true
        }
      }
    }
  }
  result
}

///|
/// Find the pending const whose declaration span contains `line`
/// (in the rewritten text). `pending` entries are in source order;
/// the declaration's own `TopLetDef` span is located by matching
/// the constant's bare name in `impls`, falling back to the
/// initializer location.
fn recover_fold_drop_index(
  pending : Array[(SubConstDecl, @syntax.Expr)],
  impls : Array[@syntax.Impl],
  line : Int32,
) -> Int32? {
  if line <= 0 {
    return None
  }
  for i in 0..<pending.length() {
    let (_, expr) = pending[i]
    let loc = const_init_loc(expr)
    if line >= loc.start.lnum.to_int() && line <= loc.end.lnum.to_int() {
      return Some(i)
    }
  }
  None
}

///|
/// Index of the `TopLetDef` in `impls` for a pending constant,
/// matched by bare name; `-1` when not found.
fn recover_decl_index_for_const(
  pair : (SubConstDecl, @syntax.Expr),
  impls : Array[@syntax.Impl],
) -> Int {
  let (decl, _) = pair
  for i in 0..<impls.length() {
    match impls[i] {
      TopLetDef(binder~, ..) =>
        if binder.name == decl.name {
          return i
        }
      _ => ()
    }
  }
  -1
}

fn extract_program_recover_impl(
  source : String,
  target : String,
  import_sources : Map[String, String],
  imported_methods : Map[String, String],
  imported_trait_non_receiver : Map[String, Bool],
  recover : RecoverState,
) -> RecoverOutcome {
  try {
    let (effects, rewritten) = try {
    parse_effect_declarations(source)
  } catch {
    FrontendError(message) => {
      recover.file_level.val = Some(message)
      return recover_empty_outcome()
    }
    e => {
      recover.file_level.val = Some(Show::to_string(e))
      return recover_empty_outcome()
    }
  }
  let impls = try {
    parse_impls(rewritten)
  } catch {
    FrontendError(message) => {
      recover.file_level.val = Some(message)
      return recover_empty_outcome()
    }
    e => {
      recover.file_level.val = Some(Show::to_string(e))
      return recover_empty_outcome()
    }
  }
  let collected = try {
    collect_import_ctx(impls)
  } catch {
    FrontendError(message) => {
      recover.file_level.val = Some(message)
      return recover_empty_outcome()
    }
    e => {
      recover.file_level.val = Some(Show::to_string(e))
      return recover_empty_outcome()
    }
  }
  let mut recovered_count = 0
  let mut skipped_count = 0
  let local_funcs : Array[String] = []
  for impl_idx in 0..<impls.length() {
    let impl_ = impls[impl_idx]
    try {
      match impl_ {
        TopFuncDef(fun_decl~, ..) =>
          // A `#cfg`-excluded declaration is skipped everywhere, so
          // its name never enters the index either.
          if cfg_accepted(fun_decl.attrs, target) {
            local_funcs.push(fun_decl.name.name)
          }
        _ => ()
      }
    } catch {
      FrontendError(message) => recover_note(recover, impl_idx, message)
      e => recover_note(recover, impl_idx, Show::to_string(e))
    }
  }
  // Index `#intrinsic` declarations by `Type::method` spelling so
  // calls in that spelling resolve to the synthesized function
  // (see the `Method` arm of `Apply`). The internal name carries
  // the alias prefix when extracting an imported package.
  let intrinsic_methods : Map[String, String] = Map([])
  for impl_idx in 0..<impls.length() {
    let impl_ = impls[impl_idx]
    try {
      match impl_ {
        TopFuncDef(fun_decl~, ..) =>
          if cfg_accepted(fun_decl.attrs, target) {
            match intrinsic_attr_name_no_raise(fun_decl) {
              Some(_) =>
                match intrinsic_receiver_name_no_raise(fun_decl) {
                  Some(recv) =>
                    intrinsic_methods.set(
                      recv + "::" + fun_decl.name.name,
                      recv + "::" + fun_decl.name.name,
                    )
                  None => ()
                }
              None => ()
            }
          }
        _ => ()
      }
    } catch {
      FrontendError(message) => recover_note(recover, impl_idx, message)
      e => recover_note(recover, impl_idx, Show::to_string(e))
    }
  }
  // Index ordinary (non-`#intrinsic`) `Type::method` declarations
  // on builtin receivers by `Type::method` spelling, mirroring the
  // intrinsic index above: a qualified call `Type::method(args...)`
  // resolves to the extracted declaration (self as the first
  // argument) instead of hitting the `unsupported 'Type::method'`
  // fallback. Declarations whose receiver is not a supported
  // builtin are skipped here; `extract_fun` still rejects them.
  let builtin_methods : Map[String, String] = Map([])
  let builtin_method_arities : Map[String, Int32] = Map([])
  for impl_idx in 0..<impls.length() {
    let impl_ = impls[impl_idx]
    try {
      match impl_ {
        TopFuncDef(fun_decl~, ..) =>
          if cfg_accepted(fun_decl.attrs, target) {
            match intrinsic_attr_name_no_raise(fun_decl) {
              Some(_) => ()
              None =>
                match fun_decl.type_name {
                  Some(type_name) =>
                    match builtin_receiver_name(type_name) {
                      Some(recv) => {
                        // A qualified receiver (`@splitmix.RandomState`)
                        // indexes under its bare head (`RandomState`)
                        // like every local declaration, so dot calls
                        // find it through `builtin_receiver_of`; the
                        // declaration name stays the mangled
                        // `recv::method` spelling.
                        let internal_name = recv + "::" + fun_decl.name.name
                        let param_count = match fun_decl.decl_params {
                          Some(parameter_list) => parameter_list.length()
                          None => 0
                        }
                        builtin_methods.set(
                          builtin_receiver_key(recv) + "::" + fun_decl.name.name,
                          internal_name,
                        )
                        builtin_method_arities.set(
                          builtin_receiver_key(recv) + "::" + fun_decl.name.name,
                          param_count,
                        )
                        // `#as_free_fn(alias)` / `#alias(alias)` expose
                        // the same declaration under `Type::alias`;
                        // index those spellings too so qualified calls
                        // resolve instead of hitting the `unsupported`
                        // fallback.
                        for alias_ in free_fn_alias_names(fun_decl.attrs) {
                          let alias_key = builtin_receiver_key(recv) +
                            "::" +
                            alias_
                          builtin_methods.set(alias_key, internal_name)
                          builtin_method_arities.set(alias_key, param_count)
                        }
                      }
                      None => ()
                    }
                  None => ()
                }
            }
          }
        _ => ()
      }
    } catch {
      FrontendError(message) => recover_note(recover, impl_idx, message)
      e => recover_note(recover, impl_idx, Show::to_string(e))
    }
  }
  // An importing package's bodies may call a `Type::method` of a
  // direct import in the qualified spelling (`@json.Json::string`)
  // or take one as a function value (`@path.Path::resolve`); the
  // tables above only index this package's own declarations.
  // Scan each direct import's source at the syntax level (just
  // enough to see `TopFuncDef` signatures) and seed the importing
  // package's tables with the import's ordinary `Type::method`
  // declarations under their mangled names, so call sites and
  // bare references resolve exactly as if the declaration were
  // local. A package with no source (prelude/builtin) contributes
  // nothing. `check_program_with_imports` still extracts the
  // import fully and merges its `pub` declarations; this scan
  // only builds the name index, and a malformed declaration is
  // reported by the real extraction, not here.
  for imp in collected.imports {
    match import_sources.get(imp.path) {
      Some(imp_src) => {
        let (_, imp_rewritten) = parse_effect_declarations(imp_src)
        let imp_impls = parse_impls(imp_rewritten)
        for impl_ in imp_impls {
          match impl_ {
            TopFuncDef(fun_decl~, ..) =>
              if cfg_accepted(fun_decl.attrs, target) &&
                intrinsic_attr_name_no_raise(fun_decl) is None {
                match fun_decl.type_name {
                  Some(type_name) =>
                    match builtin_receiver_name(type_name) {
                      Some(recv) => {
                        // Bare-head key, as in the local pass: a
                        // qualified receiver indexes under its head.
                        // The declaration's own name keeps the full
                        // mangled receiver, like `extract_fun`.
                        let key = builtin_receiver_key(recv) +
                          "::" +
                          fun_decl.name.name
                        if !builtin_methods.contains(key) {
                          let internal_name = imported_name(
                            imp.alias_,
                            recv + "::" + fun_decl.name.name,
                          )
                          let param_count = match fun_decl.decl_params {
                            Some(parameter_list) => parameter_list.length()
                            None => 0
                          }
                          builtin_methods.set(key, internal_name)
                          builtin_method_arities.set(key, param_count)
                          for alias_ in free_fn_alias_names(fun_decl.attrs) {
                            let alias_key = builtin_receiver_key(recv) +
                              "::" +
                              alias_
                            if !builtin_methods.contains(alias_key) {
                              builtin_methods.set(alias_key, internal_name)
                              builtin_method_arities.set(alias_key, param_count)
                            }
                          }
                        }
                      }
                      None => ()
                    }
                  None => ()
                }
              }
            _ => ()
          }
        }
      }
      None => ()
    }
  }
  let ctx : ExtractCtx = {
    imports: collected.imports,
    usings: collected.usings,
    type_usings: collected.type_usings,
    name_prefix: None,
    bound_names: [],
    type_param_traits: Ref(Map([])),
    current_type_params: Ref([]),
    continue_init_names: Ref(None),
    const_table: Map([]),
    local_funcs,
    intrinsic_methods,
    builtin_methods,
    builtin_method_arities,
    imported_methods,
    type_aliases: Map([]),
    declared_types: [],
    abstract_aliases: Map([]),
    declared_traits: [],
    trait_method_arities: Map([]),
    trait_non_receiver_methods: Map([]),
    imported_trait_non_receiver,
    valtype_tuples: Map([]),
    tuple_structs: Map([]),
    opaque_types: Map([]),
    target,
  }
  // Package-local named types are collected before any alias is
  // registered so an alias target may name a `struct` / `enum` /
  // `suberror` declared anywhere in the source (in either order).
  // The effective internal name matches what `extract_type`
  // produces for a reference to the declaration (see
  // `prefix_named_type`).
  for impl_idx in 0..<impls.length() {
    let impl_ = impls[impl_idx]
    try {
      match impl_ {
        TopTypeDef(decl) =>
          if cfg_accepted(decl.attrs, target) {
            match decl.components {
              Record(..) | TupleStruct(_) | Variant(_) | Error(_) =>
                ctx.declared_types.push(decl_type_prefix(ctx) + decl.tycon)
              _ => ()
            }
          }
        TopTrait(decl) =>
          if cfg_accepted(decl.attrs, target) {
            ctx.declared_traits.push(decl_type_prefix(ctx) + decl.name.name)
            for method in decl.methods.to_array() {
              ctx.trait_method_arities.set(
                decl_type_prefix(ctx) + decl.name.name + "::" + method.name.name,
                method.params.length(),
              )
              ctx.trait_non_receiver_methods.set(
                decl_type_prefix(ctx) + decl.name.name + "::" + method.name.name,
                is_non_receiver_trait_method(method),
              )
            }
          }
        _ => ()
      }
    } catch {
      FrontendError(message) => recover_note(recover, impl_idx, message)
      e => recover_note(recover, impl_idx, Show::to_string(e))
    }
  }
  // Abstract-type aliases (`type Name` duplicating a real
  // declaration of the same name) are collected in a first pass
  // so a use may precede either declaration. The alias and the
  // real declaration share the effective internal name; the
  // table maps it to itself, marking the name as aliased so the
  // declaration-site guard can accept-and-ignore the `type`
  // spelling while `extract_type` resolves uses to the real
  // declaration.
  for impl_idx in 0..<impls.length() {
    let impl_ = impls[impl_idx]
    try {
      match impl_ {
        TopTypeDef(decl) =>
          if cfg_accepted(decl.attrs, target) && decl.params.length() == 0 {
            match decl.components {
              @syntax.Abstract => {
                let internal = decl_type_prefix(ctx) + decl.tycon
                if ctx.declared_types.contains(internal) {
                  ctx.abstract_aliases.set(internal, internal)
                }
              }
              _ => ()
            }
          }
        _ => ()
      }
    } catch {
      FrontendError(message) => recover_note(recover, impl_idx, message)
      e => recover_note(recover, impl_idx, Show::to_string(e))
    }
  }
  // `#external` abstract types (`#external priv type Name`) and
  // bare abstract types (`type Timestamp`, a foreign handle with no
  // layout) are collected in a first pass so stub signatures may
  // precede the declaration. Uses degrade to `TyOpaque`; the
  // declaration itself produces no type. Builtin abstract spellings
  // and the `UnsafeMaybeUninit` placeholder keep their own
  // accept-and-ignore arms, and an abstract alias of a real
  // declaration resolves through `ctx.abstract_aliases` instead.
  for impl_idx in 0..<impls.length() {
    let impl_ = impls[impl_idx]
    try {
      match impl_ {
        TopTypeDef(decl) =>
          if cfg_accepted(decl.attrs, target) && decl.params.length() == 0 {
            match decl.components {
              @syntax.Abstract =>
                if has_attr_named(decl.attrs, "external") ||
                  (
                    !is_builtin_abstract_type(decl.tycon) &&
                    !is_builtin_unsafe_maybe_uninit_decl(decl) &&
                    !ctx.abstract_aliases.contains(
                      decl_type_prefix(ctx) + decl.tycon,
                    )
                  ) {
                  ctx.opaque_types.set(decl_type_prefix(ctx) + decl.tycon, true)
                }
              _ => ()
            }
          }
        _ => ()
      }
    } catch {
      FrontendError(message) => recover_note(recover, impl_idx, message)
      e => recover_note(recover, impl_idx, Show::to_string(e))
    }
  }
  // `#valtype` tuple structs are collected in a first pass (like
  // type aliases) so a function may use one declared after it.
  // Each degrades to the plain `TyTuple` of its scalar fields;
  // `extract_type` consults `ctx.valtype_tuples` and construction /
  // destructuring desugar to the tuple forms.
  for impl_idx in 0..<impls.length() {
    let impl_ = impls[impl_idx]
    try {
      match impl_ {
        TopTypeDef(decl) =>
          if cfg_accepted(decl.attrs, target) &&
            is_valtype_tuple_struct_decl(decl) {
            register_valtype_tuple_struct(decl, ctx)
          }
        _ => ()
      }
    } catch {
      FrontendError(message) => recover_note(recover, impl_idx, message)
      e => recover_note(recover, impl_idx, Show::to_string(e))
    }
  }
  // Positional (tuple) struct declarations are collected in a
  // first pass so construction may precede the declaration: the
  // constructor site desugars `Name(args...)` to an `SStructLit`
  // only when the name is registered here. `#valtype` tuple structs
  // and the builtin single-field spellings keep their dedicated
  // handling and are not registered.
  for impl_idx in 0..<impls.length() {
    let impl_ = impls[impl_idx]
    try {
      match impl_ {
        TopTypeDef(decl) =>
          if cfg_accepted(decl.attrs, target) {
            match decl.components {
              TupleStruct(fields) =>
                if !is_valtype_tuple_struct_decl(decl) &&
                  !is_builtin_tuple_struct_decl(decl) {
                  ctx.tuple_structs.set(
                    decl_type_prefix(ctx) + decl.tycon,
                    fields.length(),
                  )
                }
              _ => ()
            }
          }
        _ => ()
      }
    } catch {
      FrontendError(message) => recover_note(recover, impl_idx, message)
      e => recover_note(recover, impl_idx, Show::to_string(e))
    }
  }
  // Type aliases are collected in a first pass (like constants) so
  // a function may use an alias declared after it. Each target is
  // extracted once with the alias's own parameters in scope, then
  // checked for undeclared parameter references and alias-name
  // clashes; `extract_type` expands uses by substitution.
  for impl_idx in 0..<impls.length() {
    let impl_ = impls[impl_idx]
    try {
      match impl_ {
        TopTypeDef(decl) =>
          if cfg_accepted(decl.attrs, target) {
            match decl.components {
              Alias(target_ty) => register_type_alias(decl, target_ty, ctx)
              _ => ()
            }
          }
        _ => ()
      }
    } catch {
      FrontendError(message) => recover_note(recover, impl_idx, message)
      e => recover_note(recover, impl_idx, Show::to_string(e))
    }
  }
  // Top-level constants are collected in a first pass (in source
  // order) so a function may reference a constant declared after it.
  // Initializers may reference other constants of the same package
  // (core `const` requires a constant expression, which includes
  // previously-or-later-declared `const`s), so first gather the
  // declarations without folding their initializers, then fold in
  // dependency order (`fold_const_decls` below).
  let raw_consts : Array[(SubConstDecl, @syntax.Expr)] = []
  for impl_idx in 0..<impls.length() {
    let impl_ = impls[impl_idx]
    try {
      match impl_ {
        TopLetDef(
          binder~,
          ty~,
          expr~,
          vis~,
          is_constant~,
          loc~,
          attrs~,
          is_declare~,
        ) =>
          if cfg_accepted(attrs, target) {
            check_attrs_accepted(attrs, "constant '\{binder.name}'", loc)
            raw_consts.push(
              (
                extract_const_decl_header(
                  binder, ty, vis, is_constant, is_declare, loc, expr, ctx,
                ),
                expr,
              ),
            )
          }
        _ => ()
      }
    } catch {
      FrontendError(message) => recover_note(recover, impl_idx, message)
      e => recover_note(recover, impl_idx, Show::to_string(e))
    }
  }
  let folded_pairs = recover_fold_const_decls(raw_consts, ctx, recover, impls)
  // The constant table maps each constant's effective internal name
  // (`<alias>__NAME` when extracted under a prefix, else the bare
  // name) to its declaration. `extract_expr` consults it to rewrite
  // bare and `@alias.NAME` references inside this package.
  let const_decls : Array[SubConstDecl] = []
  for pair in folded_pairs {
    try {
      let (decl, _) = pair
      const_decls.push(decl)
      ctx.const_table.set(decl.name, decl)
      match ctx.name_prefix {
        Some(alias_) => {
          let _ = ctx.const_table.set(
            decl.name.substring(start=alias_.length() + 2),
            decl,
          )
        }
        None => ()
      }
    } catch {
      FrontendError(message) => recover_note(recover, -1, message)
      e => recover_note(recover, -1, Show::to_string(e))
    }
  }
  // A declaration deferred for cross-package folding (its initializer
  // mentions an imported package's constant) carries its raw
  // initializer in `raw_init` and a placeholder value; record it in
  // the constant table too, so body references rewrite to the bare
  // name and fold against the deferred declaration once
  // `fold_deferred_consts` replaces it in the merged program.
  for decl in const_decls {
    match decl.raw_init {
      Some(_) => {
        ctx.const_table.set(decl.name, decl)
        match ctx.name_prefix {
          Some(alias_) => {
            let _ = ctx.const_table.set(
              decl.name.substring(start=alias_.length() + 2),
              decl,
            )
          }
          None => ()
        }
      }
      None => ()
    }
  }
  // Extract the initializers of degraded (non-foldable) `let`s now
  // that `const_table` is filled: `extract_expr` rewrites bare and
  // `@alias.NAME` references and resolves `using` bindings, and the
  // initializer may reference folded constants and other degraded
  // `let`s of this package (both are in the table by name).
  let extracted_consts : Array[SubConstDecl] = []
  for pair in folded_pairs {
    try {
      let (decl, raw_init) = pair
      match raw_init {
        Some(raw_expr) =>
          match decl.raw_init {
            Some(_) => extracted_consts.push(decl)
            None =>
              extracted_consts.push({
                ..decl,
                init: Some(extract_expr(raw_expr, ctx)),
              })
          }
        None => extracted_consts.push(decl)
      }
    } catch {
      FrontendError(message) => recover_note(recover, -1, message)
      e => recover_note(recover, -1, Show::to_string(e))
    }
  }
  let const_decls = extracted_consts
  let funcs : Array[SubFunc] = []
  let structs : Array[SubStruct] = []
  let enums : Array[SubEnum] = []
  let traits : Array[SubTrait] = []
  let impl_decls : Array[SubImpl] = []
  let tests : Array[SubTest] = []
  let mut impl_idx = 0
  while impl_idx < impls.length() {
    let impl_ = impls[impl_idx]
    impl_idx = impl_idx + 1
    let mut done_one = false
    let mut raised = false
    try {
      match impl_ {
        TopFuncDef(fun_decl~, decl_body~, where_clause~, loc~) => {
          // A `#cfg` predicate that does not hold for the current
          // target drops the whole declaration (body, indices and
          // all) before any other validation.
          if !cfg_accepted(fun_decl.attrs, target) {
            done_one = true
          }
          match where_clause {
            Some(where_loc) => {
              let _ = where_loc
              raise error_at(loc, "where clauses are not supported in the subset")
            }
            None => ()
          }
          match intrinsic_attr_name(fun_decl) {
            // `#intrinsic("%name")` declarations synthesize their body
            // from the A/B mapping table; the fallback body is never
            // extracted. Unknown and C-class names raise here, naming
            // the intrinsic.
            Some(intrinsic) =>
              funcs.push(extract_intrinsic_fun(fun_decl, intrinsic, loc, ctx))
            None => funcs.push(extract_fun(fun_decl, decl_body, loc, ctx))
          }
        }
        TopExpr(loc~, ..) =>
          raise error_at(
            loc, "top-level expressions are not supported in the subset",
          )
        // A `test` block is a `moon test` unit, not part of the
        // compiled program: the parser's `TopTest` has no expected
        // value, only a body expression (plus optional name/params).
        // `compile_ir*` ignores the collected tests — a source mixing
        // `fn` declarations with `test` blocks compiles exactly as if
        // the tests were absent (see `top_const_test.mbt`); only
        // `compile_test_main*` typechecks and lowers them (see
        // `test_runner.mbt`). Imported packages' tests are dropped
        // (they are not part of the imported surface, mirroring
        // `compile_ir_with_imports`). Parameterized and `async`
        // tests are rejected: only synchronous, parameterless tests
        // are supported.
        TopTest(expr~, name~, params~, is_async~, loc~, attrs~, ..) => {
          if !cfg_accepted(attrs, target) {
            done_one = true
          }
          match is_async {
            Some(async_loc) =>
              raise error_at(
                async_loc, "async tests are not supported in the subset",
              )
            None => ()
          }
          match params {
            Some(_) =>
              raise error_at(
                loc, "parameterized tests are not supported in the subset",
              )
            None => ()
          }
          check_attrs_accepted(attrs, "test", loc)
          // `#skip` marks the test as not to run; drop it entirely
          // (no emission, no runner entry) rather than executing it.
          if has_attr_named(attrs, "skip") {
            done_one = true
          }
          {
            let test_name = match name {
              Some((raw_name, _)) => Some(decode_string_literal(raw_name, loc))
              None => None
            }
            tests.push({ name: test_name, body: extract_expr(expr, ctx), })
          }
        }
        TopTypeDef(decl) =>
          if cfg_accepted(decl.attrs, target) {
            match decl.components {
              Record(..) => structs.push(extract_struct_decl(decl, ctx))
              // Tuple structs (`struct Name[T](fields...)` and
              // single-field newtypes) are extracted as structs with
              // fields named "0", "1", ... (#496). `#valtype` tuple
              // structs (degraded to plain tuples) and builtin tuple
              // structs (`UninitializedArray`, ...) keep their
              // dedicated accept-and-ignore arms below.
              TupleStruct(_) if !is_valtype_tuple_struct_decl(decl) &&
                !is_builtin_tuple_struct_decl(decl) =>
                structs.push(extract_struct_decl(decl, ctx))
              Variant(_) =>
                // The exact core spellings of the built-in `Option` /
                // `Result` enums are accepted and ignored: typecheck
                // registers those shapes itself (`builtin_option_decl`
                // / `builtin_result_decl`), so extracting them would
                // collide as a duplicate. Other shapes extract
                // ordinarily and keep the duplicate rejection.
                if is_builtin_enum_decl(decl) {
                  ()
                } else {
                  enums.push(extract_enum_decl(decl, ctx))
                }
              // A bare abstract type (`pub(all) type SourceLoc`,
              // `#builtin.valtype type ArrayView[T]`, ...) is the
              // spelling of a builtin type whose representation is a
              // dedicated `Ty` variant or a typecheck-synthesized
              // instantiation; the declaration itself carries no
              // layout, so it is accepted and ignored — names are
              // resolved through the `extract_type` builtin arms,
              // not through a declaration. `FuncRef[T]` is accepted
              // at the declaration level only (`extract_type` still
              // rejects uses of it, see its `FuncRef` arm). Any
              // other abstract type has no representation in the
              // subset.
              // The exact core spelling of the private placeholder
              // `priv type UnsafeMaybeUninit[_]` (core
              // `builtin/intrinsics.mbt`): accepted and ignored like
              // a builtin abstract spelling — it only ever names the
              // element type of the ignored `UninitializedArray`
              // tuple-struct declaration, so it carries no layout.
              // Other `priv type` / generic abstract spellings keep
              // the rejection.
              @syntax.Abstract if is_builtin_unsafe_maybe_uninit_decl(decl) => {
                if decl.is_declare {
                  raise error_at(
                    decl.loc,
                    "declared type '\{decl.tycon}' has no body in the subset",
                  )
                }
                check_attrs_accepted(decl.attrs, "type '\{decl.tycon}'", decl.loc)
              }
              // An abstract-type alias (`type Name` duplicating a
              // real declaration of the same package, registered in
              // the first pass above) is accepted and ignored: uses
              // resolve through `ctx.abstract_aliases` to the real
              // declaration, which is extracted on its own.
              @syntax.Abstract if ctx.abstract_aliases.contains(
                  decl_type_prefix(ctx) + decl.tycon,
                ) => {
                if decl.is_declare {
                  raise error_at(
                    decl.loc,
                    "declared type '\{decl.tycon}' has no body in the subset",
                  )
                }
                check_attrs_accepted(decl.attrs, "type '\{decl.tycon}'", decl.loc)
              }
              // An `#external` abstract type (a foreign handle,
              // registered in the first pass) is accepted and ignored:
              // uses resolve to `TyOpaque` and carry no layout.
              @syntax.Abstract if has_attr_named(decl.attrs, "external") => {
                if decl.is_declare {
                  raise error_at(
                    decl.loc,
                    "declared type '\{decl.tycon}' has no body in the subset",
                  )
                }
                check_attrs_accepted(decl.attrs, "type '\{decl.tycon}'", decl.loc)
              }
              // A bare abstract type (`type Timestamp`, a foreign
              // handle with no layout, registered in the first pass
              // as opaque) is accepted and ignored like `#external`:
              // uses resolve to `TyOpaque`.
              @syntax.Abstract if ctx.opaque_types.contains(
                  decl_type_prefix(ctx) + decl.tycon,
                ) => {
                if decl.is_declare {
                  raise error_at(
                    decl.loc,
                    "declared type '\{decl.tycon}' has no body in the subset",
                  )
                }
                check_attrs_accepted(decl.attrs, "type '\{decl.tycon}'", decl.loc)
              }
              @syntax.Abstract if is_builtin_abstract_type(decl.tycon) => {
                if decl.is_declare {
                  raise error_at(
                    decl.loc,
                    "declared type '\{decl.tycon}' has no body in the subset",
                  )
                }
                check_attrs_accepted(decl.attrs, "type '\{decl.tycon}'", decl.loc)
              }
              // A type alias (`type Tuple2[A, B] = (A, B)`) was
              // registered in the pre-pass above (`register_type_alias`);
              // the declaration itself produces no type, so it is
              // accepted and ignored here.
              Alias(_) => ()
              // A tuple struct whose name `extract_type` resolves
              // through a dedicated builtin arm (`UninitializedArray`,
              // the single-field tuple struct of
              // `uninitialized_array.mbt`) is accepted and ignored
              // exactly like a builtin `Abstract` spelling: the field
              // type is not extracted, names resolve through the
              // builtin arm. Other tuple structs have no
              // representation in the subset.
              TupleStruct(_) if is_builtin_tuple_struct_decl(decl) => {
                if decl.is_declare {
                  raise error_at(
                    decl.loc,
                    "declared type '\{decl.tycon}' has no body in the subset",
                  )
                }
                check_attrs_accepted(decl.attrs, "type '\{decl.tycon}'", decl.loc)
              }
              // A `#valtype` by-value tuple struct was registered in
              // the first pass (`register_valtype_tuple_struct`); the
              // declaration itself produces no type, so it is accepted
              // and ignored here. Uses degrade to the plain `TyTuple`
              // of its scalar fields.
              TupleStruct(_) if is_valtype_tuple_struct_decl(decl) => ()
              // The exact core spelling of the `Failure` suberror is
              // accepted and ignored: typecheck registers that shape
              // itself (`builtin_failure_decl`), so extracting it
              // would collide as a duplicate. Other `suberror`
              // declarations extract as ordinary enums
              // (`extract_enum_decl` handles `Error(EnumPayload)`):
              // their single-`String`-payload variants raise through
              // the `Failure` channel, and multi-variant shapes keep
              // the `SUserRaise` rejection at raise sites.
              Error(EnumPayload(_)) if is_builtin_suberror_decl(decl) =>
                check_attrs_accepted(
                  decl.attrs,
                  "suberror '\{decl.tycon}'",
                  decl.loc,
                )
              Error(EnumPayload(_)) => enums.push(extract_enum_decl(decl, ctx))
              _ =>
                raise error_at(
                  decl.loc,
                  "only 'struct' and 'enum' type declarations are supported in the subset, got '\{decl.tycon}'",
                )
            }
          }
        TopTrait(decl) =>
          if cfg_accepted(decl.attrs, target) {
            traits.push(extract_trait_decl(decl, ctx))
          }
        TopImpl(
          self_ty~,
          trait_~,
          method_name~,
          quantifiers~,
          method_quantifiers~,
          params~,
          ret_ty~,
          err_ty~,
          body~,
          loc~,
          attrs~,
          ..
        ) => {
          if !cfg_accepted(attrs, target) {
            done_one = true
          }
          check_attrs_accepted(attrs, "impl '\{method_name.name}'", loc)
          // An `impl Trait for Primitive with fn m(...) = "%name"` stub
          // is synthesized from the family table in
          // `extract_inline_prim_impl` (self type from the primitive
          // name, parameters/return type from the per-op table keyed
          // on trait + method). Non-`%` stubs keep `extract_impl`'s
          // rejection.
          match body {
            DeclStubs(stubs) =>
              match inline_prim_name(stubs) {
                Some(name) =>
                  impl_decls.push(
                    extract_inline_prim_impl(
                      self_ty~,
                      trait_~,
                      method_name~,
                      quantifiers,
                      method_quantifiers,
                      params~,
                      ret_ty~,
                      name,
                      loc,
                      ctx,
                    ),
                  )
                None =>
                  impl_decls.push(
                    extract_impl(
                      self_ty~,
                      trait_~,
                      method_name~,
                      quantifiers~,
                      method_quantifiers~,
                      params~,
                      ret_ty~,
                      err_ty~,
                      body~,
                      loc~,
                      ctx,
                    ),
                  )
              }
            _ =>
              impl_decls.push(
                extract_impl(
                  self_ty~,
                  trait_~,
                  method_name~,
                  quantifiers~,
                  method_quantifiers~,
                  params~,
                  ret_ty~,
                  err_ty~,
                  body~,
                  loc~,
                  ctx,
                ),
              )
          }
        }
        // Import/using declarations were consumed by
        // `collect_import_ctx` above; they contribute no AST node
        // of their own (qualified and `using`-bound calls are
        // rewritten during expression extraction).
        TopImport(..) => ()
        TopUsing(..) => ()
        // A bare `impl Trait for T` relation declaration carries no
        // method bodies; it only permits implementations, which live
        // in the `with` blocks extracted as `TopImpl`. Ignore it like
        // `TopImport`/`TopUsing` (no attribute check).
        TopImplRelation(..) => ()
        // `pub extend T with Trait::{m1, m2}` is a relation-only
        // promotion: it names methods already implemented elsewhere
        // (a `TopImpl` in another file of the package) and carries
        // no method bodies. The impls are extracted from their own
        // declarations, so the promotion itself contributes nothing
        // to the program; ignore it like `TopImplRelation`.
        TopExtend(..) => ()
        // Top-level constants were collected in the first pass above.
        TopLetDef(..) => ()
        _ =>
          raise FrontendError("unsupported top-level declaration in the subset")
      }
    } catch {
      FrontendError(message) => {
        recover_note(recover, impl_idx - 1, message)
        skipped_count = skipped_count + 1
        raised = true
      }
      e => {
        recover_note(recover, impl_idx - 1, Show::to_string(e))
        skipped_count = skipped_count + 1
        raised = true
      }
    }
    if !done_one && !raised {
      recovered_count = recovered_count + 1
    }
  }
    RecoverOutcome::{
      program: SubProgram::{
        funcs,
        effects,
        structs,
        enums,
        traits,
        impls: impl_decls,
        consts: const_decls,
        tests,
      },
      recovered_count,
      skipped_count,
    }
  } catch {
    FrontendError(message) => {
      recover_note(recover, -1, message)
      recover_empty_outcome()
    }
    e => {
      recover_note(recover, -1, Show::to_string(e))
      recover_empty_outcome()
    }
  }
}
