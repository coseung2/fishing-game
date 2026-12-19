/* Narrow Linux custody for an offline synthetic source slot, not a browser/data path. */
import fs from 'node:fs';
import {createHash,createPublicKey,verify} from 'node:crypto';

const REVIEW='sanbit-offline-shell-test-custody-v1';
const SOURCE='1d08d0cb1fd7de627c54577fd77df3ae67113360';
const APPROVED=Object.freeze({
  'SaveSession.html':Object.freeze({bytes:23352,sha256:'67a378b3e2964f523ebea66aaf2c6e8b3da7ab55014e8b08bc89f04dbc5f3801'}),
  'export_presets.cfg':Object.freeze({bytes:2497,sha256:'3269555596e0003c71914260fd8ced74a72aa1509e82783b424624eedb6832b7'})
});
const NAMES=Object.keys(APPROVED).sort();
const KEYS=['bundle_sha256','expires_ms','issued_ms','owner_uid','parent','parent_inode','purpose',
  'schema','slot','slot_inode','source_commit'];
const issued=new WeakSet();
const reject=(ok,m)=>{if(!ok)throw new Error(m);};
const match=(o,k)=>o!==null&&typeof o==='object'&&!Array.isArray(o)&&
  Object.keys(o).length===k.length&&k.every(n=>Object.hasOwn(o,n));
const hex=(s,n=64)=>typeof s==='string'&&s.length===n&&/^[0-9a-f]+$/.test(s)&&!/^0+$/.test(s);
const hash=x=>createHash('sha256').update(x).digest('hex');
const canonical=o=>JSON.stringify(Object.fromEntries(Object.keys(o).sort().map(k=>[k,o[k]])));
const id=s=>String(s.dev)+':'+String(s.ino);
const snap=s=>[id(s),s.mode,s.uid,s.nlink,s.size,s.mtimeNs,s.ctimeNs].map(String).join(':');
const inodeText=s=>typeof s==='string'&&!/[^0-9:]/.test(s)&&/^(0|[1-9][0-9]{0,19}):[1-9][0-9]{0,19}$/.test(s);
const len=x=>Buffer.byteLength(x,'utf8');

// Pure lexical policy. Every path component is checked before any filesystem access.
export function portablePathPlan(parent,slot){
  if(typeof parent!=='string'||parent.length>240||!parent.startsWith('/')||/[^A-Za-z0-9_./-]/.test(parent)||
    typeof slot!=='string'||/[^A-Za-z0-9-]/.test(slot)||!/^stock-source-[A-Za-z0-9]{6,40}$/.test(slot))return null;
  const parts=parent.slice(1).split('/');
  if(parts.length<2||parts.some(p=>!/^[A-Za-z0-9_.-]{1,63}$/.test(p)||p==='.'||p==='..')||
    !/^sanbit-qa-parent-[A-Za-z0-9]{6,40}$/.test(parts.at(-1)))return null;
  return Object.freeze({parts:Object.freeze(parts),slot});
}

export function verifyPortableCustody({compactEnvelope,pinnedPayloadSHA,pinnedReviewerRaw,pinnedBundleSHA}){
  reject(process.platform==='linux'&&typeof process.geteuid==='function'&&process.getuid()===process.geteuid(),
    'offline custody requires Linux and a non-setuid process');
  reject(typeof compactEnvelope==='string'&&len(compactEnvelope)<=8_192&&hex(pinnedPayloadSHA)&&
    hex(pinnedReviewerRaw)&&hex(pinnedBundleSHA),'missing independent offline custody pins');
  const env=JSON.parse(compactEnvelope);
  reject(match(env,['payload','signature'])&&typeof env.payload==='string'&&len(env.payload)<=4_096&&
    hex(env.signature,128)&&hash(env.payload)===pinnedPayloadSHA,'offline policy payload not pinned');
  const pub=createPublicKey({format:'der',type:'spki',key:Buffer.concat([
    Buffer.from('302a300506032b6570032100','hex'),Buffer.from(pinnedReviewerRaw,'hex')
  ])});
  reject(verify(null,Buffer.from(env.payload),pub,Buffer.from(env.signature,'hex')),'offline policy signature invalid');
  const p=JSON.parse(env.payload), now=Date.now();
  reject(match(p,KEYS)&&canonical(p)===env.payload&&p.schema===REVIEW&&p.purpose==='offline-only-no-profile'&&
    p.source_commit===SOURCE&&p.bundle_sha256===pinnedBundleSHA&&
    Number.isSafeInteger(p.owner_uid)&&p.owner_uid===process.geteuid()&&
    inodeText(p.parent_inode)&&inodeText(p.slot_inode)&&p.parent_inode!==p.slot_inode&&
    Number.isSafeInteger(p.issued_ms)&&p.issued_ms>0&&p.issued_ms<=now&&
    Number.isSafeInteger(p.expires_ms)&&now<p.expires_ms&&p.expires_ms-p.issued_ms<=86400000&&
    portablePathPlan(p.parent,p.slot)!==null,'offline policy shape, scope or lease mismatch');
  const grant=Object.freeze(p);issued.add(grant);return grant;
}

