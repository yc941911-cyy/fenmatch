///|
/// The result of automatic header detection. A missing name means the
/// caller must provide a mapping, or may omit an optional reference column.
#derive(ToJson)
pub struct Layout {
  headers : Array[String]
  delimiter : String
  count : Int32
  id : String
  amount : String
  reference : String
}

///|
fn column_key(name : String) -> String {
  name
  .to_lower()
  .replace_all(old="_", new="")
  .replace_all(old=" ", new="")
  .replace_all(old="-", new="")
}

///|
fn guess(headers : Array[String], choices : Array[String]) -> String {
  let mut result = ""
  for name in headers {
    if choices.contains(column_key(name)) {
      if result != "" {
        return ""
      }
      result = name
    }
  }
  result
}

///|
/// Suggest only unambiguous columns. The first amount column is not
/// necessarily the settlement amount.
pub fn layout(sheet : Sheet, payment~ : Bool) -> Layout {
  let headers = sheet.headers
  let keys = [
    "订单号", "订单编号", "商户订单号", "订单id", "外部订单号",
    "id", "orderid", "order", "orderno", "ordernumber", "merchantorderid",
  ]
  let amounts = if payment {
    [
      "实收", "实收金额", "入账金额", "到账金额", "结算金额", "支付金额",
      "收款金额", "支付净额", "交易金额", "paid", "received", "net",
      "netamount", "paidamount", "paymentamount",
    ]
  } else {
    [
      "应收", "应收金额", "订单金额", "实付金额", "应付金额", "订单总额",
      "总金额", "expected", "expectedamount", "due", "total", "orderamount",
    ]
  }
  amounts.push("金额")
  amounts.push("amount")
  let reference = if payment {
    guess(headers, [
      "流水号", "支付流水号", "交易单号", "交易号", "支付单号",
      "交易流水号", "txid", "transactionid", "transactionno", "paymentid", "reference",
      "ref",
    ])
  } else {
    ""
  }
  {
    headers,
    delimiter: sheet.delimiter,
    count: sheet.rows.length(),
    id: guess(headers, keys),
    amount: guess(headers, amounts),
    reference,
  }
}

///|
fn column(
  headers : Array[String],
  given : String,
  suggested : String,
  role : String,
) -> Int32 raise InputError {
  let key = if given == "" { suggested } else { given }
  if key == "" {
    raise InputError("无法唯一识别\{role}，请手动选择列。")
  }
  for i, header in headers {
    if header == key {
      return i
    }
  }
  raise InputError("\{role}找不到列「\{key}」。")
}

///|
fn read_side(
  input : String,
  sep : String,
  side : String,
) -> Sheet raise InputError {
  parse_sheet(input, delimiter=sep) catch {
    InputError(message) => raise InputError("\{side} · \{message}")
  }
}
