///|
/// Keep only the columns required to explain a decision. Do not carry customer
/// names, addresses, notes, or other unrelated columns into the report.
#derive(ToJson, @json.FromJson)
pub struct Evidence {
  line : Int32
  raw : String
  tx : String
}

///|
/// Amounts have exactly two decimals. Values that cannot be established are
/// None (omitted in JSON). Delta = received - expected for comparable pairs.
#derive(ToJson, @json.FromJson)
pub struct Finding {
  id : String
  status : String
  notes : Array[String]
  expected : String?
  received : String?
  delta : String?
  orders : Array[Evidence]
  payments : Array[Evidence]
}

///|
/// All money totals cover precisely the same set of comparable pairs.
/// Gross is the sum of absolute differences. It cannot hide offsetting errors.
#derive(ToJson, @json.FromJson)
pub struct Summary {
  orders : Int32
  payments : Int32
  groups : Int32
  matched : Int32
  review : Int32
  comparable : Int32
  expected : String
  received : String
  net : String
  gross : String
}

///|
#derive(ToJson, @json.FromJson)
pub struct Report {
  summary : Summary
  findings : Array[Finding]
}

///|
priv struct Bucket {
  id : String
  orders : Array[Evidence]
  payments : Array[Evidence]
}

///|
fn identifier_ok(text : String) -> Bool {
  if text.is_empty() || text.length() > 256 {
    return false
  }
  for c in text {
    if c.to_int() < 32 || c == '\u{007f}' || c == '\u{200b}' || c == '\u{feff}' {
      return false
    }
  }
  true
}

///|
fn index_sheet(
  sheet : Sheet,
  payment : Bool,
  id_col : Int32,
  amount_col : Int32,
  ref_col : Int32,
  buckets : Array[Bucket],
  index : Map[String, Int32],
  tx_lines : Map[String, Array[Int32]],
) -> Unit {
  for row in sheet.rows {
    let id = row.cells[id_col].trim().to_owned()
    let tx = if ref_col >= 0 {
      row.cells[ref_col].trim().to_owned()
    } else {
      ""
    }
    if identifier_ok(tx) {
      tx_lines.get_or_init(tx, () => []).push(row.line)
    }
    // Missing or unusable keys never collapse into a shared anonymous order.
    let at = if identifier_ok(id) {
      index.get_or_init(id, () => buckets.length())
    } else {
      buckets.length()
    }
    if at == buckets.length() {
      buckets.push({ id, orders: [], payments: [], })
    }
    let group = buckets[at]
    let evidence = Evidence::{ line: row.line, raw: row.cells[amount_col], tx, }
    if payment {
      group.payments.push(evidence)
    } else {
      group.orders.push(evidence)
    }
  }
}

///|
fn total(
  entries : Array[Evidence],
  side : String,
  invalid : Array[String],
) -> Int64? {
  if entries.is_empty() {
    return None
  }
  let mut value = 0L
  let mut bad = false
  for e in entries {
    match parse_fen(e.raw) {
      None => {
        invalid.push("\{side}第 \{e.line} 行金额无效")
        bad = true
      }
      Some(x) => value += x
    }
  }
  if bad {
    None
  } else {
    Some(value)
  }
}

