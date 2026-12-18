/* Exact derivative and same-lock pre-engine behavior with synthetic product fixtures. */
import assert from 'node:assert/strict';
import {readFileSync,constants} from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
import {test} from 'node:test';
import vm from 'node:vm';
import {webcrypto} from 'node:crypto';

const A='https://dedicated.example.test', L='https://former.example.test';
const root='/userfs/godot/app_userdata/Evening Angler';
const v1=root+'/reservoir_demo_v1.json',v2=root+'/reservoir_demo_v1.collection-v2.json';
const dirs=['/userfs/godot','/userfs/godot/app_userdata',root];
const own={name:'sanbit-reservoir:godot-userfs',mode:'exclusive'};
const dir=()=>({mode:0x41ff,timestamp:new Date(100)});
const file=()=>({mode:0x81b6,timestamp:new Date(100),contents:new Uint8Array([123,125])});
const items=(extra=[])=>new Map([...dirs.map(p=>[p,dir()]),...extra]);
const tick=()=>new Promise(done=>setImmediate(done));
async function until(check){for(let i=0;i<100;i++){if(check())return;await tick();}assert.ok(check(),'synthetic state did not settle');}
function fixture(B,stockShell,presetText){
  const bodies=Object.fromEntries(B.MEMBERS.filter(n=>n!=='index.html').map(n=>[n,
    n.endsWith('.pck')?Buffer.from('GDPC synthetic-pck'):
    n.endsWith('.wasm')?Buffer.from([0,97,115,109,1,0,0,0,10]):
    n.endsWith('.png')?Buffer.from([137,80,78,71,13,10,26,10,1]):Buffer.from('synthetic '+n)]));
  const assets=Object.fromEntries(Object.entries(bodies).map(([n,b])=>[n,{bytes:b.length,sha256:B.sha(b)}]));
  const config={args:[],canvasResizePolicy:2,emscriptenPoolSize:8,ensureCrossOriginIsolationHeaders:true,
    executable:'index',experimentalVK:false,fileSizes:{'index.pck':assets['index.pck'].bytes,'index.wasm':assets['index.wasm'].bytes},
    focusCanvas:true,gdextensionLibs:[],godotPoolSize:4};
  const render=(opts={})=>stockShell.replace(/\$GODOT_([A-Z_]+)/g,(_,token)=>({
    URL:'index.js',PROJECT_NAME:'Evening Angler',
    HEAD_INCLUDE:'<link id="-gd-engine-icon" rel="icon" type="image/png" href="index.icon.png" />\n'+
      '<link rel="apple-touch-icon" href="index.apple-touch-icon.png"/>\n',
    CONFIG:JSON.stringify({...config,...opts}),SPLASH_COLOR:'#101010',
    SPLASH_CLASSES:'show-image--true fullsize--true use-filter--true',SPLASH:'index.png',THREADS_ENABLED:'false'
  })[token])+'\n';
  const stockHtml=render();
  const opts={stockShell,presetText,stockHtml,assets,approvedOrigin:A,legacyOrigin:L};
  return {stockShell,presetText,bodies,stockHtml,assets,opts,render,html:(x={})=>B.transformStockHtml({...opts,...x})};
}

