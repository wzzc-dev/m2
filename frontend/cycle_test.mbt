///|
test "cycle-capable struct/enum stamps layout ids and registers offsets" {
  let source =
    #|enum Link {
    #|  Ref(CycleNode)
    #|  Nil
    #|}
    #|struct CycleNode {
    #|  mut next : Link
    #|  v : Int
    #|}
    #|fn cycle_self() -> Int {
    #|  let mut n = CycleNode::{ next: Nil, v: 7 }
    #|  n.next = Ref(n)
    #|  n.v
    #|}
  let ir = ir_of(source)
  // Layout indices are word offsets into the flattened table:
  // CycleNode = 0 (3 words: 1 counted field), Link::Ref = 3,
  // Link::Nil = 6. `meta = (INDEXED << 30) | (offset << 8) | tag`.
  assert_has(ir, "define void @mb_init_layouts_entry()")
  assert_has(ir, "call ptr @mb_regular_make_raw(i32 0,")
  assert_has(ir, "call ptr @mb_regular_make_raw_tagged(i32 3, i32 0,")
  assert_has(ir, "call ptr @mb_regular_make_raw_tagged(i32 6, i32 1,")
  assert_has(ir, "call void @mb_init_layouts(ptr @moonbit_layout_table_data)")
  // Enum variants sit at successive word offsets, not base + tag.
  assert_has(ir, "@moonbit_layout_table_data")
  assert_has(ir, "@moonbit_layout_table_data")
  let riscv = riscv_of(source)
  assert_has(riscv, ".global mb_init_layouts_entry")
  assert_has(riscv, "moonbit_layout_table_data")
  let aarch64 = aarch64_of(source)
  assert_has(aarch64, ".global _mb_init_layouts_entry")
}
