/* Detached v2 existing-only pre-engine guard. No server, no writes, no fresh fallback. */
const ORIGIN='http://127.0.0.1:18746', LEGACY='http://127.0.0.1:18745', ROUTE='/lab/index.html';
const MARKER='sanbit-owned-fresh-lab-v2@3d89d4ef34485a93629db671a68a7ca8e24e6d6c';
const META='sanbit-owned-cold-lab';
const LOCK='sanbit-reservoir:godot-userfs', DB='/userfs', VERSION=21, STORE='FILE_DATA';
const ROOT='/userfs/godot/app_userdata/Evening Angler/';
const P1=ROOT+'reservoir_demo_v1.json', P2=ROOT+'reservoir_demo_v1.collection-v2.json';
const KEYS=Object.freeze({v1_primary:P1,v1_backup:P1+'.bak',v2_primary:P2,v2_backup:P2+'.bak'});
const TEMP=[P1+'.tmp',P1+'.bak.tmp',P2+'.tmp',P2+'.bak.tmp'];
const MODE='reopen-existing-owner', LIMIT=8*1024*1024;
const BINDINGS=['owner_sha256','scope_sha256','profile_sha256','socket_sha256','provision_sha256',
  'bundle_sha256','engine_js_sha256','authority_public_raw','issuer_public_raw','policy_public_raw',
  'launcher_instance_sha256','allowance_sha256','checkpoint_sha256'];
const shape=(x,keys)=>x&&typeof x==='object'&&!Array.isArray(x)&&Object.keys(x).length===keys.length&&
  keys.every(k=>Object.hasOwn(x,k));
const hex=(x,n=64)=>typeof x==='string'&&x.length===n&&/^[a-f0-9]+$/.test(x)&&!/^0+$/.test(x);
const whole=(n,min,max=Number.MAX_SAFE_INTEGER)=>Number.isSafeInteger(n)&&n>=min&&n<=max;
const assert=ok=>{if(!ok)throw new Error('cold owner held');};
const fromHex=x=>Uint8Array.from(x.match(/../g),v=>parseInt(v,16));
const toHex=x=>Array.from(x,v=>v.toString(16).padStart(2,'0')).join('');
const utf8=new TextEncoder();
const type=x=>Object.prototype.toString.call(x);
function ordered(x) {
  if(x===null||typeof x==='string'||typeof x==='boolean'||whole(x,0))return x;
  assert(x&&typeof x==='object'&&!Array.isArray(x));
  return Object.fromEntries(Object.keys(x).sort().map(k=>[k,ordered(x[k])]));
}
const canonical=x=>JSON.stringify(ordered(x));
async function digest(win,data) {
  const out=await win.crypto.subtle.digest('SHA-256',data);
  assert(type(out)==='[object ArrayBuffer]'&&out.byteLength===32);
  return toHex(new Uint8Array(out));
}
async function signature(win,key,body,sig) {
  assert(hex(sig,128));
  const k=await win.crypto.subtle.importKey('raw',fromHex(key),{name:'Ed25519'},false,['verify']);
  assert(await win.crypto.subtle.verify({name:'Ed25519'},k,fromHex(sig),utf8.encode(body)));
}
function validateFiles(files) {
  assert(shape(files,Object.keys(KEYS)));
  for(const x of Object.values(files)) {
    if(shape(x,['state'])&&x.state==='absent')continue;
    assert(shape(x,['state','sha256','bytes'])&&x.state==='present'&&whole(x.bytes,1,LIMIT)&&hex(x.sha256));
  }
  assert(files.v1_primary.state==='present'||files.v2_primary.state==='present');
  for(const stem of ['v1','v2'])assert(files[stem+'_backup'].state==='absent'||files[stem+'_primary'].state==='present');
}
function dataCopy(x) {
  assert(x&&typeof x==='object'&&Object.keys(x).sort().join(',')==='contents,mode,timestamp'&&
    whole(x.mode,0,65535)&&(x.mode&0xf000)===0x8000&&Number.isFinite(Date.prototype.getTime.call(x.timestamp))&&
    ArrayBuffer.isView(x.contents)&&['[object Int8Array]','[object Uint8Array]'].includes(type(x.contents))&&
    x.contents.byteLength<=LIMIT);
  return new Uint8Array(x.contents.buffer,x.contents.byteOffset,x.contents.byteLength).slice();
}
function rightSchema(db,store) {
  if(db.name!==DB||db.version!==VERSION||db.objectStoreNames.length!==1||!db.objectStoreNames.contains(STORE)||
    store.name!==STORE||store.keyPath!==null||store.autoIncrement!==false||
    store.indexNames.length!==1||!store.indexNames.contains('timestamp'))return false;
  const ix=store.index('timestamp');
  return ix.keyPath==='timestamp'&&ix.unique===false&&ix.multiEntry===false;
}

