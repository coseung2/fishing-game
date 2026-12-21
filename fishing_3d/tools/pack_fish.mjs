// node pack_fish.mjs CACHE/worldfish OUTPUT_DIR CACHE/fishkit
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {createRequire} from 'node:module';
import {resolve} from 'node:path';
const [src,out,libs]=process.argv.slice(2);
const req=createRequire(resolve(libs,'package.json'));
const {NodeIO}=req('@gltf-transform/core');
const {dedup,prune,simplify}=req('@gltf-transform/functions');
const {MeshoptSimplifier}=req('meshoptimizer'); await MeshoptSimplifier.ready;
const io=new NodeIO().registerExtensions(req('@gltf-transform/extensions').ALL_EXTENSIONS);mkdirSync(out,{recursive:true});let count=0,bytes=0;
for(const item of JSON.parse(readFileSync(src+'/manifest.json'))){
 if(!item.sha256||!/^\w+$/.test(item.id))throw Error(item.id);
 const doc=await io.readBinary(readFileSync(`${src}/${item.id}/source.glb`));
 const p=doc.getRoot().listMeshes()[0].listPrimitives()[0];
 for(const sem of p.listSemantics())if(sem.startsWith('_'))p.setAttribute(sem,null);
 await doc.transform(dedup(),prune(),simplify({simplifier:MeshoptSimplifier,ratio:.52,error:.003}));
 const position=p.getAttribute('POSITION').getArray(),uv=p.getAttribute('TEXCOORD_0').getArray(),idx=new Uint32Array(p.getIndices().getArray());
 const tex=p.getMaterial().getBaseColorTexture().getImage();
 const min=p.getAttribute('POSITION').getMin([]),max=p.getAttribute('POSITION').getMax([]);const extent=Math.max(...max.map((v,i)=>v-min[i]));
 for(let i=0;i<position.length;i++)position[i]=(position[i]-(max[i%3]+min[i%3])/2)/extent;
 for(let i=0;i<idx.length;i+=3)[idx[i+1],idx[i+2]]=[idx[i+2],idx[i+1]];
 const chunks=[];for(const a of [position,uv,idx,tex]){const n=Buffer.alloc(4);n.writeUInt32LE(a.byteLength);chunks.push(n,Buffer.from(a.buffer,a.byteOffset,a.byteLength));}
 const data=Buffer.concat(chunks);writeFileSync(`${out}/${item.id}.bin`,data);bytes+=data.length;count++;
}console.log('PACKED',count,bytes);
