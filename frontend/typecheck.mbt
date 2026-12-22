///|
/// Result type of a checked expression. `ResNever` marks expressions that
/// always terminate via `return`. `ResArray(elem)` / `ResString` are heap
/// objects represented by `ptr` in IR; `ResFn` is a closure object, also
/// a `ptr`. After monomorphization no `ResTy` mentions a type variable.
priv enum ResTy {
  ResInt
  ResBool
  ResUnit
  ResNever
  ResArray(ResTy)
  ResString
  ResFn(Array[ResTy], ResTy)
  /// A `struct` heap object (named type, see `object-model-design.md`).
  ResStruct(String)
  /// An `enum` heap object (named type, see `object-model-design.md`).
  ResEnum(String)
}

///|
priv struct TypedMatchCase {
  pattern : SubPattern
  body : TypedExpr
}

///|
priv enum TeKind {
  TEIntLit(Int32)
  TEBoolLit(Bool)
  TEUnitLit
  TEVar(String)
  TECall(String, Array[TypedExpr])
  TEBin(String, TypedExpr, TypedExpr)
  TEUn(String, TypedExpr)
  TELet(String, TypedExpr, TypedExpr)
  TELetDiscard(TypedExpr, TypedExpr)
  TEIf(TypedExpr, TypedExpr, TypedExpr?)
  TEMatch(TypedExpr, Array[TypedMatchCase])
  TEReturn(TypedExpr?)
  TESeq(Array[TypedExpr], TypedExpr)
  TEWhile(TypedExpr, TypedExpr, String?)
  TEFor(String, TypedExpr, TypedExpr?, TypedExpr, TypedExpr, String?)
  TEForEach(String, TypedExpr, TypedExpr, TypedExpr, String?, Bool, Bool)
  TELetMut(String, TypedExpr, TypedExpr)
  TEAssign(String, TypedExpr, String?)
  TEBreak(String?)
  TEContinue(String?)
  TELabelledBlock(String, TypedExpr)
  TEStringLit(Array[Int])
  TEArrayLit(Array[TypedExpr])
  TEIndexGet(TypedExpr, TypedExpr)
  TEIndexSet(TypedExpr, TypedExpr, TypedExpr, String?)
  TELength(TypedExpr)
  /// `xs.push(v)` — requires `xs` to be a `let mut` binding of the
  /// same element type as `v`; result is Unit.
  TEPush(String, TypedExpr)
  /// `xs.append(other)` — requires `xs` to be a `let mut` binding
  /// whose element type matches `other`; result is Unit.
  TEAppend(String, TypedExpr)
  /// `xs.map(f)` — `f : (T) -> U` closure value; result Array[U].
  TEMap(TypedExpr, TypedExpr)
  /// `xs.filter(f)` — `f : (T) -> Bool` closure value; result Array[T].
  TEFilter(TypedExpr, TypedExpr)
  /// `x.to_string()` — Int/Bool/String -> String.
  TETostring(TypedExpr)
  /// `println(x)` / `print(x)` — Int/Bool/String -> Unit.
  TEPrint(TypedExpr, Bool)
  /// `parse_int(s)` — String -> Int.
  TEParseInt(TypedExpr)
  TEForEachArray(String, TypedExpr, TypedExpr, String?)
  /// A closure literal with its captured variables already resolved
  /// (name + type + mutable flag, in first-use order).
  TEClosure(Array[(String, Ty)], Ty, TypedExpr, Array[(String, Ty, Bool)])
  /// Call through a function value. The callee is evaluated first, then
  /// the arguments; the result type is the callee's return type.
  TECallExpr(TypedExpr, Array[TypedExpr])
  /// Effect operation call `Effect.op(args)`. `ret` is the declared
  /// operation return type. The first field of `args` is the operation
  /// argument value (for the one-argument operations of this subset).
  TEEffectCall(String, String, Array[TypedExpr], ResTy)
  /// `handle { body } with Effect { clauses }`. Each clause is lowered
  /// as a closure whose parameters are the operation binders and whose
  /// return type is the operation's return type; `resume(v)` inside a
  /// clause body is a `return v` from that closure function.
  TEHandle(TypedExpr, String, Array[TypedExpr])
  /// `resume(value)` / `resume()` inside a handler clause body.
  TEResume(TypedExpr?)
  /// `T::{ field: expr, ... }` struct literal; `fields` are in
  /// declaration order with checked types.
  TEStructLit(String, Array[(String, TypedExpr)])
  /// `x.field` struct field read.
  TEField(TypedExpr, String, String)
  /// `x.field = v` / `x.field op= v`.
  TEFieldSet(TypedExpr, String, TypedExpr, String?)
  /// `Variant(args...)` enum construction; the enum type name is
  /// resolved at typecheck from the variant table.
  TEEnumConstr(String, String, Array[TypedExpr])
  /// `x.method(args...)` trait method call, resolved to the impl
  /// function `impl_<Trait>_<Type>_<method>`.
  TEImplCall(String, TypedExpr, Array[TypedExpr])
}

///|
priv struct TypedExpr {
  kind : TeKind
  ty : ResTy
}

///|
/// A function's signature as collected for call checking. `params` and
/// `ret` may mention `TyVar`s for generic functions; `type_params` lists
/// the declared variables in declaration order.
priv struct FuncSig {
  type_params : Array[String]
  /// Trait constraints `(type parameter, trait name)`.
  constraints : Array[(String, String)]
  params : Array[Ty]
  ret : Ty
}

///|
priv struct TypedFunc {
  name : String
  params : Array[(String, Ty)]
  ret : Ty
  body : TypedExpr
}

///|
priv struct TypedProgram {
  funcs : Array[TypedFunc]
  effects : Array[SubEffect]
  structs : Array[SubStruct]
  enums : Array[SubEnum]
}

///|
fn ty_name(ty : Ty) -> String {
  match ty {
    TyInt => "Int"
    TyBool => "Bool"
    TyUnit => "Unit"
    TyArray(elem) => "Array[\{ty_name(elem)}]"
    TyString => "String"
    TyVar(name) => name
    TyStruct(name) => name
    TyEnum(name) => name
    TyNamed(name) => name
    TyFn(params, ret) => {
      let names : Array[String] = []
      for param in params {
        names.push(ty_name(param))
      }
      "(\{names}) -> \{ty_name(ret)}"
    }
  }
}

///|
fn res_name(ty : ResTy) -> String {
  match ty {
    ResInt => "Int"
    ResBool => "Bool"
    ResUnit => "Unit"
    ResNever => "Never"
    ResArray(elem) => "Array[\{res_name(elem)}]"
    ResString => "String"
    ResStruct(name) => name
    ResEnum(name) => name
    ResFn(params, ret) => {
      let names : Array[String] = []
      for param in params {
        names.push(res_name(param))
      }
      "(\{names}) -> \{res_name(ret)}"
    }
  }
}

///|
fn ty_to_res(ty : Ty) -> ResTy raise FrontendError {
  match ty {
    TyInt => ResInt
    TyBool => ResBool
    TyUnit => ResUnit
    TyArray(elem) => ResArray(ty_to_res(elem))
    TyString => ResString
    TyStruct(name) => ResStruct(name)
    TyEnum(name) => ResEnum(name)
    TyNamed(name) =>
      raise FrontendError("unresolved named type '\{name}': declaration was not resolved")
    TyVar(name) =>
      raise FrontendError("unresolved type parameter '\{name}': generic function was not instantiated")
    TyFn(params, ret) => {
      let converted : Array[ResTy] = []
      for param in params {
        converted.push(ty_to_res(param))
      }
      ResFn(converted, ty_to_res(ret))
    }
  }
}

///|
fn res_to_ty(ty : ResTy) -> Ty raise FrontendError {
  match ty {
    ResInt => TyInt
    ResBool => TyBool
    ResUnit => TyUnit
    ResArray(elem) => TyArray(res_to_ty(elem))
    ResString => TyString
    ResStruct(name) => TyStruct(name)
    ResEnum(name) => TyEnum(name)
    ResFn(params, ret) => {
      let converted : Array[Ty] = []
      for param in params {
        converted.push(res_to_ty(param))
      }
      TyFn(converted, res_to_ty(ret))
    }
    ResNever =>
      raise FrontendError("internal typecheck error: Never cannot be bound as a value")
  }
}

///|
fn res_eq(a : ResTy, b : ResTy) -> Bool {
  match a {
    ResInt => match b { ResInt => true; _ => false }
    ResBool => match b { ResBool => true; _ => false }
    ResUnit => match b { ResUnit => true; _ => false }
    ResNever => match b { ResNever => true; _ => false }
    ResArray(elem) =>
      match b {
        ResArray(other) => res_eq(elem, other)
        _ => false
      }
    ResString => match b { ResString => true; _ => false }
    ResStruct(name) =>
      match b {
        ResStruct(other) => name == other
        _ => false
      }
    ResEnum(name) =>
      match b {
        ResEnum(other) => name == other
        _ => false
      }
    ResFn(params, ret) =>
      match b {
        ResFn(other_params, other_ret) => {
          if params.length() != other_params.length() {
            false
          } else {
            let mut equal = res_eq(ret, other_ret)
            let mut i = 0
            while i < params.length() && equal {
              equal = res_eq(params[i], other_params[i])
              i = i + 1
            }
            equal
          }
        }
        _ => false
      }
  }
}

///|
fn ty_eq(a : Ty, b : Ty) -> Bool {
  match a {
    TyInt => match b { TyInt => true; _ => false }
    TyBool => match b { TyBool => true; _ => false }
    TyUnit => match b { TyUnit => true; _ => false }
    TyArray(elem) =>
      match b {
        TyArray(other) => ty_eq(elem, other)
        _ => false
      }
    TyString => match b { TyString => true; _ => false }
    TyStruct(name) =>
      match b {
        TyStruct(other) => name == other
        _ => false
      }
    TyEnum(name) =>
      match b {
        TyEnum(other) => name == other
        _ => false
      }
    TyNamed(name) =>
      match b {
        TyNamed(other) => name == other
        _ => false
      }
    TyVar(name) =>
      match b {
        TyVar(other) => name == other
        _ => false
      }
    TyFn(params, ret) =>
      match b {
        TyFn(other_params, other_ret) => {
          if params.length() != other_params.length() {
            false
          } else {
            let mut equal = ty_eq(ret, other_ret)
            let mut i = 0
            while i < params.length() && equal {
              equal = ty_eq(params[i], other_params[i])
              i = i + 1
            }
            equal
          }
        }
        _ => false
      }
  }
}

///|
/// Resolve a `TyNamed` against the program's struct/enum declarations.
/// The `Ty` returned is `TyStruct`/`TyEnum`; other types pass through.
/// Undeclared names are errors.
fn resolve_named_ty(
  ty : Ty,
  structs : Map[String, SubStruct],
  enums : Map[String, SubEnum],
) -> Ty raise FrontendError {
  match ty {
    TyNamed(name) => {
      if structs.contains(name) {
        TyStruct(name)
      } else if enums.contains(name) {
        TyEnum(name)
      } else {
        raise FrontendError("unknown type '\{name}' (no struct or enum declaration)")
      }
    }
    TyArray(elem) => TyArray(resolve_named_ty(elem, structs, enums))
    TyFn(params, ret) => {
      let resolved : Array[Ty] = []
      for param in params {
        resolved.push(resolve_named_ty(param, structs, enums))
      }
      TyFn(resolved, resolve_named_ty(ret, structs, enums))
    }
    _ => ty
  }
}

/// Does `ty` mention any type variable?
fn ty_contains_var(ty : Ty) -> Bool {
  match ty {
    TyVar(_) => true
    TyArray(elem) => ty_contains_var(elem)
    TyFn(params, ret) => {
      if ty_contains_var(ret) {
        true
      } else {
        for param in params {
          if ty_contains_var(param) {
            return true
          }
        }
        false
      }
    }
    _ => false
  }
}

