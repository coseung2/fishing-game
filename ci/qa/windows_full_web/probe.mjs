// Private hosted-browser QA only. No game methods, state writes, save reads or renderer flags.
import { spawn, spawnSync } from 'node:child_process';
import { createReadStream, lstatSync, mkdtempSync } from 'node:fs';
import { createServer } from 'node:http';
import { once } from 'node:events';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { setTimeout as sleep } from 'node:timers/promises';

const BOOT = 90_000, WARMUP = 15_000, WINDOW = 10_000, STALL = 5_000, RATE = 15;
const WIDTH = 640, HEIGHT = 360;
const MIME = Object.freeze({
  'index.html':'text/html; charset=utf-8', 'index.js':'application/javascript',
  'index.wasm':'application/wasm', 'index.pck':'application/octet-stream', 'index.png':'image/png',
  'index.icon.png':'image/png', 'index.apple-touch-icon.png':'image/png',
  'index.audio.worklet.js':'application/javascript', 'index.audio.position.worklet.js':'application/javascript',
});
const EXPECTED = ['index.html','index.js','index.wasm','index.pck'];
const assert = (x, why) => { if (!x) throw new Error(why); };
const elapsed = () => performance.now();
const finite = x => typeof x === 'number' && Number.isFinite(x);
const count = x => Number.isSafeInteger(x) && x >= 0;
const seq = (x,y) => Array.isArray(x) && x.length === y.length && x.every((n,i) => n === y[i]);
const trim = x => String(x ?? '').replace(/[\n\r\0]/g, ' ').replaceAll('::', ': :').slice(0, 230);
export function allowedPath(method, path, host, expectedHost) {
  if (host !== expectedHost || !['GET','HEAD'].includes(method)) return null;
  if (path === '/favicon.ico') return '';
  const name = path.startsWith('/') ? path.slice(1) : '';
  return Object.hasOwn(MIME, name) ? name : null;
}
export function obsRow(r) {
  const keys = ['seq','tick','frame','records','draw_calls'];
  assert(r && keys.every(k => count(r[k])) && r.seq > 0 &&
         ['pos','viewport_px','reflect_px'].every(k => Array.isArray(r[k]) && r[k].every(finite)) &&
         r.pos.length === 3 && r.viewport_px.length === 2 && r.reflect_px.length === 2 &&
         finite(r.yaw) && finite(r.power) && r.power >= 0 && r.power <= 1 &&
         ['camera','root_3d','shadow','floor','assist','caught'].every(k => typeof r[k] === 'boolean') &&
         ['intro','play','lift','result'].includes(r.screen) &&
         ['idle','charge','flight','wait','bite','fight'].includes(r.phase) &&
         ['idle','drag','pending','locked','lost'].includes(r.pointer),
         'Invalid/missing observer telemetry');
  assert(r.method === 'gl_compatibility' && r.clock_hz === 60 && r.time_scale === 1 &&
         r.camera && r.root_3d && r.shadow && r.reflect_mode === 4 &&
         seq(r.reflect_px,[640,360]) && (seq(r.viewport_px,[WIDTH,HEIGHT]) || seq(r.viewport_px,[1280,720])),
         'Full 3D, viewport, shadows, live reflection or normal clock invariant failed');
  return r;
}
export function cadenceWindow(first,last,seconds,stale) {
  assert(first && last && finite(seconds) && seconds > 0 && finite(stale), 'Missing cadence data');
  assert(last.tick >= first.tick && last.frame >= first.frame && stale < STALL, 'Full-render no-progress cutoff');
  assert(first.draw_calls > 0 && last.draw_calls > 0, 'No positive draw-call proof');
  return { seconds: +seconds.toFixed(2), ticks: last.tick-first.tick, frames: last.frame-first.frame,
    tick_hz: +((last.tick-first.tick)/seconds).toFixed(2),
    frame_hz: +((last.frame-first.frame)/seconds).toFixed(2), final_draw_calls: last.draw_calls };
}
export function cadencePassed(w) {
  return w.length === 3 && w.every(x => x.seconds >= 9.95 && x.frames > 0 && x.ticks > 0) &&
    w.map(x=>x.tick_hz).sort((x,y)=>x-y)[1] >= RATE;
}
export function finalCatch(order, r) {
  return seq(order,['charge','flight','wait','bite','fight','lift','result']) &&
    r.screen === 'result' && r.phase === 'idle' && r.caught && !r.records;
}

