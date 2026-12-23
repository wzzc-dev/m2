///|
/// Cross-package `pub struct` / `pub enum` / `pub trait` / `impl`
/// subset: imported type declarations are merged into the importing
/// package under the `alias__Name` namespace (see
/// `check_program_with_imports`), so the main package can declare
/// fields of imported types, construct imported enum variants,
/// match imported enums, and call imported `impl` methods (or write
/// its own `impl` for an imported type). The imported package
/// source is inlined here (mirroring `frontend/testpkg/testpkg.mbt`)
/// and passed to `compile_ir_with_imports`; the end-to-end
/// acceptance (both architectures, qemu) lives in `examples.mbt` /
/// `c/main.c` / `c/expected.txt` via `verify_cross.sh`.
let types_testpkg_source : String =
  #|pub fn add(a : Int, b : Int) -> Int {
  #|  a + b
  #|}
  #|
  #|pub struct Coord {
  #|  pub x : Int
  #|  pub mut y : Int
  #|  priv cache : Int
  #|}
  #|
  #|pub enum Figure {
  #|  Disk(Coord)
  #|  Blank
  #|}
  #|pub enum Shape {
  #|  Circle(Int)
  #|  Square(Int, Int)
  #|}
  #|pub trait Area {
  #|  area(self : Self) -> Int
  #|}
  #|impl Area for Shape with area(self) {
  #|  match self {
  #|    Circle(r) => r * 10
  #|    Square(w, h) => w + h
  #|  }
  #|}
  #|
  #|pub trait Sizable {
  #|  size(self : Self) -> Int
  #|}
  #|
  #|impl Sizable for Coord with size(self) {
  #|  self.x + self.y
  #|}
  #|
  #|pub fn origin_sum(p : Coord) -> Int {
  #|  p.x + p.y
  #|}
  #|
  #|pub struct Crate[T] {
  #|  pub mut v : T
  #|}
  #|
  #|struct SecretStruct {
  #|  x : Int
  #|}
  #|

///|
fn types_import_ir(source : String) -> String raise Failure {
  @frontend.compile_ir_with_imports(
    source,
    Map([("wzzc-dev/testpkg", types_testpkg_source)]),
  ).to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}

///|
fn types_import_failure(source : String) -> String raise Failure {
  let extracted : String? = try {
    let _ = @frontend.compile_ir_with_imports(
      source,
      Map([("wzzc-dev/testpkg", types_testpkg_source)]),
    )
    None
  } catch {
    FrontendError(message) => Some(message)
  }
  match extracted {
    Some(message) => message
    None =>
      fail("expected FrontendError, but compilation succeeded for:\n" + source)
  }
}

///|
test "import: qualified struct literal and field access use the mangled type" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn point_sum(x : Int, y : Int) -> Int {
    #|  let p = @testpkg.Coord::{ x: x, y: y }
    #|  p.x + p.y
    #|}
  let ir = types_import_ir(source)
  assert_has(ir, "define i32 @point_sum(i32 %x, i32 %y)")
  // The imported struct is merged under `testpkg__Coord`; its
  // drop helper and layout id come from the merged declaration.
  assert_has(ir, "define void @mb_drop_testpkg__Coord(ptr")
  assert_has(ir, "call void @mb_drop_testpkg__Coord(ptr")
  assert_not_has(ir, "mb_drop_Point(")
}

///|
test "import: struct field of imported type and imported fn taking it" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|struct Holder {
    #|  p : @testpkg.Coord
    #|  tag : Int
    #|}
    #|fn holder_sum(h : Holder) -> Int {
    #|  h.p.x + h.p.y + h.tag
    #|}
    #|fn via_imported_fn(x : Int, y : Int) -> Int {
    #|  @testpkg.origin_sum(@testpkg.Coord::{ x: x, y: y })
    #|}
  let ir = types_import_ir(source)
  assert_has(ir, "define i32 @holder_sum(ptr %h)")
  assert_has(ir, "define i32 @testpkg__origin_sum(ptr %p)")
  assert_has(ir, "call i32 @testpkg__origin_sum(ptr %0)")
}

///|
test "import: qualified enum construction and qualified match pattern" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn shape_area(s : @testpkg.Figure) -> Int {
    #|  match s {
    #|    @testpkg.Figure::Disk(p) => p.x * 10 + p.y
    #|    @testpkg.Figure::Blank => -1
    #|  }
    #|}
    #|fn make_circle(x : Int, y : Int) -> Int {
    #|  shape_area(@testpkg.Figure::Disk(@testpkg.Coord::{ x: x, y: y }))
    #|}
    #|fn make_dot() -> Int {
    #|  shape_area(@testpkg.Figure::Blank)
    #|}
  let ir = types_import_ir(source)
  assert_has(ir, "define i32 @shape_area(ptr %s)")
  assert_has(ir, "define i32 @make_circle(i32 %x, i32 %y)")
  assert_has(ir, "define i32 @make_dot()")
  assert_has(ir, "define void @mb_drop_testpkg__Figure(ptr")
}

