///|
test "if with else joins Int branches with a PHI" {
  let source =
    #|fn choose(c : Bool) -> Int {
    #|  if c { 1 } else { 2 }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @choose(i1 %c)")
  assert_has(ir, "br i1 %c, label %then_")
  assert_has(ir, "label %else_")
  assert_has(ir, "br label %merge_")
  assert_has(ir, "phi i32 [ 1, %then_")
  assert_has(ir, "[ 2, %else_")
  assert_has(ir, "ret i32 %phi_")
}

///|
test "if with else joins Bool branches with an i1 PHI" {
  let source =
    #|fn flip_if(c : Bool) -> Bool {
    #|  if c { false } else { true }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i1 @flip_if(i1 %c)")
  assert_has(ir, "br i1 %c, label %then_")
  assert_has(ir, "phi i1 [ false, %then_")
  assert_has(ir, "[ true, %else_")
  assert_has(ir, "ret i1 %phi_")
}

///|
test "if without else has Unit result and no PHI" {
  let source =
    #|fn maybe_inc(x : Int) -> Unit {
    #|  if x > 0 {
    #|    let _ = x + 1
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define void @maybe_inc(i32 %x)")
  let body = fn_body(ir, "maybe_inc")
  assert_has(ir, "icmp sgt i32 %x, 0")
  assert_has(ir, "br i1")
  assert_has(ir, "then_")
  assert_has(ir, "merge_")
  assert_has(ir, "add i32 %x, 1")
  assert_has(ir, "ret void")
  assert_not_has(body, "phi")
}

///|
test "if with both branches returning removes unreachable merge" {
  let source =
    #|fn abs_early(x : Int) -> Int {
    #|  if x >= 0 {
    #|    return x
    #|  } else {
    #|    return 0 - x
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @abs_early(i32 %x)")
  let body = fn_body(ir, "abs_early")
  assert_has(ir, "icmp sge i32 %x, 0")
  assert_has(ir, "br i1")
  assert_has(ir, "ret i32 %x")
  assert_has(ir, "sub i32 0, %x")
  assert_has(ir, "ret i32 %")
  assert_not_has(body, "merge_")
  assert_not_has(body, "phi")
}

///|
test "if with one returning branch passes the other value through" {
  let source =
    #|fn choose_early(x : Int) -> Int {
    #|  if x > 0 {
    #|    return 1
    #|  } else {
    #|    2
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @choose_early(i32 %x)")
  let body = fn_body(ir, "choose_early")
  assert_has(ir, "icmp sgt i32 %x, 0")
  assert_has(ir, "br i1")
  assert_has(ir, "then_")
  assert_has(ir, "else_")
  assert_has(ir, "merge_")
  assert_has(ir, "ret i32 1")
  assert_has(ir, "ret i32 2")
  assert_not_has(body, "phi")
}

///|
test "conditional return inside a sequence continues in merge block" {
  let source =
    #|fn positive_or_zero(x : Int) -> Int {
    #|  if x < 0 {
    #|    return 0
    #|  }
    #|  x
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @positive_or_zero(i32 %x)")
  let body = fn_body(ir, "positive_or_zero")
  assert_has(ir, "icmp slt i32 %x, 0")
  assert_has(ir, "br i1")
  assert_has(ir, "then_")
  assert_has(ir, "merge_")
  assert_has(ir, "ret i32 0")
  assert_has(ir, "ret i32 %x")
  assert_not_has(body, "phi")
}

///|
test "match single catch-all takes fast path without blocks" {
  let source =
    #|fn bump(x : Int) -> Int {
    #|  match x { y => y + 1 }
    #|}
    #|fn fixed(x : Int) -> Int {
    #|  match x { _ => 5 }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @bump(i32 %x)")
  assert_has(ir, "add i32 %x, 1")
  assert_has(ir, "ret i32 %")
  assert_has(ir, "define i32 @fixed(i32 %x)")
  let body = fn_body(ir, "fixed")
  assert_has(ir, "ret i32 5")
  assert_not_has(ir, "match_")
  assert_not_has(body, "phi")
}

///|
test "match Int literals with wildcard catch-all" {
  let source =
    #|fn label(x : Int) -> Int {
    #|  match x {
    #|    0 => 10
    #|    1 => 20
    #|    _ => 30
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @label(i32 %x)")
  assert_has(ir, "icmp eq i32 %x, 0")
  assert_has(ir, "icmp eq i32 %x, 1")
  assert_has(ir, "match_test_")
  assert_has(ir, "match_case_")
  assert_has(ir, "match_merge_")
  assert_has(ir, "phi i32")
  assert_has(ir, "[ 10, %match_case_")
  assert_has(ir, "[ 20, %match_case_")
  assert_has(ir, "[ 30, %match_case_")
  assert_has(ir, "ret i32 %phi_")
}