async function loopback(web) {
  const served = new Set();
  let host;
  const server = createServer((req,res) => {
    const name = allowedPath(req.method,req.url,req.headers.host,host);
    if (name === '' ) return res.writeHead(204).end();
    if (name === null) return res.writeHead(404).end();
    const path = join(web,name);
    const info = lstatSync(path,{throwIfNoEntry:false});
    if (!info?.isFile() || info.isSymbolicLink()) return res.writeHead(404).end();
    res.writeHead(200, {
      'Content-Type':MIME[name], 'Content-Length':info.size, 'Cache-Control':'no-store',
      // Existing stock JavaScriptBridge.eval needs unsafe-eval; never loads external code.
      'Content-Security-Policy':"default-src 'none'; connect-src 'self' blob:; script-src 'self' 'unsafe-inline' 'unsafe-eval' blob:; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; media-src 'self' blob:; worker-src 'self' blob:; frame-src 'none'; object-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
      'Cross-Origin-Opener-Policy':'same-origin', 'Cross-Origin-Embedder-Policy':'require-corp',
      'Cross-Origin-Resource-Policy':'same-origin', 'X-Content-Type-Options':'nosniff',
    });
    if (req.method === 'HEAD') return res.end();
    res.on('finish', () => served.add(name));
    createReadStream(path).on('error',() => res.destroy()).pipe(res);
  });
  server.listen(0,'127.0.0.1');
  await once(server,'listening');
  host = '127.0.0.1:'+server.address().port;
  return {server,served,origin:'http://'+host};
}

const pixelSample = "new Promise(res=>{const g=new OffscreenCanvas(64,36).getContext('2d');let n=0;" +
  "const read=()=>{g.drawImage(document.querySelector('#canvas'),0,0,64,36);" +
  "const d=g.getImageData(0,0,64,36).data;if(d.some((x,i)=>i%4!==3&&x>15)||++n===3)res(Array.from(d));" +
  "else requestAnimationFrame(read)};requestAnimationFrame(read)})";
const webState = "(()=>{const c=document.querySelector('#canvas');if(!c||document.querySelector('#status'))return null;" +
  "const gl=c.getContext('webgl2');const ext=gl?.getExtension('WEBGL_debug_renderer_info');" +
  "const rect=c.getBoundingClientRect();return {alive:!!gl&&!gl.isContextLost()," +
  "version:gl?.getParameter(gl.VERSION),renderer:ext&&gl.getParameter(ext.UNMASKED_RENDERER_WEBGL)," +
  "vendor:ext&&gl.getParameter(ext.UNMASKED_VENDOR_WEBGL),canvas:[c.width,c.height]," +
  "css:[rect.width,rect.height],dpr:devicePixelRatio,focus:document.hasFocus()&&document.visibilityState==='visible'," +
  "lock:!!document.pointerLockElement}})()";

