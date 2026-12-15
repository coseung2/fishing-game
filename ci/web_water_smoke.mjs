// Water QA: inspect release startup in private-pipe Chrome, no game hooks, screenshots or physics overrides.
import { spawn } from 'node:child_process';
import { createReadStream, statSync } from 'node:fs';
import { createServer } from 'node:http';
import { once } from 'node:events';
import { join } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';

const [chrome, web, profile] = process.argv.slice(2);
if (!profile) throw new Error('Chrome, release directory and an isolated profile path are required.');
const errors = [], served = new Set();
const instances = new Set();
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
const browser = spawn(chrome, [
  '--headless', '--remote-debugging-pipe', '--user-data-dir=' + profile,
  '--no-first-run', '--disable-sync', '--disable-extensions', '--disable-background-networking',
  '--disable-component-update', '--disable-dev-shm-usage', '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1',
  '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', 'about:blank',
], { stdio: ['ignore', 'ignore', 'pipe', 'pipe', 'pipe'] });

// DevTools uses the child's private pipes, never a listening debugger port.
let next = 0, sessionId, buffer = '', stderr = '';
const calls = new Map();
const stop = reason => {
  for (const { reject, timer } of calls.values()) { clearTimeout(timer); reject(new Error(reason)); }
  calls.clear();
};
browser.stderr.on('data', chunk => { stderr = (stderr + chunk).slice(-1000); });
browser.on('error', e => stop(e.message));
browser.on('exit', () => stop('Chrome exited: ' + stderr));
browser.stdio[3].on('error', e => stop(e.message));
browser.stdio[4].setEncoding('utf8').on('data', chunk => {
  const parts = (buffer + chunk).split('\0');
  buffer = parts.pop();
  for (const part of parts) {
    if (!part) continue;
    let message;
    try { message = JSON.parse(part); }
    catch { stop('Invalid Chrome protocol message'); return; }
    const { id, result, error, method, params } = message;
    const call = calls.get(id);
    if (call) {
      calls.delete(id);
      clearTimeout(call.timer);
      if (error) call.reject(new Error(error.message));
      else call.resolve(result);
    } else if (method === 'Runtime.exceptionThrown') {
      errors.push(params.exceptionDetails.exception?.description || params.exceptionDetails.text);
    } else if (method === 'Log.entryAdded' && params.entry.level === 'error') {
      errors.push(params.entry.text);
    } else if (method === 'Runtime.consoleAPICalled') {
      const text = params.args.map(a => a.value || a.description).join(' ');
      if (text.startsWith('Godot Engine v4.6.1.stable.official.14d19694e')) instances.add('Godot');
      if (text.startsWith('OpenGL API') && text.includes('WebGL 2.0')) instances.add('WebGL2');
      if (params.type === 'error' || /ERROR:|WebGL: INVALID_|CONTEXT_LOST_WEBGL/.test(text)) errors.push(text);
    }
  }
});
function command(method, params = {}) {
  if (browser.exitCode !== null) throw new Error('Chrome stopped: ' + stderr);
  return new Promise((resolve, reject) => {
    const id = ++next;
    const timer = setTimeout(() => {
      calls.delete(id);
      reject(new Error('Chrome timed out in ' + method));
    }, 120000).unref();
    calls.set(id, { resolve, reject, timer });
    browser.stdio[3].write(JSON.stringify({ id, method, params, sessionId }) + '\0');
  });
}
async function evaluate(expression) {
  const { result, exceptionDetails } = await command('Runtime.evaluate', {
    expression, awaitPromise: true, returnByValue: true,
  });
  if (exceptionDetails) throw new Error(result?.description || exceptionDetails.text);
  return result.value;
}
function healthy() {
  if (errors.length) throw new Error(errors.slice(0, 4).join(' | ').replaceAll('::', ': :').slice(0, 900));
}
async function waitFor(expression, what) {
  const limit = Date.now() + 90000;
  do {
    healthy();
    if (await evaluate(expression)) return;
    await sleep(200);
  } while (Date.now() < limit);
  throw new Error('Timed out: ' + what);
}
async function frame(label, previous) {
  // Sample immediately after the game's draw in the same animation frame, before buffer swap.
  const rgb = await evaluate("new Promise(resolve => { const g = new OffscreenCanvas(64,36).getContext('2d');" +
    "let n=0; const take = () => { g.drawImage(document.querySelector('#canvas'),0,0,64,36);" +
    "const pixels = g.getImageData(0,0,64,36).data; if (pixels.some((v,i) => i%4 !== 3 && v>15) || ++n===3)" +
    " resolve(Array.from(pixels)); else requestAnimationFrame(take); }; requestAnimationFrame(take); })");
  if (!Array.isArray(rgb) || rgb.length !== 64 * 36 * 4) throw new Error('Invalid WebGL frame');
  const colors = new Set();
  let changed = 0;
  for (let i = 0; i < rgb.length; i += 4) {
    colors.add(((rgb[i] >> 3) << 10) | ((rgb[i+1] >> 3) << 5) | (rgb[i+2] >> 3));
    if (previous && Math.abs(rgb[i]-previous[i])+Math.abs(rgb[i+1]-previous[i+1])+Math.abs(rgb[i+2]-previous[i+2]) > 25) changed++;
  }
  console.log(label, 'palette bins:', colors.size, 'changed samples:', changed, '/', rgb.length / 4);
  healthy();
  if (colors.size < 12 || (previous && changed < 100)) throw new Error('Blank or stalled ' + label);
  return rgb;
}

