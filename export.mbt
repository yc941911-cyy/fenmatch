///|
/// Chinese status labels used in the review sheet. Matching and filtering
/// should rely on Finding.status, not the localized title.
pub fn Finding::label(self : Finding) -> String {
  match self.status {
    "ok" => "已核平"
    "delta" => "金额不符"
    "unpaid" => "缺流水"
    "extra" => "缺订单"
    "duplicate" => "重复待查"
    "invalid" => "数据有误"
    _ => "未知状态"
  }
}

///|
/// Spreadsheet software may interpret quoted CSV cells as expressions.
/// Protect leading formula markers, long numbers, and zero-padded IDs.
/// For lossless keys use the structured report rather than re-importing CSV.
fn protect_text(value : String) -> String {
  let mut head = true
  let mut digits = 0
  let mut first_zero = false
  let mut scientific = false
  let mut dangerous = false
  for i, c in value {
    if i == 0 && (c == '\n' || c == '\r' || c == '\t') {
      dangerous = true
    }
    if head {
      if c.to_int() < 32 ||
        c == '\u{feff}' ||
        c == '\u{200b}' ||
        c.to_string().is_blank() {
        continue
      }
      head = false
      match c {
        '=' | '+' | '-' | '@' | '＝' | '＋' | '－' | '＠' =>
          dangerous = true
        _ => ()
      }
    }
    if c >= '0' && c <= '9' {
      if digits == 0 {
        first_zero = c == '0'
      }
      digits += 1
    } else {
      if (c == 'e' || c == 'E') && digits > 0 {
        scientific = true
      }
      break
    }
  }
  let prefix = if dangerous ||
    scientific ||
    (first_zero && digits > 1) ||
    digits >= 15 {
    "'"
  } else {
    ""
  }
  let escaped = value.replace_all(old="\"", new="\"\"")
  "\"\{prefix}\{escaped}\""
}

///|
fn numeric_cell(value : String?) -> String {
  guard value is Some(v) else { return "" }
  if parse_fen(v) is Some(_) {
    return v
  }
  // Aggregated sums can have more integral digits than a single input.
  // Validate this larger normalized form separately, keeping negative values.
  let mut digits = 0
  let mut point = -1
  for i, c in v {
    if c == '-' && i == 0 {
      continue
    }
    if c >= '0' && c <= '9' {
      digits += 1
    } else if c == '.' && point == -1 && digits > 0 {
      point = digits
    } else {
      return protect_text(v)
    }
  }
  if point > 0 && digits == point + 2 {
    v
  } else {
    protect_text(v)
  }
}

///|
/// Emit a UTF-8 BOM and CRLF line endings. Source references are physical
/// line numbers. Raw transaction IDs and original amount text stay in JSON.
pub fn rows_csv(rows : Array[Finding]) -> String {
  let buf = StringBuilder()
  buf.write_string(
    "\u{feff}订单号,核对状态,应收金额,实收金额,差额（实收减应收）,订单表行号,流水表行号,核对依据\r\n",
  )
  for row in rows {
    let cols = [
      protect_text(row.id),
      row.label(),
      numeric_cell(row.expected),
      numeric_cell(row.received),
      numeric_cell(row.delta),
      protect_text(row.orders.map(e => e.line.to_string()).join(" / ")),
      protect_text(row.payments.map(e => e.line.to_string()).join(" / ")),
      protect_text(row.notes.join("；")),
    ]
    buf.write_string(cols.join(","))
    buf.write_string("\r\n")
  }
  buf.to_string()
}

///|
/// Export all groups or just exceptions. The input report is not modified.
pub fn Report::to_csv(self : Report, review_only~ : Bool = false) -> String {
  rows_csv(
    if review_only {
      self.findings.filter(x => x.status != "ok")
    } else {
      self.findings
    },
  )
}
