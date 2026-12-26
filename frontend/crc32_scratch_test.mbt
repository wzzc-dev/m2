test "scratch: user struct Type::Type() constructor, bare and qualified" {
  let source =
    #|struct Crc32 { mut state : UInt32 }
    #|fn Crc32::Crc32() -> Crc32 { { state: 0, } }
    #|fn make() -> UInt32 {
    #|  let d = Crc32()
    #|  d.state
    #|}
    #|fn make_q() -> UInt32 {
    #|  let d = Crc32::Crc32()
    #|  d.state
    #|}
  let ir = ir_of(source)
  assert_true(ir.contains("define i32 @make"))
  assert_true(ir.contains("define i32 @make_q"))
  assert_true(ir.contains("Crc32__Crc32"))
}

test "scratch: imported package bare Type::Type() constructor" {
  let dep =
    #|struct Crc32 { mut state : UInt32 }
    #|pub fn Crc32::Crc32() -> Crc32 {
    #|  { state: 0, }
    #|}
    #|pub fn checksum() -> UInt32 {
    #|  let d = Crc32()
    #|  d.state
    #|}
  let main =
    #|import { "wzzc-dev/crc32" }
    #|fn use_it() -> UInt32 {
    #|  @crc32.checksum()
    #|}
  let imports : Map[String, String] = Map([])
  imports.set("wzzc-dev/crc32", dep)
  let ir =
    @frontend
    .compile_ir_with_imports(main, imports)
    .to_string() catch {
      FrontendError(message) => fail("unexpected FrontendError: " + message)
    }
  assert_true(ir.contains("define i32 @use_it"))
}
