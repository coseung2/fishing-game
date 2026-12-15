// QA only: uninstrumented release, trusted Chromium input and read-only IndexedDB.
import { spawn } from 'node:child_process';
import { createReadStream, statSync } from 'node:fs';
import { createServer } from 'node:http';
import { once } from 'node:events';
import { join } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';

const [chrome, web, profile] = process.argv.slice(2);
if (!profile) throw new Error('Chrome, release directory and fresh profile path required.');
const served = new Set();
const mime = { html: 'text/html', js: 'application/javascript', wasm: 'application/wasm', png: 'image/png', pck: 'application/octet-stream' };
const server = createServer((req, res) => {
  if (req.url === '/favicon.ico') return res.writeHead(204).end();
  const file = /^\/(index(?:\.[a-z-]+)*\.(html|js|wasm|png|pck))$/.exec(req.url);
  const path = file && join(web, file[1]);
  const info = path && statSync(path, { throwIfNoEntry: false });
  if (req.method !== 'GET' || !info?.isFile()) return res.writeHead(404).end();
  res.writeHead(200, {
    'Content-Type': mime[file[2]], 'Content-Length': info.size, 'Cache-Control': 'no-store',
    'Content-Security-Policy': "default-src 'self' blob: data: 'unsafe-inline' 'unsafe-eval'; object-src 'none'; frame-src 'none'; base-uri 'none'",
  });
  res.on('finish', () => served.add(file[1]));
  createReadStream(path).on('error', () => res.destroy()).pipe(res);
});
server.listen(0, '127.0.0.1');
await once(server, 'listening');
const origin = 'http://127.0.0.1:' + server.address().port;

