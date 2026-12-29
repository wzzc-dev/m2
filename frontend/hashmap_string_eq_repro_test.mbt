///|
test "HashMap[String, String] equality lowers" {
  let _ = ir_of(
    "fn main() { let a : HashMap[String, String] = HashMap([]); let b : HashMap[String, String] = HashMap([]); let _ = a == b }",
  )
}

///|
test "Array[String] equality lowers" {
  let _ = ir_of(
    "fn main() { let a : Array[String] = []; let b : Array[String] = []; let _ = a == b }",
  )
}

///|
test "Array[Array[String]] equality lowers" {
  let _ = ir_of(
    "fn main() { let a : Array[Array[String]] = []; let b : Array[Array[String]] = []; let _ = a == b }",
  )
}

///|
test "HashMap[String, Int] equality lowers" {
  let _ = ir_of(
    "fn main() { let a : HashMap[String, Int] = HashMap([]); let b : HashMap[String, Int] = HashMap([]); let _ = a == b }",
  )
}

///|
test "HashMap[Int, String] equality lowers" {
  let _ = ir_of(
    "fn main() { let a : HashMap[Int, String] = HashMap([]); let b : HashMap[Int, String] = HashMap([]); let _ = a == b }",
  )
}

///|
test "assert_eq on enum lowers" {
  let _ = ir_of(
    "enum Color {\n  Red\n  Green\n}\nfn main() {\n  let a = Red\n  let b = Red\n  assert_eq(a, b)\n}",
  )
}

///|
test "assert_eq on Array[String] lowers" {
  let _ = ir_of(
    "fn main() { let a : Array[String] = []; let b : Array[String] = []; assert_eq(a, b) }",
  )
}

///|
test "assert_eq on Option[String] lowers" {
  let _ = ir_of(
    "fn main() { let a : String? = Some(\"x\"); let b : String? = Some(\"x\"); assert_eq(a, b) }",
  )
}

///|
test "enum == lowers structurally" {
  let _ = ir_of(
    "enum Color {\n  Red\n  Green\n}\nfn main() {\n  let a = Red\n  let b = Red\n  let _ = a == b\n}",
  )
}

///|
test "Option == lowers structurally" {
  let _ = ir_of(
    "fn main() {\n  let a : String? = Some(\"x\")\n  let b : String? = Some(\"x\")\n  let _ = a == b\n}",
  )
}

///|
test "enum != lowers structurally" {
  let _ = ir_of(
    "enum Color {\n  Red\n  Green\n}\nfn main() {\n  let a = Red\n  let b = Green\n  let _ = a != b\n}",
  )
}

///|
test "assert_eq on Option[tuple] lowers" {
  let _ = ir_of(
    "fn main() {\n  let a : (String, String)? = Some((\"x\", \"y\"))\n  let b : (String, String)? = Some((\"x\", \"y\"))\n  assert_eq(a, b)\n}",
  )
}

///|
test "StringBuilder constructor lowers" {
  let _ = ir_of(
    "fn main() {\n  let buf = StringBuilder(capacity=8)\n  buf.write_string(\"hi\")\n  let _ = buf.to_string()\n}",
  )
}

///|
test "StringBuilder zero arg lowers" {
  let _ = ir_of(
    "fn main() {\n  let buf = StringBuilder()\n  let _ = buf.to_string()\n}",
  )
}

///|
test "struct with Unit field lowers" {
  let _ = ir_of(
    "struct Holder {\n  mut val : Unit\n}\nfn main() {\n  let h = Holder::{ val: () }\n  let _ = h\n}",
  )
}

///|
test "UInt64 constructor lowers" {
  let _ = ir_of(
    "fn main() {\n  let a = UInt64(0xffffffff)\n  let b = UInt64(1)\n  let _ = a + b\n}",
  )
}

///|
test "Int64 constructor lowers" {
  let _ = ir_of("fn main() {\n  let a = Int64(-1)\n  let _ = a\n}")
}

///|
test "user struct sub method lowers" {
  let _ = ir_of(
    "struct DD {\n  hi : Double\n  lo : Double\n}\nfn DD::sub(self : DD, other : DD) -> DD { DD::{ hi: self.hi - other.hi, lo: self.lo - other.lo, } }\nfn main() {\n  let a = DD::{ hi: 1.0, lo: 0.0, }\n  let b = DD::{ hi: 0.5, lo: 0.0, }\n  let _ = a.sub(b)\n}",
  )
}

///|
test "bool tuple match exhaustive lowers" {
  let _ = ir_of(
    "fn f(swap : Bool, negative : Bool) -> Int {\n  match (swap, negative) {\n    (false, false) => 1\n    (true, false) => 2\n    (false, true) => 3\n    (true, true) => 4\n  }\n}\nfn main() {\n  let _ = f(true, false)\n}",
  )
}

///|
test "user struct shl method via operator lowers" {
  let _ = ir_of(
    "struct Big {\n  v : Int\n}\nfn Big::shl(self : Big, n : Int) -> Big { Big::{ v: self.v * 2, } }\nfn main() {\n  let a = Big::{ v: 1, }\n  let _ = a << 3\n}",
  )
}

