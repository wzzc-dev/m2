///|
test "nested alias patterns bind the whole sub-value at each level" {
  let source =
    #|struct Node[A] {
    #|  mut sibling : Node[A]?
    #|  value : A
    #|}
    #|fn[A] merges(x : Node[A]?) -> Node[A]? {
    #|  match x {
    #|    None => None
    #|    Some({ sibling: None, .. }) as x => x
    #|    Some({ sibling: Some({ sibling: s2, .. } as s1), .. } as x) => {
    #|      x.sibling = None
    #|      s1.sibling = None
    #|      s2
    #|    }
    #|    Some(_) => None
    #|  }
    #|}
  let _ = ir_of(source)
}
