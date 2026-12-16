import {test} from 'node:test';
import assert from 'node:assert/strict';
import {allowedPath,obsRow,cadenceWindow,cadencePassed,finalCatch} from './probe.mjs';

const host='127.0.0.1:48382';
const row=Object.freeze({seq:1,tick:30,frame:20,records:0,draw_calls:1263,pos:[.31,.57,27],viewport_px:[1280,720],
  reflect_px:[640,360],yaw:.43,power:0,camera:true,root_3d:true,shadow:true,floor:true,assist:true,caught:false,
  screen:'play',phase:'idle',pointer:'drag',method:'gl_compatibility',clock_hz:60,time_scale:1,reflect_mode:4});
test('only exact loopback origin and stock Web export paths',()=>{
  assert.equal(allowedPath('GET','/index.pck',host,host),'index.pck');
  assert.equal(allowedPath('HEAD','/index.audio.worklet.js',host,host),'index.audio.worklet.js');
  assert.equal(allowedPath('GET','/favicon.ico',host,host),'');
  for(const [method,path,header] of [
    ['POST','/index.pck',host],['GET','/index.pck','localhost:48382'],['GET','/index.pck','evil.example'],
    ['GET','/../index.pck',host],['GET','/index%2epck',host],['GET','/index.pck?x=1',host],
    ['GET','/BUILD.json',host],['GET','/stock/index.pck',host],['GET','/constructor',host],
    ['GET','http://127.0.0.1:48382/index.pck',host],['GET','/userfs/default',host],
  ]) assert.equal(allowedPath(method,path,header,host),null);
});
test('clock, actual full render, camera, reflection and aspect fail closed',()=>{
  assert.equal(obsRow(row),row);
  assert.equal(obsRow({...row,viewport_px:[640,360]}).viewport_px[0],640);
  for(const changes of [
    {root_3d:false},{shadow:false},{camera:false},{clock_hz:30},{time_scale:4},{reflect_mode:0},
    {reflect_px:[256,144]},{viewport_px:[640,320]},{method:'mobile'},{tick:-1},{pos:[0,NaN,0]},
    {draw_calls:null},{power:Infinity},{records:NaN},{caught:'true'},
  ]) assert.throws(()=>obsRow({...row,...changes}));
});
test('three fixed windows, median threshold, stall and true draw counters',()=>{
  const projected=(t)=>({...row,tick:row.tick+t,frame:row.frame+37});
  const w=[120,150,220].map(i=>cadenceWindow(row,projected(i),10,124));
  assert.equal(cadencePassed(w),true);
  assert.equal(cadencePassed(w.slice(1)),false);
  assert.equal(cadencePassed([w[0],w[0],w[2]]),false);
  assert.equal(cadencePassed(w.map(x=>({...x,frames:0}))),false);
  assert.throws(()=>cadenceWindow(row,projected(10),10,5000));
  assert.throws(()=>cadenceWindow({...row,draw_calls:0},projected(180),10,100));
  assert.throws(()=>cadenceWindow(projected(2),projected(1),10,100));
});
test('stock catch naturally visits all states, with actual fresh unsaved card',()=>{
  const stages=['charge','flight','wait','bite','fight','lift','result'];
  const card={...row,screen:'result',caught:true};
  assert.equal(finalCatch(stages,card),true);
  assert.equal(finalCatch(stages.slice(1),card),false);
  assert.equal(finalCatch(stages,{...card,records:1}),false);
  assert.equal(finalCatch(stages,{...card,caught:false}),false);
  assert.equal(finalCatch(['charge','flight','charge',...stages.slice(2)],card),false);
});