async function withBrowser(lanes,web,profileParent,observe,body) {
  const profile = mkdtempSync(join(profileParent,observe?'observed-':'stock-'));
  const {server,served,origin} = await loopback(web);
  // Only the reviewed Python child opens the two Win32 anonymous HANDLE pipes.
  // The helper's standard input/output carry the same byte-transparent CDP stream.
  const {label,exe,python,bridge,tempRoot}=lanes;
  const child = spawn(python,['-IB',bridge,'--serve',label,exe,tempRoot,profile],
    {cwd:profile,windowsHide:true,stdio:['pipe','pipe','pipe']});
  const command=child.stdin,response=child.stdout;
  const closed = new Promise(ok => child.once('close',ok));
  let session, id=0, buffer='', failure=null, transport=null, row=null, progress=null;
  let engine=false, gfx='', stdoutErrors=0, lastReceived=elapsed();
  const pending=new Map();
  const fail = (why) => {
    transport=why;
    for(const p of pending.values()){clearTimeout(p.timer);p.reject(new Error(why));}
    pending.clear();
  };
  child.on('error',()=>fail('Installed browser failed to launch'));
  child.on('exit',()=>fail('Installed browser exited'));
  const marks=[];
  let errBuffer='';
  child.stderr.setEncoding('utf8').on('data',chunk=>{
    const parts=(errBuffer+chunk).split('\n');
    errBuffer=parts.pop();
    if(errBuffer.length>512)errBuffer='';
    for(const part of parts){
      const prefix='WINDOWS_NATIVE_PIPE ';
      if(!part.startsWith(prefix)||part.length>240||marks.length>=12)continue;
      try{
        const {stage,winerror}=JSON.parse(part.slice(prefix.length));
        if(typeof stage==='string' && /^[a-z-]{3,32}$/.test(stage) &&
           (winerror===undefined || (count(winerror) && winerror<65536))){
          marks.push(stage+(winerror?':'+winerror:''));
        }
      }catch{}
    }
  });
  command.on('error',()=>fail('Bridge command pipe closed'));
  response.on('error',()=>fail('Bridge response pipe closed'));
  response.setEncoding('utf8').on('data',chunk=>{
    const parts=(buffer+chunk).split('\0');
    buffer=parts.pop();
    if(buffer.length>2_000_000){fail('Browser pipe frame was oversized');return;}
    for(const part of parts){
      if(!part)continue;
      let m;
      try{m=JSON.parse(part);}catch{fail('Malformed browser pipe JSON');return;}
      if(pending.has(m.id)){
        const p=pending.get(m.id);
        pending.delete(m.id);clearTimeout(p.timer);
        m.error ? p.reject(new Error(trim(m.error.message))) : p.ok(m.result);
        continue;
      }
      if(m.sessionId!==session) continue;
      const d=m.params??{};
      if(m.method==='Runtime.exceptionThrown') failure='Browser page exception';
      if(m.method==='Network.requestWillBeSent' && ![origin+'/', 'blob:'+origin+'/', 'data:'].some(x=>d.request?.url.startsWith(x))) failure='Page attempted a non-loopback external request';
      if(m.method==='Runtime.consoleAPICalled'){
        const line=(d.args??[]).map(x=>x.value??x.description??'').join(' ');
        if(line.startsWith('Godot Engine v4.6.1.stable.official.14d19694e')) engine=true;
        if(line.startsWith('OpenGL API')&&line.includes('WebGL 2.0')) gfx=trim(line);
        if(d.type==='error'||/ERROR:|WebGL: INVALID_|CONTEXT_LOST_WEBGL/.test(line)) stdoutErrors++;
        if(line.startsWith('WINDOWS_WEB_OBS ')){
          if(!observe){failure='Stock build unexpectedly ran the QA observer';continue;}
          try{
            const r=obsRow(JSON.parse(line.slice('WINDOWS_WEB_OBS '.length)));
            if(row) assert(r.seq===row.seq+1&&r.tick>=row.tick&&r.frame>=row.frame,'Observer reset/dropped event');
            lastReceived=elapsed();
            if(!row||r.tick>row.tick) progress=lastReceived;
            row=r;
          }catch(e){failure=trim(e.message);}
        }
      }
    }
  });
  function cmd(method,params={},max=14_000,ignore=false){
    if(transport||(!ignore&&failure))throw new Error(transport||failure);
    return new Promise((ok,reject)=>{
      const n=++id;
      const timer=setTimeout(()=>{pending.delete(n);reject(new Error('Browser deadline: '+method));},max).unref();
      pending.set(n,{ok,reject,timer});
      const top=/^(Browser|SystemInfo|Target)\./.test(method);
      command.write(JSON.stringify({id:n,method,params,...(top?{}:{sessionId:session})})+'\0');
    });
  }
  function healthy(){
    assert(!transport&&!failure&&!stdoutErrors, transport||failure||
      'Godot/browser reported rendering or runtime errors ('+stdoutErrors+')');
  }
  async function ev(expression,max){
    const {result,exceptionDetails}=await cmd('Runtime.evaluate',{expression,returnByValue:true,awaitPromise:true},max);
    assert(!exceptionDetails,'Browser evaluation rejected');
    return result?.value;
  }
  async function until(predicate,ms,label,pause=40){
    const end=elapsed()+ms;
    do{healthy();const r=await predicate();if(r)return r;await sleep(pause);}while(elapsed()<end);
    throw new Error('Timed out: '+label);
  }
  const keyMap={Enter:13,ArrowLeft:37,ArrowRight:39,KeyA:65,KeyD:68,KeyS:83};
  function key(code,down){
    const vk=keyMap[code];
    assert(vk,'Unapproved game key');
    return cmd('Input.dispatchKeyEvent',{type:down?'rawKeyDown':'keyUp',code,
      key:code.startsWith('Key')?code[3].toLowerCase():code,windowsVirtualKeyCode:vk});
  }
  const mouse=(down) => cmd('Input.dispatchMouseEvent',{type:down?'mousePressed':'mouseReleased',
    x:320,y:180,button:'left',buttons:down?1:0,clickCount:1});
  async function frame(previous){
    const bytes=await ev(pixelSample,12_000);
    assert(bytes?.length===64*36*4,'No usable real WebGL pixels');
    let changed=0;
    const bins=new Set();
    for(let i=0;i<bytes.length;i+=4){
      bins.add(((bytes[i]>>3)<<10)|((bytes[i+1]>>3)<<5)|(bytes[i+2]>>3));
      if(previous&&Math.abs(bytes[i]-previous[i])+Math.abs(bytes[i+1]-previous[i+1])+Math.abs(bytes[i+2]-previous[i+2])>28) changed++;
    }
    assert(bins.size>=12&&(!previous||changed>=100),'Blank or indistinguishable full Web frame');
    return {bytes,bins:bins.size,changed};
  }
  try{
    let browser;
    try{ browser=await cmd('Browser.getVersion'); }
    catch(error){throw new Error('Explicit Windows HANDLE CDP startup not proven: '+trim(error.message)+' ['+marks.join(',')+']');}
    const {targetId}=await cmd('Target.createTarget',{url:'about:blank'});
    ({sessionId:session}=await cmd('Target.attachToTarget',{targetId,flatten:true}));
    for(const name of ['Page','Runtime','Log','Network'])await cmd(name+'.enable');
    await cmd('Page.bringToFront');
    await cmd('Emulation.setDeviceMetricsOverride',{width:WIDTH,height:HEIGHT,deviceScaleFactor:1,mobile:false});
    const result=await cmd('Page.navigate',{url:origin+'/index.html'});
    assert(!result.errorText,'Cannot open the private loopback game');
    const ready=await until(async()=>engine && gfx && EXPECTED.every(x=>served.has(x)) && await ev(webState),
      BOOT,'engine/WebGL2 and all four exact exports',150);
    assert(ready?.alive&&ready.focus&&!ready.lock&&ready.dpr===1&&seq(ready.canvas,[WIDTH,HEIGHT])&&
      seq(ready.css,[WIDTH,HEIGHT])&&typeof ready.renderer==='string'&&ready.renderer.length>0,
      'Missing measurable WebGL2 backend, focused unlocked canvas or exact 640x360');
    await body({key,mouse,frame,until,healthy,get:()=>row,stale:()=>elapsed()-(progress??lastReceived),
      boot:{transport:'win32-anonymous-handle',browser:trim(browser.product), revision:trim(browser.revision),
        platform_ua:trim(browser.userAgent), renderer:trim(ready.renderer),vendor:trim(ready.vendor),version:trim(ready.version),gfx,
        viewport:[WIDTH,HEIGHT], dpr:1}});
  }finally{
    try{await cmd('Browser.close',{},1300,true);}catch{}
    if(child.exitCode===null&&child.signalCode===null){
      await Promise.race([closed,sleep(3000)]);
      if(child.exitCode===null&&child.signalCode===null&&child.pid){
        if(process.platform==='win32') spawnSync(join(process.env.SystemRoot,'System32','taskkill.exe'),
          ['/pid',String(child.pid),'/t','/f'],{windowsHide:true,stdio:'ignore',timeout:4000});
        else child.kill('SIGKILL');
      }
    }
    server.close();
    server.closeAllConnections();
    await Promise.race([closed,sleep(5000)]);
  }
}

