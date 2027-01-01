///|
test "decimal grammar is exact, signed and bounded" {
  assert_eq(@fenmatch.parse_fen(" +0.10 "), Some(10L))
  assert_eq(@fenmatch.parse_fen("0000003.2"), Some(320L))
  assert_eq(@fenmatch.parse_fen("9999999999.99"), Some(999999999999L))
  assert_eq(@fenmatch.parse_fen("-0.01"), Some(-1L))
  assert_eq(@fenmatch.parse_fen("-0"), Some(0L))
  for
    invalid in [
      "", ".", "-", "+", ".8", "1.", "1.100", "1e3", "12元", "1,00", "９", "10000000000",
      "1 2", "NaN",
    ] {
    assert_eq(@fenmatch.parse_fen(invalid), None)
  }
}

///|
test "formatting does not pass through floating point" {
  assert_eq(@fenmatch.format_fen(-1L), "-0.01")
  assert_eq(@fenmatch.format_fen(0L), "0.00")
  assert_eq(@fenmatch.format_fen(9007199254740993L), "90071992547409.93")
  assert_eq(
    @fenmatch.format_fen(-9223372036854775808L),
    "-92233720368547758.08",
  )
  for i in -5000..<5001 {
    let n = i.to_int64()
    assert_eq(@fenmatch.parse_fen(@fenmatch.format_fen(n)), Some(n))
  }
}