// Standalone existing-only snapshot. The caller must be inside the held stock
// owner lock and use an already verified external expected-current checkpoint.
function matchExisting(win,expected,active,signal) {
  return new Promise(resolve=>{
    let done=false, conn=null, tx=null, timer;
    const samples=new Map();
    const live=()=>!done&&!signal.aborted&&active();
    const finish=value=>{
      if(done)return;
      done=true;
      signal.removeEventListener('abort', stop);
      win.clearTimeout(timer);
      if(tx){try{tx.abort();}catch(_){} tx=null;}
      if(conn){try{conn.close();}catch(_){} conn=null;}
      samples.clear();
      resolve(value);
    };
    const stop=()=>finish(false);
    signal.addEventListener('abort',stop,{once:true});
    timer=win.setTimeout(stop,8000);
    async function afterCompletedRead() {
      try{
        assert(live()&&samples.size===Object.keys(KEYS).length+TEMP.length);
        for(const temp of TEMP)assert(samples.has(temp)&&samples.get(temp)===null);
        for(const [alias,absolute] of Object.entries(KEYS)) {
          assert(live()&&samples.has(absolute));
          const raw=samples.get(absolute), want=expected[alias];
          if(want.state==='absent'){assert(raw===null);continue;}
          assert(raw!==null&&raw.byteLength===want.bytes);
          const actual=await digest(win,raw);
          assert(live()&&actual===want.sha256);
        }
        finish(live());
      }catch(_){stop();}
    }
    function take(db) {
      if(!live()){db.close();stop();return;}
      conn=db;
      conn.onversionchange=stop;conn.onclose=stop;
      try{
        tx=conn.transaction(STORE,'readonly');
        assert(tx.mode==='readonly');
        const store=tx.objectStore(STORE);
        assert(rightSchema(conn,store));
        tx.onabort=stop;tx.onerror=stop;
        tx.oncomplete=()=>{tx=null;void afterCompletedRead();};
        for(const path of [...Object.values(KEYS),...TEMP]){
          const read=store.openCursor(path);
          read.onerror=stop;
          read.onsuccess=()=>{
            try{
              assert(live()&&!samples.has(path));
              const cur=read.result;
              if(cur===null){samples.set(path,null);return;}
              assert(cur&&cur.key===path&&cur.primaryKey===path);
              // An unexpected temporary/orphan key is denied even if unreadable.
              assert(!TEMP.includes(path));
              samples.set(path,dataCopy(cur.value));
            }catch(_){stop();}
          };
        }
      }catch(_){stop();}
    }
    void (async()=>{
      try{
        assert(live()&&typeof win.indexedDB?.databases==='function');
        const inventory=await win.indexedDB.databases();
        assert(live()&&Array.isArray(inventory)&&inventory.length===1&&
          inventory[0]?.name===DB&&inventory[0].version===VERSION);
        const request=win.indexedDB.open(DB,VERSION);
        request.onblocked=stop;request.onerror=stop;
        request.onupgradeneeded=()=>{
          // A known DB may disappear between inventory and open. Abort the
          // versionchange; do not create a store or publish a fresh file path.
          try{request.transaction.abort();}catch(_){}
          stop();
        };
        request.onsuccess=()=>{
          const db=request.result;
          if(!live()){db.close();stop();return;}
          take(db);
        };
      }catch(_){stop();}
    })();
  });
}

