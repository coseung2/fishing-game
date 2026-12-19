/* In-memory QA: actual assembled shell/real crypto, mock renderer/DB/lock/transport. */
import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as crypto from 'node:crypto';
import vm from 'node:vm';

export function installTests(lab, shellSource, presets, gateSource) {
  const {ORIGIN,LEGACY,ROUTE,CLAIM,MARKER,PROTOCOL,flat}=lab;
  const hash=x=>crypto.createHash('sha256').update(x).digest('hex');
  const signingKey=crypto.generateKeyPairSync('ed25519');
  const reservationKey=crypto.generateKeyPairSync('ed25519');
  const rawPub=k=>k.publicKey.export({type:'spki',format:'der'}).subarray(-32).toString('hex');
  const d=Object.freeze({
    marker:MARKER, origin:ORIGIN, legacy_origin:LEGACY, route:ROUTE,
    bundle_sha256:hash('SYNTHETIC body manifest'), provision_sha256:hash('SYNTHETIC unique reservation'),
    profile_sha256:hash('SYNTHETIC isolated owner profile'), socket_sha256:hash('SYNTHETIC checked socket'),
    engine_js_sha256:hash('SYNTHETIC not real js'),authority_public_raw:rawPub(signingKey),
    reservation_public_raw:rawPub(reservationKey)
  });
  const req=(kind,changes={})=>({
    method:kind==='claim'?'POST':'GET', host:'127.0.0.1:18746',
    origin:kind==='shell'?null:ORIGIN, site:kind==='shell'?'none':'same-origin',
    mode:kind==='shell'?'navigate':kind==='claim'?'same-origin':'cors',
    dest:kind==='shell'?'document':kind==='claim'?'empty':'script',
    target:kind==='shell'?ROUTE:kind==='claim'?CLAIM:'/lab/index.js',
    contentType:kind==='claim'?'application/json':null,
    connection:{listener_address:'127.0.0.1',peer_address:'127.0.0.1',listener_port:18746,
      socket_sha256:d.socket_sha256,owned_profile_sha256:d.profile_sha256,verified_by_launcher:true},
    ...changes
  });
  const newLedger=()=>new Set(); // synthetic test double only; not a real authority.
  const create=(ledger=newLedger(),extra={})=>lab.createGateway(d,{
    assetToken:()=>hash('SYNTHETIC short lifetime asset proof'),
    consumeVerifiedFreshReservation:async claim=>{
      if(ledger.has(claim.provision_sha256))return {status:'spent'};
      ledger.add(claim.provision_sha256);
      const receipt={status:'durably-consumed-verified-fresh-owner',
                     commitment_sha256:hash(flat(claim)),consumption_sha256:hash('SYNTHETIC consumption ACK')};
      return {...receipt,signature:crypto.sign(null,Buffer.from(flat(receipt)),reservationKey.privateKey).toString('hex')};
    },
    signCanonicalGrant:async payload=>crypto.sign(null,Buffer.from(payload),signingKey.privateKey).toString('hex'),
    ...extra
  });
  const page=lab.buildLabShell(shellSource,gateSource,d);
  const scriptStart=page.indexOf('<script>\n')+9;
  const scriptEnd=page.indexOf('</script>',scriptStart);
  const literal=page.slice(scriptStart,scriptEnd);
  const DOC=ORIGIN+ROUTE, now=Date.now;
  const pause=()=>new Promise(r=>setTimeout(r,2));
  const expect=async (fn)=>{
    for(let i=0;i<160;i++){if(fn())return;await pause();}
    assert.ok(fn(),'fixture did not reach expected bounded state');
  };
  function protectedLock() {
    return {holder:null,requests:0,options:[],
      async request(name, options, cb) {
        this.requests++; this.options.push([name,options.mode,options.ifAvailable]);
        if(this.holder!==null)return cb(null);
        const l=Object.freeze({name,mode:options.mode});
        this.holder=l;
        try{return await cb(l);}finally{this.holder=null;}
      }};
  }
  function browser(o={}) {
    const host=o.gateway||create(), locks=o.locks||protectedLock();
    const seen={claims:0,listed:0,open:0,writes:0,engineJS:0,construct:0,initializations:0,
      starts:0,markup:0,nonce:null,exit:null, mount:null, asset:null, clickReturn:null};
    class Element {
      style={}; hidden=false; disabled=false; events={}; content={cloneNode:()=>({})};
      addEventListener(name,fn){this.events[name]=fn;}
      removeAttribute(){} remove(){} set innerHTML(_){ }
    }
    const elements=new Map(['fresh-lab-start','fresh-lab-notice','fresh-lab-controls',
      'status','status-progress','status-notice','session-only'].map(k=>[k,new Element()]));
    const events={}, loc=new URL(o.url||DOC);
    const sandbox={
      Date, Uint8Array, TextEncoder,TextDecoder,AbortController, Request, Response,
      btoa:x=>Buffer.from(x,'binary').toString('base64'), console:{error(){},info(){},log(){}},
      isSecureContext:o.secure??true, location:loc,crypto:crypto.webcrypto,
      setTimeout(fn,ms){const id=setTimeout(fn,ms);id.unref();return id;},clearTimeout,
      indexedDB:o.listMissing?{open(){seen.open++;throw Error('forbidden open');}}:{
        async databases(){seen.listed++;if(o.listFail)throw Error('unknown');return o.list??[];},
        open(){seen.open++;throw Error('forbidden open');},
        deleteDatabase(){seen.writes++;throw Error('forbidden deletion');}
      },
      localStorage:{setItem(){seen.writes++;throw Error('forbidden write');}},
      navigator:{locks,serviceWorker:{controller:o.sw??null}},
      addEventListener(name,fn){events[name]=fn;},
      fetch:async (url,opt)=>{
        seen.claims++;
        assert.equal(url,ORIGIN+CLAIM);
        assert.equal(opt.credentials,'omit');assert.equal(opt.redirect,'error');
        assert.equal(opt.referrerPolicy,'no-referrer');assert.equal(opt.mode,'same-origin');
        const q=JSON.parse(opt.body);
        seen.nonce=q.challenge;
        if(o.beforeResponse)await o.beforeResponse();
        let payload=await host.issue(req('claim'),opt.body);
        if(o.reverseSignature && payload){
          const bundle=JSON.parse(payload);
          bundle.signature='a'.repeat(128);
          payload=flat(bundle);
        }
        if(o.expiredOrWrongChallenge && payload) {
          const p=JSON.parse(JSON.parse(payload).payload);o.expiredOrWrongChallenge(p);
          const inner=flat(p);
          payload=flat({payload:inner,signature:crypto.sign(null,Buffer.from(inner),signingKey.privateKey).toString('hex')});
        }
        const response=new Response(payload||'{}',{status:payload?200:403,
                                                    headers:{'Content-Type':'application/json'}});
        Object.defineProperty(response,'url',{value:o.responseURL||url});
        return response;
      }
    };
    const doc={
      URL:o.docURL||loc.href,baseURI:o.baseURI||loc.href,
      querySelectorAll:()=>o.extraMarker?[1,2]:[1],
      querySelector:()=>({content:o.marker||MARKER}),
      getElementById:k=>elements.get(k),createElement:()=>new Element(),
      body:{appendChild(){seen.markup++;}},
      head:{appendChild(script){
        seen.engineJS++; seen.asset=script.src;
        assert.equal(script.crossOrigin,'anonymous');assert.equal(script.referrerPolicy,'no-referrer');
        assert.equal(script.integrity,'sha256-'+Buffer.from(d.engine_js_sha256,'hex').toString('base64'));
        const u=new URL(script.src);
        assert.equal(u.origin,ORIGIN);
        assert.equal(host.route(req('asset',{target:u.pathname})).action,'asset');
        sandbox.Engine=class EngineFake{
          static getMissingFeatures({threads}){assert.equal(threads,false);return [];}
          constructor(opts){seen.construct++;seen.mount=opts;this.opts=opts;}
          async init(exec){seen.initializations++;assert.equal(exec,seen.asset.slice(0,-3));}
          async startGame(opts){
            assert.equal(locks.holder?.mode,'exclusive');
            seen.starts++;
            seen.exit=opts.onExit;
            const token=this.opts.args[1].slice('sanbit-profile-grant='.length);
            const lease=sandbox.SanbitProfileBootV1.claim(token,'sanbit-profile-4.6.1-v1');
            assert.equal(lease.kind(),'owner');assert.ok(lease.isLive());assert.ok(lease.ready());
            assert.equal(sandbox.SanbitProfileBootV1.claim(token,'sanbit-profile-4.6.1-v1'),null);
            return undefined;
          }
        };
        queueMicrotask(()=>script.onload());
      }}
    };
    sandbox.document=doc;sandbox.window=sandbox;sandbox.self=sandbox;sandbox.top=o.framed?{}:sandbox;
    const compiled=literal.replace('$GODOT_CONFIG',JSON.stringify({
         executable:'index',fileSizes:{'index.pck':30,'index.wasm':20}
       })).replace('$GODOT_THREADS_ENABLED',o.threads?'true':'false');
    vm.runInNewContext(compiled,sandbox,{timeout:1100,filename:'generated-lab-inline.js'});
    return {seen,host,locks,events,doc,window:sandbox,
      notice:()=>elements.get('fresh-lab-notice').textContent,
      click(trusted=true){seen.clickReturn=elements.get('fresh-lab-start').events.click?.({isTrusted:trusted});}};
  }

  function noGame(page, listed=0) {
    assert.equal(page.seen.listed,listed);
    assert.equal(page.seen.engineJS,0);assert.equal(page.seen.markup,0);
    assert.equal(page.seen.open,0);assert.equal(page.seen.writes,0);
    assert.equal(page.seen.construct,0);assert.equal(page.seen.starts,0);
    assert.equal(page.window.SanbitProfileBootV1,undefined);
  }
  const settled=async b=>{if(b.seen.clickReturn) await b.seen.clickReturn;};
  test('exact original stock preserved and lab has one inline bootstrap',()=>{
    assert.ok(lab.appendLabPreset(presets).startsWith(presets));
    assert.match(lab.appendLabPreset(presets),/Web Protected Fresh Lab/);
    assert.match(lab.appendLabPreset(presets).slice(presets.length),/custom_features="sanbit_guarded_profile_v1"/);
    assert.doesNotMatch(lab.appendLabPreset(presets).slice(presets.length),/protected_points/);
    assert.throws(()=>lab.buildLabShell(shellSource+'\n',gateSource,d));
    assert.throws(()=>lab.buildLabShell(shellSource,gateSource+'\n',d));
    assert.throws(()=>lab.buildLabShell(shellSource,gateSource,{...d,origin:LEGACY}));
    assert.doesNotMatch(page,/<script[^>]+\bsrc=|<link[^>]+|<img[^>]+\bsrc\s*=/);
    assert.equal((page.match(/<script>/g)||[]).length,1);
    assert.doesNotMatch(page,/begin\('temporary'|location.reload|다른 주소로 이동/);
  });

  test('legacy/alias/wrong protocol/port/path/query/hash/frame/base/service-worker/threads denied before authority',async()=>{
    for(const o of [{url:LEGACY+ROUTE},{url:'http://localhost:18746'+ROUTE},
      {url:'http://127.0.0.1:18748'+ROUTE},{url:'https://127.0.0.1:18746'+ROUTE},
      {url:ORIGIN+'/index.html'},{url:ORIGIN+ROUTE+'/extra'},{url:DOC+'?grant=hack'},
      {url:DOC+'#grant'},{baseURI:ORIGIN+'/'},{docURL:ORIGIN+'/'},{framed:true},
      {secure:false},{marker:'wrong'},{sw:{}},{extraMarker:true},{threads:true}]) {
      const b=browser(o);b.click();await settled(b);
      noGame(b);assert.equal(b.seen.claims,0);assert.equal(b.locks.requests,0);
    }
  });

  test('positive is the real generated protected bootstrap with mocked Engine, owner and same lock',async()=>{
    const b=browser();b.click(false);noGame(b);assert.equal(b.seen.claims,0);
    b.click();await expect(()=>b.seen.starts===1);
    assert.equal(b.seen.claims,1);assert.equal(b.seen.listed,1);assert.equal(b.seen.engineJS,1);
    assert.equal(b.seen.markup,1);assert.equal(b.seen.open,0);assert.equal(b.seen.writes,0);
    assert.deepEqual(Array.from(b.seen.mount.persistentPaths),['/userfs']);
    assert.equal(b.seen.mount.mainPack,b.seen.asset.slice(0,-3)+'.pck');
    assert.deepEqual(b.locks.options,[['sanbit-reservoir:godot-userfs','exclusive',true]]);
    b.click();assert.equal(b.seen.claims,1);assert.ok(b.locks.holder);
    b.seen.exit(0);await settled(b);assert.equal(b.locks.holder,null);
  });

  test('second tab is blocked by the same explicit lock before trying its own authority or storage',async()=>{
    const locks=protectedLock();
    const first=browser({locks});first.click();await expect(()=>first.seen.starts===1);
    const second=browser({locks});second.click();await settled(second);
    noGame(second);assert.equal(second.seen.claims,0);
    assert.equal(locks.requests,2);assert.ok(locks.holder);
    first.seen.exit(0);await settled(first);
  });

  test('missing/unknown/malformed independent receipt or wrong key and shape fail before IDB',async()=>{
    for(const opts of [
      {consumeVerifiedFreshReservation:async()=>null},
      {consumeVerifiedFreshReservation:async()=>({status:'unknown'})},
      {consumeVerifiedFreshReservation:async q=>({status:'durably-consumed-verified-fresh-owner',
        commitment_sha256:hash(flat(q)),consumption_sha256:hash('untrusted fake'),
        signature:'a'.repeat(128)})},
      {signCanonicalGrant:async()=>'a'.repeat(128)}
    ]) {
      const b=browser({gateway:create(newLedger(),opts)});b.click();await settled(b);
      noGame(b);assert.equal(b.seen.claims,1);assert.equal(b.locks.holder,null);
    }
    assert.throws(()=>lab.createGateway(d,{}));
  });

  test('untrusted browser response alignment, origin and deadline fail before IDB',async()=>{
    for(const o of [{reverseSignature:true},{responseURL:LEGACY+CLAIM},
      {expiredOrWrongChallenge:p=>p.challenge=hash('replayed foreign nonce')},
      {expiredOrWrongChallenge:p=>p.socket_sha256=hash('foreign socket')},
      {expiredOrWrongChallenge:p=>{p.issued_ms=now()-100000;p.expires_ms=now()-90000;}}]) {
      const b=browser(o);b.click();await settled(b);noGame(b);assert.equal(b.seen.claims,1);
    }
  });

  test('existing origin state, absent capability and read-only failure deny without creation',async()=>{
    for(const [o,n] of [[{list:[{name:'/userfs',version:21}]},1],[{list:[{name:'ordinary history'}]},1],
      [{list:null,listFail:true},1],[{listMissing:true},0],[{list:{empty:true}},1]]) {
      const b=browser(o);b.click();await settled(b);noGame(b,n);
      assert.equal(b.seen.claims,1);b.click();assert.equal(b.seen.claims,1);
    }
  });

  test('fresh cannot replay after independent spent state and gateway restart',async()=>{
    const ledger=newLedger(), gateway=create(ledger);
    const first=browser({gateway});first.click();await expect(()=>first.seen.starts===1);
    first.seen.exit(0);await settled(first);
    const newProcess=create(ledger);
    const b=browser({gateway:newProcess});b.click();await settled(b);noGame(b);
    const path=new URL(first.seen.asset).pathname;
    assert.equal(newProcess.route(req('asset',{target:path})).action,'deny');
    assert.equal(ledger.size,1);
  });

  test('a static signed receipt cannot be replayed by a restarted gateway even with identical challenge',async()=>{
    const request=req('claim');
    const body=flat({protocol:PROTOCOL,challenge:hash('same nonce controlled replay'),
      marker:MARKER,provision_sha256:d.provision_sha256});
    let old;
    const first=create(newLedger(),{consumeVerifiedFreshReservation:async claim=>{
      const r={status:'durably-consumed-verified-fresh-owner',commitment_sha256:hash(flat(claim)),
        consumption_sha256:hash('original terminal receipt')};
      old={...r,signature:crypto.sign(null,Buffer.from(flat(r)),reservationKey.privateKey).toString('hex')};
      return old;
    }});
    assert.ok(await first.issue(request,body));
    assert.ok(old);
    const restart=create(newLedger(),{consumeVerifiedFreshReservation:async()=>old});
    assert.equal(await restart.issue(request,body),null);
  });

  test('direct, same-site legacy, alias or alternate boots/assets are not served',async()=>{
    const host=create();
    assert.equal(host.route(req('shell')).action,'shell');
    assert.equal(host.route(req('shell',{target:'/index.html'})).action,'deny');
    assert.equal(host.route(req('asset')).action,'deny');
    assert.equal(host.route(req('asset',{target:'/lab/session/'+hash('guess')+'/index.wasm'})).action,'deny');
    assert.equal(host.route(req('shell',{host:'localhost:18746'})).action,'deny');
    assert.equal(host.route(req('claim',{origin:LEGACY,site:'same-site'})).action,'deny');
    assert.equal(host.route(req('claim',{connection:{listener_address:'127.0.0.1'}})).action,'deny');
    const q=flat({protocol:PROTOCOL,challenge:hash('SYNTHETIC nonce'),marker:MARKER,
      provision_sha256:d.provision_sha256});
    const granted=await host.issue(req('claim'),q);
    assert.ok(granted);
    const prefix='/lab/session/'+JSON.parse(JSON.parse(granted).payload).asset_ticket+'/';
    assert.equal(host.route(req('asset',{target:prefix+'index.wasm',dest:'empty'})).action,'asset');
    for(const o of [{target:prefix+'index.html'},{target:prefix+'index.pck?grant=1'},
      {target:prefix+'../index.js'},{target:prefix+'index.js',mode:'navigate',site:'none'},
      {target:prefix+'index.js',origin:LEGACY,site:'same-site'},
      {target:prefix+'index.js',origin:LEGACY},{target:prefix+'index.js',host:'127.0.0.1:18745'}])
      assert.equal(host.route(req('asset',o)).action,'deny');
    assert.equal(await host.issue(req('claim'),q),null);
  });

  test('pagehide withdrawal before the authority reply prevents DOM boot or fresh-state read',async()=>{
    let release;
    const pending=new Promise(r=>{release=r;});
    const b=browser({beforeResponse:()=>pending});b.click();
    await expect(()=>b.seen.claims===1);
    b.events.pagehide({});release();await settled(b);
    noGame(b);assert.equal(b.locks.holder,null);
  });
}
