// Run the actual inline protected shell, with deterministic browser event order.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import test from 'node:test';

const root='/userfs/godot/app_userdata/Evening Angler/';
const files=['sanbit_shop_established_v1.json','sanbit_shop_v1-a.json','sanbit_shop_v1-b.json','reservoir_demo_v1.json'];
const aliases=['marker','slot_a','slot_b','catch'];
const genesis='sanbit_shop_genesis_v1.json';
const genesisFiles=[genesis,...files];
const genesisAliases=['genesis',...aliases];
const lockName='sanbit-reservoir:godot-userfs';
const nonce='17'.repeat(16);
const protocol='sanbit-profile-4.6.1-v1';
const src=readFileSync(new URL('../tools/SaveSession.html',import.meta.url),'utf8')
    .match(/<script>\n([\s\S]*?)<\/script>/)[1]
    .replace('$GODOT_CONFIG','({executable:"index"})').replace('$GODOT_THREADS_ENABLED','false');

class UI {
    constructor(){this.style={};this.children=[];this.events={};this.hidden=false}
    addEventListener(name,fn){this.events[name]=fn}
    replaceChildren(){this.children=[]}
    append(...a){this.children.push(...a)}
    appendChild(x){this.children.push(x)}
    removeAttribute(){}
}

const step=async()=>{await new Promise(r=>setImmediate(r));};
const binary=a=>new Uint8Array(a);
const digest=data=>createHash('sha256').update(data).digest('hex');
const buf=data=>{
    const b=createHash('sha256').update(data).digest();
    return b.buffer.slice(b.byteOffset,b.byteOffset+b.byteLength);
};
const value=contents=>({contents:binary(contents),mode:33188,timestamp:new Date(12300)});
const list=x=>({length:x.length,contains:y=>x.includes(y)});