function mockPage(html,{
  href=A+'/',baseURI=href,locationOrigin=new URL(href).origin,frame=false,secure=true,worker=false,
  methods=true,offered=own,inventory=[{name:'/userfs',version:21}],data=items(),delayTransaction=false,
  failMode='',wrongStore=false,badMount=false,shared=null,scriptFailure=false,missingFeatures=false
}={}){
  const seen={locks:0,lock:null,releases:0,lists:0,opens:0,dbCloses:0,tx:0,updatesAborted:0,
    txAborts:0,engineJS:0,wasm:0,pck:0,starts:0,splash:0,writes:0,active:null,
    finishTx:null,onExit:null,grant:null};
  const events=new Map();
  class Element {
    constructor(id=''){this.id=id;this.children=[];this.listeners={};this.style={};this.hidden=false;this.textContent='';}
    addEventListener(n,f){this.listeners[n]=f;}
    replaceChildren(...children){this.children=children;}
    appendChild(el){this.children.push(el);}
    append(...els){this.children.push(...els);}
    contains(el){return this.children.includes(el);}
    remove(){}
    setAttribute(name,value){this[name]=value;}
    removeAttribute(){}
    set src(_){if(this.id==='status-splash')seen.splash++;}
  }
  const nodes=new Map(['separate-origin-entry','separate-origin-status','separate-origin-actions',
    'status','status-progress','status-notice','session-only','status-splash'].map(x=>[x,new Element(x)]));
  function mount(){
    let currentData=typeof data==='function'?data():data;
    return {name:'/userfs',version:21,objectStoreNames:{length:1,contains:n=>n==='FILE_DATA'},
      close(){seen.dbCloses++;},
      createObjectStore(){seen.writes++;throw Error('creation before admission');},
      transaction(n,m){
        assert.equal(n,'FILE_DATA');assert.equal(m,'readonly');assert.ok(seen.lock);seen.tx++;
        let aborted=false;
        const tx={mode:m,objectStore:()=>store,abort(){
          seen.txAborts++;aborted=true;queueMicrotask(()=>tx.onabort?.());
        }};
        const store={name:'FILE_DATA',keyPath:wrongStore?'unexpected':null,autoIncrement:false,
          indexNames:{length:1,contains:n=>n==='timestamp'},index:()=>({keyPath:'timestamp',unique:false,multiEntry:false}),
          put(){seen.writes++;throw Error('write before admission');},
          get(k){
            const q={result:currentData.get(k)};queueMicrotask(()=>{if(!aborted)q.onsuccess?.();});return q;
          },
          openKeyCursor(){
            let step=0;const keys=[...currentData.keys()],q={};
            const next=()=>queueMicrotask(()=>{
              if(aborted)return;
              q.result=step<keys.length?{key:keys[step],primaryKey:keys[step++],continue:next}:null;
              q.onsuccess?.();
              if(q.result===null&&!aborted){
                seen.finishTx=()=>{if(!aborted)tx.oncomplete();};
                if(!delayTransaction)seen.finishTx();
              }
            });next();return q;
          }};
        return tx;
      }};
  }
  const getList=typeof inventory==='function'?inventory:()=>inventory;
  const factory={
    async databases(){assert.ok(seen.lock);seen.lists++;return getList(seen.lists);},
    open(name,...extra){
      assert.equal(name,'/userfs');assert.deepEqual(extra,[]);assert.ok(seen.lock);seen.opens++;
      const q={result:mount(),transaction:{abort(){seen.updatesAborted++;}}};
      if(failMode==='delayed-open'){seen.late=q;return q;}
      queueMicrotask(()=>{
        if(failMode==='upgrade'){q.onupgradeneeded();return;}
        if(failMode==='blocked'){q.onblocked();return;}
        q.onsuccess();
      });return q;
    },
    deleteDatabase(){seen.writes++;throw Error('deletion before admission');}
  };
  const ctx={
    isSecureContext:secure,location:new URL(href),crypto:webcrypto,console:{log(){},error(){},info(){}},
    setTimeout(fn,ms){const t=setTimeout(fn,ms);t.unref();return t;},clearTimeout,
    addEventListener(n,f){if(!events.has(n))events.set(n,new Set());events.get(n).add(f);},
    removeEventListener(n,f){events.get(n)?.delete(f);},
    navigator:{serviceWorker:{controller:worker?{}:null},locks:methods?{
      async request(name,opts,cb){
        assert.equal(name,own.name);assert.equal(opts.mode,'exclusive');assert.equal(opts.ifAvailable,true);seen.locks++;
        const lock=shared?.locked?null:offered;
        if(lock&&shared)shared.locked=true;
        seen.lock=lock;
        try{return await cb(lock);}finally{
          if(lock&&shared)shared.locked=false;
          seen.lock=null;seen.releases++;
        }
      }
    }:undefined}
  };
  // Dynamic script is the only game JS fetch. No real request is made.
  ctx.document={URL:href,baseURI,getElementById:id=>nodes.get(id),
    createElement:t=>t==='script'?{remove(){}}:new Element(t),
    createTextNode:text=>({text}),head:{appendChild(tag){
      seen.engineJS++;assert.ok(seen.lock);assert.equal(tag.src,A+'/index.js');assert.match(tag.integrity,/^sha256-/);
      if(scriptFailure){queueMicrotask(()=>tag.onerror?.());return;}
      ctx.Engine=class {
        static getMissingFeatures(q){assert.equal(q.threads,false);return missingFeatures?['synthetic feature']:[];}
        constructor(config){assert.deepEqual(Array.from(config.persistentPaths),['/userfs']);this.c=config;}
        async init(exe){assert.equal(exe,'index');assert.ok(seen.lock);seen.wasm++;if(badMount)this.c.onPrint('IndexedDB not available: fixture');}
        async startGame(config){
          seen.pck++;assert.ok(seen.lock);
          const ticket=this.c.args[1].split('=')[1];
          const g=ctx.SanbitProfileBootV1.claim(ticket,'sanbit-profile-4.6.1-v1');
          assert.equal(g.kind(),'owner');assert.ok(g.ready());seen.grant=g;
          seen.onExit=config.onExit;seen.starts++;
        }
      };
      queueMicrotask(()=>tag.onload?.());
    }}};
  Object.defineProperty(ctx,'indexedDB',{get(){seen.idbTouches=(seen.idbTouches??0)+1;return factory;}});
  // New URL uses a real URL object; simulate a browser-attributed origin if requested.
  if(ctx.location.origin!==locationOrigin)Object.defineProperty(ctx.location,'origin',{value:locationOrigin});
  ctx.window=ctx;ctx.self=ctx;ctx.top=frame?{}:ctx;
  const src=html.slice(html.indexOf('<script>')+8,html.indexOf('</script>'));
  vm.runInNewContext(src,ctx,{filename:'generated-isolated-stock-index.js',timeout:1000});
  const actionNode=nodes.get('separate-origin-actions');
  return {seen,ctx,status:()=>nodes.get('separate-origin-status').textContent,
    code:()=>nodes.get('separate-origin-entry')['data-block-code']??null,buttons:()=>actionNode.children.map(n=>n.textContent),
    click(label,isTrusted=true){const btn=actionNode.children.find(x=>x.textContent===label);assert.ok(btn,'no actual fixture button: '+label);btn.listeners.click({isTrusted});},
    emit(name,n={}){for(const f of [...(events.get(name)??[])])f(n);}
  };
}