///|
/// Unify a pattern type (which may contain `TyVar`s) with a concrete
/// actual type, recording `name -> actual` into `bindings`. A `TyVar`
/// already bound must agree; a second distinct binding is an error.
fn unify_ty(pattern : Ty, actual : Ty, bindings : Map[String, Ty], context : String) -> Unit raise FrontendError {
  match pattern {
    TyVar(name) => {
      match bindings.get(name) {
        Some(bound) => {
          if !ty_eq(bound, actual) {
            raise FrontendError(
              "\{context}: type parameter '\{name}' is already bound to \{ty_name(bound)}, cannot also be \{ty_name(actual)}",
            )
          }
        }
        None => bindings.set(name, actual)
      }
    }
    TyArray(elem) =>
      match actual {
        TyArray(other) => unify_ty(elem, other, bindings, context)
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    TyFn(params, ret) =>
      match actual {
        TyFn(other_params, other_ret) => {
          if params.length() != other_params.length() {
            raise FrontendError(
              "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
            )
          }
          let mut i = 0
          while i < params.length() {
            unify_ty(params[i], other_params[i], bindings, context)
            i = i + 1
          }
          unify_ty(ret, other_ret, bindings, context)
        }
        _ =>
          raise FrontendError(
            "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
          )
      }
    _ => {
      if !ty_eq(pattern, actual) {
        raise FrontendError(
          "\{context}: expected \{ty_name(pattern)}, found \{ty_name(actual)}",
        )
      }
    }
  }
}

///|
/// Check that every type parameter of `sig` was bound during inference.
fn require_all_bound(sig : FuncSig, bindings : Map[String, Ty], name : String) -> Unit raise FrontendError {
  for type_param in sig.type_params {
    if !bindings.contains(type_param) {
      raise FrontendError(
        "cannot infer type parameter '\{type_param}' of function '\{name}': no argument determines it",
      )
    }
  }
}

///|
fn instantiate(sig : FuncSig, bindings : Map[String, Ty], name : String) -> FuncSig raise FrontendError {
  require_all_bound(sig, bindings, name)
  let values : Array[Ty] = []
  for type_param in sig.type_params {
    values.push(bindings.get(type_param).unwrap())
  }
  let params : Array[Ty] = []
  for param in sig.params {
    params.push(subst_ty(param, sig.type_params, values))
  }
  { type_params: [], constraints: [], params, ret: subst_ty(sig.ret, sig.type_params, values) }
}

///|
/// The set of `impl` methods registered for a concrete self type: for
/// each trait, the methods with an impl for this type. A trait
/// constraint `T : Trait` on a generic call is satisfied when the
/// concrete type of `T` has at least one impl of `Trait` (the subset
/// has no `impl Trait for T` relation declarations and no
/// multi-method requirement tracking; each impl method is registered
/// independently, mirroring `impl_key` lookups at call sites).
fn type_has_trait_impl(ctx : CheckCtx, concrete : Ty, trait_name : String) -> Bool {
  match concrete {
    TyStruct(name) | TyEnum(name) => {
      // Any impl of this trait for this type satisfies the constraint;
      // the impl table is keyed by (self type, method), so probe one
      // method of the trait (the subset requires at least one method
      // per impl, and every method of a trait has its own impl entry
      // when the trait is fully implemented).
      match ctx.traits.get(trait_name) {
        Some(trait_decl) => {
          for method in trait_decl.methods {
            if ctx.impls.contains(impl_key(name, method.name)) {
              return true
            }
          }
          false
        }
        None => false
      }
    }
    _ => false
  }
}

///|
/// Verify that every trait constraint of a generic function holds for
/// the concrete bindings inferred at a call site.
/// Reject function types (and unbound type variables) in struct field
/// and enum variant argument positions; all other heap/scalar types
/// are allowed once named types resolve.
fn check_heap_field_type(
  ty : Ty,
  structs : Map[String, SubStruct],
  enums : Map[String, SubEnum],
  context : String,
) -> Unit raise FrontendError {
  match ty {
    TyFn(_, _) =>
      raise FrontendError(
        "\{context} has a function type, which is not supported in struct fields / enum variant arguments in the subset",
      )
    TyVar(name) =>
      raise FrontendError(
        "\{context} mentions unbound type parameter '\{name}' in the subset",
      )
    TyNamed(name) => {
      if !structs.contains(name) && !enums.contains(name) {
        raise FrontendError("unknown type '\{name}' (no struct or enum declaration)")
      }
    }
    TyArray(elem) => check_heap_field_type(elem, structs, enums, context)
    _ => ()
  }
}

fn check_constraints(
  constraints : Array[(String, String)],
  bindings : Map[String, Ty],
  name : String,
  ctx : CheckCtx,
) -> Unit raise FrontendError {
  for (param, trait_name) in constraints {
    if !ctx.traits.contains(trait_name) {
      raise FrontendError(
        "function '\{name}' has a constraint on type parameter '\{param}' requiring unknown trait '\{trait_name}'",
      )
    }
    let concrete = match bindings.get(param) {
      Some(ty) => ty
      None =>
        raise FrontendError(
          "cannot infer type parameter '\{param}' of function '\{name}': no argument determines it",
        )
    }
    if !type_has_trait_impl(ctx, concrete, trait_name) {
      raise FrontendError(
        "type '\{ty_name(concrete)}' does not implement trait '\{trait_name}' required by type parameter '\{param}' of function '\{name}'",
      )
    }
  }
}

///|
/// Instantiate a generic function and require its (instantiated)
/// parameters and return type to be concrete (no `TyVar` left).
fn instantiate_concrete(sig : FuncSig, bindings : Map[String, Ty], name : String) -> FuncSig raise FrontendError {
  let instantiated = instantiate(sig, bindings, name)
  for param in instantiated.params {
    if ty_contains_var(param) {
      raise FrontendError(
        "function '\{name}' has an unconstrained type parameter in a parameter type",
      )
    }
  }
  if ty_contains_var(instantiated.ret) {
    raise FrontendError(
      "function '\{name}' has an unconstrained type parameter in its return type",
    )
  }
  instantiated
}

///|
fn expect_strict(actual : ResTy, expected : Ty, context : String) -> Unit raise FrontendError {
  match actual {
    ResNever =>
      raise FrontendError(
        "\{context}: expected \{ty_name(expected)}, but the expression never returns (it always returns)",
      )
    _ => ()
  }
  if !res_eq(actual, ty_to_res(expected)) {
    raise FrontendError(
      "\{context}: expected \{ty_name(expected)}, found \{res_name(actual)}",
    )
  }
}

///|
fn expect_res(actual : ResTy, expected : ResTy, context : String) -> Unit raise FrontendError {
  match actual {
    ResNever =>
      raise FrontendError(
        "\{context}: expected \{res_name(expected)}, but the expression never returns (it always returns)",
      )
    _ => ()
  }
  if !res_eq(actual, expected) {
    raise FrontendError(
      "\{context}: expected \{res_name(expected)}, found \{res_name(actual)}",
    )
  }
}

///|
fn expect_bindable(actual : ResTy, context : String) -> Unit raise FrontendError {
  match actual {
    ResNever =>
      raise FrontendError(
        "\{context}: cannot bind or discard an expression that never returns",
      )
    _ => ()
  }
}

///|
fn expect_loose(actual : ResTy, expected : Ty, context : String) -> Unit raise FrontendError {
  match actual {
    ResNever => ()
    _ => {
      if !res_eq(actual, ty_to_res(expected)) {
        raise FrontendError(
          "\{context}: expected \{ty_name(expected)}, found \{res_name(actual)}",
        )
      }
    }
  }
}

///|
fn loose_unify(a : ResTy, b : ResTy, context : String) -> ResTy raise FrontendError {
  match a {
    ResNever => b
    _ =>
      match b {
        ResNever => a
        _ => {
          if res_eq(a, b) {
            a
          } else {
            raise FrontendError(
              "\{context}: branches have incompatible types \{res_name(a)} and \{res_name(b)}",
            )
          }
        }
      }
  }
}

///|
fn mk(kind : TeKind, ty : ResTy) -> TypedExpr {
  { kind, ty }
}

///|
/// Whether `ty` is a heap-object type managed by the reference-counting
/// runtime (`String` / `Array[...]`). Closure values are heap objects too,
/// but their raw environment blocks have no header, so they are not
/// incref/decref'd; only this set participates in drop.
fn is_counted_ty(ty : ResTy) -> Bool {
  match ty {
    ResString | ResArray(_) | ResStruct(_) | ResEnum(_) => true
    _ => false
  }
}

///|
fn require_int(actual : ResTy, op : String) -> Unit raise FrontendError {
  expect_strict(actual, TyInt, "operand of '\{op}'")
}

///|
/// Element type of the `let mut` array binding `name`, for the
/// in-place `push`/`append` methods. `mut_env` only tracks bindings
/// whose alloca slot exists, so a missing entry means the receiver
/// is not a `let mut` array variable.
fn mut_array_elem_ty(name : String, mut_env : Map[String, Ty], verb : String) -> ResTy raise FrontendError {
  match mut_env.get(name) {
    Some(ty) => {
      match ty {
        TyArray(elem) => ty_to_res(elem)
        _ =>
          raise FrontendError(
            "'.\{verb}()' receiver '\{name}' must be an Array in the subset, found \{ty_name(ty)}",
          )
      }
    }
    None =>
      raise FrontendError(
        "'.\{verb}()' receiver '\{name}' must be a 'let mut' variable in the subset",
      )
  }
}

///|
fn require_bool(actual : ResTy, op : String) -> Unit raise FrontendError {
  expect_strict(actual, TyBool, "operand of '\{op}'")
}

///|
/// Whether a `let mut` variable is currently mutable (present in
/// `mut_env`) and therefore capturable by a closure by reference.
fn is_mutable_var(name : String, mut_env : Map[String, Ty]) -> Bool {
  mut_env.contains(name)
}

///|
/// A loop currently being checked, innermost last. `label` is the loop's
/// label (None for unlabelled loops); `break`/`continue` resolve against
/// this stack so labelled jumps can skip nested loops.
priv struct LoopCtx {
  label : String?
}

/// Resolve a `break`/`continue` against the enclosing-loop stack.
/// Unlabelled jumps target the innermost loop; a label must match an
/// enclosing loop (searched innermost-first, so inner shadowing wins).
fn resolve_loop_target(label : String?, loops : Array[LoopCtx], keyword : String) -> Unit raise FrontendError {
  match label {
    None => {
      if loops.length() == 0 {
        raise FrontendError(
          "'\{keyword}' outside a loop is not supported in the subset",
        )
      }
    }
    Some(name) => {
      let mut found = false
      for target in loops {
        match target.label {
          Some(l) => {
            if l == name {
              found = true
            }
          }
          None => ()
        }
      }
      if !found {
        raise FrontendError(
          "'\{keyword}' label '\{name}' does not match any enclosing loop in the subset",
        )
      }
    }
  }
}

/// Find an operation declaration inside an effect.
fn find_effect_op(effect : SubEffect, op : String) -> SubEffectOp? {
  for candidate in effect.ops {
    if candidate.name == op {
      return Some(candidate)
    }
  }
  None
}

///|
/// Program-level declaration tables shared by every 
/// call: struct/enum declarations (by name), trait methods (by
/// trait), and impls indexed by (self type, method name).
priv struct CheckCtx {
  structs : Map[String, SubStruct]
  enums : Map[String, SubEnum]
  traits : Map[String, SubTrait]
  /// (self type name, method) -> impl declaration.
  impls : Map[String, SubImpl]
  /// Generic impls (method-level `fn [A, ...]`) by lowered impl
  /// function name; instantiated lazily at method call sites.
  generic_impls : Map[String, SubImpl]
  /// Instantiation requests for generic impls, recorded by method
  /// call sites: `(impl function name, concrete type arguments)`.
  /// Mutable through the shared Map/Array references.
  impl_records : Array[(String, Array[Ty])]
  /// Deduplication keys for `impl_records`.
  impl_seen : Map[String, Bool]
  /// All enum declarations, for finding a variant by bare name.
  enum_decls : Array[SubEnum]
}

fn impl_key(self_name : String, method : String) -> String {
  self_name + "::" + method
}

fn find_variant(enum_decl : SubEnum, name : String) -> SubVariant? {
  for variant in enum_decl.variants {
    if variant.name == name {
      return Some(variant)
    }
  }
  None
}

fn find_struct_field(decl : SubStruct, name : String) -> SubStructField? {
  for field in decl.fields {
    if field.name == name {
      return Some(field)
    }
  }
  None
}

fn find_trait_method(trait_decl : SubTrait, name : String) -> SubTraitMethod? {
  for method in trait_decl.methods {
    if method.name == name {
      return Some(method)
    }
  }
  None
}

/// Validate one argument pattern of a constructor pattern against
/// the corresponding variant argument type. Only wildcard, binding
/// and nested constructor patterns are supported; literal patterns
/// are rejected (enum variant payloads are Int/Bool in this subset,
/// so a literal test would need an equality branch per argument).
fn check_constr_arg_pattern(pat : SubPattern, expected : Ty, ctx : CheckCtx) -> Unit raise FrontendError {
  match pat {
    SPWild | SPBind(_) => ()
    SPConstr(variant, arg_pats) => {
      match expected {
        TyEnum(enum_name) => {
          let decl = match ctx.enums.get(enum_name) {
            Some(decl) => decl
            None => raise FrontendError("internal typecheck error: unknown enum '\{enum_name}'")
          }
          let variant_decl = match find_variant(decl, variant) {
            Some(decl) => decl
            None => raise FrontendError("unknown variant '\{variant}' of enum '\{enum_name}'")
          }
          if arg_pats.length() != variant_decl.args.length() {
            raise FrontendError(
              "variant '\{variant}' expects \{variant_decl.args.length()} argument pattern(s), got \{arg_pats.length()}",
            )
          }
          let mut j = 0
          for arg_pat in arg_pats {
            check_constr_arg_pattern(arg_pat, variant_decl.args[j], ctx)
            j = j + 1
          }
        }
        _ =>
          raise FrontendError(
            "constructor pattern '\{variant}(...)' cannot match an argument of type \{ty_name(expected)}",
          )
      }
    }
    SPIntLit(_) | SPBoolLit(_) =>
      raise FrontendError("literal patterns inside constructor patterns are not supported in the subset")
    _ => raise FrontendError("unsupported pattern in constructor pattern argument")
  }
}

/// Bind the names introduced by a constructor argument pattern into
/// `env`, resolving nested constructor patterns against the enum
/// declaration of the argument type.
fn bind_constr_arg_pattern(pat : SubPattern, ty : Ty, env : Map[String, Ty], ctx : CheckCtx) -> Unit raise FrontendError {
  match pat {
    SPBind(name) => env.set(name, resolve_named_ty(ty, ctx.structs, ctx.enums))
    SPConstr(variant, arg_pats) => {
      match ty {
        TyEnum(enum_name) => {
          let decl = match ctx.enums.get(enum_name) {
            Some(decl) => decl
            None => raise FrontendError("internal typecheck error: unknown enum '\{enum_name}'")
          }
          let variant_decl = match find_variant(decl, variant) {
            Some(decl) => decl
            None => raise FrontendError("unknown variant '\{variant}' of enum '\{enum_name}'")
          }
          let mut j = 0
          for arg_pat in arg_pats {
            bind_constr_arg_pattern(arg_pat, resolve_named_ty(variant_decl.args[j], ctx.structs, ctx.enums), env, ctx)
            j = j + 1
          }
        }
        _ => raise FrontendError("constructor pattern cannot match a non-enum argument")
      }
    }
    _ => ()
  }
}

fn check_expr_mut(
  expr : SubExpr,
  env : Map[String, Ty],
  mut_env : Map[String, Ty],
  loops : Array[LoopCtx],
  sigs : Map[String, FuncSig],
  ret_ty : Ty,
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  resume_ty : Ty?,
  ctx : CheckCtx,
) -> TypedExpr raise FrontendError {
  match expr {
    SIntLit(value) => mk(TEIntLit(value), ResInt)
    SBoolLit(value) => mk(TEBoolLit(value), ResBool)
    SUnitLit => mk(TEUnitLit, ResUnit)
    SVar(name) => {
      match env.get(name) {
        Some(ty) => mk(TEVar(name), ty_to_res(ty))
        None => {
          if sigs.contains(name) {
            raise FrontendError(
              "function '\{name}' is used as a value; use 'fn name' passed through a closure literal instead",
            )
          }
          raise FrontendError("unknown variable '\{name}'")
        }
      }
    }
    SCall(name, arguments) => {
      // A bare name that is not a top-level function may be a local
      // function value (e.g. `let add = make_adder(10); add(5)`); the
      // extractor cannot tell the difference, so fall back to a
      // function-value call when the name is a bound variable.
      // A local function value shadows a top-level function of the
      // same name (e.g. `let bump = () => ...` vs `fn bump(n : Int)`).
      match env.get(name) {
        Some(TyFn(_, _)) =>
          return check_expr_mut(
            SCallExpr(SVar(name), arguments),
            env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx,
          )
        _ => ()
      }
      let raw_sig = match sigs.get(name) {
        Some(sig) => sig
        None =>
          match env.get(name) {
            Some(_) => raise FrontendError("unknown function '\{name}' in call")
            None => raise FrontendError("unknown function '\{name}' in call")
          }
      }
      if arguments.length() != raw_sig.params.length() {
        raise FrontendError(
          "call to '\{name}' expects \{raw_sig.params.length()} argument(s), got \{arguments.length()}",
        )
      }
      if raw_sig.type_params.length() == 0 {
        let sig = raw_sig
        let typed_args : Array[TypedExpr] = []
        let mut index = 0
        for arg in arguments {
          let typed = check_expr_mut(arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          expect_strict(
            typed.ty,
            sig.params[index],
            "argument \{index + 1} of call to '\{name}'",
          )
          typed_args.push(typed)
          index = index + 1
        }
        mk(TECall(name, typed_args), ty_to_res(sig.ret))
      } else {
        // Generic call: typecheck arguments, unify their concrete
        // types against the parameter patterns, then instantiate.
        let bindings : Map[String, Ty] = Map([])
        let typed_args : Array[TypedExpr] = []
        let mut index = 0
        for arg in arguments {
          let typed = check_expr_mut(arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          let context = "argument \{index + 1} of call to '\{name}'"
          match typed.ty {
            ResNever =>
              raise FrontendError(
                "\{context}: expected \{ty_name(raw_sig.params[index])}, but the expression never returns (it always returns)",
              )
            _ => {
              let actual_ty = res_to_ty(typed.ty)
              unify_ty(raw_sig.params[index], actual_ty, bindings, context)
            }
          }
          typed_args.push(typed)
          index = index + 1
        }
        let sig = instantiate_concrete(raw_sig, bindings, name)
        check_constraints(raw_sig.constraints, bindings, name, ctx)
        // Record the instantiation so `check_program` typechecks and
        // lowers a monomorphized copy under `name__T1_T2`; the call
        // itself is rewritten to that instance.
        let values : Array[Ty] = []
        for type_param in raw_sig.type_params {
          values.push(bindings.get(type_param).unwrap())
        }
        record_instantiation(records, seen, name, values)
        mk(TECall(instance_key(name, values), typed_args), ty_to_res(sig.ret))
      }
    }
    SCallExpr(callee, arguments) => {
      let callee_typed = check_expr_mut(callee, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      let (param_tys, ret_res) = match callee_typed.ty {
        ResFn(params, ret) => (params, ret)
        ResNever =>
          raise FrontendError(
            "cannot call a value that never returns (it always returns)",
          )
        other =>
          raise FrontendError(
            "cannot call a value of type \{res_name(other)}; expected a function type",
          )
      }
      if arguments.length() != param_tys.length() {
        raise FrontendError(
          "call to a function value expects \{param_tys.length()} argument(s), got \{arguments.length()}",
        )
      }
      let typed_args : Array[TypedExpr] = []
      let mut index = 0
      for arg in arguments {
        let typed = check_expr_mut(arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
        expect_res(
          typed.ty,
          param_tys[index],
          "argument \{index + 1} of call to a function value",
        )
        typed_args.push(typed)
        index = index + 1
      }
      mk(TECallExpr(callee_typed, typed_args), ret_res)
    }
    SClosure(params, ret_opt, body) => {
      // The closure body is checked in the current environment extended
      // with its own parameters; `ret_ty` of the *enclosing* function is
      // not used: `return` inside a closure exits the closure itself.
      // When the return type is omitted it is inferred from the body's
      // type (unlike top-level functions, which default to `Unit`); a
      // `return` with a value inside an unannotated closure is then
      // checked against a `Unit` placeholder and rejected unless it is
      // `Unit`-valued, so value-returning closures should annotate.
      let body_env = env.copy()
      for pair in params {
        let (param_name, param_ty) = pair
        body_env.set(param_name, param_ty)
      }
      let annotated_ret = match ret_opt {
        Some(ty) => Some(ty)
        None => None
      }
      let body_typed = check_expr_mut(
        body, body_env, mut_env, loops, sigs,
        match annotated_ret {
          Some(ty) => ty
          None => TyUnit
        },
        generic, records, seen, effects, resume_ty, ctx,
      )
      let ret_ty_ = match annotated_ret {
        Some(ty) => {
          expect_function_result(body_typed.ty, ty, "<closure>")
          ty
        }
        None => {
          match body_typed.ty {
            ResNever => TyUnit
            other => res_to_ty(other)
          }
        }
      }
      // Captures: every free variable the body refers to that is bound
      // in the enclosing `env` (and not shadowed by a parameter). The
      // body was already typechecked against `body_env`; a second pass
      // over the untyped body collects free names.
      let param_names : Array[String] = []
      for pair in params {
        let (param_name, _) = pair
        param_names.push(param_name)
      }
      let free : Array[String] = []
      collect_free_vars(body, param_names, free)
      let captures : Array[(String, Ty, Bool)] = []
      for free_name in free {
        match env.get(free_name) {
          Some(ty) => {
            let mutable = is_mutable_var(free_name, mut_env)
            // Capturing a function-typed variable by value is fine; a
            // mutable capture is shared by reference (see lower).
            captures.push((free_name, ty, mutable))
          }
          None => ()
        }
      }
      let param_res : Array[ResTy] = []
      for pair in params {
        let (_, param_ty) = pair
        param_res.push(ty_to_res(param_ty))
      }
      mk(
        TEClosure(params, ret_ty_, body_typed, captures),
        ResFn(param_res, ty_to_res(ret_ty_)),
      )
    }
    SBin(op, lhs, rhs) => {
      match op {
        "+" => {
          let lhs_typed = check_expr_mut(lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          let rhs_typed = check_expr_mut(rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          match lhs_typed.ty {
            ResString => {
              expect_strict(rhs_typed.ty, TyString, "right operand of '+'")
              mk(TEBin(op, lhs_typed, rhs_typed), ResString)
            }
            _ => {
              require_int(lhs_typed.ty, op)
              require_int(rhs_typed.ty, op)
              mk(TEBin(op, lhs_typed, rhs_typed), ResInt)
            }
          }
        }
        "-" | "*" | "/" | "%" => {
          let lhs_typed = check_expr_mut(lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          let rhs_typed = check_expr_mut(rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          require_int(lhs_typed.ty, op)
          require_int(rhs_typed.ty, op)
          mk(TEBin(op, lhs_typed, rhs_typed), ResInt)
        }
        "==" | "!=" => {
          let lhs_typed = check_expr_mut(lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          let rhs_typed = check_expr_mut(rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          match lhs_typed.ty {
            ResInt => expect_strict(rhs_typed.ty, TyInt, "right operand of '\{op}'")
            ResBool => expect_strict(rhs_typed.ty, TyBool, "right operand of '\{op}'")
            _ =>
              raise FrontendError(
                "operator '\{op}' requires Int or Bool operands, found \{res_name(lhs_typed.ty)} and \{res_name(rhs_typed.ty)}",
              )
          }
          mk(TEBin(op, lhs_typed, rhs_typed), ResBool)
        }
        "<" | "<=" | ">" | ">=" => {
          let lhs_typed = check_expr_mut(lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          let rhs_typed = check_expr_mut(rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          require_int(lhs_typed.ty, op)
          require_int(rhs_typed.ty, op)
          mk(TEBin(op, lhs_typed, rhs_typed), ResBool)
        }
        "&&" | "||" => {
          let lhs_typed = check_expr_mut(lhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          let rhs_typed = check_expr_mut(rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          require_bool(lhs_typed.ty, op)
          require_bool(rhs_typed.ty, op)
          mk(TEBin(op, lhs_typed, rhs_typed), ResBool)
        }
        _ => raise FrontendError("unsupported binary operator '\{op}' in the subset")
      }
    }
    SUn(op, operand) => {
      match op {
        "!" => {
          let typed = check_expr_mut(operand, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          require_bool(typed.ty, "!")
          mk(TEUn("!", typed), ResBool)
        }
        "-" => {
          let typed = check_expr_mut(operand, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          require_int(typed.ty, "-")
          mk(TEUn("-", typed), ResInt)
        }
        "+" => {
          let typed = check_expr_mut(operand, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          require_int(typed.ty, "+")
          mk(TEUn("+", typed), ResInt)
        }
        _ => raise FrontendError("unsupported unary operator '\{op}' in the subset")
      }
    }
    SStringLit(units) => mk(TEStringLit(units), ResString)
    SArrayLit(elements) => {
      if elements.length() == 0 {
        raise FrontendError("empty array literal has no element type in the subset; annotate it with a 'let' type or use it where Array[Int]/Array[Bool] is expected")
      }
      let first = check_expr_mut(elements[0], env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      let elem_ty = match first.ty {
        ResInt | ResBool | ResString | ResArray(_) | ResStruct(_) | ResEnum(_) => first.ty
        ResNever =>
          raise FrontendError("array literal element: expression never returns")
        other =>
          raise FrontendError(
            "array literal elements must be Int, Bool, String, an Array or a struct/enum value in the subset, found \{res_name(other)}",
          )
      }
      let typed_elements : Array[TypedExpr] = [first]
      let mut element_index = 1
      while element_index < elements.length() {
        let element = elements[element_index]
        let typed = check_expr_mut(element, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
        expect_res(typed.ty, elem_ty, "array literal element")
        typed_elements.push(typed)
        element_index = element_index + 1
      }
      mk(TEArrayLit(typed_elements), ResArray(elem_ty))
    }
    SIndexGet(array, index) => {
      let array_typed = check_expr_mut(array, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      let elem_ty = match array_typed.ty {
        ResArray(elem) => elem
        ResNever =>
          raise FrontendError("indexing target: expression never returns")
        other =>
          raise FrontendError(
            "indexing target: expected an Array type, found \{res_name(other)}",
          )
      }
      let index_typed = check_expr_mut(index, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      require_int(index_typed.ty, "array index")
      mk(TEIndexGet(array_typed, index_typed), elem_ty)
    }
    SIndexSet(array, index, value, aug_op) => {
      let array_typed = check_expr_mut(array, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      let elem_ty = match array_typed.ty {
        ResArray(elem) => elem
        ResNever =>
          raise FrontendError("index assignment target: expression never returns")
        other =>
          raise FrontendError(
            "index assignment target: expected an Array type, found \{res_name(other)}",
          )
      }
      let index_typed = check_expr_mut(index, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      require_int(index_typed.ty, "array index")
      match aug_op {
        None => {
          let value_typed = check_expr_mut(value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          expect_res(value_typed.ty, elem_ty, "assigned array element")
          mk(TEIndexSet(array_typed, index_typed, value_typed, None), ResUnit)
        }
        Some(op) => {
          match op {
            "+" | "-" | "*" | "/" | "%" => {
              match elem_ty {
                ResInt => ()
                _ =>
                  raise FrontendError(
                    "augmented index assignment '\{op}=' is only supported for Array[Int] in the subset, found Array[\{res_name(elem_ty)}]",
                  )
              }
              let value_typed = check_expr_mut(value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
              require_int(value_typed.ty, op)
              mk(TEIndexSet(array_typed, index_typed, value_typed, Some(op)), ResUnit)
            }
            _ =>
              raise FrontendError(
                "augmented index assignment '\{op}=' is not supported in the subset",
              )
          }
        }
      }
    }
    SLength(target) => {
      let typed = check_expr_mut(target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      match typed.ty {
        ResArray(_) | ResString => mk(TELength(typed), ResInt)
        _ =>
          raise FrontendError(
            "'.length()' is only supported on Array and String in the subset, found \{res_name(typed.ty)}",
          )
      }
    }
    SPush(target, value) => {
      match target {
        SVar(name) => {
          let elem_ty = mut_array_elem_ty(name, mut_env, "push")
          let value_typed = check_expr_mut(value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          expect_res(value_typed.ty, elem_ty, "argument of '.push'")
          mk(TEPush(name, value_typed), ResUnit)
        }
        _ =>
          raise FrontendError(
            "'.push()' receiver must be a 'let mut' variable in the subset",
          )
      }
    }
    SAppend(target, other) => {
      match target {
        SVar(name) => {
          let elem_ty = mut_array_elem_ty(name, mut_env, "append")
          let other_typed = check_expr_mut(other, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          expect_res(other_typed.ty, ResArray(elem_ty), "argument of '.append'")
          mk(TEAppend(name, other_typed), ResUnit)
        }
        _ =>
          raise FrontendError(
            "'.append()' receiver must be a 'let mut' variable in the subset",
          )
      }
    }
    SMap(target, fun) => {
      let target_typed = check_expr_mut(target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      let elem_ty = match target_typed.ty {
        ResArray(elem) => elem
        ResNever =>
          raise FrontendError(
            "'.map()' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.map()' target: expected an Array type, found \{res_name(other)}",
          )
      }
      let fun_typed = check_expr_mut(fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      match fun_typed.ty {
        ResFn(params, ret) => {
          if params.length() != 1 || !res_eq(params[0], elem_ty) {
            raise FrontendError(
              "'.map()' function must take one \{res_name(elem_ty)} argument, found \{res_name(fun_typed.ty)}",
            )
          }
          mk(TEMap(target_typed, fun_typed), ResArray(ret))
        }
        other =>
          raise FrontendError(
            "'.map()' function must be a function value, found \{res_name(other)}",
          )
      }
    }
    SFilter(target, fun) => {
      let target_typed = check_expr_mut(target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      let elem_ty = match target_typed.ty {
        ResArray(elem) => elem
        ResNever =>
          raise FrontendError(
            "'.filter()' target: expression never returns",
          )
        other =>
          raise FrontendError(
            "'.filter()' target: expected an Array type, found \{res_name(other)}",
          )
      }
      let fun_typed = check_expr_mut(fun, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      match fun_typed.ty {
        ResFn(params, ret) => {
          if params.length() != 1 || !res_eq(params[0], elem_ty) || !res_eq(ret, ResBool) {
            raise FrontendError(
              "'.filter()' predicate must be a ( \{res_name(elem_ty)} ) -> Bool function, found \{res_name(fun_typed.ty)}",
            )
          }
          mk(TEFilter(target_typed, fun_typed), ResArray(elem_ty))
        }
        other =>
          raise FrontendError(
            "'.filter()' predicate must be a function value, found \{res_name(other)}",
          )
      }
    }
    SToString(target) => {
      let typed = check_expr_mut(target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      match typed.ty {
        ResInt | ResBool | ResString => mk(TETostring(typed), ResString)
        _ =>
          raise FrontendError(
            "'.to_string()' is only supported on Int, Bool and String in the subset, found \{res_name(typed.ty)}",
          )
      }
    }
    SPrint(target, newline) => {
      let typed = check_expr_mut(target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      match typed.ty {
        ResInt | ResBool | ResString => mk(TEPrint(typed, newline), ResUnit)
        _ =>
          raise FrontendError(
            "'println'/'print' only support Int, Bool and String in the subset, found \{res_name(typed.ty)}",
          )
      }
    }
    SParseInt(target) => {
      let typed = check_expr_mut(target, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      match typed.ty {
        ResString => mk(TEParseInt(typed), ResInt)
        _ =>
          raise FrontendError(
            "'parse_int' expects a String argument in the subset, found \{res_name(typed.ty)}",
          )
      }
    }
    SLet(name, rhs, body) => {
      let rhs_typed = check_expr_mut(rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      expect_bindable(rhs_typed.ty, "let '\{name}'")
      let binding_ty = res_to_ty(rhs_typed.ty)
      let body_env = env.copy()
      body_env.set(name, binding_ty)
      // An immutable `let` shadows any outer `let mut` of the same name.
      let body_mut = mut_env.copy()
      body_mut.remove(name)
      let body_typed = check_expr_mut(body, body_env, body_mut, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      mk(TELet(name, rhs_typed, body_typed), body_typed.ty)
    }
    SLetDiscard(rhs, body) => {
      let rhs_typed = check_expr_mut(rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      expect_bindable(rhs_typed.ty, "discarded let binding")
      let body_typed = check_expr_mut(body, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      mk(TELetDiscard(rhs_typed, body_typed), body_typed.ty)
    }
    SIf(cond, then_expr, else_opt) => {
      let cond_typed = check_expr_mut(cond, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      require_bool(cond_typed.ty, "if condition")
      let then_typed = check_expr_mut(then_expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      match else_opt {
        Some(else_expr) => {
          let else_typed = check_expr_mut(else_expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          let result_ty = loose_unify(
            then_typed.ty,
            else_typed.ty,
            "if branches",
          )
          mk(TEIf(cond_typed, then_typed, Some(else_typed)), result_ty)
        }
        None => {
          match then_typed.ty {
            ResUnit => ()
            ResNever => ()
            _ =>
              raise FrontendError(
                "if without else must have Unit (or never-returning) then-branch, found \{res_name(then_typed.ty)}",
              )
          }
          mk(TEIf(cond_typed, then_typed, None), ResUnit)
        }
      }
    }
    SMatch(scrutinee, cases) => {
      if cases.length() == 0 {
        raise FrontendError("match requires at least one case")
      }
      let scrutinee_typed = check_expr_mut(scrutinee, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      let scrutinee_ty = match scrutinee_typed.ty {
        ResInt => TyInt
        ResBool => TyBool
        ResEnum(name) => TyEnum(name)
        ResNever =>
          raise FrontendError("match scrutinee never returns; cannot match on it")
        ResUnit =>
          raise FrontendError("match in the subset only supports Int, Bool and enum scrutinees, found Unit")
        ResArray(_) =>
          raise FrontendError("match in the subset only supports Int, Bool and enum scrutinees, found Array")
        ResString =>
          raise FrontendError("match in the subset only supports Int, Bool and enum scrutinees, found String")
        ResStruct(name) =>
          raise FrontendError("match in the subset only supports Int, Bool and enum scrutinees, found struct '\{name}'")
        ResFn(_, _) =>
          raise FrontendError("match in the subset only supports Int, Bool and enum scrutinees, found a function type")
      }
      let typed_cases : Array[TypedMatchCase] = []
      let mut result_ty : ResTy? = None
      let mut catch_all = false
      let seen_ints : Array[Int32] = []
      let seen_bools : Array[Bool] = []
      let mut saw_true = false
      let mut saw_false = false
      let last_index = cases.length() - 1
      let seen_variants : Array[String] = []
      for i, case_ in cases {
        let pattern = case_.pattern
        match pattern {
          SPConstr(variant, arg_pats) => {
            match scrutinee_ty {
              TyEnum(enum_name) => {
                let decl = match ctx.enums.get(enum_name) {
                  Some(decl) => decl
                  None => raise FrontendError("internal typecheck error: unknown enum '\{enum_name}'")
                }
                let variant_decl = match find_variant(decl, variant) {
                  Some(decl) => decl
                  None => raise FrontendError("unknown variant '\{variant}' of enum '\{enum_name}'")
                }
                if seen_variants.contains(variant) {
                  raise FrontendError("duplicate pattern for variant '\{variant}' in match")
                }
                seen_variants.push(variant)
                if arg_pats.length() != variant_decl.args.length() {
                  raise FrontendError(
                    "variant '\{variant}' expects \{variant_decl.args.length()} argument pattern(s), got \{arg_pats.length()}",
                  )
                }
                let mut j = 0
                for arg_pat in arg_pats {
                  check_constr_arg_pattern(arg_pat, variant_decl.args[j], ctx)
                  j = j + 1
                }
                if i != last_index && false {
                  // Non-catch-all constructor patterns may appear in any position.
                }
              }
              _ =>
                raise FrontendError(
                  "constructor pattern '\{variant}(...)' cannot match a \{ty_name(scrutinee_ty)} scrutinee",
                )
            }
          }
          SPIntLit(value) => {
            match scrutinee_ty {
              TyInt => ()
              _ =>
                raise FrontendError(
                  "integer literal pattern cannot match a \{ty_name(scrutinee_ty)} scrutinee",
                )
            }
            if seen_ints.contains(value) {
              raise FrontendError(
                "duplicate integer literal pattern \{value} in match",
              )
            }
            seen_ints.push(value)
          }
          SPBoolLit(value) => {
            match scrutinee_ty {
              TyBool => ()
              _ =>
                raise FrontendError(
                  "boolean literal pattern cannot match a \{ty_name(scrutinee_ty)} scrutinee",
                )
            }
            if seen_bools.contains(value) {
              raise FrontendError(
                "duplicate boolean literal pattern in match",
              )
            }
            seen_bools.push(value)
            if value {
              saw_true = true
            } else {
              saw_false = true
            }
          }
          SPWild => {
            if i != last_index {
              raise FrontendError(
                "wildcard pattern '_' must be the last case in match",
              )
            }
            catch_all = true
          }
          SPBind(name) => {
            if i != last_index {
              raise FrontendError(
                "binding catch-all pattern '\{name}' must be the last case in match",
              )
            }
            catch_all = true
          }
        }
        let body_env = match pattern {
          SPBind(name) => {
            let bound_env = env.copy()
            bound_env.set(name, scrutinee_ty)
            bound_env
          }
          SPConstr(variant, arg_pats) => {
            match scrutinee_ty {
              TyEnum(enum_name) => {
                let decl = match ctx.enums.get(enum_name) {
                  Some(decl) => decl
                  None => raise FrontendError("internal typecheck error: unknown enum '\{enum_name}'")
                }
                match find_variant(decl, variant) {
                  Some(variant_decl) => {
                    let bound_env = env.copy()
                    let mut j = 0
                    for arg_pat in arg_pats {
                      bind_constr_arg_pattern(arg_pat, variant_decl.args[j], bound_env, ctx)
                      j = j + 1
                    }
                    bound_env
                  }
                  None => env
                }
              }
              _ => env
            }
          }
          _ => env
        }
        let body_typed = check_expr_mut(
          case_.body, body_env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx,
        )
        let next_ty = match result_ty {
          Some(prev) => Some(
            loose_unify(prev, body_typed.ty, "match case bodies"),
          )
          None => Some(body_typed.ty)
        }
        result_ty = next_ty
        typed_cases.push({ pattern, body: body_typed })
      }
      if !catch_all {
        match scrutinee_ty {
          TyInt =>
            raise FrontendError(
              "match on Int must end with a wildcard '_' or binding catch-all pattern",
            )
          TyBool => {
            if !(saw_true && saw_false) {
              raise FrontendError(
                "match on Bool must cover both true and false literals, or end with a wildcard/binding catch-all pattern",
              )
            }
          }
          TyEnum(enum_name) => {
            let decl = match ctx.enums.get(enum_name) {
              Some(decl) => decl
              None => raise FrontendError("internal typecheck error: unknown enum '\{enum_name}'")
            }
            for variant in decl.variants {
              if !seen_variants.contains(variant.name) {
                raise FrontendError(
                  "non-exhaustive match on '\{enum_name}': variant '\{variant.name}' is not covered",
                )
              }
            }
          }
          _ => ()
        }
      }
      let final_ty = match result_ty {
        Some(ty) => ty
        None => raise FrontendError("match requires at least one case")
      }
      mk(TEMatch(scrutinee_typed, typed_cases), final_ty)
    }
    SRaise(effect, op, args) => {
      let signature = match effects.get(effect) {
        Some(effect_decl) => match find_effect_op(effect_decl, op) {
          Some(signature) => signature
          None =>
            raise FrontendError(
              "unknown operation '\{op}' of effect '\{effect}'",
            )
        }
        None =>
          raise FrontendError("unknown effect '\{effect}'")
      }
      if args.length() != signature.params.length() {
        raise FrontendError(
          "effect operation '\{effect}.\{op}' expects \{signature.params.length()} argument(s), got \{args.length()}",
        )
      }
      let typed_args : Array[TypedExpr] = []
      let mut index = 0
      for arg in args {
        let typed = check_expr_mut(arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
        expect_strict(typed.ty, signature.params[index].1, "argument \{index + 1} of effect operation '\{effect}.\{op}'")
        typed_args.push(typed)
        index = index + 1
      }
      mk(TEEffectCall(effect, op, typed_args, ty_to_res(signature.ret)), ty_to_res(signature.ret))
    }
    SHandle(body, effect, clauses) => {
      let effect_decl = match effects.get(effect) {
        Some(decl) => decl
        None => raise FrontendError("unknown effect '\{effect}' in 'handle'")
      }
      if clauses.length() == 0 {
        raise FrontendError("'handle ... with \{effect}' has no clauses")
      }
      // The body is checked with the enclosing environment; any raise
      // inside it (in this or nested functions) dispatches through the
      // handler stack at runtime.
      let body_typed = check_expr_mut(body, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      let typed_clauses : Array[TypedExpr] = []
      for clause in clauses {
        let signature = match find_effect_op(effect_decl, clause.op) {
          Some(signature) => signature
          None =>
            raise FrontendError(
              "'handle' clause for unknown operation '\{clause.op}' of effect '\{effect}'",
            )
        }
        if clause.binders.length() != signature.params.length() {
          raise FrontendError(
            "handler clause for '\{effect}.\{clause.op}' binds \{clause.binders.length()} name(s), but the operation takes \{signature.params.length()}",
          )
        }
        // The handler clause body is a closure: parameters are the
        // operation binders, the return type is the operation's return
        // type, and `resume(v)` inside is a `return v` from that
        // closure. Free variables are captured like any closure.
        let clause_params : Array[(String, Ty)] = []
        let mut binder_index = 0
        for binder in clause.binders {
          clause_params.push((binder, signature.params[binder_index].1))
          binder_index = binder_index + 1
        }
        let clause_env = env.copy()
        for pair in clause_params {
          clause_env.set(pair.0, pair.1)
        }
        // The clause body is checked with `resume_ty` set to the
        // operation's return type, so `resume(v)` is checked against
        // it and lowers to a `return` from the clause function.
        let handler_typed = check_expr_mut(
          clause.body, clause_env, mut_env, loops, sigs, signature.ret, generic, records, seen, effects, Some(signature.ret), ctx,
        )
        expect_function_result(handler_typed.ty, signature.ret, "handler clause for '\{effect}.\{clause.op}'")
        // Rebuild as a TEClosure with the operation binders as params
        // and no captures recorded yet (computed by the caller via the
        // same free-variable analysis as ordinary closures).
        let free : Array[String] = []
        let param_names : Array[String] = []
        for pair in clause_params {
          param_names.push(pair.0)
        }
        collect_free_vars(clause.body, param_names, free)
        let captures : Array[(String, Ty, Bool)] = []
        for free_name in free {
          match env.get(free_name) {
            Some(ty) => captures.push((free_name, ty, is_mutable_var(free_name, mut_env)))
            None => ()
          }
        }
        let clause_param_res : Array[ResTy] = []
        for pair in clause_params {
          clause_param_res.push(ty_to_res(pair.1))
        }
        typed_clauses.push(mk(
          TEClosure(clause_params, signature.ret, handler_typed, captures),
          ResFn(clause_param_res, ty_to_res(signature.ret)),
        ))
      }
      mk(TEHandle(body_typed, effect, typed_clauses), body_typed.ty)
    }
    SResume(value_opt) => {
      match resume_ty {
        None =>
          raise FrontendError("'resume' is only supported inside an effect handler clause")
        Some(expected) => {
          match value_opt {
            Some(value) => {
              let typed = check_expr_mut(value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
              expect_loose(typed.ty, expected, "'resume' argument")
              mk(TEReturn(Some(typed)), ResNever)
            }
            None => {
              match expected {
                TyUnit => mk(TEReturn(None), ResNever)
                _ =>
                  raise FrontendError(
                    "'resume' without a value requires the operation to return Unit, got \{ty_name(expected)}",
                  )
              }
            }
          }
        }
      }
    }
    SReturn(value_opt) => {
      match value_opt {
        Some(value) => {
          let typed = check_expr_mut(value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          expect_loose(typed.ty, ret_ty, "return value")
          mk(TEReturn(Some(typed)), ResNever)
        }
        None => {
          match ret_ty {
            TyUnit => ()
            _ =>
              raise FrontendError(
                "bare 'return' is only valid in a function returning Unit (declared return type is \{ty_name(ret_ty)})",
              )
          }
          mk(TEReturn(None), ResNever)
        }
      }
    }
    SSeq(exprs, last_expr) => {
      let typed_front : Array[TypedExpr] = []
      let mut front_never = false
      for expr in exprs {
        let typed = check_expr_mut(expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
        if res_eq(typed.ty, ResNever) {
          front_never = true
        }
        typed_front.push(typed)
      }
      let last_typed = check_expr_mut(last_expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      let result_ty = if front_never { ResNever } else { last_typed.ty }
      mk(TESeq(typed_front, last_typed), result_ty)
    }
    SWhile(cond, body, label) => {
      let cond_typed = check_expr_mut(cond, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      require_bool(cond_typed.ty, "while condition")
      let loop_ctx = { label, }
      let body_loops = loops.copy()
      body_loops.push(loop_ctx)
      let body_typed = check_expr_mut(body, env, mut_env, body_loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      mk(TEWhile(cond_typed, body_typed, label), ResUnit)
    }
    SFor(name, init, cond_opt, step, body, label) => {
      let init_typed = check_expr_mut(init, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      expect_bindable(init_typed.ty, "for loop variable '\{name}'")
      let binding_ty = res_to_ty(init_typed.ty)
      let loop_env = env.copy()
      loop_env.set(name, binding_ty)
      let loop_mut = mut_env.copy()
      loop_mut.set(name, binding_ty)
      let loop_ctx = { label, }
      let body_loops = loops.copy()
      body_loops.push(loop_ctx)
      let cond_typed = match cond_opt {
        Some(cond) => {
          let typed = check_expr_mut(cond, loop_env, loop_mut, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          require_bool(typed.ty, "for condition")
          Some(typed)
        }
        None => None
      }
      let body_typed = check_expr_mut(body, loop_env, loop_mut, body_loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      let step_typed = check_expr_mut(step, loop_env, loop_mut, body_loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      mk(TEFor(name, init_typed, cond_typed, step_typed, body_typed, label), ResUnit)
    }
    SForEach(name, lo, hi, body, label, inclusive, reverse) => {
      // The parser only surfaces an `Infix` range here; the extractor
      // already rejected non-range expressions and non-variable patterns.
      let lo_typed = check_expr_mut(lo, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      require_int(lo_typed.ty, "for x in ... range start")
      let hi_typed = check_expr_mut(hi, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      require_int(hi_typed.ty, "for x in ... range end")
      let loop_env = env.copy()
      loop_env.set(name, TyInt)
      let loop_mut = mut_env.copy()
      loop_mut.set(name, TyInt)
      let loop_ctx = { label, }
      let body_loops = loops.copy()
      body_loops.push(loop_ctx)
      let body_typed = check_expr_mut(body, loop_env, loop_mut, body_loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      mk(
        TEForEach(name, lo_typed, hi_typed, body_typed, label, inclusive, reverse),
        ResUnit,
      )
    }
    SForEachArray(name, iterable, body, label) => {
      let iterable_typed = check_expr_mut(iterable, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      let elem_ty = match iterable_typed.ty {
        ResArray(elem) => elem
        ResNever =>
          raise FrontendError("for x in ... iterable: expression never returns")
        other =>
          raise FrontendError(
            "for x in ... iterable must be an Array type, found \{res_name(other)}",
          )
      }
      let elem_ty_as_ty = res_to_ty(elem_ty)
      let loop_env = env.copy()
      loop_env.set(name, elem_ty_as_ty)
      // The loop variable is read-only: it is not added to mut_env, so
      // `name = ...` inside the body is rejected as immutable assignment.
      let loop_ctx = { label, }
      let body_loops = loops.copy()
      body_loops.push(loop_ctx)
      let body_typed = check_expr_mut(body, loop_env, mut_env, body_loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      mk(TEForEachArray(name, iterable_typed, body_typed, label), ResUnit)
    }
    SBreak(label) => {
      resolve_loop_target(label, loops, "break")
      mk(TEBreak(label), ResNever)
    }
    SContinue(label) => {
      resolve_loop_target(label, loops, "continue")
      mk(TEContinue(label), ResNever)
    }
    SLabelledBlock(label, body) => {
      let body_typed = check_expr_mut(body, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      mk(TELabelledBlock(label, body_typed), body_typed.ty)
    }
    SLetMut(name, rhs, body) => {
      let rhs_typed = check_expr_mut(rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      expect_bindable(rhs_typed.ty, "let mut '\{name}'")
      let binding_ty = res_to_ty(rhs_typed.ty)
      let body_env = env.copy()
      body_env.set(name, binding_ty)
      let body_mut = mut_env.copy()
      body_mut.set(name, binding_ty)
      let body_typed = check_expr_mut(body, body_env, body_mut, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      mk(TELetMut(name, rhs_typed, body_typed), body_typed.ty)
    }
    SAssign(name, rhs, aug_op) => {
      let target_ty = match mut_env.get(name) {
        Some(ty) => ty
        None => {
          if env.contains(name) {
            raise FrontendError(
              "cannot assign to immutable variable '\{name}' in the subset; use 'let mut' to declare it",
            )
          }
          raise FrontendError("unknown variable '\{name}'")
        }
      }
      match aug_op {
        None => {
          let rhs_typed = check_expr_mut(rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          expect_strict(rhs_typed.ty, target_ty, "assigned value to '\{name}'")
          mk(TEAssign(name, rhs_typed, None), ResUnit)
        }
        Some(op) => {
          match op {
            "+" | "-" | "*" | "/" | "%" => {
              match target_ty {
                TyInt => ()
                _ =>
                  raise FrontendError(
                    "augmented assignment '\{op}=' is only supported for Int variables in the subset, got '\{name}' of type \{ty_name(target_ty)}",
                  )
              }
              let rhs_typed = check_expr_mut(rhs, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
              require_int(rhs_typed.ty, op)
              mk(TEAssign(name, rhs_typed, Some(op)), ResUnit)
            }
            _ =>
              raise FrontendError(
                "augmented assignment '\{op}=' is not supported in the subset",
              )
          }
        }
      }
    }
    SStructLit(type_name, fields) => {
      let decl = match ctx.structs.get(type_name) {
        Some(decl) => decl
        None =>
          if ctx.enums.contains(type_name) {
            raise FrontendError("cannot construct enum '\{type_name}' with a struct literal")
          } else {
            raise FrontendError("unknown struct type '\{type_name}'")
          }
      }
      if fields.length() != decl.fields.length() {
        raise FrontendError(
          "struct '\{type_name}' expects \{decl.fields.length()} field(s), got \{fields.length()}",
        )
      }
      let typed_fields : Array[(String, TypedExpr)] = []
      let used : Array[String] = []
      for (field_name, field_expr) in fields {
        if used.contains(field_name) {
          raise FrontendError("duplicate field '\{field_name}' in struct '\{type_name}' literal")
        }
        used.push(field_name)
        let field_decl = match find_struct_field(decl, field_name) {
          Some(field_decl) => field_decl
          None => raise FrontendError("struct '\{type_name}' has no field '\{field_name}'")
        }
        let typed = check_expr_mut(field_expr, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
        expect_strict(typed.ty, resolve_named_ty(field_decl.ty, ctx.structs, ctx.enums), "field '\{field_name}' of struct '\{type_name}'")
        typed_fields.push((field_name, typed))
      }
      for field_decl in decl.fields {
        if !used.contains(field_decl.name) {
          raise FrontendError("struct '\{type_name}' literal is missing field '\{field_decl.name}'")
        }
      }
      mk(TEStructLit(type_name, typed_fields), ResStruct(type_name))
    }
    SField(receiver, field_name) => {
      let receiver_typed = check_expr_mut(receiver, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      let type_name = match receiver_typed.ty {
        ResStruct(name) => name
        _ =>
          raise FrontendError(
            "field access '.\{field_name}' on a non-struct value of type \{res_name(receiver_typed.ty)}",
          )
      }
      let decl = match ctx.structs.get(type_name) {
        Some(decl) => decl
        None => raise FrontendError("internal typecheck error: unknown struct '\{type_name}'")
      }
      let field_decl = match find_struct_field(decl, field_name) {
        Some(field_decl) => field_decl
        None => raise FrontendError("struct '\{type_name}' has no field '\{field_name}'")
      }
      mk(TEField(receiver_typed, field_name, type_name), ty_to_res(resolve_named_ty(field_decl.ty, ctx.structs, ctx.enums)))
    }
    SFieldSet(receiver, field_name, value, aug_op) => {
      let variable = match receiver {
        SVar(name) => name
        _ => raise FrontendError("field assignment requires a variable receiver, e.g. 'p.field = value'")
      }
      let target_ty = match mut_env.get(variable) {
        Some(ty) => ty
        None =>
          if env.contains(variable) {
            raise FrontendError(
              "cannot assign field '.\{field_name}' of immutable variable '\{variable}'; use 'let mut'",
            )
          } else {
            raise FrontendError("unknown variable '\{variable}'")
          }
      }
      let type_name = match target_ty {
        TyStruct(name) => name
        _ =>
          raise FrontendError(
            "field assignment '.\{field_name}' on a non-struct variable '\{variable}' of type \{ty_name(target_ty)}",
          )
      }
      let decl = match ctx.structs.get(type_name) {
        Some(decl) => decl
        None => raise FrontendError("internal typecheck error: unknown struct '\{type_name}'")
      }
      let field_decl = match find_struct_field(decl, field_name) {
        Some(field_decl) => field_decl
        None => raise FrontendError("struct '\{type_name}' has no field '\{field_name}'")
      }
      if !field_decl.mut_ {
        raise FrontendError("field '\{field_name}' of struct '\{type_name}' is not mutable")
      }
      match aug_op {
        None => {
          let value_typed = check_expr_mut(value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          expect_strict(value_typed.ty, resolve_named_ty(field_decl.ty, ctx.structs, ctx.enums), "field '\{field_name}' of struct '\{type_name}'")
          let receiver_typed = check_expr_mut(receiver, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          mk(TEFieldSet(receiver_typed, field_name, value_typed, None), ResUnit)
        }
        Some(op) => {
          match op {
            "+" | "-" | "*" | "/" | "%" => {
              match field_decl.ty {
                TyInt => ()
                _ =>
                  raise FrontendError(
                    "augmented field assignment '\{op}=' is only supported for Int fields, got field '\{field_name}' of type \{ty_name(field_decl.ty)}",
                  )
              }
              let value_typed = check_expr_mut(value, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
              require_int(value_typed.ty, op)
              let receiver_typed = check_expr_mut(receiver, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
              mk(TEFieldSet(receiver_typed, field_name, value_typed, Some(op)), ResUnit)
            }
            _ =>
              raise FrontendError("augmented field assignment '\{op}=' is not supported in the subset")
          }
        }
      }
    }
    SEnumConstr(variant, arguments) => {
      var found : (String, SubVariant)? = None
      for enum_decl in ctx.enum_decls {
        match find_variant(enum_decl, variant) {
          Some(variant_decl) => found = Some((enum_decl.name, variant_decl))
          None => ()
        }
      }
      let (enum_name, variant_decl) = match found {
        Some(pair) => pair
        None => raise FrontendError("unknown enum variant '\{variant}'")
      }
      if arguments.length() != variant_decl.args.length() {
        raise FrontendError(
          "variant '\{variant}' expects \{variant_decl.args.length()} argument(s), got \{arguments.length()}",
        )
      }
      let typed_args : Array[TypedExpr] = []
      let mut index = 0
      for arg in arguments {
        let typed = check_expr_mut(arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
        expect_strict(typed.ty, resolve_named_ty(variant_decl.args[index], ctx.structs, ctx.enums), "argument \{index + 1} of variant '\{variant}'")
        typed_args.push(typed)
        index = index + 1
      }
      mk(TEEnumConstr(enum_name, variant, typed_args), ResEnum(enum_name))
    }
    SMethodCall(receiver, method, arguments) => {
      let receiver_typed = check_expr_mut(receiver, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
      let type_name = match receiver_typed.ty {
        ResStruct(name) => name
        ResEnum(name) => name
        _ =>
          raise FrontendError(
            "method call '.\{method}()' on a non-struct/non-enum value of type \{res_name(receiver_typed.ty)}",
          )
      }
      let impl_decl = match ctx.impls.get(impl_key(type_name, method)) {
        Some(impl_decl) => impl_decl
        None =>
          raise FrontendError(
            "no impl of method '\{method}' for type '\{type_name}'",
          )
      }
      if arguments.length() != impl_decl.params.length() {
        raise FrontendError(
          "method '\{method}' of '\{type_name}' expects \{impl_decl.params.length()} argument(s), got \{arguments.length()}",
        )
      }
      if impl_decl.type_params.length() == 0 {
        let typed_args : Array[TypedExpr] = []
        let mut index = 0
        for arg in arguments {
          let typed = check_expr_mut(arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          expect_strict(typed.ty, impl_decl.params[index].1, "argument \{index + 1} of method '\{method}'")
          typed_args.push(typed)
          index = index + 1
        }
        // The impl method's return type may be the `TyUnit`
        // placeholder when the impl header omitted `-> T`; resolve
        // against the trait declaration, as `check_impl` does.
        let call_ret = match impl_decl.ret {
          TyUnit => {
            let trait_decl = match ctx.traits.get(impl_decl.trait_name) {
              Some(decl) => decl
              None => raise FrontendError("internal typecheck error: unknown trait '\{impl_decl.trait_name}'")
            }
            let trait_method = match find_trait_method(trait_decl, impl_decl.method) {
              Some(method) => method
              None => raise FrontendError("internal typecheck error: trait '\{impl_decl.trait_name}' has no method '\{impl_decl.method}'")
            }
            match trait_method.ret {
              TyNamed(name) if name == "Self" => TyNamed(type_name)
              _ => trait_method.ret
            }
          }
          other => other
        }
        mk(TEImplCall(impl_func_name(impl_decl), receiver_typed, typed_args), ty_to_res(resolve_named_ty(call_ret, ctx.structs, ctx.enums)))
      } else {
        // Generic impl method: unify argument types against the
        // method's parameter patterns, check trait constraints, then
        // instantiate (monomorphize) the impl body for the concrete
        // type arguments.
        let bindings : Map[String, Ty] = Map([])
        let typed_args : Array[TypedExpr] = []
        let mut index = 0
        for arg in arguments {
          let typed = check_expr_mut(arg, env, mut_env, loops, sigs, ret_ty, generic, records, seen, effects, resume_ty, ctx)
          match typed.ty {
            ResNever =>
              raise FrontendError(
                "argument \{index + 1} of method '\{method}': expected \{ty_name(impl_decl.params[index].1)}, but the expression never returns (it always returns)",
              )
            _ => {
              let actual_ty = res_to_ty(typed.ty)
              unify_ty(impl_decl.params[index].1, actual_ty, bindings, "argument \{index + 1} of method '\{method}'")
            }
          }
          typed_args.push(typed)
          index = index + 1
        }
        require_all_bound(
          { type_params: impl_decl.type_params, constraints: impl_decl.constraints, params: [], ret: TyUnit },
          bindings,
          method,
        )
        check_constraints(impl_decl.constraints, bindings, method, ctx)
        let values : Array[Ty] = []
        for type_param in impl_decl.type_params {
          values.push(bindings.get(type_param).unwrap())
        }
        let instantiated = instantiate_impl(impl_decl, values)
        let base_name = impl_func_name(impl_decl)
        let key = instance_key(base_name, values)
        if !ctx.impl_seen.contains(key) {
          ctx.impl_seen.set(key, true)
          ctx.impl_records.push((base_name, values))
        }
        let call_ret = match instantiated.ret {
          TyUnit => {
            let trait_decl = match ctx.traits.get(impl_decl.trait_name) {
              Some(decl) => decl
              None => raise FrontendError("internal typecheck error: unknown trait '\{impl_decl.trait_name}'")
            }
            let trait_method = match find_trait_method(trait_decl, impl_decl.method) {
              Some(method) => method
              None => raise FrontendError("internal typecheck error: trait '\{impl_decl.trait_name}' has no method '\{method}'")
            }
            match subst_ty(trait_method.ret, impl_decl.type_params, values) {
              TyNamed(name) if name == "Self" => TyNamed(type_name)
              other => other
            }
          }
          other => other
        }
        mk(
          TEImplCall(key, receiver_typed, typed_args),
          ty_to_res(resolve_named_ty(call_ret, ctx.structs, ctx.enums)),
        )
      }
    }
  }
}

///|
fn expect_function_result(actual : ResTy, declared : Ty, name : String) -> Unit raise FrontendError {
  match actual {
    ResNever => ()
    _ => expect_loose(actual, declared, "body of function '\{name}'")
  }
}

///|
/// Collect free variable names of `expr` into `out`, in first-use
/// order. `bound` lists names bound by enclosing `let`/`let mut`/
/// parameter/loop binders inside `expr`; names in `bound` are not free.
/// Only the forms that can bind a name are handled; everything else is
/// traversed structurally. This is used to compute closure captures
/// after the body has been typechecked.
/// Add every name bound by a constructor argument pattern (including
/// nested constructor patterns) to `bound`.
fn collect_pattern_bindings(pat : SubPattern, bound : Array[String]) -> Unit {
  match pat {
    SPBind(name) => bound.push(name)
    SPConstr(_, arg_pats) => {
      for arg_pat in arg_pats {
        collect_pattern_bindings(arg_pat, bound)
      }
    }
    _ => ()
  }
}

fn collect_free_vars(expr : SubExpr, bound : Array[String], out : Array[String]) -> Unit {
  fn is_bound(name : String, bound : Array[String]) -> Bool {
    for candidate in bound {
      if candidate == name {
        return true
      }
    }
    false
  }
  fn record(name : String) -> Unit {
    if !is_bound(name, bound) && !out.contains(name) {
      out.push(name)
    }
  }
  fn with_bound(name : String, body : SubExpr) -> Unit {
    let extended = bound.copy()
    extended.push(name)
    collect_free_vars(body, extended, out)
  }
  match expr {
    SVar(name) => record(name)
    SCall(_, arguments) => {
      for arg in arguments {
        collect_free_vars(arg, bound, out)
      }
    }
    SCallExpr(callee, arguments) => {
      collect_free_vars(callee, bound, out)
      for arg in arguments {
        collect_free_vars(arg, bound, out)
      }
    }
    SBin(_, lhs, rhs) => {
      collect_free_vars(lhs, bound, out)
      collect_free_vars(rhs, bound, out)
    }
    SUn(_, operand) => collect_free_vars(operand, bound, out)
    SLet(name, rhs, body) => {
      collect_free_vars(rhs, bound, out)
      with_bound(name, body)
    }
    SLetMut(name, rhs, body) => {
      collect_free_vars(rhs, bound, out)
      with_bound(name, body)
    }
    SLetDiscard(rhs, body) => {
      collect_free_vars(rhs, bound, out)
      collect_free_vars(body, bound, out)
    }
    SIf(cond, then_expr, else_opt) => {
      collect_free_vars(cond, bound, out)
      collect_free_vars(then_expr, bound, out)
      match else_opt {
        Some(else_expr) => collect_free_vars(else_expr, bound, out)
        None => ()
      }
    }
    SMatch(scrutinee, cases) => {
      collect_free_vars(scrutinee, bound, out)
      for case_ in cases {
        match case_.pattern {
          SPBind(name) => with_bound(name, case_.body)
          SPConstr(_, arg_pats) => {
            let extended = bound.copy()
            for arg_pat in arg_pats {
              collect_pattern_bindings(arg_pat, extended)
            }
            collect_free_vars(case_.body, extended, out)
          }
          _ => collect_free_vars(case_.body, bound, out)
        }
      }
    }
    SStructLit(_, fields) => {
      for (_, field_expr) in fields {
        collect_free_vars(field_expr, bound, out)
      }
    }
    SField(receiver, _) => collect_free_vars(receiver, bound, out)
    SFieldSet(receiver, _, value, _) => {
      collect_free_vars(receiver, bound, out)
      collect_free_vars(value, bound, out)
    }
    SEnumConstr(_, arguments) => {
      for arg in arguments {
        collect_free_vars(arg, bound, out)
      }
    }
    SMethodCall(receiver, _, arguments) => {
      collect_free_vars(receiver, bound, out)
      for arg in arguments {
        collect_free_vars(arg, bound, out)
      }
    }
    SRaise(_, _, args) => {
      for arg in args {
        collect_free_vars(arg, bound, out)
      }
    }
    SHandle(body, _, clauses) => {
      collect_free_vars(body, bound, out)
      for clause in clauses {
        collect_free_vars(clause.body, bound, out)
      }
    }
    SResume(value_opt) => {
      match value_opt {
        Some(value) => collect_free_vars(value, bound, out)
        None => ()
      }
    }
    SReturn(value_opt) => {
      match value_opt {
        Some(value) => collect_free_vars(value, bound, out)
        None => ()
      }
    }
    SSeq(exprs, last_expr) => {
      for front in exprs {
        collect_free_vars(front, bound, out)
      }
      collect_free_vars(last_expr, bound, out)
    }
    SWhile(cond, body, _) => {
      collect_free_vars(cond, bound, out)
      collect_free_vars(body, bound, out)
    }
    SFor(name, init, cond_opt, step, body, _) => {
      collect_free_vars(init, bound, out)
      let extended = bound.copy()
      extended.push(name)
      match cond_opt {
        Some(cond) => collect_free_vars(cond, extended, out)
        None => ()
      }
      collect_free_vars(step, extended, out)
      collect_free_vars(body, extended, out)
    }
    SForEach(name, lo, hi, body, _, _, _) => {
      collect_free_vars(lo, bound, out)
      collect_free_vars(hi, bound, out)
      with_bound(name, body)
    }
    SForEachArray(name, iterable, body, _) => {
      collect_free_vars(iterable, bound, out)
      with_bound(name, body)
    }
    SAssign(name, rhs, _) => {
      record(name)
      collect_free_vars(rhs, bound, out)
    }
    SLabelledBlock(_, body) => collect_free_vars(body, bound, out)
    SStringLit(_) | SIntLit(_) | SBoolLit(_) | SUnitLit => ()
    SArrayLit(elements) => {
      for element in elements {
        collect_free_vars(element, bound, out)
      }
    }
    SIndexGet(array, index) => {
      collect_free_vars(array, bound, out)
      collect_free_vars(index, bound, out)
    }
    SIndexSet(array, index, value, _) => {
      collect_free_vars(array, bound, out)
      collect_free_vars(index, bound, out)
      collect_free_vars(value, bound, out)
    }
    SLength(target) => collect_free_vars(target, bound, out)
    SPush(target, value) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(value, bound, out)
    }
    SAppend(target, other) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(other, bound, out)
    }
    SMap(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SFilter(target, fun) => {
      collect_free_vars(target, bound, out)
      collect_free_vars(fun, bound, out)
    }
    SToString(target) => collect_free_vars(target, bound, out)
    SPrint(target, _) => collect_free_vars(target, bound, out)
    SParseInt(target) => collect_free_vars(target, bound, out)
    SClosure(params, _, body) => {
      let extended = bound.copy()
      for pair in params {
        let (param_name, _) = pair
        extended.push(param_name)
      }
      collect_free_vars(body, extended, out)
    }
    SBreak(_) | SContinue(_) => ()
    SRaise(_, _, args) => {
      for arg in args {
        collect_free_vars(arg, bound, out)
      }
    }
    SHandle(body, _, clauses) => {
      collect_free_vars(body, bound, out)
      for clause in clauses {
        collect_free_vars(clause.body, bound, out)
      }
    }
    SResume(value_opt) => {
      match value_opt {
        Some(value) => collect_free_vars(value, bound, out)
        None => ()
      }
    }
  }
}

///|
/// Rewrite a generic `SubFunc` with a concrete instantiation. The body
/// is shared verbatim; only the signature is substituted. `TyVar`s may
/// still appear inside the body only through nested generic calls,
/// which are instantiated at their call sites.
fn instantiate_func(func : SubFunc, values : Array[Ty]) -> SubFunc {
  let params : Array[(String, Ty)] = []
  for pair in func.params {
    let (name, param_ty) = pair
    params.push((name, subst_ty(param_ty, func.type_params, values)))
  }
  {
    name: func.name,
    type_params: [],
    constraints: [],
    params,
    ret: subst_ty(func.ret, func.type_params, values),
    body: func.body,
  }
}

///|
/// Record one instantiation request during typechecking. The key is
/// derived from the concrete values, so repeated calls with the same
/// types collapse to one instance.
fn record_instantiation(
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  name : String,
  values : Array[Ty],
) -> Unit {
  let key = instance_key(name, values)
  if !seen.contains(key) {
    seen.set(key, true)
    records.push((name, key, values))
  }
}

///|
fn instance_key(name : String, values : Array[Ty]) -> String {
  let mut result = name + "__"
  let mut first = true
  for value in values {
    if !first {
      result = result + "_"
    }
    first = false
    result = result + ty_name(value)
  }
  result
}

///|
/// Typecheck one function body and return its typed form. `generic`
/// maps generic function names to their declarations; instantiation
/// requests discovered by `check_expr_mut` are appended to `records`
/// (deduplicated via `seen`) for the worklist driver.
fn check_one_func(
  func : SubFunc,
  sigs : Map[String, FuncSig],
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  ctx : CheckCtx,
) -> TypedFunc raise FrontendError {
  let env : Map[String, Ty] = Map([])
  for pair in func.params {
    let (param_name, param_ty) = pair
    env.set(param_name, resolve_named_ty(param_ty, ctx.structs, ctx.enums))
  }
  let ret = resolve_named_ty(func.ret, ctx.structs, ctx.enums)
  let body = check_expr_mut(func.body, env, Map([]), [], sigs, ret, generic, records, seen, effects, None, ctx)
  expect_function_result(body.ty, ret, func.name)
  let resolved_params : Array[(String, Ty)] = []
  for pair in func.params {
    let (param_name, param_ty) = pair
    resolved_params.push((param_name, resolve_named_ty(param_ty, ctx.structs, ctx.enums)))
  }
  { name: func.name, params: resolved_params, ret, body }
}

///|
/// Check one `impl` declaration: synthesize a `SubFunc` named
/// `impl_<Trait>_<Type>_<method>` whose first parameter is
/// `self : <self type>` and typecheck it like an ordinary function.
/// Name of an impl's self type (guaranteed `TyNamed` by extraction).
fn impl_self_name(impl_decl : SubImpl) -> String raise FrontendError {
  match impl_decl.self_ty {
    TyNamed(name) => name
    TyStruct(name) | TyEnum(name) => name
    other =>
      raise FrontendError("internal typecheck error: impl self type is not a named type: \{ty_name(other)}")
  }
}

/// Substitute the impl's type parameters in a (method-level generic)
/// impl declaration, producing a concrete impl with the same self
/// type and trait.
fn instantiate_impl(decl : SubImpl, values : Array[Ty]) -> SubImpl {
  let params : Array[(String, Ty)] = []
  for pair in decl.params {
    let (name, param_ty) = pair
    params.push((name, subst_ty(param_ty, decl.type_params, values)))
  }
  {
    trait_name: decl.trait_name,
    self_ty: decl.self_ty,
    method: decl.method,
    type_params: [],
    constraints: [],
    params,
    ret: subst_ty(decl.ret, decl.type_params, values),
    body: decl.body,
  }
}

fn check_impl(
  impl_decl : SubImpl,
  sigs : Map[String, FuncSig],
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  ctx : CheckCtx,
) -> TypedFunc raise FrontendError {
  check_impl_with_name(impl_decl, impl_func_name(impl_decl), sigs, generic, records, seen, effects, ctx)
}

fn check_impl_with_name(
  impl_decl : SubImpl,
  func_name : String,
  sigs : Map[String, FuncSig],
  generic : Map[String, SubFunc],
  records : Array[(String, String, Array[Ty])],
  seen : Map[String, Bool],
  effects : Map[String, SubEffect],
  ctx : CheckCtx,
) -> TypedFunc raise FrontendError {
  let self_name = impl_self_name(impl_decl)
  let self_ty = TyNamed(self_name)
  let params : Array[(String, Ty)] = []
  params.push(("self", self_ty))
  for pair in impl_decl.params {
    params.push(pair)
  }
  // The parser reports no return type on an impl method whose
  // header omits `-> T`; inherit it from the trait declaration
  // (extract_impl stored `TyUnit` as a placeholder in that case).
  // For a generic impl instance the trait method's return type must
  // be substituted with the instance's type arguments.
  let ret = match impl_decl.ret {
    TyUnit => {
      let trait_decl = match ctx.traits.get(impl_decl.trait_name) {
        Some(decl) => decl
        None => raise FrontendError("internal typecheck error: unknown trait '\{impl_decl.trait_name}'")
      }
      let trait_method = match find_trait_method(trait_decl, impl_decl.method) {
        Some(method) => method
        None => raise FrontendError("internal typecheck error: trait '\{impl_decl.trait_name}' has no method '\{impl_decl.method}'")
      }
      match trait_method.ret {
        TyNamed(name) if name == "Self" => self_ty
        _ => trait_method.ret
      }
    }
    other => other
  }
  let func : SubFunc = {
    name: func_name,
    type_params: [],
    constraints: [],
    params,
    ret,
    body: impl_decl.body,
  }
  check_one_func(func, sigs, generic, records, seen, effects, ctx)
}

///|
/// Lowered name for an impl method function.
fn impl_func_name(impl_decl : SubImpl) -> String raise FrontendError {
  "impl_" + impl_decl.trait_name + "_" + impl_self_name(impl_decl) + "_" + impl_decl.method
}

///|
/// Monomorphization driver. Plain functions are typechecked first
/// against the full signature table (generic entries carry their
/// `TyVar` patterns). Each generic call site instantiates its callee
/// by unification in `check_expr_mut` and records the request; the
/// driver then typechecks the instantiated copy, which may itself
/// record further instantiations (recursion, nested generics). A
/// generic function with no call sites is dropped. Instances are
/// named `name__T1_T2` (e.g. `id__Int`, `head__Bool`).
fn check_program(program : SubProgram) -> TypedProgram raise FrontendError {
  let effects : Map[String, SubEffect] = Map([])
  for effect in program.effects {
    effects.set(effect.name, effect)
  }
  // ---- struct / enum / trait / impl tables ----
  let structs : Map[String, SubStruct] = Map([])
  for decl in program.structs {
    if structs.contains(decl.name) {
      raise FrontendError("duplicate type definition '\{decl.name}'")
    }
    let field_names : Array[String] = []
    for field in decl.fields {
      if field_names.contains(field.name) {
        raise FrontendError("duplicate field '\{field.name}' in struct '\{decl.name}'")
      }
      field_names.push(field.name)
    }
    structs.set(decl.name, decl)
  }
  let enums : Map[String, SubEnum] = Map([])
  let variant_owners : Map[String, String] = Map([])
  for decl in program.enums {
    if enums.contains(decl.name) || structs.contains(decl.name) {
      raise FrontendError("duplicate type definition '\{decl.name}'")
    }
    for variant in decl.variants {
      if variant_owners.contains(variant.name) {
        raise FrontendError(
          "duplicate variant name '\{variant.name}' (already declared in enum '\{variant_owners.get(variant.name).unwrap_or("")}')",
        )
      }
      variant_owners.set(variant.name, decl.name)
      for arg_ty in variant.args {
        match arg_ty {
          TyInt | TyBool | TyString | TyArray(_) | TyNamed(_) => ()
          _ =>
            raise FrontendError(
              "enum '\{decl.name}' variant '\{variant.name}' has unsupported argument type \{ty_name(arg_ty)}; enum variant arguments must be Int, Bool, String, Array[...] or a named struct/enum type in the subset",
            )
        }
      }
    }
    enums.set(decl.name, decl)
  }
  // Validate struct field types now that all enums are known (field
  // types may name an enum declared later in the file). Heap-object
  // fields (String, Array[...], named struct/enum) are supported:
  // struct/enum objects carry a per-type drop helper that decrefs
  // their counted fields when the object reaches refcount zero
  // (see `lower_drop_helper`).
  for decl in program.structs {
    for field in decl.fields {
      let _ = resolve_named_ty(field.ty, structs, enums)
    }
  }
  // Struct/enum types reachable through a struct field or enum
  // variant argument must themselves be declared; `resolve_named_ty`
  // above already rejects unknown names. Function types remain
  // rejected in field/variant positions (they are not heap-counted
  // in the same way and have no drop helper).
  for decl in program.structs {
    for field in decl.fields {
      check_heap_field_type(field.ty, structs, enums, "struct '\{decl.name}' field '\{field.name}'")
    }
  }
  for decl in program.enums {
    for variant in decl.variants {
      for arg_ty in variant.args {
        check_heap_field_type(arg_ty, structs, enums, "enum '\{decl.name}' variant '\{variant.name}' argument")
      }
    }
  }
  let traits : Map[String, SubTrait] = Map([])
  for decl in program.traits {
    if traits.contains(decl.name) {
      raise FrontendError("duplicate trait definition '\{decl.name}'")
    }
    traits.set(decl.name, decl)
  }
  let impls : Map[String, SubImpl] = Map([])
  let impl_func_names : Map[String, Bool] = Map([])
  for impl_decl in program.impls {
    let trait_decl = match traits.get(impl_decl.trait_name) {
      Some(decl) => decl
      None => raise FrontendError("impl for unknown trait '\{impl_decl.trait_name}'")
    }
    let trait_method = match find_trait_method(trait_decl, impl_decl.method) {
      Some(method) => method
      None =>
        raise FrontendError(
          "trait '\{impl_decl.trait_name}' has no method '\{impl_decl.method}'",
        )
    }
    let self_name = impl_self_name(impl_decl)
    if !structs.contains(self_name) && !enums.contains(self_name) {
      raise FrontendError("impl self type '\{self_name}' is not a declared struct or enum")
    }
    if impl_decl.params.length() != trait_method.params.length() {
      raise FrontendError(
        "impl of '\{impl_decl.trait_name}.\{impl_decl.method}' for '\{self_name}' has \{impl_decl.params.length()} parameter(s), but the trait declares \{trait_method.params.length()}",
      )
    }
    if impl_decl.type_params.length() != trait_method.type_params.length() {
      raise FrontendError(
        "impl of '\{impl_decl.trait_name}.\{impl_decl.method}' for '\{self_name}' declares \{impl_decl.type_params.length()} type parameter(s), but the trait method declares \{trait_method.type_params.length()}",
      )
    }
    for (param, trait_name) in impl_decl.constraints {
      if !impl_decl.type_params.contains(param) {
        raise FrontendError(
          "impl of '\{impl_decl.trait_name}.\{impl_decl.method}' for '\{self_name}' constrains unknown type parameter '\{param}'",
        )
      }
      if !traits.contains(trait_name) {
        raise FrontendError(
          "impl of '\{impl_decl.trait_name}.\{impl_decl.method}' for '\{self_name}' has a constraint on '\{param}' requiring unknown trait '\{trait_name}'",
        )
      }
    }
    let key = impl_key(self_name, impl_decl.method)
    if impls.contains(key) {
      raise FrontendError("duplicate impl of method '\{impl_decl.method}' for type '\{self_name}'")
    }
    impls.set(key, impl_decl)
    let lowered = impl_func_name(impl_decl)
    if impl_func_names.contains(lowered) {
      raise FrontendError("duplicate impl function '\{lowered}'")
    }
    impl_func_names.set(lowered, true)
  }
  let generic_impls : Map[String, SubImpl] = Map([])
  let impl_records : Array[(String, Array[Ty])] = []
  let impl_seen : Map[String, Bool] = Map([])
  for impl_decl in program.impls {
    if impl_decl.type_params.length() != 0 {
      generic_impls.set(impl_func_name(impl_decl), impl_decl)
    }
  }
  let ctx : CheckCtx = {
    structs,
    enums,
    traits,
    impls,
    generic_impls,
    impl_records,
    impl_seen,
    enum_decls: program.enums,
  }
  let sigs : Map[String, FuncSig] = Map([])
  let generic : Map[String, SubFunc] = Map([])
  let plain : Array[SubFunc] = []
  for func in program.funcs {
    if sigs.contains(func.name) {
      raise FrontendError("duplicate function definition '\{func.name}'")
    }
    let param_tys : Array[Ty] = []
    for pair in func.params {
      let (_, param_ty) = pair
      param_tys.push(resolve_named_ty(param_ty, structs, enums))
    }
    sigs.set(func.name, {
      type_params: func.type_params,
      constraints: func.constraints,
      params: param_tys,
      ret: resolve_named_ty(func.ret, structs, enums),
    })
    if func.type_params.length() == 0 {
      plain.push(func)
    } else {
      generic.set(func.name, func)
    }
  }
  let records : Array[(String, String, Array[Ty])] = []
  let seen : Map[String, Bool] = Map([])
  let typed_funcs : Array[TypedFunc] = []
  for func in plain {
    typed_funcs.push(check_one_func(func, sigs, generic, records, seen, effects, ctx))
  }
  for impl_decl in program.impls {
    if impl_decl.type_params.length() == 0 {
      typed_funcs.push(check_impl(impl_decl, sigs, generic, records, seen, effects, ctx))
    }
    // Generic impls are checked lazily, once per instantiated type
    // argument combination, by the worklist below.
  }
  // Worklist over discovered instantiations. The cursor grows as new
  // records are appended while checking instances.
  let mut cursor = 0
  while cursor < records.length() {
    let (name, _key, values) = records[cursor]
    cursor = cursor + 1
    let base = match generic.get(name) {
      Some(func) => func
      None => continue
    }
    let instance = instantiate_func(base, values)
    // `instantiate_func` keeps the base name; rename to the instance
    // key so `lower` can resolve it and the C driver can call it.
    let renamed : SubFunc = {
      name: instance_key(name, values),
      type_params: [],
      constraints: [],
      params: instance.params,
      ret: instance.ret,
      body: instance.body,
    }
    // Register the instance signature so nested calls to the same
    // generic from this body resolve against the concrete signature.
    let instance_param_tys : Array[Ty] = []
    for pair in renamed.params {
      let (_, param_ty) = pair
      instance_param_tys.push(param_ty)
    }
    sigs.set(renamed.name, {
      type_params: [],
      constraints: [],
      params: instance_param_tys,
      ret: renamed.ret,
    })
    typed_funcs.push(check_one_func(renamed, sigs, generic, records, seen, effects, ctx))
  }
  // Worklist over generic impl instantiations discovered by method
  // call sites (see SMethodCall). Each instance is checked once.
  let mut impl_cursor = 0
  while impl_cursor < ctx.impl_records.length() {
    let (base_name, values) = ctx.impl_records[impl_cursor]
    impl_cursor = impl_cursor + 1
    let base = match ctx.generic_impls.get(base_name) {
      Some(decl) => decl
      None => continue
    }
    let instantiated = instantiate_impl(base, values)
    let instance_name = instance_key(base_name, values)
    typed_funcs.push(check_impl_with_name(instantiated, instance_name, sigs, generic, records, seen, effects, ctx))
  }
  { funcs: typed_funcs, effects: program.effects, structs: program.structs, enums: program.enums }
}