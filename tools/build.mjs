// Turn a release build into a single file, without a bundler, CDN, or server.
// The release binary is compiled locally. No downloaded JavaScript is executed.
import { readFileSync, mkdirSync, writeFileSync, existsSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { Script } from 'node:vm';

const root = fileURLToPath(new URL('../',import.meta.url));
const read = f => readFileSync(join(root,f),'utf8').replaceAll('\r\n','\n');
const home = process.env.MOON_TOOLCHAIN_ROOT || process.env.MOON_HOME || join(homedir(),'.moon');
const core = join(home,'lib','core');
const license = ['LICENSE','NOTICE'].map(file=>{
  const path = join(core,file);
  if (!existsSync(path)) throw new Error('Set MOON_HOME to your MoonBit installation. Cannot find '+file+' in lib/core.');
  return readFileSync(path,'utf8').replaceAll('\r\n','\n');
});
const notices = [read('LICENSE'),'MoonBit core library (compiled into this file)', ...license].join('\n\n');
const code = read('_build/js/release/build/bridge/bridge.js');
const expose = code.match(/export\s*\{([^}]+)\}\s*;?\s*$/);
if (!expose) throw new Error('Expected a MoonBit ES module with named exports.');
const mapping = new Map(expose[1].split(',').map(item=>{
  const [name,alias=name] = item.trim().split(/\s+as\s+/);
  return [alias,name];
}));
for(const key of ['profile','compare','export_rows']) {
  if (!mapping.has(key) || !/^[A-Za-z_$][A-Za-z0-9_$]*$/.test(mapping.get(key))) throw new Error('Missing binding '+key);
}
const engine = [
  'const {profile,compare,export_rows} = (()=>{',
  code.slice(0,expose.index),
  'return { profile:'+mapping.get('profile')+', compare:'+mapping.get('compare')+', export_rows:'+mapping.get('export_rows')+' };',
  '})();'
].join('\n');
const shared = read('tools/shared.mjs').replace(/^import [^\n]+\n/,'').replace(/^export /gm,'');
const examples = ['orders','payments'].map(x=>read('examples/'+x+'.csv'));
const literal = data => JSON.stringify(data).replaceAll('<','\\u003c');
const js = [engine,shared,'const examples='+literal(examples)+';','const notices='+literal(notices)+';',read('web/app.mjs')].join('\n');
if (/<\/script/i.test(js)) throw new Error('Unexpected closing script tag.');
new Script(js,{filename:'FenMatch.inline.js'});
const html = read('web/index.html')
  .replace('/* @style */',()=>read('web/style.css'))
  .replace('/* @engine */',()=>js);
mkdirSync(join(root,'dist'),{recursive:true});
writeFileSync(join(root,'dist','FenMatch.html'),html);
console.log('Offline app built · dist/FenMatch.html · '+Buffer.byteLength(html)+' bytes');
