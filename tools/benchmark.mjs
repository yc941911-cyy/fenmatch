// Reproducible capacity check. Runtime is informative, never a pass criterion.
import { strict as assert } from 'node:assert';
import { reconcileText, rowsCSV } from './shared.mjs';

const count = 50_000;
const values = Array.from({ length: count }, (_, i) => String(i).padStart(8, '0') + ',12.34');
const orders = 'id,due\n' + values.join('\n');
const payments = 'id,paid\n' + values.reverse().join('\n');
const start = performance.now();
const r = reconcileText(orders, payments);
const compared = performance.now();
assert.equal(r.summary.comparable, count);
assert.equal(r.summary.matched, count);
assert.equal(r.summary.net, '0.00');
assert.equal(r.summary.received, '617000.00');
assert.equal(r.findings[0].payments[0].line, count + 1);
const output = rowsCSV(r.findings);
const exported = performance.now();
assert.equal(output.split('\r\n').length, count + 2);
assert.throws(() => reconcileText(orders + '\nx,1', payments), /50,000/);
console.log(JSON.stringify({ node: process.version, platform: process.platform, rowsPerSide: count,
  compareMs: Math.round(compared - start), exportMs: Math.round(exported - compared),
  matched: r.summary.matched, net: r.summary.net, limitVerified: true }));
