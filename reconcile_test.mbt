///|
test "preserve leading zeroes, compare signs and expose offsetting errors" {
  let r = @fenmatch.reconcile(
    "订单号,应收金额\n01,100\n1,20\n3,-0.01\n4,0", "商户订单号,实收金额\n1,21\n3,-0.01\n01,99\n4,0.00",
  )
  assert_eq(r.findings.map(x => x.id), ["01", "1", "3", "4"])
  assert_eq(r.findings.map(x => x.status), ["delta", "delta", "ok", "ok"])
  assert_eq(r.findings[0].payments[0].line, 4)
  assert_eq(r.findings[1].delta, Some("1.00"))
  assert_eq(r.summary.gross, "2.00")
  assert_eq(r.summary.net, "0.00")
  assert_eq(r.summary.expected, "119.99")
  assert_eq(r.summary.review, 2)
}

///|
test "only one-sided keys and valid comparable pairs are classified" {
  let r = @fenmatch.reconcile(
    "Order ID,Order Amount\n010,0\n011,2.2", "order_no,paid\n011,2.20\n012,0",
  )
  assert_eq(r.findings.map(x => x.status), ["unpaid", "ok", "extra"])
  assert_eq(r.findings[0].delta, None)
  assert_eq(r.findings[2].expected, None)
  assert_eq(r.summary.comparable, 1)
  assert_eq(r.summary.received, "2.20")
  assert_eq(r.summary.groups, 3)
}

///|
test "split and refunds must be explicitly enabled" {
  let left = "订单号,应收\n1,0.3\n2,0"
  let right = "订单号,流水号,实收\n1,A,0.10\n2,B,100\n2,C,-100\n1,D,0.20"
  let strict = @fenmatch.reconcile(left, right)
  assert_eq(strict.summary.comparable, 0)
  assert_eq(strict.findings[0].status, "duplicate")
  assert_eq(strict.findings[0].received, None)
  let grouped = @fenmatch.reconcile(left, right, split=true)
  assert_eq(grouped.summary.matched, 2)
  assert_eq(grouped.findings[1].received, Some("0.00"))
  assert_eq(grouped.findings[0].received, Some("0.30"))
  assert_eq(grouped.findings[0].payments[1].tx, "D")
}

///|
test "tx reference collisions across orders invalidate both sides" {
  for split in [true, false] {
    let r = @fenmatch.reconcile(
      "id,due\na,1\nb,2\nc,3\nd,4",
      "id,paid,txid\na,1,h\nb,2, h \nc,3,k\nd,4,",
      split~,
    )
    assert_eq(r.findings.map(x => x.status), [
      "duplicate", "duplicate", "ok", "invalid",
    ])
    assert_eq(r.summary.received, "3.00")
    assert_eq(r.findings[1].received, None)
    assert_eq(r.findings[1].delta, None)
  }
}

///|
test "repeat diagnostics include another physical line and the global count" {
  let r = @fenmatch.reconcile(
    "id,due\nX,10\nY,4\nZ,3",
    "id,paid,txid,note\r\nX,10,P,\"first\r\nline\"\r\n\r\nY,4,P,x\r\nZ,3,P,y",
    split=true,
  )
  assert_eq(r.summary.comparable, 0)
  assert_eq(r.findings[0].notes, [
    "流水表第 2 行与第 5 行的流水号重复（共 3 笔）",
  ])
  assert_eq(r.findings[1].notes, [
    "流水表第 5 行与第 2 行的流水号重复（共 3 笔）",
  ])
  assert_eq(r.findings[2].notes, [
    "流水表第 6 行与第 2 行的流水号重复（共 3 笔）",
  ])
  assert_true(r.to_csv().contains("第 6 行与第 2 行"))
  assert_eq(r.findings[0].received, None)
}

///|
test "same-order duplicate tx cannot be laundered by aggregation" {
  let r = @fenmatch.reconcile(
    "id,amount\na,100",
    "id,amount,txid\na,50,X\na,50,X",
    split=true,
  )
  assert_eq(r.findings[0].status, "duplicate")
  assert_eq(r.summary.matched, 0)
  assert_eq(r.summary.comparable, 0)
}

