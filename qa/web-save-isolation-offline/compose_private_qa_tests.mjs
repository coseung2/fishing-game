/* Exact composed app checks. Real Ed25519 + SQLite RAM, no sockets or actual browser/storage. */
import assert from 'node:assert/strict';
import * as crypto from 'node:crypto';
import {test} from 'node:test';
import vm from 'node:vm';
import {Readable,Writable} from 'node:stream';

export function installCompositionTests(M,S,L,sources) {
  const sha=M.sha, canonical=M.canonical, ORIGIN=M.ORIGIN, HOME=ORIGIN+'/lab/index.html';
  const LEGACY=M.LEGACY, NOW=1770000000000, keylabel=x=>sha('SYNTHETIC qa packet '+x);
  const publicRaw=k=>k.publicKey.export({type:'spki',format:'der'}).subarray(-32).toString('hex');
  const signature=(k,p)=>crypto.sign(null,Buffer.from(p),k.privateKey).toString('hex');
  const envelope=(k,x)=>{const payload=canonical(x);return {payload,signature:signature(k,payload)};};
  const enc=new TextEncoder(), p1='/userfs/godot/app_userdata/Evening Angler/reservoir_demo_v1.json',
    p2='/userfs/godot/app_userdata/Evening Angler/reservoir_demo_v1.collection-v2.json';
  const record=s=>({timestamp:new Date(1234),mode:0o100600,contents:enc.encode(s)});
  const evidence=new Map([[p1,record('SYNTHETIC v1 primary')],[p1+'.bak',record('SYNTHETIC v1 backup')],
    [p2,record('SYNTHETIC v2 primary')],[p2+'.bak',record('SYNTHETIC old v2 backup')]]);
  const state=k=>({state:'present',bytes:evidence.get(k).contents.length,sha256:sha(evidence.get(k).contents)});
  const pause=()=>new Promise(r=>setTimeout(r,3));
  const until=async f=>{for(let i=0;i<200;i++){if(f())return;await pause();}assert.ok(f(),'bounded simulation not reached');};
  const templateSha='d80001711c07973b1fd3e88077ba99644e19db7c9e52627e16f38a2937879f809f94dbd8493936fb8204908bbc57a521d41173dce5208061fe4c99772490c541';
  const editorSha='a76fd0fe1d44a2dd6c065b6f7b434ad75f5593c07bda3d3017f8304f2d069acbcf0f39cb5d0976f0434b56e9ea852032ddbcbdb7e0ce1c75a47e1dacb6794bd7';

  function fixture() {
    const controller=crypto.generateKeyPairSync('ed25519'),root=crypto.generateKeyPairSync('ed25519'),
      issuer=crypto.generateKeyPairSync('ed25519'),gateway=crypto.generateKeyPairSync('ed25519');
    const toy=Object.fromEntries(M.ARTIFACTS.filter(k=>k!=='index.html').map(k=>[k,Buffer.from('SYNTHETIC '+k)]));
    const config={args:[],executable:'index',fileSizes:{'index.pck':toy['index.pck'].length,'index.wasm':toy['index.wasm'].length}};
    toy['index.html']=Buffer.from('SYNTHETIC control-only header\nconst CONFIG = '+JSON.stringify(config)+';\nconst THREADED_ENGINE = false;\n');
    const manifest={schema:'sanbit-private-stock-body-v2',commit:M.SOURCE,tree:M.TREE,engine:'4.6.1.stable.official.14d19694e',
      engine_archive_sha512:editorSha,templates_archive_sha512:templateSha,preset:'Web Protected',
      files:Object.fromEntries(Object.entries(toy).map(([n,b])=>[n,{bytes:b.length,sha256:sha(b)}]))};
    const manifestRaw=canonical(manifest), bodySha=sha(manifestRaw);
    const art=S.syntheticStockIndex(manifest,toy);
    const scope={owner_sha256:keylabel('owner'),profile_sha256:keylabel('persistent test-only profile'),
      provision_sha256:keylabel('single time synthetic reservation'),socket_sha256:keylabel('synthetic virtual socket')};
    const d={marker:'sanbit-owned-fresh-lab-v2@3d89d4ef34485a93629db671a68a7ca8e24e6d6c',origin:ORIGIN,
      legacy_origin:LEGACY,route:'/lab/index.html',bundle_sha256:bodySha,provision_sha256:scope.provision_sha256,
      profile_sha256:scope.profile_sha256,socket_sha256:scope.socket_sha256,engine_js_sha256:manifest.files['index.js'].sha256,
      authority_public_raw:publicRaw(gateway),reservation_public_raw:publicRaw(issuer)};
    const enrollment=envelope(root,{...d,owner_sha256:scope.owner_sha256,ledger_slot_sha256:keylabel('RAM'),
      schema:'sanbit-lab-enrollment-v2',stage:'verified-new-disposable-owner'});
    scope.scope_sha256=sha(enrollment.payload);
    const store=L.syntheticSQLiteMemoryForTests(publicRaw(root),enrollment,{now:()=>NOW,signReceipt:p=>signature(issuer,p)});
    const approval=(q,r,phase)=>{
      const mode=phase==='fresh'?'fresh-owner-only':'reopen-existing-owner';
      return envelope(root,{schema:'sanbit-lab-allowance-v2',mode,scope_sha256:scope.scope_sha256,
        owner_sha256:scope.owner_sha256,allowance_sha256:phase==='fresh'?keylabel('initial allowance'):keylabel('cold allowance'),
        request_sha256:sha(canonical(q)),checkpoint_seq:phase==='fresh'?0:q.checkpoint_seq,
        checkpoint_sha256:phase==='fresh'?null:q.checkpoint_sha256,expires_ms:NOW+25000});
    };
    const own=phase=>{
      const f=phase==='fresh';
      return {schema:'sanbit-owned-qa-launch-v2',lane:'SYNTHETIC_ONLY',phase,origin:ORIGIN,legacy_origin:LEGACY,
        route:'/lab/index.html',source:M.SOURCE,tree:M.TREE,bundle_sha256:bodySha,adapter_sha256:keylabel('not a real adapter'),
        ...scope, launcher_instance_sha256:keylabel(phase+' launcher'),context_sha256:keylabel(phase+' context'),
        process:{pid:f?881:891,instance_sha256:keylabel(phase+' PID birth'),started_us:f?100:400},
        previous:f?null:{context_sha256:keylabel('fresh context'),profile_sha256:scope.profile_sha256,
          process:{pid:881,instance_sha256:keylabel('fresh PID birth'),started_us:100},exited_us:310,
          exit_proof:'owned-process-handle-exit-observed',owned_tree_quiescent:true},
        runtime:{transport:'synthetic-only-no-socket',chromium_sandbox:true,service_workers:'block',
          websocket:'deny',no_preexisting_worker:true,exclusive_owned_profile:true},
        issued_ms:NOW-1,expires_ms:NOW+150000};
    };
    const c=envelope(root,{schema:'sanbit-lab-expected-current-v2',mode:'reopen-existing-owner',
      scope_sha256:scope.scope_sha256,owner_sha256:scope.owner_sha256,seq:1,previous_sha256:null,witnessed_ms:NOW-1,
      witness:'external-readonly-exact-current',transient_paths:'all-absent',files:{
        v1_primary:state(p1),v1_backup:state(p1+'.bak'),v2_primary:state(p2),v2_backup:state(p2+'.bak')
      }});
    return {store,manifest,art,toy,checkpoint:c,assemble:async(phase,change=()=>{})=>{
      const r=own(phase);
      change(r);
      const signedOwner=envelope(controller,r);
      return M.assemblePrivateQA({phase,lane:'SYNTHETIC_ONLY',
        pins:{manifest_sha256:bodySha,owned_receipt_sha256:sha(canonical(signedOwner)),
          launcher_public_raw:publicRaw(controller),owner_policy_raw:publicRaw(root),
          adapter_sha256:keylabel('not a real adapter')},ownerReceipt:signedOwner,
        clock:()=>NOW,manifestRaw,artifactIndex:art,sources,descriptor:d,
        checkpointEnvelope:phase==='fresh'?null:{...c,approved_sha256:sha(c.payload),allowance_sha256:keylabel('cold allowance')},
        hooks:{durableAuthority:store.api,getAllowance:approval,signGatewayGrant:p=>signature(gateway,p)}
      });
    }};
  }
  const req=(app,target,create={})=>({
    host:'127.0.0.1:18746',target,context_sha256:app.context_sha256,
    method:'GET',origin:ORIGIN,site:'same-origin',mode:'cors',dest:'script',
    connection:{listener_address:'127.0.0.1',listener_port:18746,peer_address:'127.0.0.1',
      socket_sha256:app.receipt.socket_sha256,owned_profile_sha256:app.receipt.profile_sha256,verified_by_launcher:true},
    contentType:'application/json',...create
  });
  async function html(app) {
    const decision=await app.syntheticDispatch(req(app,'/lab/index.html',{mode:'navigate',origin:null,site:'none',dest:'document'}));
    assert.equal(decision.status,200);
    return decision.body;
  }

  function mockBrowser(app, source, {badBackup=false,hold=false,rows0=evidence}={}) {
    const seen={lists:0,opens:0,tx:0,writes:0,starts:0,engineJS:0,gateCalls:[],lateClose:0,
      finish:null,onExit:null,lock:null};const location=new URL(HOME);
    const paths=new Map(rows0);
    if(badBackup)paths.delete(p2+'.bak');
    class Element {
      style={};hidden=false;disabled=false;events={};content={cloneNode:()=>({})};
      addEventListener(k,v){this.events[k]=v;}removeAttribute(){}remove(){}set innerHTML(s){assert.match(s,/canvas/);}
    }
    const nodes=new Map(['fresh-lab-start','fresh-lab-notice','fresh-lab-controls','status','status-progress',
      'status-notice','session-only'].map(k=>[k,new Element()]));
    const db={name:'/userfs',version:21,objectStoreNames:{length:1,contains:k=>k==='FILE_DATA'},
      close(){seen.lateClose++;},createObjectStore(){seen.writes++;throw Error('unexpected create');},
      transaction(name,mode){
        assert.equal(name,'FILE_DATA');assert.equal(mode,'readonly');seen.tx++;
        const queued=[];
        let aborted=false;
        const tx={mode,objectStore:()=>store,abort(){aborted=true;queueMicrotask(()=>tx.onabort?.());}};
        const store={name:'FILE_DATA',keyPath:null,autoIncrement:false,indexNames:{length:1,contains:k=>k==='timestamp'},
          index:()=>({keyPath:'timestamp',unique:false,multiEntry:false}),
          openCursor(path){const r={};queued.push([path,r]);return r;},
          put(){seen.writes++;throw Error('unexpected put');}};
        queueMicrotask(()=>{
          for(const [k,r] of queued){if(aborted)break;r.result=paths.has(k)?{key:k,primaryKey:k,value:paths.get(k)}:null;r.onsuccess?.();}
          if(!aborted){seen.finish=()=>{if(!aborted)tx.oncomplete?.();};if(!hold)seen.finish();}
        });
        return tx;
      }};
    class Clock extends Date { static now(){return NOW;} }
    const fake={
      Date:Clock,Uint8Array,TextEncoder,TextDecoder,AbortController,Response,
      location,isSecureContext:true,crypto:crypto.webcrypto, btoa:x=>Buffer.from(x,'binary').toString('base64'),
      console:{log(){},error(){},info(){}},setTimeout(fn,ms){const timer=setTimeout(fn,ms);timer.unref();return timer;},clearTimeout,addEventListener(){},
      navigator:{serviceWorker:{controller:null},locks:{async request(name,opt,cb){
        assert.equal(name,'sanbit-reservoir:godot-userfs');assert.equal(opt.mode,'exclusive');assert.ok(opt.ifAvailable);
        assert.equal(seen.lock,null);const same={name,mode:opt.mode};seen.lock=same;
        try{return await cb(same);}finally{seen.lock=null;}
      }}},
      indexedDB:{async databases(){seen.lists++;return app.phase==='fresh'?[]:[{name:'/userfs',version:21}];},
        open(name,version){seen.opens++;assert.equal(name,'/userfs');assert.equal(version,21);
          const x={result:db};queueMicrotask(()=>x.onsuccess());return x;},
        deleteDatabase(){seen.writes++;throw Error('unexpected delete');}},
      fetch:async (url,opt)=>{
        assert.equal(new URL(url).origin,ORIGIN);assert.equal(opt.credentials,'omit');assert.equal(opt.redirect,'error');
        const path=new URL(url).pathname;
        seen.gateCalls.push(path);
        const answer=await app.syntheticDispatch(req(app,path,{method:'POST',mode:'same-origin',dest:'empty'}),opt.body);
        const result=new Response(answer.status===204?null:answer.body,{status:answer.status,headers:{
          'Content-Type':answer.type,'Content-Length':String(Buffer.byteLength(answer.body||''))}});
        Object.defineProperty(result,'url',{value:url});return result;
      }
    };
    fake.window=fake;fake.top=fake;fake.self=fake;
    const tagContent=source.match(/<meta name="sanbit-owned-(?:fresh|cold)-lab" content="([^"]+)"/)[1];
    fake.document={URL:HOME,baseURI:HOME,getElementById:id=>nodes.get(id),querySelectorAll:()=>[0],
      querySelector:()=>({content:tagContent}),createElement:()=>new Element(),body:{appendChild(){}},
      head:{appendChild(script){
        seen.engineJS++;
        assert.match(script.integrity,/^sha256-/);assert.equal(script.referrerPolicy,'no-referrer');
        const path=new URL(script.src).pathname;
        void app.syntheticDispatch(req(app,path)).then(answer=>{
          assert.equal(answer.asset,'index.js');
          fake.Engine=class {
            static getMissingFeatures(){return [];}
            constructor(o){this.o=o;assert.deepEqual(Array.from(o.persistentPaths),['/userfs']);}
            async init(executable){
              for(const ext of ['wasm','pck']){
                const r=await app.syntheticDispatch(req(app,new URL(executable+'.'+ext).pathname,{dest:'empty'}));assert.equal(r.asset,'index.'+ext);
              }
            }
            async startGame(o){
              assert.ok(seen.lock);
              const opaque=this.o.args[1].split('=')[1], g=fake.SanbitProfileBootV1.claim(opaque,'sanbit-profile-4.6.1-v1');
              assert.equal(g.kind(),'owner');assert.ok(g.ready());
              seen.starts++;seen.onExit=o.onExit;
            }
          };
          script.onload();
        });
      }}
    };
    const inline=source.slice(source.indexOf('<script>\n')+9,source.indexOf('</script>'));
    vm.runInNewContext(inline,fake,{filename:'synthetic-private-opt-in-shell.js',timeout:1500});
    return {seen,click(trusted=true){return nodes.get('fresh-lab-start').events.click?.({isTrusted:trusted});}};
  }

  test('one assembled owner package: genuine issued fresh and cold flows, same reopened storage authority, no network',async()=>{
    const f=fixture();let active=[];
    try {
      const fresh=await f.assemble('fresh'), start=mockBrowser(fresh,await html(fresh));
      active.push(start);
      await start.click(false);assert.equal(start.seen.lists,0);
      const initial=start.click();await until(()=>start.seen.starts===1);
      assert.equal(start.seen.lists,1);assert.equal(start.seen.opens,0);assert.equal(start.seen.writes,0);
      start.seen.onExit(0);await initial;
      assert.equal(f.store.api.advance(f.checkpoint).seq,1);
      const cold=await f.assemble('cold'), next=mockBrowser(cold,await html(cold),{hold:true});
      active.push(next);
      next.click();await until(()=>next.seen.finish);
      assert.deepEqual(next.seen.gateCalls,['/lab/claim-existing-v2']);
      assert.equal(next.seen.engineJS,0);assert.equal(next.seen.starts,0);assert.ok(next.seen.lock);
      next.seen.finish();await until(()=>next.seen.starts===1);
      assert.deepEqual(next.seen.gateCalls,['/lab/claim-existing-v2','/lab/activate-existing-v2']);
      assert.equal(next.seen.writes,0);assert.equal(next.seen.tx,1);assert.ok(next.seen.lock);
      next.seen.onExit(0);await until(()=>next.seen.lock===null);
      const retry=await f.assemble('cold'), other=mockBrowser(retry,await html(retry));
      await other.click();await until(()=>other.seen.lock===null);
      assert.equal(other.seen.engineJS,0);assert.equal(other.seen.lists,0);
    }finally{for(const a of active)a.seen.onExit?.(0);f.store.close();f.art.close();}
  });

  test('denied wrong backup never activates cold asset capability or mounts, valid later route cannot replay',async()=>{
    const f=fixture();
    try{
      const fresh=await f.assemble('fresh'), start=mockBrowser(fresh,await html(fresh));
      const one=start.click();await until(()=>start.seen.starts===1);start.seen.onExit(0);await one;
      assert.ok(f.store.api.advance(f.checkpoint));
      const cold=await f.assemble('cold'), bad=mockBrowser(cold,await html(cold),{badBackup:true});
      bad.click();await until(()=>bad.seen.lists===1&&bad.seen.lock===null);
      assert.equal(bad.seen.engineJS,0);assert.deepEqual(bad.seen.gateCalls,['/lab/claim-existing-v2']);
      assert.equal((await cold.syntheticDispatch(req(cold,'/lab/session/'+keylabel('guess')+'/index.wasm',{dest:'empty'}))).status,403);
    }finally{f.store.close();f.art.close();}
  });

  test('real-lane path cannot elevate mock receipts; wrong live scope and missing previous exit deny before routing',async()=>{
    const f=fixture();
    try{
      const app=await f.assemble('fresh');
      await assert.rejects(M.bindOwnedPlaywright({app,adapterSource:'throw Error("must not execute")',routeSecret:keylabel('run secret')}));
      await assert.rejects(f.assemble('cold',r=>{r.previous.exit_proof='different PID only';}));
      await assert.rejects(f.assemble('cold',r=>{r.previous.owned_tree_quiescent=false;}));
      await assert.rejects(f.assemble('cold',r=>{r.previous.exited_us=r.process.started_us;}));
      await assert.rejects(f.assemble('fresh',r=>{r.runtime.service_workers='allow';}));
      await assert.rejects(f.assemble('fresh',r=>{r.runtime.websocket='allow';}));
      await assert.rejects(f.assemble('fresh',r=>{r.runtime.exclusive_owned_profile=false;}));
    }finally{f.store.close();f.art.close();}
  });

  test('HTTP raw checks reject missing/wrong/duplicate secret, alias, legacy, malformed bodies and raw assets',async()=>{
    const f=fixture(), secret=keylabel('local controller ephemeral secret');
    try{
      const app=await f.assemble('fresh');
      const handler=S.privateLoopbackHandler({dispatch:app.syntheticDispatch,receipt:app.receipt,secret,now:()=>NOW});
      async function ask({target='/lab/index.html',headers={},send=true,duplicate=false}={}){
        const h={'Host':'127.0.0.1:18746','Sec-Fetch-Site':'none','Sec-Fetch-Mode':'navigate',
          'Sec-Fetch-Dest':'document',...(send?{'X-Sanbit-Qa-Run':secret}:{}),...headers};
        const fake=Readable.from([]);fake.method='GET';fake.url=target;fake.rawHeaders=Object.entries(h).flat();
        if(duplicate)fake.rawHeaders.push('x-sanbit-qa-run',secret);
        fake.socket={localAddress:'127.0.0.1',localPort:18746,remoteAddress:'127.0.0.1'};fake.httpVersionMajor=1;
        const chunks=[];const response=new Writable({write(b,_e,done){chunks.push(Buffer.from(b));done();}});
        response.writeHead=(status,metadata)=>{response.statusCode=status;response.headers=metadata;response.headersSent=true;};
        await handler(fake,response);
        return [response.statusCode,Buffer.concat(chunks).toString(),response.headers];
      }
      for(const q of [{send:false},{headers:{'X-Sanbit-Qa-Run':keylabel('wrong')}},{duplicate:true},
        {headers:{Origin:LEGACY}},{headers:{Host:'localhost:18746'}},{headers:{'Content-Length':'99999'}},
        {target:'/lab/%69ndex.html'},{target:'/lab/abc/../index.html'},{target:'/index.html'},
        {target:'/lab/index.js'},{target:'/lab/index.html?test=1'}]){
        const [code,out]=await ask(q);assert.equal(code,403);assert.ok(!out.includes(secret));
      }
      const [good,body,header]=await ask();assert.equal(good,200);assert.ok(!body.includes(secret));
      assert.ok(body.includes('저장 격리 검수판'));assert.equal(header['Referrer-Policy'],'no-referrer');
    }finally{f.store.close();f.art.close();}
  });

  test('synthetic streamed book keeps exact limit, MIME, retained final integrity and no approved HTML body exposure',async()=>{
    const f=fixture();
    try{
      const chunks=[],r=new Writable({write(c,_e,cb){chunks.push(Buffer.from(c));cb();}});
      r.writeHead=(status,h)=>{r.headersSent=true;r.statusCode=status;r.headers=h;};
      await S.writeApprovedAsset({index:f.art,asset:'index.pck',type:'application/octet-stream'},r);
      assert.equal(r.statusCode,200);assert.equal(r.headers['Content-Length'],String(f.toy['index.pck'].length));
      assert.equal(sha(Buffer.concat(chunks)),sha(f.toy['index.pck']));
      await assert.rejects(S.writeApprovedAsset({index:f.art,asset:'index.html',type:'text/html'},r));
    }finally{f.store.close();f.art.close();}
  });
}
