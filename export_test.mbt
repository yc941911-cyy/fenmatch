///|
test "review CSV escapes and protects text, retains signed amounts and line numbers" {
  let r = @fenmatch.reconcile(
    "id,due\n=3+3,10\n0001,5\n\"茶,\"\"杯\"\"\",2\nokay,1", "id,paid\n=3+3,9\n0001,3\nokay,1",
  )
  let output = r.to_csv(review_only=true)
  assert_true(output.has_prefix("\u{feff}订单号"))
  let tab = @fenmatch.parse_sheet(output)
  assert_eq(tab.rows.length(), 3)
  assert_eq(tab.rows[0].cells[0], "'=3+3")
  assert_eq(tab.rows[0].cells[4], "-1.00")
  assert_eq(tab.rows[0].cells[5], "2")
  assert_eq(tab.rows[1].cells[0], "'0001")
  assert_eq(tab.rows[2].cells[0], "茶,\"杯\"")
  assert_eq(tab.rows[2].cells[3], "")
  assert_eq(@fenmatch.parse_sheet(r.to_csv()).rows.length(), 4)
}

///|
test "aggregate cells preserve more digits than the input limit" {
  let r = @fenmatch.reconcile(
    "id,due\nX,1",
    "id,paid,txid\nX,9999999999.99,P\nX,1.02,Q",
    split=true,
  )
  let sheet = @fenmatch.parse_sheet(r.to_csv())
  assert_eq(sheet.rows[0].cells[3], "10000000001.01")
  assert_eq(sheet.rows[0].cells[4], "10000000000.01")
}
