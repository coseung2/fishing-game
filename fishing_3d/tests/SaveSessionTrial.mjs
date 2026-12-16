// node --test fishing_3d/tests/SaveSessionTrial.mjs
// Execute the shipping inline script, not a second implementation of the guard.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { runInNewContext } from 'node:vm';

const read = path => readFileSync(new URL(path, import.meta.url), 'utf8');
const script = read('../tools/SaveSession.html').match(/<script>([\s\S]*?)<\/script>/)[1]
  .replace('$GODOT_CONFIG', '{}').replace('$GODOT_THREADS_ENABLED', 'false');
const tick = () => new Promise(resolve => setImmediate(resolve));

class Element extends EventTarget {
  children = [];
  style = {};
  get lastChild() { return this.children.at(-1); }
  appendChild(node) { this.children.push(node); }
  removeChild(node) { this.children.splice(this.children.indexOf(node), 1); }
  remove() { this.removed = true; }
}

function page({ api, failure, missing = [] } = {}) {
  const state = { requests: [], constructors: 0, starts: 0, reloads: 0, released: false };
  const window = new EventTarget();
  window.location = { reload() { state.reloads++; } };
  const nodes = { 'session-only': new Element(), status: new Element(), 'status-progress': new Element(), 'status-notice': new Element() };
  const document = {
    getElementById: id => nodes[id],
    createTextNode: textContent => ({ textContent }),
    createElement: tag => Object.assign(new Element(), { tag }),
  };
  const denied = new DOMException('Access denied', 'SecurityError');
  const navigator = {
    get locks() {
      if (api === 'missing') return undefined;
      if (api === 'blocked') throw denied;
      return { request(name, options, callback) {
        state.requests.push({ name, ...options });
        if (api === 'rejected') return Promise.reject(denied);
        if (api === 'other') return Promise.reject(new Error('Unexpected failure'));
        if (api === 'late' || api === 'late-owner') {
          callback(api === 'late' ? null : {});
          return Promise.reject(denied);
        }
        return new Promise(resolve => {
          state.grant = lock => resolve(callback(lock));
        }).then(() => { state.released = true; });
      } };
    },
  };
  class Engine {
    static getMissingFeatures() { return missing; }
    constructor(config) { state.config = config; state.constructors++; }
    startGame(options) {
      state.starts++;
      state.exit = options.onExit;
      if (failure === 'sync') throw new Error('startup');
      if (failure === 'async') return Promise.reject(new Error('load'));
      return Promise.resolve();
    }
  }
  runInNewContext(script, { window, navigator, document, Engine, console: { error() {} } });
  return Object.assign(state, { window, badge: nodes['session-only'], overlay: nodes.status, notice: nodes['status-notice'] });
}

function retry(p, expected) {
  assert.equal(p.notice.style.display, 'block');
  assert.match(p.notice.children.map(n => n.textContent).join(''), expected);
  const buttons = p.notice.children.filter(n => n.tag === 'button');
  assert.deepEqual(buttons.map(n => n.textContent), ['다시 시도']);
  p.notice.lastChild.dispatchEvent(new Event('click'));
  assert.equal(p.reloads, 1);
}

test('Web release selects the guarded shell and excludes QA files', () => {
  const preset = read('../export_presets.cfg');
  assert.match(preset, /^html\/custom_html_shell="res:\/\/tools\/SaveSession\.html"$/m);
  assert.match(preset, /^exclude_filter="[^"]*tools\/\*[^"]*tests\/\*/m);
});

test('one origin-wide request, no constructor before grant, held past startup until onExit', async () => {
  const p = page();
  await tick();
  assert.deepEqual(p.requests, [{ name: 'sanbit-reservoir:godot-userfs', mode: 'exclusive', ifAvailable: true }]);
  assert.equal(p.constructors, 0);
  p.grant({});
  await tick();
  assert.equal(p.starts, 1);
  assert.equal(p.overlay.removed, true);
  assert.equal(p.config.persistentPaths, undefined);
  for (const type of ['blur', 'visibilitychange', 'pagehide', 'pageshow']) p.window.dispatchEvent(new Event(type));
  await tick();
  assert.equal(p.reloads, 0);
  assert.equal(p.released, false);
  p.exit(0);
  await tick();
  assert.equal(p.released, true);
});

test('busy tab cannot launch; retry reloads the document instead of reusing state', async () => {
  const p = page();
  p.grant(null);
  await tick();
  retry(p, /다른 탭/);
  assert.equal(p.requests.length, 1);
  assert.equal(p.constructors, 0);
});

for (const api of ['missing', 'blocked', 'rejected']) {
  test(api + ' API: only an explicit click can start a memory-only game', async () => {
    const p = page({ api });
    await tick();
    assert.equal(p.constructors, 0);
    assert.match(p.notice.children.map(n => n.textContent).join(''), /기존 기록.*사라져요/);
    const buttons = p.notice.children.filter(n => n.tag === 'button');
    assert.deepEqual(buttons.map(n => n.textContent), ['다시 시도', '저장 없이 시작']);
    buttons[1].dispatchEvent(new Event('click'));
    buttons[1].dispatchEvent(new Event('click'));
    await tick();
    assert.equal(p.starts, 1);
    assert.ok(Array.isArray(p.config.persistentPaths));
    assert.equal(p.config.persistentPaths.length, 0);
    assert.equal(p.badge.hidden, false);
    p.exit(0);
    assert.equal(p.badge.hidden, true);
  });
}

for (const api of ['other', 'late']) {
  test(api + ' failure cannot open another route around a busy/uncertain lock', async () => {
    const p = page({ api });
    await tick();
    retry(p, /다른 탭|보호/);
    assert.equal(p.constructors, 0);
  });
}

test('late rejection after an owner grant never offers a second session', async () => {
  const p = page({ api: 'late-owner' });
  await tick();
  assert.equal(p.requests.length, 1);
  assert.equal(p.starts, 1);
  assert.equal(p.config.persistentPaths, undefined);
  assert.equal(p.notice.children.length, 0);
  p.exit(0);
});

for (const failure of ['sync', 'async']) {
  test(failure + ' startup failure keeps reservation until teardown or document end', async () => {
    const p = page({ failure });
    p.grant({});
    await tick();
    retry(p, /불러오지 못/);
    assert.equal(p.starts, 1);
    assert.equal(p.released, false);
  });
}

test('restoring a cached page requires a fresh document', async () => {
  const p = page();
  p.grant({});
  await tick();
  p.window.dispatchEvent(Object.assign(new Event('pageshow'), { persisted: true }));
  assert.equal(p.reloads, 1);
  assert.equal(p.starts, 1);
  assert.equal(p.released, false);
});

test('stock feature checks still run first', () => {
  const p = page({ missing: ['WebGL 2'] });
  assert.equal(p.notice.style.display, 'block');
  assert.equal(p.requests.length, 0);
  assert.equal(p.constructors, 0);
});
