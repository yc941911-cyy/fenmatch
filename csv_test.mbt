///|
test "BOM, escaped quote, line numbers, blank line and trailing empty field" {
  let tab = @fenmatch.parse_sheet(
    "\u{feff}订单号,金额,说明\r\n\"0001\",20,\"茶,杯\"\"套装\"\"\r\n第二行\"\r\n\r\nA,10,",
  )
  assert_eq(tab.rows.length(), 2)
  assert_eq(tab.rows[0].line, 2)
  assert_eq(tab.rows[0].cells[0], "0001")
  assert_eq(tab.rows[0].cells[2], "茶,杯\"套装\"\n第二行")
  assert_eq(tab.rows[1].line, 5)
  assert_eq(tab.rows[1].cells[2], "")
  assert_eq(tab.headers[0], "订单号")
}

///|
test "quoted separator, Unicode and mixed newlines" {
  let tab = @fenmatch.parse_sheet("\r\n\"id,外部\";amt\r🍃;1\n茶;2")
  assert_eq(tab.delimiter, ";")
  assert_eq(tab.rows[0].cells[0], "🍃")
  assert_eq(tab.rows[1].line, 4)
  assert_eq(@fenmatch.parse_sheet("id\tamt\nx\t0").delimiter, "\t")
  assert_eq(
    @fenmatch.parse_sheet("id;key,amt\n1,2", delimiter=",").rows.length(),
    1,
  )
}

///|
test "a corrupt sheet cannot produce a partial report" {
  for
    input in [
      "", " \n", "a,a\n1,2", "a,A\n1,2", "a,,b\n1,2,3", "id,amt\nA", "a,b\nA,2,3",
      "a,b\n\"A,2", "a,b\nA\"b,2", "a,b\n\"A\"b,2", "a,b\n1,\u{0000}", "a\tb,c\n1,2",
    ] {
    let bad = try {
      ignore(@fenmatch.parse_sheet(input))
      false
    } catch {
      _ => true
    }
    assert_true(bad)
  }
}