///|
/// Reconcile two raw text exports. Columns are exact header strings. Leaving
/// a required column empty requests an unambiguous guess. A missing reference
/// argument requests detection. Pass reference="" to disable that check.
/// Multiple payment rows are accepted only with split=true and unique refs.
pub fn reconcile(
  orders : String,
  payments : String,
  order_id~ : String = "",
  due~ : String = "",
  payment_id~ : String = "",
  paid~ : String = "",
  reference? : String,
  split~ : Bool = false,
  order_sep~ : String = "auto",
  payment_sep~ : String = "auto",
) -> Report raise InputError {
  let left = read_side(orders, order_sep, "订单表")
  let right = read_side(payments, payment_sep, "流水表")
  let a = layout(left, payment=false)
  let b = layout(right, payment=true)
  let lkey = column(a.headers, order_id, a.id, "订单表单号")
  let lval = column(a.headers, due, a.amount, "订单表应收")
  let rkey = column(b.headers, payment_id, b.id, "流水表单号")
  let rval = column(b.headers, paid, b.amount, "流水表实收")
  let ref_name = reference.unwrap_or(b.reference)
  let rref = if ref_name == "" {
    -1
  } else {
    column(b.headers, ref_name, "", "流水号")
  }
  if lkey == lval || rkey == rval || rref == rkey || rref == rval {
    raise InputError(
      "同一张表的单号、金额和流水号必须来自不同的列。",
    )
  }
  if split && rref < 0 {
    raise InputError("合并拆款和退款需要唯一的流水号列。")
  }
  if left.rows.is_empty() && right.rows.is_empty() {
    raise InputError("两张表都只有表头，没有可核对的数据。")
  }
  let buckets : Array[Bucket] = []
  let index : Map[String, Int32] = Map([])
  let tx_lines : Map[String, Array[Int32]] = Map([])
  index_sheet(left, false, lkey, lval, -1, buckets, index, tx_lines)
  index_sheet(right, true, rkey, rval, rref, buckets, index, tx_lines)
  let mut matched = 0
  let mut compared = 0
  let mut gross = 0L
  let mut expected_total = 0L
  let mut received_total = 0L
  let findings : Array[Finding] = []
  for bucket in buckets {
    let invalid : Array[String] = []
    let duplicates : Array[String] = []
    if !identifier_ok(bucket.id) {
      invalid.push(
        if bucket.id.is_empty() {
          "缺少订单号"
        } else {
          "单号过长或含控制字符"
        },
      )
    }
    let due_fen = total(bucket.orders, "订单表", invalid)
    let paid_fen = total(bucket.payments, "流水表", invalid)
    let repeated_order = bucket.orders.length() > 1
    if repeated_order {
      duplicates.push(
        "订单表同一单号出现 \{bucket.orders.length()} 次",
      )
    }
    let mut unsafe_payments = bucket.payments.length() > 1 && !split
    if unsafe_payments {
      duplicates.push("多笔流水未合并，请核实拆款或重复入账")
    }
    if rref >= 0 {
      for e in bucket.payments {
        if !identifier_ok(e.tx) {
          invalid.push("流水表第 \{e.line} 行的流水号为空或无效")
          unsafe_payments = true
        } else if tx_lines.get(e.tx) is Some(lines) && lines.length() > 1 {
          // Each affected row points to one other occurrence. Listing every
          // pair would produce quadratic output for a repeated export.
          let other = if lines[0] == e.line { lines[1] } else { lines[0] }
          duplicates.push(
            "流水表第 \{e.line} 行与第 \{other} 行的流水号重复（共 \{lines.length()} 笔）",
          )
          unsafe_payments = true
        }
      }
    }
    let notes = invalid.copy()
    notes.append(duplicates)
    if bucket.orders.is_empty() {
      notes.push("流水找不到对应订单")
    }
    if bucket.payments.is_empty() {
      notes.push("订单找不到对应流水")
    }
    let expected = if repeated_order { None } else { due_fen.map(format_fen) }
    let received = if unsafe_payments { None } else { paid_fen.map(format_fen) }
    let mut delta : String? = None
    let status = if !invalid.is_empty() {
      "invalid"
    } else if !duplicates.is_empty() {
      "duplicate"
    } else if bucket.orders.is_empty() {
      "extra"
    } else if bucket.payments.is_empty() {
      "unpaid"
    } else {
      match (due_fen, paid_fen) {
        (Some(x), Some(y)) => {
          compared += 1
          expected_total += x
          received_total += y
          let d = y - x
          delta = Some(format_fen(d))
          gross += if d < 0L { -d } else { d }
          if bucket.payments.length() > 1 {
            notes.push(
              "已按唯一流水号净额合并 \{bucket.payments.length()} 笔",
            )
          }
          if d == 0L {
            matched += 1
            "ok"
          } else {
            notes.push(
              if d < 0L {
                "实收低于应收"
              } else {
                "实收高于应收"
              },
            )
            "delta"
          }
        }
        _ => raise InputError("金额校验状态不一致。")
      }
    }
    findings.push({
      id: bucket.id,
      status,
      notes,
      expected,
      received,
      delta,
      orders: bucket.orders,
      payments: bucket.payments,
    })
  }
  let summary : Summary = {
    orders: a.count,
    payments: b.count,
    groups: buckets.length(),
    matched,
    review: buckets.length() - matched,
    comparable: compared,
    expected: format_fen(expected_total),
    received: format_fen(received_total),
    net: format_fen(received_total - expected_total),
    gross: format_fen(gross),
  }
  { summary, findings, }
}
