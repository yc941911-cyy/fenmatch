import { profile, compare, export_rows } from '../_build/js/release/build/bridge/bridge.js';

export const labels = Object.freeze({
  ok: '已核平', delta: '金额不符', unpaid: '缺流水',
  extra: '缺订单', duplicate: '重复待查', invalid: '数据有误'
});

export function decode(bytes) {
  if (bytes.byteLength > 8 * 1024 * 1024) throw new Error('单个文件不能超过 8 MiB，请按订单号分批核对。');
  try {
    return new TextDecoder('utf-8', { fatal: true }).decode(bytes);
  } catch {
    throw new Error('无法读取 UTF-8 文本。请将文件另存为 CSV UTF-8 后重试。');
  }
}

function unwrap(text) {
  const value = JSON.parse(text);
  if (value.error) throw new Error(value.error);
  return value;
}

export function inspectFile(text, isPayment, sep = 'auto') {
  return unwrap(profile(text, isPayment, sep));
}

export function reconcileText(orders, payments, o = {}) {
  return unwrap(compare(orders, payments, o.orderId ?? '', o.due ?? '', o.paymentId ?? '',
    o.paid ?? '', o.reference ?? '', o.reference == null, Boolean(o.split),
    o.orderSep ?? 'auto', o.paymentSep ?? 'auto'));
}

export function rowsCSV(rows) {
  const csv = export_rows(JSON.stringify(rows));
  if (!csv) throw new Error('导出的核对记录格式不正确。');
  return csv;
}
