/* Portable offline v2.1 edition: stock-derived logic for synthetic tests only. */
import {createHash,createPublicKey,randomBytes,verify} from 'node:crypto';
import {validApprovedIndex,contentType} from './stock_stream.mjs';

export const ORIGIN='http://127.0.0.1:18746', LEGACY='http://127.0.0.1:18745', ROUTE='/lab/index.html';
export const SOURCE='1d08d0cb1fd7de627c54577fd77df3ae67113360', TREE='96169e614f50fb69cb447e44c487ad99035ab517';
const SUFFIX='@3d89d4ef34485a93629db671a68a7ca8e24e6d6c';
const V1='sanbit-owned-fresh-lab-v1'+SUFFIX,V2='sanbit-owned-fresh-lab-v2'+SUFFIX;
const HOST='127.0.0.1:18746', CLAIM='/lab/claim-v1', COLD='/lab/claim-existing-v2', ACT='/lab/activate-existing-v2';
const PIN={
  assembler:'9e069bab4b26371857d95c0e5b608bd79b9748402863b4ee6fcbe4f9be06ee92',
  fresh:'63473bab7004803cf0b26bde28c3c0c425457858ea75038e8697bd6af521f286',
  cold:'68f0552588fd814ca9f548d15675d5a1fbe73ac0ed9bbd560dbe4abef78ce77c',
  stock:'67a378b3e2964f523ebea66aaf2c6e8b3da7ab55014e8b08bc89f04dbc5f3801',
  presets:'3269555596e0003c71914260fd8ced74a72aa1509e82783b424624eedb6832b7'
};
export const ARTIFACTS=Object.freeze(['index.html','index.js','index.pck','index.wasm','index.png',
  'index.icon.png','index.apple-touch-icon.png','index.audio.worklet.js','index.audio.position.worklet.js']);
const ENGINE='4.6.1.stable.official.14d19694e';
const EDITOR='a76fd0fe1d44a2dd6c065b6f7b434ad75f5593c07bda3d3017f8304f2d069acbcf0f39cb5d0976f0434b56e9ea852032ddbcbdb7e0ce1c75a47e1dacb6794bd7';
const TEMPLATES='d80001711c07973b1fd3e88077ba99644e19db7c9e52627e16f38a2937879f809f94dbd8493936fb8204908bbc57a521d41173dce5208061fe4c99772490c541';
const ScopeKeys=['owner_sha256','profile_sha256','provision_sha256','socket_sha256','scope_sha256'];
const RKeys=['schema','lane','phase','origin','legacy_origin','route','source','tree','bundle_sha256','adapter_sha256',...ScopeKeys,
  'launcher_instance_sha256','context_sha256','process','previous','runtime','issued_ms','expires_ms'];
const HookKeys=['getAllowance','signGatewayGrant','durableAuthority'];
const InstallFlag=Symbol('verified-playwright-live-binding');
const htmlLimit=256*1024, jsonLimit=64*1024, assetLeaseMs=180000;
const dests=Object.freeze({
  'index.js':['script'],'index.wasm':['empty'],'index.pck':['empty'],
  'index.audio.worklet.js':['script','audioworklet'],'index.audio.position.worklet.js':['script','audioworklet']
});
const check=(ok,msg)=>{if(!ok)throw new Error(msg);};
const shape=(x,k)=>x&&typeof x==='object'&&!Array.isArray(x)&&Object.keys(x).length===k.length&&k.every(p=>Object.hasOwn(x,p));
const hex=(x,n=64)=>typeof x==='string'&&x.length===n&&/^[a-f0-9]+$/.test(x)&&!/^0+$/.test(x);
const int=(v,a=1,b=Number.MAX_SAFE_INTEGER)=>Number.isSafeInteger(v)&&a<=v&&v<=b;
export const sha=x=>createHash('sha256').update(x).digest('hex');
const flat=x=>JSON.stringify(Object.fromEntries(Object.keys(x).sort().map(k=>[k,x[k]])));
export const canonical=x=>JSON.stringify(sorted(x));
function sorted(x){
  if(x===null||typeof x==='string'||typeof x==='boolean'||int(x,0))return x;
  check(x&&typeof x==='object'&&!Array.isArray(x),'noncanonical QA value');
  return Object.fromEntries(Object.keys(x).sort().map(k=>[k,sorted(x[k])]));
}
const key=raw=>createPublicKey({type:'spki',format:'der',key:Buffer.concat([
  Buffer.from('302a300506032b6570032100','hex'),Buffer.from(raw,'hex')
])});
function freezeDeep(obj){if(obj&&typeof obj==='object'&&!Object.isFrozen(obj)){for(const v of Object.values(obj))freezeDeep(v);Object.freeze(obj);}return obj;}
const vSign=(raw,text,sig)=>hex(raw)&&hex(sig,128)&&verify(null,Buffer.from(text),key(raw),Buffer.from(sig,'hex'));
function trustedEnvelope(env,raw,digest=null) {
  check(shape(env,['payload','signature'])&&typeof env.payload==='string'&&Buffer.byteLength(env.payload)<=jsonLimit&&
    (!digest||sha(canonical(env))===digest)&&vSign(raw,env.payload,env.signature),'independent envelope rejected');
  const value=JSON.parse(env.payload);
  check(canonical(value)===env.payload,'noncanonical envelope');
  return value;
}
function editOnce(s,a,b){
  check(s.includes(a)&&s.indexOf(a)===s.lastIndexOf(a),'reviewed composition boundary missing');
  return s.replace(a,()=>b);
}
const js=x=>JSON.stringify(x).replaceAll('<','\\u003c').replaceAll('>','\\u003e');
const esm=async text=>import('data:text/javascript;base64,'+Buffer.from(text).toString('base64'));

