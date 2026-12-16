import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
import test from 'node:test';

const read=name=>readFileSync(new URL('../tools/'+name,import.meta.url),'utf8');
const baseline=read('SaveSession.html');
const points=read('PointsSaveSession.html');
const compiled=points.match(/<script>\n([\s\S]*?)<\/script>/)[1];
const origin='http://127.0.0.1:18744';
const exe='sanbit-protected-points';
const lockName='sanbit-reservoir:godot-userfs';
const protocol='sanbit-profile-4.6.1-v1';
const nonce='17'.repeat(16);

function one(text, from, to=''){
    assert.equal(text.split(from).length,2,from);
    return text.replace(from,to);
}
test('Points derivative changes only its reviewed early template, paired mark and deferred boot',()=>{
    let copy=points;
    copy=one(copy,'\t\t<link rel="icon" href="data:,">\n\t\t<template id="points-export-head">$GODOT_HEAD_INCLUDE</template>',
        '\t\t$GODOT_HEAD_INCLUDE');
    copy=one(copy,'data-points-splash="$GODOT_SPLASH"','src="$GODOT_SPLASH"');
    copy=one(copy,'\t\t<script>\n','\t\t<script src="$GODOT_URL"></script>\n\t\t<script>\n');
    for(const part of ['PREFLIGHT','ENGINE SOURCE','DEFERRED BOOT']){
        const begin=part==='DEFERRED BOOT'?'\t\t':'\t';
        const start=begin+'// BEGIN POINTS '+part;
        const end=begin+'// END POINTS '+part+'\n';
        assert.equal(copy.split(start).length,2);
        assert.equal(copy.split(end).length,2);
        const i=copy.indexOf(start),j=copy.indexOf(end);
        assert.ok(i<j);
        copy=copy.slice(0,i)+copy.slice(j+end.length+(part==='DEFERRED BOOT'?0:1));
    }
    copy=one(copy,"\t\t\t\t\tpointsVariant:grant.kind === 'owner',\n");
    const staticGuard=baseline.match(/\n\tif \(typeof Engine !== 'function'\) \{[\s\S]*?\n(?=\tshow\('progress'\);\n\tacquireBeforeGodot\(\);)/)[0];
    copy=one(copy,"\n\tshow('progress');\n\tacquireBeforeGodot();",staticGuard+"\tshow('progress');\n\tacquireBeforeGodot();");
    assert.equal(copy,baseline);
});
class UI {
    constructor(tag='div'){this.style={};this.children=[];this.events={};this.hidden=false;this.tagName=tag;this.textContent=''}
    addEventListener(name,fn){this.events[name]=fn}
    replaceChildren(){this.children=[]}
    append(...a){this.children.push(...a)}
    appendChild(x){this.children.push(x)}
    removeAttribute(){}
}
const wait=()=>new Promise(r=>setImmediate(r));
function meta(name='sanbit-points-preset',content='v1',tag='meta',count=2){
    return {localName:tag,attributes:Array(count).fill(null),getAttribute:key=>({name,content})[key]};
}
function fixture(opts={}){
    const calls=[];
    const elements=new Map();
    const listeners={};
    const timers=new Map();
    let serial=0,exit;
    const loc={origin:opts.origin??origin,pathname:opts.path??'/'+exe+'.html',reload:()=>calls.push('reload')};
    const splash={
        getAttribute:(name)=>name==='data-points-splash'?(opts.splash??exe+'.png'):null,
        set src(value){calls.push('splash:'+value)},
    };
    const head={
        appendChild(script){
            calls.push('script:'+script.src);
            assert.equal(script.tagName,'script');
            if(opts.script==='stall')return;
            if(opts.script==='error')script.onerror();
            else script.onload();
        },
    };
    const document={
        head, querySelectorAll:()=>opts.activeMarks??[],
        getElementById(id){
            if(id==='points-export-head')return {content:{querySelectorAll:()=>opts.marks??[meta()]}};
            if(id==='status-splash')return splash;
            if(!elements.has(id))elements.set(id,new UI());
            return elements.get(id);
        },
        createElement:name=>{
            const x=new UI(name);
            if(name==='script')x.remove=()=>calls.push('remove-script');
            return x;
        },
        createTextNode:s=>s,
    };
    const window={
        location:loc,
        addEventListener:(event,fn)=>{listeners[event]=fn},
        setTimeout:(fn,ms)=>{timers.set(++serial,{fn,ms});return serial},
        clearTimeout:id=>timers.delete(id),
        indexedDB:{databases(){calls.push('idb:list');return Promise.resolve(opts.databases??[]);}},
        crypto:{getRandomValues:b=>b.fill(0x17)},
    };
    window.top=opts.frame?{}:window;
    const navigator={
        get locks(){
            calls.push('locks:get');
            if(opts.unsupported)return undefined;
            return {async request(name,options,callback){
                assert.equal(name,lockName);
                assert.equal(options.ifAvailable,true);assert.equal(options.mode,'exclusive');
                calls.push('locks:request');
                await callback(opts.busy?null:{name,mode:'exclusive'});
                calls.push('locks:return');
            }};
        },
    };
    class Engine {
        static getMissingFeatures(options){assert.equal(options.threads,false);calls.push('features');return opts.missing??[];}
        constructor(config){calls.push('engine:'+config.persistentPaths.join(','));}
        init(name){calls.push('init:'+name);return Promise.resolve();}
        startGame(config){calls.push('start');exit=config.onExit;return Promise.resolve();}
    }
    const source=compiled.replace('$GODOT_CONFIG',JSON.stringify(opts.config??{executable:exe}))
        .replace('$GODOT_THREADS_ENABLED',String(opts.threaded??false))
        .replace('$GODOT_URL',opts.scriptPath??exe+'.js');
    runInNewContext(source,{window,document,navigator,Engine,console:{log(){},info(){},error(){}}});
    return {calls,listeners,timers,window,buttons:()=>document.getElementById('status-notice').children.filter(x=>x.tagName==='button'),
        claim:()=>window.SanbitProfileBootV1?.claim(nonce,protocol), exit:()=>exit(0)};
}
test('wrong origin/route and malformed, missing or mismatched compiled pair are inert',async()=>{
    for(const [name,opts] of [
        ['wrong port',{origin:'http://127.0.0.1:18745'}],['wrong scheme',{origin:'https://127.0.0.1:18744'}],
        ['wrong host',{origin:'http://localhost:18744'}],['wrong pathname',{path:'/index.html'}],
        ['framed',{frame:true}],['threaded',{threaded:true}],
        ['missing marker',{marks:[]}],['missing stem',{config:{}}],
        ['both missing',{marks:[],config:{}}],['ordinary executable',{config:{executable:'index'}}],
        ['wrong cap',{marks:[meta('sanbit-points-preset','V1')]}],['duplicate',{marks:[meta(),meta()]}],
        ['near-case duplicate',{marks:[meta(),meta('Sanbit-points-preset')]}],
        ['wrong exact marker',{marks:[meta('Sanbit-points-preset')]}],
        ['active misplaced duplicate',{activeMarks:[meta()]}],
        ['unknown attrs',{marks:[meta('sanbit-points-preset','v1','meta',3)]}],
        ['wrong tag',{marks:[meta('sanbit-points-preset','v1','div')]}],
        ['unknown script name',{scriptPath:'ordinary.js'}],['external script path',{scriptPath:'https://example.com/t.js'}],
    ]){
        const f=fixture(opts);await wait();
        assert.deepEqual(f.calls,[],name);assert.equal(f.window.SanbitProfileBootV1,undefined,name);
        assert.deepEqual(f.buttons().map(b=>b.textContent),['다시 시도'],name);
        assert.equal(Object.hasOwn(f.listeners,'pagehide'),false,name);
    }
});
test('verified variant starts exact fixed assets only after actual storage owner selection',async()=>{
    const f=fixture();await wait();
    assert.deepEqual(f.calls,['locks:get','locks:request','idb:list','script:'+origin+'/'+exe+'.js','features',
        'splash:'+origin+'/'+exe+'.png','engine:/userfs','init:'+exe,'start']);
    const lease=f.claim();
    assert.ok(lease);assert.equal(lease.pointsVariant,true);assert.equal(Object.isFrozen(lease),true);
    assert.equal(lease.ready(),true);assert.equal(lease.kind(),'owner');assert.equal(lease.isLive(),true);
    assert.equal(f.claim(),null);
    f.listeners.pagehide();assert.equal(lease.isLive(),false);
    assert.equal(lease.witnessGenesis(1,()=>{assert.fail('revoked')}),false);
});
test('a genuine contended lock never loads script, canvas assets or storage',async()=>{
    const f=fixture({busy:true});await wait();
    assert.deepEqual(f.calls,['locks:get','locks:request','locks:return']);
    assert.equal(f.claim(),null);assert.deepEqual(f.buttons().map(b=>b.textContent),['다시 시도']);
});
test('trusted temporary boot never mounts /userfs and refuses both witnesses',async()=>{
    const f=fixture({unsupported:true});await wait();
    assert.deepEqual(f.calls,['locks:get']);
    const play=f.buttons().at(-1);
    assert.equal(play.textContent,'저장 없이 시작');play.events.click({isTrusted:false});await wait();
    assert.deepEqual(f.calls,['locks:get']);
    play.events.click({isTrusted:true});await wait();
    assert.deepEqual(f.calls,['locks:get','script:'+origin+'/'+exe+'.js','features','splash:'+origin+'/'+exe+'.png','engine:','start']);
    const lease=f.claim();
    assert.equal(lease.ready(),true);assert.equal(lease.kind(),'temporary');assert.equal(lease.pointsVariant,false);
    assert.equal(lease.witnessWallet(1,false,()=>assert.fail('temporary')),false);
    assert.equal(lease.witnessGenesis(1,()=>assert.fail('temporary')),false);
});
test('no initialized Engine means a script error, timeout or feature refusal releases safely',async()=>{
    for(const opts of [{script:'error'},{script:'stall'},{missing:['WebGL']}]) {
        const f=fixture(opts);await wait();
        if(opts.script==='stall'){
            const timeout=[...f.timers.values()].find(x=>x.ms===15000);
            assert.ok(timeout);timeout.fn();await wait();
        }
        assert.ok(!f.calls.some(x=>x.startsWith('engine')||x.startsWith('splash')||x==='start'),f.calls);
        assert.equal(f.calls.at(-1),'locks:return');assert.equal(f.claim(),null);
    }
});