function memoryFs(F,builderURL){
  let next=1,clock=1,outputs=0;
  const fs=new Map(), descriptors=new Map();
  const uid=BigInt(process.geteuid()), root='/qa-owner', stock=root+'/stock-unmodified';
  const templ=fileURLToPath(new URL('./SaveSession.html',builderURL)), preset=fileURLToPath(new URL('../export_presets.cfg',builderURL));
  function put(p,kind,b=Buffer.alloc(0)){
    fs.set(p,{data:Buffer.from(b),kind,ino:BigInt(next++),tick:BigInt(clock++)});
  }
  function node(p){if(!fs.has(p))throw Error('missing synthetic node');return fs.get(p);}
  function st(f){
    return {dev:1n,ino:f.ino,mode:f.kind==='dir'?0o40700n:0o100600n,uid,nlink:f.kind==='dir'?2n:1n,
      size:BigInt(f.data.length),mtimeNs:f.tick,ctimeNs:f.tick,isDirectory:()=>f.kind==='dir',isFile:()=>f.kind==='file'};
  }
  put(root,'dir');put(stock,'dir');
  put(templ,'file',F.stockShell);put(preset,'file',F.presetText);
  for(const [n,b] of Object.entries(F.bodies))put(stock+'/'+n,'file',b);
  put(stock+'/index.html','file',F.stockHtml);
  const io={
    lstatSync:p=>st(node(p)),realpathSync:{native:p=>p},
    readdirSync:p=>[...fs.keys()].filter(k=>k!==p&&path.dirname(k)===p).map(k=>path.basename(k)),
    openSync(p,flags){
      if(flags&constants.O_CREAT){assert.ok(!fs.has(p),'must create files exclusively');put(p,'file');}
      const fd=next++;descriptors.set(fd,node(p));return fd;
    },
    fstatSync:fd=>st(descriptors.get(fd)),
    closeSync:fd=>descriptors.delete(fd),
    readSync(fd,b,offset,length,position){return descriptors.get(fd).data.copy(b,offset,position,Math.min(position+length,descriptors.get(fd).data.length));},
    writeSync(fd,b,offset,length,position){const f=descriptors.get(fd);
      const newSize=position+length;
      if(f.data.length<newSize)f.data=Buffer.concat([f.data,Buffer.alloc(newSize-f.data.length)]);
      b.copy(f.data,position,offset,offset+length);f.tick=BigInt(clock++);return length;
    },
    mkdtempSync(prefix){const p=prefix+'SYNTH'+(++outputs);put(p,'dir');return p;},
    writeFileSync(p,b,o){assert.equal(o.flag,'wx');assert.ok(!fs.has(p));put(p,'file',b);},
    unlinkSync:p=>fs.delete(p),rmdirSync:p=>fs.delete(p)
  };
  return {io,fs,stock,root,put,result:()=>outputs};
}
function stopWithNoStart(m){
  assert.equal(m.seen.engineJS,0);assert.equal(m.seen.writes,0);assert.equal(m.seen.wasm,0);assert.equal(m.seen.starts,0);
  assert.deepEqual(m.buttons(),[]);
}