export function stockBodyManifest(raw,pinnedSHA) {
  check(typeof raw==='string'&&Buffer.byteLength(raw)<=jsonLimit&&hex(pinnedSHA)&&sha(raw)===pinnedSHA,'unapproved stock manifest');
  const m=JSON.parse(raw);
  check(canonical(m)===raw&&shape(m,['schema','commit','tree','engine','engine_archive_sha512','templates_archive_sha512','preset','files'])&&
    m.schema==='sanbit-private-stock-body-v2'&&m.commit===SOURCE&&m.tree===TREE&&m.engine===ENGINE&&
    m.engine_archive_sha512===EDITOR&&m.templates_archive_sha512===TEMPLATES&&m.preset==='Web Protected'&&
    shape(m.files,ARTIFACTS),'wrong stock provenance');
  let total=0;
  for(const [name,e] of Object.entries(m.files)){
    check(shape(e,['bytes','sha256'])&&int(e.bytes,1,name==='index.html'?htmlLimit:1024*1024*1024)&&hex(e.sha256),'stock member contract');
    total+=e.bytes;
    Object.freeze(e);
  }
  check(total<=2*1024*1024*1024,'stock bundle over safety cap');
  Object.freeze(m.files);
  return Object.freeze(m);
}

function assertProcess(p) {return shape(p,['pid','instance_sha256','started_us'])&&
  int(p.pid,1,2**31-1)&&hex(p.instance_sha256)&&int(p.started_us);}
