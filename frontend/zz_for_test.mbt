test "valued for without nobreak" {
  fn pick() -> (Int32, Int32, Int32) {
    for s = 3, x = 0, len = 0 {
      match s {
        0 => break (s, x, len)
        _ => continue s - 1, x + 1, len + 1
      }
    }
  }
  assert_eq(pick(), (0, 3, 3))
}

test "valued for match guard case" {
  fn pick(n : Int32) -> Int32 {
    for s = n, acc = 0 {
      match s {
        0 => break acc
        _ if s < 3 => continue s - 1, acc + 1
        _ => continue s - 1, acc + 10
      }
    }
  }
  assert_eq(pick(5), 32)
}

test "valued for never-returning case" {
  fn pick(n : Int32) -> Int32 raise {
    for s = n, acc = 0 {
      match s {
        0 => break acc
        _ => {
          if s < 0 {
            raise Failure::Failure("invalid syntax")
          }
          continue s - 1, acc + 1
        }
      }
    }
  }
  assert_eq(pick(3), 3)
}

test "valued for break acc" {
  fn count() -> Int32 {
    for s = 3, acc = 0 {
      match s {
        0 => break acc
        _ => continue s - 1, acc + 1
      }
    }
  }
  assert_eq(count(), 3)
}
