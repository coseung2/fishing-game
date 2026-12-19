/* Sole entry: synthetic, offline, no listener or process launch. */
import fs from 'node:fs';
import {createHash} from 'node:crypto';
import {fileURLToPath} from 'node:url';

const MANIFEST='SHA256SUMS';
const names=['README.md','PROVENANCE.md','approved_temp_slot.mjs','cold_owner_guard.mjs',
  'compose_private_qa.mjs','compose_private_qa_tests.mjs','durable_lab_issuer.mjs',
  'fresh_lab_browser.js','fresh_lab_candidate.mjs','portable_qa.mjs','stock_stream.mjs'].sort();
const check=(ok,m)=>{if(!ok)throw new Error(m);};
const sha=x=>createHash('sha256').update(x).digest('hex');
const pinValid=x=>typeof x==='string'&&x.length===64&&/^[0-9a-f]{64}$/.test(x)&&!/^0+$/.test(x);
const stamp=s=>[s.dev,s.ino,s.uid,s.nlink,s.size,s.mode,s.mtimeNs,s.ctimeNs].map(String).join(':');
const C=fs.constants;
const url=s=>'data:text/javascript;base64,'+Buffer.from(s).toString('base64');

function boundedMember(dirfd,name,dev){
  const file='/proc/self/fd/'+dirfd+'/'+name;
  const before=fs.lstatSync(file,{bigint:true});
  check(before.isFile()&&before.nlink===1n&&before.dev===dev&&before.size>0n&&before.size<=65536n,'unsafe bundle member');
  const fd=fs.openSync(file,C.O_RDONLY|C.O_NOFOLLOW|C.O_NONBLOCK);
  try{
    const seen=fs.fstatSync(fd,{bigint:true});
    check(stamp(before)===stamp(seen),'bundle member moved');
    const data=Buffer.alloc(Number(seen.size));let i=0;
    while(i<data.length){const n=fs.readSync(fd,data,i,data.length-i,i);check(n>0,'bundle short read');i+=n;}
    check(fs.readSync(fd,Buffer.alloc(1),0,1,i)===0&&stamp(fs.fstatSync(fd,{bigint:true}))===stamp(seen)&&
      stamp(fs.lstatSync(file,{bigint:true}))===stamp(seen),'bundle member changed');
    return data;
  }finally{fs.closeSync(fd);}
}
function readCapsule(pinned){
  const root=fileURLToPath(new URL('.',import.meta.url)).replace(/\/$/,'');
  const fd=fs.openSync(root,C.O_RDONLY|C.O_DIRECTORY|C.O_NOFOLLOW);
  try{
    const r=fs.fstatSync(fd,{bigint:true});
    check(r.isDirectory()&&fs.realpathSync.native('/proc/self/fd/'+fd)===root,'capsule root alias');
    const manifest=boundedMember(fd,MANIFEST,r.dev);
    check(sha(manifest)===pinned,'bundle manifest not independently pinned');
    const rows=new TextDecoder('utf-8',{fatal:true}).decode(manifest).split('\n');
    check(rows.pop()===''&&rows.length===names.length,'invalid exact manifest closure');
    const read={};
    for(let i=0;i<rows.length;i++){
      const row=/^([0-9a-f]{64})  ([A-Za-z0-9_.-]+)$/.exec(rows[i]);
      check(row&&row[2]===names[i],'invalid manifest name or order');
      const file=boundedMember(fd,names[i],r.dev);
      check(sha(file)===row[1],'unreviewed bundle bytes');
      read[names[i]]=new TextDecoder('utf-8',{fatal:true}).decode(file);
    }
    check(stamp(fs.fstatSync(fd,{bigint:true}))===stamp(r)&&fs.realpathSync.native('/proc/self/fd/'+fd)===root,
      'capsule root changed');
    return Object.freeze(read);
  }finally{fs.closeSync(fd);}
}

async function main(){
  const e=process.env;
  const pinnedBundleSHA=e.SANBIT_QA_BUNDLE_SHA256,pinnedPayloadSHA=e.SANBIT_QA_CUSTODY_SHA256;
  const pinnedReviewerRaw=e.SANBIT_QA_REVIEW_KEY,compactEnvelope=e.SANBIT_QA_CUSTODY_ENVELOPE;
  check(process.platform==='linux'&&process.versions.node.split('.')[0]==='24','unsupported Linux/Node 24 capability');
  check(process.argv.length===3&&process.argv[2]==='--synthetic-only','explicit offline mode required');
  check(pinValid(pinnedBundleSHA)&&pinValid(pinnedPayloadSHA)&&pinValid(pinnedReviewerRaw)&&
    typeof compactEnvelope==='string'&&compactEnvelope.length>0&&compactEnvelope.length<=8192,'independent approval pins missing');
  const files=readCapsule(pinnedBundleSHA);
  const guard=await import(url(files['approved_temp_slot.mjs']));
  const p=guard.verifyPortableCustody({compactEnvelope,pinnedPayloadSHA,pinnedReviewerRaw,pinnedBundleSHA});
  const stock=guard.readPinnedStockSources(p);
  const streamURL=url(files['stock_stream.mjs']), one="from './stock_stream.mjs';";
  const composer=files['compose_private_qa.mjs'];
  check(composer.split(one).length===2,'reviewed closed module link absent');
  const [M,S,L,T]=await Promise.all([
    import(url(composer.replace(one,"from '"+streamURL+"';"))),
    import(streamURL),import(url(files['durable_lab_issuer.mjs'])),import(url(files['compose_private_qa_tests.mjs']))
  ]);
  console.log('SANBIT_OFFLINE_COMPOSITION_SYNTHETIC_ONLY; no disk issuer, browser, socket or player data');
  T.installCompositionTests(M,S,L,{
    assembler:files['fresh_lab_candidate.mjs'],
    fresh:files['fresh_lab_browser.js'],
    cold:files['cold_owner_guard.mjs'],
    ...stock
  });
}

try{await main();}
catch(_){console.error('HOLD: offline bundle, source custody or approval prerequisites do not match. Nothing live was started.');process.exitCode=2;}