function validateOwnership({receipt,pins,manifest,phase,now,lane}) {
  check(shape(pins,['manifest_sha256','owned_receipt_sha256','launcher_public_raw','owner_policy_raw','adapter_sha256'])&&
    Object.values(pins).every(x=>hex(x))&&new Set(Object.values(pins)).size===Object.keys(pins).length,
    'missing external custody pins');
  const r=trustedEnvelope(receipt,pins.launcher_public_raw,pins.owned_receipt_sha256);
  check(shape(r,RKeys)&&r.schema==='sanbit-owned-qa-launch-v2'&&r.lane===lane&&r.phase===phase&&
    (phase==='fresh'||phase==='cold')&&r.origin===ORIGIN&&r.legacy_origin===LEGACY&&r.route===ROUTE&&
    r.source===SOURCE&&r.tree===TREE&&r.bundle_sha256===manifest&&r.adapter_sha256===pins.adapter_sha256&&
    [...ScopeKeys,'launcher_instance_sha256','context_sha256'].every(k=>hex(r[k]))&&assertProcess(r.process)&&
    int(r.issued_ms,1,now)&&int(r.expires_ms,now+1,now+900000),'wrong launch receipt bindings');
  check(shape(r.runtime,['transport','chromium_sandbox','service_workers','websocket','no_preexisting_worker',
      'exclusive_owned_profile'])&&r.runtime.chromium_sandbox===true&&r.runtime.service_workers==='block'&&
    r.runtime.websocket==='deny'&&r.runtime.no_preexisting_worker===true&&r.runtime.exclusive_owned_profile===true&&
    r.runtime.transport===(lane==='OWNER_VERIFIED_DISPOSABLE'?'exclusive-ipv4-loopback-stream':'synthetic-only-no-socket'),
    'unsupported browser/process closure');
  if(phase==='fresh')check(r.previous===null,'fresh may not be used on known prior state');
  else {
    const p=r.previous;
    check(shape(p,['process','context_sha256','profile_sha256','exited_us','exit_proof','owned_tree_quiescent'])&&
      assertProcess(p.process)&&p.profile_sha256===r.profile_sha256&&hex(p.context_sha256)&&p.context_sha256!==r.context_sha256&&
      p.process.pid!==r.process.pid&&p.process.instance_sha256!==r.process.instance_sha256&&
      int(p.exited_us,p.process.started_us+1,r.process.started_us-1)&&
      p.exit_proof==='owned-process-handle-exit-observed'&&p.owned_tree_quiescent===true,'no verified previous process exit');
  }
  return freezeDeep(r);
}
function optedCheckpoint(envelope,pins,r,clock) {
  if(r.phase==='fresh'){check(envelope===null,'fresh cannot carry known checkpoint');return null;}
  check(shape(envelope,['payload','signature','approved_sha256','allowance_sha256'])&&hex(envelope.approved_sha256)&&
    hex(envelope.allowance_sha256)&&sha(envelope.payload)===envelope.approved_sha256,'checkpoint pin absent');
  const c=trustedEnvelope({payload:envelope.payload,signature:envelope.signature},pins.owner_policy_raw);
  check(shape(c,['schema','mode','scope_sha256','owner_sha256','seq','previous_sha256','witnessed_ms',
    'witness','transient_paths','files'])&&c.schema==='sanbit-lab-expected-current-v2'&&c.mode==='reopen-existing-owner'&&
    c.scope_sha256===r.scope_sha256&&c.owner_sha256===r.owner_sha256&&int(c.seq,1,1000000)&&
    (c.seq===1?c.previous_sha256===null:hex(c.previous_sha256))&&int(c.witnessed_ms,1,clock)&&
    c.witness==='external-readonly-exact-current'&&c.transient_paths==='all-absent','wrong expected-current custody');
  check(shape(c.files,['v1_primary','v1_backup','v2_primary','v2_backup']),'wrong checkpoint files');
  for(const x of Object.values(c.files))check((shape(x,['state'])&&x.state==='absent')||
    (shape(x,['state','bytes','sha256'])&&x.state==='present'&&int(x.bytes,1,8*1024*1024)&&hex(x.sha256)),
    'unknown or malformed checkpoint state');
  check(c.files.v1_primary.state==='present'||c.files.v2_primary.state==='present','cannot cold-open empty');
  for(const v of ['v1','v2'])check(c.files[v+'_backup'].state==='absent'||c.files[v+'_primary'].state==='present','orphan backup');
  return {seq:c.seq,hash:envelope.approved_sha256,allowance:envelope.allowance_sha256,
    signed:{payload:envelope.payload,signature:envelope.signature}};
}
function extractConfig(stockHtml, manifest) {
  const rows=stockHtml.split(/\r?\n/), found=rows.filter(l=>l.startsWith('const CONFIG = '));
  check(found.length===1&&found[0].endsWith(';')&&
    rows.filter(l=>l==='const THREADED_ENGINE = false;').length===1,'not exact stock Web Protected config');
  const c=JSON.parse(found[0].slice('const CONFIG = '.length,-1));
  check(c.executable==='index'&&!c.serviceWorker&&Array.isArray(c.args)&&c.args.length===0&&
    shape(c.fileSizes,['index.pck','index.wasm'])&&Object.entries(c.fileSizes).every(([k,v])=>v===manifest.files[k].bytes),
    'stock preload/body size mismatch');
  return c;
}
async function derived(sources,d,phase,checkpoint,r,stock) {
  for(const [k,h] of Object.entries(PIN))check(typeof sources[k]==='string'&&sha(sources[k])===h,'sealed source mismatch '+k);
  const gate=editOnce(sources.fresh,V1,V2);
  let assembler=editOnce(sources.assembler,V1,V2);
  assembler=editOnce(assembler,PIN.fresh,sha(gate));
  const a=await esm(assembler);
  let html=a.buildLabShell(sources.stock,gate,d);
  if(phase==='cold'){
    const cold=editOnce(sources.cold,'export function makeColdOwnerEntry','function makeColdOwnerEntry');
    html=editOnce(html,gate,''); // Remove fresh dispatch entirely, no fallback.
    html=editOnce(html,'name="sanbit-owned-fresh-lab"','name="sanbit-owned-cold-lab"');
    html=editOnce(html,'전용 검수 시작','승인된 기록 이어가기');
    const target='wireFreshLab(Object.freeze('+js(a.sealDescriptor(d))+'), bootStock, Object.freeze({threads:labThreads, executable:rawConfig.executable, serviceWorker:rawConfig.serviceWorker, fileSizes:rawConfig.fileSizes}));';
    const coldDescriptor={...d,owner_sha256:r.owner_sha256,scope_sha256:r.scope_sha256,
      issuer_public_raw:d.reservation_public_raw,policy_public_raw:stock.policyPublic,
      launcher_instance_sha256:r.launcher_instance_sha256,allowance_sha256:checkpoint.allowance,
      checkpoint_seq:checkpoint.seq,checkpoint_sha256:checkpoint.hash};
    delete coldDescriptor.reservation_public_raw;
    html=editOnce(html,target,'(function(){\n'+cold+'\n'+coldBridge(js(coldDescriptor))+'\n}());');
  }
  html=editOnce(html,'$GODOT_CONFIG',js(stock.config));
  html=editOnce(html,'$GODOT_THREADS_ENABLED','false');
  html=editOnce(html,'$GODOT_PROJECT_NAME','산빛 저수지 · 비공개 검수');
  html=html.replaceAll('$GODOT_SPLASH_CLASSES','');
  html=editOnce(html,'$GODOT_SPLASH_COLOR','#000000');
  check(!/\$GODOT_[A-Z_]+/.test(html),'unbound Godot output token');
  return {a,html};
}

