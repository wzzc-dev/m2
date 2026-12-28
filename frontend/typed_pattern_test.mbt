///|
/// Typed patterns (`(x : Int)` in a `match` case, `guard` or `is`
/// pattern) extract the inner pattern; the annotation narrows the
/// binding, already inferred from the scrutinee in the subset.
test "typed patterns extract the inner pattern" {
  let source =
    #|fn from_option(x : Int?) -> Int {
    #|  match x {
    #|    Some((v : Int)) => v
    #|    None => 0
    #|  }
    #|}
    #|fn first(xs : Array[Int]) -> Int {
    #|  match xs {
    #|    [(head : Int), ..] => head
    #|    _ => -1
    #|  }
    #|}
    #|fn pair_sum(p : (Int, String)) -> Int {
    #|  match p {
    #|    ((n : Int), _) => n
    #|    _ => -1
    #|  }
    #|}
    #|fn main {
    #|  inspect(from_option(Some(41)), content="41")
    #|  inspect(first([7, 8]), content="7")
    #|  inspect(pair_sum((3, "x")), content="3")
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @from_option")
  assert_has(ir, "define i32 @first")
  assert_has(ir, "define i32 @pair_sum")
}
