/* Portable in-memory stream contracts only; no file descriptors or server. */
import {createHash,timingSafeEqual} from 'node:crypto';
import {Transform,Readable} from 'node:stream';
import {pipeline} from 'node:stream/promises';

const MIME=Object.freeze({
  'index.html':'text/html; charset=utf-8','index.js':'application/javascript',
  'index.wasm':'application/wasm','index.pck':'application/octet-stream','index.png':'image/png',
  'index.icon.png':'image/png','index.apple-touch-icon.png':'image/png',
  'index.audio.worklet.js':'application/javascript','index.audio.position.worklet.js':'application/javascript'
});
const NAMES=Object.freeze(Object.keys(MIME).sort());
const HOST='127.0.0.1:18746',ORIGIN='http://'+HOST;
const CAP=/^[0-9a-f]{64}$/;
const HTML_CAP=256*1024;
const opened=new WeakMap();
const sha=b=>createHash('sha256').update(b).digest('hex');
const check=(ok,m)=>{if(!ok)throw new Error(m);};
export const contentType=k=>Object.hasOwn(MIME,k)?MIME[k]:null;
function againstManifest(manifest) {
  const files=manifest?.files;
  check(files&&Object.keys(files).sort().join(',')===NAMES.join(','),'wrong stock closure');
  for(const k of NAMES){
    const e=files[k];
    check(Number.isSafeInteger(e.bytes)&&e.bytes>0&&
      e.bytes<=(k==='index.html'?HTML_CAP:1024*1024*1024)&&CAP.test(e.sha256),'bad reviewed asset metadata');
  }
  return sha(JSON.stringify(NAMES.map(k=>[k,files[k].bytes,files[k].sha256])));
}
function createIndex(mode,table,key,closeAll) {
  let closed=false;
  const assertOpen=()=>check(!closed,'closed stock bundle');
  const index=Object.freeze({
    stockHTML(){assertOpen();const e=table.get('index.html');const buf=e.readSmall();
      check(buf.length===e.bytes&&sha(buf)===e.sha256,'stock HTML changed');
      return new TextDecoder('utf-8',{fatal:true}).decode(buf);},
    close(){if(!closed){closed=true;closeAll();}}
  });
  opened.set(index,{mode,table,key,assertOpen});
  return index;
}
export function validApprovedIndex(idx,manifest,lane) {
  try{
    const x=opened.get(idx);x.assertOpen();
    return lane==='SYNTHETIC_ONLY'&&x.key===againstManifest(manifest)&&x.mode==='synthetic';
  }catch(_){return false;}
}
// Explicit test double, never an admissible LIVE stock index.
export function syntheticStockIndex(manifest,fixture) {
  const k=againstManifest(manifest),table=new Map();
  check(Object.keys(fixture).sort().join(',')===NAMES.join(','),'synthetic member mismatch');
  for(const name of NAMES){
    const e=manifest.files[name];
    check(e.bytes<=HTML_CAP&&Buffer.isBuffer(fixture[name]),'not a small synthetic body');
    const body=Buffer.from(fixture[name]);
    check(body.length===e.bytes&&sha(body)===e.sha256,'nonmatching synthetic contents');
    table.set(name,{...e,still(){},stream:()=>Readable.from([body]),readSmall:()=>Buffer.from(body)});
  }
  return createIndex('synthetic',table,k,()=>{});
}

export async function writeApprovedAsset({index,asset,type},res) {
  check(['index.js','index.wasm','index.pck','index.audio.worklet.js','index.audio.position.worklet.js'].includes(asset),
    'no alternate or nonruntime member');
  const core=opened.get(index);core.assertOpen();
  const e=core.table.get(asset);
  check(e&&type===contentType(asset),'approved stream mismatch');
  e.still();
  const h=createHash('sha256');
  let total=0, last=null;
  const holdLast=new Transform({
    transform(chunk,enc,cb){
      if(total+chunk.length>e.bytes){cb(new Error('asset grew'));return;}
      if(last!==null)this.push(last);
      last=chunk;total+=chunk.length;h.update(chunk);cb();
    },
    flush(cb){
      try{
        core.assertOpen();e.still();
        check(total===e.bytes&&last&&h.digest('hex')===e.sha256,'asset changed during send');
        // Never deliver a complete Content-Length if the post-stream proof fails.
        this.push(last);last=null;cb();
      }catch(e2){cb(e2);}
    }
  });
  res.writeHead(200,headers(type,e.bytes));
  await pipeline(e.stream(),holdLast,res);
}

