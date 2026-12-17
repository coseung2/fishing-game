// Execute precisely the protected shell inline source, never a second policy.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import test from 'node:test';

const load = name => readFileSync(new URL(name, import.meta.url),'utf8');
const lockName='sanbit-reservoir:godot-userfs';
const protocol='sanbit-profile-4.6.1-v1';
const nonce='a9'.repeat(16);
const oneTick=()=>new Promise(resolve=>setImmediate(resolve));
class EventTargetMini {
    constructor(){this.handlers=new Map()}
    addEventListener(name,callback,options){ 
        this.handlers.set(name,[...(this.handlers.get(name)||[]),{callback,once:!!options?.once}])
    }
    dispatch(name,event={}) {
        const handlers=(this.handlers.get(name)||[]).slice()
        for(const handler of handlers) {
            if(handler.once)this.handlers.set(name,this.handlers.get(name).filter(chosen=>chosen!==handler))
            handler.callback(event)
        }
    }
}
class Element extends EventTargetMini {
    constructor(text=''){super();this.style={};this.children=[];this.hidden=true;this.textContent=text}
    removeAttribute(name){delete this[name]}
    append(...values){this.children.push(...values)}
    appendChild(value){this.children.push(value)}
    replaceChildren(){this.children=[]}
}
function boot(opts={}){
    const events=[];const engines=[];const timers=new Map();
    let lockReleased=false, timer=0, reloads=0, requestCount=0, mountResolve;
    const doc=Object.fromEntries(['status','status-progress','status-notice','session-only'].map(x=>[x,new Element()]));
    const window=new EventTargetMini();
    const missing=opts.missing||[];
    window.location={reload(){reloads++}};
    window.setTimeout=(fn,ms)=>{++timer;timers.set(timer,{fn,ms});return timer};
    window.clearTimeout=n=>timers.delete(n);
    window.crypto={getRandomValues:out=>out.fill(0xa9)};
    window.indexedDB={databases:()=>{
        events.push('idb-list-only');
        if(opts.storageFailure) return Promise.reject(new Error('denied'));
        if(opts.delayedList) return new Promise(resolve=>{mountResolve=resolve});
        return Promise.resolve([]);
    }};
    const navigator={};
    if(!opts.unsupported)navigator.locks={request:async(key,options,cb)=>{
        events.push('lock-start');requestCount++;
        assert.equal(key,lockName);
        assert.equal(options.mode,'exclusive');
        assert.equal(options.ifAvailable,true);
        if(opts.deny) throw Object.assign(new Error('denied'),{name:opts.deny});
        if(opts.busy) {await cb(null);return}
        const p=cb({name:opts.wrongName?'wrong-lock':lockName,mode:opts.wrongMode?'shared':'exclusive'});
        await p; lockReleased=true; events.push('lock-released');
    }};
    class Engine {
        static getMissingFeatures(){return missing}
        constructor(config){engines.push(this);this.config=config;events.push('engine-new')}
        init(exe){
            events.push('engine-init:'+exe);
            if(opts.mountError)this.config.onPrint('IndexedDB not available: test');
            if(opts.hungInit)return new Promise(()=>{});
            return Promise.resolve();
        }
        startGame(io){this.io=io;events.push('game-start');return Promise.resolve()}
    }
    const text=load('../tools/SaveSession.html');
    const src=text.match(/<script>\n([\s\S]*?)<\/script>/)[1]
        .replace('$GODOT_CONFIG','({executable:"index"})')
        .replace('$GODOT_THREADS_ENABLED',opts.threaded?"true":"false");
    runInNewContext(src,{window,navigator,Engine,document:{
        getElementById:id=>doc[id],
        createElement:()=>new Element(),
        createTextNode:line=>new Element(line)
    },console:{log(){},info(){},error(){}}});
    return {window,events,engines,doc,timers,
        lockReleased:()=>lockReleased,reloads:()=>reloads,requestCount:()=>requestCount,
        resolveList:()=>mountResolve([]),
        button:text=>doc['status-notice'].children.find(x=>x.type==='button'&&x.textContent===text),
        claim:(token=nonce)=>window.SanbitProfileBootV1.claim(token,protocol),
    }
}
const settle=async box=>{await oneTick();await oneTick();return box};
test('exclusive callback precedes database enumeration, WASM initialization, and game start',async()=>{
    const b=await settle(boot());
    assert.deepEqual(b.events,['lock-start','idb-list-only','engine-new','engine-init:index','game-start']);
    assert.deepEqual(Array.from(b.engines[0].config.persistentPaths),['/userfs']);
    assert.deepEqual(Array.from(b.engines[0].config.args),['--','sanbit-profile-grant='+nonce]);
    assert.equal(b.lockReleased(),false);
});
test('sealed capability refuses wrong token, protocol and replays; only actual owner reaches positive mode',async()=>{
    const b=await settle(boot());
    assert.equal(Object.getOwnPropertyDescriptor(b.window,'SanbitProfileBootV1').configurable,false);
    assert.equal(Object.getOwnPropertyDescriptor(b.window,'SanbitProfileBootV1').writable,false);
    assert.equal(b.claim('a9'),null);
    assert.equal(b.window.SanbitProfileBootV1.claim(nonce,'unknown-version'),null);
    const handle=b.claim();assert.equal(handle.kind(),'owner');assert.equal(handle.isLive(),true);
    assert.equal(handle.ready(),true);assert.equal(handle.ready(),false);assert.equal(b.claim(),null);
    assert.equal(b.doc.status.style.visibility,'hidden');
});
test('contended tab opens no engine or DB, queues no fallback, requires deliberate reload',async()=>{
    const b=await settle(boot({busy:true}));
    assert.deepEqual(b.events,['lock-start']);assert.equal(b.claim(),null);
    assert.equal(b.button('저장 없이 시작'),undefined);
    b.button('다시 시도').dispatch('click',{isTrusted:true});assert.equal(b.reloads(),1);
});
for(const bad of [{wrongMode:true},{wrongName:true}]){
    test('unexpected lock identity never starts '+JSON.stringify(bad),async()=>{
        const b=await settle(boot(bad));assert.deepEqual(b.events,['lock-start','lock-released']);
        assert.equal(b.claim(),null);assert.equal(b.button('저장 없이 시작'),undefined);
    });
}
for(const option of [{unsupported:true},{deny:'SecurityError'},{storageFailure:true}]){
    test('known unsupported path only starts explicit memory mode '+JSON.stringify(option),async()=>{
        const b=await settle(boot(option));
        assert.equal(b.engines.length,0);assert.equal(b.claim(),null);
        if(option.storageFailure)assert.equal(b.lockReleased(),true);
        b.button('저장 없이 시작').dispatch('click',{isTrusted:true});
        await settle(b);
        assert.equal(b.engines.length,1);
        assert.deepEqual(Array.from(b.engines[0].config.persistentPaths),[]);
        assert.notEqual(b.doc['session-only'].hidden,true);
        const handle=b.claim();assert.equal(handle.kind(),'temporary');
    });
}
test('a synthetic click starts no engine and cannot spend a temporary entitlement',async()=>{
    const b=await settle(boot({unsupported:true}));
    b.button('저장 없이 시작').dispatch('click',{isTrusted:false});
    assert.equal(b.engines.length,0);assert.equal(b.claim(),null);
});
test('unknown lock failures never offer fallback',async()=>{
    const b=await settle(boot({deny:'UnknownError'}));
    assert.equal(b.engines.length,0);assert.equal(b.claim(),null);
    assert.equal(b.button('저장 없이 시작'),undefined);
});
test('the pinned mount-failure diagnostic stops before game start, does not release the lock',async()=>{
    const b=await settle(boot({mountError:true}));
    assert.deepEqual(b.events,['lock-start','idb-list-only','engine-new','engine-init:index']);
    assert.equal(b.lockReleased(),false);assert.equal(b.claim(),null);
    assert.equal(b.button('저장 없이 시작'),undefined);
});
test('hung actual initialization is eventually refused, but never restarts or releases a holder',async()=>{
    const b=await settle(boot({hungInit:true}));
    const pending=Array.from(b.timers.values()).find(x=>x.ms===90000);
    assert.ok(pending);pending.fn();await settle(b);
    assert.equal(b.engines.length,1);assert.equal(b.claim(),null);
    assert.equal(b.lockReleased(),false);assert.equal(b.button('저장 없이 시작'),undefined);
});
test('unconfirmed GDScript launch times out without unlocking',async()=>{
    const b=await settle(boot());
    const pending=Array.from(b.timers.values()).find(x=>x.ms===15000);
    pending.fn();await settle(b);
    assert.equal(b.claim(),null);assert.equal(b.lockReleased(),false);
    assert.equal(b.button('저장 없이 시작'),undefined);
});
test('blur does not release; pagehide revokes new actions but not OS lock; cached restore reloads',async()=>{
    const b=await settle(boot());const h=b.claim();h.ready();let suspensions=0;
    h.watchSuspension(()=>suspensions++);
    b.window.dispatch('blur',{isTrusted:true});
    assert.equal(h.isLive(),true);assert.equal(b.lockReleased(),false);
    b.window.dispatch('pagehide',{persisted:true});b.window.dispatch('pagehide',{persisted:true});
    assert.equal(h.isLive(),false);assert.equal(suspensions,1);assert.equal(b.lockReleased(),false);
    b.window.dispatch('pageshow',{persisted:true});
    assert.equal(h.isLive(),false);assert.equal(b.reloads(),1);assert.equal(b.lockReleased(),false);
    b.engines[0].io.onExit(0);await settle(b);assert.equal(b.lockReleased(),true);
});
test('actual lifecycle callback is the only resolved lock release path',async()=>{
    const b=await settle(boot());
    const h=b.claim();h.ready();
    b.engines[0].io.onProgress(5,5);assert.equal(b.lockReleased(),false);
    b.engines[0].io.onExit(0);await settle(b);
    assert.equal(h.isLive(),false);assert.equal(b.lockReleased(),true);
});
test('a page cached during preflight cannot boot stale if the delayed operation settles',async()=>{
    const b=await settle(boot({delayedList:true}));
    assert.deepEqual(b.events,['lock-start','idb-list-only']);
    b.window.dispatch('pagehide',{persisted:true});
    b.resolveList();await settle(b);
    assert.equal(b.engines.length,0);assert.equal(b.lockReleased(),false);
    b.window.dispatch('pageshow',{persisted:true});assert.equal(b.reloads(),1);
});
test('engine template limits, and an ordinary Web preset remains separately stock',async()=>{
    const b=await settle(boot({threaded:true}));assert.equal(b.requestCount(),0);assert.equal(b.engines.length,0);
    const p=load('../export_presets.cfg');
    const [ordinary,guarded]=p.split('[preset.1]');
    assert.ok(!ordinary.includes('html/custom_html_shell'));assert.ok(!ordinary.includes('sanbit_guarded_profile_v1'));
    assert.ok(guarded.includes('custom_features="sanbit_guarded_profile_v1"'));
    assert.ok(guarded.includes('html/custom_html_shell="res://tools/SaveSession.html"'));
});

test('nonzero process exit releases only the stopped engine and shows recovery notice',async()=>{
    const b=await settle(boot());
    b.claim().ready();
    b.engines[0].io.onExit(9);await settle(b);
    assert.equal(b.lockReleased(),true);
    assert.equal(b.claim(),null);
    assert.ok(b.doc['status-notice'].children.some(x=>x.textContent.includes('게임이 중단됐어요')));
});

test('preflight timeout releases an unstarted lease; its late read cannot boot',async()=>{
    const b=await settle(boot({delayedList:true}));
    assert.equal(b.lockReleased(),false);
    const listing=Array.from(b.timers.values()).find(x=>x.ms===8000);
    listing.fn();await settle(b);
    assert.equal(b.lockReleased(),true);assert.equal(b.engines.length,0);
    b.resolveList();await settle(b);
    assert.equal(b.engines.length,0);
    assert.ok(b.button('저장 없이 시작'));
});