///|
test "import: using type brings the imported type into bare scope" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|using @testpkg { type Coord }
    #|fn point_sum(p : Coord) -> Int {
    #|  let q = Coord::{ x: p.x, y: p.y }
    #|  q.x + q.y
    #|}
  let ir = types_import_ir(source)
  assert_has(ir, "define i32 @point_sum(ptr %p)")
  assert_has(ir, "define void @mb_drop_testpkg__Coord(ptr")
}

///|
test "import: imported impl method is callable on an imported type" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn point_size(x : Int, y : Int) -> Int {
    #|  @testpkg.Coord::{ x: x, y: y }.size()
    #|}
  let ir = types_import_ir(source)
  assert_has(
    ir, "define i32 @impl_testpkg__Sizable_testpkg__Coord_size(ptr %self)",
  )
  assert_has(ir, "call i32 @impl_testpkg__Sizable_testpkg__Coord_size(ptr %0)")
}

///|
test "import: main package can impl a local trait for an imported type" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|trait Doubler {
    #|  dbl(self : Self) -> Int
    #|}
    #|impl Doubler for @testpkg.Coord with dbl(self) {
    #|  self.x * 2 + self.y
    #|}
    #|fn point_dbl(x : Int, y : Int) -> Int {
    #|  @testpkg.Coord::{ x: x, y: y }.dbl()
    #|}
  let ir = types_import_ir(source)
  assert_has(ir, "define i32 @impl_Doubler_testpkg__Coord_dbl(ptr %self)")
  assert_has(ir, "call i32 @impl_Doubler_testpkg__Coord_dbl(ptr %0)")
}

///|
test "import: generic imported struct monomorphizes with alias prefix" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn box_get(b : @testpkg.Crate[Int]) -> Int {
    #|  b.v
    #|}
    #|fn make_box(v : Int) -> Int {
    #|  box_get(@testpkg.Crate::{ v: v })
    #|}
  let ir = types_import_ir(source)
  assert_has(ir, "define i32 @box_get(ptr %b)")
  assert_has(ir, "define void @mb_drop_testpkg__Crate__Int(ptr")
}

///|
test "import: non-pub struct is not visible across packages" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn hidden_sum() -> Int {
    #|  let h = @testpkg.SecretStruct::{ x: 1 }
    #|  h.x
    #|}
  let message = types_import_failure(source)
  assert_true(
    message.contains(
      "unknown struct type 'testpkg__SecretStruct'".to_string_view(),
    ),
  )
}

///|
test "import: priv field of an imported struct is not visible" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn point_cache(x : Int, y : Int) -> Int {
    #|  let p = @testpkg.Coord::{ x: x, y: y }
    #|  p.cache
    #|}
  let message = types_import_failure(source)
  assert_true(
    message.contains(
      "struct 'testpkg__Coord' has no field 'cache'".to_string_view(),
    ),
  )
}

///|
test "import: local type with the same spelling coexists with the imported one" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|struct Coord {
    #|  x : Int
    #|}
    #|fn local_sum(x : Int) -> Int {
    #|  let p = Coord::{ x: x }
    #|  p.x + 1
    #|}
    #|fn imported_sum(x : Int, y : Int) -> Int {
    #|  let p = @testpkg.Coord::{ x: x, y: y }
    #|  p.x + p.y
    #|}
  let ir = types_import_ir(source)
  assert_has(ir, "define i32 @local_sum(i32 %x)")
  assert_has(ir, "define i32 @imported_sum(i32 %x, i32 %y)")
  assert_has(ir, "define void @mb_drop_Coord(ptr")
  assert_has(ir, "define void @mb_drop_testpkg__Coord(ptr")
}

///|
test "import: enum variant of an imported type in a local enum" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|enum Wrap {
    #|  Holds(@testpkg.Coord)
    #|  Empty
    #|}
    #|fn wrap_sum(w : Wrap) -> Int {
    #|  match w {
    #|    Holds(p) => p.x + p.y
    #|    Empty => 0
    #|  }
    #|}
  let ir = types_import_ir(source)
  assert_has(ir, "define i32 @wrap_sum(ptr %w)")
  assert_has(ir, "define void @mb_drop_Wrap(ptr")
}

