///|
/// Trait-object (`&Trait`) vtable dispatch for `Debug` and
/// `ToJson`: a concrete value coerced to `&Debug` / `&ToJson` at a
/// parameter boundary is wrapped in a `{data, vtable}` object, and
/// `to_repr()` / `to_json()` calls on the object dispatch through
/// the per-self vtable (`__mb_vt_<trait>_<self>` globals with
/// trampolines). The IR checks below pin the vtable global and the
/// trampoline; the dispatch itself is exercised by the four-package
/// test modes (ed25519's `debug_inspect`, win32's `json_inspect`).
test "&Debug parameter coerces a String and emits a vtable" {
  let source =
    #|fn repr_of(x : &Debug) -> Int { 0 }
    #|fn use_debug() -> Int { repr_of("hello") }
    #|fn main() -> Int { use_debug() }
  let ir = ir_of(source)
  assert_has(ir, "__mb_vt_Debug_String")
  assert_has(ir, "__mb_vt_tramp_Debug_to_repr_String")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "&ToJson parameter coerces an Int and emits a vtable" {
  let source =
    #|fn json_of(x : &ToJson) -> Int { 0 }
    #|fn use_json() -> Int { json_of(42) }
    #|fn main() -> Int { use_json() }
  let ir = ir_of(source)
  assert_has(ir, "__mb_vt_ToJson_Int")
  assert_has(ir, "__mb_vt_tramp_ToJson_to_json_Int")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "&Debug method call dispatches through the vtable" {
  let source =
    #|fn render(x : &Debug) -> Repr { x.to_repr() }
    #|fn main() -> Int { let _ = render("hello"); 0 }
  let ir = ir_of(source)
  assert_has(ir, "__mb_vt_tramp_Debug_to_repr_String")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "&ToJson method call dispatches through the vtable" {
  let source =
    #|fn render(x : &ToJson) -> Json { x.to_json() }
    #|fn main() -> Int { let _ = render(42); 0 }
  let ir = ir_of(source)
  assert_has(ir, "__mb_vt_tramp_ToJson_to_json_Int")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "&Debug coercion rejects a value with no Debug impl" {
  let bad =
    #|struct Plain {
    #|  x : Int32
    #|}
    #|fn repr_of(x : &Debug) -> Int { 0 }
    #|fn main() -> Int { repr_of({ x: 1, }) }
  let message : String? = try {
    let _ = @frontend.compile_ir(bad)
    None
  } catch {
    FrontendError(message) => Some(message)
  }
  match message {
    Some(message) =>
      if !message.contains("has no impl of method 'to_repr'") {
        fail("unexpected error message: " + message)
      }
    None => fail("expected FrontendError, but compilation succeeded")
  }
}

///|
test "&ToJson coercion rejects a value with no ToJson impl" {
  let bad =
    #|struct Plain {
    #|  x : Int32
    #|}
    #|fn json_of(x : &ToJson) -> Int { 0 }
    #|fn main() -> Int { json_of({ x: 1, }) }
  let message : String? = try {
    let _ = @frontend.compile_ir(bad)
    None
  } catch {
    FrontendError(message) => Some(message)
  }
  match message {
    Some(message) =>
      if !message.contains("has no impl of method 'to_json'") {
        fail("unexpected error message: " + message)
      }
    None => fail("expected FrontendError, but compilation succeeded")
  }
}