async function enter(b){await b.key('Enter',true);await b.key('Enter',false);}
const waitRow=(b,f,ms,label) => b.until(()=>{const x=b.get();return x&&f(x)?x:null;},ms,label,25);
async function holdTo(b,code,test,ms,label) {
  await b.key(code,true);
  try{return await waitRow(b,test,ms,label);}
  finally{await b.key(code,false);}
}
async function oneCatch(b,report){
  const ordered=['charge','flight','wait','bite','fight','lift','result'];
  const transitions=[];
  report.stages=transitions;
  const observe = (row) => transitions.push(row?.screen==='play'?row.phase:row?.screen);
  let r=b.get();
  assert(r?.screen==='play'&&r.phase==='idle'&&r.pointer==='drag'&&r.floor&&r.assist&&!r.records&&
    Math.abs(r.pos[0]-.31)<.22&&Math.abs(r.pos[2]-27)<.22&&Math.abs(r.yaw-.43)<.04, 'Changed normal starting pose/input setup');
  for(let i=0;i<3&&Math.abs(r.yaw)>.052;i++){
    const sign=Math.sign(r.yaw), k=sign>0?'ArrowRight':'ArrowLeft';
    await holdTo(b,k, x=>sign*x.yaw<.03,4000,'turn toward the original dock');
    const before=b.get().seq;
    r=await waitRow(b,x=>x.seq>=before+2,4500,'settled natural heading');
  }
  assert(Math.abs(r.yaw)<=.072,'Natural dock heading outside the predeclared window');
  await holdTo(b,'KeyS',x=>x.pos[2]>=35.62&&x.floor,30_000,'walk from spawn along the existing dock');
  const before=b.get().seq;
  r=await waitRow(b,x=>x.seq>=before+3,4500,'settled real dock position');
  if(Math.abs(r.pos[0])>.26){
    await holdTo(b,r.pos[0]>0?'KeyA':'KeyD',x=>Math.abs(x.pos[0])<.19,5000,'center on dock');
    const center=b.get().seq;
    r=await waitRow(b,x=>x.seq>=center+3,4500,'settled centered position');
  }
  assert(r.floor&&Math.abs(r.pos[0])<.5&&r.pos[2]>=35.5&&r.pos[2]<=36.25&&r.phase==='idle',
    'Did not walk to legal dock cast pose');
  report.dock_pose={pos:r.pos,yaw:r.yaw};
  // Actual stationary cast, tap-to-hook, separate native hold in the stock drag path. No repeat cast.
  await b.mouse(true);
  report.attempts=1;
  try{
    r=await waitRow(b,x=>x.screen==='play'&&x.phase==='charge'&&x.power>=.38,6000,'actual stationary mouse charge');
    observe(r);
  }finally{await b.mouse(false);}
  r=await waitRow(b,x=>x.phase==='flight',6000,'accepted unseeded flight');observe(r);
  assert(r.power>=.38&&r.power<=.51,'Charge outside the fixed window');
  report.power=r.power;
  observe(await waitRow(b,x=>x.phase==='wait',6000,'natural flight to water'));
  observe(await waitRow(b,x=>x.phase==='bite',24_000,'natural unseeded bite'));
  await b.mouse(true);
  await b.mouse(false);
  observe(await waitRow(b,x=>x.phase==='fight',4500,'natural bite tap hooks the fish'));
  await b.mouse(true);
  try{
    r=await waitRow(b,x=>x.screen==='lift'||x.screen==='result'||x.phase==='idle',70_000,'one ordinary assist reel');
    assert(r.screen==='lift','Cast missed the genuine lift, fish escaped or line broke');
    observe(r);
  }finally{await b.mouse(false);}
  const card=await waitRow(b,x=>x.screen==='result'&&x.caught,12_000,'real catch-card result');
  observe(card);
  assert(finalCatch(transitions,card),'Missing phase, card or neutral fresh records proof');
  const image=await b.frame();
  report.result_bins=image.bins;
  assert(seq(transitions,ordered),'Wrong catch event order');
}