function fixture(opts={}){
    const calls=[];
    const notices=[];
    const timers=new Map();
    const blocks=[];
    const records=new Map();
    const reads=[];
    const events={};
    let openRequest, conn, transaction, serial=0, lockLost;
    let queuedList;
    let heldExit;
    const status = new Map();
    const initialList=opts.idbList||[{name:'/userfs',version:21}];
    const window={
        addEventListener:(k,f)=>{events[k]=f},
        location:{reload:()=>calls.push('reload')},
        setTimeout:(fn,ms)=>{timers.set(++serial,{fn,ms});return serial},
        clearTimeout:id=>timers.delete(id),
        indexedDB:{
            databases(){
                if(!heldExit)return Promise.resolve(initialList);
                calls.push('list');
                if(opts.stallList)return new Promise(resolve=>{queuedList=resolve});
                if(opts.failList)return Promise.reject(new Error('no listing'));
                return Promise.resolve(initialList);
            },
            open(name,...a){
                assert.equal(name,'/userfs');assert.deepEqual(a,[]);
                calls.push('open');
                openRequest={};
                return openRequest;
            }
        },
        crypto:{
            getRandomValues:bytes=>bytes.fill(0x17),
            subtle:{digest(_algorithm,bytes){
                assert.equal(_algorithm,'SHA-256');calls.push('digest');
                if(opts.failDigest)return Promise.reject(new Error('no digest'));
                if(opts.holdHash)return new Promise(resolve=>blocks.push(()=>resolve(buf(bytes))));
                return Promise.resolve(buf(bytes));
            }}
        },
    };
    const navigator={locks:{async request(_name,_options,callback){
        if(opts.busy){await callback(null);return;}
        await Promise.race([
            callback({name:lockName,mode:'exclusive'}),
            new Promise((_,reject)=>{lockLost=()=>reject(new Error('locker ended'));}),
        ]);
    }}};
    class Engine {
        static getMissingFeatures(){return []}
        init(){return Promise.resolve()}
        startGame(config){heldExit=config.onExit;return Promise.resolve()}
    }
    runInNewContext(src,{
        window,navigator,Engine,console:{log(){},info(){},error(){}},
        document:{getElementById:id=>{if(!status.has(id))status.set(id,new UI());return status.get(id)},
            createElement:()=>new UI(),createTextNode:()=>new UI()}
    });
    function acceptOpen({name='/userfs',version=21,stores=['FILE_DATA'],field='timestamp',keys=['timestamp'],objectKey=null,automatic=false}={}){
        conn={
            name,version,objectStoreNames:list(stores),
            close:()=>calls.push('close'),
            transaction(scope,mode){
                calls.push('transaction:'+mode+':'+scope);
                transaction={
                    mode,objectStore:(store)=>({
                        name:store,keyPath:objectKey,autoIncrement:automatic,indexNames:list(keys),
                        index:()=>({keyPath:field,unique:false,multiEntry:false}),
                        openCursor(path){const request={};reads.push({path,request});return request;}
                    }),
                    abort(){calls.push('abort-readonly');this.onabort?.();},
                };
                return transaction;
            },
        };
        openRequest.result=conn;openRequest.onsuccess();
    }
    function readAll(){
        for (const item of reads.splice(0)){
            const {path,request}=item;
            request.result=records.has(path)?{key:path,primaryKey:path,value:records.get(path)}:null;
            request.onsuccess();
        }
    }
    let lease;
    return {
        events,notices,calls,records,reads,blocks,timers,
        async boot(ready=true){
            await step();
            lease=window.SanbitProfileBootV1.claim(nonce,protocol);
            if(ready&&lease)assert.equal(lease.ready(),true);
        },
        claim:()=>lease,request:(seq=1,withCatch=false,reply=raw=>notices.push(JSON.parse(raw)))=>
            lease?.witnessWallet(seq,withCatch,reply),
        requestGenesis:(seq=1,reply=raw=>notices.push(JSON.parse(raw)))=>lease?.witnessGenesis(seq,reply),
        acceptOpen,readAll,complete:()=>transaction.oncomplete(),connection:()=>conn,
        open:()=>openRequest,abort:()=>transaction.onabort(),exit:()=>heldExit(0),
        finishList:()=>queuedList(initialList),lose:()=>lockLost(),
        checkReply(status,seq=1,version=1){
            assert.equal(notices.length,1);
            assert.deepEqual(Object.keys(notices[0]).sort(),['files','seq','status','version']);
            assert.equal(notices[0].version,version);assert.equal(notices[0].seq,seq);
            assert.equal(notices[0].status,status);
            if(status!=='ok')assert.deepEqual(notices[0].files,{});
            return notices[0].files;
        },
    };
}
async function reachedOpen(a,seq=1,withCatch=false){
    assert.equal(a.request(seq,withCatch),true);await step();
    assert.ok(a.open());
}
test('only the current accepted ready owner can request; no unknown second tab',async()=>{
    const x=fixture({busy:true});await x.boot();
    assert.equal(x.claim(),null);assert.deepEqual(x.calls,[]);
    const f=fixture();await f.boot(false);
    assert.equal(f.request(),false);assert.deepEqual(f.calls,[]);
    assert.equal(f.claim().ready(),true);await reachedOpen(f);
});
test('absent or present exact three fixed entries, no ack until true completed readonly',async()=>{
    const f=fixture();await f.boot();
    const signed=binary([0,1,2,98,255]);
    f.records.set(root+files[1],value(signed));
    await reachedOpen(f);f.acceptOpen();
    assert.deepEqual(f.reads.map(x=>x.path),files.slice(0,3).map(x=>root+x));
    f.readAll();await step();assert.deepEqual(f.notices,[]);assert.ok(!f.calls.includes('digest'));
    f.complete();await step();
    assert.deepEqual(f.checkReply('ok'),{marker:{present:false,sha256:''},
        slot_a:{present:true,sha256:digest(signed)},slot_b:{present:false,sha256:''}});
    assert.deepEqual(f.calls,['list','open','transaction:readonly:FILE_DATA','digest','close']);
});
test('fixed catch is opt-in and all four belong to one readonly transaction',async()=>{
    const f=fixture();await f.boot();
    for(let i=0;i<4;i++)f.records.set(root+files[i],value([i,1,2]));
    await reachedOpen(f,7,true);f.acceptOpen();
    assert.deepEqual(f.reads.map(x=>x.path),files.map(x=>root+x));
    f.readAll();f.complete();await step();
    assert.deepEqual(f.checkReply('ok',7),Object.fromEntries(aliases.map((a,i)=>[a,{present:true,sha256:digest(binary([i,1,2]))}])));
    assert.equal(f.calls.filter(x=>x.startsWith('transaction:')).length,1);
});
test('negative, clashing, replayed or unsupported call types never start concurrent work',async()=>{
    const f=fixture();await f.boot();
    for (const bad of [-1,0,1.5,2147483648,NaN,Infinity,'1'])assert.equal(f.request(bad),false);
    for (const bad of [null,1,'false',[],{catch:'another/path'}])assert.equal(f.request(1,bad),false);
    assert.equal(f.request(1,false,'callback'),false);
    assert.equal(f.request(1,false,{}),false);
    assert.deepEqual(f.calls,[]);
    await reachedOpen(f,4);
    assert.equal(f.request(5),false);
    f.acceptOpen();f.readAll();f.complete();await step();
    f.checkReply('ok',4);
    assert.equal(f.request(3),false);assert.equal(f.request(4),false);
    assert.equal(f.request(5),true);
});
test('missing DB or failed capability listing does not open/create a replacement',async()=>{
    for(const config of [{idbList:[]},{failList:true}]){
        const f=fixture(config);await f.boot();assert.equal(f.request(),true);await step();
        f.checkReply('unavailable');
        assert.deepEqual(f.calls,['list']);
    }
});
test('actual version and schema must match the pinned database, store, and timestamp index',async()=>{
    let f=fixture({idbList:[{name:'/userfs',version:22}]});
    await f.boot();assert.equal(f.request(),true);await step();f.checkReply('schema');assert.ok(!f.open());
    for(const shape of [{name:'/wrong'},{version:22},{stores:['OLD_STORE']},{stores:['FILE_DATA','EXTRA']},
           {field:'date'},{keys:[]},{keys:['timestamp','other']},{objectKey:'filename'},{automatic:true}]){
        f=fixture();await f.boot();await reachedOpen(f);f.acceptOpen(shape);await step();
        f.checkReply('schema');assert.ok(f.calls.includes('close'));assert.equal(f.reads.length,0);
    }
});
test('presence is not inferred from a truthy blob or the result of get undefined',async()=>{
    for(const odd of [undefined,null,{...value([1]),mode:16877},{...value([0]),timestamp:'wrong'},
          {...value([2]),contents:[2]},{...value([3]),extra:true},
          {...value([2]),contents:new Uint8ClampedArray([2])},{...value([2]),contents:new DataView(new ArrayBuffer(2))},
          {...value([1]),contents:new Uint8Array(4097)}]){
        const f=fixture();await f.boot();
        f.records.set(root+files[0],odd);
        await reachedOpen(f);f.acceptOpen();f.readAll();await step();
        f.checkReply('malformed');assert.ok(!f.calls.includes('digest'));
    }
});
test('a genuine empty regular file is present with the digest of empty bytes',async()=>{
    const f=fixture();await f.boot();f.records.set(root+files[0],value([]));
    await reachedOpen(f);f.acceptOpen();f.readAll();f.complete();await step();
    assert.deepEqual(f.checkReply('ok').marker,{present:true,sha256:digest(binary([]))});
});
test('a real transaction abort after file events cannot leak even a partial snapshot',async()=>{
    const f=fixture();await f.boot();f.records.set(root+files[0],value([6]));
    await reachedOpen(f);f.acceptOpen();f.readAll();f.abort();await step();
    f.checkReply('aborted');assert.ok(!f.calls.includes('digest'));
});
test('late open after blocked is closed without opening a store',async()=>{
    const f=fixture();await f.boot();await reachedOpen(f);
    f.open().onblocked();f.acceptOpen();await step();
    f.checkReply('blocked');assert.deepEqual(f.calls,['list','open','close']);
});
test('schema race triggers abort of an unexpected upgrade without touching a store',async()=>{
    const f=fixture();await f.boot();await reachedOpen(f);
    let stopped=0;f.open().transaction={abort:()=>stopped++};
    f.open().onupgradeneeded();await step();
    f.checkReply('schema');assert.equal(stopped,1);assert.deepEqual(f.calls,['list','open']);
});
test('pre-open and in-transaction revocation cannot authorize even when old events fire',async()=>{
    const f=fixture();await f.boot();await reachedOpen(f);
    f.events.pagehide({persisted:true});f.acceptOpen();await step();
    f.checkReply('inactive');assert.ok(!f.calls.some(x=>x.includes('transaction')));
    const g=fixture();await g.boot();await reachedOpen(g);g.acceptOpen();g.readAll();
    g.events.pagehide({persisted:true});g.complete();await step();
    g.checkReply('inactive');assert.ok(!g.calls.includes('digest'));
});
test('true transaction completion still does not authorize revoked late hashing',async()=>{
    const f=fixture({holdHash:true});await f.boot();f.records.set(root+files[1],value([6,3,1]));
    await reachedOpen(f);f.acceptOpen();f.readAll();f.complete();await step();
    assert.equal(f.blocks.length,1);assert.deepEqual(f.notices,[]);
    f.events.pagehide({persisted:true});f.events.pageshow({persisted:true});
    f.blocks[0]();await step();
    f.checkReply('inactive');assert.ok(f.calls.includes('close'));
});
test('current browser reports lock loss while readonly operation is active',async()=>{
    const f=fixture();await f.boot();await reachedOpen(f);
    let suspended=0;f.claim().watchSuspension(()=>suspended++);
    f.lose();await step();f.acceptOpen();await step();
    f.checkReply('inactive');assert.equal(suspended,1);assert.equal(f.request(2),false);
});
test('an onversionchange during digest refuses an otherwise completed transaction',async()=>{
    const f=fixture({holdHash:true});await f.boot();f.records.set(root+files[0],value([1]));
    await reachedOpen(f);f.acceptOpen();f.readAll();f.complete();await step();
    f.connection().onversionchange();f.blocks[0]();await step();
    f.checkReply('schema');assert.ok(f.calls.includes('close'));
});
test('hanging witness completes exactly once as unknown and retires subsequent stale listing',async()=>{
    const f=fixture({stallList:true});await f.boot();assert.equal(f.request(),true);await step();
    const deadline=Array.from(f.timers.values()).find(x=>x.ms===8000);
    assert.ok(deadline);deadline.fn();f.finishList();await step();
    f.checkReply('unknown');assert.ok(!f.open());
});
test('digest rejection never substitutes a digest of local-only or stale bytes',async()=>{
    const f=fixture({failDigest:true});await f.boot();f.records.set(root+files[0],value([1]));
    await reachedOpen(f);f.acceptOpen();f.readAll();f.complete();await step();
    f.checkReply('unknown');
});
test('explicit detach cancellation and engine exit never execute stale callbacks',async()=>{
    const f=fixture();await f.boot();await reachedOpen(f);
    f.claim().cancelWalletWitness(1);f.acceptOpen();await step();
    assert.deepEqual(f.notices,[]);assert.equal(f.request(1),false);
    assert.equal(f.request(2),true);await step();f.exit();f.acceptOpen();await step();
    assert.deepEqual(f.notices,[]);assert.equal(f.request(3),false);
});

