///|
/// `T?` syntax sugar and bare `impl Trait for T` relation
/// declarations (extract 放行): `T?` extracts to the same
/// `TyNamedArgs("Option", ...)` as `Option[T]`, and a
/// `TopImplRelation` (no `with` body) is ignored so the following
/// `with` block stays the actual implementation.
test "T? as parameter and return type matches Option[T]" {
  let source =
    #|fn unwrap_or(x : Int?, fallback : Int) -> Int {
    #|  match x {
    #|    Some(v) => v
    #|    None => fallback
    #|  }
    #|}
    #|fn some_int() -> Int { unwrap_or(Some(41), 0) }
    #|fn none_int() -> Int { unwrap_or(None, 7) }
    #|fn maybe(x : Int) -> Int? {
    #|  if x > 0 { Some(x) } else { None }
    #|}
    #|fn use_maybe(x : Int) -> Int {
    #|  match maybe(x) {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @unwrap_or(ptr %x, i32 %fallback)")
  assert_has(ir, "define ptr @maybe(i32 %x)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "T? and Option[T] are interchangeable at call sites" {
  let source =
    #|fn take_opt(x : Option[Int]) -> Int {
    #|  match x {
    #|    Some(v) => v
    #|    None => 0
    #|  }
    #|}
    #|fn give_opt(x : Int) -> Int? { Some(x) }
    #|fn give_none() -> Int? { None }
    #|fn use_give(x : Int) -> Int { take_opt(give_opt(x)) }
    #|fn use_none() -> Int { take_opt(give_none()) }
    #|fn take_question(x : Int?) -> Int { take_opt(x) }
    #|fn use_question(x : Int) -> Int { take_question(Some(x)) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @give_opt(i32 %x)")
  assert_has(ir, "define ptr @give_none()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "T? as struct field and let annotation" {
  let source =
    #|struct Holder {
    #|  maybe : Int?
    #|}
    #|fn holder_value() -> Int {
    #|  let h = Holder::{ maybe: Some(17) }
    #|  match h.maybe {
    #|    Some(v) => v
    #|    None => 0
    #|  }
    #|}
    #|fn annotated() -> Int {
    #|  let mut v : Int? = None
    #|  v = Some(9)
    #|  match v {
    #|    Some(n) => n
    #|    None => -1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @holder_value()")
  assert_has(ir, "define i32 @annotated()")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "T? nested and in generic positions" {
  let source =
    #|fn [T] wrap(x : T) -> T? { Some(x) }
    #|fn [T] unwrap_or(x : T?, fallback : T) -> T {
    #|  match x {
    #|    Some(v) => v
    #|    None => fallback
    #|  }
    #|}
    #|fn pick_int() -> Int { unwrap_or(wrap(41), 0) }
    #|fn pick_bool() -> Int {
    #|  if unwrap_or(wrap(true), false) { 1 } else { 0 }
    #|}
    #|fn outer(x : Int??) -> Int {
    #|  match x {
    #|    Some(inner) =>
    #|      match inner {
    #|        Some(v) => v
    #|        None => -1
    #|      }
    #|    None => -2
    #|  }
    #|}
    #|fn outer_some() -> Int { outer(Some(Some(33))) }
    #|fn outer_none() -> Int { outer(None) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @wrap__Int(i32 %x)")
  assert_has(ir, "define i32 @unwrap_or__Int(ptr %x, i32 %fallback)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "T? as closure return type and in Array[T?]" {
  let source =
    #|fn make_iter() -> Int {
    #|  let f = fn() -> Int? { Some(5) }
    #|  match f() {
    #|    Some(v) => v
    #|    None => 0
    #|  }
    #|}
    #|fn first_opt(xs : Array[Int?]) -> Int {
    #|  match xs[0] {
    #|    Some(v) => v
    #|    None => -1
    #|  }
    #|}
    #|fn first_some() -> Int { first_opt([Some(3), None]) }
    #|fn first_none() -> Int { first_opt([None, Some(4)]) }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @make_iter()")
  assert_has(ir, "define i32 @first_opt(ptr %xs)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "T? of a non-primitive type" {
  let source =
    #|fn first_len(x : String?) -> Int {
    #|  match x {
    #|    Some(s) => s.length()
    #|    None => 0
    #|  }
    #|}
    #|fn some_len() -> Int { first_len(Some("hello")) }
    #|fn none_len() -> Int { first_len(None) }
    #|fn first_arr(x : Array[Int]?) -> Int {
    #|  match x {
    #|    Some(xs) => xs[0]
    #|    None => -1
    #|  }
    #|}
    #|fn some_arr() -> Int { first_arr(Some([9, 8])) }
    #|fn none_arr() -> Int { first_arr(None) }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @first_len(ptr %x)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "T? of a user struct type" {
  let source =
    #|struct Point {
    #|  pub x : Int
    #|  pub y : Int
    #|}
    #|fn origin() -> Point? { Some(Point::{ x: 1, y: 2 }) }
    #|fn absent() -> Point? { None }
    #|fn x_of(p : Point?) -> Int {
    #|  match p {
    #|    Some(pt) => pt.x
    #|    None => 0
    #|  }
    #|}
    #|fn some_x() -> Int { x_of(origin()) }
    #|fn none_x() -> Int { x_of(absent()) }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @origin()")
  assert_has(ir, "define i32 @x_of(ptr %p)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "bare impl relation is ignored and the with block implements" {
  let source =
    #|trait Show {
    #|  fn to_string(Self) -> String
    #|}
    #|impl Show for Bool
    #|impl Show for Bool with fn to_string(self) {
    #|  if self {
    #|    "true"
    #|  } else {
    #|    "false"
    #|  }
    #|}
    #|impl Show for String
    #|impl Show for String with fn to_string(self) {
    #|  self
    #|}
    #|fn show_bool(b : Bool) -> String { b.to_string() }
    #|fn show_str(s : String) -> String { s.to_string() }
  let ir = ir_of(source)
  assert_has(ir, "define ptr @impl_Show_Bool_to_string(i1 %self)")
  assert_has(ir, "define ptr @impl_Show_String_to_string(ptr %self)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "bare impl relation with attributes is ignored" {
  let source =
    #|trait Eq {
    #|  fn equal(Self, Self) -> Bool
    #|}
    #|#internal(experimental, "subject to breaking change without notice")
    #|#doc(hidden)
    #|impl Eq for Int
    #|impl Eq for Int with fn equal(self : Int, other : Int) -> Bool {
    #|  self == other
    #|}
    #|fn is_equal(a : Int, b : Int) -> Bool { a.equal(b) }
  let ir = ir_of(source)
  assert_has(ir, "define i1 @impl_Eq_Int32_equal(i32 %self, i32 %other)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "bare generic impl relation before its with block" {
  let source =
    #|trait Sized {
    #|  rank(self : Self) -> Int
    #|}
    #|impl[T] Sized for Array[T]
    #|impl[T] Sized for Array[T] with fn rank(self : Array[T]) -> Int {
    #|  self.length()
    #|}
    #|fn rank_int() -> Int {
    #|  [1, 2, 3].rank()
    #|}
    #|fn rank_string() -> Int {
    #|  ["a"].rank()
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @impl_Sized_Array__Int_rank(ptr %self)")
  assert_has(ir, "define i32 @impl_Sized_Array__String_rank(ptr %self)")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}

///|
test "bare impl relation alone produces no impl" {
  let source =
    #|trait Show {
    #|  fn to_string(Self) -> String
    #|}
    #|impl Show for Int
    #|fn plain(x : Int) -> Int { x + 1 }
  let ir = ir_of(source)
  assert_has(ir, "define i32 @plain(i32 %x)")
  assert_not_has(ir, "impl_Show_Int")
  let _ = riscv_of(source)
  let _ = aarch64_of(source)
}