///|
test "import: same-named enum and variants coexist across packages" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|enum Shape {
    #|  Circle(Int)
    #|  Triangle(Int, Int)
    #|}
    #|fn local_area(s : Shape) -> Int {
    #|  match s {
    #|    Circle(r) => r * r
    #|    Triangle(w, h) => w * h
    #|  }
    #|}
    #|fn imported_area(s : @testpkg.Shape) -> Int {
    #|  match s {
    #|    @testpkg.Shape::Circle(r) => r * 10
    #|    @testpkg.Shape::Square(w, h) => w + h
    #|  }
    #|}
    #|fn local_make(r : Int) -> Int {
    #|  local_area(Circle(r))
    #|}
    #|fn imported_make(r : Int) -> Int {
    #|  imported_area(@testpkg.Shape::Circle(r))
    #|}
  let ir = types_import_ir(source)
  assert_has(ir, "define i32 @local_area(ptr %s)")
  assert_has(ir, "define i32 @imported_area(ptr %s)")
  assert_has(ir, "define i32 @local_make(i32 %r)")
  assert_has(ir, "define i32 @imported_make(i32 %r)")
  assert_has(ir, "define void @mb_drop_Shape(ptr")
  assert_has(ir, "define void @mb_drop_testpkg__Shape(ptr")
}

///|
test "import: qualified variant construction by package name" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn qualified_circle(r : Int) -> Int {
    #|  match @testpkg.Circle(r) {
    #|    @testpkg.Shape::Circle(v) => v + 1
    #|    @testpkg.Shape::Square(_, _) => -1
    #|  }
    #|}
  let ir = types_import_ir(source)
  assert_has(ir, "define i32 @qualified_circle(i32 %r)")
  assert_has(ir, "define void @mb_drop_testpkg__Shape(ptr")
}

///|
test "import: using a variant brings the bare spelling into scope" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|using @testpkg { Circle as ImportedCircle }
    #|enum Shape {
    #|  Circle(Int)
    #|  Triangle(Int, Int)
    #|}
    #|fn via_using(r : Int) -> Int {
    #|  match ImportedCircle(r) {
    #|    ImportedCircle(v) => v * 2
    #|    _ => -1
    #|  }
    #|}
    #|fn local_still_works(r : Int) -> Int {
    #|  match Circle(r) {
    #|    Circle(v) => v + 1
    #|    _ => -1
    #|  }
    #|}
  let ir = types_import_ir(source)
  assert_has(ir, "define i32 @via_using(i32 %r)")
  assert_has(ir, "define i32 @local_still_works(i32 %r)")
  assert_has(ir, "define void @mb_drop_testpkg__Shape(ptr")
  assert_has(ir, "define void @mb_drop_Shape(ptr")
}

///|
test "import: using the imported enum type qualifies its variants" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|using @testpkg { type Shape as ImportedShape }
    #|fn via_type_using(r : Int) -> Int {
    #|  match ImportedShape::Circle(r) {
    #|    ImportedShape::Circle(v) => v * 3
    #|    _ => -1
    #|  }
    #|}
  let ir = types_import_ir(source)
  assert_has(ir, "define i32 @via_type_using(i32 %r)")
  assert_has(ir, "define void @mb_drop_testpkg__Shape(ptr")
}

///|
test "import: imported trait impl on a same-named enum is distinct" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|trait Area {
    #|  area(self : Self) -> Int
    #|}
    #|enum Shape {
    #|  Circle(Int)
    #|  Triangle(Int, Int)
    #|}
    #|impl Area for Shape with area(self) {
    #|  match self {
    #|    Circle(r) => r * r
    #|    Triangle(w, h) => w * h
    #|  }
    #|}
    #|fn local_area(r : Int) -> Int {
    #|  Circle(r).area()
    #|}
    #|fn imported_area(r : Int) -> Int {
    #|  @testpkg.Shape::Circle(r).area()
    #|}
  let ir = types_import_ir(source)
  assert_has(ir, "define i32 @impl_Area_Shape_area(ptr %self)")
  assert_has(
    ir, "define i32 @impl_testpkg__Area_testpkg__Shape_area(ptr %self)",
  )
  assert_has(ir, "define i32 @local_area(i32 %r)")
  assert_has(ir, "define i32 @imported_area(i32 %r)")
}

///|
test "import: bare variant with no local declaration is rejected" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn no_local(r : Int) -> Int {
    #|  Circle(r)
    #|}
  let message = types_import_failure(source)
  assert_true(
    message.contains("unknown enum variant 'Circle'".to_string_view()),
  )
}

///|
test "import: qualified variant of an unimported package is rejected" {
  let source =
    #|import { "wzzc-dev/testpkg" }
    #|fn unimported(r : Int) -> Int {
    #|  match @other.Circle(r) {
    #|    _ => -1
    #|  }
    #|}
  let message = types_import_failure(source)
  assert_true(
    message.contains("uses unimported package 'other'".to_string_view()),
  )
}

///|
test "import: using a name that is no variant of the package is rejected" {
  let message = types_import_failure(
    (
      #|import { "wzzc-dev/testpkg" }
      #|using @testpkg { NoVariant }
      #|fn via_using() -> Int {
      #|  -1
      #|}
    ),
  )
  assert_true(
    message.contains(
      "using 'NoVariant' names unknown function, constant or variant 'NoVariant'".to_string_view(),
    ),
  )
}
