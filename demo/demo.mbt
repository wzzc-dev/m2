///|
fn build_add_module(ctx : @IR.Context, name : String) -> @IR.Module raise {
  let mod = ctx.addModule(name)
  let i32_t = ctx.getInt32Ty()
  let f_type = ctx.getFunctionType(i32_t, [i32_t, i32_t])
  let f = mod.addFunction(f_type, "add")
  let bb = f.addBasicBlock(name="entry")
  let builder = ctx.createBuilder()
  builder.setInsertPoint(bb)
  let x = f.getArg(0).unwrap()
  x.setName("x")
  let y = f.getArg(1).unwrap()
  y.setName("y")
  let sum = builder.createAdd(x, y, name="sum")
  let _ = builder.createRet(sum)
  mod
}

///|
pub fn riscv64_add_assembly() -> String raise {
  let ctx = @IR.Context::new()
  @riscv64.compile(build_add_module(ctx, "add_riscv64")).to_string()
}

///|
pub fn aarch64_add_assembly() -> String raise {
  let ctx = @IR.Context::new()
  @aarch64.compile(build_add_module(ctx, "add_aarch64")).to_string()
}
