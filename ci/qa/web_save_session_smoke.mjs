// QA only: two live Chromium tabs on the guarded render-budget Web export, one origin and a fresh profile.
// No game-onload hooks, save/IndexedDB access, screenshots, dependency installs or debugger port.
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { createReadStream, statSync } from 'node:fs';
import { createServer } from 'node:http';
import { isAbsolute, join } from 'node:path';
import { setTimeout as sleep } from 'node:timers/promises';

const [chrome, web, profile] = process.argv.slice(2);
if (process.argv.length !== 5 || ![chrome, web, profile].every(isAbsolute) ||
    statSync(profile, { throwIfNoEntry: false })) {
  throw new Error('Expected absolute Chrome/export paths and a fresh disposable profile');
}
const release = new Map(Object.entries({
  'index.html': 'text/html; charset=utf-8',
  'index.js': 'application/javascript',
  'index.wasm': 'application/wasm',
  'index.pck': 'application/octet-stream',
  'index.audio.worklet.js': 'application/javascript',
  'index.audio.position.worklet.js': 'application/javascript',
  'index.png': 'image/png',
  'index.icon.png': 'image/png',
  'index.apple-touch-icon.png': 'image/png',
}));
const server = createServer((req, res) => {
  if (req.method !== 'GET' || req.headers.host !== '127.0.0.1:' + server.address().port) {
    return res.writeHead(404).end();
  }
  if (req.url === '/favicon.ico') return res.writeHead(204).end();
  const name = req.url.slice(1);
  if (!release.has(name)) return res.writeHead(404).end();
  const path = join(web, name);
  const stat = statSync(path, { throwIfNoEntry: false });
  if (!stat?.isFile()) return res.writeHead(404).end();
  res.writeHead(200, {
    'Content-Type': release.get(name), 'Content-Length': stat.size, 'Cache-Control': 'no-store',
    'Content-Security-Policy': "default-src 'self' blob: data: 'unsafe-inline' 'unsafe-eval'; object-src 'none'; frame-src 'none'; base-uri 'none'",
  });
  createReadStream(path).on('error', () => res.destroy()).pipe(res);
});
server.listen(0, '127.0.0.1');
await once(server, 'listening');
const origin = 'http://' + server.address().address + ':' + server.address().port;
const url = origin + '/index.html';
const child = spawn(chrome, [
  '--headless', '--remote-debugging-pipe', '--user-data-dir=' + profile,
  '--no-first-run', '--disable-sync', '--disable-extensions', '--disable-background-networking',
  '--disable-component-update', '--disable-dev-shm-usage',
  '--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1',
  '--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', 'about:blank',
], { stdio: ['ignore', 'ignore', 'pipe', 'pipe', 'pipe'] });

