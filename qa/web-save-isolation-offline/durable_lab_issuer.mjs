/* Portable SQLite RAM edition. Not a durable issuer; never opens a file. */
import {DatabaseSync} from 'node:sqlite';
import {createHash, createPublicKey, randomBytes, verify} from 'node:crypto';

export const ORIGIN='http://127.0.0.1:18746', LEGACY='http://127.0.0.1:18745', ROUTE='/lab/index.html';
export const MODES=Object.freeze({fresh:'fresh-owner-only',reopen:'reopen-existing-owner'});
export const KEYS=Object.freeze(['v1_primary','v1_backup','v2_primary','v2_backup']);
const BASE='@3d89d4ef34485a93629db671a68a7ca8e24e6d6c';
const MARKERS=['sanbit-owned-fresh-lab-v1'+BASE,'sanbit-owned-fresh-lab-v2'+BASE];
const APP=0x534c4232, VERSION=2, MAX_EVENTS=4096;
const SQL={
  head:"CREATE TABLE lab_head (id INTEGER PRIMARY KEY CHECK(id=1), enrollment TEXT NOT NULL, provision_signature TEXT NOT NULL, spent INTEGER NOT NULL CHECK(spent IN (0,1)), seq INTEGER NOT NULL CHECK(seq>=0), checkpoint TEXT, checkpoint_signature TEXT)",
  event:"CREATE TABLE lab_event (allowance TEXT PRIMARY KEY, challenge TEXT NOT NULL UNIQUE, mode TEXT NOT NULL, request_sha TEXT NOT NULL, consumption_sha TEXT NOT NULL UNIQUE, seq INTEGER NOT NULL, head_sha TEXT) WITHOUT ROWID"
};
const shape=(x,keys)=>x&&typeof x==='object'&&!Array.isArray(x)&&Object.keys(x).length===keys.length&&
  keys.every(k=>Object.hasOwn(x,k));
export const hex=(x,n=64)=>typeof x==='string'&&x.length===n&&/^[a-f0-9]+$/.test(x)&&!/^0+$/.test(x);
const int=(n,low=0,high=Number.MAX_SAFE_INTEGER)=>Number.isSafeInteger(n)&&n>=low&&n<=high;
const check=(ok,why)=>{if(!ok)throw Error(why);};
export const sha=x=>createHash('sha256').update(x).digest('hex');
export const canonical=x=>JSON.stringify(normalize(x));
function normalize(x) {
  if(x===null||typeof x==='string'||typeof x==='boolean'||int(x))return x;
  check(x&&typeof x==='object'&&!Array.isArray(x),'noncanonical model');
  return Object.fromEntries(Object.keys(x).sort().map(k=>[k,normalize(x[k])]));
}
const key=x=>createPublicKey({format:'der',type:'spki',key:Buffer.concat([
  Buffer.from('302a300506032b6570032100','hex'),Buffer.from(x,'hex')
])});
const verifySig=(pub,payload,sig)=>hex(sig,128)&&verify(null,Buffer.from(payload),pub,Buffer.from(sig,'hex'));
const hashFields=['bundle_sha256','profile_sha256','socket_sha256','provision_sha256',
  'engine_js_sha256','authority_public_raw','reservation_public_raw','owner_sha256','ledger_slot_sha256'];
const reqFields=['version','launcher_instance_sha256','marker','origin','legacy_origin','route','challenge',
  'bundle_sha256','profile_sha256','socket_sha256','provision_sha256','engine_js_sha256','authority_public_raw'];

