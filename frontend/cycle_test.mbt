///|
test "cycle-capable struct/enum stamps layout ids and registers offsets" {
  let source =
    #|enum Link {
    #|  Ref(CycleNode)
    #|  None
    #|}
    #|struct CycleNode {
    #|  mut next : Link
    #|  v : Int
    #|}
    #|fn cycle_self() -> Int {
    #|  let mut n = CycleNode::{ next: None, v: 7 }
    #|  n.next = Ref(n)
    #|  n.v
    #|}
  let ir = ir_of(source)
  // Layout ids are assigned in declaration order (struct first,
  // then enum): CycleNode = 0, Link = 1. `meta = (id << 8) | tag`.
  assert_has(ir, "define void @mb_register_layouts()")
  assert_has(ir, "call ptr @mb_struct_make_raw(i32 0,")
  assert_has(ir, "call ptr @mb_enum_make_raw(i32 1, i32 0,")
  assert_has(ir, "call ptr @mb_enum_make_raw(i32 1, i32 1,")
  assert_has(
    ir, "call void @mb_register_layout(i32 0, i32 1, ptr @mb_layout_CycleNode)",
  )
  // Enum variants register under base_id + tag: Ref = 1, None = 2.
  assert_has(
    ir, "call void @mb_register_layout(i32 1, i32 1, ptr @mb_layout_Link_Ref)",
  )
  assert_has(
    ir, "call void @mb_register_layout(i32 2, i32 0, ptr @mb_layout_Link_None)",
  )
  let riscv = riscv_of(source)
  assert_has(riscv, ".global mb_register_layouts")
  assert_has(riscv, "mb_layout_CycleNode")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _mb_register_layouts")
}