// Names from pinned Godot 4.6.1 GLES3 shader SCsubs plus its Python title-case builder.
const shaderNames=['canvas','feed','scene','sky','canvas_occlusion','canvas_sdf','particles','particles_copy',
  'skeleton','copy','cubemap_filter','glow','post'].map(n=>
    n.split('_').map(word=>word[0].toUpperCase()+word.slice(1)).join('')+'ShaderGLES3');
const shaderCache=root+'/shader_cache';
const catchLog=root+'/reservoir_demo_v1.catch-log-v1.json';
const six=[v1,v1+'.bak',v2,v2+'.bak',catchLog,catchLog+'.bak'];
const hashDir='0123456789abcdef'.repeat(4);
function sixWithCache(){
  const saveRows=six.map((key,i)=>[key,{...file(),contents:new Uint8Array(Buffer.from(JSON.stringify({synthetic:i+1})))}]);
  const cacheRows=[[shaderCache,dir()],...shaderNames.flatMap(n=>[
    [shaderCache+'/'+n,dir()],[shaderCache+'/'+n+'/'+hashDir,dir()]
  ])];
  return items([...saveRows,...cacheRows].sort(([a],[b])=>a<b?-1:a>b?1:0));
}

/* Also callable against the sealed preimage to prove the old false rejection, no device. */
export async function probeShaderCacheReopen(B,stockShell,presetText){
  const F=fixture(B,stockShell,presetText),data=sixWithCache();
  const identities=()=>six.map(k=>B.sha(data.get(k).contents));
  const before=identities();
  const m=mockPage(F.html(),{data,delayTransaction:true});
  await until(()=>m.seen.finishTx||m.seen.releases===1);
  assert.equal(m.seen.engineJS,0);assert.equal(m.seen.writes,0);
  if(m.seen.finishTx)m.seen.finishTx();
  await until(()=>m.seen.starts===1||m.seen.releases===1);
  const counts={started:m.seen.starts,engineJS:m.seen.engineJS,readonly:m.seen.tx,
    opens:m.seen.opens,writes:m.seen.writes,sameSix:before.length===6&&
      before.every((digest,i)=>digest===identities()[i]),code:m.code()};
  if(m.seen.onExit){m.seen.onExit(0);await until(()=>m.seen.releases===1);}
  return counts;
}