test('pinned signed HEAP8 persists exact offset bytes, never signed values or spare backing capacity',async()=>{
    const f=fixture();await f.boot();
    const bytes=new Int8Array([33,127,-128,-1,0,34]);
    f.records.set(root+files[0],{...value([]),contents:bytes.subarray(1,5)});
    await reachedOpen(f);f.acceptOpen();f.readAll();f.complete();await step();
    assert.deepEqual(f.checkReply('ok').marker,{present:true,sha256:digest(binary([127,128,255,0]))});
});


async function reachedGenesis(f,seq=1){
    assert.equal(f.requestGenesis(seq),true);await step();
    assert.ok(f.open());
}
test('v2 reads five fixed aliases in one completed readonly transaction and separates absence from zero bytes',async()=>{
    const f=fixture();await f.boot();
    for(let i=0;i<genesisFiles.length;i++)if(i!==1)f.records.set(root+genesisFiles[i],value(i===0?[]:[255,i,0]));
    f.records.set(root+'attacker_selected_other.json',value([0,1,2]));
    await reachedGenesis(f,4);f.acceptOpen();
    assert.deepEqual(f.reads.map(x=>x.path),genesisFiles.map(x=>root+x));
    f.readAll();await step();assert.deepEqual(f.notices,[]);assert.ok(!f.calls.includes('digest'));
    f.complete();await step();
    const values=f.checkReply('ok',4,2);
    assert.deepEqual(values,Object.fromEntries(genesisAliases.map((alias,i)=>[alias,i===1 ? {present:false,sha256:''}
        : {present:true,sha256:digest(binary(i===0?[]:[255,i,0]))}])));
    assert.deepEqual(f.calls,['list','open','transaction:readonly:FILE_DATA','digest','digest','digest','digest','close']);
});
test('v1 never reads genesis and both protocols share one owner sequence and outstanding job',async()=>{
    const f=fixture();await f.boot();
    f.records.set(root+genesis,value([203]));
    const first=[];
    assert.equal(f.request(6,true,raw=>first.push(JSON.parse(raw))),true);
    assert.equal(f.requestGenesis(7),false);await step();f.acceptOpen();
    assert.deepEqual(f.reads.map(x=>x.path),files.map(x=>root+x));
    f.readAll();f.complete();await step();
    assert.equal(first[0].version,1);assert.ok(!Object.hasOwn(first[0].files,'genesis'));
    assert.equal(f.requestGenesis(6),false);
    await reachedGenesis(f,7);
    assert.equal(f.request(8),false);assert.equal(f.requestGenesis(8),false);
    f.acceptOpen();f.readAll();f.complete();await step();
    f.checkReply('ok',7,2);
    assert.equal(f.request(7),false);
    const last=[];
    assert.equal(f.request(8,false,raw=>last.push(JSON.parse(raw))),true);await step();
    f.acceptOpen();f.readAll();f.complete();await step();
    assert.equal(last[0].version,1);assert.deepEqual(Object.keys(last[0].files),aliases.slice(0,3));
});
test('v2 rejects a missing owner, wrong request types and no valid callback',async()=>{
    const b=fixture({busy:true});await b.boot();
    assert.equal(b.claim(),null);assert.deepEqual(b.calls,[]);
    const f=fixture();await f.boot(false);
    assert.equal(f.requestGenesis(),false);assert.equal(f.claim().ready(),true);
    for(const n of [-1,0,1.3,2147483648,Infinity,NaN,'1',{}])assert.equal(f.requestGenesis(n),false);
    for(const cb of [null,42,'file',{path:'x'},[]])assert.equal(f.requestGenesis(1,cb),false);
    assert.deepEqual(f.calls,[]);
});
test('v2 genesis safety maximum is exact and malformed present values are not absent',async()=>{
    let f=fixture();await f.boot();
    const full=new Uint8Array(4096);full[4095]=89;
    f.records.set(root+genesis,value(full));
    await reachedGenesis(f);f.acceptOpen();f.readAll();f.complete();await step();
    assert.deepEqual(f.checkReply('ok',1,2).genesis,{present:true,sha256:digest(full)});
    for(const wrong of [undefined,null,value(new Uint8Array(4097)),{...value([8]),mode:16877}]){
        f=fixture();await f.boot();f.records.set(root+genesis,wrong);
        await reachedGenesis(f);f.acceptOpen();f.readAll();await step();
        f.checkReply('malformed',1,2);assert.ok(!f.calls.includes('digest'));
    }
});
test('v2 abort stays v2 and incomplete read cannot leak any genesis hash',async()=>{
    const f=fixture();await f.boot();
    f.records.set(root+genesis,value([65,66]));
    await reachedGenesis(f,3);f.acceptOpen();f.readAll();f.abort();await step();
    f.checkReply('aborted',3,2);assert.ok(!f.calls.includes('digest'));
});
test('v2 completed read cannot confer authority after lost lease or from a stale completion',async()=>{
    const f=fixture({holdHash:true});await f.boot();
    f.records.set(root+genesis,value([65,66]));
    await reachedGenesis(f,3);f.acceptOpen();f.readAll();f.complete();await step();
    assert.equal(f.blocks.length,1);
    f.events.pagehide({persisted:true});
    f.blocks[0]();await step();
    f.checkReply('inactive',3,2);
    assert.equal(f.request(4),false);assert.equal(f.requestGenesis(4),false);
});
test('v2 schema error and silent detach use the shared cleanup without leaked calls',async()=>{
    let f=fixture();await f.boot();
    await reachedGenesis(f,2);f.acceptOpen({version:22});await step();
    f.checkReply('schema',2,2);assert.equal(f.reads.length,0);
    f=fixture();await f.boot();await reachedGenesis(f,3);
    f.claim().cancelWalletWitness(3);f.acceptOpen();await step();
    assert.deepEqual(f.notices,[]);assert.deepEqual(f.calls,['list','open','close']);
});