function coldBridge(literal) {
  return [
    'const frozen=Object.freeze('+literal+');',
    'const notice=document.getElementById("fresh-lab-notice");',
    'const button=document.getElementById("fresh-lab-start");',
    'let pending=null;',
    'async function call(path,body,signal){',
    '  const response=await window.fetch(ORIGIN+path,{method:"POST",credentials:"omit",mode:"same-origin",redirect:"error",cache:"no-store",referrerPolicy:"no-referrer",headers:{"Content-Type":"application/json"},body:canonical(body),signal});',
    '  assert(!response.redirected&&response.url===ORIGIN+path);return response;',
    '}',
    'const enter=makeColdOwnerEntry({win:window,descriptor:frozen,',
    'requestSignedReopen:async function(q,signal){',
    '  const result=await call("/lab/claim-existing-v2",q,signal);',
    '  assert(result.status===200&&result.headers.get("content-type")==="application/json");',
    '  const n=result.headers.get("content-length");assert(n&&/^\\d+$/.test(n)&&whole(Number(n),1,32768));',
    '  const raw=await result.text();assert(utf8.encode(raw).byteLength===Number(n));',
    '  const message=JSON.parse(raw);assert(shape(message,["payload","signature"])&&typeof message.payload==="string");',
    '  await signature(window,frozen.authority_public_raw,message.payload,message.signature);',
    '  const receipt=JSON.parse(message.payload);',
    '  assert(shape(receipt,["challenge","ticket","receipt","marker","scope_sha256"])&&receipt.challenge===q.challenge&&',
    '    receipt.marker===frozen.marker&&receipt.scope_sha256===frozen.scope_sha256&&hex(receipt.ticket));',
    '  pending=Object.freeze({challenge:q.challenge,ticket:receipt.ticket});return receipt.receipt;',
    '},mountReviewedOwner:function(lock,release,live){',
    '  void (async()=>{',
    '    assert(live()&&pending);const arm=await call("/lab/activate-existing-v2",pending);assert(arm.status===204&&live());',
    '    const asset=ORIGIN+"/lab/session/"+pending.ticket+"/index";',
    '    const script=document.createElement("script");script.src=asset+".js";script.crossOrigin="anonymous";',
    '    script.referrerPolicy="no-referrer";script.integrity="sha256-"+btoa(String.fromCharCode(...fromHex(frozen.engine_js_sha256)));',
    '    let timer;try{await Promise.race([new Promise((resolve,reject)=>{assert(live());script.onload=resolve;script.onerror=reject;document.head.appendChild(script);}),',
    '      new Promise((_,reject)=>{timer=window.setTimeout(reject,20000);})]);}finally{window.clearTimeout(timer);}',
    '    assert(live()&&typeof window.Engine==="function"&&!window.SanbitProfileBootV1);',
    '    const missing=window.Engine.getMissingFeatures({threads:false});assert(Array.isArray(missing)&&missing.length===0);',
    '    document.getElementById("fresh-lab-controls").hidden=true;',
    '    bootStock(asset,lock,release);',
    '  })().catch(()=>{notice.textContent="기존 기록을 안전하게 확인하지 못해 게임을 시작하지 않았어요.";});',
    '}});',
    'button.addEventListener("click",e=>{if(!e.isTrusted)return;button.disabled=true;',
    '  void enter(e).then(value=>{if(value==="denied")notice.textContent="기존 기록을 확인하지 못해 게임을 시작하지 않았어요.";});});'
  ].join('\n');
}
const fullBody=(status,type,body)=>({status,type,body});
const denied=()=>fullBody(403,'text/plain; charset=utf-8','Blocked');
const bytes=x=>Buffer.byteLength(x,'utf8');