// Reconstruct the other reviewed fixture only in the test. Both whole-file
// hashes must match authoritative bytes; keep all earlier scenarios on old.
function presetPair(B,checked){
  const historicalHash='3269555596e0003c71914260fd8ced74a72aa1509e82783b424624eedb6832b7';
  const mountainHash='672ff2f8a994368e36ef4ef260564e8ceaa5e319e4935bcd7d9975a93dbbba7e';
  const oldFilter='exclude_filter="tools/*,tests/*,assets/library/*,assets/photoreal/*,maps/photoreal/*,CrownLit*,Gallery*"';
  const newFilter=oldFilter.replace('maps/photoreal/*,','maps/photoreal/*,maps/Mountain.gdshader,');
  const sourceHash=B.sha(checked);
  assert.ok(sourceHash===historicalHash||sourceHash===mountainHash,'unreviewed preset fixture');
  const latest=sourceHash===mountainHash,lines=checked.split('\n');
  for(const i of [6,25,45]){
    assert.equal(lines[i],latest?newFilter:oldFilter);
    lines[i]=latest?oldFilter:newFilter;
  }
  const pair=latest?[lines.join('\n'),checked]:[checked,lines.join('\n')];
  assert.equal(B.sha(pair[0]),historicalHash);
  assert.equal(B.sha(pair[1]),mountainHash);
  return pair;
}