function environment(win,d) {
  const expected=ORIGIN+ROUTE;
  return win.top===win.self&&win.isSecureContext===true&&win.location.origin===ORIGIN&&
    win.location.href===expected&&win.document.URL===expected&&win.document.baseURI===expected&&
    !win.navigator.serviceWorker?.controller&&
    win.document.querySelectorAll('meta[name="'+META+'"]').length===1&&
    win.document.querySelector('meta[name="'+META+'"]')?.content===MARKER&&
    shape(d,['marker','origin','legacy_origin','route','checkpoint_seq',...BINDINGS])&&d.marker===MARKER&&
    d.origin===ORIGIN&&d.legacy_origin===LEGACY&&d.route===ROUTE&&whole(d.checkpoint_seq,1,1_000_000)&&
    BINDINGS.every(k=>hex(d[k]))&&new Set(BINDINGS.map(k=>d[k])).size===BINDINGS.length;
}
async function verifiedReceipt(win,d,q,reply,now) {
  // Snapshot all scalar fields before asynchronous Web Crypto checks.
  const r=reply&&typeof reply==="object"?Object.freeze({...reply}):reply;
  assert(shape(r,['status','mode','scope_sha256','owner_sha256','allowance_sha256','commitment_sha256',
    'consumption_sha256','checkpoint_seq','checkpoint_sha256','checkpoint_payload',
    'checkpoint_signature','expires_ms','signature'])&&
    r.status==='durably-consumed-matching-current-owner'&&r.mode===MODE&&
    ['scope_sha256','owner_sha256','allowance_sha256','checkpoint_seq','checkpoint_sha256'].every(k=>r[k]===d[k])&&
    hex(r.consumption_sha256)&&whole(r.expires_ms,now()+1,now()+60_000)&&
    typeof r.checkpoint_payload==='string'&&r.checkpoint_payload.length<=8192&&
    r.commitment_sha256===await digest(win,utf8.encode(canonical(q))));
  const {signature:sig,...payload}=r;
  await signature(win,d.issuer_public_raw,canonical(payload),sig);
  assert(await digest(win,utf8.encode(r.checkpoint_payload))===d.checkpoint_sha256);
  await signature(win,d.policy_public_raw,r.checkpoint_payload,r.checkpoint_signature);
  const c=JSON.parse(r.checkpoint_payload);
  assert(canonical(c)===r.checkpoint_payload&&shape(c,['schema','mode','scope_sha256','owner_sha256','seq',
    'previous_sha256','witnessed_ms','witness','transient_paths','files'])&&c.schema==='sanbit-lab-expected-current-v2'&&
    c.mode===MODE&&c.scope_sha256===d.scope_sha256&&c.owner_sha256===d.owner_sha256&&c.seq===d.checkpoint_seq&&
    (c.seq===1?c.previous_sha256===null:hex(c.previous_sha256))&&whole(c.witnessed_ms,1,now())&&
    c.witness==='external-readonly-exact-current'&&c.transient_paths==='all-absent');
  validateFiles(c.files);
  return {files:c.files,expires:r.expires_ms};
}

export function makeColdOwnerEntry({win,descriptor,requestSignedReopen,mountReviewedOwner,now=Date.now}) {
  // Descriptor comes from the reviewed template/authority binding, never from
  // URL data, browser storage or an issuer response. No network adapter here.
  const d=Object.freeze({...descriptor});
  assert(typeof requestSignedReopen==='function'&&typeof mountReviewedOwner==='function');
  let used=false;
  const aborted=new AbortController();
  win.addEventListener('pagehide',()=>aborted.abort(),{once:true});
  win.addEventListener('pageshow',e=>{if(e.persisted)aborted.abort();});
  const active=()=>!aborted.signal.aborted&&environment(win,d);
  return async event=>{
    if(!event?.isTrusted||used||!active())return 'denied';
    used=true;
    try{
      return await win.navigator.locks.request(LOCK,{mode:'exclusive',ifAvailable:true},async lock=>{
        assert(lock&&lock.name===LOCK&&lock.mode==='exclusive'&&active());
        const challenge=toHex(win.crypto.getRandomValues(new Uint8Array(32)));
        assert(hex(challenge));
        const q=Object.freeze({version:'sanbit-external-reopen-reservation-v2',challenge,
          ...Object.fromEntries(['launcher_instance_sha256','marker','origin','legacy_origin','route',
            'bundle_sha256','profile_sha256','socket_sha256','provision_sha256','engine_js_sha256','authority_public_raw',
            'owner_sha256','checkpoint_seq','checkpoint_sha256'].map(k=>[k,d[k]]))});
        let timer;
        const limited=new AbortController();
        const stop=()=>limited.abort();
        aborted.signal.addEventListener('abort',stop,{once:true});
        let grant;
        try{
          grant=await Promise.race([
            Promise.resolve().then(()=>{assert(active());return requestSignedReopen(q,limited.signal);})
              .then(x=>verifiedReceipt(win,d,q,x,now)),
            new Promise((_,reject)=>{timer=win.setTimeout(()=>{stop();reject(new Error('authority timeout'));},7000);})
          ]);
        }finally{win.clearTimeout(timer);aborted.signal.removeEventListener('abort',stop);}
        const owned=()=>active()&&now()<grant.expires;
        assert(owned()&&await matchExisting(win,grant.files,owned,aborted.signal)&&owned());
        // The already held lock is passed once; never call a stock wrapper
        // that re-acquires it. Partial mount failure keeps the lease until
        // real onExit or document destruction; no reload/fallback.
        await new Promise(release=>{
          try{mountReviewedOwner(lock,release,owned);}
          catch(_){} // the lease cannot be released while a partial boot may still exist
        });
        return 'owner-exited';
      });
    }catch(_){return 'denied';}
  };
}
