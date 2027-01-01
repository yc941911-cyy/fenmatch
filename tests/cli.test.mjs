import test from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readFileSync, mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { decode, inspectFile, reconcileText, rowsCSV } from '../tools/shared.mjs';

const files = ['examples/orders.csv','examples/payments.csv'];
const [a,b] = files.map(x => decode(readFileSync(x)));
const cli = (...args) => spawnSync(process.execPath,['tools/cli.mjs', ...files, ...args],{encoding:'utf8'});

test('example fixtures have a stable, checkable answer', () => {
  const r = reconcileText(a,b,{split:true});
  assert.deepEqual(r.summary, { orders:13,payments:14,groups:13,matched:9,review:4,comparable:10,
    expected:'1183.50',received:'1178.50',gross:'5.00',net:'-5.00' });
  assert.deepEqual(r.findings.filter(x=>x.status!=='ok').map(x=>x.id),['000314','000315','000317','000324']);
  assert.equal(reconcileText(a,b).summary.review,6);
  assert.equal(inspectFile(b,true).reference,'流水号');
  assert.equal(inspectFile(a,false).id,'订单号');
  assert.ok(!JSON.stringify(r).includes('玻璃公道杯'));
});

test('invalid encoding and invalid sheets stop at the boundary', () => {
  assert.throws(()=>decode(Uint8Array.from([255,0,16])),/UTF-8/);
  assert.throws(()=>decode(new Uint8Array(8388609)),/8 MiB/);
  assert.throws(()=>inspectFile('a,a\n1,2',false),/重复/);
  assert.throws(()=>reconcileText(a,'a,a\n1,2'),/流水表/);
  assert.throws(()=>reconcileText('id,due\nx,10','id,paid\nx,8',{split:true}),/流水号/);
});

test('field, record and identifier limits reject rather than silently truncate', () => {
  const columns = Array.from({length:128},(_,i)=>'k'+i).join(',');
  assert.equal(inspectFile(columns,false).headers.length,128);
  assert.throws(()=>inspectFile(columns+',k128',false),/128 列/);
  const long = 'id,amount\nK,'+'0'.repeat(262142);
  assert.equal(inspectFile(long,false).count,1);
  assert.throws(()=>inspectFile(long+'0',false),/记录过长/);
  const key = 'A'.repeat(256);
  const r = reconcileText('id,due\n'+key+',1\n'+key+'X,2','id,paid\n'+key+',1\n'+key+'X,2');
  assert.deepEqual(r.findings.map(x=>x.status),['ok','invalid','invalid']);
  assert.equal(r.summary.comparable,1);
  assert.ok(!Object.hasOwn(r.findings[1],'delta'));
});

test('review-only export is marked and filters only the CSV', () => {
  const r = cli('--format','csv','--split','--only-review','--fail-on-review');
  assert.equal(r.status,2);
  assert.equal(r.stderr,'');
  assert.ok(r.stdout.startsWith('\uFEFF订单号,'));
  assert.equal(r.stdout.trim().split('\r\n').length,5);
  assert.match(r.stdout,/000314.*96\.00,91\.00,-5\.00/);
  assert.doesNotMatch(r.stdout,/000313/);
  assert.equal(JSON.parse(cli('--split').stdout).summary.review,4);
});

test('command line stops on errors and never overwrites a path', t => {
  const dir = mkdtempSync(join(tmpdir(),'fenmatch-test-'));
  const dest = join(dir,'export.json');
  t.after(()=>rmSync(dir,{recursive:true,force:true}));
  assert.equal(cli('--format','html').status,1);
  assert.equal(cli('--order-id','bad').stdout,'');
  assert.equal(cli('--split','--no-reference').status,1);
  assert.equal(cli('--only-review').status,1);
  assert.equal(cli('--output',dest).status,0);
  assert.equal(cli('--split','--output',dest).status,1);
  assert.equal(JSON.parse(readFileSync(dest,'utf8')).summary.review,6);
});

test('formula-like keys, quotes and numbers get spreadsheet-safe text cells', () => {
  const row = reconcileText('id,amount\n0007,10','id,paid\n0007,9').findings[0];
  for (const key of ['=2+3','+foo','@cmd','-test','\t=2','123456789123456789','00045','1E+10','＝7']) {
    const text = rowsCSV([{...row,id:key}]);
    assert.ok(text.includes('"\''+key+'",金额不符'));
    assert.ok(text.includes(',-1.00,'));
  }
  assert.ok(rowsCSV([{...row,id:'tea,"cup"'}]).includes('"tea,""cup"""'));
});

test('generated splits, refunds, unique IDs and row permutations match a BigInt oracle', () => {
  let seed = 192901;
  function next() {
    seed = (Math.imul(1664525,seed) + 1013904223) >>> 0;
    return seed;
  }
  const fmt = n => (n<0n?'-':'') + (n<0n?-n:n)/100n + '.' + String((n<0n?-n:n)%100n).padStart(2,'0');
  const orders = [], txns = [];
  let net=0n,gross=0n,matched=0;
  for(let i=0;i<2500;i++) {
    const key = 'A'+String(i).padStart(7,'0');
    const x = BigInt(next()%100000);
    const d = BigInt(next()%7)-3n;
    const p = BigInt(next()%150000);
    orders.push(key+','+fmt(x));
    txns.push(key+',P'+i+','+fmt(p), key+',B'+i+','+fmt(x+d-p));
    net+=d;
    gross+=d<0n?-d:d;
    if (!d) matched++;
  }
  for(let i=txns.length-1;i>0;i--) {
    const j=next()%(i+1);
    [txns[i],txns[j]]=[txns[j],txns[i]];
  }
  const q = reconcileText('id,due\n'+orders.join('\r\n'),'id,txid,paid\n'+txns.join('\n'),{split:true});
  assert.equal(q.summary.net,fmt(net));
  assert.equal(q.summary.gross,fmt(gross));
  assert.equal(q.summary.matched,matched);
  assert.equal(q.summary.comparable,orders.length);
  assert.equal(q.findings.reduce((n,x)=>n+x.payments.length,0),txns.length);
});
