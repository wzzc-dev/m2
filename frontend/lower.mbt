///|

///|
priv struct Lowerer {
  ctx : @IR.Context
  builder : @IR.IRBuilder
  i32_ty : @IR.Int32Type
  i64_ty : @IR.Int64Type
  i1_ty : @IR.Int1Type
  i16_ty : @IR.Int16Type
  f32_ty : @IR.FloatType
  f64_ty : @IR.DoubleType
  ptr_ty : @IR.PointerType
  void_ty : @IR.VoidType
  funcs : Map[String, @IR.Function]
  runtime_funcs : Map[String, @IR.Function]
  mut block_counter : Int32
  /// Global handler-stack pointer (see `lower_handle`).
  mut handler_stack : @IR.GlobalVariable?
  /// Global `raise` channel: flag (i32, 0 = none / 1 = raised) and
  /// payload (ptr, a fresh owned String). A `raise`-declared
  /// function stores the payload here on `raise` / fallible
  /// `parse_*` failure and returns a dummy value; its callers check
  /// the flag immediately after the call and branch to the nearest
  /// `try` catch block (see `lower_function` / `TECall`).
  mut raise_flag : @IR.GlobalVariable?
  mut raise_msg : @IR.GlobalVariable?
  /// Global variables backing degraded top-level `let`s
  /// (non-foldable initializers): mangled declaration name ->
  /// storage. Reads load the slot; `mb_init_top_lets()` stores the
  /// initializer values once, in dependency order.
  top_let_globals : Map[String, @IR.GlobalVariable]
  /// Effect name -> index (declaration order).
  effect_ids : Map[String, Int32]
  /// Open `let`/`let mut` scopes of counted bindings (see `OwnedBinding`).
  mut drop_scopes : Array[Array[OwnedBinding]]
  /// In-scope bound Iter cursors, innermost last: name -> the
  /// persistent cursor its `TELet` built. A `TEVar` of an Iter
  /// type borrows the cursor through `build_iter_cursor`; the
  /// binding's scope cleans it up when the `let` ends. Saved and
  /// restored by `lower_function` so nested function lowering
  /// never sees another function's bindings.
  mut iter_bindings : Array[(String, IterCursor)]
  /// Open `handle` frames on the global handler stack (see
  /// `HandleState`). Early exits (`return`/`break`/`continue`) restore
  /// the saved stack head and release the frames they unwind through
  /// (see `unwind_handles`); normal completion does so in
  /// `lower_handle`.
  mut handle_frames : Array[HandleState]
  /// Struct layouts: name -> fields in declaration order.
  struct_fields : Map[String, Array[SubStructField]]
  /// Enum layouts: name -> variants in declaration order.
  enum_variants : Map[String, Array[SubVariant]]
  /// Layout table word offsets: struct/enum name -> word offset of
  /// the first variant's entry in the flattened static
  /// `moonbit_layout_table_data` (see `lower_layout_table`). A
  /// header's layout index is a word offset, not an entry ordinal:
  /// the official runtime indexes the flattened array directly
  /// (`Moonbit_header_layout` in `moonbit-native-runtime/runtime.c`), so
  /// offsets are computed from the payload shapes before any
  /// function is lowered. Enums additionally record every variant's
  /// offset in `layout_variant_offsets`.
  layout_ids : Map[String, Int32]
  /// Enum name -> per-variant word offsets, parallel to the enum's
  /// `variants` (index = tag).
  layout_variant_offsets : Map[String, Array[Int32]]
  /// Closure environment layouts: capture signature key ->
  /// (word offset, struct type, counted capture field indices with
  /// their resolved types). One entry per distinct capture
  /// signature seen while lowering; `lower_layout_table` records
  /// the counted captures into the static `moonbit_layout_table`
  /// so the official `moonbit_drop_object` drops them.
  closure_layouts : Map[String, (Int32, @IR.StructType, Array[(Int32, ResTy)])]
  /// Next free word offset for closure environments: starts at the
  /// total word count of the static layouts assigned in
  /// `lower_program` and advances by each new environment's entry
  /// size (`2 + counted captures`).
  mut next_closure_layout_id : Int32
  /// Open `try` handlers (innermost last): each entry is the
  /// payload slot and catch block of one `TETry`. `TERaise` and
  /// fallible `parse_*` calls branch to the innermost entry.
  /// Independent of `handle_frames` (effect handlers).
  mut try_handlers : Array[TryHandler]
  /// Names of functions declared with an error type (`-> T raise`):
  /// `TECall` to one of these checks the global raise flag after
  /// the call (see `lower_function`).
  raising_funcs : Map[String, Bool]
  /// Typed functions by name, for `#intrinsic` chain-root
  /// substitution in `build_iter_cursor` (see `iter_intrinsic_body`).
  func_bodies : Map[String, TypedFunc]
}

///|
/// One open `try` expression (or a `raise`-declared function's
/// `raise_exit` handler): the alloca holding the raised `Failure`
/// payload (a `String` ptr) and the block that matches it. Both are
/// defined in the block that entered the `try`, which dominates
/// every block of the body, so a raise anywhere in the body can
/// store into the slot and branch to the catch block.
priv struct TryHandler {
  payload_slot : &@IR.Value
  catch_bb : @IR.BasicBlock
  /// True for the handler installed by `lower_function` for a
  /// `raise`-declared function: `lower_raise` / `lower_parse` store
  /// the payload in the global `raise` channel and branch to
  /// `raise_exit`, which returns a dummy value; the nearest `try`
  /// call site consumes the global payload.
  raise_exit : Bool
}

///|
/// A jump target currently being lowered, innermost last: a loop or a
/// plain labelled block `label~: { ... }`. `break` branches to
/// `merge_bb`; `continue` branches to `continue_bb` (the condition block
/// for `while`/`for x in`, the step block for C-style `for`). Plain
/// blocks have no `continue` destination (typecheck rejects
/// `continue` targeting a block, core 4112); their `continue_bb`
/// field is unused and mirrors `merge_bb` so the record stays uniform.
priv struct LoopTarget {
  label : String?
  is_loop : Bool
  merge_bb : @IR.BasicBlock
  continue_bb : @IR.BasicBlock
  /// `drop_scopes` depth at loop entry; `break`/`continue` unwind
  /// every scope pushed after it.
  scope_depth : Int32
  /// `handle_frames` depth at loop entry; `break`/`continue` restore
  /// the handler stack to this depth.
  handle_depth : Int32
  /// For a valued target (a labelled block or a loop with a
  /// `nobreak` block): every `break` value that reaches `merge_bb`,
  /// as (predecessor block, value) pairs, in lowering order.
  /// `None` for Unit targets. The merge joins these with the
  /// fall-through predecessor through `join_branches`; a `break`
  /// appends its own entry before branching.
  break_vals : Array[(@IR.BasicBlock, &@IR.Value)]?
  /// Init-binder alloca slots for loops whose binders are rebound
  /// by `continue`: the C-style `for` binders, `for x in ...; init`
  /// binders, and iterator-form `for x = expr` binders. A valued
  /// `continue` stores its values here before branching to the
  /// loop's re-entry block; an empty array for `while`, ranges and
  /// labelled blocks.
  binder_slots : Array[&@IR.Value]
  /// Iterator-form only: the body block that a valued `continue`
  /// branches to (skipping init re-evaluation). `None` for every
  /// other loop, where a valued `continue` never occurs.
  valued_continue_bb : @IR.BasicBlock?
}

///|
/// One open `handle` expression: the handler-stack head saved before
/// its frames were pushed, and the SSA frame pointers pushed for its
/// clauses (in push order). Restoring pops the global stack head
/// back to `saved_head` and releases each frame (its clause closure's
/// owned reference dropped, the raw frame block freed). Both values
/// are SSA values defined in the block that pushed the frames, which
/// dominates every block of the handled body (including early-exit
/// blocks), so they are valid uses wherever restore runs.
priv struct HandleState {
  saved_head : &@IR.Value
  frames : Array[&@IR.Value]
}

///|
/// A counted (heap-object) binding whose `let` scope is still open at
/// the current lowering point. `drop_scopes` holds one array per
/// `TELet`/`TELetMut` nesting level (innermost last), each listing the
/// counted bindings introduced by that level in introduction order.
/// When a level's body finishes normally, its bindings are decref'd in
/// reverse order (LIFO). `value` is the owned SSA value for immutable
/// `let` bindings; `slot` is the alloca for `let mut` bindings, whose
/// current value is loaded at drop time (the slot may have been
/// reassigned). Early exits (`return`, `break`, `continue`) drop the
/// scopes they unwind through instead (see `TEReturn`, `TEBreak`,
/// `TEContinue`).
priv struct OwnedBinding {
  ty : ResTy
  value : &@IR.Value?
  slot : &@IR.Value?
  /// A bound Iter's persistent cursor, owned by this binding's
  /// scope. Dropping the binding cleans the cursor up (releasing
  /// the source references it took at setup); consumers that pull
  /// through the binding borrow the cursor instead (see
  /// `BorrowedCursor`).
  cursor : IterCursor?
}

///|
fn Lowerer::fresh_name(self : Lowerer, prefix : String) -> String {
  self.block_counter = self.block_counter + 1
  "\{prefix}_\{self.block_counter}"
}

///|
fn Lowerer::add_block(
  self : Lowerer,
  func : @IR.Function,
  prefix : String,
) -> @IR.BasicBlock {
  func.addBasicBlock(name=self.fresh_name(prefix))
}

///|
fn Lowerer::return_type_for_ty(
  self : Lowerer,
  ty : Ty,
) -> &@IR.Type raise FrontendError {
  match ty {
    TyInt | TyUInt | TyInt16 | TyUInt16 | TyByte | TyChar =>
      (self.i32_ty : &@IR.Type)
    TyInt64 | TyUInt64 => (self.i64_ty : &@IR.Type)
    TyFloat => (self.f32_ty : &@IR.Type)
    TyDouble => (self.f64_ty : &@IR.Type)
    TyBool => (self.i1_ty : &@IR.Type)
    TyUnit => (self.void_ty : &@IR.Type)
    TyArray(_)
    | TyFixedArray(_)
    | TyArrayView(_)
    | TyMutArrayView(_)
    | TyMap(_, _)
    | TySet(_)
    | TyString
    | TyBytes
    | TyBytesView
    | TyStringView
    | TyV128
    | TyReadOnlyArray(_)
    | TyUninitializedArray(_)
    | TyFn(_, _)
    | TyStruct(_)
    | TyEnum(_)
    | TyTuple(_)
    | TyError
    | TySourceLoc
    | TyAny
    | TyObject(_) => (self.ptr_ty : &@IR.Type)
    TyNamed(name) =>
      raise FrontendError(
        "internal lowering error: unresolved named type '\{name}' reached lowering",
      )
    TyNamedArgs(name, _) =>
      raise FrontendError(
        "internal lowering error: unresolved generic named type '\{name}' reached lowering",
      )
    TyVar(name) =>
      raise FrontendError(
        "internal lowering error: uninstantiated type parameter '\{name}' reached lowering",
      )
    // A `#intrinsic` chain-root declaration (`Iter[T]` return) is
    // declared as a `ptr`-returning function that lowering never
    // emits a call for: consumers build the cursor directly from
    // the synthesized body instead (see `build_iter_cursor`).
    TyIter(_) => (self.ptr_ty : &@IR.Type)
  }
}

///|
fn Lowerer::param_type_for_ty(
  self : Lowerer,
  ty : Ty,
) -> &@IR.Type raise FrontendError {
  match ty {
    TyInt | TyUInt | TyInt16 | TyUInt16 | TyByte | TyChar =>
      (self.i32_ty : &@IR.Type)
    TyInt64 | TyUInt64 => (self.i64_ty : &@IR.Type)
    TyFloat => (self.f32_ty : &@IR.Type)
    TyDouble => (self.f64_ty : &@IR.Type)
    TyBool => (self.i1_ty : &@IR.Type)
    TyUnit => (self.ptr_ty : &@IR.Type)
    TyArray(_)
    | TyFixedArray(_)
    | TyArrayView(_)
    | TyMutArrayView(_)
    | TyMap(_, _)
    | TySet(_)
    | TyString
    | TyBytes
    | TyBytesView
    | TyStringView
    | TyV128
    | TyReadOnlyArray(_)
    | TyUninitializedArray(_)
    | TyFn(_, _)
    | TyStruct(_)
    | TyEnum(_)
    | TyTuple(_)
    | TyError
    | TySourceLoc
    | TyAny
    | TyObject(_) => (self.ptr_ty : &@IR.Type)
    TyNamed(name) =>
      raise FrontendError(
        "internal lowering error: unresolved named type '\{name}' reached lowering",
      )
    TyNamedArgs(name, _) =>
      raise FrontendError(
        "internal lowering error: unresolved generic named type '\{name}' reached lowering",
      )
    TyVar(name) =>
      raise FrontendError(
        "internal lowering error: uninstantiated type parameter '\{name}' reached lowering",
      )
    TyIter(_) =>
      raise FrontendError(
        "internal lowering error: Iter type reached lowering as a value type",
      )
  }
}

///|
fn Lowerer::phi_type(
  self : Lowerer,
  ty : ResTy,
) -> &@IR.Type raise FrontendError {
  match ty {
    ResInt | ResUInt | ResInt16 | ResUInt16 | ResByte | ResChar =>
      (self.i32_ty : &@IR.Type)
    ResInt64 | ResUInt64 => (self.i64_ty : &@IR.Type)
    ResFloat => (self.f32_ty : &@IR.Type)
    ResDouble => (self.f64_ty : &@IR.Type)
    ResBool => (self.i1_ty : &@IR.Type)
    ResArray(_)
    | ResFixedArray(_)
    | ResUninitializedArray(_)
    | ResArrayView(_)
    | ResMutArrayView(_)
    | ResMap(_, _)
    | ResSet(_)
    | ResString
    | ResBytes
    | ResBytesView
    | ResStringView
    | ResV128
    | ResReadOnlyArray(_)
    | ResFn(_, _)
    | ResStruct(_)
    | ResEnum(_)
    | ResTuple(_)
    | ResError
    | ResSourceLoc
    | ResAny
    | ResObject(_) => (self.ptr_ty : &@IR.Type)
    _ =>
      raise FrontendError(
        "internal lowering error: no PHI type for \{res_name(ty)}",
      )
  }
}

///|
/// IR type of a value type (used for `alloca`, `load`, `store`, PHI).
fn Lowerer::value_type(
  self : Lowerer,
  ty : ResTy,
) -> &@IR.Type raise FrontendError {
  match ty {
    ResInt | ResUInt | ResInt16 | ResUInt16 | ResByte | ResChar =>
      (self.i32_ty : &@IR.Type)
    ResInt64 | ResUInt64 => (self.i64_ty : &@IR.Type)
    ResFloat => (self.f32_ty : &@IR.Type)
    ResDouble => (self.f64_ty : &@IR.Type)
    ResBool => (self.i1_ty : &@IR.Type)
    ResArray(_)
    | ResFixedArray(_)
    | ResUninitializedArray(_)
    | ResArrayView(_)
    | ResMutArrayView(_)
    | ResMap(_, _)
    | ResSet(_)
    | ResString
    | ResBytes
    | ResBytesView
    | ResStringView
    | ResV128
    | ResReadOnlyArray(_)
    | ResFn(_, _)
    | ResStruct(_)
    | ResEnum(_)
    | ResTuple(_)
    | ResError
    | ResSourceLoc
    | ResAny
    | ResObject(_) => (self.ptr_ty : &@IR.Type)
    _ =>
      raise FrontendError(
        "internal lowering error: no value type for \{res_name(ty)}",
      )
  }
}

///|
/// IR type of an array element.
fn Lowerer::elem_type(
  self : Lowerer,
  elem : ResTy,
) -> &@IR.Type raise FrontendError {
  match elem {
    ResInt | ResUInt | ResInt16 | ResUInt16 | ResByte | ResChar =>
      (self.i32_ty : &@IR.Type)
    ResInt64 | ResUInt64 => (self.i64_ty : &@IR.Type)
    ResFloat => (self.f32_ty : &@IR.Type)
    ResDouble => (self.f64_ty : &@IR.Type)
    ResBool => (self.i1_ty : &@IR.Type)
    ResArray(_)
    | ResArrayView(_)
    | ResMutArrayView(_)
    | ResString
    | ResBytes
    | ResBytesView
    | ResStringView
    | ResV128
    | ResReadOnlyArray(_)
    | ResFn(_, _)
    | ResStruct(_)
    | ResEnum(_)
    | ResTuple(_)
    | ResError
    | ResSourceLoc
    | ResAny
    | ResObject(_)
    | ResMap(_, _)
    | ResSet(_) => (self.ptr_ty : &@IR.Type)
    _ =>
      raise FrontendError(
        "internal lowering error: unsupported array element type \{res_name(elem)}",
      )
  }
}

///|
/// Look up a runtime declaration registered in `lower_program`. All
/// runtime functions are declarations (no basic blocks); MoonMIR treats
/// them as external symbols and emits plain calls.
fn Lowerer::runtime_func(
  self : Lowerer,
  name : String,
) -> @IR.Function raise FrontendError {
  match self.runtime_funcs.get(name) {
    Some(func) => func
    None =>
      raise FrontendError(
        "internal lowering error: missing runtime function '\{name}'",
      )
  }
}

///|
/// Call a `ptr`-returning runtime function whose result is a heap object.
fn Lowerer::call_runtime_ptr(
  self : Lowerer,
  name : String,
  args : Array[&@IR.Value],
) -> &@IR.Value raise {
  let call = self.builder.createCall(self.runtime_func(name), args)
  (call : &@IR.Value)
}

///|
/// Call a runtime function whose return type is not `ptr` (a scalar
/// result or `void`).
fn Lowerer::call_runtime(
  self : Lowerer,
  name : String,
  args : Array[&@IR.Value],
) -> &@IR.Value raise {
  let call = self.builder.createCall(self.runtime_func(name), args)
  (call : &@IR.Value)
}

///|
/// Emit `moonbit_incref` for a counted heap object (including
/// `ResFn` closure environments, which are INDEXED-layout
/// objects). No-op
/// for scalar/Unit types. Callers must guarantee `value` is a live
/// counted pointer.
fn Lowerer::incref(
  self : Lowerer,
  ty : ResTy,
  value : &@IR.Value,
) -> Unit raise {
  if is_counted_ty(ty) {
    let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [value])
  }
}

///|
/// Keep a discarded value from becoming an unused PHI. MoonMIR's
/// binding pass skips instructions with no users, but its PHI
/// translation still registers the PHI into its predecessors and
/// `phi_elimination` then fails on the unbound destination — so a
/// branch-joined value (e.g. from `if`/`match`/`get_or_init`) that
/// is dropped without a consumer crashes the riscv64/aarch64
/// backends. Emit a side-effect-free `value + 0` / `value * 1` /
/// `value == value` for scalar PHIs so the PHI has a real user.
/// Counted values are already used by their drop call, and
/// non-PHI values need no help (the binding pass skips only
/// instructions, and the PHI is the only one whose translation
/// later looks the destination up).
fn Lowerer::keep_phi_used(
  self : Lowerer,
  ty : ResTy,
  value : &@IR.Value,
) -> Unit raise {
  if @IR.Value::tryAsInstEnum(value) is Some(PHINode(_)) {
    match ty {
      ResInt | ResUInt | ResInt16 | ResUInt16 | ResByte | ResChar => {
        let _ = self.builder.createAdd(
          value,
          (self.ctx.getConstInt32(0) : &@IR.Value),
        )
      }
      ResInt64 | ResUInt64 => {
        let _ = self.builder.createAdd(
          value,
          (self.ctx.getConstInt64(0) : &@IR.Value),
        )
      }
      ResFloat => {
        let _ = self.builder.createFAdd(
          value,
          (self.ctx.getConstFloat(Float::from_double(0.0)) : &@IR.Value),
        )
      }
      ResDouble => {
        let _ = self.builder.createFAdd(
          value,
          (self.ctx.getConstDouble(0.0) : &@IR.Value),
        )
      }
      ResBool => {
        let _ = self.builder.createICmpEQ(value, value)
      }
      _ => ()
    }
  }
}

///|
/// Emit `moonbit_decref` for a counted heap object. No-op for
/// scalar/Unit types. The official runtime's `moonbit_drop_object`
/// (driven by the static `moonbit_layout_table` installed by
/// `mb_init_layouts_entry`) scans INDEXED layouts, so closure
/// environments, structs and enums all drop through this one call.
fn Lowerer::decref(
  self : Lowerer,
  ty : ResTy,
  value : &@IR.Value,
) -> Unit raise {
  if is_counted_ty(ty) {
    let _ = self.builder.createCall(self.runtime_func("moonbit_decref"), [value])
  }
}

///|
/// Whether `ty` is a reference-counted heap-object type that can be
/// stored as an element of a reference array (`String` or any
/// `Array[...]`). Value elements (`Int`/`Bool`) are plain values.
fn is_ref_elem(ty : ResTy) -> Bool {
  match ty {
    ResString
    | ResArray(_)
    | ResFixedArray(_)
    | ResUninitializedArray(_)
    | ResArrayView(_)
    | ResMutArrayView(_)
    | ResBytesView
    | ResStringView
    | ResV128
    | ResReadOnlyArray(_)
    | ResStruct(_)
    | ResEnum(_)
    | ResTuple(_)
    | ResFn(_, _) => true
    _ => false
  }
}

///|
/// Drop one counted value. With the official runtime, a single
/// `moonbit_decref` suffices for every counted type: when the
/// refcount reaches zero, `moonbit_drop_object` scans the object's
/// children from the static `moonbit_layout_table` (REGULAR
/// objects) or decrefs REF_ARRAY elements and frees the shell.
/// No-op for scalars (see `decref`).
fn Lowerer::drop_value(
  self : Lowerer,
  ty : ResTy,
  value : &@IR.Value,
) -> Unit raise {
  self.decref(ty, value)
}

///|
/// Drop one binding: load the current value from its alloca slot for
/// `let mut` bindings, or decref the stored SSA value for `let`
/// bindings. No-op when the block is already terminated.
fn Lowerer::drop_binding(self : Lowerer, binding : OwnedBinding) -> Unit raise {
  if self.block_terminated() {
    return
  }
  match binding.cursor {
    Some(cursor) => self.iter_cursor_cleanup(cursor)
    None => ()
  }
  match binding.slot {
    Some(slot) => {
      let value = self.builder.createLoad(self.alloca_type(binding.ty), slot)
      self.drop_value(binding.ty, value)
    }
    None =>
      match binding.value {
        Some(value) => self.drop_value(binding.ty, value)
        None => ()
      }
  }
}

///|
/// Drop every counted binding of one scope, in reverse introduction
/// order. The scope must already have been popped from
/// `self.drop_scopes`.
fn Lowerer::drop_scope(
  self : Lowerer,
  scope : Array[OwnedBinding],
) -> Unit raise {
  let mut i = scope.length()
  while i > 0 {
    i = i - 1
    self.drop_binding(scope[i])
  }
}

///|
/// Pop the innermost scope without dropping it.
fn Lowerer::pop_scope(self : Lowerer) -> Array[OwnedBinding] {
  let scope = self.drop_scopes[self.drop_scopes.length() - 1]
  let rest : Array[Array[OwnedBinding]] = []
  let mut i = 0
  while i < self.drop_scopes.length() - 1 {
    rest.push(self.drop_scopes[i])
    i = i + 1
  }
  self.drop_scopes = rest
  scope
}

///|
/// Drop and pop every open scope above depth `keep`. Used by
/// `return`/`break`/`continue` to unwind the scopes they exit; scopes
/// at or below `keep` remain enclosing the target and keep their own
/// fall-through drop. The drop happens in the current (terminating)
/// block only; the enclosing `TELet` frame still emits its
/// fall-through drop for the non-terminating merge path, distinguished
/// by `block_terminated()`.
fn Lowerer::unwind_scopes(self : Lowerer, keep : Int32) -> Unit raise {
  while self.drop_scopes.length() > keep {
    let scope = self.pop_scope()
    self.drop_scope(scope)
  }
}

///|
/// Restore the global handler-stack head saved by one open `handle`
/// and release its frames: each frame's clause closure (owned by the
/// frame) is dropped and the raw frame block is freed.
fn Lowerer::restore_handle(self : Lowerer, state : HandleState) -> Unit raise {
  let stack_var = self.handler_stack_var()
  let _ = self.builder.createStore(state.saved_head, (stack_var : &@IR.Value))
  let mut i = state.frames.length()
  while i > 0 {
    i = i - 1
    let frame = state.frames[i]
    let handler_fn = self.frame_load(frame, 3, self.ptr_ty)
    self.drop_value(ResFn([], ResUnit), handler_fn)
    let _ = self.builder.createCall(
      self.runtime_func("moonbit_deferred_free"),
      [frame],
    )
  }
}

///|
/// Pop and restore every open `handle` above depth `keep`. Used by
/// `return`/`break`/`continue` to unwind the handler stack they exit;
/// `handle`s at or below `keep` keep their own fall-through restore
/// in `lower_handle`.
fn Lowerer::unwind_handles(self : Lowerer, keep : Int32) -> Unit raise {
  while self.handle_frames.length() > keep {
    let state = self.handle_frames[self.handle_frames.length() - 1]
    let rest : Array[HandleState] = []
    let mut i = 0
    while i < self.handle_frames.length() - 1 {
      rest.push(self.handle_frames[i])
      i = i + 1
    }
    self.handle_frames = rest
    self.restore_handle(state)
  }
}

///|
/// Word offset of the layout entry for a struct, tuple shape, view
/// or container instantiation, assigned in `lower_program` before
/// any function is lowered. The generated static
/// `moonbit_layout_table_data` is indexed by word offset (see
/// `lower_layout_table`), so this value is what the header `meta`
/// must encode. For an enum, this is the offset of its first
/// variant's entry; use `layout_variant_offset` for other variants.
fn Lowerer::layout_id_of(
  self : Lowerer,
  name : String,
) -> Int32 raise FrontendError {
  match self.layout_ids.get(name) {
    Some(id) => id
    None =>
      raise FrontendError("internal lowering error: no layout id for '\{name}'")
  }
}

///|
/// Word offset of variant `tag` of enum `name` in the flattened
/// `moonbit_layout_table_data`. Variant entries are laid out in
/// declaration order, each `2 + counted_arg_count` words long, so
/// offsets are not `base + tag`.
fn Lowerer::layout_variant_offset(
  self : Lowerer,
  name : String,
  tag : Int32,
) -> Int32 raise FrontendError {
  match self.layout_variant_offsets.get(name) {
    Some(offsets) =>
      if tag >= 0 && tag < offsets.length() {
        offsets[tag]
      } else {
        raise FrontendError(
          "internal lowering error: variant tag \{tag} out of range for '\{name}'",
        )
      }
    None =>
      raise FrontendError(
        "internal lowering error: no variant offsets for '\{name}'",
      )
  }
}

///|
/// Stable name for a tuple shape: `encode_ty_key` of the
/// declaration-level tuple type (e.g. `TupleInt_Bool`). Used as the
/// layout-id key in `assign_layout_ids`.
fn tuple_key(elems : Array[ResTy]) -> String raise FrontendError {
  encode_ty_key(ResTuple(elems) |> res_to_ty)
}

///|
/// IR payload type of a tuple value: one field per element, in
/// order. Counted elements are `ptr`, mirroring struct payloads.
fn Lowerer::tuple_payload_type(
  self : Lowerer,
  elems : Array[ResTy],
) -> @IR.StructType raise {
  let ir_fields : Array[&@IR.Type] = []
  for elem in elems {
    ir_fields.push(self.value_type(elem))
  }
  self.ctx.getStructType(ir_fields)
}

///|
/// Layout id of a tuple shape (see `tuple_key`).
fn Lowerer::tuple_layout_id_of(
  self : Lowerer,
  elems : Array[ResTy],
) -> Int32 raise FrontendError {
  self.layout_id_of(tuple_key(elems))
}

///|
/// Stable name for a `HashMap[K, V]` instantiation: `encode_ty_key`
/// of the `TyMap` (e.g. `HashMap__Int_String`). Used as the layout-id
/// key in `assign_layout_ids`.
fn map_key(key : ResTy, value : ResTy) -> String raise FrontendError {
  encode_ty_key(res_to_ty(ResMap(key, value)))
}

///|
/// Stable name for a `HashSet[T]` instantiation: `encode_ty_key` of
/// the `TySet` (e.g. `HashSet__Int`). Used as the layout-id key in
/// `assign_layout_ids`.
fn set_key(elem : ResTy) -> String raise FrontendError {
  encode_ty_key(res_to_ty(ResSet(elem)))
}

///|
/// IR payload type of a `HashMap` object: `struct { ptr keys, ptr
/// values }` — two parallel arrays of equal length (field 0 is the
/// key array, field 1 the value array).
fn Lowerer::map_payload_type(self : Lowerer) -> @IR.StructType raise {
  self.ctx.getStructType([(self.ptr_ty : &@IR.Type), (self.ptr_ty : &@IR.Type)])
}

///|
/// IR payload type of a `HashSet` object: `struct { ptr elems }` —
/// one array of elements.
fn Lowerer::set_payload_type(self : Lowerer) -> @IR.StructType raise {
  self.ctx.getStructType([(self.ptr_ty : &@IR.Type)])
}

///|
/// Address of field `index` of a `HashMap` object (`0` = keys,
/// `1` = values).
fn Lowerer::map_field_ptr(
  self : Lowerer,
  map_ptr : &@IR.Value,
  index : Int32,
) -> &@IR.Value raise {
  self.struct_field_ptr(map_ptr, self.map_payload_type(), index)
}

///|
/// Address of field `index` of a `HashSet` object (`0` = elems).
fn Lowerer::set_field_ptr(
  self : Lowerer,
  set_ptr : &@IR.Value,
  index : Int32,
) -> &@IR.Value raise {
  self.struct_field_ptr(set_ptr, self.set_payload_type(), index)
}

///|
/// Variant tag of a REGULAR object: the low byte of its header
/// `meta` field (`(layout_id << 8) | tag`).
fn Lowerer::meta_tag_value(
  self : Lowerer,
  ptr : &@IR.Value,
) -> &@IR.Value raise {
  let meta = self.builder.createLoad(self.i32_ty, self.header_meta_ptr(ptr))
  self.builder.createAnd(meta, (self.ctx.getConstInt32(255) : &@IR.Value))
}

///|
/// Address of the `meta` field of the object pointed to by `ptr`.
/// The header is 8 bytes before the payload: `GEP(ptr, i8_ty, [-8])`
/// steps back to the header, then `GEP` with a struct pointee type
/// `struct { i32, i32 }` and index 1 lands on `meta`. MoonMIR's GEP
/// translation only supports a first index of 0 (or a scalar Imm) and
/// subsequent ArrayType/StructType indices, so the single `[-1, 1]`
/// form is rejected; the two-step struct form is accepted.
fn Lowerer::header_meta_ptr(
  self : Lowerer,
  ptr : &@IR.Value,
) -> &@IR.Value raise {
  let i8_ty = self.ctx.getInt8Ty()
  let header_ptr = self.builder.createGEP(ptr, (i8_ty : &@IR.Type), [
    (self.ctx.getConstInt32(-8) : &@IR.Value),
  ])
  let header_ty = self.ctx.getStructType([
    (self.i32_ty : &@IR.Type),
    (self.i32_ty : &@IR.Type),
  ])
  self.builder.createGEP(header_ptr, (header_ty : &@IR.Type), [
    (self.ctx.getConstInt32(0) : &@IR.Value),
    (self.ctx.getConstInt32(1) : &@IR.Value),
  ])
}

///|
/// Element address `base[idx]` for a scalar array payload. MoonMIR's GEP
/// translation requires an ArrayType pointee for the index step, so use
/// a zero-length `[0 x T]` array type; the first index 0 is a no-op
/// (byte offset 0) and the second applies `idx * sizeof(T)`.
fn Lowerer::element_ptr(
  self : Lowerer,
  base : &@IR.Value,
  elem_ty : &@IR.Type,
  index : &@IR.Value,
) -> &@IR.Value raise {
  let array_ty = self.ctx.getArrayType(elem_ty, 0)
  self.builder.createGEP(base, (array_ty : &@IR.Type), [
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index,
  ])
}

///|
/// Payload type of a read-only `ArrayView` object:
/// `struct { ptr buf, i32 start, i32 length }`. `buf` is the backing
/// array's payload pointer, owned by the view (incref'd at creation,
/// released by `moonbit_decref` through the view's layout entry).
fn Lowerer::view_payload_type(self : Lowerer) -> @IR.StructType raise {
  self.ctx.getStructType([
    (self.ptr_ty : &@IR.Type),
    (self.i32_ty : &@IR.Type),
    (self.i32_ty : &@IR.Type),
  ])
}

///|
/// Address of field `index` of an `ArrayView` object (`0` = `buf`,
/// `1` = `start`, `2` = `length`).
fn Lowerer::view_field_ptr(
  self : Lowerer,
  view : &@IR.Value,
  index : Int32,
  field_ty : &@IR.Type,
) -> &@IR.Value raise {
  let _ = field_ty
  self.struct_field_ptr(view, self.view_payload_type(), index)
}

///|
/// Allocate a fresh `{ ptr buf, i32 start, i32 length }` view object
/// under `layout_key` and store the three fields. Shared by the
/// bounds-checked `lower_view` and the non-trapping `get_view` /
/// `clamped_view` lowerings: the callers own the range decision,
/// this helper only constructs.
fn Lowerer::construct_view(
  self : Lowerer,
  layout_key : String,
  buf : &@IR.Value,
  start : &@IR.Value,
  length : &@IR.Value,
) -> &@IR.Value raise {
  let payload_ty = self.view_payload_type()
  let view_ptr = self.call_runtime_ptr("mb_regular_make_raw", [
    (self.ctx.getConstInt32(self.layout_id_of(layout_key)) : &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((payload_ty : &@IR.Type)),
    ),
  ])
  let _ = self.builder.createStore(
    buf,
    self.view_field_ptr(view_ptr, 0, self.ptr_ty),
  )
  let _ = self.builder.createStore(
    start,
    self.view_field_ptr(view_ptr, 1, self.i32_ty),
  )
  let _ = self.builder.createStore(
    length,
    self.view_field_ptr(view_ptr, 2, self.i32_ty),
  )
  view_ptr
}

///|
/// Address of element `index` (relative to the view) in the backing
/// array of view object `view`: `buf[start + index]`. Loads `buf` and
/// `start` from the view object at the current insertion point.
fn Lowerer::view_element_ptr(
  self : Lowerer,
  view : &@IR.Value,
  elem_ty : &@IR.Type,
  index : &@IR.Value,
) -> &@IR.Value raise {
  let buf = self.builder.createLoad(
    self.ptr_ty,
    self.view_field_ptr(view, 0, self.ptr_ty),
  )
  let start = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view, 1, self.i32_ty),
  )
  let backing_index = self.builder.createAdd(start, index)
  self.element_ptr(buf, elem_ty, backing_index)
}

///|
/// Payload type of an `Array[T]` object: `{ ptr buf, i32 len }`
/// (core `builtin/array.mbt`: `mut buf : UninitializedArray[T]`,
/// `mut len : Int32`). `buf` is the backing raw-array payload
/// pointer (an `UninitializedArray[T]`-shaped heap object owned by
/// the shell); `len` is the observable length, which may be
/// smaller than the capacity encoded in `buf`'s header `meta`.
fn Lowerer::array_shell_payload_type(self : Lowerer) -> @IR.StructType raise {
  self.ctx.getStructType([(self.ptr_ty : &@IR.Type), (self.i32_ty : &@IR.Type)])
}

///|
/// Address of field `index` (`0` = `buf`, `1` = `len`) of an
/// `Array[T]` shell object.
fn Lowerer::array_shell_field_ptr(
  self : Lowerer,
  shell : &@IR.Value,
  index : Int32,
) -> &@IR.Value raise {
  self.struct_field_ptr(shell, self.array_shell_payload_type(), index)
}

///|
/// The backing `buf` payload pointer of an `Array[T]` shell
/// (a borrow: the caller must not drop it).
fn Lowerer::array_buf_ptr(
  self : Lowerer,
  shell : &@IR.Value,
) -> &@IR.Value raise {
  self.builder.createLoad(self.ptr_ty, self.array_shell_field_ptr(shell, 0))
}

///|
/// The observable `len` of an `Array[T]` shell.
fn Lowerer::array_len_value(
  self : Lowerer,
  shell : &@IR.Value,
) -> &@IR.Value raise {
  self.builder.createLoad(self.i32_ty, self.array_shell_field_ptr(shell, 1))
}

///|
/// Address of element `index` of an `Array[T]` shell, through its
/// `buf` payload.
fn Lowerer::array_element_ptr(
  self : Lowerer,
  shell : &@IR.Value,
  elem_ty : &@IR.Type,
  index : &@IR.Value,
) -> &@IR.Value raise {
  self.element_ptr(self.array_buf_ptr(shell), elem_ty, index)
}

///|
/// Allocate a fresh `Array[T]` shell `{ buf, len }` under the
/// `"Array"` layout id, transferring ownership of the `buf`
/// payload reference into the shell.
fn Lowerer::make_array_shell(
  self : Lowerer,
  buf : &@IR.Value,
  len : &@IR.Value,
) -> &@IR.Value raise {
  let payload_ty = self.array_shell_payload_type()
  let shell = self.call_runtime_ptr("mb_regular_make_raw", [
    (self.ctx.getConstInt32(self.layout_id_of("Array")) : &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((payload_ty : &@IR.Type)),
    ),
  ])
  let _ = self.builder.createStore(buf, self.array_shell_field_ptr(shell, 0))
  let _ = self.builder.createStore(len, self.array_shell_field_ptr(shell, 1))
  shell
}

///|
/// Normalize an `i32` value to a signed `i64` before a comparison.
/// MoonMIR's AArch64 backend emits 64-bit compares for standalone ICmp
/// instructions, and AArch64 C ABI leaves the upper 32 bits of `int` argument
/// registers unspecified. Sign-extending in IR keeps signed comparisons correct
/// on both backends without changing MoonMIR.

///|
/// Zero-extend an `i32` value to `i64`. Unsigned 32-bit values
/// stored in `i32` containers may have garbage in the upper 32 bits
/// of their register on AArch64 (C ABI), so unsigned comparisons
/// normalize the same way signed ones do, only zero-extended.

///|
/// Test whether an `i32` code point is a valid Unicode scalar
/// (`0..=0xD7FF` or `0xE000..=0x10FFFF`); shared by `x.to_char()`
/// and `Char::to_string`.
fn Lowerer::char_scalar_test(
  self : Lowerer,
  value : &@IR.Value,
) -> &@IR.Value raise {
  let zero = (self.ctx.getConstInt32(0) : &@IR.Value)
  let d7ff = (self.ctx.getConstInt32(0xD7FF) : &@IR.Value)
  let e000 = (self.ctx.getConstInt32(0xE000) : &@IR.Value)
  let max_cp = (self.ctx.getConstInt32(0x10FFFF) : &@IR.Value)
  let low = self.builder.createAnd(
    self.builder.createICmpSGE(value, zero),
    self.builder.createICmpSLE(value, d7ff),
  )
  let high = self.builder.createAnd(
    self.builder.createICmpSGE(value, e000),
    self.builder.createICmpSLE(value, max_cp),
  )
  self.builder.createOr(low, high)
}

///|
/// Lower `Char::to_string` (core `Show` for `Char`): a fresh
/// `String` holding the character's UTF-16 encoding — one code unit
/// at or below U+FFFF, a surrogate pair above it. The input is a
/// validated scalar; a `Char` value out of range (only reachable
/// through a hand-written `to_char` bypass) is encoded verbatim
/// as a single unit.
fn Lowerer::lower_char_to_string(
  self : Lowerer,
  value : &@IR.Value,
) -> &@IR.Value raise {
  let func = self.builder.getInsertFunction()
  let bmp_bb = self.add_block(func, "char_to_string_bmp")
  let astral_bb = self.add_block(func, "char_to_string_astral")
  let merge_bb = self.add_block(func, "char_to_string_merge")
  let entry_block = self.builder.getInsertBlock()
  let is_bmp = self.builder.createICmpSLE(
    value,
    (self.ctx.getConstInt32(0xFFFF) : &@IR.Value),
  )
  let _ = self.builder.createCondBr(is_bmp, bmp_bb, astral_bb)
  self.builder.setInsertPoint(bmp_bb)
  let bmp_ptr = self.call_runtime_ptr("moonbit_make_string_raw", [
    (self.ctx.getConstInt32(1) : &@IR.Value),
  ])
  let i16_as_type = (self.ctx.getInt16Ty() : &@IR.Type)
  let _ = self.builder.createStore(
    self.low16_bits(value),
    self.element_ptr(
      bmp_ptr,
      i16_as_type,
      (self.ctx.getConstInt32(0) : &@IR.Value),
    ),
  )
  let bmp_end = self.builder.getInsertBlock()
  if bmp_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(astral_bb)
  let astral_ptr = self.call_runtime_ptr("moonbit_make_string_raw", [
    (self.ctx.getConstInt32(2) : &@IR.Value),
  ])
  let v = self.builder.createSub(
    value,
    (self.ctx.getConstInt32(0x10000) : &@IR.Value),
  )
  let high = self.builder.createOr(
    self.builder.createAnd(
      self.builder.createLShr(v, (self.ctx.getConstInt32(10) : &@IR.Value)),
      (self.ctx.getConstInt32(0x03FF) : &@IR.Value),
    ),
    (self.ctx.getConstInt32(0xD800) : &@IR.Value),
  )
  let low = self.builder.createOr(
    self.builder.createAnd(v, (self.ctx.getConstInt32(0x03FF) : &@IR.Value)),
    (self.ctx.getConstInt32(0xDC00) : &@IR.Value),
  )
  let _ = self.builder.createStore(
    self.low16_bits(high),
    self.element_ptr(
      astral_ptr,
      i16_as_type,
      (self.ctx.getConstInt32(0) : &@IR.Value),
    ),
  )
  let _ = self.builder.createStore(
    self.low16_bits(low),
    self.element_ptr(
      astral_ptr,
      i16_as_type,
      (self.ctx.getConstInt32(1) : &@IR.Value),
    ),
  )
  let astral_end = self.builder.getInsertBlock()
  if astral_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.ptr_ty,
    name=self.fresh_name("char_to_string_result"),
  )
  let _ = result.addIncoming(bmp_ptr, bmp_end)
  let _ = result.addIncoming(astral_ptr, astral_end)
  let _ = entry_block
  (result : &@IR.Value)
}

///|
/// Whether the subset's static `Show` approximation (see
/// `is_show_ty` in `typecheck.mbt`) covers `ty`. The lowering
/// mirrors it by dispatching on the concrete type instead of a
/// trait object, so an unsupported type reaching here is an
/// internal error.

///|
/// Convert an i32 nibble (`0..=15`) to its lowercase hex digit
/// code point: `'0' + v` for `v < 10`, `'a' + v - 10` otherwise.
/// A branch + PHI, because MoonMIR's backends have no
/// `SelectInst` translation yet.
fn Lowerer::hex_digit_value(
  self : Lowerer,
  nibble : &@IR.Value,
  prefix : String,
) -> &@IR.Value raise {
  let func = self.builder.getInsertFunction()
  let dec_bb = self.add_block(func, prefix + "_dec")
  let hex_bb = self.add_block(func, prefix + "_hex")
  let merge_bb = self.add_block(func, prefix + "_merge")
  let is_dec = self.builder.createICmpSLT(
    nibble,
    (self.ctx.getConstInt32(10) : &@IR.Value),
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(is_dec, dec_bb, hex_bb)
  }
  self.builder.setInsertPoint(dec_bb)
  let dec_value = self.builder.createAdd(
    nibble,
    (self.ctx.getConstInt32(48) : &@IR.Value),
  )
  let dec_end = self.builder.getInsertBlock()
  if dec_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(hex_bb)
  let hex_value = self.builder.createAdd(
    self.builder.createSub(nibble, (self.ctx.getConstInt32(10) : &@IR.Value)),
    (self.ctx.getConstInt32(97) : &@IR.Value),
  )
  let hex_end = self.builder.getInsertBlock()
  if hex_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.i32_ty,
    name=self.fresh_name(prefix + "_digit"),
  )
  let _ = result.addIncoming(dec_value, dec_end)
  let _ = result.addIncoming(hex_value, hex_end)
  (result : &@IR.Value)
}

///|
/// The low 16 bits of an i32 `value`, as an i32 holding them
/// zero-extended (so it stores identically into an `i16` slot).
/// Splitting into two `and 255` byte masks instead of
/// `createTrunc(i32 -> i16)`: MoonMIR's riscv64 `Trunc(32, 16)`
/// emits `andi …, 65535`, which GAS rejects (12-bit immediate
/// range), while `and 255` is a legal immediate on both backends.
fn Lowerer::low16_bits(self : Lowerer, value : &@IR.Value) -> &@IR.Value raise {
  let lo = self.builder.createAnd(
    value,
    (self.ctx.getConstInt32(0xFF) : &@IR.Value),
  )
  let hi = self.builder.createShl(
    self.builder.createAnd(
      self.builder.createLShr(value, (self.ctx.getConstInt32(8) : &@IR.Value)),
      (self.ctx.getConstInt32(0xFF) : &@IR.Value),
    ),
    (self.ctx.getConstInt32(8) : &@IR.Value),
  )
  self.builder.createOr(lo, hi)
}

///|
/// Zero-extend a loaded `i16` code unit to an `i32`. Uses the
/// byte-mask dance of `low16_bits` instead of `createZExt(i16 ->
/// i32)`: MoonMIR's riscv64 `ZExt(16, 32)` emits `andi …, 65535`,
/// which GAS rejects (12-bit immediate range), while `and 255` and
/// the byte shifts are legal on both backends.
fn Lowerer::zero_extend_i16(
  self : Lowerer,
  unit : &@IR.Value,
) -> &@IR.Value raise {
  let widened = self.builder.createSExt(unit, (self.i32_ty : &@IR.IntegerType))
  let lo = self.builder.createAnd(
    widened,
    (self.ctx.getConstInt32(0xFF) : &@IR.Value),
  )
  let hi = self.builder.createShl(
    self.builder.createAnd(
      self.builder.createLShr(widened, (self.ctx.getConstInt32(8) : &@IR.Value)),
      (self.ctx.getConstInt32(0xFF) : &@IR.Value),
    ),
    (self.ctx.getConstInt32(8) : &@IR.Value),
  )
  self.builder.createOr(lo, hi)
}

///|
/// Allocate a fresh one-unit `String` holding the ASCII unit
/// `unit` (a compile-time constant; the `to_string` / `println`
/// bracketing and separators are all ASCII, so no UTF-16 pair
/// handling is needed).
fn Lowerer::ascii_string_literal(
  self : Lowerer,
  unit : Int32,
) -> &@IR.Value raise {
  let ptr = self.call_runtime_ptr("moonbit_make_string_raw", [
    (self.ctx.getConstInt32(1) : &@IR.Value),
  ])
  let _ = self.builder.createStore(
    (self.ctx.getConstInt16(Int16::from_int(unit)) : &@IR.Value),
    self.element_ptr(
      ptr,
      (self.ctx.getInt16Ty() : &@IR.Type),
      (self.ctx.getConstInt32(0) : &@IR.Value),
    ),
  )
  (ptr : &@IR.Value)
}

///|
/// Allocate a fresh one-unit `String` holding the ASCII unit in
/// the i32 `unit` value (used for a `Bytes` byte being printed:
/// the byte is a runtime value, not a compile-time constant).
/// Stores via `low16_bits` to avoid the riscv64 `andi 65535`
/// emission of `createTrunc(i32 -> i16)`.
fn Lowerer::string_from_i32_unit(
  self : Lowerer,
  unit : &@IR.Value,
) -> &@IR.Value raise {
  let ptr = self.call_runtime_ptr("moonbit_make_string_raw", [
    (self.ctx.getConstInt32(1) : &@IR.Value),
  ])
  let _ = self.builder.createStore(
    self.low16_bits(unit),
    self.element_ptr(
      ptr,
      (self.ctx.getInt16Ty() : &@IR.Type),
      (self.ctx.getConstInt32(0) : &@IR.Value),
    ),
  )
  (ptr : &@IR.Value)
}

///|
/// Append a literal ASCII fragment `units` (UTF-16 code units, all
/// ASCII in practice) to `acc`, consuming `acc` and returning the
/// fresh concatenation. Each unit is a one-unit allocation merged
/// with `moonbit_add_string`; both operands are dropped after the
/// call, since the runtime copies their code units.
fn Lowerer::append_ascii(
  self : Lowerer,
  acc : &@IR.Value,
  units : Array[Int32],
) -> &@IR.Value raise {
  let mut result = acc
  for unit in units {
    let fragment = self.ascii_string_literal(unit)
    let merged = self.call_runtime_ptr("moonbit_add_string", [result, fragment])
    self.drop_value(ResString, result)
    self.drop_value(ResString, fragment)
    result = merged
  }
  result
}

///|
/// Format one `String` value (owned reference, consumed here) as
/// the core `Show` representation: the string itself, verbatim —
/// no quotes or escapes (core `Show for String` is the identity).
fn show_string_value(value : &@IR.Value) -> &@IR.Value {
  value
}

///|
/// Format a `Bytes` value (owned reference, consumed here) the way
/// core's `Show for Bytes` does: `b"..."` with printable ASCII
/// (`0x20..=0x7E` except `"` and `\`) verbatim and every other byte
/// as `\xHH` (lowercase hex), matching `BytesView::escape_to`.
/// Built with `moonbit_add_string` fragments, like `Array`
/// formatting;
/// the byte loop is a plain index loop over the `i8` payload.
fn Lowerer::show_bytes_value(
  self : Lowerer,
  value : &@IR.Value,
) -> &@IR.Value raise {
  let func = self.builder.getInsertFunction()
  let length = self.builder.createLoad(self.i32_ty, self.header_meta_ptr(value))
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("show_bytes_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let acc_ptr = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("show_bytes_acc"),
  )
  let _ = self.builder.createStore(
    self.append_ascii(
      self.ascii_string_literal(98), // 'b'
      [34], // '"'
    ),
    acc_ptr,
  )
  let cond_bb = self.add_block(func, "show_bytes_cond")
  let body_bb = self.add_block(func, "show_bytes_body")
  let step_bb = self.add_block(func, "show_bytes_step")
  let merge_bb = self.add_block(func, "show_bytes_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let byte = self.builder.createZExt(
    self.builder.createLoad(
      (self.ctx.getInt8Ty() : &@IR.Type),
      self.element_ptr(value, (self.ctx.getInt8Ty() : &@IR.Type), index_value),
    ),
    (self.i32_ty : &@IR.IntegerType),
  )
  let printable = self.builder.createAnd(
    self.builder.createICmpSGE(
      byte,
      (self.ctx.getConstInt32(0x20) : &@IR.Value),
    ),
    self.builder.createICmpSLE(
      byte,
      (self.ctx.getConstInt32(0x7E) : &@IR.Value),
    ),
  )
  let is_quote = self.builder.createICmpEQ(
    byte,
    (self.ctx.getConstInt32(0x22) : &@IR.Value),
  )
  let is_backslash = self.builder.createICmpEQ(
    byte,
    (self.ctx.getConstInt32(0x5C) : &@IR.Value),
  )
  let is_plain = self.builder.createAnd(
    printable,
    self.builder.createAnd(
      self.builder.createNot(is_quote),
      self.builder.createNot(is_backslash),
    ),
  )
  let plain_bb = self.add_block(func, "show_bytes_plain")
  let escape_bb = self.add_block(func, "show_bytes_escape")
  let join_bb = self.add_block(func, "show_bytes_join")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(is_plain, plain_bb, escape_bb)
  }
  self.builder.setInsertPoint(plain_bb)
  let acc_plain = self.builder.createLoad(self.ptr_ty, acc_ptr)
  let plain_char = self.string_from_i32_unit(byte)
  let plain_joined = self.call_runtime_ptr("moonbit_add_string", [
    acc_plain, plain_char,
  ])
  self.drop_value(ResString, acc_plain)
  self.drop_value(ResString, plain_char)
  let _ = self.builder.createStore(plain_joined, acc_ptr)
  let _ = self.builder.createBr(join_bb)
  self.builder.setInsertPoint(escape_bb)
  let acc_esc = self.builder.createLoad(self.ptr_ty, acc_ptr)
  let escaped = self.append_ascii(acc_esc, [92, 120]) // '\', 'x'
  let high = self.builder.createLShr(
    byte,
    (self.ctx.getConstInt32(4) : &@IR.Value),
  )
  let low = self.builder.createAnd(
    byte,
    (self.ctx.getConstInt32(0x0F) : &@IR.Value),
  )
  let high_digit = self.hex_digit_value(high, "show_bytes_high")
  let low_digit = self.hex_digit_value(low, "show_bytes_low")
  let high_char = self.string_from_i32_unit(high_digit)
  let with_high = self.call_runtime_ptr("moonbit_add_string", [
    escaped, high_char,
  ])
  self.drop_value(ResString, escaped)
  self.drop_value(ResString, high_char)
  let low_char = self.string_from_i32_unit(low_digit)
  let with_low = self.call_runtime_ptr("moonbit_add_string", [
    with_high, low_char,
  ])
  self.drop_value(ResString, with_high)
  self.drop_value(ResString, low_char)
  let _ = self.builder.createStore(with_low, acc_ptr)
  let _ = self.builder.createBr(join_bb)
  self.builder.setInsertPoint(join_bb)
  let _ = self.builder.createBr(step_bb)
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createLoad(self.ptr_ty, acc_ptr)
  let closed = self.append_ascii(result, [34]) // '"'
  self.drop_value(ResBytes, value)
  closed
}

///|
/// Format a `ResArray` / `ResFixedArray` value (owned reference,
/// consumed here) the way core's `Show` does: `[e0, e1, ...]` with
/// `", "` separators, elements formatted recursively (a nested
/// array prints as a nested `[...]`; a `String` element prints
/// verbatim, unquoted). `elem` is the element type, already
/// checked by `is_show_ty`. The loop holds the accumulator in an
/// alloca (updated each iteration) and emits a separator before
/// every element after the first.
fn Lowerer::show_array_value(
  self : Lowerer,
  ty : ResTy,
  value : &@IR.Value,
) -> &@IR.Value raise {
  let elem = match ty {
    ResArray(elem) | ResFixedArray(elem) | ResUninitializedArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: Show formatting on non-array type \{res_name(ty)}",
      )
  }
  let func = self.builder.getInsertFunction()
  let is_shell = match ty {
    ResArray(_) => true
    _ => false
  }
  let length = if is_shell {
    self.array_len_value(value)
  } else {
    self.builder.createLoad(self.i32_ty, self.header_meta_ptr(value))
  }
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("show_array_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let acc_ptr = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("show_array_acc"),
  )
  let _ = self.builder.createStore(
    self.ascii_string_literal(91), // '['
    acc_ptr,
  )
  let cond_bb = self.add_block(func, "show_array_cond")
  let body_bb = self.add_block(func, "show_array_body")
  let step_bb = self.add_block(func, "show_array_step")
  let merge_bb = self.add_block(func, "show_array_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let first = self.builder.createICmpEQ(
    index_value,
    (self.ctx.getConstInt32(0) : &@IR.Value),
  )
  let acc = self.builder.createLoad(self.ptr_ty, acc_ptr)
  // Separator before every element after the first: a first-element
  // branch keeps the accumulator as-is, the other branch appends
  // ", " (a comma plus a space, core's `write_iter` default).
  let sep_bb = self.add_block(func, "show_array_sep")
  let first_bb = self.add_block(func, "show_array_first")
  let join_bb = self.add_block(func, "show_array_join")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(first, first_bb, sep_bb)
  }
  self.builder.setInsertPoint(first_bb)
  let _ = self.builder.createBr(join_bb)
  self.builder.setInsertPoint(sep_bb)
  let comma = self.ascii_string_literal(44) // ','
  let with_comma = self.call_runtime_ptr("moonbit_add_string", [acc, comma])
  self.drop_value(ResString, acc)
  self.drop_value(ResString, comma)
  let space = self.ascii_string_literal(32) // ' '
  let separated_value = self.call_runtime_ptr("moonbit_add_string", [
    with_comma, space,
  ])
  self.drop_value(ResString, with_comma)
  self.drop_value(ResString, space)
  let _ = self.builder.createStore(separated_value, acc_ptr)
  let _ = self.builder.createBr(join_bb)
  self.builder.setInsertPoint(join_bb)
  let separated = self.builder.createLoad(self.ptr_ty, acc_ptr)
  let element = self.builder.createLoad(
    self.elem_type(elem),
    if is_shell {
      self.array_element_ptr(value, self.elem_type(elem), index_value)
    } else {
      self.element_ptr(value, self.elem_type(elem), index_value)
    },
  )
  // A raw load borrows the array's element: reference elements
  // need an incref to become the fresh owned reference the
  // formatter consumes; scalars are plain values.
  self.incref(elem, element)
  let formatted = self.show_value(elem, element)
  let joined = self.call_runtime_ptr("moonbit_add_string", [
    separated, formatted,
  ])
  self.drop_value(ResString, separated)
  self.drop_value(ResString, formatted)
  let _ = self.builder.createStore(joined, acc_ptr)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createLoad(self.ptr_ty, acc_ptr)
  let closed = self.append_ascii(result, [93]) // ']'
  self.drop_value(ty, value)
  closed
}

///|
/// Format any `Show`-capable value the static way: dispatch on the
/// concrete `ResTy` to the same `mb_*_to_string` helpers the
/// scalar `to_string` path uses, recursing into `Array` /
/// `FixedArray` / `Bytes`. `value` must be a fresh owned reference
/// for heap types (as `lower_as_value` produces) and is consumed:
/// heap values are dropped or transferred into the formatted
/// result, never leaked. This is the frontend's approximation of
/// core's `Show` trait dispatch — there is no trait-object
/// indirection; the type is known at lowering time, so the
/// recursion is fully static. User-defined `Show` impls are not
/// consulted (struct/enum `Show` is rejected at typecheck).
fn Lowerer::show_value(
  self : Lowerer,
  ty : ResTy,
  value : &@IR.Value,
) -> &@IR.Value raise {
  match ty {
    ResInt | ResInt16 => self.call_runtime_ptr("mb_int_to_string", [value])
    ResInt64 => self.call_runtime_ptr("mb_int64_to_string", [value])
    ResByte | ResUInt | ResUInt16 =>
      self.call_runtime_ptr("mb_uint_to_string", [value])
    ResUInt64 => self.call_runtime_ptr("mb_uint64_to_string", [value])
    ResChar => self.lower_char_to_string(value)
    ResFloat => self.call_runtime_ptr("mb_float_to_string", [value])
    ResDouble => self.call_runtime_ptr("mb_double_to_string", [value])
    ResBool => {
      let int_value = self.builder.createZExt(value, self.i32_ty)
      self.call_runtime_ptr("mb_bool_to_string", [int_value])
    }
    ResString => show_string_value(value)
    ResBytes => self.show_bytes_value(value)
    ResArray(_) | ResFixedArray(_) | ResUninitializedArray(_) =>
      self.show_array_value(ty, value)
    _ =>
      raise FrontendError(
        "internal lowering error: Show formatting on unsupported type \{res_name(ty)}",
      )
  }
}

///|
fn Lowerer::unit_value(self : Lowerer) -> &@IR.Value {
  let ptr_as_type = (self.ptr_ty : &@IR.Type)
  let null_pointer = self.ctx.getConstPointerNull(ptr_as_type)
  (null_pointer : &@IR.Value)
}

///|
fn Lowerer::block_terminated(self : Lowerer) -> Bool {
  self.builder.getInsertBlock().getTerminator() is Some(_)
}

///|
fn is_catch_all(pattern : SubPattern) -> Bool {
  match pattern {
    SPWild => true
    SPBind(_) => true
    _ => false
  }
}

///|

///|
/// Materialize a `Float` constant into a register value. MoonMIR's
/// riscv64 backend loads a bare float `FImm` with the *double*
/// bit pattern (`li` + `fmv.w.x`), so a `Float` constant in a
/// comparison or store would be truncated garbage. Route the
/// constant through `fneg` of its negation instead (negation is
/// exact), producing a register move — the same workaround as
/// `materialize_float_return`. Non-`Float` values pass through.
fn Lowerer::materialize_float_const(
  self : Lowerer,
  value : &@IR.Value,
) -> &@IR.Value raise FrontendError {
  match value.tryAsConstantEnum() {
    Some(ConstantFP(constant)) if value.getType().asTypeEnum() is FloatType(_) =>
      self.builder.createFNeg(
        self.ctx.getConstFloat(-Float::from_double(constant.getValue())),
      ) catch {
        _ =>
          raise FrontendError(
            "internal lowering error: Float constant materialization failed",
          )
      }
    _ => value
  }
}

///|
fn Lowerer::literal_pattern_value(
  self : Lowerer,
  pattern : SubPattern,
) -> &@IR.Value raise FrontendError {
  match pattern {
    SPIntLit(value) => (self.ctx.getConstInt32(value) : &@IR.Value)
    SPInt64Lit(value) => (self.ctx.getConstInt64(value) : &@IR.Value)
    SPUIntLit(value) => (self.ctx.getConstInt32(value.to_int()) : &@IR.Value)
    SPUInt64Lit(value) =>
      (self.ctx.getConstInt64(value.to_int64()) : &@IR.Value)
    SPByteLit(value) => (self.ctx.getConstInt32(value) : &@IR.Value)
    SPCharLit(value) => (self.ctx.getConstInt32(value) : &@IR.Value)
    SPBoolLit(value) => (self.ctx.getConstBool(value) : &@IR.Value)
    SPFloatLit(value) =>
      self.materialize_float_const((self.ctx.getConstFloat(value) : &@IR.Value))
    SPDoubleLit(value) => (self.ctx.getConstDouble(value) : &@IR.Value)
    _ =>
      raise FrontendError("internal lowering error: expected a literal pattern")
  }
}

///|
fn Lowerer::lower_as_value(
  self : Lowerer,
  expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
  context : String,
) -> &@IR.Value raise {
  match self.lower_expr(expr, env, mut_env, loops) {
    Some(value) => value
    None =>
      raise FrontendError(
        "internal lowering error: \{context} produced no value",
      )
  }
}

///|
/// Find the innermost jump target matching `label` (None = innermost
/// target). Used by `break`, which may target loops and plain
/// labelled blocks alike.
fn find_loop_target(label : String?, loops : Array[LoopTarget]) -> LoopTarget? {
  match label {
    None =>
      if loops.length() == 0 {
        None
      } else {
        Some(loops[loops.length() - 1])
      }
    Some(name) => {
      let mut found : LoopTarget? = None
      for target in loops {
        match target.label {
          Some(l) => if l == name { found = Some(target) }
          None => ()
        }
      }
      found
    }
  }
}

///|
/// The merge value for a valued jump target whose body fell through:
/// joins the break predecessors recorded in `target.break_vals` with
/// the fall-through predecessor `fallthrough_end` carrying
/// `fallthrough_val`, in merge order. A target with no recorded
/// breaks returns the fall-through value directly; a target whose
/// fall-through never reaches (terminated) joins only the breaks.
/// The result type is the target's unified type (`expr.ty` at the
/// call site). `break_vals` is the shared array the `break`s
/// appended to; it is only read here.
fn Lowerer::join_break_merge(
  self : Lowerer,
  merge_bb : @IR.BasicBlock,
  result_ty : ResTy,
  break_vals : Array[(@IR.BasicBlock, &@IR.Value)],
  fallthrough_end : @IR.BasicBlock,
  fallthrough_val : &@IR.Value?,
  fallthrough_reaches : Bool,
) -> &@IR.Value? raise {
  let ends : Array[@IR.BasicBlock] = []
  let vals : Array[&@IR.Value?] = []
  let reaches : Array[Bool] = []
  for (pred, value) in break_vals {
    ends.push(pred)
    vals.push(Some(value))
    reaches.push(true)
  }
  if fallthrough_reaches {
    ends.push(fallthrough_end)
    vals.push(fallthrough_val)
    reaches.push(true)
  }
  self.join_branches(merge_bb, result_ty, ends, vals, reaches)
}

///|
/// Find the innermost *loop* matching `label` (None = innermost
/// loop). Plain labelled blocks are skipped: `continue` may only
/// target loops (typecheck enforces this, core 4112).
fn find_continue_target(
  label : String?,
  loops : Array[LoopTarget],
) -> LoopTarget? {
  match label {
    None => {
      let mut i = loops.length()
      while i > 0 {
        i = i - 1
        if loops[i].is_loop {
          return Some(loops[i])
        }
      }
      None
    }
    Some(name) => {
      let mut found : LoopTarget? = None
      for target in loops {
        match target.label {
          Some(l) => if l == name && target.is_loop { found = Some(target) }
          None => ()
        }
      }
      found
    }
  }
}

///|
fn Lowerer::alloca_type(
  self : Lowerer,
  ty : ResTy,
) -> &@IR.Type raise FrontendError {
  match ty {
    ResInt | ResUInt | ResInt16 | ResUInt16 | ResByte | ResChar =>
      (self.i32_ty : &@IR.Type)
    ResInt64 | ResUInt64 => (self.i64_ty : &@IR.Type)
    ResFloat => (self.f32_ty : &@IR.Type)
    ResDouble => (self.f64_ty : &@IR.Type)
    ResBool => (self.i1_ty : &@IR.Type)
    ResArray(_)
    | ResFixedArray(_)
    | ResUninitializedArray(_)
    | ResArrayView(_)
    | ResMutArrayView(_)
    | ResMap(_, _)
    | ResSet(_)
    | ResString
    | ResBytes
    | ResBytesView
    | ResStringView
    | ResV128
    | ResReadOnlyArray(_)
    | ResFn(_, _)
    | ResStruct(_)
    | ResEnum(_)
    | ResTuple(_)
    | ResError
    | ResSourceLoc
    | ResAny
    | ResObject(_) => (self.ptr_ty : &@IR.Type)
    _ =>
      raise FrontendError(
        "internal lowering error: no alloca type for \{res_name(ty)}",
      )
  }
}

///|
/// Normalize an `i32` container value to its narrow-integer type's
/// invariant: `Int16` values are sign-extended from 16 bits (the
/// low 16 bits hold the two's-complement pattern, the upper bits
/// replicate the sign bit), `UInt16` values are masked with
/// `0xFFFF`, and `Byte` values are masked with `0xFF` (core's
/// `Byte::to_int`/`to_byte` round-trip keeps the low 8 bits). Any
/// other type passes through unchanged.
///
/// Implemented with `and` masks rather than a shift pair or
/// trunc/extend: on the 64-bit targets `shl`/`lshr` operate on the
/// full 64-bit register, so a `<< 24` then `>> 24` pair is a no-op
/// instead of an 8-bit mask (and `<< 16`/`>> 16` likewise fails to
/// mask to 16 bits). The mask constants assemble cleanly on both
/// targets (MoonMIR materializes 65535 with `li` and uses `and`,
/// and 255 fits in `andi`).
fn Lowerer::normalize_int16(
  self : Lowerer,
  value : &@IR.Value,
  ty : ResTy,
) -> &@IR.Value raise {
  match ty {
    ResInt16 => {
      // Mask to 16 bits, then sign-extend with the branch-free
      // `xor 0x8000; sub 0x8000` idiom: for a masked value `t`,
      // `t ^ 0x8000 - 0x8000` is `t` when bit 15 is clear and
      // `t - 65536` when it is set.
      let masked = self.builder.createAnd(
        value,
        (self.ctx.getConstInt32(0xFFFF) : &@IR.Value),
      )
      let flipped = self.builder.createXor(
        masked,
        (self.ctx.getConstInt32(0x8000) : &@IR.Value),
      )
      self.builder.createSub(
        flipped,
        (self.ctx.getConstInt32(0x8000) : &@IR.Value),
      )
    }
    ResUInt16 =>
      self.builder.createAnd(
        value,
        (self.ctx.getConstInt32(0xFFFF) : &@IR.Value),
      )
    ResByte =>
      self.builder.createAnd(value, (self.ctx.getConstInt32(0xFF) : &@IR.Value))
    _ => value
  }
}

///|
fn Lowerer::join_branches(
  self : Lowerer,
  merge_bb : @IR.BasicBlock,
  result_ty : ResTy,
  ends : Array[@IR.BasicBlock],
  vals : Array[&@IR.Value?],
  reaches : Array[Bool],
) -> &@IR.Value? raise {
  let reaching_ends : Array[@IR.BasicBlock] = []
  let reaching_vals : Array[&@IR.Value] = []
  for i in 0..<ends.length() {
    if reaches[i] {
      reaching_ends.push(ends[i])
      match vals[i] {
        Some(value) => reaching_vals.push(value)
        None =>
          match result_ty {
            ResUnit => ()
            _ =>
              raise FrontendError(
                "internal lowering error: reaching branch has no value",
              )
          }
      }
    }
  }
  if reaching_ends.length() == 0 {
    // All branches terminate: the join block is unreachable, so remove it and
    // continue from a terminating block. Any later expression is dead code and
    // will be skipped by the block_terminated guard. `ends` may itself be
    // empty (a valued target with no break predecessors and a diverging
    // fall-through), in which case the current insert point is already a
    // terminating block.
    merge_bb.removeFromParent()
    if ends.length() != 0 {
      self.builder.setInsertPoint(ends[0])
    }
    return None
  }
  match result_ty {
    ResUnit => {
      self.builder.setInsertPoint(merge_bb)
      None
    }
    ResNever =>
      raise FrontendError(
        "internal lowering error: never-returning expression has a reachable branch",
      )
    ResIter(_) =>
      raise FrontendError(
        "internal lowering error: Iter value reached lowering as a materialized value",
      )
    ResInt
    | ResInt64
    | ResUInt
    | ResUInt64
    | ResInt16
    | ResUInt16
    | ResByte
    | ResChar
    | ResFloat
    | ResDouble
    | ResBool
    | ResArray(_)
    | ResFixedArray(_)
    | ResUninitializedArray(_)
    | ResArrayView(_)
    | ResMutArrayView(_)
    | ResMap(_, _)
    | ResSet(_)
    | ResString
    | ResBytes
    | ResBytesView
    | ResStringView
    | ResV128
    | ResReadOnlyArray(_)
    | ResFn(_, _)
    | ResStruct(_)
    | ResEnum(_)
    | ResTuple(_)
    | ResError
    | ResSourceLoc
    | ResAny
    | ResObject(_) => {
      if reaching_ends.length() == 1 {
        self.builder.setInsertPoint(merge_bb)
        return Some(reaching_vals[0])
      }
      self.builder.setInsertPoint(merge_bb)
      let phi_type = self.phi_type(result_ty)
      let phi = self.builder.createPHI(phi_type, name=self.fresh_name("phi"))
      for i in 0..<reaching_ends.length() {
        let _ = phi.addIncoming(reaching_vals[i], reaching_ends[i])
      }
      return Some((phi : &@IR.Value))
    }
  }
}

///|
/// Runtime layout of a handler frame (linked list, head first):
///   struct { ptr next, i32 effect_id, i32 op_id, ptr handler_fn }
/// `handler_fn` is a closure object whose first field is the clause
/// implementation function pointer (see `lower_closure`).
fn Lowerer::handler_frame_type(self : Lowerer) -> @IR.StructType raise {
  self.ctx.getStructType([
    (self.ptr_ty : &@IR.Type),
    (self.i32_ty : &@IR.Type),
    (self.i32_ty : &@IR.Type),
    (self.ptr_ty : &@IR.Type),
  ])
}

///|
/// Field address `base[field]` of a struct-typed heap block.
fn Lowerer::struct_field_ptr(
  self : Lowerer,
  base : &@IR.Value,
  struct_ty : @IR.StructType,
  field : Int32,
) -> &@IR.Value raise {
  let zero = (self.ctx.getConstInt32(0) : &@IR.Value)
  self.builder.createGEP(base, (struct_ty : &@IR.Type), [
    zero,
    (self.ctx.getConstInt32(field) : &@IR.Value),
  ])
}

///|
fn Lowerer::frame_load(
  self : Lowerer,
  frame : &@IR.Value,
  field : Int32,
  field_ty : &@IR.Type,
) -> &@IR.Value raise {
  self.builder.createLoad(
    field_ty,
    self.struct_field_ptr(frame, self.handler_frame_type(), field),
  )
}

///|
fn Lowerer::frame_store(
  self : Lowerer,
  frame : &@IR.Value,
  field : Int32,
  field_ty : &@IR.Type,
  value : &@IR.Value,
) -> Unit raise {
  let _ = self.builder.createStore(
    value,
    self.struct_field_ptr(frame, self.handler_frame_type(), field),
  )
}

///|
fn Lowerer::handler_stack_var(
  self : Lowerer,
) -> @IR.GlobalVariable raise FrontendError {
  match self.handler_stack {
    Some(g) => g
    None =>
      raise FrontendError(
        "internal lowering error: handler stack not initialised",
      )
  }
}

///|
fn Lowerer::raise_flag_var(
  self : Lowerer,
) -> @IR.GlobalVariable raise FrontendError {
  match self.raise_flag {
    Some(g) => g
    None =>
      raise FrontendError("internal lowering error: raise flag not initialised")
  }
}

///|
fn Lowerer::raise_msg_var(
  self : Lowerer,
) -> @IR.GlobalVariable raise FrontendError {
  match self.raise_msg {
    Some(g) => g
    None =>
      raise FrontendError(
        "internal lowering error: raise message not initialised",
      )
  }
}

///|
/// Store a raised payload into the global `raise` channel (flag = 1,
/// message = the fresh owned payload reference) and return the
/// caller's exit block: a `try` catch block (the payload is first
/// copied into the handler's payload slot), or a `raise`-declared
/// function's `raise_exit` block (the payload stays in the global
/// until the nearest `try` call site consumes it). The caller then
/// branches to the returned block. `handler` is the innermost entry
/// on `try_handlers`; the `raise`-declared-function case is
/// distinguished by `handler.raise_exit` being true.
fn Lowerer::store_raise_channel(
  self : Lowerer,
  payload : &@IR.Value,
  handler : TryHandler,
) -> @IR.BasicBlock raise {
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(1) : &@IR.Value),
    (self.raise_flag_var() : &@IR.Value),
  )
  let _ = self.builder.createStore(payload, (self.raise_msg_var() : &@IR.Value))
  if handler.raise_exit {
    handler.catch_bb
  } else {
    // Local `try`: hand the payload over to the catch block's
    // payload slot (ownership transfers) and clear the global so a
    // nested `raise`-declared call later starts from a clean flag.
    let _ = self.builder.createStore(payload, handler.payload_slot)
    let _ = self.builder.createStore(
      (self.ctx.getConstInt32(0) : &@IR.Value),
      (self.raise_flag_var() : &@IR.Value),
    )
    handler.catch_bb
  }
}

///|
/// A zero dummy value of `ty` for a `raise`-declared function's
/// `raise_exit` path: the caller checks the global raise flag and
/// never reads the value when the flag is set.
fn Lowerer::zero_value_for(self : Lowerer, ty : Ty) -> &@IR.Value raise {
  match ty {
    TyInt | TyUInt | TyInt16 | TyUInt16 | TyByte | TyChar =>
      (self.ctx.getConstInt32(0) : &@IR.Value)
    TyInt64 | TyUInt64 => (self.ctx.getConstInt64(0) : &@IR.Value)
    TyFloat => (self.ctx.getConstFloat(Float::from_double(0.0)) : &@IR.Value)
    TyDouble => (self.ctx.getConstDouble(0.0) : &@IR.Value)
    TyBool => (self.ctx.getConstFalse() : &@IR.Value)
    _ => (self.ctx.getConstPointerNull((self.ptr_ty : &@IR.Type)) : &@IR.Value)
  }
}

///|
/// Ownership invariant: every counted (String / Array) value returned
/// by `lower_expr` is a *fresh owned* reference that the consumer owns
/// and must release (decref) unless ownership transfers into a
/// container or a callee. Variable reads incref: a `let mut` read loads
/// and increfs the alloca, and an `env` read increfs the binding's
/// value, so consumers need not distinguish read kinds. Values that
/// transfer ownership — array-literal elements, index assignments,
/// call arguments, `let` bindings, `return`/`resume` values, and
/// `for x in` elements — hand the fresh reference to their owner
/// instead of decref'ing it.

///|

///|
/// IR type of the field payload of a struct declaration: one IR
/// type per field in declaration order. Struct objects are headed
/// heap allocations whose payload is exactly this struct type.
fn Lowerer::struct_payload_type(
  self : Lowerer,
  name : String,
) -> @IR.StructType raise {
  let fields = match self.struct_fields.get(name) {
    Some(fields) => fields
    None =>
      raise FrontendError("internal lowering error: unknown struct '\{name}'")
  }
  let ir_fields : Array[&@IR.Type] = []
  for field in fields {
    ir_fields.push(self.field_type_for_ty(field.ty))
  }
  self.ctx.getStructType(ir_fields)
}

///|
/// IR type of a field/argument type whose named types have already
/// been resolved to `TyStruct`/`TyEnum` (struct/enum declarations
/// carry the raw extracted `Ty`, so resolve on the way in).
fn Lowerer::field_type_for_ty(
  self : Lowerer,
  ty : Ty,
) -> &@IR.Type raise FrontendError {
  match ty {
    TyNamed(_) | TyNamedArgs(_, _) => (self.ptr_ty : &@IR.Type)
    _ => self.param_type_for_ty(ty)
  }
}

///|
/// Resolve a raw declaration type (struct field / enum variant
/// argument) to a concrete `Ty`, turning `TyNamed`/`TyNamedArgs`
/// into `TyStruct`/`TyEnum` of the (possibly monomorphized) name.
/// A `TyNamedArgs` occurrence reaches lowering only after
/// substitution, so its arguments are already concrete.
fn Lowerer::resolve_decl_ty_to_ty(
  self : Lowerer,
  ty : Ty,
) -> Ty raise FrontendError {
  match ty {
    TyNamed(name) =>
      if self.struct_fields.contains(name) {
        TyStruct(name)
      } else {
        TyEnum(name)
      }
    TyNamedArgs(name, args) => {
      let resolved : Array[Ty] = []
      for arg in args {
        resolved.push(self.resolve_decl_ty_to_ty(arg))
      }
      if self.struct_fields.contains(instance_key(name, resolved)) {
        TyStruct(instance_key(name, resolved))
      } else {
        TyEnum(instance_key(name, resolved))
      }
    }
    TyArray(elem) => TyArray(self.resolve_decl_ty_to_ty(elem))
    TyFn(params, ret) => {
      let resolved : Array[Ty] = []
      for param in params {
        resolved.push(self.resolve_decl_ty_to_ty(param))
      }
      TyFn(resolved, self.resolve_decl_ty_to_ty(ret))
    }
    TyTuple(elems) => {
      let resolved : Array[Ty] = []
      for elem in elems {
        resolved.push(self.resolve_decl_ty_to_ty(elem))
      }
      TyTuple(resolved)
    }
    _ => ty
  }
}

///|
/// `ty_to_res` for a raw declaration type (struct field / enum
/// variant argument) whose named types may still be `TyNamed` or
/// `TyNamedArgs`.
fn Lowerer::res_of_decl_ty(
  self : Lowerer,
  ty : Ty,
) -> ResTy raise FrontendError {
  ty_to_res(self.resolve_decl_ty_to_ty(ty))
}

///|
/// Index of field `name` in struct declaration `type_name`.
fn Lowerer::struct_field_index(
  self : Lowerer,
  type_name : String,
  name : String,
) -> Int32 raise FrontendError {
  let fields = match self.struct_fields.get(type_name) {
    Some(fields) => fields
    None =>
      raise FrontendError(
        "internal lowering error: unknown struct '\{type_name}'",
      )
  }
  let mut index = 0
  for field in fields {
    if field.name == name {
      return index
    }
    index = index + 1
  }
  raise FrontendError(
    "internal lowering error: struct '\{type_name}' has no field '\{name}'",
  )
}

///|
/// IR type of an enum variant's payload: one IR type per argument.
/// Zero-argument variants use a dummy `i8` payload so the allocation
/// has a well-defined (single-byte) payload region.
fn Lowerer::variant_payload_type(
  self : Lowerer,
  args : Array[Ty],
) -> @IR.StructType raise {
  let ir_fields : Array[&@IR.Type] = []
  if args.length() == 0 {
    ir_fields.push((self.ctx.getInt8Ty() : &@IR.Type))
  }
  for arg_ty in args {
    ir_fields.push(self.field_type_for_ty(arg_ty))
  }
  self.ctx.getStructType(ir_fields)
}

///|
/// Variants of enum `name`, in declaration order. The variant index
/// is the tag stored in the object header `meta` field.
fn Lowerer::enum_variant_decls(
  self : Lowerer,
  name : String,
) -> Array[SubVariant] raise FrontendError {
  match self.enum_variants.get(name) {
    Some(variants) => variants
    None =>
      raise FrontendError("internal lowering error: unknown enum '\{name}'")
  }
}

///|
/// Bind the payload fields of a constructor pattern into `env`.
/// `payload_ty` describes the variant payload at GEP offset
/// `base_index` (0 for a top-level pattern, the parent field index
/// for nested patterns); each `SPBind` loads the corresponding
/// payload field. Counted payloads (String, Array, struct/enum)
/// take a fresh owned reference and are recorded in `scope`, which
/// the match case drops when the body finishes.
fn bind_constr_pattern(
  arg_pats : Array[SubPattern],
  arg_tys : Array[Ty],
  payload_ptr : &@IR.Value,
  payload_ty : @IR.StructType,
  base_index : Int32,
  env : Map[String, &@IR.Value],
  scope : Array[OwnedBinding],
  self : Lowerer,
) -> Unit raise {
  let mut i = 0
  for arg_pat in arg_pats {
    match arg_pat {
      SPBind(name) => {
        let field_ty = self.field_type_for_ty(arg_tys[i])
        let value = self.builder.createLoad(
          field_ty,
          self.struct_field_ptr(payload_ptr, payload_ty, base_index + i),
        )
        // A counted payload binding takes a fresh owned reference
        // and is dropped when the match case finishes. The binding
        // must be recorded *before* the incref so that a helper call
        // inside incref cannot observe a stale binding list.
        let field_res = self.res_of_decl_ty(arg_tys[i])
        if is_counted_ty(field_res) {
          scope.push({
            ty: field_res,
            value: Some((value : &@IR.Value)),
            slot: None,
            cursor: None,
          })
        }
        self.incref(field_res, value)
        env.set(name, (value : &@IR.Value))
      }
      SPConstr(variant, nested_pats) =>
        match arg_tys[i] {
          TyEnum(enum_name) => {
            let variants = self.enum_variant_decls(enum_name)
            let mut nested_args : Array[Ty] = []
            for decl in variants {
              if decl.name == variant {
                nested_args = decl.args
                break
              }
            }
            let nested_ty = self.variant_payload_type(nested_args)
            bind_constr_pattern(
              nested_pats,
              nested_args,
              self.struct_field_ptr(payload_ptr, payload_ty, base_index + i),
              nested_ty,
              0,
              env,
              scope,
              self,
            )
          }
          _ =>
            raise FrontendError(
              "internal lowering error: constructor pattern inside non-enum payload",
            )
        }
      SPWild => ()
      _ =>
        raise FrontendError(
          "internal lowering error: literal pattern inside constructor pattern",
        )
    }
    i = i + 1
  }
}

///|
/// Lower an integer binary operator on already-evaluated operands.
/// Arithmetic wraps (two's complement), matching core. Signed
/// division/remainder truncates toward zero; division and remainder
/// by zero and `MIN / -1` / `MIN % -1` trap or return arbitrary
/// values in core, which the native `sdiv`/`srem` mirrors. Unsigned
/// division/remainder go through runtime helpers because MoonMIR's
/// `Div`/`Rem` are signed-only (see `runtime/mb_helpers.c`). Shifts
/// mask the amount with `& (width - 1)` before shifting; signed
/// right shift is arithmetic, unsigned right shift logical. The
/// result is normalized for the 16-bit types, whose `i32` containers
/// must stay sign-extended (Int16) / masked (UInt16) after every op.

///|
/// IR constant for a range-pattern bound literal of scrutinee type
/// `ty`, normalised for `Int16`/`UInt16`/`Byte` the way the
/// corresponding literal patterns are (`Int16::from_int`, masking
/// to the container width). Only called for bounds already
/// validated by `check_range_endpoint`.
fn Lowerer::range_bound_value(
  self : Lowerer,
  bound : SubPattern,
  ty : ResTy,
) -> &@IR.Value raise FrontendError {
  match bound {
    SPIntLit(value) =>
      match ty {
        ResInt16 =>
          (self.ctx.getConstInt32(Int16::from_int(value).to_int()) : &@IR.Value)
        ResUInt16 =>
          (self.ctx.getConstInt32(value.to_uint16().to_int()) : &@IR.Value)
        ResByte => (self.ctx.getConstInt32(value & 0xFF) : &@IR.Value)
        _ => (self.ctx.getConstInt32(value) : &@IR.Value)
      }
    SPInt64Lit(value) => (self.ctx.getConstInt64(value) : &@IR.Value)
    SPUIntLit(value) => (self.ctx.getConstInt32(value.to_int()) : &@IR.Value)
    SPUInt64Lit(value) =>
      (self.ctx.getConstInt64(value.to_int64()) : &@IR.Value)
    SPByteLit(value) => (self.ctx.getConstInt32(value) : &@IR.Value)
    SPCharLit(value) => (self.ctx.getConstInt32(value) : &@IR.Value)
    SPFloatLit(value) =>
      self.materialize_float_const((self.ctx.getConstFloat(value) : &@IR.Value))
    SPDoubleLit(value) => (self.ctx.getConstDouble(value) : &@IR.Value)
    _ =>
      raise FrontendError(
        "internal lowering error: expected a range bound literal",
      )
  }
}

///|
/// Test one pattern against an already-loaded scrutinee value of
/// type `ty`. Emits a chain of tests in the current block: on the
/// first failure, branches to `fail_bb` and returns; on full
/// success, falls through to the caller's body block. Literal
/// patterns compare with `ICmpEQ`; constructor patterns compare the
/// header tag; tuple patterns load each element once and recurse;
/// array patterns check the length and load fixed prefix/suffix
/// elements. Range patterns test `lo <= x` and `x <= hi` / `x < hi`
/// (the appropriate signed/unsigned predicate for the scrutinee
/// width); string patterns test `mb_string_compare` against 0;
/// or-patterns try each branch in turn. Binding/wildcard
/// sub-patterns always pass. The caller must `setInsertPoint` to
/// the case's body block after this returns (success falls through;
/// failure has terminated the block).
fn Lowerer::test_pattern(
  self : Lowerer,
  pattern : SubPattern,
  ty : ResTy,
  value : &@IR.Value,
  fail_bb : @IR.BasicBlock,
) -> Unit raise {
  match pattern {
    SPWild | SPBind(_) => ()
    SPStringLit(units) =>
      match ty {
        ResString => {
          // Exact code-unit equality via the same `mb_string_compare`
          // `==` path as string expressions: build a fresh literal
          // string, compare, then release both operands (the
          // scrutinee's fresh reference is dropped by the match
          // caller, the literal's by us here).
          let len_value = (self.ctx.getConstInt32(units.length()) : &@IR.Value)
          let literal_ptr = self.call_runtime_ptr("moonbit_make_string_raw", [
            len_value,
          ])
          let i16_as_type = (self.i16_ty : &@IR.Type)
          for i, unit in units {
            let index_value = (self.ctx.getConstInt32(i) : &@IR.Value)
            let elem_ptr = self.element_ptr(
              literal_ptr, i16_as_type, index_value,
            )
            let _ = self.builder.createStore(
              (self.ctx.getConstInt16(Int16::from_int(unit)) : &@IR.Value),
              elem_ptr,
            )
          }
          self.incref(ResString, value)
          let cmp = self.call_runtime("mb_string_compare", [value, literal_ptr])
          let _ = self.builder.createCall(self.runtime_func("moonbit_decref"), [
            value,
          ])
          let _ = self.builder.createCall(self.runtime_func("moonbit_decref"), [
            literal_ptr,
          ])
          let is_equal = self.builder.createICmpEQ(
            self.builder.createSExt(cmp, (self.i64_ty : &@IR.IntegerType)),
            (self.ctx.getConstInt64(0) : &@IR.Value),
          )
          let func = self.builder.getInsertFunction()
          let ok_bb = self.add_block(func, "pat_test_ok")
          if !self.block_terminated() {
            let _ = self.builder.createCondBr(is_equal, ok_bb, fail_bb)
          }
          self.builder.setInsertPoint(ok_bb)
        }
        _ =>
          raise FrontendError(
            "internal lowering error: string pattern against non-String value",
          )
      }
    SPRanged(lo, hi, inclusive_hi) =>
      match ty {
        ResInt
        | ResInt64
        | ResUInt
        | ResUInt64
        | ResInt16
        | ResUInt16
        | ResByte
        | ResChar => {
          let func = self.builder.getInsertFunction()
          let mut ok_bb = self.add_block(func, "pat_test_ok")
          match lo {
            SPWild => ()
            _ => {
              let lo_value = self.range_bound_value(lo, ty)
              let cmp_lhs = value
              let cmp_rhs = lo_value
              let ge = match ty {
                ResUInt | ResUInt64 | ResUInt16 | ResByte | ResChar =>
                  self.builder.createICmpUGE(cmp_lhs, cmp_rhs)
                _ => self.builder.createICmpSGE(cmp_lhs, cmp_rhs)
              }
              if !self.block_terminated() {
                let _ = self.builder.createCondBr(ge, ok_bb, fail_bb)
              }
              self.builder.setInsertPoint(ok_bb)
              ok_bb = self.add_block(func, "pat_test_ok")
            }
          }
          match hi {
            SPWild => {
              let _ = ok_bb
            }
            _ => {
              let hi_value = self.range_bound_value(hi, ty)
              let cmp_lhs = value
              let cmp_rhs = hi_value
              let le = match ty {
                ResUInt | ResUInt64 | ResUInt16 | ResByte | ResChar =>
                  if inclusive_hi {
                    self.builder.createICmpULE(cmp_lhs, cmp_rhs)
                  } else {
                    self.builder.createICmpULT(cmp_lhs, cmp_rhs)
                  }
                _ =>
                  if inclusive_hi {
                    self.builder.createICmpSLE(cmp_lhs, cmp_rhs)
                  } else {
                    self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
                  }
              }
              if !self.block_terminated() {
                let _ = self.builder.createCondBr(le, ok_bb, fail_bb)
              }
              self.builder.setInsertPoint(ok_bb)
            }
          }
        }
        ResFloat | ResDouble => {
          // Float/Double ranges (frontend extension; core rejects
          // them) lower to the same ordered predicates as float
          // comparisons: `lo <= x` and `x <= hi` / `x < hi`, using
          // the ordered `fcmp` forms so a NaN scrutinee fails every
          // test and falls through, exactly like `x >= lo` / `x <=
          // hi` in an expression. `_` bounds are unbounded.
          let func = self.builder.getInsertFunction()
          let mut ok_bb = self.add_block(func, "pat_test_ok")
          match lo {
            SPWild => ()
            _ => {
              let lo_value = self.range_bound_value(lo, ty)
              let ge = self.builder.createFCmpOGE(value, lo_value)
              if !self.block_terminated() {
                let _ = self.builder.createCondBr(ge, ok_bb, fail_bb)
              }
              self.builder.setInsertPoint(ok_bb)
              ok_bb = self.add_block(func, "pat_test_ok")
            }
          }
          match hi {
            SPWild => {
              let _ = ok_bb
            }
            _ => {
              let hi_value = self.range_bound_value(hi, ty)
              let le = if inclusive_hi {
                self.builder.createFCmpOLE(value, hi_value)
              } else {
                self.builder.createFCmpOLT(value, hi_value)
              }
              if !self.block_terminated() {
                let _ = self.builder.createCondBr(le, ok_bb, fail_bb)
              }
              self.builder.setInsertPoint(ok_bb)
            }
          }
        }
        _ =>
          raise FrontendError(
            "internal lowering error: range pattern against non-numeric value",
          )
      }
    SPOr(branches) => {
      // Try each branch in order: a branch that fails falls
      // through to the next branch's test; only the last branch
      // fails into `fail_bb`. On success every branch lands in
      // the shared `ok_bb`, and the caller binds from the first
      // branch, which typecheck verified binds the same names as
      // every other branch.
      let func = self.builder.getInsertFunction()
      let ok_bb = self.add_block(func, "pat_or_ok")
      let mut i = 0
      while i < branches.length() {
        let branch_fail = if i + 1 < branches.length() {
          self.add_block(func, "pat_or_next")
        } else {
          fail_bb
        }
        self.test_pattern(branches[i], ty, value, branch_fail)
        if !self.block_terminated() {
          let _ = self.builder.createBr(ok_bb)
        }
        if i + 1 < branches.length() {
          self.builder.setInsertPoint(branch_fail)
        }
        i = i + 1
      }
      self.builder.setInsertPoint(ok_bb)
    }
    SPIntLit(_)
    | SPInt64Lit(_)
    | SPUIntLit(_)
    | SPUInt64Lit(_)
    | SPByteLit(_)
    | SPCharLit(_)
    | SPBoolLit(_) => {
      let literal = self.literal_pattern_value(pattern)
      let comparison = self.builder.createICmpEQ(value, literal)
      let func = self.builder.getInsertFunction()
      let ok_bb = self.add_block(func, "pat_test_ok")
      if !self.block_terminated() {
        let _ = self.builder.createCondBr(comparison, ok_bb, fail_bb)
      }
      self.builder.setInsertPoint(ok_bb)
    }
    SPFloatLit(_) | SPDoubleLit(_) => {
      // Ordered equality, matching float `==` in expressions: a
      // NaN scrutinee never matches a literal pattern.
      let literal = self.literal_pattern_value(pattern)
      let comparison = self.builder.createFCmpOEQ(value, literal)
      let func = self.builder.getInsertFunction()
      let ok_bb = self.add_block(func, "pat_test_ok")
      if !self.block_terminated() {
        let _ = self.builder.createCondBr(comparison, ok_bb, fail_bb)
      }
      self.builder.setInsertPoint(ok_bb)
    }
    SPBytesLit(bytes) =>
      match ty {
        ResBytes => self.test_bytes_pattern(value, bytes, fail_bb)
        _ =>
          raise FrontendError(
            "internal lowering error: bytes pattern against non-Bytes value",
          )
      }
    SPConstr(variant, arg_pats) =>
      match ty {
        ResEnum(enum_name) => {
          let variants = self.enum_variant_decls(enum_name)
          let mut tag = 0
          let mut found = false
          let mut variant_args : Array[Ty] = []
          for decl in variants {
            if decl.name == variant {
              found = true
              variant_args = decl.args
              break
            }
            tag = tag + 1
          }
          if !found {
            raise FrontendError(
              "internal lowering error: unknown variant '\{variant}' in pattern",
            )
          }
          let tag_value = self.meta_tag_value(value)
          let comparison = self.builder.createICmpEQ(
            tag_value,
            (self.ctx.getConstInt32(tag) : &@IR.Value),
          )
          let func = self.builder.getInsertFunction()
          let ok_bb = self.add_block(func, "pat_test_ok")
          if !self.block_terminated() {
            let _ = self.builder.createCondBr(comparison, ok_bb, fail_bb)
          }
          self.builder.setInsertPoint(ok_bb)
          if arg_pats.length() != variant_args.length() {
            raise FrontendError(
              "internal lowering error: variant '\{variant}' argument pattern count mismatch",
            )
          }
          let payload_ty = self.variant_payload_type(variant_args)
          let mut i = 0
          for arg_pat in arg_pats {
            let field_value = self.builder.createLoad(
              self.field_type_for_ty(variant_args[i]),
              self.struct_field_ptr(value, payload_ty, i),
            )
            self.test_pattern(
              arg_pat,
              self.res_of_decl_ty(variant_args[i]),
              field_value,
              fail_bb,
            )
            i = i + 1
          }
        }
        _ =>
          raise FrontendError(
            "internal lowering error: constructor pattern against non-enum value",
          )
      }
    SPTuple(subpats) =>
      match ty {
        ResTuple(elems) => {
          if subpats.length() != elems.length() {
            raise FrontendError(
              "internal lowering error: tuple pattern arity mismatch",
            )
          }
          let payload_ty = self.tuple_payload_type(elems)
          let mut i = 0
          for subpat in subpats {
            let element_value = self.builder.createLoad(
              self.value_type(elems[i]),
              self.struct_field_ptr(value, payload_ty, i),
            )
            self.test_pattern(subpat, elems[i], element_value, fail_bb)
            i = i + 1
          }
        }
        _ =>
          raise FrontendError(
            "internal lowering error: tuple pattern against non-tuple value",
          )
      }
    SPArray(prefix, suffix, _) =>
      match ty {
        ResArray(elem) => {
          let length_value = self.array_len_value(value)
          let needed = prefix.length() + suffix.length()
          let func = self.builder.getInsertFunction()
          let ok_bb = self.add_block(func, "pat_test_ok")
          if !self.block_terminated() {
            let enough = self.builder.createICmpSGE(
              length_value,
              (self.ctx.getConstInt32(needed) : &@IR.Value),
            )
            let _ = self.builder.createCondBr(enough, ok_bb, fail_bb)
          }
          self.builder.setInsertPoint(ok_bb)
          let mut i = 0
          for subpat in prefix {
            let element_value = self.builder.createLoad(
              self.elem_type(elem),
              self.element_ptr(
                value,
                self.elem_type(elem),
                (self.ctx.getConstInt32(i) : &@IR.Value),
              ),
            )
            self.test_pattern(subpat, elem, element_value, fail_bb)
            i = i + 1
          }
          let mut j = 0
          while j < suffix.length() {
            let index = self.builder.createSub(
              length_value,
              (self.ctx.getConstInt32(suffix.length() - j) : &@IR.Value),
            )
            let element_value = self.builder.createLoad(
              self.elem_type(elem),
              self.element_ptr(value, self.elem_type(elem), index),
            )
            self.test_pattern(suffix[j], elem, element_value, fail_bb)
            j = j + 1
          }
        }
        _ =>
          raise FrontendError(
            "internal lowering error: array pattern against non-array value",
          )
      }
  }
}

///|
/// Test a `Bytes` scrutinee against a `b"..."` literal pattern:
/// exact byte-wise equality (the core semantics, verified by
/// probe: a literal matches only a scrutinee of the same length
/// and content, never a prefix). The scrutinee's length is loaded
/// once from its header `meta` field; a length mismatch fails
/// immediately, otherwise each byte is compared in order with
/// `ICmpEQ` on the zero-extended `i8` loads, failing into
/// `fail_bb` on the first difference. Success falls through to a
/// fresh ok block (the caller branches from there into the body).
fn Lowerer::test_bytes_pattern(
  self : Lowerer,
  value : &@IR.Value,
  bytes : Array[Int32],
  fail_bb : @IR.BasicBlock,
) -> Unit raise {
  let func = self.builder.getInsertFunction()
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(value),
  )
  let mut ok_bb = self.add_block(func, "pat_test_ok")
  let length_eq = self.builder.createICmpEQ(
    length_value,
    (self.ctx.getConstInt32(bytes.length()) : &@IR.Value),
  )
  if !self.block_terminated() {
    let _ = self.builder.createCondBr(length_eq, ok_bb, fail_bb)
  }
  self.builder.setInsertPoint(ok_bb)
  let i8_as_type = (self.ctx.getInt8Ty() : &@IR.Type)
  for i, byte in bytes {
    let elem_value = self.builder.createLoad(
      i8_as_type,
      self.element_ptr(
        value,
        i8_as_type,
        (self.ctx.getConstInt32(i) : &@IR.Value),
      ),
    )
    let byte_eq = self.builder.createICmpEQ(
      self.builder.createZExt(elem_value, (self.i32_ty : &@IR.IntegerType)),
      (self.ctx.getConstInt32(byte & 0xFF) : &@IR.Value),
    )
    ok_bb = self.add_block(func, "pat_test_ok")
    if !self.block_terminated() {
      let _ = self.builder.createCondBr(byte_eq, ok_bb, fail_bb)
    }
    self.builder.setInsertPoint(ok_bb)
  }
}

///|
/// Bind the names of `pattern` from an already-matched `value` of
/// type `ty` into `env`, recording counted bindings in `scope`
/// (dropped by the caller when the case body finishes). Mirrors
/// `bind_constr_pattern` but recursive over every pattern form.
/// Must be called after `test_pattern` succeeded, so every nested
/// value is known to have the shape the pattern expects.
fn Lowerer::bind_pattern(
  self : Lowerer,
  pattern : SubPattern,
  ty : ResTy,
  value : &@IR.Value,
  env : Map[String, &@IR.Value],
  scope : Array[OwnedBinding],
  loops : Array[LoopTarget],
) -> Unit raise {
  let _ = loops
  match pattern {
    SPBind(name) => {
      if is_counted_ty(ty) {
        scope.push({ ty, value: Some(value), slot: None, cursor: None, })
      }
      self.incref(ty, value)
      env.set(name, value)
    }
    SPWild => ()
    SPStringLit(_) | SPBytesLit(_) | SPRanged(_, _, _) => ()
    SPOr(branches) =>
      // The successful branch binds exactly the names of the
      // first branch (verified at typecheck), so binding from the
      // first branch is correct for every successful branch.
      self.bind_pattern(branches[0], ty, value, env, scope, loops)
    SPIntLit(_)
    | SPInt64Lit(_)
    | SPUIntLit(_)
    | SPUInt64Lit(_)
    | SPByteLit(_)
    | SPCharLit(_)
    | SPBoolLit(_)
    | SPFloatLit(_)
    | SPDoubleLit(_) => ()
    SPConstr(variant, arg_pats) =>
      match ty {
        ResEnum(enum_name) => {
          let variants = self.enum_variant_decls(enum_name)
          let mut variant_args : Array[Ty] = []
          for decl in variants {
            if decl.name == variant {
              variant_args = decl.args
              break
            }
          }
          if arg_pats.length() != variant_args.length() {
            raise FrontendError(
              "internal lowering error: variant '\{variant}' argument pattern count mismatch",
            )
          }
          let payload_ty = self.variant_payload_type(variant_args)
          let mut i = 0
          for arg_pat in arg_pats {
            let field_value = self.builder.createLoad(
              self.field_type_for_ty(variant_args[i]),
              self.struct_field_ptr(value, payload_ty, i),
            )
            self.bind_pattern(
              arg_pat,
              self.res_of_decl_ty(variant_args[i]),
              field_value,
              env,
              scope,
              loops,
            )
            i = i + 1
          }
        }
        _ =>
          raise FrontendError(
            "internal lowering error: constructor pattern against non-enum value",
          )
      }
    SPTuple(subpats) =>
      match ty {
        ResTuple(elems) => {
          if subpats.length() != elems.length() {
            raise FrontendError(
              "internal lowering error: tuple pattern arity mismatch",
            )
          }
          let payload_ty = self.tuple_payload_type(elems)
          let mut i = 0
          for subpat in subpats {
            let element_value = self.builder.createLoad(
              self.value_type(elems[i]),
              self.struct_field_ptr(value, payload_ty, i),
            )
            self.bind_pattern(
              subpat,
              elems[i],
              element_value,
              env,
              scope,
              loops,
            )
            i = i + 1
          }
        }
        _ =>
          raise FrontendError(
            "internal lowering error: tuple pattern against non-tuple value",
          )
      }
    SPArray(prefix, suffix, rest_name) =>
      match ty {
        ResArray(elem) => {
          let mut i = 0
          for subpat in prefix {
            let element_value = self.builder.createLoad(
              self.elem_type(elem),
              self.array_element_ptr(
                value,
                self.elem_type(elem),
                (self.ctx.getConstInt32(i) : &@IR.Value),
              ),
            )
            self.bind_pattern(subpat, elem, element_value, env, scope, loops)
            i = i + 1
          }
          let length_value = self.array_len_value(value)
          let mut j = 0
          while j < suffix.length() {
            let index = self.builder.createSub(
              length_value,
              (self.ctx.getConstInt32(suffix.length() - j) : &@IR.Value),
            )
            let element_value = self.builder.createLoad(
              self.elem_type(elem),
              self.array_element_ptr(value, self.elem_type(elem), index),
            )
            self.bind_pattern(suffix[j], elem, element_value, env, scope, loops)
            j = j + 1
          }
          match rest_name {
            Some(name) => {
              let rest_ptr = self.build_rest_slice(
                value,
                elem,
                prefix.length(),
                suffix.length(),
              )
              scope.push({
                ty,
                value: Some(rest_ptr),
                slot: None,
                cursor: None,
              })
              env.set(name, rest_ptr)
            }
            None => ()
          }
        }
        _ =>
          raise FrontendError(
            "internal lowering error: array pattern against non-array value",
          )
      }
  }
}

///|
/// Build a fresh owned `Array[elem]` holding the middle segment of
/// `source` (elements `head_count .. length - tail_count`), copying
/// with an incref per reference element. Mirrors `lower_slice`'s
/// copy loop but takes raw indices instead of a `TypedExpr`.
fn Lowerer::build_rest_slice(
  self : Lowerer,
  source : &@IR.Value,
  elem : ResTy,
  head_count : Int32,
  tail_count : Int32,
) -> &@IR.Value raise {
  // `source` is an `Array[T]` shell; read `len` from the shell
  // and copy through its `buf` payload. The result is a fresh
  // shell wrapping a raw payload of the middle range.
  let buf = self.array_buf_ptr(source)
  let length_value = self.array_len_value(source)
  let count = self.builder.createSub(
    length_value,
    (self.ctx.getConstInt32(head_count + tail_count) : &@IR.Value),
  )
  let result_ptr = match elem {
    ResInt64 | ResUInt64 =>
      self.call_runtime_ptr("moonbit_make_int64_array_raw", [count])
    ResFloat => self.call_runtime_ptr("moonbit_make_float_array_raw", [count])
    ResDouble => self.call_runtime_ptr("moonbit_make_double_array_raw", [count])
    _ =>
      if is_ref_elem(elem) {
        self.call_runtime_ptr("moonbit_make_ref_array_raw", [count])
      } else {
        self.call_runtime_ptr("moonbit_make_int32_array_raw", [count])
      }
  }
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("rest_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "rest_cond")
  let body_bb = self.add_block(func, "rest_body")
  let step_bb = self.add_block(func, "rest_step")
  let merge_bb = self.add_block(func, "rest_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let in_range = self.builder.createICmpSLT(current, count)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let src_index = self.builder.createAdd(
    index_value,
    (self.ctx.getConstInt32(head_count) : &@IR.Value),
  )
  let element = self.builder.createLoad(
    self.elem_type(elem),
    self.element_ptr(buf, self.elem_type(elem), src_index),
  )
  self.incref(elem, element)
  let _ = self.builder.createStore(
    self.normalize_int16(element, elem),
    self.element_ptr(result_ptr, self.elem_type(elem), index_value),
  )
  let _ = self.builder.createBr(step_bb)
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(merge_bb)
  self.make_array_shell(result_ptr, count)
}

///|
fn Lowerer::lower_integer_binop(
  self : Lowerer,
  op : String,
  lhs : &@IR.Value,
  rhs : &@IR.Value,
  ty : ResTy,
) -> &@IR.Value raise {
  let raw = match (op, ty) {
    ("+", _) => self.builder.createAdd(lhs, rhs)
    ("-", _) => self.builder.createSub(lhs, rhs)
    ("*", _) => self.builder.createMul(lhs, rhs)
    ("/", ResUInt) => self.call_runtime("mb_udiv32", [lhs, rhs])
    ("/", ResUInt64) => self.call_runtime("mb_udiv64", [lhs, rhs])
    ("/", _) => self.builder.createSDiv(lhs, rhs)
    ("%", ResUInt) => self.call_runtime("mb_urem32", [lhs, rhs])
    ("%", ResUInt64) => self.call_runtime("mb_urem64", [lhs, rhs])
    ("%", _) => self.builder.createSRem(lhs, rhs)
    ("&", _) => self.builder.createAnd(lhs, rhs)
    ("|", _) => self.builder.createOr(lhs, rhs)
    ("^", _) => self.builder.createXor(lhs, rhs)
    ("<<", _) => {
      let (mask, amount) = if int_width(ty) == 64 {
        // The shift amount arrives as `i32` (Int); widen it to i64.
        let i64_as_integer = (self.i64_ty : &@IR.IntegerType)
        (
          (self.ctx.getConstInt64(63) : &@IR.Value),
          self.builder.createZExt(rhs, i64_as_integer),
        )
      } else {
        ((self.ctx.getConstInt32(31) : &@IR.Value), rhs)
      }
      let masked = self.builder.createAnd(amount, mask)
      self.builder.createShl(lhs, masked)
    }
    (">>", _) => {
      let (mask, amount) = if int_width(ty) == 64 {
        let i64_as_integer = (self.i64_ty : &@IR.IntegerType)
        (
          (self.ctx.getConstInt64(63) : &@IR.Value),
          self.builder.createZExt(rhs, i64_as_integer),
        )
      } else {
        ((self.ctx.getConstInt32(31) : &@IR.Value), rhs)
      }
      let masked = self.builder.createAnd(amount, mask)
      let signed_shift = match ty {
        ResInt | ResInt64 | ResInt16 => true
        _ => false
      }
      if signed_shift {
        self.builder.createAShr(lhs, masked)
      } else {
        self.builder.createLShr(lhs, masked)
      }
    }
    _ =>
      raise FrontendError(
        "internal lowering error: unsupported integer operator '\{op}'",
      )
  }
  self.normalize_int16(raw, ty)
}

///|
/// Lower a floating-point binary operator on already-evaluated
/// operands. `+`/`-`/`*`/`/` map to `fadd`/`fsub`/`fmul`/`fdiv` and
/// `%` to `frem` (truncated remainder, sign of the dividend — the
/// same semantics core's `Float::mod`/`Double` `%` use via `frem`).
fn Lowerer::lower_float_binop(
  self : Lowerer,
  op : String,
  lhs : &@IR.Value,
  rhs : &@IR.Value,
  ty : ResTy,
) -> &@IR.Value raise {
  match op {
    "+" => self.builder.createFAdd(lhs, rhs)
    "-" => self.builder.createFSub(lhs, rhs)
    "*" => self.builder.createFMul(lhs, rhs)
    "/" => self.builder.createFDiv(lhs, rhs)
    // MoonMIR's riscv64/aarch64 backends have no `frem` instruction,
    // so float `%` goes through C `fmod` helpers, mirroring how
    // unsigned division uses runtime helpers.
    "%" =>
      match ty {
        ResFloat => self.call_runtime("mb_fmod32", [lhs, rhs])
        ResDouble => self.call_runtime("mb_fmod64", [lhs, rhs])
        _ =>
          raise FrontendError(
            "internal lowering error: float operator '%' on non-float type",
          )
      }
    _ =>
      raise FrontendError(
        "internal lowering error: unsupported float operator '\{op}'",
      )
  }
}

///|
/// Lower a floating-point comparison. Ordered predicates (`oeq`,
/// `one`, `olt`, `ole`, `ogt`, `oge`) match core: a comparison
/// involving NaN is false for every operator, including `!=`.
fn Lowerer::lower_float_compare(
  self : Lowerer,
  op : String,
  lhs : &@IR.Value,
  rhs : &@IR.Value,
) -> &@IR.Value raise {
  // Materialize bare Float constants into registers first: MoonMIR
  // loads a float FImm with the double bit pattern (see
  // `materialize_float_const`), which would corrupt a `Float`
  // literal operand.
  let lhs = self.materialize_float_const(lhs)
  let rhs = self.materialize_float_const(rhs)
  match op {
    "==" => self.builder.createFCmpOEQ(lhs, rhs)
    "!=" => self.builder.createFCmpONE(lhs, rhs)
    "<" => self.builder.createFCmpOLT(lhs, rhs)
    "<=" => self.builder.createFCmpOLE(lhs, rhs)
    ">" => self.builder.createFCmpOGT(lhs, rhs)
    ">=" => self.builder.createFCmpOGE(lhs, rhs)
    _ =>
      raise FrontendError(
        "internal lowering error: unsupported float comparison '\{op}'",
      )
  }
}

///|
/// MoonMIR's `ReturnInst` translation hard-codes 64-bit handling for a
/// bare `FImm` return value, so `ret float <const>` is materialized
/// with `fmv.d.x` and reads back as a garbage Float. Route a bare
/// Float constant through `fneg` of its negation so the return
/// becomes a register move instead of an immediate. (Negation is
/// exact, so the round trip preserves the constant.)
fn Lowerer::materialize_float_return(
  self : Lowerer,
  value : &@IR.Value,
) -> &@IR.Value raise {
  match value.tryAsConstantEnum() {
    Some(ConstantFP(constant)) if value.getType().asTypeEnum() is FloatType(_) =>
      self.builder.createFNeg(
        self.ctx.getConstFloat(-Float::from_double(constant.getValue())),
      )
    _ => value
  }
}

///|
fn Lowerer::lower_expr(
  self : Lowerer,
  expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  if self.block_terminated() {
    return None
  }
  match expr.kind {
    TEAscribe(inner) => self.lower_expr(inner, env, mut_env, loops)
    TEIntLit(value) => Some((self.ctx.getConstInt32(value) : &@IR.Value))
    TEInt64Lit(value) => Some((self.ctx.getConstInt64(value) : &@IR.Value))
    TEUIntLit(value) =>
      Some((self.ctx.getConstInt32(value.to_int()) : &@IR.Value))
    TEUInt64Lit(value) =>
      Some((self.ctx.getConstInt64(value.to_int64()) : &@IR.Value))
    TEFloatLit(value) => Some((self.ctx.getConstFloat(value) : &@IR.Value))
    TEDoubleLit(value) => Some((self.ctx.getConstDouble(value) : &@IR.Value))
    TEByteLit(value) => Some((self.ctx.getConstInt32(value) : &@IR.Value))
    TECharLit(value) => Some((self.ctx.getConstInt32(value) : &@IR.Value))
    TEBoolLit(value) => Some((self.ctx.getConstBool(value) : &@IR.Value))
    TEUnitLit => None
    TEBytesLit(bytes) => {
      // A `Bytes` object: headed VAL_ARRAY-kind allocation with an
      // `i8` payload. Allocate via `moonbit_make_bytes_raw` and
      // store
      // each byte (a plain `i8` store; the runtime zeroes the
      // payload, so an empty literal needs no stores).
      let len_value = (self.ctx.getConstInt32(bytes.length()) : &@IR.Value)
      let ptr = self.call_runtime_ptr("moonbit_make_bytes_raw", [len_value])
      let i8_as_type = (self.ctx.getInt8Ty() : &@IR.Type)
      for i, byte in bytes {
        let index_value = (self.ctx.getConstInt32(i) : &@IR.Value)
        let elem_ptr = self.element_ptr(ptr, i8_as_type, index_value)
        let _ = self.builder.createStore(
          (self.ctx.getConstInt8(byte) : &@IR.Value),
          elem_ptr,
        )
      }
      Some(ptr)
    }
    TEByteConv(argument) => {
      // `Byte(x)` / `.to_byte()`: core's `Int32::to_byte` keeps the
      // low 8 bits; `Byte` inputs pass through (already in range).
      let value = self.lower_as_value(
        argument, env, mut_env, loops, "'Byte(...)' / '.to_byte()' argument",
      )
      Some(self.normalize_int16(value, ResByte))
    }
    TELNot(argument) => {
      // `x.lnot()`: bitwise NOT within the operand's width. `xor`
      // with the all-ones constant of the container width, then
      // restore the narrow-integer invariant (Int16 sign-extension,
      // UInt16/Byte masking) — exactly like `x ^ -1` in the same
      // width, which `lower_integer_binop` already normalizes.
      let value = self.lower_as_value(
        argument, env, mut_env, loops, "'.lnot()' argument",
      )
      let all_ones = match argument.ty {
        ResInt64 | ResUInt64 => (self.ctx.getConstInt64(-1) : &@IR.Value)
        _ => (self.ctx.getConstInt32(-1) : &@IR.Value)
      }
      Some(
        self.normalize_int16(
          self.builder.createXor(value, all_ones),
          argument.ty,
        ),
      )
    }
    TECharToInt(argument) =>
      // `c.to_int()` (core `Char::to_int`): identity on the code
      // point container.
      Some(
        self.lower_as_value(
          argument, env, mut_env, loops, "'.to_int()' argument",
        ),
      )
    TEBoolToInt(argument) =>
      // `b.to_int()` (core `Bool::to_int`): widen the `i1` value
      // to `i32` (0/1).
      Some(
        self.builder.createZExt(
          self.lower_as_value(
            argument, env, mut_env, loops, "'.to_int()' argument",
          ),
          (self.i32_ty : &@IR.IntegerType),
        ),
      )
    TECharToUInt(argument) =>
      // `c.to_uint()` (core `Char::to_uint`): identity on the code
      // point container, reinterpreted as unsigned.
      Some(
        self.lower_as_value(
          argument, env, mut_env, loops, "'.to_uint()' argument",
        ),
      )
    TECharFromInt(argument) => {
      // `x.to_char()` (core `Int32::to_char` / `UInt16::to_char` /
      // `Byte::to_char`): `Some(char)` when the code point is a
      // valid Unicode scalar, `None` otherwise. The result is an
      // `Option[Char]` enum object (tag 0 = `Some`, tag 1 = `None`,
      // mirroring `TEGet`'s materialization).
      let value = self.lower_as_value(
        argument, env, mut_env, loops, "'.to_char()' argument",
      )
      let instance_name = expr_option_instance(ResChar)
      let payload_ty = self.variant_payload_type([TyChar])
      let func = self.builder.getInsertFunction()
      let some_bb = self.add_block(func, "char_from_int_some")
      let none_bb = self.add_block(func, "char_from_int_none")
      let merge_bb = self.add_block(func, "char_from_int_merge")
      let entry_block = self.builder.getInsertBlock()
      let valid = self.char_scalar_test(value)
      let _ = self.builder.createCondBr(valid, some_bb, none_bb)
      self.builder.setInsertPoint(some_bb)
      let some_ptr = self.call_runtime_ptr("mb_regular_make_raw_tagged", [
        (
          self.ctx.getConstInt32(self.layout_variant_offset(instance_name, 0)) :
          &@IR.Value),
        (self.ctx.getConstInt32(0) : &@IR.Value),
        self.ctx.getConstInt32(
          self.builder
          .getInsertFunction()
          .getModule()
          .getDataLayout()
          .getTypeAllocSize((payload_ty : &@IR.Type)),
        ),
      ])
      let _ = self.builder.createStore(
        value,
        self.struct_field_ptr(some_ptr, payload_ty, 0),
      )
      let some_end = self.builder.getInsertBlock()
      if some_end.getTerminator() is None {
        let _ = self.builder.createBr(merge_bb)
      }
      self.builder.setInsertPoint(none_bb)
      let none_payload = self.variant_payload_type([])
      let none_ptr = self.call_runtime_ptr("mb_regular_make_raw_tagged", [
        (
          self.ctx.getConstInt32(self.layout_variant_offset(instance_name, 1)) :
          &@IR.Value),
        (self.ctx.getConstInt32(1) : &@IR.Value),
        self.ctx.getConstInt32(
          self.builder
          .getInsertFunction()
          .getModule()
          .getDataLayout()
          .getTypeAllocSize((none_payload : &@IR.Type)),
        ),
      ])
      let none_end = self.builder.getInsertBlock()
      if none_end.getTerminator() is None {
        let _ = self.builder.createBr(merge_bb)
      }
      self.builder.setInsertPoint(merge_bb)
      let result = self.builder.createPHI(
        self.ptr_ty,
        name=self.fresh_name("char_from_int_result"),
      )
      let _ = result.addIncoming(some_ptr, some_end)
      let _ = result.addIncoming(none_ptr, none_end)
      let _ = entry_block
      Some((result : &@IR.Value))
    }
    TEBytesMake(len, init) => {
      // `Bytes::make(len, init)`: negative `len` yields an empty
      // object (core semantics); otherwise allocate and fill every
      // slot with `init`.
      let len_value = self.lower_as_value(
        len, env, mut_env, loops, "'Bytes::make' length",
      )
      let init_value = self.lower_as_value(
        init, env, mut_env, loops, "'Bytes::make' initial value",
      )
      let func = self.builder.getInsertFunction()
      let fill_bb = self.add_block(func, "bytes_make_fill")
      let neg_bb = self.add_block(func, "bytes_make_negative")
      let done_bb = self.add_block(func, "bytes_make_done")
      let zero_value = (self.ctx.getConstInt32(0) : &@IR.Value)
      let _ = self.builder.createCondBr(
        self.builder.createICmpSGE(len_value, zero_value),
        fill_bb,
        neg_bb,
      )
      self.builder.setInsertPoint(neg_bb)
      // Only the negative-length path allocates the empty fallback.
      let empty_ptr = self.call_runtime_ptr("moonbit_make_bytes_raw", [
        zero_value,
      ])
      let _ = self.builder.createBr(done_bb)
      self.builder.setInsertPoint(fill_bb)
      let ptr = self.call_runtime_ptr("moonbit_make_bytes_raw", [len_value])
      let i8_as_type = (self.ctx.getInt8Ty() : &@IR.Type)
      let loop_bb = self.add_block(func, "bytes_make_loop")
      let body_bb = self.add_block(func, "bytes_make_body")
      let _ = self.builder.createBr(loop_bb)
      self.builder.setInsertPoint(loop_bb)
      let i_phi = self.builder.createPHI(
        self.i32_ty,
        name=self.fresh_name("make_i"),
      )
      let _ = self.builder.createCondBr(
        self.builder.createICmpSLT((i_phi : &@IR.Value), len_value),
        body_bb,
        done_bb,
      )
      self.builder.setInsertPoint(body_bb)
      let elem_ptr = self.element_ptr(ptr, i8_as_type, (i_phi : &@IR.Value))
      let _ = self.builder.createStore(
        self.builder.createTrunc(
          init_value,
          (self.ctx.getInt8Ty() : &@IR.IntegerType),
        ),
        elem_ptr,
      )
      let next = self.builder.createAdd(
        (i_phi : &@IR.Value),
        (self.ctx.getConstInt32(1) : &@IR.Value),
      )
      let _ = self.builder.createBr(loop_bb)
      let _ = i_phi.addIncoming(zero_value, fill_bb)
      let _ = i_phi.addIncoming(next, body_bb)
      self.builder.setInsertPoint(done_bb)
      let result = self.builder.createPHI(
        self.ptr_ty,
        name=self.fresh_name("bytes_make_result"),
      )
      let _ = result.addIncoming(empty_ptr, neg_bb)
      let _ = result.addIncoming(ptr, loop_bb)
      Some((result : &@IR.Value))
    }
    TEBytesFromArray(argument) => {
      // `Bytes::from_array`: copy the `i32` elements of an
      // `Array[Byte]` into a fresh `i8` Bytes payload (truncating
      // each). The source's fresh owned reference is released.
      let array_ptr = self.lower_as_value(
        argument, env, mut_env, loops, "'Bytes::from_array' argument",
      )
      let len_value = self.array_len_value(array_ptr)
      let ptr = self.call_runtime_ptr("moonbit_make_bytes_raw", [len_value])
      let i32_as_type = (self.i32_ty : &@IR.Type)
      let i8_as_type = (self.ctx.getInt8Ty() : &@IR.Type)
      let func = self.builder.getInsertFunction()
      let loop_bb = self.add_block(func, "bytes_from_array_loop")
      let body_bb = self.add_block(func, "bytes_from_array_body")
      let done_bb = self.add_block(func, "bytes_from_array_done")
      let entry_block = self.builder.getInsertBlock()
      let _ = self.builder.createBr(loop_bb)
      self.builder.setInsertPoint(loop_bb)
      let i_phi = self.builder.createPHI(
        self.i32_ty,
        name=self.fresh_name("from_array_i"),
      )
      let _ = self.builder.createCondBr(
        self.builder.createICmpSLT((i_phi : &@IR.Value), len_value),
        body_bb,
        done_bb,
      )
      self.builder.setInsertPoint(body_bb)
      let src_elem = self.builder.createLoad(
        i32_as_type,
        self.array_element_ptr(array_ptr, i32_as_type, (i_phi : &@IR.Value)),
      )
      let dst_elem = self.element_ptr(ptr, i8_as_type, (i_phi : &@IR.Value))
      let _ = self.builder.createStore(
        self.builder.createTrunc(
          src_elem,
          (self.ctx.getInt8Ty() : &@IR.IntegerType),
        ),
        dst_elem,
      )
      let next = self.builder.createAdd(
        (i_phi : &@IR.Value),
        (self.ctx.getConstInt32(1) : &@IR.Value),
      )
      let _ = self.builder.createBr(loop_bb)
      let _ = i_phi.addIncoming(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        entry_block,
      )
      let _ = i_phi.addIncoming(next, body_bb)
      self.builder.setInsertPoint(done_bb)
      if !self.block_terminated() {
        self.drop_value(argument.ty, array_ptr)
      }
      Some(ptr)
    }
    TEStringToBytes(target) => {
      // `String::to_bytes()` in core produces the string's UTF-16LE
      // byte sequence. The String payload is already `i16` units in
      // little-endian memory order, so a byte-for-byte copy of
      // `2 * length` bytes is exactly the UTF-16LE encoding.
      let string_ptr = self.lower_as_value(
        target, env, mut_env, loops, "'.to_bytes()' target",
      )
      let len_value = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(string_ptr),
      )
      let byte_len = self.builder.createMul(
        len_value,
        (self.ctx.getConstInt32(2) : &@IR.Value),
      )
      let ptr = self.call_runtime_ptr("moonbit_make_bytes_raw", [byte_len])
      let i8_as_type = (self.ctx.getInt8Ty() : &@IR.Type)
      let func = self.builder.getInsertFunction()
      let loop_bb = self.add_block(func, "string_to_bytes_loop")
      let body_bb = self.add_block(func, "string_to_bytes_body")
      let done_bb = self.add_block(func, "string_to_bytes_done")
      let entry_block = self.builder.getInsertBlock()
      let _ = self.builder.createBr(loop_bb)
      self.builder.setInsertPoint(loop_bb)
      let i_phi = self.builder.createPHI(
        self.i32_ty,
        name=self.fresh_name("to_bytes_i"),
      )
      let _ = self.builder.createCondBr(
        self.builder.createICmpSLT((i_phi : &@IR.Value), byte_len),
        body_bb,
        done_bb,
      )
      self.builder.setInsertPoint(body_bb)
      let src_byte = self.builder.createLoad(
        (self.ctx.getInt8Ty() : &@IR.Type),
        self.element_ptr(string_ptr, i8_as_type, (i_phi : &@IR.Value)),
      )
      let _ = self.builder.createStore(
        src_byte,
        self.element_ptr(ptr, i8_as_type, (i_phi : &@IR.Value)),
      )
      let next = self.builder.createAdd(
        (i_phi : &@IR.Value),
        (self.ctx.getConstInt32(1) : &@IR.Value),
      )
      let _ = self.builder.createBr(loop_bb)
      let _ = i_phi.addIncoming(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        entry_block,
      )
      let _ = i_phi.addIncoming(next, body_bb)
      self.builder.setInsertPoint(done_bb)
      if !self.block_terminated() {
        self.drop_value(target.ty, string_ptr)
      }
      Some(ptr)
    }
    TEBytesToArray(target) => {
      // `Bytes::to_array()`: copy the `i8` payload into a fresh
      // `Array[Byte]` (zero-extending each byte to `i32`). The
      // Bytes argument's fresh owned reference is released.
      let bytes_ptr = self.lower_as_value(
        target, env, mut_env, loops, "'.to_array()' target",
      )
      let len_value = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(bytes_ptr),
      )
      let ptr = self.call_runtime_ptr("moonbit_make_int32_array_raw", [
        len_value,
      ])
      let i8_as_type = (self.ctx.getInt8Ty() : &@IR.Type)
      let func = self.builder.getInsertFunction()
      let loop_bb = self.add_block(func, "bytes_to_array_loop")
      let body_bb = self.add_block(func, "bytes_to_array_body")
      let done_bb = self.add_block(func, "bytes_to_array_done")
      let entry_block = self.builder.getInsertBlock()
      let _ = self.builder.createBr(loop_bb)
      self.builder.setInsertPoint(loop_bb)
      let i_phi = self.builder.createPHI(
        self.i32_ty,
        name=self.fresh_name("to_array_i"),
      )
      let _ = self.builder.createCondBr(
        self.builder.createICmpSLT((i_phi : &@IR.Value), len_value),
        body_bb,
        done_bb,
      )
      self.builder.setInsertPoint(body_bb)
      let src_byte = self.builder.createLoad(
        (self.ctx.getInt8Ty() : &@IR.Type),
        self.element_ptr(bytes_ptr, i8_as_type, (i_phi : &@IR.Value)),
      )
      let _ = self.builder.createStore(
        self.builder.createZExt(src_byte, (self.i32_ty : &@IR.IntegerType)),
        self.element_ptr(ptr, (self.i32_ty : &@IR.Type), (i_phi : &@IR.Value)),
      )
      let next = self.builder.createAdd(
        (i_phi : &@IR.Value),
        (self.ctx.getConstInt32(1) : &@IR.Value),
      )
      let _ = self.builder.createBr(loop_bb)
      let _ = i_phi.addIncoming(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        entry_block,
      )
      let _ = i_phi.addIncoming(next, body_bb)
      self.builder.setInsertPoint(done_bb)
      if !self.block_terminated() {
        self.drop_value(target.ty, bytes_ptr)
      }
      Some(self.make_array_shell(ptr, len_value))
    }
    TEBytesAdd(lhs, rhs) => {
      // `Bytes + Bytes`: runtime concatenates into a fresh object;
      // both operands' fresh owned references are released.
      let lhs_value = self.lower_as_value(
        lhs, env, mut_env, loops, "left operand of '+'",
      )
      let rhs_value = self.lower_as_value(
        rhs, env, mut_env, loops, "right operand of '+'",
      )
      let lhs_len = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(lhs_value),
      )
      let rhs_len = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(rhs_value),
      )
      let total = self.builder.createAdd(lhs_len, rhs_len)
      let result = self.call_runtime_ptr("moonbit_make_bytes_raw", [total])
      let func = self.builder.getInsertFunction()
      let idx_ptr = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("bytes_add_idx"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        idx_ptr,
      )
      let loop_bb = self.add_block(func, "bytes_add_loop")
      let body_bb = self.add_block(func, "bytes_add_body")
      let done_bb = self.add_block(func, "bytes_add_done")
      let _ = self.builder.createBr(loop_bb)
      self.builder.setInsertPoint(loop_bb)
      let i = self.builder.createLoad(self.i32_ty, idx_ptr)
      let _ = self.builder.createCondBr(
        self.builder.createICmpSLT(i, total),
        body_bb,
        done_bb,
      )
      self.builder.setInsertPoint(body_bb)
      let i2 = self.builder.createLoad(self.i32_ty, idx_ptr)
      let src = self.builder.createICmpSLT(i2, lhs_len)
      let src_bb = self.add_block(func, "bytes_add_lhs")
      let dst_bb = self.add_block(func, "bytes_add_rhs")
      let next_bb = self.add_block(func, "bytes_add_next")
      let _ = self.builder.createCondBr(src, src_bb, dst_bb)
      self.builder.setInsertPoint(src_bb)
      let byte = self.builder.createLoad(
        (self.ctx.getInt8Ty() : &@IR.Type),
        self.element_ptr(lhs_value, (self.ctx.getInt8Ty() : &@IR.Type), i2),
      )
      let _ = self.builder.createStore(
        byte,
        self.element_ptr(result, (self.ctx.getInt8Ty() : &@IR.Type), i2),
      )
      let _ = self.builder.createBr(next_bb)
      self.builder.setInsertPoint(dst_bb)
      let j = self.builder.createSub(i2, lhs_len)
      let byte2 = self.builder.createLoad(
        (self.ctx.getInt8Ty() : &@IR.Type),
        self.element_ptr(rhs_value, (self.ctx.getInt8Ty() : &@IR.Type), j),
      )
      let _ = self.builder.createStore(
        byte2,
        self.element_ptr(result, (self.ctx.getInt8Ty() : &@IR.Type), i2),
      )
      let _ = self.builder.createBr(next_bb)
      self.builder.setInsertPoint(next_bb)
      let next_i = self.builder.createLoad(self.i32_ty, idx_ptr)
      let _ = self.builder.createStore(
        self.builder.createAdd(next_i, (self.ctx.getConstInt32(1) : &@IR.Value)),
        idx_ptr,
      )
      let _ = self.builder.createBr(loop_bb)
      self.builder.setInsertPoint(done_bb)
      self.drop_value(lhs.ty, lhs_value)
      self.drop_value(rhs.ty, rhs_value)
      Some(result)
    }
    TEVar(name) =>
      match mut_env.get(name) {
        Some(ptr) =>
          match expr.ty {
            ResUnit => None
            ResInt
            | ResInt64
            | ResUInt
            | ResUInt64
            | ResInt16
            | ResUInt16
            | ResByte
            | ResChar
            | ResFloat
            | ResDouble
            | ResBool
            | ResArray(_)
            | ResFixedArray(_)
            | ResUninitializedArray(_)
            | ResArrayView(_)
            | ResMutArrayView(_)
            | ResMap(_, _)
            | ResSet(_)
            | ResString
            | ResBytes
            | ResBytesView
            | ResStringView
            | ResV128
            | ResReadOnlyArray(_)
            | ResFn(_, _)
            | ResStruct(_)
            | ResEnum(_)
            | ResTuple(_)
            | ResError
            | ResSourceLoc
            | ResAny
            | ResObject(_) => {
              let value = self.builder.createLoad(
                self.alloca_type(expr.ty),
                ptr,
              )
              // Reading a counted binding yields a fresh owned reference.
              self.incref(expr.ty, value)
              Some(value)
            }
            ResNever =>
              raise FrontendError(
                "internal lowering error: mutable variable '\{name}' has type Never",
              )
            ResIter(_) =>
              raise FrontendError(
                "internal lowering error: Iter value reached lowering as a materialized value",
              )
          }
        None =>
          match self.top_let_globals.get(name) {
            Some(global) =>
              // Degraded top-level `let`: load the global slot
              // initialized once by `mb_init_top_lets()`. The slot
              // keeps its own reference; a read of a counted value
              // takes a fresh owned reference (typecheck currently
              // admits only scalar types, so this is a no-op there).
              match expr.ty {
                ResUnit => None
                _ => {
                  let value = self.builder.createLoad(
                    self.value_type(expr.ty),
                    (global : &@IR.Value),
                  )
                  self.incref(expr.ty, value)
                  Some(value)
                }
              }
            None =>
              match expr.ty {
                ResUnit => None
                ResInt
                | ResInt64
                | ResUInt
                | ResUInt64
                | ResInt16
                | ResUInt16
                | ResByte
                | ResChar
                | ResFloat
                | ResDouble
                | ResBool
                | ResArray(_)
                | ResFixedArray(_)
                | ResUninitializedArray(_)
                | ResArrayView(_)
                | ResMutArrayView(_)
                | ResMap(_, _)
                | ResSet(_)
                | ResString
                | ResBytes
                | ResBytesView
                | ResStringView
                | ResV128
                | ResReadOnlyArray(_)
                | ResFn(_, _)
                | ResStruct(_)
                | ResEnum(_)
                | ResTuple(_)
                | ResError
                | ResSourceLoc
                | ResAny
                | ResObject(_) =>
                  match env.get(name) {
                    Some(value) => {
                      // `env` values are owned by their binding (let RHS
                      // transfer) or by the callee (parameters); a read
                      // takes a fresh owned reference.
                      self.incref(expr.ty, value)
                      Some(value)
                    }
                    None =>
                      raise FrontendError(
                        "internal lowering error: unbound variable '\{name}'",
                      )
                  }
                ResNever =>
                  raise FrontendError(
                    "internal lowering error: variable '\{name}' has type Never",
                  )
                ResIter(_) =>
                  raise FrontendError(
                    "internal lowering error: Iter value reached lowering as a materialized value",
                  )
              }
          }
      }
    TECall(name, args) => {
      let func = match self.funcs.get(name) {
        Some(func) => func
        None =>
          raise FrontendError(
            "internal lowering error: unknown function '\{name}'",
          )
      }
      let arg_values : Array[&@IR.Value] = []
      for arg in args {
        match arg.ty {
          ResUnit => {
            let _ = self.lower_expr(arg, env, mut_env, loops)
            arg_values.push(self.unit_value())
          }
          ResInt
          | ResInt64
          | ResUInt
          | ResUInt64
          | ResInt16
          | ResUInt16
          | ResByte
          | ResChar
          | ResFloat
          | ResDouble
          | ResBool
          | ResArray(_)
          | ResFixedArray(_)
          | ResUninitializedArray(_)
          | ResArrayView(_)
          | ResMutArrayView(_)
          | ResMap(_, _)
          | ResSet(_)
          | ResString
          | ResBytes
          | ResBytesView
          | ResStringView
          | ResV128
          | ResReadOnlyArray(_)
          | ResFn(_, _)
          | ResStruct(_)
          | ResEnum(_)
          | ResTuple(_)
          | ResError
          | ResSourceLoc
          | ResAny
          | ResObject(_) =>
            // The fresh owned reference transfers to the callee, which
            // drops it via its parameter scope.
            arg_values.push(
              self.lower_as_value(arg, env, mut_env, loops, "call argument"),
            )
          ResNever =>
            raise FrontendError(
              "internal lowering error: call argument never returns",
            )
          ResIter(_) =>
            raise FrontendError(
              "internal lowering error: Iter value reached lowering as a materialized value",
            )
        }
      }
      let call = self.builder.createCall(func, arg_values)
      // A `raise`-declared callee may have raised: check the global
      // raise flag. If set, load the payload and route it to the
      // innermost open `try` handler (a local `try` catch block, or
      // this function's own `raise_exit` when nested inside another
      // raising function); the dummy return value is discarded on
      // that path. Typecheck guarantees an enclosing `try` or a
      // raising function, so `try_handlers` is non-empty here.
      if self.raising_funcs.contains(name) {
        let func_ = self.builder.getInsertFunction()
        let ok_bb = self.add_block(func_, "call_ok")
        let raise_bb = self.add_block(func_, "call_raise")
        let flag = self.builder.createLoad(
          self.i32_ty,
          (self.raise_flag_var() : &@IR.Value),
        )
        let raised = self.builder.createICmpNE(
          flag,
          (self.ctx.getConstInt32(0) : &@IR.Value),
        )
        if !self.block_terminated() {
          let _ = self.builder.createCondBr(raised, raise_bb, ok_bb)
        }
        self.builder.setInsertPoint(raise_bb)
        let msg = self.builder.createLoad(
          self.ptr_ty,
          (self.raise_msg_var() : &@IR.Value),
        )
        let handler = match self.try_handlers {
          [] =>
            raise FrontendError(
              "internal lowering error: raising call '\{name}' with no enclosing try handler",
            )
          _ => self.try_handlers[self.try_handlers.length() - 1]
        }
        let _ = self.builder.createBr(self.store_raise_channel(msg, handler))
        self.builder.setInsertPoint(ok_bb)
      }
      match expr.ty {
        ResUnit => None
        ResInt
        | ResInt64
        | ResUInt
        | ResUInt64
        | ResInt16
        | ResUInt16
        | ResByte
        | ResChar
        | ResFloat
        | ResDouble
        | ResBool
        | ResArray(_)
        | ResFixedArray(_)
        | ResUninitializedArray(_)
        | ResArrayView(_)
        | ResMutArrayView(_)
        | ResMap(_, _)
        | ResSet(_)
        | ResString
        | ResBytes
        | ResBytesView
        | ResStringView
        | ResV128
        | ResReadOnlyArray(_)
        | ResFn(_, _)
        | ResStruct(_)
        | ResEnum(_)
        | ResTuple(_)
        | ResError
        | ResSourceLoc
        | ResAny
        | ResObject(_) => Some((call : &@IR.Value))
        ResNever =>
          raise FrontendError("internal lowering error: call has type Never")
        ResIter(_) =>
          raise FrontendError(
            "internal lowering error: Iter value reached lowering as a materialized value",
          )
      }
    }
    TEBin(op, lhs, rhs) =>
      if op == "&&" || op == "||" {
        // Short-circuit: evaluate the RHS only when the LHS does not
        // decide the result. `&&` needs RHS only when LHS is true;
        // `||` needs RHS only when LHS is false.
        let lhs_value = self.lower_as_value(
          lhs,
          env,
          mut_env,
          loops,
          "left operand of '\{op}'",
        )
        let func = self.builder.getInsertFunction()
        let rhs_bb = self.add_block(func, "rhs")
        let merge_bb = self.add_block(func, "merge")
        let lhs_end = self.builder.getInsertBlock()
        if op == "&&" {
          // LHS false => result false; skip RHS.
          let _ = self.builder.createCondBr(lhs_value, rhs_bb, merge_bb)
        } else {
          // LHS true => result true; skip RHS.
          let _ = self.builder.createCondBr(lhs_value, merge_bb, rhs_bb)
        }
        self.builder.setInsertPoint(rhs_bb)
        let rhs_value = self.lower_as_value(
          rhs,
          env,
          mut_env,
          loops,
          "right operand of '\{op}'",
        )
        let rhs_end = self.builder.getInsertBlock()
        let rhs_reaches = rhs_end.getTerminator() is None
        if rhs_reaches {
          let _ = self.builder.createBr(merge_bb)
        }
        let ends : Array[@IR.BasicBlock] = [lhs_end, rhs_end]
        let vals : Array[&@IR.Value?] = [
          Some(
            if op == "&&" {
              (self.ctx.getConstFalse() : &@IR.Value)
            } else {
              (self.ctx.getConstTrue() : &@IR.Value)
            },
          ),
          Some(rhs_value),
        ]
        let reaches : Array[Bool] = [true, rhs_reaches]
        // When the RHS terminates (e.g. it contains a `return`), only the
        // short-circuit constant reaches the merge block; join_branches
        // handles that case (single incoming or all-terminated).
        match self.join_branches(merge_bb, ResBool, ends, vals, reaches) {
          Some(value) => Some(value)
          None =>
            raise FrontendError(
              "internal lowering error: short-circuit '\{op}' produced no value",
            )
        }
      } else if op == "+" && res_eq(lhs.ty, ResString) {
        // String concatenation: runtime allocates a new object and
        // copies both code-unit sequences. The operands are fresh
        // owned references, so they are released after the call; the
        // result transfers to the consumer.
        let lhs_value = self.lower_as_value(
          lhs, env, mut_env, loops, "left operand of '+'",
        )
        let rhs_value = self.lower_as_value(
          rhs, env, mut_env, loops, "right operand of '+'",
        )
        let result = self.call_runtime_ptr("moonbit_add_string", [
          lhs_value, rhs_value,
        ])
        self.drop_value(lhs.ty, lhs_value)
        self.drop_value(rhs.ty, rhs_value)
        Some(result)
      } else if res_eq(lhs.ty, ResString) {
        // `String` comparisons: `==`/`!=` are code-unit equality;
        // the ordered operators use core's shortlex order on UTF-16
        // code units (shorter string first, then first differing
        // code unit), computed by `mb_string_compare` and tested
        // with an `icmp` against 0. Operands are fresh owned
        // references, so they are released after the call.
        let lhs_value = self.lower_as_value(
          lhs,
          env,
          mut_env,
          loops,
          "left operand of '\{op}'",
        )
        let rhs_value = self.lower_as_value(
          rhs,
          env,
          mut_env,
          loops,
          "right operand of '\{op}'",
        )
        let cmp = self.call_runtime("mb_string_compare", [lhs_value, rhs_value])
        // `mb_string_compare` returns an i32 whose sign carries the
        // result; sign-extend it before the `icmp` so -1 is seen as
        // negative when comparing against the i64 zero.
        let cmp = self.builder.createSExt(cmp, (self.i64_ty : &@IR.IntegerType))
        let result = match op {
          "==" =>
            self.builder.createICmpEQ(
              cmp,
              (self.ctx.getConstInt64(0) : &@IR.Value),
            )
          "!=" =>
            self.builder.createICmpNE(
              cmp,
              (self.ctx.getConstInt64(0) : &@IR.Value),
            )
          "<" =>
            self.builder.createICmpSLT(
              cmp,
              (self.ctx.getConstInt64(0) : &@IR.Value),
            )
          "<=" =>
            self.builder.createICmpSLE(
              cmp,
              (self.ctx.getConstInt64(0) : &@IR.Value),
            )
          ">" =>
            self.builder.createICmpSGT(
              cmp,
              (self.ctx.getConstInt64(0) : &@IR.Value),
            )
          ">=" =>
            self.builder.createICmpSGE(
              cmp,
              (self.ctx.getConstInt64(0) : &@IR.Value),
            )
          _ =>
            raise FrontendError(
              "internal lowering error: unsupported String operator '\{op}'",
            )
        }
        self.drop_value(lhs.ty, lhs_value)
        self.drop_value(rhs.ty, rhs_value)
        Some(result)
      } else {
        let lhs_value = self.lower_as_value(
          lhs,
          env,
          mut_env,
          loops,
          "left operand of '\{op}'",
        )
        let rhs_value = self.lower_as_value(
          rhs,
          env,
          mut_env,
          loops,
          "right operand of '\{op}'",
        )
        let result = match op {
          "+" | "-" | "*" | "/" | "%" | "<<" | ">>" | "&" | "|" | "^" =>
            if is_float_ty(lhs.ty) {
              self.lower_float_binop(op, lhs_value, rhs_value, lhs.ty)
            } else {
              self.lower_integer_binop(op, lhs_value, rhs_value, lhs.ty)
            }
          "==" | "!=" | "<" | "<=" | ">" | ">=" =>
            if is_float_ty(lhs.ty) {
              self.lower_float_compare(op, lhs_value, rhs_value)
            } else {
              let cmp_lhs = lhs_value
              let cmp_rhs = rhs_value
              match (op, lhs.ty) {
                ("==", _) => self.builder.createICmpEQ(cmp_lhs, cmp_rhs)
                ("!=", _) => self.builder.createICmpNE(cmp_lhs, cmp_rhs)
                ("<", ResUInt | ResUInt64 | ResUInt16 | ResByte | ResChar) =>
                  self.builder.createICmpULT(cmp_lhs, cmp_rhs)
                ("<", _) => self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
                ("<=", ResUInt | ResUInt64 | ResUInt16 | ResByte | ResChar) =>
                  self.builder.createICmpULE(cmp_lhs, cmp_rhs)
                ("<=", _) => self.builder.createICmpSLE(cmp_lhs, cmp_rhs)
                (">", ResUInt | ResUInt64 | ResUInt16 | ResByte | ResChar) =>
                  self.builder.createICmpUGT(cmp_lhs, cmp_rhs)
                (">", _) => self.builder.createICmpSGT(cmp_lhs, cmp_rhs)
                (">=", ResUInt | ResUInt64 | ResUInt16 | ResByte | ResChar) =>
                  self.builder.createICmpUGE(cmp_lhs, cmp_rhs)
                (">=", _) => self.builder.createICmpSGE(cmp_lhs, cmp_rhs)
                _ =>
                  raise FrontendError(
                    "internal lowering error: unsupported comparison '\{op}'",
                  )
              }
            }
          "&&" | "||" =>
            raise FrontendError(
              "internal lowering error: '\{op}' handled above",
            )
          _ =>
            raise FrontendError(
              "internal lowering error: unsupported operator '\{op}'",
            )
        }
        // A counted operand of a non-concatenation operator is a fresh
        // owned reference that the operator consumed (e.g. the enum
        // returned by an index read used only as an arithmetic operand,
        // or a string passed to a comparison); release it after the
        // operation. Scalar operands are no-ops.
        if !self.block_terminated() {
          self.drop_value(lhs.ty, lhs_value)
        }
        if !self.block_terminated() {
          self.drop_value(rhs.ty, rhs_value)
        }
        Some(result)
      }
    TEUn(op, operand) => {
      let operand_value = self.lower_as_value(
        operand,
        env,
        mut_env,
        loops,
        "operand of '\{op}'",
      )
      match op {
        "!" => {
          let true_value = (self.ctx.getConstTrue() : &@IR.Value)
          let result = self.builder.createXor(operand_value, true_value)
          Some(result)
        }
        "-" =>
          match operand.ty {
            ResFloat | ResDouble => Some(self.builder.createFNeg(operand_value))
            _ => {
              let zero_value = match operand.ty {
                ResInt64 | ResUInt64 => (self.ctx.getConstInt64(0) : &@IR.Value)
                _ => (self.ctx.getConstInt32(0) : &@IR.Value)
              }
              let result = self.normalize_int16(
                self.builder.createSub(zero_value, operand_value),
                operand.ty,
              )
              Some(result)
            }
          }
        "+" =>
          match operand.ty {
            ResFloat | ResDouble => Some(operand_value)
            _ => Some(self.normalize_int16(operand_value, operand.ty))
          }
        _ =>
          raise FrontendError(
            "internal lowering error: unsupported unary operator '\{op}'",
          )
      }
    }
    TELet(name, rhs, body) =>
      match rhs.ty {
        ResIter(_) => self.lower_let_iter(name, rhs, body, env, mut_env, loops)
        _ => self.lower_let_value(name, rhs, body, env, mut_env, loops)
      }
    TELetPattern(pattern, rhs, body) => {
      // Lower the scrutinee, then bind the pattern's names from it
      // (the binding helper tests nothing: a `let` pattern always
      // matches, and nested literal patterns in a `let` are checked
      // against the value at typecheck time only when they can
      // always hold — see `check_pattern`). The scrutinee itself is
      // dropped after the body, after its owned bindings.
      let scrutinee_value = self.lower_as_value(
        rhs, env, mut_env, loops, "let pattern scrutinee",
      )
      let rhs_ty = match rhs.ty {
        ResTuple(elems) => ResTuple(elems)
        ResEnum(name) => ResEnum(name)
        ResArray(elem) => ResArray(elem)
        _ => rhs.ty
      }
      let body_env = env.copy()
      let scope : Array[OwnedBinding] = []
      let depth_before = self.drop_scopes.length()
      self.drop_scopes.push(scope)
      self.bind_pattern(
        pattern, rhs_ty, scrutinee_value, body_env, scope, loops,
      )
      let body_mut = mut_env.copy()
      let bound_names : Array[String] = []
      collect_pattern_bindings(pattern, bound_names)
      for bound_name in bound_names {
        body_mut.remove(bound_name)
      }
      let result = self.lower_expr(body, body_env, body_mut, loops)
      if !self.block_terminated() {
        if self.drop_scopes.length() > depth_before {
          let _ = self.pop_scope()
        }
        self.drop_value(rhs.ty, scrutinee_value)
        self.drop_scope(scope)
      }
      result
    }
    TELetDiscard(rhs, body) => {
      let discarded = self.lower_expr(rhs, env, mut_env, loops)
      if !self.block_terminated() {
        match discarded {
          Some(value) => {
            self.drop_value(rhs.ty, value)
            self.keep_phi_used(rhs.ty, value)
          }
          None => ()
        }
      }
      self.lower_expr(body, env, mut_env, loops)
    }
    TESeq(exprs, last_expr) => {
      for expr in exprs {
        let discarded = self.lower_expr(expr, env, mut_env, loops)
        if !self.block_terminated() {
          match discarded {
            Some(value) => {
              self.drop_value(expr.ty, value)
              self.keep_phi_used(expr.ty, value)
            }
            None => ()
          }
        }
      }
      self.lower_expr(last_expr, env, mut_env, loops)
    }
    TEIf(cond, then_expr, else_opt) => {
      let cond_value = self.lower_as_value(
        cond, env, mut_env, loops, "if condition",
      )
      let func = self.builder.getInsertFunction()
      match else_opt {
        None => {
          let then_bb = self.add_block(func, "then")
          let merge_bb = self.add_block(func, "merge")
          let _ = self.builder.createCondBr(cond_value, then_bb, merge_bb)
          self.builder.setInsertPoint(then_bb)
          let _ = self.lower_expr(then_expr, env, mut_env, loops)
          let then_end = self.builder.getInsertBlock()
          if then_end.getTerminator() is None {
            let _ = self.builder.createBr(merge_bb)
          }
          // The false branch of the condition branches directly to merge_bb,
          // so merge_bb stays reachable even if the then-branch terminates.
          self.builder.setInsertPoint(merge_bb)
          None
        }
        Some(else_expr) => {
          let then_bb = self.add_block(func, "then")
          let else_bb = self.add_block(func, "else")
          let merge_bb = self.add_block(func, "merge")
          let _ = self.builder.createCondBr(cond_value, then_bb, else_bb)
          self.builder.setInsertPoint(then_bb)
          let then_val = self.lower_expr(then_expr, env, mut_env, loops)
          let then_end = self.builder.getInsertBlock()
          let then_reaches = then_end.getTerminator() is None
          if then_reaches {
            let _ = self.builder.createBr(merge_bb)
          }
          self.builder.setInsertPoint(else_bb)
          let else_val = self.lower_expr(else_expr, env, mut_env, loops)
          let else_end = self.builder.getInsertBlock()
          let else_reaches = else_end.getTerminator() is None
          if else_reaches {
            let _ = self.builder.createBr(merge_bb)
          }
          let ends : Array[@IR.BasicBlock] = [then_end, else_end]
          let vals : Array[&@IR.Value?] = [then_val, else_val]
          let reaches : Array[Bool] = [then_reaches, else_reaches]
          self.join_branches(merge_bb, expr.ty, ends, vals, reaches)
        }
      }
    }
    TEMatch(scrutinee, cases) => {
      let scrutinee_value = self.lower_as_value(
        scrutinee, env, mut_env, loops, "match scrutinee",
      )
      let case_count = cases.length()
      if case_count == 0 {
        raise FrontendError("internal lowering error: match without cases")
      }
      // Sequential test chain: case 0 is tested first, then case 1,
      // and so on. A failed test (or a false guard) falls through to
      // the next case's test; a catch-all case (`_` / binding) needs
      // no test and always succeeds. Typecheck guarantees a
      // catch-all or exhaustive coverage, so the chain's end is
      // unreachable in practice; it still gets a trap so the IR is
      // well-formed. A single unguarded catch-all case skips the
      // chain entirely.
      let last_case = cases[case_count - 1]
      if case_count == 1 &&
        is_catch_all(last_case.pattern) &&
        last_case.guard_ is None {
        let body_env = env.copy()
        let scope : Array[OwnedBinding] = []
        let depth_before = self.drop_scopes.length()
        self.drop_scopes.push(scope)
        self.bind_pattern(
          last_case.pattern,
          scrutinee.ty,
          scrutinee_value,
          body_env,
          scope,
          loops,
        )
        let result = self.lower_expr(last_case.body, body_env, mut_env, loops)
        if !self.block_terminated() {
          if self.drop_scopes.length() > depth_before {
            let _ = self.pop_scope()
          }
          self.drop_value(scrutinee.ty, scrutinee_value)
          self.drop_scope(scope)
        }
        return result
      }
      let func = self.builder.getInsertFunction()
      let merge_bb = self.add_block(func, "match_merge")
      // Failure of the last test (no catch-all, or a catch-all whose
      // guard failed) lands here, never in `merge_bb`: the merge PHI
      // only lists the case body blocks as predecessors.
      let trap_bb = self.add_block(func, "match_trap")
      let test_blocks : Array[@IR.BasicBlock] = []
      let body_blocks : Array[@IR.BasicBlock] = []
      for _ in 0..<case_count {
        test_blocks.push(self.add_block(func, "match_test"))
        body_blocks.push(self.add_block(func, "match_case"))
      }
      let ends : Array[@IR.BasicBlock] = []
      let vals : Array[&@IR.Value?] = []
      let reaches : Array[Bool] = []
      let _ = self.builder.createBr(test_blocks[0])
      for i in 0..<case_count {
        let case_ = cases[i]
        let next_test = if i + 1 < case_count {
          test_blocks[i + 1]
        } else {
          trap_bb
        }
        self.builder.setInsertPoint(test_blocks[i])
        if !is_catch_all(case_.pattern) {
          self.test_pattern(
            case_.pattern,
            scrutinee.ty,
            scrutinee_value,
            next_test,
          )
        }
        // `test_pattern` falls through to a fresh ok block on
        // success; branch from it into the body block (the body
        // block is also the insertion point for a catch-all case,
        // which has no test).
        if self.builder.getInsertBlock() != body_blocks[i] {
          let _ = self.builder.createBr(body_blocks[i])
        }
        self.builder.setInsertPoint(body_blocks[i])
        // Bind the pattern's names, then evaluate the guard (if
        // any) in the body block: a false guard falls through to
        // the next case's test (dropping the bindings it made).
        let body_env = env.copy()
        let scope : Array[OwnedBinding] = []
        self.bind_pattern(
          case_.pattern,
          scrutinee.ty,
          scrutinee_value,
          body_env,
          scope,
          loops,
        )
        let depth_before = self.drop_scopes.length()
        self.drop_scopes.push(scope)
        match case_.guard_ {
          Some(guard_expr) => {
            let guard_value = self.lower_as_value(
              guard_expr, body_env, mut_env, loops, "match guard",
            )
            let body_after_guard = self.add_block(func, "match_guard_body")
            if !self.block_terminated() {
              let _ = self.builder.createCondBr(
                guard_value, body_after_guard, next_test,
              )
            }
            self.builder.setInsertPoint(body_after_guard)
          }
          None => ()
        }
        let body_value = self.lower_expr(case_.body, body_env, mut_env, loops)
        if !self.block_terminated() {
          if self.drop_scopes.length() > depth_before {
            let _ = self.pop_scope()
          }
          self.drop_value(scrutinee.ty, scrutinee_value)
          self.drop_scope(scope)
        }
        let end_block = self.builder.getInsertBlock()
        let branch_reaches = end_block.getTerminator() is None
        if branch_reaches {
          let _ = self.builder.createBr(merge_bb)
        }
        ends.push(end_block)
        vals.push(body_value)
        reaches.push(branch_reaches)
      }
      // The trap block is only reached when every test failed (no
      // catch-all, or a catch-all whose guard failed). Typecheck
      // rejects both, but trap defensively; the return is a zero of
      // the enclosing function's return type (the match itself may
      // have type `ResNever` when every case returns early).
      self.builder.setInsertPoint(trap_bb)
      let _ = self.builder.createCall(self.runtime_func("mb_abort"), [])
      match func.getReturnType().asTypeEnum() {
        VoidType(_) => {
          let _ = self.builder.createRetVoid()
        }
        Int1Type(_) => {
          let _ = self.builder.createRet(
            (self.ctx.getConstBool(false) : &@IR.Value),
          )
        }
        Int32Type(_) => {
          let _ = self.builder.createRet(
            (self.ctx.getConstInt32(0) : &@IR.Value),
          )
        }
        Int64Type(_) => {
          let _ = self.builder.createRet(
            (self.ctx.getConstInt64(0) : &@IR.Value),
          )
        }
        FloatType(_) => {
          let _ = self.builder.createRet(
            (self.ctx.getConstFloat(0.0) : &@IR.Value),
          )
        }
        DoubleType(_) => {
          let _ = self.builder.createRet(
            (self.ctx.getConstDouble(0.0) : &@IR.Value),
          )
        }
        PointerType(_) => {
          let _ = self.builder.createRet(
            (self.ctx.getConstPointerNull(self.ptr_ty) : &@IR.Value),
          )
        }
        _ => {
          let _ = self.builder.createRet(
            (self.ctx.getConstInt32(0) : &@IR.Value),
          )
        }
      }
      self.join_branches(merge_bb, expr.ty, ends, vals, reaches)
    }
    TEReturn(value_opt) =>
      match value_opt {
        None => {
          self.unwind_scopes(0)
          self.unwind_handles(0)
          if self.builder.getInsertBlock().getTerminator() is None {
            let _ = self.builder.createRetVoid()
          }
          None
        }
        Some(value_expr) => {
          let lowered = self.lower_expr(value_expr, env, mut_env, loops)
          self.unwind_scopes(0)
          self.unwind_handles(0)
          if self.builder.getInsertBlock().getTerminator() is None {
            match value_expr.ty {
              ResUnit => {
                let _ = self.builder.createRetVoid()
              }
              ResInt
              | ResInt64
              | ResUInt
              | ResUInt64
              | ResInt16
              | ResUInt16
              | ResByte
              | ResChar
              | ResFloat
              | ResDouble
              | ResBool
              | ResArray(_)
              | ResFixedArray(_)
              | ResUninitializedArray(_)
              | ResArrayView(_)
              | ResMutArrayView(_)
              | ResMap(_, _)
              | ResSet(_)
              | ResString
              | ResBytes
              | ResBytesView
              | ResStringView
              | ResV128
              | ResReadOnlyArray(_)
              | ResFn(_, _)
              | ResStruct(_)
              | ResEnum(_)
              | ResTuple(_)
              | ResError
              | ResSourceLoc
              | ResAny
              | ResObject(_) => {
                let value = match lowered {
                  Some(value) => value
                  None =>
                    raise FrontendError(
                      "internal lowering error: return value produced no value",
                    )
                }
                let _ = self.builder.createRet(
                  self.materialize_float_return(value),
                )
              }
              ResNever =>
                raise FrontendError(
                  "internal lowering error: never-returning return value left a live block",
                )
              ResIter(_) =>
                raise FrontendError(
                  "internal lowering error: Iter value reached lowering as a materialized value",
                )
            }
          }
          None
        }
      }
    TEWhile(cond, body, else_opt, label) => {
      let func = self.builder.getInsertFunction()
      let cond_bb = self.add_block(func, "while_cond")
      let body_bb = self.add_block(func, "while_body")
      let merge_bb = self.add_block(func, "while_merge")
      // A valued loop needs a dedicated `nobreak` block between the
      // condition's false edge and the merge: the merge PHI joins the
      // break values with the nobreak value, not with a bare
      // condition-false predecessor.
      let nobreak_bb = match else_opt {
        Some(_) => Some(self.add_block(func, "while_nobreak"))
        None => None
      }
      let break_vals : Array[(@IR.BasicBlock, &@IR.Value)] = []
      let _ = self.builder.createBr(cond_bb)
      self.builder.setInsertPoint(cond_bb)
      let cond_value = self.lower_as_value(
        cond, env, mut_env, loops, "while condition",
      )
      let cond_end = self.builder.getInsertBlock()
      if cond_end.getTerminator() is None {
        let _ = self.builder.createCondBr(
          cond_value,
          body_bb,
          match nobreak_bb {
            Some(bb) => bb
            None => merge_bb
          },
        )
      }
      self.builder.setInsertPoint(body_bb)
      let body_loops = loops.copy()
      body_loops.push({
        label,
        is_loop: true,
        merge_bb,
        continue_bb: cond_bb,
        scope_depth: self.drop_scopes.length(),
        handle_depth: self.handle_frames.length(),
        break_vals: match else_opt {
          Some(_) => Some(break_vals)
          None => None
        },
        binder_slots: [],
        valued_continue_bb: None,
      })
      let _ = self.lower_expr(body, env, mut_env, body_loops)
      let body_end = self.builder.getInsertBlock()
      if body_end.getTerminator() is None {
        let _ = self.builder.createBr(cond_bb)
      }
      match (else_opt, nobreak_bb) {
        (None, None) => {
          self.builder.setInsertPoint(merge_bb)
          None
        }
        (Some(else_expr), Some(nobreak_block)) => {
          self.builder.setInsertPoint(nobreak_block)
          let else_val = self.lower_expr(else_expr, env, mut_env, loops)
          let else_end = self.builder.getInsertBlock()
          let else_reaches = else_end.getTerminator() is None
          if else_reaches {
            let _ = self.builder.createBr(merge_bb)
          }
          self.join_break_merge(
            merge_bb,
            expr.ty,
            break_vals,
            else_end,
            else_val,
            else_reaches,
          )
        }
        _ =>
          raise FrontendError("internal lowering error: while nobreak mismatch")
      }
    }
    TEFor(binders, cond_opt, steps, body, else_opt, label, is_iterator) => {
      let func = self.builder.getInsertFunction()
      // One alloca per binder; init expressions are evaluated in
      // source order (each may use earlier binders), so the envs
      // grow as binders are stored. The alloca's IR type comes from
      // the init value; the body/condition/step reads it through
      // `mut_env` (a load + incref, like `TEVar`).
      let loop_env = env.copy()
      let loop_mut = mut_env.copy()
      let binder_slots : Array[&@IR.Value] = []
      let binder_tys : Array[ResTy] = []
      for (name, init) in binders {
        let init_value = self.lower_as_value(
          init, loop_env, loop_mut, loops, "for loop init",
        )
        let ptr = self.builder.createAlloca(
          self.alloca_type(init.ty),
          name=self.fresh_name("for_\{name}"),
        )
        let _ = self.builder.createStore(init_value, ptr)
        loop_mut.set(name, ptr)
        binder_slots.push(ptr)
        binder_tys.push(init.ty)
      }
      let merge_bb = self.add_block(func, "for_merge")
      // The iterator form has no condition, so a `nobreak` block
      // would be unreachable (the loop exits only via `break`);
      // allocate one only for the C-style form.
      let nobreak_bb = match (else_opt, is_iterator) {
        (Some(_), false) => Some(self.add_block(func, "for_nobreak"))
        _ => None
      }
      let break_vals : Array[(@IR.BasicBlock, &@IR.Value)] = []
      let body_bb = self.add_block(func, "for_body")
      // A plain `continue` goes to `plain_bb` (the re-evaluation
      // head for the iterator form, the step block for C-style);
      // a valued `continue` stores its values into the binder slots
      // and goes to `valued_continue_bb` (the body, iterator form
      // only). The target record is pushed once, before any body
      // lowering, so both destinations must be known up front.
      let (plain_bb, valued_bb) = match is_iterator {
        true => (self.add_block(func, "for_head"), Some(body_bb))
        false => (self.add_block(func, "for_step"), None)
      }
      let body_loops = loops.copy()
      body_loops.push({
        label,
        is_loop: true,
        merge_bb,
        continue_bb: plain_bb,
        scope_depth: self.drop_scopes.length(),
        handle_depth: self.handle_frames.length(),
        break_vals: match else_opt {
          Some(_) => Some(break_vals)
          None => None
        },
        binder_slots,
        valued_continue_bb: valued_bb,
      })
      if is_iterator {
        // Iterator form `for x = expr { ... }`: a plain `continue`
        // and body fall-through branch to `head_bb`, which
        // re-evaluates every init expression and stores the fresh
        // values (dropping the previous ones); a valued `continue`
        // stores its own values and branches to `body_bb` instead.
        // The entry block already evaluated and stored the initial
        // values, so the first iteration goes straight to the body;
        // the head is only a re-evaluation target.
        let head_bb = plain_bb
        let _ = self.builder.createBr(body_bb)
        self.builder.setInsertPoint(head_bb)
        for i in 0..<binders.length() {
          let (_, init) = binders[i]
          let init_value = self.lower_as_value(
            init, loop_env, loop_mut, loops, "for loop init",
          )
          if is_counted_ty(binder_tys[i]) {
            let old_value = self.builder.createLoad(
              self.alloca_type(init.ty),
              binder_slots[i],
            )
            let _ = self.builder.createStore(init_value, binder_slots[i])
            self.drop_value(binder_tys[i], old_value)
          } else {
            let _ = self.builder.createStore(init_value, binder_slots[i])
          }
        }
        let _ = self.builder.createBr(body_bb)
        self.builder.setInsertPoint(body_bb)
        let _ = self.lower_expr(body, loop_env, loop_mut, body_loops)
        let body_end = self.builder.getInsertBlock()
        if body_end.getTerminator() is None {
          let _ = self.builder.createBr(head_bb)
        }
      } else {
        // C-style `for binders; cond?; steps { body }`: the
        // condition tests the binders, `continue` runs the steps.
        let cond_bb = self.add_block(func, "for_cond")
        let step_bb = plain_bb
        let _ = self.builder.createBr(cond_bb)
        self.builder.setInsertPoint(cond_bb)
        match cond_opt {
          Some(cond) => {
            let cond_value = self.lower_as_value(
              cond, loop_env, loop_mut, loops, "for condition",
            )
            let cond_end = self.builder.getInsertBlock()
            if cond_end.getTerminator() is None {
              let _ = self.builder.createCondBr(
                cond_value,
                body_bb,
                match nobreak_bb {
                  Some(bb) => bb
                  None => merge_bb
                },
              )
            }
          }
          None => {
            let _ = self.builder.createBr(body_bb)
          }
        }
        self.builder.setInsertPoint(body_bb)
        let _ = self.lower_expr(body, loop_env, loop_mut, body_loops)
        let body_end = self.builder.getInsertBlock()
        if body_end.getTerminator() is None {
          let _ = self.builder.createBr(step_bb)
        }
        self.builder.setInsertPoint(step_bb)
        // Steps are assignments in source order; a step whose value
        // is counted drops the previous slot value (like TEAssign).
        for (name, step) in steps {
          let step_value = self.lower_as_value(
            step, loop_env, loop_mut, body_loops, "for loop step",
          )
          let slot = match loop_mut.get(name) {
            Some(slot) => slot
            None =>
              raise FrontendError(
                "internal lowering error: for step '\{name}' has no binder slot",
              )
          }
          if is_counted_ty(step.ty) {
            let old_value = self.builder.createLoad(
              self.alloca_type(step.ty),
              slot,
            )
            let _ = self.builder.createStore(step_value, slot)
            self.drop_value(step.ty, old_value)
          } else {
            let _ = self.builder.createStore(step_value, slot)
          }
        }
        let step_end = self.builder.getInsertBlock()
        if step_end.getTerminator() is None {
          let _ = self.builder.createBr(cond_bb)
        }
      }
      match (else_opt, nobreak_bb) {
        (None, None) => {
          self.builder.setInsertPoint(merge_bb)
          None
        }
        (Some(else_expr), Some(nobreak_block)) => {
          // The `nobreak` block is the normal-exit predecessor:
          // its value joins the break values through a PHI. The
          // loop variables are still bound here (the nobreak block
          // may reference them), but breaks in it were already
          // collected from body/steps only.
          self.builder.setInsertPoint(nobreak_block)
          let else_val = self.lower_expr(else_expr, loop_env, loop_mut, loops)
          let else_end = self.builder.getInsertBlock()
          let else_reaches = else_end.getTerminator() is None
          if else_reaches {
            let _ = self.builder.createBr(merge_bb)
          }
          self.join_break_merge(
            merge_bb,
            expr.ty,
            break_vals,
            else_end,
            else_val,
            else_reaches,
          )
        }
        (Some(_), None) =>
          // Iterator form with a `nobreak` block: the block is
          // unreachable, so the merge joins only the break values.
          self.join_break_merge(
            merge_bb,
            expr.ty,
            break_vals,
            self.builder.getInsertBlock(),
            None,
            false,
          )
        _ =>
          raise FrontendError("internal lowering error: for nobreak mismatch")
      }
    }
    TEForEach(name, lo, hi, body, else_opt, label, inclusive, reverse) => {
      // Integer range `lo op hi`: bounds are evaluated once, the loop
      // variable is an i32 alloca advanced by 1 (or -1 for reverse
      // ranges) each iteration and the condition re-loads the current
      // value against the cached hi. Forward ranges test `current < hi`
      // (or `<=` when inclusive); reverse ranges test `current > hi`
      // (or `>=` when inclusive).
      let lo_value = self.lower_as_value(
        lo, env, mut_env, loops, "for x in ... range start",
      )
      let hi_value = self.lower_as_value(
        hi, env, mut_env, loops, "for x in ... range end",
      )
      let func = self.builder.getInsertFunction()
      let ptr = self.builder.createAlloca(
        self.alloca_type(lo.ty),
        name=self.fresh_name("for_\{name}"),
      )
      let _ = self.builder.createStore(lo_value, ptr)
      let loop_mut = mut_env.copy()
      loop_mut.set(name, ptr)
      let cond_bb = self.add_block(func, "for_each_cond")
      let body_bb = self.add_block(func, "for_each_body")
      let step_bb = self.add_block(func, "for_each_step")
      let merge_bb = self.add_block(func, "for_each_merge")
      let nobreak_bb = match else_opt {
        Some(_) => Some(self.add_block(func, "for_each_nobreak"))
        None => None
      }
      let break_vals : Array[(@IR.BasicBlock, &@IR.Value)] = []
      let _ = self.builder.createBr(cond_bb)
      self.builder.setInsertPoint(cond_bb)
      let current = self.builder.createLoad(self.alloca_type(lo.ty), ptr)
      let cmp_lhs = current
      let cmp_rhs = hi_value
      let in_range = match (reverse, inclusive) {
        (false, false) => self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
        (false, true) => self.builder.createICmpSLE(cmp_lhs, cmp_rhs)
        (true, false) => self.builder.createICmpSGT(cmp_lhs, cmp_rhs)
        (true, true) => self.builder.createICmpSGE(cmp_lhs, cmp_rhs)
      }
      let cond_end = self.builder.getInsertBlock()
      if cond_end.getTerminator() is None {
        let _ = self.builder.createCondBr(
          in_range,
          body_bb,
          match nobreak_bb {
            Some(bb) => bb
            None => merge_bb
          },
        )
      }
      self.builder.setInsertPoint(body_bb)
      let body_loops = loops.copy()
      body_loops.push({
        label,
        is_loop: true,
        merge_bb,
        continue_bb: step_bb,
        scope_depth: self.drop_scopes.length(),
        handle_depth: self.handle_frames.length(),
        break_vals: match else_opt {
          Some(_) => Some(break_vals)
          None => None
        },
        binder_slots: [],
        valued_continue_bb: None,
      })
      let _ = self.lower_expr(body, env, loop_mut, body_loops)
      let body_end = self.builder.getInsertBlock()
      if body_end.getTerminator() is None {
        let _ = self.builder.createBr(step_bb)
      }
      self.builder.setInsertPoint(step_bb)
      let next_value = self.builder.createLoad(self.alloca_type(lo.ty), ptr)
      let delta_value = (
        self.ctx.getConstInt32(if reverse { -1 } else { 1 }) : &@IR.Value)
      let incremented = self.builder.createAdd(next_value, delta_value)
      let _ = self.builder.createStore(incremented, ptr)
      let step_end = self.builder.getInsertBlock()
      if step_end.getTerminator() is None {
        let _ = self.builder.createBr(cond_bb)
      }
      match (else_opt, nobreak_bb) {
        (None, None) => {
          self.builder.setInsertPoint(merge_bb)
          None
        }
        (Some(else_expr), Some(nobreak_block)) => {
          // The `nobreak` block is the normal-exit predecessor:
          // its value joins the break values through a PHI.
          self.builder.setInsertPoint(nobreak_block)
          let else_val = self.lower_expr(else_expr, env, loop_mut, loops)
          let else_end = self.builder.getInsertBlock()
          let else_reaches = else_end.getTerminator() is None
          if else_reaches {
            let _ = self.builder.createBr(merge_bb)
          }
          self.join_break_merge(
            merge_bb,
            expr.ty,
            break_vals,
            else_end,
            else_val,
            else_reaches,
          )
        }
        _ =>
          raise FrontendError(
            "internal lowering error: for x in nobreak mismatch",
          )
      }
    }
    TEBreak(value_opt, label) => {
      match find_loop_target(label, loops) {
        Some(target) =>
          if !self.block_terminated() {
            // A valued break evaluates its value *before* unwinding
            // scopes/handles, so the value's own bindings and handler
            // frames are still live. The value then joins the
            // target's PHI (recorded in `break_vals`); a valueless
            // break is the Unit value, only recorded when the target
            // is Unit-typed — typecheck has already enforced that
            // valueless breaks only reach Unit targets.
            match target.break_vals {
              Some(break_vals) => {
                // `lower_as_value` rejects `ResUnit` results, so a
                // Unit break value (including an explicit `break ()`)
                // is represented by the null unit value directly.
                let value = match value_opt {
                  Some(value_expr) =>
                    if res_eq(value_expr.ty, ResUnit) {
                      let _ = self.lower_expr(value_expr, env, mut_env, loops)
                      self.unit_value()
                    } else {
                      self.lower_as_value(
                        value_expr, env, mut_env, loops, "break value",
                      )
                    }
                  None => self.unit_value()
                }
                let pred = self.builder.getInsertBlock()
                break_vals.push((pred, value))
                self.unwind_scopes(target.scope_depth)
                self.unwind_handles(target.handle_depth)
                let _ = self.builder.createBr(target.merge_bb)
              }
              None => {
                self.unwind_scopes(target.scope_depth)
                self.unwind_handles(target.handle_depth)
                let _ = self.builder.createBr(target.merge_bb)
              }
            }
          }
        None =>
          raise FrontendError(
            "internal lowering error: 'break' without an enclosing loop",
          )
      }
      None
    }
    TEContinue(values, label) => {
      match find_continue_target(label, loops) {
        Some(target) =>
          if !self.block_terminated() {
            match values {
              [] => {
                // Plain `continue`: re-evaluate / step / next
                // element, via `continue_bb`.
                self.unwind_scopes(target.scope_depth)
                self.unwind_handles(target.handle_depth)
                let _ = self.builder.createBr(target.continue_bb)
              }
              _ => {
                // Valued `continue`: evaluate the values, store
                // them into the binder slots — dropping the
                // previous counted values — then branch. The
                // iterator form skips init re-evaluation
                // (`valued_continue_bb` = body); `for x in ...; init`
                // continues at the step block (`continue_bb`), which
                // advances the index and re-tests the bound.
                let new_values : Array[&@IR.Value] = []
                for value in values {
                  new_values.push(
                    self.lower_as_value(
                      value, env, mut_env, loops, "continue value",
                    ),
                  )
                }
                self.unwind_scopes(target.scope_depth)
                self.unwind_handles(target.handle_depth)
                for i in 0..<new_values.length() {
                  let value = new_values[i]
                  let slot = target.binder_slots[i]
                  let value_ty = values[i].ty
                  if is_counted_ty(value_ty) {
                    let old_value = self.builder.createLoad(
                      self.alloca_type(value_ty),
                      slot,
                    )
                    let _ = self.builder.createStore(value, slot)
                    self.drop_value(value_ty, old_value)
                  } else {
                    let _ = self.builder.createStore(value, slot)
                  }
                }
                match target.valued_continue_bb {
                  Some(body_bb) => {
                    let _ = self.builder.createBr(body_bb)
                  }
                  None => {
                    let _ = self.builder.createBr(target.continue_bb)
                  }
                }
              }
            }
          }
        None =>
          raise FrontendError(
            "internal lowering error: 'continue' without an enclosing loop",
          )
      }
      None
    }
    TELabelledBlock(label, body) => {
      // A plain labelled block is a `break` target: `break label~`
      // branches to a fresh merge block, exactly like a loop's merge
      // (unwinding scopes/handles above the block entry, same as loop
      // breaks). The body is lowered in a dedicated block so a
      // fall-through body can branch to the merge; `break` targets
      // the merge directly. The block's value joins the fall-through
      // value with every `break label~` value through a PHI in the
      // merge (all paths carry the unified type enforced by
      // typecheck; a Unit block needs no PHI).
      let func = self.builder.getInsertFunction()
      let body_bb = self.add_block(func, "labelled_block_body")
      let merge_bb = self.add_block(func, "labelled_block_merge")
      let break_vals : Array[(@IR.BasicBlock, &@IR.Value)] = []
      let _ = self.builder.createBr(body_bb)
      self.builder.setInsertPoint(body_bb)
      let block_loops = loops.copy()
      block_loops.push({
        label: Some(label),
        is_loop: false,
        merge_bb,
        continue_bb: merge_bb,
        scope_depth: self.drop_scopes.length(),
        handle_depth: self.handle_frames.length(),
        break_vals: if res_eq(expr.ty, ResUnit) {
          None
        } else {
          Some(break_vals)
        },
        binder_slots: [],
        valued_continue_bb: None,
      })
      let result = self.lower_expr(body, env, mut_env, block_loops)
      let body_end = self.builder.getInsertBlock()
      let body_reaches = body_end.getTerminator() is None
      if body_reaches {
        let _ = self.builder.createBr(merge_bb)
      }
      if res_eq(expr.ty, ResUnit) {
        self.builder.setInsertPoint(merge_bb)
        None
      } else {
        self.join_break_merge(
          merge_bb,
          expr.ty,
          break_vals,
          body_end,
          result,
          body_reaches,
        )
      }
    }
    TEStringLit(units) => {
      // Allocate a fresh String object, then store each UTF-16 code
      // unit. The runtime zeroes the terminating unit at index `len`.
      let len_value = (self.ctx.getConstInt32(units.length()) : &@IR.Value)
      let ptr = self.call_runtime_ptr("moonbit_make_string_raw", [len_value])
      let i16_as_type = (self.i16_ty : &@IR.Type)
      for i, unit in units {
        let index_value = (self.ctx.getConstInt32(i) : &@IR.Value)
        let elem_ptr = self.element_ptr(ptr, i16_as_type, index_value)
        let _ = self.builder.createStore(
          (self.ctx.getConstInt16(Int16::from_int(unit)) : &@IR.Value),
          elem_ptr,
        )
      }
      Some(ptr)
    }
    TEArrayLit(elements) => {
      // Evaluate elements first (left to right), then allocate and
      // store. Reference elements are owned by the new array: their
      // references are transferred, not duplicated, so no incref.
      let values : Array[&@IR.Value] = []
      for element in elements {
        values.push(
          self.lower_as_value(
            element, env, mut_env, loops, "array literal element",
          ),
        )
      }
      let elem_res = match expr.ty {
        ResArray(elem)
        | ResFixedArray(elem)
        | ResReadOnlyArray(elem)
        | ResUninitializedArray(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: array literal has non-array/FixedArray/ReadOnlyArray type",
          )
      }
      let len_value = (self.ctx.getConstInt32(values.length()) : &@IR.Value)
      match elem_res {
        // Struct elements are value types with reference fields:
        // store them inline in a kind-3 REF_VALTYPE_ARRAY whose
        // extended header carries the element layout meta
        // (`(INDEXED << 30) | (layout_offset << 8)`, tag 0 — the
        // same stamp `mb_regular_make_raw` writes). The runtime's
        // `visit_children` scans each inline element through that
        // layout, so dropping the array releases every element's
        // reference fields exactly once.
        ResStruct(name) => {
          let payload_ty = self.struct_payload_type(name)
          let data_layout = self.builder
            .getInsertFunction()
            .getModule()
            .getDataLayout()
          let elem_size = data_layout.getTypeAllocSize((payload_ty : &@IR.Type))
          let elem_header = (1 << 30) | (self.layout_id_of(name) << 8)
          let ptr = self.call_runtime_ptr("mb_ref_valtype_array_make_raw", [
            len_value,
            (self.ctx.getConstInt32(elem_size) : &@IR.Value),
            (self.ctx.getConstInt32(elem_header) : &@IR.Value),
          ])
          let fields = match self.struct_fields.get(name) {
            Some(fields) => fields
            None =>
              raise FrontendError(
                "internal lowering error: unknown struct '\{name}'",
              )
          }
          for i, value in values {
            // Copy the struct payload inline field by field: the
            // element value is a fresh owned struct object whose
            // fields move into the array slot. Reference fields
            // are incref'd for the slot (the source shell is
            // dropped below, releasing its own reference), so the
            // array's drop through the element layout releases
            // each reference exactly once.
            let index_value = (self.ctx.getConstInt32(i) : &@IR.Value)
            let dst_base = self.element_ptr(
              ptr,
              (payload_ty : &@IR.Type),
              index_value,
            )
            let mut field_index = 0
            for field in fields {
              let field_res = self.res_of_decl_ty(field.ty)
              let loaded = self.builder.createLoad(
                self.value_type(field_res),
                self.struct_field_ptr(value, payload_ty, field_index),
              )
              self.incref(field_res, loaded)
              let _ = self.builder.createStore(
                loaded,
                self.struct_field_ptr(dst_base, payload_ty, field_index),
              )
              field_index = field_index + 1
            }
            self.drop_value(ResStruct(name), value)
          }
          // `Array[T]` gets the `{ buf, len }` shell around the
          // kind-3 payload; `FixedArray`/`ReadOnlyArray` keep the
          // raw payload pointer (their header meta carries the
          // length, as before).
          match expr.ty {
            ResArray(_) => Some(self.make_array_shell(ptr, len_value))
            _ => Some(ptr)
          }
        }
        _ => {
          // `Array[T]` literal: allocate the backing raw payload,
          // fill it, then wrap it in the `{ buf, len }` shell.
          // The shell takes ownership of the payload reference.
          let buf = match elem_res {
            ResInt64 | ResUInt64 =>
              self.call_runtime_ptr("moonbit_make_int64_array_raw", [len_value])
            ResFloat =>
              self.call_runtime_ptr("moonbit_make_float_array_raw", [len_value])
            ResDouble =>
              self.call_runtime_ptr("moonbit_make_double_array_raw", [len_value])
            _ =>
              if is_ref_elem(elem_res) {
                self.call_runtime_ptr("moonbit_make_ref_array_raw", [len_value])
              } else {
                self.call_runtime_ptr("moonbit_make_int32_array_raw", [
                  len_value,
                ])
              }
          }
          let elem_ty = self.elem_type(elem_res)
          for i, value in values {
            let index_value = (self.ctx.getConstInt32(i) : &@IR.Value)
            let elem_ptr = self.element_ptr(buf, elem_ty, index_value)
            let _ = self.builder.createStore(
              self.normalize_int16(value, elem_res),
              elem_ptr,
            )
          }
          // Only `Array[T]` gets the `{ buf, len }` shell;
          // `FixedArray`/`ReadOnlyArray`/`UninitializedArray`
          // keep the raw payload pointer (header meta = length).
          match expr.ty {
            ResArray(_) => Some(self.make_array_shell(buf, len_value))
            _ => Some(buf)
          }
        }
      }
    }
    TEStructLit(type_name, fields) => {
      let payload_ty = self.struct_payload_type(type_name)
      let size = self.ctx.getConstInt32(
        self.builder
        .getInsertFunction()
        .getModule()
        .getDataLayout()
        .getTypeAllocSize((payload_ty : &@IR.Type)),
      )
      let ptr = self.call_runtime_ptr("mb_regular_make_raw", [
        (self.ctx.getConstInt32(self.layout_id_of(type_name)) : &@IR.Value),
        size,
      ])
      for (field_name, field_expr) in fields {
        let index = self.struct_field_index(type_name, field_name)
        let field_value = self.lower_as_value(
          field_expr,
          env,
          mut_env,
          loops,
          "struct field '\{field_name}'",
        )
        let field_ptr = self.struct_field_ptr(ptr, payload_ty, index)
        let _ = self.builder.createStore(field_value, field_ptr)
      }
      Some(ptr)
    }
    TETupleLit(elements) => {
      let elem_res = match expr.ty {
        ResTuple(elems) => elems
        _ =>
          raise FrontendError(
            "internal lowering error: tuple literal has non-tuple type",
          )
      }
      let payload_ty = self.tuple_payload_type(elem_res)
      let size = self.ctx.getConstInt32(
        self.builder
        .getInsertFunction()
        .getModule()
        .getDataLayout()
        .getTypeAllocSize((payload_ty : &@IR.Type)),
      )
      let ptr = self.call_runtime_ptr("mb_regular_make_raw", [
        (self.ctx.getConstInt32(self.tuple_layout_id_of(elem_res)) : &@IR.Value),
        size,
      ])
      let mut index = 0
      for element in elements {
        let value = self.lower_as_value(
          element, env, mut_env, loops, "tuple element",
        )
        let _ = self.builder.createStore(
          value,
          self.struct_field_ptr(ptr, payload_ty, index),
        )
        index = index + 1
      }
      Some(ptr)
    }
    TETupleField(receiver, index) => {
      let receiver_ptr = self.lower_as_value(
        receiver, env, mut_env, loops, "tuple field access target",
      )
      let elem_res = match receiver.ty {
        ResTuple(elems) => elems
        _ =>
          raise FrontendError(
            "internal lowering error: tuple field access on non-tuple",
          )
      }
      if index < 0 || index >= elem_res.length() {
        raise FrontendError(
          "internal lowering error: tuple field index \{index} out of bounds",
        )
      }
      let payload_ty = self.tuple_payload_type(elem_res)
      let loaded = self.builder.createLoad(
        self.value_type(elem_res[index]),
        self.struct_field_ptr(receiver_ptr, payload_ty, index),
      )
      // A counted element read yields a fresh owned reference; the
      // receiver's fresh owned reference is released.
      self.incref(elem_res[index], loaded)
      if !self.block_terminated() {
        self.drop_value(receiver.ty, receiver_ptr)
      }
      Some(loaded)
    }
    TEField(receiver, field_name, type_name) => {
      let receiver_ptr = self.lower_as_value(
        receiver, env, mut_env, loops, "field access target",
      )
      let payload_ty = self.struct_payload_type(type_name)
      let index = self.struct_field_index(type_name, field_name)
      // The typed expression's own `ty` is ResUnit for a field read
      // in this subset; derive the field type from the declaration.
      let field_decl = match self.struct_fields.get(type_name) {
        Some(fields) => {
          let mut found : SubStructField? = None
          for field in fields {
            if field.name == field_name {
              found = Some(field)
            }
          }
          match found {
            Some(field) => field
            None =>
              raise FrontendError(
                "internal lowering error: unknown field '\{field_name}' of struct '\{type_name}'",
              )
          }
        }
        None =>
          raise FrontendError(
            "internal lowering error: unknown struct '\{type_name}'",
          )
      }
      let field_res = self.res_of_decl_ty(field_decl.ty)
      let loaded = self.builder.createLoad(
        self.value_type(field_res),
        self.struct_field_ptr(receiver_ptr, payload_ty, index),
      )
      // A counted field read yields a fresh owned reference; the
      // receiver's fresh owned reference is released.
      self.incref(field_res, loaded)
      if !self.block_terminated() {
        self.drop_value(receiver.ty, receiver_ptr)
      }
      Some(loaded)
    }
    TEArrayBuf(receiver) => {
      // `xs.buf` reads the backing `UninitializedArray[T]` payload
      // out of the shell. The read transfers ownership of the
      // payload reference to the result, so the shell's own `buf`
      // field is cleared after the read to keep the shell's
      // refcount consistent; the shell object itself is then
      // released.
      let shell = self.lower_as_value(
        receiver, env, mut_env, loops, "Array buf access target",
      )
      let buf = self.array_buf_ptr(shell)
      let _ = self.builder.createStore(
        (self.ctx.getConstPointerNull(self.ptr_ty) : &@IR.Value),
        self.array_shell_field_ptr(shell, 0),
      )
      if !self.block_terminated() {
        self.drop_value(receiver.ty, shell)
      }
      Some(buf)
    }
    TEArrayLen(receiver) => {
      let shell = self.lower_as_value(
        receiver, env, mut_env, loops, "Array len access target",
      )
      let len = self.array_len_value(shell)
      if !self.block_terminated() {
        self.drop_value(receiver.ty, shell)
      }
      Some(len)
    }
    TEFieldSet(receiver, field_name, value, aug_op) => {
      // Typecheck guarantees the receiver is a `let mut` variable.
      let variable = match receiver.kind {
        TEVar(name) => name
        _ =>
          raise FrontendError(
            "internal lowering error: field assignment receiver is not a variable",
          )
      }
      let slot = match mut_env.get(variable) {
        Some(slot) => slot
        None =>
          raise FrontendError(
            "internal lowering error: field assignment on unbound mutable '\{variable}'",
          )
      }
      // `Array[T]` field assignment writes into the `{ buf, len }`
      // shell payload directly (typecheck rejects augmented ops and
      // unknown fields). `buf` replaces the backing payload: the new
      // value transfers ownership into the shell and the old payload
      // is released. `len` is a plain `i32` store.
      match receiver.ty {
        ResArray(elem) if field_name == "buf" || field_name == "len" => {
          let shell = self.builder.createLoad(self.ptr_ty, slot)
          let value_value = self.lower_as_value(
            value, env, mut_env, loops, "assigned Array field value",
          )
          if field_name == "buf" {
            let old_buf = self.builder.createLoad(
              self.ptr_ty,
              self.array_shell_field_ptr(shell, 0),
            )
            let _ = self.builder.createStore(
              value_value,
              self.array_shell_field_ptr(shell, 0),
            )
            self.drop_value(ResUninitializedArray(elem), old_buf)
          } else {
            let _ = self.builder.createStore(
              value_value,
              self.array_shell_field_ptr(shell, 1),
            )
          }
          return None
        }
        _ => ()
      }
      let type_name = match receiver.ty {
        ResStruct(name) => name
        _ =>
          raise FrontendError(
            "internal lowering error: field assignment receiver is not a struct",
          )
      }
      let payload_ty = self.struct_payload_type(type_name)
      let index = self.struct_field_index(type_name, field_name)
      let field_ptr = self.struct_field_ptr(
        self.builder.createLoad(self.ptr_ty, slot),
        payload_ty,
        index,
      )
      match aug_op {
        None => {
          let value_value = self.lower_as_value(
            value, env, mut_env, loops, "assigned field value",
          )
          // The struct takes ownership of the new field value; the
          // old counted field value is released after the store.
          // The typed expression's own `ty` is ResUnit for a field
          // assignment; derive the field type from the declaration.
          let field_decl = match self.struct_fields.get(type_name) {
            Some(fields) => {
              let mut found : SubStructField? = None
              for field in fields {
                if field.name == field_name {
                  found = Some(field)
                }
              }
              match found {
                Some(field) => field
                None =>
                  raise FrontendError(
                    "internal lowering error: unknown field '\{field_name}' of struct '\{type_name}'",
                  )
              }
            }
            None =>
              raise FrontendError(
                "internal lowering error: unknown struct '\{type_name}'",
              )
          }
          let field_res = self.res_of_decl_ty(field_decl.ty)
          let old_value : &@IR.Value? = if is_counted_ty(field_res) {
            Some(
              self.builder.createLoad(self.alloca_type(field_res), field_ptr),
            )
          } else {
            None
          }
          let _ = self.builder.createStore(value_value, field_ptr)
          match old_value {
            Some(old) => self.drop_value(field_res, old)
            None => ()
          }
        }
        Some(op) => {
          let field_res = match self.struct_fields.get(type_name) {
            Some(fields) => {
              let mut found : SubStructField? = None
              for field in fields {
                if field.name == field_name {
                  found = Some(field)
                }
              }
              match found {
                Some(field) => self.res_of_decl_ty(field.ty)
                None =>
                  raise FrontendError(
                    "internal lowering error: unknown field '\{field_name}' of struct '\{type_name}'",
                  )
              }
            }
            None =>
              raise FrontendError(
                "internal lowering error: unknown struct '\{type_name}'",
              )
          }
          let current = self.builder.createLoad(
            self.alloca_type(field_res),
            field_ptr,
          )
          let rhs_value = self.lower_as_value(
            value, env, mut_env, loops, "augmented field value",
          )
          let result = self.lower_integer_binop(
            op, current, rhs_value, field_res,
          )
          let _ = self.builder.createStore(result, field_ptr)
        }
      }
      None
    }
    TEEnumConstr(enum_name, variant, args) => {
      let variants = self.enum_variant_decls(enum_name)
      let mut tag = 0
      let mut variant_args : Array[Ty] = []
      for decl in variants {
        if decl.name == variant {
          variant_args = decl.args
          break
        }
        tag = tag + 1
      }
      if variant_args.length() != args.length() {
        raise FrontendError(
          "internal lowering error: variant '\{variant}' argument count mismatch",
        )
      }
      let payload_ty = self.variant_payload_type(variant_args)
      let size = self.ctx.getConstInt32(
        self.builder
        .getInsertFunction()
        .getModule()
        .getDataLayout()
        .getTypeAllocSize((payload_ty : &@IR.Type)),
      )
      let ptr = self.call_runtime_ptr("mb_regular_make_raw_tagged", [
        (
          self.ctx.getConstInt32(self.layout_variant_offset(enum_name, tag)) :
          &@IR.Value),
        (self.ctx.getConstInt32(tag) : &@IR.Value),
        size,
      ])
      let mut index = 0
      for arg in args {
        let arg_value = self.lower_as_value(
          arg, env, mut_env, loops, "variant argument",
        )
        let _ = self.builder.createStore(
          arg_value,
          self.struct_field_ptr(ptr, payload_ty, index),
        )
        index = index + 1
      }
      Some(ptr)
    }
    TEImplCall(func_name, receiver, args) => {
      let func = match self.funcs.get(func_name) {
        Some(func) => func
        None =>
          raise FrontendError(
            "internal lowering error: unknown impl function '\{func_name}'",
          )
      }
      let receiver_value = self.lower_as_value(
        receiver, env, mut_env, loops, "method receiver",
      )
      let arg_values : Array[&@IR.Value] = [receiver_value]
      for arg in args {
        arg_values.push(
          self.lower_as_value(arg, env, mut_env, loops, "method argument"),
        )
      }
      let call = self.builder.createCall(func, arg_values)
      match expr.ty {
        ResUnit => None
        ResInt
        | ResInt64
        | ResUInt
        | ResUInt64
        | ResInt16
        | ResUInt16
        | ResByte
        | ResChar
        | ResFloat
        | ResDouble
        | ResBool
        | ResArray(_)
        | ResFixedArray(_)
        | ResUninitializedArray(_)
        | ResArrayView(_)
        | ResMutArrayView(_)
        | ResMap(_, _)
        | ResSet(_)
        | ResString
        | ResBytes
        | ResBytesView
        | ResStringView
        | ResV128
        | ResReadOnlyArray(_)
        | ResFn(_, _)
        | ResStruct(_)
        | ResEnum(_)
        | ResTuple(_)
        | ResError
        | ResSourceLoc
        | ResAny
        | ResObject(_) => Some((call : &@IR.Value))
        ResNever =>
          raise FrontendError(
            "internal lowering error: impl call has type Never",
          )
        ResIter(_) =>
          raise FrontendError(
            "internal lowering error: Iter value reached lowering as a materialized value",
          )
      }
    }
    TEIndexGet(array, index) => {
      let array_ptr = self.lower_as_value(
        array, env, mut_env, loops, "indexing target",
      )
      let index_value = self.lower_as_value(
        index, env, mut_env, loops, "array index",
      )
      let loaded = match array.ty {
        // A `Bytes` payload is `i8`; zero-extend the byte to the
        // `Byte` `i32` container (core `Bytes::at`).
        ResBytes => {
          let byte = self.builder.createLoad(
            (self.ctx.getInt8Ty() : &@IR.Type),
            self.element_ptr(
              array_ptr,
              (self.ctx.getInt8Ty() : &@IR.Type),
              index_value,
            ),
          )
          self.builder.createZExt(byte, (self.i32_ty : &@IR.IntegerType))
        }
        ResBytesView => {
          // A `BytesView` payload is also `i8` (backing `Bytes`);
          // read at `start + index` (core `BytesView::at`).
          let byte = self.builder.createLoad(
            (self.ctx.getInt8Ty() : &@IR.Type),
            self.view_element_ptr(
              array_ptr,
              (self.ctx.getInt8Ty() : &@IR.Type),
              index_value,
            ),
          )
          self.builder.createZExt(byte, (self.i32_ty : &@IR.IntegerType))
        }
        ResStringView => {
          // Core `StringView::at` is bounds-checked (`guard!`): an
          // out-of-range index traps via `mb_abort`. The payload is
          // the backing string's `i16` code units at `start + index`.
          let length_value = self.builder.createSub(
            self.builder.createLoad(
              self.i32_ty,
              self.view_field_ptr(array_ptr, 2, self.i32_ty),
            ),
            self.builder.createLoad(
              self.i32_ty,
              self.view_field_ptr(array_ptr, 1, self.i32_ty),
            ),
          )
          let cmp_lhs = index_value
          let cmp_rhs = length_value
          let in_range = self.builder.createAnd(
            self.builder.createICmpSGE(
              cmp_lhs,
              (self.ctx.getConstInt32(0) : &@IR.Value),
            ),
            self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
          )
          let func = self.builder.getInsertFunction()
          let ok_bb = self.add_block(func, "stringview_index_ok")
          let trap_bb = self.add_block(func, "stringview_index_trap")
          let entry_block = self.builder.getInsertBlock()
          if entry_block.getTerminator() is None {
            let _ = self.builder.createCondBr(in_range, ok_bb, trap_bb)
          }
          self.builder.setInsertPoint(trap_bb)
          self.trap_ret()
          self.builder.setInsertPoint(ok_bb)
          let unit = self.builder.createLoad(
            (self.i16_ty : &@IR.Type),
            self.view_element_ptr(
              array_ptr,
              (self.i16_ty : &@IR.Type),
              index_value,
            ),
          )
          self.zero_extend_i16(unit)
        }
        ResArray(ResStruct(name)) => {
          // Kind-3 inline storage: copy the struct payload out of
          // the array slot into a fresh struct object (incref'ing
          // reference fields for the new owner), then release the
          // array below.
          let payload_ty = self.struct_payload_type(name)
          let slot_ptr = self.array_element_ptr(
            array_ptr,
            (payload_ty : &@IR.Type),
            index_value,
          )
          let fresh = self.call_runtime_ptr("mb_regular_make_raw", [
            (self.ctx.getConstInt32(self.layout_id_of(name)) : &@IR.Value),
            (
              self.ctx.getConstInt32(
                self.builder
                .getInsertFunction()
                .getModule()
                .getDataLayout()
                .getTypeAllocSize((payload_ty : &@IR.Type)),
              ) : &@IR.Value),
          ])
          let fields = match self.struct_fields.get(name) {
            Some(fields) => fields
            None =>
              raise FrontendError(
                "internal lowering error: unknown struct '\{name}'",
              )
          }
          let mut field_index = 0
          for field in fields {
            let field_res = self.res_of_decl_ty(field.ty)
            let loaded_field = self.builder.createLoad(
              self.value_type(field_res),
              self.struct_field_ptr(slot_ptr, payload_ty, field_index),
            )
            self.incref(field_res, loaded_field)
            let _ = self.builder.createStore(
              loaded_field,
              self.struct_field_ptr(fresh, payload_ty, field_index),
            )
            field_index = field_index + 1
          }
          fresh
        }
        _ => {
          let elem_ty = self.elem_type(expr.ty)
          // A view indexes the backing array at `start + index` (no
          // bounds check, like `Array::at` on a plain array); the view
          // object itself is dropped below. An `Array[T]` shell
          // indexes through its `buf` payload.
          let elem_ptr = match array.ty {
            ResArrayView(_) | ResMutArrayView(_) =>
              self.view_element_ptr(array_ptr, elem_ty, index_value)
            ResArray(_) =>
              self.array_element_ptr(array_ptr, elem_ty, index_value)
            _ => self.element_ptr(array_ptr, elem_ty, index_value)
          }
          self.builder.createLoad(elem_ty, elem_ptr)
        }
      }
      // The array owns its elements; reading one yields a fresh owned
      // reference. The indexing target's fresh owned reference is
      // released here.
      self.incref(expr.ty, loaded)
      if !self.block_terminated() {
        self.drop_value(array.ty, array_ptr)
      }
      Some((loaded : &@IR.Value))
    }
    TEIndexSet(array, index, value, aug_op) => {
      let array_ptr = self.lower_as_value(
        array, env, mut_env, loops, "index assignment target",
      )
      let is_mut_view = match array.ty {
        ResMutArrayView(_) => true
        _ => false
      }
      let index_value = self.lower_as_value(
        index, env, mut_env, loops, "array index",
      )
      let elem_res = match array.ty {
        ResArray(elem)
        | ResFixedArray(elem)
        | ResUninitializedArray(elem)
        | ResMutArrayView(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: index assignment target is not an Array, FixedArray or MutArrayView",
          )
      }
      if (match array.ty {
          ResArray(ResStruct(_)) => true
          _ => false
        }) {
        // Kind-3 inline struct element: write the new struct's
        // fields into the array slot field by field (incref'ing
        // reference fields for the slot), release the slot's
        // previous reference fields, then drop the source struct
        // object whose references the slot now owns a copy of.
        let name = match array.ty {
          ResArray(ResStruct(name)) => name
          _ =>
            raise FrontendError("internal lowering error: not a struct array")
        }
        let payload_ty = self.struct_payload_type(name)
        let fields = match self.struct_fields.get(name) {
          Some(fields) => fields
          None =>
            raise FrontendError(
              "internal lowering error: unknown struct '\{name}'",
            )
        }
        let slot_ptr = self.array_element_ptr(
          array_ptr,
          (payload_ty : &@IR.Type),
          index_value,
        )
        let new_value = self.lower_as_value(
          value, env, mut_env, loops, "assigned struct array element",
        )
        let old_fields : Array[(ResTy, &@IR.Value)] = []
        let mut field_index = 0
        for field in fields {
          let field_res = self.res_of_decl_ty(field.ty)
          if is_counted_ty(field_res) {
            old_fields.push(
              (
                field_res,
                self.builder.createLoad(
                  self.value_type(field_res),
                  self.struct_field_ptr(slot_ptr, payload_ty, field_index),
                ),
              ),
            )
          }
          field_index = field_index + 1
        }
        field_index = 0
        for field in fields {
          let field_res = self.res_of_decl_ty(field.ty)
          let loaded = self.builder.createLoad(
            self.value_type(field_res),
            self.struct_field_ptr(new_value, payload_ty, field_index),
          )
          self.incref(field_res, loaded)
          let _ = self.builder.createStore(
            loaded,
            self.struct_field_ptr(slot_ptr, payload_ty, field_index),
          )
          field_index = field_index + 1
        }
        for (old_res, old_value) in old_fields {
          self.drop_value(old_res, old_value)
        }
        self.drop_value(ResStruct(name), new_value)
        self.drop_value(array.ty, array_ptr)
        return None
      }
      let elem_ty = self.elem_type(elem_res)
      // A `MutArrayView` write is bounds-checked against the view's
      // `length` field (like `Array::set`) and passes through
      // `buf[start + index]`; a `FixedArray` write is bounds-checked
      // against the header `meta` (core `FixedArray` panics out of
      // range); a plain `Array` write stays unchecked (core
      // `Array::at` semantics, as before).
      let elem_ptr = if is_mut_view {
        let length_value = self.builder.createLoad(
          self.i32_ty,
          self.view_field_ptr(array_ptr, 2, self.i32_ty),
        )
        let cmp_lhs = index_value
        let cmp_rhs = length_value
        let in_range = self.builder.createAnd(
          self.builder.createICmpSGE(
            cmp_lhs,
            (self.ctx.getConstInt32(0) : &@IR.Value),
          ),
          self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
        )
        let func = self.builder.getInsertFunction()
        let ok_bb = self.add_block(func, "index_set_ok")
        let trap_bb = self.add_block(func, "index_set_trap")
        let entry_block = self.builder.getInsertBlock()
        if entry_block.getTerminator() is None {
          let _ = self.builder.createCondBr(in_range, ok_bb, trap_bb)
        }
        self.builder.setInsertPoint(trap_bb)
        self.trap_ret()
        self.builder.setInsertPoint(ok_bb)
        self.view_element_ptr(array_ptr, elem_ty, index_value)
      } else if (match array.ty {
          ResFixedArray(_) | ResUninitializedArray(_) => true
          _ => false
        }) {
        // Bounds-check against the header `meta` (the FixedArray
        // length), trapping out of range; the element address is
        // the plain payload offset, like `Array`.
        let length_value = self.builder.createLoad(
          self.i32_ty,
          self.header_meta_ptr(array_ptr),
        )
        let cmp_lhs = index_value
        let cmp_rhs = length_value
        let in_range = self.builder.createAnd(
          self.builder.createICmpSGE(
            cmp_lhs,
            (self.ctx.getConstInt32(0) : &@IR.Value),
          ),
          self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
        )
        let func = self.builder.getInsertFunction()
        let ok_bb = self.add_block(func, "index_set_ok")
        let trap_bb = self.add_block(func, "index_set_trap")
        let entry_block = self.builder.getInsertBlock()
        if entry_block.getTerminator() is None {
          let _ = self.builder.createCondBr(in_range, ok_bb, trap_bb)
        }
        self.builder.setInsertPoint(trap_bb)
        self.trap_ret()
        self.builder.setInsertPoint(ok_bb)
        self.element_ptr(array_ptr, elem_ty, index_value)
      } else if (match array.ty {
          ResArray(_) => true
          _ => false
        }) {
        // An `Array[T]` shell writes through its `buf` payload.
        self.array_element_ptr(array_ptr, elem_ty, index_value)
      } else {
        self.element_ptr(array_ptr, elem_ty, index_value)
      }
      match aug_op {
        None => {
          let value_value = self.lower_as_value(
            value, env, mut_env, loops, "assigned array element",
          )
          // The array takes ownership of the new element; the old
          // element (if any) is released after the store.
          let old_value : &@IR.Value? = if is_ref_elem(elem_res) {
            Some(self.builder.createLoad(elem_ty, elem_ptr))
          } else {
            None
          }
          let _ = self.builder.createStore(value_value, elem_ptr)
          match old_value {
            Some(old) => self.drop_value(elem_res, old)
            None => ()
          }
        }
        Some(op) => {
          let current = self.builder.createLoad(elem_ty, elem_ptr)
          let rhs_value = self.lower_as_value(
            value, env, mut_env, loops, "augmented array element",
          )
          let result = if is_float_ty(elem_res) {
            self.lower_float_binop(op, current, rhs_value, elem_res)
          } else {
            self.lower_integer_binop(op, current, rhs_value, elem_res)
          }
          let _ = self.builder.createStore(result, elem_ptr)
        }
      }
      if !self.block_terminated() {
        self.drop_value(array.ty, array_ptr)
      }
      None
    }
    TELength(target) => {
      let ptr = self.lower_as_value(
        target, env, mut_env, loops, "'.length()' target",
      )
      // A view's length is its stored `length` field (not the
      // backing array's `meta`); arrays and strings read `meta`.
      // A map's length is its `keys` array's `meta`; a set's is
      // its `elems` array's `meta`.
      let length_value = match target.ty {
        ResArray(_) => self.array_len_value(ptr)
        ResArrayView(_) | ResMutArrayView(_) | ResBytesView =>
          self.builder.createLoad(
            self.i32_ty,
            self.view_field_ptr(ptr, 2, self.i32_ty),
          )
        ResStringView =>
          self.builder.createSub(
            self.builder.createLoad(
              self.i32_ty,
              self.view_field_ptr(ptr, 2, self.i32_ty),
            ),
            self.builder.createLoad(
              self.i32_ty,
              self.view_field_ptr(ptr, 1, self.i32_ty),
            ),
          )
        ResMap(_, _) => {
          let keys = self.builder.createLoad(
            self.ptr_ty,
            self.map_field_ptr(ptr, 0),
          )
          self.builder.createLoad(self.i32_ty, self.header_meta_ptr(keys))
        }
        ResSet(_) => {
          let elems = self.builder.createLoad(
            self.ptr_ty,
            self.set_field_ptr(ptr, 0),
          )
          self.builder.createLoad(self.i32_ty, self.header_meta_ptr(elems))
        }
        _ => self.builder.createLoad(self.i32_ty, self.header_meta_ptr(ptr))
      }
      if !self.block_terminated() {
        self.drop_value(target.ty, ptr)
      }
      Some(length_value)
    }
    TEPush(name, value) => self.lower_push(name, value, env, mut_env, loops)
    TEHashMapNew(elements, res) =>
      self.lower_hashmap_new(elements, res, env, mut_env, loops)
    TEHashSetNew(elements, res) =>
      self.lower_hashset_new(elements, res, env, mut_env, loops)
    TEHashMapSet(name, key_ty, value_ty, key, value) =>
      self.lower_hashmap_set(
        name, key_ty, value_ty, key, value, env, mut_env, loops,
      )
    TEHashMapGet(target, key) =>
      self.lower_hashmap_get(target, key, env, mut_env, loops)
    TEHashMapRemove(name, key_ty, value_ty, key) =>
      self.lower_hashmap_remove(
        name, key_ty, value_ty, key, env, mut_env, loops,
      )
    TEHashMapContains(target, key) =>
      self.lower_hashmap_contains(target, key, env, mut_env, loops)
    TEHashSetInsert(name, elem_ty, value) =>
      self.lower_hashset_insert(name, elem_ty, value, env, mut_env, loops)
    TEHashSetRemove(name, elem_ty, value) =>
      self.lower_hashset_remove(name, elem_ty, value, env, mut_env, loops)
    TEHashSetContains(target, value) =>
      self.lower_hashset_contains(target, value, env, mut_env, loops)
    TEHashSetToArray(target) =>
      self.lower_hashset_to_array(target, env, mut_env, loops)
    TEHashSetAlgebra(op, target, other) =>
      self.lower_hashset_algebra(op, target, other, env, mut_env, loops)
    TEHashSetPredicate(op, target, other) =>
      self.lower_hashset_predicate(op, target, other, env, mut_env, loops)
    TEHashMapMerge(target, other) =>
      self.lower_hashmap_merge(target, other, env, mut_env, loops)
    TEHashMapRetain(name, key_ty, value_ty, fun) =>
      self.lower_hashmap_retain(
        name, key_ty, value_ty, fun, env, mut_env, loops,
      )
    TEHashSetRetain(name, elem_ty, fun) =>
      self.lower_hashset_retain(name, elem_ty, fun, env, mut_env, loops)
    TEContainerClear(name, res) =>
      self.lower_container_clear(name, res, env, mut_env, loops)
    TEContainerIsEmpty(target) =>
      self.lower_container_is_empty(target, env, mut_env, loops)
    TEHashMapGetOrDefault(target, key, default) =>
      self.lower_hashmap_get_or_default(
        target, key, default, env, mut_env, loops,
      )
    TEHashMapUpdate(name, key_ty, value_ty, key, fun) =>
      self.lower_hashmap_update(
        name, key_ty, value_ty, key, fun, env, mut_env, loops,
      )
    TEHashMapRemoveAndGet(name, key_ty, value_ty, key) =>
      self.lower_hashmap_remove_and_get(
        name, key_ty, value_ty, key, env, mut_env, loops,
      )
    TEHashMapGetOrInit(name, key_ty, value_ty, key, fun) =>
      self.lower_hashmap_get_or_init(
        name, key_ty, value_ty, key, fun, env, mut_env, loops,
      )
    TEHashMapUpdateOrDefault(name, key_ty, value_ty, key, default, fun) =>
      self.lower_hashmap_update_or_default(
        name, key_ty, value_ty, key, default, fun, env, mut_env, loops,
      )
    TEHashMapEach(name, key_ty, value_ty, fun) =>
      self.lower_hashmap_each(name, key_ty, value_ty, fun, env, mut_env, loops)
    TEHashMapFilter(target, key_ty, value_ty, fun) =>
      self.lower_hashmap_filter(
        target, key_ty, value_ty, fun, env, mut_env, loops,
      )
    TEHashMapToArray(target, key_ty, value_ty) =>
      self.lower_hashmap_to_array(target, key_ty, value_ty, env, mut_env, loops)
    TEHashMapFromIter(target, key_ty, value_ty) =>
      self.lower_hashmap_from_iter(
        target, key_ty, value_ty, env, mut_env, loops,
      )
    TEHashMapCopy(target) =>
      self.lower_hashmap_copy(target, env, mut_env, loops)
    TEHashSetCopy(target) =>
      self.lower_hashset_copy(target, env, mut_env, loops)
    TEHashMapIter(_)
    | TEHashSetIter(_)
    | TEHashMapKeys(_)
    | TEHashMapValues(_) =>
      raise FrontendError(
        "internal lowering error: container iterator expression reached lowering without a consumer",
      )
    TEAppend(name, other) => self.lower_append(name, other, env, mut_env, loops)
    TEMap(target, fun) => self.lower_map(target, fun, env, mut_env, loops)
    TEFilter(target, fun) => self.lower_filter(target, fun, env, mut_env, loops)
    TEIter(_)
    | TEIterRev(_)
    | TEIter2(_)
    | TEStringViewIter(_)
    | TEIterConstr(_, _, _)
    | TERange(_, _, _, _, _)
    | TEIterMap(_, _)
    | TEIterFilter(_, _)
    | TEIterTake(_, _)
    | TEIterDrop(_, _)
    | TEIterZip(_, _)
    | TEIterConcat(_, _)
    | TEIterTakeWhile(_, _)
    | TEIterDropWhile(_, _)
    | TEIterFilterMap(_, _)
    | TEIterFlatMap(_, _)
    | TEIterMapWhile(_, _) =>
      raise FrontendError(
        "internal lowering error: iterator expression reached lowering without a consumer",
      )
    TEIterCollect(target) =>
      self.lower_iter_collect(target, env, mut_env, loops)
    TEIterCount(target) => self.lower_iter_count(target, env, mut_env, loops)
    TEIterNext(target) => self.lower_iter_next(target, env, mut_env, loops)
    TEIterEach(target, fun) =>
      self.lower_iter_each(target, fun, env, mut_env, loops)
    TEIterFindFirst(target, fun) =>
      self.lower_iter_find_first(target, fun, env, mut_env, loops)
    TEIterAny(target, fun) =>
      self.lower_iter_any(target, fun, env, mut_env, loops)
    TEIterAll(target, fun) =>
      self.lower_iter_all(target, fun, env, mut_env, loops)
    TEIterFold(target, init, fun) =>
      self.lower_iter_fold(target, init, fun, env, mut_env, loops)
    TETostring(target) => {
      // `x.to_string()` is core's `Show::to_string`. The subset
      // approximates it with a static dispatch on the concrete
      // type (see `show_value`): scalars use the same
      // `mb_*_to_string` helpers as before, `String` is the
      // identity, and `Array` / `FixedArray` / `Bytes` recurse.
      // The fresh owned reference from `lower_as_value` is
      // consumed by the formatter (heap types) or ignored
      // (scalars); the result is a fresh owned String.
      let value = self.lower_as_value(
        target, env, mut_env, loops, "'.to_string()' target",
      )
      Some(self.show_value(target.ty, value))
    }
    TETostringRadix(target, radix) => {
      // `x.to_string(radix~)` for integer receivers: static
      // dispatch on the receiver's concrete type to one of the
      // `mb_*_to_string_radix` helpers (signed 32/64-bit, unsigned
      // 32/64-bit). The helpers validate `2..=36` and abort
      // otherwise, matching core's `Int::to_string(radix~)`.
      let value = self.lower_as_value(
        target, env, mut_env, loops, "'.to_string(radix~)' target",
      )
      let radix_value = self.lower_as_value(
        radix, env, mut_env, loops, "'.to_string(radix~)' radix",
      )
      match target.ty {
        ResInt | ResInt16 =>
          Some(
            self.call_runtime_ptr("mb_int_to_string_radix", [value, radix_value]),
          )
        ResInt64 =>
          Some(
            self.call_runtime_ptr("mb_int64_to_string_radix", [
              value, radix_value,
            ]),
          )
        ResUInt | ResUInt16 | ResByte =>
          Some(
            self.call_runtime_ptr("mb_uint_to_string_radix", [
              value, radix_value,
            ]),
          )
        ResUInt64 =>
          Some(
            self.call_runtime_ptr("mb_uint64_to_string_radix", [
              value, radix_value,
            ]),
          )
        _ =>
          raise FrontendError(
            "internal lowering error: '.to_string(radix~)' on non-integer type \{res_name(target.ty)}",
          )
      }
    }
    TEPrint(target, newline) => {
      // `println` / `print` are core's `println[T : Show]` (no
      // `print` in core; the frontend keeps the no-newline alias)
      // applied to the same static `Show` approximation: format
      // the argument, then hand the fresh String to the runtime
      // printer, which decref's it.
      let value = self.lower_as_value(
        target, env, mut_env, loops, "'println'/'print' argument",
      )
      let string_value = self.show_value(target.ty, value)
      if !self.block_terminated() {
        let _ = self.call_runtime(
          if newline {
            "mb_println_string"
          } else {
            "mb_print_string"
          },
          [string_value],
        )
      }
      None
    }
    TEAssertEq(lhs, rhs) => {
      let lhs_value = self.lower_as_value(
        lhs, env, mut_env, loops, "'assert_eq' left operand",
      )
      let rhs_value = self.lower_as_value(
        rhs, env, mut_env, loops, "'assert_eq' right operand",
      )
      let equal = self.lower_assert_equal(lhs.ty, lhs_value, rhs_value)
      let func = self.builder.getInsertFunction()
      let pass_bb = self.add_block(func, "assert_eq_pass")
      let trap_bb = self.add_block(func, "assert_eq_trap")
      let _ = self.builder.createCondBr(equal, pass_bb, trap_bb)
      self.builder.setInsertPoint(trap_bb)
      self.trap_ret()
      self.builder.setInsertPoint(pass_bb)
      if !self.block_terminated() {
        self.drop_value(lhs.ty, lhs_value)
      }
      if !self.block_terminated() {
        self.drop_value(rhs.ty, rhs_value)
      }
      None
    }
    TEAssertTrue(target) => {
      let value = self.lower_as_value(
        target, env, mut_env, loops, "'assert_true' operand",
      )
      let func = self.builder.getInsertFunction()
      let pass_bb = self.add_block(func, "assert_true_pass")
      let trap_bb = self.add_block(func, "assert_true_trap")
      let _ = self.builder.createCondBr(value, pass_bb, trap_bb)
      self.builder.setInsertPoint(trap_bb)
      self.trap_ret()
      self.builder.setInsertPoint(pass_bb)
      None
    }
    TEAssertFalse(target) => {
      let value = self.lower_as_value(
        target, env, mut_env, loops, "'assert_false' operand",
      )
      let func = self.builder.getInsertFunction()
      let pass_bb = self.add_block(func, "assert_false_pass")
      let trap_bb = self.add_block(func, "assert_false_trap")
      let _ = self.builder.createCondBr(value, trap_bb, pass_bb)
      self.builder.setInsertPoint(trap_bb)
      self.trap_ret()
      self.builder.setInsertPoint(pass_bb)
      None
    }
    TEParseInt(target) =>
      self.lower_parse(
        target,
        ResInt,
        "mb_parse_int",
        "mb_parse_int_try",
        env,
        mut_env,
        loops,
        "'parse_int'",
      )
    TEParseInt64(target) =>
      self.lower_parse(
        target,
        ResInt64,
        "mb_parse_int64",
        "mb_parse_int64_try",
        env,
        mut_env,
        loops,
        "'parse_int64'",
      )
    TEParseUInt(target) =>
      self.lower_parse(
        target,
        ResUInt,
        "mb_parse_uint",
        "mb_parse_uint_try",
        env,
        mut_env,
        loops,
        "'parse_uint'",
      )
    TEParseUInt64(target) =>
      self.lower_parse(
        target,
        ResUInt64,
        "mb_parse_uint64",
        "mb_parse_uint64_try",
        env,
        mut_env,
        loops,
        "'parse_uint64'",
      )
    TEParseDouble(target) =>
      self.lower_parse(
        target,
        ResDouble,
        "mb_parse_double",
        "mb_parse_double_try",
        env,
        mut_env,
        loops,
        "'parse_double'",
      )
    TEGetenv(target) => self.lower_getenv(target, env, mut_env, loops)
    TESetenv(key, value) => self.lower_setenv(key, value, env, mut_env, loops)
    TEUnsetenv(target) => self.lower_unsetenv(target, env, mut_env, loops)
    TEFileRead(target) => self.lower_file_read(target, env, mut_env, loops)
    TEFileWrite(path, data) =>
      self.lower_file_write(path, data, env, mut_env, loops)
    TEFileExists(target) => self.lower_file_exists(target, env, mut_env, loops)
    TEGet(target, index) => self.lower_get(target, index, env, mut_env, loops)
    TEFixedArrayMake(len, init, elem_ty) =>
      self.lower_fixed_array_make(len, init, elem_ty, env, mut_env, loops)
    TEUninitMake(len, elem_ty) =>
      self.lower_uninit_make(len, elem_ty, env, mut_env, loops)
    TEFixedArrayMakei(len, fun, elem_ty) =>
      self.lower_fixed_array_makei(len, fun, elem_ty, env, mut_env, loops)
    TEArrayMakei(len, fun, elem_ty) =>
      self.lower_makei_impl(
        len, fun, elem_ty, env, mut_env, loops, "Array::makei",
      )
    TEBytesMakei(len, fun) =>
      self.lower_bytes_makei(len, fun, env, mut_env, loops)
    TEBytesGetView(target, start_opt, end_opt) =>
      self.lower_bytes_get_view(target, start_opt, end_opt, env, mut_env, loops)
    TEBytesSubbytes(target, start, end_opt) =>
      self.lower_bytes_subbytes(target, start, end_opt, env, mut_env, loops)
    TEFixedArrayFromArray(target, elem_ty) =>
      self.lower_fixed_array_from_array(target, elem_ty, env, mut_env, loops)
    TEArrayFromFixedArray(target, elem_ty) =>
      self.lower_array_from_fixed_array(target, elem_ty, env, mut_env, loops)
    TEIsEmpty(target) => self.lower_is_empty(target, env, mut_env, loops)
    TEArrayView(target, start_opt, end_opt) =>
      self.lower_array_view(target, start_opt, end_opt, env, mut_env, loops)
    TEMutArrayView(target, start_opt, end_opt) =>
      self.lower_mut_array_view(target, start_opt, end_opt, env, mut_env, loops)
    TEExactView(target, start_opt, end_opt) =>
      self.lower_exact_view(target, start_opt, end_opt, env, mut_env, loops)
    TEArrayViewGetView(target, start_opt, end_opt) =>
      self.lower_array_view_get_view(
        target, start_opt, end_opt, env, mut_env, loops,
      )
    TEArrayGetView(target, start_opt, end_opt) =>
      self.lower_array_get_view(target, start_opt, end_opt, env, mut_env, loops)
    TEClampedView(target, start_opt, end_opt) =>
      self.lower_clamped_view(target, start_opt, end_opt, env, mut_env, loops)
    TEArrayClampedView(target, start_opt, end_opt) =>
      self.lower_array_clamped_view(
        target, start_opt, end_opt, env, mut_env, loops,
      )
    TEMutClampedView(target, start_opt, end_opt) =>
      self.lower_mut_clamped_view(
        target, start_opt, end_opt, env, mut_env, loops,
      )
    TEStartOffset(target) =>
      self.lower_start_offset(target, env, mut_env, loops)
    TEUnsafeGet(target, index) =>
      self.lower_unsafe_get(target, index, env, mut_env, loops)
    TEUnsafeSet(target, index, value) =>
      self.lower_unsafe_set(target, index, value, env, mut_env, loops)
    TEUnsafeView(target, start, end) =>
      self.lower_unsafe_view(target, start, end, env, mut_env, loops)
    TEBlitFromArray(target, source, dst_offset_opt) =>
      self.lower_blit_from_array(
        target, source, dst_offset_opt, env, mut_env, loops,
      )
    TEFixedArrayFill(target, start, value, len) =>
      self.lower_fixed_array_fill(
        target, start, value, len, env, mut_env, loops,
      )
    TEFixedArrayCopy(dst, dst_offset, src, src_offset, len) =>
      self.lower_fixed_array_copy(
        dst, dst_offset, src, src_offset, len, env, mut_env, loops,
      )
    TEIsSorted(target, elem_ty) =>
      self.lower_fixed_array_is_sorted(target, elem_ty, env, mut_env, loops)
    TEUninitMakeWithBlit(src, allocate_len, src_offset, dst_offset, blit_len) =>
      self.lower_uninit_make_with_blit(
        src, allocate_len, src_offset, dst_offset, blit_len, env, mut_env, loops,
      )
    TEUninitMakeAndBlit(src, allocate_len, len, src_offset, dst_offset) =>
      self.lower_uninit_make_and_blit(
        src, allocate_len, len, src_offset, dst_offset, env, mut_env, loops,
      )
    TEUninitMakeWithInitBlit(
      src,
      allocate_len,
      init,
      src_offset,
      dst_offset,
      blit_len,
    ) =>
      self.lower_uninit_make_with_init_blit(
        src, allocate_len, init, src_offset, dst_offset, blit_len, env, mut_env,
        loops,
      )
    TEToOwned(target) =>
      self.lower_array_view_to_owned(target, env, mut_env, loops)
    TESet(name, receiver_ty, index, value) =>
      self.lower_set(name, receiver_ty, index, value, env, mut_env, loops)
    TEContains(target, value) =>
      self.lower_array_contains(target, value, env, mut_env, loops)
    TESlice(target, start, end_opt) =>
      self.lower_slice(target, start, end_opt, env, mut_env, loops)
    TERev(target) => self.lower_rev(target, env, mut_env, loops)
    TERevInPlace(name, elem_ty) =>
      self.lower_rev_in_place(name, elem_ty, env, mut_env, loops)
    TERevInPlaceView(receiver, elem_ty) =>
      self.lower_rev_in_place_view(receiver, elem_ty, env, mut_env, loops)
    TESort(name, elem_ty, is_fixed) =>
      self.lower_sort(name, elem_ty, is_fixed, env, mut_env, loops)
    TESortView(receiver, elem_ty) =>
      self.lower_sort_view(
        receiver,
        elem_ty,
        SortBuiltin,
        env,
        mut_env,
        loops,
        "sort",
      )
    TESortBy(name, elem_ty, is_fixed, cmp) =>
      self.lower_sort_by(name, elem_ty, is_fixed, cmp, env, mut_env, loops)
    TESortByView(receiver, elem_ty, cmp) =>
      self.lower_sort_view(
        receiver,
        elem_ty,
        SortCmp(cmp),
        env,
        mut_env,
        loops,
        "sort_by",
      )
    TESortByKey(name, elem_ty, key_ty, is_fixed, map) =>
      self.lower_sort_by_key(
        name, elem_ty, key_ty, is_fixed, map, env, mut_env, loops,
      )
    TESortByKeyView(receiver, elem_ty, key_ty, map) =>
      self.lower_sort_view(
        receiver,
        elem_ty,
        SortKey(map, key_ty),
        env,
        mut_env,
        loops,
        "sort_by_key",
      )
    TECopy(target) => self.lower_copy(target, env, mut_env, loops)
    TEContainsAll(target, other) =>
      self.lower_contains_all(target, other, env, mut_env, loops)
    TEConcat(target, other) =>
      self.lower_concat(target, other, env, mut_env, loops)
    TEStringContains(target, sub) =>
      self.lower_string_contains(target, sub, env, mut_env, loops)
    TESubstring(target, start, end_opt) =>
      self.lower_substring(target, start, end_opt, env, mut_env, loops)
    TEStringRangeEqual(target, start, other, other_start, len) =>
      self.lower_string_range_equal(
        target, start, other, other_start, len, env, mut_env, loops,
      )
    TEBytesRangeEqual(target, start, other, other_start, len) =>
      self.lower_bytes_range_equal(
        target, start, other, other_start, len, env, mut_env, loops,
      )
    TEBytesViewEq(lhs, rhs) =>
      self.lower_bytes_view_eq(lhs, rhs, env, mut_env, loops)
    TEContainerEq(lhs, rhs) =>
      self.lower_container_eq(lhs, rhs, env, mut_env, loops)
    TEBytesReadInt(target, index, kind) =>
      self.lower_bytes_read_int(target, index, kind, env, mut_env, loops)
    TEV128(intrinsic, args) =>
      self.lower_v128(intrinsic, args, env, mut_env, loops)
    TEPrim(name, args) =>
      self.lower_prim(name, args, expr.ty, env, mut_env, loops)
    TEBytesWriteInt(target, index, value, kind) =>
      self.lower_bytes_write_int(
        target, index, value, kind, env, mut_env, loops,
      )
    TEBytesExactView(target, start_opt, end_opt) =>
      self.lower_view(
        target, start_opt, end_opt, "BytesView", env, mut_env, loops,
      )
    TEBytesArrayClampedView(target, start_opt, end_opt) =>
      self.lower_bytes_array_clamped_view(
        target, start_opt, end_opt, env, mut_env, loops,
      )
    TEBytesClampedView(target, start_opt, end_opt) =>
      self.lower_bytes_clamped_view(
        target, start_opt, end_opt, env, mut_env, loops,
      )
    TEBytesUnsafeView(target, start, end) =>
      self.lower_bytes_unsafe_view(target, start, end, env, mut_env, loops)
    TEUnsafeMutView(target, start, end) =>
      self.lower_unsafe_mut_view(target, start, end, env, mut_env, loops)
    TEStringGetView(target, start_opt, end_opt) =>
      self.lower_string_get_view(
        target, start_opt, end_opt, env, mut_env, loops,
      )
    TEStringToView(target) =>
      self.lower_string_to_view(target, env, mut_env, loops)
    TEStringViewGetView(target, start_opt, end_opt) =>
      self.lower_string_view_get_view(
        target, start_opt, end_opt, env, mut_env, loops,
      )
    TEStringCodeUnits(target) =>
      self.lower_string_code_units(target, env, mut_env, loops)
    TEStringFind(target, sub) =>
      self.lower_string_find(target, sub, env, mut_env, loops)
    TEStringSplit(target, sep) =>
      self.lower_string_split(target, sep, env, mut_env, loops)
    TEStringTrim(target, chars_opt) =>
      self.lower_string_trim(target, chars_opt, env, mut_env, loops)
    TEStringCase(target, to_lower) =>
      self.lower_string_case(target, to_lower, env, mut_env, loops)
    TEForEachArray(names, iterable, init, continue_block, body, else_opt, label) => {
      // `for patterns in iterable; init; continue_block { body }`:
      // the iterable is evaluated once; the loop walks it by index
      // (Array / view / FixedArray / Bytes / String) or by pulling
      // an Iter cursor. Init binders are mutable slots evaluated
      // once before the first iteration (each may use earlier
      // init binders); a valued `continue` stores into them and
      // branches to the step, which advances the index and
      // re-tests the bound. The iterable's fresh owned reference
      // is held for the whole loop and released at the end.
      let func = self.builder.getInsertFunction()
      // Init binders first: their envs grow progressively.
      let loop_env = env.copy()
      let loop_mut = mut_env.copy()
      let init_slots : Array[&@IR.Value] = []
      let init_tys : Array[ResTy] = []
      for (name, init_expr) in init {
        let value = self.lower_as_value(
          init_expr, loop_env, loop_mut, loops, "for x in ... init",
        )
        let ptr = self.builder.createAlloca(
          self.alloca_type(init_expr.ty),
          name=self.fresh_name("for_\{name}"),
        )
        let _ = self.builder.createStore(value, ptr)
        loop_mut.set(name, ptr)
        init_slots.push(ptr)
        init_tys.push(init_expr.ty)
      }
      // Continue expressions are re-checked against the init types
      // by typecheck; here they are kept as name -> TypedExpr for
      // the step block (source order).
      let break_vals : Array[(@IR.BasicBlock, &@IR.Value)] = []
      let merge_bb = self.add_block(func, "for_each_array_merge")
      let nobreak_bb = match else_opt {
        Some(_) => Some(self.add_block(func, "for_each_array_nobreak"))
        None => None
      }
      let body_loops = loops.copy()
      body_loops.push({
        label,
        is_loop: true,
        merge_bb,
        continue_bb: self.add_block(func, "for_each_array_step"),
        scope_depth: self.drop_scopes.length(),
        handle_depth: self.handle_frames.length(),
        break_vals: match else_opt {
          Some(_) => Some(break_vals)
          None => None
        },
        binder_slots: init_slots,
        valued_continue_bb: None,
      })
      let step_bb = body_loops[body_loops.length() - 1].continue_bb
      let body_bb = self.add_block(func, "for_each_array_body")
      let body_env = loop_env.copy()
      let body_mut = loop_mut.copy()
      let result = match iterable.ty {
        ResIter(_) => {
          // Single-pass `Iter`: pull through a cursor built once
          // from the iterable expression. The cursor owns its
          // source references; `iter_cursor_cleanup` releases them
          // in the merge block, after the join, like the index
          // path releases the iterable itself.
          let cursor = self.build_iter_cursor(iterable, env, mut_env, loops)
          let elem_ty = match iterable.ty {
            ResIter(elem) => elem
            _ =>
              raise FrontendError(
                "internal lowering error: for x in ... Iter iterable",
              )
          }
          let cond_bb = self.add_block(func, "for_each_array_cond")
          let _ = self.builder.createBr(cond_bb)
          self.builder.setInsertPoint(cond_bb)
          let pulled = self.iter_pull_cursor(
            cursor, body_bb, merge_bb, env, mut_env, loops,
          )
          match pulled {
            Some(element) => {
              self.builder.setInsertPoint(body_bb)
              body_env.set(names[0], (element : &@IR.Value))
              let _ = self.lower_expr(body, body_env, body_mut, body_loops)
              let body_end = self.builder.getInsertBlock()
              if body_end.getTerminator() is None {
                let _ = self.builder.createBr(step_bb)
              }
              self.builder.setInsertPoint(step_bb)
              // The cursor advanced during the pull; nothing to
              // step. Continue expressions update the init
              // binders, exactly as on the index-walk path.
              for (name, continue_expr) in continue_block {
                let value = self.lower_as_value(
                  continue_expr, body_env, body_mut, body_loops, "for x in ... continue",
                )
                let slot = match body_mut.get(name) {
                  Some(slot) => slot
                  None =>
                    raise FrontendError(
                      "internal lowering error: for x in ... continue '\{name}' has no init slot",
                    )
                }
                if is_counted_ty(continue_expr.ty) {
                  let old_value = self.builder.createLoad(
                    self.alloca_type(continue_expr.ty),
                    slot,
                  )
                  let _ = self.builder.createStore(value, slot)
                  self.drop_value(continue_expr.ty, old_value)
                } else {
                  let _ = self.builder.createStore(value, slot)
                }
              }
              let step_end = self.builder.getInsertBlock()
              if step_end.getTerminator() is None {
                let _ = self.builder.createBr(cond_bb)
              }
            }
            None => ()
          }
          match (else_opt, nobreak_bb) {
            (None, None) => {
              self.builder.setInsertPoint(merge_bb)
              self.iter_cursor_cleanup(cursor)
              None
            }
            (Some(else_expr), Some(nobreak_block)) => {
              self.builder.setInsertPoint(nobreak_block)
              let else_val = self.lower_expr(
                else_expr, loop_env, loop_mut, loops,
              )
              let else_end = self.builder.getInsertBlock()
              let else_reaches = else_end.getTerminator() is None
              if else_reaches {
                let _ = self.builder.createBr(merge_bb)
              }
              let joined = self.join_break_merge(
                merge_bb,
                expr.ty,
                break_vals,
                else_end,
                else_val,
                else_reaches,
              )
              if self.builder.getInsertBlock() == merge_bb {
                self.iter_cursor_cleanup(cursor)
              }
              joined
            }
            _ =>
              raise FrontendError(
                "internal lowering error: for x in ... Iter nobreak mismatch",
              )
          }
        }
        _ => {
          // Index-walk path. The loop variable(s) are bound from
          // the element at the current index (borrowed; reads
          // incref their own copies, like the old Array path).
          let array_ptr = self.lower_as_value(
            iterable, env, mut_env, loops, "for x in ... iterable",
          )
          let index_ptr = self.builder.createAlloca(
            self.i32_ty,
            name=self.fresh_name("for_idx"),
          )
          let _ = self.builder.createStore(
            (self.ctx.getConstInt32(0) : &@IR.Value),
            index_ptr,
          )
          let (base_ptr, start_value, length_value) = match iterable.ty {
            ResStringView => {
              let buf = self.builder.createLoad(
                self.ptr_ty,
                self.view_field_ptr(array_ptr, 0, self.ptr_ty),
              )
              let start = self.builder.createLoad(
                self.i32_ty,
                self.view_field_ptr(array_ptr, 1, self.i32_ty),
              )
              let end = self.builder.createLoad(
                self.i32_ty,
                self.view_field_ptr(array_ptr, 2, self.i32_ty),
              )
              let len = self.builder.createSub(end, start)
              (buf, start, len)
            }
            ResArrayView(_) | ResMutArrayView(_) | ResBytesView => {
              let buf = self.builder.createLoad(
                self.ptr_ty,
                self.view_field_ptr(array_ptr, 0, self.ptr_ty),
              )
              let start = self.builder.createLoad(
                self.i32_ty,
                self.view_field_ptr(array_ptr, 1, self.i32_ty),
              )
              let len = self.builder.createLoad(
                self.i32_ty,
                self.view_field_ptr(array_ptr, 2, self.i32_ty),
              )
              (buf, start, len)
            }
            ResArray(_) =>
              // The shell's `buf` payload is the backing array;
              // `len` is the shell's length field.
              (
                self.array_buf_ptr(array_ptr),
                (self.ctx.getConstInt32(0) : &@IR.Value),
                self.array_len_value(array_ptr),
              )
            ResFixedArray(_)
            | ResReadOnlyArray(_)
            | ResUninitializedArray(_)
            | ResBytes
            | ResString => {
              let len = self.builder.createLoad(
                self.i32_ty,
                self.header_meta_ptr(array_ptr),
              )
              (array_ptr, (self.ctx.getConstInt32(0) : &@IR.Value), len)
            }
            other =>
              raise FrontendError(
                "internal lowering error: for x in ... iterable has unsupported type \{res_name(other)}",
              )
          }
          let cond_bb = self.add_block(func, "for_each_array_cond")
          let _ = self.builder.createBr(cond_bb)
          self.builder.setInsertPoint(cond_bb)
          let current = self.builder.createLoad(self.i32_ty, index_ptr)
          let in_range = self.builder.createICmpSLT(current, length_value)
          let cond_end = self.builder.getInsertBlock()
          if cond_end.getTerminator() is None {
            let _ = self.builder.createCondBr(
              in_range,
              body_bb,
              match nobreak_bb {
                Some(bb) => bb
                None => merge_bb
              },
            )
          }
          self.builder.setInsertPoint(body_bb)
          let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
          let backing_index = if res_eq(iterable.ty, ResStringView) ||
            iterable.ty is ResArrayView(_) ||
            iterable.ty is ResMutArrayView(_) ||
            res_eq(iterable.ty, ResBytesView) {
            self.builder.createAdd(start_value, index_value)
          } else {
            index_value
          }
          // Bind the loop variable(s): single = element, dual =
          // (window-relative index, element).
          let element = match iterable.ty {
            ResBytes | ResBytesView => {
              let byte = self.builder.createLoad(
                (self.ctx.getInt8Ty() : &@IR.Type),
                self.element_ptr(
                  base_ptr,
                  (self.ctx.getInt8Ty() : &@IR.Type),
                  backing_index,
                ),
              )
              self.builder.createZExt(byte, (self.i32_ty : &@IR.IntegerType))
            }
            ResString | ResStringView => {
              let unit = self.builder.createLoad(
                (self.i16_ty : &@IR.Type),
                self.element_ptr(
                  base_ptr,
                  (self.i16_ty : &@IR.Type),
                  backing_index,
                ),
              )
              self.zero_extend_i16(unit)
            }
            ResArray(ResStruct(name)) => {
              // Kind-3 inline storage: copy the struct payload out
              // of the array slot into a fresh struct object
              // (incref'ing reference fields for the new owner),
              // mirroring `TEIndexGet` for struct arrays.
              let payload_ty = self.struct_payload_type(name)
              let slot_ptr = self.element_ptr(
                base_ptr,
                (payload_ty : &@IR.Type),
                backing_index,
              )
              let fresh = self.call_runtime_ptr("mb_regular_make_raw", [
                (self.ctx.getConstInt32(self.layout_id_of(name)) : &@IR.Value),
                (
                  self.ctx.getConstInt32(
                    self.builder
                    .getInsertFunction()
                    .getModule()
                    .getDataLayout()
                    .getTypeAllocSize((payload_ty : &@IR.Type)),
                  ) : &@IR.Value),
              ])
              let fields = match self.struct_fields.get(name) {
                Some(fields) => fields
                None =>
                  raise FrontendError(
                    "internal lowering error: unknown struct '\{name}'",
                  )
              }
              let mut field_index = 0
              for field in fields {
                let field_res = self.res_of_decl_ty(field.ty)
                let loaded_field = self.builder.createLoad(
                  self.value_type(field_res),
                  self.struct_field_ptr(slot_ptr, payload_ty, field_index),
                )
                self.incref(field_res, loaded_field)
                let _ = self.builder.createStore(
                  loaded_field,
                  self.struct_field_ptr(fresh, payload_ty, field_index),
                )
                field_index = field_index + 1
              }
              fresh
            }
            _ => {
              let elem_ty = match iterable.ty {
                ResArray(elem)
                | ResFixedArray(elem)
                | ResArrayView(elem)
                | ResMutArrayView(elem)
                | ResReadOnlyArray(elem)
                | ResUninitializedArray(elem) => elem
                _ =>
                  raise FrontendError(
                    "internal lowering error: for x in ... element type missing",
                  )
              }
              let elem_ir = self.elem_type(elem_ty)
              let elem_ptr = self.element_ptr(base_ptr, elem_ir, backing_index)
              self.builder.createLoad(elem_ir, elem_ptr)
            }
          }
          if names.length() == 1 {
            body_env.set(names[0], (element : &@IR.Value))
          } else {
            // Dual binder: the index value is the window-relative
            // counter (the same `index_value` used for the walk).
            body_env.set(names[0], (index_value : &@IR.Value))
            body_env.set(names[1], (element : &@IR.Value))
          }
          let _ = self.lower_expr(body, body_env, body_mut, body_loops)
          let body_end = self.builder.getInsertBlock()
          if body_end.getTerminator() is None {
            let _ = self.builder.createBr(step_bb)
          }
          self.builder.setInsertPoint(step_bb)
          let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
          let incremented = self.builder.createAdd(
            next_value,
            (self.ctx.getConstInt32(1) : &@IR.Value),
          )
          let _ = self.builder.createStore(incremented, index_ptr)
          for (name, continue_expr) in continue_block {
            let value = self.lower_as_value(
              continue_expr, body_env, body_mut, body_loops, "for x in ... continue",
            )
            let slot = match body_mut.get(name) {
              Some(slot) => slot
              None =>
                raise FrontendError(
                  "internal lowering error: for x in ... continue '\{name}' has no init slot",
                )
            }
            if is_counted_ty(continue_expr.ty) {
              let old_value = self.builder.createLoad(
                self.alloca_type(continue_expr.ty),
                slot,
              )
              let _ = self.builder.createStore(value, slot)
              self.drop_value(continue_expr.ty, old_value)
            } else {
              let _ = self.builder.createStore(value, slot)
            }
          }
          let step_end = self.builder.getInsertBlock()
          if step_end.getTerminator() is None {
            let _ = self.builder.createBr(cond_bb)
          }
          match (else_opt, nobreak_bb) {
            (None, None) => {
              self.builder.setInsertPoint(merge_bb)
              self.drop_value(iterable.ty, array_ptr)
              None
            }
            (Some(else_expr), Some(nobreak_block)) => {
              self.builder.setInsertPoint(nobreak_block)
              let else_val = self.lower_expr(
                else_expr, loop_env, loop_mut, loops,
              )
              let else_end = self.builder.getInsertBlock()
              let else_reaches = else_end.getTerminator() is None
              if else_reaches {
                let _ = self.builder.createBr(merge_bb)
              }
              let joined = self.join_break_merge(
                merge_bb,
                expr.ty,
                break_vals,
                else_end,
                else_val,
                else_reaches,
              )
              if self.builder.getInsertBlock() == merge_bb {
                self.drop_value(iterable.ty, array_ptr)
              }
              joined
            }
            _ =>
              raise FrontendError(
                "internal lowering error: for x in ... nobreak mismatch",
              )
          }
        }
      }
      result
    }
    TELetMut(name, rhs, body) =>
      match rhs.ty {
        // A `let mut` Iter binding owns a persistent cursor like a
        // plain `let` (typecheck rejects reassignment), so it
        // lowers through the same cursor path; only the body scope
        // differs (the binding stays in `mut_env` for typecheck,
        // but lowering keeps it out of the slot `mut_env` so
        // `TEVar` never materializes the cursor as a value).
        ResIter(_) =>
          self.lower_let_iter_mut(name, rhs, body, env, mut_env, loops)
        _ => self.lower_let_mut_value(name, rhs, body, env, mut_env, loops)
      }
    TEAssign(name, rhs, aug_op) => {
      let ptr = match mut_env.get(name) {
        Some(ptr) => ptr
        None =>
          raise FrontendError(
            "internal lowering error: assignment to unbound mutable '\{name}'",
          )
      }
      match aug_op {
        None => {
          let value = self.lower_as_value(
            rhs, env, mut_env, loops, "assigned value",
          )
          let old_value : &@IR.Value? = if is_counted_ty(rhs.ty) {
            Some(self.builder.createLoad(self.alloca_type(rhs.ty), ptr))
          } else {
            None
          }
          let _ = self.builder.createStore(value, ptr)
          match old_value {
            Some(old) => self.drop_value(rhs.ty, old)
            None => ()
          }
        }
        Some(op) => {
          let current = self.builder.createLoad(self.alloca_type(rhs.ty), ptr)
          let rhs_value = self.lower_as_value(
            rhs, env, mut_env, loops, "augmented assigned value",
          )
          let result = if is_float_ty(rhs.ty) {
            self.lower_float_binop(op, current, rhs_value, rhs.ty)
          } else {
            self.lower_integer_binop(op, current, rhs_value, rhs.ty)
          }
          let _ = self.builder.createStore(result, ptr)
        }
      }
      None
    }
    TEClosure(params, ret_ty, body, captures) => {
      let parent = self.builder.getInsertFunction()
      Some(
        self.lower_closure(
          params,
          ret_ty,
          body,
          captures,
          env,
          mut_env,
          loops,
          parent.getName().unwrap(),
        ),
      )
    }
    TECallExpr(callee, args) =>
      self.call_closure_value(callee, args, env, mut_env, loops)
    TEEffectCall(effect, op, args, ret) =>
      self.lower_effect_call(effect, op, args, ret, env, mut_env, loops)
    TEHandle(body, effect, clauses) =>
      self.lower_handle(body, effect, clauses, env, mut_env, loops)
    TETry(body, cases) => self.lower_try(body, cases, env, mut_env, loops)
    TERaise(value) => self.lower_raise(value, env, mut_env, loops)
    TEResume(value_opt) => self.lower_resume(value_opt, env, mut_env, loops)
  }
}

///|
/// Closure-environment layout: a heap struct whose field 0 is the
/// implementation function pointer and whose remaining fields hold
/// captured values (immutable captures by value, mutable captures by
/// `ptr` to their alloca). The struct is allocated with the headed
/// runtime `mb_regular_make_raw` (INDEXED layout) and filled by
/// GEP + store,
/// mirroring MiniMoonbit's `closure_codegen`; the header makes the
/// environment reference counted, so a discarded closure frees its
/// environment and every counted capture. This is the only place a
/// function pointer is stored; calls go through `createCallPtr`.
fn Lowerer::closure_struct_type(
  self : Lowerer,
  captures : Array[(String, Ty, Bool)],
) -> @IR.StructType raise {
  let fields : Array[&@IR.Type] = [(self.ptr_ty : &@IR.Type)]
  for capture in captures {
    let (_, capture_ty, mutable) = capture
    if mutable {
      fields.push((self.ptr_ty : &@IR.Type))
    } else {
      match capture_ty {
        TyInt | TyUInt | TyInt16 | TyUInt16 | TyByte | TyChar =>
          fields.push((self.i32_ty : &@IR.Type))
        TyInt64 | TyUInt64 => fields.push((self.i64_ty : &@IR.Type))
        TyFloat => fields.push((self.f32_ty : &@IR.Type))
        TyDouble => fields.push((self.f64_ty : &@IR.Type))
        TyBool => fields.push((self.i1_ty : &@IR.Type))
        TyUnit => fields.push((self.ptr_ty : &@IR.Type))
        TyArray(_)
        | TyFixedArray(_)
        | TyArrayView(_)
        | TyMutArrayView(_)
        | TyMap(_, _)
        | TySet(_)
        | TyString
        | TyBytes
        | TyBytesView
        | TyStringView
        | TyV128
        | TyReadOnlyArray(_)
        | TyUninitializedArray(_)
        | TyFn(_, _)
        | TyStruct(_)
        | TyEnum(_)
        | TyTuple(_)
        | TyError
        | TySourceLoc
        | TyAny
        | TyObject(_)
        | TyNamed(_)
        | TyNamedArgs(_, _) => fields.push((self.ptr_ty : &@IR.Type))
        TyVar(name) =>
          raise FrontendError(
            "internal lowering error: closure captures uninstantiated type parameter '\{name}'",
          )
        TyIter(_) =>
          raise FrontendError(
            "internal lowering error: Iter type reached lowering as a value type",
          )
      }
    }
  }
  self.ctx.getStructType(fields)
}

///|
/// Register a closure capture signature, returning its layout
/// table word offset. Distinct signatures (capture types +
/// mutability, in order) share one offset; `lower_layout_table`
/// records the counted captures once per offset in the static
/// `moonbit_layout_table`. Offsets start after the static
/// layouts assigned in `lower_program` and advance by each new
/// environment's entry length (`2 + counted captures`).
fn Lowerer::closure_layout_id(
  self : Lowerer,
  captures : Array[(String, Ty, Bool)],
  struct_ty : @IR.StructType,
) -> Int32 raise {
  let mut key = ""
  for capture in captures {
    let (_, capture_ty, mutable) = capture
    key = key +
      (if mutable { "m:" } else { "v:" }) +
      res_name(ty_to_res(capture_ty)) +
      ";"
  }
  match self.closure_layouts.get(key) {
    Some((id, _, _)) => id
    None => {
      let counted : Array[(Int32, ResTy)] = []
      let mut index = 1
      for capture in captures {
        let (_, capture_ty, mutable) = capture
        // Immutable counted captures are owned by the environment;
        // mutable captures hold a heap-cell pointer, which is also
        // counted (the environment's drop decrefs the cell).
        if mutable || is_counted_ty(ty_to_res(capture_ty)) {
          counted.push((index, ty_to_res(capture_ty)))
        }
        index = index + 1
      }
      let id = self.next_closure_layout_id
      self.next_closure_layout_id = id + counted.length() + 2
      self.closure_layouts.set(key, (id, struct_ty, counted))
      id
    }
  }
}

///|
/// Payload type of a `let mut` heap cell: one field holding the
/// binding's value, in the same IR shape `alloca_type` used for the
/// old stack slot. `Bool` is widened to `i32` so the cell's alloc
/// size is at least 4 bytes (the layout's `size_in_word` would
/// otherwise round to 0); the load/store paths still use
/// `alloca_type` (`i1`), which reads/writes the low byte.
fn Lowerer::cell_payload_type(
  self : Lowerer,
  ty : ResTy,
) -> @IR.StructType raise {
  match ty {
    ResBool => self.ctx.getStructType([(self.i32_ty : &@IR.Type)])
    _ => self.ctx.getStructType([(self.alloca_type(ty) : &@IR.Type)])
  }
}

///|
/// Word offset of the layout entry for cells of type `ty`, allocating
/// one on first use. Counted values register field 0 as a child so
/// `moonbit_drop_object` releases the contained reference when the
/// cell's last owner drops it. Keyed `"cell:<ty>"` in
/// `closure_layouts`, sharing the offset allocator with closure
/// environments (entries are emitted by `lower_layout_table`).
fn Lowerer::cell_layout_id(self : Lowerer, ty : ResTy) -> Int32 raise {
  let key = "cell:" + res_name(ty)
  match self.closure_layouts.get(key) {
    Some((id, _, _)) => id
    None => {
      let counted : Array[(Int32, ResTy)] = if is_counted_ty(ty) {
        [(0, ty)]
      } else {
        []
      }
      let id = self.next_closure_layout_id
      self.next_closure_layout_id = id + counted.length() + 2
      self.closure_layouts.set(key, (id, self.cell_payload_type(ty), counted))
      id
    }
  }
}

///|
fn Lowerer::lower_closure(
  self : Lowerer,
  params : Array[(String, Ty)],
  ret_ty : Ty,
  body : TypedExpr,
  captures : Array[(String, Ty, Bool)],
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
  parent_func_name : String,
) -> &@IR.Value raise {
  let struct_ty = self.closure_struct_type(captures)
  let module_ = self.builder.getInsertFunction().getModule()
  // `__closure_` (not `$closure_`): GAS on aarch64 treats `$` as an
  // operand delimiter, so `adrp x3, _f$closure_c_1@PAGE` fails to assemble.
  let func_name = parent_func_name + "__closure_" + self.fresh_name("c")
  let param_ir_types : Array[&@IR.Type] = [(self.ptr_ty : &@IR.Type)]
  for pair in params {
    let (_, param_ty) = pair
    param_ir_types.push(self.param_type_for_ty(param_ty))
  }
  let function_type = self.ctx.getFunctionType(
    self.return_type_for_ty(ret_ty),
    param_ir_types,
  )
  let closure_func = module_.addFunction(function_type, func_name)
  let layout_id = self.closure_layout_id(captures, struct_ty)
  let size_value = (
    self.ctx.getConstInt32(
      module_.getDataLayout().getTypeAllocSize((struct_ty : &@IR.Type)),
    ) : &@IR.Value)
  let env_ptr = self.call_runtime_ptr("mb_regular_make_raw", [
    (self.ctx.getConstInt32(layout_id) : &@IR.Value),
    size_value,
  ])
  let zero = (self.ctx.getConstInt32(0) : &@IR.Value)
  let fn_ptr_slot = self.builder.createGEP(env_ptr, (struct_ty : &@IR.Type), [
    zero, zero,
  ])
  let _ = self.builder.createStore((closure_func : &@IR.Value), fn_ptr_slot)
  let mut field_index = 1
  for capture in captures {
    let (capture_name, _, mutable) = capture
    let field_ptr = self.builder.createGEP(env_ptr, (struct_ty : &@IR.Type), [
      zero,
      (self.ctx.getConstInt32(field_index) : &@IR.Value),
    ])
    if mutable {
      // The cell pointer, not a stack alloca: `let mut` bindings
      // live in heap cells, so the environment stays valid after
      // the parent returns. The environment takes its own counted
      // reference to the cell; the binding's scope keeps its own.
      let cell = match mut_env.get(capture_name) {
        Some(ptr) => ptr
        None =>
          raise FrontendError(
            "internal lowering error: mutable capture '\{capture_name}' has no cell",
          )
      }
      self.incref(ResFn([], ResUnit), cell)
      let _ = self.builder.createStore((cell : &@IR.Value), field_ptr)
    } else {
      let value = match env.get(capture_name) {
        Some(v) => v
        None =>
          raise FrontendError(
            "internal lowering error: captured variable '\{capture_name}' is unbound",
          )
      }
      // The environment object takes its own counted reference; the
      // captured binding keeps its own.
      self.incref(ty_to_res(capture.1), value)
      let _ = self.builder.createStore(value, field_ptr)
    }
    field_index = field_index + 1
  }
  // Lower the implementation body in a fresh entry block, with the
  // environment pointer as argument 0 and captures restored. The
  // builder's insert point is saved and restored so the caller
  // continues in its own block.
  let saved_scopes = self.drop_scopes
  self.drop_scopes = []
  let saved_handles = self.handle_frames
  self.handle_frames = []
  let saved_trys = self.try_handlers
  self.try_handlers = []
  let caller_block = self.builder.getInsertBlock()
  let entry = closure_func.addBasicBlock(name="entry")
  self.builder.setInsertPoint(entry)
  let closure_env = match closure_func.getArg(0) {
    Some(arg) => arg
    None =>
      raise FrontendError(
        "internal lowering error: closure function has no environment argument",
      )
  }
  let body_env : Map[String, &@IR.Value] = Map([])
  let body_mut : Map[String, &@IR.Value] = Map([])
  let mut arg_index = 1
  for pair in params {
    let (param_name, param_ty) = pair
    let arg = match closure_func.getArg(arg_index) {
      Some(a) => a
      None =>
        raise FrontendError(
          "internal lowering error: missing closure argument \{arg_index} of '\{func_name}'",
        )
    }
    let _ = arg.setName(param_name)
    match param_ty {
      TyUnit => body_env.set(param_name, self.unit_value())
      TyInt
      | TyInt64
      | TyUInt
      | TyUInt64
      | TyInt16
      | TyUInt16
      | TyByte
      | TyChar
      | TyFloat
      | TyDouble
      | TyBool
      | TyArray(_)
      | TyFixedArray(_)
      | TyArrayView(_)
      | TyMutArrayView(_)
      | TyMap(_, _)
      | TySet(_)
      | TyString
      | TyBytes
      | TyBytesView
      | TyStringView
      | TyV128
      | TyReadOnlyArray(_)
      | TyUninitializedArray(_)
      | TyFn(_, _)
      | TyStruct(_)
      | TyEnum(_)
      | TyTuple(_)
      | TyError
      | TySourceLoc
      | TyAny
      | TyObject(_) => body_env.set(param_name, (arg : &@IR.Value))
      TyNamed(name) =>
        raise FrontendError(
          "internal lowering error: closure parameter has unresolved named type '\{name}'",
        )
      TyNamedArgs(name, _) =>
        raise FrontendError(
          "internal lowering error: closure parameter has unresolved generic named type '\{name}'",
        )
      TyVar(name) =>
        raise FrontendError(
          "internal lowering error: closure parameter has uninstantiated type parameter '\{name}'",
        )
      TyIter(_) =>
        raise FrontendError(
          "internal lowering error: Iter type reached lowering as a value type",
        )
    }
    arg_index = arg_index + 1
  }
  let mut capture_index = 1
  for capture in captures {
    let (capture_name, capture_ty, mutable) = capture
    let field_ptr = self.builder.createGEP(
      (closure_env : &@IR.Value),
      (struct_ty : &@IR.Type),
      [zero, (self.ctx.getConstInt32(capture_index) : &@IR.Value)],
    )
    if mutable {
      let slot = self.builder.createLoad(self.ptr_ty, field_ptr)
      body_mut.set(capture_name, (slot : &@IR.Value))
    } else {
      match capture_ty {
        TyInt | TyUInt | TyInt16 | TyUInt16 | TyByte | TyChar =>
          body_env.set(
            capture_name,
            self.builder.createLoad(self.i32_ty, field_ptr),
          )
        TyInt64 | TyUInt64 =>
          body_env.set(
            capture_name,
            self.builder.createLoad(self.i64_ty, field_ptr),
          )
        TyFloat =>
          body_env.set(
            capture_name,
            self.builder.createLoad(self.f32_ty, field_ptr),
          )
        TyDouble =>
          body_env.set(
            capture_name,
            self.builder.createLoad(self.f64_ty, field_ptr),
          )
        TyBool =>
          body_env.set(
            capture_name,
            self.builder.createLoad(self.i1_ty, field_ptr),
          )
        TyUnit => body_env.set(capture_name, self.unit_value())
        TyArray(_)
        | TyFixedArray(_)
        | TyArrayView(_)
        | TyMutArrayView(_)
        | TyMap(_, _)
        | TySet(_)
        | TyString
        | TyBytes
        | TyBytesView
        | TyStringView
        | TyV128
        | TyReadOnlyArray(_)
        | TyUninitializedArray(_)
        | TyFn(_, _)
        | TyStruct(_)
        | TyEnum(_)
        | TyTuple(_)
        | TyError
        | TySourceLoc
        | TyAny
        | TyObject(_)
        | TyNamed(_)
        | TyNamedArgs(_, _) => {
          let value = self.builder.createLoad(self.ptr_ty, field_ptr)
          body_env.set(capture_name, (value : &@IR.Value))
        }
        TyVar(name) =>
          raise FrontendError(
            "internal lowering error: closure capture has uninstantiated type parameter '\{name}'",
          )
        TyIter(_) =>
          raise FrontendError(
            "internal lowering error: Iter type reached lowering as a value type",
          )
      }
    }
    capture_index = capture_index + 1
  }
  // Counted captures are borrowed from the environment object for the
  // duration of the call; `env` reads incref their own copies, and
  // the environment's own references are released when the last
  // reference to the environment drops (via `moonbit_decref` and
  // the environment's layout entry), not by the closure body itself.
  // Counted parameters arrive owned (the call site transferred them);
  // they are dropped when the closure returns, mirroring
  // `lower_function`'s parameter scope. `TEReturn` inside the body
  // unwinds this scope.
  let param_scope : Array[OwnedBinding] = []
  for pair in params {
    let (param_name, param_ty) = pair
    if is_counted_ty(ty_to_res(param_ty)) {
      match body_env.get(param_name) {
        Some(value) =>
          param_scope.push({
            ty: ty_to_res(param_ty),
            value: Some(value),
            slot: None,
            cursor: None,
          })
        None => ()
      }
    }
  }
  let depth_before = self.drop_scopes.length()
  self.drop_scopes.push(param_scope)
  let body_value = self.lower_expr(body, body_env, body_mut, [])
  if !self.block_terminated() {
    self.drop_scope(param_scope)
    if self.drop_scopes.length() > depth_before {
      let _ = self.pop_scope()
    }
  }
  // The environment's counted capture references are owned by the
  // environment object itself; `moonbit_drop_object` releases them
  // when the environment's refcount reaches zero, so the closure
  // body does not decref them here (the old fall-through decref
  // double-counted the environment's own reference).
  if !self.block_terminated() {
    match ret_ty {
      TyUnit => {
        let _ = self.builder.createRetVoid()
      }
      TyInt
      | TyInt64
      | TyUInt
      | TyUInt64
      | TyInt16
      | TyUInt16
      | TyByte
      | TyChar
      | TyFloat
      | TyDouble
      | TyBool
      | TyArray(_)
      | TyFixedArray(_)
      | TyArrayView(_)
      | TyMutArrayView(_)
      | TyMap(_, _)
      | TySet(_)
      | TyString
      | TyBytes
      | TyBytesView
      | TyStringView
      | TyV128
      | TyReadOnlyArray(_)
      | TyUninitializedArray(_)
      | TyFn(_, _)
      | TyStruct(_)
      | TyEnum(_)
      | TyTuple(_)
      | TyError
      | TySourceLoc
      | TyAny
      | TyObject(_) => {
        let value = match body_value {
          Some(v) => v
          None =>
            raise FrontendError(
              "internal lowering error: closure '\{func_name}' produced no return value",
            )
        }
        let _ = self.builder.createRet(self.materialize_float_return(value))
      }
      TyNamed(name) =>
        raise FrontendError(
          "internal lowering error: closure return type is unresolved named type '\{name}'",
        )
      TyNamedArgs(name, _) =>
        raise FrontendError(
          "internal lowering error: closure return type is unresolved generic named type '\{name}'",
        )
      TyVar(name) =>
        raise FrontendError(
          "internal lowering error: closure return type has uninstantiated type parameter '\{name}'",
        )
      TyIter(_) =>
        raise FrontendError(
          "internal lowering error: Iter type reached lowering as a value type",
        )
    }
  }
  self.drop_scopes = saved_scopes
  self.handle_frames = saved_handles
  self.try_handlers = saved_trys
  self.builder.setInsertPoint(caller_block)
  (env_ptr : &@IR.Value)
}

///|
/// Call a function value: load the function pointer from field 0 of
/// the closure object and invoke it with the environment pointer as
/// the first argument.
fn Lowerer::call_closure_value(
  self : Lowerer,
  callee : TypedExpr,
  args : Array[TypedExpr],
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let closure_ptr = self.lower_as_value(
    callee, env, mut_env, loops, "closure callee",
  )
  let (param_tys, ret_res) = match callee.ty {
    ResFn(params, ret) => (params, ret)
    _ =>
      raise FrontendError(
        "internal lowering error: call through a value of type \{res_name(callee.ty)}",
      )
  }
  let arg_values : Array[&@IR.Value] = [closure_ptr]
  for arg in args {
    match arg.ty {
      ResUnit => {
        let _ = self.lower_expr(arg, env, mut_env, loops)
        arg_values.push(self.unit_value())
      }
      ResInt
      | ResInt64
      | ResUInt
      | ResUInt64
      | ResInt16
      | ResUInt16
      | ResByte
      | ResChar
      | ResFloat
      | ResDouble
      | ResBool
      | ResArray(_)
      | ResFixedArray(_)
      | ResUninitializedArray(_)
      | ResArrayView(_)
      | ResMutArrayView(_)
      | ResMap(_, _)
      | ResSet(_)
      | ResString
      | ResBytes
      | ResBytesView
      | ResStringView
      | ResV128
      | ResReadOnlyArray(_)
      | ResFn(_, _)
      | ResStruct(_)
      | ResEnum(_)
      | ResTuple(_)
      | ResError
      | ResSourceLoc
      | ResAny
      | ResObject(_) =>
        // Fresh owned references transfer to the closure, which drops
        // them via its parameter scope.
        arg_values.push(
          self.lower_as_value(arg, env, mut_env, loops, "closure call argument"),
        )
      ResNever =>
        raise FrontendError(
          "internal lowering error: closure call argument never returns",
        )
      ResIter(_) =>
        raise FrontendError(
          "internal lowering error: Iter value reached lowering as a materialized value",
        )
    }
  }
  let ir_param_types : Array[&@IR.Type] = [(self.ptr_ty : &@IR.Type)]
  for param_ty in param_tys {
    ir_param_types.push(self.value_type(param_ty))
  }
  let function_type = self.ctx.getFunctionType(
    match ret_res {
      ResUnit => (self.void_ty : &@IR.Type)
      other => self.value_type(other)
    },
    ir_param_types,
  )
  let fn_ptr_slot = self.builder.createGEP(
    closure_ptr,
    (self.ctx.getStructType([(self.ptr_ty : &@IR.Type)]) : &@IR.Type),
    [
      (self.ctx.getConstInt32(0) : &@IR.Value),
      (self.ctx.getConstInt32(0) : &@IR.Value),
    ],
  )
  let fn_ptr = self.builder.createLoad(self.ptr_ty, fn_ptr_slot)
  let call = self.builder.createCallPtr(
    (fn_ptr : &@IR.Value),
    function_type,
    arg_values,
  )
  // `lower_as_value` on the callee took a fresh owned reference
  // (the binding's copy is kept by its own scope); release it now
  // that the call has returned. Without this every closure call
  // leaks one reference, leaving the environment stuck above zero.
  if !self.block_terminated() {
    self.drop_value(callee.ty, closure_ptr)
  }
  match ret_res {
    ResUnit => None
    _ => Some((call : &@IR.Value))
  }
}

///|
fn Lowerer::lower_function(self : Lowerer, func : TypedFunc) -> Unit raise {
  self.drop_scopes = []
  self.iter_bindings = []
  self.handle_frames = []
  self.try_handlers = []
  let llvm_func = match self.funcs.get(func.name) {
    Some(llvm_func) => llvm_func
    None =>
      raise FrontendError(
        "internal lowering error: missing function signature '\{func.name}'",
      )
  }
  let entry = llvm_func.addBasicBlock(name="entry")
  self.builder.setInsertPoint(entry)
  let env : Map[String, &@IR.Value] = Map([])
  let mut index = 0
  for pair in func.params {
    let (param_name, param_ty) = pair
    let arg = match llvm_func.getArg(index) {
      Some(arg) => arg
      None =>
        raise FrontendError(
          "internal lowering error: missing argument \{index} of '\{func.name}'",
        )
    }
    let _ = arg.setName(param_name)
    match param_ty {
      TyUnit => env.set(param_name, self.unit_value())
      TyInt
      | TyInt64
      | TyUInt
      | TyUInt64
      | TyInt16
      | TyUInt16
      | TyByte
      | TyChar
      | TyFloat
      | TyDouble
      | TyBool
      | TyArray(_)
      | TyFixedArray(_)
      | TyArrayView(_)
      | TyMutArrayView(_)
      | TyMap(_, _)
      | TySet(_)
      | TyString
      | TyBytes
      | TyBytesView
      | TyStringView
      | TyV128
      | TyReadOnlyArray(_)
      | TyUninitializedArray(_)
      | TyFn(_, _)
      | TyStruct(_)
      | TyEnum(_)
      | TyTuple(_)
      | TyError
      | TySourceLoc
      | TyAny
      | TyObject(_) => env.set(param_name, (arg : &@IR.Value))
      TyNamed(name) =>
        raise FrontendError(
          "internal lowering error: parameter '\{param_name}' of '\{func.name}' has unresolved named type '\{name}'",
        )
      TyNamedArgs(name, _) =>
        raise FrontendError(
          "internal lowering error: parameter '\{param_name}' of '\{func.name}' has unresolved generic named type '\{name}'",
        )
      TyVar(name) =>
        raise FrontendError(
          "internal lowering error: parameter '\{param_name}' of '\{func.name}' has uninstantiated type parameter '\{name}'",
        )
      TyIter(_) =>
        raise FrontendError(
          "internal lowering error: Iter type reached lowering as a value type",
        )
    }
    index = index + 1
  }
  // Counted parameters arrive owned (the call site incref'd them);
  // they are dropped when the function returns. `TEReturn` unwinds
  // this scope; the fall-through path drops it before the implicit
  // return below.
  let param_scope : Array[OwnedBinding] = []
  for pair in func.params {
    let (param_name, param_ty) = pair
    if is_counted_ty(ty_to_res(param_ty)) {
      match env.get(param_name) {
        Some(value) =>
          param_scope.push({
            ty: ty_to_res(param_ty),
            value: Some(value),
            slot: None,
            cursor: None,
          })
        None => ()
      }
    }
  }
  let depth_before = self.drop_scopes.length()
  self.drop_scopes.push(param_scope)
  // A `raise`-declared function installs a `raise_exit` handler for
  // its whole body: `raise` / fallible `parse_*` / nested raising
  // calls store the payload in the global `raise` channel and branch
  // here, returning a dummy value; the caller's flag check then
  // routes the payload to the nearest `try`. The normal fall-through
  // path clears the flag first so a stale raise from an earlier call
  // cannot leak into this function's return.
  let raise_exit_bb = match func.err_ty {
    Some(_) => {
      let exit_bb = self.add_block(llvm_func, "raise_exit")
      self.try_handlers.push({
        payload_slot: (
          self.ctx.getConstPointerNull((self.ptr_ty : &@IR.Type)) : &@IR.Value),
        catch_bb: exit_bb,
        raise_exit: true,
      })
      Some(exit_bb)
    }
    None => None
  }
  // A `declare fn` stub has no body: the fall-through path below
  // emits the default return for `func.ret` (Unit -> `ret void`,
  // anything else -> zero value), matching the stub's registered
  // signature. A stub with an error type still installs the
  // `raise_exit` handler above; the exit block is filled by the
  // same `match raise_exit_bb` below.
  // A `#intrinsic` chain-root declaration (e.g.
  // `%stringview.code_unit_iter`) is never called as a value:
  // consumers build the cursor from its synthesized body directly
  // (see `iter_intrinsic_body`), so its definition is a dummy null
  // return for the declared `ptr` signature.
  let body_value : &@IR.Value? = match func.body {
    Some(body) if func.intrinsic is Some(_) && is_iter_chain_root(body) => None
    Some(body) => self.lower_expr(body, env, Map([]), [])
    None => None
  }
  match raise_exit_bb {
    Some(exit_bb) => {
      let _ = self.try_handlers.pop()
      let body_end = self.builder.getInsertBlock()
      let body_reaches = body_end.getTerminator() is None
      if body_reaches {
        let _ = self.builder.createStore(
          (self.ctx.getConstInt32(0) : &@IR.Value),
          (self.raise_flag_var() : &@IR.Value),
        )
      }
      // Lower the exit block now: the body may already have branched
      // to it from deep inside loops/handles, so it must be filled
      // before the fall-through return below moves the insert point.
      self.builder.setInsertPoint(exit_bb)
      match func.ret {
        TyUnit => {
          let _ = self.builder.createRetVoid()
        }
        _ => {
          let _ = self.builder.createRet(self.zero_value_for(func.ret))
        }
      }
      // Resume in the body's last block for the fall-through path.
      self.builder.setInsertPoint(body_end)
    }
    None => ()
  }
  if !self.block_terminated() {
    self.drop_scope(param_scope)
    if self.drop_scopes.length() > depth_before {
      let _ = self.pop_scope()
    }
    match func.ret {
      TyUnit => {
        let _ = self.builder.createRetVoid()
      }
      TyInt
      | TyInt64
      | TyUInt
      | TyUInt64
      | TyInt16
      | TyUInt16
      | TyByte
      | TyChar
      | TyFloat
      | TyDouble
      | TyBool
      | TyArray(_)
      | TyFixedArray(_)
      | TyArrayView(_)
      | TyMutArrayView(_)
      | TyMap(_, _)
      | TySet(_)
      | TyString
      | TyBytes
      | TyBytesView
      | TyStringView
      | TyV128
      | TyReadOnlyArray(_)
      | TyUninitializedArray(_)
      | TyFn(_, _)
      | TyStruct(_)
      | TyEnum(_)
      | TyTuple(_)
      | TyError
      | TySourceLoc
      | TyAny
      | TyObject(_) =>
        match body_value {
          Some(value) => {
            let _ = self.builder.createRet(self.materialize_float_return(value))
          }
          // A `declare fn` stub has no body; emit the zero value
          // for its declared return type.
          None => {
            let _ = self.builder.createRet(self.zero_value_for(func.ret))
          }
        }
      TyNamed(name) =>
        raise FrontendError(
          "internal lowering error: function '\{func.name}' has unresolved named return type '\{name}'",
        )
      TyNamedArgs(name, _) =>
        raise FrontendError(
          "internal lowering error: function '\{func.name}' has unresolved generic named return type '\{name}'",
        )
      TyVar(name) =>
        raise FrontendError(
          "internal lowering error: return type of '\{func.name}' has uninstantiated type parameter '\{name}'",
        )
      TyIter(_) => {
        // A `#intrinsic` chain-root declaration is never called as
        // a value (consumers build the cursor from its body), so
        // emit a dummy null return for its declared ptr signature.
        let _ = self.builder.createRet(
          (self.ctx.getConstPointerNull((self.ptr_ty : &@IR.Type)) : &@IR.Value),
        )
      }
    }
  }
}

///|
/// Equality test for `assert_eq` operands of scalar type `ty`
/// (typecheck guarantees both operands share it and it is one of
/// the scalar types `is_assert_scalar` admits). `String` uses the
/// runtime code-unit comparison; floats use `FCmpOEQ`; everything
/// else compares on the widened integer container, mirroring the
/// `==` lowering in `TEBin`.
fn Lowerer::lower_assert_equal(
  self : Lowerer,
  ty : ResTy,
  lhs_value : &@IR.Value,
  rhs_value : &@IR.Value,
) -> &@IR.Value raise {
  match ty {
    ResString => {
      let cmp = self.call_runtime("mb_string_compare", [lhs_value, rhs_value])
      self.builder.createICmpEQ(
        self.builder.createSExt(cmp, (self.i64_ty : &@IR.IntegerType)),
        (self.ctx.getConstInt64(0) : &@IR.Value),
      )
    }
    ResFloat | ResDouble => self.builder.createFCmpOEQ(lhs_value, rhs_value)
    _ => {
      let cmp_lhs = lhs_value
      let cmp_rhs = rhs_value
      self.builder.createICmpEQ(cmp_lhs, cmp_rhs)
    }
  }
}

///|
/// Generate `mb_init_top_lets()`: evaluate each degraded top-level
/// `let`'s initializer once, in dependency order (typecheck sorted
/// them), and store the result into its global slot. The entry
/// point mirrors core's eager initialization of reachable top-level
/// `let`s before `main` (verified against `moon 0.1.20261126`):
/// initializers run even for `let`s only read by other initializers,
/// and each runs exactly once. Unlike core, the subset initializes
/// *every* degraded `let`, including ones no function reads (core
/// dead-code-eliminates those, suppressing their side effects).
/// Reads of a `let` from an initializer or a function body load the
/// slot (see `TEVar` in `lower_expr`); assignments are rejected by
/// typecheck, so the slot is written only here. The driver calls
/// `mb_init_top_lets()` after `mb_init_layouts_entry()` and before
/// any user function. Initializers may call user functions and read
/// folded constants and earlier `let`s; they may not `return` or
/// `raise` (no enclosing function context), which typecheck's
/// empty-environment check enforces indirectly.
fn Lowerer::lower_top_lets(
  self : Lowerer,
  module_ : @IR.Module,
  top_lets : Array[TopLet],
) -> Unit raise {
  let void_ty : &@IR.Type = (self.void_ty : &@IR.Type)
  let fn_ty = self.ctx.getFunctionType(void_ty, [])
  let init_fn = module_.addFunction(fn_ty, "mb_init_top_lets")
  let entry = init_fn.addBasicBlock(name="entry")
  self.builder.setInsertPoint(entry)
  self.drop_scopes = []
  self.handle_frames = []
  self.try_handlers = []
  for top_let in top_lets {
    let value = match self.lower_expr(top_let.init, Map([]), Map([]), []) {
      Some(v) => v
      None =>
        raise FrontendError(
          "internal lowering error: initializer of top-level let '\{top_let.name}' produced no value",
        )
    }
    let global = match self.top_let_globals.get(top_let.name) {
      Some(global) => global
      None =>
        raise FrontendError(
          "internal lowering error: missing global for top-level let '\{top_let.name}'",
        )
    }
    let _ = self.builder.createStore(value, (global : &@IR.Value))
  }
  if !self.block_terminated() {
    let _ = self.builder.createRetVoid()
  }
}

///|
/// Generate `test_main()`: the `moon test` entry point for the
/// subset. For each `mbtest_<index>` function in `program.funcs`
/// (in source order — `check_program` appends them after the plain
/// functions), print the test's name (or `test <index>` when the
/// test is unnamed) and call it. A failed assertion traps via
/// `mb_abort` after the name has been printed, so the C driver
/// reports which test failed. With no tests the function is a
/// no-op. Emitted only by the `compile_test_main*` entry points.
fn Lowerer::lower_test_main(
  self : Lowerer,
  module_ : @IR.Module,
  program : TypedProgram,
) -> Unit raise {
  let void_ty : &@IR.Type = (self.void_ty : &@IR.Type)
  let fn_ty = self.ctx.getFunctionType(void_ty, [])
  let main_fn = module_.addFunction(fn_ty, "test_main")
  let entry = main_fn.addBasicBlock(name="entry")
  self.builder.setInsertPoint(entry)
  self.drop_scopes = []
  self.handle_frames = []
  self.try_handlers = []
  let mut index = 0
  for test_decl in program.tests {
    let label_units = match test_decl.name {
      Some(units) => units
      None => decode_unnamed_test_label(index)
    }
    let label = self.lower_test_label(label_units)
    let _ = self.call_runtime("mb_println_string", [label])
    let callee = match self.funcs.get("mbtest_" + index.to_string()) {
      Some(func) => func
      None =>
        raise FrontendError(
          "internal lowering error: missing test function '\{index}'",
        )
    }
    let _ = self.builder.createCall(callee, [])
    index = index + 1
  }
  if !self.block_terminated() {
    let _ = self.builder.createRetVoid()
  }
}

///|
/// UTF-16 code units of the fallback label for an unnamed test:
/// `test <index>`.
fn decode_unnamed_test_label(index : Int32) -> Array[Int32] {
  let prefix = [116, 101, 115, 116, 32]
  let digits : Array[Int32] = []
  let mut value = index
  if value == 0 {
    digits.push(48)
  } else {
    let rev : Array[Int32] = []
    while value > 0 {
      rev.push(48 + value % 10)
      value = value / 10
    }
    let mut i = rev.length() - 1
    while i >= 0 {
      digits.push(rev[i])
      i = i - 1
    }
  }
  prefix + digits
}

///|
/// Allocate a fresh `String` object holding `units` (the same
/// representation as `TEStringLit`), for printing a test label
/// from `test_main`.
fn Lowerer::lower_test_label(
  self : Lowerer,
  units : Array[Int32],
) -> &@IR.Value raise {
  let len_value = (self.ctx.getConstInt32(units.length()) : &@IR.Value)
  let ptr = self.call_runtime_ptr("moonbit_make_string_raw", [len_value])
  let i16_as_type = (self.i16_ty : &@IR.Type)
  for i, unit in units {
    let index_value = (self.ctx.getConstInt32(i) : &@IR.Value)
    let elem_ptr = self.element_ptr(ptr, i16_as_type, index_value)
    let _ = self.builder.createStore(
      (self.ctx.getConstInt16(Int16::from_int(unit)) : &@IR.Value),
      elem_ptr,
    )
  }
  ptr
}

///|
fn lower_program(
  program : TypedProgram,
  emit_test_main : Bool,
) -> @IR.Module raise {
  let ctx = @IR.Context::new()
  let module_ = ctx.addModule("frontend")
  let builder = ctx.createBuilder()
  let i32_ty = ctx.getInt32Ty()
  let i64_ty = ctx.getInt64Ty()
  let i1_ty = ctx.getInt1Ty()
  let i16_ty = ctx.getInt16Ty()
  let f32_ty = ctx.getFloatTy()
  let f64_ty = ctx.getDoubleTy()
  let ptr_ty = ctx.getPtrTy()
  let void_ty = ctx.getVoidTy()
  let funcs : Map[String, @IR.Function] = Map([])
  let runtime_funcs : Map[String, @IR.Function] = Map([])
  let lowerer : Lowerer = {
    ctx,
    builder,
    i32_ty,
    i64_ty,
    i1_ty,
    i16_ty,
    f32_ty,
    f64_ty,
    ptr_ty,
    void_ty,
    funcs,
    runtime_funcs,
    block_counter: 0,
    handler_stack: None,
    raise_flag: None,
    raise_msg: None,
    top_let_globals: Map([]),
    effect_ids: Map([]),
    drop_scopes: [],
    iter_bindings: [],
    handle_frames: [],
    try_handlers: [],
    raising_funcs: Map([]),
    func_bodies: Map([]),
    struct_fields: Map([]),
    enum_variants: Map([]),
    layout_ids: Map([]),
    layout_variant_offsets: Map([]),
    closure_layouts: Map([]),
    next_closure_layout_id: 0,
  }
  // Runtime declarations (no basic blocks): MoonMIR treats them as
  // external symbols. Definitions live in the runtime submodule
  // (`moonbit-native-runtime/runtime.c` / `runtime_core.c`) and the
  // frontend-only `runtime/mb_helpers.c`; see
  // `object-model-design.md` for the header layout.
  let ptr_as_type : &@IR.Type = (ptr_ty : &@IR.Type)
  let i32_as_type : &@IR.Type = (i32_ty : &@IR.Type)
  let i64_as_type : &@IR.Type = (i64_ty : &@IR.Type)
  let f32_as_type : &@IR.Type = (f32_ty : &@IR.Type)
  let f64_as_type : &@IR.Type = (f64_ty : &@IR.Type)
  let runtime_decls : Array[(String, &@IR.Type, Array[&@IR.Type])] = [
    ("moonbit_make_int32_array_raw", ptr_as_type, [i32_as_type]),
    ("moonbit_make_ref_array_raw", ptr_as_type, [i32_as_type]),
    ("moonbit_make_string_raw", ptr_as_type, [i32_as_type]),
    ("moonbit_add_string", ptr_as_type, [ptr_as_type, ptr_as_type]),
    ("mb_string_compare", i32_as_type, [ptr_as_type, ptr_as_type]),
    ("moonbit_make_bytes_raw", ptr_as_type, [i32_as_type]),
    ("moonbit_malloc", ptr_as_type, [i64_as_type]),
    ("moonbit_deferred_free", (void_ty : &@IR.Type), [ptr_as_type]),
    ("mb_regular_make_raw", ptr_as_type, [i32_as_type, i32_as_type]),
    (
      "mb_ref_valtype_array_make_raw",
      ptr_as_type,
      [i32_as_type, i32_as_type, i32_as_type],
    ),
    ("mb_abort", (void_ty : &@IR.Type), []),
    ("moonbit_panic", (void_ty : &@IR.Type), []),
    ("moonbit_is_unique_ptr", i32_as_type, [ptr_as_type]),
    ("moonbit_incref", (void_ty : &@IR.Type), [ptr_as_type]),
    ("moonbit_decref", (void_ty : &@IR.Type), [ptr_as_type]),
    ("mb_init_layouts", (void_ty : &@IR.Type), [ptr_as_type]),
    ("moonbit_flush_cycles", (void_ty : &@IR.Type), []),
    // Core-compatibility extern C entry points (runtime/mb_helpers.c).
    ("mb_print_string", (void_ty : &@IR.Type), [ptr_as_type]),
    ("mb_println_string", (void_ty : &@IR.Type), [ptr_as_type]),
    ("mb_eprintln_string", (void_ty : &@IR.Type), [ptr_as_type]),
    ("mb_int_to_string", ptr_as_type, [i32_as_type]),
    ("mb_int64_to_string", ptr_as_type, [i64_as_type]),
    ("mb_uint_to_string", ptr_as_type, [i32_as_type]),
    ("mb_uint64_to_string", ptr_as_type, [i64_as_type]),
    ("mb_int_to_string_radix", ptr_as_type, [i32_as_type, i32_as_type]),
    ("mb_int64_to_string_radix", ptr_as_type, [i64_as_type, i32_as_type]),
    ("mb_uint_to_string_radix", ptr_as_type, [i32_as_type, i32_as_type]),
    ("mb_uint64_to_string_radix", ptr_as_type, [i64_as_type, i32_as_type]),
    ("mb_bool_to_string", ptr_as_type, [i32_as_type]),
    ("mb_parse_int", i32_as_type, [ptr_as_type]),
    ("mb_parse_int64", i64_as_type, [ptr_as_type]),
    ("mb_parse_uint", i32_as_type, [ptr_as_type]),
    ("mb_parse_uint64", i64_as_type, [ptr_as_type]),
    ("mb_parse_double", f64_as_type, [ptr_as_type]),
    ("mb_parse_int_try", i32_as_type, [ptr_as_type, ptr_as_type]),
    ("mb_parse_int64_try", i32_as_type, [ptr_as_type, ptr_as_type]),
    ("mb_parse_uint_try", i32_as_type, [ptr_as_type, ptr_as_type]),
    ("mb_parse_uint64_try", i32_as_type, [ptr_as_type, ptr_as_type]),
    ("mb_parse_double_try", i32_as_type, [ptr_as_type, ptr_as_type]),
    ("mb_parse_error", ptr_as_type, []),
    // Environment / file-system subset: vendored
    // `moonbit_rt_get_env_var` (returns a UTF-8 Bytes value and an
    // `exists` flag) plus the synchronous `mb_fs_*` layer in
    // `runtime/mb_helpers.c`.
    ("moonbit_rt_get_env_var", ptr_as_type, [ptr_as_type, ptr_as_type]),
    (
      "moonbit_rt_set_env_var",
      (void_ty : &@IR.Type),
      [ptr_as_type, ptr_as_type],
    ),
    ("moonbit_rt_unset_env_var", (void_ty : &@IR.Type), [ptr_as_type]),
    ("mb_string_from_bytes", ptr_as_type, [ptr_as_type]),
    ("mb_bytes_from_string", ptr_as_type, [ptr_as_type]),
    ("mb_fs_read_file", i32_as_type, [ptr_as_type, ptr_as_type]),
    ("mb_fs_write_file", i32_as_type, [ptr_as_type, ptr_as_type]),
    ("mb_fs_exists", i32_as_type, [ptr_as_type]),
    ("mb_fmod32", f32_as_type, [f32_as_type, f32_as_type]),
    ("mb_fmod64", f64_as_type, [f64_as_type, f64_as_type]),
    ("mb_float_to_string", ptr_as_type, [f32_as_type]),
    ("mb_double_to_string", ptr_as_type, [f64_as_type]),
    ("moonbit_make_float_array_raw", ptr_as_type, [i32_as_type]),
    ("moonbit_make_double_array_raw", ptr_as_type, [i32_as_type]),
    ("mb_array_push_float", ptr_as_type, [ptr_as_type, f32_as_type]),
    ("mb_array_push_double", ptr_as_type, [ptr_as_type, f64_as_type]),
    ("mb_array_append_float", ptr_as_type, [ptr_as_type, ptr_as_type]),
    ("mb_array_append_double", ptr_as_type, [ptr_as_type, ptr_as_type]),
    ("mb_udiv32", i32_as_type, [i32_as_type, i32_as_type]),
    ("mb_urem32", i32_as_type, [i32_as_type, i32_as_type]),
    ("mb_udiv64", i64_as_type, [i64_as_type, i64_as_type]),
    ("mb_urem64", i64_as_type, [i64_as_type, i64_as_type]),
    ("moonbit_make_int64_array_raw", ptr_as_type, [i32_as_type]),
    (
      "mb_array_push_inplace",
      (void_ty : &@IR.Type),
      [ptr_as_type, ptr_as_type, i32_as_type, i32_as_type],
    ),
    (
      "mb_array_append_inplace",
      (void_ty : &@IR.Type),
      [ptr_as_type, ptr_as_type, i32_as_type, i32_as_type],
    ),
    ("mb_array_push_int", ptr_as_type, [ptr_as_type, i32_as_type]),
    ("mb_array_push_int64", ptr_as_type, [ptr_as_type, i64_as_type]),
    ("mb_array_push_bool", ptr_as_type, [ptr_as_type, i32_as_type]),
    ("mb_array_push_ref", ptr_as_type, [ptr_as_type, ptr_as_type]),
    ("mb_array_append_int", ptr_as_type, [ptr_as_type, ptr_as_type]),
    ("mb_array_append_int64", ptr_as_type, [ptr_as_type, ptr_as_type]),
    ("mb_array_append_bool", ptr_as_type, [ptr_as_type, ptr_as_type]),
    ("mb_array_append_ref", ptr_as_type, [ptr_as_type, ptr_as_type]),
    (
      "mb_string_range_equal",
      (i1_ty : &@IR.Type),
      [ptr_as_type, i32_as_type, ptr_as_type, i32_as_type, i32_as_type],
    ),
    (
      "mb_bytes_range_equal",
      (i1_ty : &@IR.Type),
      [ptr_as_type, i32_as_type, ptr_as_type, i32_as_type, i32_as_type],
    ),
    ("mb_bytes_read_16le", i32_as_type, [ptr_as_type, i32_as_type]),
    ("mb_bytes_read_16be", i32_as_type, [ptr_as_type, i32_as_type]),
    ("mb_bytes_read_32le", i32_as_type, [ptr_as_type, i32_as_type]),
    ("mb_bytes_read_32be", i32_as_type, [ptr_as_type, i32_as_type]),
    ("mb_bytes_read_64le", i64_as_type, [ptr_as_type, i32_as_type]),
    ("mb_bytes_read_64be", i64_as_type, [ptr_as_type, i32_as_type]),
    (
      "mb_bytes_write_16le",
      (void_ty : &@IR.Type),
      [ptr_as_type, i32_as_type, i32_as_type],
    ),
    (
      "mb_bytes_write_16be",
      (void_ty : &@IR.Type),
      [ptr_as_type, i32_as_type, i32_as_type],
    ),
    (
      "mb_bytes_write_32le",
      (void_ty : &@IR.Type),
      [ptr_as_type, i32_as_type, i32_as_type],
    ),
    (
      "mb_bytes_write_32be",
      (void_ty : &@IR.Type),
      [ptr_as_type, i32_as_type, i32_as_type],
    ),
    (
      "mb_bytes_write_64le",
      (void_ty : &@IR.Type),
      [ptr_as_type, i32_as_type, i64_as_type],
    ),
    (
      "mb_bytes_write_64be",
      (void_ty : &@IR.Type),
      [ptr_as_type, i32_as_type, i64_as_type],
    ),
    ("mb_fixedarray_read_16le", i32_as_type, [ptr_as_type, i32_as_type]),
    ("mb_fixedarray_read_16be", i32_as_type, [ptr_as_type, i32_as_type]),
    ("mb_fixedarray_read_32le", i32_as_type, [ptr_as_type, i32_as_type]),
    ("mb_fixedarray_read_32be", i32_as_type, [ptr_as_type, i32_as_type]),
    ("mb_fixedarray_read_64le", i64_as_type, [ptr_as_type, i32_as_type]),
    ("mb_fixedarray_read_64be", i64_as_type, [ptr_as_type, i32_as_type]),
    (
      "mb_fixedarray_write_16le",
      (void_ty : &@IR.Type),
      [ptr_as_type, i32_as_type, i32_as_type],
    ),
    (
      "mb_fixedarray_write_16be",
      (void_ty : &@IR.Type),
      [ptr_as_type, i32_as_type, i32_as_type],
    ),
    (
      "mb_fixedarray_write_32le",
      (void_ty : &@IR.Type),
      [ptr_as_type, i32_as_type, i32_as_type],
    ),
    (
      "mb_fixedarray_write_32be",
      (void_ty : &@IR.Type),
      [ptr_as_type, i32_as_type, i32_as_type],
    ),
    (
      "mb_fixedarray_write_64le",
      (void_ty : &@IR.Type),
      [ptr_as_type, i32_as_type, i64_as_type],
    ),
    (
      "mb_fixedarray_write_64be",
      (void_ty : &@IR.Type),
      [ptr_as_type, i32_as_type, i64_as_type],
    ),
    (
      "mb_string_substring",
      ptr_as_type,
      [ptr_as_type, i32_as_type, i32_as_type],
    ),
    ("mb_string_index_of", i32_as_type, [ptr_as_type, ptr_as_type]),
    ("mb_string_split", ptr_as_type, [ptr_as_type, ptr_as_type, ptr_as_type]),
    ("mb_string_trim", ptr_as_type, [ptr_as_type, ptr_as_type, i32_as_type]),
    ("mb_string_case_fold", ptr_as_type, [ptr_as_type, i32_as_type]),
    (
      "mb_regular_make_raw_tagged",
      ptr_as_type,
      [i32_as_type, i32_as_type, i32_as_type],
    ),
    // Inline `= "%name"` primitive helpers (see `lower_prim`):
    // leading/trailing-zero counts and popcount (the submodule's
    // `moonbit_clz*` family is not exported), sqrt, and Bytes
    // equality. Returns follow the argument widths (i32 helpers
    // return i32, i64 helpers i64).
    ("mb_clz32", i32_as_type, [i32_as_type]),
    ("mb_clz64", i32_as_type, [i64_as_type]),
    ("mb_ctz32", i32_as_type, [i32_as_type]),
    ("mb_ctz64", i32_as_type, [i64_as_type]),
    ("mb_popcnt32", i32_as_type, [i32_as_type]),
    ("mb_popcnt64", i32_as_type, [i64_as_type]),
    ("mb_sqrt64", f64_as_type, [f64_as_type]),
    ("mb_floor64", f64_as_type, [f64_as_type]),
    // Batch-2 v128 float unary ops (MoonLLVM has no ceil/floor/
    // nearest/trunc/sqrt IR builders for either width; f32x4
    // needs its own sqrt/floor). `nearest` is round-half-to-even.
    ("mb_sqrt32", f32_as_type, [f32_as_type]),
    ("mb_floor32", f32_as_type, [f32_as_type]),
    ("mb_ceil32", f32_as_type, [f32_as_type]),
    ("mb_ceil64", f64_as_type, [f64_as_type]),
    ("mb_trunc32", f32_as_type, [f32_as_type]),
    ("mb_trunc64", f64_as_type, [f64_as_type]),
    ("mb_nearest32", f32_as_type, [f32_as_type]),
    ("mb_nearest64", f64_as_type, [f64_as_type]),
    ("mb_string_char_length", i32_as_type, [ptr_as_type]),
    ("mb_string_unsafe_char_at", i32_as_type, [ptr_as_type, i32_as_type]),
    ("mb_bytes_equal", (i1_ty : &@IR.Type), [ptr_as_type, ptr_as_type]),
    ("mb_f64_to_u64", i64_as_type, [f64_as_type]),
  ]
  for (name, return_type, param_types) in runtime_decls {
    let function_type = ctx.getFunctionType(return_type, param_types)
    let llvm_func = module_.addFunction(function_type, name)
    runtime_funcs.set(name, llvm_func)
  }
  for decl in program.structs {
    lowerer.struct_fields.set(decl.name, decl.fields)
  }
  for decl in program.enums {
    lowerer.enum_variants.set(decl.name, decl.variants)
  }
  for func in program.funcs {
    let param_types : Array[&@IR.Type] = []
    for pair in func.params {
      let (_, param_ty) = pair
      param_types.push(lowerer.param_type_for_ty(param_ty))
    }
    let return_type = lowerer.return_type_for_ty(func.ret)
    let function_type = ctx.getFunctionType(return_type, param_types)
    // Synthesized intrinsic names are `Receiver::method` spellings
    // (e.g. `Array::length`); LLVM symbol names must be plain
    // identifiers, so map `::` to `__` like every other mangling
    // in the frontend (`alias__name`, `instance_key`).
    let symbol_name = func.name.replace(old="::", new="__")
    let llvm_func = module_.addFunction(function_type, symbol_name)
    funcs.set(func.name, llvm_func)
    lowerer.func_bodies.set(func.name, func)
    match func.err_ty {
      Some(_) => lowerer.raising_funcs.set(func.name, true)
      None => ()
    }
  }
  // Effect handler stack: a single global pointer to the head of the
  // handler-frame linked list. It is initialised to null and managed
  // by `lower_handle` / `lower_effect_call`.
  let stack_gv = module_.addGlobalVariable(
    ptr_as_type,
    "__mb_handler_stack",
    initializer=(ctx.getConstPointerNull(ptr_as_type) : &@IR.Constant),
    linkage=Internal,
  )
  lowerer.handler_stack = Some(stack_gv)
  // `raise` channel: a single-threaded global flag + payload slot
  // shared by `raise`-declared functions and their callers (see the
  // `Lowerer.raise_flag` field comment). Initialised to 0 / null.
  let raise_flag_gv = module_.addGlobalVariable(
    i32_as_type,
    "__mb_raise_flag",
    initializer=(ctx.getConstInt32(0) : &@IR.Constant),
    linkage=Internal,
  )
  let raise_msg_gv = module_.addGlobalVariable(
    ptr_as_type,
    "__mb_raise_msg",
    initializer=(ctx.getConstPointerNull(ptr_as_type) : &@IR.Constant),
    linkage=Internal,
  )
  lowerer.raise_flag = Some(raise_flag_gv)
  lowerer.raise_msg = Some(raise_msg_gv)
  // Effect ids are assigned in declaration order; the frontend keeps
  // the same order in `program.effects`.
  let mut effect_index = 0
  for effect in program.effects {
    lowerer.effect_ids.set(effect.name, effect_index)
    effect_index = effect_index + 1
  }
  // Assign layout table word offsets in declaration order
  // (structs first, then enums), before any function is lowered.
  // The official runtime indexes the flattened `moonbit_layout_table`
  // by the header's layout index directly (`Moonbit_header_layout`),
  // so every id stamped by `mb_regular_make_raw` /
  // `mb_regular_make_raw_tagged` must be the word offset of the
  // entry in the flattened table `lower_layout_table` emits, not an
  // entry ordinal: each entry occupies `2 + counted_child_count`
  // words. Offsets accumulate in exactly the order
  // `lower_layout_table` records entries (structs, enum variants,
  // tuples, views, containers); closure environments continue
  // after the last static entry.
  let mut layout_offset = 0
  // Word length of a flattened entry: `[size_in_word; child_count;
  // tagged_child...]`.
  let entry_words = fn(children : Array[Int32]) -> Int32 {
    children.length() + 2
  }
  for decl in program.structs {
    lowerer.layout_ids.set(decl.name, layout_offset)
    let child_idx : Array[Int32] = []
    let mut index = 0
    for field in decl.fields {
      if is_counted_ty(lowerer.res_of_decl_ty(field.ty)) {
        child_idx.push(index)
      }
      index = index + 1
    }
    layout_offset = layout_offset + entry_words(child_idx)
  }
  for decl in program.enums {
    let variant_offsets : Array[Int32] = []
    for variant in decl.variants {
      variant_offsets.push(layout_offset)
      let child_idx : Array[Int32] = []
      let mut index = 0
      for arg_ty in variant.args {
        if is_counted_ty(lowerer.res_of_decl_ty(arg_ty)) {
          child_idx.push(index)
        }
        index = index + 1
      }
      layout_offset = layout_offset + entry_words(child_idx)
    }
    if variant_offsets.length() == 0 {
      // A zero-variant enum still needs a base offset so
      // `layout_id_of` resolves; no entry is ever emitted for it.
      variant_offsets.push(layout_offset)
    }
    lowerer.layout_ids.set(decl.name, variant_offsets[0])
    lowerer.layout_variant_offsets.set(decl.name, variant_offsets)
  }
  // Tuple shapes (collected in `check_program`) get one entry each,
  // in first-seen order, after the named declarations.
  for tuple_ty in program.tuple_types {
    match tuple_ty {
      ResTuple(elems) => {
        lowerer.layout_ids.set(tuple_key(elems), layout_offset)
        let child_idx : Array[Int32] = []
        let mut index = 0
        for elem in elems {
          if is_counted_ty(elem) {
            child_idx.push(index)
          }
          index = index + 1
        }
        layout_offset = layout_offset + entry_words(child_idx)
      }
      _ => ()
    }
  }
  // The built-in view types each get one entry after the user
  // declarations (the layout only knows the `buf` child).
  for key in ["ArrayView", "MutArrayView", "BytesView", "StringView"] {
    lowerer.layout_ids.set(key, layout_offset)
    layout_offset = layout_offset + entry_words([0])
  }
  lowerer.layout_ids.set("V128", layout_offset)
  layout_offset = layout_offset + entry_words([])
  // The `Array` shell (`{ buf, len }`) gets one entry too: only the
  // `buf` child is counted. A single layout suffices for every
  // element type because `buf` is always a heap payload pointer.
  // It is assigned before the container entries to match the
  // emission order in `lower_layout_table` (structs, enums,
  // tuples, views, V128, Array, containers).
  lowerer.layout_ids.set("Array", layout_offset)
  // Publish the offset as a generated zero-argument getter so C
  // drivers that hand-build Array shells (frontend/c/main.c) stamp
  // the same layout id `make_array_shell` uses. A function, not a
  // global: the backends only emit `.global` for functions, so a
  // data global would stay local and unlinkable from C.
  let getter_ty = ctx.getFunctionType(i32_ty, [])
  let getter = module_.addFunction(getter_ty, "mb_array_layout_offset")
  let getter_entry = getter.addBasicBlock(name="entry")
  lowerer.builder.setInsertPoint(getter_entry)
  let _ = lowerer.builder.createRet(ctx.getConstInt32(layout_offset))
  layout_offset = layout_offset + entry_words([0])
  // `HashMap[K, V]` / `HashSet[T]` instantiations (collected in
  // `check_program`) get one entry each, in first-seen order,
  // after the `Array` entry.
  for container_ty in program.container_types {
    match container_ty {
      ResMap(key, value) => {
        lowerer.layout_ids.set(map_key(key, value), layout_offset)
        layout_offset = layout_offset + entry_words([0, 1])
      }
      ResSet(elem) => {
        lowerer.layout_ids.set(set_key(elem), layout_offset)
        layout_offset = layout_offset + entry_words([0])
      }
      _ => ()
    }
  }
  // Closure environment entries start after the last static entry.
  lowerer.next_closure_layout_id = layout_offset
  // Degraded top-level `let`s: one zero-initialized global variable
  // per declaration, initialized once by `mb_init_top_lets()` in
  // dependency order (typecheck already sorted them). The slots are
  // created before any function is lowered so function bodies can
  // load them; the initializer function is emitted after the
  // function signatures exist so it may call user functions.
  for top_let in program.top_lets {
    let global_name = "__mb_top_let_" + top_let.name
    let global = module_.addGlobalVariable(
      lowerer.value_type(top_let.ty),
      global_name,
      linkage=Internal,
    )
    lowerer.top_let_globals.set(top_let.name, global)
  }
  // Always emitted (a no-op when there are no degraded `let`s) so
  // C drivers can call it unconditionally, as `test_main.c` does
  // before `test_main()`.
  lowerer.lower_top_lets(module_, program.top_lets)
  for func in program.funcs {
    lowerer.lower_function(func)
  }
  if emit_test_main {
    lowerer.lower_test_main(module_, program)
  }
  lowerer.lower_layout_table(
    module_,
    program.structs,
    program.enums,
    program.tuple_types,
    program.container_types,
  )
  module_
}

///|
/// Generate the official runtime's static `moonbit_layout_table`:
/// a single flattened `[size_in_word; child_count; tagged_child...]`
/// entry per layout, where each tagged child is
/// `(payload_word_offset << 1) | is_venum` (always 0 here: struct /
/// enum / tuple / view / container / closure-environment payloads
/// hold direct heap references, never embedded value enums). An
/// entry is placed at the word offset encoded in the header `meta`
/// as `(INDEXED << 30) | (offset << 8) | tag` (see
/// `mb_regular_make_raw` in `runtime/mb_helpers.c`): the official
/// runtime indexes the flattened array by that offset directly, so
/// offsets are precomputed in `lower_program` /
/// `closure_layout_id` and must match the emission order here.
/// The acceptance drivers call the generated
/// `mb_init_layouts_entry()` once before any allocation, which
/// installs the table in the official runtime. Runs after all
/// function bodies are lowered so `closure_layouts` is complete.
fn Lowerer::lower_layout_table(
  self : Lowerer,
  module_ : @IR.Module,
  structs : Array[SubStruct],
  enums : Array[SubEnum],
  tuple_types : Array[ResTy],
  container_types : Array[ResTy],
) -> Unit raise {
  let data_layout = module_.getDataLayout()
  let entries : Map[Int32, (Int32, Array[Int32])] = Map([])
  let record = fn(
    id : Int32,
    payload_ty : @IR.StructType,
    child_idx : Array[Int32],
  ) {
    let children : Array[Int32] = []
    for index in child_idx {
      children.push(
        (data_layout.getStructTypeOffset(payload_ty, index) / 4) << 1,
      )
    }
    entries.set(
      id,
      (data_layout.getTypeAllocSize((payload_ty : &@IR.Type)) / 4, children),
    )
  }
  for decl in structs {
    let child_idx : Array[Int32] = []
    let mut index = 0
    for field in decl.fields {
      if is_counted_ty(self.res_of_decl_ty(field.ty)) {
        child_idx.push(index)
      }
      index = index + 1
    }
    record(
      self.layout_id_of(decl.name),
      self.struct_payload_type(decl.name),
      child_idx,
    )
  }
  for decl in enums {
    let mut tag = 0
    for variant in decl.variants {
      let child_idx : Array[Int32] = []
      let mut index = 0
      for arg_ty in variant.args {
        if is_counted_ty(self.res_of_decl_ty(arg_ty)) {
          child_idx.push(index)
        }
        index = index + 1
      }
      record(
        self.layout_variant_offset(decl.name, tag),
        self.variant_payload_type(variant.args),
        child_idx,
      )
      tag = tag + 1
    }
  }
  for tuple_ty in tuple_types {
    match tuple_ty {
      ResTuple(elems) => {
        let child_idx : Array[Int32] = []
        let mut index = 0
        for elem in elems {
          if is_counted_ty(elem) {
            child_idx.push(index)
          }
          index = index + 1
        }
        record(
          self.tuple_layout_id_of(elems),
          self.tuple_payload_type(elems),
          child_idx,
        )
      }
      _ => ()
    }
  }
  for key in ["ArrayView", "MutArrayView", "BytesView", "StringView"] {
    record(self.layout_id_of(key), self.view_payload_type(), [0])
  }
  record(self.layout_id_of("V128"), self.v128_payload_type(), [])
  record(self.layout_id_of("Array"), self.array_shell_payload_type(), [0])
  for container_ty in container_types {
    match container_ty {
      ResMap(key_ty, value_ty) =>
        record(
          self.layout_id_of(map_key(key_ty, value_ty)),
          self.map_payload_type(),
          [0, 1],
        )
      ResSet(elem_ty) =>
        record(self.layout_id_of(set_key(elem_ty)), self.set_payload_type(), [0])
      _ => ()
    }
  }
  for key in self.closure_layouts.keys() {
    let (id, struct_ty, counted) = match self.closure_layouts.get(key) {
      Some(entry_) => entry_
      None =>
        raise FrontendError(
          "internal lowering error: missing closure layout '\{key}'",
        )
    }
    let child_idx : Array[Int32] = []
    for (index, _) in counted {
      child_idx.push(index)
    }
    record(id, struct_ty, child_idx)
  }
  // Flatten by word offset. Entries must be emitted in ascending
  // offset order and each at exactly its offset: the runtime
  // indexes the flattened array directly by the header's layout
  // index, so a single `0` word fills any gap between entries (a
  // header never points into a gap, but the total length must
  // cover the last entry). Offsets are unique by construction
  // (assigned in `lower_program` and `closure_layout_id`), so a
  // simple insertion sort over the keys is enough.
  let mut offsets : Array[Int32] = []
  for offset in entries.keys() {
    let mut insert_at = offsets.length()
    let mut j = 0
    while j < offsets.length() && offsets[j] < offset {
      j = j + 1
    }
    insert_at = j
    let rest : Array[Int32] = []
    let mut k = 0
    while k < insert_at {
      rest.push(offsets[k])
      k = k + 1
    }
    rest.push(offset)
    while k < offsets.length() {
      rest.push(offsets[k])
      k = k + 1
    }
    offsets = rest
  }
  let words : Array[Int32] = []
  let mut pos = 0
  for offset in offsets {
    while pos < offset {
      words.push(0)
      pos = pos + 1
    }
    let (size_in_word, children) = match entries.get(offset) {
      Some(entry_) => entry_
      None =>
        raise FrontendError(
          "internal lowering error: missing layout entry at word offset \{offset}",
        )
    }
    words.push(size_in_word)
    words.push(children.length())
    for child in children {
      words.push(child)
    }
    pos = offset + children.length() + 2
  }
  let array_ty = self.ctx.getArrayType(
    (self.i32_ty : &@IR.Type),
    words.length(),
  )
  let _ = module_.addGlobalVariable(
    (array_ty : &@IR.Type),
    "moonbit_layout_table_data",
    initializer=(self.ctx.getConstInt32Array(words) : &@IR.Constant),
    linkage=Internal,
  )
  let void_ty : &@IR.Type = (self.void_ty : &@IR.Type)
  let fn_ty = self.ctx.getFunctionType(void_ty, [])
  // Named distinctly from the runtime helper `mb_init_layouts`
  // (declared above via `runtime_decls`); this generated entry
  // function installs the table by calling that helper.
  let init_fn = module_.addFunction(fn_ty, "mb_init_layouts_entry")
  let entry = init_fn.addBasicBlock(name="entry")
  self.builder.setInsertPoint(entry)
  let _ = self.builder.createCall(self.runtime_func("mb_init_layouts"), [
    (module_.globals.get("moonbit_layout_table_data").unwrap() : &@IR.Value),
  ])
  let _ = self.builder.createRetVoid()
}

///|
/// `ResTy` of the key array of a `HashMap[K, V]`: `Array[K]`.
/// The key array is the container's length source.
fn map_keys_ty(key_ty : ResTy) -> ResTy {
  ResArray(key_ty)
}

///|
/// Push one value onto a container child array: `mb_array_push_int`
/// for `Int`/`UInt` (both are `i32` containers; `UInt` pushes its
/// zero-extended container value verbatim, the same storage `Array`
/// uses), `mb_array_push_ref` for `String` (ownership of the
/// caller's fresh owned reference transfers into the new array).
/// Returns the fresh owned array reference.
fn Lowerer::container_push(
  self : Lowerer,
  elem_ty : ResTy,
  array : &@IR.Value,
  value : &@IR.Value,
) -> &@IR.Value raise {
  match elem_ty {
    ResInt | ResUInt =>
      self.call_runtime_ptr("mb_array_push_int", [array, value])
    ResString => self.call_runtime_ptr("mb_array_push_ref", [array, value])
    _ =>
      raise FrontendError(
        "internal lowering error: container element type \{res_name(elem_ty)}",
      )
  }
}

///|
/// Allocate an empty child array of `elem_ty` (the `len = 0` form of
/// the array constructor the key/value element kinds use).
fn Lowerer::empty_container_array(
  self : Lowerer,
  elem_ty : ResTy,
) -> &@IR.Value raise {
  match elem_ty {
    ResString =>
      self.call_runtime_ptr("moonbit_make_ref_array_raw", [
        (self.ctx.getConstInt32(0) : &@IR.Value),
      ])
    ResInt | ResUInt =>
      self.call_runtime_ptr("moonbit_make_int32_array_raw", [
        (self.ctx.getConstInt32(0) : &@IR.Value),
      ])
    _ =>
      raise FrontendError(
        "internal lowering error: container element type \{res_name(elem_ty)}",
      )
  }
}

///|
/// Build a fresh `HashMap[K, V]` from the seed tuples. Each tuple
/// is lowered as a `TETupleLit` whose two fields are checked key and
/// value expressions; duplicate keys keep the last value (the seed
/// is replayed through the same upsert path as `m.set(k, v)`, so
/// the parallel arrays always stay consistent). The result is a
/// fresh owned reference.
fn Lowerer::lower_hashmap_new(
  self : Lowerer,
  elements : Array[TypedExpr],
  res : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let (key_ty, value_ty) = match res {
    ResMap(key, value) => (key, value)
    _ =>
      raise FrontendError(
        "internal lowering error: HashMap constructor with non-map type",
      )
  }
  let mut keys = self.empty_container_array(key_ty)
  let mut values = self.empty_container_array(value_ty)
  for element in elements {
    let (key_expr, value_expr) = match element.kind {
      TETupleLit([key_expr, value_expr]) => (key_expr, value_expr)
      _ =>
        raise FrontendError(
          "internal lowering error: HashMap seed is not a tuple",
        )
    }
    let key_value = self.lower_as_value(
      key_expr, env, mut_env, loops, "'HashMap(...)' seed key",
    )
    let value_value = self.lower_as_value(
      value_expr, env, mut_env, loops, "'HashMap(...)' seed value",
    )
    let slot = self.container_find(keys, key_ty, key_value)
    let func = self.builder.getInsertFunction()
    let hit_bb = self.add_block(func, "seed_hit")
    let miss_bb = self.add_block(func, "seed_miss")
    let merge_bb = self.add_block(func, "seed_merge")
    let _ = self.builder.createCondBr(
      self.container_index_is_found(slot),
      hit_bb,
      miss_bb,
    )
    self.builder.setInsertPoint(hit_bb)
    let old = self.builder.createLoad(
      self.elem_type(value_ty),
      self.element_ptr(values, self.elem_type(value_ty), slot),
    )
    let _ = self.builder.createStore(
      value_value,
      self.element_ptr(values, self.elem_type(value_ty), slot),
    )
    if is_ref_elem(value_ty) {
      self.drop_value(value_ty, old)
    }
    self.drop_value(key_ty, key_value)
    let hit_end = self.builder.getInsertBlock()
    if hit_end.getTerminator() is None {
      let _ = self.builder.createBr(merge_bb)
    }
    self.builder.setInsertPoint(miss_bb)
    keys = self.container_push(key_ty, keys, key_value)
    values = self.container_push(value_ty, values, value_value)
    let miss_end = self.builder.getInsertBlock()
    if miss_end.getTerminator() is None {
      let _ = self.builder.createBr(merge_bb)
    }
    self.builder.setInsertPoint(merge_bb)
  }
  let payload_ty = self.map_payload_type()
  let ptr = self.call_runtime_ptr("mb_regular_make_raw", [
    (
      self.ctx.getConstInt32(self.layout_id_of(map_key(key_ty, value_ty))) :
      &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((payload_ty : &@IR.Type)),
    ),
  ])
  let _ = self.builder.createStore(keys, self.map_field_ptr(ptr, 0))
  let _ = self.builder.createStore(values, self.map_field_ptr(ptr, 1))
  Some(ptr)
}

///|
/// Build a fresh `HashSet[T]` from the seed values, deduplicating
/// through the same membership scan as `s.insert(v)`. The result
/// is a fresh owned reference.
fn Lowerer::lower_hashset_new(
  self : Lowerer,
  elements : Array[TypedExpr],
  res : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match res {
    ResSet(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: HashSet constructor with non-set type",
      )
  }
  let mut elems = self.empty_container_array(elem_ty)
  for element in elements {
    let value = self.lower_as_value(
      element, env, mut_env, loops, "'HashSet(...)' seed element",
    )
    let slot = self.container_find(elems, elem_ty, value)
    let func = self.builder.getInsertFunction()
    let dup_bb = self.add_block(func, "seed_dup")
    let fresh_bb = self.add_block(func, "seed_fresh")
    let merge_bb = self.add_block(func, "seed_merge")
    let _ = self.builder.createCondBr(
      self.container_index_is_found(slot),
      dup_bb,
      fresh_bb,
    )
    self.builder.setInsertPoint(dup_bb)
    self.drop_value(elem_ty, value)
    let dup_end = self.builder.getInsertBlock()
    if dup_end.getTerminator() is None {
      let _ = self.builder.createBr(merge_bb)
    }
    self.builder.setInsertPoint(fresh_bb)
    elems = self.container_push(elem_ty, elems, value)
    let fresh_end = self.builder.getInsertBlock()
    if fresh_end.getTerminator() is None {
      let _ = self.builder.createBr(merge_bb)
    }
    self.builder.setInsertPoint(merge_bb)
  }
  let payload_ty = self.set_payload_type()
  let ptr = self.call_runtime_ptr("mb_regular_make_raw", [
    (self.ctx.getConstInt32(self.layout_id_of(set_key(elem_ty))) : &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((payload_ty : &@IR.Type)),
    ),
  ])
  let _ = self.builder.createStore(elems, self.set_field_ptr(ptr, 0))
  Some(ptr)
}

///|
/// Linear scan of a container child array `array` for `needle` of
/// type `elem_ty` (`Int`/`UInt`/`String`). Returns the matching
/// slot's index as a fresh `i32` value when found, or `-1` when
/// absent (test with `container_index_is_found`). The scan is
/// emitted inline at the current insertion point and jumps to a
/// merge block; callers must only use the returned value after this
/// call returns (all blocks of the scan dominate the merge block).
/// `needle` is borrowed: a `String` needle is incref'd before each
/// `mb_string_range_equal` call and the runtime's ownership
/// transfer releases it, so the caller keeps its own reference.
/// String candidates of a different length are a miss, not a
/// `range_equal` range error: the compare runs only on a length
/// match (see the `ResString` branch below).
fn Lowerer::container_find(
  self : Lowerer,
  array : &@IR.Value,
  elem_ty : ResTy,
  needle : &@IR.Value,
) -> &@IR.Value raise {
  let func = self.builder.getInsertFunction()
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(array),
  )
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("find_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "find_cond")
  let body_bb = self.add_block(func, "find_body")
  let hit_bb = self.add_block(func, "find_hit")
  let step_bb = self.add_block(func, "find_step")
  let miss_bb = self.add_block(func, "find_miss")
  let merge_bb = self.add_block(func, "find_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, miss_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let element = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.element_ptr(array, self.elem_type(elem_ty), index_value),
  )
  match elem_ty {
    ResInt | ResUInt => {
      let lhs = element
      let rhs = needle
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(
          self.builder.createICmpEQ(lhs, rhs),
          hit_bb,
          step_bb,
        )
      }
    }
    ResString => {
      let elem_len = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(element),
      )
      let needle_len = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(needle),
      )
      // `mb_string_range_equal` aborts when the compared range
      // exceeds either string, so a length mismatch is a miss
      // decided before the compare (no range error). The compare
      // itself runs in a dedicated block, branched to only on a
      // length match.
      let len_ok = self.builder.createICmpEQ(elem_len, needle_len)
      let cmp_bb = self.add_block(func, "find_cmp")
      let _ = self.builder.createCondBr(len_ok, cmp_bb, step_bb)
      self.builder.setInsertPoint(cmp_bb)
      self.incref(ResString, element)
      self.incref(ResString, needle)
      let same = self.call_runtime("mb_string_range_equal", [
        element,
        (self.ctx.getConstInt32(0) : &@IR.Value),
        needle,
        (self.ctx.getConstInt32(0) : &@IR.Value),
        needle_len,
      ])
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(same, hit_bb, step_bb)
      }
    }
    _ =>
      raise FrontendError(
        "internal lowering error: container element type \{res_name(elem_ty)}",
      )
  }
  self.builder.setInsertPoint(hit_bb)
  let hit_index = self.builder.createLoad(self.i32_ty, index_ptr)
  let hit_end = self.builder.getInsertBlock()
  if hit_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(miss_bb)
  let miss_end = self.builder.getInsertBlock()
  if miss_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let phi = self.builder.createPHI(
    self.i32_ty,
    name=self.fresh_name("find_result"),
  )
  let _ = phi.addIncoming(hit_index, hit_end)
  let _ = phi.addIncoming((self.ctx.getConstInt32(-1) : &@IR.Value), miss_end)
  phi
}

///|
/// Whether a `container_find` result index is a hit (`>= 0`).
fn Lowerer::container_index_is_found(
  self : Lowerer,
  index : &@IR.Value,
) -> &@IR.Value raise {
  self.builder.createICmpSGE(index, (self.ctx.getConstInt32(0) : &@IR.Value))
}

///|
/// Lower `m.set(k, v)` for a `let mut` map `m`. A hit replaces the
/// value in place (the old value is released when ref-typed); a
/// miss appends the key and the value to the parallel arrays
/// (ownership of both fresh references transfers) and stores both
/// new array pointers back into the map. The key's fresh owned
/// reference is released on a hit.
fn Lowerer::lower_hashmap_set(
  self : Lowerer,
  name : String,
  key_ty : ResTy,
  value_ty : ResTy,
  key_expr : TypedExpr,
  value_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.set()' on unbound mutable '\{name}'",
      )
  }
  let map_ptr = self.builder.createLoad(self.ptr_ty, slot)
  let keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 0),
  )
  let values = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 1),
  )
  let key_value = self.lower_as_value(
    key_expr, env, mut_env, loops, "'.set()' key",
  )
  let value_value = self.lower_as_value(
    value_expr, env, mut_env, loops, "'.set()' value",
  )
  let hit = self.container_find(keys, key_ty, key_value)
  let func = self.builder.getInsertFunction()
  let hit_bb = self.add_block(func, "map_set_hit")
  let miss_bb = self.add_block(func, "map_set_miss")
  let merge_bb = self.add_block(func, "map_set_merge")
  let _ = self.builder.createCondBr(
    self.container_index_is_found(hit),
    hit_bb,
    miss_bb,
  )
  self.builder.setInsertPoint(hit_bb)
  let elem_ptr = self.element_ptr(values, self.elem_type(value_ty), hit)
  let old_value : &@IR.Value? = if is_ref_elem(value_ty) {
    Some(self.builder.createLoad(self.elem_type(value_ty), elem_ptr))
  } else {
    None
  }
  let _ = self.builder.createStore(value_value, elem_ptr)
  match old_value {
    Some(old) => self.drop_value(value_ty, old)
    None => ()
  }
  self.drop_value(key_ty, key_value)
  let hit_end = self.builder.getInsertBlock()
  if hit_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(miss_bb)
  let new_keys = self.container_push(key_ty, keys, key_value)
  let new_values = self.container_push(value_ty, values, value_value)
  let _ = self.builder.createStore(new_keys, self.map_field_ptr(map_ptr, 0))
  let _ = self.builder.createStore(new_values, self.map_field_ptr(map_ptr, 1))
  let miss_end = self.builder.getInsertBlock()
  if miss_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  None
}

///|
/// Lower `m.get(k)`: `Some(v)` (a fresh owned reference) when the
/// key is present, else `None`. The map's fresh owned reference and
/// the key's are released on both paths.
fn Lowerer::lower_hashmap_get(
  self : Lowerer,
  target : TypedExpr,
  key_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let (key_ty, value_ty) = match target.ty {
    ResMap(key, value) => (key, value)
    _ =>
      raise FrontendError(
        "internal lowering error: '.get()' target is not a HashMap",
      )
  }
  let map_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.get()' target",
  )
  let keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 0),
  )
  let key_value = self.lower_as_value(
    key_expr, env, mut_env, loops, "'.get()' key",
  )
  let hit = self.container_find(keys, key_ty, key_value)
  let func = self.builder.getInsertFunction()
  let some_bb = self.add_block(func, "map_get_some")
  let none_bb = self.add_block(func, "map_get_none")
  let merge_bb = self.add_block(func, "map_get_merge")
  let _ = self.builder.createCondBr(
    self.container_index_is_found(hit),
    some_bb,
    none_bb,
  )
  self.builder.setInsertPoint(some_bb)
  let values = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 1),
  )
  let value = self.builder.createLoad(
    self.elem_type(value_ty),
    self.element_ptr(values, self.elem_type(value_ty), hit),
  )
  self.incref(value_ty, value)
  let some_payload = self.variant_payload_type([res_to_ty(value_ty)])
  let some_ptr = self.call_runtime_ptr("mb_regular_make_raw_tagged", [
    (
      self.ctx.getConstInt32(
        self.layout_variant_offset(expr_option_instance(value_ty), 0),
      ) : &@IR.Value),
    (self.ctx.getConstInt32(0) : &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((some_payload : &@IR.Type)),
    ),
  ])
  let _ = self.builder.createStore(
    value,
    self.struct_field_ptr(some_ptr, some_payload, 0),
  )
  self.drop_value(key_ty, key_value)
  self.drop_value(target.ty, map_ptr)
  let some_end = self.builder.getInsertBlock()
  if some_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(none_bb)
  let none_payload = self.variant_payload_type([])
  let none_ptr = self.call_runtime_ptr("mb_regular_make_raw_tagged", [
    (
      self.ctx.getConstInt32(
        self.layout_variant_offset(expr_option_instance(value_ty), 1),
      ) : &@IR.Value),
    (self.ctx.getConstInt32(1) : &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((none_payload : &@IR.Type)),
    ),
  ])
  self.drop_value(key_ty, key_value)
  self.drop_value(target.ty, map_ptr)
  let none_end = self.builder.getInsertBlock()
  if none_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.ptr_ty,
    name=self.fresh_name("map_get_result"),
  )
  let _ = result.addIncoming(some_ptr, some_end)
  let _ = result.addIncoming(none_ptr, none_end)
  Some((result : &@IR.Value))
}

///|
/// Lower `m.remove(k)` for a `let mut` map `m`: on a hit, rebuild
/// both parallel arrays without the hit slot (surviving entries are
/// incref'd into the fresh arrays), store the new arrays back, and
/// drop the old ones (which releases the removed value). A miss is
/// a no-op. The key's fresh owned reference is released either way.
fn Lowerer::lower_hashmap_remove(
  self : Lowerer,
  name : String,
  key_ty : ResTy,
  value_ty : ResTy,
  key_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.remove()' on unbound mutable '\{name}'",
      )
  }
  let map_ptr = self.builder.createLoad(self.ptr_ty, slot)
  let keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 0),
  )
  let values = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 1),
  )
  let key_value = self.lower_as_value(
    key_expr, env, mut_env, loops, "'.remove()' key",
  )
  let hit = self.container_find(keys, key_ty, key_value)
  let func = self.builder.getInsertFunction()
  let remove_bb = self.add_block(func, "map_remove_do")
  let done_bb = self.add_block(func, "map_remove_done")
  let rebuild_bb = self.add_block(func, "map_remove_rebuild")
  let merge_bb = self.add_block(func, "map_remove_merge")
  let _ = self.builder.createCondBr(
    self.container_index_is_found(hit),
    remove_bb,
    done_bb,
  )
  self.builder.setInsertPoint(done_bb)
  self.drop_value(key_ty, key_value)
  let done_end = self.builder.getInsertBlock()
  if done_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(remove_bb)
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(keys),
  )
  // Accumulate the rebuilt arrays in alloca slots: `container_push`
  // returns a fresh array each time, and the loop's back-edge must
  // see the *current* accumulator, not the initial empty array.
  let new_keys_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("map_remove_new_keys"),
  )
  let _ = self.builder.createStore(
    self.empty_container_array(key_ty),
    new_keys_slot,
  )
  let new_values_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("map_remove_new_values"),
  )
  let _ = self.builder.createStore(
    self.empty_container_array(value_ty),
    new_values_slot,
  )
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("map_remove_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "map_remove_cond")
  let body_bb = self.add_block(func, "map_remove_body")
  let keep_bb = self.add_block(func, "map_remove_keep")
  let step_bb = self.add_block(func, "map_remove_step")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let _ = self.builder.createCondBr(
    self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
    body_bb,
    rebuild_bb,
  )
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createCondBr(
    self.builder.createICmpNE(index_value, hit),
    keep_bb,
    step_bb,
  )
  self.builder.setInsertPoint(keep_bb)
  let key_elem = self.builder.createLoad(
    self.elem_type(key_ty),
    self.element_ptr(keys, self.elem_type(key_ty), index_value),
  )
  self.incref(key_ty, key_elem)
  let value_elem = self.builder.createLoad(
    self.elem_type(value_ty),
    self.element_ptr(values, self.elem_type(value_ty), index_value),
  )
  self.incref(value_ty, value_elem)
  let current_keys = self.builder.createLoad(self.ptr_ty, new_keys_slot)
  let _ = self.builder.createStore(
    self.container_push(key_ty, current_keys, key_elem),
    new_keys_slot,
  )
  let current_values = self.builder.createLoad(self.ptr_ty, new_values_slot)
  let _ = self.builder.createStore(
    self.container_push(value_ty, current_values, value_elem),
    new_values_slot,
  )
  let keep_end = self.builder.getInsertBlock()
  if keep_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(rebuild_bb)
  let _ = self.builder.createStore(
    self.builder.createLoad(self.ptr_ty, new_keys_slot),
    self.map_field_ptr(map_ptr, 0),
  )
  let _ = self.builder.createStore(
    self.builder.createLoad(self.ptr_ty, new_values_slot),
    self.map_field_ptr(map_ptr, 1),
  )
  self.drop_value(ResArray(key_ty), keys)
  self.drop_value(ResArray(value_ty), values)
  let rebuild_end = self.builder.getInsertBlock()
  if rebuild_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(key_ty, key_value)
  None
}

///|
/// Lower `m.contains(k)`: a linear scan of the `keys` array; the
/// map's and key's fresh owned references are released at the end.
fn Lowerer::lower_hashmap_contains(
  self : Lowerer,
  target : TypedExpr,
  key_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let (key_ty, _) = match target.ty {
    ResMap(key, _) => (key, ())
    _ =>
      raise FrontendError(
        "internal lowering error: '.contains()' target is not a HashMap",
      )
  }
  let map_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.contains()' target",
  )
  let keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 0),
  )
  let key_value = self.lower_as_value(
    key_expr, env, mut_env, loops, "'.contains()' key",
  )
  let hit = self.container_find(keys, key_ty, key_value)
  let result = self.container_index_is_found(hit)
  self.drop_value(key_ty, key_value)
  self.drop_value(target.ty, map_ptr)
  Some(result)
}

///|
/// Lower `s.insert(v)` for a `let mut` set `s`: a duplicate is a
/// no-op (the value's fresh owned reference is released); a fresh
/// value is pushed onto the `elems` array (ownership transfers)
/// and the new array pointer is stored back.
fn Lowerer::lower_hashset_insert(
  self : Lowerer,
  name : String,
  elem_ty : ResTy,
  value_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.insert()' on unbound mutable '\{name}'",
      )
  }
  let set_ptr = self.builder.createLoad(self.ptr_ty, slot)
  let elems = self.builder.createLoad(
    self.ptr_ty,
    self.set_field_ptr(set_ptr, 0),
  )
  let value = self.lower_as_value(
    value_expr, env, mut_env, loops, "'.insert()' value",
  )
  let hit = self.container_find(elems, elem_ty, value)
  let func = self.builder.getInsertFunction()
  let dup_bb = self.add_block(func, "set_insert_dup")
  let fresh_bb = self.add_block(func, "set_insert_fresh")
  let merge_bb = self.add_block(func, "set_insert_merge")
  let _ = self.builder.createCondBr(
    self.container_index_is_found(hit),
    dup_bb,
    fresh_bb,
  )
  self.builder.setInsertPoint(dup_bb)
  self.drop_value(elem_ty, value)
  let dup_end = self.builder.getInsertBlock()
  if dup_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(fresh_bb)
  let new_elems = self.container_push(elem_ty, elems, value)
  let _ = self.builder.createStore(new_elems, self.set_field_ptr(set_ptr, 0))
  let fresh_end = self.builder.getInsertBlock()
  if fresh_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  None
}

///|
/// Lower `s.remove(v)` for a `let mut` set `s`: on a hit, rebuild
/// the `elems` array without the hit slot (survivors incref'd),
/// store the new array back, and drop the old one. A miss is a
/// no-op. The value's fresh owned reference is released either way.
fn Lowerer::lower_hashset_remove(
  self : Lowerer,
  name : String,
  elem_ty : ResTy,
  value_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.remove()' on unbound mutable '\{name}'",
      )
  }
  let set_ptr = self.builder.createLoad(self.ptr_ty, slot)
  let elems = self.builder.createLoad(
    self.ptr_ty,
    self.set_field_ptr(set_ptr, 0),
  )
  let value = self.lower_as_value(
    value_expr, env, mut_env, loops, "'.remove()' value",
  )
  let hit = self.container_find(elems, elem_ty, value)
  let func = self.builder.getInsertFunction()
  let remove_bb = self.add_block(func, "set_remove_do")
  let done_bb = self.add_block(func, "set_remove_done")
  let rebuild_bb = self.add_block(func, "set_remove_rebuild")
  let merge_bb = self.add_block(func, "set_remove_merge")
  let _ = self.builder.createCondBr(
    self.container_index_is_found(hit),
    remove_bb,
    done_bb,
  )
  self.builder.setInsertPoint(done_bb)
  self.drop_value(elem_ty, value)
  let done_end = self.builder.getInsertBlock()
  if done_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(remove_bb)
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(elems),
  )
  // Alloca accumulator: the loop's back-edge must see the current
  // array, not the initial empty one (see `lower_hashmap_remove`).
  let new_elems_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("set_remove_new_elems"),
  )
  let _ = self.builder.createStore(
    self.empty_container_array(elem_ty),
    new_elems_slot,
  )
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("set_remove_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "set_remove_cond")
  let body_bb = self.add_block(func, "set_remove_body")
  let keep_bb = self.add_block(func, "set_remove_keep")
  let step_bb = self.add_block(func, "set_remove_step")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let _ = self.builder.createCondBr(
    self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
    body_bb,
    rebuild_bb,
  )
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createCondBr(
    self.builder.createICmpNE(index_value, hit),
    keep_bb,
    step_bb,
  )
  self.builder.setInsertPoint(keep_bb)
  let elem = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.element_ptr(elems, self.elem_type(elem_ty), index_value),
  )
  self.incref(elem_ty, elem)
  let _ = self.builder.createStore(
    self.container_push(
      elem_ty,
      self.builder.createLoad(self.ptr_ty, new_elems_slot),
      elem,
    ),
    new_elems_slot,
  )
  let keep_end = self.builder.getInsertBlock()
  if keep_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(rebuild_bb)
  let _ = self.builder.createStore(
    self.builder.createLoad(self.ptr_ty, new_elems_slot),
    self.set_field_ptr(set_ptr, 0),
  )
  self.drop_value(ResArray(elem_ty), elems)
  let rebuild_end = self.builder.getInsertBlock()
  if rebuild_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(elem_ty, value)
  None
}

///|
/// Lower `s.contains(v)`: a linear scan of the `elems` array; the
/// set's and value's fresh owned references are released at the end.
fn Lowerer::lower_hashset_contains(
  self : Lowerer,
  target : TypedExpr,
  value_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResSet(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.contains()' target is not a HashSet",
      )
  }
  let set_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.contains()' target",
  )
  let elems = self.builder.createLoad(
    self.ptr_ty,
    self.set_field_ptr(set_ptr, 0),
  )
  let value = self.lower_as_value(
    value_expr, env, mut_env, loops, "'.contains()' value",
  )
  let hit = self.container_find(elems, elem_ty, value)
  let result = self.container_index_is_found(hit)
  self.drop_value(elem_ty, value)
  self.drop_value(target.ty, set_ptr)
  Some(result)
}

///|
/// Lower `s.to_array()`: allocate a fresh `Array[T]` of the set's
/// length and copy the `elems` array in insertion order (reference
/// elements incref'd); the set's fresh owned reference is dropped
/// at the end.
fn Lowerer::lower_hashset_to_array(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResSet(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.to_array()' target is not a HashSet",
      )
  }
  let set_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.to_array()' target",
  )
  let elems = self.builder.createLoad(
    self.ptr_ty,
    self.set_field_ptr(set_ptr, 0),
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(elems),
  )
  let result_ptr = self.alloc_array_payload(elem_ty, length_value)
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("to_array_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "to_array_cond")
  let body_bb = self.add_block(func, "to_array_body")
  let step_bb = self.add_block(func, "to_array_step")
  let merge_bb = self.add_block(func, "to_array_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let element = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.element_ptr(elems, self.elem_type(elem_ty), index_value),
  )
  self.incref(elem_ty, element)
  let _ = self.builder.createStore(
    element,
    self.element_ptr(result_ptr, self.elem_type(elem_ty), index_value),
  )
  let body_end = self.builder.getInsertBlock()
  if body_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(target.ty, set_ptr)
  Some(self.make_array_shell(result_ptr, length_value))
}

///|
/// Allocate a fresh, empty `HashSet[elem_ty]` heap object wrapping
/// `elems` (the caller owns the array reference).
fn Lowerer::make_hashset(
  self : Lowerer,
  elem_ty : ResTy,
  elems : &@IR.Value,
) -> &@IR.Value raise {
  let payload_ty = self.set_payload_type()
  let ptr = self.call_runtime_ptr("mb_regular_make_raw", [
    (self.ctx.getConstInt32(self.layout_id_of(set_key(elem_ty))) : &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((payload_ty : &@IR.Type)),
    ),
  ])
  let _ = self.builder.createStore(elems, self.set_field_ptr(ptr, 0))
  ptr
}

///|
/// Allocate a fresh, empty `HashMap[key_ty, value_ty]` heap object
/// wrapping the parallel arrays `keys` / `values` (the caller owns
/// both array references).
fn Lowerer::make_hashmap(
  self : Lowerer,
  key_ty : ResTy,
  value_ty : ResTy,
  keys : &@IR.Value,
  values : &@IR.Value,
) -> &@IR.Value raise {
  let payload_ty = self.map_payload_type()
  let ptr = self.call_runtime_ptr("mb_regular_make_raw", [
    (
      self.ctx.getConstInt32(self.layout_id_of(map_key(key_ty, value_ty))) :
      &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((payload_ty : &@IR.Type)),
    ),
  ])
  let _ = self.builder.createStore(keys, self.map_field_ptr(ptr, 0))
  let _ = self.builder.createStore(values, self.map_field_ptr(ptr, 1))
  ptr
}

///|
/// Whether `needle` (borrowed, type `elem_ty`) occurs in the
/// container child array `array`: a `container_find` scan tested
/// for a hit. The caller keeps its own reference; the scan borrows
/// the needle for `mb_string_range_equal`.
fn Lowerer::array_contains(
  self : Lowerer,
  array : &@IR.Value,
  elem_ty : ResTy,
  needle : &@IR.Value,
) -> &@IR.Value raise {
  let hit = self.container_find(array, elem_ty, needle)
  self.container_index_is_found(hit)
}

///|
/// Lower the set-algebra operation `op` on two `HashSet[T]`
/// expressions, returning a fresh set (core semantics: `union`,
/// `intersection`, `difference` and `symmetric_difference` all
/// return new sets). `self`'s elements keep their order; union
/// appends `other`'s fresh elements, difference keeps `self`
/// elements absent from `other`, intersection keeps `self`
/// elements present in `other`, and symmetric_difference adds
/// `other`'s elements absent from `self` after the difference.
/// Each result element is incref'd into the fresh array. Both
/// operands' fresh owned references are released at the end.
fn Lowerer::lower_hashset_algebra(
  self : Lowerer,
  op : String,
  target : TypedExpr,
  other : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResSet(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.{op}()' target is not a HashSet",
      )
  }
  let set_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.{op}()' target",
  )
  let other_ptr = self.lower_as_value(
    other, env, mut_env, loops, "'.{op}()' argument",
  )
  let elems = self.builder.createLoad(
    self.ptr_ty,
    self.set_field_ptr(set_ptr, 0),
  )
  let other_elems = self.builder.createLoad(
    self.ptr_ty,
    self.set_field_ptr(other_ptr, 0),
  )
  let result_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("set_algebra_result"),
  )
  let _ = self.builder.createStore(
    self.empty_container_array(elem_ty),
    result_slot,
  )
  let func = self.builder.getInsertFunction()
  // Scan `elems` (keeping an element when `keep_self` accepts it),
  // then, for `union` and `symmetric_difference`, scan `other_elems`
  // keeping elements absent from `self`. A dedicated branch per
  // operation keeps each keep-test's shape explicit.
  let self_len = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(elems),
  )
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("set_algebra_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "set_algebra_cond")
  let body_bb = self.add_block(func, "set_algebra_body")
  let keep_bb = self.add_block(func, "set_algebra_keep")
  let drop_bb = self.add_block(func, "set_algebra_drop")
  let step_bb = self.add_block(func, "set_algebra_step")
  let other_setup_bb = self.add_block(func, "set_algebra_other_setup")
  let other_cond_bb = self.add_block(func, "set_algebra_other_cond")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = self_len
  let _ = self.builder.createCondBr(
    self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
    body_bb,
    other_setup_bb,
  )
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let element = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.element_ptr(elems, self.elem_type(elem_ty), index_value),
  )
  match op {
    "union" => {
      self.incref(elem_ty, element)
      let _ = self.builder.createStore(
        self.container_push(
          elem_ty,
          self.builder.createLoad(self.ptr_ty, result_slot),
          element,
        ),
        result_slot,
      )
      let body_end = self.builder.getInsertBlock()
      if body_end.getTerminator() is None {
        let _ = self.builder.createBr(step_bb)
      }
    }
    "difference" | "intersection" | "symmetric_difference" => {
      let present = self.array_contains(other_elems, elem_ty, element)
      let keep_when = match op {
        "difference" | "symmetric_difference" => self.builder.createNot(present)
        _ => present
      }
      let _ = self.builder.createCondBr(keep_when, keep_bb, drop_bb)
      self.builder.setInsertPoint(keep_bb)
      self.incref(elem_ty, element)
      let _ = self.builder.createStore(
        self.container_push(
          elem_ty,
          self.builder.createLoad(self.ptr_ty, result_slot),
          element,
        ),
        result_slot,
      )
      let keep_end = self.builder.getInsertBlock()
      if keep_end.getTerminator() is None {
        let _ = self.builder.createBr(step_bb)
      }
      self.builder.setInsertPoint(drop_bb)
      let drop_end = self.builder.getInsertBlock()
      if drop_end.getTerminator() is None {
        let _ = self.builder.createBr(step_bb)
      }
    }
    _ =>
      raise FrontendError(
        "internal lowering error: unknown set-algebra operation '\{op}'",
      )
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  // Second scan (union / symmetric_difference only): append
  // `other`'s elements absent from `self`, in `other`'s order.
  // The counter's alloca and zero-store live in `other_setup_bb`,
  // entered exactly once from the first scan's exit: placing them
  // in the loop header would re-zero the counter on every
  // back-edge and spin forever.
  self.builder.setInsertPoint(other_setup_bb)
  match op {
    "union" | "symmetric_difference" => {
      let other_len = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(other_elems),
      )
      let other_index_ptr = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("set_algebra_other_idx"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        other_index_ptr,
      )
      let other_body_bb = self.add_block(func, "set_algebra_other_body")
      let other_keep_bb = self.add_block(func, "set_algebra_other_keep")
      let other_drop_bb = self.add_block(func, "set_algebra_other_drop")
      let other_step_bb = self.add_block(func, "set_algebra_other_step")
      let merge_bb = self.add_block(func, "set_algebra_merge")
      let _ = self.builder.createBr(other_cond_bb)
      self.builder.setInsertPoint(other_cond_bb)
      let other_current = self.builder.createLoad(self.i32_ty, other_index_ptr)
      let other_cmp_lhs = other_current
      let other_cmp_rhs = other_len
      let _ = self.builder.createCondBr(
        self.builder.createICmpSLT(other_cmp_lhs, other_cmp_rhs),
        other_body_bb,
        merge_bb,
      )
      self.builder.setInsertPoint(other_body_bb)
      let other_index_value = self.builder.createLoad(
        self.i32_ty,
        other_index_ptr,
      )
      let other_element = self.builder.createLoad(
        self.elem_type(elem_ty),
        self.element_ptr(
          other_elems,
          self.elem_type(elem_ty),
          other_index_value,
        ),
      )
      let _ = self.builder.createCondBr(
        self.builder.createNot(
          self.array_contains(elems, elem_ty, other_element),
        ),
        other_keep_bb,
        other_drop_bb,
      )
      self.builder.setInsertPoint(other_keep_bb)
      self.incref(elem_ty, other_element)
      let _ = self.builder.createStore(
        self.container_push(
          elem_ty,
          self.builder.createLoad(self.ptr_ty, result_slot),
          other_element,
        ),
        result_slot,
      )
      let other_keep_end = self.builder.getInsertBlock()
      if other_keep_end.getTerminator() is None {
        let _ = self.builder.createBr(other_step_bb)
      }
      self.builder.setInsertPoint(other_drop_bb)
      let other_drop_end = self.builder.getInsertBlock()
      if other_drop_end.getTerminator() is None {
        let _ = self.builder.createBr(other_step_bb)
      }
      self.builder.setInsertPoint(other_step_bb)
      let other_next = self.builder.createLoad(self.i32_ty, other_index_ptr)
      let _ = self.builder.createStore(
        self.builder.createAdd(
          other_next,
          (self.ctx.getConstInt32(1) : &@IR.Value),
        ),
        other_index_ptr,
      )
      let other_step_end = self.builder.getInsertBlock()
      if other_step_end.getTerminator() is None {
        let _ = self.builder.createBr(other_cond_bb)
      }
      self.builder.setInsertPoint(merge_bb)
    }
    _ => ()
  }
  self.drop_value(target.ty, set_ptr)
  self.drop_value(other.ty, other_ptr)
  Some(
    self.make_hashset(
      elem_ty,
      self.builder.createLoad(self.ptr_ty, result_slot),
    ),
  )
}

///|
/// Lower `a.is_disjoint(b)` / `a.is_subset(b)` / `a.is_superset(b)`
/// (core predicates, result Bool). `is_subset` scans `self` for an
/// element absent from `other` (with the cheap length guard);
/// `is_superset` is the mirror; `is_disjoint` scans `self` for any
/// element present in `other`. Both operands' fresh owned
/// references are released at the end.
fn Lowerer::lower_hashset_predicate(
  self : Lowerer,
  op : String,
  target : TypedExpr,
  other : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResSet(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.{op}()' target is not a HashSet",
      )
  }
  let set_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.{op}()' target",
  )
  let other_ptr = self.lower_as_value(
    other, env, mut_env, loops, "'.{op}()' argument",
  )
  let elems = self.builder.createLoad(
    self.ptr_ty,
    self.set_field_ptr(set_ptr, 0),
  )
  let other_elems = self.builder.createLoad(
    self.ptr_ty,
    self.set_field_ptr(other_ptr, 0),
  )
  // `is_subset` scans `self` for an element absent from `other`;
  // `is_superset` is the mirror — it scans `other` for an element
  // absent from `self`. `is_disjoint` scans `self` for any element
  // present in `other`. The length guard rejects the impossible
  // cases up front; the scan then decides.
  let self_len = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(elems),
  )
  let other_len = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(other_elems),
  )
  let (scan_array, probe_array, scan_len) = match op {
    "is_subset" | "is_disjoint" => (elems, other_elems, self_len)
    "is_superset" => (other_elems, elems, other_len)
    _ =>
      raise FrontendError(
        "internal lowering error: unknown set predicate '\{op}'",
      )
  }
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("set_predicate_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let found_slot = self.builder.createAlloca(
    self.i1_ty,
    name=self.fresh_name("set_predicate_found"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstBool(false) : &@IR.Value),
    found_slot,
  )
  let cond_bb = self.add_block(func, "set_predicate_cond")
  let body_bb = self.add_block(func, "set_predicate_body")
  let step_bb = self.add_block(func, "set_predicate_step")
  let merge_bb = self.add_block(func, "set_predicate_merge")
  let guard_fail_bb = self.add_block(func, "set_predicate_guard_fail")
  // Length guard: a set longer than the probe set cannot be its
  // subset (nor a superset of it, with the operands swapped). A
  // guard failure is a definite `false`, so it routes through
  // `guard_fail_bb`, which records a violation in `found_slot`
  // before joining `merge_bb` (the scan-exit path leaves `found`
  // as the scan's own verdict).
  match op {
    "is_subset" | "is_superset" => {
      let guard_lhs = match op {
        "is_subset" => self_len
        _ => other_len
      }
      let guard_rhs = match op {
        "is_subset" => other_len
        _ => self_len
      }
      let _ = self.builder.createCondBr(
        self.builder.createICmpSLE(guard_lhs, guard_rhs),
        cond_bb,
        guard_fail_bb,
      )
      self.builder.setInsertPoint(guard_fail_bb)
      let _ = self.builder.createStore(
        (self.ctx.getConstBool(true) : &@IR.Value),
        found_slot,
      )
      let fail_end = self.builder.getInsertBlock()
      if fail_end.getTerminator() is None {
        let _ = self.builder.createBr(merge_bb)
      }
    }
    "is_disjoint" => {
      let _ = self.builder.createBr(cond_bb)
    }
    _ =>
      raise FrontendError(
        "internal lowering error: unknown set predicate '\{op}'",
      )
  }
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = scan_len
  let _ = self.builder.createCondBr(
    self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
    body_bb,
    merge_bb,
  )
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let element = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.element_ptr(scan_array, self.elem_type(elem_ty), index_value),
  )
  // Accumulate with OR: any violating element anywhere settles the
  // predicate, not just the last one scanned. `found` records a
  // *violation* for `is_subset`/`is_superset` (an element missing
  // from the probe) and a *hit* for `is_disjoint` (an element
  // present in the probe); the merge inverts it either way.
  let present = self.array_contains(probe_array, elem_ty, element)
  let _ = self.builder.createStore(
    self.builder.createOr(
      self.builder.createLoad(self.i1_ty, found_slot),
      match op {
        "is_disjoint" => present
        _ => self.builder.createNot(present)
      },
    ),
    found_slot,
  )
  let body_end = self.builder.getInsertBlock()
  if body_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let found = self.builder.createLoad(self.i1_ty, found_slot)
  self.drop_value(target.ty, set_ptr)
  self.drop_value(other.ty, other_ptr)
  Some(self.builder.createNot(found))
}

///|
/// Lower `m.merge(other)` (core `HashMap::merge`): a fresh map
/// holding all entries of both maps, `other` winning on duplicate
/// keys. `self`'s entries are copied first (incref'd), then each
/// `other` entry is upserted into the fresh parallel arrays —
/// replacing the value in place on a hit, appending on a miss.
/// Both operands' fresh owned references are released at the end.
fn Lowerer::lower_hashmap_merge(
  self : Lowerer,
  target : TypedExpr,
  other : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let (key_ty, value_ty) = match target.ty {
    ResMap(key, value) => (key, value)
    _ =>
      raise FrontendError(
        "internal lowering error: '.merge()' target is not a HashMap",
      )
  }
  let map_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.merge()' target",
  )
  let other_ptr = self.lower_as_value(
    other, env, mut_env, loops, "'.merge()' argument",
  )
  let keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 0),
  )
  let values = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 1),
  )
  let other_keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(other_ptr, 0),
  )
  let other_values = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(other_ptr, 1),
  )
  // Copy `self`'s parallel arrays into fresh accumulators.
  let keys_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("map_merge_keys"),
  )
  let _ = self.builder.createStore(
    self.container_copy_array(keys, key_ty),
    keys_slot,
  )
  let values_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("map_merge_values"),
  )
  let _ = self.builder.createStore(
    self.container_copy_array(values, value_ty),
    values_slot,
  )
  // Upsert every `other` entry into the accumulators.
  let other_len = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(other_keys),
  )
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("map_merge_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "map_merge_cond")
  let body_bb = self.add_block(func, "map_merge_body")
  let hit_bb = self.add_block(func, "map_merge_hit")
  let miss_bb = self.add_block(func, "map_merge_miss")
  let step_bb = self.add_block(func, "map_merge_step")
  let merge_bb = self.add_block(func, "map_merge_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = other_len
  let _ = self.builder.createCondBr(
    self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
    body_bb,
    merge_bb,
  )
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let key_elem = self.builder.createLoad(
    self.elem_type(key_ty),
    self.element_ptr(other_keys, self.elem_type(key_ty), index_value),
  )
  let value_elem = self.builder.createLoad(
    self.elem_type(value_ty),
    self.element_ptr(other_values, self.elem_type(value_ty), index_value),
  )
  let hit = self.container_find(
    self.builder.createLoad(self.ptr_ty, keys_slot),
    key_ty,
    key_elem,
  )
  let _ = self.builder.createCondBr(
    self.container_index_is_found(hit),
    hit_bb,
    miss_bb,
  )
  self.builder.setInsertPoint(hit_bb)
  // Load the replaced value *before* storing the new one, so the
  // drop releases the old reference rather than the new one.
  let old_value : &@IR.Value? = if is_ref_elem(value_ty) {
    Some(
      self.builder.createLoad(
        self.elem_type(value_ty),
        self.element_ptr(
          self.builder.createLoad(self.ptr_ty, values_slot),
          self.elem_type(value_ty),
          hit,
        ),
      ),
    )
  } else {
    None
  }
  self.incref(value_ty, value_elem)
  let current_values = self.builder.createLoad(self.ptr_ty, values_slot)
  let _ = self.builder.createStore(
    value_elem,
    self.element_ptr(current_values, self.elem_type(value_ty), hit),
  )
  match old_value {
    Some(old) => self.drop_value(value_ty, old)
    None => ()
  }
  let hit_end = self.builder.getInsertBlock()
  if hit_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(miss_bb)
  self.incref(key_ty, key_elem)
  self.incref(value_ty, value_elem)
  let _ = self.builder.createStore(
    self.container_push(
      key_ty,
      self.builder.createLoad(self.ptr_ty, keys_slot),
      key_elem,
    ),
    keys_slot,
  )
  let _ = self.builder.createStore(
    self.container_push(
      value_ty,
      self.builder.createLoad(self.ptr_ty, values_slot),
      value_elem,
    ),
    values_slot,
  )
  let miss_end = self.builder.getInsertBlock()
  if miss_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(target.ty, map_ptr)
  self.drop_value(other.ty, other_ptr)
  Some(
    self.make_hashmap(
      key_ty,
      value_ty,
      self.builder.createLoad(self.ptr_ty, keys_slot),
      self.builder.createLoad(self.ptr_ty, values_slot),
    ),
  )
}

///|
/// Lower `m.retain(f)` for a `let mut` map `m` (core
/// `HashMap::retain`): rebuild both parallel arrays keeping only
/// entries for which `f(key, value)` returns `true`. The predicate
/// is called once per entry with incref'd (owned) copies, which it
/// drops through its parameter scope. The fresh arrays are stored
/// back and the old ones dropped, so removed values are released.
/// The closure's fresh reference is released once at the end.
fn Lowerer::lower_hashmap_retain(
  self : Lowerer,
  name : String,
  key_ty : ResTy,
  value_ty : ResTy,
  fun_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.retain()' on unbound mutable '\{name}'",
      )
  }
  let map_ptr = self.builder.createLoad(self.ptr_ty, slot)
  let keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 0),
  )
  let values = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 1),
  )
  let closure_ptr = self.lower_as_value(
    fun_expr, env, mut_env, loops, "'.retain()' predicate",
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(keys),
  )
  let keys_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("map_retain_keys"),
  )
  let _ = self.builder.createStore(
    self.empty_container_array(key_ty),
    keys_slot,
  )
  let values_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("map_retain_values"),
  )
  let _ = self.builder.createStore(
    self.empty_container_array(value_ty),
    values_slot,
  )
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("map_retain_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "map_retain_cond")
  let body_bb = self.add_block(func, "map_retain_body")
  let keep_bb = self.add_block(func, "map_retain_keep")
  let step_bb = self.add_block(func, "map_retain_step")
  let merge_bb = self.add_block(func, "map_retain_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let _ = self.builder.createCondBr(
    self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
    body_bb,
    merge_bb,
  )
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let key_elem = self.builder.createLoad(
    self.elem_type(key_ty),
    self.element_ptr(keys, self.elem_type(key_ty), index_value),
  )
  self.incref(key_ty, key_elem)
  let value_elem = self.builder.createLoad(
    self.elem_type(value_ty),
    self.element_ptr(values, self.elem_type(value_ty), index_value),
  )
  self.incref(value_ty, value_elem)
  let keep = match
    self.call_closure_value_with(
      closure_ptr,
      [key_elem, value_elem],
      [key_ty, value_ty],
      ResBool,
    ) {
    Some(value) => value
    None =>
      raise FrontendError(
        "internal lowering error: '.retain()' predicate produced no value",
      )
  }
  // The predicate consumed (and dropped) both parameter copies, so
  // kept entries need fresh references for the rebuilt arrays.
  let _ = self.builder.createCondBr(keep, keep_bb, step_bb)
  self.builder.setInsertPoint(keep_bb)
  self.incref(key_ty, key_elem)
  self.incref(value_ty, value_elem)
  let _ = self.builder.createStore(
    self.container_push(
      key_ty,
      self.builder.createLoad(self.ptr_ty, keys_slot),
      key_elem,
    ),
    keys_slot,
  )
  let _ = self.builder.createStore(
    self.container_push(
      value_ty,
      self.builder.createLoad(self.ptr_ty, values_slot),
      value_elem,
    ),
    values_slot,
  )
  let keep_end = self.builder.getInsertBlock()
  if keep_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let _ = self.builder.createStore(
    self.builder.createLoad(self.ptr_ty, keys_slot),
    self.map_field_ptr(map_ptr, 0),
  )
  let _ = self.builder.createStore(
    self.builder.createLoad(self.ptr_ty, values_slot),
    self.map_field_ptr(map_ptr, 1),
  )
  self.drop_value(ResArray(key_ty), keys)
  self.drop_value(ResArray(value_ty), values)
  self.drop_value(fun_expr.ty, closure_ptr)
  None
}

///|
/// Lower `s.retain(f)` for a `let mut` set `s` (core
/// `HashSet::retain`): rebuild the element array keeping only
/// elements for which `f(elem)` returns `true`. The predicate is
/// called once per element with an incref'd (owned) copy, which it
/// drops through its parameter scope. The fresh array is stored
/// back and the old one dropped, so removed elements are released.
/// The closure's fresh reference is released once at the end.
fn Lowerer::lower_hashset_retain(
  self : Lowerer,
  name : String,
  elem_ty : ResTy,
  fun_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.retain()' on unbound mutable '\{name}'",
      )
  }
  let set_ptr = self.builder.createLoad(self.ptr_ty, slot)
  let elems = self.builder.createLoad(
    self.ptr_ty,
    self.set_field_ptr(set_ptr, 0),
  )
  let closure_ptr = self.lower_as_value(
    fun_expr, env, mut_env, loops, "'.retain()' predicate",
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(elems),
  )
  let new_elems_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("set_retain_elems"),
  )
  let _ = self.builder.createStore(
    self.empty_container_array(elem_ty),
    new_elems_slot,
  )
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("set_retain_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "set_retain_cond")
  let body_bb = self.add_block(func, "set_retain_body")
  let keep_bb = self.add_block(func, "set_retain_keep")
  let step_bb = self.add_block(func, "set_retain_step")
  let merge_bb = self.add_block(func, "set_retain_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let _ = self.builder.createCondBr(
    self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
    body_bb,
    merge_bb,
  )
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let element = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.element_ptr(elems, self.elem_type(elem_ty), index_value),
  )
  self.incref(elem_ty, element)
  let keep = match
    self.call_closure_value_with(closure_ptr, [element], [elem_ty], ResBool) {
    Some(value) => value
    None =>
      raise FrontendError(
        "internal lowering error: '.retain()' predicate produced no value",
      )
  }
  // The predicate consumed (and dropped) its parameter copy, so a
  // kept element needs a fresh reference for the rebuilt array.
  let _ = self.builder.createCondBr(keep, keep_bb, step_bb)
  self.builder.setInsertPoint(keep_bb)
  self.incref(elem_ty, element)
  let _ = self.builder.createStore(
    self.container_push(
      elem_ty,
      self.builder.createLoad(self.ptr_ty, new_elems_slot),
      element,
    ),
    new_elems_slot,
  )
  let keep_end = self.builder.getInsertBlock()
  if keep_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let _ = self.builder.createStore(
    self.builder.createLoad(self.ptr_ty, new_elems_slot),
    self.set_field_ptr(set_ptr, 0),
  )
  self.drop_value(ResArray(elem_ty), elems)
  self.drop_value(fun_expr.ty, closure_ptr)
  None
}

///|
/// Lower `handle { body } with E { clauses }` expression.
///
/// Each clause is lowered as a closure (via `lower_closure`) and one
/// handler frame is pushed per clause onto the global handler stack
/// for the duration of the body. `raise E.op` inside the body walks
/// the stack innermost-first and calls the matching clause closure;
/// `resume(v)` inside a clause body lowers to `return v` from the
/// clause function (see `lower_resume`), so the dispatch returns the
/// operation's result synchronously. Handler frames are popped on
/// every path out of the body: normal completion restores the saved
/// head here, while early exits (`return`/`break`/`continue`) do so
/// through `unwind_handles`, which pops the `HandleState` pushed
/// below before branching.
fn Lowerer::lower_handle(
  self : Lowerer,
  body : TypedExpr,
  effect : String,
  clauses : Array[TypedExpr],
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let stack_var = self.handler_stack_var()
  let func = self.builder.getInsertFunction()
  let effect_id = match self.effect_ids.get(effect) {
    Some(id) => id
    None =>
      raise FrontendError(
        "internal lowering error: unregistered effect '\{effect}'",
      )
  }
  // Save the current stack head; each new frame chains to the
  // previous frame (the first frame chains to `saved_head`). Each
  // frame owns its clause closure's fresh reference: the dispatch
  // borrows it, and the frame is released (closure dropped, raw
  // block freed via `moonbit_deferred_free`) when the handled
  // body completes
  // or an early exit unwinds it. The load happens in the current
  // block, which dominates every block of the body, so the SSA
  // value is usable from early exits in later blocks too.
  let saved_head = self.builder.createLoad(
    self.ptr_ty,
    (stack_var : &@IR.Value),
  )
  let mut prev_frame : &@IR.Value = saved_head
  let frames : Array[&@IR.Value] = []
  let mut clause_index = 0
  for clause in clauses {
    match clause.kind {
      TEClosure(params, ret_ty, clause_body, captures) => {
        let closure_ptr = self.lower_closure(
          params,
          ret_ty,
          clause_body,
          captures,
          env,
          mut_env,
          loops,
          func.getName().unwrap(),
        )
        let frame = self.call_runtime_ptr("moonbit_malloc", [
          (self.ctx.getConstInt64(24) : &@IR.Value),
        ])
        self.frame_store(frame, 0, self.ptr_ty, prev_frame)
        prev_frame = frame
        self.frame_store(
          frame,
          1,
          self.i32_ty,
          (self.ctx.getConstInt32(effect_id) : &@IR.Value),
        )
        // op_id is the clause's position within this handle expression.
        self.frame_store(
          frame,
          2,
          self.i32_ty,
          (self.ctx.getConstInt32(clause_index) : &@IR.Value),
        )
        self.frame_store(frame, 3, self.ptr_ty, closure_ptr)
        let _ = self.builder.createStore(frame, (stack_var : &@IR.Value))
        // Keep the frame pointer as a plain SSA value: `frame` is
        // defined in this block, which dominates the whole handled
        // body (including early-exit blocks), and `restore_handle`
        // reuses it directly.
        frames.push(frame)
      }
      _ =>
        raise FrontendError(
          "internal lowering error: handler clause is not a closure",
        )
    }
    clause_index = clause_index + 1
  }
  // Lower the handled body in a dedicated block so the stack head can
  // be restored on every exit path.
  let depth_before = self.handle_frames.length()
  self.handle_frames.push({ saved_head, frames, })
  let body_bb = self.add_block(func, "handle_body")
  let merge_bb = self.add_block(func, "handle_merge")
  let _ = self.builder.createBr(body_bb)
  self.builder.setInsertPoint(body_bb)
  let body_value = self.lower_expr(body, env, mut_env, loops)
  let body_end = self.builder.getInsertBlock()
  // Capture reachability before the restore below terminates the
  // block with a branch to `merge_bb`.
  let reaches_merge = body_end.getTerminator() is None
  if reaches_merge {
    self.restore_handle({ saved_head, frames, })
    let _ = self.builder.createBr(merge_bb)
  }
  if self.handle_frames.length() > depth_before {
    // Fall-through path: the static entry is still open. An early
    // exit already popped it through `unwind_handles` and emitted
    // the restore in its own block, so there is nothing to do.
    let rest : Array[HandleState] = []
    let mut i = 0
    while i < self.handle_frames.length() - 1 {
      rest.push(self.handle_frames[i])
      i = i + 1
    }
    self.handle_frames = rest
  }
  if reaches_merge {
    self.builder.setInsertPoint(merge_bb)
  } else {
    // Every path through the body terminated (early `return` /
    // `break` / `continue`): the merge block is unreachable, so drop
    // it and stay in the terminating block, like `join_branches`.
    merge_bb.removeFromParent()
    self.builder.setInsertPoint(body_end)
  }
  body_value
}

///|
/// Lower a `parse_*` call. Inside a `try` body the fallible
/// `*_try` runtime entry reports success in an `i32` flag and
/// stores the value in an alloca; on failure it leaves a fresh
/// `Failure` message in `mb_parse_error`, which is stored into
/// the innermost `try`'s payload slot and branched to its catch
/// block. The success path branches to a merge block carrying
/// the parsed value. Outside any `try` (only reachable from
/// dead code, since typecheck requires an enclosing `try`) the
/// trapping entry point is used.
fn Lowerer::lower_parse(
  self : Lowerer,
  target : TypedExpr,
  result_ty : ResTy,
  trap_name : String,
  try_name : String,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
  context : String,
) -> &@IR.Value? raise {
  let ptr = self.lower_as_value(
    target,
    env,
    mut_env,
    loops,
    context + " argument",
  )
  match self.try_handlers {
    [] => Some(self.call_runtime(trap_name, [ptr]))
    _ => {
      let func = self.builder.getInsertFunction()
      let out_slot = self.builder.createAlloca(
        self.alloca_type(result_ty),
        name=self.fresh_name("parse_out"),
      )
      let ok = self.call_runtime(try_name, [ptr, out_slot])
      let ok_bb = self.add_block(func, "parse_ok")
      let fail_bb = self.add_block(func, "parse_fail")
      let merge_bb = self.add_block(func, "parse_merge")
      let handler = self.try_handlers[self.try_handlers.length() - 1]
      if !self.block_terminated() {
        // `*_try` returns an `i32` flag (1 = success); `CondBr`
        // needs an `i1`.
        let ok_flag = self.builder.createICmpNE(
          ok,
          (self.ctx.getConstInt32(0) : &@IR.Value),
        )
        let _ = self.builder.createCondBr(ok_flag, ok_bb, fail_bb)
      }
      self.builder.setInsertPoint(fail_bb)
      let msg = self.call_runtime_ptr("mb_parse_error", [])
      let _ = self.builder.createBr(self.store_raise_channel(msg, handler))
      self.builder.setInsertPoint(ok_bb)
      let value = self.builder.createLoad(self.alloca_type(result_ty), out_slot)
      let _ = self.builder.createBr(merge_bb)
      self.builder.setInsertPoint(merge_bb)
      Some(value)
    }
  }
}

///|
/// Shared fallible-I/O branch shape (mirrors `lower_parse`'s `try`
/// path): `ok` is the runtime's `i32` success flag; `fail_bb`
/// routes the fresh `Failure` message from `mb_parse_error`
/// through the raise channel and `ok_bb` continues. When
/// `out_slot` is `Some`, the payload stored there is loaded and
/// returned (the `read_file` shape); `None` is the `write_file`
/// shape, which produces no value. Typecheck guarantees an
/// enclosing `try` / `raise` function, so `try_handlers` is
/// non-empty here.
fn Lowerer::branch_on_io_result(
  self : Lowerer,
  ok : &@IR.Value,
  out_slot : &@IR.Value?,
) -> &@IR.Value? raise {
  let func = self.builder.getInsertFunction()
  let ok_bb = self.add_block(func, "io_ok")
  let fail_bb = self.add_block(func, "io_fail")
  let merge_bb = self.add_block(func, "io_merge")
  let handler = self.try_handlers[self.try_handlers.length() - 1]
  if !self.block_terminated() {
    let ok_flag = self.builder.createICmpNE(
      ok,
      (self.ctx.getConstInt32(0) : &@IR.Value),
    )
    let _ = self.builder.createCondBr(ok_flag, ok_bb, fail_bb)
  }
  self.builder.setInsertPoint(fail_bb)
  let msg = self.call_runtime_ptr("mb_parse_error", [])
  let _ = self.builder.createBr(self.store_raise_channel(msg, handler))
  self.builder.setInsertPoint(ok_bb)
  let loaded = match out_slot {
    Some(slot) => Some(self.builder.createLoad(self.ptr_ty, slot))
    None => None
  }
  let _ = self.builder.createBr(merge_bb)
  self.builder.setInsertPoint(merge_bb)
  loaded
}

///|
/// Lower `getenv(key)` (core `env::get_env_var`): the vendored
/// `moonbit_rt_get_env_var` takes the key as a UTF-8 Bytes value
/// (on non-Windows) and reports presence through an `exists` flag.
/// The key is converted to Bytes, handed over, and the fresh Bytes
/// result is decoded back to a `String` only on the `Some` path;
/// the `None` path drops the immortal empty Bytes. Typecheck
/// guarantees `key : String`.
fn Lowerer::lower_getenv(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let key_string = self.lower_as_value(
    target, env, mut_env, loops, "'getenv' argument",
  )
  // The vendored `moonbit_rt_get_env_var` takes a UTF-8 Bytes key
  // on non-Windows; convert the String first.
  let key = self.call_runtime_ptr("mb_bytes_from_string", [key_string])
  let exists_slot = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("getenv_exists"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    exists_slot,
  )
  let value = self.call_runtime_ptr("moonbit_rt_get_env_var", [key, exists_slot])
  // The vendored entry point only borrows its key argument.
  let _ = self.call_runtime("moonbit_decref", [key])
  let exists = self.builder.createLoad(self.i32_ty, exists_slot)
  let func = self.builder.getInsertFunction()
  let some_bb = self.add_block(func, "getenv_some")
  let none_bb = self.add_block(func, "getenv_none")
  let merge_bb = self.add_block(func, "getenv_merge")
  let has_value = self.builder.createICmpNE(
    exists,
    (self.ctx.getConstInt32(0) : &@IR.Value),
  )
  if !self.block_terminated() {
    let _ = self.builder.createCondBr(has_value, some_bb, none_bb)
  }
  self.builder.setInsertPoint(some_bb)
  // The Bytes value is decoded by the runtime into a fresh String
  // via `mb_utf8_to_string` (see `runtime.c`); here we simply keep
  // the fresh owned Bytes result and wrap it: the decode step is
  // performed by `mb_fs_read_file`-style helpers only for files, so
  // `getenv` keeps the Bytes payload and converts it in place with
  // the string builder used for literals (ASCII-faithful subset).
  let string_value = self.call_runtime_ptr("mb_string_from_bytes", [value])
  let some_result = self.make_option_value(ResString, Some(string_value))
  let _ = self.builder.createBr(merge_bb)
  self.builder.setInsertPoint(none_bb)
  let _ = self.call_runtime("moonbit_decref", [value])
  let none_result = self.make_option_value(ResString, None)
  let _ = self.builder.createBr(merge_bb)
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.ptr_ty,
    name=self.fresh_name("getenv_result"),
  )
  let _ = result.addIncoming(some_result, some_bb)
  let _ = result.addIncoming(none_result, none_bb)
  Some(result)
}

///|
/// Lower `setenv(key, value)` (core `env::set_env_var`): both
/// arguments are converted to UTF-8 Bytes and handed over to the
/// vendored `moonbit_rt_set_env_var`.
fn Lowerer::lower_setenv(
  self : Lowerer,
  key : TypedExpr,
  value : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let key_string = self.lower_as_value(key, env, mut_env, loops, "'setenv' key")
  let value_string = self.lower_as_value(
    value, env, mut_env, loops, "'setenv' value",
  )
  let key_value = self.call_runtime_ptr("mb_bytes_from_string", [key_string])
  let value_value = self.call_runtime_ptr("mb_bytes_from_string", [value_string])
  let _ = self.call_runtime("moonbit_rt_set_env_var", [key_value, value_value])
  // The vendored entry point only borrows its arguments.
  let _ = self.call_runtime("moonbit_decref", [key_value])
  let _ = self.call_runtime("moonbit_decref", [value_value])
  None
}

///|
/// Lower `unsetenv(key)` (core `env::unset_env_var`).
fn Lowerer::lower_unsetenv(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let key_string = self.lower_as_value(
    target, env, mut_env, loops, "'unsetenv' argument",
  )
  let key = self.call_runtime_ptr("mb_bytes_from_string", [key_string])
  let _ = self.call_runtime("moonbit_rt_unset_env_var", [key])
  // The vendored entry point only borrows its argument.
  let _ = self.call_runtime("moonbit_decref", [key])
  None
}

///|
/// Lower `read_file(path)` (synchronous subset of core `fs`):
/// `mb_fs_read_file` returns `1` and stores a fresh String in the
/// out slot on success, or `0` with a fresh `Failure` message for
/// the raise channel. Typecheck guarantees an enclosing `try` /
/// `raise` function, so `try_handlers` is non-empty here.
fn Lowerer::lower_file_read(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let path = self.lower_as_value(
    target, env, mut_env, loops, "'read_file' argument",
  )
  let out_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("read_file_out"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstPointerNull(self.ptr_ty) : &@IR.Value),
    out_slot,
  )
  let ok = self.call_runtime("mb_fs_read_file", [path, out_slot])
  self.branch_on_io_result(ok, Some(out_slot))
}

///|
/// Lower `write_file(path, data)` (synchronous subset of core
/// `fs`): `mb_fs_write_file` returns `1` on success or `0` with a
/// fresh `Failure` message. Typecheck guarantees an enclosing
/// `try` / `raise` function.
fn Lowerer::lower_file_write(
  self : Lowerer,
  path : TypedExpr,
  data : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let path_value = self.lower_as_value(
    path, env, mut_env, loops, "'write_file' path",
  )
  let data_value = self.lower_as_value(
    data, env, mut_env, loops, "'write_file' data",
  )
  let ok = self.call_runtime("mb_fs_write_file", [path_value, data_value])
  let _ = self.branch_on_io_result(ok, None)
  None
}

///|
/// Lower `file_exists(path)` (core `fs::exists` semantics):
/// `mb_fs_exists` returns `1` / `0` and never raises.
fn Lowerer::lower_file_exists(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let path = self.lower_as_value(
    target, env, mut_env, loops, "'file_exists' argument",
  )
  let flag = self.call_runtime("mb_fs_exists", [path])
  Some(
    self.builder.createICmpNE(flag, (self.ctx.getConstInt32(0) : &@IR.Value)),
  )
}

///|
/// Lower `raise <Failure>`: store the payload into the innermost
/// `try`'s payload slot and branch to its catch block. The raise is
/// `ResNever`, so the current block is terminated and nothing is
/// returned. Typecheck guarantees an enclosing `try`; the defensive
/// `mb_abort` path is unreachable.
fn Lowerer::lower_raise(
  self : Lowerer,
  value : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let payload = self.lower_as_value(
    value, env, mut_env, loops, "'raise' payload",
  )
  match self.try_handlers {
    [] => {
      let _ = self.call_runtime("moonbit_decref", [payload])
      let _ = self.builder.createCall(self.runtime_func("mb_abort"), [])
      None
    }
    _ => {
      let handler = self.try_handlers[self.try_handlers.length() - 1]
      // Store the payload into the global `raise` channel (or the
      // innermost `try`'s payload slot) and branch to the handler.
      let _ = self.builder.createBr(self.store_raise_channel(payload, handler))
      None
    }
  }
}

///|
/// Lower `try <body> catch { <cases> }`. The body is lowered with
/// this `try` pushed on `try_handlers`; a normal fall-through stores
/// its value in a result slot and branches to the merge. A `raise`
/// (or a fallible `parse_*`) inside the body stores the payload in
/// the payload slot and branches to the catch block, which matches
/// the payload against the cases exactly like `TEMatch` (a single
/// unguarded catch-all is a direct bind) and stores the handler's
/// value in the same result slot. The merge loads the result slot,
/// so normal and caught paths join without a PHI. Early exits
/// (`return`/`break`/`continue`) inside the body terminate their
/// own blocks and never reach the merge, exactly as in
/// `lower_handle` — the result slot is simply never stored on
/// those paths. `drop_scopes` are deliberately *not* unwound on
/// the raise path: `TERaise` is lowered after evaluating its
/// payload, and the catch block runs in the enclosing scope, so
/// bindings opened inside the body keep their normal LIFO drop
/// when the body falls through; a raise skips those drops (the
/// subset has no destructors, and the acceptance programs do not
/// rely on drops of body-local bindings on the raise path).
fn Lowerer::lower_try(
  self : Lowerer,
  body : TypedExpr,
  cases : Array[TypedMatchCase],
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let func = self.builder.getInsertFunction()
  let result_slot = self.builder.createAlloca(
    self.alloca_type(body.ty),
    name=self.fresh_name("try_result"),
  )
  let payload_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("try_payload"),
  )
  let body_bb = self.add_block(func, "try_body")
  let catch_bb = self.add_block(func, "try_catch")
  let merge_bb = self.add_block(func, "try_merge")
  let _ = self.builder.createBr(body_bb)
  self.builder.setInsertPoint(body_bb)
  self.try_handlers.push({ payload_slot, catch_bb, raise_exit: false, })
  let body_value = self.lower_expr(body, env, mut_env, loops)
  let _ = self.try_handlers.pop()
  let body_end = self.builder.getInsertBlock()
  let body_reaches = body_end.getTerminator() is None
  if body_reaches {
    match body.ty {
      ResUnit => ()
      _ =>
        match body_value {
          Some(value) => {
            let _ = self.builder.createStore(value, result_slot)
          }
          None =>
            raise FrontendError(
              "internal lowering error: try body produced no value",
            )
        }
    }
    let _ = self.builder.createBr(merge_bb)
  }
  // Catch block: match the payload (a String) against the cases.
  self.builder.setInsertPoint(catch_bb)
  let payload_value = self.builder.createLoad(self.ptr_ty, payload_slot)
  // A single unguarded catch-all (`_ => ...` / `msg => ...`) binds
  // directly; no test chain is needed.
  let last_case = cases[cases.length() - 1]
  if cases.length() == 1 &&
    is_catch_all(last_case.pattern) &&
    last_case.guard_ is None {
    let body_env = env.copy()
    let scope : Array[OwnedBinding] = []
    let depth_before = self.drop_scopes.length()
    self.drop_scopes.push(scope)
    self.bind_pattern(
      last_case.pattern,
      ResString,
      payload_value,
      body_env,
      scope,
      loops,
    )
    let handler_value = self.lower_expr(
      last_case.body,
      body_env,
      mut_env,
      loops,
    )
    if !self.block_terminated() {
      if self.drop_scopes.length() > depth_before {
        let _ = self.pop_scope()
      }
      self.drop_value(ResString, payload_value)
      self.drop_scope(scope)
      match body.ty {
        ResUnit => ()
        _ =>
          match handler_value {
            Some(value) => {
              let _ = self.builder.createStore(value, result_slot)
            }
            None =>
              raise FrontendError(
                "internal lowering error: catch handler produced no value",
              )
          }
      }
      let _ = self.builder.createBr(merge_bb)
    }
    if body_reaches {
      self.builder.setInsertPoint(merge_bb)
    } else {
      // Body never falls through (all paths raise/return): the
      // merge is only reachable from the catch block; stay there.
      self.builder.setInsertPoint(merge_bb)
    }
    return match body.ty {
      ResUnit => None
      _ => Some(self.builder.createLoad(self.alloca_type(body.ty), result_slot))
    }
  }
  // General chain, mirroring `TEMatch`: sequential tests, guard
  // fall-through, handler value into the result slot, then merge.
  let trap_bb = self.add_block(func, "try_trap")
  let test_blocks : Array[@IR.BasicBlock] = []
  let body_blocks : Array[@IR.BasicBlock] = []
  for _ in 0..<cases.length() {
    test_blocks.push(self.add_block(func, "try_test"))
    body_blocks.push(self.add_block(func, "try_case"))
  }
  let _ = self.builder.createBr(test_blocks[0])
  for i in 0..<cases.length() {
    let case_ = cases[i]
    let next_test = if i + 1 < cases.length() {
      test_blocks[i + 1]
    } else {
      trap_bb
    }
    self.builder.setInsertPoint(test_blocks[i])
    if !is_catch_all(case_.pattern) {
      self.test_pattern(case_.pattern, ResString, payload_value, next_test)
    }
    if self.builder.getInsertBlock() != body_blocks[i] {
      let _ = self.builder.createBr(body_blocks[i])
    }
    self.builder.setInsertPoint(body_blocks[i])
    let body_env = env.copy()
    let scope : Array[OwnedBinding] = []
    self.bind_pattern(
      case_.pattern,
      ResString,
      payload_value,
      body_env,
      scope,
      loops,
    )
    let depth_before = self.drop_scopes.length()
    self.drop_scopes.push(scope)
    match case_.guard_ {
      Some(guard_expr) => {
        let guard_value = self.lower_as_value(
          guard_expr, body_env, mut_env, loops, "try/catch guard",
        )
        let body_after_guard = self.add_block(func, "try_guard_body")
        if !self.block_terminated() {
          let _ = self.builder.createCondBr(
            guard_value, body_after_guard, next_test,
          )
        }
        self.builder.setInsertPoint(body_after_guard)
      }
      None => ()
    }
    let handler_value = self.lower_expr(case_.body, body_env, mut_env, loops)
    if !self.block_terminated() {
      if self.drop_scopes.length() > depth_before {
        let _ = self.pop_scope()
      }
      self.drop_value(ResString, payload_value)
      self.drop_scope(scope)
      match body.ty {
        ResUnit => ()
        _ =>
          match handler_value {
            Some(value) => {
              let _ = self.builder.createStore(value, result_slot)
            }
            None =>
              raise FrontendError(
                "internal lowering error: catch handler produced no value",
              )
          }
      }
      let _ = self.builder.createBr(merge_bb)
    }
  }
  self.builder.setInsertPoint(trap_bb)
  self.trap_ret()
  self.builder.setInsertPoint(merge_bb)
  match body.ty {
    ResUnit => None
    _ => Some(self.builder.createLoad(self.alloca_type(body.ty), result_slot))
  }
}

///|
/// Lower `xs.push(v)` for a `let mut` array `xs`. The runtime grows
/// the array into a fresh object (taking ownership of the loaded
/// reference and of the value's owned reference) and returns a fresh
/// owned reference, which is stored back into the alloca; the binding
/// still owns exactly one reference, so the scope drop stays correct.
/// Lower `xs.get(i)`: `Some(elem)` when `0 <= i < length`, else
/// `None`. The check is a signed range test, so negative indices and
/// indices past the end yield `None` (never a trap); a `Some`
/// payload takes a fresh owned reference (incref, like an index
/// read). The `Option[T]` instance is materialized by typecheck;
/// its layout id is looked up here.
fn Lowerer::lower_get(
  self : Lowerer,
  target : TypedExpr,
  index : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResArray(elem)
    | ResFixedArray(elem)
    | ResUninitializedArray(elem)
    | ResArrayView(elem)
    | ResMutArrayView(elem)
    | ResReadOnlyArray(elem) => elem
    ResBytes | ResBytesView => ResByte
    ResString | ResStringView => ResUInt16
    _ =>
      raise FrontendError(
        "internal lowering error: '.get()' target is not an Array, FixedArray, ArrayView, MutArrayView, ReadOnlyArray, Bytes, BytesView, String or StringView",
      )
  }
  let is_view = match target.ty {
    ResArrayView(_) | ResMutArrayView(_) | ResBytesView => true
    _ => false
  }
  let array_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.get()' target",
  )
  let length_value = match target.ty {
    ResArray(_) => self.array_len_value(array_ptr)
    ResArrayView(_) | ResMutArrayView(_) | ResBytesView =>
      self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(array_ptr, 2, self.i32_ty),
      )
    ResStringView =>
      self.builder.createSub(
        self.builder.createLoad(
          self.i32_ty,
          self.view_field_ptr(array_ptr, 2, self.i32_ty),
        ),
        self.builder.createLoad(
          self.i32_ty,
          self.view_field_ptr(array_ptr, 1, self.i32_ty),
        ),
      )
    _ => self.builder.createLoad(self.i32_ty, self.header_meta_ptr(array_ptr))
  }
  let index_value = self.lower_as_value(
    index, env, mut_env, loops, "'.get()' index",
  )
  let cmp_lhs = index_value
  let cmp_rhs = length_value
  let in_range = self.builder.createAnd(
    self.builder.createICmpSGE(
      cmp_lhs,
      (self.ctx.getConstInt32(0) : &@IR.Value),
    ),
    self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
  )
  let func = self.builder.getInsertFunction()
  let some_bb = self.add_block(func, "get_some")
  let none_bb = self.add_block(func, "get_none")
  let merge_bb = self.add_block(func, "get_merge")
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, some_bb, none_bb)
  }
  self.builder.setInsertPoint(some_bb)
  let element = match target.ty {
    // A `Bytes` payload is `i8`; zero-extend the byte to the
    // `Byte` `i32` container (core `Bytes::get`).
    ResBytes => {
      let byte = self.builder.createLoad(
        (self.ctx.getInt8Ty() : &@IR.Type),
        self.element_ptr(
          array_ptr,
          (self.ctx.getInt8Ty() : &@IR.Type),
          index_value,
        ),
      )
      self.builder.createZExt(byte, (self.i32_ty : &@IR.IntegerType))
    }
    ResBytesView => {
      // `BytesView::get`: i8 payload at `start + index`.
      let byte = self.builder.createLoad(
        (self.ctx.getInt8Ty() : &@IR.Type),
        self.view_element_ptr(
          array_ptr,
          (self.ctx.getInt8Ty() : &@IR.Type),
          index_value,
        ),
      )
      self.builder.createZExt(byte, (self.i32_ty : &@IR.IntegerType))
    }
    ResString => {
      // `String::get` (core `%string.get_opt`): `i16` code unit at
      // the absolute index, zero-extended to the `UInt16` container.
      let unit = self.builder.createLoad(
        (self.i16_ty : &@IR.Type),
        self.element_ptr(array_ptr, (self.i16_ty : &@IR.Type), index_value),
      )
      self.zero_extend_i16(unit)
    }
    ResStringView => {
      // `StringView::get` (core `%stringview.get_opt`): `i16` code
      // unit at `start + index`, zero-extended.
      let unit = self.builder.createLoad(
        (self.i16_ty : &@IR.Type),
        self.view_element_ptr(array_ptr, (self.i16_ty : &@IR.Type), index_value),
      )
      self.zero_extend_i16(unit)
    }
    _ => {
      let elem_ptr = if is_view {
        self.view_element_ptr(array_ptr, self.elem_type(elem_ty), index_value)
      } else if (match target.ty {
          ResArray(_) => true
          _ => false
        }) {
        self.array_element_ptr(array_ptr, self.elem_type(elem_ty), index_value)
      } else {
        self.element_ptr(array_ptr, self.elem_type(elem_ty), index_value)
      }
      self.builder.createLoad(self.elem_type(elem_ty), elem_ptr)
    }
  }
  self.incref(elem_ty, element)
  let some_payload = self.variant_payload_type([res_to_ty(elem_ty)])
  let some_ptr = self.call_runtime_ptr("mb_regular_make_raw_tagged", [
    (
      self.ctx.getConstInt32(
        self.layout_variant_offset(expr_option_instance(elem_ty), 0),
      ) : &@IR.Value),
    (self.ctx.getConstInt32(0) : &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((some_payload : &@IR.Type)),
    ),
  ])
  let _ = self.builder.createStore(
    element,
    self.struct_field_ptr(some_ptr, some_payload, 0),
  )
  let some_end = self.builder.getInsertBlock()
  if some_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(none_bb)
  let none_payload = self.variant_payload_type([])
  let none_ptr = self.call_runtime_ptr("mb_regular_make_raw_tagged", [
    (
      self.ctx.getConstInt32(
        self.layout_variant_offset(expr_option_instance(elem_ty), 1),
      ) : &@IR.Value),
    (self.ctx.getConstInt32(1) : &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((none_payload : &@IR.Type)),
    ),
  ])
  let none_end = self.builder.getInsertBlock()
  if none_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.ptr_ty,
    name=self.fresh_name("get_result"),
  )
  let _ = result.addIncoming(some_ptr, some_end)
  let _ = result.addIncoming(none_ptr, none_end)
  self.drop_value(target.ty, array_ptr)
  Some((result : &@IR.Value))
}

///|
/// `Option[T]` instance name for element type `elem`, mirroring the
/// name typecheck materialized for `TEGet` results.
fn expr_option_instance(elem : ResTy) -> String raise FrontendError {
  "Option__" + encode_ty_key(res_to_ty(elem))
}

///|
/// Lower `xs.set(i, v)` for a `let mut` array `xs`, or `v.set(i, v)`
/// for a `let mut` `MutArrayView` `v`. The write is in place
/// through the slot's current object (no reallocation): an
/// out-of-bounds index traps via `mb_abort`, matching core's
/// `guard!` (the frontend has no raise/effects channel for it).
/// A view write passes through `buf[start + index]` into the
/// backing array; reference elements transfer the value's fresh
/// owned reference and the old element is released after the store.
fn Lowerer::lower_set(
  self : Lowerer,
  name : String,
  receiver_ty : ResTy,
  index : TypedExpr,
  value : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.set()' on unbound mutable '\{name}'",
      )
  }
  let elem_ty = value.ty
  let current = self.builder.createLoad(self.ptr_ty, slot)
  // A `MutArrayView` receiver bounds-checks against the view's
  // `length` field and writes through `buf[start + index]`; a plain
  // `Array` reads its header `meta` and writes in place.
  let is_mut_view = match receiver_ty {
    ResMutArrayView(_) => true
    _ => false
  }
  let length_value = if is_mut_view {
    self.builder.createLoad(
      self.i32_ty,
      self.view_field_ptr(current, 2, self.i32_ty),
    )
  } else {
    match receiver_ty {
      ResArray(_) => self.array_len_value(current)
      _ => self.builder.createLoad(self.i32_ty, self.header_meta_ptr(current))
    }
  }
  let index_value = self.lower_as_value(
    index, env, mut_env, loops, "'.set()' index",
  )
  let cmp_lhs = index_value
  let cmp_rhs = length_value
  let in_range = self.builder.createAnd(
    self.builder.createICmpSGE(
      cmp_lhs,
      (self.ctx.getConstInt32(0) : &@IR.Value),
    ),
    self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
  )
  let func = self.builder.getInsertFunction()
  let ok_bb = self.add_block(func, "set_ok")
  let trap_bb = self.add_block(func, "set_trap")
  let merge_bb = self.add_block(func, "set_merge")
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, ok_bb, trap_bb)
  }
  self.builder.setInsertPoint(trap_bb)
  self.trap_ret()
  self.builder.setInsertPoint(ok_bb)
  let is_bytes = match receiver_ty {
    ResBytes => true
    _ => false
  }
  let elem_ptr = if is_mut_view {
    self.view_element_ptr(current, self.elem_type(elem_ty), index_value)
  } else if is_bytes {
    // Frontend extension: a `let mut` `Bytes` writes its `i8`
    // payload in place (bounds-checked above, like `Array::set`).
    self.element_ptr(current, (self.ctx.getInt8Ty() : &@IR.Type), index_value)
  } else {
    match receiver_ty {
      ResArray(_) =>
        self.array_element_ptr(current, self.elem_type(elem_ty), index_value)
      _ => self.element_ptr(current, self.elem_type(elem_ty), index_value)
    }
  }
  let value_value = self.lower_as_value(
    value, env, mut_env, loops, "'.set()' value",
  )
  match receiver_ty {
    ResArray(ResStruct(name)) => {
      // Kind-3 inline storage: write the struct payload field by
      // field into the slot (incref'ing new counted fields), drop
      // the slot's previous counted fields, then drop the source
      // struct object.
      let payload_ty = self.struct_payload_type(name)
      let fields = match self.struct_fields.get(name) {
        Some(fields) => fields
        None =>
          raise FrontendError(
            "internal lowering error: unknown struct '\{name}'",
          )
      }
      let old_fields : Array[(ResTy, &@IR.Value)] = []
      let mut field_index = 0
      for field in fields {
        let field_res = self.res_of_decl_ty(field.ty)
        if is_counted_ty(field_res) {
          old_fields.push(
            (
              field_res,
              self.builder.createLoad(
                self.value_type(field_res),
                self.struct_field_ptr(elem_ptr, payload_ty, field_index),
              ),
            ),
          )
        }
        field_index = field_index + 1
      }
      field_index = 0
      for field in fields {
        let field_res = self.res_of_decl_ty(field.ty)
        let loaded = self.builder.createLoad(
          self.value_type(field_res),
          self.struct_field_ptr(value_value, payload_ty, field_index),
        )
        self.incref(field_res, loaded)
        let _ = self.builder.createStore(
          loaded,
          self.struct_field_ptr(elem_ptr, payload_ty, field_index),
        )
        field_index = field_index + 1
      }
      for (old_res, old_value) in old_fields {
        self.drop_value(old_res, old_value)
      }
      self.drop_value(ResStruct(name), value_value)
      let ok_end = self.builder.getInsertBlock()
      if ok_end.getTerminator() is None {
        let _ = self.builder.createBr(merge_bb)
      }
      self.builder.setInsertPoint(merge_bb)
      return None
    }
    _ => ()
  }
  let old_value : &@IR.Value? = if is_ref_elem(elem_ty) {
    Some(self.builder.createLoad(self.elem_type(elem_ty), elem_ptr))
  } else {
    None
  }
  let _ = self.builder.createStore(
    if is_bytes {
      self.builder.createTrunc(
        value_value,
        (self.ctx.getInt8Ty() : &@IR.IntegerType),
      )
    } else {
      value_value
    },
    elem_ptr,
  )
  match old_value {
    Some(old) => self.drop_value(elem_ty, old)
    None => ()
  }
  let ok_end = self.builder.getInsertBlock()
  if ok_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  None
}

///|
/// Lower `xs.contains(v)`: linear scan, comparing each element with
/// `==` (Int/Bool scalars directly; Strings through
/// `mb_string_range_equal`, the runtime's code-unit range compare).
/// The needle's fresh owned reference is held for the whole scan and
/// released at the end.
fn Lowerer::lower_array_contains(
  self : Lowerer,
  target : TypedExpr,
  value : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResArray(elem)
    | ResFixedArray(elem)
    | ResUninitializedArray(elem)
    | ResArrayView(elem)
    | ResMutArrayView(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.contains()' target is not an Array, FixedArray, ArrayView or MutArrayView",
      )
  }
  let is_view = match target.ty {
    ResArrayView(_) | ResMutArrayView(_) => true
    _ => false
  }
  let array_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.contains()' target",
  )
  let length_value = match target.ty {
    ResArrayView(_) | ResMutArrayView(_) =>
      self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(array_ptr, 2, self.i32_ty),
      )
    ResArray(_) => self.array_len_value(array_ptr)
    _ => self.builder.createLoad(self.i32_ty, self.header_meta_ptr(array_ptr))
  }
  let needle = self.lower_as_value(
    value, env, mut_env, loops, "'.contains()' value",
  )
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("contains_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "contains_cond")
  let body_bb = self.add_block(func, "contains_body")
  let found_bb = self.add_block(func, "contains_found")
  let step_bb = self.add_block(func, "contains_step")
  let miss_bb = self.add_block(func, "contains_miss")
  let merge_bb = self.add_block(func, "contains_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, miss_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let elem_ptr = if is_view {
    self.view_element_ptr(array_ptr, self.elem_type(elem_ty), index_value)
  } else {
    match target.ty {
      ResArray(_) =>
        self.array_element_ptr(array_ptr, self.elem_type(elem_ty), index_value)
      _ => self.element_ptr(array_ptr, self.elem_type(elem_ty), index_value)
    }
  }
  let element = self.builder.createLoad(self.elem_type(elem_ty), elem_ptr)
  let is_match = match elem_ty {
    ResInt
    | ResInt64
    | ResUInt
    | ResUInt64
    | ResInt16
    | ResUInt16
    | ResByte
    | ResChar => {
      let lhs = element
      let rhs = needle
      self.builder.createICmpEQ(lhs, rhs)
    }
    ResFloat | ResDouble => self.builder.createFCmpOEQ(element, needle)
    ResBool => self.builder.createICmpEQ(element, needle)
    ResString => {
      // Fresh owned references for both operands; the range-equal
      // runtime takes ownership of both and decrefs them after
      // reading, so the scan's `needle` survives for the next round.
      self.incref(ResString, element)
      self.incref(ResString, needle)
      self.call_runtime("mb_string_range_equal", [
        element,
        (self.ctx.getConstInt32(0) : &@IR.Value),
        needle,
        (self.ctx.getConstInt32(0) : &@IR.Value),
        self.builder.createLoad(self.i32_ty, self.header_meta_ptr(needle)),
      ])
    }
    _ =>
      raise FrontendError(
        "internal lowering error: '.contains()' element type \{res_name(elem_ty)}",
      )
  }
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(is_match, found_bb, step_bb)
  }
  self.builder.setInsertPoint(found_bb)
  let found_end = self.builder.getInsertBlock()
  if found_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(miss_bb)
  let miss_end = self.builder.getInsertBlock()
  if miss_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.i1_ty,
    name=self.fresh_name("contains_result"),
  )
  let _ = result.addIncoming((self.ctx.getConstTrue() : &@IR.Value), found_end)
  let _ = result.addIncoming((self.ctx.getConstFalse() : &@IR.Value), miss_end)
  self.drop_value(value.ty, needle)
  self.drop_value(target.ty, array_ptr)
  Some((result : &@IR.Value))
}

///|
/// Lower `xs[start:end]` (a read-only `ArrayView[T]`): core's
/// `_[_:_]` alias of `clamped_view` — `start` and `end` are each
/// clamped into `[0, length]`, then `hi = max(hi, lo)` so an
/// inverted range yields an empty view at `lo`; never traps.
/// `start` defaults to 0, `end` to the target's length. The sub-view
/// is built with the shared `construct_view` helper, reusing the
/// same branch+PHI `clamp_to_range` clamping as
/// `lower_array_clamped_view` / `lower_clamped_view`. For an
/// `Array`/`FixedArray` target the fresh owned reference transfers
/// into the view (no extra incref); for a view target (`ArrayView`
/// or `MutArrayView`) `buf` is rebased onto the original backing
/// array (`base_start + lo`), incref'd, and the source view is
/// dropped via `drop_value` (a plain `moonbit_decref`).
/// Distinct from `lower_view`'s trap-checked skeleton used by
/// `exact_view` / `mut_view` — those keep their trap semantics.
fn Lowerer::lower_array_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let is_source_view = match target.ty {
    ResArrayView(_) | ResMutArrayView(_) => true
    _ => false
  }
  let target_ptr = self.lower_as_value(
    target, env, mut_env, loops, "view target",
  )
  let length_value = match target.ty {
    ResArrayView(_) | ResMutArrayView(_) =>
      self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target_ptr, 2, self.i32_ty),
      )
    ResArray(_) => self.array_len_value(target_ptr)
    _ => self.builder.createLoad(self.i32_ty, self.header_meta_ptr(target_ptr))
  }
  let start_value = match start_opt {
    Some(start_expr) =>
      self.lower_as_value(start_expr, env, mut_env, loops, "view start")
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let end_value = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(end_expr, env, mut_env, loops, "view end")
    None => length_value
  }
  let lo = self.clamp_to_range(start_value, length_value, "slice_clamped_lo")
  let hi_raw = self.clamp_to_range(end_value, length_value, "slice_clamped_hi")
  // hi = max(hi, lo): inverted ranges collapse to an empty view at lo.
  let func = self.builder.getInsertFunction()
  let hi_bb = self.add_block(func, "slice_clamped_hi_ok")
  let lo_bb = self.add_block(func, "slice_clamped_hi_empty")
  let merge_bb = self.add_block(func, "slice_clamped_hi_merge")
  let hi_ok = self.builder.createICmpSGT(hi_raw, lo)
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(hi_ok, hi_bb, lo_bb)
  }
  self.builder.setInsertPoint(hi_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(lo_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let hi = self.builder.createPHI(
    self.i32_ty,
    name=self.fresh_name("slice_clamped_hi"),
  )
  let _ = hi.addIncoming(hi_raw, hi_bb)
  let _ = hi.addIncoming(lo, lo_bb)
  let view_length = self.builder.createSub(hi, lo)
  if is_source_view {
    // Rebase onto the original backing array: read `buf`/`start`
    // from the source view, then release the source view (which
    // drops its own `buf` reference). The new view incref's `buf`.
    let buf = self.builder.createLoad(
      self.ptr_ty,
      self.view_field_ptr(target_ptr, 0, self.ptr_ty),
    )
    let base_start = self.builder.createLoad(
      self.i32_ty,
      self.view_field_ptr(target_ptr, 1, self.i32_ty),
    )
    let view_ptr = self.construct_view(
      "ArrayView",
      buf,
      self.builder.createAdd(base_start, lo),
      view_length,
    )
    // `buf` is an `Array[T]` payload pointer: take a fresh owned
    // reference for the new view (the source view's reference is
    // released by the drop below).
    let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [buf])
    self.drop_value(target.ty, target_ptr)
    Some(view_ptr)
  } else if (match target.ty {
      ResArray(_) => true
      _ => false
    }) {
    // An `Array[T]` shell's view borrows the shell's backing `buf`
    // payload (the shell itself is released below; the view takes
    // its own reference to the payload).
    let buf = self.array_buf_ptr(target_ptr)
    let view_ptr = self.construct_view("ArrayView", buf, lo, view_length)
    let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [buf])
    self.drop_value(target.ty, target_ptr)
    Some(view_ptr)
  } else {
    // Transfer the target's fresh owned reference into the view.
    Some(self.construct_view("ArrayView", target_ptr, lo, view_length))
  }
}

///|
/// Lower `xs.mut_view(start~, end?)` (core `Array::mut_view`) or
/// `v.mut_view(start~, end?)` (core `MutArrayView::mut_view`): the
/// writable counterpart of `lower_array_view`. Same bounds check
/// and `{ buf, start, length }` shape, but the object is allocated
/// under the `MutArrayView` layout id so writes are allowed.
/// Deriving from a `MutArrayView` rebases onto the original backing
/// array; deriving from an `Array` transfers the fresh owned
/// reference. Read-only `ArrayView` sources are rejected at
/// typecheck.
fn Lowerer::lower_mut_array_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  self.lower_view(
    target, start_opt, end_opt, "MutArrayView", env, mut_env, loops,
  )
}

///|
/// Lower `v.exact_view(start~, end?)` (core `Array::exact_view` /
/// `ArrayView::exact_view` / `MutArrayView::exact_view`): a
/// bounds-checked read-only `ArrayView` into a sub-range of the
/// receiver, bounds relative to the receiver. Delegates to the
/// shared `lower_view` trap-check skeleton, which transfers an
/// `Array` receiver's fresh owned reference and rebases a view
/// receiver (`base_start + start`) before dropping it.
fn Lowerer::lower_exact_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  match target.ty {
    ResString =>
      self.lower_string_exact_view(
        target, start_opt, end_opt, env, mut_env, loops,
      )
    ResStringView =>
      self.lower_string_view_exact_view(
        target, start_opt, end_opt, env, mut_env, loops,
      )
    _ =>
      self.lower_view(
        target, start_opt, end_opt, "ArrayView", env, mut_env, loops,
      )
  }
}

///|
/// Lower `s.exact_view(start?, end?)` (core `String::exact_view`,
/// `%string.view`): validate `0 <= start <= end <= len` and that
/// neither cut lands on a trailing surrogate (core
/// `unsafe_exact_start_offset` / `unsafe_exact_end_offset`), trap
/// via `mb_abort` otherwise. The string's fresh owned reference
/// transfers into the new view. `start` defaults to 0, `end` to
/// the string length.
fn Lowerer::lower_string_exact_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let str_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.exact_view()' target",
  )
  let len = self.builder.createLoad(self.i32_ty, self.header_meta_ptr(str_ptr))
  let start_value = match start_opt {
    Some(start_expr) =>
      self.lower_as_value(
        start_expr, env, mut_env, loops, "'.exact_view()' start",
      )
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let end_value = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(end_expr, env, mut_env, loops, "'.exact_view()' end")
    None => len
  }
  let func = self.builder.getInsertFunction()
  let check_end_bb = self.add_block(func, "string_exact_view_check_end")
  let check_len_bb = self.add_block(func, "string_exact_view_check_len")
  let ok_bb = self.add_block(func, "string_exact_view_ok")
  let trap_bb = self.add_block(func, "string_exact_view_trap")
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSGE(
        start_value,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      ),
      check_end_bb,
      trap_bb,
    )
  }
  self.builder.setInsertPoint(check_end_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSLE(start_value, end_value),
      check_len_bb,
      trap_bb,
    )
  }
  self.builder.setInsertPoint(check_len_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSLE(end_value, len),
      ok_bb,
      trap_bb,
    )
  }
  self.builder.setInsertPoint(trap_bb)
  self.trap_ret()
  self.builder.setInsertPoint(ok_bb)
  self.string_exact_cut_trap(
    str_ptr,
    start_value,
    end_value,
    (self.ctx.getConstInt32(0) : &@IR.Value),
    start_value,
    len,
    "string_exact_view",
  )
  Some(self.construct_string_view(str_ptr, start_value, end_value))
}

///|
/// Lower `v.exact_view(start?, end?)` (core `StringView::exact_view`,
/// `%stringview.view`): validate `base <= abs_start <= abs_end <=
/// end_bound` (relative offsets) and that neither cut lands on a
/// trailing surrogate, trap via `mb_abort` otherwise. The backing
/// string is incref'd for the new view and the source view is
/// dropped. `start` defaults to 0, `end` to the view's `end`.
fn Lowerer::lower_string_view_exact_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let view_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.exact_view()' target",
  )
  let str_ptr = self.builder.createLoad(
    self.ptr_ty,
    self.view_field_ptr(view_ptr, 0, self.ptr_ty),
  )
  let base_start = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 1, self.i32_ty),
  )
  let base_end = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 2, self.i32_ty),
  )
  let len = self.builder.createLoad(self.i32_ty, self.header_meta_ptr(str_ptr))
  let rel_start = match start_opt {
    Some(start_expr) =>
      self.lower_as_value(
        start_expr, env, mut_env, loops, "'.exact_view()' start",
      )
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let abs_start = self.builder.createAdd(base_start, rel_start)
  let abs_end = match end_opt {
    Some(end_expr) => {
      let rel_end = self.lower_as_value(
        end_expr, env, mut_env, loops, "'.exact_view()' end",
      )
      self.builder.createAdd(base_start, rel_end)
    }
    None => base_end
  }
  let func = self.builder.getInsertFunction()
  let check_end_bb = self.add_block(func, "stringview_exact_view_check_end")
  let check_len_bb = self.add_block(func, "stringview_exact_view_check_len")
  let ok_bb = self.add_block(func, "stringview_exact_view_ok")
  let trap_bb = self.add_block(func, "stringview_exact_view_trap")
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSGE(abs_start, base_start),
      check_end_bb,
      trap_bb,
    )
  }
  self.builder.setInsertPoint(check_end_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSLE(abs_start, abs_end),
      check_len_bb,
      trap_bb,
    )
  }
  self.builder.setInsertPoint(check_len_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSLE(abs_end, base_end),
      ok_bb,
      trap_bb,
    )
  }
  self.builder.setInsertPoint(trap_bb)
  self.trap_ret()
  self.builder.setInsertPoint(ok_bb)
  // Core probes only when `0 < start < len` / `rel_lo < end < len`
  // (relative), i.e. `base < abs_start < len` / `abs_start <
  // abs_end < len` in absolute terms.
  self.string_exact_cut_trap(
    str_ptr, abs_start, abs_end, base_start, abs_start, len, "stringview_exact_view",
  )
  let sub_view = self.construct_string_view(str_ptr, abs_start, abs_end)
  let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [str_ptr])
  self.drop_value(target.ty, view_ptr)
  Some(sub_view)
}

///|
/// Trap when a string exact-view cut lands on a trailing surrogate,
/// mirroring core `unsafe_exact_start_offset` /
/// `unsafe_exact_end_offset`: the `start` cut is probed only when
/// `start_lo < start < len`, the `end` cut only when
/// `end_lo < end < len` (for `String`, `start_lo`/`end_lo` are 0 /
/// the start cut; for `StringView`, `base` / the absolute start
/// cut). Both probes are range-guarded so the unit load stays in
/// range. The insertion point is left in the `done` block.
fn Lowerer::string_exact_cut_trap(
  self : Lowerer,
  str_ptr : &@IR.Value,
  start_value : &@IR.Value,
  end_value : &@IR.Value,
  start_lo : &@IR.Value,
  end_lo : &@IR.Value,
  len : &@IR.Value,
  tag : String,
) -> Unit raise {
  let func = self.builder.getInsertFunction()
  let probe_start_bb = self.add_block(func, tag + "_probe_start")
  let after_start_bb = self.add_block(func, tag + "_after_start")
  let trap_start_bb = self.add_block(func, tag + "_trap_start")
  let probe_end_bb = self.add_block(func, tag + "_probe_end")
  let trap_end_bb = self.add_block(func, tag + "_trap_end")
  let done_bb = self.add_block(func, tag + "_done")
  let start_probe = self.builder.createAnd(
    self.builder.createICmpSGT(start_value, start_lo),
    self.builder.createICmpSLT(start_value, len),
  )
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(
      start_probe, probe_start_bb, after_start_bb,
    )
  }
  self.builder.setInsertPoint(probe_start_bb)
  let start_unit = self.string_unit_at(str_ptr, start_value)
  let start_is_trailing = self.builder.createAnd(
    self.builder.createICmpSGE(
      start_unit,
      (self.ctx.getConstInt32(0xDC00) : &@IR.Value),
    ),
    self.builder.createICmpSLE(
      start_unit,
      (self.ctx.getConstInt32(0xDFFF) : &@IR.Value),
    ),
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      start_is_trailing, trap_start_bb, after_start_bb,
    )
  }
  self.builder.setInsertPoint(trap_start_bb)
  self.trap_ret()
  self.builder.setInsertPoint(after_start_bb)
  let end_probe = self.builder.createAnd(
    self.builder.createICmpSGT(end_value, end_lo),
    self.builder.createICmpSLT(end_value, len),
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(end_probe, probe_end_bb, done_bb)
  }
  self.builder.setInsertPoint(probe_end_bb)
  let end_unit = self.string_unit_at(str_ptr, end_value)
  let end_is_trailing = self.builder.createAnd(
    self.builder.createICmpSGE(
      end_unit,
      (self.ctx.getConstInt32(0xDC00) : &@IR.Value),
    ),
    self.builder.createICmpSLE(
      end_unit,
      (self.ctx.getConstInt32(0xDFFF) : &@IR.Value),
    ),
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(end_is_trailing, trap_end_bb, done_bb)
  }
  self.builder.setInsertPoint(trap_end_bb)
  self.trap_ret()
  self.builder.setInsertPoint(done_bb)
}

///|
/// Shared body of `lower_array_view` / `lower_mut_array_view` /
/// `lower_exact_view`: validate the range (`0 <= start <= end <=
/// length`, trap via `mb_abort` otherwise), then allocate a headed
/// `struct { ptr buf, i32 start, i32 length }` object under
/// `layout_key`'s layout id. When the target is a view, `buf` is
/// rebased onto the original backing array (incref'd, source
/// dropped); for an `Array` target the fresh owned reference
/// transfers into the view.
fn Lowerer::lower_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  layout_key : String,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let is_source_view = match target.ty {
    ResArrayView(_) | ResMutArrayView(_) | ResBytesView => true
    _ => false
  }
  let target_ptr = self.lower_as_value(
    target, env, mut_env, loops, "view target",
  )
  let length_value = match target.ty {
    ResArrayView(_) | ResMutArrayView(_) | ResBytesView =>
      self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target_ptr, 2, self.i32_ty),
      )
    ResArray(_) => self.array_len_value(target_ptr)
    _ => self.builder.createLoad(self.i32_ty, self.header_meta_ptr(target_ptr))
  }
  let start_value = match start_opt {
    Some(start_expr) =>
      self.lower_as_value(start_expr, env, mut_env, loops, "view start")
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let end_value = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(end_expr, env, mut_env, loops, "view end")
    None => length_value
  }
  let start_lhs = start_value
  let start_rhs = (self.ctx.getConstInt32(0) : &@IR.Value)
  let end_lhs = end_value
  let end_rhs = length_value
  let range_ok = self.builder.createAnd(
    self.builder.createICmpSGE(start_lhs, start_rhs),
    self.builder.createAnd(
      self.builder.createICmpSLE(start_lhs, end_lhs),
      self.builder.createICmpSLE(end_lhs, end_rhs),
    ),
  )
  let func = self.builder.getInsertFunction()
  let ok_bb = self.add_block(func, "view_ok")
  let trap_bb = self.add_block(func, "view_trap")
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(range_ok, ok_bb, trap_bb)
  }
  self.builder.setInsertPoint(trap_bb)
  self.trap_ret()
  self.builder.setInsertPoint(ok_bb)
  let view_length = self.builder.createSub(end_value, start_value)
  if is_source_view {
    // Rebase onto the original backing array: read `buf`/`start`
    // from the source view, then release the source view (which
    // drops its own `buf` reference). The new view incref's `buf`.
    let buf = self.builder.createLoad(
      self.ptr_ty,
      self.view_field_ptr(target_ptr, 0, self.ptr_ty),
    )
    let base_start = self.builder.createLoad(
      self.i32_ty,
      self.view_field_ptr(target_ptr, 1, self.i32_ty),
    )
    let view_ptr = self.construct_view(
      layout_key,
      buf,
      self.builder.createAdd(base_start, start_value),
      view_length,
    )
    // `buf` is an `Array[T]` payload pointer: take a fresh owned
    // reference for the new view (the source view's reference is
    // released by the drop below).
    let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [buf])
    self.drop_value(target.ty, target_ptr)
    Some(view_ptr)
  } else if (match target.ty {
      ResArray(_) => true
      _ => false
    }) {
    // An `Array[T]` shell's view borrows the shell's backing `buf`
    // payload (the shell itself is released below; the view takes
    // its own reference to the payload).
    let buf = self.array_buf_ptr(target_ptr)
    let view_ptr = self.construct_view(
      layout_key, buf, start_value, view_length,
    )
    let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [buf])
    self.drop_value(target.ty, target_ptr)
    Some(view_ptr)
  } else {
    // Transfer the target's fresh owned reference into the view.
    Some(self.construct_view(layout_key, target_ptr, start_value, view_length))
  }
}

///|
/// Lower `v.start_offset()`: load the view's `start` field (field 1),
/// then release the fresh owned view reference, mirroring `TELength`.
/// Shared by `ArrayView` and `MutArrayView` (identical
/// `{ buf, start, length }` layout); `drop_value` dispatches on
/// `target.ty` to the matching drop helper.
fn Lowerer::lower_start_offset(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let view_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.start_offset()' target",
  )
  let offset = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 1, self.i32_ty),
  )
  if !self.block_terminated() {
    self.drop_value(target.ty, view_ptr)
  }
  Some(offset)
}

///|
/// Lower `v.unsafe_get(index)` (core `ArrayView::unsafe_get` /
/// `MutArrayView::unsafe_get`): unchecked `buf[start + index]`
/// load — no bounds check, no trap branch (out-of-bounds is UB).
/// The loaded element takes a fresh owned reference (counted
/// element types) and the view's fresh owned reference is released
/// via `drop_value`, which dispatches on `target.ty`.

///|
/// Lower `s.unsafe_range_equal(start, other, other_start, len)`
/// (core `String::unsafe_range_equal`, B-class intrinsic): the
/// runtime's `mb_string_range_equal` takes ownership of both
/// strings, so the fresh owned references from `lower_as_value`
/// are handed over directly and never dropped here.
fn Lowerer::lower_string_range_equal(
  self : Lowerer,
  target : TypedExpr,
  start : TypedExpr,
  other : TypedExpr,
  other_start : TypedExpr,
  len : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let target_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.unsafe_range_equal()' target",
  )
  let start_value = self.lower_as_value(
    start, env, mut_env, loops, "'.unsafe_range_equal()' start",
  )
  let other_ptr = self.lower_as_value(
    other, env, mut_env, loops, "'.unsafe_range_equal()' other",
  )
  let other_start_value = self.lower_as_value(
    other_start, env, mut_env, loops, "'.unsafe_range_equal()' other_start",
  )
  let len_value = self.lower_as_value(
    len, env, mut_env, loops, "'.unsafe_range_equal()' len",
  )
  Some(
    self.call_runtime("mb_string_range_equal", [
      target_ptr, start_value, other_ptr, other_start_value, len_value,
    ]),
  )
}

///|
fn Lowerer::lower_unsafe_get(
  self : Lowerer,
  target : TypedExpr,
  index : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  match target.ty {
    ResBytesView => {
      // `BytesView::unsafe_get`: i8 payload at `start + index`,
      // zero-extended to the `Byte` i32 container; no bounds check.
      let view_ptr = self.lower_as_value(
        target, env, mut_env, loops, "'.unsafe_get()' target",
      )
      let index_value = self.lower_as_value(
        index, env, mut_env, loops, "'.unsafe_get()' index",
      )
      let byte = self.builder.createLoad(
        (self.ctx.getInt8Ty() : &@IR.Type),
        self.view_element_ptr(
          view_ptr,
          (self.ctx.getInt8Ty() : &@IR.Type),
          index_value,
        ),
      )
      let element = self.builder.createZExt(
        byte,
        (self.i32_ty : &@IR.IntegerType),
      )
      if !self.block_terminated() {
        self.drop_value(target.ty, view_ptr)
      }
      return Some(element)
    }
    ResStringView => {
      // `StringView::unsafe_get`: unchecked `i16` code unit at
      // `start + index`, zero-extended; no bounds check.
      let view_ptr = self.lower_as_value(
        target, env, mut_env, loops, "'.unsafe_get()' target",
      )
      let index_value = self.lower_as_value(
        index, env, mut_env, loops, "'.unsafe_get()' index",
      )
      let unit = self.builder.createLoad(
        (self.i16_ty : &@IR.Type),
        self.view_element_ptr(view_ptr, (self.i16_ty : &@IR.Type), index_value),
      )
      let element = self.zero_extend_i16(unit)
      if !self.block_terminated() {
        self.drop_value(target.ty, view_ptr)
      }
      return Some(element)
    }
    ResString => {
      // `String::unsafe_get`: unchecked `i16` code unit at the
      // absolute index (the backing string is the `String`
      // itself, `start == 0`), zero-extended; no bounds check.
      let string_ptr = self.lower_as_value(
        target, env, mut_env, loops, "'.unsafe_get()' target",
      )
      let index_value = self.lower_as_value(
        index, env, mut_env, loops, "'.unsafe_get()' index",
      )
      let unit = self.builder.createLoad(
        (self.i16_ty : &@IR.Type),
        self.element_ptr(string_ptr, (self.i16_ty : &@IR.Type), index_value),
      )
      let element = self.zero_extend_i16(unit)
      if !self.block_terminated() {
        self.drop_value(target.ty, string_ptr)
      }
      return Some(element)
    }
    _ => ()
  }
  match target.ty {
    ResArray(elem) => {
      // `Array::unsafe_get`: direct `buf[index]` load — no
      // bounds check, no view rebase. The loaded element takes
      // a fresh owned reference and the array's fresh owned
      // reference is released.
      let array_ptr = self.lower_as_value(
        target, env, mut_env, loops, "'.unsafe_get()' target",
      )
      let index_value = self.lower_as_value(
        index, env, mut_env, loops, "'.unsafe_get()' index",
      )
      let element = self.builder.createLoad(
        self.elem_type(elem),
        self.element_ptr(array_ptr, self.elem_type(elem), index_value),
      )
      self.incref(elem, element)
      if !self.block_terminated() {
        self.drop_value(target.ty, array_ptr)
      }
      return Some(element)
    }
    _ => ()
  }
  let elem_ty = match target.ty {
    ResArrayView(elem) | ResMutArrayView(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.unsafe_get()' target is not an Array, ArrayView, MutArrayView, BytesView or StringView",
      )
  }
  let view_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.unsafe_get()' target",
  )
  let index_value = self.lower_as_value(
    index, env, mut_env, loops, "'.unsafe_get()' index",
  )
  let element = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.view_element_ptr(view_ptr, self.elem_type(elem_ty), index_value),
  )
  self.incref(elem_ty, element)
  if !self.block_terminated() {
    self.drop_value(target.ty, view_ptr)
  }
  Some(element)
}

///|
/// Allocate a fresh `{ ptr str, i32 start, i32 end }` `StringView`
/// object under the `"StringView"` layout id and store the three
/// fields (field 2 is the absolute `end`, not a length). Mirrors
/// `construct_view`; the callers own the range decision and the
/// ownership transfer of `str` (a fresh owned reference for a
/// `String` target, an incref'd one for a `StringView` target).
fn Lowerer::construct_string_view(
  self : Lowerer,
  str : &@IR.Value,
  start : &@IR.Value,
  end : &@IR.Value,
) -> &@IR.Value raise {
  let payload_ty = self.view_payload_type()
  let view_ptr = self.call_runtime_ptr("mb_regular_make_raw", [
    (self.ctx.getConstInt32(self.layout_id_of("StringView")) : &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((payload_ty : &@IR.Type)),
    ),
  ])
  let _ = self.builder.createStore(
    str,
    self.view_field_ptr(view_ptr, 0, self.ptr_ty),
  )
  let _ = self.builder.createStore(
    start,
    self.view_field_ptr(view_ptr, 1, self.i32_ty),
  )
  let _ = self.builder.createStore(
    end,
    self.view_field_ptr(view_ptr, 2, self.i32_ty),
  )
  view_ptr
}

///|
/// Load the `i16` code unit at absolute index `index` of string
/// `str_ptr`, zero-extended to `i32`. Shared by the `get_view`
/// surrogate guards.
fn Lowerer::string_unit_at(
  self : Lowerer,
  str_ptr : &@IR.Value,
  index : &@IR.Value,
) -> &@IR.Value raise {
  let unit = self.builder.createLoad(
    (self.i16_ty : &@IR.Type),
    self.element_ptr(str_ptr, (self.i16_ty : &@IR.Type), index),
  )
  self.zero_extend_i16(unit)
}

///|
/// Lower `s.get_view(start?, end?)` (core `String::get_view`):
/// `Some(StringView)` over absolute UTF-16 offsets when
/// `0 <= start <= end <= len` and neither cut lands on a trailing
/// surrogate, else `None` — never traps. The `Some` arm transfers
/// the string's fresh owned reference into the view.
fn Lowerer::lower_string_get_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let str_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.get_view()' target",
  )
  let len = self.builder.createLoad(self.i32_ty, self.header_meta_ptr(str_ptr))
  let start_value = match start_opt {
    Some(start_expr) =>
      self.lower_as_value(
        start_expr, env, mut_env, loops, "'.get_view()' start",
      )
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let end_value = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(end_expr, env, mut_env, loops, "'.get_view()' end")
    None => len
  }
  let func = self.builder.getInsertFunction()
  let check_start_bb = self.add_block(func, "string_get_view_check_start")
  let check_end_bb = self.add_block(func, "string_get_view_check_end")
  let check_surrogate_bb = self.add_block(
    func, "string_get_view_check_surrogate",
  )
  let some_bb = self.add_block(func, "string_get_view_some")
  let none_bb = self.add_block(func, "string_get_view_none")
  let merge_bb = self.add_block(func, "string_get_view_merge")
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSGE(
        start_value,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      ),
      check_start_bb,
      none_bb,
    )
  }
  self.builder.setInsertPoint(check_start_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSLE(start_value, end_value),
      check_end_bb,
      none_bb,
    )
  }
  self.builder.setInsertPoint(check_end_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSLE(end_value, len),
      check_surrogate_bb,
      none_bb,
    )
  }
  self.builder.setInsertPoint(check_surrogate_bb)
  // Trailing-surrogate guards, mirroring the core fallback bodies:
  // a cut exactly on a trailing surrogate yields `None`. The
  // `index < len` guard keeps the probe load in range (and the
  // `index >= 0` is already established by the range checks).
  let start_in_range = self.builder.createICmpSLT(start_value, len)
  let probe_start_bb = self.add_block(func, "string_get_view_probe_start")
  let after_start_bb = self.add_block(func, "string_get_view_after_start")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      start_in_range, probe_start_bb, after_start_bb,
    )
  }
  self.builder.setInsertPoint(probe_start_bb)
  let start_unit = self.string_unit_at(str_ptr, start_value)
  let start_is_trailing = self.builder.createAnd(
    self.builder.createICmpSGE(
      start_unit,
      (self.ctx.getConstInt32(0xDC00) : &@IR.Value),
    ),
    self.builder.createICmpSLE(
      start_unit,
      (self.ctx.getConstInt32(0xDFFF) : &@IR.Value),
    ),
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      start_is_trailing, none_bb, after_start_bb,
    )
  }
  self.builder.setInsertPoint(after_start_bb)
  let end_in_range = self.builder.createICmpSLT(end_value, len)
  let probe_end_bb = self.add_block(func, "string_get_view_probe_end")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(end_in_range, probe_end_bb, some_bb)
  }
  self.builder.setInsertPoint(probe_end_bb)
  let end_unit = self.string_unit_at(str_ptr, end_value)
  let end_is_trailing = self.builder.createAnd(
    self.builder.createICmpSGE(
      end_unit,
      (self.ctx.getConstInt32(0xDC00) : &@IR.Value),
    ),
    self.builder.createICmpSLE(
      end_unit,
      (self.ctx.getConstInt32(0xDFFF) : &@IR.Value),
    ),
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(end_is_trailing, none_bb, some_bb)
  }
  self.builder.setInsertPoint(some_bb)
  let view_ptr = self.construct_string_view(str_ptr, start_value, end_value)
  let some_result = self.make_option_value(ResStringView, Some(view_ptr))
  let some_end = self.builder.getInsertBlock()
  if some_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(none_bb)
  self.drop_value(target.ty, str_ptr)
  let none_result = self.make_option_value(ResStringView, None)
  let none_end = self.builder.getInsertBlock()
  if none_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.ptr_ty,
    name=self.fresh_name("string_get_view_result"),
  )
  let _ = result.addIncoming(some_result, some_end)
  let _ = result.addIncoming(none_result, none_end)
  Some((result : &@IR.Value))
}

///|
/// Lower a `String` viewed as a `StringView` over the whole
/// string: `construct_string_view` over `[0, length)`, taking
/// ownership of the string's fresh owned reference (the view
/// holds it in field 0, as in `lower_array_view`'s non-view
/// branch).
fn Lowerer::lower_string_to_view(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let str_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.to_string_view()' target",
  )
  let len = self.builder.createLoad(self.i32_ty, self.header_meta_ptr(str_ptr))
  Some(
    self.construct_string_view(
      str_ptr,
      (self.ctx.getConstInt32(0) : &@IR.Value),
      len,
    ),
  )
}

///|
/// Lower `v.get_view(start?, end?)` (core `StringView::get_view`):
/// `Some(StringView)` over the sub-window when the absolute bounds
/// satisfy `start_field <= abs_start <= abs_end <= end_field` and
/// neither cut lands on a trailing surrogate, else `None` — never
/// traps. `start`/`end` are relative to the receiver's window;
/// `end` defaults to the receiver's `end`. The `Some` arm incref's
/// the backing string for the new view and releases the source
/// view; the `None` arm drops the source view.
fn Lowerer::lower_string_view_get_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let view_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.get_view()' target",
  )
  let str_ptr = self.builder.createLoad(
    self.ptr_ty,
    self.view_field_ptr(view_ptr, 0, self.ptr_ty),
  )
  let base_start = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 1, self.i32_ty),
  )
  let base_end = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 2, self.i32_ty),
  )
  let len = self.builder.createLoad(self.i32_ty, self.header_meta_ptr(str_ptr))
  let rel_start = match start_opt {
    Some(start_expr) =>
      self.lower_as_value(
        start_expr, env, mut_env, loops, "'.get_view()' start",
      )
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let abs_start = self.builder.createAdd(base_start, rel_start)
  let abs_end = match end_opt {
    Some(end_expr) => {
      let rel_end = self.lower_as_value(
        end_expr, env, mut_env, loops, "'.get_view()' end",
      )
      self.builder.createAdd(base_start, rel_end)
    }
    None => base_end
  }
  let func = self.builder.getInsertFunction()
  let check_start_bb = self.add_block(func, "stringview_get_view_check_start")
  let check_end_bb = self.add_block(func, "stringview_get_view_check_end")
  let check_surrogate_bb = self.add_block(
    func, "stringview_get_view_check_surrogate",
  )
  let some_bb = self.add_block(func, "stringview_get_view_some")
  let none_bb = self.add_block(func, "stringview_get_view_none")
  let merge_bb = self.add_block(func, "stringview_get_view_merge")
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSGE(abs_start, base_start),
      check_start_bb,
      none_bb,
    )
  }
  self.builder.setInsertPoint(check_start_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSLE(abs_start, abs_end),
      check_end_bb,
      none_bb,
    )
  }
  self.builder.setInsertPoint(check_end_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSLE(abs_end, base_end),
      check_surrogate_bb,
      none_bb,
    )
  }
  self.builder.setInsertPoint(check_surrogate_bb)
  // Trailing-surrogate guards at the absolute cut positions.
  let start_in_range = self.builder.createICmpSLT(abs_start, len)
  let probe_start_bb = self.add_block(func, "stringview_get_view_probe_start")
  let after_start_bb = self.add_block(func, "stringview_get_view_after_start")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      start_in_range, probe_start_bb, after_start_bb,
    )
  }
  self.builder.setInsertPoint(probe_start_bb)
  let start_unit = self.string_unit_at(str_ptr, abs_start)
  let start_is_trailing = self.builder.createAnd(
    self.builder.createICmpSGE(
      start_unit,
      (self.ctx.getConstInt32(0xDC00) : &@IR.Value),
    ),
    self.builder.createICmpSLE(
      start_unit,
      (self.ctx.getConstInt32(0xDFFF) : &@IR.Value),
    ),
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      start_is_trailing, none_bb, after_start_bb,
    )
  }
  self.builder.setInsertPoint(after_start_bb)
  let end_in_range = self.builder.createICmpSLT(abs_end, len)
  let probe_end_bb = self.add_block(func, "stringview_get_view_probe_end")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(end_in_range, probe_end_bb, some_bb)
  }
  self.builder.setInsertPoint(probe_end_bb)
  let end_unit = self.string_unit_at(str_ptr, abs_end)
  let end_is_trailing = self.builder.createAnd(
    self.builder.createICmpSGE(
      end_unit,
      (self.ctx.getConstInt32(0xDC00) : &@IR.Value),
    ),
    self.builder.createICmpSLE(
      end_unit,
      (self.ctx.getConstInt32(0xDFFF) : &@IR.Value),
    ),
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(end_is_trailing, none_bb, some_bb)
  }
  self.builder.setInsertPoint(some_bb)
  let sub_view = self.construct_string_view(str_ptr, abs_start, abs_end)
  let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [str_ptr])
  self.drop_value(target.ty, view_ptr)
  let some_result = self.make_option_value(ResStringView, Some(sub_view))
  let some_end = self.builder.getInsertBlock()
  if some_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(none_bb)
  self.drop_value(target.ty, view_ptr)
  let none_result = self.make_option_value(ResStringView, None)
  let none_end = self.builder.getInsertBlock()
  if none_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.ptr_ty,
    name=self.fresh_name("stringview_get_view_result"),
  )
  let _ = result.addIncoming(some_result, some_end)
  let _ = result.addIncoming(none_result, none_end)
  Some((result : &@IR.Value))
}

///|
/// Lower `s.code_units()` (core `%string.code_units`) and
/// `v.code_units()` (core `%stringview.code_units`): materialize a
/// fresh `i32`-slot array holding every UTF-16 code unit of the
/// whole backing string, then view the window — `[0, len)` for a
/// `String`, `[start, end)` for a `StringView`. The new array's
/// fresh owned reference transfers into the view; the target's
/// fresh owned reference is released at the end.
fn Lowerer::lower_string_code_units(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  // Keep the lowered target pointer for the final drop: for a
  // `StringView` the loop reads through the backing string loaded
  // from field 0, but the owned reference to release is the view
  // object itself.
  let target_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.code_units()' target",
  )
  let (str_ptr, win_start, win_len) = match target.ty {
    ResString => {
      let len = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(target_ptr),
      )
      (target_ptr, (self.ctx.getConstInt32(0) : &@IR.Value), len)
    }
    ResStringView => {
      let str_ptr = self.builder.createLoad(
        self.ptr_ty,
        self.view_field_ptr(target_ptr, 0, self.ptr_ty),
      )
      let start = self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target_ptr, 1, self.i32_ty),
      )
      let end = self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target_ptr, 2, self.i32_ty),
      )
      (str_ptr, start, self.builder.createSub(end, start))
    }
    _ =>
      raise FrontendError(
        "internal lowering error: '.code_units()' target is not a String or StringView",
      )
  }
  let len = self.builder.createLoad(self.i32_ty, self.header_meta_ptr(str_ptr))
  let array_ptr = self.alloc_array_payload(ResUInt16, len)
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("code_units_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "code_units_cond")
  let body_bb = self.add_block(func, "code_units_body")
  let step_bb = self.add_block(func, "code_units_step")
  let merge_bb = self.add_block(func, "code_units_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let in_range = self.builder.createICmpSLT(current, len)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let unit = self.builder.createLoad(
    (self.i16_ty : &@IR.Type),
    self.element_ptr(str_ptr, (self.i16_ty : &@IR.Type), index_value),
  )
  let _ = self.builder.createStore(
    self.zero_extend_i16(unit),
    self.element_ptr(array_ptr, self.i32_ty, index_value),
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let view_ptr = self.construct_view("ArrayView", array_ptr, win_start, win_len)
  self.drop_value(target.ty, target_ptr)
  Some(view_ptr)
}

///|
/// Lower `v.unsafe_set(index, value)` (core
/// `MutArrayView::unsafe_set`): unchecked store at
/// `buf[start + index]` — no bounds check, no trap branch
/// (out-of-bounds is UB). The value's fresh owned reference is
/// transferred into the slot; for counted element types the old
/// slot value is loaded first and dropped after the store. The
/// mut view's fresh owned reference is released at the end.
fn Lowerer::lower_unsafe_set(
  self : Lowerer,
  target : TypedExpr,
  index : TypedExpr,
  value : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  match target.ty {
    ResArray(elem) => {
      // `Array::unsafe_set`: direct `buf[index]` store — no
      // bounds check, no view rebase. The overwritten reference
      // element is released after the store, mirroring the
      // MutArrayView arm.
      let array_ptr = self.lower_as_value(
        target, env, mut_env, loops, "'.unsafe_set()' target",
      )
      let index_value = self.lower_as_value(
        index, env, mut_env, loops, "'.unsafe_set()' index",
      )
      let elem_ptr = self.element_ptr(
        array_ptr,
        self.elem_type(elem),
        index_value,
      )
      let value_value = self.lower_as_value(
        value, env, mut_env, loops, "'.unsafe_set()' value",
      )
      let old_value : &@IR.Value? = if is_ref_elem(elem) {
        Some(self.builder.createLoad(self.elem_type(elem), elem_ptr))
      } else {
        None
      }
      let _ = self.builder.createStore(value_value, elem_ptr)
      match old_value {
        Some(old) => self.drop_value(elem, old)
        None => ()
      }
      if !self.block_terminated() {
        self.drop_value(target.ty, array_ptr)
      }
      return None
    }
    _ => ()
  }
  let elem_ty = match target.ty {
    ResMutArrayView(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.unsafe_set()' target is not a MutArrayView",
      )
  }
  let view_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.unsafe_set()' target",
  )
  let index_value = self.lower_as_value(
    index, env, mut_env, loops, "'.unsafe_set()' index",
  )
  let elem_ptr = self.view_element_ptr(
    view_ptr,
    self.elem_type(elem_ty),
    index_value,
  )
  let value_value = self.lower_as_value(
    value, env, mut_env, loops, "'.unsafe_set()' value",
  )
  let old_value : &@IR.Value? = if is_ref_elem(elem_ty) {
    Some(self.builder.createLoad(self.elem_type(elem_ty), elem_ptr))
  } else {
    None
  }
  let _ = self.builder.createStore(value_value, elem_ptr)
  match old_value {
    Some(old) => self.drop_value(elem_ty, old)
    None => ()
  }
  if !self.block_terminated() {
    self.drop_value(target.ty, view_ptr)
  }
  None
}

///|
/// Lower `v.unsafe_view(start~, end~)` (core
/// `ArrayView::unsafe_view` / `MutArrayView::unsafe_view` /
/// `FixedArray::unsafe_view`): unchecked sub-view of length
/// `end - start`, built with `construct_view` — no range check, no
/// trap branch (invalid bounds are UB). For view receivers the
/// bounds are relative to the current window: rebase onto the
/// source view's backing `buf` (`base_start + start`),
/// `moonbit_incref` `buf`, and drop the source view via
/// `drop_value` (a plain
/// `moonbit_decref`). For a
/// `FixedArray` receiver the bounds are relative to the array
/// start: `FixedArray[T]` shares `Array[T]`'s heap layout (header
/// `meta` length, payload pointer), so the fresh owned reference
/// transfers into the view exactly like an `Array` source, with no
/// incref. Both `start` and `end` are required (enforced at
/// extraction/typecheck).
fn Lowerer::lower_unsafe_view(
  self : Lowerer,
  target : TypedExpr,
  start : TypedExpr,
  end : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResArray(elem)
    | ResArrayView(elem)
    | ResMutArrayView(elem)
    | ResFixedArray(elem)
    | ResUninitializedArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.unsafe_view()' target is not an Array, ArrayView, MutArrayView or FixedArray",
      )
  }
  let _ = elem_ty
  let target_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.unsafe_view()' target",
  )
  let start_value = self.lower_as_value(
    start, env, mut_env, loops, "'.unsafe_view()' start",
  )
  let end_value = self.lower_as_value(
    end, env, mut_env, loops, "'.unsafe_view()' end",
  )
  let view_length = self.builder.createSub(end_value, start_value)
  match target.ty {
    ResArrayView(_) | ResMutArrayView(_) => {
      let buf = self.builder.createLoad(
        self.ptr_ty,
        self.view_field_ptr(target_ptr, 0, self.ptr_ty),
      )
      let base_start = self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target_ptr, 1, self.i32_ty),
      )
      let view_ptr = self.construct_view(
        "ArrayView",
        buf,
        self.builder.createAdd(base_start, start_value),
        view_length,
      )
      let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [buf])
      if !self.block_terminated() {
        self.drop_value(target.ty, target_ptr)
      }
      Some(view_ptr)
    }
    ResFixedArray(_) | ResUninitializedArray(_) | ResArray(_) =>
      // Transfer the container's fresh owned reference into the
      // view, like an Array source in `lower_view`.
      Some(
        self.construct_view("ArrayView", target_ptr, start_value, view_length),
      )
    _ =>
      raise FrontendError(
        "internal lowering error: '.unsafe_view()' target is not an Array, ArrayView, MutArrayView or FixedArray",
      )
  }
}

///|
/// Lower `v.blit_from_array(source, dst_offset?)` (core
/// `MutArrayView::blit_from_array`): copy every element of the
/// read-only `source` view into the writable receiver at relative
/// offset `dst_offset` (default 0). Both views are lowered through
/// `lower_as_value` (a fresh owned reference each) and dropped once
/// Lower `v.unsafe_mut_view(start~, end~)` (core
/// `Array::unsafe_mut_view` / `MutArrayView::unsafe_mut_view`):
/// unchecked writable sub-view of length `end - start`, built
/// with `construct_view` under the `MutArrayView` layout — no
/// range check, no trap branch (invalid bounds are UB). For an
/// `Array` receiver the bounds are relative to the container:
/// the fresh owned reference transfers into the view exactly
/// like `Array::unsafe_view`. For a `MutArrayView` receiver the
/// bounds are relative to the current window: rebase onto the
/// source view's backing `buf` (`base_start + start`),
/// `moonbit_incref` `buf`, and drop the source view.
fn Lowerer::lower_unsafe_mut_view(
  self : Lowerer,
  target : TypedExpr,
  start : TypedExpr,
  end : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  match target.ty {
    ResArray(_) | ResMutArrayView(_) => ()
    _ =>
      raise FrontendError(
        "internal lowering error: '.unsafe_mut_view()' target is not an Array or MutArrayView",
      )
  }
  let target_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.unsafe_mut_view()' target",
  )
  let start_value = self.lower_as_value(
    start, env, mut_env, loops, "'.unsafe_mut_view()' start",
  )
  let end_value = self.lower_as_value(
    end, env, mut_env, loops, "'.unsafe_mut_view()' end",
  )
  let view_length = self.builder.createSub(end_value, start_value)
  match target.ty {
    ResMutArrayView(_) => {
      let buf = self.builder.createLoad(
        self.ptr_ty,
        self.view_field_ptr(target_ptr, 0, self.ptr_ty),
      )
      let base_start = self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target_ptr, 1, self.i32_ty),
      )
      let view_ptr = self.construct_view(
        "MutArrayView",
        buf,
        self.builder.createAdd(base_start, start_value),
        view_length,
      )
      let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [buf])
      if !self.block_terminated() {
        self.drop_value(target.ty, target_ptr)
      }
      Some(view_ptr)
    }
    ResArray(_) =>
      Some(
        self.construct_view(
          "MutArrayView", target_ptr, start_value, view_length,
        ),
      )
    _ =>
      raise FrontendError(
        "internal lowering error: '.unsafe_mut_view()' target is not an Array or MutArrayView",
      )
  }
}

///|
/// Lower `v.unsafe_view(start~, end~)` (core
/// `BytesView::unsafe_view`): unchecked `BytesView` sub-view of
/// length `end - start`, bounds relative to the current window.
/// Same rebase + incref + drop shape as the array-view arm of
/// `lower_unsafe_view`, but under the `BytesView` layout.
fn Lowerer::lower_bytes_unsafe_view(
  self : Lowerer,
  target : TypedExpr,
  start : TypedExpr,
  end : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  match target.ty {
    ResBytesView => ()
    _ =>
      raise FrontendError(
        "internal lowering error: '.unsafe_view()' target is not a BytesView",
      )
  }
  let target_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.unsafe_view()' target",
  )
  let start_value = self.lower_as_value(
    start, env, mut_env, loops, "'.unsafe_view()' start",
  )
  let end_value = self.lower_as_value(
    end, env, mut_env, loops, "'.unsafe_view()' end",
  )
  let view_length = self.builder.createSub(end_value, start_value)
  let buf = self.builder.createLoad(
    self.ptr_ty,
    self.view_field_ptr(target_ptr, 0, self.ptr_ty),
  )
  let base_start = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(target_ptr, 1, self.i32_ty),
  )
  let view_ptr = self.construct_view(
    "BytesView",
    buf,
    self.builder.createAdd(base_start, start_value),
    view_length,
  )
  let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [buf])
  if !self.block_terminated() {
    self.drop_value(target.ty, target_ptr)
  }
  Some(view_ptr)
}

///|
/// Lower `bs.clamped_view(start?, end?)` (core `Bytes::clamped_view`):
/// `start`/`end` are each clamped into `[0, length]` and
/// `hi = max(hi, lo)` so an inverted range yields an empty view at
/// `lo`; never traps. The length comes from the `Bytes` header
/// `meta` and the fresh owned reference transfers into the view —
/// the `BytesView` twin of `lower_array_clamped_view`.
fn Lowerer::lower_bytes_array_clamped_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  match target.ty {
    ResBytes => ()
    _ =>
      raise FrontendError(
        "internal lowering error: '.clamped_view()' target is not a Bytes",
      )
  }
  let target_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.clamped_view()' target",
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(target_ptr),
  )
  let start_value = match start_opt {
    Some(start_expr) =>
      self.lower_as_value(
        start_expr, env, mut_env, loops, "'.clamped_view()' start",
      )
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let end_value = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(
        end_expr, env, mut_env, loops, "'.clamped_view()' end",
      )
    None => length_value
  }
  let lo = self.clamp_to_range(start_value, length_value, "bytes_clamped_lo")
  let hi_raw = self.clamp_to_range(end_value, length_value, "bytes_clamped_hi")
  // hi = max(hi, lo): inverted ranges collapse to an empty view at lo.
  let func = self.builder.getInsertFunction()
  let hi_bb = self.add_block(func, "bytes_clamped_hi_ok")
  let lo_bb = self.add_block(func, "bytes_clamped_hi_empty")
  let merge_bb = self.add_block(func, "bytes_clamped_hi_merge")
  let hi_ok = self.builder.createICmpSGT(hi_raw, lo)
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(hi_ok, hi_bb, lo_bb)
  }
  self.builder.setInsertPoint(hi_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(lo_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let hi = self.builder.createPHI(
    self.i32_ty,
    name=self.fresh_name("bytes_clamped_hi"),
  )
  let _ = hi.addIncoming(hi_raw, hi_bb)
  let _ = hi.addIncoming(lo, lo_bb)
  let view_length = self.builder.createSub(hi, lo)
  Some(self.construct_view("BytesView", target_ptr, lo, view_length))
}

///|
/// Lower `v.clamped_view(start?, end?)` (core
/// `BytesView::clamped_view`): identical clamp math to
/// `lower_bytes_array_clamped_view`, but the length comes from
/// the view's field 2 and the sub-view rebases onto the backing
/// `Bytes` (`base_start + lo`, `buf` incref'd, source view
/// dropped) — the `BytesView` twin of `lower_clamped_view`.
fn Lowerer::lower_bytes_clamped_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  match target.ty {
    ResBytesView => ()
    _ =>
      raise FrontendError(
        "internal lowering error: '.clamped_view()' target is not a BytesView",
      )
  }
  let view_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.clamped_view()' target",
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 2, self.i32_ty),
  )
  let start_value = match start_opt {
    Some(start_expr) =>
      self.lower_as_value(
        start_expr, env, mut_env, loops, "'.clamped_view()' start",
      )
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let end_value = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(
        end_expr, env, mut_env, loops, "'.clamped_view()' end",
      )
    None => length_value
  }
  let lo = self.clamp_to_range(
    start_value, length_value, "bytesview_clamped_lo",
  )
  let hi_raw = self.clamp_to_range(
    end_value, length_value, "bytesview_clamped_hi",
  )
  // hi = max(hi, lo): inverted ranges collapse to an empty view at lo.
  let func = self.builder.getInsertFunction()
  let hi_bb = self.add_block(func, "bytesview_clamped_hi_ok")
  let lo_bb = self.add_block(func, "bytesview_clamped_hi_empty")
  let merge_bb = self.add_block(func, "bytesview_clamped_hi_merge")
  let hi_ok = self.builder.createICmpSGT(hi_raw, lo)
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(hi_ok, hi_bb, lo_bb)
  }
  self.builder.setInsertPoint(hi_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(lo_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let hi = self.builder.createPHI(
    self.i32_ty,
    name=self.fresh_name("bytesview_clamped_hi"),
  )
  let _ = hi.addIncoming(hi_raw, hi_bb)
  let _ = hi.addIncoming(lo, lo_bb)
  let buf = self.builder.createLoad(
    self.ptr_ty,
    self.view_field_ptr(view_ptr, 0, self.ptr_ty),
  )
  let base_start = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 1, self.i32_ty),
  )
  let view_length = self.builder.createSub(hi, lo)
  let sub_view = self.construct_view(
    "BytesView",
    buf,
    self.builder.createAdd(base_start, lo),
    view_length,
  )
  let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [buf])
  self.drop_value(target.ty, view_ptr)
  Some(sub_view)
}

///|
/// Lower `bs.unsafe_read_uint{16,32,64}_{be,le}(index)` (core
/// `Bytes::unsafe_read_uint*` / private `fixedarray_read_*`):
/// hand the payload pointer and index to the matching helper
/// and drop the receiver's fresh owned reference. The helpers
/// read with no bounds check (unsafe contract). `Bytes` is a
/// shift-0 byte array (`mb_bytes_read_*`); `FixedArray[Byte]`
/// is an `int32_t` slot array whose low byte holds the byte
/// value, so it dispatches to `mb_fixedarray_read_*`.
fn Lowerer::lower_bytes_read_int(
  self : Lowerer,
  target : TypedExpr,
  index : TypedExpr,
  kind : String,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let helper = match target.ty {
    ResBytes => "mb_bytes_read_" + kind
    ResFixedArray(_) => "mb_fixedarray_read_" + kind
    _ =>
      raise FrontendError(
        "internal lowering error: '.unsafe_read_uint*' target is not a Bytes or FixedArray",
      )
  }
  let target_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.unsafe_read_uint*' target",
  )
  let index_value = self.lower_as_value(
    index, env, mut_env, loops, "'.unsafe_read_uint*' index",
  )
  let result = self.call_runtime(helper, [target_ptr, index_value])
  if !self.block_terminated() {
    self.drop_value(target.ty, target_ptr)
  }
  Some(result)
}

///|
/// Lower `fa.unsafe_write_uint{16,32,64}_{be,le}(index, value)`
/// (core `FixedArray::unsafe_write_uint*` on `FixedArray[Byte]`):
/// hand the payload pointer, index and value to the matching
/// `mb_fixedarray_write_*` helper, then drop the receiver's
/// fresh owned reference. The helper writes each byte piece as
/// an `int32_t` slot value with no bounds check (unsafe
/// contract); the value is a scalar, so no drop is needed for
/// it.
fn Lowerer::lower_bytes_write_int(
  self : Lowerer,
  target : TypedExpr,
  index : TypedExpr,
  value : TypedExpr,
  kind : String,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  match target.ty {
    ResFixedArray(_) => ()
    _ =>
      raise FrontendError(
        "internal lowering error: '.unsafe_write_uint*' target is not a FixedArray",
      )
  }
  let target_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.unsafe_write_uint*' target",
  )
  let index_value = self.lower_as_value(
    index, env, mut_env, loops, "'.unsafe_write_uint*' index",
  )
  let value_value = self.lower_as_value(
    value, env, mut_env, loops, "'.unsafe_write_uint*' value",
  )
  let _ = self.call_runtime("mb_fixedarray_write_" + kind, [
    target_ptr, index_value, value_value,
  ])
  if !self.block_terminated() {
    self.drop_value(target.ty, target_ptr)
  }
  None
}

///|
/// Payload type of a `V128` object: four `i32` words (`w0..w3`),
/// no child objects. The `i8` lanes are the four bytes of each
/// word (little-endian, lane 0 in the lowest byte of `w0`) and
/// the `i16` lanes are the two 16-bit halves of each word.
fn Lowerer::v128_payload_type(self : Lowerer) -> @IR.StructType raise {
  self.ctx.getStructType([
    (self.i32_ty : &@IR.Type),
    (self.i32_ty : &@IR.Type),
    (self.i32_ty : &@IR.Type),
    (self.i32_ty : &@IR.Type),
  ])
}

///|
/// Address of word `index` (`0..=3`) of a `V128` object.
fn Lowerer::v128_word_ptr(
  self : Lowerer,
  vec : &@IR.Value,
  index : Int32,
) -> &@IR.Value raise {
  self.struct_field_ptr(vec, self.v128_payload_type(), index)
}

///|
/// Allocate a fresh `V128` object under the `"V128"` layout id
/// and store the four words.
fn Lowerer::make_v128(
  self : Lowerer,
  words : Array[&@IR.Value],
) -> &@IR.Value raise {
  let payload_ty = self.v128_payload_type()
  let ptr = self.call_runtime_ptr("mb_regular_make_raw", [
    (self.ctx.getConstInt32(self.layout_id_of("V128")) : &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((payload_ty : &@IR.Type)),
    ),
  ])
  let mut i = 0
  while i < 4 {
    let _ = self.builder.createStore(words[i], self.v128_word_ptr(ptr, i))
    i = i + 1
  }
  ptr
}

///|
/// Load the four words of a `V128` object.
fn Lowerer::load_v128_words(
  self : Lowerer,
  vec : &@IR.Value,
) -> Array[&@IR.Value] raise {
  let words : Array[&@IR.Value] = []
  let mut i = 0
  while i < 4 {
    words.push(self.builder.createLoad(self.i32_ty, self.v128_word_ptr(vec, i)))
    i = i + 1
  }
  words
}

///|
/// `x & mask` (i32).
fn Lowerer::mask(
  self : Lowerer,
  value : &@IR.Value,
  mask : Int32,
) -> &@IR.Value raise {
  self.builder.createAnd(value, (self.ctx.getConstInt32(mask) : &@IR.Value))
}

///|
/// `(x >> shift) & mask` (logical shift, i32).
fn Lowerer::lane_of(
  self : Lowerer,
  word : &@IR.Value,
  shift : Int32,
  mask : Int32,
) -> &@IR.Value raise {
  self.mask(
    self.builder.createLShr(word, (self.ctx.getConstInt32(shift) : &@IR.Value)),
    mask,
  )
}

///|
/// `(cond ? mask_value : 0) << shift` in i32, for lane masks
/// (`0xFF` / `0xFFFF`). Computed as `mask_value << shift` scaled
/// by the condition bit: `createICmp` yields an `i1`, and
/// zero-extending it to `i32` gives 0 or 1; multiplying the
/// shifted mask by that bit selects the mask or 0. Pure value
/// computation; no branches, no traps. (`SelectInst` translation
/// is unimplemented in MoonMIR, so no `createSelect` here.)
fn Lowerer::lane_mask_or(
  self : Lowerer,
  cond : &@IR.Value,
  mask_value : Int32,
  shift : Int32,
) -> &@IR.Value raise {
  let cond_bit = self.builder.createZExt(cond, (self.i32_ty : &@IR.IntegerType))
  let shifted = self.builder.createShl(
    (self.ctx.getConstInt32(mask_value) : &@IR.Value),
    (self.ctx.getConstInt32(shift) : &@IR.Value),
  )
  self.builder.createMul(shifted, cond_bit)
}

///|
/// Lower a `TEPrim` (an inline `fn ... = "%name"` primitive stub).
/// Dispatches on the primitive name, reusing the same lowering
/// helpers as the source-level constructs they model: integer
/// arithmetic through `lower_integer_binop` / `lower_float_binop`,
/// comparisons through `lower_float_compare` and the integer
/// `ICmp` family, container access through `element_ptr` /
/// `view_element_ptr`, and view construction through
/// `construct_view` / `construct_string_view`. Only the handful of
/// operations the IR builder cannot express directly get a runtime
/// helper (`mb_clz32` / `mb_ctz32` / `mb_popcnt32` and the 64-bit
/// twins, `mb_sqrt64`, `mb_bytes_equal`, `mb_eprintln_string`).
/// The result type comes from the checked `expr.ty`; every
/// operation below drops the fresh owned references its arguments
/// produced, except where the value transfers into the result
/// (`%identity`, view constructions, `%bytesview.bytes`,
/// `%stringview.str`, `%string_add`, `%bytes_make`).
fn Lowerer::lower_prim(
  self : Lowerer,
  name : String,
  args : Array[TypedExpr],
  result_ty : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  fn lower_arg(expr : TypedExpr, what : String) -> &@IR.Value raise {
    self.lower_as_value(expr, env, mut_env, loops, "'\{name}' \{what}")
  }
  fn drop_arg(expr : TypedExpr, value : &@IR.Value) -> Unit raise {
    if !self.block_terminated() {
      self.drop_value(expr.ty, value)
    }
  }
  fn drop_operands(
    a : (TypedExpr, &@IR.Value),
    b : (TypedExpr, &@IR.Value),
  ) -> Unit raise {
    drop_arg(a.0, a.1)
    drop_arg(b.0, b.1)
  }
  // Lower a binary integer/float operator on already-lowered
  // operands, then release the operand references.
  fn binop(
    op : String,
    a : TypedExpr,
    b : TypedExpr,
    lhs : &@IR.Value,
    rhs : &@IR.Value,
  ) -> &@IR.Value raise {
    let result = if is_float_ty(a.ty) {
      self.lower_float_binop(op, lhs, rhs, a.ty)
    } else {
      self.lower_integer_binop(op, lhs, rhs, a.ty)
    }
    drop_operands((a, lhs), (b, rhs))
    result
  }
  // Integer/float comparison on already-lowered operands, then
  // release the operand references. Signedness follows the
  // operand type (`Char`/`Byte`/`UInt16` compare unsigned in
  // core's container model, like `TEBin`).
  fn compare(
    op : String,
    a : TypedExpr,
    b : TypedExpr,
    lhs : &@IR.Value,
    rhs : &@IR.Value,
  ) -> &@IR.Value raise {
    let result = if is_float_ty(a.ty) {
      self.lower_float_compare(op, lhs, rhs)
    } else {
      match (op, a.ty) {
        ("==", _) => self.builder.createICmpEQ(lhs, rhs)
        ("!=", _) => self.builder.createICmpNE(lhs, rhs)
        ("<", ResUInt | ResUInt64 | ResUInt16 | ResByte | ResChar) =>
          self.builder.createICmpULT(lhs, rhs)
        ("<", _) => self.builder.createICmpSLT(lhs, rhs)
        ("<=", ResUInt | ResUInt64 | ResUInt16 | ResByte | ResChar) =>
          self.builder.createICmpULE(lhs, rhs)
        ("<=", _) => self.builder.createICmpSLE(lhs, rhs)
        (">", ResUInt | ResUInt64 | ResUInt16 | ResByte | ResChar) =>
          self.builder.createICmpUGT(lhs, rhs)
        (">", _) => self.builder.createICmpSGT(lhs, rhs)
        (">=", ResUInt | ResUInt64 | ResUInt16 | ResByte | ResChar) =>
          self.builder.createICmpUGE(lhs, rhs)
        (">=", _) => self.builder.createICmpSGE(lhs, rhs)
        _ =>
          raise FrontendError(
            "internal lowering error: unsupported primitive comparison '\{op}'",
          )
      }
    }
    drop_operands((a, lhs), (b, rhs))
    result
  }
  // `(cond ? then_value : else_value) : i32` for `-1` / `0` / `1`
  // compare results, built branch-free: the `i1` conditions are
  // zero-extended and subtracted. `SelectInst` is unimplemented in
  // MoonMIR, so no `createSelect` here (same idiom as
  // `lane_mask_or`).
  fn compare_result(
    less : &@IR.Value,
    greater : &@IR.Value,
  ) -> &@IR.Value raise {
    let less_bit = self.builder.createZExt(
      less,
      (self.i32_ty : &@IR.IntegerType),
    )
    let greater_bit = self.builder.createZExt(
      greater,
      (self.i32_ty : &@IR.IntegerType),
    )
    self.builder.createSub(greater_bit, less_bit)
  }
  match name {
    "%u64.mul_wide" => {
      // 64x64 -> 128-bit unsigned product, computed with 32-bit
      // limbs in pure i64 arithmetic (the core fallback body of
      // `#intrinsic("%u64.mul_wide")`); no 128-bit runtime helper
      // needed. `lo` is the wrapping low product, `hi` the exact
      // high part. The result is a fresh counted struct object,
      // built like `TEStructLit` from the declared struct name.
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      let mask = (self.ctx.getConstInt64(0xFFFF_FFFF) : &@IR.Value)
      let thirty_two = (self.ctx.getConstInt64(32) : &@IR.Value)
      let a_lo = self.builder.createAnd(a, mask)
      let a_hi = self.builder.createLShr(a, thirty_two)
      let b_lo = self.builder.createAnd(b, mask)
      let b_hi = self.builder.createLShr(b, thirty_two)
      let x = self.builder.createMul(a_lo, b_lo)
      let y = self.builder.createAdd(
        self.builder.createMul(a_hi, b_lo),
        self.builder.createLShr(x, thirty_two),
      )
      let z = self.builder.createAdd(
        self.builder.createMul(a_lo, b_hi),
        self.builder.createAnd(y, mask),
      )
      let hi = self.builder.createAdd(
        self.builder.createAdd(
          self.builder.createMul(a_hi, b_hi),
          self.builder.createLShr(y, thirty_two),
        ),
        self.builder.createLShr(z, thirty_two),
      )
      let lo = self.builder.createMul(a, b)
      let type_name = match result_ty {
        ResStruct(name) => name
        _ =>
          raise FrontendError(
            "internal lowering error: '%u64.mul_wide' result is not a struct",
          )
      }
      let payload_ty = self.struct_payload_type(type_name)
      let size = self.ctx.getConstInt32(
        self.builder
        .getInsertFunction()
        .getModule()
        .getDataLayout()
        .getTypeAllocSize((payload_ty : &@IR.Type)),
      )
      let ptr = self.call_runtime_ptr("mb_regular_make_raw", [
        (self.ctx.getConstInt32(self.layout_id_of(type_name)) : &@IR.Value),
        size,
      ])
      let _ = self.builder.createStore(
        lo,
        self.struct_field_ptr(
          ptr,
          payload_ty,
          self.struct_field_index(type_name, "lo"),
        ),
      )
      let _ = self.builder.createStore(
        hi,
        self.struct_field_ptr(
          ptr,
          payload_ty,
          self.struct_field_index(type_name, "hi"),
        ),
      )
      Some(ptr)
    }
    "%identity" =>
      // Fresh owned reference transfers into the result unchanged
      // (scalar identities keep the value, container reinterprets
      // keep the pointer under the declared return type).
      Some(lower_arg(args[0], "argument"))
    "%ignore" => {
      drop_arg(args[0], lower_arg(args[0], "argument"))
      None
    }
    "%println" | "%eprintln" => {
      let value = lower_arg(args[0], "argument")
      let string_value = self.show_value(args[0].ty, value)
      if !self.block_terminated() {
        let _ = self.call_runtime(
          if name == "%eprintln" {
            "mb_eprintln_string"
          } else {
            "mb_println_string"
          },
          [string_value],
        )
      }
      None
    }
    "%int.min" => {
      // `Int32::min(a, b)`: `a` when `a < b`, else `b` — a branch
      // on the already-lowered operands so each is evaluated once.
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      let less = self.builder.createICmpSLT(a, b)
      let func = self.builder.getInsertFunction()
      let a_bb = self.add_block(func, "int_min_a")
      let b_bb = self.add_block(func, "int_min_b")
      let merge_bb = self.add_block(func, "int_min_merge")
      let _ = self.builder.createCondBr(less, a_bb, b_bb)
      self.builder.setInsertPoint(a_bb)
      let _ = self.builder.createBr(merge_bb)
      self.builder.setInsertPoint(b_bb)
      let _ = self.builder.createBr(merge_bb)
      self.builder.setInsertPoint(merge_bb)
      let phi = self.builder.createPHI(
        (self.i32_ty : &@IR.IntegerType),
        name=self.fresh_name("int_min_result"),
      )
      let _ = phi.addIncoming(a, a_bb)
      let _ = phi.addIncoming(b, b_bb)
      Some((phi : &@IR.Value))
    }
    "%bool_not" => {
      let value = lower_arg(args[0], "argument")
      Some(
        self.builder.createXor(value, (self.ctx.getConstTrue() : &@IR.Value)),
      )
    }
    "%bool_eq" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare("==", args[0], args[1], a, b))
    }
    "%bool_compare" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      let less = self.builder.createICmpSLT(a, b)
      let greater = self.builder.createICmpSGT(a, b)
      drop_operands((args[0], a), (args[1], b))
      Some(compare_result(less, greater))
    }
    "%bool_default" => Some((self.ctx.getConstBool(false) : &@IR.Value))
    "%char_to_int" => Some(lower_arg(args[0], "argument"))
    "%char_from_int" => Some(lower_arg(args[0], "argument"))
    "%char_eq" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare("==", args[0], args[1], a, b))
    }
    "%char_compare" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      let less = self.builder.createICmpSLT(a, b)
      let greater = self.builder.createICmpSGT(a, b)
      drop_operands((args[0], a), (args[1], b))
      Some(compare_result(less, greater))
    }
    "%char_default" => Some((self.ctx.getConstInt32(0) : &@IR.Value))
    "%byte_to_int" | "%byte_to_u16" => {
      let value = lower_arg(args[0], "argument")
      Some(self.normalize_int16(value, result_ty))
    }
    "%i32_neg" | "%i64_neg" => {
      let value = lower_arg(args[0], "argument")
      let zero = match args[0].ty {
        ResInt64 => (self.ctx.getConstInt64(0) : &@IR.Value)
        _ => (self.ctx.getConstInt32(0) : &@IR.Value)
      }
      Some(
        self.normalize_int16(self.builder.createSub(zero, value), args[0].ty),
      )
    }
    "%f64_neg" => {
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createFNeg(value))
    }
    "%i32_add" | "%i64_add" | "%f64_add" | "%u32.add" | "%u64.add" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(binop("+", args[0], args[1], a, b))
    }
    "%i32_sub" | "%i64_sub" | "%f64_sub" | "%u32.sub" | "%u64.sub" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(binop("-", args[0], args[1], a, b))
    }
    "%i32_mul" | "%i64_mul" | "%f64_mul" | "%u32.mul" | "%u64.mul" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(binop("*", args[0], args[1], a, b))
    }
    "%i32_div" | "%i64_div" | "%f64_div" | "%u32.div" | "%u64.div" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(binop("/", args[0], args[1], a, b))
    }
    "%i32_mod" | "%i64_mod" | "%u32.mod" | "%u64.mod" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(binop("%", args[0], args[1], a, b))
    }
    "%i32_lnot" | "%i64_lnot" | "%u32.bitnot" | "%u64.bitnot" => {
      let value = lower_arg(args[0], "argument")
      let all_ones = match args[0].ty {
        ResInt64 | ResUInt64 => (self.ctx.getConstInt64(-1) : &@IR.Value)
        _ => (self.ctx.getConstInt32(-1) : &@IR.Value)
      }
      Some(
        self.normalize_int16(
          self.builder.createXor(value, all_ones),
          args[0].ty,
        ),
      )
    }
    "%i32_land" | "%i64_land" | "%u32.bitand" | "%u64.bitand" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(binop("&", args[0], args[1], a, b))
    }
    "%i32_lor" | "%i64_lor" | "%u32.bitor" | "%u64.bitor" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(binop("|", args[0], args[1], a, b))
    }
    "%i32_lxor" | "%i64_lxor" | "%u32.bitxor" | "%u64.bitxor" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(binop("^", args[0], args[1], a, b))
    }
    "%i32_shl" | "%i64_shl" | "%u32.shl" | "%u64.shl" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(binop("<<", args[0], args[1], a, b))
    }
    "%i32_shr" | "%i64_shr" | "%u32.shr" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      // `lower_integer_binop` picks AShr/LShr from the left
      // operand type — exactly the semantics here (arithmetic for
      // signed types, logical for unsigned types).
      Some(binop(">>", args[0], args[1], a, b))
    }
    "%u64.shr" => {
      // Logical shift for both `UInt64` and `Int64` receivers
      // (core's `Int64::lsr` spells it `%u64.shr`). Mask the amount
      // to 63, widen to i64, LShr regardless of signedness.
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      let amount = self.builder.createAnd(
        self.builder.createZExt(b, (self.i64_ty : &@IR.IntegerType)),
        (self.ctx.getConstInt64(63) : &@IR.Value),
      )
      let result = self.builder.createLShr(a, amount)
      drop_operands((args[0], a), (args[1], b))
      Some(result)
    }
    "%i32_ctz" | "%u32.ctz" | "%i64_ctz" | "%u64.ctz" => {
      let value = lower_arg(args[0], "argument")
      let result = match args[0].ty {
        ResInt64 | ResUInt64 => self.call_runtime("mb_ctz64", [value])
        _ => self.call_runtime("mb_ctz32", [value])
      }
      drop_arg(args[0], value)
      Some(result)
    }
    "%i32_clz" | "%u32.clz" | "%i64_clz" | "%u64.clz" => {
      let value = lower_arg(args[0], "argument")
      let result = match args[0].ty {
        ResInt64 | ResUInt64 => self.call_runtime("mb_clz64", [value])
        _ => self.call_runtime("mb_clz32", [value])
      }
      drop_arg(args[0], value)
      Some(result)
    }
    "%i32_popcnt" | "%u32.popcnt" | "%i64_popcnt" | "%u64.popcnt" => {
      let value = lower_arg(args[0], "argument")
      let result = match args[0].ty {
        ResInt64 | ResUInt64 => self.call_runtime("mb_popcnt64", [value])
        _ => self.call_runtime("mb_popcnt32", [value])
      }
      drop_arg(args[0], value)
      Some(result)
    }
    "%i32_eq" | "%i64_eq" | "%u32.eq" | "%u64.eq" | "%f64_eq" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare("==", args[0], args[1], a, b))
    }
    "%i32_ne" | "%i64_ne" | "%u32.ne" | "%u64.ne" | "%f64_ne" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare("!=", args[0], args[1], a, b))
    }
    "%string.char_length" => {
      let value = lower_arg(args[0], "argument")
      let count = self.call_runtime("mb_string_char_length", [value])
      if !self.block_terminated() {
        self.drop_value(args[0].ty, value)
      }
      Some(count)
    }
    "%string.unsafe_char_at" => {
      let value = lower_arg(args[0], "argument")
      let index = lower_arg(args[1], "index")
      let code_point = self.call_runtime("mb_string_unsafe_char_at", [
        value, index,
      ])
      if !self.block_terminated() {
        self.drop_value(args[0].ty, value)
      }
      Some(code_point)
    }
    "%f64_floor" => {
      let value = lower_arg(args[0], "argument")
      Some(self.call_runtime("mb_floor64", [value]))
    }
    "%i32.is_leading_surrogate"
    | "%i32.is_trailing_surrogate"
    | "%u16.is_leading_surrogate"
    | "%u16.is_trailing_surrogate" => {
      // Range test `lo <= u <= hi` as two unsigned compares
      // (the receiver's container is `i32` for both widths;
      // `UInt16` values are already normalized to the low 16
      // bits on store).
      let value = lower_arg(args[0], "argument")
      let (lo, hi) = match name {
        "%i32.is_leading_surrogate" | "%u16.is_leading_surrogate" =>
          (0xD800, 0xDBFF)
        _ => (0xDC00, 0xDFFF)
      }
      let ge = self.builder.createICmpUGE(
        value,
        (self.ctx.getConstInt32(lo) : &@IR.Value),
      )
      let le = self.builder.createICmpULE(
        value,
        (self.ctx.getConstInt32(hi) : &@IR.Value),
      )
      Some(self.builder.createAnd(ge, le))
    }
    "%f64.is_nan" => {
      // NaN is the only double unordered with itself.
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createFCmpUNE(value, value))
    }
    "%i32_compare" | "%i64_compare" | "%u32.compare" | "%u64.compare" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      let less = self.builder.createICmpSLT(a, b)
      let greater = self.builder.createICmpSGT(a, b)
      drop_operands((args[0], a), (args[1], b))
      Some(compare_result(less, greater))
    }
    "%f64_compare" => {
      // Ordered comparisons with NaN: core `Compare` excludes NaN
      // from its domain, so `OLT`/`OGT` (false for NaN) with the
      // -1/0/1 join is the accepted approximation.
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      let less = self.builder.createFCmpOLT(a, b)
      let greater = self.builder.createFCmpOGT(a, b)
      drop_operands((args[0], a), (args[1], b))
      Some(compare_result(less, greater))
    }
    "%i32.lt" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare("<", args[0], args[1], a, b))
    }
    "%i32.le" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare("<=", args[0], args[1], a, b))
    }
    "%i32.gt" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare(">", args[0], args[1], a, b))
    }
    "%i32.ge" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare(">=", args[0], args[1], a, b))
    }
    "%i64.lt" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare("<", args[0], args[1], a, b))
    }
    "%i64.le" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare("<=", args[0], args[1], a, b))
    }
    "%i64.gt" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare(">", args[0], args[1], a, b))
    }
    "%i64.ge" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare(">=", args[0], args[1], a, b))
    }
    "%u32.lt" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare("<", args[0], args[1], a, b))
    }
    "%u32.le" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare("<=", args[0], args[1], a, b))
    }
    "%u32.gt" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare(">", args[0], args[1], a, b))
    }
    "%u32.ge" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare(">=", args[0], args[1], a, b))
    }
    "%u64.lt" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare("<", args[0], args[1], a, b))
    }
    "%u64.le" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare("<=", args[0], args[1], a, b))
    }
    "%u64.gt" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare(">", args[0], args[1], a, b))
    }
    "%u64.ge" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare(">=", args[0], args[1], a, b))
    }
    "%f64.lt" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare("<", args[0], args[1], a, b))
    }
    "%f64.le" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare("<=", args[0], args[1], a, b))
    }
    "%f64.gt" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare(">", args[0], args[1], a, b))
    }
    "%f64.ge" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      Some(compare(">=", args[0], args[1], a, b))
    }
    "%i32_is_pos" => {
      let value = lower_arg(args[0], "argument")
      Some(
        self.builder.createICmpSGT(
          value,
          (self.ctx.getConstInt32(0) : &@IR.Value),
        ),
      )
    }
    "%i32_is_neg" => {
      let value = lower_arg(args[0], "argument")
      Some(
        self.builder.createICmpSLT(
          value,
          (self.ctx.getConstInt32(0) : &@IR.Value),
        ),
      )
    }
    "%i32_is_non_pos" => {
      let value = lower_arg(args[0], "argument")
      Some(
        self.builder.createICmpSLE(
          value,
          (self.ctx.getConstInt32(0) : &@IR.Value),
        ),
      )
    }
    "%i32_is_non_neg" => {
      let value = lower_arg(args[0], "argument")
      Some(
        self.builder.createICmpSGE(
          value,
          (self.ctx.getConstInt32(0) : &@IR.Value),
        ),
      )
    }
    "%i32_default" => Some((self.ctx.getConstInt32(0) : &@IR.Value))
    "%i64_default" => Some((self.ctx.getConstInt64(0) : &@IR.Value))
    "%f64_default" => Some((self.ctx.getConstDouble(0.0) : &@IR.Value))
    "%i32_to_f64" => {
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createSIToFP(value, self.f64_ty))
    }
    "%i32_to_i64" => {
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createSExt(value, (self.i64_ty : &@IR.IntegerType)))
    }
    "%i32_to_byte" => {
      let value = lower_arg(args[0], "argument")
      Some(self.normalize_int16(value, ResByte))
    }
    "%i32_to_u16" => {
      let value = lower_arg(args[0], "argument")
      Some(self.normalize_int16(value, ResUInt16))
    }
    "%i32.to_u32_reinterpret" => Some(lower_arg(args[0], "argument"))
    "%i64_to_i32" => {
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createTrunc(value, (self.i32_ty : &@IR.IntegerType)))
    }
    "%i64_to_f64" => {
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createSIToFP(value, self.f64_ty))
    }
    "%i64_to_f64_reinterpret" => {
      // BitCast Int64/UInt64 -> Double (the runtime representation
      // is identical).
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createBitCast(value, self.f64_ty))
    }
    "%i64_to_byte" => {
      let value = lower_arg(args[0], "argument")
      let truncated = self.builder.createTrunc(
        value,
        (self.i32_ty : &@IR.IntegerType),
      )
      Some(self.normalize_int16(truncated, ResByte))
    }
    "%i64_to_u16" => {
      let value = lower_arg(args[0], "argument")
      let truncated = self.builder.createTrunc(
        value,
        (self.i32_ty : &@IR.IntegerType),
      )
      Some(self.normalize_int16(truncated, ResUInt16))
    }
    "%i64.to_u64_reinterpret" => Some(lower_arg(args[0], "argument"))
    "%u64.to_i64_reinterpret" => Some(lower_arg(args[0], "argument"))
    "%u64.to_f64" => {
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createUIToFP(value, self.f64_ty))
    }
    "%u64.to_i32" => {
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createTrunc(value, (self.i32_ty : &@IR.IntegerType)))
    }
    "%u64.to_u32" => {
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createTrunc(value, (self.i32_ty : &@IR.IntegerType)))
    }
    "%u64.to_u16" => {
      let value = lower_arg(args[0], "argument")
      let truncated = self.builder.createTrunc(
        value,
        (self.i32_ty : &@IR.IntegerType),
      )
      Some(self.normalize_int16(truncated, ResUInt16))
    }
    "%i32_to_u64" => {
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createSExt(value, (self.i64_ty : &@IR.IntegerType)))
    }
    "%u16_to_char" => Some(lower_arg(args[0], "argument"))
    "%u32.to_u64" => {
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createZExt(value, (self.i64_ty : &@IR.IntegerType)))
    }
    "%u32.to_f64" => {
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createUIToFP(value, self.f64_ty))
    }
    "%u32.to_i32_reinterpret" => Some(lower_arg(args[0], "argument"))
    "%u16_to_i32" => Some(lower_arg(args[0], "argument"))
    "%u16_to_byte" => {
      let value = lower_arg(args[0], "argument")
      Some(self.normalize_int16(value, ResByte))
    }
    "%u16_to_i64" => {
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createZExt(value, (self.i64_ty : &@IR.IntegerType)))
    }
    "%f64.abs" => {
      // No `fabs` IR builder: clear the sign bit via an i64
      // bitcast, mask, and bitcast back.
      let value = lower_arg(args[0], "argument")
      let bits = self.builder.createBitCast(value, self.i64_ty)
      let masked = self.builder.createAnd(
        bits,
        (self.ctx.getConstInt64(0x7FFFFFFFFFFFFFFF) : &@IR.Value),
      )
      Some(self.builder.createBitCast(masked, self.f64_ty))
    }
    "%f64_sqrt" => {
      let value = lower_arg(args[0], "argument")
      Some(self.call_runtime("mb_sqrt64", [value]))
    }
    "%f64_to_i32" => {
      let value = lower_arg(args[0], "argument")
      // Unchecked truncation (core's `trunc_double`: out-of-range
      // and NaN are UB, matching `FPToSI`'s poison semantics).
      Some(self.builder.createFPToSI(value, (self.i32_ty : &@IR.IntegerType)))
    }
    "%f64_to_i32_saturate" => {
      let value = lower_arg(args[0], "argument")
      // Saturating: NaN -> 0, below Int32::MIN -> MIN, above
      // Int32::MAX -> MAX. `SelectInst` is unimplemented in
      // MoonMIR (see `lane_mask_or`), so build the clamp with a
      // branch chain joined by a PHI (each predecessor block
      // contributes exactly one incoming value).
      let func = self.builder.getInsertFunction()
      let mid_bb = self.add_block(func, "prim_sat_i32_mid")
      let zero_bb = self.add_block(func, "prim_sat_i32_zero")
      let min_bb = self.add_block(func, "prim_sat_i32_min")
      let hi_bb = self.add_block(func, "prim_sat_i32_hi")
      let max_bb = self.add_block(func, "prim_sat_i32_max")
      let merge_bb = self.add_block(func, "prim_sat_i32_merge")
      // NaN test without `FCmpUNO` (MoonMIR's FCmp translation
      // rejects it): `x != x` is true exactly for NaN under the
      // ordered `ONE` predicate.
      let is_nan = self.builder.createFCmpONE(value, value)
      let entry_block = self.builder.getInsertBlock()
      if entry_block.getTerminator() is None {
        let _ = self.builder.createCondBr(is_nan, zero_bb, mid_bb)
      }
      self.builder.setInsertPoint(mid_bb)
      let below = self.builder.createFCmpOLT(
        value,
        (self.ctx.getConstDouble(-2147483648.0) : &@IR.Value),
      )
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(below, min_bb, hi_bb)
      }
      self.builder.setInsertPoint(hi_bb)
      let above = self.builder.createFCmpOGT(
        value,
        (self.ctx.getConstDouble(2147483647.0) : &@IR.Value),
      )
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(above, max_bb, merge_bb)
      }
      self.builder.setInsertPoint(zero_bb)
      let _ = self.builder.createBr(merge_bb)
      self.builder.setInsertPoint(min_bb)
      let _ = self.builder.createBr(merge_bb)
      self.builder.setInsertPoint(max_bb)
      let _ = self.builder.createBr(merge_bb)
      self.builder.setInsertPoint(merge_bb)
      let phi = self.builder.createPHI(
        self.i32_ty,
        name=self.fresh_name("prim_sat_i32"),
      )
      let _ = phi.addIncoming((self.ctx.getConstInt32(0) : &@IR.Value), zero_bb)
      let _ = phi.addIncoming(
        (self.ctx.getConstInt32(-2147483648) : &@IR.Value),
        min_bb,
      )
      let _ = phi.addIncoming(
        self.builder.createFPToSI(value, (self.i32_ty : &@IR.IntegerType)),
        hi_bb,
      )
      let _ = phi.addIncoming(
        (self.ctx.getConstInt32(2147483647) : &@IR.Value),
        max_bb,
      )
      Some(phi)
    }
    "%f64_to_i64" => {
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createFPToSI(value, (self.i64_ty : &@IR.IntegerType)))
    }
    "%f64_to_i64_saturate" => {
      let value = lower_arg(args[0], "argument")
      // Saturating: NaN -> 0, below Int64::MIN -> MIN, above
      // Int64::MAX -> MAX. Branch chain joined by a PHI (no
      // `SelectInst` in MoonMIR).
      let func = self.builder.getInsertFunction()
      let mid_bb = self.add_block(func, "prim_sat_i64_mid")
      let zero_bb = self.add_block(func, "prim_sat_i64_zero")
      let min_bb = self.add_block(func, "prim_sat_i64_min")
      let hi_bb = self.add_block(func, "prim_sat_i64_hi")
      let max_bb = self.add_block(func, "prim_sat_i64_max")
      let merge_bb = self.add_block(func, "prim_sat_i64_merge")
      // NaN test without `FCmpUNO` (MoonMIR's FCmp translation
      // rejects it): `x != x` is true exactly for NaN under the
      // ordered `ONE` predicate.
      let is_nan = self.builder.createFCmpONE(value, value)
      let entry_block = self.builder.getInsertBlock()
      if entry_block.getTerminator() is None {
        let _ = self.builder.createCondBr(is_nan, zero_bb, mid_bb)
      }
      self.builder.setInsertPoint(mid_bb)
      let below = self.builder.createFCmpOLT(
        value,
        (self.ctx.getConstDouble(-9223372036854775808.0) : &@IR.Value),
      )
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(below, min_bb, hi_bb)
      }
      self.builder.setInsertPoint(hi_bb)
      let above = self.builder.createFCmpOGT(
        value,
        (self.ctx.getConstDouble(9223372036854775807.0) : &@IR.Value),
      )
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(above, max_bb, merge_bb)
      }
      self.builder.setInsertPoint(zero_bb)
      let _ = self.builder.createBr(merge_bb)
      self.builder.setInsertPoint(min_bb)
      let _ = self.builder.createBr(merge_bb)
      self.builder.setInsertPoint(max_bb)
      let _ = self.builder.createBr(merge_bb)
      self.builder.setInsertPoint(merge_bb)
      let phi = self.builder.createPHI(
        self.i64_ty,
        name=self.fresh_name("prim_sat_i64"),
      )
      let _ = phi.addIncoming((self.ctx.getConstInt64(0) : &@IR.Value), zero_bb)
      let _ = phi.addIncoming(
        (self.ctx.getConstInt64(-9223372036854775808) : &@IR.Value),
        min_bb,
      )
      let _ = phi.addIncoming(
        self.builder.createFPToSI(value, (self.i64_ty : &@IR.IntegerType)),
        hi_bb,
      )
      let _ = phi.addIncoming(
        (self.ctx.getConstInt64(9223372036854775807) : &@IR.Value),
        max_bb,
      )
      Some(phi)
    }
    "%f64.to_u32" => {
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createFPToUI(value, (self.i32_ty : &@IR.IntegerType)))
    }
    "%f64.to_u32_saturate" => {
      let value = lower_arg(args[0], "argument")
      // Saturating: NaN or negative -> 0, above UInt32::MAX -> MAX.
      let func = self.builder.getInsertFunction()
      let mid_bb = self.add_block(func, "prim_sat_u32_mid")
      let zero_bb = self.add_block(func, "prim_sat_u32_zero")
      let hi_bb = self.add_block(func, "prim_sat_u32_hi")
      let max_bb = self.add_block(func, "prim_sat_u32_max")
      let merge_bb = self.add_block(func, "prim_sat_u32_merge")
      // NaN test without `FCmpUNO` (MoonMIR's FCmp translation
      // rejects it): `x != x` is true exactly for NaN under the
      // ordered `ONE` predicate.
      let is_nan = self.builder.createFCmpONE(value, value)
      let entry_block = self.builder.getInsertBlock()
      if entry_block.getTerminator() is None {
        let _ = self.builder.createCondBr(is_nan, zero_bb, mid_bb)
      }
      self.builder.setInsertPoint(mid_bb)
      let below = self.builder.createFCmpOLT(
        value,
        (self.ctx.getConstDouble(0.0) : &@IR.Value),
      )
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(below, zero_bb, hi_bb)
      }
      self.builder.setInsertPoint(hi_bb)
      let above = self.builder.createFCmpOGT(
        value,
        (self.ctx.getConstDouble(4294967295.0) : &@IR.Value),
      )
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(above, max_bb, merge_bb)
      }
      self.builder.setInsertPoint(zero_bb)
      let _ = self.builder.createBr(merge_bb)
      self.builder.setInsertPoint(max_bb)
      let _ = self.builder.createBr(merge_bb)
      self.builder.setInsertPoint(merge_bb)
      let phi = self.builder.createPHI(
        self.i32_ty,
        name=self.fresh_name("prim_sat_u32"),
      )
      let _ = phi.addIncoming((self.ctx.getConstInt32(0) : &@IR.Value), zero_bb)
      let _ = phi.addIncoming(
        self.builder.createFPToUI(value, (self.i32_ty : &@IR.IntegerType)),
        hi_bb,
      )
      let _ = phi.addIncoming((self.ctx.getConstInt32(-1) : &@IR.Value), max_bb)
      Some(phi)
    }
    "%f64.to_u64" => {
      let value = lower_arg(args[0], "argument")
      // Runtime helper: the riscv64 backend has no `FPToUI(64,64)`
      // cast, and the helper is correct on all three backends.
      Some(self.call_runtime("mb_f64_to_u64", [value]))
    }
    "%f64.to_u64_saturate" => {
      let value = lower_arg(args[0], "argument")
      // Saturating: NaN or negative -> 0, above UInt64::MAX -> MAX.
      let func = self.builder.getInsertFunction()
      let mid_bb = self.add_block(func, "prim_sat_u64_mid")
      let zero_bb = self.add_block(func, "prim_sat_u64_zero")
      let hi_bb = self.add_block(func, "prim_sat_u64_hi")
      let max_bb = self.add_block(func, "prim_sat_u64_max")
      let merge_bb = self.add_block(func, "prim_sat_u64_merge")
      // NaN test without `FCmpUNO` (MoonMIR's FCmp translation
      // rejects it): `x != x` is true exactly for NaN under the
      // ordered `ONE` predicate.
      let is_nan = self.builder.createFCmpONE(value, value)
      let entry_block = self.builder.getInsertBlock()
      if entry_block.getTerminator() is None {
        let _ = self.builder.createCondBr(is_nan, zero_bb, mid_bb)
      }
      self.builder.setInsertPoint(mid_bb)
      let below = self.builder.createFCmpOLT(
        value,
        (self.ctx.getConstDouble(0.0) : &@IR.Value),
      )
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(below, zero_bb, hi_bb)
      }
      self.builder.setInsertPoint(hi_bb)
      let above = self.builder.createFCmpOGT(
        value,
        (self.ctx.getConstDouble(18446744073709551615.0) : &@IR.Value),
      )
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(above, max_bb, merge_bb)
      }
      self.builder.setInsertPoint(zero_bb)
      let _ = self.builder.createBr(merge_bb)
      self.builder.setInsertPoint(max_bb)
      let _ = self.builder.createBr(merge_bb)
      self.builder.setInsertPoint(merge_bb)
      let phi = self.builder.createPHI(
        self.i64_ty,
        name=self.fresh_name("prim_sat_u64"),
      )
      let _ = phi.addIncoming((self.ctx.getConstInt64(0) : &@IR.Value), zero_bb)
      // `hi_bb` is the in-range `[0, 2^64)` path: use the runtime
      // helper instead of `FPToUI(64,64)`, which the riscv64
      // backend cannot emit.
      let _ = phi.addIncoming(
        self.call_runtime("mb_f64_to_u64", [value]),
        hi_bb,
      )
      let _ = phi.addIncoming((self.ctx.getConstInt64(-1) : &@IR.Value), max_bb)
      Some(phi)
    }
    "%f64_to_i64_reinterpret" => {
      // BitCast Double -> Int64/UInt64 (dispatch on the result
      // type is a no-op: both share the i64 container).
      let value = lower_arg(args[0], "argument")
      Some(self.builder.createBitCast(value, self.i64_ty))
    }
    "%bytes_get" => {
      // Bounds-checked `Bytes::at`: trap out of range.
      let target = lower_arg(args[0], "target")
      let index = lower_arg(args[1], "index")
      let length_value = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(target),
      )
      let in_range = self.builder.createAnd(
        self.builder.createICmpSGE(
          index,
          (self.ctx.getConstInt32(0) : &@IR.Value),
        ),
        self.builder.createICmpSLT(index, length_value),
      )
      let func = self.builder.getInsertFunction()
      let ok_bb = self.add_block(func, "bytes_get_ok")
      let trap_bb = self.add_block(func, "bytes_get_trap")
      let entry_block = self.builder.getInsertBlock()
      if entry_block.getTerminator() is None {
        let _ = self.builder.createCondBr(in_range, ok_bb, trap_bb)
      }
      self.builder.setInsertPoint(trap_bb)
      self.trap_ret()
      self.builder.setInsertPoint(ok_bb)
      let byte = self.builder.createLoad(
        (self.ctx.getInt8Ty() : &@IR.Type),
        self.element_ptr(target, (self.ctx.getInt8Ty() : &@IR.Type), index),
      )
      drop_arg(args[0], target)
      Some(self.builder.createZExt(byte, (self.i32_ty : &@IR.IntegerType)))
    }
    "%bytes.unsafe_get" => {
      let target = lower_arg(args[0], "target")
      let index = lower_arg(args[1], "index")
      let byte = self.builder.createLoad(
        (self.ctx.getInt8Ty() : &@IR.Type),
        self.element_ptr(target, (self.ctx.getInt8Ty() : &@IR.Type), index),
      )
      drop_arg(args[0], target)
      Some(self.builder.createZExt(byte, (self.i32_ty : &@IR.IntegerType)))
    }
    "%bytes_length" => {
      let target = lower_arg(args[0], "target")
      let length_value = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(target),
      )
      drop_arg(args[0], target)
      Some(length_value)
    }
    "%bytes_make" => {
      // Delegate to the `TEBytesMake` lowering by re-entering with
      // a synthesized node: same negative-length handling and
      // fill loop.
      let node : TypedExpr = {
        kind: TEBytesMake(args[0], args[1]),
        ty: ResBytes,
      }
      match self.lower_expr(node, env, mut_env, loops) {
        Some(value) => Some(value)
        None =>
          raise FrontendError(
            "internal lowering error: '%bytes_make' produced no value",
          )
      }
    }
    "%bytes.equal" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      let result = self.call_runtime("mb_bytes_equal", [a, b])
      drop_operands((args[0], a), (args[1], b))
      Some(result)
    }
    "%bytesview.bytes" => {
      // Fresh owned reference transfers into the result.
      let target = lower_arg(args[0], "target")
      Some(
        self.builder.createLoad(
          self.ptr_ty,
          self.view_field_ptr(target, 0, self.ptr_ty),
        ),
      )
    }
    "%bytesview.start" => {
      let target = lower_arg(args[0], "target")
      let start_value = self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target, 1, self.i32_ty),
      )
      drop_arg(args[0], target)
      Some(start_value)
    }
    "%bytesview.end" => {
      let target = lower_arg(args[0], "target")
      let start_value = self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target, 1, self.i32_ty),
      )
      let length_value = self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target, 2, self.i32_ty),
      )
      drop_arg(args[0], target)
      Some(self.builder.createAdd(start_value, length_value))
    }
    "%bytesview.make_view" => {
      // `Bytes::unsafe_view(start~, end~)`: bounds are absolute
      // (relative to the Bytes start), so the fresh owned
      // reference transfers into field 0 and the length is
      // `end - start` (mirrors `lower_unsafe_view`'s container arm).
      let target = lower_arg(args[0], "target")
      let start_value = lower_arg(args[1], "start")
      let end_value = lower_arg(args[2], "end")
      Some(
        self.construct_view(
          "BytesView",
          target,
          start_value,
          self.builder.createSub(end_value, start_value),
        ),
      )
    }
    "%string_length" => {
      let target = lower_arg(args[0], "target")
      let length_value = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(target),
      )
      drop_arg(args[0], target)
      Some(length_value)
    }
    "%string_get" | "%string.unsafe_get" => {
      // Unchecked `i16` code unit load. Mask to the declared
      // `UInt16` result via `normalize_int16` (a no-op for the
      // `Int32` spelling).
      let target = lower_arg(args[0], "target")
      let index = lower_arg(args[1], "index")
      let unit = self.builder.createLoad(
        (self.i16_ty : &@IR.Type),
        self.element_ptr(target, (self.i16_ty : &@IR.Type), index),
      )
      let value = self.zero_extend_i16(unit)
      drop_arg(args[0], target)
      Some(self.normalize_int16(value, result_ty))
    }
    "%string_add" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      let result = self.call_runtime_ptr("moonbit_add_string", [a, b])
      drop_operands((args[0], a), (args[1], b))
      Some(result)
    }
    "%string_eq" => {
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      let cmp = self.call_runtime("mb_string_compare", [a, b])
      let cmp = self.builder.createSExt(cmp, (self.i64_ty : &@IR.IntegerType))
      let result = self.builder.createICmpEQ(
        cmp,
        (self.ctx.getConstInt64(0) : &@IR.Value),
      )
      drop_operands((args[0], a), (args[1], b))
      Some(result)
    }
    "%fixedarray.get" | "%fixedarray.unsafe_get" => {
      let target = lower_arg(args[0], "target")
      let index = lower_arg(args[1], "index")
      let elem_ty = match args[0].ty {
        ResFixedArray(elem) | ResUninitializedArray(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '%\{name}' target is not a FixedArray or UninitializedArray",
          )
      }
      let element = self.builder.createLoad(
        self.elem_type(elem_ty),
        self.element_ptr(target, self.elem_type(elem_ty), index),
      )
      self.incref(elem_ty, element)
      drop_arg(args[0], target)
      Some(element)
    }
    "%fixedarray.set" | "%fixedarray.unsafe_set" => {
      // Direct payload store (no bounds check: core's
      // `FixedArray::unsafe_set` is unchecked; `set` is guarded
      // by the caller's own `guard!` in core's fallback body).
      // The value's fresh owned reference transfers into the slot.
      let target = lower_arg(args[0], "target")
      let index = lower_arg(args[1], "index")
      let elem_ty = match args[0].ty {
        ResFixedArray(elem) | ResUninitializedArray(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '%\{name}' target is not a FixedArray or UninitializedArray",
          )
      }
      let elem_ptr = self.element_ptr(target, self.elem_type(elem_ty), index)
      let value_value = lower_arg(args[2], "value")
      let _ = self.builder.createStore(value_value, elem_ptr)
      drop_arg(args[0], target)
      None
    }
    "%fixedarray.length" => {
      let target = lower_arg(args[0], "target")
      let length_value = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(target),
      )
      drop_arg(args[0], target)
      Some(length_value)
    }
    "%fixedarray.make" => {
      let elem_ty = match result_ty {
        ResFixedArray(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '%\{name}' result is not a FixedArray",
          )
      }
      match
        self.lower_fixed_array_make(
          args[0],
          args[1],
          elem_ty,
          env,
          mut_env,
          loops,
        ) {
        Some(value) => Some(value)
        None =>
          raise FrontendError(
            "internal lowering error: '%\{name}' produced no value",
          )
      }
    }
    "%fixedarray.make_uninit" => {
      let elem_ty = match result_ty {
        ResUninitializedArray(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '%\{name}' result is not an UninitializedArray",
          )
      }
      let len_value = lower_arg(args[0], "length")
      let count = self.clamp_fixed_array_length(len_value)
      let result_ptr = self.alloc_array_payload(elem_ty, count)
      Some(result_ptr)
    }
    "%arrayview.buf" => {
      // Fresh owned reference transfers into the result.
      let target = lower_arg(args[0], "target")
      Some(
        self.builder.createLoad(
          self.ptr_ty,
          self.view_field_ptr(target, 0, self.ptr_ty),
        ),
      )
    }
    "%arrayview.start" => {
      let target = lower_arg(args[0], "target")
      let start_value = self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target, 1, self.i32_ty),
      )
      drop_arg(args[0], target)
      Some(start_value)
    }
    "%arrayview.end" => {
      let target = lower_arg(args[0], "target")
      let start_value = self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target, 1, self.i32_ty),
      )
      let length_value = self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target, 2, self.i32_ty),
      )
      drop_arg(args[0], target)
      Some(self.builder.createAdd(start_value, length_value))
    }
    "%arrayview.make_view" => {
      // Container receivers (`FixedArray` / `ReadOnlyArray` /
      // `UninitializedArray` / `Array`): bounds relative to the
      // container start, fresh owned reference transfers into the
      // view (mirrors `lower_unsafe_view`'s container arm). The
      // layout key follows the checked result type
      // (`MutArrayView` only for an `UninitializedArray` receiver
      // declared as `MutArrayView[T]`).
      let target = lower_arg(args[0], "target")
      let start_value = lower_arg(args[1], "start")
      let end_value = lower_arg(args[2], "end")
      let layout_key = match result_ty {
        ResMutArrayView(_) => "MutArrayView"
        _ => "ArrayView"
      }
      Some(
        self.construct_view(
          layout_key,
          target,
          start_value,
          self.builder.createSub(end_value, start_value),
        ),
      )
    }
    "%stringview.str" => {
      // Fresh owned reference transfers into the result.
      let target = lower_arg(args[0], "target")
      Some(
        self.builder.createLoad(
          self.ptr_ty,
          self.view_field_ptr(target, 0, self.ptr_ty),
        ),
      )
    }
    "%stringview.start" => {
      let target = lower_arg(args[0], "target")
      let start_value = self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target, 1, self.i32_ty),
      )
      drop_arg(args[0], target)
      Some(start_value)
    }
    "%stringview.end" => {
      // Field 2 of a `StringView` is the *absolute* end, unlike
      // `ArrayView`/`BytesView` where it is a length.
      let target = lower_arg(args[0], "target")
      let end_value = self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target, 2, self.i32_ty),
      )
      drop_arg(args[0], target)
      Some(end_value)
    }
    "%stringview.make" => {
      // `String::unsafe_view(start~, end~)`: bounds are absolute
      // (relative to the String start), so the fresh owned
      // reference transfers into field 0 and field 2 stores the
      // absolute `end`.
      let target = lower_arg(args[0], "target")
      let start_value = lower_arg(args[1], "start")
      let end_value = lower_arg(args[2], "end")
      Some(self.construct_string_view(target, start_value, end_value))
    }
    "%v128.make" => {
      // Two `UInt64` halves recombined into four `i32` words:
      // `lo` occupies words 0..1, `hi` words 2..3 (little-endian
      // word order, matching the `V128` layout used by
      // `lower_v128`).
      let lo = lower_arg(args[0], "lo argument")
      let hi = lower_arg(args[1], "hi argument")
      let w0 = self.builder.createTrunc(lo, (self.i32_ty : &@IR.IntegerType))
      let w1 = self.builder.createTrunc(
        self.builder.createLShr(lo, (self.ctx.getConstInt64(32) : &@IR.Value)),
        (self.i32_ty : &@IR.IntegerType),
      )
      let w2 = self.builder.createTrunc(hi, (self.i32_ty : &@IR.IntegerType))
      let w3 = self.builder.createTrunc(
        self.builder.createLShr(hi, (self.ctx.getConstInt64(32) : &@IR.Value)),
        (self.i32_ty : &@IR.IntegerType),
      )
      Some(self.make_v128([w0, w1, w2, w3]))
    }
    "%v128.lo" | "%v128.hi" => {
      let vec = lower_arg(args[0], "argument")
      let words = self.load_v128_words(vec)
      let result = if name == "%v128.lo" {
        let hi32 = self.builder.createSExt(
          words[1],
          (self.i64_ty : &@IR.IntegerType),
        )
        let lo32 = self.builder.createZExt(
          words[0],
          (self.i64_ty : &@IR.IntegerType),
        )
        self.builder.createOr(
          self.builder.createShl(
            hi32,
            (self.ctx.getConstInt64(32) : &@IR.Value),
          ),
          lo32,
        )
      } else {
        let hi32 = self.builder.createSExt(
          words[3],
          (self.i64_ty : &@IR.IntegerType),
        )
        let lo32 = self.builder.createZExt(
          words[2],
          (self.i64_ty : &@IR.IntegerType),
        )
        self.builder.createOr(
          self.builder.createShl(
            hi32,
            (self.ctx.getConstInt64(32) : &@IR.Value),
          ),
          lo32,
        )
      }
      drop_arg(args[0], vec)
      Some(result)
    }
    "%refeq" => {
      // Heap objects compare by pointer (physical identity);
      // scalars compare by value. Both arguments share one `ResTy`
      // (enforced in `check_prim`). MoonLLVM's `createICmp` only
      // accepts integer operands, so pointers go through `ptrtoint`.
      let a = lower_arg(args[0], "first argument")
      let b = lower_arg(args[1], "second argument")
      let result = if is_counted_ty(args[0].ty) {
        let a_int = self.builder.createPtrToInt(a, self.i64_ty)
        let b_int = self.builder.createPtrToInt(b, self.i64_ty)
        let eq = self.builder.createICmpEQ(a_int, b_int)
        drop_operands((args[0], a), (args[1], b))
        eq
      } else {
        compare("==", args[0], args[1], a, b)
      }
      Some(result)
    }
    "%string.unsafe_from_uint16_fixedarray" => {
      // Copy the `UInt16` code units into a fresh `String` payload
      // (the source array is dropped once copied; the string takes
      // ownership of the copy). Mirrors `char_to_string`'s
      // raw-string build: `moonbit_make_string_raw(len)` returns a
      // `uint16_t *`. Slots are `i32` containers holding a 16-bit
      // value; `Trunc` narrows each to an `i16` unit.
      let target = lower_arg(args[0], "argument")
      let count = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(target),
      )
      let str_ptr = self.call_runtime_ptr("moonbit_make_string_raw", [count])
      let func = self.builder.getInsertFunction()
      let index_ptr = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("u16_str_idx"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        index_ptr,
      )
      let cond_bb = self.add_block(func, "u16_str_cond")
      let body_bb = self.add_block(func, "u16_str_body")
      let step_bb = self.add_block(func, "u16_str_step")
      let merge_bb = self.add_block(func, "u16_str_merge")
      let _ = self.builder.createBr(cond_bb)
      self.builder.setInsertPoint(cond_bb)
      let current = self.builder.createLoad(self.i32_ty, index_ptr)
      let in_range = self.builder.createICmpSLT(current, count)
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
      }
      self.builder.setInsertPoint(body_bb)
      let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
      let unit = self.builder.createLoad(
        self.i32_ty,
        self.element_ptr(target, self.i32_ty, index_value),
      )
      // Store the two bytes separately: `createTrunc` to `i16`
      // masks with `andi 65535`, which GAS rejects (12-bit
      // immediate range), and `createStore` sizes by the value
      // type, so an `i32` value through an `i16` pointer would
      // emit a 4-byte store at a 2-byte stride. Byte stores are
      // safe on every backend (same byte-mask idiom as
      // `char_to_string`'s raw-string build).
      let byte_index = self.builder.createMul(
        index_value,
        (self.ctx.getConstInt32(2) : &@IR.Value),
      )
      let i8_ty = self.ctx.getInt8Ty()
      let _ = self.builder.createStore(
        self.builder.createTrunc(
          self.builder.createAnd(
            unit,
            (self.ctx.getConstInt32(0xFF) : &@IR.Value),
          ),
          (i8_ty : &@IR.IntegerType),
        ),
        self.element_ptr(str_ptr, (i8_ty : &@IR.Type), byte_index),
      )
      let _ = self.builder.createStore(
        self.builder.createTrunc(
          self.builder.createAnd(
            self.builder.createLShr(
              unit,
              (self.ctx.getConstInt32(8) : &@IR.Value),
            ),
            (self.ctx.getConstInt32(0xFF) : &@IR.Value),
          ),
          (i8_ty : &@IR.IntegerType),
        ),
        self.element_ptr(
          str_ptr,
          (i8_ty : &@IR.Type),
          self.builder.createAdd(
            byte_index,
            (self.ctx.getConstInt32(1) : &@IR.Value),
          ),
        ),
      )
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createBr(step_bb)
      }
      self.builder.setInsertPoint(step_bb)
      let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
      let _ = self.builder.createStore(
        self.builder.createAdd(
          next_value,
          (self.ctx.getConstInt32(1) : &@IR.Value),
        ),
        index_ptr,
      )
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createBr(cond_bb)
      }
      self.builder.setInsertPoint(merge_bb)
      drop_arg(args[0], target)
      Some(str_ptr)
    }
    "%panic" => {
      // Never-returning: `moonbit_panic` prints `PanicError` and
      // aborts; the following zero-value `ret` is unreachable but
      // terminates the block for the builder. `lower_function` skips
      // its implicit return once the block is terminated.
      let _ = self.builder.createCall(self.runtime_func("moonbit_panic"), [])
      self.trap_ret_zero()
      None
    }
    "%abort" => {
      // Never-returning: print the message to stderr, then trap.
      // `mb_eprintln_string` decrefs the owned message itself and
      // returns, so `trap_ret` still emits the `mb_abort` call.
      let msg = lower_arg(args[0], "message")
      if !self.block_terminated() {
        let _ = self.call_runtime("mb_eprintln_string", [msg])
        self.trap_ret()
      }
      None
    }
    "%unsafe_is_unique_ref" => {
      // Borrows the reference without retaining it (core doc):
      // `TEVar` reads incref, which would make every query false,
      // so a bare variable is read straight from its binding (alloca
      // load / global load / env slot) with no incref and no drop;
      // any other expression lowers to a fresh owned value, is
      // queried, then dropped.
      let borrowed = match args[0].kind {
        TEVar(name) =>
          match mut_env.get(name) {
            Some(slot) =>
              Some(self.builder.createLoad(self.alloca_type(args[0].ty), slot))
            None =>
              match self.top_let_globals.get(name) {
                Some(global) =>
                  Some(
                    self.builder.createLoad(
                      self.value_type(args[0].ty),
                      (global : &@IR.Value),
                    ),
                  )
                None => env.get(name)
              }
          }
        _ => None
      }
      let (ptr, owned) = match borrowed {
        Some(ptr) => (ptr, false)
        None => (lower_arg(args[0], "argument"), true)
      }
      let unique = self.call_runtime("moonbit_is_unique_ptr", [ptr])
      if owned {
        drop_arg(args[0], ptr)
      }
      Some(
        self.builder.createICmpNE(
          unique,
          (self.ctx.getConstInt32(0) : &@IR.Value),
        ),
      )
    }
    "%error.to_string" => {
      // `Error` is an opaque placeholder with no readable payload:
      // return a fixed `"Error"` string (fresh owned reference,
      // transferred into the result). `ResError` is not counted, so
      // the argument's drop is a no-op.
      drop_arg(args[0], lower_arg(args[0], "argument"))
      let ptr = self.call_runtime_ptr("moonbit_make_string_raw", [
        (self.ctx.getConstInt32(5) : &@IR.Value),
      ])
      for i, unit in [69, 114, 114, 111, 114] {
        let _ = self.builder.createStore(
          (self.ctx.getConstInt16(Int16::from_int(unit)) : &@IR.Value),
          self.element_ptr(
            ptr,
            (self.i16_ty : &@IR.Type),
            (self.ctx.getConstInt32(i) : &@IR.Value),
          ),
        )
      }
      Some(ptr)
    }
    "%loc_to_string" => {
      // `SourceLoc` is an opaque placeholder with no readable
      // payload: the frontend has no compiler-injected location
      // values, so return a fixed `"<loc>"` placeholder string
      // (fresh owned reference, transferred into the result).
      // `ResSourceLoc` is not counted, so the argument's drop is
      // a no-op. This is a fidelity boundary: no file/line/column
      // rendering is attempted.
      drop_arg(args[0], lower_arg(args[0], "argument"))
      let ptr = self.call_runtime_ptr("moonbit_make_string_raw", [
        (self.ctx.getConstInt32(5) : &@IR.Value),
      ])
      for i, unit in [60, 108, 111, 99, 62] {
        let _ = self.builder.createStore(
          (self.ctx.getConstInt16(Int16::from_int(unit)) : &@IR.Value),
          self.element_ptr(
            ptr,
            (self.i16_ty : &@IR.Type),
            (self.ctx.getConstInt32(i) : &@IR.Value),
          ),
        )
      }
      Some(ptr)
    }
    _ =>
      raise FrontendError(
        "internal lowering error: unsupported inline primitive '\{name}'",
      )
  }
}

///|
/// Lower one of the 17 `%v128.*` SIMD intrinsics (core
/// `builtin/simd.mbt`) as a scalar simulation over the four `i32`
/// words of the `V128` object. `i8` lanes are the four bytes of
/// each word (little-endian, lane 0 in the lowest byte of `w0`);
/// `i16` lanes are the two 16-bit halves of each word (lane 0 in
/// the low half of `w0`). Every argument is lowered through
/// `lower_as_value` (fresh owned references) and dropped before
/// returning; results are fresh `V128` objects, scalars, or
/// `None` for the store. FixedArray slots are `i32` containers:
/// loads mask with `0xFF` / `0xFFFF` per lane and the store
/// normalizes with `normalize_int16`. String `i16` slots use
/// `element_ptr(i16_ty)` + `zero_extend_i16`. No vector
/// instructions are emitted anywhere.

///|
/// The two i64 lanes of a `V128` as `(lo, hi)` i64 values:
/// `lo = w0 | (w1 << 32)`, `hi = w2 | (w3 << 32)` (little-endian
/// word order; lane 0 is the low word pair).
fn Lowerer::v128_i64_lanes(
  self : Lowerer,
  words : Array[&@IR.Value],
) -> Array[&@IR.Value] raise {
  let pair = fn(
    lo_word : &@IR.Value,
    hi_word : &@IR.Value,
  ) -> &@IR.Value raise {
    let lo64 = self.builder.createZExt(
      lo_word,
      (self.i64_ty : &@IR.IntegerType),
    )
    let hi64 = self.builder.createShl(
      self.builder.createZExt(hi_word, (self.i64_ty : &@IR.IntegerType)),
      (self.ctx.getConstInt64(32) : &@IR.Value),
    )
    self.builder.createOr(lo64, hi64)
  }
  [pair(words[0], words[1]), pair(words[2], words[3])]
}

///|
/// Build a `V128` from two i64 lanes, splitting each into its
/// low/high i32 words.
fn Lowerer::make_v128_from_i64_lanes(
  self : Lowerer,
  lanes : Array[&@IR.Value],
) -> &@IR.Value raise {
  let words : Array[&@IR.Value] = []
  for lane in lanes {
    words.push(self.builder.createTrunc(lane, (self.i32_ty : &@IR.IntegerType)))
    words.push(
      self.builder.createTrunc(
        self.builder.createLShr(lane, (self.ctx.getConstInt64(32) : &@IR.Value)),
        (self.i32_ty : &@IR.IntegerType),
      ),
    )
  }
  self.make_v128(words)
}

///|
/// Sign-extend an i32 lane value of `lane_bits` width (8 or 16)
/// into a full i32: arithmetic shift by `32 - lane_bits`, then
/// logical shift back. Lane values arrive already masked.
/// Sign-extend a zero-extended `lane_bits`-wide lane to i32:
/// `value - 2 * sign_bit`, where `sign_bit` is the lane's top
/// bit (0 or 2^(lane_bits-1)). Shift-free on purpose: the
/// MoonMIR RISC-V backend emits 64-bit `slli`/`srai` for
/// i32 shift-by-constant, which does not sign-extend from
/// bit 31.
fn Lowerer::sign_extend_lane(
  self : Lowerer,
  value : &@IR.Value,
  lane_bits : Int32,
) -> &@IR.Value raise {
  let sign_bit = self.mask(value, 1 << (lane_bits - 1))
  self.builder.createSub(
    value,
    self.builder.createMul(sign_bit, (self.ctx.getConstInt32(2) : &@IR.Value)),
  )
}

///|
/// Lane mask (all `lane_bits` bits set) shifted into position
/// `shift`, selected by `cond`: `cond ? (mask << shift) : 0`.
/// Computed branch-free as `(mask << shift) * zext(cond)`, like
/// `lane_mask_or` (MoonMIR has no `SelectInst` translation).
fn Lowerer::lane_mask_select(
  self : Lowerer,
  cond : &@IR.Value,
  mask_value : Int32,
  shift : Int32,
) -> &@IR.Value raise {
  let cond_bit = self.builder.createZExt(cond, (self.i32_ty : &@IR.IntegerType))
  let shifted = self.builder.createShl(
    (self.ctx.getConstInt32(mask_value) : &@IR.Value),
    (self.ctx.getConstInt32(shift) : &@IR.Value),
  )
  self.builder.createMul(shifted, cond_bit)
}

///|
/// i64 lane mask selected by `cond`: `cond ? -1 : 0` (all 64
/// bits set when true), branch-free as `0 - zext64(cond)`.
fn Lowerer::i64_lane_mask_select(
  self : Lowerer,
  cond : &@IR.Value,
) -> &@IR.Value raise {
  let cond_bit = self.builder.createZExt(cond, (self.i64_ty : &@IR.IntegerType))
  self.builder.createSub((self.ctx.getConstInt64(0) : &@IR.Value), cond_bit)
}

///|
/// `cond ? a : b` for i32 values, branch-free: `0 - zext(cond)`
/// is -1 (all bits) when true and 0 when false, so
/// `(a & m) | (b & ~m)` selects `a` or `b` bit-wise.
fn Lowerer::select_i32(
  self : Lowerer,
  cond : &@IR.Value,
  a : &@IR.Value,
  b : &@IR.Value,
) -> &@IR.Value raise {
  let m = self.i64_lane_mask_select(cond)
  let m32 = self.builder.createTrunc(m, (self.i32_ty : &@IR.IntegerType))
  self.builder.createOr(
    self.builder.createAnd(a, m32),
    self.builder.createAnd(b, self.builder.createNot(m32)),
  )
}

///|
/// `cond ? a : b` for i64 values, branch-free (see `select_i32`).
fn Lowerer::select_i64(
  self : Lowerer,
  cond : &@IR.Value,
  a : &@IR.Value,
  b : &@IR.Value,
) -> &@IR.Value raise {
  let m = self.i64_lane_mask_select(cond)
  self.builder.createOr(
    self.builder.createAnd(a, m),
    self.builder.createAnd(b, self.builder.createNot(m)),
  )
}

///|
/// `cond ? a : b` for float values, branch-free: the integer
/// mask selected by `cond` (`i64_lane_mask_select`, all-ones when
/// true) is bitcast to the float width and used as a bitwise
/// selector, mirroring `select_i32`/`select_i64`.
fn Lowerer::select_float(
  self : Lowerer,
  cond : &@IR.Value,
  a : &@IR.Value,
  b : &@IR.Value,
  is_64 : Bool,
) -> &@IR.Value raise {
  // `createAnd`/`createOr` only accept integer operands, so the
  // bitwise selection runs in the integer domain (width-matched
  // all-ones mask when `cond` holds) and bitcasts back.
  let a_int = if is_64 {
    self.builder.createBitCast(a, self.i64_ty)
  } else {
    self.builder.createBitCast(a, self.i32_ty)
  }
  let b_int = if is_64 {
    self.builder.createBitCast(b, self.i64_ty)
  } else {
    self.builder.createBitCast(b, self.i32_ty)
  }
  let m = if is_64 {
    self.i64_lane_mask_select(cond)
  } else {
    self.lane_mask_select(cond, -1, 0)
  }
  let result = self.builder.createOr(
    self.builder.createAnd(a_int, m),
    self.builder.createAnd(b_int, self.builder.createNot(m)),
  )
  if is_64 {
    self.builder.createBitCast(result, self.f64_ty)
  } else {
    self.builder.createBitCast(result, self.f32_ty)
  }
}

///|
/// Extract lane `lane` from `words` for lane widths 8, 16 and
/// 32 bits. The index wraps modulo the lane count (core's
/// `u8_lane`/`u16_lane`/`u32_lane` fallbacks take `lane < 2 ?
/// lo : hi`, `lane % 2`, ...), so `lane` is first masked with
/// `lane_count - 1`. The lane value is computed for each of the
/// four words at the in-word shift and selected branch-free by
/// word index; `sign` sign-extends the result for 8/16-bit
/// lanes. Returns an i32 value (zero- or sign-extended).
fn Lowerer::v128_extract_lane_i32(
  self : Lowerer,
  words : Array[&@IR.Value],
  lane : &@IR.Value,
  lane_bits : Int32,
  lane_count : Int32,
  sign : Bool,
) -> &@IR.Value raise {
  let lanes_per_word = 32 / lane_bits
  let masked = self.builder.createAnd(
    lane,
    (self.ctx.getConstInt32(lane_count - 1) : &@IR.Value),
  )
  let shift_value = self.builder.createMul(
    self.builder.createAnd(
      masked,
      (self.ctx.getConstInt32(lanes_per_word - 1) : &@IR.Value),
    ),
    (self.ctx.getConstInt32(lane_bits) : &@IR.Value),
  )
  let lane_mask = if lane_bits == 32 { -1 } else { (1 << lane_bits) - 1 }
  let mut result : &@IR.Value? = None
  let mut wi = 0
  while wi < 4 {
    let lane_value = self.mask(
      self.builder.createLShr(words[wi], shift_value),
      lane_mask,
    )
    match result {
      None => result = Some(lane_value)
      Some(acc) =>
        result = Some(
          self.select_i32(
            self.builder.createAnd(
              self.builder.createICmpUGE(
                masked,
                (self.ctx.getConstInt32(wi * lanes_per_word) : &@IR.Value),
              ),
              self.builder.createICmpULT(
                masked,
                (self.ctx.getConstInt32((wi + 1) * lanes_per_word) : &@IR.Value),
              ),
            ),
            lane_value,
            acc,
          ),
        )
    }
    wi = wi + 1
  }
  match result {
    Some(value) =>
      if sign && lane_bits < 32 {
        self.sign_extend_lane(value, lane_bits)
      } else {
        value
      }
    None =>
      raise FrontendError(
        "internal lowering error: v128 lane extraction produced no value",
      )
  }
}

///|
/// Lower `intrinsic` (a supported `%v128.*` name) against
/// already typechecked arguments. Dispatches through the
/// signature table in `v128_table.mbt`; the lowering is per-lane
/// scalar over the 4 x i32 word layout (MoonMIR has no vector
/// lowering).
fn Lowerer::lower_v128(
  self : Lowerer,
  intrinsic : String,
  args : Array[TypedExpr],
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  fn lower_arg(expr : TypedExpr) -> &@IR.Value raise {
    self.lower_as_value(expr, env, mut_env, loops, "'\{intrinsic}' argument")
  }
  fn drop_arg(expr : TypedExpr, value : &@IR.Value) -> Unit raise {
    if !self.block_terminated() {
      self.drop_value(expr.ty, value)
    }
  }
  fn drop_all(values : Array[(TypedExpr, &@IR.Value)]) -> Unit raise {
    for (expr, value) in values {
      drop_arg(expr, value)
    }
  }
  match intrinsic {
    "%v128.i8x16_splat" => {
      let value = self.mask(lower_arg(args[0]), 0xFF)
      let word = self.builder.createOr(
        self.builder.createOr(
          self.builder.createOr(
            value,
            self.builder.createShl(
              value,
              (self.ctx.getConstInt32(8) : &@IR.Value),
            ),
          ),
          self.builder.createShl(
            value,
            (self.ctx.getConstInt32(16) : &@IR.Value),
          ),
        ),
        self.builder.createShl(value, (self.ctx.getConstInt32(24) : &@IR.Value)),
      )
      Some(self.make_v128([word, word, word, word]))
    }
    "%v128.i16x8_splat" => {
      let value = self.mask(lower_arg(args[0]), 0xFFFF)
      let word = self.builder.createOr(
        value,
        self.builder.createShl(value, (self.ctx.getConstInt32(16) : &@IR.Value)),
      )
      Some(self.make_v128([word, word, word, word]))
    }
    "%v128.v128_load" => {
      // 16 bytes at `offset`: byte lane `k` is `bytes[offset + k]`
      // (word `k / 4`, byte `k % 4` within the word).
      let target = lower_arg(args[0])
      let offset = lower_arg(args[1])
      let words : Array[&@IR.Value] = []
      let mut wi = 0
      while wi < 4 {
        let mut word = (self.ctx.getConstInt32(0) : &@IR.Value)
        let mut bi = 0
        while bi < 4 {
          let idx = self.builder.createAdd(
            offset,
            (self.ctx.getConstInt32(wi * 4 + bi) : &@IR.Value),
          )
          // FixedArray[Byte] slots are i32 containers (see
          // `elem_type`); mask the loaded word down to its byte.
          let byte = self.mask(
            self.builder.createLoad(
              self.i32_ty,
              self.element_ptr(target, self.i32_ty, idx),
            ),
            0xFF,
          )
          let shifted = self.builder.createShl(
            byte,
            (self.ctx.getConstInt32(bi * 8) : &@IR.Value),
          )
          word = self.builder.createOr(word, shifted)
          bi = bi + 1
        }
        words.push(word)
        wi = wi + 1
      }
      drop_all([(args[0], target), (args[1], offset)])
      Some(self.make_v128(words))
    }
    "%v128.v128_load_i16x8" => {
      // 8 consecutive `UInt16` lanes at `offset`: lane `k` is word
      // `k / 2`, half `k % 2` within the word.
      let target = lower_arg(args[0])
      let offset = lower_arg(args[1])
      let lane_value = fn(k : Int32) -> &@IR.Value raise {
        let idx = self.builder.createAdd(
          offset,
          (self.ctx.getConstInt32(k) : &@IR.Value),
        )
        match args[0].ty {
          ResString => {
            let unit = self.builder.createLoad(
              (self.i16_ty : &@IR.Type),
              self.element_ptr(target, (self.i16_ty : &@IR.Type), idx),
            )
            self.zero_extend_i16(unit)
          }
          ResFixedArray(ResUInt16) =>
            self.mask(
              self.builder.createLoad(
                self.i32_ty,
                self.element_ptr(target, self.i32_ty, idx),
              ),
              0xFFFF,
            )
          _ =>
            raise FrontendError(
              "internal lowering error: '%v128.v128_load_i16x8' target is not a String or FixedArray[UInt16]",
            )
        }
      }
      let words : Array[&@IR.Value] = []
      let mut wi = 0
      while wi < 4 {
        words.push(
          self.builder.createOr(
            lane_value(wi * 2),
            self.builder.createShl(
              lane_value(wi * 2 + 1),
              (self.ctx.getConstInt32(16) : &@IR.Value),
            ),
          ),
        )
        wi = wi + 1
      }
      drop_all([(args[0], target), (args[1], offset)])
      Some(self.make_v128(words))
    }
    "%v128.v128_store_i16x8" => {
      let target = lower_arg(args[0])
      let offset = lower_arg(args[1])
      let value_ptr = lower_arg(args[2])
      let words = self.load_v128_words(value_ptr)
      let mut k = 0
      while k < 8 {
        let idx = self.builder.createAdd(
          offset,
          (self.ctx.getConstInt32(k) : &@IR.Value),
        )
        let lane = self.lane_of(words[k / 2], k % 2 * 16, 0xFFFF)
        let _ = self.builder.createStore(
          self.normalize_int16(lane, ResUInt16),
          self.element_ptr(target, self.i32_ty, idx),
        )
        k = k + 1
      }
      drop_all([(args[0], target), (args[1], offset), (args[2], value_ptr)])
      None
    }
    "%v128.v128_and" | "%v128.v128_or" => {
      let a_ptr = lower_arg(args[0])
      let b_ptr = lower_arg(args[1])
      let a_words = self.load_v128_words(a_ptr)
      let b_words = self.load_v128_words(b_ptr)
      let words : Array[&@IR.Value] = []
      let mut i = 0
      while i < 4 {
        words.push(
          if intrinsic == "%v128.v128_and" {
            self.builder.createAnd(a_words[i], b_words[i])
          } else {
            self.builder.createOr(a_words[i], b_words[i])
          },
        )
        i = i + 1
      }
      drop_all([(args[0], a_ptr), (args[1], b_ptr)])
      Some(self.make_v128(words))
    }
    "%v128.v128_any_true" => {
      let ptr = lower_arg(args[0])
      let words = self.load_v128_words(ptr)
      let mut result = self.builder.createICmpNE(
        words[0],
        (self.ctx.getConstInt32(0) : &@IR.Value),
      )
      let mut wi = 1
      while wi < 4 {
        result = self.builder.createOr(
          result,
          self.builder.createICmpNE(
            words[wi],
            (self.ctx.getConstInt32(0) : &@IR.Value),
          ),
        )
        wi = wi + 1
      }
      drop_all([(args[0], ptr)])
      Some(result)
    }
    "%v128.i16x8_add" | "%v128.i16x8_sub" => {
      // Per-lane 16-bit wrapping: operate on each 16-bit half and
      // repack, discarding the carry into the neighbouring half.
      let a_ptr = lower_arg(args[0])
      let b_ptr = lower_arg(args[1])
      let a_words = self.load_v128_words(a_ptr)
      let b_words = self.load_v128_words(b_ptr)
      let words : Array[&@IR.Value] = []
      let mut i = 0
      while i < 4 {
        let mut word = (self.ctx.getConstInt32(0) : &@IR.Value)
        for half in [0, 16] {
          let a_lane = self.lane_of(a_words[i], half, 0xFFFF)
          let b_lane = self.lane_of(b_words[i], half, 0xFFFF)
          let summed = if intrinsic == "%v128.i16x8_add" {
            self.builder.createAdd(a_lane, b_lane)
          } else {
            self.builder.createSub(a_lane, b_lane)
          }
          word = self.builder.createOr(
            word,
            self.builder.createShl(
              self.mask(summed, 0xFFFF),
              (self.ctx.getConstInt32(half) : &@IR.Value),
            ),
          )
        }
        words.push(word)
        i = i + 1
      }
      drop_all([(args[0], a_ptr), (args[1], b_ptr)])
      Some(self.make_v128(words))
    }
    "%v128.i16x8_le_u" => {
      // Unsigned `<=` per 16-bit lane; the lane becomes `0xFFFF`
      // when true.
      let a_ptr = lower_arg(args[0])
      let b_ptr = lower_arg(args[1])
      let a_words = self.load_v128_words(a_ptr)
      let b_words = self.load_v128_words(b_ptr)
      let words : Array[&@IR.Value] = []
      let mut i = 0
      while i < 4 {
        let mut word = (self.ctx.getConstInt32(0) : &@IR.Value)
        for half in [0, 16] {
          let cond = self.builder.createICmpULE(
            self.lane_of(a_words[i], half, 0xFFFF),
            self.lane_of(b_words[i], half, 0xFFFF),
          )
          word = self.builder.createOr(
            word,
            self.lane_mask_or(cond, 0xFFFF, half),
          )
        }
        words.push(word)
        i = i + 1
      }
      drop_all([(args[0], a_ptr), (args[1], b_ptr)])
      Some(self.make_v128(words))
    }
    "%v128.i8x16_eq" => {
      let a_ptr = lower_arg(args[0])
      let b_ptr = lower_arg(args[1])
      let a_words = self.load_v128_words(a_ptr)
      let b_words = self.load_v128_words(b_ptr)
      let words : Array[&@IR.Value] = []
      let mut i = 0
      while i < 4 {
        let mut word = (self.ctx.getConstInt32(0) : &@IR.Value)
        for shift in [0, 8, 16, 24] {
          let cond = self.builder.createICmpEQ(
            self.lane_of(a_words[i], shift, 0xFF),
            self.lane_of(b_words[i], shift, 0xFF),
          )
          word = self.builder.createOr(
            word,
            self.lane_mask_or(cond, 0xFF, shift),
          )
        }
        words.push(word)
        i = i + 1
      }
      drop_all([(args[0], a_ptr), (args[1], b_ptr)])
      Some(self.make_v128(words))
    }
    "%v128.i16x8_eq" => {
      let a_ptr = lower_arg(args[0])
      let b_ptr = lower_arg(args[1])
      let a_words = self.load_v128_words(a_ptr)
      let b_words = self.load_v128_words(b_ptr)
      let words : Array[&@IR.Value] = []
      let mut i = 0
      while i < 4 {
        let mut word = (self.ctx.getConstInt32(0) : &@IR.Value)
        for half in [0, 16] {
          let cond = self.builder.createICmpEQ(
            self.lane_of(a_words[i], half, 0xFFFF),
            self.lane_of(b_words[i], half, 0xFFFF),
          )
          word = self.builder.createOr(
            word,
            self.lane_mask_or(cond, 0xFFFF, half),
          )
        }
        words.push(word)
        i = i + 1
      }
      drop_all([(args[0], a_ptr), (args[1], b_ptr)])
      Some(self.make_v128(words))
    }
    "%v128.i8x16_bitmask" => {
      // Bit `i` of the result is bit 7 of byte lane `i`.
      let ptr = lower_arg(args[0])
      let words = self.load_v128_words(ptr)
      let mut result = (self.ctx.getConstInt32(0) : &@IR.Value)
      let mut lane = 0
      while lane < 16 {
        let word = words[lane / 4]
        let bit = self.builder.createAnd(
          self.builder.createLShr(
            word,
            (self.ctx.getConstInt32(lane % 4 * 8 + 7) : &@IR.Value),
          ),
          (self.ctx.getConstInt32(1) : &@IR.Value),
        )
        result = self.builder.createOr(
          result,
          self.builder.createShl(
            bit,
            (self.ctx.getConstInt32(lane) : &@IR.Value),
          ),
        )
        lane = lane + 1
      }
      drop_all([(args[0], ptr)])
      Some(result)
    }
    "%v128.i16x8_bitmask" => {
      // Bit `i` of the result is bit 15 of 16-bit lane `i`.
      let ptr = lower_arg(args[0])
      let words = self.load_v128_words(ptr)
      let mut result = (self.ctx.getConstInt32(0) : &@IR.Value)
      let mut lane = 0
      while lane < 8 {
        let word = words[lane / 2]
        let bit = self.builder.createAnd(
          self.builder.createLShr(
            word,
            (self.ctx.getConstInt32(lane % 2 * 16 + 15) : &@IR.Value),
          ),
          (self.ctx.getConstInt32(1) : &@IR.Value),
        )
        result = self.builder.createOr(
          result,
          self.builder.createShl(
            bit,
            (self.ctx.getConstInt32(lane) : &@IR.Value),
          ),
        )
        lane = lane + 1
      }
      drop_all([(args[0], ptr)])
      Some(result)
    }
    "%v128.i8x16_all_true" => {
      // Every byte lane is non-zero.
      let ptr = lower_arg(args[0])
      let words = self.load_v128_words(ptr)
      let mut result = self.builder.createICmpNE(
        self.lane_of(words[0], 0, 0xFF),
        (self.ctx.getConstInt32(0) : &@IR.Value),
      )
      let mut wi = 0
      while wi < 4 {
        for shift in [0, 8, 16, 24] {
          if !(wi == 0 && shift == 0) {
            result = self.builder.createAnd(
              result,
              self.builder.createICmpNE(
                self.lane_of(words[wi], shift, 0xFF),
                (self.ctx.getConstInt32(0) : &@IR.Value),
              ),
            )
          }
        }
        wi = wi + 1
      }
      drop_all([(args[0], ptr)])
      Some(result)
    }
    "%v128.i16x8_all_true" => {
      // Every 16-bit lane is non-zero.
      let ptr = lower_arg(args[0])
      let words = self.load_v128_words(ptr)
      let mut result = self.builder.createICmpNE(
        self.lane_of(words[0], 0, 0xFFFF),
        (self.ctx.getConstInt32(0) : &@IR.Value),
      )
      let mut wi = 0
      while wi < 4 {
        for half in [0, 16] {
          if !(wi == 0 && half == 0) {
            result = self.builder.createAnd(
              result,
              self.builder.createICmpNE(
                self.lane_of(words[wi], half, 0xFFFF),
                (self.ctx.getConstInt32(0) : &@IR.Value),
              ),
            )
          }
        }
        wi = wi + 1
      }
      drop_all([(args[0], ptr)])
      Some(result)
    }
    _ => self.lower_v128_template(intrinsic, args, env, mut_env, loops)
  }
}

///|
/// Table-driven lowering for the `%v128.*` names not handled by
/// the explicit #436 branches above: the 92 batch-1 names. The
/// template key (from `v128_table.mbt`) selects the per-lane
/// scalar operation; lane geometry comes from the spec.
fn Lowerer::lower_v128_template(
  self : Lowerer,
  intrinsic : String,
  args : Array[TypedExpr],
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let spec = match v128_spec(intrinsic) {
    Some(spec) => spec
    None =>
      raise FrontendError(
        "internal lowering error: unsupported v128 intrinsic '\{intrinsic}'",
      )
  }
  fn lower_arg(expr : TypedExpr) -> &@IR.Value raise {
    self.lower_as_value(expr, env, mut_env, loops, "'\{intrinsic}' argument")
  }
  fn drop_arg(expr : TypedExpr, value : &@IR.Value) -> Unit raise {
    if !self.block_terminated() {
      self.drop_value(expr.ty, value)
    }
  }
  fn drop_all(values : Array[(TypedExpr, &@IR.Value)]) -> Unit raise {
    for (expr, value) in values {
      drop_arg(expr, value)
    }
  }
  let lane_bits = spec.lane_bits
  let lane_count = spec.lane_count
  // Whole-word `v128` templates have lane_bits 0; they never use
  // the lane geometry, so guard the division.
  let lanes_per_word = if lane_bits == 0 || lane_bits == 64 {
    if lane_bits == 64 {
      2
    } else {
      1
    }
  } else {
    32 / lane_bits
  }
  let lane_mask = if lane_bits == 32 { -1 } else { (1 << lane_bits) - 1 }
  // Pack a computed i32 lane value into `word`, OR-ing the masked
  // lane at `shift`.
  fn pack_lane(
    word : &@IR.Value,
    lane_value : &@IR.Value,
    shift : Int32,
  ) -> &@IR.Value raise {
    self.builder.createOr(
      word,
      self.builder.createShl(
        self.mask(lane_value, lane_mask),
        (self.ctx.getConstInt32(shift) : &@IR.Value),
      ),
    )
  }
  // Map a unary per-lane function over one V128 (i32 lanes).
  fn map1_i32(
    ptr : &@IR.Value,
    f : (&@IR.Value) -> &@IR.Value raise,
  ) -> &@IR.Value raise {
    let words = self.load_v128_words(ptr)
    let out : Array[&@IR.Value] = []
    let mut wi = 0
    while wi < 4 {
      let mut word = (self.ctx.getConstInt32(0) : &@IR.Value)
      let mut li = 0
      while li < lanes_per_word {
        let lane = self.lane_of(words[wi], li * lane_bits, lane_mask)
        word = pack_lane(word, f(lane), li * lane_bits)
        li = li + 1
      }
      out.push(word)
      wi = wi + 1
    }
    self.make_v128(out)
  }
  // Map a binary per-lane function over two V128s (i32 lanes).
  fn zip2_i32(
    a_ptr : &@IR.Value,
    b_ptr : &@IR.Value,
    f : (&@IR.Value, &@IR.Value) -> &@IR.Value raise,
  ) -> &@IR.Value raise {
    let a_words = self.load_v128_words(a_ptr)
    let b_words = self.load_v128_words(b_ptr)
    let out : Array[&@IR.Value] = []
    let mut wi = 0
    while wi < 4 {
      let mut word = (self.ctx.getConstInt32(0) : &@IR.Value)
      let mut li = 0
      while li < lanes_per_word {
        let a_lane = self.lane_of(a_words[wi], li * lane_bits, lane_mask)
        let b_lane = self.lane_of(b_words[wi], li * lane_bits, lane_mask)
        word = pack_lane(word, f(a_lane, b_lane), li * lane_bits)
        li = li + 1
      }
      out.push(word)
      wi = wi + 1
    }
    self.make_v128(out)
  }
  // Map a unary per-lane function over one V128 (i64 lanes).
  fn map1_i64(
    ptr : &@IR.Value,
    f : (&@IR.Value) -> &@IR.Value raise,
  ) -> &@IR.Value raise {
    let lanes = self.v128_i64_lanes(self.load_v128_words(ptr))
    let out : Array[&@IR.Value] = []
    for lane in lanes {
      out.push(f(lane))
    }
    self.make_v128_from_i64_lanes(out)
  }
  // Map a binary per-lane function over two V128s (i64 lanes).
  fn zip2_i64(
    a_ptr : &@IR.Value,
    b_ptr : &@IR.Value,
    f : (&@IR.Value, &@IR.Value) -> &@IR.Value raise,
  ) -> &@IR.Value raise {
    let a_lanes = self.v128_i64_lanes(self.load_v128_words(a_ptr))
    let b_lanes = self.v128_i64_lanes(self.load_v128_words(b_ptr))
    let out : Array[&@IR.Value] = []
    let mut i = 0
    while i < 2 {
      out.push(f(a_lanes[i], b_lanes[i]))
      i = i + 1
    }
    self.make_v128_from_i64_lanes(out)
  }
  // Comparison condition for one lane pair. `template` is one of
  // `eq` / `ne` / `lt_s` / `le_s` / `gt_s` / `ge_s` /
  // `lt_u` / `le_u` / `gt_u` / `ge_u`. Signed 8/16-bit lanes are
  // sign-extended before the S-comparison; 32-bit lanes compare
  // directly in i32; i64 lanes compare in i64.
  fn cmp_cond(
    a : &@IR.Value,
    b : &@IR.Value,
    template : String,
  ) -> &@IR.Value raise {
    let is_64 = lane_bits == 64
    let a_cmp = if template.has_suffix("_s") && !is_64 && lane_bits < 32 {
      self.sign_extend_lane(a, lane_bits)
    } else {
      a
    }
    let b_cmp = if template.has_suffix("_s") && !is_64 && lane_bits < 32 {
      self.sign_extend_lane(b, lane_bits)
    } else {
      b
    }
    match (template, is_64) {
      ("eq", _) => self.builder.createICmpEQ(a_cmp, b_cmp)
      ("ne", _) => self.builder.createICmpNE(a_cmp, b_cmp)
      ("lt_s", _) => self.builder.createICmpSLT(a_cmp, b_cmp)
      ("le_s", _) => self.builder.createICmpSLE(a_cmp, b_cmp)
      ("gt_s", _) => self.builder.createICmpSGT(a_cmp, b_cmp)
      ("ge_s", _) => self.builder.createICmpSGE(a_cmp, b_cmp)
      ("lt_u", _) => self.builder.createICmpULT(a_cmp, b_cmp)
      ("le_u", _) => self.builder.createICmpULE(a_cmp, b_cmp)
      ("gt_u", _) => self.builder.createICmpUGT(a_cmp, b_cmp)
      ("ge_u", _) => self.builder.createICmpUGE(a_cmp, b_cmp)
      _ =>
        raise FrontendError(
          "internal lowering error: unknown comparison template '\{template}'",
        )
    }
  }
  // Pack a comparison result: all `lane_bits` bits set when the
  // condition holds.
  fn cmp_pack_i32(
    word : &@IR.Value,
    cond : &@IR.Value,
    shift : Int32,
  ) -> &@IR.Value raise {
    self.builder.createOr(word, self.lane_mask_select(cond, lane_mask, shift))
  }
  // Batch-2 float lanes: dispatched before the integer arm
  // below, which would otherwise treat f64x2 lanes as i64.
  // (`const` stays with the shared constructor arm.)
  if (spec.lane == "f32x4" || spec.lane == "f64x2") && spec.template != "const" {
    return self.lower_v128_float_template(spec, args, env, mut_env, loops)
  }
  match spec.template {
    "add"
    | "sub"
    | "mul"
    | "neg"
    | "abs"
    | "eq"
    | "ne"
    | "lt_s"
    | "le_s"
    | "gt_s"
    | "ge_s"
    | "lt_u"
    | "le_u"
    | "gt_u"
    | "ge_u" =>
      if lane_bits == 64 {
        match spec.template {
          "add" => {
            let a = lower_arg(args[0])
            let b = lower_arg(args[1])
            let result = zip2_i64(a, b, fn(a_lane, b_lane) {
              self.builder.createAdd(a_lane, b_lane)
            })
            drop_all([(args[0], a), (args[1], b)])
            Some(result)
          }
          "sub" => {
            let a = lower_arg(args[0])
            let b = lower_arg(args[1])
            let result = zip2_i64(a, b, fn(a_lane, b_lane) {
              self.builder.createSub(a_lane, b_lane)
            })
            drop_all([(args[0], a), (args[1], b)])
            Some(result)
          }
          "mul" => {
            let a = lower_arg(args[0])
            let b = lower_arg(args[1])
            let result = zip2_i64(a, b, fn(a_lane, b_lane) {
              self.builder.createMul(a_lane, b_lane)
            })
            drop_all([(args[0], a), (args[1], b)])
            Some(result)
          }
          "neg" => {
            let a = lower_arg(args[0])
            let result = map1_i64(a, fn(a_lane) {
              self.builder.createSub(
                (self.ctx.getConstInt64(0) : &@IR.Value),
                a_lane,
              )
            })
            drop_all([(args[0], a)])
            Some(result)
          }
          "abs" => {
            // (x ^ s) - s with s = x >> 63: INT64_MIN keeps its
            // bit pattern (wraps), matching core's Int64::abs.
            let a = lower_arg(args[0])
            let result = map1_i64(a, fn(a_lane) {
              let s = self.builder.createAShr(
                a_lane,
                (self.ctx.getConstInt64(63) : &@IR.Value),
              )
              self.builder.createSub(self.builder.createXor(a_lane, s), s)
            })
            drop_all([(args[0], a)])
            Some(result)
          }
          _ => {
            // Comparisons: all-ones i64 mask when the condition
            // holds, assembled lane by lane.
            let a = lower_arg(args[0])
            let b = lower_arg(args[1])
            let a_lanes = self.v128_i64_lanes(self.load_v128_words(a))
            let b_lanes = self.v128_i64_lanes(self.load_v128_words(b))
            let out : Array[&@IR.Value] = []
            let mut i = 0
            while i < 2 {
              out.push(
                self.i64_lane_mask_select(
                  cmp_cond(a_lanes[i], b_lanes[i], spec.template),
                ),
              )
              i = i + 1
            }
            drop_all([(args[0], a), (args[1], b)])
            Some(self.make_v128_from_i64_lanes(out))
          }
        }
      } else {
        match spec.template {
          "add" => {
            let a = lower_arg(args[0])
            let b = lower_arg(args[1])
            let result = zip2_i32(a, b, fn(a_lane, b_lane) {
              self.builder.createAdd(a_lane, b_lane)
            })
            drop_all([(args[0], a), (args[1], b)])
            Some(result)
          }
          "sub" => {
            let a = lower_arg(args[0])
            let b = lower_arg(args[1])
            let result = zip2_i32(a, b, fn(a_lane, b_lane) {
              self.builder.createSub(a_lane, b_lane)
            })
            drop_all([(args[0], a), (args[1], b)])
            Some(result)
          }
          "mul" => {
            let a = lower_arg(args[0])
            let b = lower_arg(args[1])
            let result = zip2_i32(a, b, fn(a_lane, b_lane) {
              self.builder.createMul(a_lane, b_lane)
            })
            drop_all([(args[0], a), (args[1], b)])
            Some(result)
          }
          "neg" => {
            let a = lower_arg(args[0])
            let result = map1_i32(a, fn(a_lane) {
              self.builder.createSub(
                (self.ctx.getConstInt32(0) : &@IR.Value),
                a_lane,
              )
            })
            drop_all([(args[0], a)])
            Some(result)
          }
          "abs" => {
            // (x ^ s) - s with s = x >> (lane_bits - 1), computed
            // on the zero-extended masked lane and re-masked on
            // pack: INT_MIN keeps its bit pattern.
            let a = lower_arg(args[0])
            let result = map1_i32(a, fn(a_lane) {
              // s = -1 when the lane's sign bit is set, else 0:
              // `0 - zext(sign_bit != 0)` (branch-free, no
              // shift-by-constant; see sign_extend_lane).
              let s = self.builder.createSub(
                (self.ctx.getConstInt32(0) : &@IR.Value),
                self.builder.createZExt(
                  self.builder.createICmpNE(
                    self.mask(a_lane, 1 << (lane_bits - 1)),
                    (self.ctx.getConstInt32(0) : &@IR.Value),
                  ),
                  (self.i32_ty : &@IR.IntegerType),
                ),
              )
              self.builder.createSub(
                self.builder.createXor(
                  self.sign_extend_lane(a_lane, lane_bits),
                  s,
                ),
                s,
              )
            })
            drop_all([(args[0], a)])
            Some(result)
          }
          _ => {
            let a = lower_arg(args[0])
            let b = lower_arg(args[1])
            let a_words = self.load_v128_words(a)
            let b_words = self.load_v128_words(b)
            let out : Array[&@IR.Value] = []
            let mut wi = 0
            while wi < 4 {
              let mut word = (self.ctx.getConstInt32(0) : &@IR.Value)
              let mut li = 0
              while li < lanes_per_word {
                let cond = cmp_cond(
                  self.lane_of(a_words[wi], li * lane_bits, lane_mask),
                  self.lane_of(b_words[wi], li * lane_bits, lane_mask),
                  spec.template,
                )
                word = cmp_pack_i32(word, cond, li * lane_bits)
                li = li + 1
              }
              out.push(word)
              wi = wi + 1
            }
            drop_all([(args[0], a), (args[1], b)])
            Some(self.make_v128(out))
          }
        }
      }
    "splat" =>
      if lane_bits == 64 {
        let value = lower_arg(args[0])
        let result = self.make_v128_from_i64_lanes([value, value])
        drop_all([(args[0], value)])
        Some(result)
      } else {
        let raw = lower_arg(args[0])
        // Widen the scalar argument into an i32 lane value
        // (Byte / UInt16 arrive as i32 containers; UInt as i32).
        let value = self.mask(raw, lane_mask)
        let word : Array[&@IR.Value] = []
        let mut i = 0
        while i < 4 {
          let mut w = (self.ctx.getConstInt32(0) : &@IR.Value)
          let mut li = 0
          while li < lanes_per_word {
            w = pack_lane(w, value, li * lane_bits)
            li = li + 1
          }
          word.push(w)
          i = i + 1
        }
        drop_all([(args[0], raw)])
        Some(self.make_v128(word))
      }
    "extract_lane" | "extract_lane_s" | "extract_lane_u" => {
      let ptr = lower_arg(args[0])
      let lane = lower_arg(args[1])
      let words = self.load_v128_words(ptr)
      let sign = spec.template == "extract_lane_s"
      let result = if lane_bits == 64 {
        let lanes = self.v128_i64_lanes(words)
        let masked = self.builder.createAnd(
          lane,
          (self.ctx.getConstInt32(1) : &@IR.Value),
        )
        let is_zero = self.builder.createICmpEQ(
          masked,
          (self.ctx.getConstInt32(0) : &@IR.Value),
        )
        self.select_i64(is_zero, lanes[0], lanes[1])
      } else {
        self.v128_extract_lane_i32(words, lane, lane_bits, lane_count, sign)
      }
      drop_all([(args[0], ptr), (args[1], lane)])
      Some(result)
    }
    "replace_lane" =>
      if lane_bits == 64 {
        let ptr = lower_arg(args[0])
        let replacement = lower_arg(args[1])
        let lane = lower_arg(args[2])
        let words = self.load_v128_words(ptr)
        let lanes = self.v128_i64_lanes(words)
        let is_zero = self.builder.createICmpEQ(
          lane,
          (self.ctx.getConstInt32(0) : &@IR.Value),
        )
        let is_one = self.builder.createICmpEQ(
          lane,
          (self.ctx.getConstInt32(1) : &@IR.Value),
        )
        let lo_lane = self.select_i64(is_zero, replacement, lanes[0])
        let hi_lane = self.select_i64(is_one, replacement, lanes[1])
        drop_all([(args[0], ptr), (args[1], replacement), (args[2], lane)])
        Some(self.make_v128_from_i64_lanes([lo_lane, hi_lane]))
      } else {
        let ptr = lower_arg(args[0])
        let replacement = lower_arg(args[1])
        let lane = lower_arg(args[2])
        let words = self.load_v128_words(ptr)
        let in_range = self.builder.createAnd(
          self.builder.createICmpSGE(
            lane,
            (self.ctx.getConstInt32(0) : &@IR.Value),
          ),
          self.builder.createICmpSLT(
            lane,
            (self.ctx.getConstInt32(lane_count) : &@IR.Value),
          ),
        )
        let masked = self.builder.createAnd(
          lane,
          (self.ctx.getConstInt32(lane_count - 1) : &@IR.Value),
        )
        let shift_value = self.builder.createMul(
          self.builder.createAnd(
            masked,
            (self.ctx.getConstInt32(lanes_per_word - 1) : &@IR.Value),
          ),
          (self.ctx.getConstInt32(lane_bits) : &@IR.Value),
        )
        let repl_masked = self.mask(replacement, lane_mask)
        let out : Array[&@IR.Value] = []
        let mut wi = 0
        while wi < 4 {
          let shifted_repl = self.builder.createShl(repl_masked, shift_value)
          let cleared = self.builder.createAnd(
            words[wi],
            self.builder.createNot(
              self.builder.createShl(
                (self.ctx.getConstInt32(lane_mask) : &@IR.Value),
                shift_value,
              ),
            ),
          )
          let patched = self.builder.createOr(cleared, shifted_repl)
          let is_word = self.builder.createAnd(
            self.builder.createICmpUGE(
              masked,
              (self.ctx.getConstInt32(wi * lanes_per_word) : &@IR.Value),
            ),
            self.builder.createICmpULT(
              masked,
              (self.ctx.getConstInt32((wi + 1) * lanes_per_word) : &@IR.Value),
            ),
          )
          let word = self.select_i32(
            self.builder.createAnd(in_range, is_word),
            patched,
            words[wi],
          )
          out.push(word)
          wi = wi + 1
        }
        drop_all([(args[0], ptr), (args[1], replacement), (args[2], lane)])
        Some(self.make_v128(out))
      }
    "shl" | "shr_s" | "shr_u" =>
      if lane_bits == 64 {
        let ptr = lower_arg(args[0])
        let shift = lower_arg(args[1])
        let masked64 = self.builder.createZExt(
          self.builder.createAnd(
            shift,
            (self.ctx.getConstInt32(63) : &@IR.Value),
          ),
          (self.i64_ty : &@IR.IntegerType),
        )
        let result = map1_i64(ptr, fn(a_lane) {
          match spec.template {
            "shl" => self.builder.createShl(a_lane, masked64)
            "shr_u" => self.builder.createLShr(a_lane, masked64)
            _ => self.builder.createAShr(a_lane, masked64)
          }
        })
        drop_all([(args[0], ptr), (args[1], shift)])
        Some(result)
      } else {
        let ptr = lower_arg(args[0])
        let shift = lower_arg(args[1])
        let masked = self.builder.createAnd(
          shift,
          (self.ctx.getConstInt32(lane_bits - 1) : &@IR.Value),
        )
        let result = map1_i32(ptr, fn(a_lane) {
          match spec.template {
            "shl" => self.builder.createShl(a_lane, masked)
            "shr_u" => self.builder.createLShr(a_lane, masked)
            _ =>
              self.builder.createAShr(
                self.sign_extend_lane(a_lane, lane_bits),
                masked,
              )
          }
        })
        drop_all([(args[0], ptr), (args[1], shift)])
        Some(result)
      }
    "and" | "or" | "xor" | "andnot" => {
      let a = lower_arg(args[0])
      let b = lower_arg(args[1])
      let a_words = self.load_v128_words(a)
      let b_words = self.load_v128_words(b)
      let out : Array[&@IR.Value] = []
      let mut i = 0
      while i < 4 {
        out.push(
          match spec.template {
            "and" => self.builder.createAnd(a_words[i], b_words[i])
            "or" => self.builder.createOr(a_words[i], b_words[i])
            "xor" => self.builder.createXor(a_words[i], b_words[i])
            _ =>
              self.builder.createAnd(
                a_words[i],
                self.builder.createNot(b_words[i]),
              )
          },
        )
        i = i + 1
      }
      drop_all([(args[0], a), (args[1], b)])
      Some(self.make_v128(out))
    }
    "bitselect" => {
      let a = lower_arg(args[0])
      let b = lower_arg(args[1])
      let mask_ptr = lower_arg(args[2])
      let a_words = self.load_v128_words(a)
      let b_words = self.load_v128_words(b)
      let mask_words = self.load_v128_words(mask_ptr)
      let out : Array[&@IR.Value] = []
      let mut i = 0
      while i < 4 {
        out.push(
          self.builder.createOr(
            self.builder.createAnd(a_words[i], mask_words[i]),
            self.builder.createAnd(
              b_words[i],
              self.builder.createNot(mask_words[i]),
            ),
          ),
        )
        i = i + 1
      }
      drop_all([(args[0], a), (args[1], b), (args[2], mask_ptr)])
      Some(self.make_v128(out))
    }
    "not" => {
      let ptr = lower_arg(args[0])
      let words = self.load_v128_words(ptr)
      let out : Array[&@IR.Value] = []
      for word in words {
        out.push(self.builder.createNot(word))
      }
      drop_all([(args[0], ptr)])
      Some(self.make_v128(out))
    }
    "all_true" =>
      if lane_bits == 64 {
        let ptr = lower_arg(args[0])
        let words = self.load_v128_words(ptr)
        let result = self.builder.createAnd(
          self.builder.createICmpNE(
            self.builder.createOr(words[0], words[1]),
            (self.ctx.getConstInt32(0) : &@IR.Value),
          ),
          self.builder.createICmpNE(
            self.builder.createOr(words[2], words[3]),
            (self.ctx.getConstInt32(0) : &@IR.Value),
          ),
        )
        drop_all([(args[0], ptr)])
        Some(result)
      } else {
        let ptr = lower_arg(args[0])
        let words = self.load_v128_words(ptr)
        let mut result : &@IR.Value? = None
        let mut k = 0
        while k < lane_count {
          let cond = self.builder.createICmpNE(
            self.lane_of(
              words[k / lanes_per_word],
              k % lanes_per_word * lane_bits,
              lane_mask,
            ),
            (self.ctx.getConstInt32(0) : &@IR.Value),
          )
          match result {
            None => result = Some(cond)
            Some(acc) => result = Some(self.builder.createAnd(acc, cond))
          }
          k = k + 1
        }
        drop_all([(args[0], ptr)])
        match result {
          Some(value) => Some(value)
          None =>
            raise FrontendError(
              "internal lowering error: all_true produced no condition",
            )
        }
      }
    "bitmask" =>
      if lane_bits == 64 {
        let ptr = lower_arg(args[0])
        let words = self.load_v128_words(ptr)
        let result = self.builder.createOr(
          self.builder.createAnd(
            self.builder.createLShr(
              words[1],
              (self.ctx.getConstInt32(31) : &@IR.Value),
            ),
            (self.ctx.getConstInt32(1) : &@IR.Value),
          ),
          self.builder.createShl(
            self.builder.createAnd(
              self.builder.createLShr(
                words[3],
                (self.ctx.getConstInt32(31) : &@IR.Value),
              ),
              (self.ctx.getConstInt32(1) : &@IR.Value),
            ),
            (self.ctx.getConstInt32(1) : &@IR.Value),
          ),
        )
        drop_all([(args[0], ptr)])
        Some(result)
      } else {
        let ptr = lower_arg(args[0])
        let words = self.load_v128_words(ptr)
        let mut result = (self.ctx.getConstInt32(0) : &@IR.Value)
        let mut k = 0
        while k < lane_count {
          let sign_bit = self.builder.createAnd(
            self.builder.createLShr(
              words[k / lanes_per_word],
              (
                self.ctx.getConstInt32(
                  k % lanes_per_word * lane_bits + lane_bits - 1,
                ) : &@IR.Value),
            ),
            (self.ctx.getConstInt32(1) : &@IR.Value),
          )
          result = self.builder.createOr(
            result,
            self.builder.createShl(
              sign_bit,
              (self.ctx.getConstInt32(k) : &@IR.Value),
            ),
          )
          k = k + 1
        }
        drop_all([(args[0], ptr)])
        Some(result)
      }
    "relaxed_laneselect" =>
      if lane_bits == 64 {
        let a = lower_arg(args[0])
        let b = lower_arg(args[1])
        let mask_ptr = lower_arg(args[2])
        let a_lanes = self.v128_i64_lanes(self.load_v128_words(a))
        let b_lanes = self.v128_i64_lanes(self.load_v128_words(b))
        let mask_lanes = self.v128_i64_lanes(self.load_v128_words(mask_ptr))
        let out : Array[&@IR.Value] = []
        let mut i = 0
        while i < 2 {
          let cond = self.builder.createICmpNE(
            self.builder.createAnd(
              mask_lanes[i],
              (self.ctx.getConstInt64(-9223372036854775808) : &@IR.Value),
            ),
            (self.ctx.getConstInt64(0) : &@IR.Value),
          )
          out.push(self.select_i64(cond, a_lanes[i], b_lanes[i]))
          i = i + 1
        }
        drop_all([(args[0], a), (args[1], b), (args[2], mask_ptr)])
        Some(self.make_v128_from_i64_lanes(out))
      } else {
        let a = lower_arg(args[0])
        let b = lower_arg(args[1])
        let mask_ptr = lower_arg(args[2])
        let a_words = self.load_v128_words(a)
        let b_words = self.load_v128_words(b)
        let mask_words = self.load_v128_words(mask_ptr)
        let out : Array[&@IR.Value] = []
        let mut wi = 0
        while wi < 4 {
          let mut word = (self.ctx.getConstInt32(0) : &@IR.Value)
          let mut li = 0
          while li < lanes_per_word {
            let shift = li * lane_bits
            let cond = self.builder.createICmpNE(
              self.builder.createAnd(
                self.lane_of(mask_words[wi], shift, lane_mask),
                (self.ctx.getConstInt32(1 << (lane_bits - 1)) : &@IR.Value),
              ),
              (self.ctx.getConstInt32(0) : &@IR.Value),
            )
            word = pack_lane(
              word,
              self.select_i32(
                cond,
                self.lane_of(a_words[wi], shift, lane_mask),
                self.lane_of(b_words[wi], shift, lane_mask),
              ),
              shift,
            )
            li = li + 1
          }
          out.push(word)
          wi = wi + 1
        }
        drop_all([(args[0], a), (args[1], b), (args[2], mask_ptr)])
        Some(self.make_v128(out))
      }
    "const" => {
      // Lane 0 first, little-endian: lane `k` sits at byte
      // `k * lane_bits / 8` of the 16-byte image, i.e. word
      // `k / lanes_per_word`, in-word shift `(k % lanes_per_word)
      // * lane_bits`. Float lanes are bitcast to their integer
      // width first (f32x4 -> i32, f64x2 -> i64).
      let is_float = spec.lane == "f32x4" || spec.lane == "f64x2"
      let values : Array[&@IR.Value] = []
      for expr in args {
        values.push(lower_arg(expr))
      }
      let result = if lane_bits == 64 {
        let lanes : Array[&@IR.Value] = []
        for value in values {
          lanes.push(
            if is_float {
              self.builder.createBitCast(value, self.i64_ty)
            } else {
              value
            },
          )
        }
        self.make_v128_from_i64_lanes(lanes)
      } else {
        let out : Array[&@IR.Value] = []
        let mut wi = 0
        while wi < 4 {
          let mut word = (self.ctx.getConstInt32(0) : &@IR.Value)
          let mut li = 0
          while li < lanes_per_word {
            let raw = values[wi * lanes_per_word + li]
            let value = if is_float {
              self.builder.createBitCast(raw, self.i32_ty)
            } else {
              self.mask(raw, lane_mask)
            }
            word = pack_lane(word, value, li * lane_bits)
            li = li + 1
          }
          out.push(word)
          wi = wi + 1
        }
        self.make_v128(out)
      }
      let mut i = 0
      while i < args.length() {
        drop_arg(args[i], values[i])
        i = i + 1
      }
      Some(result)
    }
    "add_sat_s" | "add_sat_u" | "sub_sat_s" | "sub_sat_u" | "avgr_u" =>
      self.lower_v128_sat(spec, args, env, mut_env, loops)
    "min_s" | "min_u" | "max_s" | "max_u" =>
      self.lower_v128_int_minmax(spec, args, env, mut_env, loops)
    "q15mulr_sat_s" | "relaxed_q15mulr_s" =>
      self.lower_v128_q15mulr(spec, args, env, mut_env, loops)
    _ =>
      raise FrontendError(
        "internal lowering error: unsupported v128 template '\{spec.template}' for '\{intrinsic}'",
      )
  }
}

///|
/// Batch-2 integer saturation / rounding-average lowering
/// (`add_sat_s/u`, `sub_sat_s/u`, `avgr_u` on i8x16/i16x8): the
/// per-lane signed/unsigned value is computed in i32 from the
/// zero-extended masked lane, clamped to the lane's min/max, and
/// re-masked on pack. `avgr_u` is `(a + b + 1) >> 1` (logical,
/// unsigned lanes). Semantics match pinned core's `lanes.mbt`
/// scalar helpers (`i8_add_sat_s`, `i8_avgr_u`, ...).
fn Lowerer::lower_v128_sat(
  self : Lowerer,
  spec : V128Spec,
  args : Array[TypedExpr],
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  fn lower_arg(expr : TypedExpr) -> &@IR.Value raise {
    self.lower_as_value(
      expr,
      env,
      mut_env,
      loops,
      "'\{spec.template}' argument",
    )
  }
  fn drop_arg(expr : TypedExpr, value : &@IR.Value) -> Unit raise {
    if !self.block_terminated() {
      self.drop_value(expr.ty, value)
    }
  }
  fn drop_all(values : Array[(TypedExpr, &@IR.Value)]) -> Unit raise {
    for (expr, value) in values {
      drop_arg(expr, value)
    }
  }
  let lane_bits = spec.lane_bits
  let lane_mask = if lane_bits == 32 { -1 } else { (1 << lane_bits) - 1 }
  let lanes_per_word = 32 / lane_bits
  let min_s = if lane_bits == 8 { -128 } else { -32768 }
  let max_s = if lane_bits == 8 { 127 } else { 32767 }
  let a = lower_arg(args[0])
  let b = lower_arg(args[1])
  let a_words = self.load_v128_words(a)
  let b_words = self.load_v128_words(b)
  let out : Array[&@IR.Value] = []
  let mut wi = 0
  while wi < 4 {
    let mut word = (self.ctx.getConstInt32(0) : &@IR.Value)
    let mut li = 0
    while li < lanes_per_word {
      let shift = li * lane_bits
      let a_lane = self.lane_of(a_words[wi], shift, lane_mask)
      let b_lane = self.lane_of(b_words[wi], shift, lane_mask)
      // Signed templates compare the sign-extended lanes; unsigned
      // ones use the zero-extended masked lanes directly.
      let signed = spec.template.has_suffix("_s")
      let a_val = if signed {
        self.sign_extend_lane(a_lane, lane_bits)
      } else {
        a_lane
      }
      let b_val = if signed {
        self.sign_extend_lane(b_lane, lane_bits)
      } else {
        b_lane
      }
      let raw = match spec.template {
        "add_sat_s" | "add_sat_u" => self.builder.createAdd(a_val, b_val)
        "sub_sat_s" | "sub_sat_u" => self.builder.createSub(a_val, b_val)
        // `(a + b + 1) >> 1` on unsigned lanes; the sum fits in
        // i32 (max 2 * 65535 + 1), so the logical shift is exact.
        _ =>
          self.builder.createLShr(
            self.builder.createAdd(
              self.builder.createAdd(a_val, b_val),
              (self.ctx.getConstInt32(1) : &@IR.Value),
            ),
            (self.ctx.getConstInt32(1) : &@IR.Value),
          )
      }
      let clamped = if spec.template == "avgr_u" {
        raw
      } else if signed {
        let hi = self.builder.createICmpSGT(
          raw,
          (self.ctx.getConstInt32(max_s) : &@IR.Value),
        )
        let lo = self.builder.createICmpSLT(
          raw,
          (self.ctx.getConstInt32(min_s) : &@IR.Value),
        )
        self.select_i32(
          hi,
          (self.ctx.getConstInt32(max_s) : &@IR.Value),
          self.select_i32(lo, (self.ctx.getConstInt32(min_s) : &@IR.Value), raw),
        )
      } else if spec.template.has_prefix("add_sat") {
        let hi = self.builder.createICmpUGT(
          raw,
          (self.ctx.getConstInt32(lane_mask) : &@IR.Value),
        )
        self.select_i32(
          hi,
          (self.ctx.getConstInt32(lane_mask) : &@IR.Value),
          raw,
        )
      } else {
        // sub_sat_u: clamp at 0 (a borrow makes the wrapped raw
        // value large, so `a < b` is the exact underflow test).
        let under = self.builder.createICmpULT(a_val, b_val)
        self.select_i32(under, (self.ctx.getConstInt32(0) : &@IR.Value), raw)
      }
      word = self.builder.createOr(
        word,
        self.builder.createShl(
          self.mask(clamped, lane_mask),
          (self.ctx.getConstInt32(shift) : &@IR.Value),
        ),
      )
      li = li + 1
    }
    out.push(word)
    wi = wi + 1
  }
  drop_all([(args[0], a), (args[1], b)])
  Some(self.make_v128(out))
}

///|
/// Batch-2 integer min/max lowering (`min_s/u`, `max_s/u` on
/// i8x16/i16x8/i32x4): per-lane signed/unsigned comparison selects
/// the winning lane. i32x4 lanes compare directly in i32; narrower
/// signed lanes are sign-extended first (as in `cmp_cond`).
fn Lowerer::lower_v128_int_minmax(
  self : Lowerer,
  spec : V128Spec,
  args : Array[TypedExpr],
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  fn lower_arg(expr : TypedExpr) -> &@IR.Value raise {
    self.lower_as_value(
      expr,
      env,
      mut_env,
      loops,
      "'\{spec.template}' argument",
    )
  }
  fn drop_arg(expr : TypedExpr, value : &@IR.Value) -> Unit raise {
    if !self.block_terminated() {
      self.drop_value(expr.ty, value)
    }
  }
  fn drop_all(values : Array[(TypedExpr, &@IR.Value)]) -> Unit raise {
    for (expr, value) in values {
      drop_arg(expr, value)
    }
  }
  let lane_bits = spec.lane_bits
  let lane_mask = if lane_bits == 32 { -1 } else { (1 << lane_bits) - 1 }
  let lanes_per_word = 32 / lane_bits
  let signed = spec.template.has_suffix("_s")
  let is_min = spec.template.has_prefix("min")
  let a = lower_arg(args[0])
  let b = lower_arg(args[1])
  let a_words = self.load_v128_words(a)
  let b_words = self.load_v128_words(b)
  let out : Array[&@IR.Value] = []
  let mut wi = 0
  while wi < 4 {
    let mut word = (self.ctx.getConstInt32(0) : &@IR.Value)
    let mut li = 0
    while li < lanes_per_word {
      let shift = li * lane_bits
      let a_lane = self.lane_of(a_words[wi], shift, lane_mask)
      let b_lane = self.lane_of(b_words[wi], shift, lane_mask)
      let a_val = if signed && lane_bits < 32 {
        self.sign_extend_lane(a_lane, lane_bits)
      } else {
        a_lane
      }
      let b_val = if signed && lane_bits < 32 {
        self.sign_extend_lane(b_lane, lane_bits)
      } else {
        b_lane
      }
      let a_wins = if is_min {
        if signed {
          self.builder.createICmpSLE(a_val, b_val)
        } else {
          self.builder.createICmpULE(a_val, b_val)
        }
      } else if signed {
        self.builder.createICmpSGE(a_val, b_val)
      } else {
        self.builder.createICmpUGE(a_val, b_val)
      }
      let picked = self.select_i32(a_wins, a_lane, b_lane)
      word = self.builder.createOr(
        word,
        self.builder.createShl(
          self.mask(picked, lane_mask),
          (self.ctx.getConstInt32(shift) : &@IR.Value),
        ),
      )
      li = li + 1
    }
    out.push(word)
    wi = wi + 1
  }
  drop_all([(args[0], a), (args[1], b)])
  Some(self.make_v128(out))
}

///|
/// Batch-2 Q15 multiply-round-saturate (`i16x8_q15mulr_sat_s` and
/// its relaxed twin, which pinned core implements identically):
/// `((a * b + 0x4000) >> 15)` on sign-extended 16-bit lanes,
/// clamped to [-32768, 32767]. The product fits in i32
/// (32768 * 32768 = 2^30), so the arithmetic shift is exact.
fn Lowerer::lower_v128_q15mulr(
  self : Lowerer,
  spec : V128Spec,
  args : Array[TypedExpr],
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  fn lower_arg(expr : TypedExpr) -> &@IR.Value raise {
    self.lower_as_value(
      expr,
      env,
      mut_env,
      loops,
      "'\{spec.template}' argument",
    )
  }
  fn drop_arg(expr : TypedExpr, value : &@IR.Value) -> Unit raise {
    if !self.block_terminated() {
      self.drop_value(expr.ty, value)
    }
  }
  fn drop_all(values : Array[(TypedExpr, &@IR.Value)]) -> Unit raise {
    for (expr, value) in values {
      drop_arg(expr, value)
    }
  }
  let a = lower_arg(args[0])
  let b = lower_arg(args[1])
  let a_words = self.load_v128_words(a)
  let b_words = self.load_v128_words(b)
  let out : Array[&@IR.Value] = []
  let mut wi = 0
  while wi < 4 {
    let mut word = (self.ctx.getConstInt32(0) : &@IR.Value)
    for half in [0, 16] {
      let a_val = self.sign_extend_lane(
        self.lane_of(a_words[wi], half, 0xFFFF),
        16,
      )
      let b_val = self.sign_extend_lane(
        self.lane_of(b_words[wi], half, 0xFFFF),
        16,
      )
      let rounded = self.builder.createAShr(
        self.builder.createAdd(
          self.builder.createMul(a_val, b_val),
          (self.ctx.getConstInt32(0x4000) : &@IR.Value),
        ),
        (self.ctx.getConstInt32(15) : &@IR.Value),
      )
      let hi = self.builder.createICmpSGT(
        rounded,
        (self.ctx.getConstInt32(32767) : &@IR.Value),
      )
      let lo = self.builder.createICmpSLT(
        rounded,
        (self.ctx.getConstInt32(-32768) : &@IR.Value),
      )
      let clamped = self.select_i32(
        hi,
        (self.ctx.getConstInt32(32767) : &@IR.Value),
        self.select_i32(
          lo,
          (self.ctx.getConstInt32(-32768) : &@IR.Value),
          rounded,
        ),
      )
      word = self.builder.createOr(
        word,
        self.builder.createShl(
          self.mask(clamped, 0xFFFF),
          (self.ctx.getConstInt32(half) : &@IR.Value),
        ),
      )
    }
    out.push(word)
    wi = wi + 1
  }
  drop_all([(args[0], a), (args[1], b)])
  Some(self.make_v128(out))
}

///|
/// Batch-2 float lowering for the `f32x4` / `f64x2` lanes.
/// Float lanes reuse the 4x-i32-word layout: f32 lanes are the i32
/// words directly (bitcast to `float`), f64 lanes are the i64
/// pairs from `v128_i64_lanes` (bitcast to `double`). Unary ops
/// use IR `FNeg` / `FAdd` (`abs`) or C helpers (`sqrt`/`ceil`/
/// `floor`/`trunc`/`nearest` — MoonLLVM has no such IR builders).
/// Binary ops use IR `FAdd`/`FSub`/`FMul`/`FDiv` / ordered
/// `FCmp` predicates. `min`/`max` are the strict Wasm rules
/// (NaN propagates, signed-zero tie broken by bit OR/AND);
/// `pmin`/`pmax` are the pseudo variants (first operand wins on
/// ties and NaN, i.e. `other < value ? other : value` /
/// `value < other ? other : value`). `relaxed_min`/`relaxed_max`/
/// `relaxed_madd`/`relaxed_nmadd` implement the same rules as
/// the strict counterparts (pinned core's relaxed fallbacks
/// delegate to the strict helpers); relaxed NaN behavior is
/// implementation-defined in Wasm, so only non-NaN inputs are
/// differentially tested and one NaN case pins the chosen rule.
fn Lowerer::lower_v128_float_template(
  self : Lowerer,
  spec : V128Spec,
  args : Array[TypedExpr],
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  fn lower_arg(expr : TypedExpr) -> &@IR.Value raise {
    self.lower_as_value(
      expr,
      env,
      mut_env,
      loops,
      "'\{spec.template}' argument",
    )
  }
  fn drop_arg(expr : TypedExpr, value : &@IR.Value) -> Unit raise {
    if !self.block_terminated() {
      self.drop_value(expr.ty, value)
    }
  }
  fn drop_all(values : Array[(TypedExpr, &@IR.Value)]) -> Unit raise {
    for (expr, value) in values {
      drop_arg(expr, value)
    }
  }
  let is_64 = spec.lane == "f64x2"
  // Convert a stored integer lane (i32 word for f32x4, i64 pair
  // for f64x2) into its float value.
  fn to_float(lane : &@IR.Value) -> &@IR.Value raise {
    if is_64 {
      self.builder.createBitCast(lane, self.f64_ty)
    } else {
      self.builder.createBitCast(lane, self.f32_ty)
    }
  }
  // Convert a float lane back into its stored integer form.
  fn from_float(value : &@IR.Value) -> &@IR.Value raise {
    if is_64 {
      self.builder.createBitCast(value, self.i64_ty)
    } else {
      self.builder.createBitCast(value, self.i32_ty)
    }
  }
  // Strict min/max: NaN propagates (first NaN wins), signed-zero
  // ties resolve by bit OR (min) / AND (max); otherwise the
  // smaller/larger operand. `relaxed_min`/`relaxed_max` reuse it.
  fn float_minmax(
    a : &@IR.Value,
    b : &@IR.Value,
    is_max : Bool,
  ) -> &@IR.Value raise {
    let a_nan = self.builder.createFCmpUNE(a, a)
    let b_nan = self.builder.createFCmpUNE(b, b)
    let equal = self.builder.createFCmpOEQ(a, b)
    let a_wins = if is_max {
      self.builder.createFCmpOGT(a, b)
    } else {
      self.builder.createFCmpOLT(a, b)
    }
    // Bit-level tie break on the integer representations.
    let a_bits = from_float(a)
    let b_bits = from_float(b)
    let tie_bits = if is_max {
      self.builder.createAnd(a_bits, b_bits)
    } else {
      self.builder.createOr(a_bits, b_bits)
    }
    let picked = self.select_float(a_wins, a, b, is_64)
    let tied = self.select_float(equal, to_float(tie_bits), picked, is_64)
    let b_nan_value = self.select_float(b_nan, b, tied, is_64)
    self.select_float(a_nan, a, b_nan_value, is_64)
  }
  // Pseudo min/max: `other < value ? other : value` /
  // `value < other ? other : value` (first operand wins on ties
  // and NaN, since the ordered comparison is false for NaN).
  fn float_pminmax(
    a : &@IR.Value,
    b : &@IR.Value,
    is_max : Bool,
  ) -> &@IR.Value raise {
    let cond = if is_max {
      self.builder.createFCmpOLT(a, b)
    } else {
      self.builder.createFCmpOLT(b, a)
    }
    self.select_float(cond, b, a, is_64)
  }
  fn float_cmp_cond(
    a : &@IR.Value,
    b : &@IR.Value,
    template : String,
  ) -> &@IR.Value raise {
    match template {
      "eq" => self.builder.createFCmpOEQ(a, b)
      // `ne` is the unordered not-equal (`x != y` in core's
      // fallback), so NaN lanes compare true; the ordered ONE
      // predicate would return false for NaN.
      "ne" => self.builder.createFCmpUNE(a, b)
      "lt" => self.builder.createFCmpOLT(a, b)
      "le" => self.builder.createFCmpOLE(a, b)
      "gt" => self.builder.createFCmpOGT(a, b)
      "ge" => self.builder.createFCmpOGE(a, b)
      _ =>
        raise FrontendError(
          "internal lowering error: unknown float comparison template '\{template}'",
        )
    }
  }
  fn float_binop(
    a : &@IR.Value,
    b : &@IR.Value,
    template : String,
  ) -> &@IR.Value raise {
    match template {
      "add" => self.builder.createFAdd(a, b)
      "sub" => self.builder.createFSub(a, b)
      "mul" => self.builder.createFMul(a, b)
      "div" => self.builder.createFDiv(a, b)
      _ =>
        raise FrontendError(
          "internal lowering error: unknown float binary template '\{template}'",
        )
    }
  }
  fn float_unary(value : &@IR.Value, template : String) -> &@IR.Value raise {
    match (template, is_64) {
      ("neg", _) => self.builder.createFNeg(value)
      ("sqrt", true) => self.call_runtime("mb_sqrt64", [value])
      ("sqrt", false) => self.call_runtime("mb_sqrt32", [value])
      ("floor", true) => self.call_runtime("mb_floor64", [value])
      ("floor", false) => self.call_runtime("mb_floor32", [value])
      ("ceil", true) => self.call_runtime("mb_ceil64", [value])
      ("ceil", false) => self.call_runtime("mb_ceil32", [value])
      ("trunc", true) => self.call_runtime("mb_trunc64", [value])
      ("trunc", false) => self.call_runtime("mb_trunc32", [value])
      ("nearest", true) => self.call_runtime("mb_nearest64", [value])
      ("nearest", false) => self.call_runtime("mb_nearest32", [value])
      _ =>
        raise FrontendError(
          "internal lowering error: unknown float unary template '\{template}'",
        )
    }
  }
  // `abs` clears the sign bit of the stored lane directly.
  fn float_abs_bits(lane : &@IR.Value) -> &@IR.Value raise {
    let clear_sign = if is_64 {
      (self.ctx.getConstInt64(0x7FFFFFFFFFFFFFFF) : &@IR.Value)
    } else {
      (self.ctx.getConstInt32(0x7FFFFFFF) : &@IR.Value)
    }
    self.builder.createAnd(lane, clear_sign)
  }
  // Split a computed float lane into stored words (f32x4: one i32
  // word; f64x2: the i64 pair via make_v128_from_i64_lanes).
  match spec.template {
    "add"
    | "sub"
    | "mul"
    | "div"
    | "min"
    | "max"
    | "pmin"
    | "pmax"
    | "relaxed_min"
    | "relaxed_max"
    | "eq"
    | "ne"
    | "lt"
    | "le"
    | "gt"
    | "ge" => {
      let a = lower_arg(args[0])
      let b = lower_arg(args[1])
      let a_words = self.load_v128_words(a)
      let b_words = self.load_v128_words(b)
      let result = if is_64 {
        let a_lanes = self.v128_i64_lanes(a_words)
        let b_lanes = self.v128_i64_lanes(b_words)
        let out : Array[&@IR.Value] = []
        for i in 0..<2 {
          let fa = to_float(a_lanes[i])
          let fb = to_float(b_lanes[i])
          let value = match spec.template {
            "add" | "sub" | "mul" | "div" => float_binop(fa, fb, spec.template)
            "min" | "relaxed_min" => float_minmax(fa, fb, false)
            "max" | "relaxed_max" => float_minmax(fa, fb, true)
            "pmin" => float_pminmax(fa, fb, false)
            "pmax" => float_pminmax(fa, fb, true)
            _ => {
              // Comparison: all-ones i64 mask when true.
              let cond = float_cmp_cond(fa, fb, spec.template)
              self.i64_lane_mask_select(cond)
            }
          }
          out.push(
            if spec.template == "eq" ||
              spec.template == "ne" ||
              spec.template == "lt" ||
              spec.template == "le" ||
              spec.template == "gt" ||
              spec.template == "ge" {
              value
            } else {
              from_float(value)
            },
          )
        }
        self.make_v128_from_i64_lanes(out)
      } else {
        let out : Array[&@IR.Value] = []
        for wi in 0..<4 {
          let fa = to_float(a_words[wi])
          let fb = to_float(b_words[wi])
          let value = match spec.template {
            "add" | "sub" | "mul" | "div" => float_binop(fa, fb, spec.template)
            "min" | "relaxed_min" => float_minmax(fa, fb, false)
            "max" | "relaxed_max" => float_minmax(fa, fb, true)
            "pmin" => float_pminmax(fa, fb, false)
            "pmax" => float_pminmax(fa, fb, true)
            _ => {
              let cond = float_cmp_cond(fa, fb, spec.template)
              self.lane_mask_select(cond, -1, 0)
            }
          }
          out.push(
            if spec.template == "eq" ||
              spec.template == "ne" ||
              spec.template == "lt" ||
              spec.template == "le" ||
              spec.template == "gt" ||
              spec.template == "ge" {
              value
            } else {
              from_float(value)
            },
          )
        }
        self.make_v128(out)
      }
      drop_all([(args[0], a), (args[1], b)])
      Some(result)
    }
    "relaxed_madd" | "relaxed_nmadd" => {
      let a = lower_arg(args[0])
      let b = lower_arg(args[1])
      let addend = lower_arg(args[2])
      let a_words = self.load_v128_words(a)
      let b_words = self.load_v128_words(b)
      let c_words = self.load_v128_words(addend)
      let madd = fn(
        x : &@IR.Value,
        y : &@IR.Value,
        z : &@IR.Value,
      ) -> &@IR.Value raise {
        if spec.template == "relaxed_madd" {
          self.builder.createFAdd(self.builder.createFMul(x, y), z)
        } else {
          self.builder.createFSub(z, self.builder.createFMul(x, y))
        }
      }
      let result = if is_64 {
        let a_lanes = self.v128_i64_lanes(a_words)
        let b_lanes = self.v128_i64_lanes(b_words)
        let c_lanes = self.v128_i64_lanes(c_words)
        let out : Array[&@IR.Value] = []
        for i in 0..<2 {
          out.push(
            from_float(
              madd(
                to_float(a_lanes[i]),
                to_float(b_lanes[i]),
                to_float(c_lanes[i]),
              ),
            ),
          )
        }
        self.make_v128_from_i64_lanes(out)
      } else {
        let out : Array[&@IR.Value] = []
        for wi in 0..<4 {
          out.push(
            from_float(
              madd(
                to_float(a_words[wi]),
                to_float(b_words[wi]),
                to_float(c_words[wi]),
              ),
            ),
          )
        }
        self.make_v128(out)
      }
      drop_all([(args[0], a), (args[1], b), (args[2], addend)])
      Some(result)
    }
    "neg" | "abs" | "sqrt" | "ceil" | "floor" | "nearest" | "trunc" => {
      let ptr = lower_arg(args[0])
      let words = self.load_v128_words(ptr)
      let result = if is_64 {
        let lanes = self.v128_i64_lanes(words)
        let out : Array[&@IR.Value] = []
        for lane in lanes {
          out.push(
            if spec.template == "abs" {
              float_abs_bits(lane)
            } else {
              from_float(float_unary(to_float(lane), spec.template))
            },
          )
        }
        self.make_v128_from_i64_lanes(out)
      } else {
        let out : Array[&@IR.Value] = []
        for word in words {
          out.push(
            if spec.template == "abs" {
              float_abs_bits(word)
            } else {
              from_float(float_unary(to_float(word), spec.template))
            },
          )
        }
        self.make_v128(out)
      }
      drop_all([(args[0], ptr)])
      Some(result)
    }
    "splat" => {
      let value = lower_arg(args[0])
      let result = if is_64 {
        self.make_v128_from_i64_lanes([from_float(value), from_float(value)])
      } else {
        self.make_v128([
          from_float(value),
          from_float(value),
          from_float(value),
          from_float(value),
        ])
      }
      drop_all([(args[0], value)])
      Some(result)
    }
    "extract_lane" => {
      let ptr = lower_arg(args[0])
      let lane = lower_arg(args[1])
      let words = self.load_v128_words(ptr)
      let result = if is_64 {
        let lanes = self.v128_i64_lanes(words)
        let masked = self.builder.createAnd(
          lane,
          (self.ctx.getConstInt32(1) : &@IR.Value),
        )
        let is_zero = self.builder.createICmpEQ(
          masked,
          (self.ctx.getConstInt32(0) : &@IR.Value),
        )
        to_float(self.select_i64(is_zero, lanes[0], lanes[1]))
      } else {
        to_float(self.v128_extract_lane_i32(words, lane, 32, 4, false))
      }
      drop_all([(args[0], ptr), (args[1], lane)])
      Some(result)
    }
    "replace_lane" => {
      let ptr = lower_arg(args[0])
      let replacement = lower_arg(args[1])
      let lane = lower_arg(args[2])
      let words = self.load_v128_words(ptr)
      let result = if is_64 {
        let lanes = self.v128_i64_lanes(words)
        let is_zero = self.builder.createICmpEQ(
          lane,
          (self.ctx.getConstInt32(0) : &@IR.Value),
        )
        let is_one = self.builder.createICmpEQ(
          lane,
          (self.ctx.getConstInt32(1) : &@IR.Value),
        )
        let lo_lane = self.select_i64(
          is_zero,
          from_float(replacement),
          lanes[0],
        )
        let hi_lane = self.select_i64(is_one, from_float(replacement), lanes[1])
        self.make_v128_from_i64_lanes([lo_lane, hi_lane])
      } else {
        // f32x4 lanes are whole i32 words, so replacement is a
        // per-word select on the replacement's bit pattern.
        let repl_bits = from_float(replacement)
        let in_range = self.builder.createAnd(
          self.builder.createICmpSGE(
            lane,
            (self.ctx.getConstInt32(0) : &@IR.Value),
          ),
          self.builder.createICmpSLT(
            lane,
            (self.ctx.getConstInt32(4) : &@IR.Value),
          ),
        )
        let out : Array[&@IR.Value] = []
        for wi in 0..<4 {
          let is_word = self.builder.createICmpEQ(
            lane,
            (self.ctx.getConstInt32(wi) : &@IR.Value),
          )
          out.push(
            self.select_i32(
              self.builder.createAnd(in_range, is_word),
              repl_bits,
              words[wi],
            ),
          )
        }
        self.make_v128(out)
      }
      drop_all([(args[0], ptr), (args[1], replacement), (args[2], lane)])
      Some(result)
    }
    _ =>
      raise FrontendError(
        "internal lowering error: unsupported float v128 template '\{spec.template}' for '\{spec.lane}'",
      )
  }
}

///|
/// Lower `bs.unsafe_range_equal(start, other, other_start, len)`
/// (core `Bytes::unsafe_range_equal`, bytes/unsafe-class intrinsic):
/// the runtime's `mb_bytes_range_equal` takes ownership of both
/// bytes, so the fresh owned references from `lower_as_value` are
/// handed over directly and never dropped here (mirrors
/// `lower_string_range_equal`).
fn Lowerer::lower_bytes_range_equal(
  self : Lowerer,
  target : TypedExpr,
  start : TypedExpr,
  other : TypedExpr,
  other_start : TypedExpr,
  len : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let target_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.unsafe_range_equal()' target",
  )
  let start_value = self.lower_as_value(
    start, env, mut_env, loops, "'.unsafe_range_equal()' start",
  )
  let other_ptr = self.lower_as_value(
    other, env, mut_env, loops, "'.unsafe_range_equal()' other",
  )
  let other_start_value = self.lower_as_value(
    other_start, env, mut_env, loops, "'.unsafe_range_equal()' other_start",
  )
  let len_value = self.lower_as_value(
    len, env, mut_env, loops, "'.unsafe_range_equal()' len",
  )
  Some(
    self.call_runtime("mb_bytes_range_equal", [
      target_ptr, start_value, other_ptr, other_start_value, len_value,
    ]),
  )
}

///|
/// Lower `a == b` on `BytesView` (core `Eq for BytesView`): a
/// length mismatch is `false` without touching the buffers;
/// otherwise the two windows' bytes are compared through
/// `mb_bytes_range_equal` on fresh owned references to the backing
/// `Bytes` (incref'd here, consumed by the runtime). Both view
/// objects themselves are dropped once their fields are read.
fn Lowerer::lower_bytes_view_eq(
  self : Lowerer,
  lhs : TypedExpr,
  rhs : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let lhs_ptr = self.lower_as_value(
    lhs, env, mut_env, loops, "BytesView '==' target",
  )
  let rhs_ptr = self.lower_as_value(
    rhs, env, mut_env, loops, "BytesView '==' argument",
  )
  let lhs_buf = self.builder.createLoad(
    self.ptr_ty,
    self.view_field_ptr(lhs_ptr, 0, self.ptr_ty),
  )
  let lhs_start = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(lhs_ptr, 1, self.i32_ty),
  )
  let lhs_len = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(lhs_ptr, 2, self.i32_ty),
  )
  let rhs_buf = self.builder.createLoad(
    self.ptr_ty,
    self.view_field_ptr(rhs_ptr, 0, self.ptr_ty),
  )
  let rhs_start = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(rhs_ptr, 1, self.i32_ty),
  )
  let rhs_len = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(rhs_ptr, 2, self.i32_ty),
  )
  let func = self.builder.getInsertFunction()
  let equal_bb = self.add_block(func, "bytesview_eq_equal")
  let diff_bb = self.add_block(func, "bytesview_eq_diff")
  let merge_bb = self.add_block(func, "bytesview_eq_merge")
  let same_len = self.builder.createICmpEQ(lhs_len, rhs_len)
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(same_len, equal_bb, diff_bb)
  }
  self.builder.setInsertPoint(equal_bb)
  // `mb_bytes_range_equal` takes ownership of both backing
  // references and aborts out of range; give it fresh ones. The
  // windows are in-bounds by construction, so this cannot trap.
  let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [lhs_buf])
  let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [rhs_buf])
  let equal = self.call_runtime("mb_bytes_range_equal", [
    lhs_buf, lhs_start, rhs_buf, rhs_start, lhs_len,
  ])
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(diff_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.i1_ty,
    name=self.fresh_name("bytesview_eq"),
  )
  let _ = result.addIncoming(equal, equal_bb)
  let _ = result.addIncoming(
    (self.ctx.getConstBool(false) : &@IR.Value),
    diff_bb,
  )
  self.drop_value(lhs.ty, lhs_ptr)
  self.drop_value(rhs.ty, rhs_ptr)
  Some(result)
}

///|
/// Lower `a == b` between two containers of the same scalar element
/// type (`Array`/`FixedArray`/`ArrayView`/`MutArrayView`/
/// `ReadOnlyArray`): a length mismatch is `false`; otherwise the
/// elements are compared in order, stopping at the first mismatch.
/// Headed containers read their length from the header and index
/// the payload directly; views read `start`/`length` fields and
/// index `buf[start + i]`. Elements are scalars, so no incref/drop
/// is owed per element.
fn Lowerer::lower_container_eq(
  self : Lowerer,
  lhs : TypedExpr,
  rhs : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match lhs.ty {
    ResArray(elem)
    | ResFixedArray(elem)
    | ResArrayView(elem)
    | ResMutArrayView(elem)
    | ResReadOnlyArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: container equality target is not a container",
      )
  }
  let lhs_ptr = self.lower_as_value(
    lhs, env, mut_env, loops, "container '==' target",
  )
  let rhs_ptr = self.lower_as_value(
    rhs, env, mut_env, loops, "container '==' argument",
  )
  let (lhs_len, lhs_buf, lhs_base) = match lhs.ty {
    ResArrayView(_) | ResMutArrayView(_) =>
      (
        self.builder.createLoad(
          self.i32_ty,
          self.view_field_ptr(lhs_ptr, 2, self.i32_ty),
        ),
        self.builder.createLoad(
          self.ptr_ty,
          self.view_field_ptr(lhs_ptr, 0, self.ptr_ty),
        ),
        self.builder.createLoad(
          self.i32_ty,
          self.view_field_ptr(lhs_ptr, 1, self.i32_ty),
        ),
      )
    _ =>
      (
        self.builder.createLoad(self.i32_ty, self.header_meta_ptr(lhs_ptr)),
        lhs_ptr,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      )
  }
  let (rhs_len, rhs_buf, rhs_base) = match rhs.ty {
    ResArrayView(_) | ResMutArrayView(_) =>
      (
        self.builder.createLoad(
          self.i32_ty,
          self.view_field_ptr(rhs_ptr, 2, self.i32_ty),
        ),
        self.builder.createLoad(
          self.ptr_ty,
          self.view_field_ptr(rhs_ptr, 0, self.ptr_ty),
        ),
        self.builder.createLoad(
          self.i32_ty,
          self.view_field_ptr(rhs_ptr, 1, self.i32_ty),
        ),
      )
    _ =>
      (
        self.builder.createLoad(self.i32_ty, self.header_meta_ptr(rhs_ptr)),
        rhs_ptr,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      )
  }
  let func = self.builder.getInsertFunction()
  let equal_bb = self.add_block(func, "container_eq_equal")
  let diff_bb = self.add_block(func, "container_eq_diff")
  let merge_bb = self.add_block(func, "container_eq_merge")
  let same_len = self.builder.createICmpEQ(lhs_len, rhs_len)
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(same_len, equal_bb, diff_bb)
  }
  // Equal-length branch: walk `i` from 0 to `lhs_len`, exiting to
  // the diff merge block on the first element mismatch.
  self.builder.setInsertPoint(equal_bb)
  let index = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("container_eq_i"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index,
  )
  let cond_bb = self.add_block(func, "container_eq_cond")
  let body_bb = self.add_block(func, "container_eq_body")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let i_value = self.builder.createLoad(self.i32_ty, index)
  let in_range = self.builder.createICmpSLT(i_value, lhs_len)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let elem_ir_ty = self.elem_type(elem_ty)
  let lhs_elem = self.builder.createLoad(
    elem_ir_ty,
    self.element_ptr(
      lhs_buf,
      elem_ir_ty,
      self.builder.createAdd(lhs_base, i_value),
    ),
  )
  let rhs_elem = self.builder.createLoad(
    elem_ir_ty,
    self.element_ptr(
      rhs_buf,
      elem_ir_ty,
      self.builder.createAdd(rhs_base, i_value),
    ),
  )
  let elems_eq = match elem_ty {
    ResFloat => self.builder.createFCmpOEQ(lhs_elem, rhs_elem)
    ResDouble => self.builder.createFCmpOEQ(lhs_elem, rhs_elem)
    _ => self.builder.createICmpEQ(lhs_elem, rhs_elem)
  }
  let next_bb = self.add_block(func, "container_eq_next")
  let mismatch_bb = self.add_block(func, "container_eq_mismatch")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(elems_eq, next_bb, mismatch_bb)
  }
  self.builder.setInsertPoint(next_bb)
  let _ = self.builder.createStore(
    self.builder.createAdd(i_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index,
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(mismatch_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(diff_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.i1_ty,
    name=self.fresh_name("container_eq"),
  )
  let _ = result.addIncoming(
    (self.ctx.getConstBool(true) : &@IR.Value),
    cond_bb,
  )
  let _ = result.addIncoming(
    (self.ctx.getConstBool(false) : &@IR.Value),
    mismatch_bb,
  )
  let _ = result.addIncoming(
    (self.ctx.getConstBool(false) : &@IR.Value),
    diff_bb,
  )
  self.drop_value(lhs.ty, lhs_ptr)
  self.drop_value(rhs.ty, rhs_ptr)
  Some(result)
}

///|
/// Lower `v.blit_from_array(source, dst_offset?)` (core
/// `MutArrayView::blit_from_array`): copy every element of the
/// read-only `source` view into the writable receiver at relative
/// offset `dst_offset` (default 0). Both views are lowered through
/// `lower_as_value` (a fresh owned reference each) and dropped once
/// the copy completes. Bounds are checked in three sequential
/// short-circuit branches to a shared `mb_abort` trap block (no
/// `createAnd` chain — #398's aarch64 illegal `and w0, w0, #0`
/// lesson): `dst_offset >= 0`, `dst_offset <= recv_len`, and
/// `src_len <= recv_len - dst_offset`.
///
/// Overlap is memmove-ordered, matching core's `unsafe_blit` ("as
/// if the source had been copied before writing the destination"):
/// when the destination's absolute start lies strictly inside the
/// source range, the copy walks backward (`i = src_len - 1 .. 0`);
/// otherwise it walks forward. A plain forward walk would read
/// already-overwritten slots for the first case and a plain
/// backward walk would corrupt the second. Each step loads the
/// source slot first, incref's a counted element, loads and drops
/// the overwritten destination slot (when `is_ref_elem`), then
/// stores — the `lower_set` old-value pattern, so a String blit
/// leaves `mb_live_count() == 0`.
fn Lowerer::lower_blit_from_array(
  self : Lowerer,
  target : TypedExpr,
  source : TypedExpr,
  dst_offset_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResMutArrayView(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.blit_from_array()' target is not a MutArrayView",
      )
  }
  match source.ty {
    ResArrayView(_) => ()
    _ =>
      raise FrontendError(
        "internal lowering error: '.blit_from_array()' source is not an ArrayView",
      )
  }
  let recv_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.blit_from_array()' target",
  )
  let src_ptr = self.lower_as_value(
    source, env, mut_env, loops, "'.blit_from_array()' source",
  )
  let recv_buf = self.builder.createLoad(
    self.ptr_ty,
    self.view_field_ptr(recv_ptr, 0, self.ptr_ty),
  )
  let recv_start = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(recv_ptr, 1, self.i32_ty),
  )
  let recv_len = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(recv_ptr, 2, self.i32_ty),
  )
  let src_buf = self.builder.createLoad(
    self.ptr_ty,
    self.view_field_ptr(src_ptr, 0, self.ptr_ty),
  )
  let src_start = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(src_ptr, 1, self.i32_ty),
  )
  let src_len = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(src_ptr, 2, self.i32_ty),
  )
  let dst_offset = match dst_offset_opt {
    Some(dst_offset_expr) =>
      self.lower_as_value(
        dst_offset_expr, env, mut_env, loops, "'.blit_from_array()' dst_offset",
      )
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let func = self.builder.getInsertFunction()
  let check_len_bb = self.add_block(func, "blit_check_len")
  let check_fit_bb = self.add_block(func, "blit_check_fit")
  let body_bb = self.add_block(func, "blit_body")
  let trap_bb = self.add_block(func, "blit_trap")
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSGE(
        dst_offset,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      ),
      check_len_bb,
      trap_bb,
    )
  }
  self.builder.setInsertPoint(check_len_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSLE(dst_offset, recv_len),
      check_fit_bb,
      trap_bb,
    )
  }
  self.builder.setInsertPoint(check_fit_bb)
  let remaining = self.builder.createSub(recv_len, dst_offset)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSLE(src_len, remaining),
      body_bb,
      trap_bb,
    )
  }
  self.builder.setInsertPoint(trap_bb)
  self.trap_ret()
  self.builder.setInsertPoint(body_bb)
  let dst_abs = self.builder.createAdd(recv_start, dst_offset)
  let src_end = self.builder.createAdd(src_start, src_len)
  // Backward only when the destination start lies strictly inside
  // the source range: `dst_abs > src_start && dst_abs < src_end`.
  let overlap_backward = self.builder.createAnd(
    self.builder.createICmpSGT(dst_abs, src_start),
    self.builder.createICmpSLT(dst_abs, src_end),
  )
  let fwd_bb = self.add_block(func, "blit_fwd")
  let bwd_bb = self.add_block(func, "blit_bwd")
  let merge_bb = self.add_block(func, "blit_merge")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(overlap_backward, bwd_bb, fwd_bb)
  }
  self.blit_copy_loop(
    recv_buf, recv_start, dst_offset, src_buf, src_start, src_len, elem_ty, true,
    true, "blit_fwd", fwd_bb, merge_bb,
  )
  self.blit_copy_loop(
    recv_buf, recv_start, dst_offset, src_buf, src_start, src_len, elem_ty, false,
    true, "blit_bwd", bwd_bb, merge_bb,
  )
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(target.ty, recv_ptr)
  self.drop_value(source.ty, src_ptr)
  None
}

///|
/// One `blit_from_array` copy pass over `src_len` elements: `i`
/// walks `0 .. src_len - 1` when `forward`, else
/// `src_len - 1 .. 0` (memmove order for an overlapping range with
/// the destination after the source). The caller has branched to
/// `entry_bb`; the loop falls through to `merge_bb`. Each step
/// loads the source slot (`src_buf[src_start + i]`) first, then
/// incref's a counted element, loads the overwritten destination
/// slot (`recv_buf[recv_start + dst_offset + i]`) when
/// `is_ref_elem`, stores the new value and drops the old one.
fn Lowerer::blit_copy_loop(
  self : Lowerer,
  recv_buf : &@IR.Value,
  recv_start : &@IR.Value,
  dst_offset : &@IR.Value,
  src_buf : &@IR.Value,
  src_start : &@IR.Value,
  src_len : &@IR.Value,
  elem_ty : ResTy,
  forward : Bool,
  drop_old : Bool,
  tag : String,
  entry_bb : @IR.BasicBlock,
  merge_bb : @IR.BasicBlock,
) -> Unit raise {
  let func = self.builder.getInsertFunction()
  let cond_bb = self.add_block(func, tag + "_cond")
  let body_bb = self.add_block(func, tag + "_body")
  let step_bb = self.add_block(func, tag + "_step")
  self.builder.setInsertPoint(entry_bb)
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name(tag + "_idx"),
  )
  let _ = self.builder.createStore(
    if forward {
      (self.ctx.getConstInt32(0) : &@IR.Value)
    } else {
      self.builder.createSub(src_len, (self.ctx.getConstInt32(1) : &@IR.Value))
    },
    index_ptr,
  )
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let in_range = if forward {
    self.builder.createICmpSLT(current, src_len)
  } else {
    self.builder.createICmpSGE(
      current,
      (self.ctx.getConstInt32(0) : &@IR.Value),
    )
  }
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let element = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.element_ptr(
      src_buf,
      self.elem_type(elem_ty),
      self.builder.createAdd(src_start, index_value),
    ),
  )
  self.incref(elem_ty, element)
  let dst_index = self.builder.createAdd(
    self.builder.createAdd(recv_start, dst_offset),
    index_value,
  )
  let dst_ptr = self.element_ptr(recv_buf, self.elem_type(elem_ty), dst_index)
  let old_value : &@IR.Value? = if drop_old && is_ref_elem(elem_ty) {
    Some(self.builder.createLoad(self.elem_type(elem_ty), dst_ptr))
  } else {
    None
  }
  let _ = self.builder.createStore(element, dst_ptr)
  match old_value {
    Some(old) => self.drop_value(elem_ty, old)
    None => ()
  }
  let body_end = self.builder.getInsertBlock()
  if body_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    if forward {
      self.builder.createAdd(
        next_value,
        (self.ctx.getConstInt32(1) : &@IR.Value),
      )
    } else {
      self.builder.createSub(
        next_value,
        (self.ctx.getConstInt32(1) : &@IR.Value),
      )
    },
    index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
}

///|
/// Clamp `value` into `[0, max]` with two-way branches + PHI (no
/// `createSelect` dependency): returns `0` when `value < 0`, `max`
/// when `value > max`, else `value`. Pure value computation; no
/// traps, no allocation.
fn Lowerer::clamp_to_range(
  self : Lowerer,
  value : &@IR.Value,
  max : &@IR.Value,
  tag : String,
) -> &@IR.Value raise {
  let func = self.builder.getInsertFunction()
  let low_bb = self.add_block(func, tag + "_low")
  let high_bb = self.add_block(func, tag + "_high")
  let merge_bb = self.add_block(func, tag + "_merge")
  let zero = (self.ctx.getConstInt32(0) : &@IR.Value)
  let is_low = self.builder.createICmpSLT(value, zero)
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(is_low, low_bb, high_bb)
  }
  self.builder.setInsertPoint(low_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(high_bb)
  let is_high = self.builder.createICmpSGT(value, max)
  let ok_bb = self.add_block(func, tag + "_ok")
  let over_bb = self.add_block(func, tag + "_over")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(is_high, over_bb, ok_bb)
  }
  self.builder.setInsertPoint(ok_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(over_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let phi = self.builder.createPHI(self.i32_ty, name=self.fresh_name(tag))
  let _ = phi.addIncoming(zero, low_bb)
  let _ = phi.addIncoming(value, ok_bb)
  let _ = phi.addIncoming(max, over_bb)
  (phi : &@IR.Value)
}

///|
/// Lower `v.get_view(start?, end?)` (core `ArrayView::get_view`):
/// `Some(sub-view)` when `0 <= start <= end <= length`, else `None`
/// — never traps (unlike `lower_view`, whose out-of-range path
/// `mb_abort`s). The `Some` arm builds the sub-view with the shared
/// `construct_view` helper, rebasing onto the source view's backing
/// array (`base_start + start`) and incref'ing `buf` before dropping
/// the source view; the `None` arm drops the source view and builds
/// `None`. `start` defaults to 0, `end` to the view length.
fn Lowerer::lower_array_view_get_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResArrayView(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.get_view()' target is not an ArrayView",
      )
  }
  let view_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.get_view()' target",
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 2, self.i32_ty),
  )
  let start_value = match start_opt {
    Some(start_expr) =>
      self.lower_as_value(
        start_expr, env, mut_env, loops, "'.get_view()' start",
      )
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let end_value = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(end_expr, env, mut_env, loops, "'.get_view()' end")
    None => length_value
  }
  // Sequential range checks (no `createAnd` chain): a constant
  // out-of-range bound folds an `and i1 false, x` into the IR, which
  // MoonMIR emits on aarch64 as an illegal `and w0, w0, #0`. Three
  // short-circuit branches land in the shared `none` block instead.
  let func = self.builder.getInsertFunction()
  let some_bb = self.add_block(func, "array_view_get_view_some")
  let none_bb = self.add_block(func, "array_view_get_view_none")
  let merge_bb = self.add_block(func, "array_view_get_view_merge")
  let check_start_bb = self.add_block(func, "array_view_get_view_check_start")
  let check_end_bb = self.add_block(func, "array_view_get_view_check_end")
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSGE(
        start_value,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      ),
      check_start_bb,
      none_bb,
    )
  }
  self.builder.setInsertPoint(check_start_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSLE(start_value, end_value),
      check_end_bb,
      none_bb,
    )
  }
  self.builder.setInsertPoint(check_end_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSLE(end_value, length_value),
      some_bb,
      none_bb,
    )
  }
  self.builder.setInsertPoint(some_bb)
  let buf = self.builder.createLoad(
    self.ptr_ty,
    self.view_field_ptr(view_ptr, 0, self.ptr_ty),
  )
  let base_start = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 1, self.i32_ty),
  )
  let view_length = self.builder.createSub(end_value, start_value)
  let sub_view = self.construct_view(
    "ArrayView",
    buf,
    self.builder.createAdd(base_start, start_value),
    view_length,
  )
  let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [buf])
  self.drop_value(target.ty, view_ptr)
  let some_result = self.make_option_value(
    ResArrayView(elem_ty),
    Some(sub_view),
  )
  let some_end = self.builder.getInsertBlock()
  if some_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(none_bb)
  self.drop_value(target.ty, view_ptr)
  let none_result = self.make_option_value(ResArrayView(elem_ty), None)
  let none_end = self.builder.getInsertBlock()
  if none_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  // The `none` block may be reached from three check blocks; the
  // `drop_value` above already ran there once, and the PHI below
  // only merges the two result values.
  let result = self.builder.createPHI(
    self.ptr_ty,
    name=self.fresh_name("array_view_get_view_result"),
  )
  let _ = result.addIncoming(some_result, some_end)
  let _ = result.addIncoming(none_result, none_end)
  Some((result : &@IR.Value))
}

///|
/// Lower `xs.get_view(start?, end?)` (core `Array::get_view`):
/// `Some(sub-view)` when `0 <= start <= end <= length`, else `None`
/// — never traps. The `Some` arm transfers the array's fresh owned
/// reference into the view via the shared `construct_view` helper;
/// the `None` arm drops the array and builds `None`. `start`
/// defaults to 0, `end` to the array length (header meta). Mirrors
/// `lower_array_view_get_view`'s sequential short-circuit checks:
/// no `createAnd` chain (constant out-of-range folds into an illegal
/// aarch64 `and w0, w0, #0`).
fn Lowerer::lower_array_get_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResArray(elem) | ResReadOnlyArray(elem) | ResFixedArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.get_view()' target is not an Array, ReadOnlyArray or FixedArray",
      )
  }
  let array_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.get_view()' target",
  )
  let length_value = match target.ty {
    ResArray(_) => self.array_len_value(array_ptr)
    _ => self.builder.createLoad(self.i32_ty, self.header_meta_ptr(array_ptr))
  }
  let start_value = match start_opt {
    Some(start_expr) =>
      self.lower_as_value(
        start_expr, env, mut_env, loops, "'.get_view()' start",
      )
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let end_value = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(end_expr, env, mut_env, loops, "'.get_view()' end")
    None => length_value
  }
  // Sequential range checks landing in the shared `none` block.
  let func = self.builder.getInsertFunction()
  let some_bb = self.add_block(func, "array_get_view_some")
  let none_bb = self.add_block(func, "array_get_view_none")
  let merge_bb = self.add_block(func, "array_get_view_merge")
  let check_start_bb = self.add_block(func, "array_get_view_check_start")
  let check_end_bb = self.add_block(func, "array_get_view_check_end")
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSGE(
        start_value,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      ),
      check_start_bb,
      none_bb,
    )
  }
  self.builder.setInsertPoint(check_start_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSLE(start_value, end_value),
      check_end_bb,
      none_bb,
    )
  }
  self.builder.setInsertPoint(check_end_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      self.builder.createICmpSLE(end_value, length_value),
      some_bb,
      none_bb,
    )
  }
  self.builder.setInsertPoint(some_bb)
  let view_length = self.builder.createSub(end_value, start_value)
  // An `Array[T]` shell's view borrows the shell's backing `buf`
  // payload (the shell itself is released below; the view takes
  // its own reference to the payload).
  match target.ty {
    ResArray(_) => {
      let buf = self.array_buf_ptr(array_ptr)
      let sub_view = self.construct_view(
        "ArrayView", buf, start_value, view_length,
      )
      let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [buf])
      self.drop_value(target.ty, array_ptr)
      let some_result = self.make_option_value(
        ResArrayView(elem_ty),
        Some(sub_view),
      )
      let some_end = self.builder.getInsertBlock()
      if some_end.getTerminator() is None {
        let _ = self.builder.createBr(merge_bb)
      }
      self.builder.setInsertPoint(none_bb)
      self.drop_value(target.ty, array_ptr)
      let none_result = self.make_option_value(ResArrayView(elem_ty), None)
      let none_end = self.builder.getInsertBlock()
      if none_end.getTerminator() is None {
        let _ = self.builder.createBr(merge_bb)
      }
      self.builder.setInsertPoint(merge_bb)
      let result = self.builder.createPHI(
        self.ptr_ty,
        name=self.fresh_name("array_get_view_result"),
      )
      let _ = result.addIncoming(some_result, some_end)
      let _ = result.addIncoming(none_result, none_end)
      return Some((result : &@IR.Value))
    }
    _ => ()
  }
  let sub_view = self.construct_view(
    "ArrayView", array_ptr, start_value, view_length,
  )
  let some_result = self.make_option_value(
    ResArrayView(elem_ty),
    Some(sub_view),
  )
  let some_end = self.builder.getInsertBlock()
  if some_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(none_bb)
  self.drop_value(target.ty, array_ptr)
  let none_result = self.make_option_value(ResArrayView(elem_ty), None)
  let none_end = self.builder.getInsertBlock()
  if none_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.ptr_ty,
    name=self.fresh_name("array_get_view_result"),
  )
  let _ = result.addIncoming(some_result, some_end)
  let _ = result.addIncoming(none_result, none_end)
  Some((result : &@IR.Value))
}

///|
/// Lower `xs.clamped_view(start?, end?)` (core `Array::clamped_view`):
/// `start` and `end` are each clamped into `[0, length]` (end
/// defaults to the length), then `hi = max(hi, lo)` so an inverted
/// range yields an empty view at `lo`. Never traps. The sub-view is
/// built with `construct_view`, transferring the array's fresh owned
/// reference; mirrors `lower_clamped_view`'s branch+PHI clamping.
fn Lowerer::lower_array_clamped_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let array_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.clamped_view()' target",
  )
  let length_value = match target.ty {
    ResArray(_) => self.array_len_value(array_ptr)
    _ => self.builder.createLoad(self.i32_ty, self.header_meta_ptr(array_ptr))
  }
  let start_value = match start_opt {
    Some(start_expr) =>
      self.lower_as_value(
        start_expr, env, mut_env, loops, "'.clamped_view()' start",
      )
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let end_value = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(
        end_expr, env, mut_env, loops, "'.clamped_view()' end",
      )
    None => length_value
  }
  let lo = self.clamp_to_range(start_value, length_value, "array_clamped_lo")
  let hi_raw = self.clamp_to_range(end_value, length_value, "array_clamped_hi")
  // hi = max(hi, lo): inverted ranges collapse to an empty view at lo.
  let func = self.builder.getInsertFunction()
  let hi_bb = self.add_block(func, "array_clamped_hi_ok")
  let lo_bb = self.add_block(func, "array_clamped_hi_empty")
  let merge_bb = self.add_block(func, "array_clamped_hi_merge")
  let hi_ok = self.builder.createICmpSGT(hi_raw, lo)
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(hi_ok, hi_bb, lo_bb)
  }
  self.builder.setInsertPoint(hi_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(lo_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let hi = self.builder.createPHI(
    self.i32_ty,
    name=self.fresh_name("array_clamped_hi"),
  )
  let _ = hi.addIncoming(hi_raw, hi_bb)
  let _ = hi.addIncoming(lo, lo_bb)
  let view_length = self.builder.createSub(hi, lo)
  match target.ty {
    ResArray(_) => {
      // Borrow the shell's backing `buf` payload; the shell itself
      // is released, the view takes its own reference to the payload.
      let buf = self.array_buf_ptr(array_ptr)
      let view_ptr = self.construct_view("ArrayView", buf, lo, view_length)
      let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [buf])
      self.drop_value(target.ty, array_ptr)
      Some(view_ptr)
    }
    _ => Some(self.construct_view("ArrayView", array_ptr, lo, view_length))
  }
}

///|
/// Lower `v.clamped_view(start?, end?)` (core `ArrayView::clamped_view` /
/// `MutArrayView::clamped_view`): `start` and `end` are each clamped
/// into `[0, length]` (end defaults to the length), then
/// `hi = max(hi, lo)` so an inverted range yields an empty view at
/// `lo`. Never traps. The sub-view is built with `construct_view`,
/// rebasing onto the source view's backing array; the source view is
/// dropped afterwards via `drop_value` (a plain `moonbit_decref`,
/// as with #400's `IterView` drain).
fn Lowerer::lower_clamped_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  match target.ty {
    ResString =>
      self.lower_string_clamped_view(
        target, start_opt, end_opt, env, mut_env, loops,
      )
    ResStringView =>
      self.lower_string_view_clamped_view(
        target, start_opt, end_opt, env, mut_env, loops,
      )
    _ =>
      self.lower_array_clamped_view_impl(
        target, start_opt, end_opt, env, mut_env, loops,
      )
  }
}

///|
/// Lower `s.clamped_view(start?, end?)` (core `String::clamped_view`,
/// `%string.clamped_view`): clamp the requested range into the
/// string and snap a cut that would split a surrogate pair inward
/// (`start` forward, `end` backward), mirroring core
/// `unsafe_clamp_start_offset` / `unsafe_clamp_end_offset`. Never
/// traps; an inverted range yields an empty view. The string's
/// fresh owned reference transfers into the new view.
fn Lowerer::lower_string_clamped_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let str_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.clamped_view()' target",
  )
  let len = self.builder.createLoad(self.i32_ty, self.header_meta_ptr(str_ptr))
  let rel_start = match start_opt {
    Some(start_expr) =>
      self.lower_as_value(
        start_expr, env, mut_env, loops, "'.clamped_view()' start",
      )
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let lo = self.string_clamp_start(
    str_ptr,
    rel_start,
    (self.ctx.getConstInt32(0) : &@IR.Value),
    len,
    "string_clamped_view",
  )
  let rel_end = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(
        end_expr, env, mut_env, loops, "'.clamped_view()' end",
      )
    None => len
  }
  let hi = self.string_clamp_end(
    str_ptr,
    rel_end,
    lo,
    len,
    (self.ctx.getConstInt32(0) : &@IR.Value),
    "string_clamped_view",
  )
  Some(self.construct_string_view(str_ptr, lo, hi))
}

///|
/// Lower `v.clamped_view(start?, end?)` (core
/// `StringView::clamped_view`, `%stringview.clamped_view`):
/// same clamping/snapping as `String::clamped_view` but relative
/// to the view's window; the backing string is incref'd for the
/// new view and the source view is dropped.
fn Lowerer::lower_string_view_clamped_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let view_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.clamped_view()' target",
  )
  let str_ptr = self.builder.createLoad(
    self.ptr_ty,
    self.view_field_ptr(view_ptr, 0, self.ptr_ty),
  )
  let base_start = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 1, self.i32_ty),
  )
  let base_end = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 2, self.i32_ty),
  )
  let rel_start = match start_opt {
    Some(start_expr) =>
      self.lower_as_value(
        start_expr, env, mut_env, loops, "'.clamped_view()' start",
      )
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let lo = self.string_clamp_start(
    str_ptr, rel_start, base_start, base_end, "stringview_clamped_view",
  )
  let rel_end = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(
        end_expr, env, mut_env, loops, "'.clamped_view()' end",
      )
    None => self.builder.createSub(base_end, base_start)
  }
  let hi = self.string_clamp_end(
    str_ptr, rel_end, lo, base_end, base_start, "stringview_clamped_view",
  )
  let sub_view = self.construct_string_view(str_ptr, lo, hi)
  let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [str_ptr])
  self.drop_value(target.ty, view_ptr)
  Some(sub_view)
}

///|
/// `String::unsafe_clamp_start_offset(base, end_bound, start)`:
/// clamp a view-relative `start` into `[base, end_bound]` (relative
/// to `base`) and snap forward past a surrogate pair split at the
/// cut. The insertion point is left in the merge block; the result
/// is the absolute offset.
fn Lowerer::string_clamp_start(
  self : Lowerer,
  str_ptr : &@IR.Value,
  rel_start : &@IR.Value,
  base : &@IR.Value,
  end_bound : &@IR.Value,
  tag : String,
) -> &@IR.Value raise {
  let func = self.builder.getInsertFunction()
  let zero = (self.ctx.getConstInt32(0) : &@IR.Value)
  let window_len = self.builder.createSub(end_bound, base)
  let low_bb = self.add_block(func, tag + "_start_low")
  let high_bb = self.add_block(func, tag + "_start_high")
  let probe_bb = self.add_block(func, tag + "_start_probe")
  let merge_bb = self.add_block(func, tag + "_start_merge")
  let is_low = self.builder.createICmpSLE(rel_start, zero)
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(is_low, low_bb, high_bb)
  }
  self.builder.setInsertPoint(low_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(high_bb)
  let is_high = self.builder.createICmpSGE(rel_start, window_len)
  let over_bb = self.add_block(func, tag + "_start_over")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(is_high, over_bb, probe_bb)
  }
  self.builder.setInsertPoint(over_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(probe_bb)
  let pos = self.builder.createAdd(base, rel_start)
  let unit = self.string_unit_at(str_ptr, pos)
  let prev_unit = self.string_unit_at(
    str_ptr,
    self.builder.createSub(pos, (self.ctx.getConstInt32(1) : &@IR.Value)),
  )
  let is_split = self.builder.createAnd(
    self.builder.createAnd(
      self.builder.createICmpSGE(
        unit,
        (self.ctx.getConstInt32(0xDC00) : &@IR.Value),
      ),
      self.builder.createICmpSLE(
        unit,
        (self.ctx.getConstInt32(0xDFFF) : &@IR.Value),
      ),
    ),
    self.builder.createAnd(
      self.builder.createICmpSGE(
        prev_unit,
        (self.ctx.getConstInt32(0xD800) : &@IR.Value),
      ),
      self.builder.createICmpSLE(
        prev_unit,
        (self.ctx.getConstInt32(0xDBFF) : &@IR.Value),
      ),
    ),
  )
  let snap_bb = self.add_block(func, tag + "_start_snap")
  let keep_bb = self.add_block(func, tag + "_start_keep")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(is_split, snap_bb, keep_bb)
  }
  self.builder.setInsertPoint(snap_bb)
  let snapped = self.builder.createAdd(
    pos,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(keep_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let phi = self.builder.createPHI(
    self.i32_ty,
    name=self.fresh_name(tag + "_lo"),
  )
  let _ = phi.addIncoming(base, low_bb)
  let _ = phi.addIncoming(end_bound, over_bb)
  let _ = phi.addIncoming(snapped, snap_bb)
  let _ = phi.addIncoming(pos, keep_bb)
  (phi : &@IR.Value)
}

///|
/// `String::unsafe_clamp_end_offset(base, lo, end_bound, end)`:
/// clamp a view-relative `end` into `[rel_lo, len]` (relative to
/// `base`, where `rel_lo = lo - base` and `len = end_bound - base`)
/// and snap backward before a surrogate pair split at the cut.
/// The insertion point is left in the merge block; the result is
/// the absolute offset.
fn Lowerer::string_clamp_end(
  self : Lowerer,
  str_ptr : &@IR.Value,
  rel_end : &@IR.Value,
  lo : &@IR.Value,
  end_bound : &@IR.Value,
  base : &@IR.Value,
  tag : String,
) -> &@IR.Value raise {
  let func = self.builder.getInsertFunction()
  let rel_lo = self.builder.createSub(lo, base)
  let window_len = self.builder.createSub(end_bound, base)
  let low_bb = self.add_block(func, tag + "_end_low")
  let high_bb = self.add_block(func, tag + "_end_high")
  let probe_bb = self.add_block(func, tag + "_end_probe")
  let merge_bb = self.add_block(func, tag + "_end_merge")
  let is_low = self.builder.createICmpSLE(rel_end, rel_lo)
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(is_low, low_bb, high_bb)
  }
  self.builder.setInsertPoint(low_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(high_bb)
  let is_high = self.builder.createICmpSGE(rel_end, window_len)
  let over_bb = self.add_block(func, tag + "_end_over")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(is_high, over_bb, probe_bb)
  }
  self.builder.setInsertPoint(over_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(probe_bb)
  let pos = self.builder.createAdd(base, rel_end)
  let unit = self.string_unit_at(str_ptr, pos)
  let prev_unit = self.string_unit_at(
    str_ptr,
    self.builder.createSub(pos, (self.ctx.getConstInt32(1) : &@IR.Value)),
  )
  let is_split = self.builder.createAnd(
    self.builder.createAnd(
      self.builder.createICmpSGE(
        unit,
        (self.ctx.getConstInt32(0xDC00) : &@IR.Value),
      ),
      self.builder.createICmpSLE(
        unit,
        (self.ctx.getConstInt32(0xDFFF) : &@IR.Value),
      ),
    ),
    self.builder.createAnd(
      self.builder.createICmpSGE(
        prev_unit,
        (self.ctx.getConstInt32(0xD800) : &@IR.Value),
      ),
      self.builder.createICmpSLE(
        prev_unit,
        (self.ctx.getConstInt32(0xDBFF) : &@IR.Value),
      ),
    ),
  )
  let snap_bb = self.add_block(func, tag + "_end_snap")
  let keep_bb = self.add_block(func, tag + "_end_keep")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(is_split, snap_bb, keep_bb)
  }
  self.builder.setInsertPoint(snap_bb)
  let snapped = self.builder.createSub(
    pos,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(keep_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let phi = self.builder.createPHI(
    self.i32_ty,
    name=self.fresh_name(tag + "_hi"),
  )
  let _ = phi.addIncoming(lo, low_bb)
  let _ = phi.addIncoming(end_bound, over_bb)
  let _ = phi.addIncoming(snapped, snap_bb)
  let _ = phi.addIncoming(pos, keep_bb)
  (phi : &@IR.Value)
}

///|
/// The pre-string-dispatch body of `lower_clamped_view`: the
/// ArrayView-shaped clamped view (rebased onto the source view's
/// backing array, source dropped).
fn Lowerer::lower_array_clamped_view_impl(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let view_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.clamped_view()' target",
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 2, self.i32_ty),
  )
  let start_value = match start_opt {
    Some(start_expr) =>
      self.lower_as_value(
        start_expr, env, mut_env, loops, "'.clamped_view()' start",
      )
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let end_value = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(
        end_expr, env, mut_env, loops, "'.clamped_view()' end",
      )
    None => length_value
  }
  let lo = self.clamp_to_range(start_value, length_value, "clamped_lo")
  let hi_raw = self.clamp_to_range(end_value, length_value, "clamped_hi")
  // hi = max(hi, lo): inverted ranges collapse to an empty view at lo.
  let func = self.builder.getInsertFunction()
  let hi_bb = self.add_block(func, "clamped_hi_ok")
  let lo_bb = self.add_block(func, "clamped_hi_empty")
  let merge_bb = self.add_block(func, "clamped_hi_merge")
  let hi_ok = self.builder.createICmpSGT(hi_raw, lo)
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(hi_ok, hi_bb, lo_bb)
  }
  self.builder.setInsertPoint(hi_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(lo_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let hi = self.builder.createPHI(
    self.i32_ty,
    name=self.fresh_name("clamped_hi"),
  )
  let _ = hi.addIncoming(hi_raw, hi_bb)
  let _ = hi.addIncoming(lo, lo_bb)
  let buf = self.builder.createLoad(
    self.ptr_ty,
    self.view_field_ptr(view_ptr, 0, self.ptr_ty),
  )
  let base_start = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 1, self.i32_ty),
  )
  let view_length = self.builder.createSub(hi, lo)
  let sub_view = self.construct_view(
    "ArrayView",
    buf,
    self.builder.createAdd(base_start, lo),
    view_length,
  )
  let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [buf])
  self.drop_value(target.ty, view_ptr)
  Some(sub_view)
}

///|
/// Lower `v.clamped_view(start?, end?)` (core
/// `MutArrayView::clamped_view`): identical to
/// `lower_clamped_view` — clamp, rebase onto the backing array, and
/// release the source view through `drop_value(target.ty, ...)` (a
/// plain `moonbit_decref`). Kept as a separate entry so the dispatch
/// reads the
/// receiver kind directly, mirroring `lower_array_clamped_view`.
fn Lowerer::lower_mut_clamped_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  self.lower_clamped_view(target, start_opt, end_opt, env, mut_env, loops)
}

///|
/// Lower `v.to_owned()`: allocate a fresh `Array[T]` and copy every
/// view element, reading through `buf[start + i]` and incref'ing
/// reference elements (mirrors `lower_copy` but rebases on the
/// view's `start`). The source view's fresh owned reference is
/// dropped at the end. An empty view yields an empty array.
fn Lowerer::lower_array_view_to_owned(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResArrayView(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.to_owned()' target is not an ArrayView",
      )
  }
  let view_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.to_owned()' target",
  )
  let buf = self.builder.createLoad(
    self.ptr_ty,
    self.view_field_ptr(view_ptr, 0, self.ptr_ty),
  )
  let base_start = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 1, self.i32_ty),
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 2, self.i32_ty),
  )
  let result_ptr = self.alloc_array_payload(elem_ty, length_value)
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("to_owned_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "to_owned_cond")
  let body_bb = self.add_block(func, "to_owned_body")
  let step_bb = self.add_block(func, "to_owned_step")
  let merge_bb = self.add_block(func, "to_owned_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let in_range = self.builder.createICmpSLT(current, length_value)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let src_index = self.builder.createAdd(index_value, base_start)
  let element = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.element_ptr(buf, self.elem_type(elem_ty), src_index),
  )
  self.incref(elem_ty, element)
  let _ = self.builder.createStore(
    element,
    self.element_ptr(result_ptr, self.elem_type(elem_ty), index_value),
  )
  let body_end = self.builder.getInsertBlock()
  if body_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(target.ty, view_ptr)
  Some(self.make_array_shell(result_ptr, length_value))
}

///|
/// Lower `xs.slice(start, end?)`: allocate a fresh `Array[T]` holding
/// copies of `xs[start..end]` (elements transferred, not shared).
/// `end` defaults to the length. `start < 0`, `start > end`, or
/// `end > length` traps via `mb_abort`, matching core's
/// `exact_view` `guard`.
fn Lowerer::lower_slice(
  self : Lowerer,
  target : TypedExpr,
  start : TypedExpr,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.slice()' target is not an Array",
      )
  }
  let array_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.slice()' target",
  )
  let length_value = self.array_len_value(array_ptr)
  let start_value = self.lower_as_value(
    start, env, mut_env, loops, "'.slice()' start",
  )
  let end_value = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(end_expr, env, mut_env, loops, "'.slice()' end")
    None => length_value
  }
  let count = self.builder.createSub(end_value, start_value)
  let start_lhs = start_value
  let start_rhs = (self.ctx.getConstInt32(0) : &@IR.Value)
  let start_ok = self.builder.createICmpSGE(start_lhs, start_rhs)
  let end_lhs = end_value
  let end_rhs = length_value
  let end_ok = self.builder.createICmpSLE(end_lhs, end_rhs)
  let range_ok = self.builder.createAnd(
    start_ok,
    self.builder.createAnd(
      self.builder.createICmpSLE(start_lhs, end_lhs),
      end_ok,
    ),
  )
  let func = self.builder.getInsertFunction()
  let ok_bb = self.add_block(func, "slice_ok")
  let trap_bb = self.add_block(func, "slice_trap")
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(range_ok, ok_bb, trap_bb)
  }
  self.builder.setInsertPoint(trap_bb)
  self.trap_ret()
  self.builder.setInsertPoint(ok_bb)
  let result_ptr = match elem_ty {
    ResInt64 | ResUInt64 =>
      self.call_runtime_ptr("moonbit_make_int64_array_raw", [count])
    ResFloat => self.call_runtime_ptr("moonbit_make_float_array_raw", [count])
    ResDouble => self.call_runtime_ptr("moonbit_make_double_array_raw", [count])
    _ =>
      if is_ref_elem(elem_ty) {
        self.call_runtime_ptr("moonbit_make_ref_array_raw", [count])
      } else {
        self.call_runtime_ptr("moonbit_make_int32_array_raw", [count])
      }
  }
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("slice_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "slice_cond")
  let body_bb = self.add_block(func, "slice_body")
  let step_bb = self.add_block(func, "slice_step")
  let merge_bb = self.add_block(func, "slice_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = count
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let src_index = self.builder.createAdd(index_value, start_value)
  let src_elem_ptr = self.array_element_ptr(
    array_ptr,
    self.elem_type(elem_ty),
    src_index,
  )
  let element = self.builder.createLoad(self.elem_type(elem_ty), src_elem_ptr)
  // The copy takes a fresh owned reference (reference elements).
  self.incref(elem_ty, element)
  let dst_elem_ptr = self.element_ptr(
    result_ptr,
    self.elem_type(elem_ty),
    index_value,
  )
  let _ = self.builder.createStore(element, dst_elem_ptr)
  let body_end = self.builder.getInsertBlock()
  if body_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(target.ty, array_ptr)
  Some(self.make_array_shell(result_ptr, count))
}

///|
/// Allocate a fresh `Array[T]` payload of `count` elements with the
/// right runtime constructor for the element type (shared by `rev`,
/// `copy` and `concat`).
fn Lowerer::alloc_array_payload(
  self : Lowerer,
  elem_ty : ResTy,
  count : &@IR.Value,
) -> &@IR.Value raise {
  match elem_ty {
    ResInt64 | ResUInt64 =>
      self.call_runtime_ptr("moonbit_make_int64_array_raw", [count])
    ResFloat => self.call_runtime_ptr("moonbit_make_float_array_raw", [count])
    ResDouble => self.call_runtime_ptr("moonbit_make_double_array_raw", [count])
    _ =>
      if is_ref_elem(elem_ty) {
        self.call_runtime_ptr("moonbit_make_ref_array_raw", [count])
      } else {
        self.call_runtime_ptr("moonbit_make_int32_array_raw", [count])
      }
  }
}

///|
/// Clamp a `FixedArray` length argument to a non-negative count:
/// core `FixedArray::make`/`makei` treat `length <= 0` as an empty
/// array. Emits a two-way branch on `len > 0` and returns the clamped
/// count.
fn Lowerer::clamp_fixed_array_length(
  self : Lowerer,
  len_value : &@IR.Value,
) -> &@IR.Value raise {
  let cmp_lhs = len_value
  let cmp_rhs = (self.ctx.getConstInt32(0) : &@IR.Value)
  let positive = self.builder.createICmpSGT(cmp_lhs, cmp_rhs)
  let func = self.builder.getInsertFunction()
  let pos_bb = self.add_block(func, "fa_len_pos")
  let nonpos_bb = self.add_block(func, "fa_len_nonpos")
  let merge_bb = self.add_block(func, "fa_len_merge")
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(positive, pos_bb, nonpos_bb)
  }
  self.builder.setInsertPoint(pos_bb)
  let pos_result = len_value
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(nonpos_bb)
  let nonpos_result = (self.ctx.getConstInt32(0) : &@IR.Value)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let phi = self.builder.createPHI(self.i32_ty, name=self.fresh_name("fa_len"))
  let _ = phi.addIncoming(pos_result, pos_bb)
  let _ = phi.addIncoming(nonpos_result, nonpos_bb)
  (phi : &@IR.Value)
}

///|
/// Lower `UninitializedArray::make(length)`: allocate a fresh
/// payload of `length` uninitialized slots (no fill, no refcount
/// work — slots are garbage until written), mirroring the
/// `%fixedarray.make_uninit` lowering. `length <= 0` yields the
/// empty array.
fn Lowerer::lower_uninit_make(
  self : Lowerer,
  len : TypedExpr,
  elem_ty : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let len_value = self.lower_as_value(
    len, env, mut_env, loops, "'UninitializedArray::make' length",
  )
  let count = self.clamp_fixed_array_length(len_value)
  Some(self.alloc_array_payload(elem_ty, count))
}

///|
/// Lower `FixedArray::make(length, init)`: allocate a fresh payload
/// and fill every slot with `init`, incref'ing a reference `init`
/// once per slot. The initial value's own reference is released at
/// the end (each stored slot holds an independent incref'd copy).
fn Lowerer::lower_fixed_array_make(
  self : Lowerer,
  len : TypedExpr,
  init : TypedExpr,
  elem_ty : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let len_value = self.lower_as_value(
    len, env, mut_env, loops, "'FixedArray::make' length",
  )
  let count = self.clamp_fixed_array_length(len_value)
  let init_value = self.lower_as_value(
    init, env, mut_env, loops, "'FixedArray::make' initial value",
  )
  let result_ptr = self.alloc_array_payload(elem_ty, count)
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("fa_make_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "fa_make_cond")
  let body_bb = self.add_block(func, "fa_make_body")
  let step_bb = self.add_block(func, "fa_make_step")
  let merge_bb = self.add_block(func, "fa_make_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = count
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  self.incref(elem_ty, init_value)
  let _ = self.builder.createStore(
    self.normalize_int16(init_value, elem_ty),
    self.element_ptr(result_ptr, self.elem_type(elem_ty), index_value),
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(elem_ty, init_value)
  Some(result_ptr)
}

///|
/// One ranged-fill pass over `count` slots starting at `start`,
/// writing `value` into `base[start + i]`. Each iteration incref's
/// `value` and, when `drop_old`, loads and drops the previously
/// stored slot first (a `FixedArray` / `UninitializedArray` receiver
/// may already hold counted elements); a fresh `make_with_init_blit`
/// destination passes `drop_old=false` so uninitialized slots are
/// never read. The caller leaves the insert point at `entry_bb`.
fn Lowerer::fill_range_loop(
  self : Lowerer,
  base : &@IR.Value,
  start : &@IR.Value,
  count : &@IR.Value,
  value : &@IR.Value,
  elem_ty : ResTy,
  drop_old : Bool,
  tag : String,
  entry_bb : @IR.BasicBlock,
  merge_bb : @IR.BasicBlock,
) -> Unit raise {
  let func = self.builder.getInsertFunction()
  let cond_bb = self.add_block(func, tag + "_cond")
  let body_bb = self.add_block(func, tag + "_body")
  let step_bb = self.add_block(func, tag + "_step")
  self.builder.setInsertPoint(entry_bb)
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name(tag + "_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let in_range = self.builder.createICmpSLT(current, count)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let elem_ptr = self.element_ptr(
    base,
    self.elem_type(elem_ty),
    self.builder.createAdd(start, index_value),
  )
  let old_value : &@IR.Value? = if drop_old && is_ref_elem(elem_ty) {
    Some(self.builder.createLoad(self.elem_type(elem_ty), elem_ptr))
  } else {
    None
  }
  self.incref(elem_ty, value)
  let _ = self.builder.createStore(
    self.normalize_int16(value, elem_ty),
    elem_ptr,
  )
  match old_value {
    Some(old) => self.drop_value(elem_ty, old)
    None => ()
  }
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
}

///|
/// Lower `#intrinsic("%fixedarray.fill")`
/// (`FixedArray::unchecked_fill` / `UninitializedArray::unchecked_fill`):
/// write `value` into `target[start .. start+len)` unchecked. The
/// target and value take fresh owned references, both released at
/// the end.
fn Lowerer::lower_fixed_array_fill(
  self : Lowerer,
  target : TypedExpr,
  start : TypedExpr,
  value : TypedExpr,
  len : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResFixedArray(elem) | ResUninitializedArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '%fixedarray.fill' target is not a FixedArray or UninitializedArray",
      )
  }
  let target_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'%fixedarray.fill' target",
  )
  let start_value = self.lower_as_value(
    start, env, mut_env, loops, "'%fixedarray.fill' start",
  )
  let value_value = self.lower_as_value(
    value, env, mut_env, loops, "'%fixedarray.fill' value",
  )
  let len_value = self.lower_as_value(
    len, env, mut_env, loops, "'%fixedarray.fill' len",
  )
  let func = self.builder.getInsertFunction()
  let entry_bb = self.add_block(func, "fa_fill_entry")
  let merge_bb = self.add_block(func, "fa_fill_merge")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(entry_bb)
  }
  // A `FixedArray` target's slots are always initialized, so the
  // overwritten reference can be released; an `UninitializedArray`
  // target's slots may still hold garbage, so the drop is skipped
  // there (the unsafe contract leaves initialization to the caller).
  let drop_old = match target.ty {
    ResFixedArray(_) => true
    _ => false
  }
  self.fill_range_loop(
    target_ptr, start_value, len_value, value_value, elem_ty, drop_old, "fa_fill",
    entry_bb, merge_bb,
  )
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(target.ty, target_ptr)
  self.drop_value(elem_ty, value_value)
  None
}

///|
/// Lower `#intrinsic("%fixedarray.copy")`
/// (`FixedArray::unsafe_blit` / `UninitializedArray::unsafe_blit_fixed`):
/// copy `len` elements from `src[src_offset ..)` into
/// `dst[dst_offset ..)` unchecked, memmove-ordered when `dst` and
/// `src` alias (core `unsafe_blit` walks forward when the
/// destination start lies before the source start, backward
/// otherwise; the non-aliasing case takes the backward walk too).
/// Each step incref's a counted source element, drops the
/// overwritten destination slot, then stores — so the copy is a
/// value copy, not an ownership transfer, matching how the
/// frontend already models `#owned` call arguments as fresh owned
/// references that are dropped at the end.

///|
/// Lower `FixedArray::is_sorted(arr)`: scan adjacent pairs of the
/// `FixedArray` payload and return `false` at the first `prev > next`
/// (under the element `Compare` order), `true` when the scan
/// completes (empty / singleton arrays are sorted). The element
/// type is one of the sortable scalar types, so the comparison is
/// a plain signed/unsigned integer or float compare on the loaded
/// elements; reference elements never reach here (typecheck
/// restricts the element set).
fn Lowerer::lower_fixed_array_is_sorted(
  self : Lowerer,
  target : TypedExpr,
  elem_ty : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let target_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'FixedArray::is_sorted' argument",
  )
  let length = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(target_ptr),
  )
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("is_sorted_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let func = self.builder.getInsertFunction()
  let cond_bb = self.add_block(func, "is_sorted_cond")
  let body_bb = self.add_block(func, "is_sorted_body")
  let step_bb = self.add_block(func, "is_sorted_step")
  let sorted_bb = self.add_block(func, "is_sorted_sorted")
  let unsorted_bb = self.add_block(func, "is_sorted_unsorted")
  let merge_bb = self.add_block(func, "is_sorted_merge")
  // Adjacent pairs only: the scan runs while `idx + 1 < length`
  // (empty / singleton arrays fall straight through to `sorted`).
  let last_idx = self.builder.createSub(
    length,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let in_range = self.builder.createICmpSLT(current, last_idx)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, sorted_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let idx_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let next_idx = self.builder.createAdd(
    idx_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(next_idx, index_ptr)
  let elem_type = self.elem_type(elem_ty)
  let prev = self.builder.createLoad(
    elem_type,
    self.element_ptr(target_ptr, elem_type, idx_value),
  )
  let next = self.builder.createLoad(
    elem_type,
    self.element_ptr(target_ptr, elem_type, next_idx),
  )
  let gt = if is_float_ty(elem_ty) {
    self.lower_float_compare(">", prev, next)
  } else {
    match elem_ty {
      ResUInt | ResUInt64 | ResUInt16 | ResByte | ResChar =>
        self.builder.createICmpUGT(prev, next)
      _ => self.builder.createICmpSGT(prev, next)
    }
  }
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(gt, unsorted_bb, step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(sorted_bb)
  let _ = self.builder.createBr(merge_bb)
  self.builder.setInsertPoint(unsorted_bb)
  let _ = self.builder.createBr(merge_bb)
  self.builder.setInsertPoint(merge_bb)
  let phi = self.builder.createPHI(
    (self.i1_ty : &@IR.IntegerType),
    name=self.fresh_name("is_sorted_result"),
  )
  let _ = phi.addIncoming((self.ctx.getConstTrue() : &@IR.Value), sorted_bb)
  let _ = phi.addIncoming((self.ctx.getConstFalse() : &@IR.Value), unsorted_bb)
  Some((phi : &@IR.Value))
}

///|
fn Lowerer::lower_fixed_array_copy(
  self : Lowerer,
  dst : TypedExpr,
  dst_offset : TypedExpr,
  src : TypedExpr,
  src_offset : TypedExpr,
  len : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  // `Array` destination/source pairs (`Array::unsafe_blit`, via
  // `buffer().0`) share the payload layout; typecheck has already
  // enforced the family pairing.
  let elem_ty = match dst.ty {
    ResArray(elem) | ResFixedArray(elem) | ResUninitializedArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '%fixedarray.copy' destination is not an Array, FixedArray or UninitializedArray",
      )
  }
  match src.ty {
    ResArray(_) | ResFixedArray(_) | ResUninitializedArray(_) => ()
    _ =>
      raise FrontendError(
        "internal lowering error: '%fixedarray.copy' source is not an Array, FixedArray or UninitializedArray",
      )
  }
  let dst_ptr = self.lower_as_value(
    dst, env, mut_env, loops, "'%fixedarray.copy' destination",
  )
  let dst_offset_value = self.lower_as_value(
    dst_offset, env, mut_env, loops, "'%fixedarray.copy' dst_offset",
  )
  let src_ptr = self.lower_as_value(
    src, env, mut_env, loops, "'%fixedarray.copy' source",
  )
  let src_offset_value = self.lower_as_value(
    src_offset, env, mut_env, loops, "'%fixedarray.copy' src_offset",
  )
  let len_value = self.lower_as_value(
    len, env, mut_env, loops, "'%fixedarray.copy' len",
  )
  let func = self.builder.getInsertFunction()
  let same = self.builder.createICmpEQ(
    self.builder.createPtrToInt(dst_ptr, self.i64_ty),
    self.builder.createPtrToInt(src_ptr, self.i64_ty),
  )
  let same_bb = self.add_block(func, "fa_copy_same")
  let diff_bb = self.add_block(func, "fa_copy_diff")
  let merge_bb = self.add_block(func, "fa_copy_merge")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(same, same_bb, diff_bb)
  }
  self.builder.setInsertPoint(same_bb)
  let forward = self.builder.createICmpSLT(dst_offset_value, src_offset_value)
  let fwd_bb = self.add_block(func, "fa_copy_fwd")
  let bwd_bb = self.add_block(func, "fa_copy_bwd")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(forward, fwd_bb, bwd_bb)
  }
  self.blit_copy_loop(
    dst_ptr,
    (self.ctx.getConstInt32(0) : &@IR.Value),
    dst_offset_value,
    src_ptr,
    src_offset_value,
    len_value,
    elem_ty,
    true,
    true,
    "fa_copy_fwd",
    fwd_bb,
    merge_bb,
  )
  self.blit_copy_loop(
    dst_ptr,
    (self.ctx.getConstInt32(0) : &@IR.Value),
    dst_offset_value,
    src_ptr,
    src_offset_value,
    len_value,
    elem_ty,
    false,
    true,
    "fa_copy_bwd",
    bwd_bb,
    merge_bb,
  )
  self.builder.setInsertPoint(diff_bb)
  self.blit_copy_loop(
    dst_ptr,
    (self.ctx.getConstInt32(0) : &@IR.Value),
    dst_offset_value,
    src_ptr,
    src_offset_value,
    len_value,
    elem_ty,
    false,
    true,
    "fa_copy_diff",
    diff_bb,
    merge_bb,
  )
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(dst.ty, dst_ptr)
  self.drop_value(src.ty, src_ptr)
  None
}

///|
/// Lower `#intrinsic("%fixedarray.make_with_blit")`
/// (`UninitializedArray::unsafe_make_and_blit` /
/// `unsafe_make_and_blit_from_fixed`): allocate a fresh
/// `UninitializedArray` of `max(allocate_len, 0)` via the shared
/// payload constructors and blit `blit_len` elements from `src`
/// into it at `dst_offset`, unchecked. The fresh payload's
/// uninitialized slots are never read by the copy (`drop_old` is
/// false), so no stale reference can be dropped.
fn Lowerer::lower_uninit_make_with_blit(
  self : Lowerer,
  src : TypedExpr,
  allocate_len : TypedExpr,
  src_offset : TypedExpr,
  dst_offset : TypedExpr,
  blit_len : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match src.ty {
    ResUninitializedArray(elem) | ResFixedArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '%fixedarray.make_with_blit' source is not an UninitializedArray or FixedArray",
      )
  }
  let src_ptr = self.lower_as_value(
    src, env, mut_env, loops, "'%fixedarray.make_with_blit' source",
  )
  let allocate_len_value = self.lower_as_value(
    allocate_len, env, mut_env, loops, "'%fixedarray.make_with_blit' allocate_len",
  )
  let count = self.clamp_fixed_array_length(allocate_len_value)
  let src_offset_value = self.lower_as_value(
    src_offset, env, mut_env, loops, "'%fixedarray.make_with_blit' src_offset",
  )
  let dst_offset_value = self.lower_as_value(
    dst_offset, env, mut_env, loops, "'%fixedarray.make_with_blit' dst_offset",
  )
  let blit_len_value = self.lower_as_value(
    blit_len, env, mut_env, loops, "'%fixedarray.make_with_blit' blit_len",
  )
  let result_ptr = self.alloc_array_payload(elem_ty, count)
  let func = self.builder.getInsertFunction()
  let entry_bb = self.add_block(func, "ua_make_blit_entry")
  let merge_bb = self.add_block(func, "ua_make_blit_merge")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(entry_bb)
  }
  self.blit_copy_loop(
    result_ptr,
    (self.ctx.getConstInt32(0) : &@IR.Value),
    dst_offset_value,
    src_ptr,
    src_offset_value,
    blit_len_value,
    elem_ty,
    false,
    false,
    "ua_make_blit",
    entry_bb,
    merge_bb,
  )
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(src.ty, src_ptr)
  Some(result_ptr)
}

///|
/// Lower the checked `UninitializedArray::make_and_blit`: evaluate
/// the five arguments, trap via `mb_abort` when any core bound
/// fails (`allocate_len >= 0`, `len >= 0`, `src_offset >= 0`,
/// `dst_offset >= 0`, `src_offset + len <= src.length()`,
/// `dst_offset + len <= allocate_len`), then allocate a fresh
/// `UninitializedArray` of `allocate_len` and blit `len` elements
/// from `src` into it at `dst_offset` (the unchecked
/// `lower_uninit_make_with_blit` tail). The source pointer is
/// loaded once, so a failing check never drops it; on the passing
/// path the source is dropped after the blit, exactly like the
/// unsafe form.
fn Lowerer::lower_uninit_make_and_blit(
  self : Lowerer,
  src : TypedExpr,
  allocate_len : TypedExpr,
  len : TypedExpr,
  src_offset : TypedExpr,
  dst_offset : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match src.ty {
    ResUninitializedArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: 'UninitializedArray::make_and_blit' source is not an UninitializedArray",
      )
  }
  let src_ptr = self.lower_as_value(
    src, env, mut_env, loops, "'UninitializedArray::make_and_blit' source",
  )
  let allocate_len_value = self.lower_as_value(
    allocate_len, env, mut_env, loops, "'UninitializedArray::make_and_blit' allocate_len",
  )
  let len_value = self.lower_as_value(
    len, env, mut_env, loops, "'UninitializedArray::make_and_blit' len",
  )
  let src_offset_value = self.lower_as_value(
    src_offset, env, mut_env, loops, "'UninitializedArray::make_and_blit' src_offset",
  )
  let dst_offset_value = self.lower_as_value(
    dst_offset, env, mut_env, loops, "'UninitializedArray::make_and_blit' dst_offset",
  )
  let zero = (self.ctx.getConstInt32(0) : &@IR.Value)
  let src_length = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(src_ptr),
  )
  let src_end = self.builder.createAdd(src_offset_value, len_value)
  let dst_end = self.builder.createAdd(dst_offset_value, len_value)
  let ok = self.builder.createAnd(
    self.builder.createAnd(
      self.builder.createAnd(
        self.builder.createICmpSGE(allocate_len_value, zero),
        self.builder.createICmpSGE(len_value, zero),
      ),
      self.builder.createICmpSGE(src_offset_value, zero),
    ),
    self.builder.createAnd(
      self.builder.createAnd(
        self.builder.createICmpSGE(dst_offset_value, zero),
        self.builder.createICmpSLE(src_end, src_length),
      ),
      self.builder.createICmpSLE(dst_end, allocate_len_value),
    ),
  )
  let func = self.builder.getInsertFunction()
  let ok_bb = self.add_block(func, "ua_make_and_blit_ok")
  let trap_bb = self.add_block(func, "ua_make_and_blit_trap")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(ok, ok_bb, trap_bb)
  }
  self.builder.setInsertPoint(trap_bb)
  let _ = self.builder.createCall(self.runtime_func("mb_abort"), [])
  match func.getReturnType().asTypeEnum() {
    VoidType(_) => {
      let _ = self.builder.createRetVoid()
    }
    Int1Type(_) => {
      let _ = self.builder.createRet(
        (self.ctx.getConstBool(false) : &@IR.Value),
      )
    }
    Int32Type(_) => {
      let _ = self.builder.createRet((self.ctx.getConstInt32(0) : &@IR.Value))
    }
    Int64Type(_) => {
      let _ = self.builder.createRet((self.ctx.getConstInt64(0) : &@IR.Value))
    }
    FloatType(_) => {
      let _ = self.builder.createRet((self.ctx.getConstFloat(0.0) : &@IR.Value))
    }
    DoubleType(_) => {
      let _ = self.builder.createRet(
        (self.ctx.getConstDouble(0.0) : &@IR.Value),
      )
    }
    PointerType(_) => {
      let _ = self.builder.createRet(
        (self.ctx.getConstPointerNull(self.ptr_ty) : &@IR.Value),
      )
    }
    _ => {
      let _ = self.builder.createRet((self.ctx.getConstInt32(0) : &@IR.Value))
    }
  }
  self.builder.setInsertPoint(ok_bb)
  let result_ptr = self.alloc_array_payload(elem_ty, allocate_len_value)
  let merge_bb = self.add_block(func, "ua_make_and_blit_merge")
  let entry_bb = self.add_block(func, "ua_make_and_blit_entry")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(entry_bb)
  }
  self.blit_copy_loop(
    result_ptr,
    (self.ctx.getConstInt32(0) : &@IR.Value),
    dst_offset_value,
    src_ptr,
    src_offset_value,
    len_value,
    elem_ty,
    false,
    false,
    "ua_make_and_blit",
    entry_bb,
    merge_bb,
  )
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(src.ty, src_ptr)
  Some(result_ptr)
}

///|
/// Lower `#intrinsic("%fixedarray.make_with_init_blit")`
/// (`UninitializedArray::unsafe_make_and_blit_with_init` /
/// `FixedArray::unsafe_make_and_blit`): allocate a fresh array of
/// `max(allocate_len, 0)`, fill it with `init`, then blit
/// `blit_len` elements from `src` into it at `dst_offset`,
/// unchecked. The fill runs before the blit, so the blit drops the
/// `init` slots it overwrites (`drop_old` is true) while the fill
/// itself never reads uninitialized slots.
fn Lowerer::lower_uninit_make_with_init_blit(
  self : Lowerer,
  src : TypedExpr,
  allocate_len : TypedExpr,
  init : TypedExpr,
  src_offset : TypedExpr,
  dst_offset : TypedExpr,
  blit_len : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match src.ty {
    ResUninitializedArray(elem) | ResFixedArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '%fixedarray.make_with_init_blit' source is not an UninitializedArray or FixedArray",
      )
  }
  let src_ptr = self.lower_as_value(
    src, env, mut_env, loops, "'%fixedarray.make_with_init_blit' source",
  )
  let allocate_len_value = self.lower_as_value(
    allocate_len, env, mut_env, loops, "'%fixedarray.make_with_init_blit' allocate_len",
  )
  let count = self.clamp_fixed_array_length(allocate_len_value)
  let init_value = self.lower_as_value(
    init, env, mut_env, loops, "'%fixedarray.make_with_init_blit' init",
  )
  let src_offset_value = self.lower_as_value(
    src_offset, env, mut_env, loops, "'%fixedarray.make_with_init_blit' src_offset",
  )
  let dst_offset_value = self.lower_as_value(
    dst_offset, env, mut_env, loops, "'%fixedarray.make_with_init_blit' dst_offset",
  )
  let blit_len_value = self.lower_as_value(
    blit_len, env, mut_env, loops, "'%fixedarray.make_with_init_blit' blit_len",
  )
  let result_ptr = self.alloc_array_payload(elem_ty, count)
  let func = self.builder.getInsertFunction()
  let fill_entry_bb = self.add_block(func, "ua_make_init_fill_entry")
  let fill_merge_bb = self.add_block(func, "ua_make_init_fill_merge")
  let blit_entry_bb = self.add_block(func, "ua_make_init_blit_entry")
  let merge_bb = self.add_block(func, "ua_make_init_merge")
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(fill_entry_bb)
  }
  self.fill_range_loop(
    result_ptr,
    (self.ctx.getConstInt32(0) : &@IR.Value),
    count,
    init_value,
    elem_ty,
    false,
    "ua_make_init_fill",
    fill_entry_bb,
    fill_merge_bb,
  )
  self.builder.setInsertPoint(fill_merge_bb)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(blit_entry_bb)
  }
  self.blit_copy_loop(
    result_ptr,
    (self.ctx.getConstInt32(0) : &@IR.Value),
    dst_offset_value,
    src_ptr,
    src_offset_value,
    blit_len_value,
    elem_ty,
    true,
    true,
    "ua_make_init_blit",
    blit_entry_bb,
    merge_bb,
  )
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(elem_ty, init_value)
  self.drop_value(src.ty, src_ptr)
  Some(result_ptr)
}

///|
/// Lower `Bytes::makei(length, f)`: allocate a fresh `i8` payload
/// of `max(length, 0)` bytes and fill slot `i` with `f(i)`
/// truncated to `i8`. The closure is called once per slot; for
/// `length <= 0` the payload is empty and `f` is never called
/// (core semantics).

///|
/// Emit a never-returning trap block's tail: call `mb_abort`, then
/// return a zero of the enclosing function's return type. The `ret`
/// is only reachable if `mb_abort` ever returns (it does not), but
/// the builder requires a terminator of the right type.
fn Lowerer::trap_ret(self : Lowerer) -> Unit raise {
  let _ = self.builder.createCall(self.runtime_func("mb_abort"), [])
  self.trap_ret_zero()
}

///|
/// Emit only the unreachable zero-value `ret` terminator of
/// `trap_ret`, for trap paths that already emitted their own
/// never-returning call (`moonbit_panic` for `%panic`,
/// `mb_eprintln_string` + fall-through for `%abort`).
fn Lowerer::trap_ret_zero(self : Lowerer) -> Unit raise {
  match self.builder.getInsertFunction().getReturnType().asTypeEnum() {
    VoidType(_) => {
      let _ = self.builder.createRetVoid()
    }
    Int1Type(_) => {
      let _ = self.builder.createRet(
        (self.ctx.getConstBool(false) : &@IR.Value),
      )
    }
    Int32Type(_) => {
      let _ = self.builder.createRet((self.ctx.getConstInt32(0) : &@IR.Value))
    }
    Int64Type(_) => {
      let _ = self.builder.createRet((self.ctx.getConstInt64(0) : &@IR.Value))
    }
    FloatType(_) => {
      let _ = self.builder.createRet((self.ctx.getConstFloat(0.0) : &@IR.Value))
    }
    DoubleType(_) => {
      let _ = self.builder.createRet(
        (self.ctx.getConstDouble(0.0) : &@IR.Value),
      )
    }
    PointerType(_) => {
      let _ = self.builder.createRet(
        (self.ctx.getConstPointerNull(self.ptr_ty) : &@IR.Value),
      )
    }
    _ => {
      let _ = self.builder.createRet((self.ctx.getConstInt32(0) : &@IR.Value))
    }
  }
}

///|
fn Lowerer::lower_bytes_makei(
  self : Lowerer,
  len : TypedExpr,
  fun : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let len_value = self.lower_as_value(
    len, env, mut_env, loops, "'Bytes::makei' length",
  )
  let count = self.clamp_fixed_array_length(len_value)
  let closure_ptr = self.lower_as_value(
    fun, env, mut_env, loops, "'Bytes::makei' function",
  )
  let result_ptr = self.call_runtime_ptr("moonbit_make_bytes_raw", [count])
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("bytes_makei_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "bytes_makei_cond")
  let body_bb = self.add_block(func, "bytes_makei_body")
  let step_bb = self.add_block(func, "bytes_makei_step")
  let merge_bb = self.add_block(func, "bytes_makei_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = count
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let result_value = match
    self.call_closure_value_with(closure_ptr, [index_value], [ResInt], ResByte) {
    Some(value) => value
    None =>
      raise FrontendError(
        "internal lowering error: 'Bytes::makei' function produced no value",
      )
  }
  let _ = self.builder.createStore(
    self.builder.createTrunc(
      result_value,
      (self.ctx.getInt8Ty() : &@IR.IntegerType),
    ),
    self.element_ptr(
      result_ptr,
      (self.ctx.getInt8Ty() : &@IR.Type),
      index_value,
    ),
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(fun.ty, closure_ptr)
  Some(result_ptr)
}

///|
/// Lower `bs.get_view(start?, end?)` (core `Bytes::get_view` /
/// `BytesView::get_view`): build a `BytesView?` — `Some(view)`
/// when `0 <= start <= end <= length`, else `None` (never traps,
/// unlike `exact_view`). The view reuses the `{ buf, start,
/// length }` layout; from a `Bytes` the fresh owned reference
/// transfers into the view, from a `BytesView` the view rebases
/// onto the backing `Bytes`.
fn Lowerer::lower_bytes_get_view(
  self : Lowerer,
  target : TypedExpr,
  start_opt : TypedExpr?,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let is_source_view = match target.ty {
    ResBytesView => true
    _ => false
  }
  let target_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.get_view()' target",
  )
  let length_value = match target.ty {
    ResBytesView =>
      self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target_ptr, 2, self.i32_ty),
      )
    _ => self.builder.createLoad(self.i32_ty, self.header_meta_ptr(target_ptr))
  }
  let start_value = match start_opt {
    Some(start_expr) =>
      self.lower_as_value(
        start_expr, env, mut_env, loops, "'.get_view()' start",
      )
    None => (self.ctx.getConstInt32(0) : &@IR.Value)
  }
  let end_value = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(end_expr, env, mut_env, loops, "'.get_view()' end")
    None => length_value
  }
  let start_lhs = start_value
  let start_rhs = (self.ctx.getConstInt32(0) : &@IR.Value)
  let end_lhs = end_value
  let end_rhs = length_value
  let range_ok = self.builder.createAnd(
    self.builder.createICmpSGE(start_lhs, start_rhs),
    self.builder.createAnd(
      self.builder.createICmpSLE(start_lhs, end_lhs),
      self.builder.createICmpSLE(end_lhs, end_rhs),
    ),
  )
  let func = self.builder.getInsertFunction()
  let some_bb = self.add_block(func, "bytes_get_view_some")
  let none_bb = self.add_block(func, "bytes_get_view_none")
  let merge_bb = self.add_block(func, "bytes_get_view_merge")
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(range_ok, some_bb, none_bb)
  }
  self.builder.setInsertPoint(some_bb)
  let view_length = self.builder.createSub(end_value, start_value)
  let payload_ty = self.view_payload_type()
  let view_ptr = self.call_runtime_ptr("mb_regular_make_raw", [
    (self.ctx.getConstInt32(self.layout_id_of("BytesView")) : &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((payload_ty : &@IR.Type)),
    ),
  ])
  if is_source_view {
    let buf = self.builder.createLoad(
      self.ptr_ty,
      self.view_field_ptr(target_ptr, 0, self.ptr_ty),
    )
    let base_start = self.builder.createLoad(
      self.i32_ty,
      self.view_field_ptr(target_ptr, 1, self.i32_ty),
    )
    let _ = self.builder.createStore(
      buf,
      self.view_field_ptr(view_ptr, 0, self.ptr_ty),
    )
    let _ = self.builder.createStore(
      self.builder.createAdd(base_start, start_value),
      self.view_field_ptr(view_ptr, 1, self.i32_ty),
    )
    let _ = self.builder.createStore(
      view_length,
      self.view_field_ptr(view_ptr, 2, self.i32_ty),
    )
    let _ = self.builder.createCall(self.runtime_func("moonbit_incref"), [buf])
    // Release the source view here (releasing its own `buf`
    // reference); the new view holds the incref'd one above.
    self.drop_value(target.ty, target_ptr)
  } else {
    // Transfer the target's fresh owned reference into the view:
    // the view owns the backing Bytes now, so no drop here. (The
    // None arm below drops the target when no view is created.)
    let _ = self.builder.createStore(
      target_ptr,
      self.view_field_ptr(view_ptr, 0, self.ptr_ty),
    )
    let _ = self.builder.createStore(
      start_value,
      self.view_field_ptr(view_ptr, 1, self.i32_ty),
    )
    let _ = self.builder.createStore(
      view_length,
      self.view_field_ptr(view_ptr, 2, self.i32_ty),
    )
  }
  let some_payload = self.variant_payload_type([TyBytesView])
  let some_ptr = self.call_runtime_ptr("mb_regular_make_raw_tagged", [
    (
      self.ctx.getConstInt32(self.layout_variant_offset("Option__BytesView", 0)) :
      &@IR.Value),
    (self.ctx.getConstInt32(0) : &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((some_payload : &@IR.Type)),
    ),
  ])
  let _ = self.builder.createStore(
    view_ptr,
    self.struct_field_ptr(some_ptr, some_payload, 0),
  )
  let some_end = self.builder.getInsertBlock()
  if some_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(none_bb)
  let none_payload = self.variant_payload_type([])
  let none_ptr = self.call_runtime_ptr("mb_regular_make_raw_tagged", [
    (
      self.ctx.getConstInt32(self.layout_variant_offset("Option__BytesView", 1)) :
      &@IR.Value),
    (self.ctx.getConstInt32(1) : &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((none_payload : &@IR.Type)),
    ),
  ])
  let none_end = self.builder.getInsertBlock()
  // No view was created: release the target before branching away.
  self.drop_value(target.ty, target_ptr)
  if none_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.ptr_ty,
    name=self.fresh_name("bytes_get_view_result"),
  )
  let _ = result.addIncoming(some_ptr, some_end)
  let _ = result.addIncoming(none_ptr, none_end)
  Some((result : &@IR.Value))
}

///|
/// Lower `bs.subbytes(start, end?)` (frontend extension — core has
/// no `subbytes`): copy `bs[start..end]` into a fresh owned
/// `Bytes` (`end` defaults to the length); out-of-bounds traps
/// via `mb_abort`, matching the subset's `exact_view`/`slice`
/// contract.
fn Lowerer::lower_bytes_subbytes(
  self : Lowerer,
  target : TypedExpr,
  start : TypedExpr,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let bytes_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.subbytes()' target",
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(bytes_ptr),
  )
  let start_value = self.lower_as_value(
    start, env, mut_env, loops, "'.subbytes()' start",
  )
  let end_value = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(end_expr, env, mut_env, loops, "'.subbytes()' end")
    None => length_value
  }
  let count = self.builder.createSub(end_value, start_value)
  let start_lhs = start_value
  let start_rhs = (self.ctx.getConstInt32(0) : &@IR.Value)
  let start_ok = self.builder.createICmpSGE(start_lhs, start_rhs)
  let end_lhs = end_value
  let end_rhs = length_value
  let range_ok = self.builder.createAnd(
    start_ok,
    self.builder.createAnd(
      self.builder.createICmpSLE(start_lhs, end_lhs),
      self.builder.createICmpSLE(end_lhs, end_rhs),
    ),
  )
  let func = self.builder.getInsertFunction()
  let ok_bb = self.add_block(func, "subbytes_ok")
  let trap_bb = self.add_block(func, "subbytes_trap")
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(range_ok, ok_bb, trap_bb)
  }
  self.builder.setInsertPoint(trap_bb)
  self.trap_ret()
  self.builder.setInsertPoint(ok_bb)
  let result_ptr = self.call_runtime_ptr("moonbit_make_bytes_raw", [count])
  let i8_as_type = (self.ctx.getInt8Ty() : &@IR.Type)
  let loop_bb = self.add_block(func, "subbytes_loop")
  let body_bb = self.add_block(func, "subbytes_body")
  let done_bb = self.add_block(func, "subbytes_done")
  let _ = self.builder.createBr(loop_bb)
  self.builder.setInsertPoint(loop_bb)
  let i_phi = self.builder.createPHI(
    self.i32_ty,
    name=self.fresh_name("subbytes_i"),
  )
  let _ = self.builder.createCondBr(
    self.builder.createICmpSLT((i_phi : &@IR.Value), count),
    body_bb,
    done_bb,
  )
  self.builder.setInsertPoint(body_bb)
  let src_byte = self.builder.createLoad(
    i8_as_type,
    self.element_ptr(
      bytes_ptr,
      i8_as_type,
      self.builder.createAdd(start_value, (i_phi : &@IR.Value)),
    ),
  )
  let _ = self.builder.createStore(
    src_byte,
    self.element_ptr(result_ptr, i8_as_type, (i_phi : &@IR.Value)),
  )
  let next = self.builder.createAdd(
    (i_phi : &@IR.Value),
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createBr(loop_bb)
  let _ = i_phi.addIncoming((self.ctx.getConstInt32(0) : &@IR.Value), ok_bb)
  let _ = i_phi.addIncoming(next, body_bb)
  self.builder.setInsertPoint(done_bb)
  self.drop_value(target.ty, bytes_ptr)
  Some(result_ptr)
}

///|
/// Lower `FixedArray::makei(length, f)`: allocate a fresh payload
/// and fill slot `i` with `f(i)`, calling the closure once per slot
/// and storing the returned value directly (it is already a fresh
/// owned reference).
fn Lowerer::lower_fixed_array_makei(
  self : Lowerer,
  len : TypedExpr,
  fun : TypedExpr,
  elem_ty : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  self.lower_makei_impl(
    len, fun, elem_ty, env, mut_env, loops, "FixedArray::makei",
  )
}

///|
/// Shared `makei` loop for `FixedArray::makei` and `Array::makei`:
/// allocate a fresh payload of `max(len, 0)` and store `f(i)` in
/// slot `i` for `i` in `0..<len`, calling the closure once per
/// index. The payload kind comes from `elem_ty` alone, so both
/// spellings share this loop; the returned pointer is a fresh
/// owned heap array whose header `meta` is the length. The
/// closure's return value is already a fresh owned reference, so
/// it is stored directly (no incref), and the closure itself is
/// dropped once the loop ends.
fn Lowerer::lower_makei_impl(
  self : Lowerer,
  len : TypedExpr,
  fun : TypedExpr,
  elem_ty : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
  spelling : String,
) -> &@IR.Value? raise {
  let len_value = self.lower_as_value(
    len,
    env,
    mut_env,
    loops,
    "'\{spelling}' length",
  )
  let count = self.clamp_fixed_array_length(len_value)
  let closure_ptr = self.lower_as_value(
    fun,
    env,
    mut_env,
    loops,
    "'\{spelling}' function",
  )
  let result_ptr = self.alloc_array_payload(elem_ty, count)
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("fa_makei_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "fa_makei_cond")
  let body_bb = self.add_block(func, "fa_makei_body")
  let step_bb = self.add_block(func, "fa_makei_step")
  let merge_bb = self.add_block(func, "fa_makei_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = count
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let result_value = match
    self.call_closure_value_with(closure_ptr, [index_value], [ResInt], elem_ty) {
    Some(value) => value
    None =>
      raise FrontendError(
        "internal lowering error: '\{spelling}' function produced no value",
      )
  }
  let _ = self.builder.createStore(
    self.normalize_int16(result_value, elem_ty),
    self.element_ptr(result_ptr, self.elem_type(elem_ty), index_value),
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(fun.ty, closure_ptr)
  if spelling == "Array::makei" {
    Some(self.make_array_shell(result_ptr, count))
  } else {
    Some(result_ptr)
  }
}

///|
/// Copy `src_ptr` (an `Array`, `FixedArray`, `ArrayView` or
/// `MutArrayView`) element-for-element into a freshly allocated
/// payload of the same length, incref'ing reference elements. The
/// source's fresh owned reference is dropped at the end. Returns the
/// new payload. `src_kind` selects the source length/element access
/// path (header `meta` vs view `length` field).
fn Lowerer::copy_container_to_fresh_payload(
  self : Lowerer,
  src_ptr : &@IR.Value,
  src_kind : ResTy,
  elem_ty : ResTy,
  block_prefix : String,
) -> &@IR.Value raise {
  let is_view = match src_kind {
    ResArrayView(_) | ResMutArrayView(_) => true
    _ => false
  }
  let is_array_shell = match src_kind {
    ResArray(_) => true
    _ => false
  }
  let length_value = if is_view {
    self.builder.createLoad(
      self.i32_ty,
      self.view_field_ptr(src_ptr, 2, self.i32_ty),
    )
  } else if is_array_shell {
    self.array_len_value(src_ptr)
  } else {
    self.builder.createLoad(self.i32_ty, self.header_meta_ptr(src_ptr))
  }
  let result_ptr = self.alloc_array_payload(elem_ty, length_value)
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name(block_prefix + "_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, block_prefix + "_cond")
  let body_bb = self.add_block(func, block_prefix + "_body")
  let step_bb = self.add_block(func, block_prefix + "_step")
  let merge_bb = self.add_block(func, block_prefix + "_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let elem_ptr = if is_view {
    self.view_element_ptr(src_ptr, self.elem_type(elem_ty), index_value)
  } else if is_array_shell {
    self.array_element_ptr(src_ptr, self.elem_type(elem_ty), index_value)
  } else {
    self.element_ptr(src_ptr, self.elem_type(elem_ty), index_value)
  }
  let element = self.builder.createLoad(self.elem_type(elem_ty), elem_ptr)
  self.incref(elem_ty, element)
  let _ = self.builder.createStore(
    self.normalize_int16(element, elem_ty),
    self.element_ptr(result_ptr, self.elem_type(elem_ty), index_value),
  )
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(src_kind, src_ptr)
  result_ptr
}

///|
/// Lower `FixedArray::from_array(xs)`: copy the source container's
/// elements into a fresh `FixedArray` payload (same heap layout as
/// `Array`; the distinct `ResFixedArray` type is what distinguishes
/// them at the type level).
fn Lowerer::lower_fixed_array_from_array(
  self : Lowerer,
  target : TypedExpr,
  elem_ty : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let src_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'FixedArray::from_array' argument",
  )
  Some(
    self.copy_container_to_fresh_payload(
      src_ptr,
      target.ty,
      elem_ty,
      "fa_from_array",
    ),
  )
}

///|
/// Lower `Array::from_fixed_array(xs)`: copy the `FixedArray`
/// elements into a fresh `Array` shell wrapping a raw payload.
fn Lowerer::lower_array_from_fixed_array(
  self : Lowerer,
  target : TypedExpr,
  elem_ty : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let src_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'Array::from_fixed_array' argument",
  )
  let result_ptr = self.copy_container_to_fresh_payload(
    src_ptr,
    target.ty,
    elem_ty,
    "arr_from_fa",
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(result_ptr),
  )
  Some(self.make_array_shell(result_ptr, length_value))
}

///|
/// Lower `xs.is_empty()`: `length == 0` for an `Array`, `FixedArray`
/// (header `meta`) or a view (`length` field); drops the target's
/// fresh owned reference.
fn Lowerer::lower_is_empty(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.is_empty()' target",
  )
  let length_value = match target.ty {
    ResArrayView(_) | ResMutArrayView(_) | ResBytesView =>
      self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(ptr, 2, self.i32_ty),
      )
    ResArray(_) => self.array_len_value(ptr)
    ResFixedArray(_) | ResUninitializedArray(_) | ResBytes =>
      self.builder.createLoad(self.i32_ty, self.header_meta_ptr(ptr))
    _ =>
      raise FrontendError(
        "internal lowering error: '.is_empty()' target is not an Array, FixedArray, ArrayView, MutArrayView, Bytes or BytesView",
      )
  }
  let cmp_lhs = length_value
  let cmp_rhs = (self.ctx.getConstInt32(0) : &@IR.Value)
  let empty = self.builder.createICmpEQ(cmp_lhs, cmp_rhs)
  self.drop_value(target.ty, ptr)
  Some((empty : &@IR.Value))
}

///|
/// Lower `xs.rev()`: allocate a fresh `Array[T]` and fill it with the
/// source elements in reverse order. Reference elements are incref'd
/// (the source keeps its own references); the source's fresh owned
/// reference is dropped at the end. The source array is unchanged.
fn Lowerer::lower_rev(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.rev()' target is not an Array",
      )
  }
  let array_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.rev()' target",
  )
  let length_value = self.array_len_value(array_ptr)
  let result_ptr = self.alloc_array_payload(elem_ty, length_value)
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("rev_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "rev_cond")
  let body_bb = self.add_block(func, "rev_body")
  let step_bb = self.add_block(func, "rev_step")
  let merge_bb = self.add_block(func, "rev_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let src_index = self.builder.createSub(
    self.builder.createSub(
      length_value,
      (self.ctx.getConstInt32(1) : &@IR.Value),
    ),
    index_value,
  )
  let element = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.array_element_ptr(array_ptr, self.elem_type(elem_ty), src_index),
  )
  self.incref(elem_ty, element)
  let _ = self.builder.createStore(
    element,
    self.element_ptr(result_ptr, self.elem_type(elem_ty), index_value),
  )
  let body_end = self.builder.getInsertBlock()
  if body_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(target.ty, array_ptr)
  Some(self.make_array_shell(result_ptr, length_value))
}

///|
/// Lower `xs.rev_in_place()` for a `let mut` array `xs`: swap the
/// pairs `(i, length - 1 - i)` for `i < length / 2` directly through
/// the slot's array. Reference elements transfer their stored
/// references between slots (no incref/decref: each slot keeps one
/// reference, just at a different index).
fn Lowerer::lower_rev_in_place(
  self : Lowerer,
  name : String,
  elem_ty : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let _ = (env, loops)
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.rev_in_place()' on unbound mutable '\{name}'",
      )
  }
  let array_ptr = self.builder.createLoad(self.ptr_ty, slot)
  let length_value = self.array_len_value(array_ptr)
  self.lower_rev_in_place_ptr(SortArrayBase(array_ptr), length_value, elem_ty)
}

///|
/// Lower `v.rev_in_place()` on a `MutArrayView[T]` receiver expression
/// (e.g. `arr.mut_view(..).rev_in_place()`): evaluate the receiver to a
/// fresh owned view reference, then swap pairs through the view's
/// backing range (`view_element_ptr` adds the view's `start`). The
/// owned view reference is dropped at the end.
fn Lowerer::lower_rev_in_place_view(
  self : Lowerer,
  receiver : TypedExpr,
  elem_ty : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let view_ptr = self.lower_as_value(
    receiver, env, mut_env, loops, "'.rev_in_place()' receiver",
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 2, self.i32_ty),
  )
  let result = self.lower_rev_in_place_ptr(
    SortViewBase(view_ptr),
    length_value,
    elem_ty,
  )
  self.drop_value(receiver.ty, view_ptr)
  result
}

///|
/// The pair-swap loop shared by `lower_rev_in_place` (plain `let mut`
/// array) and the view form: `elem_ptr_at` resolves a view-relative
/// index to the element's address (for the array form it is a direct
/// `element_ptr` on the array; for the view form it adds `start`).

///|
/// Base storage for an in-place sort / reverse: an `Array[T]`
/// `{ buf, len }` shell, a raw `FixedArray`/`ReadOnlyArray`
/// payload, or a `MutArrayView`'s backing range (indices are
/// view-relative for views; `view_element_ptr` adds the view's
/// `start`).
priv enum SortBase {
  SortArrayBase(&@IR.Value)
  SortRawBase(&@IR.Value)
  SortViewBase(&@IR.Value)
}

///|
fn Lowerer::sort_base_elem_ptr(
  self : Lowerer,
  base : SortBase,
  elem_ty : ResTy,
  index : &@IR.Value,
) -> &@IR.Value raise {
  match base {
    SortArrayBase(array_ptr) =>
      self.array_element_ptr(array_ptr, self.elem_type(elem_ty), index)
    SortRawBase(array_ptr) =>
      self.element_ptr(array_ptr, self.elem_type(elem_ty), index)
    SortViewBase(view_ptr) =>
      self.view_element_ptr(view_ptr, self.elem_type(elem_ty), index)
  }
}

///|
fn Lowerer::lower_rev_in_place_ptr(
  self : Lowerer,
  base : SortBase,
  length_value : &@IR.Value,
  elem_ty : ResTy,
) -> &@IR.Value? raise {
  let half = self.builder.createSDiv(
    length_value,
    (self.ctx.getConstInt32(2) : &@IR.Value),
  )
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("rev_in_place_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "rev_in_place_cond")
  let body_bb = self.add_block(func, "rev_in_place_body")
  let step_bb = self.add_block(func, "rev_in_place_step")
  let merge_bb = self.add_block(func, "rev_in_place_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = half
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let other_index = self.builder.createSub(
    self.builder.createSub(
      length_value,
      (self.ctx.getConstInt32(1) : &@IR.Value),
    ),
    index_value,
  )
  let first_ptr = self.sort_base_elem_ptr(base, elem_ty, index_value)
  let second_ptr = self.sort_base_elem_ptr(base, elem_ty, other_index)
  let first = self.builder.createLoad(self.elem_type(elem_ty), first_ptr)
  let second = self.builder.createLoad(self.elem_type(elem_ty), second_ptr)
  let _ = self.builder.createStore(second, first_ptr)
  let _ = self.builder.createStore(first, second_ptr)
  let body_end = self.builder.getInsertBlock()
  if body_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  None
}

///|
/// Lower `xs.copy()`: allocate a fresh `Array[T]` and copy every
/// element, incref'ing reference elements (the source keeps its own
/// references). The source's fresh owned reference is dropped at the
/// end. `copy` of an empty array yields an empty array.
fn Lowerer::lower_copy(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.copy()' target is not an Array",
      )
  }
  let array_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.copy()' target",
  )
  let length_value = self.array_len_value(array_ptr)
  let result_ptr = self.alloc_array_payload(elem_ty, length_value)
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("copy_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "copy_cond")
  let body_bb = self.add_block(func, "copy_body")
  let step_bb = self.add_block(func, "copy_step")
  let merge_bb = self.add_block(func, "copy_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let element = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.array_element_ptr(array_ptr, self.elem_type(elem_ty), index_value),
  )
  self.incref(elem_ty, element)
  let _ = self.builder.createStore(
    element,
    self.element_ptr(result_ptr, self.elem_type(elem_ty), index_value),
  )
  let body_end = self.builder.getInsertBlock()
  if body_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(target.ty, array_ptr)
  Some(self.make_array_shell(result_ptr, length_value))
}

///|
/// Copy `src_count` elements of `src_ptr` into `dst_ptr` starting at
/// `*offset_ptr`, advancing `*offset_ptr` by `src_count`. The caller
/// must have set `*offset_ptr` to the destination base. `index_ptr`
/// is reused as the source index and must be zeroed before the call.
/// Reference elements are incref'd.
fn Lowerer::concat_copy_pass(
  self : Lowerer,
  src_ptr : &@IR.Value,
  src_count : &@IR.Value,
  dst_ptr : &@IR.Value,
  elem_ty : ResTy,
  index_ptr : &@IR.Value,
  offset_ptr : &@IR.Value,
  tag : String,
) -> Unit raise {
  let func = self.builder.getInsertFunction()
  let cond_bb = self.add_block(func, tag + "_cond")
  let body_bb = self.add_block(func, tag + "_body")
  let step_bb = self.add_block(func, tag + "_step")
  let merge_bb = self.add_block(func, tag + "_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let cmp_lhs = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_rhs = src_count
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let element = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.array_element_ptr(src_ptr, self.elem_type(elem_ty), index_value),
  )
  self.incref(elem_ty, element)
  let offset = self.builder.createLoad(self.i32_ty, offset_ptr)
  let _ = self.builder.createStore(
    element,
    self.element_ptr(dst_ptr, self.elem_type(elem_ty), offset),
  )
  let _ = self.builder.createStore(
    self.builder.createAdd(offset, (self.ctx.getConstInt32(1) : &@IR.Value)),
    offset_ptr,
  )
  let body_end = self.builder.getInsertBlock()
  if body_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
}

///|
/// Lower `a.concat(b)`: allocate a fresh `Array[T]` of
/// `a.length() + b.length()` and copy `a`'s elements then `b`'s
/// (incref'ing reference elements; both sources keep their own
/// references). Both sources' fresh owned references are dropped at
/// the end. Either side may be empty.
fn Lowerer::lower_concat(
  self : Lowerer,
  target : TypedExpr,
  other : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.concat()' target is not an Array",
      )
  }
  let first_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.concat()' target",
  )
  let second_ptr = self.lower_as_value(
    other, env, mut_env, loops, "'.concat()' argument",
  )
  let first_len = self.array_len_value(first_ptr)
  let second_len = self.array_len_value(second_ptr)
  let total = self.builder.createAdd(first_len, second_len)
  let result_ptr = self.alloc_array_payload(elem_ty, total)
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("concat_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let offset_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("concat_offset"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    offset_ptr,
  )
  self.concat_copy_pass(
    first_ptr, first_len, result_ptr, elem_ty, index_ptr, offset_ptr, "concat_first",
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  self.concat_copy_pass(
    second_ptr, second_len, result_ptr, elem_ty, index_ptr, offset_ptr, "concat_second",
  )
  self.drop_value(target.ty, first_ptr)
  self.drop_value(other.ty, second_ptr)
  Some(self.make_array_shell(result_ptr, total))
}

///|
/// Lower `xs.contains_all(other)`: `true` iff every element of
/// `other` occurs in `xs` (multiplicity ignored). Both sources are
/// lowered once to fresh owned references held for the whole check;
/// the outer loop walks `other`, and for each needle a fresh inner
/// scan walks `xs` (mirroring `lower_array_contains`, including the
/// String `mb_string_range_equal` path). The first missing needle
/// jumps to a `miss` block that drops both references and yields
/// `false`; exhausting `other` yields `true`. Both sources may be
/// arrays or views.
fn Lowerer::lower_contains_all(
  self : Lowerer,
  target : TypedExpr,
  other : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResArray(elem)
    | ResFixedArray(elem)
    | ResUninitializedArray(elem)
    | ResArrayView(elem)
    | ResMutArrayView(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.contains_all()' target is not an Array, FixedArray, ArrayView or MutArrayView",
      )
  }
  let target_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.contains_all()' target",
  )
  let other_ptr = self.lower_as_value(
    other, env, mut_env, loops, "'.contains_all()' argument",
  )
  let target_len = match target.ty {
    ResArrayView(_) | ResMutArrayView(_) =>
      self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(target_ptr, 2, self.i32_ty),
      )
    ResArray(_) => self.array_len_value(target_ptr)
    _ => self.builder.createLoad(self.i32_ty, self.header_meta_ptr(target_ptr))
  }
  let other_len = match other.ty {
    ResArrayView(_) | ResMutArrayView(_) =>
      self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(other_ptr, 2, self.i32_ty),
      )
    ResArray(_) => self.array_len_value(other_ptr)
    _ => self.builder.createLoad(self.i32_ty, self.header_meta_ptr(other_ptr))
  }
  let func = self.builder.getInsertFunction()
  let outer_index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("contains_all_outer_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    outer_index_ptr,
  )
  let outer_cond_bb = self.add_block(func, "contains_all_outer_cond")
  let outer_body_bb = self.add_block(func, "contains_all_outer_body")
  let outer_step_bb = self.add_block(func, "contains_all_outer_step")
  let miss_bb = self.add_block(func, "contains_all_miss")
  let done_bb = self.add_block(func, "contains_all_done")
  let merge_bb = self.add_block(func, "contains_all_merge")
  let _ = self.builder.createBr(outer_cond_bb)
  self.builder.setInsertPoint(outer_cond_bb)
  let outer_lhs = self.builder.createLoad(self.i32_ty, outer_index_ptr)
  let outer_rhs = other_len
  let has_needle = self.builder.createICmpSLT(outer_lhs, outer_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(has_needle, outer_body_bb, done_bb)
  }
  let outer_cond_end = self.builder.getInsertBlock()
  self.builder.setInsertPoint(outer_body_bb)
  let needle_index = self.builder.createLoad(self.i32_ty, outer_index_ptr)
  let needle = match other.ty {
    ResArrayView(_) | ResMutArrayView(_) =>
      self.builder.createLoad(
        self.elem_type(elem_ty),
        self.view_element_ptr(other_ptr, self.elem_type(elem_ty), needle_index),
      )
    ResArray(_) =>
      self.builder.createLoad(
        self.elem_type(elem_ty),
        self.array_element_ptr(other_ptr, self.elem_type(elem_ty), needle_index),
      )
    _ =>
      self.builder.createLoad(
        self.elem_type(elem_ty),
        self.element_ptr(other_ptr, self.elem_type(elem_ty), needle_index),
      )
  }
  self.incref(elem_ty, needle)
  let inner_index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("contains_all_inner_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    inner_index_ptr,
  )
  let inner_cond_bb = self.add_block(func, "contains_all_inner_cond")
  let inner_body_bb = self.add_block(func, "contains_all_inner_body")
  let inner_found_bb = self.add_block(func, "contains_all_inner_found")
  let inner_step_bb = self.add_block(func, "contains_all_inner_step")
  let inner_miss_bb = self.add_block(func, "contains_all_inner_miss")
  let _ = self.builder.createBr(inner_cond_bb)
  self.builder.setInsertPoint(inner_cond_bb)
  let inner_lhs = self.builder.createLoad(self.i32_ty, inner_index_ptr)
  let inner_rhs = target_len
  let in_range = self.builder.createICmpSLT(inner_lhs, inner_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, inner_body_bb, inner_miss_bb)
  }
  self.builder.setInsertPoint(inner_body_bb)
  let inner_index = self.builder.createLoad(self.i32_ty, inner_index_ptr)
  let element = match target.ty {
    ResArrayView(_) | ResMutArrayView(_) =>
      self.builder.createLoad(
        self.elem_type(elem_ty),
        self.view_element_ptr(target_ptr, self.elem_type(elem_ty), inner_index),
      )
    ResArray(_) =>
      self.builder.createLoad(
        self.elem_type(elem_ty),
        self.array_element_ptr(target_ptr, self.elem_type(elem_ty), inner_index),
      )
    _ =>
      self.builder.createLoad(
        self.elem_type(elem_ty),
        self.element_ptr(target_ptr, self.elem_type(elem_ty), inner_index),
      )
  }
  let is_match = match elem_ty {
    ResInt
    | ResInt64
    | ResUInt
    | ResUInt64
    | ResInt16
    | ResUInt16
    | ResByte
    | ResChar => {
      let lhs = element
      let rhs = needle
      self.builder.createICmpEQ(lhs, rhs)
    }
    ResFloat | ResDouble => self.builder.createFCmpOEQ(element, needle)
    ResBool => self.builder.createICmpEQ(element, needle)
    ResString => {
      self.incref(ResString, element)
      self.incref(ResString, needle)
      self.call_runtime("mb_string_range_equal", [
        element,
        (self.ctx.getConstInt32(0) : &@IR.Value),
        needle,
        (self.ctx.getConstInt32(0) : &@IR.Value),
        self.builder.createLoad(self.i32_ty, self.header_meta_ptr(needle)),
      ])
    }
    _ =>
      raise FrontendError(
        "internal lowering error: '.contains_all()' element type \{res_name(elem_ty)}",
      )
  }
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(is_match, inner_found_bb, inner_step_bb)
  }
  self.builder.setInsertPoint(inner_found_bb)
  let found_end = self.builder.getInsertBlock()
  if found_end.getTerminator() is None {
    let _ = self.builder.createBr(outer_step_bb)
  }
  self.builder.setInsertPoint(inner_step_bb)
  let inner_next = self.builder.createLoad(self.i32_ty, inner_index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(inner_next, (self.ctx.getConstInt32(1) : &@IR.Value)),
    inner_index_ptr,
  )
  let inner_step_end = self.builder.getInsertBlock()
  if inner_step_end.getTerminator() is None {
    let _ = self.builder.createBr(inner_cond_bb)
  }
  self.builder.setInsertPoint(inner_miss_bb)
  let inner_miss_end = self.builder.getInsertBlock()
  if inner_miss_end.getTerminator() is None {
    let _ = self.builder.createBr(miss_bb)
  }
  self.builder.setInsertPoint(outer_step_bb)
  self.drop_value(elem_ty, needle)
  let outer_next = self.builder.createLoad(self.i32_ty, outer_index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(outer_next, (self.ctx.getConstInt32(1) : &@IR.Value)),
    outer_index_ptr,
  )
  let outer_step_end = self.builder.getInsertBlock()
  if outer_step_end.getTerminator() is None {
    let _ = self.builder.createBr(outer_cond_bb)
  }
  self.builder.setInsertPoint(miss_bb)
  self.drop_value(elem_ty, needle)
  self.drop_value(target.ty, target_ptr)
  self.drop_value(other.ty, other_ptr)
  let miss_end = self.builder.getInsertBlock()
  if miss_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  // The `true` path: every needle matched, so release both
  // references here (the `miss` path dropped its own above).
  self.builder.setInsertPoint(done_bb)
  self.drop_value(target.ty, target_ptr)
  self.drop_value(other.ty, other_ptr)
  let done_end = self.builder.getInsertBlock()
  if done_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.i1_ty,
    name=self.fresh_name("contains_all_result"),
  )
  let _ = result.addIncoming((self.ctx.getConstTrue() : &@IR.Value), done_end)
  let _ = result.addIncoming((self.ctx.getConstFalse() : &@IR.Value), miss_end)
  let _ = outer_cond_end
  Some((result : &@IR.Value))
}

///|
/// Lower `xs.sort()` (insertion sort with the built-in scalar
/// ordering).
fn Lowerer::lower_sort(
  self : Lowerer,
  name : String,
  elem_ty : ResTy,
  is_fixed : Bool,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  self.lower_insertion_sort(
    name,
    elem_ty,
    is_fixed,
    SortBuiltin,
    env,
    mut_env,
    loops,
    "sort",
  )
}

///|
/// Lower `xs.sort_by(cmp)` (insertion sort ordered by the
/// comparator): the same loop skeleton as `sort`, but the shift test
/// calls `cmp(key_now, prev)` in `inner_check_bb` and shifts when
/// the returned `Int` (core `Int32`) is negative.
fn Lowerer::lower_sort_by(
  self : Lowerer,
  name : String,
  elem_ty : ResTy,
  is_fixed : Bool,
  cmp : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  self.lower_insertion_sort(
    name,
    elem_ty,
    is_fixed,
    SortCmp(cmp),
    env,
    mut_env,
    loops,
    "sort_by",
  )
}

///|
/// Ordering source for `lower_insertion_sort`: the built-in scalar
/// ordering of `sort`, a comparator call for `sort_by`, or a key
/// extraction call for `sort_by_key`.
priv enum SortMode {
  /// Built-in scalar ordering on the elements themselves.
  SortBuiltin
  /// Comparator call returning `Int`; carries the checked expression.
  SortCmp(TypedExpr)
  /// Key function call returning an ordered-scalar key; carries the
  /// checked expression and the key type.
  SortKey(TypedExpr, ResTy)
}

///|
/// Lower `xs.sort_by_key(map)` (insertion sort ordered by the key
/// function): the same loop skeleton as `sort`/`sort_by`, but the
/// shift test calls `map(key_now)` and `map(prev)` once each in
/// `inner_check_bb` and shifts when the keys compare `<` in natural
/// order. Elements are unrestricted (structs/tuples included — their
/// payload moves are raw `ptr` loads/stores, like `rev_in_place`);
/// the key type is an ordered scalar, so keys need no refcounting.
fn Lowerer::lower_sort_by_key(
  self : Lowerer,
  name : String,
  elem_ty : ResTy,
  key_ty : ResTy,
  is_fixed : Bool,
  map : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  self.lower_insertion_sort(
    name,
    elem_ty,
    is_fixed,
    SortKey(map, key_ty),
    env,
    mut_env,
    loops,
    "sort_by_key",
  )
}

///|
/// Shared insertion-sort skeleton for `sort` (`mode == SortBuiltin`,
/// built-in scalar ordering), `sort_by` (`mode == SortCmp(cmp)`,
/// comparator call returning `Int`) and `sort_by_key`
/// (`mode == SortKey(map, key_ty)`, key function call returning an
/// ordered-scalar key). `verb` selects the IR block and alloca names
/// (`sort_*` / `sort_by_*` / `sort_by_key_*`). The comparator or key
/// function, when present, is materialized once before the loops and
/// dropped after them, like `.retain()`'s predicate; the call(s)
/// happen in `inner_check_bb`, before the shift decision. The
/// `incref` calls around the calls keep the call's ownership
/// contract intact (the callee consumes its arguments via its
/// parameter scope): no-ops for scalar elements, a real incref for
/// counted (struct/tuple) elements. The element payload
/// itself moves by raw load/store — the shift chain is a pure move
/// (each slot's old value is shifted right before being overwritten),
/// so no incref/decref is needed for the moves.
fn Lowerer::lower_insertion_sort(
  self : Lowerer,
  name : String,
  elem_ty : ResTy,
  is_fixed : Bool,
  mode : SortMode,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
  verb : String,
) -> &@IR.Value? raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.\{verb}()' on unbound mutable '\{name}'",
      )
  }
  let array_ptr = self.builder.createLoad(self.ptr_ty, slot)
  let (base, length_value) = if is_fixed {
    (
      SortRawBase(array_ptr),
      self.builder.createLoad(self.i32_ty, self.header_meta_ptr(array_ptr)),
    )
  } else {
    (SortArrayBase(array_ptr), self.array_len_value(array_ptr))
  }
  self.lower_insertion_sort_ptr(
    base, length_value, elem_ty, mode, env, mut_env, loops, verb,
  )
}

///|
/// Lower `v.sort()` / `v.sort_by(cmp)` / `v.sort_by_key(map)` on a
/// `MutArrayView[T]` receiver expression (e.g. `self.mut_view().sort()`):
/// evaluate the receiver to a fresh owned view reference, then run the
/// insertion-sort skeleton over the view's backing range through
/// `view_element_ptr` (which adds the view's `start`). The owned view
/// reference is dropped at the end.
fn Lowerer::lower_sort_view(
  self : Lowerer,
  receiver : TypedExpr,
  elem_ty : ResTy,
  mode : SortMode,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
  verb : String,
) -> &@IR.Value? raise {
  let view_ptr = self.lower_as_value(
    receiver,
    env,
    mut_env,
    loops,
    "'.\{verb}()' receiver",
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.view_field_ptr(view_ptr, 2, self.i32_ty),
  )
  let result = self.lower_insertion_sort_ptr(
    SortViewBase(view_ptr),
    length_value,
    elem_ty,
    mode,
    env,
    mut_env,
    loops,
    verb,
  )
  self.drop_value(receiver.ty, view_ptr)
  result
}

///|
fn Lowerer::lower_insertion_sort_ptr(
  self : Lowerer,
  base : SortBase,
  length_value : &@IR.Value,
  elem_ty : ResTy,
  mode : SortMode,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
  verb : String,
) -> &@IR.Value? raise {
  let closure_expr : TypedExpr? = match mode {
    SortCmp(cmp) | SortKey(cmp, _) => Some(cmp)
    SortBuiltin => None
  }
  let closure_ptr = match closure_expr {
    Some(cmp) =>
      Some(
        self.lower_as_value(cmp, env, mut_env, loops, "'.\{verb}()' function"),
      )
    None => None
  }
  let func = self.builder.getInsertFunction()
  let outer_index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name(verb + "_outer_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(1) : &@IR.Value),
    outer_index_ptr,
  )
  let tmp_ptr = self.builder.createAlloca(
    self.elem_type(elem_ty),
    name=self.fresh_name(verb + "_tmp"),
  )
  let inner_index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name(verb + "_inner_idx"),
  )
  let outer_cond_bb = self.add_block(func, verb + "_outer_cond")
  let outer_body_bb = self.add_block(func, verb + "_outer_body")
  let outer_step_bb = self.add_block(func, verb + "_outer_step")
  let merge_bb = self.add_block(func, verb + "_merge")
  let _ = self.builder.createBr(outer_cond_bb)
  self.builder.setInsertPoint(outer_cond_bb)
  let outer_lhs = self.builder.createLoad(self.i32_ty, outer_index_ptr)
  let outer_rhs = length_value
  let has_more = self.builder.createICmpSLT(outer_lhs, outer_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(has_more, outer_body_bb, merge_bb)
  }
  self.builder.setInsertPoint(outer_body_bb)
  let i_value = self.builder.createLoad(self.i32_ty, outer_index_ptr)
  let _ = self.builder.createStore(i_value, inner_index_ptr)
  let key = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.sort_base_elem_ptr(base, elem_ty, i_value),
  )
  let _ = self.builder.createStore(key, tmp_ptr)
  let inner_cond_bb = self.add_block(func, verb + "_inner_cond")
  let inner_check_bb = self.add_block(func, verb + "_inner_check")
  let inner_body_bb = self.add_block(func, verb + "_inner_body")
  let inner_done_bb = self.add_block(func, verb + "_inner_done")
  let _ = self.builder.createBr(inner_cond_bb)
  self.builder.setInsertPoint(inner_cond_bb)
  let j_value = self.builder.createLoad(self.i32_ty, inner_index_ptr)
  let j_lhs = j_value
  let j_rhs = (self.ctx.getConstInt32(0) : &@IR.Value)
  let j_positive = self.builder.createICmpSGT(j_lhs, j_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(j_positive, inner_check_bb, inner_done_bb)
  }
  self.builder.setInsertPoint(inner_check_bb)
  let prev_index = self.builder.createSub(
    j_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let prev = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.sort_base_elem_ptr(base, elem_ty, prev_index),
  )
  let key_now = self.builder.createLoad(self.elem_type(elem_ty), tmp_ptr)
  let should_shift = match mode {
    SortCmp(_) =>
      match closure_ptr {
        Some(closure_ptr) => {
          // The comparator takes ownership of both element copies and
          // drops them via its parameter scope; scalars need no
          // refcounting, so the incref is a no-op for the subset types.
          self.incref(elem_ty, key_now)
          self.incref(elem_ty, prev)
          let result = match
            self.call_closure_value_with(
              closure_ptr,
              [key_now, prev],
              [elem_ty, elem_ty],
              ResInt,
            ) {
            Some(value) => value
            None =>
              raise FrontendError(
                "internal lowering error: '.sort_by()' comparator produced no value",
              )
          }
          self.builder.createICmpSLT(
            result,
            (self.ctx.getConstInt32(0) : &@IR.Value),
          )
        }
        None =>
          raise FrontendError(
            "internal lowering error: '.sort_by()' comparator was not materialized",
          )
      }
    SortKey(_, key_ty) =>
      match closure_ptr {
        Some(closure_ptr) => {
          // Each key is computed exactly once per comparison: the
          // key function takes ownership of its element copy (dropped
          // via its parameter scope), so incref first — a no-op for
          // scalar elements, a real incref for counted ones. Keys
          // are ordered scalars, so they need no refcounting.
          self.incref(elem_ty, key_now)
          let now_key = match
            self.call_closure_value_with(
              closure_ptr,
              [key_now],
              [elem_ty],
              key_ty,
            ) {
            Some(value) => value
            None =>
              raise FrontendError(
                "internal lowering error: '.sort_by_key()' key function produced no value",
              )
          }
          self.incref(elem_ty, prev)
          let prev_key = match
            self.call_closure_value_with(closure_ptr, [prev], [elem_ty], key_ty) {
            Some(value) => value
            None =>
              raise FrontendError(
                "internal lowering error: '.sort_by_key()' key function produced no value",
              )
          }
          match key_ty {
            ResFloat | ResDouble =>
              self.builder.createFCmpOLT(now_key, prev_key)
            ResUInt | ResUInt64 | ResUInt16 | ResByte | ResChar =>
              self.builder.createICmpULT(now_key, prev_key)
            _ => self.builder.createICmpSLT(now_key, prev_key)
          }
        }
        None =>
          raise FrontendError(
            "internal lowering error: '.sort_by_key()' key function was not materialized",
          )
      }
    SortBuiltin =>
      match elem_ty {
        ResFloat | ResDouble => self.builder.createFCmpOLT(key_now, prev)
        ResUInt | ResUInt64 | ResUInt16 | ResByte | ResChar =>
          self.builder.createICmpULT(key_now, prev)
        _ => self.builder.createICmpSLT(key_now, prev)
      }
  }
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(
      should_shift, inner_body_bb, inner_done_bb,
    )
  }
  self.builder.setInsertPoint(inner_body_bb)
  let j_now = self.builder.createLoad(self.i32_ty, inner_index_ptr)
  let prev_index2 = self.builder.createSub(
    j_now,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let prev2 = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.sort_base_elem_ptr(base, elem_ty, prev_index2),
  )
  let _ = self.builder.createStore(
    prev2,
    self.sort_base_elem_ptr(base, elem_ty, j_now),
  )
  let _ = self.builder.createStore(
    self.builder.createSub(j_now, (self.ctx.getConstInt32(1) : &@IR.Value)),
    inner_index_ptr,
  )
  let body_end = self.builder.getInsertBlock()
  if body_end.getTerminator() is None {
    let _ = self.builder.createBr(inner_cond_bb)
  }
  self.builder.setInsertPoint(inner_done_bb)
  let j_final = self.builder.createLoad(self.i32_ty, inner_index_ptr)
  let key_final = self.builder.createLoad(self.elem_type(elem_ty), tmp_ptr)
  let _ = self.builder.createStore(
    key_final,
    self.sort_base_elem_ptr(base, elem_ty, j_final),
  )
  let done_end = self.builder.getInsertBlock()
  if done_end.getTerminator() is None {
    let _ = self.builder.createBr(outer_step_bb)
  }
  self.builder.setInsertPoint(outer_step_bb)
  let outer_next = self.builder.createLoad(self.i32_ty, outer_index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(outer_next, (self.ctx.getConstInt32(1) : &@IR.Value)),
    outer_index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(outer_cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  match closure_expr {
    Some(cmp) =>
      match closure_ptr {
        Some(closure_ptr) => self.drop_value(cmp.ty, closure_ptr)
        None => ()
      }
    None => ()
  }
  None
}

///|
/// Lower `s.contains(sub)`: a naive O(n·m) code-unit scan via the
/// runtime's `mb_string_range_equal`. An empty needle matches at
/// position 0 (core `StringView::contains` returns `true` for an
/// empty needle); a needle longer than the haystack never matches.
fn Lowerer::lower_string_contains(
  self : Lowerer,
  target : TypedExpr,
  sub : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let haystack = self.lower_as_value(
    target, env, mut_env, loops, "'.contains()' target",
  )
  let needle = self.lower_as_value(
    sub, env, mut_env, loops, "'.contains()' argument",
  )
  let haystack_len = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(haystack),
  )
  let needle_len = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(needle),
  )
  let last_start = self.builder.createSub(haystack_len, needle_len)
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("scontains_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "scontains_cond")
  let body_bb = self.add_block(func, "scontains_body")
  let found_bb = self.add_block(func, "scontains_found")
  let step_bb = self.add_block(func, "scontains_step")
  let miss_bb = self.add_block(func, "scontains_miss")
  let merge_bb = self.add_block(func, "scontains_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = last_start
  // `last_start < 0` (needle longer than haystack) skips straight to
  // the miss; the empty-needle case (needle_len == 0) matches at 0
  // via the range-equal call with length 0.
  let in_range = self.builder.createICmpSLE(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, miss_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let pos = self.builder.createLoad(self.i32_ty, index_ptr)
  // The range-equal runtime takes ownership of both operands and
  // decref's them after reading, so hand it fresh owned references.
  self.incref(ResString, haystack)
  self.incref(ResString, needle)
  let is_match = self.call_runtime("mb_string_range_equal", [
    haystack,
    pos,
    needle,
    (self.ctx.getConstInt32(0) : &@IR.Value),
    needle_len,
  ])
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(is_match, found_bb, step_bb)
  }
  self.builder.setInsertPoint(found_bb)
  let found_end = self.builder.getInsertBlock()
  if found_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(miss_bb)
  let miss_end = self.builder.getInsertBlock()
  if miss_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.i1_ty,
    name=self.fresh_name("scontains_result"),
  )
  let _ = result.addIncoming((self.ctx.getConstTrue() : &@IR.Value), found_end)
  let _ = result.addIncoming((self.ctx.getConstFalse() : &@IR.Value), miss_end)
  self.drop_value(sub.ty, needle)
  self.drop_value(target.ty, haystack)
  Some((result : &@IR.Value))
}

///|
/// Lower `s.substring(start, end?)`: copy `s[start..end]` code units
/// into a fresh String (`end` defaults to the length). Out-of-bounds
/// indices trap via `mb_abort`, matching core's `guard!`. Offsets
/// count UTF-16 code units (the runtime's `meta`), exactly like
/// `String::length`.
fn Lowerer::lower_substring(
  self : Lowerer,
  target : TypedExpr,
  start : TypedExpr,
  end_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let source = self.lower_as_value(
    target, env, mut_env, loops, "'.substring()' target",
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(source),
  )
  let start_value = self.lower_as_value(
    start, env, mut_env, loops, "'.substring()' start",
  )
  let end_value = match end_opt {
    Some(end_expr) =>
      self.lower_as_value(end_expr, env, mut_env, loops, "'.substring()' end")
    None => length_value
  }
  let count = self.builder.createSub(end_value, start_value)
  let start_lhs = start_value
  let start_rhs = (self.ctx.getConstInt32(0) : &@IR.Value)
  let start_ok = self.builder.createICmpSGE(start_lhs, start_rhs)
  let end_lhs = end_value
  let end_rhs = length_value
  let range_ok = self.builder.createAnd(
    start_ok,
    self.builder.createAnd(
      self.builder.createICmpSLE(start_lhs, end_lhs),
      self.builder.createICmpSLE(end_lhs, end_rhs),
    ),
  )
  let func = self.builder.getInsertFunction()
  let ok_bb = self.add_block(func, "substring_ok")
  let trap_bb = self.add_block(func, "substring_trap")
  let entry_block = self.builder.getInsertBlock()
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(range_ok, ok_bb, trap_bb)
  }
  self.builder.setInsertPoint(trap_bb)
  self.trap_ret()
  self.builder.setInsertPoint(ok_bb)
  let result = self.call_runtime_ptr("mb_string_substring", [
    source, start_value, count,
  ])
  // The runtime takes ownership of `source` and returns a fresh
  // owned String.
  Some(result)
}

///|
/// Lower `s.find(sub)` / `s.index_of(sub)` (core `String::find`):
/// the first UTF-16 code-unit offset, or `None` when the needle is
/// absent. The runtime search reports -1 for "not found" (an empty
/// needle matches at 0); the result is an `Option[Int]` enum object
/// (tag 0 = `Some`, tag 1 = `None`, mirroring `lower_get`).
fn Lowerer::lower_string_find(
  self : Lowerer,
  target : TypedExpr,
  sub : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let haystack = self.lower_as_value(
    target, env, mut_env, loops, "'.find()' target",
  )
  let needle = self.lower_as_value(
    sub, env, mut_env, loops, "'.find()' argument",
  )
  let index_value = self.call_runtime("mb_string_index_of", [haystack, needle])
  // The runtime takes ownership of both operands and returns a
  // plain i32 offset (-1 when absent).
  let instance_name = expr_option_instance(ResInt)
  let payload_ty = self.variant_payload_type([TyInt])
  let size = self.ctx.getConstInt32(
    self.builder
    .getInsertFunction()
    .getModule()
    .getDataLayout()
    .getTypeAllocSize((payload_ty : &@IR.Type)),
  )
  let func = self.builder.getInsertFunction()
  let some_bb = self.add_block(func, "string_find_some")
  let none_bb = self.add_block(func, "string_find_none")
  let merge_bb = self.add_block(func, "string_find_merge")
  let entry_block = self.builder.getInsertBlock()
  let found = self.builder.createICmpSGE(
    index_value,
    (self.ctx.getConstInt32(0) : &@IR.Value),
  )
  if entry_block.getTerminator() is None {
    let _ = self.builder.createCondBr(found, some_bb, none_bb)
  }
  self.builder.setInsertPoint(some_bb)
  let some_ptr = self.call_runtime_ptr("mb_regular_make_raw_tagged", [
    (
      self.ctx.getConstInt32(self.layout_variant_offset(instance_name, 0)) :
      &@IR.Value),
    (self.ctx.getConstInt32(0) : &@IR.Value),
    size,
  ])
  let _ = self.builder.createStore(
    index_value,
    self.struct_field_ptr(some_ptr, payload_ty, 0),
  )
  let some_end = self.builder.getInsertBlock()
  if some_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(none_bb)
  let none_payload = self.variant_payload_type([])
  let none_ptr = self.call_runtime_ptr("mb_regular_make_raw_tagged", [
    (
      self.ctx.getConstInt32(self.layout_variant_offset(instance_name, 1)) :
      &@IR.Value),
    (self.ctx.getConstInt32(1) : &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((none_payload : &@IR.Type)),
    ),
  ])
  let none_end = self.builder.getInsertBlock()
  if none_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.ptr_ty,
    name=self.fresh_name("string_find_result"),
  )
  let _ = result.addIncoming(some_ptr, some_end)
  let _ = result.addIncoming(none_ptr, none_end)
  Some((result : &@IR.Value))
}

///|
/// Lower `s.split(sep)` (core `String::split`): collect the
/// separator-delimited pieces into a fresh `Array[String]` via the
/// runtime's `mb_string_split`. The runtime takes ownership of both
/// operands and returns a fresh owned REF_ARRAY.
fn Lowerer::lower_string_split(
  self : Lowerer,
  target : TypedExpr,
  sep : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let source = self.lower_as_value(
    target, env, mut_env, loops, "'.split()' target",
  )
  let separator = self.lower_as_value(
    sep, env, mut_env, loops, "'.split()' argument",
  )
  let count_slot = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("string_split_count"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    count_slot,
  )
  let result = self.call_runtime_ptr("mb_string_split", [
    source, separator, count_slot,
  ])
  Some(
    self.make_array_shell(
      result,
      self.builder.createLoad(self.i32_ty, count_slot),
    ),
  )
}

///|
/// Lower `s.trim(chars~?)` (core `String::trim`): a fresh `String`
/// with leading/trailing `chars` code units removed. `chars` defaults
/// to `"\t\n\r "` (code units 9, 10, 13, 32); a supplied `chars` is
/// used verbatim, and the runtime takes ownership of both operands.
fn Lowerer::lower_string_trim(
  self : Lowerer,
  target : TypedExpr,
  chars_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let source = self.lower_as_value(
    target, env, mut_env, loops, "'.trim()' target",
  )
  let (chars_value, chars_len) = match chars_opt {
    Some(chars_expr) => {
      let chars = self.lower_as_value(
        chars_expr, env, mut_env, loops, "'.trim()' 'chars~' argument",
      )
      (chars, self.builder.createLoad(self.i32_ty, self.header_meta_ptr(chars)))
    }
    None => {
      let chars_ptr = self.call_runtime_ptr("moonbit_make_string_raw", [
        (self.ctx.getConstInt32(4) : &@IR.Value),
      ])
      let i16_as_type = (self.i16_ty : &@IR.Type)
      for i, unit in [9, 10, 13, 32] {
        let _ = self.builder.createStore(
          (self.ctx.getConstInt16(Int16::from_int(unit)) : &@IR.Value),
          self.element_ptr(
            chars_ptr,
            i16_as_type,
            (self.ctx.getConstInt32(i) : &@IR.Value),
          ),
        )
      }
      (chars_ptr, (self.ctx.getConstInt32(4) : &@IR.Value))
    }
  }
  let result = self.call_runtime_ptr("mb_string_trim", [
    source, chars_value, chars_len,
  ])
  Some(result)
}

///|
/// Lower `s.to_lower()` / `s.to_upper()` (core ASCII-only case fold):
/// a fresh `String` with 'A'..'Z' lowered or 'a'..'z' raised, every
/// other code unit copied verbatim. The runtime takes ownership of
/// the source reference.
fn Lowerer::lower_string_case(
  self : Lowerer,
  target : TypedExpr,
  to_lower : Bool,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let source = self.lower_as_value(
    target, env, mut_env, loops, "'.to_lower()' / '.to_upper()' target",
  )
  let result = self.call_runtime_ptr("mb_string_case_fold", [
    source,
    (self.ctx.getConstInt32(if to_lower { 1 } else { 0 }) : &@IR.Value),
  ])
  Some(result)
}

///|
fn Lowerer::lower_push(
  self : Lowerer,
  name : String,
  value : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.push()' on unbound mutable '\{name}'",
      )
  }
  // Typecheck guaranteed `value.ty` is the binding's element type.
  // The `Array[T]` binding is a `{ buf, len }` shell: push updates
  // the shell's `buf`/`len` in place (copy-on-write when the
  // backing payload is shared), so aliases of the binding observe
  // the push and the binding slot itself never changes.
  let elem_ty = value.ty
  let current = self.builder.createLoad(self.ptr_ty, slot)
  let value_value = self.lower_as_value(
    value, env, mut_env, loops, "'.push()' value",
  )
  match elem_ty {
    ResStruct(name) => {
      // Kind-3 inline storage: copy the struct payload field by
      // field into a stack slot (counted fields transfer their
      // references to the slot copy), push the slot, then drop
      // the source struct object.
      let payload_ty = self.struct_payload_type(name)
      let value_slot = self.builder.createAlloca((payload_ty : &@IR.Type))
      let fields = match self.struct_fields.get(name) {
        Some(fields) => fields
        None =>
          raise FrontendError(
            "internal lowering error: unknown struct '\{name}'",
          )
      }
      let mut field_index = 0
      for field in fields {
        let field_res = self.res_of_decl_ty(field.ty)
        let _ = self.builder.createStore(
          self.builder.createLoad(
            self.value_type(field_res),
            self.struct_field_ptr(value_value, payload_ty, field_index),
          ),
          self.struct_field_ptr(value_slot, payload_ty, field_index),
        )
        field_index = field_index + 1
      }
      let _ = self.call_runtime("mb_array_push_inplace", [
        current,
        (value_slot : &@IR.Value),
        (self.ctx.getConstInt32(3) : &@IR.Value),
        (
          self.ctx.getConstInt32(
            self.builder
            .getInsertFunction()
            .getModule()
            .getDataLayout()
            .getTypeAllocSize((payload_ty : &@IR.Type)),
          ) : &@IR.Value),
      ])
      self.drop_value(ResStruct(name), value_value)
      None
    }
    _ => {
      let (elem_kind, elem_size, stored) = match elem_ty {
        ResInt | ResUInt | ResInt16 | ResUInt16 | ResByte | ResChar =>
          (1, 4, self.normalize_int16(value_value, elem_ty))
        ResInt64 | ResUInt64 => (1, 8, value_value)
        ResFloat => (1, 4, value_value)
        ResDouble => (1, 8, value_value)
        ResBool => (1, 1, self.builder.createZExt(value_value, self.i32_ty))
        ResString
        | ResArray(_)
        | ResFixedArray(_)
        | ResUninitializedArray(_)
        | ResArrayView(_)
        | ResMutArrayView(_)
        | ResBytesView
        | ResEnum(_)
        | ResTuple(_)
        | ResFn(_, _) => (2, 8, value_value)
        _ =>
          raise FrontendError(
            "internal lowering error: '.push()' element type \{res_name(elem_ty)}",
          )
      }
      let value_slot = self.builder.createAlloca(self.value_type(elem_ty))
      let _ = self.builder.createStore(stored, value_slot)
      let _ = self.call_runtime("mb_array_push_inplace", [
        current,
        (value_slot : &@IR.Value),
        (self.ctx.getConstInt32(elem_kind) : &@IR.Value),
        (self.ctx.getConstInt32(elem_size) : &@IR.Value),
      ])
      None
    }
  }
}

///|
/// Lower `xs.append(other)` for a `let mut` array `xs`. Like
/// `lower_push`, the runtime allocates a fresh combined array,
/// taking ownership of both loaded/owned references.
fn Lowerer::lower_append(
  self : Lowerer,
  name : String,
  other : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.append()' on unbound mutable '\{name}'",
      )
  }
  let elem_ty = match other.ty {
    ResArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.append()' argument is not an Array",
      )
  }
  let current = self.builder.createLoad(self.ptr_ty, slot)
  let other_value = self.lower_as_value(
    other, env, mut_env, loops, "'.append()' argument",
  )
  // The receiver is a `{ buf, len }` shell: `mb_array_append_inplace`
  // copies the argument's elements into the receiver's backing
  // payload and updates the shell in place, so aliases observe the
  // append and the slot itself never changes.
  let (elem_kind, elem_size) = match elem_ty {
    ResInt | ResUInt | ResInt16 | ResUInt16 | ResByte | ResChar => (1, 4)
    ResInt64 | ResUInt64 => (1, 8)
    ResFloat => (1, 4)
    ResDouble => (1, 8)
    ResBool => (1, 1)
    ResStruct(name) =>
      (
        3,
        self.builder
        .getInsertFunction()
        .getModule()
        .getDataLayout()
        .getTypeAllocSize((self.struct_payload_type(name) : &@IR.Type)),
      )
    ResString
    | ResArray(_)
    | ResFixedArray(_)
    | ResUninitializedArray(_)
    | ResArrayView(_)
    | ResMutArrayView(_)
    | ResBytesView
    | ResEnum(_)
    | ResTuple(_)
    | ResFn(_, _) => (2, 8)
    _ =>
      raise FrontendError(
        "internal lowering error: '.append()' element type \{res_name(elem_ty)}",
      )
  }
  let _ = self.call_runtime("mb_array_append_inplace", [
    current,
    other_value,
    (self.ctx.getConstInt32(elem_kind) : &@IR.Value),
    (self.ctx.getConstInt32(elem_size) : &@IR.Value),
  ])
  None
}

///|
/// Lower `xs.map(f)` by iterating the source array and invoking the
/// closure `f` on each element (fresh owned reference per call, as
/// `call_closure_value` expects). The result array is allocated up
/// front with the source length and filled in place; reference
/// results transfer ownership into the result array.
fn Lowerer::lower_map(
  self : Lowerer,
  target : TypedExpr,
  fun : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let (src_elem_ty, ret_ty) = match fun.ty {
    ResFn(params, ret) => (params[0], ret)
    _ =>
      raise FrontendError(
        "internal lowering error: '.map()' function is not a function value",
      )
  }
  let _ = src_elem_ty
  let array_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.map()' target",
  )
  let length_value = self.array_len_value(array_ptr)
  let closure_ptr = self.lower_as_value(
    fun, env, mut_env, loops, "'.map()' function",
  )
  let func = self.builder.getInsertFunction()
  let result_ptr = match ret_ty {
    ResInt64 | ResUInt64 =>
      self.call_runtime_ptr("moonbit_make_int64_array_raw", [length_value])
    ResFloat =>
      self.call_runtime_ptr("moonbit_make_float_array_raw", [length_value])
    ResDouble =>
      self.call_runtime_ptr("moonbit_make_double_array_raw", [length_value])
    _ =>
      if is_ref_elem(ret_ty) {
        self.call_runtime_ptr("moonbit_make_ref_array_raw", [length_value])
      } else {
        self.call_runtime_ptr("moonbit_make_int32_array_raw", [length_value])
      }
  }
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("map_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "map_cond")
  let body_bb = self.add_block(func, "map_body")
  let step_bb = self.add_block(func, "map_step")
  let merge_bb = self.add_block(func, "map_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let src_elem_ty_ = match target.ty {
    ResArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.map()' target is not an Array",
      )
  }
  let elem_ptr = self.array_element_ptr(
    array_ptr,
    self.elem_type(src_elem_ty_),
    index_value,
  )
  let element = self.builder.createLoad(self.elem_type(src_elem_ty_), elem_ptr)
  // Each iteration hands `f` a fresh owned reference to the element.
  self.incref(src_elem_ty_, element)
  let result_value = match
    self.call_closure_value_with(closure_ptr, [element], [src_elem_ty_], ret_ty) {
    Some(value) => value
    None =>
      raise FrontendError(
        "internal lowering error: '.map()' function produced no value",
      )
  }
  let result_elem_ptr = self.element_ptr(
    result_ptr,
    self.elem_type(ret_ty),
    index_value,
  )
  let _ = self.builder.createStore(
    self.normalize_int16(result_value, ret_ty),
    result_elem_ptr,
  )
  let body_end = self.builder.getInsertBlock()
  if body_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  // The `.map()` function literal took a fresh owned reference
  // (`lower_as_value` above); release it once the loop is done.
  self.drop_value(fun.ty, closure_ptr)
  self.drop_value(target.ty, array_ptr)
  Some(self.make_array_shell(result_ptr, length_value))
}

///|
/// Lower `xs.filter(f)` by iterating the source array, invoking the
/// predicate closure, and appending kept elements into a growable
/// result. The result array is grown one element at a time with the
/// push runtime helpers so the length bookkeeping stays in C.
fn Lowerer::lower_filter(
  self : Lowerer,
  target : TypedExpr,
  fun : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResArray(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.filter()' target is not an Array",
      )
  }
  let array_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.filter()' target",
  )
  let length_value = self.array_len_value(array_ptr)
  let closure_ptr = self.lower_as_value(
    fun, env, mut_env, loops, "'.filter()' predicate",
  )
  let func = self.builder.getInsertFunction()
  // Start from an empty array of the right kind; the push helpers
  // allocate a fresh (one-element) object on the first kept element.
  let result_ptr = match elem_ty {
    ResInt64 | ResUInt64 =>
      self.call_runtime_ptr("moonbit_make_int64_array_raw", [
        (self.ctx.getConstInt32(0) : &@IR.Value),
      ])
    ResFloat =>
      self.call_runtime_ptr("moonbit_make_float_array_raw", [
        (self.ctx.getConstInt32(0) : &@IR.Value),
      ])
    ResDouble =>
      self.call_runtime_ptr("moonbit_make_double_array_raw", [
        (self.ctx.getConstInt32(0) : &@IR.Value),
      ])
    _ =>
      if is_ref_elem(elem_ty) {
        self.call_runtime_ptr("moonbit_make_ref_array_raw", [
          (self.ctx.getConstInt32(0) : &@IR.Value),
        ])
      } else {
        self.call_runtime_ptr("moonbit_make_int32_array_raw", [
          (self.ctx.getConstInt32(0) : &@IR.Value),
        ])
      }
  }
  let result_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("filter_result"),
  )
  let _ = self.builder.createStore(result_ptr, result_slot)
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("filter_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "filter_cond")
  let body_bb = self.add_block(func, "filter_body")
  let kept_bb = self.add_block(func, "filter_kept")
  let step_bb = self.add_block(func, "filter_step")
  let merge_bb = self.add_block(func, "filter_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let elem_ptr = self.array_element_ptr(
    array_ptr,
    self.elem_type(elem_ty),
    index_value,
  )
  let element = self.builder.createLoad(self.elem_type(elem_ty), elem_ptr)
  self.incref(elem_ty, element)
  let keep = match
    self.call_closure_value_with(closure_ptr, [element], [elem_ty], ResBool) {
    Some(value) => value
    None =>
      raise FrontendError(
        "internal lowering error: '.filter()' predicate produced no value",
      )
  }
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(keep, kept_bb, step_bb)
  }
  self.builder.setInsertPoint(kept_bb)
  // The predicate closure consumed (and dropped) its parameter
  // reference, so the kept element needs a fresh reference for the
  // result array.
  self.incref(elem_ty, element)
  let current_result = self.builder.createLoad(self.ptr_ty, result_slot)
  let new_result = match elem_ty {
    ResInt =>
      self.call_runtime_ptr("mb_array_push_int", [current_result, element])
    ResBool => {
      let int_value = self.builder.createZExt(element, self.i32_ty)
      self.call_runtime_ptr("mb_array_push_bool", [current_result, int_value])
    }
    ResString
    | ResArray(_)
    | ResFixedArray(_)
    | ResUninitializedArray(_)
    | ResArrayView(_)
    | ResMutArrayView(_)
    | ResBytesView
    | ResStruct(_)
    | ResEnum(_)
    | ResTuple(_)
    | ResFn(_, _) =>
      self.call_runtime_ptr("mb_array_push_ref", [current_result, element])
    _ =>
      raise FrontendError(
        "internal lowering error: '.filter()' element type \{res_name(elem_ty)}",
      )
  }
  let _ = self.builder.createStore(new_result, result_slot)
  let kept_end = self.builder.getInsertBlock()
  if kept_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  // The `.filter()` predicate took a fresh owned reference
  // (`lower_as_value` above); release it once the loop is done.
  self.drop_value(fun.ty, closure_ptr)
  self.drop_value(target.ty, array_ptr)
  let result_len = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(self.builder.createLoad(self.ptr_ty, result_slot)),
  )
  Some(
    self.make_array_shell(
      self.builder.createLoad(self.ptr_ty, result_slot),
      result_len,
    ),
  )
}

///|
/// Current object pointer of a `let mut` container binding: a load
/// of the alloca slot (the binding keeps its own reference; this
/// load is a borrow, not a fresh owned reference).
fn Lowerer::container_slot_value(
  self : Lowerer,
  name : String,
  mut_env : Map[String, &@IR.Value],
  context : String,
) -> &@IR.Value raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: \{context} on unbound mutable '\{name}'",
      )
  }
  self.builder.createLoad(self.ptr_ty, slot)
}

///|
/// `Iter` source state, built once by `setup_iter_source` and driven
/// by `iter_pull_source`. `len` is the array length cached at setup.
priv enum IterSource {
  /// Owned array reference (from `TEIter` / `TEIterRev` on an
  /// `Array`): released by the drain. `reverse` walks the payload
  /// from `len - 1 - idx` (ascending `idx`, like `IterView`).
  IterArray(&@IR.Value, &@IR.Value, &@IR.Value, Bool)
  /// Borrowed child array (`HashSet::iter`, `HashMap::keys`,
  /// `HashMap::values`): the container owns the array, so the drain
  /// releases nothing for the array itself. `owner` is the fresh
  /// container reference taken for the drain (`None` when the
  /// container is a `let mut` slot the caller keeps alive); the
  /// drain releases it in `iter_cleanup`, keeping the child array
  /// alive for the whole pull loop.
  IterArrayBorrowed(&@IR.Value, &@IR.Value, &@IR.Value, ResTy?, &@IR.Value?)
  /// `HashMap::iter`: walk the parallel key/value arrays together
  /// (both borrowed from the map in its `let mut` slot, which the
  /// caller keeps alive, so no owner reference is taken).
  IterPair(&@IR.Value, &@IR.Value, &@IR.Value, &@IR.Value)
  IterRange(&@IR.Value, &@IR.Value, Bool, Bool, ResTy)
  /// Owned String reference (from `TEIter` on a String): released
  /// by the drain. `len_value` is the UTF-16 code-unit length cached
  /// at setup; `idx_slot` walks code units, advancing by 2 when a
  /// surrogate pair is merged into one `Char`.
  IterString(&@IR.Value, &@IR.Value, &@IR.Value)
  /// Owned view reference (from `TEIter` on an `ArrayView` /
  /// `MutArrayView` or `TEIterRev`): released by the drain via
  /// `drop_value(view_ty, ...)` (a plain `moonbit_decref`), which
  /// decref's the view's `buf` reference, so the backing array stays alive
  /// for the whole pull loop. Both view layouts are the same
  /// `{ buf, start, length }`, so `buf_ptr` (view field 0) and
  /// `start` / `len_value` (view fields 1 and 2, cached at setup)
  /// load identically. `idx_slot` counts up from 0; the backing
  /// index is `start + idx` forward or `start + (len - 1 - idx)`
  /// when `reverse` is set, so `idx` needs no separate reverse
  /// decrement.
  IterView(
    &@IR.Value,
    &@IR.Value,
    &@IR.Value,
    &@IR.Value,
    &@IR.Value,
    Bool,
    ResTy,
  )
  /// `v.code_unit_iter()` (core `StringView::code_unit_iter`):
  /// walk the view's UTF-16 code units. `view_ptr` is the owned
  /// StringView reference (released by the drain via
  /// `drop_value(ResStringView, ...)`); `str_ptr` is the backing
  /// string cached from view field 0, `start` / `len_value` the
  /// view fields 1 and 2. `idx_slot` counts up from 0; each pull
  /// reads `str_ptr[start + idx]` as an `i16` and zero-extends it
  /// to the `UInt16` `i32` container, like `StringView::unsafe_get`.
  IterStringView(&@IR.Value, &@IR.Value, &@IR.Value, &@IR.Value, &@IR.Value)
  /// `xs.iter2()` on an owned `Array[T]` / `FixedArray[T]` /
  /// `Bytes`: released by the drain via `drop_value(base_ty, ...)`
  /// (`ResArray` / `ResFixedArray` / `ResBytes` — all drop through
  /// `moonbit_decref`; the exact receiver type matters for the
  /// header scan). `base_ptr` is
  /// the payload pointer (header `meta` holds the length);
  /// `elem_ty` is the element type (`ResByte` for `Bytes`, whose
  /// payload is `i8` and is zero-extended to the `Byte` `i32`
  /// container). `idx_slot` counts up from 0 and doubles as the
  /// pair's index field.
  IterIndexed(&@IR.Value, &@IR.Value, &@IR.Value, ResTy, ResTy)
  /// `v.iter2()` on an `ArrayView[T]` / `MutArrayView[T]` /
  /// `BytesView`: released by the drain via `drop_value(view_ty,
  /// ...)` (a plain `moonbit_decref`) and decref's the view's
  /// `buf` reference, so the backing payload stays alive
  /// for the whole pull loop. All three view layouts are the same
  /// `{ buf, start, length }`, so `buf_ptr` (view field 0) and
  /// `start` / `len_value` (view fields 1 and 2, cached at setup)
  /// load identically. `idx_slot` counts up from 0 relative to the
  /// window; the backing index is `start + idx`. `elem_ty` is the
  /// element type (`ResByte` for `BytesView`).
  IterIndexedView(
    &@IR.Value,
    &@IR.Value,
    &@IR.Value,
    &@IR.Value,
    &@IR.Value,
    ResTy,
    ResTy,
  )
}

///|
/// Build the iterator state for a chain root (`TEIter` or
/// `TERange`), evaluating the source expression (array / bounds)
/// exactly once. Returns the state and the element type.
fn Lowerer::setup_iter_source(
  self : Lowerer,
  source : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> (IterSource, ResTy) raise {
  match source.kind {
    TEIter(target) => {
      let elem_ty = match source.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '.iter()' chain root is not an Iter",
          )
      }
      let array_ptr = self.lower_as_value(
        target, env, mut_env, loops, "'.iter()' target",
      )
      let is_array_shell = match target.ty {
        ResArray(_) => true
        _ => false
      }
      let len_value = if is_array_shell {
        self.array_len_value(array_ptr)
      } else {
        self.builder.createLoad(self.i32_ty, self.header_meta_ptr(array_ptr))
      }
      let idx_slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_idx"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        idx_slot,
      )
      // `String::iter` (core `builtin/string.mbt`): the element is a
      // `Char` (Unicode code point), not a UTF-16 code unit; the
      // drain merges surrogate pairs (see `iter_pull_source`). The
      // receiver type decides, not the element type (`Array[Char]`
      // also yields `Char` but walks one code unit per element).
      // `ArrayView::iter` (core `builtin/arrayview.mbt`) /
      // `MutArrayView::iter` (core `builtin/mutarrayview.mbt`): walk
      // the view's `buf[start..start+length]`; `start` and `length`
      // come from view fields 1 and 2, and the fresh view reference
      // is dropped by the drain (`iter_cursor_cleanup`) via the
      // view's own type.
      match target.ty {
        ResString => (IterString(array_ptr, len_value, idx_slot), elem_ty)
        ResArrayView(_) | ResMutArrayView(_) => {
          let buf_ptr = self.builder.createLoad(
            self.ptr_ty,
            self.view_field_ptr(array_ptr, 0, self.ptr_ty),
          )
          let start = self.builder.createLoad(
            self.i32_ty,
            self.view_field_ptr(array_ptr, 1, self.i32_ty),
          )
          let view_len = self.builder.createLoad(
            self.i32_ty,
            self.view_field_ptr(array_ptr, 2, self.i32_ty),
          )
          (
            IterView(
              array_ptr,
              buf_ptr,
              start,
              view_len,
              idx_slot,
              false,
              target.ty,
            ),
            elem_ty,
          )
        }
        ResArray(_) =>
          // The shell's `buf` payload is the backing array; the
          // shell itself is dropped by the drain via `ResArray`.
          (
            IterArray(self.array_buf_ptr(array_ptr), len_value, idx_slot, false),
            elem_ty,
          )
        _ => (IterArray(array_ptr, len_value, idx_slot, false), elem_ty)
      }
    }
    TEIterRev(target) => {
      // `ArrayView::rev_iter` (core `builtin/arrayview.mbt`) /
      // `MutArrayView::rev_iter` (core `builtin/mutarrayview.mbt`)
      // / `BytesView::rev_iter` (core `builtin/bytesview.mbt`):
      // the same `IterView` source as `ArrayView::iter`, walked in
      // reverse (`reverse=true` in `iter_pull_source`); `Array`
      // walks its payload in reverse through `IterArray`.
      let elem_ty = match source.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '.rev_iter()' chain root is not an Iter",
          )
      }
      match target.ty {
        ResArray(_) => {
          let array_ptr = self.lower_as_value(
            target, env, mut_env, loops, "'.rev_iter()' target",
          )
          let len_value = self.array_len_value(array_ptr)
          let idx_slot = self.builder.createAlloca(
            self.i32_ty,
            name=self.fresh_name("iter_idx"),
          )
          let _ = self.builder.createStore(
            (self.ctx.getConstInt32(0) : &@IR.Value),
            idx_slot,
          )
          (
            IterArray(self.array_buf_ptr(array_ptr), len_value, idx_slot, true),
            elem_ty,
          )
        }
        _ => {
          let view_ptr = self.lower_as_value(
            target, env, mut_env, loops, "'.rev_iter()' target",
          )
          let buf_ptr = self.builder.createLoad(
            self.ptr_ty,
            self.view_field_ptr(view_ptr, 0, self.ptr_ty),
          )
          let start = self.builder.createLoad(
            self.i32_ty,
            self.view_field_ptr(view_ptr, 1, self.i32_ty),
          )
          let view_len = self.builder.createLoad(
            self.i32_ty,
            self.view_field_ptr(view_ptr, 2, self.i32_ty),
          )
          let idx_slot = self.builder.createAlloca(
            self.i32_ty,
            name=self.fresh_name("iter_idx"),
          )
          let _ = self.builder.createStore(
            (self.ctx.getConstInt32(0) : &@IR.Value),
            idx_slot,
          )
          (
            IterView(
              view_ptr,
              buf_ptr,
              start,
              view_len,
              idx_slot,
              true,
              target.ty,
            ),
            elem_ty,
          )
        }
      }
    }
    TEStringViewIter(target) => {
      // `StringView::code_unit_iter`: lazy `Iter[UInt16]` over the
      // view's UTF-16 code units; the view fields are cached at
      // setup and each pull reads `buf[start + idx]` as an `i16`.
      let view_ptr = self.lower_as_value(
        target, env, mut_env, loops, "'.code_unit_iter()' target",
      )
      let str_ptr = self.builder.createLoad(
        self.ptr_ty,
        self.view_field_ptr(view_ptr, 0, self.ptr_ty),
      )
      let start = self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(view_ptr, 1, self.i32_ty),
      )
      let view_len = self.builder.createLoad(
        self.i32_ty,
        self.view_field_ptr(view_ptr, 2, self.i32_ty),
      )
      let idx_slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_idx"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        idx_slot,
      )
      (IterStringView(view_ptr, str_ptr, start, view_len, idx_slot), ResUInt16)
    }
    TEIter2(target) => {
      // `xs.iter2()` (core `Array::iter2` / `ArrayView::iter2` /
      // `MutArrayView::iter2` / `Bytes::iter2` / `BytesView::iter2`
      // / `FixedArray::iter2`): lazy `Iter[(Int32, T)]` yielding the
      // window-relative index (0-based) with each element. The
      // receiver type decides the source shape: owned
      // `Array`/`FixedArray`/`Bytes` read their length from the
      // header `meta` and are dropped by the drain; views read
      // `buf`/`start`/`length` from the view object and are dropped
      // via their own view type. The pair type rides along as
      // `source.ty`'s `ResIter(ResTuple([ResInt, elem]))`.
      let (elem_ty, pair_ty) = match source.ty {
        ResIter(ResTuple([_, elem])) => (elem, ResTuple([ResInt, elem]))
        _ =>
          raise FrontendError(
            "internal lowering error: '.iter2()' chain root is not an Iter of pairs",
          )
      }
      let base_ptr = self.lower_as_value(
        target, env, mut_env, loops, "'.iter2()' target",
      )
      let idx_slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_idx"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        idx_slot,
      )
      match target.ty {
        ResArrayView(_) | ResMutArrayView(_) | ResBytesView => {
          let buf_ptr = self.builder.createLoad(
            self.ptr_ty,
            self.view_field_ptr(base_ptr, 0, self.ptr_ty),
          )
          let start = self.builder.createLoad(
            self.i32_ty,
            self.view_field_ptr(base_ptr, 1, self.i32_ty),
          )
          let view_len = self.builder.createLoad(
            self.i32_ty,
            self.view_field_ptr(base_ptr, 2, self.i32_ty),
          )
          (
            IterIndexedView(
              base_ptr,
              buf_ptr,
              start,
              view_len,
              idx_slot,
              target.ty,
              elem_ty,
            ),
            pair_ty,
          )
        }
        ResArray(_) =>
          (
            IterIndexed(
              self.array_buf_ptr(base_ptr),
              self.array_len_value(base_ptr),
              idx_slot,
              target.ty,
              elem_ty,
            ),
            pair_ty,
          )
        ResFixedArray(_) | ResUninitializedArray(_) | ResBytes => {
          let len_value = self.builder.createLoad(
            self.i32_ty,
            self.header_meta_ptr(base_ptr),
          )
          (
            IterIndexed(base_ptr, len_value, idx_slot, target.ty, elem_ty),
            pair_ty,
          )
        }
        _ =>
          raise FrontendError(
            "internal lowering error: '.iter2()' target has unsupported type \{res_name(target.ty)}",
          )
      }
    }
    TEHashMapIter(name) => {
      let (key_ty, value_ty) = match source.ty {
        ResIter(ResTuple([key, value])) => (key, value)
        _ =>
          raise FrontendError(
            "internal lowering error: '.iter()' chain root is not a HashMap Iter",
          )
      }
      let map_ptr = self.container_slot_value(
        name, mut_env, "'.iter()' receiver",
      )
      let keys = self.builder.createLoad(
        self.ptr_ty,
        self.map_field_ptr(map_ptr, 0),
      )
      let values = self.builder.createLoad(
        self.ptr_ty,
        self.map_field_ptr(map_ptr, 1),
      )
      let len_value = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(keys),
      )
      let idx_slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_idx"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        idx_slot,
      )
      (
        IterPair(keys, values, len_value, idx_slot),
        ResTuple([key_ty, value_ty]),
      )
    }
    TEHashMapKeys(target) => {
      let key_ty = match source.ty {
        ResIter(key) => key
        _ =>
          raise FrontendError(
            "internal lowering error: '.keys()' chain root is not an Iter",
          )
      }
      let map_ptr = self.lower_as_value(
        target, env, mut_env, loops, "'.keys()' target",
      )
      let keys = self.builder.createLoad(
        self.ptr_ty,
        self.map_field_ptr(map_ptr, 0),
      )
      let len_value = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(keys),
      )
      let idx_slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_idx"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        idx_slot,
      )
      (
        IterArrayBorrowed(
          keys,
          len_value,
          idx_slot,
          Some(target.ty),
          Some(map_ptr),
        ),
        key_ty,
      )
    }
    TEHashMapValues(target) => {
      let value_ty = match source.ty {
        ResIter(value) => value
        _ =>
          raise FrontendError(
            "internal lowering error: '.values()' chain root is not an Iter",
          )
      }
      let map_ptr = self.lower_as_value(
        target, env, mut_env, loops, "'.values()' target",
      )
      let values = self.builder.createLoad(
        self.ptr_ty,
        self.map_field_ptr(map_ptr, 1),
      )
      let len_value = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(values),
      )
      let idx_slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_idx"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        idx_slot,
      )
      (
        IterArrayBorrowed(
          values,
          len_value,
          idx_slot,
          Some(target.ty),
          Some(map_ptr),
        ),
        value_ty,
      )
    }
    TEHashSetIter(name) => {
      let elem_ty = match source.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '.iter()' chain root is not a HashSet Iter",
          )
      }
      let set_ptr = self.container_slot_value(
        name, mut_env, "'.iter()' receiver",
      )
      let elems = self.builder.createLoad(
        self.ptr_ty,
        self.set_field_ptr(set_ptr, 0),
      )
      let len_value = self.builder.createLoad(
        self.i32_ty,
        self.header_meta_ptr(elems),
      )
      let idx_slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_idx"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        idx_slot,
      )
      (IterArrayBorrowed(elems, len_value, idx_slot, None, None), elem_ty)
    }
    TERange(lo, hi, inclusive, reverse, elem_ty) => {
      let lo_value = self.lower_as_value(lo, env, mut_env, loops, "range start")
      let hi_value = self.lower_as_value(hi, env, mut_env, loops, "range end")
      let value_ty = self.value_type(elem_ty)
      let cur_slot = self.builder.createAlloca(
        value_ty,
        name=self.fresh_name("range_cur"),
      )
      let hi_slot = self.builder.createAlloca(
        value_ty,
        name=self.fresh_name("range_hi"),
      )
      let _ = self.builder.createStore(lo_value, cur_slot)
      let _ = self.builder.createStore(hi_value, hi_slot)
      (IterRange(cur_slot, hi_slot, inclusive, reverse, elem_ty), elem_ty)
    }
    _ =>
      raise FrontendError(
        "internal lowering error: iterator chain has no source",
      )
  }
}

///|
/// Pack one `(idx, elem)` pair for an `iter2` source (the
/// `IterIndexed` / `IterIndexedView` pulls), mirroring the tuple
/// allocation of `IterPair`: a fresh `mb_regular_make_raw` object
/// of
/// the `(Int32, T)` layout, `idx` in field 0 and the already
/// incref'd element in field 1. `idx` is an `i32` scalar and needs
/// no reference bump.
fn Lowerer::make_index_pair(
  self : Lowerer,
  idx_value : &@IR.Value,
  elem_value : &@IR.Value,
  elem_ty : ResTy,
) -> &@IR.Value raise {
  let pair_ty = self.tuple_payload_type([ResInt, elem_ty])
  let pair_ptr = self.call_runtime_ptr("mb_regular_make_raw", [
    (
      self.ctx.getConstInt32(self.tuple_layout_id_of([ResInt, elem_ty])) :
      &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((pair_ty : &@IR.Type)),
    ),
  ])
  let _ = self.builder.createStore(
    idx_value,
    self.struct_field_ptr(pair_ptr, pair_ty, 0),
  )
  let _ = self.builder.createStore(
    elem_value,
    self.struct_field_ptr(pair_ptr, pair_ty, 1),
  )
  pair_ptr
}

///|
/// Pull one element from a source cursor. Branches to `elem_bb` on
/// success (leaving the insertion point in `elem_bb` with the cursor
/// advanced and a fresh owned reference for counted types) or to
/// `merge_bb` on exhaustion. Returns `Some(element)` on success,
/// `None` on exhaustion.

///|
/// Pull one element from an owned or borrowed array payload.
/// `idx` counts up from 0 either way; forward reads
/// `payload[idx]`, reverse reads `payload[len - 1 - idx]`, so a
/// single ascending cursor covers both orders.
fn Lowerer::iter_pull_array(
  self : Lowerer,
  array_ptr : &@IR.Value,
  len_value : &@IR.Value,
  idx_slot : &@IR.Value,
  reverse : Bool,
  elem_ty : ResTy,
  elem_bb : @IR.BasicBlock,
  merge_bb : @IR.BasicBlock,
) -> &@IR.Value? raise {
  let cond_bb = self.add_block(
    self.builder.getInsertFunction(),
    "iter_array_cond",
  )
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, idx_slot)
  let in_range = self.builder.createICmpSLT(current, len_value)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, elem_bb, merge_bb)
  }
  self.builder.setInsertPoint(elem_bb)
  let idx_value = self.builder.createLoad(self.i32_ty, idx_slot)
  let next_idx = self.builder.createAdd(
    idx_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(next_idx, idx_slot)
  let read_index = if reverse {
    self.builder.createSub(
      self.builder.createSub(
        len_value,
        (self.ctx.getConstInt32(1) : &@IR.Value),
      ),
      idx_value,
    )
  } else {
    idx_value
  }
  let elem_ptr = self.element_ptr(
    array_ptr,
    self.elem_type(elem_ty),
    read_index,
  )
  let element = self.builder.createLoad(self.elem_type(elem_ty), elem_ptr)
  self.incref(elem_ty, element)
  Some(element)
}

///|
fn Lowerer::iter_pull_source(
  self : Lowerer,
  source : IterSource,
  elem_ty : ResTy,
  elem_bb : @IR.BasicBlock,
  merge_bb : @IR.BasicBlock,
) -> &@IR.Value? raise {
  match source {
    IterArray(array_ptr, len_value, idx_slot, reverse) =>
      self.iter_pull_array(
        array_ptr, len_value, idx_slot, reverse, elem_ty, elem_bb, merge_bb,
      )
    IterArrayBorrowed(array_ptr, len_value, idx_slot, _, _) =>
      self.iter_pull_array(
        array_ptr, len_value, idx_slot, false, elem_ty, elem_bb, merge_bb,
      )
    IterStringView(_, str_ptr, start, len_value, idx_slot) => {
      // `StringView::code_unit_iter`: `idx` counts up from 0; each
      // pull reads the `i16` code unit at `str[start + idx]` and
      // zero-extends it to the `UInt16` container, like
      // `StringView::unsafe_get`.
      let cond_bb = self.add_block(
        self.builder.getInsertFunction(),
        "iter_string_view_cond",
      )
      let _ = self.builder.createBr(cond_bb)
      self.builder.setInsertPoint(cond_bb)
      let current = self.builder.createLoad(self.i32_ty, idx_slot)
      let in_range = self.builder.createICmpSLT(current, len_value)
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(in_range, elem_bb, merge_bb)
      }
      self.builder.setInsertPoint(elem_bb)
      let idx_value = self.builder.createLoad(self.i32_ty, idx_slot)
      let next_idx = self.builder.createAdd(
        idx_value,
        (self.ctx.getConstInt32(1) : &@IR.Value),
      )
      let _ = self.builder.createStore(next_idx, idx_slot)
      let unit = self.builder.createLoad(
        self.i16_ty,
        self.element_ptr(
          str_ptr,
          (self.i16_ty : &@IR.Type),
          self.builder.createAdd(start, idx_value),
        ),
      )
      Some(self.zero_extend_i16(unit))
    }
    IterView(_, buf_ptr, start, len_value, idx_slot, reverse, _) => {
      // `ArrayView::iter` / `rev_iter` (core `builtin/arrayview.mbt`):
      // `idx` counts up from 0 either way; forward reads
      // `buf[start + idx]`, reverse reads `buf[start + (len - 1 -
      // idx)]`, so a single ascending cursor covers both orders.
      // The pull returns an incref'd copy, like `IterArray`.
      let cond_bb = self.add_block(
        self.builder.getInsertFunction(),
        "iter_view_cond",
      )
      let _ = self.builder.createBr(cond_bb)
      self.builder.setInsertPoint(cond_bb)
      let current = self.builder.createLoad(self.i32_ty, idx_slot)
      let in_range = self.builder.createICmpSLT(current, len_value)
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(in_range, elem_bb, merge_bb)
      }
      self.builder.setInsertPoint(elem_bb)
      let idx_value = self.builder.createLoad(self.i32_ty, idx_slot)
      let next_idx = self.builder.createAdd(
        idx_value,
        (self.ctx.getConstInt32(1) : &@IR.Value),
      )
      let _ = self.builder.createStore(next_idx, idx_slot)
      let back_index = if reverse {
        // `start + (len - 1 - idx)`
        self.builder.createAdd(
          start,
          self.builder.createSub(
            self.builder.createSub(
              len_value,
              (self.ctx.getConstInt32(1) : &@IR.Value),
            ),
            idx_value,
          ),
        )
      } else {
        // `start + idx`
        self.builder.createAdd(start, idx_value)
      }
      let element = match elem_ty {
        // `BytesView::rev_iter` (core `builtin/bytesview.mbt`):
        // the payload is `i8` and is zero-extended to the `Byte`
        // `i32` container, like `TEIndexGet` on `BytesView`.
        ResByte => {
          let byte = self.builder.createLoad(
            (self.ctx.getInt8Ty() : &@IR.Type),
            self.element_ptr(
              buf_ptr,
              (self.ctx.getInt8Ty() : &@IR.Type),
              back_index,
            ),
          )
          self.builder.createZExt(byte, (self.i32_ty : &@IR.IntegerType))
        }
        _ => {
          let elem_ptr = self.element_ptr(
            buf_ptr,
            self.elem_type(elem_ty),
            back_index,
          )
          let elem = self.builder.createLoad(self.elem_type(elem_ty), elem_ptr)
          self.incref(elem_ty, elem)
          elem
        }
      }
      Some(element)
    }
    IterIndexed(base_ptr, len_value, idx_slot, _, elem_ty) => {
      // `Array::iter2` / `FixedArray::iter2` / `Bytes::iter2`: the
      // cursor doubles as the pair index, so `idx_value` is read
      // before the increment and stored into the pair. `Bytes`
      // payload is `i8` and is zero-extended to the `Byte` `i32`
      // container, like `TEIndexGet` on `Bytes`.
      let cond_bb = self.add_block(
        self.builder.getInsertFunction(),
        "iter_indexed_cond",
      )
      let _ = self.builder.createBr(cond_bb)
      self.builder.setInsertPoint(cond_bb)
      let current = self.builder.createLoad(self.i32_ty, idx_slot)
      let in_range = self.builder.createICmpSLT(current, len_value)
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(in_range, elem_bb, merge_bb)
      }
      self.builder.setInsertPoint(elem_bb)
      let idx_value = self.builder.createLoad(self.i32_ty, idx_slot)
      let next_idx = self.builder.createAdd(
        idx_value,
        (self.ctx.getConstInt32(1) : &@IR.Value),
      )
      let _ = self.builder.createStore(next_idx, idx_slot)
      let element = match elem_ty {
        ResByte => {
          let byte = self.builder.createLoad(
            (self.ctx.getInt8Ty() : &@IR.Type),
            self.element_ptr(
              base_ptr,
              (self.ctx.getInt8Ty() : &@IR.Type),
              idx_value,
            ),
          )
          self.builder.createZExt(byte, (self.i32_ty : &@IR.IntegerType))
        }
        _ => {
          let elem = self.builder.createLoad(
            self.elem_type(elem_ty),
            self.element_ptr(base_ptr, self.elem_type(elem_ty), idx_value),
          )
          self.incref(elem_ty, elem)
          elem
        }
      }
      Some(self.make_index_pair(idx_value, element, elem_ty))
    }
    IterIndexedView(view_ptr, buf_ptr, start, len_value, idx_slot, _, elem_ty) => {
      // `ArrayView::iter2` / `MutArrayView::iter2` /
      // `BytesView::iter2`: `idx` counts up from 0 relative to the
      // window and doubles as the pair index; the backing element
      // lives at `buf[start + idx]`. `BytesView` payload is `i8`
      // and is zero-extended to the `Byte` `i32` container, like
      // `TEIndexGet` on `BytesView`.
      let _ = view_ptr
      let cond_bb = self.add_block(
        self.builder.getInsertFunction(),
        "iter_indexed_view_cond",
      )
      let _ = self.builder.createBr(cond_bb)
      self.builder.setInsertPoint(cond_bb)
      let current = self.builder.createLoad(self.i32_ty, idx_slot)
      let in_range = self.builder.createICmpSLT(current, len_value)
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(in_range, elem_bb, merge_bb)
      }
      self.builder.setInsertPoint(elem_bb)
      let idx_value = self.builder.createLoad(self.i32_ty, idx_slot)
      let next_idx = self.builder.createAdd(
        idx_value,
        (self.ctx.getConstInt32(1) : &@IR.Value),
      )
      let _ = self.builder.createStore(next_idx, idx_slot)
      let back_index = self.builder.createAdd(start, idx_value)
      let element = match elem_ty {
        ResByte => {
          let byte = self.builder.createLoad(
            (self.ctx.getInt8Ty() : &@IR.Type),
            self.element_ptr(
              buf_ptr,
              (self.ctx.getInt8Ty() : &@IR.Type),
              back_index,
            ),
          )
          self.builder.createZExt(byte, (self.i32_ty : &@IR.IntegerType))
        }
        _ => {
          let elem = self.builder.createLoad(
            self.elem_type(elem_ty),
            self.element_ptr(buf_ptr, self.elem_type(elem_ty), back_index),
          )
          self.incref(elem_ty, elem)
          elem
        }
      }
      Some(self.make_index_pair(idx_value, element, elem_ty))
    }
    IterPair(keys_ptr, values_ptr, len_value, idx_slot) => {
      let (key_ty, value_ty) = match elem_ty {
        ResTuple([key, value]) => (key, value)
        _ =>
          raise FrontendError(
            "internal lowering error: '.iter()' pair source has non-tuple type",
          )
      }
      let cond_bb = self.add_block(
        self.builder.getInsertFunction(),
        "iter_pair_cond",
      )
      let _ = self.builder.createBr(cond_bb)
      self.builder.setInsertPoint(cond_bb)
      let current = self.builder.createLoad(self.i32_ty, idx_slot)
      let cmp_lhs = current
      let cmp_rhs = len_value
      let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(in_range, elem_bb, merge_bb)
      }
      self.builder.setInsertPoint(elem_bb)
      let idx_value = self.builder.createLoad(self.i32_ty, idx_slot)
      let next_idx = self.builder.createAdd(
        idx_value,
        (self.ctx.getConstInt32(1) : &@IR.Value),
      )
      let _ = self.builder.createStore(next_idx, idx_slot)
      let key_elem = self.builder.createLoad(
        self.elem_type(key_ty),
        self.element_ptr(keys_ptr, self.elem_type(key_ty), idx_value),
      )
      self.incref(key_ty, key_elem)
      let value_elem = self.builder.createLoad(
        self.elem_type(value_ty),
        self.element_ptr(values_ptr, self.elem_type(value_ty), idx_value),
      )
      self.incref(value_ty, value_elem)
      let pair_ty = self.tuple_payload_type([key_ty, value_ty])
      let pair_ptr = self.call_runtime_ptr("mb_regular_make_raw", [
        (
          self.ctx.getConstInt32(self.tuple_layout_id_of([key_ty, value_ty])) :
          &@IR.Value),
        self.ctx.getConstInt32(
          self.builder
          .getInsertFunction()
          .getModule()
          .getDataLayout()
          .getTypeAllocSize((pair_ty : &@IR.Type)),
        ),
      ])
      let _ = self.builder.createStore(
        key_elem,
        self.struct_field_ptr(pair_ptr, pair_ty, 0),
      )
      let _ = self.builder.createStore(
        value_elem,
        self.struct_field_ptr(pair_ptr, pair_ty, 1),
      )
      Some(pair_ptr)
    }
    IterRange(cur_slot, hi_slot, inclusive, reverse, range_ty) => {
      let value_ty = self.value_type(range_ty)
      let cond_bb = self.add_block(
        self.builder.getInsertFunction(),
        "iter_range_cond",
      )
      let _ = self.builder.createBr(cond_bb)
      self.builder.setInsertPoint(cond_bb)
      let current = self.builder.createLoad(value_ty, cur_slot)
      let hi_value = self.builder.createLoad(value_ty, hi_slot)
      let cmp_lhs = current
      let cmp_rhs = hi_value
      let in_range = match (reverse, inclusive) {
        (false, false) => self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
        (false, true) => self.builder.createICmpSLE(cmp_lhs, cmp_rhs)
        (true, false) => self.builder.createICmpSGT(cmp_lhs, cmp_rhs)
        (true, true) => self.builder.createICmpSGE(cmp_lhs, cmp_rhs)
      }
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createCondBr(in_range, elem_bb, merge_bb)
      }
      self.builder.setInsertPoint(elem_bb)
      let current_value = self.builder.createLoad(value_ty, cur_slot)
      let step = match range_ty {
        ResInt64 =>
          (self.ctx.getConstInt64(if reverse { -1L } else { 1L }) : &@IR.Value)
        _ => (self.ctx.getConstInt32(if reverse { -1 } else { 1 }) : &@IR.Value)
      }
      let next_value = self.builder.createAdd(current_value, step)
      let _ = self.builder.createStore(next_value, cur_slot)
      Some(current_value)
    }
    IterString(string_ptr, len_value, idx_slot) => {
      // `String::iter` (core `builtin/string.mbt`): yield Unicode
      // code points, merging a leading+trailing surrogate pair into
      // one `Char` and advancing the code-unit cursor by 2. A lone
      // leading surrogate (no trailing half) falls through to the
      // single-unit path, like core's `TODO: handle garbage input`.
      // `Char` is the `i32` code-point container, so a plain unit
      // yields its zero-extended code-unit value; a pair yields
      // `(lead - 0xD800) * 0x400 + trail - 0xDC00 + 0x10000`.
      // `elem_ty` is `ResChar` by construction (see `setup_iter_source`).
      let func = self.builder.getInsertFunction()
      // Zero-extend an `i16` code unit to the `i32` `Char` container
      // with a shift pair (`slli 16; srli 16`), not `zext`: MoonMIR's
      // riscv64 `ZExt(16, 32)` emits `andi …, 65535`, which GAS
      // rejects (12-bit immediate range). The shift pair is legal on
      // both backends and clears the garbage high bits of the load.
      fn zero_extend_unit(index : &@IR.Value) -> &@IR.Value raise {
        let raw = self.builder.createLoad(
          (self.i16_ty : &@IR.Type),
          self.element_ptr(string_ptr, (self.i16_ty : &@IR.Type), index),
        )
        // Widen the loaded `i16` to `i32` and keep only the low
        // 16 bits. A `zext`/`and 0xFFFF` here would hit MoonMIR's
        // riscv64 bug: both lower to `andi …, 65535`, which GAS
        // rejects (12-bit immediate range). Splitting into two
        // byte masks uses only `and 255` (a legal immediate) and
        // byte shifts, which are legal on both backends.
        let widened = self.builder.createSExt(
          raw,
          (self.i32_ty : &@IR.IntegerType),
        )
        let lo = self.builder.createAnd(
          widened,
          (self.ctx.getConstInt32(0xFF) : &@IR.Value),
        )
        let hi = self.builder.createShl(
          self.builder.createAnd(
            self.builder.createLShr(
              widened,
              (self.ctx.getConstInt32(8) : &@IR.Value),
            ),
            (self.ctx.getConstInt32(0xFF) : &@IR.Value),
          ),
          (self.ctx.getConstInt32(8) : &@IR.Value),
        )
        self.builder.createOr(lo, hi)
      }
      // Converge the pair and single-unit paths through a value slot
      // (not a PHI): `count`/`drop` pulls discard the `Char`, and
      // MoonMIR skips user-less instructions when binding values, so
      // a PHI here would never be registered in `value_map`.
      let value_slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_string_value"),
      )
      let cond_bb = self.add_block(func, "iter_string_cond")
      let _ = self.builder.createBr(cond_bb)
      self.builder.setInsertPoint(cond_bb)
      let current = self.builder.createLoad(self.i32_ty, idx_slot)
      let cmp_lhs = current
      let cmp_rhs = len_value
      let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
      let first_bb = self.add_block(func, "iter_string_first")
      let _ = self.builder.createCondBr(in_range, first_bb, merge_bb)
      self.builder.setInsertPoint(first_bb)
      let idx_value = self.builder.createLoad(self.i32_ty, idx_slot)
      let unit = zero_extend_unit(idx_value)
      // Leading surrogate (`0xD800..=0xDBFF`)?
      let is_lead = self.builder.createAnd(
        self.builder.createICmpSGE(
          unit,
          (self.ctx.getConstInt32(0xD800) : &@IR.Value),
        ),
        self.builder.createICmpSLE(
          unit,
          (self.ctx.getConstInt32(0xDBFF) : &@IR.Value),
        ),
      )
      let next_idx = self.builder.createAdd(
        idx_value,
        (self.ctx.getConstInt32(1) : &@IR.Value),
      )
      let has_next = self.builder.createICmpSLT(next_idx, len_value)
      let second_bb = self.add_block(func, "iter_string_second")
      let single_bb = self.add_block(func, "iter_string_single")
      let _ = self.builder.createCondBr(
        self.builder.createAnd(is_lead, has_next),
        second_bb,
        single_bb,
      )
      // Look at the next code unit: a trailing surrogate merges.
      self.builder.setInsertPoint(second_bb)
      let second_unit = zero_extend_unit(next_idx)
      let is_trail = self.builder.createAnd(
        self.builder.createICmpSGE(
          second_unit,
          (self.ctx.getConstInt32(0xDC00) : &@IR.Value),
        ),
        self.builder.createICmpSLE(
          second_unit,
          (self.ctx.getConstInt32(0xDFFF) : &@IR.Value),
        ),
      )
      let pair_bb = self.add_block(func, "iter_string_pair")
      let _ = self.builder.createCondBr(is_trail, pair_bb, single_bb)
      self.builder.setInsertPoint(pair_bb)
      let _ = self.builder.createStore(
        self.builder.createAdd(
          next_idx,
          (self.ctx.getConstInt32(1) : &@IR.Value),
        ),
        idx_slot,
      )
      let code_point = self.builder.createAdd(
        self.builder.createAdd(
          self.builder.createMul(
            self.builder.createSub(
              unit,
              (self.ctx.getConstInt32(0xD800) : &@IR.Value),
            ),
            (self.ctx.getConstInt32(0x400) : &@IR.Value),
          ),
          self.builder.createSub(
            second_unit,
            (self.ctx.getConstInt32(0xDC00) : &@IR.Value),
          ),
        ),
        (self.ctx.getConstInt32(0x10000) : &@IR.Value),
      )
      let _ = self.builder.createStore(code_point, value_slot)
      let _ = self.builder.createBr(elem_bb)
      // Single-unit path: reached from `first_bb` (plain unit, no
      // pair to merge) or from `second_bb` (leading surrogate not
      // followed by a trailing one); advance by one unit either way.
      self.builder.setInsertPoint(single_bb)
      let _ = self.builder.createStore(next_idx, idx_slot)
      let _ = self.builder.createStore(unit, value_slot)
      if !self.block_terminated() {
        let _ = self.builder.createBr(elem_bb)
      }
      self.builder.setInsertPoint(elem_bb)
      Some(self.builder.createLoad(self.i32_ty, value_slot))
    }
  }
}

///|
/// Iterator chain cursor state. The pull-based lowering first splits
/// a chain into a flat list of *source trees* (one per `TEIter` /
/// `TERange` / container source) and stages, then walks the stages
/// outermost-first, building one cursor per source. `iter_pull_state`
/// pulls one element through a cursor, returning `Some(value)` with
/// the insertion point in `elem_bb` or `None` with it in `merge_bb`.
priv enum IterCursor {
  /// A single source with no stages.
  IterSourceCursor(IterSource, ResTy)
  /// A bound Iter variable's persistent cursor, borrowed by a
  /// consumer (`for x in it`, `it.next()`, `it.collect()`, ...).
  /// The binding's scope owns the cleanup; `iter_cursor_cleanup`
  /// is a no-op here, so a drain never releases the source
  /// references early. Stages stacked on a borrowed cursor still
  /// own their own closures and slots.
  BorrowedCursor(IterCursor)
  /// `take(n)`: pull through `inner` while the remaining slot is `> 0`.
  IterTakeCursor(&@IR.Value, IterCursor)
  /// `drop(n)`: on the first pull, skip `remaining` elements of
  /// `inner` (the `done` slot flips to 1 once the skip is done).
  IterDropCursor(&@IR.Value, &@IR.Value, IterCursor, ResTy)
  /// `zip`: pull both cursors; stop when either is exhausted.
  IterZipCursor(IterCursor, IterCursor, ResTy, ResTy)
  /// `concat`: pull from `first` while the `in_second` slot is 0,
  /// then from `second`. The element type rides along so the
  /// converging success paths can share one value slot.
  IterConcatCursor(IterCursor, IterCursor, &@IR.Value, ResTy)
  /// `map(f)` stage on a cursor; the closure's `ResTy` rides along
  /// for cleanup.
  IterMapCursor(IterCursor, ResTy, ResTy, &@IR.Value, ResTy)
  /// `filter(f)` stage on a cursor; the closure's `ResTy` rides
  /// along for cleanup.
  IterFilterCursor(IterCursor, ResTy, &@IR.Value, ResTy)
  /// `take_while(f)` stage on a cursor: pull through `inner` while
  /// the predicate holds; the first failing element is consumed
  /// and the `done` slot flips so later pulls exhaust immediately.
  IterTakeWhileCursor(IterCursor, ResTy, &@IR.Value, ResTy, &@IR.Value)
  /// `drop_while(f)` stage on a cursor: on the first pull, skip
  /// elements while the predicate holds, then yield the first
  /// failing element; the `done` slot flips so later pulls go
  /// straight to `inner`.
  IterDropWhileCursor(IterCursor, ResTy, &@IR.Value, ResTy, &@IR.Value)
  /// `filter_map(f)` stage on a cursor: pull through `inner`,
  /// calling `f` per element and yielding its `Some` payload;
  /// `None` results are skipped by looping.
  IterFilterMapCursor(IterCursor, ResTy, ResTy, &@IR.Value, ResTy)
  /// `map_while(f)` stage on a cursor: pull through `inner`, call
  /// `f` per element and yield its `Some` payload; the first `None`
  /// consumes its element, flips the `done` slot so later pulls go
  /// straight to exhaustion, and drops the source reference without
  /// advancing `inner` again.
  IterMapWhileCursor(IterCursor, ResTy, ResTy, &@IR.Value, ResTy, &@IR.Value)
  /// `flat_map(f)` stage on a cursor: per outer element, inline
  /// `f` to materialize the inner iterator chain into a fresh
  /// Array (`inner_array` slot), then yield from that array; when
  /// the inner array is exhausted, advance the outer cursor.
  IterFlatMapCursor(
    IterCursor,
    ResTy,
    ResTy,
    TypedExpr,
    ResTy,
    &@IR.Value,
    &@IR.Value,
    &@IR.Value,
  )
  /// `Iter(size_hint=...) < | next` root: each pull calls the
  /// zero-argument next-closure and yields its `Option` payload
  /// (`None` exhausts). The closure's `ResTy` rides along for
  /// cleanup; the element type is the `Option` payload type.
  IterConstrCursor(&@IR.Value, ResTy, ResTy)
}

///|
/// Find the innermost bound Iter cursor for `name` (see
/// `Lowerer.iter_bindings`).
fn Lowerer::lookup_iter_binding(self : Lowerer, name : String) -> IterCursor? {
  let mut i = self.iter_bindings.length()
  while i > 0 {
    i = i - 1
    if self.iter_bindings[i].0 == name {
      return Some(self.iter_bindings[i].1)
    }
  }
  None
}

///|
/// Lower `let name = <Iter expression>`: build the cursor once
/// and bind it for the body. The binding owns the cursor through
/// its scope entry, so normal completion and early exits
/// (`return`/`break`/`continue`, via `unwind_scopes`) release the
/// source references exactly once. Consumers borrow the cursor
/// through `BorrowedCursor` and never clean it up.
fn Lowerer::lower_let_iter(
  self : Lowerer,
  name : String,
  rhs : TypedExpr,
  body : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let cursor = self.build_iter_cursor(rhs, env, mut_env, loops)
  let body_env = env.copy()
  // An immutable `let` shadows any outer `let mut` of the same name.
  let body_mut = mut_env.copy()
  body_mut.remove(name)
  let scope : Array[OwnedBinding] = [
    { ty: rhs.ty, value: None, slot: None, cursor: Some(cursor), },
  ]
  let depth_before = self.drop_scopes.length()
  self.drop_scopes.push(scope)
  self.iter_bindings.push((name, cursor))
  let result = self.lower_expr(body, body_env, body_mut, loops)
  let _ = self.iter_bindings.pop()
  if !self.block_terminated() {
    self.drop_scope(scope)
  }
  if self.drop_scopes.length() > depth_before {
    let _ = self.pop_scope()
  }
  result
}

///|
/// Lower `let mut name = <Iter expression>`: delegate to
/// `lower_let_iter` — the binding is cursor-owned, not slot-owned
/// (reassignment is rejected at typecheck), so the name stays
/// out of lowering's slot `mut_env` and the cursor is reached
/// only through `iter_bindings`.
fn Lowerer::lower_let_iter_mut(
  self : Lowerer,
  name : String,
  rhs : TypedExpr,
  body : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  self.lower_let_iter(name, rhs, body, env, mut_env, loops)
}

///|
/// Lower `let mut name = <value>`: materialize the RHS into an
/// alloca slot, bind the slot for the body, and drop the binding
/// when the body ends normally (early exits unwind through
/// `unwind_scopes`). Iter RHS values are handled by
/// `lower_let_iter_mut`, not here.
fn Lowerer::lower_let_mut_value(
  self : Lowerer,
  name : String,
  rhs : TypedExpr,
  body : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let stored : &@IR.Value = match rhs.ty {
    ResUnit => {
      let _ = self.lower_expr(rhs, env, mut_env, loops)
      self.unit_value()
    }
    ResInt
    | ResInt64
    | ResUInt
    | ResUInt64
    | ResInt16
    | ResUInt16
    | ResByte
    | ResChar
    | ResFloat
    | ResDouble
    | ResBool
    | ResArray(_)
    | ResFixedArray(_)
    | ResUninitializedArray(_)
    | ResArrayView(_)
    | ResMutArrayView(_)
    | ResMap(_, _)
    | ResSet(_)
    | ResString
    | ResBytes
    | ResBytesView
    | ResStringView
    | ResV128
    | ResReadOnlyArray(_)
    | ResFn(_, _)
    | ResStruct(_)
    | ResEnum(_)
    | ResTuple(_)
    | ResError
    | ResSourceLoc
    | ResAny
    | ResObject(_) =>
      self.lower_as_value(rhs, env, mut_env, loops, "let mut binding value")
    ResNever =>
      raise FrontendError(
        "internal lowering error: let mut binding value never returns",
      )
    ResIter(_) =>
      raise FrontendError(
        "internal lowering error: Iter value reached lowering as a materialized value",
      )
  }
  let body_env = env.copy()
  let body_mut = mut_env.copy()
  // A `let mut` binding lives in a heap cell (a one-field INDEXED
  // REGULAR object), not a stack alloca: a closure may capture the
  // binding and outlive this function, and a stack slot would dangle
  // once the parent returns. `body_mut` maps the name to the cell's
  // payload pointer, which is also field 0's address, so every
  // existing load/store path works unchanged. The cell takes the
  // binding's owned reference; the scope below drops the cell (not
  // the value) when the binding's own scope ends, and the layout
  // entry for the cell's type releases the contained value.
  let mut cell : &@IR.Value? = None
  match rhs.ty {
    ResUnit => body_env.set(name, stored)
    ResInt
    | ResInt64
    | ResUInt
    | ResUInt64
    | ResInt16
    | ResUInt16
    | ResByte
    | ResChar
    | ResFloat
    | ResDouble
    | ResBool
    | ResArray(_)
    | ResFixedArray(_)
    | ResUninitializedArray(_)
    | ResArrayView(_)
    | ResMutArrayView(_)
    | ResMap(_, _)
    | ResSet(_)
    | ResString
    | ResBytes
    | ResBytesView
    | ResStringView
    | ResV128
    | ResReadOnlyArray(_)
    | ResFn(_, _)
    | ResStruct(_)
    | ResEnum(_)
    | ResTuple(_)
    | ResError
    | ResSourceLoc
    | ResAny
    | ResObject(_) => {
      let layout_id = self.cell_layout_id(rhs.ty)
      let cell_size = self.builder
        .getInsertFunction()
        .getModule()
        .getDataLayout()
        .getTypeAllocSize((self.cell_payload_type(rhs.ty) : &@IR.Type))
      let cell_ptr = self.call_runtime_ptr("mb_regular_make_raw", [
        (self.ctx.getConstInt32(layout_id) : &@IR.Value),
        (self.ctx.getConstInt32(cell_size) : &@IR.Value),
      ])
      let _ = self.builder.createStore(stored, cell_ptr)
      body_mut.set(name, cell_ptr)
      cell = Some(cell_ptr)
    }
    ResNever => ()
    ResIter(_) => ()
  }
  let scope : Array[OwnedBinding] = []
  match cell {
    Some(cell_ptr) =>
      // The placeholder type only selects the counted drop path
      // (`moonbit_decref` on the cell pointer); the runtime reads
      // the cell's own header/layout, not this ResTy.
      scope.push({
        ty: ResFn([], ResUnit),
        value: Some(cell_ptr),
        slot: None,
        cursor: None,
      })
    None => ()
  }
  let depth_before = self.drop_scopes.length()
  self.drop_scopes.push(scope)
  let result = self.lower_expr(body, body_env, body_mut, loops)
  if !self.block_terminated() {
    self.drop_scope(scope)
  }
  if self.drop_scopes.length() > depth_before {
    let _ = self.pop_scope()
  }
  result
}

///|
/// Lower `let name = <value>`: materialize the RHS and bind the
/// owned value for the body, dropping it when the body ends
/// normally (early exits unwind through `unwind_scopes`).
fn Lowerer::lower_let_value(
  self : Lowerer,
  name : String,
  rhs : TypedExpr,
  body : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let stored : &@IR.Value = match rhs.ty {
    ResUnit => {
      let _ = self.lower_expr(rhs, env, mut_env, loops)
      self.unit_value()
    }
    ResInt
    | ResInt64
    | ResUInt
    | ResUInt64
    | ResInt16
    | ResUInt16
    | ResByte
    | ResChar
    | ResFloat
    | ResDouble
    | ResBool
    | ResArray(_)
    | ResFixedArray(_)
    | ResUninitializedArray(_)
    | ResArrayView(_)
    | ResMutArrayView(_)
    | ResMap(_, _)
    | ResSet(_)
    | ResString
    | ResBytes
    | ResBytesView
    | ResStringView
    | ResV128
    | ResReadOnlyArray(_)
    | ResFn(_, _)
    | ResStruct(_)
    | ResEnum(_)
    | ResTuple(_)
    | ResError
    | ResSourceLoc
    | ResAny
    | ResObject(_) =>
      self.lower_as_value(rhs, env, mut_env, loops, "let binding value")
    ResNever =>
      raise FrontendError(
        "internal lowering error: let binding value never returns",
      )
    ResIter(_) =>
      raise FrontendError(
        "internal lowering error: Iter value reached lowering as a materialized value",
      )
  }
  let body_env = env.copy()
  body_env.set(name, stored)
  // An immutable `let` shadows any outer `let mut` of the same name.
  let body_mut = mut_env.copy()
  body_mut.remove(name)
  // The binding owns `stored`; it is dropped when the body ends
  // normally. Early exits unwind through `unwind_scopes`.
  let scope : Array[OwnedBinding] = []
  if is_counted_ty(rhs.ty) {
    scope.push({ ty: rhs.ty, value: Some(stored), slot: None, cursor: None, })
  }
  let depth_before = self.drop_scopes.length()
  self.drop_scopes.push(scope)
  let result = self.lower_expr(body, body_env, body_mut, loops)
  // `return`/`break`/`continue` inside the body unwind scopes
  // themselves (see `unwind_scopes`) and terminate the block; only
  // the fall-through path needs its normal drop here.
  if !self.block_terminated() {
    self.drop_scope(scope)
  }
  if self.drop_scopes.length() > depth_before {
    let _ = self.pop_scope()
  }
  result
}

///|
/// Build the `IterCursor` for a chain, evaluating sources and
/// closures exactly once, in source order (innermost first).
/// `take`/`drop` counts are evaluated here, at chain setup, and
/// stored in fresh slots; `zip`/`concat` recurse into their second
/// chain so nested chains compose.

///|
/// When `name` is a `#intrinsic` chain-root declaration (its
/// synthesized body is an Iter chain root, e.g.
/// `%stringview.code_unit_iter` -> `TEStringViewIter(self)`),
/// return that body with the call's receiver argument substituted
/// for the body's `self` parameter. Ordinary functions return
/// `None` and lower as regular calls.
fn Lowerer::iter_intrinsic_body(
  self : Lowerer,
  name : String,
  args : Array[TypedExpr],
) -> TypedExpr? {
  match self.func_bodies.get(name) {
    Some(func) =>
      match func.body {
        Some(body) if is_iter_chain_root(body) && args.length() == 1 =>
          Some(substitute_self(body, args[0]))
        _ => None
      }
    None => None
  }
}

///|
fn is_iter_chain_root(expr : TypedExpr) -> Bool {
  match expr.kind {
    TEIter(_) | TEIterRev(_) | TEIter2(_) | TEStringViewIter(_) => true
    _ => false
  }
}

///|
fn substitute_self(expr : TypedExpr, replacement : TypedExpr) -> TypedExpr {
  match expr.kind {
    TEVar("self") => replacement
    TEStringViewIter(_) => {
      // Rebuild with the receiver argument as the target; the
      // original `self` var would have no binding in the caller.
      let _ = expr
      { kind: TEStringViewIter(replacement), ty: expr.ty, }
    }
    TEIterRev(_) => {
      // `%bytesview.rev_iter` chain root: same substitution, so a
      // `.rev_iter()` call on the intrinsic declaration walks the
      // caller's receiver instead of the unbound `self`.
      let _ = expr
      { kind: TEIterRev(replacement), ty: expr.ty, }
    }
    _ => expr
  }
}

///|
fn Lowerer::build_iter_cursor(
  self : Lowerer,
  chain : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> IterCursor raise {
  match chain.kind {
    TEVar(name) =>
      // A bound Iter variable: borrow the persistent cursor its
      // binding owns. The borrower must never clean the cursor up
      // (the binding's scope does), so wrap it in `BorrowedCursor`;
      // stages stacked on top still own their own closures/slots.
      match self.lookup_iter_binding(name) {
        Some(cursor) => BorrowedCursor(cursor)
        None =>
          raise FrontendError(
            "internal lowering error: iterator variable '\{name}' has no bound cursor",
          )
      }
    TEIterConstr(hint, next, elem_ty) => {
      // `size_hint` is advisory only: evaluate it once (it may
      // mention captured state) and validate the `Int` result, but
      // exhaustion is driven by the next-closure's `None`.
      match hint {
        Some(hint_expr) => {
          let _ = self.lower_as_value(
            hint_expr, env, mut_env, loops, "reverse pipe 'Iter(...)' size_hint",
          )
        }
        None => ()
      }
      let closure = self.lower_as_value(
        next, env, mut_env, loops, "iterator constructor function",
      )
      IterConstrCursor(closure, elem_ty, next.ty)
    }
    TEIter(_)
    | TEIterRev(_)
    | TEIter2(_)
    | TEStringViewIter(_)
    | TERange(_, _, _, _, _)
    | TEHashMapIter(_)
    | TEHashMapKeys(_)
    | TEHashMapValues(_)
    | TEHashSetIter(_) => {
      let (source, elem_ty) = self.setup_iter_source(chain, env, mut_env, loops)
      IterSourceCursor(source, elem_ty)
    }
    TEIterMap(inner, fun) => {
      let child = self.build_iter_cursor(inner, env, mut_env, loops)
      let inner_elem = match inner.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '.map()' receiver is not an Iter",
          )
      }
      let ret = match chain.ty {
        ResIter(ret) => ret
        _ =>
          raise FrontendError(
            "internal lowering error: '.map()' result is not an Iter",
          )
      }
      let closure = self.lower_as_value(
        fun, env, mut_env, loops, "iterator stage function",
      )
      IterMapCursor(child, inner_elem, ret, closure, fun.ty)
    }
    TEIterFilter(inner, fun) => {
      let child = self.build_iter_cursor(inner, env, mut_env, loops)
      let inner_elem = match inner.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '.filter()' receiver is not an Iter",
          )
      }
      let closure = self.lower_as_value(
        fun, env, mut_env, loops, "iterator stage function",
      )
      IterFilterCursor(child, inner_elem, closure, fun.ty)
    }
    TEIterTake(inner, count) => {
      let child = self.build_iter_cursor(inner, env, mut_env, loops)
      let n = self.lower_as_value(count, env, mut_env, loops, "'.take()' count")
      let slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_take_remaining"),
      )
      let _ = self.builder.createStore(n, slot)
      IterTakeCursor(slot, child)
    }
    TEIterDrop(inner, count) => {
      let child = self.build_iter_cursor(inner, env, mut_env, loops)
      let inner_elem = match inner.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '.drop()' receiver is not an Iter",
          )
      }
      let n = self.lower_as_value(count, env, mut_env, loops, "'.drop()' count")
      let slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_drop_remaining"),
      )
      let _ = self.builder.createStore(n, slot)
      let done_slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_drop_done"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        done_slot,
      )
      IterDropCursor(slot, done_slot, child, inner_elem)
    }
    TEIterZip(first, second) => {
      let left = self.build_iter_cursor(first, env, mut_env, loops)
      let right = self.build_iter_cursor(second, env, mut_env, loops)
      let left_elem = match first.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '.zip()' receiver is not an Iter",
          )
      }
      let right_elem = match second.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '.zip()' argument is not an Iter",
          )
      }
      IterZipCursor(left, right, left_elem, right_elem)
    }
    TEIterConcat(first, second) => {
      let left = self.build_iter_cursor(first, env, mut_env, loops)
      let right = self.build_iter_cursor(second, env, mut_env, loops)
      let flag_slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_concat_in_second"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        flag_slot,
      )
      let elem = match first.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '.concat()' receiver is not an Iter",
          )
      }
      IterConcatCursor(left, right, flag_slot, elem)
    }
    TEIterTakeWhile(inner, fun) => {
      let child = self.build_iter_cursor(inner, env, mut_env, loops)
      let inner_elem = match inner.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '.take_while()' receiver is not an Iter",
          )
      }
      let closure = self.lower_as_value(
        fun, env, mut_env, loops, "iterator stage function",
      )
      let done_slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_take_while_done"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        done_slot,
      )
      IterTakeWhileCursor(child, inner_elem, closure, fun.ty, done_slot)
    }
    TEIterDropWhile(inner, fun) => {
      let child = self.build_iter_cursor(inner, env, mut_env, loops)
      let inner_elem = match inner.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '.drop_while()' receiver is not an Iter",
          )
      }
      let closure = self.lower_as_value(
        fun, env, mut_env, loops, "iterator stage function",
      )
      let done_slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_drop_while_done"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        done_slot,
      )
      IterDropWhileCursor(child, inner_elem, closure, fun.ty, done_slot)
    }
    TEIterFilterMap(inner, fun) => {
      let child = self.build_iter_cursor(inner, env, mut_env, loops)
      let inner_elem = match inner.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '.filter_map()' receiver is not an Iter",
          )
      }
      let out_elem = match chain.ty {
        ResIter(out) => out
        _ =>
          raise FrontendError(
            "internal lowering error: '.filter_map()' result is not an Iter",
          )
      }
      let closure = self.lower_as_value(
        fun, env, mut_env, loops, "iterator stage function",
      )
      IterFilterMapCursor(child, inner_elem, out_elem, closure, fun.ty)
    }
    TEIterMapWhile(inner, fun) => {
      let child = self.build_iter_cursor(inner, env, mut_env, loops)
      let inner_elem = match inner.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '.map_while()' receiver is not an Iter",
          )
      }
      let out_elem = match chain.ty {
        ResIter(out) => out
        _ =>
          raise FrontendError(
            "internal lowering error: '.map_while()' result is not an Iter",
          )
      }
      let closure = self.lower_as_value(
        fun, env, mut_env, loops, "iterator stage function",
      )
      let done_slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_map_while_done"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        done_slot,
      )
      IterMapWhileCursor(
        child,
        inner_elem,
        out_elem,
        closure,
        fun.ty,
        done_slot,
      )
    }
    TEIterFlatMap(inner, fun) => {
      let child = self.build_iter_cursor(inner, env, mut_env, loops)
      let inner_elem = match inner.ty {
        ResIter(elem) => elem
        _ =>
          raise FrontendError(
            "internal lowering error: '.flat_map()' receiver is not an Iter",
          )
      }
      let out_elem = match chain.ty {
        ResIter(out) => out
        _ =>
          raise FrontendError(
            "internal lowering error: '.flat_map()' result is not an Iter",
          )
      }
      let closure_ty = match fun.ty {
        ResFn(_, _) => fun.ty
        _ =>
          raise FrontendError(
            "internal lowering error: '.flat_map()' function is not a function value",
          )
      }
      let array_slot = self.builder.createAlloca(
        self.ptr_ty,
        name=self.fresh_name("iter_flat_map_inner_array"),
      )
      // Start with a fresh empty Array so `has_inner` is never the
      // only guard: the pull checks `has_inner` first, and the
      // empty placeholder is dropped when the first real inner
      // array replaces it.
      let placeholder = self.make_array_shell(
        self.alloc_array_payload(
          out_elem,
          (self.ctx.getConstInt32(0) : &@IR.Value),
        ),
        (self.ctx.getConstInt32(0) : &@IR.Value),
      )
      let _ = self.builder.createStore(placeholder, array_slot)
      let has_inner_slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_flat_map_has_inner"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        has_inner_slot,
      )
      let idx_slot = self.builder.createAlloca(
        self.i32_ty,
        name=self.fresh_name("iter_flat_map_inner_idx"),
      )
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(0) : &@IR.Value),
        idx_slot,
      )
      IterFlatMapCursor(
        child, inner_elem, out_elem, fun, closure_ty, array_slot, has_inner_slot,
        idx_slot,
      )
    }
    TECall(name, args) =>
      // A `#intrinsic` chain-root declaration (e.g.
      // `StringView::code_unit_iter`) returns an Iter but is never
      // called as a value: build the cursor from its synthesized
      // body with the receiver argument substituted for `self`.
      match self.iter_intrinsic_body(name, args) {
        Some(body) => return self.build_iter_cursor(body, env, mut_env, loops)
        None =>
          raise FrontendError(
            "internal lowering error: iterator chain call '\{name}' is not an Iter chain root",
          )
      }
    _ =>
      raise FrontendError(
        "internal lowering error: iterator chain has no source",
      )
  }
}

///|
/// Release the owned values held by a cursor drain: every source
/// array (for `TEIter`) and each stage closure. Terminals drop
/// everything in one pass at the merge block.
fn Lowerer::iter_cursor_cleanup(
  self : Lowerer,
  cursor : IterCursor,
) -> Unit raise {
  match cursor {
    IterSourceCursor(source, elem_ty) =>
      match source {
        IterArray(ptr, _, _, _) => self.drop_value(ResArray(elem_ty), ptr)
        // Borrowed child arrays stay owned by the container, so the
        // drain releases nothing for them. `HashMap::iter`'s pair
        // drain keeps the map alive in its `let mut` slot; a
        // `keys`/`values` drain took its own fresh reference to the
        // map and released it in setup.
        IterArrayBorrowed(_, _, _, owner_ty, owner) =>
          match (owner_ty, owner) {
            (Some(ty), Some(ptr)) => self.drop_value(ty, ptr)
            _ => ()
          }
        IterPair(_, _, _, _) | IterRange(_, _, _, _, _) => ()
        // The `TEIter` String drain holds its own fresh reference
        // to the string (taken by `lower_as_value` in setup);
        // release it here, like `IterArray`.
        IterString(ptr, _, _) => self.drop_value(ResString, ptr)
        // The view drain holds its own fresh reference to the view
        // (taken by `lower_as_value` in setup); releasing it
        // decref's the view's `buf`, so the backing array stays
        // alive for the whole pull loop, like `IterArray`. The
        // `moonbit_decref` drops the view's `buf` through its
        // layout entry.
        IterView(view_ptr, _, _, _, _, _, view_ty) =>
          self.drop_value(view_ty, view_ptr)
        // The `code_unit_iter` drain holds its own fresh StringView
        // reference (taken by `lower_as_value` in setup); releasing
        // it decref's the view's backing string.
        IterStringView(view_ptr, _, _, _, _) =>
          self.drop_value(ResStringView, view_ptr)
        // The `TEIter2` owned drain holds its own fresh reference to
        // the array / FixedArray / Bytes (taken by `lower_as_value`
        // in setup); release it here via the exact receiver type,
        // like `IterArray`.
        IterIndexed(base_ptr, _, _, base_ty, _) =>
          self.drop_value(base_ty, base_ptr)
        // The `TEIter2` view drain holds its own fresh reference to
        // the view (taken by `lower_as_value` in setup); releasing
        // it decref's the view's `buf`, so the backing payload
        // stays alive for the whole pull loop, like `IterView`.
        IterIndexedView(view_ptr, _, _, _, _, view_ty, _) =>
          self.drop_value(view_ty, view_ptr)
      }
    BorrowedCursor(_) => ()
    IterTakeCursor(_, inner) => self.iter_cursor_cleanup(inner)
    IterDropCursor(_, _, inner, _) => self.iter_cursor_cleanup(inner)
    IterZipCursor(left, right, _, _) => {
      self.iter_cursor_cleanup(left)
      self.iter_cursor_cleanup(right)
    }
    IterConcatCursor(first, second, _, _) => {
      self.iter_cursor_cleanup(first)
      self.iter_cursor_cleanup(second)
    }
    IterMapCursor(inner, _, _, closure, closure_ty) => {
      self.drop_value(closure_ty, closure)
      self.iter_cursor_cleanup(inner)
    }
    IterFilterCursor(inner, _, closure, closure_ty) => {
      self.drop_value(closure_ty, closure)
      self.iter_cursor_cleanup(inner)
    }
    IterTakeWhileCursor(inner, _, closure, closure_ty, _) => {
      self.drop_value(closure_ty, closure)
      self.iter_cursor_cleanup(inner)
    }
    IterDropWhileCursor(inner, _, closure, closure_ty, _) => {
      self.drop_value(closure_ty, closure)
      self.iter_cursor_cleanup(inner)
    }
    IterFilterMapCursor(inner, _, _, closure, closure_ty) => {
      self.drop_value(closure_ty, closure)
      self.iter_cursor_cleanup(inner)
    }
    IterMapWhileCursor(inner, _, _, closure, closure_ty, _) => {
      self.drop_value(closure_ty, closure)
      self.iter_cursor_cleanup(inner)
    }
    IterFlatMapCursor(inner, _, out_elem, _, _, array_slot, _, _) => {
      // Release the current inner array (placeholder or last
      // materialized one); the closure itself is inlined, so
      // there is no closure environment to drop.
      let current = self.builder.createLoad(self.ptr_ty, array_slot)
      self.drop_value(ResArray(out_elem), current)
      self.iter_cursor_cleanup(inner)
    }
    IterConstrCursor(closure, _, closure_ty) =>
      self.drop_value(closure_ty, closure)
  }
}

///|
/// Pull one value through a cursor. On success the insertion point
/// is left in `elem_bb` with a fresh owned reference returned as
/// `Some`; on exhaustion it is left in `merge_bb` and `None` is
/// returned. `map`/`filter` stages are lazy: their closures run
/// only when the drain pulls. `take`/`drop`/`zip`/`concat` state
/// lives in the cursor slots.
fn Lowerer::iter_pull_cursor(
  self : Lowerer,
  cursor : IterCursor,
  elem_bb : @IR.BasicBlock,
  merge_bb : @IR.BasicBlock,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  match cursor {
    IterSourceCursor(source, elem_ty) =>
      self.iter_pull_source(source, elem_ty, elem_bb, merge_bb)
    IterConstrCursor(closure, elem_ty, _) => {
      // Call the next-closure once: `Some(x)` (header tag 0) yields
      // `x` in `elem_bb`; `None` (tag 1) exhausts in `merge_bb`.
      // The `Option` shell is dropped on both paths.
      let func = self.builder.getInsertFunction()
      let call_bb = self.add_block(func, "iter_constr_call")
      let _ = self.builder.createBr(call_bb)
      self.builder.setInsertPoint(call_bb)
      let option_ty = ResEnum("Option__" + encode_ty_key(res_to_ty(elem_ty)))
      let result = match
        self.call_closure_value_with(closure, [], [], option_ty) {
        Some(v) => v
        None =>
          raise FrontendError(
            "internal lowering error: iterator constructor produced no value",
          )
      }
      let tag = self.meta_tag_value(result)
      let is_some = self.builder.createICmpEQ(
        tag,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      )
      let some_bb = self.add_block(func, "iter_constr_some")
      let none_bb = self.add_block(func, "iter_constr_none")
      if !self.block_terminated() {
        let _ = self.builder.createCondBr(is_some, some_bb, none_bb)
      }
      self.builder.setInsertPoint(some_bb)
      let payload_ty = self.variant_payload_type([res_to_ty(elem_ty)])
      let payload = self.builder.createLoad(
        self.value_type(elem_ty),
        self.struct_field_ptr(result, payload_ty, 0),
      )
      self.drop_value(option_ty, result)
      if !self.block_terminated() {
        let _ = self.builder.createBr(elem_bb)
      }
      self.builder.setInsertPoint(none_bb)
      self.drop_value(option_ty, result)
      if !self.block_terminated() {
        let _ = self.builder.createBr(merge_bb)
      }
      self.builder.setInsertPoint(elem_bb)
      Some(payload)
    }
    BorrowedCursor(inner) =>
      self.iter_pull_cursor(inner, elem_bb, merge_bb, env, mut_env, loops)
    IterTakeCursor(slot, inner) => {
      let func = self.builder.getInsertFunction()
      let cond_bb = self.add_block(func, "iter_take_cond")
      let _ = self.builder.createBr(cond_bb)
      self.builder.setInsertPoint(cond_bb)
      let remaining = self.builder.createLoad(self.i32_ty, slot)
      let has_more = self.builder.createICmpSGT(
        remaining,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      )
      let take_bb = self.add_block(func, "iter_take_body")
      let _ = self.builder.createCondBr(has_more, take_bb, merge_bb)
      self.builder.setInsertPoint(take_bb)
      let pulled = self.iter_pull_cursor(
        inner, elem_bb, merge_bb, env, mut_env, loops,
      )
      match pulled {
        Some(value) => {
          self.builder.setInsertPoint(elem_bb)
          let cur = self.builder.createLoad(self.i32_ty, slot)
          let _ = self.builder.createStore(
            self.builder.createSub(
              cur,
              (self.ctx.getConstInt32(1) : &@IR.Value),
            ),
            slot,
          )
          Some(value)
        }
        None => None
      }
    }
    IterDropCursor(slot, done_slot, inner, inner_elem) => {
      // First pull: skip `remaining` elements (looping on
      // `skip_bb` until the counter hits zero or `inner` runs
      // dry), then fall through to a plain pull. Later pulls go
      // straight to `inner`. The kept pull and the plain pull
      // converge on `elem_bb` through `kept_slot`.
      let func = self.builder.getInsertFunction()
      let kept_slot = self.builder.createAlloca(
        self.value_type(inner_elem),
        name=self.fresh_name("iter_drop_kept"),
      )
      let check_bb = self.add_block(func, "iter_drop_check")
      let _ = self.builder.createBr(check_bb)
      self.builder.setInsertPoint(check_bb)
      let done = self.builder.createLoad(self.i32_ty, done_slot)
      let done_flag = self.builder.createICmpSGT(
        done,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      )
      let skip_bb = self.add_block(func, "iter_drop_skip")
      let plain_bb = self.add_block(func, "iter_drop_plain")
      let _ = self.builder.createCondBr(done_flag, plain_bb, skip_bb)
      // Skip loop: pull one element, decrement, re-enter.
      self.builder.setInsertPoint(skip_bb)
      let cond_bb = self.add_block(func, "iter_drop_cond")
      let _ = self.builder.createBr(cond_bb)
      self.builder.setInsertPoint(cond_bb)
      let cur = self.builder.createLoad(self.i32_ty, slot)
      let has = self.builder.createICmpSGT(
        cur,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      )
      let drop_one_bb = self.add_block(func, "iter_drop_one")
      let again_bb = self.add_block(func, "iter_drop_again")
      let skipped_bb = self.add_block(func, "iter_drop_skipped")
      let _ = self.builder.createCondBr(has, drop_one_bb, skipped_bb)
      self.builder.setInsertPoint(drop_one_bb)
      let pulled = self.iter_pull_cursor(
        inner, again_bb, merge_bb, env, mut_env, loops,
      )
      match pulled {
        Some(value) => {
          self.builder.setInsertPoint(again_bb)
          let after = self.builder.createLoad(self.i32_ty, slot)
          let _ = self.builder.createStore(
            self.builder.createSub(
              after,
              (self.ctx.getConstInt32(1) : &@IR.Value),
            ),
            slot,
          )
          self.drop_value(inner_elem, value)
          let _ = self.builder.createBr(cond_bb)
        }
        None => ()
      }
      // Skip finished: mark done, then pull the first kept element.
      self.builder.setInsertPoint(skipped_bb)
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(1) : &@IR.Value),
        done_slot,
      )
      let kept_elem_bb = self.add_block(func, "iter_drop_kept_elem")
      let kept = self.iter_pull_cursor(
        inner, kept_elem_bb, merge_bb, env, mut_env, loops,
      )
      match kept {
        Some(value) => {
          self.builder.setInsertPoint(kept_elem_bb)
          let _ = self.builder.createStore(value, kept_slot)
          let _ = self.builder.createBr(elem_bb)
        }
        None => ()
      }
      // Later pulls go straight to `inner`. `plain_bb` is reached
      // at runtime when the done flag is set; emit its body
      // unconditionally (the recursive pull above only describes
      // the first-pull path at lowering time).
      self.builder.setInsertPoint(plain_bb)
      let plain_elem_bb = self.add_block(func, "iter_drop_plain_elem")
      let plain = self.iter_pull_cursor(
        inner, plain_elem_bb, merge_bb, env, mut_env, loops,
      )
      match plain {
        Some(value) => {
          self.builder.setInsertPoint(plain_elem_bb)
          let _ = self.builder.createStore(value, kept_slot)
          let _ = self.builder.createBr(elem_bb)
        }
        None => ()
      }
      self.builder.setInsertPoint(elem_bb)
      Some(self.builder.createLoad(self.value_type(inner_elem), kept_slot))
    }
    IterZipCursor(left, right, left_ty, right_ty) => {
      // Runtime exhaustion branches straight to the done blocks
      // inside the recursive pulls, so the done blocks are
      // terminated here unconditionally: the compile-time
      // `Some`/`None` result of a recursive call only describes
      // the success path at lowering time. The pair is built in
      // its own block and converged into `elem_bb`.
      let func = self.builder.getInsertFunction()
      let left_bb = self.add_block(func, "iter_zip_left")
      let right_bb = self.add_block(func, "iter_zip_right")
      let left_done_bb = self.add_block(func, "iter_zip_left_done")
      let right_done_bb = self.add_block(func, "iter_zip_right_done")
      let pair_bb = self.add_block(func, "iter_zip_pair")
      let pair_slot = self.builder.createAlloca(
        self.ptr_ty,
        name=self.fresh_name("iter_zip_pair"),
      )
      let first = self.iter_pull_cursor(
        left, left_bb, left_done_bb, env, mut_env, loops,
      )
      match first {
        Some(x) => {
          self.builder.setInsertPoint(left_bb)
          let second = self.iter_pull_cursor(
            right, right_bb, right_done_bb, env, mut_env, loops,
          )
          match second {
            Some(y) => {
              self.builder.setInsertPoint(right_bb)
              let pair_ty = self.tuple_payload_type([left_ty, right_ty])
              let pair_ptr = self.call_runtime_ptr("mb_regular_make_raw", [
                (
                  self.ctx.getConstInt32(
                    self.tuple_layout_id_of([left_ty, right_ty]),
                  ) : &@IR.Value),
                self.ctx.getConstInt32(
                  self.builder
                  .getInsertFunction()
                  .getModule()
                  .getDataLayout()
                  .getTypeAllocSize((pair_ty : &@IR.Type)),
                ),
              ])
              let _ = self.builder.createStore(
                x,
                self.struct_field_ptr(pair_ptr, pair_ty, 0),
              )
              let _ = self.builder.createStore(
                y,
                self.struct_field_ptr(pair_ptr, pair_ty, 1),
              )
              let _ = self.builder.createStore(pair_ptr, pair_slot)
              let _ = self.builder.createBr(pair_bb)
            }
            None => ()
          }
          // `right_done_bb` is reached at runtime whenever the
          // right pull exhausts; terminate it unconditionally. The
          // left element was already pulled, so drop it here
          // before reporting exhaustion through `merge_bb`.
          self.builder.setInsertPoint(right_done_bb)
          self.drop_value(left_ty, x)
          if !self.block_terminated() {
            let _ = self.builder.createBr(merge_bb)
          }
        }
        None => ()
      }
      // `left_done_bb` is reached at runtime whenever the left
      // pull exhausts; terminate it unconditionally.
      self.builder.setInsertPoint(left_done_bb)
      if !self.block_terminated() {
        let _ = self.builder.createBr(merge_bb)
      }
      self.builder.setInsertPoint(pair_bb)
      let pair_ptr = self.builder.createLoad(self.ptr_ty, pair_slot)
      let _ = self.builder.createBr(elem_bb)
      self.builder.setInsertPoint(elem_bb)
      Some(pair_ptr)
    }
    IterConcatCursor(first, second, flag_slot, elem_ty) => {
      // Pull from `first` until it is exhausted (flipping the flag
      // slot), then from `second`. Both success paths converge on
      // `elem_bb` through `value_slot`: the recursive pulls emit
      // into their own blocks, so the value cannot be returned
      // directly from both arms.
      let func = self.builder.getInsertFunction()
      let value_slot = self.builder.createAlloca(
        self.value_type(elem_ty),
        name=self.fresh_name("iter_concat_value"),
      )
      let check_bb = self.add_block(func, "iter_concat_check")
      let _ = self.builder.createBr(check_bb)
      self.builder.setInsertPoint(check_bb)
      let flag = self.builder.createLoad(self.i32_ty, flag_slot)
      let in_second = self.builder.createICmpSGT(
        flag,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      )
      let first_bb = self.add_block(func, "iter_concat_first")
      let second_bb = self.add_block(func, "iter_concat_second")
      let _ = self.builder.createCondBr(in_second, second_bb, first_bb)
      let first_elem_bb = self.add_block(func, "iter_concat_first_elem")
      self.builder.setInsertPoint(first_bb)
      let pulled = self.iter_pull_cursor(
        first, first_elem_bb, second_bb, env, mut_env, loops,
      )
      match pulled {
        Some(value) => {
          self.builder.setInsertPoint(first_elem_bb)
          let _ = self.builder.createStore(value, value_slot)
          let _ = self.builder.createBr(elem_bb)
        }
        None => ()
      }
      // `second_bb` is reached at runtime both when the flag says
      // "already in second" and when the `first` pull exhausts.
      self.builder.setInsertPoint(second_bb)
      let _ = self.builder.createStore(
        (self.ctx.getConstInt32(1) : &@IR.Value),
        flag_slot,
      )
      let second_elem_bb = self.add_block(func, "iter_concat_second_elem")
      let next = self.iter_pull_cursor(
        second, second_elem_bb, merge_bb, env, mut_env, loops,
      )
      match next {
        Some(value) => {
          self.builder.setInsertPoint(second_elem_bb)
          let _ = self.builder.createStore(value, value_slot)
          let _ = self.builder.createBr(elem_bb)
        }
        None => ()
      }
      self.builder.setInsertPoint(elem_bb)
      Some(self.builder.createLoad(self.value_type(elem_ty), value_slot))
    }
    IterMapCursor(inner, inner_ty, ret_ty, closure, _) => {
      let mapped_bb = self.add_block(
        self.builder.getInsertFunction(),
        "iter_map",
      )
      let pulled = self.iter_pull_cursor(
        inner, mapped_bb, merge_bb, env, mut_env, loops,
      )
      match pulled {
        Some(value) => {
          self.builder.setInsertPoint(mapped_bb)
          let mapped = match
            self.call_closure_value_with(closure, [value], [inner_ty], ret_ty) {
            Some(v) => v
            None =>
              raise FrontendError(
                "internal lowering error: iterator '.map()' produced no value",
              )
          }
          // The closure's parameter scope already dropped `value`.
          if !self.block_terminated() {
            let _ = self.builder.createBr(elem_bb)
          }
          self.builder.setInsertPoint(elem_bb)
          Some(self.normalize_int16(mapped, ret_ty))
        }
        None => None
      }
    }
    IterFilterCursor(inner, inner_ty, closure, _) => {
      let skip_bb = self.add_block(
        self.builder.getInsertFunction(),
        "iter_filter_skip",
      )
      let kept_bb = self.add_block(
        self.builder.getInsertFunction(),
        "iter_filter_kept",
      )
      let reject_bb = self.add_block(
        self.builder.getInsertFunction(),
        "iter_filter_reject",
      )
      let _ = self.builder.createBr(skip_bb)
      self.builder.setInsertPoint(skip_bb)
      let pulled = self.iter_pull_cursor(
        inner, kept_bb, merge_bb, env, mut_env, loops,
      )
      match pulled {
        Some(value) => {
          self.builder.setInsertPoint(kept_bb)
          let keep = match
            self.call_closure_value_with(closure, [value], [inner_ty], ResBool) {
            Some(v) => v
            None =>
              raise FrontendError(
                "internal lowering error: iterator '.filter()' produced no value",
              )
          }
          if !self.block_terminated() {
            let _ = self.builder.createCondBr(keep, elem_bb, reject_bb)
          }
          self.builder.setInsertPoint(reject_bb)
          // Rejected: the predicate's parameter scope already
          // dropped the element; pull the next one.
          let _ = self.builder.createBr(skip_bb)
          self.builder.setInsertPoint(elem_bb)
          // The predicate consumed its argument reference; re-incref
          // for the caller.
          self.incref(inner_ty, value)
          Some(value)
        }
        None => None
      }
    }
    IterTakeWhileCursor(inner, inner_ty, closure, _, done_slot) => {
      // First pull after a failure goes straight to `merge_bb`
      // (the `done` slot is set). Otherwise pull one element,
      // test it, and either yield it or mark done and exhaust.
      let func = self.builder.getInsertFunction()
      let check_bb = self.add_block(func, "iter_take_while_check")
      let _ = self.builder.createBr(check_bb)
      self.builder.setInsertPoint(check_bb)
      let done = self.builder.createLoad(self.i32_ty, done_slot)
      let is_done = self.builder.createICmpSGT(
        done,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      )
      let pull_bb = self.add_block(func, "iter_take_while_pull")
      let _ = self.builder.createCondBr(is_done, merge_bb, pull_bb)
      self.builder.setInsertPoint(pull_bb)
      let elem_test_bb = self.add_block(func, "iter_take_while_test")
      let pulled = self.iter_pull_cursor(
        inner, elem_test_bb, merge_bb, env, mut_env, loops,
      )
      match pulled {
        Some(value) => {
          self.builder.setInsertPoint(elem_test_bb)
          let keep = match
            self.call_closure_value_with(closure, [value], [inner_ty], ResBool) {
            Some(v) => v
            None =>
              raise FrontendError(
                "internal lowering error: iterator '.take_while()' produced no value",
              )
          }
          let fail_bb = self.add_block(func, "iter_take_while_fail")
          if !self.block_terminated() {
            let _ = self.builder.createCondBr(keep, elem_bb, fail_bb)
          }
          self.builder.setInsertPoint(fail_bb)
          // First failing element: consumed by the predicate's
          // parameter scope, iteration stops permanently.
          let _ = self.builder.createStore(
            (self.ctx.getConstInt32(1) : &@IR.Value),
            done_slot,
          )
          if !self.block_terminated() {
            let _ = self.builder.createBr(merge_bb)
          }
          self.builder.setInsertPoint(elem_bb)
          self.incref(inner_ty, value)
          Some(value)
        }
        None => None
      }
    }
    IterDropWhileCursor(inner, inner_ty, closure, _, done_slot) => {
      // First pull: skip while the predicate holds, then yield the
      // first failing element (consumed by the predicate; re-incref
      // for the caller). Later pulls go straight to `inner`.
      let func = self.builder.getInsertFunction()
      let kept_slot = self.builder.createAlloca(
        self.value_type(inner_ty),
        name=self.fresh_name("iter_drop_while_kept"),
      )
      let check_bb = self.add_block(func, "iter_drop_while_check")
      let _ = self.builder.createBr(check_bb)
      self.builder.setInsertPoint(check_bb)
      let done = self.builder.createLoad(self.i32_ty, done_slot)
      let is_done = self.builder.createICmpSGT(
        done,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      )
      let skip_bb = self.add_block(func, "iter_drop_while_skip")
      let plain_bb = self.add_block(func, "iter_drop_while_plain")
      let _ = self.builder.createCondBr(is_done, plain_bb, skip_bb)
      self.builder.setInsertPoint(skip_bb)
      let cond_bb = self.add_block(func, "iter_drop_while_cond")
      let _ = self.builder.createBr(cond_bb)
      self.builder.setInsertPoint(cond_bb)
      let test_bb = self.add_block(func, "iter_drop_while_test")
      let pulled = self.iter_pull_cursor(
        inner, test_bb, merge_bb, env, mut_env, loops,
      )
      match pulled {
        Some(value) => {
          self.builder.setInsertPoint(test_bb)
          let drop_it = match
            self.call_closure_value_with(closure, [value], [inner_ty], ResBool) {
            Some(v) => v
            None =>
              raise FrontendError(
                "internal lowering error: iterator '.drop_while()' produced no value",
              )
          }
          let again_bb = self.add_block(func, "iter_drop_while_again")
          let kept_bb = self.add_block(func, "iter_drop_while_kept")
          if !self.block_terminated() {
            let _ = self.builder.createCondBr(drop_it, again_bb, kept_bb)
          }
          self.builder.setInsertPoint(again_bb)
          if !self.block_terminated() {
            let _ = self.builder.createBr(cond_bb)
          }
          self.builder.setInsertPoint(kept_bb)
          let _ = self.builder.createStore(
            (self.ctx.getConstInt32(1) : &@IR.Value),
            done_slot,
          )
          self.incref(inner_ty, value)
          let _ = self.builder.createStore(value, kept_slot)
          if !self.block_terminated() {
            let _ = self.builder.createBr(elem_bb)
          }
        }
        None => ()
      }
      self.builder.setInsertPoint(plain_bb)
      let plain_elem_bb = self.add_block(func, "iter_drop_while_plain_elem")
      let plain = self.iter_pull_cursor(
        inner, plain_elem_bb, merge_bb, env, mut_env, loops,
      )
      match plain {
        Some(value) => {
          self.builder.setInsertPoint(plain_elem_bb)
          let _ = self.builder.createStore(value, kept_slot)
          if !self.block_terminated() {
            let _ = self.builder.createBr(elem_bb)
          }
        }
        None => ()
      }
      self.builder.setInsertPoint(elem_bb)
      Some(self.builder.createLoad(self.value_type(inner_ty), kept_slot))
    }
    IterFilterMapCursor(inner, inner_ty, out_ty, closure, _) => {
      // Loop over `inner`: call `f`, yield the `Some` payload,
      // skip `None` results. The `Some`/`None` test reads the
      // header tag (0 = `Some`, 1 = `None`, mirroring
      // `TECharFromInt` materialization); the enum object is
      // dropped after its payload is extracted.
      let func = self.builder.getInsertFunction()
      let skip_bb = self.add_block(func, "iter_filter_map_skip")
      let _ = self.builder.createBr(skip_bb)
      self.builder.setInsertPoint(skip_bb)
      let call_bb = self.add_block(func, "iter_filter_map_call")
      let pulled = self.iter_pull_cursor(
        inner, call_bb, merge_bb, env, mut_env, loops,
      )
      match pulled {
        Some(value) => {
          self.builder.setInsertPoint(call_bb)
          let option_ty = ResEnum("Option__" + encode_ty_key(res_to_ty(out_ty)))
          let result = match
            self.call_closure_value_with(
              closure,
              [value],
              [inner_ty],
              option_ty,
            ) {
            Some(v) => v
            None =>
              raise FrontendError(
                "internal lowering error: iterator '.filter_map()' produced no value",
              )
          }
          let tag = self.meta_tag_value(result)
          let is_some = self.builder.createICmpEQ(
            tag,
            (self.ctx.getConstInt32(0) : &@IR.Value),
          )
          let some_bb = self.add_block(func, "iter_filter_map_some")
          let none_bb = self.add_block(func, "iter_filter_map_none")
          if !self.block_terminated() {
            let _ = self.builder.createCondBr(is_some, some_bb, none_bb)
          }
          self.builder.setInsertPoint(some_bb)
          let payload_ty = self.variant_payload_type([res_to_ty(out_ty)])
          let payload = self.builder.createLoad(
            self.value_type(out_ty),
            self.struct_field_ptr(result, payload_ty, 0),
          )
          self.drop_value(option_ty, result)
          if !self.block_terminated() {
            let _ = self.builder.createBr(elem_bb)
          }
          self.builder.setInsertPoint(none_bb)
          self.drop_value(option_ty, result)
          if !self.block_terminated() {
            let _ = self.builder.createBr(skip_bb)
          }
          self.builder.setInsertPoint(elem_bb)
          Some(payload)
        }
        None => None
      }
    }
    IterMapWhileCursor(inner, inner_ty, out_ty, closure, _, done_slot) => {
      // Like `take_while`, a `done` slot short-circuits later pulls
      // straight to `merge_bb` without touching `inner`. Otherwise
      // pull one element, call `f`, and yield the `Some` payload;
      // the first `None` consumes its element, flips `done`, and
      // exhausts. The `Some`/`None` test reads the header tag (0 =
      // `Some`, 1 = `None`), mirroring `filter_map`.
      let func = self.builder.getInsertFunction()
      let check_bb = self.add_block(func, "iter_map_while_check")
      let _ = self.builder.createBr(check_bb)
      self.builder.setInsertPoint(check_bb)
      let done = self.builder.createLoad(self.i32_ty, done_slot)
      let is_done = self.builder.createICmpSGT(
        done,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      )
      let pull_bb = self.add_block(func, "iter_map_while_pull")
      let _ = self.builder.createCondBr(is_done, merge_bb, pull_bb)
      self.builder.setInsertPoint(pull_bb)
      let call_bb = self.add_block(func, "iter_map_while_call")
      let pulled = self.iter_pull_cursor(
        inner, call_bb, merge_bb, env, mut_env, loops,
      )
      match pulled {
        Some(value) => {
          self.builder.setInsertPoint(call_bb)
          let option_ty = ResEnum("Option__" + encode_ty_key(res_to_ty(out_ty)))
          let result = match
            self.call_closure_value_with(
              closure,
              [value],
              [inner_ty],
              option_ty,
            ) {
            Some(v) => v
            None =>
              raise FrontendError(
                "internal lowering error: iterator '.map_while()' produced no value",
              )
          }
          let tag = self.meta_tag_value(result)
          let is_some = self.builder.createICmpEQ(
            tag,
            (self.ctx.getConstInt32(0) : &@IR.Value),
          )
          let some_bb = self.add_block(func, "iter_map_while_some")
          let none_bb = self.add_block(func, "iter_map_while_none")
          if !self.block_terminated() {
            let _ = self.builder.createCondBr(is_some, some_bb, none_bb)
          }
          self.builder.setInsertPoint(some_bb)
          let payload_ty = self.variant_payload_type([res_to_ty(out_ty)])
          let payload = self.builder.createLoad(
            self.value_type(out_ty),
            self.struct_field_ptr(result, payload_ty, 0),
          )
          // Take the payload's own reference before releasing the
          // enum shell: `moonbit_drop_object` drops counted payload
          // fields when the shell is the last reference, so without
          // this incref a counted `Some` payload would be freed
          // and then returned dangling.
          self.incref(out_ty, payload)
          self.drop_value(option_ty, result)
          if !self.block_terminated() {
            let _ = self.builder.createBr(elem_bb)
          }
          self.builder.setInsertPoint(none_bb)
          // First `None`: the element was already consumed by the
          // closure's parameter scope; drop the `None` shell, lock
          // iteration permanently, and exhaust.
          self.drop_value(option_ty, result)
          let _ = self.builder.createStore(
            (self.ctx.getConstInt32(1) : &@IR.Value),
            done_slot,
          )
          if !self.block_terminated() {
            let _ = self.builder.createBr(merge_bb)
          }
          self.builder.setInsertPoint(elem_bb)
          Some(self.normalize_int16(payload, out_ty))
        }
        None => None
      }
    }
    IterFlatMapCursor(
      inner,
      inner_ty,
      out_ty,
      fun,
      _,
      array_slot,
      has_inner_slot,
      idx_slot,
    ) => {
      // Yield from the current inner array while it has elements.
      // When exhausted (or on the first pull), advance the outer
      // cursor, inline `f` to materialize the next inner chain
      // into a fresh Array, and start yielding from it. An empty
      // inner array loops back to advance the outer cursor again.
      let func = self.builder.getInsertFunction()
      let value_slot = self.builder.createAlloca(
        self.value_type(out_ty),
        name=self.fresh_name("iter_flat_map_value"),
      )
      let check_bb = self.add_block(func, "iter_flat_map_check")
      let _ = self.builder.createBr(check_bb)
      self.builder.setInsertPoint(check_bb)
      let has_inner = self.builder.createLoad(self.i32_ty, has_inner_slot)
      let has_flag = self.builder.createICmpSGT(
        has_inner,
        (self.ctx.getConstInt32(0) : &@IR.Value),
      )
      let yield_bb = self.add_block(func, "iter_flat_map_yield")
      let advance_bb = self.add_block(func, "iter_flat_map_advance")
      let _ = self.builder.createCondBr(has_flag, yield_bb, advance_bb)
      // Yield path: idx < length of the current inner array?
      self.builder.setInsertPoint(yield_bb)
      let array_ptr = self.builder.createLoad(self.ptr_ty, array_slot)
      let len_value = self.array_len_value(array_ptr)
      let idx_value = self.builder.createLoad(self.i32_ty, idx_slot)
      let cmp_lhs = idx_value
      let cmp_rhs = len_value
      let has_elem = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
      let elem_bb2 = self.add_block(func, "iter_flat_map_elem")
      let _ = self.builder.createCondBr(has_elem, elem_bb2, advance_bb)
      self.builder.setInsertPoint(elem_bb2)
      let next_idx = self.builder.createAdd(
        idx_value,
        (self.ctx.getConstInt32(1) : &@IR.Value),
      )
      let _ = self.builder.createStore(next_idx, idx_slot)
      let element = self.builder.createLoad(
        self.elem_type(out_ty),
        self.array_element_ptr(array_ptr, self.elem_type(out_ty), idx_value),
      )
      self.incref(out_ty, element)
      let _ = self.builder.createStore(element, value_slot)
      if !self.block_terminated() {
        let _ = self.builder.createBr(elem_bb)
      }
      // Advance path: pull the next outer element and materialize
      // its inner chain. The previous inner array is dropped here
      // (it is exhausted, so dropping only the array shell is
      // safe: elements were incref'd out of it on yield).
      self.builder.setInsertPoint(advance_bb)
      let outer_elem_bb = self.add_block(func, "iter_flat_map_outer")
      let outer = self.iter_pull_cursor(
        inner, outer_elem_bb, merge_bb, env, mut_env, loops,
      )
      match outer {
        Some(outer_value) => {
          self.builder.setInsertPoint(outer_elem_bb)
          let materialized = self.materialize_flat_map_inner(
            fun, outer_value, inner_ty, out_ty, env, mut_env, loops,
          )
          let old_array = self.builder.createLoad(self.ptr_ty, array_slot)
          self.drop_value(ResArray(out_ty), old_array)
          let _ = self.builder.createStore(materialized, array_slot)
          let _ = self.builder.createStore(
            (self.ctx.getConstInt32(1) : &@IR.Value),
            has_inner_slot,
          )
          let _ = self.builder.createStore(
            (self.ctx.getConstInt32(0) : &@IR.Value),
            idx_slot,
          )
          if !self.block_terminated() {
            let _ = self.builder.createBr(check_bb)
          }
        }
        None => ()
      }
      self.builder.setInsertPoint(elem_bb)
      Some(self.builder.createLoad(self.value_type(out_ty), value_slot))
    }
  }
}

///|
/// Inline a `flat_map` closure body for one outer element: bind the
/// parameter to `outer_value`, lower the body (which must produce an
/// Iter chain — see the typecheck of `SIterFlatMap`), then drain
/// that chain into a fresh `Array[out_ty]` and return it. The
/// outer element's fresh reference is consumed by the parameter
/// scope (dropped on exit, mirroring `lower_closure`'s parameter
/// scope). The inner chain is materialized eagerly for this outer
/// element: the drain yields every inner element before the outer
/// cursor advances, exactly as core's `flat_map` does, only the
/// timing of inner-chain evaluation is earlier than core's
/// pull-on-demand (observable only through side effects in inner
/// chains, which the subset's pure stage closures do not have).
fn Lowerer::materialize_flat_map_inner(
  self : Lowerer,
  fun : TypedExpr,
  outer_value : &@IR.Value,
  inner_ty : ResTy,
  out_ty : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value raise {
  let (params, body) = match fun.kind {
    TEClosure(params, _, body, _) => (params, body)
    _ =>
      raise FrontendError(
        "internal lowering error: '.flat_map()' function is not a closure literal",
      )
  }
  if params.length() != 1 {
    raise FrontendError(
      "internal lowering error: '.flat_map()' function must take one argument",
    )
  }
  let (param_name, param_ty) = params[0]
  let body_env = env.copy()
  body_env.set(param_name, outer_value)
  let param_scope : Array[OwnedBinding] = []
  if is_counted_ty(inner_ty) {
    param_scope.push({
      ty: inner_ty,
      value: Some(outer_value),
      slot: None,
      cursor: None,
    })
  }
  let depth_before = self.drop_scopes.length()
  self.drop_scopes.push(param_scope)
  // The body is an Iter chain (typecheck guarantees `ResIter`):
  // drain it through the collect terminal, which builds its own
  // cursor and returns a fresh Array. The parameter scope is
  // dropped after the drain, mirroring `lower_closure`.
  let collected = self.lower_iter_collect(body, body_env, mut_env, loops)
  if !self.block_terminated() {
    self.drop_scope(param_scope)
    if self.drop_scopes.length() > depth_before {
      let _ = self.pop_scope()
    }
  }
  match collected {
    Some(array) => array
    None =>
      raise FrontendError(
        "internal lowering error: '.flat_map()' closure body produced no array",
      )
  }
}

///|
/// Lower `it.collect()` / `it.to_array()`: drain the cursor into a
/// fresh `Array[T]` via the `mb_array_push_*` runtime helpers.
fn Lowerer::lower_iter_collect(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResIter(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.collect()' target is not an Iter",
      )
  }
  let cursor = self.build_iter_cursor(target, env, mut_env, loops)
  let func = self.builder.getInsertFunction()
  // Start from an empty shell; each pulled element is pushed
  // in place with `mb_array_push_inplace` (copy-on-write), so
  // the result is a `{ buf, len }` shell throughout.
  let result_ptr = self.make_array_shell(
    self.alloc_array_payload(elem_ty, (self.ctx.getConstInt32(0) : &@IR.Value)),
    (self.ctx.getConstInt32(0) : &@IR.Value),
  )
  let result_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("iter_collect_result"),
  )
  let _ = self.builder.createStore(result_ptr, result_slot)
  let cond_bb = self.add_block(func, "iter_collect_cond")
  let body_bb = self.add_block(func, "iter_collect_body")
  let merge_bb = self.add_block(func, "iter_collect_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let pulled = self.iter_pull_cursor(
    cursor, body_bb, merge_bb, env, mut_env, loops,
  )
  match pulled {
    Some(value) => {
      self.builder.setInsertPoint(body_bb)
      let current = self.builder.createLoad(self.ptr_ty, result_slot)
      self.iter_push_element_inplace(elem_ty, current, value)
      let _ = self.builder.createBr(cond_bb)
    }
    None => ()
  }
  self.builder.setInsertPoint(merge_bb)
  self.iter_cursor_cleanup(cursor)
  Some(self.builder.createLoad(self.ptr_ty, result_slot))
}

///|
/// Lower `it.count()` / `it.length()`: drain the cursor counting
/// elements.
fn Lowerer::lower_iter_count(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResIter(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.count()' target is not an Iter",
      )
  }
  let cursor = self.build_iter_cursor(target, env, mut_env, loops)
  let func = self.builder.getInsertFunction()
  let count_slot = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("iter_count"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    count_slot,
  )
  let cond_bb = self.add_block(func, "iter_count_cond")
  let body_bb = self.add_block(func, "iter_count_body")
  let merge_bb = self.add_block(func, "iter_count_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let pulled = self.iter_pull_cursor(
    cursor, body_bb, merge_bb, env, mut_env, loops,
  )
  match pulled {
    Some(value) => {
      self.builder.setInsertPoint(body_bb)
      let current = self.builder.createLoad(self.i32_ty, count_slot)
      let _ = self.builder.createStore(
        self.builder.createAdd(
          current,
          (self.ctx.getConstInt32(1) : &@IR.Value),
        ),
        count_slot,
      )
      self.drop_value(elem_ty, value)
      let _ = self.builder.createBr(cond_bb)
    }
    None => ()
  }
  self.builder.setInsertPoint(merge_bb)
  self.iter_cursor_cleanup(cursor)
  Some(self.builder.createLoad(self.i32_ty, count_slot))
}

///|
/// Lower `it.next()` (core `Iter::next` / `Iter2::next`): a single
/// pull. On success the pulled element is wrapped in `Some`, on
/// exhaustion the result is `None`; the two arms converge on the
/// merge block through a result slot and the cursor is cleaned up
/// there. No cursor state is retained after this call, matching the
/// chain-expression model (Iter values cannot be bound).
fn Lowerer::lower_iter_next(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResIter(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.next()' target is not an Iter",
      )
  }
  let cursor = self.build_iter_cursor(target, env, mut_env, loops)
  let func = self.builder.getInsertFunction()
  let cond_bb = self.add_block(func, "iter_next_cond")
  let some_bb = self.add_block(func, "iter_next_some")
  let none_bb = self.add_block(func, "iter_next_none")
  let merge_bb = self.add_block(func, "iter_next_merge")
  let result_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("iter_next_result"),
  )
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let pulled = self.iter_pull_cursor(
    cursor, some_bb, none_bb, env, mut_env, loops,
  )
  match pulled {
    Some(value) => {
      self.builder.setInsertPoint(some_bb)
      let _ = self.builder.createStore(
        self.make_option_value(elem_ty, Some(value)),
        result_slot,
      )
      let _ = self.builder.createBr(merge_bb)
    }
    None => ()
  }
  self.builder.setInsertPoint(none_bb)
  let _ = self.builder.createStore(
    self.make_option_value(elem_ty, None),
    result_slot,
  )
  if !self.block_terminated() {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.iter_cursor_cleanup(cursor)
  Some(self.builder.createLoad(self.ptr_ty, result_slot))
}

///|
/// Lower `it.each(f)` on an `Iter[(X, Y)]` (core `Iter2::each`): a
/// pull loop like `lower_iter_collect`, but each pulled pair is split
/// into its two fields and handed to the callback. The pair's field
/// 1 is incref'd before the call so the callee's parameter scope owns
/// a fresh reference; the pair shell itself is dropped after the
/// call, which releases its own field reference.
fn Lowerer::lower_iter_each(
  self : Lowerer,
  target : TypedExpr,
  fun : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let (first_ty, second_ty) = match target.ty {
    ResIter(ResTuple([first, second])) => (first, second)
    _ =>
      raise FrontendError(
        "internal lowering error: '.each()' target is not an Iter of pairs",
      )
  }
  let elem_ty = ResTuple([first_ty, second_ty])
  let cursor = self.build_iter_cursor(target, env, mut_env, loops)
  let closure = self.lower_as_value(
    fun, env, mut_env, loops, "'.each()' function",
  )
  let func = self.builder.getInsertFunction()
  let cond_bb = self.add_block(func, "iter_each_cond")
  let body_bb = self.add_block(func, "iter_each_body")
  let merge_bb = self.add_block(func, "iter_each_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let pulled = self.iter_pull_cursor(
    cursor, body_bb, merge_bb, env, mut_env, loops,
  )
  match pulled {
    Some(pair) => {
      self.builder.setInsertPoint(body_bb)
      let payload_ty = self.tuple_payload_type([first_ty, second_ty])
      let first_value = self.builder.createLoad(
        self.value_type(first_ty),
        self.struct_field_ptr(pair, payload_ty, 0),
      )
      let second_value = self.builder.createLoad(
        self.value_type(second_ty),
        self.struct_field_ptr(pair, payload_ty, 1),
      )
      self.incref(second_ty, second_value)
      let _ = self.call_closure_value_with(
        closure,
        [first_value, second_value],
        [first_ty, second_ty],
        ResUnit,
      )
      self.drop_value(elem_ty, pair)
      let _ = self.builder.createBr(cond_bb)
    }
    None => ()
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(fun.ty, closure)
  self.iter_cursor_cleanup(cursor)
  None
}

///|
/// Lower `it.find_first(f)`: pull until the predicate keeps one
/// element (returning `Some(value)`) or the cursor runs dry
/// (`None`). Pulling stops at the first hit, like core.
fn Lowerer::lower_iter_find_first(
  self : Lowerer,
  target : TypedExpr,
  fun : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResIter(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.find_first()' target is not an Iter",
      )
  }
  let cursor = self.build_iter_cursor(target, env, mut_env, loops)
  let closure = self.lower_as_value(
    fun, env, mut_env, loops, "'.find_first()' predicate",
  )
  let func = self.builder.getInsertFunction()
  let cond_bb = self.add_block(func, "iter_find_cond")
  let hit_bb = self.add_block(func, "iter_find_hit")
  let miss_bb = self.add_block(func, "iter_find_miss")
  let merge_bb = self.add_block(func, "iter_find_merge")
  let result_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("iter_find_result"),
  )
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let pulled = self.iter_pull_cursor(
    cursor, hit_bb, miss_bb, env, mut_env, loops,
  )
  match pulled {
    Some(value) => {
      self.builder.setInsertPoint(hit_bb)
      let keep = match
        self.call_closure_value_with(closure, [value], [elem_ty], ResBool) {
        Some(v) => v
        None =>
          raise FrontendError(
            "internal lowering error: '.find_first()' predicate produced no value",
          )
      }
      let next_bb = self.add_block(func, "iter_find_next")
      let found_bb = self.add_block(func, "iter_find_found")
      let _ = self.builder.createCondBr(keep, found_bb, next_bb)
      self.builder.setInsertPoint(next_bb)
      self.drop_value(elem_ty, value)
      let _ = self.builder.createBr(cond_bb)
      // The predicate consumed its argument reference, so the hit
      // re-increfs it before materializing `Some`.
      self.builder.setInsertPoint(found_bb)
      self.incref(elem_ty, value)
      let _ = self.builder.createStore(
        self.make_option_value(elem_ty, Some(value)),
        result_slot,
      )
      let _ = self.builder.createBr(merge_bb)
    }
    None => ()
  }
  self.builder.setInsertPoint(miss_bb)
  let _ = self.builder.createStore(
    self.make_option_value(elem_ty, None),
    result_slot,
  )
  if !self.block_terminated() {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(fun.ty, closure)
  self.iter_cursor_cleanup(cursor)
  Some(self.builder.createLoad(self.ptr_ty, result_slot))
}

///|
/// `it.any(f)`: true at the first satisfying element.
fn Lowerer::lower_iter_any(
  self : Lowerer,
  target : TypedExpr,
  fun : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  self.lower_iter_any_all(target, fun, true, env, mut_env, loops)
}

///|
/// `it.all(f)`: true when every element satisfies `f`.
fn Lowerer::lower_iter_all(
  self : Lowerer,
  target : TypedExpr,
  fun : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  self.lower_iter_any_all(target, fun, false, env, mut_env, loops)
}

///|
/// Shared drain for `it.any(f)` / `it.all(f)`: pull until the
/// predicate decides (any: first `true`; all: first `false`) or
/// the cursor runs dry. The closure runs once per pulled element
/// and pulling stops at the decision, so short-circuiting is
/// structural. `any_mode` picks which outcome is the "decision"
/// (predicate true) and which default the exhaustion path yields.
fn Lowerer::lower_iter_any_all(
  self : Lowerer,
  target : TypedExpr,
  fun : TypedExpr,
  any_mode : Bool,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResIter(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.any()'/'.all()' target is not an Iter",
      )
  }
  let cursor = self.build_iter_cursor(target, env, mut_env, loops)
  let closure = self.lower_as_value(
    fun, env, mut_env, loops, "'.any()'/'.all()' predicate",
  )
  let func = self.builder.getInsertFunction()
  let cond_bb = self.add_block(func, "iter_any_all_cond")
  let hit_bb = self.add_block(func, "iter_any_all_hit")
  let miss_bb = self.add_block(func, "iter_any_all_miss")
  let merge_bb = self.add_block(func, "iter_any_all_merge")
  let result_slot = self.builder.createAlloca(
    self.i1_ty,
    name=self.fresh_name("iter_any_all_result"),
  )
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let pulled = self.iter_pull_cursor(
    cursor, hit_bb, miss_bb, env, mut_env, loops,
  )
  match pulled {
    Some(value) => {
      self.builder.setInsertPoint(hit_bb)
      let keep = match
        self.call_closure_value_with(closure, [value], [elem_ty], ResBool) {
        Some(v) => v
        None =>
          raise FrontendError(
            "internal lowering error: '.any()'/'.all()' predicate produced no value",
          )
      }
      self.drop_value(elem_ty, value)
      let next_bb = self.add_block(func, "iter_any_all_next")
      let decided_bb = self.add_block(func, "iter_any_all_decided")
      // `any`: a `true` decides; `all`: a `false` decides.
      if any_mode {
        let _ = self.builder.createCondBr(keep, decided_bb, next_bb)
      } else {
        let _ = self.builder.createCondBr(keep, next_bb, decided_bb)
      }
      self.builder.setInsertPoint(next_bb)
      let _ = self.builder.createBr(cond_bb)
      self.builder.setInsertPoint(decided_bb)
      let _ = self.builder.createStore(
        (self.ctx.getConstBool(any_mode) : &@IR.Value),
        result_slot,
      )
      let _ = self.builder.createBr(merge_bb)
    }
    None => ()
  }
  self.builder.setInsertPoint(miss_bb)
  let _ = self.builder.createStore(
    (self.ctx.getConstBool(!any_mode) : &@IR.Value),
    result_slot,
  )
  if !self.block_terminated() {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(fun.ty, closure)
  self.iter_cursor_cleanup(cursor)
  Some(self.builder.createLoad(self.i1_ty, result_slot))
}

///|
/// Lower `it.fold(init~, f)`: left fold over the cursor. The
/// accumulator starts at `init` and each pulled element updates
/// it through `f : (R, X) -> R`; an empty cursor returns `init`
/// untouched. Counted accumulators/elements are handed to `f`
/// owned, and the closure's parameter scope drops them when `f`
/// returns, so the loop does not drop them again.
fn Lowerer::lower_iter_fold(
  self : Lowerer,
  target : TypedExpr,
  init : TypedExpr,
  fun : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResIter(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.fold()' target is not an Iter",
      )
  }
  let acc_ty = init.ty
  let cursor = self.build_iter_cursor(target, env, mut_env, loops)
  let closure = self.lower_as_value(
    fun, env, mut_env, loops, "'.fold()' function",
  )
  let func = self.builder.getInsertFunction()
  let acc_slot = self.builder.createAlloca(
    self.value_type(acc_ty),
    name=self.fresh_name("iter_fold_acc"),
  )
  let init_value = self.lower_as_value(
    init, env, mut_env, loops, "'.fold()' init",
  )
  let _ = self.builder.createStore(init_value, acc_slot)
  let cond_bb = self.add_block(func, "iter_fold_cond")
  let body_bb = self.add_block(func, "iter_fold_body")
  let merge_bb = self.add_block(func, "iter_fold_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let pulled = self.iter_pull_cursor(
    cursor, body_bb, merge_bb, env, mut_env, loops,
  )
  match pulled {
    Some(value) => {
      self.builder.setInsertPoint(body_bb)
      let acc = self.builder.createLoad(self.value_type(acc_ty), acc_slot)
      let next_acc = match
        self.call_closure_value_with(
          closure,
          [acc, value],
          [acc_ty, elem_ty],
          acc_ty,
        ) {
        Some(v) => v
        None =>
          raise FrontendError(
            "internal lowering error: '.fold()' function produced no value",
          )
      }
      // `f`'s parameter scope already dropped `acc` and `value`.
      let _ = self.builder.createStore(next_acc, acc_slot)
      let _ = self.builder.createBr(cond_bb)
    }
    None => ()
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(fun.ty, closure)
  self.iter_cursor_cleanup(cursor)
  Some(self.builder.createLoad(self.value_type(acc_ty), acc_slot))
}

///|
/// Push one pulled element into a `{ buf, len }` shell in place
/// (mirrors `lower_push`'s kind dispatch; the shell slot never
/// changes).
fn Lowerer::iter_push_element_inplace(
  self : Lowerer,
  elem_ty : ResTy,
  current : &@IR.Value,
  value : &@IR.Value,
) -> Unit raise {
  match elem_ty {
    ResStruct(name) => {
      let payload_ty = self.struct_payload_type(name)
      let value_slot = self.builder.createAlloca((payload_ty : &@IR.Type))
      let fields = match self.struct_fields.get(name) {
        Some(fields) => fields
        None =>
          raise FrontendError(
            "internal lowering error: unknown struct '\{name}'",
          )
      }
      let mut field_index = 0
      for field in fields {
        let field_res = self.res_of_decl_ty(field.ty)
        let _ = self.builder.createStore(
          self.builder.createLoad(
            self.value_type(field_res),
            self.struct_field_ptr(value, payload_ty, field_index),
          ),
          self.struct_field_ptr(value_slot, payload_ty, field_index),
        )
        field_index = field_index + 1
      }
      let _ = self.call_runtime("mb_array_push_inplace", [
        current,
        (value_slot : &@IR.Value),
        (self.ctx.getConstInt32(3) : &@IR.Value),
        (
          self.ctx.getConstInt32(
            self.builder
            .getInsertFunction()
            .getModule()
            .getDataLayout()
            .getTypeAllocSize((payload_ty : &@IR.Type)),
          ) : &@IR.Value),
      ])
      self.drop_value(ResStruct(name), value)
    }
    _ => {
      let (elem_kind, elem_size, stored) = match elem_ty {
        ResInt | ResUInt | ResInt16 | ResUInt16 | ResByte | ResChar =>
          (1, 4, self.normalize_int16(value, elem_ty))
        ResInt64 | ResUInt64 => (1, 8, value)
        ResFloat => (1, 4, value)
        ResDouble => (1, 8, value)
        ResBool => (1, 1, self.builder.createZExt(value, self.i32_ty))
        ResString
        | ResArray(_)
        | ResFixedArray(_)
        | ResUninitializedArray(_)
        | ResArrayView(_)
        | ResMutArrayView(_)
        | ResBytesView
        | ResEnum(_)
        | ResTuple(_)
        | ResFn(_, _) => (2, 8, value)
        _ =>
          raise FrontendError(
            "internal lowering error: '.collect()' element type \{res_name(elem_ty)}",
          )
      }
      let value_slot = self.builder.createAlloca(self.value_type(elem_ty))
      let _ = self.builder.createStore(stored, value_slot)
      let _ = self.call_runtime("mb_array_push_inplace", [
        current,
        (value_slot : &@IR.Value),
        (self.ctx.getConstInt32(elem_kind) : &@IR.Value),
        (self.ctx.getConstInt32(elem_size) : &@IR.Value),
      ])
    }
  }
}

///|
/// Call an already-lowered closure value with pre-lowered argument
/// values. Mirrors `call_closure_value` but takes the callee pointer
/// and argument SSA values directly, for the `map`/`filter` loops.
fn Lowerer::call_closure_value_with(
  self : Lowerer,
  closure_ptr : &@IR.Value,
  arg_values : Array[&@IR.Value],
  param_tys : Array[ResTy],
  ret_res : ResTy,
) -> &@IR.Value? raise {
  let ir_param_types : Array[&@IR.Type] = [(self.ptr_ty : &@IR.Type)]
  for param_ty in param_tys {
    ir_param_types.push(self.value_type(param_ty))
  }
  let function_type = self.ctx.getFunctionType(
    match ret_res {
      ResUnit => (self.void_ty : &@IR.Type)
      other => self.value_type(other)
    },
    ir_param_types,
  )
  let fn_ptr_slot = self.builder.createGEP(
    closure_ptr,
    (self.ctx.getStructType([(self.ptr_ty : &@IR.Type)]) : &@IR.Type),
    [
      (self.ctx.getConstInt32(0) : &@IR.Value),
      (self.ctx.getConstInt32(0) : &@IR.Value),
    ],
  )
  let fn_ptr = self.builder.createLoad(self.ptr_ty, fn_ptr_slot)
  let call_args : Array[&@IR.Value] = [closure_ptr]
  for value in arg_values {
    call_args.push(value)
  }
  let call = self.builder.createCallPtr(
    (fn_ptr : &@IR.Value),
    function_type,
    call_args,
  )
  match ret_res {
    ResUnit => None
    _ => Some((call : &@IR.Value))
  }
}

///|
/// Lower an effect operation call `raise E.op(args)` (or bare
/// `E.op(args)`). Walks the handler stack innermost-first; on a match,
/// calls the clause closure with the operation arguments and returns
/// its result (the clause's `resume(v)` value). If no handler matches,
/// the call traps via the `mb_abort` runtime entry.
fn Lowerer::lower_effect_call(
  self : Lowerer,
  effect : String,
  op : String,
  args : Array[TypedExpr],
  ret : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let _ = op
  let stack_var = self.handler_stack_var()
  let func = self.builder.getInsertFunction()
  let effect_id = match self.effect_ids.get(effect) {
    Some(id) => id
    None =>
      raise FrontendError(
        "internal lowering error: unregistered effect '\{effect}'",
      )
  }
  let arg_values : Array[&@IR.Value] = []
  for arg in args {
    match arg.ty {
      ResUnit => {
        let _ = self.lower_expr(arg, env, mut_env, loops)
        arg_values.push(self.unit_value())
      }
      ResInt
      | ResInt64
      | ResUInt
      | ResUInt64
      | ResInt16
      | ResUInt16
      | ResByte
      | ResChar
      | ResFloat
      | ResDouble
      | ResBool
      | ResArray(_)
      | ResFixedArray(_)
      | ResUninitializedArray(_)
      | ResArrayView(_)
      | ResMutArrayView(_)
      | ResMap(_, _)
      | ResSet(_)
      | ResString
      | ResBytes
      | ResBytesView
      | ResStringView
      | ResV128
      | ResReadOnlyArray(_)
      | ResFn(_, _)
      | ResStruct(_)
      | ResEnum(_)
      | ResTuple(_)
      | ResError
      | ResSourceLoc
      | ResAny
      | ResObject(_) =>
        arg_values.push(
          self.lower_as_value(arg, env, mut_env, loops, "effect argument"),
        )
      ResNever =>
        raise FrontendError(
          "internal lowering error: effect argument never returns",
        )
      ResIter(_) =>
        raise FrontendError(
          "internal lowering error: Iter value reached lowering as a materialized value",
        )
    }
  }
  let head = self.builder.createLoad(self.ptr_ty, (stack_var : &@IR.Value))
  let search_bb = self.add_block(func, "eff_search")
  let found_bb = self.add_block(func, "eff_found")
  let next_bb = self.add_block(func, "eff_next")
  let miss_bb = self.add_block(func, "eff_miss")
  let merge_bb = self.add_block(func, "eff_merge")
  let entry_block = self.builder.getInsertBlock()
  let _ = self.builder.createBr(search_bb)
  self.builder.setInsertPoint(search_bb)
  // `head` is a PHI over the entry value and the `next` field.
  let head_phi = self.builder.createPHI(
    self.ptr_ty,
    name=self.fresh_name("eff_head"),
  )
  let _ = head_phi.addIncoming(head, entry_block)
  let head_int = self.builder.createPtrToInt(head_phi, self.i64_ty)
  let null_int = self.builder.createPtrToInt(
    (self.ctx.getConstPointerNull(self.ptr_ty) : &@IR.Value),
    self.i64_ty,
  )
  let is_null = self.builder.createICmpEQ(head_int, null_int)
  let _ = self.builder.createCondBr(is_null, miss_bb, found_bb)
  self.builder.setInsertPoint(found_bb)
  let frame_effect = self.frame_load(head_phi, 1, self.i32_ty)
  let effect_matches = self.builder.createICmpEQ(
    frame_effect,
    (self.ctx.getConstInt32(effect_id) : &@IR.Value),
  )
  let _ = self.builder.createCondBr(effect_matches, merge_bb, next_bb)
  self.builder.setInsertPoint(next_bb)
  let next_frame = self.frame_load(head_phi, 0, self.ptr_ty)
  let next_end = self.builder.getInsertBlock()
  let _ = self.builder.createBr(search_bb)
  let _ = head_phi.addIncoming(next_frame, next_end)
  self.builder.setInsertPoint(miss_bb)
  self.trap_ret()
  self.builder.setInsertPoint(merge_bb)
  // Found: call the clause closure with the operation arguments.
  // The closure object layout is `{ ptr fn, ...captures }` (see
  // `lower_closure`); load field 0 and invoke via `createCallPtr`.
  let handler_fn = self.frame_load(head_phi, 3, self.ptr_ty)
  let fn_ptr_slot = self.builder.createGEP(
    handler_fn,
    (self.ctx.getStructType([(self.ptr_ty : &@IR.Type)]) : &@IR.Type),
    [
      (self.ctx.getConstInt32(0) : &@IR.Value),
      (self.ctx.getConstInt32(0) : &@IR.Value),
    ],
  )
  let fn_ptr = self.builder.createLoad(self.ptr_ty, fn_ptr_slot)
  let call_ret_ty = match ret {
    ResUnit => (self.void_ty : &@IR.Type)
    ResInt | ResUInt | ResInt16 | ResUInt16 | ResByte | ResChar =>
      (self.i32_ty : &@IR.Type)
    ResInt64 | ResUInt64 => (self.i64_ty : &@IR.Type)
    ResFloat => (self.f32_ty : &@IR.Type)
    ResDouble => (self.f64_ty : &@IR.Type)
    ResBool => (self.i1_ty : &@IR.Type)
    ResArray(_)
    | ResFixedArray(_)
    | ResUninitializedArray(_)
    | ResArrayView(_)
    | ResMutArrayView(_)
    | ResMap(_, _)
    | ResSet(_)
    | ResString
    | ResBytes
    | ResBytesView
    | ResStringView
    | ResV128
    | ResReadOnlyArray(_)
    | ResFn(_, _)
    | ResStruct(_)
    | ResEnum(_)
    | ResTuple(_)
    | ResError
    | ResSourceLoc
    | ResAny
    | ResObject(_) => (self.ptr_ty : &@IR.Type)
    ResNever =>
      raise FrontendError(
        "internal lowering error: effect operation returns Never",
      )
    ResIter(_) =>
      raise FrontendError(
        "internal lowering error: Iter value reached lowering as a materialized value",
      )
  }
  let ir_param_types : Array[&@IR.Type] = [(self.ptr_ty : &@IR.Type)]
  for arg in args {
    match arg.ty {
      ResUnit => ir_param_types.push((self.ptr_ty : &@IR.Type))
      ResInt | ResUInt | ResInt16 | ResUInt16 | ResByte | ResChar =>
        ir_param_types.push((self.i32_ty : &@IR.Type))
      ResInt64 | ResUInt64 => ir_param_types.push((self.i64_ty : &@IR.Type))
      ResFloat => ir_param_types.push((self.f32_ty : &@IR.Type))
      ResDouble => ir_param_types.push((self.f64_ty : &@IR.Type))
      ResBool => ir_param_types.push((self.i1_ty : &@IR.Type))
      ResArray(_)
      | ResFixedArray(_)
      | ResUninitializedArray(_)
      | ResArrayView(_)
      | ResMutArrayView(_)
      | ResMap(_, _)
      | ResSet(_)
      | ResString
      | ResBytes
      | ResBytesView
      | ResStringView
      | ResV128
      | ResReadOnlyArray(_)
      | ResFn(_, _)
      | ResStruct(_)
      | ResEnum(_)
      | ResTuple(_)
      | ResError
      | ResSourceLoc
      | ResAny
      | ResObject(_) => ir_param_types.push((self.ptr_ty : &@IR.Type))
      ResNever =>
        raise FrontendError(
          "internal lowering error: never-returning effect argument",
        )
      ResIter(_) =>
        raise FrontendError(
          "internal lowering error: Iter value reached lowering as a materialized value",
        )
    }
  }
  let function_type = self.ctx.getFunctionType(call_ret_ty, ir_param_types)
  let call_args : Array[&@IR.Value] = [handler_fn]
  for arg_value in arg_values {
    call_args.push(arg_value)
  }
  let call = self.builder.createCallPtr(
    (fn_ptr : &@IR.Value),
    function_type,
    call_args,
  )
  match ret {
    ResUnit => None
    _ => Some((call : &@IR.Value))
  }
}

///|
/// Lower `resume(value)` / `resume()` inside a handler clause body.
/// The clause body is lowered as a closure function whose return type
/// is the operation's return type, so `resume(v)` is an ordinary
/// `return v` from that function.
fn Lowerer::lower_resume(
  self : Lowerer,
  value_opt : TypedExpr?,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  match value_opt {
    None => {
      if self.builder.getInsertBlock().getTerminator() is None {
        let _ = self.builder.createRetVoid()
      }
      None
    }
    Some(value_expr) => {
      let lowered = self.lower_expr(value_expr, env, mut_env, loops)
      if self.builder.getInsertBlock().getTerminator() is None {
        match value_expr.ty {
          ResUnit => {
            let _ = self.builder.createRetVoid()
          }
          ResInt
          | ResInt64
          | ResUInt
          | ResUInt64
          | ResInt16
          | ResUInt16
          | ResByte
          | ResChar
          | ResFloat
          | ResDouble
          | ResBool
          | ResArray(_)
          | ResFixedArray(_)
          | ResUninitializedArray(_)
          | ResArrayView(_)
          | ResMutArrayView(_)
          | ResMap(_, _)
          | ResSet(_)
          | ResString
          | ResBytes
          | ResBytesView
          | ResStringView
          | ResV128
          | ResReadOnlyArray(_)
          | ResFn(_, _)
          | ResStruct(_)
          | ResEnum(_)
          | ResTuple(_)
          | ResError
          | ResSourceLoc
          | ResAny
          | ResObject(_) => {
            let value = match lowered {
              Some(value) => value
              None =>
                raise FrontendError(
                  "internal lowering error: resume value produced no value",
                )
            }
            let _ = self.builder.createRet(self.materialize_float_return(value))
          }
          ResNever =>
            raise FrontendError(
              "internal lowering error: never-returning resume value",
            )
          ResIter(_) =>
            raise FrontendError(
              "internal lowering error: Iter value reached lowering as a materialized value",
            )
        }
      }
      None
    }
  }
}

///|
/// Lower `m.clear()` / `s.clear()`: store fresh empty child arrays
/// into the `let mut` container and drop the old ones (which
/// releases every stored key/value/element).
fn Lowerer::lower_container_clear(
  self : Lowerer,
  name : String,
  res : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let _ = (env, loops)
  match res {
    ResMap(key_ty, value_ty) => {
      let map_ptr = self.container_slot_value(name, mut_env, "'.clear()'")
      let old_keys = self.builder.createLoad(
        self.ptr_ty,
        self.map_field_ptr(map_ptr, 0),
      )
      let old_values = self.builder.createLoad(
        self.ptr_ty,
        self.map_field_ptr(map_ptr, 1),
      )
      let new_keys = self.empty_container_array(key_ty)
      let new_values = self.empty_container_array(value_ty)
      let _ = self.builder.createStore(new_keys, self.map_field_ptr(map_ptr, 0))
      let _ = self.builder.createStore(
        new_values,
        self.map_field_ptr(map_ptr, 1),
      )
      self.drop_value(ResArray(key_ty), old_keys)
      self.drop_value(ResArray(value_ty), old_values)
      None
    }
    ResSet(elem_ty) => {
      let set_ptr = self.container_slot_value(name, mut_env, "'.clear()'")
      let old_elems = self.builder.createLoad(
        self.ptr_ty,
        self.set_field_ptr(set_ptr, 0),
      )
      let new_elems = self.empty_container_array(elem_ty)
      let _ = self.builder.createStore(
        new_elems,
        self.set_field_ptr(set_ptr, 0),
      )
      self.drop_value(ResArray(elem_ty), old_elems)
      None
    }
    _ =>
      raise FrontendError(
        "internal lowering error: '.clear()' target is not a HashMap or HashSet",
      )
  }
}

///|
/// Lower `m.is_empty()` / `s.is_empty()`: the first child array's
/// length is zero. The target's fresh owned reference is released.
fn Lowerer::lower_container_is_empty(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.is_empty()' target",
  )
  let first_array = match target.ty {
    ResMap(_, _) =>
      self.builder.createLoad(self.ptr_ty, self.map_field_ptr(ptr, 0))
    ResSet(_) =>
      self.builder.createLoad(self.ptr_ty, self.set_field_ptr(ptr, 0))
    _ =>
      raise FrontendError(
        "internal lowering error: '.is_empty()' target is not a HashMap or HashSet",
      )
  }
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(first_array),
  )
  let cmp_lhs = length_value
  let cmp_rhs = (self.ctx.getConstInt32(0) : &@IR.Value)
  let empty = self.builder.createICmpEQ(cmp_lhs, cmp_rhs)
  self.drop_value(target.ty, ptr)
  Some((empty : &@IR.Value))
}

///|
/// Lower `m.get_or_default(k, default)`: the stored value when the
/// key is present, otherwise the eagerly lowered default. The
/// default's fresh reference is released on a hit. The map's and
/// key's fresh owned references are released on both paths.
fn Lowerer::lower_hashmap_get_or_default(
  self : Lowerer,
  target : TypedExpr,
  key_expr : TypedExpr,
  default_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let (key_ty, value_ty) = match target.ty {
    ResMap(key, value) => (key, value)
    _ =>
      raise FrontendError(
        "internal lowering error: '.get_or_default()' target is not a HashMap",
      )
  }
  let map_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.get_or_default()' target",
  )
  let keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 0),
  )
  let key_value = self.lower_as_value(
    key_expr, env, mut_env, loops, "'.get_or_default()' key",
  )
  let default_value = self.lower_as_value(
    default_expr, env, mut_env, loops, "'.get_or_default()' default",
  )
  let hit = self.container_find(keys, key_ty, key_value)
  let func = self.builder.getInsertFunction()
  let hit_bb = self.add_block(func, "map_get_or_default_hit")
  let miss_bb = self.add_block(func, "map_get_or_default_miss")
  let merge_bb = self.add_block(func, "map_get_or_default_merge")
  let _ = self.builder.createCondBr(
    self.container_index_is_found(hit),
    hit_bb,
    miss_bb,
  )
  self.builder.setInsertPoint(hit_bb)
  let values = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 1),
  )
  let value = self.builder.createLoad(
    self.elem_type(value_ty),
    self.element_ptr(values, self.elem_type(value_ty), hit),
  )
  self.incref(value_ty, value)
  self.drop_value(value_ty, default_value)
  self.drop_value(key_ty, key_value)
  self.drop_value(target.ty, map_ptr)
  let hit_end = self.builder.getInsertBlock()
  if hit_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(miss_bb)
  self.drop_value(key_ty, key_value)
  self.drop_value(target.ty, map_ptr)
  let miss_end = self.builder.getInsertBlock()
  if miss_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.value_type(value_ty),
    name=self.fresh_name("map_get_or_default_result"),
  )
  let _ = result.addIncoming(value, hit_end)
  let _ = result.addIncoming(default_value, miss_end)
  Some((result : &@IR.Value))
}

///|
/// Make a fresh `Option[V]` value: `Some(v)` (owned `v`) or `None`.
fn Lowerer::make_option_value(
  self : Lowerer,
  value_ty : ResTy,
  value : &@IR.Value?,
) -> &@IR.Value raise {
  match value {
    Some(v) => {
      let payload_ty = self.variant_payload_type([res_to_ty(value_ty)])
      let ptr = self.call_runtime_ptr("mb_regular_make_raw_tagged", [
        (
          self.ctx.getConstInt32(
            self.layout_variant_offset(expr_option_instance(value_ty), 0),
          ) : &@IR.Value),
        (self.ctx.getConstInt32(0) : &@IR.Value),
        self.ctx.getConstInt32(
          self.builder
          .getInsertFunction()
          .getModule()
          .getDataLayout()
          .getTypeAllocSize((payload_ty : &@IR.Type)),
        ),
      ])
      let _ = self.builder.createStore(
        v,
        self.struct_field_ptr(ptr, payload_ty, 0),
      )
      ptr
    }
    None => {
      let payload_ty = self.variant_payload_type([])
      self.call_runtime_ptr("mb_regular_make_raw_tagged", [
        (
          self.ctx.getConstInt32(
            self.layout_variant_offset(expr_option_instance(value_ty), 1),
          ) : &@IR.Value),
        (self.ctx.getConstInt32(1) : &@IR.Value),
        self.ctx.getConstInt32(
          self.builder
          .getInsertFunction()
          .getModule()
          .getDataLayout()
          .getTypeAllocSize((payload_ty : &@IR.Type)),
        ),
      ])
    }
  }
}

///|
/// Whether an `Option[V]` enum pointer holds `Some` (tag 0).
fn Lowerer::option_is_some(
  self : Lowerer,
  ptr : &@IR.Value,
) -> &@IR.Value raise {
  let lhs = self.meta_tag_value(ptr)
  let rhs = (self.ctx.getConstInt32(0) : &@IR.Value)
  self.builder.createICmpEQ(lhs, rhs)
}

///|
/// Load the payload value of a `Some` `Option[V]` pointer (caller
/// must have checked `option_is_some` first).
fn Lowerer::option_some_value(
  self : Lowerer,
  ptr : &@IR.Value,
  value_ty : ResTy,
) -> &@IR.Value raise {
  let payload_ty = self.variant_payload_type([res_to_ty(value_ty)])
  self.builder.createLoad(
    self.elem_type(value_ty),
    self.struct_field_ptr(ptr, payload_ty, 0),
  )
}

///|
/// Lower `m.update(k, f)` for a `let mut` map `m`. The current
/// value is passed to `f` as `Some(v)` (owned) or `None`; `f`'s
/// result then replaces the value (`Some`), removes the key
/// (`None` on a hit), inserts it (`Some` on a miss), or leaves the
/// map untouched (`None` on a miss). The key's fresh owned
/// reference is transferred on a miss-insert and released
/// otherwise; the closure's fresh reference is released once,
/// after the single `closure_merge` block every path funnels to.
fn Lowerer::lower_hashmap_update(
  self : Lowerer,
  name : String,
  key_ty : ResTy,
  value_ty : ResTy,
  key_expr : TypedExpr,
  fun_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.update()' on unbound mutable '\{name}'",
      )
  }
  let map_ptr = self.builder.createLoad(self.ptr_ty, slot)
  let keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 0),
  )
  let values = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 1),
  )
  let key_value = self.lower_as_value(
    key_expr, env, mut_env, loops, "'.update()' key",
  )
  let closure_ptr = self.lower_as_value(
    fun_expr, env, mut_env, loops, "'.update()' function",
  )
  let option_ty = ResEnum(expr_option_instance(value_ty))
  let hit = self.container_find(keys, key_ty, key_value)
  let func = self.builder.getInsertFunction()
  let hit_bb = self.add_block(func, "map_update_hit")
  let miss_bb = self.add_block(func, "map_update_miss")
  let closure_merge_bb = self.add_block(func, "map_update_closure_merge")
  let _ = self.builder.createCondBr(
    self.container_index_is_found(hit),
    hit_bb,
    miss_bb,
  )
  // Hit: build `Some(current)` (owned), call `f`, then apply.
  self.builder.setInsertPoint(hit_bb)
  let current = self.builder.createLoad(
    self.elem_type(value_ty),
    self.element_ptr(values, self.elem_type(value_ty), hit),
  )
  self.incref(value_ty, current)
  let some_arg = self.make_option_value(value_ty, Some(current))
  let result = match
    self.call_closure_value_with(
      closure_ptr,
      [some_arg],
      [option_ty],
      option_ty,
    ) {
    Some(v) => v
    None =>
      raise FrontendError(
        "internal lowering error: '.update()' function produced no value",
      )
  }
  // `some_arg` transferred to the closure, which drops it via its
  // parameter scope (the `lower_map` convention); do not drop it
  // again here.
  let hit_some_bb = self.add_block(func, "map_update_hit_some")
  let hit_none_bb = self.add_block(func, "map_update_hit_none")
  let _ = self.builder.createCondBr(
    self.option_is_some(result),
    hit_some_bb,
    hit_none_bb,
  )
  self.builder.setInsertPoint(hit_some_bb)
  let new_value = self.option_some_value(result, value_ty)
  let elem_ptr = self.element_ptr(values, self.elem_type(value_ty), hit)
  let old_value : &@IR.Value? = if is_ref_elem(value_ty) {
    Some(self.builder.createLoad(self.elem_type(value_ty), elem_ptr))
  } else {
    None
  }
  let _ = self.builder.createStore(new_value, elem_ptr)
  match old_value {
    Some(old) => self.drop_value(value_ty, old)
    None => ()
  }
  self.drop_value(option_ty, result)
  self.drop_value(key_ty, key_value)
  let hit_some_end = self.builder.getInsertBlock()
  if hit_some_end.getTerminator() is None {
    let _ = self.builder.createBr(closure_merge_bb)
  }
  // Hit + `None`: rebuild both arrays without the hit slot (same
  // loop as `lower_hashmap_remove`), then store them back.
  self.builder.setInsertPoint(hit_none_bb)
  self.drop_value(option_ty, result)
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(keys),
  )
  let new_keys_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("map_update_new_keys"),
  )
  let _ = self.builder.createStore(
    self.empty_container_array(key_ty),
    new_keys_slot,
  )
  let new_values_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("map_update_new_values"),
  )
  let _ = self.builder.createStore(
    self.empty_container_array(value_ty),
    new_values_slot,
  )
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("map_update_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "map_update_cond")
  let body_bb = self.add_block(func, "map_update_body")
  let keep_bb = self.add_block(func, "map_update_keep")
  let step_bb = self.add_block(func, "map_update_step")
  let remove_merge_bb = self.add_block(func, "map_update_remove_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current_idx = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current_idx
  let cmp_rhs = length_value
  let _ = self.builder.createCondBr(
    self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
    body_bb,
    remove_merge_bb,
  )
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createCondBr(
    self.builder.createICmpNE(index_value, hit),
    keep_bb,
    step_bb,
  )
  self.builder.setInsertPoint(keep_bb)
  let key_elem = self.builder.createLoad(
    self.elem_type(key_ty),
    self.element_ptr(keys, self.elem_type(key_ty), index_value),
  )
  self.incref(key_ty, key_elem)
  let value_elem = self.builder.createLoad(
    self.elem_type(value_ty),
    self.element_ptr(values, self.elem_type(value_ty), index_value),
  )
  self.incref(value_ty, value_elem)
  let _ = self.builder.createStore(
    self.container_push(
      key_ty,
      self.builder.createLoad(self.ptr_ty, new_keys_slot),
      key_elem,
    ),
    new_keys_slot,
  )
  let _ = self.builder.createStore(
    self.container_push(
      value_ty,
      self.builder.createLoad(self.ptr_ty, new_values_slot),
      value_elem,
    ),
    new_values_slot,
  )
  let keep_end = self.builder.getInsertBlock()
  if keep_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(remove_merge_bb)
  let _ = self.builder.createStore(
    self.builder.createLoad(self.ptr_ty, new_keys_slot),
    self.map_field_ptr(map_ptr, 0),
  )
  let _ = self.builder.createStore(
    self.builder.createLoad(self.ptr_ty, new_values_slot),
    self.map_field_ptr(map_ptr, 1),
  )
  self.drop_value(ResArray(key_ty), keys)
  self.drop_value(ResArray(value_ty), values)
  self.drop_value(key_ty, key_value)
  let remove_merge_end = self.builder.getInsertBlock()
  if remove_merge_end.getTerminator() is None {
    let _ = self.builder.createBr(closure_merge_bb)
  }
  // Miss: call `f(None)`, then insert on `Some` or do nothing.
  self.builder.setInsertPoint(miss_bb)
  let none_arg = self.make_option_value(value_ty, None)
  let miss_result = match
    self.call_closure_value_with(
      closure_ptr,
      [none_arg],
      [option_ty],
      option_ty,
    ) {
    Some(v) => v
    None =>
      raise FrontendError(
        "internal lowering error: '.update()' function produced no value",
      )
  }
  // `none_arg` transferred to the closure, which drops it via its
  // parameter scope; do not drop it again here.
  let miss_some_bb = self.add_block(func, "map_update_miss_some")
  let miss_none_bb = self.add_block(func, "map_update_miss_none")
  let _ = self.builder.createCondBr(
    self.option_is_some(miss_result),
    miss_some_bb,
    miss_none_bb,
  )
  self.builder.setInsertPoint(miss_some_bb)
  let miss_new_value = self.option_some_value(miss_result, value_ty)
  let miss_new_keys = self.container_push(key_ty, keys, key_value)
  let miss_new_values = self.container_push(value_ty, values, miss_new_value)
  let _ = self.builder.createStore(
    miss_new_keys,
    self.map_field_ptr(map_ptr, 0),
  )
  let _ = self.builder.createStore(
    miss_new_values,
    self.map_field_ptr(map_ptr, 1),
  )
  self.drop_value(option_ty, miss_result)
  let miss_some_end = self.builder.getInsertBlock()
  if miss_some_end.getTerminator() is None {
    let _ = self.builder.createBr(closure_merge_bb)
  }
  self.builder.setInsertPoint(miss_none_bb)
  self.drop_value(option_ty, miss_result)
  self.drop_value(key_ty, key_value)
  let miss_none_end = self.builder.getInsertBlock()
  if miss_none_end.getTerminator() is None {
    let _ = self.builder.createBr(closure_merge_bb)
  }
  self.builder.setInsertPoint(closure_merge_bb)
  self.drop_value(ResFn([option_ty], option_ty), closure_ptr)
  None
}

///|
/// Lower `m.get_or_init(k, init)` for a `let mut` map `m`: a hit
/// returns an incref'd copy of the stored value without calling
/// `init`; a miss calls the zero-arg initializer once, inserts its
/// result (ownership transfers to the parallel arrays) and returns
/// it. The key's fresh owned reference is released on a hit and
/// transferred on a miss.
fn Lowerer::lower_hashmap_get_or_init(
  self : Lowerer,
  name : String,
  key_ty : ResTy,
  value_ty : ResTy,
  key_expr : TypedExpr,
  fun_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.get_or_init()' on unbound mutable '\{name}'",
      )
  }
  let map_ptr = self.builder.createLoad(self.ptr_ty, slot)
  let keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 0),
  )
  let values = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 1),
  )
  let key_value = self.lower_as_value(
    key_expr, env, mut_env, loops, "'.get_or_init()' key",
  )
  let closure_ptr = self.lower_as_value(
    fun_expr, env, mut_env, loops, "'.get_or_init()' initializer",
  )
  let hit = self.container_find(keys, key_ty, key_value)
  let func = self.builder.getInsertFunction()
  let hit_bb = self.add_block(func, "map_get_or_init_hit")
  let miss_bb = self.add_block(func, "map_get_or_init_miss")
  let merge_bb = self.add_block(func, "map_get_or_init_merge")
  let _ = self.builder.createCondBr(
    self.container_index_is_found(hit),
    hit_bb,
    miss_bb,
  )
  self.builder.setInsertPoint(hit_bb)
  let current = self.builder.createLoad(
    self.elem_type(value_ty),
    self.element_ptr(values, self.elem_type(value_ty), hit),
  )
  self.incref(value_ty, current)
  self.drop_value(key_ty, key_value)
  let hit_end = self.builder.getInsertBlock()
  if hit_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(miss_bb)
  let new_value = match
    self.call_closure_value_with(closure_ptr, [], [], value_ty) {
    Some(v) => v
    None =>
      raise FrontendError(
        "internal lowering error: '.get_or_init()' initializer produced no value",
      )
  }
  let new_keys = self.container_push(key_ty, keys, key_value)
  let new_values = self.container_push(value_ty, values, new_value)
  let _ = self.builder.createStore(new_keys, self.map_field_ptr(map_ptr, 0))
  let _ = self.builder.createStore(new_values, self.map_field_ptr(map_ptr, 1))
  let miss_end = self.builder.getInsertBlock()
  if miss_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.value_type(value_ty),
    name=self.fresh_name("map_get_or_init_result"),
  )
  let _ = result.addIncoming(current, hit_end)
  let _ = result.addIncoming(new_value, miss_end)
  self.drop_value(fun_expr.ty, closure_ptr)
  Some(result)
}

///|
/// Lower `m.update_or_default(k, default, f)` for a `let mut` map
/// `m`: a hit replaces the stored value with `f(current)` (an
/// incref'd owned copy handed to `f`, which drops it); a miss
/// inserts `default` without calling `f`. The key's fresh owned
/// reference transfers on a miss and is released on a hit; the
/// default's is released on a hit and transferred on a miss.
fn Lowerer::lower_hashmap_update_or_default(
  self : Lowerer,
  name : String,
  key_ty : ResTy,
  value_ty : ResTy,
  key_expr : TypedExpr,
  default_expr : TypedExpr,
  fun_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.update_or_default()' on unbound mutable '\{name}'",
      )
  }
  let map_ptr = self.builder.createLoad(self.ptr_ty, slot)
  let keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 0),
  )
  let values = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 1),
  )
  let key_value = self.lower_as_value(
    key_expr, env, mut_env, loops, "'.update_or_default()' key",
  )
  let default_value = self.lower_as_value(
    default_expr, env, mut_env, loops, "'.update_or_default()' default",
  )
  let closure_ptr = self.lower_as_value(
    fun_expr, env, mut_env, loops, "'.update_or_default()' function",
  )
  let hit = self.container_find(keys, key_ty, key_value)
  let func = self.builder.getInsertFunction()
  let hit_bb = self.add_block(func, "map_update_or_default_hit")
  let miss_bb = self.add_block(func, "map_update_or_default_miss")
  let merge_bb = self.add_block(func, "map_update_or_default_merge")
  let _ = self.builder.createCondBr(
    self.container_index_is_found(hit),
    hit_bb,
    miss_bb,
  )
  self.builder.setInsertPoint(hit_bb)
  let current = self.builder.createLoad(
    self.elem_type(value_ty),
    self.element_ptr(values, self.elem_type(value_ty), hit),
  )
  self.incref(value_ty, current)
  let new_value = match
    self.call_closure_value_with(closure_ptr, [current], [value_ty], value_ty) {
    Some(v) => v
    None =>
      raise FrontendError(
        "internal lowering error: '.update_or_default()' function produced no value",
      )
  }
  // `current` transferred to the closure, which drops it via its
  // parameter scope; do not drop it again here.
  let elem_ptr = self.element_ptr(values, self.elem_type(value_ty), hit)
  let old_value : &@IR.Value? = if is_ref_elem(value_ty) {
    Some(self.builder.createLoad(self.elem_type(value_ty), elem_ptr))
  } else {
    None
  }
  let _ = self.builder.createStore(new_value, elem_ptr)
  match old_value {
    Some(old) => self.drop_value(value_ty, old)
    None => ()
  }
  self.drop_value(key_ty, key_value)
  self.drop_value(value_ty, default_value)
  let hit_end = self.builder.getInsertBlock()
  if hit_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(miss_bb)
  let new_keys = self.container_push(key_ty, keys, key_value)
  let new_values = self.container_push(value_ty, values, default_value)
  let _ = self.builder.createStore(new_keys, self.map_field_ptr(map_ptr, 0))
  let _ = self.builder.createStore(new_values, self.map_field_ptr(map_ptr, 1))
  let miss_end = self.builder.getInsertBlock()
  if miss_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(fun_expr.ty, closure_ptr)
  None
}

///|
/// Lower `m.each(f)` for a `let mut` map `m` (core `HashMap::each`):
/// call `f` once per entry with incref'd owned copies of the key and
/// value (dropped by the callee's parameter scope). The map's child
/// arrays are borrowed from the `let mut` slot, which the caller
/// keeps alive; the closure's fresh reference is released once the
/// scan finishes.
fn Lowerer::lower_hashmap_each(
  self : Lowerer,
  name : String,
  key_ty : ResTy,
  value_ty : ResTy,
  fun_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.each()' on unbound mutable '\{name}'",
      )
  }
  let map_ptr = self.builder.createLoad(self.ptr_ty, slot)
  let keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 0),
  )
  let values = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 1),
  )
  let closure_ptr = self.lower_as_value(
    fun_expr, env, mut_env, loops, "'.each()' function",
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(keys),
  )
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("map_each_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "map_each_cond")
  let body_bb = self.add_block(func, "map_each_body")
  let step_bb = self.add_block(func, "map_each_step")
  let merge_bb = self.add_block(func, "map_each_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let _ = self.builder.createCondBr(
    self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
    body_bb,
    merge_bb,
  )
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let key_elem = self.builder.createLoad(
    self.elem_type(key_ty),
    self.element_ptr(keys, self.elem_type(key_ty), index_value),
  )
  self.incref(key_ty, key_elem)
  let value_elem = self.builder.createLoad(
    self.elem_type(value_ty),
    self.element_ptr(values, self.elem_type(value_ty), index_value),
  )
  self.incref(value_ty, value_elem)
  let _ = self.call_closure_value_with(
    closure_ptr,
    [key_elem, value_elem],
    [key_ty, value_ty],
    ResUnit,
  )
  let body_end = self.builder.getInsertBlock()
  if body_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(fun_expr.ty, closure_ptr)
  None
}

///|
/// Lower `m.filter(f)` (core `HashMap::filter`): a fresh map
/// holding only the entries for which `f(key, value)` returns
/// `true`; the receiver is unchanged. The predicate is called once
/// per entry with incref'd owned copies (dropped by the callee);
/// kept entries are incref'd again into the fresh parallel arrays
/// (the alloca-accumulator pattern of `lower_hashmap_retain`).
fn Lowerer::lower_hashmap_filter(
  self : Lowerer,
  target : TypedExpr,
  key_ty : ResTy,
  value_ty : ResTy,
  fun_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let map_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.filter()' target",
  )
  let keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 0),
  )
  let values = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 1),
  )
  let closure_ptr = self.lower_as_value(
    fun_expr, env, mut_env, loops, "'.filter()' predicate",
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(keys),
  )
  let keys_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("map_filter_keys"),
  )
  let _ = self.builder.createStore(
    self.empty_container_array(key_ty),
    keys_slot,
  )
  let values_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("map_filter_values"),
  )
  let _ = self.builder.createStore(
    self.empty_container_array(value_ty),
    values_slot,
  )
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("map_filter_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "map_filter_cond")
  let body_bb = self.add_block(func, "map_filter_body")
  let keep_bb = self.add_block(func, "map_filter_keep")
  let step_bb = self.add_block(func, "map_filter_step")
  let merge_bb = self.add_block(func, "map_filter_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let _ = self.builder.createCondBr(
    self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
    body_bb,
    merge_bb,
  )
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let key_elem = self.builder.createLoad(
    self.elem_type(key_ty),
    self.element_ptr(keys, self.elem_type(key_ty), index_value),
  )
  self.incref(key_ty, key_elem)
  let value_elem = self.builder.createLoad(
    self.elem_type(value_ty),
    self.element_ptr(values, self.elem_type(value_ty), index_value),
  )
  self.incref(value_ty, value_elem)
  let keep = match
    self.call_closure_value_with(
      closure_ptr,
      [key_elem, value_elem],
      [key_ty, value_ty],
      ResBool,
    ) {
    Some(value) => value
    None =>
      raise FrontendError(
        "internal lowering error: '.filter()' predicate produced no value",
      )
  }
  // The predicate consumed (and dropped) both parameter copies, so
  // kept entries need fresh references for the fresh arrays.
  let _ = self.builder.createCondBr(keep, keep_bb, step_bb)
  self.builder.setInsertPoint(keep_bb)
  self.incref(key_ty, key_elem)
  self.incref(value_ty, value_elem)
  let _ = self.builder.createStore(
    self.container_push(
      key_ty,
      self.builder.createLoad(self.ptr_ty, keys_slot),
      key_elem,
    ),
    keys_slot,
  )
  let _ = self.builder.createStore(
    self.container_push(
      value_ty,
      self.builder.createLoad(self.ptr_ty, values_slot),
      value_elem,
    ),
    values_slot,
  )
  let keep_end = self.builder.getInsertBlock()
  if keep_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(target.ty, map_ptr)
  self.drop_value(fun_expr.ty, closure_ptr)
  Some(
    self.make_hashmap(
      key_ty,
      value_ty,
      self.builder.createLoad(self.ptr_ty, keys_slot),
      self.builder.createLoad(self.ptr_ty, values_slot),
    ),
  )
}

///|
/// Lower `m.to_array()` (core `HashMap::to_array`): a fresh
/// `Array[(K, V)]` of tuple objects in insertion order. Each tuple
/// is built with incref'd copies of the key and value, so the
/// result is independent of the map. The target's fresh owned
/// reference is released.
fn Lowerer::lower_hashmap_to_array(
  self : Lowerer,
  target : TypedExpr,
  key_ty : ResTy,
  value_ty : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let map_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.to_array()' target",
  )
  let keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 0),
  )
  let values = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 1),
  )
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(keys),
  )
  let result_ptr = self.alloc_array_payload(
    ResTuple([key_ty, value_ty]),
    length_value,
  )
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("map_to_array_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "map_to_array_cond")
  let body_bb = self.add_block(func, "map_to_array_body")
  let step_bb = self.add_block(func, "map_to_array_step")
  let merge_bb = self.add_block(func, "map_to_array_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let key_elem = self.builder.createLoad(
    self.elem_type(key_ty),
    self.element_ptr(keys, self.elem_type(key_ty), index_value),
  )
  self.incref(key_ty, key_elem)
  let value_elem = self.builder.createLoad(
    self.elem_type(value_ty),
    self.element_ptr(values, self.elem_type(value_ty), index_value),
  )
  self.incref(value_ty, value_elem)
  let pair_ty = self.tuple_payload_type([key_ty, value_ty])
  let pair_ptr = self.call_runtime_ptr("mb_regular_make_raw", [
    (
      self.ctx.getConstInt32(self.tuple_layout_id_of([key_ty, value_ty])) :
      &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((pair_ty : &@IR.Type)),
    ),
  ])
  let _ = self.builder.createStore(
    key_elem,
    self.struct_field_ptr(pair_ptr, pair_ty, 0),
  )
  let _ = self.builder.createStore(
    value_elem,
    self.struct_field_ptr(pair_ptr, pair_ty, 1),
  )
  let _ = self.builder.createStore(
    pair_ptr,
    self.element_ptr(
      result_ptr,
      self.elem_type(ResTuple([key_ty, value_ty])),
      index_value,
    ),
  )
  let body_end = self.builder.getInsertBlock()
  if body_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  self.drop_value(target.ty, map_ptr)
  Some(self.make_array_shell(result_ptr, length_value))
}

///|
/// Lower `HashMap::from_iter(iter)` (core `HashMap::from_iter`):
/// drain the `Iter[(K, V)]` chain once, upserting each pair into a
/// fresh map (later pairs win on duplicate keys). Each pulled pair
/// is a fresh tuple object; its fields are transferred into the
/// parallel arrays and the tuple object itself is released.
fn Lowerer::lower_hashmap_from_iter(
  self : Lowerer,
  target : TypedExpr,
  key_ty : ResTy,
  value_ty : ResTy,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let cursor = self.build_iter_cursor(target, env, mut_env, loops)
  let func = self.builder.getInsertFunction()
  let keys_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("map_from_iter_keys"),
  )
  let _ = self.builder.createStore(
    self.empty_container_array(key_ty),
    keys_slot,
  )
  let values_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("map_from_iter_values"),
  )
  let _ = self.builder.createStore(
    self.empty_container_array(value_ty),
    values_slot,
  )
  let cond_bb = self.add_block(func, "map_from_iter_cond")
  let body_bb = self.add_block(func, "map_from_iter_body")
  let merge_bb = self.add_block(func, "map_from_iter_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let pulled = self.iter_pull_cursor(
    cursor, body_bb, merge_bb, env, mut_env, loops,
  )
  match pulled {
    Some(pair_ptr) => {
      self.builder.setInsertPoint(body_bb)
      let pair_ty = self.tuple_payload_type([key_ty, value_ty])
      let key_elem = self.builder.createLoad(
        self.elem_type(key_ty),
        self.struct_field_ptr(pair_ptr, pair_ty, 0),
      )
      let value_elem = self.builder.createLoad(
        self.elem_type(value_ty),
        self.struct_field_ptr(pair_ptr, pair_ty, 1),
      )
      // The pull incref'd only the tuple shell; its fields are still
      // owned by the source array's tuple. Take owned copies before
      // transferring them into the parallel arrays or dropping them.
      self.incref(key_ty, key_elem)
      self.incref(value_ty, value_elem)
      let hit = self.container_find(
        self.builder.createLoad(self.ptr_ty, keys_slot),
        key_ty,
        key_elem,
      )
      let hit_bb = self.add_block(func, "map_from_iter_hit")
      let miss_bb = self.add_block(func, "map_from_iter_miss")
      let _ = self.builder.createCondBr(
        self.container_index_is_found(hit),
        hit_bb,
        miss_bb,
      )
      self.builder.setInsertPoint(hit_bb)
      let elem_ptr = self.element_ptr(
        self.builder.createLoad(self.ptr_ty, values_slot),
        self.elem_type(value_ty),
        hit,
      )
      let old_value : &@IR.Value? = if is_ref_elem(value_ty) {
        Some(self.builder.createLoad(self.elem_type(value_ty), elem_ptr))
      } else {
        None
      }
      let _ = self.builder.createStore(value_elem, elem_ptr)
      match old_value {
        Some(old) => self.drop_value(value_ty, old)
        None => ()
      }
      self.drop_value(key_ty, key_elem)
      // Both field references are now consumed: the key was dropped
      // above and the value was transferred into the slot. Release
      // only the tuple shell: `drop_value` on the tuple would decref
      // field 0 a second time (the layout-table drop scans counted
      // fields when the count is 1), which frees a string still
      // owned by the caller. `moonbit_decref` on a REGULAR object
      // releases only the shell.
      let _ = self.call_runtime("moonbit_decref", [pair_ptr])
      let hit_end = self.builder.getInsertBlock()
      if hit_end.getTerminator() is None {
        let _ = self.builder.createBr(cond_bb)
      }
      self.builder.setInsertPoint(miss_bb)
      let _ = self.builder.createStore(
        self.container_push(
          key_ty,
          self.builder.createLoad(self.ptr_ty, keys_slot),
          key_elem,
        ),
        keys_slot,
      )
      let _ = self.builder.createStore(
        self.container_push(
          value_ty,
          self.builder.createLoad(self.ptr_ty, values_slot),
          value_elem,
        ),
        values_slot,
      )
      // Both field references were transferred into the container
      // arrays by the pushes (a `mb_array_push_ref` takes ownership
      // of its value without incref'ing it). Release only the tuple
      // shell: `drop_value` on the tuple would decref field 0 a
      // second time, freeing a string the new keys array still
      // points at.
      let _ = self.call_runtime("moonbit_decref", [pair_ptr])
      let miss_end = self.builder.getInsertBlock()
      if miss_end.getTerminator() is None {
        let _ = self.builder.createBr(cond_bb)
      }
    }
    None => ()
  }
  self.builder.setInsertPoint(merge_bb)
  self.iter_cursor_cleanup(cursor)
  Some(
    self.make_hashmap(
      key_ty,
      value_ty,
      self.builder.createLoad(self.ptr_ty, keys_slot),
      self.builder.createLoad(self.ptr_ty, values_slot),
    ),
  )
}

///|
/// Lower `m.remove_and_get(k)` for a `let mut` map `m`: on a hit,
/// return `Some(old)` (an owned copy) and rebuild both parallel
/// arrays without the hit slot; a miss returns `None` and leaves
/// the map unchanged. The key's fresh owned reference is released
/// either way.
fn Lowerer::lower_hashmap_remove_and_get(
  self : Lowerer,
  name : String,
  key_ty : ResTy,
  value_ty : ResTy,
  key_expr : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let slot = match mut_env.get(name) {
    Some(slot) => slot
    None =>
      raise FrontendError(
        "internal lowering error: '.remove_and_get()' on unbound mutable '\{name}'",
      )
  }
  let map_ptr = self.builder.createLoad(self.ptr_ty, slot)
  let keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 0),
  )
  let values = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 1),
  )
  let key_value = self.lower_as_value(
    key_expr, env, mut_env, loops, "'.remove_and_get()' key",
  )
  let hit = self.container_find(keys, key_ty, key_value)
  let func = self.builder.getInsertFunction()
  let remove_bb = self.add_block(func, "map_remove_and_get_do")
  let done_bb = self.add_block(func, "map_remove_and_get_done")
  let rebuild_bb = self.add_block(func, "map_remove_and_get_rebuild")
  let merge_bb = self.add_block(func, "map_remove_and_get_merge")
  let _ = self.builder.createCondBr(
    self.container_index_is_found(hit),
    remove_bb,
    done_bb,
  )
  // Miss: return `None` with the map untouched. Only the rebuild
  // block (hit path, after the loop) stores new arrays and drops
  // the old ones; the miss path branches straight to the result
  // merge.
  self.builder.setInsertPoint(done_bb)
  let none_ptr = self.make_option_value(value_ty, None)
  self.drop_value(key_ty, key_value)
  let done_end = self.builder.getInsertBlock()
  if done_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(remove_bb)
  let old_value = self.builder.createLoad(
    self.elem_type(value_ty),
    self.element_ptr(values, self.elem_type(value_ty), hit),
  )
  self.incref(value_ty, old_value)
  let some_ptr = self.make_option_value(value_ty, Some(old_value))
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(keys),
  )
  let new_keys_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("map_remove_and_get_new_keys"),
  )
  let _ = self.builder.createStore(
    self.empty_container_array(key_ty),
    new_keys_slot,
  )
  let new_values_slot = self.builder.createAlloca(
    self.ptr_ty,
    name=self.fresh_name("map_remove_and_get_new_values"),
  )
  let _ = self.builder.createStore(
    self.empty_container_array(value_ty),
    new_values_slot,
  )
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("map_remove_and_get_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "map_remove_and_get_cond")
  let body_bb = self.add_block(func, "map_remove_and_get_body")
  let keep_bb = self.add_block(func, "map_remove_and_get_keep")
  let step_bb = self.add_block(func, "map_remove_and_get_step")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let _ = self.builder.createCondBr(
    self.builder.createICmpSLT(cmp_lhs, cmp_rhs),
    body_bb,
    rebuild_bb,
  )
  // The loop's exit predecessor for the result PHI (it is the
  // block that branches to `rebuild_bb` once the index reaches the
  // end, not `rebuild_bb` itself).
  let cond_exit = self.builder.getInsertBlock()
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createCondBr(
    self.builder.createICmpNE(index_value, hit),
    keep_bb,
    step_bb,
  )
  self.builder.setInsertPoint(keep_bb)
  let key_elem = self.builder.createLoad(
    self.elem_type(key_ty),
    self.element_ptr(keys, self.elem_type(key_ty), index_value),
  )
  self.incref(key_ty, key_elem)
  let value_elem = self.builder.createLoad(
    self.elem_type(value_ty),
    self.element_ptr(values, self.elem_type(value_ty), index_value),
  )
  self.incref(value_ty, value_elem)
  let _ = self.builder.createStore(
    self.container_push(
      key_ty,
      self.builder.createLoad(self.ptr_ty, new_keys_slot),
      key_elem,
    ),
    new_keys_slot,
  )
  let _ = self.builder.createStore(
    self.container_push(
      value_ty,
      self.builder.createLoad(self.ptr_ty, new_values_slot),
      value_elem,
    ),
    new_values_slot,
  )
  let keep_end = self.builder.getInsertBlock()
  if keep_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let _ = self.builder.createStore(
    self.builder.createAdd(next_value, (self.ctx.getConstInt32(1) : &@IR.Value)),
    index_ptr,
  )
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  // Hit only: install the rebuilt arrays and release the old ones.
  self.builder.setInsertPoint(rebuild_bb)
  let _ = self.builder.createStore(
    self.builder.createLoad(self.ptr_ty, new_keys_slot),
    self.map_field_ptr(map_ptr, 0),
  )
  let _ = self.builder.createStore(
    self.builder.createLoad(self.ptr_ty, new_values_slot),
    self.map_field_ptr(map_ptr, 1),
  )
  self.drop_value(ResArray(key_ty), keys)
  self.drop_value(ResArray(value_ty), values)
  self.drop_value(key_ty, key_value)
  let rebuild_end = self.builder.getInsertBlock()
  if rebuild_end.getTerminator() is None {
    let _ = self.builder.createBr(merge_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  let result = self.builder.createPHI(
    self.ptr_ty,
    name=self.fresh_name("map_remove_and_get_result"),
  )
  let _ = result.addIncoming(some_ptr, rebuild_end)
  let _ = result.addIncoming(none_ptr, done_end)
  Some((result : &@IR.Value))
}

///|
/// Copy a child array element-by-element into a fresh array of the
/// same element kind, incref'ing reference elements. Returns the
/// fresh owned array reference.
fn Lowerer::container_copy_array(
  self : Lowerer,
  array : &@IR.Value,
  elem_ty : ResTy,
) -> &@IR.Value raise {
  let length_value = self.builder.createLoad(
    self.i32_ty,
    self.header_meta_ptr(array),
  )
  let result_ptr = self.alloc_array_payload(elem_ty, length_value)
  let func = self.builder.getInsertFunction()
  let index_ptr = self.builder.createAlloca(
    self.i32_ty,
    name=self.fresh_name("container_copy_idx"),
  )
  let _ = self.builder.createStore(
    (self.ctx.getConstInt32(0) : &@IR.Value),
    index_ptr,
  )
  let cond_bb = self.add_block(func, "container_copy_cond")
  let body_bb = self.add_block(func, "container_copy_body")
  let step_bb = self.add_block(func, "container_copy_step")
  let merge_bb = self.add_block(func, "container_copy_merge")
  let _ = self.builder.createBr(cond_bb)
  self.builder.setInsertPoint(cond_bb)
  let current = self.builder.createLoad(self.i32_ty, index_ptr)
  let cmp_lhs = current
  let cmp_rhs = length_value
  let in_range = self.builder.createICmpSLT(cmp_lhs, cmp_rhs)
  if self.builder.getInsertBlock().getTerminator() is None {
    let _ = self.builder.createCondBr(in_range, body_bb, merge_bb)
  }
  self.builder.setInsertPoint(body_bb)
  let index_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let element = self.builder.createLoad(
    self.elem_type(elem_ty),
    self.element_ptr(array, self.elem_type(elem_ty), index_value),
  )
  self.incref(elem_ty, element)
  let _ = self.builder.createStore(
    element,
    self.element_ptr(result_ptr, self.elem_type(elem_ty), index_value),
  )
  let body_end = self.builder.getInsertBlock()
  if body_end.getTerminator() is None {
    let _ = self.builder.createBr(step_bb)
  }
  self.builder.setInsertPoint(step_bb)
  let next_value = self.builder.createLoad(self.i32_ty, index_ptr)
  let incremented = self.builder.createAdd(
    next_value,
    (self.ctx.getConstInt32(1) : &@IR.Value),
  )
  let _ = self.builder.createStore(incremented, index_ptr)
  let step_end = self.builder.getInsertBlock()
  if step_end.getTerminator() is None {
    let _ = self.builder.createBr(cond_bb)
  }
  self.builder.setInsertPoint(merge_bb)
  result_ptr
}

///|
/// Lower `m.copy()`: a fresh map whose key/value arrays are
/// independent copies (reference elements incref'd), so mutating
/// either map never affects the other. The target's fresh owned
/// reference is released.
fn Lowerer::lower_hashmap_copy(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let (key_ty, value_ty) = match target.ty {
    ResMap(key, value) => (key, value)
    _ =>
      raise FrontendError(
        "internal lowering error: '.copy()' target is not a HashMap",
      )
  }
  let map_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.copy()' target",
  )
  let keys = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 0),
  )
  let values = self.builder.createLoad(
    self.ptr_ty,
    self.map_field_ptr(map_ptr, 1),
  )
  let new_keys = self.container_copy_array(keys, key_ty)
  let new_values = self.container_copy_array(values, value_ty)
  let payload_ty = self.map_payload_type()
  let ptr = self.call_runtime_ptr("mb_regular_make_raw", [
    (
      self.ctx.getConstInt32(self.layout_id_of(map_key(key_ty, value_ty))) :
      &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((payload_ty : &@IR.Type)),
    ),
  ])
  let _ = self.builder.createStore(new_keys, self.map_field_ptr(ptr, 0))
  let _ = self.builder.createStore(new_values, self.map_field_ptr(ptr, 1))
  self.drop_value(target.ty, map_ptr)
  Some(ptr)
}

///|
/// Lower `s.copy()`: a fresh set whose element array is an
/// independent copy (reference elements incref'd). The target's
/// fresh owned reference is released.
fn Lowerer::lower_hashset_copy(
  self : Lowerer,
  target : TypedExpr,
  env : Map[String, &@IR.Value],
  mut_env : Map[String, &@IR.Value],
  loops : Array[LoopTarget],
) -> &@IR.Value? raise {
  let elem_ty = match target.ty {
    ResSet(elem) => elem
    _ =>
      raise FrontendError(
        "internal lowering error: '.copy()' target is not a HashSet",
      )
  }
  let set_ptr = self.lower_as_value(
    target, env, mut_env, loops, "'.copy()' target",
  )
  let elems = self.builder.createLoad(
    self.ptr_ty,
    self.set_field_ptr(set_ptr, 0),
  )
  let new_elems = self.container_copy_array(elems, elem_ty)
  let payload_ty = self.set_payload_type()
  let ptr = self.call_runtime_ptr("mb_regular_make_raw", [
    (self.ctx.getConstInt32(self.layout_id_of(set_key(elem_ty))) : &@IR.Value),
    self.ctx.getConstInt32(
      self.builder
      .getInsertFunction()
      .getModule()
      .getDataLayout()
      .getTypeAllocSize((payload_ty : &@IR.Type)),
    ),
  ])
  let _ = self.builder.createStore(new_elems, self.set_field_ptr(ptr, 0))
  self.drop_value(target.ty, set_ptr)
  Some(ptr)
}