export async function assemblePrivateQA(options) {
  const {phase,lane,pins,ownerReceipt,clock=Date.now,manifestRaw,artifactIndex,sources,checkpointEnvelope,hooks}=options;
  check(lane==='SYNTHETIC_ONLY'&&shape(hooks,HookKeys)&&
    typeof hooks.getAllowance==='function'&&typeof hooks.signGatewayGrant==='function','wrong QA lane/contracts');
  const manifest=stockBodyManifest(manifestRaw,pins.manifest_sha256);
  check(validApprovedIndex(artifactIndex,manifest,lane),'artifact bytes/index not approved');
  const r=validateOwnership({receipt:ownerReceipt,pins,manifest:pins.manifest_sha256,phase,now:clock(),lane});
  const cp=optedCheckpoint(checkpointEnvelope,pins,r,clock());
  check(hooks.durableAuthority?.scope_sha256===r.scope_sha256&&
    typeof hooks.durableAuthority[phase==='fresh'?'fresh':'reopen']==='function','wrong durable ledger scope');
  const {descriptor}=options;
  check(shape(descriptor,['marker','origin','legacy_origin','route','bundle_sha256','provision_sha256','profile_sha256',
    'socket_sha256','engine_js_sha256','authority_public_raw','reservation_public_raw'])&&
    ['authority_public_raw','reservation_public_raw'].every(k=>hex(descriptor[k])&&
      ![pins.owner_policy_raw,pins.launcher_public_raw].includes(descriptor[k]))&&
    descriptor.authority_public_raw!==descriptor.reservation_public_raw&&
    ['bundle_sha256','provision_sha256','profile_sha256','socket_sha256'].every(k=>descriptor[k]===r[k])&&
    descriptor.engine_js_sha256===manifest.files['index.js'].sha256&&descriptor.marker===V2&&
    descriptor.origin===ORIGIN&&descriptor.legacy_origin===LEGACY&&descriptor.route===ROUTE,'invalid owner build descriptor');
  const d=Object.freeze({...descriptor});
  const stockHtml=artifactIndex.stockHTML();
  check(typeof stockHtml==='string'&&bytes(stockHtml)===manifest.files['index.html'].bytes&&
    sha(stockHtml)===manifest.files['index.html'].sha256,'stock exported HTML bytes');
  const {a,html}=await derived(sources,d,phase,cp,r,{config:extractConfig(stockHtml,manifest),policyPublic:pins.owner_policy_raw});
  check(bytes(html)<=htmlLimit,'unexpected bounded private HTML size');
  let pending=null,coldAttempt=false;
  const fresh=a.createGateway(d,{
    now:clock,
    consumeVerifiedFreshReservation:async q=>{
      if(q.launcher_instance_sha256===undefined||phase!=='fresh')return null;
      // The reviewed launcher issues a policy-root-signed allowance for this
      // exact challenge in the externally signed owner/process scope.
      const allowance=await hooks.getAllowance(q,r,phase);
      return hooks.durableAuthority.fresh(q,allowance);
    },signCanonicalGrant:hooks.signGatewayGrant
  });
  async function coldIssue(raw,req) {
    if(coldAttempt||typeof raw!=='string'||bytes(raw)>4096)return denied();
    let q;
    try {q=JSON.parse(raw);if(canonical(q)!==raw||!hex(q.challenge)||q.launcher_instance_sha256!==r.launcher_instance_sha256||
      q.checkpoint_seq!==cp.seq||q.checkpoint_sha256!==cp.hash||q.owner_sha256!==r.owner_sha256)return denied();}
    catch(_){return denied();}
    coldAttempt=true;
    try{
      const allowance=await hooks.getAllowance(q,r,phase);
      const result=await hooks.durableAuthority.reopen(q,allowance);
      if(!result||result.allowance_sha256!==cp.allowance||result.checkpoint_payload!==cp.signed.payload||
         result.checkpoint_signature!==cp.signed.signature)return denied();
      const ticket=randomBytes(32).toString('hex');
      const payload=canonical({challenge:q.challenge,ticket,receipt:result,marker:V2,scope_sha256:r.scope_sha256});
      const signature=await hooks.signGatewayGrant(payload);
      if(!vSign(d.authority_public_raw,payload,signature)||clock()>=r.expires_ms||clock()>=result.expires_ms)return denied();
      pending={ticket,challenge:q.challenge,active:false,expires:result.expires_ms,assetsUntil:clock()+assetLeaseMs};
      return fullBody(200,'application/json',canonical({payload,signature}));
    }catch(_){return denied();}
  }
  let shellServed=false;
  async function dispatch(req,raw=null) {
    if(req.context_sha256!==r.context_sha256||req.host!==HOST||req.connection?.socket_sha256!==r.socket_sha256||
      req.connection?.owned_profile_sha256!==r.profile_sha256||req.connection?.verified_by_launcher!==true||
      req.connection?.peer_address!=='127.0.0.1'||req.connection?.listener_address!=='127.0.0.1'||
      req.connection?.listener_port!==18746||clock()>=r.expires_ms)return denied();
    if(req.method==='GET'&&req.target===ROUTE&&req.mode==='navigate'&&req.dest==='document'&&
      ['none','same-origin'].includes(req.site)&&(req.origin===null||req.origin===ORIGIN)){
      if(shellServed)return denied();
      shellServed=true;
      return fullBody(200,'text/html; charset=utf-8',html);
    }
    if(!shellServed)return denied();
    const post=req.method==='POST'&&req.origin===ORIGIN&&req.site==='same-origin'&&req.mode==='same-origin'&&
      req.dest==='empty'&&req.contentType==='application/json';
    if(phase==='fresh'&&post&&req.target===CLAIM){
      const answer=await fresh.issue(req,raw);
      return answer?fullBody(200,'application/json',answer):denied();
    }
    if(phase==='cold'&&post&&req.target===COLD)return coldIssue(raw,req);
    if(phase==='cold'&&post&&req.target===ACT){
      if(!pending||pending.active||clock()>=pending.expires||
        raw!==canonical({challenge:pending.challenge,ticket:pending.ticket}))return denied();
      // Only releases already granted capability after exact cooperative cold
      // client has completed its read-only guard. No state is minted here.
      pending.active=true;return fullBody(204,'text/plain; charset=utf-8','');
    }
    let leaf=null;
    if(phase==='fresh'){
      const plan=fresh.route(req);
      if(plan.action==='asset')leaf=plan.asset;
    }else if(pending?.active&&clock()<pending.assetsUntil&&req.method==='GET'&&req.site==='same-origin'&&
      ['cors','same-origin'].includes(req.mode)&&(req.origin===null||req.origin===ORIGIN)){
      const prefix='/lab/session/'+pending.ticket+'/';
      if(typeof req.target==='string'&&req.target.startsWith(prefix)){
        const k=req.target.slice(prefix.length);
        if(Object.hasOwn(dests,k)&&dests[k].includes(req.dest))leaf=k;
      }
    }
    return leaf?{status:200,type:contentType(leaf),asset:leaf,index:artifactIndex}:denied();
  }
  // The real HTTP handler must be created by the package with the one verified
  // activation object below. Synthetic dispatch cannot be promoted to live.
  return Object.freeze({phase,lane,html_sha256:sha(html),receipt_sha256:pins.owned_receipt_sha256,
    context_sha256:r.context_sha256,receipt:r,pins:Object.freeze({...pins}),
    syntheticDispatch:lane==='SYNTHETIC_ONLY'?dispatch:undefined,
    activate(cap){check(lane==='OWNER_VERIFIED_DISPOSABLE'&&cap===InstallFlag,'unverified live route');
      return dispatch;}});
}

export async function bindOwnedPlaywright({app,adapterSource,adapterOptions,routeSecret,clock=Date.now}) {
  check(app.lane==='OWNER_VERIFIED_DISPOSABLE'&&typeof adapterSource==='string'&&
    sha(adapterSource)===app.pins.adapter_sha256&&hex(routeSecret),'live adapter capability not approved');
  throw new Error('The portable offline suite cannot bind a live adapter');
}