///|
test "match Int binding catch-all is visible in case body" {
  let source =
    #|fn scale(x : Int) -> Int {
    #|  match x {
    #|    3 => 1
    #|    other => other * 2
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @scale(i32 %x)")
  assert_has(ir, "icmp eq i32 %x, 3")
  assert_has(ir, "mul i32 %x, 2")
  assert_has(ir, "phi i32 [ 1, %match_case_")
  assert_has(ir, "[ %")
  assert_has(ir, "ret i32 %phi_")
}

///|
test "match Bool with both literals needs no catch-all" {
  let source =
    #|fn bool_int(b : Bool) -> Int {
    #|  match b {
    #|    true => 1
    #|    false => 2
    #|  }
    #|}
    #|fn bool_int_rev(b : Bool) -> Int {
    #|  match b {
    #|    false => 3
    #|    true => 4
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @bool_int(i1 %b)")
  assert_has(ir, "icmp eq i1 %b, true")
  assert_has(ir, "br i1 %")
  assert_has(ir, "match_case_")
  assert_has(ir, "match_merge_")
  assert_has(ir, "phi i32 [ 1, %match_case_")
  assert_has(ir, "[ 2, %match_case_")
  assert_has(ir, "match_test_")
  assert_has(ir, "define i32 @bool_int_rev(i1 %b)")
  assert_has(ir, "icmp eq i1 %b, false")
  assert_has(ir, "phi i32 [ 3, %match_case_")
  assert_has(ir, "[ 4, %match_case_")
}

///|
test "match Bool catch-all binding and wildcard patterns" {
  let source =
    #|fn bool_guard(b : Bool) -> Int {
    #|  match b {
    #|    true => 1
    #|    other => if other { 2 } else { 3 }
    #|  }
    #|}
    #|fn bool_wild(b : Bool) -> Int {
    #|  match b {
    #|    true => 1
    #|    _ => 2
    #|  }
    #|}
  let ir = ir_of(source)
  assert_has(ir, "define i32 @bool_guard(i1 %b)")
  assert_has(ir, "icmp eq i1 %b, true")
  assert_has(ir, "match_test_")
  assert_has(ir, "br i1 %b, label %then_")
  assert_has(ir, "phi i32 [ 2, %then_")
  assert_has(ir, "[ 3, %else_")
  assert_has(ir, "phi i32 [ 1, %match_case_")
  assert_has(ir, "ret i32 %phi_")
  assert_has(ir, "define i32 @bool_wild(i1 %b)")
  assert_has(ir, "match_test_")
  assert_has(ir, "match_case_")
  assert_has(ir, "phi i32 [ 1, %match_case_")
  assert_has(ir, "[ 2, %match_case_")
}

///|
test "match cases that all return remove merge and PHI" {
  let ret_source =
    #|fn ret_match(x : Int) -> Int {
    #|  match x {
    #|    0 => return 1
    #|    _ => return 2
    #|  }
    #|}
  let ret_ir = ir_of(ret_source)
  assert_has(ret_ir, "define i32 @ret_match(i32 %x)")
  let body = fn_body(ret_ir, "ret_match")
  assert_has(ret_ir, "icmp eq i32 %x, 0")
  assert_has(ret_ir, "ret i32 1")
  assert_has(ret_ir, "ret i32 2")
  assert_not_has(ret_ir, "match_merge_")
  assert_not_has(body, "phi")
  let mixed_source =
    #|fn mixed_match(x : Int) -> Int {
    #|  match x {
    #|    0 => return 10
    #|    other => other + 1
    #|  }
    #|}
  let mixed_ir = ir_of(mixed_source)
  assert_has(mixed_ir, "define i32 @mixed_match(i32 %x)")
  assert_has(mixed_ir, "match_test_")
  assert_has(mixed_ir, "match_merge_")
  assert_has(mixed_ir, "add i32 %x, 1")
  assert_has(mixed_ir, "ret i32 10")
  assert_has(mixed_ir, "ret i32 %")
  // The `return` case exits directly, so the merge carries only
  // the catch-all value (no PHI in this function; generated
  // helpers in the module legitimately use PHI).
  assert_not_has(fn_body(mixed_ir, "mixed_match"), "phi")
}