const headers=(type,length)=>({
  'Content-Type':type,'Content-Length':String(length),'Cache-Control':'no-store',
  'Cross-Origin-Resource-Policy':'same-origin','Referrer-Policy':'no-referrer',
  'X-Content-Type-Options':'nosniff','X-Frame-Options':'DENY','Connection':'close'
});
const answer=(res,code,body='',type='text/plain; charset=utf-8')=>{
  res.writeHead(code,headers(type,Buffer.byteLength(body,'utf8')));res.end(body);
};
function reqMeta(req,expected,secret) {
  const found=new Map();
  for(let i=0;i<req.rawHeaders.length;i+=2){
    const k=req.rawHeaders[i].toLowerCase(),v=req.rawHeaders[i+1];
    if(found.has(k))return null;
    found.set(k,v);
  }
  const cap=found.get('x-sanbit-qa-run');
  if(typeof cap!=='string'||!CAP.test(cap)||!timingSafeEqual(Buffer.from(cap),Buffer.from(secret)))return null;
  if(found.get('host')!==HOST||req.socket.localAddress!=='127.0.0.1'||req.socket.localPort!==18746||
    req.socket.remoteAddress!=='127.0.0.1'||req.httpVersionMajor!==1||
    ['forwarded','x-forwarded-host','x-forwarded-proto','transfer-encoding','range','upgrade','cookie','authorization']
      .some(k=>found.has(k)))return null;
  if(typeof req.url!=='string'||!req.url.startsWith('/')||req.url.includes('?')||req.url.includes('%')||
    req.url.includes('#')||req.url.includes('\\')||req.url.includes('..'))return null;
  const size=found.get('content-length')??'0';
  if(!/^(0|[1-9][0-9]{0,3})$/.test(size)||
    (req.method==='POST'?Number(size)<1||Number(size)>8192:req.method!=='GET'||size!=='0'))return null;
  const origin=found.get('origin')??null;
  if(origin!==null&&origin!==ORIGIN)return null;
  return {method:req.method,target:req.url,host:HOST,origin,site:found.get('sec-fetch-site'),
    mode:found.get('sec-fetch-mode'),dest:found.get('sec-fetch-dest'),contentType:found.get('content-type'),
    expectedBody:Number(size),context_sha256:expected.context_sha256,
    connection:{listener_address:req.socket.localAddress,listener_port:req.socket.localPort,
      peer_address:req.socket.remoteAddress,socket_sha256:expected.socket_sha256,
      owned_profile_sha256:expected.profile_sha256,verified_by_launcher:true}};
}
async function readBody(req,meta) {
  const out=[];
  let n=0;
  for await(const b of req){n+=b.length;if(n>meta.expectedBody)throw new Error('body overrun');
    out.push(b);}
  check(n===meta.expectedBody,'short request body');
  return new TextDecoder('utf-8',{fatal:true}).decode(Buffer.concat(out,n));
}

export function privateLoopbackHandler({dispatch,receipt,secret,now=Date.now}) {
  check(typeof dispatch==='function'&&CAP.test(secret)&&receipt.origin===ORIGIN&&CAP.test(receipt.profile_sha256)&&
    CAP.test(receipt.socket_sha256)&&CAP.test(receipt.context_sha256),'unbound private HTTP handler');
  return async function(req,res) {
    try{
      const meta=reqMeta(req,receipt,secret);
      if(!meta||now()>=receipt.expires_ms){req.resume();answer(res,403,'Blocked');return;}
      const raw=meta.method==='POST'?await readBody(req,meta):null;
      const decision=await dispatch(meta,raw);
      if(decision.asset){await writeApprovedAsset(decision,res);return;}
      check([200,204,403].includes(decision.status)&&typeof decision.body==='string'&&
        Buffer.byteLength(decision.body,'utf8')<=HTML_CAP,'unexpected dispatch answer');
      answer(res,decision.status,decision.body,decision.type);
    }catch(_){
      if(res.headersSent){res.destroy();return;}
      answer(res,403,'Blocked');
    }
  };
}
