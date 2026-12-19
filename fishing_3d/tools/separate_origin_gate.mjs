/* Serialized into the derivative index only, never loaded as a separate script. */
export function separateOriginGate(approved,legacy,integrity) {
  const $=id=>document.getElementById(id);
  const panel=$('separate-origin-entry'), summary=$('separate-origin-status'), actions=$('separate-origin-actions');
  const root=approved+'/';
  const DB='/userfs', VERSION=21, STORE='FILE_DATA';
  const app=DB+'/godot/app_userdata/Evening Angler';
  const v1=app+'/reservoir_demo_v1.json', v2=app+'/reservoir_demo_v1.collection-v2.json';
  const decor=app+'/aquarium_decor_v1.json', log=app+'/reservoir_demo_v1.catch-log-v1.json';
  const order=v1+'.aquarium-order-v1.json';
  const dirs=new Set([DB,DB+'/godot',DB+'/godot/app_userdata',app,app+'/logs']);
  const primaries=new Set([v1,v2,decor,log,order]);
  const backed=new Set([v1,v2,decor,log]);
  const cache=app+'/shader_cache';
  // Pinned Godot 4.6.1 GLES3 SCsubs/gles3_builders.py: Web persists these directories, not binary cache files.
  const cacheShaders=new Set([
    'CanvasShaderGLES3','FeedShaderGLES3','SceneShaderGLES3','SkyShaderGLES3',
    'CanvasOcclusionShaderGLES3','CanvasSdfShaderGLES3','ParticlesShaderGLES3',
    'ParticlesCopyShaderGLES3','SkeletonShaderGLES3','CopyShaderGLES3',
    'CubemapFilterShaderGLES3','GlowShaderGLES3','PostShaderGLES3'
  ]);
  const blockedCodes=new Set(['SCOPE','LOCK','LIST','SCHEMA','KEY','META','LAYOUT','STAGE','SCRIPT','FEATURE']);
  const stages=new Set([...Array.from(backed,p=>[p+'.tmp',p+'.bak.tmp']).flat(),decor+'.restore.tmp']);
  let hidden=false;
  const allowed=()=>{
    try{
      return !!(panel&&summary&&actions)&&!hidden&&window.isSecureContext===true&&
        window===window.top&&window===window.self&&approved!==legacy&&
        window.location.origin===approved&&window.location.href===root&&
        window.location.pathname==='/'&&window.location.search===''&&window.location.hash===''&&
        document.URL===root&&document.baseURI===root&&!navigator.serviceWorker?.controller;
    }catch(_){return false;}
  };
  const message=s=>{if(summary)summary.textContent=s;if(actions)actions.replaceChildren();};
  function stopped(reason='STAGE',busy=false){
    const code=blockedCodes.has(reason)?reason:'STAGE';
    // A fixed, local diagnostic only. Never expose a key, file, exception, origin or stored bytes.
    if(panel)panel.setAttribute('data-block-code',code);
    const text=code==='SCOPE'?'승인된 전용 주소의 첫 화면에서 직접 열어 주세요.':
      code==='LOCK'&&busy===true?'이 주소의 다른 탭에서 낚시를 실행 중이에요. 앞선 탭을 닫고 다시 열어 주세요.':
      code==='SCRIPT'||code==='FEATURE'?'낚시 게임을 시작하지 못했어요. 브라우저와 연결을 확인하고 다시 열어 주세요.':
      '이 주소의 저장 상태를 확인하지 못해 시작하지 않았어요. 주소와 브라우저 설정을 확인하고 다시 열어 주세요.';
    message(text+' [확인 코드: '+code+']');
  }
  function startScope(){
    if(!allowed()){
      stopped('SCOPE');
      return false;
    }
    window.addEventListener('pagehide',()=>{hidden=true;},{once:true});
    message('이 주소의 저장 상태를 확인하고 있어요.');
    return true;
  }
  function rule(key){
    if(typeof key!=='string'||key.length>200||/[\r\n%\\]/.test(key))return null;
    if(dirs.has(key))return {directory:true};
    if(key===cache)return {directory:true,paired:app};
    if(key.startsWith(cache+'/')){
      const [name,hash,...extra]=key.slice(cache.length+1).split('/');
      if(extra.length||!cacheShaders.has(name))return null;
      if(hash===undefined)return {directory:true,paired:cache};
      if(hash.length===64&&/^[0-9a-f]+$/.test(hash))return {directory:true,paired:cache+'/'+name};
      return null;
    }
    if(primaries.has(key))return {file:true};
    if(key.endsWith('.bak')&&backed.has(key.slice(0,-4)))return {file:true,paired:key.slice(0,-4)};
    if(key.startsWith(v1+'.corrupt-')&&/^[0-9a-f]{64}$/.test(key.slice(v1.length+9)))
      return {file:true,paired:v1};
    if(key.startsWith(app+'/logs/')&&/^godot(?:[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}\.[0-9]{2}\.[0-9]{2})?\.log$/.test(key.slice(app.length+6)))
      return {file:true,log:true};
    return null;
  }
  function knownStage(key){
    if(stages.has(key))return true;
    if(typeof key!=='string'||!key.startsWith(order+'.tmp-'))return false;
    const tail=key.slice(order.length+5);
    return tail.length===16&&/^[0-9a-f]+$/.test(tail);
  }
  function validValue(value,kind){
    if(!value||typeof value!=='object'||!Number.isInteger(value.mode)||value.mode<0||value.mode>65535||
      !Number.isFinite(Date.prototype.getTime.call(value.timestamp)))return false;
    if(kind.directory)return (value.mode&0xf000)===0x4000&&Object.keys(value).sort().join(',')==='mode,timestamp';
    if((value.mode&0xf000)!==0x8000||Object.keys(value).sort().join(',')!=='contents,mode,timestamp')return false;
    const tag=Object.prototype.toString.call(value.contents);
    return ArrayBuffer.isView(value.contents)&&(tag==='[object Uint8Array]'||tag==='[object Int8Array]')&&
      value.contents.byteLength<=32*1024*1024; // metadata only; no copies, decoding or logging
  }
  function probe(live,expectedStore) {
    return new Promise(resolve=>{
      let done=false,db=null,tx=null,complete=false,stage='LIST';
      const keys=new Map();
      const finish=status=>{
        if(done)return;
        done=true;
        window.clearTimeout(timer);window.removeEventListener('pagehide',canceled);
        if(tx&&!complete)try{tx.abort();}catch(_){}
        if(db)try{db.close();}catch(_){}
        resolve(status);
      };
      const canceled=()=>finish(stage);
      const timer=window.setTimeout(canceled,8000);
      window.addEventListener('pagehide',canceled,{once:true});
      void Promise.resolve().then(async()=>{
        if(!live()){finish('STAGE');return;}
        const idb=window.indexedDB;
        if(!idb||typeof idb.databases!=='function'){finish('LIST');return;}
        const list=await idb.databases();
        if(done||!live()){finish('STAGE');return;}
        if(!Array.isArray(list)){finish('LIST');return;}
        // The operator dedicates the whole origin, not only a path on it.
        if(list.length===0){finish('absent');return;}
        if(list.length!==1||list[0]?.name!==DB||list[0].version!==VERSION){finish('SCHEMA');return;}
        stage='SCHEMA';
        const read=idb.open(DB); // Existing version only in intent; abort an upgrade race below.
        read.onupgradeneeded=()=>{
          try{read.transaction.abort();}catch(_){}
          finish('SCHEMA');
        };
        read.onblocked=read.onerror=canceled;
        read.onsuccess=()=>{
          if(done||!live()){try{read.result.close();}catch(_){}finish('STAGE');return;}
          db=read.result;
          db.onversionchange=db.onclose=()=>finish('SCHEMA');
          try{
            tx=db.transaction(STORE,'readonly');
            tx.onabort=tx.onerror=()=>finish('STAGE');
            const store=tx.objectStore(STORE);
            if(tx.mode!=='readonly'||!expectedStore(db,store)){finish('SCHEMA');return;}
            stage='STAGE';
            let reachedEnd=false;
            tx.oncomplete=()=>{
              complete=true;
              if(!live()||!reachedEnd){finish('STAGE');return;}
              const hasCatch=keys.has(v1)||keys.has(v2);
              if((keys.has(app)&&(!keys.has(DB+'/godot')||!keys.has(DB+'/godot/app_userdata')))||
                (keys.has(app+'/logs')&&!keys.has(app))||
                (keys.has(DB+'/godot/app_userdata')&&!keys.has(DB+'/godot'))){finish('LAYOUT');return;}
              for(const [k,kind] of keys){
                if((kind.paired&&!keys.has(kind.paired))||((k===log||k===order)&&!hasCatch)||
                  (kind.file&&!keys.has(app))||(kind.log&&!keys.has(app+'/logs'))){
                  finish('LAYOUT');return;
                }
              }
              // A verified existing project directory can reopen even without a catch.
              // An empty/ancestor-only store has no project history witness and needs intent.
              finish(keys.has(app)?'existing':'unbound');
            };
            const scan=store.openKeyCursor();
            scan.onerror=canceled;
            scan.onsuccess=()=>{
              if(done||!live()){finish('STAGE');return;}
              try{
                const cur=scan.result;
                if(cur===null){reachedEnd=true;return;}
                const k=cur.key,kind=rule(k);
                if(!kind||cur.primaryKey!==k||keys.has(k)||keys.size>=96){
                  finish(!kind&&knownStage(k)?'STAGE':'KEY');return;
                }
                // Inspect only known entries on this origin, one cursor request at a time.
                const item=store.get(k);
                item.onerror=canceled;
                item.onsuccess=()=>{
                  if(done||!live()){finish('STAGE');return;}
                  try{
                    if(!validValue(item.result,kind)){finish('META');return;}
                  }catch(_){finish('META');return;}
                  keys.set(k,kind);
                  try{cur.continue();}catch(_){finish('STAGE');}
                };
              }catch(_){finish('STAGE');}
            };
          }catch(_){finish(stage);}
        };
      }).catch(canceled);
    });
  }
  function choice(live){
    return new Promise(resolve=>{
      let done=false;
      const finish=ok=>{
        if(done)return;
        done=true;
        window.removeEventListener('pagehide',cancel);
        actions.replaceChildren();
        resolve(ok);
      };
      const cancel=()=>finish(false);
      window.addEventListener('pagehide',cancel,{once:true});
      function button(label,choose) {
        const el=document.createElement('button');
        el.type='button';el.textContent=label;
        el.addEventListener('click',e=>{if(!e.isTrusted||done||!live()||!actions.contains(el))return;choose();});
        actions.appendChild(el);
      }
      message('이 주소에서 기존 기록을 확인하지 못했어요. 처음 방문한 것인지, 이 주소의 저장소가 지워진 것인지는 알 수 없어요.');
      button('새 기록 시작…',()=>{
        message('이전 기록을 찾는 대신 이 주소에 새 기록을 시작할까요? 다른 주소의 기록은 건드리지 않아요.');
        button('이 주소에 새 기록 시작',()=>finish(true));
        button('취소',cancel);
      });
    });
  }
  function loadEngine(live){
    return new Promise(resolve=>{
      let done=false;
      const script=document.createElement('script');
      const finish=ok=>{
        if(done)return;
        done=true;
        window.clearTimeout(timer);window.removeEventListener('pagehide',cancel);
        script.onload=script.onerror=null;
        if(!ok)script.remove();
        resolve(ok&&live());
      };
      const cancel=()=>finish(false);
      const timer=window.setTimeout(cancel,30000);
      window.addEventListener('pagehide',cancel,{once:true});
      script.src=root+'index.js';
      script.integrity=integrity;
      script.referrerPolicy='no-referrer';
      script.onload=()=>finish(true);script.onerror=cancel;
      if(!live()){finish(false);return;}
      try{document.head.appendChild(script);}catch(_){finish(false);}
    });
  }
  async function admit(stockAlive,expectedStore){
    const live=()=>allowed()&&stockAlive();
    if(!live()){stopped('STAGE');return false;}
    const first=await probe(live,expectedStore);
    if(!live()||!['absent','existing','unbound'].includes(first)){stopped(!live()?'STAGE':first);return false;}
    if(first!=='existing'){
      if(!await choice(live)||!live()){
        message('시작하지 않았어요. 다시 시도하려면 이 주소를 새로 열어 주세요.');
        return false;
      }
      const again=await probe(live,expectedStore);
      if(again!==first||!live()){stopped(live()&&blockedCodes.has(again)?again:'STAGE');return false;}
    }
    if(!live()){stopped('STAGE');return false;}
    message('낚시 게임을 불러오고 있어요.');
    if(!await loadEngine(live)||!live()){stopped(live()?'SCRIPT':'STAGE');return false;}
    return true;
  }
  function reveal(){
    const splash=$('status-splash');
    if(!allowed()||!splash)return false;
    splash.src=root+'index.png';
    panel.hidden=true;
    return true;
  }
  return Object.freeze({startScope,allowed,admit,reveal,stopped});
}