try {
  console.log('Web smoke:', process.version, (await command('Browser.getVersion')).product, 'software WebGL');
  const { targetId } = await command('Target.createTarget', { url: 'about:blank' });
  ({ sessionId } = await command('Target.attachToTarget', { targetId, flatten: true }));
  for (const feature of ['Page', 'Runtime', 'Log']) await command(feature + '.enable');
  await command('Page.bringToFront');
  await command('Emulation.setDeviceMetricsOverride', { width: 640, height: 360, deviceScaleFactor: 1, mobile: false });
  await command('Page.navigate', { url: origin + '/index.html' });
  await waitFor("!!document.querySelector('#canvas') && !document.querySelector('#status')", 'Godot loader');
  for (const ext of ['html', 'js', 'wasm', 'pck']) {
    if (!served.has('index.' + ext)) throw new Error('Missing Web response: ' + ext);
  }
  if (!await evaluate("document.querySelector('#canvas').getContext('webgl2')?.isContextLost() === false && !document.pointerLockElement")) {
    throw new Error('Expected a live WebGL2 canvas and unlocked title screen');
  }
  if (instances.size !== 2) throw new Error('Missing Godot 4.6.1 or WebGL2 startup messages');
  console.log('Booted Godot 4.6.1 WebGL2; HTML, JS, WASM and PCK served.');
  const image = await frame('Waterside title');
  let dark = 0, chroma = 0;
  const neighborhood = new Set();
  // An interior strip of the default water-facing view, excluding the title and canvas margin.
  for (let y = 20; y < 27; y++) {
    for (let x = 34; x < 50; x++) {
      const i = (y * 64 + x) * 4;
      const [r, g, b] = image.slice(i, i + 3);
      if (r + g + b < 18) dark++;
      if (Math.max(r, g, b) - Math.min(r, g, b) > 5) chroma++;
      neighborhood.add(((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3));
    }
  }
  healthy();
  if (dark > 22 || neighborhood.size < 3 || chroma < 5) {
    throw new Error('Expected paint inside the lake-facing center of the title');
  }
  console.log('Water Web smoke passed: unmodified release, software WebGL2 startup without engine errors; fixed region rendered.',
    JSON.stringify({ bins: neighborhood.size, dark, chroma, samples: 112 }));
} finally {
  browser.kill('SIGTERM');
  server.close();
  server.closeAllConnections();
}