function trust(rootPublicRaw,signedEnrollment) {
  check(hex(rootPublicRaw)&&shape(signedEnrollment,['payload','signature'])&&
        typeof signedEnrollment.payload==='string'&&signedEnrollment.payload.length<=4096,'trust input');
  const root=key(rootPublicRaw);
  check(verifySig(root,signedEnrollment.payload,signedEnrollment.signature),'bad enrollment signature');
  const enrollment=JSON.parse(signedEnrollment.payload);
  const fields=['schema','stage','marker','origin','legacy_origin','route',...hashFields];
  check(shape(enrollment,fields)&&canonical(enrollment)===signedEnrollment.payload&&
    enrollment.schema==='sanbit-lab-enrollment-v2'&&enrollment.stage==='verified-new-disposable-owner'&&
    MARKERS.includes(enrollment.marker)&&enrollment.origin===ORIGIN&&enrollment.legacy_origin===LEGACY&&
    enrollment.route===ROUTE&&hashFields.every(k=>hex(enrollment[k]))&&
    new Set([...hashFields.map(k=>enrollment[k]),rootPublicRaw]).size===hashFields.length+1,'wrong enrollment');
  return Object.freeze({root,issuer:key(enrollment.reservation_public_raw),owner:enrollment.owner_sha256,
    enrollment:Object.freeze(enrollment),scopeSha:sha(signedEnrollment.payload),
    enrollmentBody:signedEnrollment.payload,enrollmentSignature:signedEnrollment.signature});
}
function signed(raw,t,limit=8192) {
  check(shape(raw,['payload','signature'])&&typeof raw.payload==='string'&&
    Buffer.byteLength(raw.payload)<=limit&&verifySig(t.root,raw.payload,raw.signature),'untrusted signed datum');
  const j=JSON.parse(raw.payload);
  check(canonical(j)===raw.payload,'signed payload is not canonical');
  return j;
}
export function validateInventory(s) {
  check(shape(s,KEYS),'snapshot keys');
  for(const x of Object.values(s)) {
    if(shape(x,['state'])&&x.state==='absent')continue;
    check(shape(x,['state','bytes','sha256'])&&x.state==='present'&&
      int(x.bytes,1,8*1024*1024)&&hex(x.sha256)&&x.sha256!==sha(''),'snapshot entry');
  }
  check(s.v1_primary.state==='present'||s.v2_primary.state==='present','empty is not established');
  for(const v of ['v1','v2'])check(s[v+'_backup'].state==='absent'||s[v+'_primary'].state==='present','orphan backup');
  return s;
}
function checkpoint(s,t,now) {
  const p=signed(s,t);
  check(shape(p,['schema','mode','scope_sha256','owner_sha256','seq','previous_sha256','witnessed_ms',
    'witness','transient_paths','files'])&&p.schema==='sanbit-lab-expected-current-v2'&&
    p.mode===MODES.reopen&&p.scope_sha256===t.scopeSha&&p.owner_sha256===t.owner&&
    int(p.seq,1,1_000_000)&&((p.seq===1&&p.previous_sha256===null)||(p.seq>1&&hex(p.previous_sha256)))&&
    int(p.witnessed_ms,1,now)&&p.witness==='external-readonly-exact-current'&&
    p.transient_paths==='all-absent','invalid expected-current checkpoint');
  validateInventory(p.files);
  return p;
}
function schema(db, t, init=false) {
  db.exec('PRAGMA busy_timeout=3000; PRAGMA trusted_schema=OFF; PRAGMA temp_store=MEMORY;');
  if(init) {
    db.exec('BEGIN IMMEDIATE');
    try {
      db.exec('PRAGMA application_id='+APP+'; PRAGMA user_version='+VERSION);
      for(const s of Object.values(SQL)) db.exec(s);
      db.prepare('INSERT INTO lab_head VALUES (1,?,?,0,0,NULL,NULL)').run(t.enrollmentBody,t.enrollmentSignature);
      db.exec('COMMIT');
    } catch(e) { try{db.exec('ROLLBACK');}catch(_){} throw e; }
  }
  check(db.prepare('PRAGMA application_id').get().application_id===APP&&
        db.prepare('PRAGMA user_version').get().user_version===VERSION,'ledger schema ID/version');
  const actual=db.prepare("SELECT type,sql FROM sqlite_schema WHERE sql IS NOT NULL ORDER BY name").all();
  check(actual.length===2&&actual.every(x=>x.type==='table'&&Object.values(SQL).includes(x.sql)), 'unexpected ledger SQL');
  return db;
}
function head(db,t) {
  const row=db.prepare('SELECT * FROM lab_head WHERE id=1').get();
  check(row&&row.enrollment===t.enrollmentBody&&row.provision_signature===t.enrollmentSignature&&
    (row.spent===0||row.spent===1)&&int(row.seq,0,1_000_000)&&
    (row.seq===0?row.checkpoint===null&&row.checkpoint_signature===null:
      row.spent===1&&typeof row.checkpoint==='string'&&hex(row.checkpoint_signature,128)), 'ledger head mismatch');
  return row;
}
function update(spool, change, reread) {
  // Never sign on any open/lock/commit/close/readback ambiguity. No auto-repeat.
  let a=null,b=null;
  try {
    a=spool.open();
    a.exec('BEGIN IMMEDIATE');
    const result=change(a);
    a.exec('COMMIT');
    spool.close(a);
    a=null;
    b=spool.open();
    const read=reread(b,result);
    spool.close(b);
    b=null;
    return read;
  } catch(_) {
    if(a) {try{a.exec('ROLLBACK');}catch(_){} try{spool.close(a);}catch(_){}}
    if(b) {try{spool.close(b);}catch(_){}}
    return null;
  }
}
function makeAuthority(spool,t,{signReceipt,now=Date.now}) {
  check(typeof signReceipt==='function'&&typeof now==='function','receipt authority missing');
  const time=()=>{const n=now();check(int(n,1),'invalid authority clock');return n;};
  const cpOf=(r,n)=>checkpoint({payload:r.checkpoint,signature:r.checkpoint_signature},t,n);
  // Future adapter accepts only an externally signed one-use per-click allowance.
  // The browser request has no authority to nominate owner, profile or checkpoint.
  async function consume(mode, input, allow) {
    let read;
    try {
      const n=time(), fresh=mode===MODES.fresh;
      check(fresh||mode===MODES.reopen,'mode');
      const extras=fresh?[]:['owner_sha256','checkpoint_seq','checkpoint_sha256'];
      check(shape(input,[...reqFields,...extras])&&
        input.version===(fresh?'sanbit-external-fresh-reservation-v1':'sanbit-external-reopen-reservation-v2')&&
        hex(input.launcher_instance_sha256)&&hex(input.challenge)&&
        ['marker','origin','legacy_origin','route','bundle_sha256','profile_sha256','socket_sha256',
          'provision_sha256','engine_js_sha256','authority_public_raw'].every(k=>input[k]===t.enrollment[k])&&
        (fresh||input.owner_sha256===t.owner&&int(input.checkpoint_seq,1,1_000_000)&&hex(input.checkpoint_sha256)),
        'wrong request');
      const q=Object.freeze({...input}), digest=sha(canonical(q));
      const a=signed(allow,t,4096);
      const seq=fresh?0:q.checkpoint_seq, headSha=fresh?null:q.checkpoint_sha256;
      check(shape(a,['schema','mode','scope_sha256','owner_sha256','allowance_sha256',
        'request_sha256','checkpoint_seq','checkpoint_sha256','expires_ms'])&&a.schema==='sanbit-lab-allowance-v2'&&
        a.mode===mode&&a.scope_sha256===t.scopeSha&&a.owner_sha256===t.owner&&hex(a.allowance_sha256)&&
        a.request_sha256===digest&&a.checkpoint_seq===seq&&a.checkpoint_sha256===headSha&&
        int(a.expires_ms,n+1,n+60_000),'wrong allowance');
      const consumed=sha(randomBytes(32));
      read=update(spool,db=>{
        check(time()<a.expires_ms,'allowance expired in queue');
        const r=head(db,t);
        check(db.prepare('SELECT COUNT(*) AS n FROM lab_event').get().n<MAX_EVENTS,'synthetic ledger full');
        if(fresh) {
          check(r.spent===0&&r.seq===0,'not new');
          check(db.prepare('UPDATE lab_head SET spent=1 WHERE id=1 AND spent=0 AND seq=0').run().changes===1,'fresh lost');
        } else {
          check(r.spent===1&&r.seq===seq&&sha(r.checkpoint)===headSha,'no exact current checkpoint');
          cpOf(r,time());
        }
        db.prepare('INSERT INTO lab_event VALUES (?,?,?,?,?,?,?)')
          .run(a.allowance_sha256,q.challenge,mode,digest,consumed,seq,headSha);
        return a.allowance_sha256;
      },(db,id)=>{
        const r=head(db,t), e=db.prepare('SELECT * FROM lab_event WHERE allowance=?').get(id);
        check(e&&e.mode===mode&&e.challenge===q.challenge&&e.request_sha===digest&&e.consumption_sha===consumed&&
          e.seq===seq&&e.head_sha===headSha&&r.spent===1&&r.seq===seq&&time()<a.expires_ms&&
          (fresh||sha(r.checkpoint)===headSha),'post-commit evidence changed');
        return fresh?{
          // Compatible with the sealed previous fresh-only browser gateway.
          status:'durably-consumed-verified-fresh-owner',commitment_sha256:digest,consumption_sha256:consumed
        }:{
          status:'durably-consumed-matching-current-owner',mode,scope_sha256:t.scopeSha,owner_sha256:t.owner,
          allowance_sha256:id,commitment_sha256:digest,consumption_sha256:consumed,
          checkpoint_seq:seq,checkpoint_sha256:headSha,checkpoint_payload:r.checkpoint,
          checkpoint_signature:r.checkpoint_signature,expires_ms:a.expires_ms
        };
      });
      if(!read)return null;
      const payload=canonical(read), signature=await signReceipt(payload);
      if(time()>=a.expires_ms||!verifySig(t.issuer,payload,signature))return null;
      // If a later checkpoint superseded this grant while a signer was pending,
      // burn the old operation rather than emit it as the current one.
      let last;
      const db=spool.open();
      try{last=head(db,t);}finally{spool.close(db);}
      if(last.spent!==1||last.seq!==seq||(seq>0&&sha(last.checkpoint)!==headSha))return null;
      return Object.freeze({...read,signature});
    } catch(_) {return null;}
  }
  function advance(raw) {
    try {
      const c=checkpoint(raw,t,time()), nextSha=sha(raw.payload);
      const exact=Object.freeze({payload:raw.payload,signature:raw.signature});
      const ok=update(spool,db=>{
        const prev=head(db,t);
        check(prev.spent===1&&prev.seq+1===c.seq&&
          (prev.seq===0?c.previous_sha256===null:
           c.previous_sha256===sha(prev.checkpoint)&&c.witnessed_ms>=cpOf(prev,time()).witnessed_ms),
          'stale, skipped, unordered or before fresh spend');
        check(db.prepare('UPDATE lab_head SET seq=?, checkpoint=?, checkpoint_signature=? WHERE id=1 AND seq=?')
          .run(c.seq,exact.payload,exact.signature,prev.seq).changes===1,'advance failed');
        return c.seq;
      },(db,seq)=>{
        const r=head(db,t);check(r.seq===seq&&r.checkpoint===exact.payload&&
          r.checkpoint_signature===exact.signature,'advance readback');
        return {seq,checkpoint_sha256:nextSha};
      });
      return ok;
    } catch(_) {return null;}
  }
  return Object.freeze({scope_sha256:t.scopeSha,fresh:(q,a)=>consume(MODES.fresh,q,a),
    reopen:(q,a)=>consume(MODES.reopen,q,a),advance});
}

export function syntheticSQLiteMemoryForTests(rootPublicRaw,enrollment,hooks) {
  // Real SQLite statements in RAM. Not available from disk or server APIs and
  // not a durability claim. Test callers must label results SYNTHETIC_ONLY.
  const t=trust(rootPublicRaw,enrollment), db=schema(new DatabaseSync(':memory:'),t,true);
  const spool={open:()=>db,close:()=>{}};
  return {api:makeAuthority(spool,t,hooks),close:()=>db.close()};
}