async function run(label,exe,stock,observed,work,python,bridge,tempRoot){
  const lanes={label,exe,python,bridge,tempRoot};
  const report={browser_label:label, windows:[], attempts:0, stock:false, observed:false};
  try{
    await withBrowser(lanes,stock,work,false,async b=>{
      report.stock_backend=b.boot;
      const title=await b.frame();await enter(b);
      // Allow real readback for the unlocked title→play transition. No observer in this build.
      const play=await b.until(async()=>{try{return await b.frame(title.bytes);}catch{return null;}},
        20_000,'distinct stock gameplay frame',100);
      report.stock_palette={title:title.bins,play:play.bins,changed:play.changed};
      report.stock=true;
    });
    await withBrowser(lanes,observed,work,true,async b=>{
      report.observed_backend=b.boot;
      assert(report.stock_backend.renderer===b.boot.renderer&&report.stock_backend.version===b.boot.version,
        'Observed build changed browser WebGL backend');
      await waitRow(b,x=>x.screen==='intro'&&x.records===0,9500,'passive title and empty isolated profile');
      await enter(b);
      await waitRow(b,x=>x.screen==='play'&&x.phase==='idle'&&x.pointer==='drag',9500,'ordinary Enter to play');
      report.engine_logical_view=b.get().viewport_px;
      const until=elapsed()+WARMUP;
      while(elapsed()<until){b.healthy();await sleep(75);}
      for(let i=0;i<3;i++){
        const before=b.get(), start=elapsed();
        while(elapsed()-start<WINDOW){
          b.healthy();
          if(b.stale()>=STALL){
            report.partial={seconds:+((elapsed()-start)/1000).toFixed(2),ticks:b.get().tick-before.tick,
              frames:b.get().frame-before.frame,last_draw_calls:b.get().draw_calls};
            throw new Error('Full-render no-progress cutoff (5s)');
          }
          assert(b.get().screen==='play'&&b.get().phase==='idle'&&b.get().draw_calls>0,
            'Non-stock rendering, missing draw calls or unexpected input during fixed measurement');
          await sleep(55);
        }
        report.windows.push(cadenceWindow(before,b.get(),(elapsed()-start)/1000,b.stale()));
      }
      assert(cadencePassed(report.windows),'Full-render throughput below 15 observed physics ticks/s median');
      report.observed=true;
      if(label==='chrome') await oneCatch(b,report);
      report.status=label==='chrome'?'stock-and-one-genuine-catch':'stock-and-cadence-only';
    });
  }catch(e){report.status='blocked';report.reason=trim(e.message);}
  console.log('WINDOWS_FULL_WEB_RESULT',JSON.stringify(report));
  return report.status==='blocked'?1:0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const [label,exe,stock,observed,work,python,bridge,tempRoot]=process.argv.slice(2);
  assert(process.platform==='win32' && process.argv.length===10 && ['chrome','edge'].includes(label) && work && tempRoot,'Need exact Windows private bridge and both exports');
  process.exitCode=await run(label,exe,stock,observed,work,python,bridge,tempRoot);
}