let id = 0, buffer = '', fault = '', stderr = '';
const commands = new Map(), sessions = new Map();
const closed = once(child, 'close').then(() => true, () => true);
function safe(text) {
  return String(text).replace(/[\r\n]/g, ' ').replaceAll('::', ': :').slice(0, 800);
}
function fail(reason) {
  fault = safe(reason);
  for (const { timer, reject } of commands.values()) {
    clearTimeout(timer);
    reject(new Error(fault));
  }
  commands.clear();
}
child.stderr.on('data', bytes => { stderr = (stderr + bytes).slice(-900); });
child.on('error', e => fail(e.message));
child.on('exit', () => fail('Chrome exited: ' + stderr));
child.stdio[3].on('error', e => fail(e.message));
child.stdio[4].setEncoding('utf8').on('data', bytes => {
  const messages = (buffer + bytes).split('\0');
  buffer = messages.pop();
  for (const line of messages) {
    if (!line) continue;
    let msg;
    try { msg = JSON.parse(line); }
    catch { fail('Invalid DevTools pipe message'); return; }
    const pending = commands.get(msg.id);
    if (pending) {
      clearTimeout(pending.timer);
      commands.delete(msg.id);
      if (msg.error) pending.reject(new Error(safe(msg.error.message)));
      else pending.resolve(msg.result);
      continue;
    }
    const tab = sessions.get(msg.sessionId);
    if (!tab) continue;
    const p = msg.params;
    if (msg.method === 'Network.requestWillBeSent' && p.request.url.startsWith(origin + '/')) {
      const name = new URL(p.request.url).pathname.slice(1);
      if (release.has(name)) tab.requested.add(name);
    }
    if (msg.method === 'Network.responseReceived' && p.response.url.startsWith(origin + '/')) {
      const name = new URL(p.response.url).pathname.slice(1);
      if (release.has(name)) tab.responses.set(name, p.response.status);
    }
    if (msg.method === 'Page.frameNavigated' && !p.frame.parentId && p.frame.url === url) tab.navigations++;
    if (msg.method === 'Runtime.exceptionThrown') tab.errors.push(p.exceptionDetails.exception?.description || p.exceptionDetails.text);
    if (msg.method === 'Log.entryAdded' && p.entry.level === 'error') tab.errors.push(p.entry.text);
    if (msg.method === 'Runtime.consoleAPICalled') {
      const text = p.args.map(a => a.value || a.description).join(' ');
      if (text.startsWith('Godot Engine v4.6.1.stable.official.14d19694e')) tab.engine = true;
      if (text.startsWith('OpenGL API') && text.includes('WebGL 2.0')) tab.webgl = true;
      if (p.type === 'error' || /ERROR:|WebGL: INVALID_|CONTEXT_LOST_WEBGL/.test(text)) tab.errors.push(text);
    }
  }
});
function send(method, params = {}, tab, timeout = 90000) {
  if (fault) return Promise.reject(new Error(fault));
  if (tab?.errors.length) return Promise.reject(new Error(safe(tab.errors.join(' | '))));
  return new Promise((resolve, reject) => {
    const n = ++id;
    const timer = setTimeout(() => {
      commands.delete(n);
      reject(new Error('Timed out in ' + method));
    }, timeout).unref();
    commands.set(n, { resolve, reject, timer });
    child.stdio[3].write(JSON.stringify({ id: n, method, params, sessionId: tab?.sessionId }) + '\0');
  });
}
async function evaluate(tab, expression) {
  const { result, exceptionDetails } = await send('Runtime.evaluate',
    { expression, awaitPromise: true, returnByValue: true }, tab);
  if (exceptionDetails) throw new Error(safe(result?.description || exceptionDetails.text));
  return result.value;
}
async function until(tab, what, predicate, ms = 120000) {
  const deadline = Date.now() + ms;
  do {
    if (tab.errors.length) throw new Error(safe(tab.errors.join(' | ')));
    if (await predicate()) return;
    await sleep(125);
  } while (Date.now() < deadline);
  throw new Error('Timed out: ' + what + (tab.panel ? ' | ' + safe(JSON.stringify(tab.panel)) : '') + ' | asset responses: ' + JSON.stringify([...tab.responses]) + ' | heavy requests: ' + heavy(tab));
}
async function tab() {
  const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
  const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
  const t = { targetId, sessionId, errors: [], requested: new Set(), responses: new Map(), navigations: 0 };
  sessions.set(sessionId, t);
  for (const feature of ['Page', 'Runtime', 'Log', 'Network']) await send(feature + '.enable', {}, t);
  await send('Network.setCacheDisabled', { cacheDisabled: true }, t);
  await send('Emulation.setDeviceMetricsOverride', { width: 400, height: 225, deviceScaleFactor: 1, mobile: false }, t);
  await send('Page.bringToFront', {}, t);
  await send('Page.navigate', { url }, t);
  return t;
}
const heavy = t => Number(t.requested.has('index.wasm')) + Number(t.requested.has('index.pck'));
const locked = t => evaluate(t, "navigator.locks.query().then(x => x.held.filter(l => l.name === 'sanbit-reservoir:godot-userfs' && l.mode === 'exclusive').length)");
const panel = t => evaluate(t, `(() => {
  const notice = document.querySelector('#status-notice');
  const badge = document.querySelector('#session-only');
  return { url: location.href, ready: document.readyState, hidden: document.hidden, engineGlobal: typeof Engine,
    visible: !!notice && !!notice.getClientRects().length && getComputedStyle(notice).visibility === 'visible',
    notice: notice?.textContent.slice(0, 160) || '',
    buttons: notice ? [...notice.querySelectorAll('button')].map(b => b.textContent.trim()) : [],
    badgeHidden: badge?.hidden === true,
  };
})()`);
async function busy(t) {
  t.panel = await panel(t);
  return t.panel.visible && t.panel.notice.includes('다른 탭에서 산빛 저수지가 열려 있어요.') &&
    t.panel.buttons.length === 1 && t.panel.buttons[0] === '다시 시도' && t.panel.badgeHidden;
}
async function live(t) {
  return t.engine && t.webgl && heavy(t) === 2 && await evaluate(t,
    "!!document.querySelector('#canvas') && !document.querySelector('#status') && " +
      "document.querySelector('#canvas').getContext('webgl2')?.isContextLost() === false");
}
async function retry(t) {
  const [x, y] = await evaluate(t, `(() => {
    const r = document.querySelector('#status-notice button').getBoundingClientRect();
    return [r.x + r.width / 2, r.y + r.height / 2];
  })()`);
  if (!Number.isFinite(x) || !Number.isFinite(y) || x < 0 || y < 0) throw new Error('Invalid retry button position');
  const before = t.navigations;
  for (const type of ['mousePressed', 'mouseReleased']) {
    await send('Input.dispatchMouseEvent', { type, x, y, button: 'left', buttons: type === 'mousePressed' ? 1 : 0, clickCount: 1 }, t);
  }
  await until(t, 'trusted retry clicked and fresh page navigated', async () => t.navigations > before, 15000);
}