export function installSeparateOriginTests(B,stockShell,presetText,builderURL,independentlyCheckedCurrent=null){
  const [historical,mountainExcluded]=presetPair(B,presetText);
  if(independentlyCheckedCurrent!==null)assert.equal(mountainExcluded,independentlyCheckedCurrent);
  const F=fixture(B,stockShell,historical);
  test('origin pair: actual tuple, canonical production HTTPS or numeric-loopback QA only',()=>{
    assert.deepEqual(Array.from(B.deploymentPair(A,L)),[A,L]);
    assert.deepEqual(Array.from(B.deploymentPair('http://127.0.0.1:18746','http://127.0.0.1:18745')),
      ['http://127.0.0.1:18746','http://127.0.0.1:18745']);
    for(const p of [[A,A],[A,L+'/previous'],[A+'/',L],[A+'/not-root',L],[A+':443',L],
      ['https://DEDICATED.example.test',L],['http://dedicated.example.test',L],['http://127.1:18746',L],
      ['http://localhost:18746',L],['https://dedicated.example.test.',L],[A+'?v=1',L]])assert.throws(()=>B.deploymentPair(...p));
  });
  test('exact stock shell and preset pin; reject placeholder replacement, unsafe config and Points shell',()=>{
    const h=F.html();
    assert.ok(h.includes('이 주소에서는 이전 주소의 기록을 볼 수 없고 옮기지 않습니다.'));
    assert.doesNotMatch(h,/<script src=|href="index\.|src="index\./);
    for(const x of [{stockShell:stockShell+' '},{presetText:presetText+' '},
      {stockHtml:F.stockHtml.replace('</head>','<script src="test.js"></script></head>')},
      {stockHtml:F.stockHtml.replace('false;','true;')},{stockHtml:F.stockHtml.replace('Evening Angler','Other')},
      {stockHtml:F.stockHtml.replace('const CONFIG = {','const CONFIG = {"args":[],')},
      {stockHtml:F.render({args:['--sanbit_protected_points_v1']})},{stockHtml:F.render({serviceWorker:'index.js'})},
      {stockHtml:F.render({fileSizes:{'index.pck':12,'index.wasm':6}})}]){
      assert.throws(()=>F.html(x));
    }
  });
  test('rejects a stock-shaped export with only the Godot pool replaced by 8',()=>{
    const otherwiseStock=F.render({godotPoolSize:8});
    assert.equal(otherwiseStock.replace('"godotPoolSize":8','"godotPoolSize":4'),F.stockHtml);
    assert.doesNotThrow(()=>F.html());
    assert.throws(()=>F.html({stockHtml:otherwiseStock}),/exact unthreaded ordinary release export settings/);
  });
  test('both exact whole-preset revisions admit identical HTML; an unrelated one-field edit fails',()=>{
    const latest=independentlyCheckedCurrent??mountainExcluded;
    const prior=F.html();
    assert.equal(F.html({presetText:latest}),prior);
    for(const allowed of [historical,latest]){
      const unrelated=allowed.replace('html/canvas_resize_policy=2','html/canvas_resize_policy=1');
      assert.notEqual(unrelated,allowed);
      assert.throws(()=>F.html({presetText:unrelated}),/reviewed SaveSession\.html \/ export_presets\.cfg source bytes changed/);
    }
  });
  test('actual CLI logic: exclusively generate one guarded index, equal all asset bytes, and refuse alias/extra old bootstrap',()=>{
    const mk=()=>memoryFs(F,builderURL);
    const args=m=>['--stock-root',m.stock,'--output-parent',m.root,'--approved-origin',A,'--legacy-origin',L];
    const m=mk();let report;
    assert.equal(B.runCli(args(m),m.io,t=>report=JSON.parse(t),e=>assert.fail(e)),0);
    for(const [n,b] of Object.entries(F.bodies)){
      assert.deepEqual(m.fs.get(report.output+'/'+n).data,b);
      assert.equal(report.assets[n].sha256,B.sha(b));assert.deepEqual(m.fs.get(m.stock+'/'+n).data,b);
    }
    assert.equal(m.fs.get(m.stock+'/index.html').data.toString(),F.stockHtml);
    assert.equal(m.fs.get(report.output+'/index.html').data.toString(),F.html());
    assert.deepEqual(m.io.readdirSync(report.output).sort(),Array.from(B.MEMBERS));
    for(const variant of ['alias','alternate','bad-magic','bad-option']){
      const bad=mk();
      if(variant==='alias')bad.put(bad.stock+'/index.js','link','elsewhere');
      if(variant==='alternate')bad.put(bad.stock+'/old-bootstrap.html','file',F.stockHtml);
      if(variant==='bad-magic')bad.put(bad.stock+'/index.wasm','file',Buffer.alloc(F.bodies['index.wasm'].length));
      const call=variant==='bad-option'?[...args(bad),'--force','1']:args(bad);
      assert.equal(B.runCli(call,bad.io,()=>assert.fail('false package'),()=>{}),2);
      assert.equal(bad.io.readdirSync(bad.root).length,1);
    }
  });
  test('same-origin path aliases, legacy, locale aliases and embeds stop before storage, lock or game',()=>{
    for(const options of [{href:L+'/'},{href:A+'/index.html'},{href:A+'/child'},{href:A+'/#entry'},
      {href:A+'/?x=1'},{href:'https://alias.example.test/'},{href:'http://dedicated.example.test/'},
      {frame:true},{secure:false},{worker:true},{baseURI:A+'/else'}]){
      const m=mockPage(F.html(),options);
      stopWithNoStart(m);assert.equal(m.seen.locks,0);assert.equal(m.seen.idbTouches??0,0);
      assert.equal(m.ctx.SanbitProfileBootV1,undefined);
    }
  });
  test('fresh absence: two trusted actions, recheck under the original held Web Lock, stock owner boot once',async()=>{
    const m=mockPage(F.html(),{inventory:[]});
    await until(()=>m.buttons().length===1);
    assert.equal(m.seen.opens,0);assert.equal(m.seen.engineJS,0);assert.equal(m.seen.splash,0);assert.equal(m.seen.lists,1);
    m.click('새 기록 시작…',false);assert.equal(m.buttons().length,1);
    m.click('새 기록 시작…');assert.equal(m.seen.engineJS,0);
    m.click('이 주소에 새 기록 시작',false);assert.equal(m.seen.engineJS,0);
    m.click('이 주소에 새 기록 시작');await until(()=>m.seen.starts===1);
    assert.equal(m.seen.opens,0);assert.equal(m.seen.lists,2);assert.equal(m.seen.locks,1);assert.equal(m.seen.writes,0);
    assert.strictEqual(m.seen.lock,own);assert.equal(m.seen.splash,1);m.seen.onExit(0);
    await until(()=>m.seen.releases===1);
  });
  test('real scoped no-catch directory, v1/v2 saves and backups unlock only after full readonly completion',async()=>{
    for(const data of [items(),items([[v1,file()],[v1+'.bak',file()],[v2,file()],[v2+'.bak',file()]])]){
      const m=mockPage(F.html(),{data,delayTransaction:true});
      await until(()=>m.seen.finishTx);
      assert.equal(m.seen.engineJS,0);assert.deepEqual(m.buttons(),[]);assert.strictEqual(m.seen.lock,own);
      m.seen.finishTx();await until(()=>m.seen.starts===1);
      assert.equal(m.seen.opens,1);assert.equal(m.seen.tx,1);assert.equal(m.seen.writes,0);
      m.seen.onExit(0);await until(()=>m.seen.releases===1);
    }
  });
  test('empty unscoped DB is not a normal reopen; cancellation does not start or write',async()=>{
    const m=mockPage(F.html(),{data:new Map()});
    await until(()=>m.buttons().length===1);
    assert.equal(m.seen.engineJS,0);m.click('새 기록 시작…');m.click('취소');
    await until(()=>m.seen.releases===1);stopWithNoStart(m);
  });
  test('unavailable inventory, wrong imports, malformed metadata and orphan keys deny without alternate play',async()=>{
    for(const options of [
      {inventory:()=>{throw Error('IDB denied');}},{inventory:null},{inventory:[{name:'some-other-db',version:21}]},
      {inventory:[{name:'/userfs',version:22}]},{inventory:[{name:'/userfs',version:21},{name:'extra',version:1}]},
      {data:items([[v2+'.bak',file()]])},{data:items([[v1+'.tmp',file()]])},
      {data:items([[v1,{mode:33188,timestamp:'wrong',contents:new Uint8Array(0)}]])},
      {data:items([[root+'/sanbit_shop_v1-a.json',file()]])},
      {data:items([[root+'/alien.txt',file()]])},{data:items([[root+'/.escape',file()]])},{wrongStore:true}]){
      const m=mockPage(F.html(),options);
      await until(()=>m.seen.releases===1);stopWithNoStart(m);
    }
  });
  test('upgrade and late-open races abort creation or close late connections; original held lock exits safely',async()=>{
    for(const failMode of ['upgrade','blocked','delayed-open']){
      const m=mockPage(F.html(),{failMode});await until(()=>m.seen.opens===1);
      if(failMode==='delayed-open'){m.emit('pagehide');m.seen.late.onsuccess();}
      await until(()=>m.seen.releases===1);stopWithNoStart(m);
      assert.equal(m.seen.updatesAborted,failMode==='upgrade'?1:0);
      assert.equal(m.seen.dbCloses,failMode==='delayed-open'?1:0);
    }
  });
  test('second isolated tab or unavailable Web Lock never looks at storage or runs guest code',async()=>{
    const shared={locked:false}, first=mockPage(F.html(),{inventory:[],shared});
    await until(()=>first.buttons().length===1);
    const denied=mockPage(F.html(),{shared});await until(()=>denied.seen.releases===1);
    stopWithNoStart(denied);assert.equal(denied.seen.idbTouches??0,0);
    const unsupported=mockPage(F.html(),{methods:false});await tick();
    stopWithNoStart(unsupported);assert.equal(unsupported.seen.idbTouches??0,0);
    const wrong=mockPage(F.html(),{offered:{name:'wrong',mode:'exclusive'}});await until(()=>wrong.seen.releases===1);
    stopWithNoStart(wrong);assert.equal(wrong.seen.idbTouches??0,0);
    first.emit('pagehide');await until(()=>first.seen.releases===1);
  });
  test('storage change after fresh confirmation does not overwrite; pagehide stops deferred prior-profile boot',async()=>{
    const m=mockPage(F.html(),{inventory:n=>n===1?[]:[{name:'/userfs',version:21}]});
    await until(()=>m.buttons().length===1);m.click('새 기록 시작…');m.click('이 주소에 새 기록 시작');
    await until(()=>m.seen.releases===1);stopWithNoStart(m);assert.equal(m.seen.lists,2);
    const gone=mockPage(F.html(),{delayTransaction:true});
    await until(()=>gone.seen.finishTx);gone.emit('pagehide');gone.seen.finishTx();
    await until(()=>gone.seen.releases===1);stopWithNoStart(gone);assert.equal(gone.seen.txAborts,1);
  });
  test('existing stock mount diagnostic fails closed after authorized owner init; no PCK/main or guest fallback',async()=>{
    const m=mockPage(F.html(),{badMount:true});await until(()=>m.seen.wasm===1);await tick();
    assert.equal(m.seen.engineJS,1);assert.equal(m.seen.pck,0);assert.equal(m.seen.starts,0);
    assert.equal(m.seen.releases,0);assert.equal(m.seen.writes,0);
    assert.ok(m.ctx.SanbitProfileBootV1);
  });
  test('pinned WebGL directory tree and six saves reopen only after completed readonly scan',async()=>{
    // Check the same scoped cache and six save identities under both approved preset revisions.
    for(const approved of [historical,independentlyCheckedCurrent??mountainExcluded]){
      assert.deepEqual(await probeShaderCacheReopen(B,stockShell,approved),
        {started:1,engineJS:1,readonly:1,opens:1,writes:0,sameSix:true,code:null});
    }
  });
  test('shader-cache scope is directories only, with exact names, hash shape and ancestor evidence',async()=>{
    const type=shaderCache+'/SceneShaderGLES3',key=type+'/'+hashDir;
    for(const [update,expected] of [
      [rows=>rows.set(shaderCache,file()),'META'],
      [rows=>rows.set(type,file()),'META'],
      [rows=>rows.set(key,file()),'META'],
      [rows=>rows.set(key+'/'+hashDir+'.cache',file()),'KEY'],
      [rows=>rows.set(shaderCache+'/UnknownShaderGLES3',dir()),'KEY'],
      [rows=>rows.set(type+'/'+hashDir.toUpperCase(),dir()),'KEY'],
      [rows=>rows.set(type+'/'+hashDir.slice(1),dir()),'KEY'],
      [rows=>rows.delete(type),'LAYOUT'],
      [rows=>rows.delete(shaderCache),'LAYOUT'],
      [rows=>rows.delete(root),'LAYOUT'],
      [rows=>rows.delete(v1),'LAYOUT'],
      [rows=>rows.set(v1+'.tmp',file()),'STAGE'],
      [rows=>rows.set(root+'/not-owned.json',file()),'KEY']
    ]){
      const data=sixWithCache();update(data);
      const m=mockPage(F.html(),{data});
      await until(()=>m.seen.releases===1);stopWithNoStart(m);assert.equal(m.code(),expected);
    }
    // A real scoped project remains established with no catches.
    const onlyDirs=sixWithCache();for(const k of six)onlyDirs.delete(k);
    const emptyReopen=mockPage(F.html(),{data:onlyDirs});await until(()=>emptyReopen.seen.starts===1);
    assert.deepEqual(emptyReopen.buttons(),[]);emptyReopen.seen.onExit(0);
    await until(()=>emptyReopen.seen.releases===1);
  });
  test('finite local denial codes separate list, schema, scope, lock, script and feature failures',async()=>{
    for(const [opts,code,scriptRequests] of [
      [{methods:false},'LOCK',0],[{offered:null},'LOCK',0],[{href:L+'/'},'SCOPE',0],
      [{inventory:()=>{throw Error('PRIVATE_SENTINEL_URL');}},'LIST',0],
      [{inventory:[{name:'/userfs',version:22}]},'SCHEMA',0],
      [{failMode:'upgrade'},'SCHEMA',0],[{scriptFailure:true},'SCRIPT',1],[{missingFeatures:true},'FEATURE',1]
    ]){
      const m=mockPage(F.html(),opts);
      await until(()=>m.code()!==null);
      assert.equal(m.code(),code);assert.equal(m.seen.engineJS,scriptRequests);
      assert.equal(m.seen.wasm,0);assert.equal(m.seen.starts,0);assert.equal(m.seen.writes,0);
      assert.doesNotMatch(m.status(),/PRIVATE_SENTINEL_URL|\/userfs|Evening Angler|index\.js|https?:/);
      assert.match(m.status(),new RegExp('확인 코드: '+code));
    }
  });
}
if(import.meta.url.startsWith('file:')){
  const builderURL=new URL('../tools/separate_origin_export.mjs',import.meta.url);
  const B=await import(builderURL);
  installSeparateOriginTests(B,readFileSync(new URL('../tools/SaveSession.html',import.meta.url),'utf8'),
    readFileSync(new URL('../export_presets.cfg',import.meta.url),'utf8'),builderURL);
}
