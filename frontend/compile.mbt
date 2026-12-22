///|
/// Parse, extract the supported subset, typecheck and lower `source` into
/// MoonLLVM IR.
pub fn compile_ir(source : String) -> @IR.Module raise FrontendError {
  try {
    let program = extract_program(source)
    let typed = check_program(program)
    lower_program(typed)
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e => raise FrontendError(e.to_string())
  }
}

///|
/// Compile `source` to riscv64 assembly text through MoonMIR.
pub fn riscv64_assembly(source : String) -> String raise FrontendError {
  try {
    let module_ = compile_ir(source)
    @riscv64.compile(module_).to_string()
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e => raise FrontendError("MoonMIR riscv64 backend error: \{e.to_string()}")
  }
}

///|
/// Compile `source` to aarch64 assembly text through MoonMIR.
pub fn aarch64_assembly(source : String) -> String raise FrontendError {
  try {
    let module_ = compile_ir(source)
    @aarch64.compile(module_).to_string()
  } catch {
    FrontendError(message) => raise FrontendError(message)
    e => raise FrontendError("MoonMIR aarch64 backend error: \{e.to_string()}")
  }
}
