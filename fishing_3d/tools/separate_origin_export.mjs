/* Explicit private post-processor for the unmodified Godot 4.6.1 Web Protected export. */
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
import {separateOriginGate} from './separate_origin_gate.mjs';

export const PINS=Object.freeze({
  main:'deb6a00fddaa8307aa10c6dafa785e2d236b0d2d',tree:'25c12729f14eef16bfdefa878193e7c060d8c892',
  shell:'67a378b3e2964f523ebea66aaf2c6e8b3da7ab55014e8b08bc89f04dbc5f3801',
  preset:'3269555596e0003c71914260fd8ced74a72aa1509e82783b424624eedb6832b7',
  // #149 adds only maps/Mountain.gdshader to the three stock Web exclusions.
  presetMountainExcluded:'672ff2f8a994368e36ef4ef260564e8ceaa5e319e4935bcd7d9975a93dbbba7e'
});
export const MEMBERS=Object.freeze(['index.apple-touch-icon.png','index.audio.position.worklet.js','index.audio.worklet.js',
  'index.html','index.icon.png','index.js','index.pck','index.png','index.wasm']);
const HEAD='<link id="-gd-engine-icon" rel="icon" type="image/png" href="index.icon.png" />\n'+
  '<link rel="apple-touch-icon" href="index.apple-touch-icon.png"/>\n';
