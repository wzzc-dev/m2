///|
test "expr as &Trait casts a concrete value to an opaque trait object" {
  let source =
    #|pub(open) trait Source {
    #|  fn next(Self) -> UInt64
    #|}
    #|struct ChaCha8 {
    #|  seed : Int32
    #|}
    #|impl Source for ChaCha8 with fn next(self : ChaCha8) -> UInt64 {
    #|  42UL
    #|}
    #|struct Rand {
    #|  source : &Source
    #|}
    #|fn make(seed : Int32) -> Rand {
    #|  { source: ChaCha8::{ seed: seed, } as &Source, }
    #|}
    #|fn get_next(r : Rand) -> UInt64 {
    #|  r.source.next()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define ptr @make(i32 %seed)")
  assert_has(ir, "define i64 @get_next(ptr %r)")
}

///|
test "expr as &Trait requires an impl of the trait for the value type" {
  let source =
    #|pub(open) trait Source {
    #|  fn next(Self) -> UInt64
    #|}
    #|struct ChaCha8 {
    #|  seed : Int32
    #|}
    #|fn make(seed : Int32) -> &Source {
    #|  ChaCha8::{ seed: seed, } as &Source
    #|}
  expect_failure(source, "no 'impl Source for ChaCha8' in scope")
}

///|
test "expr as a non-object type is rejected" {
  let source =
    #|fn make(seed : Int32) -> Int32 {
    #|  seed as Int32
    #|}
  expect_failure(source, "'as' casts only support trait-object targets")
}