///|
test "compare-only impl ordered operator lowers" {
  let _ = ir_of(
    "struct Big {\n  v : Int\n}\ntrait Cmp { fn compare(self : Self, other : Self) -> Int }\nimpl Cmp for Big with fn compare(self : Big, other : Big) -> Int { self.v }\nfn main() {\n  let a = Big::{ v: 3, }\n  let b = Big::{ v: 2, }\n  let _ = a >= b\n}",
  )
}

///|
test "bitand impl operator lowers" {
  let _ = ir_of(
    "struct Big {\n  v : Int\n}\ntrait Band { fn land(self : Self, other : Self) -> Self }\nimpl Band for Big with fn land(self : Big, other : Big) -> Big { Big::{ v: self.v, } }\nfn main() {\n  let a = Big::{ v: 3, }\n  let b = Big::{ v: 2, }\n  let _ = a & b\n}",
  )
}

///|
test "Double fma lowers" {
  let _ = ir_of(
    "fn main() {\n  let a : Double = 1.5\n  let b : Double = 2.0\n  let c : Double = 0.25\n  let _ = a.fma(b, c)\n}",
  )
}

///|
test "Sub impl operator lowers" {
  let _ = ir_of(
    "struct Big {\n  v : Int\n}\nimpl Sub for Big with fn sub(self : Big, other : Big) -> Big { Big::{ v: self.v, } }\nfn main() {\n  let a = Big::{ v: 3, }\n  let b = Big::{ v: 2, }\n  let _ = a - b\n}",
  )
}

test "imported priv struct Sub impl operator lowers" {
  let main_text = "import { \"moonbitlang/core/bigint\" }\nfn main() {\n  let a : @bigint.BigInt = @bigint.BigInt::from_int(3)\n  let b : @bigint.BigInt = @bigint.BigInt::from_int(2)\n  let _ = a - b\n}\n"
  let bigint_src = "#valtype\nstruct BigInt {\n  limbs : FixedArray[UInt64]\n  sign : Sign\n  len : Int32\n}\npriv enum Sign {\n  Positive\n  Negative\n}\npub fn BigInt::from_int(n : Int) -> BigInt { BigInt::{ limbs: [], sign: Positive, len: 1, } }\npub impl Sub for BigInt with fn sub(self : BigInt, other : BigInt) -> BigInt { BigInt::{ limbs: [], sign: Positive, len: 1, } }\n"
  let _ = @frontend
    .compile_ir_with_imports(main_text, Map([("moonbitlang/core/bigint", bigint_src)]))
    .to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}


test "DIAG imported priv struct Sub impl lowers" {
  let main_text = "import { \"moonbitlang/core/bigint\" }\nfn main() {\n  let a : @bigint.BigInt = @bigint.BigInt::from_int(3)\n  let b : @bigint.BigInt = @bigint.BigInt::from_int(2)\n  let _ = a - b\n}\n"
  let bigint_src = "#valtype\nstruct BigInt {\n  limbs : FixedArray[UInt64]\n  sign : Sign\n  len : Int32\n}\npriv enum Sign {\n  Positive\n  Negative\n}\npub fn BigInt::from_int(n : Int) -> BigInt { BigInt::{ limbs: [], sign: Positive, len: 1, } }\npub impl Sub for BigInt with fn sub(self : BigInt, other : BigInt) -> BigInt { BigInt::{ limbs: [], sign: Positive, len: 1, } }\n"
  try {
    let _ = @frontend
      .compile_ir_with_imports(main_text, Map([("moonbitlang/core/bigint", bigint_src)]))
      .to_string()
  } catch {
    FrontendError(message) => fail("DIAG FrontendError: " + message)
  }
}

test "imported priv struct Sub impl with preceding impls lowers" {
  let main_text = "import { \"moonbitlang/core/bigint\" }\nfn main() {\n  let a : @bigint.BigInt = @bigint.BigInt::from_int(3)\n  let b : @bigint.BigInt = @bigint.BigInt::from_int(2)\n  let _ = a - b\n}\n"
  let bigint_src = "#valtype\nstruct BigInt {\n  limbs : FixedArray[UInt64]\n  sign : Sign\n  len : Int32\n}\npriv enum Sign {\n  Positive\n  Negative\n}\npub fn BigInt::from_int(n : Int) -> BigInt { BigInt::{ limbs: [], sign: Positive, len: 1, } }\npub impl Add for BigInt with fn add(self : BigInt, other : BigInt) -> BigInt { BigInt::{ limbs: [], sign: Positive, len: 1, } }\npub impl Sub for BigInt with fn sub(self : BigInt, other : BigInt) -> BigInt { BigInt::{ limbs: [], sign: Positive, len: 1, } }\npub impl Mul for BigInt with fn mul(self : BigInt, other : BigInt) -> BigInt { BigInt::{ limbs: [], sign: Positive, len: 1, } }\n"
  let _ = @frontend
    .compile_ir_with_imports(main_text, Map([("moonbitlang/core/bigint", bigint_src)]))
    .to_string() catch {
    FrontendError(message) => fail("unexpected FrontendError: " + message)
  }
}