const MAX_HTML=128*1024, MAX_ASSET=1024*1024*1024, C=fs.constants;
const yes=(ok,m)=>{if(!ok)throw new Error(m);};
export const sha=data=>createHash('sha256').update(data).digest('hex');
function once(s,needle,replacement){
  yes(s.split(needle).length===2,'Stock shell boundary changed');
  return s.replace(needle,()=>replacement);
}
function part(s,re){
  const matches=[...s.matchAll(re)];
  yes(matches.length===1,'Stock export layout changed');
  return matches[0][1];
}
function sameKeys(x,keys){
  return x&&typeof x==='object'&&!Array.isArray(x)&&Object.keys(x).sort().join(',')===[...keys].sort().join(',');
}
function canonicalOrigin(raw,{legacy=false}={}){
  yes(typeof raw==='string'&&raw.length>0&&raw.length<=255&&!/[^a-z0-9.:/-]/.test(raw),'Use a canonical explicit origin without a route');
  let u;
  try{u=new URL(raw);}catch(_){throw Error('Invalid deployment origin');}
  yes(u.origin===raw&&u.pathname==='/'&&['http:','https:'].includes(u.protocol)&&!u.username&&!u.password&&!u.search&&!u.hash,
    'Use the origin only, without a slash, credentials, query, fragment, or default-port alias');
  const loopback=u.hostname==='127.0.0.1'&&u.port!=='';
  const named=legacy&&u.hostname==='localhost'&&u.port!=='';
  const dns=/^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(u.hostname);
  yes(loopback||named||dns,'Unsupported host: use a canonical DNS origin or explicit IPv4 loopback port');
  yes(legacy||u.protocol==='https:'||loopback,'The separate origin requires HTTPS or explicit IPv4 loopback QA');
  return u.origin;
}
export function deploymentPair(approved,legacy) {
  const target=canonicalOrigin(approved),old=canonicalOrigin(legacy,{legacy:true});
  yes(target!==old,'A different path is not a different origin');
  return [target,old];
}
function checkConfig(cfg,raw,assets){
  const keys=['args','canvasResizePolicy','emscriptenPoolSize','ensureCrossOriginIsolationHeaders','executable',
    'experimentalVK','fileSizes','focusCanvas','gdextensionLibs','godotPoolSize'];
  const all=[...raw.matchAll(/"([a-zA-Z0-9.]+)"\s*:/g)].map(m=>m[1]);
  // Godot 4.6.1 (14d19694e), export_plugin.cpp:153–154,392–393: Godot 4, Emscripten 8.
  yes(sameKeys(cfg,keys)&&all.sort().join(',')===[...keys,'index.pck','index.wasm'].sort().join(',')&&
    cfg.executable==='index'&&Array.isArray(cfg.args)&&cfg.args.length===0&&Array.isArray(cfg.gdextensionLibs)&&
    cfg.gdextensionLibs.length===0&&cfg.canvasResizePolicy===2&&cfg.focusCanvas===true&&cfg.experimentalVK===false&&
    cfg.ensureCrossOriginIsolationHeaders===true&&cfg.godotPoolSize===4&&cfg.emscriptenPoolSize===8&&
    sameKeys(cfg.fileSizes,['index.pck','index.wasm'])&&
    ['index.pck','index.wasm'].every(n=>Number.isSafeInteger(assets[n].bytes)&&assets[n].bytes>0&&assets[n].bytes<=MAX_ASSET&&
      cfg.fileSizes[n]===assets[n].bytes),'Not the exact unthreaded ordinary release export settings or asset sizes');
}
export function transformStockHtml({stockShell,presetText,stockHtml,assets,approvedOrigin,legacyOrigin}){
  const [approved,legacy]=deploymentPair(approvedOrigin,legacyOrigin);
  yes(typeof stockShell==='string'&&typeof presetText==='string'&&sha(stockShell)===PINS.shell&&
    [PINS.preset,PINS.presetMountainExcluded].includes(sha(presetText)),
    'The reviewed SaveSession.html / export_presets.cfg source bytes changed');
  yes(typeof stockHtml==='string'&&Buffer.byteLength(stockHtml)<=MAX_HTML&&
    sameKeys(assets,MEMBERS.filter(n=>n!=='index.html')),'Unexpected stock artifact closure');
  const rawConfig=part(stockHtml,/^const CONFIG = ([^\r\n]{2,2048});$/gm);
  yes(/^[{}"a-zA-Z0-9.:,\[\] \t]+$/.test(rawConfig),'Unexpected characters in stock engine configuration');
  const cfg=JSON.parse(rawConfig);
  checkConfig(cfg,rawConfig,assets);
  yes(typeof assets['index.js'].sha256==='string'&&assets['index.js'].sha256.length===64&&
    /^[0-9a-f]+$/.test(assets['index.js'].sha256),'Engine JS hash required');
  const color=part(stockHtml,/^#status \{\n\tbackground-color: (#[0-9a-fA-F]{6});$/gm);
  const cssClass=part(stockHtml,/id="status-splash" class="(show-image--(?:true|false) fullsize--(?:true|false) use-filter--(?:true|false))" src="index\.png"/g);
  const replacements={
    PROJECT_NAME:'Evening Angler',HEAD_INCLUDE:HEAD,SPLASH_COLOR:color,SPLASH_CLASSES:cssClass,
    SPLASH:'index.png',URL:'index.js',CONFIG:rawConfig,THREADS_ENABLED:'false'
  };
  // 4.6.1 exporter splits the signed template on LF and appends LF to each segment, including the terminal empty one.
  const expanded=stockShell.replace(/\$GODOT_([A-Z_]+)/g,(_,token)=>{yes(Object.hasOwn(replacements,token),'Unknown stock template token');return replacements[token];})+'\n';
  yes(stockHtml===expanded,'Index HTML does not match the pinned ordinary Web Protected shell');
  const sri='sha256-'+Buffer.from(assets['index.js'].sha256,'hex').toString('base64');
  let html=once(expanded,HEAD,'<meta name="referrer" content="no-referrer">\n<link rel="icon" href="data:,">\n');
  html=once(html,'\t\t<script src="index.js"></script>\n','');
  html=once(html,' src="index.png" alt=""',' alt=""');
  html=once(html,'\t</head>\n','\t\t<style>\n'+
    '#separate-origin-entry{position:fixed;z-index:2;inset:0;max-width:34rem;height:max-content;margin:auto;padding:1.15rem;color:#eef4f6;background:#172429;border-radius:.65rem;line-height:1.45;box-sizing:border-box;width:calc(100% - 2rem)}\n'+
    '#separate-origin-entry button{min-height:44px;margin:.4rem .4rem 0 0;padding:.55rem .8rem;font:inherit;cursor:pointer}\n\t\t</style>\n\t</head>\n');
  html=once(html,'\t<body>\n','\t<body>\n'+
    '<section id="separate-origin-entry" aria-label="전용 주소에서 시작">\n'+
    '<strong>낚시 기록 · 전용 주소</strong>\n'+
    '<p>이 주소에서는 이전 주소의 기록을 볼 수 없고 옮기지 않습니다.</p>\n'+
    '<p id="separate-origin-status" role="status">저장 상태를 확인하려면 자바스크립트를 켜 주세요.</p>\n'+
    '<div id="separate-origin-actions"></div>\n</section>\n');
  // Exact stock definitions retained. A scope mismatch never defines the stock profile handoff.
  html=once(html,'(function () {\n\tconst overlay',`(function () {
\tconst isolation=(${separateOriginGate.toString()})(${JSON.stringify(approved)},${JSON.stringify(legacy)},${JSON.stringify(sri)});
\tif(!isolation.startScope())return;
\tconst overlay`);
  html=once(html,"function temporaryOnly(message) {\n\t\tofferReload(message + '\\n직접 선택하면 기록을 읽거나 저장하지 않는 임시 플레이만 시작해요.', true);\n\t}",
    "function temporaryOnly(_message) { isolation.stopped('LOCK'); }");
  html=once(html,"\t\t\t\t\tofferReload('다른 탭에서 산빛 저수지를 실행 중이에요. 앞선 탭을 닫고 여기서 다시 시도하세요.', false);",
    "\t\t\t\t\tisolation.stopped('LOCK',true);");
  html=once(html,"let answered = false;","let answered = false, leaseLive = false;");
  html=once(html,"\t\t\t\t\tofferReload('낚시 저장 잠금을 확인할 수 없어요. 다시 열어 주세요.', false);",
    "\t\t\t\t\tisolation.stopped('LOCK');");
  html=once(html,"\t\t\t\treturn new Promise(exited => {","\t\t\t\tleaseLive = true;\n\t\t\t\treturn new Promise(exited => {");
  html=once(html,"\t\t} catch (e) {\n\t\t\tif (answered) {",
    "\t\t} catch (e) {\n\t\t\tleaseLive=false;\n\t\t\tif (answered) {\n\t\t\t\tif(!current)isolation.stopped('LOCK');");
  html=once(html,"\t\t\t\tofferReload('낚시 저장 세션을 시작하지 못했어요. 다시 시도하세요.', false);",
    "\t\t\t\tisolation.stopped('LOCK');");
  const a=html.indexOf('\t\t\t\t\t// Standard read-only capability check.');
  const b=html.indexOf('\n\t\t\t\t});\n\t\t\t});',a);
  yes(a>0&&b>a,'Stock Web Lock callback changed');
  html=html.slice(0,a)+`\t\t\t\t\tconst alive=()=>leaseLive&&!pageSuspended&&!terminal&&!startTaken&&isolation.allowed();
\t\t\t\t\tvoid isolation.admit(alive,acceptsStore).then(admitted=>{
\t\t\t\t\t\tif(!admitted||!alive()){exited();return;}
\t\t\t\t\t\ttry{
\t\t\t\t\t\t\tconst missing=typeof Engine==='function'?Engine.getMissingFeatures({threads:false}):null;
\t\t\t\t\t\t\tif(THREADED_ENGINE||!Array.isArray(missing)||missing.length!==0){
\t\t\t\t\t\t\t\tisolation.stopped('FEATURE');exited();return;
\t\t\t\t\t\t\t}
\t\t\t\t\t\t}catch(_){isolation.stopped('FEATURE');exited();return;}
\t\t\t\t\t\tif(!isolation.reveal()){isolation.stopped('STAGE');exited();return;}
\t\t\t\t\t\t// This is the same lock and the same stock owner begin(). Never fall back to a guest.
\t\t\t\t\t\tvoid begin('owner',lock,exited).catch(()=>offerReload('저장 세션을 안전하게 시작하지 못했어요. 다시 열어 주세요.',false));
\t\t\t\t\t},()=>{isolation.stopped('STAGE');exited();});`+html.slice(b);
  const oldCheck=html.indexOf("\n\tif (typeof Engine !== 'function')",html.indexOf('async function acquireBeforeGodot()'));
  const oldCall=html.indexOf("\n\tacquireBeforeGodot();",oldCheck);
  yes(oldCheck>0&&oldCall>oldCheck,'Stock boot footer changed');
  html=html.slice(0,oldCheck)+html.slice(oldCall);
  yes(!/<script\s+src=|href="index\.|src="index\.|\$GODOT_/.test(html)&&
    (html.match(/<script>/g)||[]).length===1&&(html.match(/<\/script>/g)||[]).length===1,
    'Unexpected alternate bootstrap or eager stock asset');
  return html;
}

const info=(p,io)=>io.lstatSync(p,{bigint:true});
const ident=s=>[s.dev,s.ino,s.mode,s.uid,s.nlink,s.size,s.mtimeNs,s.ctimeNs].map(String).join(':');
const sameInode=(a,b)=>a.dev===b.dev&&a.ino===b.ino;
function resolveDir(value,io){
  yes(typeof value==='string'&&path.isAbsolute(value)&&path.resolve(value)===value,'An exact canonical absolute folder is required');
  const st=info(value,io);
  yes(st.isDirectory()&&io.realpathSync.native(value)===value,'Alias/non-directory outside the approved workspace');
  return st;
}
function exactFiles(dir,io){
  yes(io.readdirSync(dir).sort().join(',')===MEMBERS.join(','),'Stock folder contains extra or missing output; export to a fresh folder');
}
function actualHeader(name,b){
  if(name.endsWith('.pck'))return b.subarray(0,4).equals(Buffer.from('GDPC'));
  if(name.endsWith('.wasm'))return b.subarray(0,8).equals(Buffer.from([0,97,115,109,1,0,0,0]));
  if(name.endsWith('.png'))return b.subarray(0,8).equals(Buffer.from([137,80,78,71,13,10,26,10]));
  return true;
}
function copyExact(source,expected,io,{destination=null,asset=null,asText=false}={}){
  const max=asText?MAX_HTML:MAX_ASSET;
  yes(expected.isFile()&&expected.nlink===1n&&expected.size>0n&&expected.size<=BigInt(max),'Nonregular, aliased, or oversized input');
  const fd=io.openSync(source,C.O_RDONLY|C.O_NOFOLLOW|C.O_NONBLOCK);
  let out=null;
  try{
    const opened=io.fstatSync(fd,{bigint:true});
    yes(ident(opened)===ident(expected),'Input inode changed before opening');
    if(destination)out=io.openSync(destination,C.O_WRONLY|C.O_CREAT|C.O_EXCL|C.O_NOFOLLOW,0o600);
    const h=createHash('sha256'), data=Buffer.allocUnsafe(asText?Number(expected.size):1024*1024);
    const bytes=Number(expected.size);
    let p=0;
    while(p<bytes){
      const offset=asText?p:0;
      const n=io.readSync(fd,data,offset,Math.min(bytes-p,data.length-offset),p);
      yes(n>0,'Truncated inspected asset');
      const block=data.subarray(offset,offset+n);
      if(p===0&&asset)yes(actualHeader(asset,block),'Wrong asset file signature');
      h.update(block);
      if(out!==null){
        let written=0;
        while(written<n){const w=io.writeSync(out,block,written,n-written,p+written);yes(w>0,'Short output write');written+=w;}
      }
      p+=n;
    }
    yes(io.readSync(fd,Buffer.alloc(1),0,1,p)===0&&
      ident(io.fstatSync(fd,{bigint:true}))===ident(opened)&&ident(info(source,io))===ident(opened),
      'Input changed during copy');
    return {sha256:h.digest('hex'),bytes,...(asText?{text:new TextDecoder('utf-8',{fatal:true}).decode(data)}:{})};
  }finally{if(out!==null)io.closeSync(out);io.closeSync(fd);}
}
export function buildSeparateExport({approvedOrigin,legacyOrigin,stockRoot,outParent,templatePath,presetPath},io=fs){
  deploymentPair(approvedOrigin,legacyOrigin);
  yes(typeof process.geteuid==='function'&&process.platform==='linux'&&C.O_NOFOLLOW,'Build on Linux or WSL with no-follow support');
  const parent=resolveDir(outParent,io), stock=resolveDir(stockRoot,io);
  const uid=BigInt(process.geteuid());
  yes(path.dirname(stockRoot)===outParent&&!sameInode(parent,stock)&&stock.dev===parent.dev&&
    parent.uid===uid&&stock.uid===uid&&(parent.mode&0o077n)===0n&&(stock.mode&0o077n)===0n,
    'Stock must be a separate fresh child of your owner-only output parent');
  exactFiles(stockRoot,io);
  const before=Object.fromEntries(MEMBERS.map(n=>[n,info(path.join(stockRoot,n),io)]));
  yes(MEMBERS.every(n=>before[n].uid===uid&&before[n].dev===parent.dev&&before[n].isFile()&&before[n].nlink===1n&&
    before[n].size>0n&&before[n].size<=BigInt(n==='index.html'?MAX_HTML:MAX_ASSET))&&
    new Set(MEMBERS.map(n=>String(before[n].ino))).size===MEMBERS.length,'Invalid stock asset ownership or shape');
  const textIn=p=>copyExact(p,info(p,io),io,{asText:true}).text;
  const stockShell=textIn(templatePath),presetText=textIn(presetPath),stockHtml=textIn(path.join(stockRoot,'index.html'));
  const assets=Object.fromEntries(MEMBERS.filter(n=>n!=='index.html').map(n=>[n,{bytes:Number(before[n].size)}]));
  assets['index.js']=copyExact(path.join(stockRoot,'index.js'),before['index.js'],io);
  const html=transformStockHtml({stockShell,presetText,stockHtml,assets,approvedOrigin,legacyOrigin});
  const output=io.mkdtempSync(path.join(outParent,'web-separated-'));
  const made=resolveDir(output,io), written=new Set();
  yes(made.uid===uid&&made.dev===parent.dev&&(made.mode&0o077n)===0n,'Unsafe new output directory');
  try{
    const report={};
    for(const n of MEMBERS.filter(n=>n!=='index.html')){
      const destination=path.join(output,n);
      written.add(n);
      const proof=copyExact(path.join(stockRoot,n),before[n],io,{destination,asset:n});
      const got=copyExact(destination,info(destination,io),io,{asset:n});
      yes(proof.sha256===got.sha256&&proof.bytes===got.bytes,'Destination asset bytes differ');
      if(n==='index.js')yes(assets[n].sha256===got.sha256,'Engine JS changed after admission pin');
      report[n]=got;
    }
    exactFiles(stockRoot,io);
    yes(sameInode(resolveDir(outParent,io),parent)&&sameInode(resolveDir(stockRoot,io),stock)&&
      sameInode(resolveDir(output,io),made)&&MEMBERS.every(n=>ident(info(path.join(stockRoot,n),io))===ident(before[n])),
      'Source or destination envelope moved during copy');
    const dst=path.join(output,'index.html');written.add('index.html');
    io.writeFileSync(dst,html,{flag:'wx',mode:0o600}); // the only HTML; no original bootstrap copied
    const checked=copyExact(dst,info(dst,io),io,{asText:true});
    yes(checked.sha256===sha(html)&&checked.text===html,'Derivative HTML readback mismatch');
    exactFiles(output,io);
    return {output,html_sha256:checked.sha256,stock_index_sha256:sha(stockHtml),assets:report};
  }catch(e){
    // Only remove regular, known files in the newly created own directory; never recurse.
    try{
      if(sameInode(resolveDir(output,io),made)){
        const visible=io.readdirSync(output);
        if(visible.every(n=>written.has(n)&&info(path.join(output,n),io).isFile()&&info(path.join(output,n),io).nlink===1n)){
          for(const n of visible)io.unlinkSync(path.join(output,n));
          io.rmdirSync(output);
        }
      }
    }catch(_){}
    throw e;
  }
}
export function cliArgs(args){
  const expected=['--stock-root','--output-parent','--approved-origin','--legacy-origin'];
  yes(args.length===8,'Expected four explicit arguments: --stock-root --output-parent --approved-origin --legacy-origin');
  const p=new Map();
  for(let i=0;i<8;i+=2){
    yes(expected.includes(args[i])&&!p.has(args[i])&&typeof args[i+1]==='string'&&args[i+1].length>0,'Invalid or repeated build option');
    p.set(args[i],args[i+1]);
  }
  return {stockRoot:p.get('--stock-root'),outParent:p.get('--output-parent'),
    approvedOrigin:p.get('--approved-origin'),legacyOrigin:p.get('--legacy-origin')};
}
export function runCli(argv,io=fs,write=console.log,fail=console.error){
  try{
    const result=buildSeparateExport({...cliArgs(argv),
      templatePath:fileURLToPath(new URL('./SaveSession.html',import.meta.url)),
      presetPath:fileURLToPath(new URL('../export_presets.cfg',import.meta.url))},io);
    write(JSON.stringify(result,null,2));
    return 0;
  }catch(e){fail('Separate-origin build blocked: '+e.message);return 2;}
}
if(process.argv[1]&&pathToFileURL(path.resolve(process.argv[1])).href===import.meta.url){
  process.exitCode=runCli(process.argv.slice(2));
}
