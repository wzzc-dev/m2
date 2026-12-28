///|
/// `Iter2::new` is an associated constructor whose return type
/// `Iter2[X, Y]` degrades to `Iter[(X, Y)]`; the receiver check
/// accepts it through the `TyIter` arm of `is_receiver_type`.
test "Iter2::new associated constructor extracts" {
  let source =
    #|pub(all) struct Iter2[X, Y](Iter[(X, Y)])
    #|pub fn[X, Y] Iter2::new(f : () -> (X, Y)?, size_hint? : Int32) -> Iter2[X, Y] {
    #|  let size_hint = match size_hint {
    #|    Some(n) if n > 0 => Some(n)
    #|    Some(_) => Some(0)
    #|    None => None
    #|  }
    #|  Iter2({ f, size_hint, })
    #|}
    #|fn make_pair_iter() -> Iter2[Int32, Int32] {
    #|  Iter2::new(() => None)
    #|}
}