// Chromium launched with its real sandbox and a private DevTools pipe. Same origin and
// profile remain; Browser.close followed by the child exit ensures actual process restart.
async function withBrowser(label, body) {
  served.clear();
  const child = spawn(chrome, [
    '--headless', '--remote-debugging-pipe', '--user-data-dir=' + profile,
    '--no-first-run', '--disable-sync', '--disable-extensions', '--disable-background-networking',
    '--disable-component-update', '--disable-dev-shm-usage', '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1',
    '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', 'about:blank',
  ], { stdio: ['ignore', 'ignore', 'pipe', 'pipe', 'pipe'] });
  const exited = once(child, 'close');
  let next = 0, sessionId, buffer = '', stderr = '', fault;
  const errors = [], commands = new Map();
  const rejectPending = reason => {
    fault = reason;
    for (const { reject, timer } of commands.values()) { clearTimeout(timer); reject(new Error(reason)); }
    commands.clear();
  };
  child.stderr.on('data', chunk => { stderr = (stderr + chunk).slice(-800); });
  child.on('error', e => rejectPending(e.message));
  child.on('exit', () => rejectPending('Chrome exited: ' + stderr));
  child.stdio[3].on('error', e => rejectPending(e.message));
  child.stdio[4].setEncoding('utf8').on('data', chunk => {
    const parts = (buffer + chunk).split('\0');
    buffer = parts.pop();
    for (const part of parts) {
      if (!part) continue;
      let message;
      try { message = JSON.parse(part); }
      catch { rejectPending('Invalid Chrome protocol message'); return; }
      const { id, result, error, method, params } = message;
      const pending = commands.get(id);
      if (pending) {
        commands.delete(id);
        clearTimeout(pending.timer);
        error ? pending.reject(new Error(error.message)) : pending.resolve(result);
      } else if (method === 'Runtime.exceptionThrown') {
        errors.push(params.exceptionDetails.exception?.description || params.exceptionDetails.text);
      } else if (method === 'Log.entryAdded' && params.entry.level === 'error') {
        errors.push(params.entry.text);
      } else if (method === 'Runtime.consoleAPICalled') {
        const text = params.args.map(a => a.value || a.description).join(' ');
        if (params.type === 'error' || /ERROR:|WebGL: INVALID_|CONTEXT_LOST_WEBGL/.test(text)) errors.push(text);
      }
    }
  });
  function ask(method, params = {}, ms = 90_000) {
    if (fault) throw new Error(fault);
    if (errors.length && !method.startsWith('Browser.')) {
      throw new Error(errors.slice(0, 4).join(' | ').replaceAll('::', ': :').slice(0, 800));
    }
    return new Promise((resolve, reject) => {
      const id = ++next;
      const timer = setTimeout(() => {
        commands.delete(id);
        reject(new Error('Chrome timed out in ' + method));
      }, ms).unref();
      commands.set(id, { resolve, reject, timer });
      const session = method.startsWith('Browser.') || method.startsWith('Target.') ? undefined : sessionId;
      child.stdio[3].write(JSON.stringify({ id, method, params, sessionId: session }) + '\0');
    });
  }
  async function evalPage(expression) {
    const { result, exceptionDetails } = await ask('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
    if (exceptionDetails) throw new Error(result?.description || exceptionDetails.text);
    return result.value;
  }
  async function until(check, label, seconds = 80) {
    const deadline = Date.now() + seconds * 1000;
    do {
      const found = await evalPage(check);
      if (found) return found;
      await sleep(125);
    } while (Date.now() < deadline);
    throw new Error('Timed out: ' + label);
  }
  const width = 400, height = 225;
  async function mouse(held) {
    await ask('Input.dispatchMouseEvent', {
      type: held ? 'mousePressed' : 'mouseReleased',
      x: width/2, y: height/2, button: 'left', buttons: held ? 1 : 0, clickCount: 1,
    });
  }
  async function key(value, code, num) {
    for (const type of ['keyDown', 'keyUp']) await ask('Input.dispatchKeyEvent', {
      type, key: value, code, windowsVirtualKeyCode: num,
    });
  }
  async function enter() {
    // Enter uses the game's supported unlocked route. Headless CDP remaps absolute
    // coordinates under native pointer lock, potentially steering casts toward the bank.
    await key('Enter', 'Enter', 13);
    if (await evalPage('!!document.pointerLockElement')) throw new Error('Expected unlocked drag mode');
  }
  try {
    console.log(label, (await ask('Browser.getVersion')).product, 'software WebGL');
    const { targetId } = await ask('Target.createTarget', { url: 'about:blank' });
    ({ sessionId } = await ask('Target.attachToTarget', { targetId, flatten: true }));
    await ask('Page.bringToFront');
    for (const feature of ['Page','Runtime','Log']) await ask(feature + '.enable');
    await ask('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1, mobile: false });
    await ask('Page.navigate', { url: origin + '/index.html' });
    await until("!!document.querySelector('#canvas') && !document.querySelector('#status')", 'Godot loader', 120);
    if (['html','js','wasm','pck'].some(ext => !served.has('index.' + ext))) {
      throw new Error('Release files did not all load');
    }
    if (!await evalPage("document.querySelector('#canvas').getContext('webgl2')?.isContextLost() === false")) {
      throw new Error('Expected live WebGL2');
    }
    await body({evalPage, until, mouse, key, enter});
  } finally {
    // Send native Browser.close, but do not require a reply if the browser has exited.
    if (!fault) ask('Browser.close', {}, 4_000).catch(() => {});
    const closed = await Promise.race([exited.then(() => true), sleep(8_000, false, { ref: false })]);
    if (!closed) {
      child.kill('SIGTERM');
      await exited;
      throw new Error('Chrome did not close normally');
    }
  }
}

// Godot 4.6.1/Emscripten 4.0.20 mount the pinned release's IDBFS under /userfs.
// Read existing persisted bytes through the browser's documented storage API. No calls
// into Godot, no sync/flush forcing, no seeding, and no write transactions.
const journal = String.raw`(async () => {
  const name = '/userfs', file = '/reservoir_demo_v1.json';
  if (!(await indexedDB.databases()).some(db => db.name === name)) return null;
  const db = await new Promise((resolve, reject) => {
    const op = indexedDB.open(name);
    op.onupgradeneeded = () => op.transaction.abort();
    op.onerror = () => reject(op.error);
    op.onsuccess = () => resolve(op.result);
  });
  try {
    if (!db.objectStoreNames.contains('FILE_DATA')) return null;
    const result = await new Promise((resolve, reject) => {
      const op = db.transaction('FILE_DATA', 'readonly').objectStore('FILE_DATA').getAllKeys();
      op.onerror = () => reject(op.error);
      op.onsuccess = () => resolve(op.result.filter(k => typeof k === 'string' && k.endsWith(file)));
    });
    if (!result.length) return null;
    if (result.length !== 1) throw new Error('Ambiguous journal file');
    const entry = await new Promise((resolve, reject) => {
      const op = db.transaction('FILE_DATA', 'readonly').objectStore('FILE_DATA').get(result[0]);
      op.onerror = () => reject(op.error);
      op.onsuccess = () => resolve(op.result);
    });
    return JSON.parse(new TextDecoder().decode(entry.contents));
  } finally { db.close(); }
})()`;

// Observe the actual composited game canvas in the animation frame where it was drawn.
// Only palette/region counts cross the process boundary.
const cue = String.raw`new Promise(resolve => {
  const w = 320, h = 180, g = new OffscreenCanvas(w,h).getContext('2d', { willReadFrequently: true });
  requestAnimationFrame(() => {
    g.drawImage(document.querySelector('#canvas'), 0, 0, w, h);
    const px = g.getImageData(0,0,w,h).data;
    const near = (i,r,b,c) => Math.abs(px[i]-r)+Math.abs(px[i+1]-b)+Math.abs(px[i+2]-c) < 19;
    let bite=0, charge=0, fight=0, result=0, pale=0, amber=0;
    const tiles = Array(4).fill(0), savedButtons = Array(4).fill(0), buttonSamples = Array(4).fill(0);
    const savedGaps = Array(3).fill(0), gapSamples = Array(3).fill(0), ring = new Uint8Array(w*h);
    for (let y=0; y<h; y++) {
      for (let x=0; x<w; x++) {
        const i = (y*w+x)*4, u=x/w, v=y/h;
        if (u>.17 && u<.83 && v>.12 && v<.66 &&
            (near(i,214,137,23) || near(i,238,98,129))) {
          ring[y*w+x]=1;
          ++amber;
        }
        if (u>.37 && u<.64 && v>.624 && v<.641 && near(i,52,179,154)) charge++;
        if (u>.36 && u<.69 && v>.896 && v<.922 &&
            px[i]>70 && px[i]-px[i+1]>30 && px[i+2]-px[i+1]>10) fight++;
        if (u>.30 && u<.70 && v>.04 && v<.10 && near(i,255,220,148)) result++;
        if (u>.40 && u<.60 && v>.27 && v<.76 && px[i]>140 && px[i+1]>140 && px[i+2]>140) pale++;
        if (v>.885 && v<.935) {
          // CatchCard.rect(): left=width/2-353, stride=179, button width=169.
          const tile=(u-.22421875)/.13984375, j=Math.floor(tile), f=tile-j;
          if (j>=0 && j<4) {
            if (px[i]<40 && px[i+1]<62 && px[i+2]<68) tiles[j]++;
            const ink = px[i]<29 && px[i+1]<48 && px[i+2]<53;
            if (f>.16 && f<.80) {
              buttonSamples[j]++;
              if (ink) savedButtons[j]++;
            }
            if (j<3 && f>169/179) {
              gapSamples[j]++;
              if (ink) savedGaps[j]++;
            }
          }
        }
      }
    }
    // The bite prompt has a compact amber/pink arc, not just isolated sunset pixels.
    for (let p=0; p<ring.length; p++) {
      if (!ring[p]) continue;
      const q=[p];
      ring[p]=0;
      let x0=w,x1=0,y0=h,y1=0;
      for (let j=0;j<q.length;j++) {
        const x=q[j]%w,y=Math.floor(q[j]/w);
        x0=Math.min(x0,x);x1=Math.max(x1,x);y0=Math.min(y0,y);y1=Math.max(y1,y);
        for (const offset of [-w-1,-w,-w+1,-1,1,w-1,w,w+1]) {
          const k=q[j]+offset;
          if (ring[k]) { ring[k]=0;q.push(k); }
        }
      }
      const dx=x1-x0,dy=y1-y0;
      if (dx>=3 && dx<=24 && dy>=3 && dy<=24) bite=Math.max(bite,q.length);
    }
    const buttonInk = savedButtons.map((n,i) => n / Math.max(1,buttonSamples[i]));
    const gapInk = savedGaps.map((n,i) => n / Math.max(1,gapSamples[i]));
    resolve({bite,amber,charge,fight,result,pale,tiles,buttonInk,gapInk,lock:!!document.pointerLockElement});
  });
})`;

async function seek(browser, pred, what, seconds, printAt = 3) {
  const deadline = Date.now() + seconds * 1000;
  let sample, n = 0;
  do {
    sample = await browser.evalPage(cue);
    if (pred(sample)) { console.log(what, JSON.stringify(sample)); return sample; }
    if (++n === printAt || n % 15 === 0) console.log('Waiting', what, JSON.stringify(sample));
    await sleep(80);
  } while (Date.now() < deadline);
  throw new Error('Timed out: ' + what + ' ' + JSON.stringify(sample));
}
function assertRecord(rows) {
  if (!Array.isArray(rows) || rows.length !== 1) throw new Error('Expected exactly one catch record');
  const r = rows[0];
  if (!Number.isInteger(r.id) || r.id < 0 || r.id > 4 || !Number.isFinite(r.cm) || r.cm <= 0 ||
      !Number.isFinite(r.grams) || r.grams <= 0 || r.place !== 'tank') {
    throw new Error('Invalid aquarium catch record');
  }
  return r;
}


// Compare only the aquarium interior; title, count labels, and HUD are outside the region.
const interior = String.raw`new Promise(resolve => {
  const canvas = document.querySelector('#canvas'), g = new OffscreenCanvas(96,54).getContext('2d');
  requestAnimationFrame(() => {
    g.drawImage(canvas,0,0,96,54);
    resolve({
      inner: Array.from(g.getImageData(19,13,58,28).data),
      edge: [1,94].flatMap(x => [8,15,25,35,44,50].map(y => Array.from(g.getImageData(x,y,1,1).data))).flat(),
    });
  });
})`;
function changed(before, after) {
  if (before.length !== 58 * 28 * 4 || after.length !== before.length) throw new Error('Incomplete aquarium sample');
  let count = 0;
  for (let i=0; i<before.length; i+=4) {
    if (Math.abs(before[i]-after[i])+Math.abs(before[i+1]-after[i+1])+Math.abs(before[i+2]-after[i+2]) > 26) count++;
  }
  return count;
}
async function verifyResident(browser, empty) {
  const frames = [];
  for (let i=0; i<3; i++) {
    await sleep(450);
    frames.push(await browser.evalPage(interior));
  }
  if (frames.some(frame => frame.edge.some((channel, i) => Math.abs(channel-empty.edge[i]) > 16))) {
    throw new Error('Restored camera does not match the empty aquarium perimeter');
  }
  const novelty = Math.max(...frames.map(frame => changed(empty.inner, frame.inner)));
  const motion = Math.max(
    changed(frames[0].inner, frames[1].inner), changed(frames[0].inner, frames[2].inner),
    changed(frames[1].inner, frames[2].inner),
  );
  if (novelty < 12 || motion < 6) throw new Error('Aquarium after restart has no rendered moving fish');
  console.log('Restored tank interior: changed pixels', novelty, 'moving pixels', motion);
}

let stored, empty;
try {
  await withBrowser('Fresh game', async browser => {
    if (await browser.evalPage(journal)) throw new Error('Expected a pristine profile');
    await browser.enter();
    await browser.key('g','KeyG',71); // shipped shadow toggle, to reduce software-rendering load only
    await browser.key('t','KeyT',84);
    await browser.until('!document.pointerLockElement', 'empty aquarium unlocked');
    empty = await browser.evalPage(interior);
    const clear = changed(empty.inner, (await browser.evalPage(interior)).inner);
    if (clear > 4) throw new Error('Empty aquarium baseline unstable: ' + clear);
    console.log('Empty aquarium baseline verified.');
    await browser.enter();
    console.log('Entered unlocked mouse play', JSON.stringify(await browser.evalPage(cue)));
    await browser.mouse(true);
    await seek(browser, x => !x.lock && x.charge > 9, 'Charging', 70);
    await browser.mouse(false);
    console.log('Mouse released: cast.');
    await seek(browser, x => !x.lock && x.bite > 8, 'Bite cue', 120);
    await browser.mouse(true);
    await browser.mouse(false); // tap-to-strike in unlocked drag mode, then hold the next press
    await browser.mouse(true);
    await seek(browser, x => !x.lock && x.tiles[0] < 200 && x.tiles[3] < 200 &&
      (x.fight > 12 || (x.tiles[1] > 220 && x.tiles[2] > 220)), 'Fight HUD', 100);
    // Four button interiors span the result card. Text colour is not reliable
    // across browser rasterizers/fonts; never use it to decide whether to save.
    const isCard = x => !x.lock && x.charge === 0 && x.fight < 8 &&
      x.tiles.every(n => n > 235) && x.buttonInk.every(r => r > .63) && x.gapInk.every(r => r < .53);
    const card = await seek(browser, isCard, 'Catch card', 240);
    const confirmedCard = await browser.evalPage(cue);
    if (!isCard(confirmedCard) || confirmedCard.tiles.some((n, i) => Math.abs(n - card.tiles[i]) > 24)) {
      throw new Error('Catch card was not stable over two rendered frames');
    }
    await browser.mouse(false);
    await browser.key('3','Digit3',51); // shipped "3: aquarium" disposition
    stored = await browser.until(journal, 'automatic IndexedDB save', 90);
    console.log('Saved', JSON.stringify(assertRecord(stored)));
  });
  await withBrowser('Reopened game', async browser => {
    const read = await browser.until(journal, 'persisted IndexedDB record after process exit');
    assertRecord(read);
    if (JSON.stringify(read) !== JSON.stringify(stored)) throw new Error('Record changed across restart');
    await browser.enter();
    await browser.key('g','KeyG',71);
    await browser.key('t','KeyT',84);
    await browser.until('!document.pointerLockElement', 'restored aquarium unlocked');
    await verifyResident(browser, empty);
    console.log('Web catch passed: actual cast / bite / hold reel / aquarium commit / browser process restart.');
  });
} finally {
  server.close();
  server.closeAllConnections();
}
