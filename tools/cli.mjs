#!/usr/bin/env node
import { readFileSync, statSync } from 'node:fs';
import { parseArgs } from 'node:util';
import { decode, reconcileText, rowsCSV } from './shared.mjs';

const help = [
  'FenMatch · 本地 CSV 订单核对',
  'node tools/cli.mjs orders.csv payments.csv [选项]',
  '--order-id 名称   --due 名称        订单单号和应收列',
  '--payment-id 名称 --paid 名称       流水单号和实收列',
  '--reference 名称                     流水号列（默认尝试识别）',
  '--no-reference                       关闭流水号校验',
  '--split                              合并唯一流水号下的拆款或负数退款',
  '--order-sep auto|comma|tab|semi      订单表分隔符',
  '--payment-sep auto|comma|tab|semi    流水表分隔符',
  '--format json|csv                    JSON 含汇总与证据，CSV 为核对明细',
  '--only-review                        CSV 仅输出待核对项',
  '--fail-on-review                     如有待核对项则以 2 退出',
  '--output 文件名                      新建文件，拒绝覆盖。默认输出到 stdout'
].join('\n');
const string = { type: 'string' };
const flag = { type: 'boolean' };

function sep(name = 'auto') {
  const options = new Map([['auto','auto'], ['comma',','], ['tab','\t'], ['semi',';']]);
  if (!options.has(name)) throw new Error('分隔符应为 auto、comma、tab 或 semi。');
  return options.get(name);
}

function load(file) {
  const st = statSync(file);
  if (!st.isFile() || st.size > 8388608) throw new Error('请选择不超过 8 MiB 的 CSV 文件。');
  return decode(readFileSync(file));
}

async function run() {
  const { positionals, values: v } = parseArgs({
    allowPositionals: true, options: {
      'order-id': string, due: string, 'payment-id': string, paid: string,
      'order-sep': string, 'payment-sep': string, reference: string,
      'no-reference': flag, split: flag, format: string, 'only-review': flag,
      'fail-on-review': flag, output: string, help: { ...flag, short: 'h' }
    }
  });
  if (v.help) { console.log(help); return; }
  if (positionals.length !== 2) throw new Error(help);
  const format = v.format ?? 'json';
  if (!['json', 'csv'].includes(format)) throw new Error('--format 应为 json 或 csv。');
  if (v['only-review'] && format !== 'csv') throw new Error('--only-review 只用于 CSV。');
  if (v['no-reference'] && (v.reference != null || v.split)) throw new Error('流水号选项冲突。');
  for (const name of ['reference','order-id','payment-id','due','paid','output']) {
    if (v[name] != null && !v[name].trim()) throw new Error('--' + name + ' 不能为空。');
  }
  const report = reconcileText(load(positionals[0]), load(positionals[1]), {
    orderId: v['order-id'], due: v.due, paymentId: v['payment-id'], paid: v.paid,
    reference: v['no-reference'] ? '' : v.reference, split: v.split,
    orderSep: sep(v['order-sep']), paymentSep: sep(v['payment-sep'])
  });
  const out = format === 'json' ? JSON.stringify(report, null, 2) + '\n'
    : rowsCSV(v['only-review'] ? report.findings.filter(r => r.status !== 'ok') : report.findings);
  if (v.output) {
    const { writeFileSync } = await import('node:fs');
    writeFileSync(v.output, out, { flag: 'wx' });
  } else {
    process.stdout.write(out);
  }
  if (v['fail-on-review'] && report.summary.review) process.exitCode = 2;
}

run().catch(err => {
  console.error('FenMatch · ' + err.message);
  process.exitCode = 1;
});
