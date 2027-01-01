import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';

const html = readFileSync('dist/FenMatch.html','utf8');
test('self-contained app has local licenses, no remote resources or network calls',()=>{
  assert.match(html,/connect-src 'none'/);
  assert.ok(html.includes('Apache License') && html.includes('FenMatch contributors'));
  assert.doesNotMatch(html,/<(?:link|script|img|video|audio|iframe)[^>]*\b(?:src|href)=/i);
  assert.doesNotMatch(html,/\b(?:fetch|WebSocket|XMLHttpRequest|sendBeacon)\s*\(/);
  assert.doesNotMatch(html,/[A-Z]:[\\/](?:Users|Documents)[\\/]/i);
});
test('embedded copy of the compiled engine can calculate and export the demo',()=>{
  const block=html.match(/<script type="module">([\s\S]+)<\/script>/)[1];
  const foundation=block.split('// This file shares an inline ES module')[0];
  const answer=runInNewContext(foundation+'\nconst r = reconcileText(...examples,{split:true});'+
    '\nJSON.stringify([r.summary,rowsCSV(r.findings.filter(row=>row.status==="delta"))])', {TextDecoder,TextEncoder},{timeout:5000});
  const [summary,csv]=JSON.parse(answer);
  assert.equal(summary.matched,9);
  assert.equal(summary.review,4);
  assert.equal(summary.net,'-5.00');
  assert.equal(csv.trim().split('\r\n').length,2);
  assert.match(csv,/000314.+96\.00,91\.00,-5\.00/);
});
