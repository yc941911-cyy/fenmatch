///|
/// Small, string-only boundary for Node and browsers. Errors are data, so a
/// malformed input never exposes a partial report or a raw runtime exception.
#export_name("profile")
pub fn profile(text : String, payment : Bool, sep : String) -> String {
  try {
    let sheet = @fenmatch.parse_sheet(text, delimiter=sep)
    @json.to_json(@fenmatch.layout(sheet, payment~)).stringify()
  } catch {
    @fenmatch.InputError(message) =>
      Json::object({ "error": Json::string(message) }).stringify()
  }
}

///|
#export_name("compare")
pub fn compare(
  orders : String,
  payments : String,
  order_id : String,
  due : String,
  payment_id : String,
  paid : String,
  ref_name : String,
  auto_ref : Bool,
  split : Bool,
  order_sep : String,
  payment_sep : String,
) -> String {
  let reference = if auto_ref { None } else { Some(ref_name) }
  try {
    let r = @fenmatch.reconcile(
      orders,
      payments,
      order_id~,
      due~,
      payment_id~,
      paid~,
      reference?,
      split~,
      order_sep~,
      payment_sep~,
    )
    @json.to_json(r).stringify()
  } catch {
    @fenmatch.InputError(message) =>
      Json::object({ "error": Json::string(message) }).stringify()
  }
}

///|
#export_name("export_rows")
pub fn export_rows(data : String) -> String {
  try {
    let entries : Array[@fenmatch.Finding] = @json.from_json(@json.parse(data))
    @fenmatch.rows_csv(entries)
  } catch {
    _ => ""
  }
}