try {
  console.log('Save-session tabs:', (await send('Browser.getVersion')).product, 'guarded render-budget Web export (ordinary shell, software WebGL)');
  const a = await tab();
  await until(a, 'first tab downloads and boots', () => live(a));
  if (await locked(a) !== 1) throw new Error('First game did not own the exclusive save session');
  console.log('Owner tab: real WebGL2 boot and exclusive save session.');

  const b = await tab();
  await until(b, 'second tab visibly blocked before engine boot', () => busy(b), 60000);
  if (heavy(b) || await locked(b) !== 1) throw new Error('Second tab started downloads or displaced the owner');
  await retry(b);  // Foreground contender must not bypass a background owner.
  await until(b, 'explicit retry still blocked while owner remains open', () => busy(b), 60000);
  if (heavy(b) || await locked(b) !== 1) throw new Error('Retry allowed a competing session or downloads');
  console.log('Busy tab: 0 PCK/WASM requests, retry only, owner retained across foreground switch and retry.');

  if (!(await send('Target.closeTarget', { targetId: a.targetId })).success) throw new Error('Could not close the owner');
  await until(b, 'actual browser lock releases when owner closes', async () => await locked(b) === 0, 30000);
  await sleep(800);
  if (!await busy(b) || heavy(b)) throw new Error('Closing the owner incorrectly auto-started the blocked tab');
  await retry(b);
  await until(b, 'explicit retry starts a real WebGL release', () => live(b));
  if (await locked(b) !== 1) throw new Error('Continued game did not own the exclusive save session');
  console.log('SAVE_SESSION_LIVE_TABS_OK owner closed, no auto-start, explicit retry downloaded PCK/WASM and booted.');
} finally {
  if (!fault) send('Browser.close', {}, undefined, 4000).catch(() => {});
  const done = await Promise.race([closed, sleep(7000, false, { ref: false })]);
  if (!done) {
    child.kill('SIGTERM');
    if (!await Promise.race([closed, sleep(4000, false, { ref: false })])) child.kill('SIGKILL');
  }
  server.close();
  server.closeAllConnections();
}
