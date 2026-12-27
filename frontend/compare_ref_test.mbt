///|
test "qualified UInt32::compare and friends" {
  let source =
    #|fn main {
    #|  let u1 : UInt = 1
    #|  let u2 : UInt = 2
    #|  let a = UInt32::compare(u1, u2)
    #|  let u64a : UInt64 = 1
    #|  let u64b : UInt64 = 2
    #|  let b = UInt64::compare(u64a, u64b)
    #|  let c = Int32::compare(1, 2)
    #|  let i64a : Int64 = 1
    #|  let i64b : Int64 = 2
    #|  let d = Int64::compare(i64a, i64b)
    #|  let _ = (a, b, c, d)
    #|}
  let _ = ir_of(source)
}