///|
test "identical order rows are never collapsed or double-counted" {
  let r = @fenmatch.reconcile("id,amount\na,5\na,5", "id,amount\na,10")
  assert_eq(r.findings[0].status, "duplicate")
  assert_eq(r.findings[0].orders.length(), 2)
  assert_eq(r.findings[0].expected, None)
  assert_eq(r.findings[0].received, Some("10.00"))
  assert_eq(r.summary.expected, "0.00")
}

///|
test "bad amount blocks entire group, missing keys stay separate" {
  let r = @fenmatch.reconcile(
    "id,due\na,3\n ,20\n,11\nb,7",
    "id,paid,txid\na,3,X\na,0.009,Z\n,20,Y\nb,7,B",
    split=true,
  )
  assert_eq(r.summary.groups, 5)
  assert_eq(r.summary.matched, 1)
  assert_eq(r.summary.received, "7.00")
  assert_eq(r.findings[0].status, "invalid")
  assert_eq(r.findings[0].received, None)
  assert_eq(r.findings[0].payments[1].raw, "0.009")
  assert_eq(r.findings[1].orders[0].line, 3)
  assert_eq(r.findings[2].orders[0].line, 4)
  assert_eq(r.findings[4].status, "invalid")
}

///|
test "custom mappings for different delimiters and optional reference" {
  let left = "A;B;金额;订单金额\n1;8.3;1;1"
  let right = "code\t净额\t流水号\n1\t8.30\t"
  let r = @fenmatch.reconcile(
    left,
    right,
    order_id="A",
    due="B",
    payment_id="code",
    paid="净额",
    reference="",
  )
  assert_eq(r.summary.matched, 1)
  assert_eq(
    @fenmatch.layout(@fenmatch.parse_sheet(left), payment=false).amount,
    "",
  )
}

///|
test "reject missing, overlapping and ambiguous mappings" {
  let l = "id,amount\nx,10"
  let r = "id,amount\nx,10"
  let collision = try {
    ignore(@fenmatch.reconcile(l, r, due="id"))
    false
  } catch {
    _ => true
  }
  let absent = try {
    ignore(@fenmatch.reconcile(l, r, paid="missing"))
    false
  } catch {
    _ => true
  }
  let split = try {
    ignore(@fenmatch.reconcile(l, r, split=true))
    false
  } catch {
    _ => true
  }
  let ambiguous = try {
    ignore(@fenmatch.reconcile("id,due,amount\nx,1,2", r))
    false
  } catch {
    _ => true
  }
  let empty = try {
    ignore(@fenmatch.reconcile("id,due", "id,paid"))
    false
  } catch {
    _ => true
  }
  assert_true(collision && absent && split && ambiguous && empty)
  assert_eq(@fenmatch.reconcile(l, "id,paid").findings[0].status, "unpaid")
}

///|
test "keys remain case sensitive and hidden controls do not match" {
  let r = @fenmatch.reconcile(
    "id,amount\n AA ,2\naA,1\nX\u{200b},4", "id,amount\nAA,2\naa,1\nX\u{200b},4",
  )
  assert_eq(r.findings.map(x => x.status), [
    "ok", "unpaid", "invalid", "extra", "invalid",
  ])
}

///|
test "large totals exceed JS exact Number range without losing one fen" {
  let l = StringBuilder()
  let r = StringBuilder()
  l.write_string("id,due\n")
  r.write_string("id,paid\n")
  for i in 0..<10000 {
    l.write_string("\{i},9999999999.99\n")
    r.write_string("\{i},9999999999.99\n")
  }
  l.write_string("x,0.01")
  r.write_string("x,0.02")
  let result = @fenmatch.reconcile(l.to_string(), r.to_string())
  assert_eq(result.summary.expected, "99999999999900.01")
  assert_eq(result.summary.received, "99999999999900.02")
  assert_eq(result.summary.net, "0.01")
  assert_eq(result.summary.matched, 10000)
}