const stat=p=>fs.lstatSync(p,{bigint:true}), fdStat=fd=>fs.fstatSync(fd,{bigint:true});
const proc=fd=>'/proc/self/fd/'+fd;
const fdPath=fd=>fs.realpathSync.native(proc(fd));
const C=fs.constants;
const dirFlags=C.O_RDONLY|C.O_DIRECTORY|C.O_NOFOLLOW;
function openDir(name){
  const before=stat(name);
  reject(before.isDirectory(),'artifact ancestor is not a real directory');
  const fd=fs.openSync(name,dirFlags);
  try{
    const here=fdStat(fd);
    reject(here.isDirectory()&&id(here)===id(before),'artifact ancestor moved');
    return fd;
  }catch(e){fs.closeSync(fd);throw e;}
}
function lockedDirectory(fd,path,want,uid,dev=null){
  const here=fdStat(fd);
  reject(here.isDirectory()&&here.uid===BigInt(uid)&&(here.mode&0o7777n)===0o700n&&
    id(here)===want&&fdPath(fd)===path&&(dev===null||dev===here.dev),'unbound/private directory');
  return here;
}
function mustStillUseGrant(p){
  reject(issued.has(p)&&Date.now()<p.expires_ms,'offline custody unavailable or expired');
}
function openParent(p){
  mustStillUseGrant(p);
  let fd=openDir('/');
  try{
    for(const leaf of portablePathPlan(p.parent,p.slot).parts){
      const next=openDir(proc(fd)+'/'+leaf);
      fs.closeSync(fd);fd=next;
    }
    lockedDirectory(fd,p.parent,p.parent_inode,p.owner_uid);
    return fd;
  }catch(e){fs.closeSync(fd);throw e;}
}
function readExact(fd,name,want,owner,device){
  const file=proc(fd)+'/'+name, l=stat(file);
  const eligible=s=>s.isFile()&&s.dev===device&&s.uid===owner&&s.nlink===1n&&
    (s.mode&0o7777n)===0o400n&&s.size===BigInt(want.bytes);
  reject(eligible(l),'stock source is not an exact private regular file');
  const f=fs.openSync(file,C.O_RDONLY|C.O_NOFOLLOW|C.O_NONBLOCK);
  try{
    const s=fdStat(f);
    reject(eligible(s)&&snap(s)===snap(l),'stock source alias or mutation');
    const body=Buffer.alloc(want.bytes);
    let offset=0;
    while(offset<body.length){
      const n=fs.readSync(f,body,offset,body.length-offset,offset);
      reject(n>0,'truncated source');offset+=n;
    }
    reject(fs.readSync(f,Buffer.alloc(1),0,1,offset)===0&&
      snap(fdStat(f))===snap(s)&&snap(stat(file))===snap(s)&&hash(body)===want.sha256,'stock source bytes changed');
    return new TextDecoder('utf-8',{fatal:true}).decode(body);
  }finally{fs.closeSync(f);}
}

export function readPinnedStockSources(p){
  const parent=openParent(p);let child=null;
  try{
    const a=lockedDirectory(parent,p.parent,p.parent_inode,p.owner_uid);
    child=openDir(proc(parent)+'/'+p.slot);
    const childPath=p.parent+'/'+p.slot;
    const b=lockedDirectory(child,childPath,p.slot_inode,p.owner_uid,a.dev);
    const exactMembers=()=>fs.readdirSync(proc(child)).sort().join('\n')===NAMES.join('\n');
    reject(exactMembers(),'unexpected source-slot members');
    const result=Object.fromEntries(NAMES.map(n=>[n,readExact(child,n,APPROVED[n],a.uid,a.dev)]));
    mustStillUseGrant(p);
    reject(exactMembers()&&snap(lockedDirectory(child,childPath,p.slot_inode,p.owner_uid,a.dev))===snap(b)&&
      id(stat(proc(parent)+'/'+p.slot))===p.slot_inode&&
      snap(lockedDirectory(parent,p.parent,p.parent_inode,p.owner_uid))===snap(a),'source slot changed');
    return Object.freeze({stock:result['SaveSession.html'],presets:result['export_presets.cfg']});
  }finally{if(child!==null)fs.closeSync(child);fs.closeSync(parent);}
}

/* Optional preparation adapter only. The offline test never calls this or writes.
 * Make a new child inside the verified owner directory; never accept a data path. */
export function allocateSyntheticChild(p){
  const parent=openParent(p);let fd=null;
  try{
    const a=lockedDirectory(parent,p.parent,p.parent_inode,p.owner_uid);
    const created=fs.mkdtempSync(proc(parent)+'/qa-synthetic-');
    const leaf=created.split('/').at(-1);
    reject(/^qa-synthetic-[A-Za-z0-9]{6,40}$/.test(leaf),'unexpected new scratch leaf');
    fd=openDir(proc(parent)+'/'+leaf);
    const owned=id(fdStat(fd)), path=p.parent+'/'+leaf;
    lockedDirectory(fd,path,owned,p.owner_uid,a.dev);
    lockedDirectory(parent,p.parent,p.parent_inode,p.owner_uid);
    let done=false;
    return Object.freeze({directory:path,inode:owned,closeEmpty(){
      if(done)return;
      done=true;
      try{
        lockedDirectory(parent,p.parent,p.parent_inode,p.owner_uid);
        lockedDirectory(fd,path,owned,p.owner_uid,a.dev);
        reject(id(stat(proc(parent)+'/'+leaf))===owned&&fs.readdirSync(proc(fd)).length===0,
          'scratch not the exact empty child');
        fs.rmdirSync(proc(parent)+'/'+leaf);
      }finally{fs.closeSync(fd);fs.closeSync(parent);}
    }});
  }catch(e){if(fd!==null)fs.closeSync(fd);fs.closeSync(parent);throw e;}
}
