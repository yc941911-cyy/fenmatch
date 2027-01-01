// This file shares an inline ES module with the compiled bridge. No data
// from an imported file becomes markup, a URL, or persistent storage.
const $ = id => document.getElementById(id);
const el = (name, value, css) => {
  const node = document.createElement(name);
  if (value != null) node.textContent = value;
  if (css) node.className = css;
  return node;
};
const n = x => x.toLocaleString('zh-CN');
const money = v => v == null ? '—' : v.replace(/\B(?=(\d{3})+\.)/g, ',');
const mark = v => !v || v === '0.00' ? '' : v.startsWith('-') ? 'negative' : 'positive';
const signed = v => (mark(v) === 'positive' ? '+' : '') + money(v);
const tag = row => el('span',labels[row.status],'tag '+row.status);
const size = 12;
let report, filtered = [], view = 'review', page = 0;
let usingSample = true;
const tabs = [...document.querySelectorAll('[data-view]')];
const advice = {
  ok: '两侧金额相等。若合并了多笔流水，请核对拆款及退款是否属于同一账期。',
  delta: '核对原始金额、手续费及负数退款，并确认双方采用相同的金额口径。',
  extra: '检查订单导出的账期、筛选条件及前导零，确认流水是否使用了其他订单号。',
  unpaid: '检查到账时间和账期范围。缺流水不代表客户一定未付款。',
  invalid: '请检查原表的单号、流水号和金额，修正后重新导入。金额最多保留两位小数。',
  duplicate: '先核对重复导出和重复入账。确为拆款时，指定唯一流水号并开启合并。重复订单仍需人工复核。'
};
function icon(id) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg','svg');
  svg.setAttribute('class','icon');
  svg.setAttribute('aria-hidden','true');
  const use = document.createElementNS(svg.namespaceURI,'use');
  use.setAttribute('href','#i-'+id);
  svg.append(use);
  return svg;
}
function download(name, body, type = 'text/csv;charset=utf-8') {
  const url = URL.createObjectURL(new Blob([body],{type}));
  const a = document.createElement('a');
  a.href = url;
  a.download = name;
  document.body.append(a);
  a.click();
  a.remove();
  setTimeout(()=>URL.revokeObjectURL(url),30000);
}
function bindClick(id,fn) { $(id).addEventListener('click',fn); }
function notice(id,msg) {
  $(id).textContent = msg;
  $(id).hidden = !msg;
}
function setNumber(id, value, type = '') {
  $(id).textContent = value;
  $(id).className = type + (value.length>17?' longer':value.length>12?' long':'');
}
function show(r, sample, split) {
  report = r;
  usingSample = sample;
  const s = r.summary;
  const pct = 100*s.matched/s.groups;
  $('sourceTag').textContent = sample?'示例数据':'本地文件';
  $('sourceTag').className = sample?'':'live';
  $('reset').hidden = sample;
  $('sourceLine').textContent = '订单表 '+n(s.orders)+' 行  ·  流水表 '+n(s.payments)+' 行  ·  '+
    (split?'已合并有唯一流水号的拆款和退款':'逐笔核对，多笔流水单独提示');
  $('matches').textContent = n(s.matched);
  $('total').textContent = '/ '+n(s.groups)+' 组';
  $('remaining').textContent = s.review?n(s.review)+' 组待核对':'所有组均已核平';
  $('progress').style.strokeDasharray = pct+' 100';
  $('progress').style.visibility = pct?'visible':'hidden';
  $('rate').textContent = pct>99.9 && pct<100?'<100%':pct>0 && pct<0.1?'<0.1%':Number(pct.toFixed(1))+'%';
  $('compared').textContent = '仅计入 '+n(s.comparable)+' 组';
  $('notCounted').textContent = n(s.groups-s.comparable)+' 组未纳入金额合计';
  $('gross').textContent = '差异绝对值合计  '+(s.comparable?'¥'+money(s.gross):'—');
  for (const id of ['expected','received','net']) {
    setNumber(id, s.comparable?(id==='net'?signed(s[id]):money(s[id])):'—',id==='net'&&s.comparable?mark(s[id]):'');
  }
  $('countReview').textContent = n(s.review);
  $('countOk').textContent = n(s.matched);
  $('countAll').textContent = n(s.groups);
  $('query').value = '';
  $('detailBody').replaceChildren();
  $('status').replaceChildren(new Option('全部类型',''));
  for (const [k,v] of Object.entries(labels)) {
    if (k !== 'ok' && report.findings.some(x=>x.status===k)) $('status').add(new Option(v,k));
  }
  notice('notice','');
  setView(s.review?'review':'all');
}
function setView(key) {
  view = key;
  $('status').value = '';
  $('status').disabled = key === 'ok' || $('status').options.length === 1;
  for(const button of tabs) button.setAttribute('aria-pressed',String(button.dataset.view===view));
  filter();
}
function filter() {
  const q = $('query').value.trim().toLowerCase();
  const status = $('status').value;
  filtered = report.findings.filter(r=>{
    if ((view==='ok'&&r.status!=='ok')||(view==='review'&&r.status==='ok')) return false;
    if (status && r.status !== status) return false;
    return !q || r.id.toLowerCase().includes(q) || r.payments.some(p=>p.tx.toLowerCase().includes(q));
  });
  page = 0;
  drawPage();
}
function lines(records) {
  if(!records.length) return '—';
  return records.slice(0,3).map(row=>row.line).join(',') + (records.length>3?'…':'');
}
function drawPage() {
  const pages = Math.max(1,Math.ceil(filtered.length/size));
  const start = page*size;
  const rows = $('rows');
  rows.replaceChildren();
  for (const row of filtered.slice(start,start+size)) {
    const tr = el('tr');
    const key = el('td');
    const id = el('button',row.id||'（空单号）','id');
    id.setAttribute('aria-label','查看 '+ (row.id || '空单号') +' 的核对依据');
    key.append(id);
    const status = el('td');status.append(tag(row));
    const next = el('td');next.append(icon('next'));
    tr.append(key,status,el('td',money(row.expected)),el('td',money(row.received)),
      el('td',signed(row.delta),mark(row.delta)),el('td',lines(row.orders)+' / '+lines(row.payments)),next);
    tr.addEventListener('click',()=>details(row));
    rows.append(tr);
  }
  $('empty').hidden = Boolean(filtered.length);
  $('empty').textContent = view==='review'&&report.summary.review===0?'没有待核对记录。':'没有符合条件的记录，请调整筛选条件。';
  $('shown').textContent = filtered.length ? '显示 '+n(start+1)+'–'+n(Math.min(start+size,filtered.length))+' 组，共 '+n(filtered.length)+' 组':'共 0 组';
  $('page').textContent = (page+1)+' / '+pages;
  $('prev').disabled = !page;
  $('next').disabled = page+1>=pages;
}
function details(row) {
  const body = $('detailBody');
  body.replaceChildren();
  const top = el('div',null,'detailTop');
  top.append(el('code',row.id || '（空单号）'),tag(row));
  body.append(top);
  if(row.notes.length) body.append(el('p',row.notes.slice(0,100).join('；')));
  if(row.notes.length>100) body.append(el('p','仅显示前 100 条说明，可导出 JSON 查看全部核对依据。'));
  for(const [title,records,value] of [['订单表',row.orders,row.expected],['流水表',row.payments,row.received]]) {
    body.append(el('h3',title+' · '+n(records.length)+' 行　'+money(value)));
    if (!records.length) body.append(el('p','未找到对应记录'));
    for(const r of records.slice(0,100)) {
      const ev = el('div',null,'evidence');
      ev.append(el('span','第 '+r.line+' 行'+(r.tx?' · '+r.tx:'')),el('code',r.raw||'（空金额）'));
      body.append(ev);
    }
    if(records.length>100) body.append(el('p','显示前 100 行，可导出 JSON 查看完整记录。'));
  }
  if(row.delta != null) body.append(el('h3','实收 − 应收　'+signed(row.delta),mark(row.delta)));
  body.append(el('p',advice[row.status],'advice'));
  $('detailBox').showModal();
}
function makeSelect(caption, options, parent) {
  const label = el('label',caption,'map');
  const control = el('select');
  for(const [name,val] of options) control.add(new Option(name,val));
  label.append(control);
  parent.append(label);
  return control;
}
function inputSide(isPayment) {
  const name = isPayment?'流水表':'订单表';
  const box = el('section',null,'side');
  box.append(el('h3',name));
  const zone = el('label',null,'fileLabel');
  const label = el('span','点击选择或拖入文件');
  const file = el('input');
  file.type = 'file'; file.accept = '.csv,.tsv,.txt,text/csv,text/tab-separated-values';
  file.setAttribute('aria-label','选择'+name);
  zone.append(icon('file'),label,file);
  box.append(zone);
  const feedback=el('div',null,'feedback');
  feedback.setAttribute('role','status');
  box.append(feedback);
  const sep = makeSelect('分隔符',[['自动识别','auto'],['逗号',','],['分号',';'],['制表符','\t']],box);
  const id = makeSelect('订单号',[],box);
  const amt = makeSelect(isPayment?'实收金额':'应收金额',[],box);
  const reference = isPayment ? makeSelect('流水号',[],box):null;
  const fields = [id,amt,reference].filter(Boolean);
  const data = {text:'',ready:false,sep,id,amt,reference};
  let ticket = 0;
  function wipeFields() {
    data.ready=false;
    for(const control of fields) {
      control.replaceChildren(new Option('请先选文件',''));
      control.disabled=true;
    }
  }
  function update() {
    wipeFields();
    if (!data.text) return;
    try {
      const info = inspectFile(data.text,isPayment,sep.value);
      feedback.textContent = n(info.count)+' 条记录 · '+info.headers.length+' 列';
      feedback.classList.remove('negative');
      for (const control of fields) {
        control.disabled=false;
        control.replaceChildren(new Option(control===reference?'不使用':'请选择',''));
        for(const h of info.headers) control.add(new Option(h,h));
        control.value = control===id?info.id:control===amt?info.amount:info.reference;
      }
      data.ready = true;
    } catch(e) {
      feedback.textContent=e.message;
      feedback.classList.add('negative');
    }
  }
  async function loadFile(input) {
    if(!input) return;
    const current=++ticket;
    wipeFields();
    data.text='';
    notice('invalid','');
    label.textContent=input.name;
    feedback.textContent='读取中…';
    try {
      if(input.size>8388608) throw new Error('单个文件不能超过 8 MiB。');
      if(!input.size) throw new Error('文件为空，请重新选择。');
      const buf=await input.arrayBuffer();
      if(ticket!==current) return;
      data.text = decode(buf);
      if(!data.text) throw new Error('文件为空，请重新选择。');
      update();
    } catch(e) {
      if(ticket===current) { feedback.textContent=e.message;feedback.classList.add('negative'); }
    }
  }
  file.addEventListener('change',()=>{const input=file.files[0];file.value='';loadFile(input);});
  zone.addEventListener('dragover',ev=>{ev.preventDefault();zone.classList.add('drag');});
  zone.addEventListener('dragleave',()=>zone.classList.remove('drag'));
  zone.addEventListener('drop',ev=>{
    ev.preventDefault();zone.classList.remove('drag');
    if(ev.dataTransfer.files.length===1) loadFile(ev.dataTransfer.files[0]);
    else notice('invalid','每个框一次只接收一张表。');
  });
  sep.addEventListener('change',update);
  wipeFields();
  $('sides').append(box);
  return data;
}
let left, right;
bindClick('start',()=>{
  $('sides').replaceChildren();
  left=inputSide(false);right=inputSide(true);
  $('split').checked=false;
  notice('invalid','');
  $('importBox').showModal();
});
$('importBox').addEventListener('close',()=>{
  left=null; right=null;
  $('sides').replaceChildren();
  notice('invalid','');
});
bindClick('run',()=>{
  try {
    if(!left.ready || !right.ready) throw new Error('请先选择两份可以读取的文件。');
    if(!left.id.value||!left.amt.value||!right.id.value||!right.amt.value) throw new Error('请分别指定两张表的单号列和金额列。');
    if(left.text===right.text) throw new Error('两份文件内容完全相同。请确认选择的是订单表和流水表。');
    const split = $('split').checked;
    const result = reconcileText(left.text,right.text,{
      orderId:left.id.value, due:left.amt.value, paymentId:right.id.value, paid:right.amt.value,
      reference:right.reference.value, split, orderSep:left.sep.value, paymentSep:right.sep.value
    });
    show(result,false,split);
    $('importBox').close();
  } catch(e) { notice('invalid',e.message); }
});
bindClick('prev',()=>{if(page>0){page--;drawPage();}});
bindClick('next',()=>{if((page+1)*size<filtered.length){page++;drawPage();}});
$('status').addEventListener('change',filter);
$('query').addEventListener('input',filter);
for(const button of tabs) button.addEventListener('click',()=>setView(button.dataset.view));
for(const button of document.querySelectorAll('[data-close]')) button.addEventListener('click',()=>button.closest('dialog').close());
for(const event of ['dragover','drop']) window.addEventListener(event,e=>e.preventDefault());
for(const id of ['help','scope']) bindClick(id,()=>$('manual').showModal());
bindClick('licenses',()=>{$('licenseText').textContent=notices;$('legal').showModal();});
bindClick('sampleFiles',()=>$('templates').showModal());
bindClick('sampleA',()=>download('orders.csv','\uFEFF'+examples[0]));
bindClick('sampleB',()=>download('payments.csv','\uFEFF'+examples[1]));
bindClick('export',()=>{
  $('visibleCSV').disabled = !filtered.length;
  $('visibleCSV').lastElementChild.textContent=n(filtered.length)+' 组';
  $('allCSV').lastElementChild.textContent=n(report.summary.groups)+' 组';
  $('fullJSON').lastElementChild.textContent='含原始金额';
  $('exportBox').showModal();
});
function save(kind) {
  const base = usingSample?'fenmatch-example-':'fenmatch-';
  if(kind==='json') download(base+'report.json',JSON.stringify(report,null,2),'application/json;charset=utf-8');
  else download(base+kind+'.csv',rowsCSV(kind==='all'?report.findings:filtered));
  $('exportBox').close();
}
bindClick('visibleCSV',()=>save('filtered'));
bindClick('allCSV',()=>save('all'));
bindClick('fullJSON',()=>save('json'));
function demo() {
  try {show(reconcileText(...examples,{split:true}),true,true);}
  catch(e){notice('notice','示例加载失败。'+e.message);}
}
bindClick('reset',demo);
demo();
