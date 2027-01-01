///|
/// A complete, deterministic example with no filesystem or network access.
fn main {
  let orders = "订单号,应收金额\n0001,120.00\n0002,50\n0003,90\n0004,0"
  let payments = "商户订单号,流水号,实收金额\n0001,T1,80\n0001,T2,40\n0002,T3,49\n0004,T4,30\n0004,T5,-30"
  try {
    let r = @fenmatch.reconcile(orders, payments, split=true)
    println(@json.to_json(r).stringify(indent=2))
  } catch {
    @fenmatch.InputError(message) => println(message)
  }
}
