// Run from the repository root: node --test fishing_3d/tests/PointerBridgeTrial.mjs
// Exercises the real GDScript-embedded bridge in a queued DOM model.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { runInNewContext } from 'node:vm';

const gd = readFileSync(new URL('../scripts/input/FishingPointer.gd', import.meta.url), 'utf8');
const script = gd.match(/const BROWSER := """([\s\S]*?)"""/)[1]
  .replace('%d', gd.match(/const CAPTURE_SETTLE_MS := (\d+)/)[1]);

const drainPromises = async () => { await Promise.resolve(); await Promise.resolve(); };

function dom(kind) {
  const window = new EventTarget(), document = new EventTarget();
  const requests = [], timers = [];
  let now = 0, exits = 0;
  class HTMLCanvasElement extends EventTarget {
    getBoundingClientRect() { return {width:640, height:360}; }
    requestPointerLock() {
      const request = {};
      requests.push(request);
      if (kind === 'legacy') return undefined;
      return new Promise((resolve, reject) => Object.assign(request, {resolve, reject}));
    }
  }
  const canvas = new HTMLCanvasElement();
  document.getElementById = id => id === 'canvas' ? canvas : null;
  document.pointerLockElement = null;
  document.hidden = false;
  window.setTimeout = (fn, delay) => timers.push({fn, at:now+delay});
  document.exitPointerLock = () => {
    exits++;
    window.setTimeout(() => {
      document.pointerLockElement = null;
      document.dispatchEvent(new Event('pointerlockchange'));
    }, 0);
  };
  runInNewContext(script, { window, document, HTMLCanvasElement, performance: {now:()=>now} });
  return {
    window, document, requests,
    get exits() { return exits; },
    pointer: window.__sanbitPointer,
    canvas,
    advance(ms) {
      const until = now + ms;
      while (timers.length) {
        timers.sort((a,b) => a.at-b.at);
        if (timers[0].at > until) break;
        const timer = timers.shift();
        now = timer.at;
        timer.fn();
      }
      now = until;
    },
    ownership() {
      document.pointerLockElement = canvas;
      document.dispatchEvent(new Event('pointerlockchange'));
    },
    resolve(index) { requests[index].resolve(); },
    reject(index) {
      document.dispatchEvent(new Event('pointerlockerror'));
      requests[index].reject(new Error('denied'));
    },
    motion(x, y) {
      window.dispatchEvent(Object.assign(new Event('pointermove'), {
        movementX:x, movementY:y, pointerType:'mouse',
      }));
    },
  };
}

for (const kind of ['legacy', 'promise']) {
  test(kind + ' silent timeout allows L and paused re-entry to try again', () => {
    const s = dom(kind), p = s.pointer;
    assert.equal(p.begin(true), 'pending');
    s.advance(1399);
    assert.equal(p.poll(), 'pending');
    s.advance(1);
    assert.equal(p.poll(), 'drag');
    assert.equal(s.requests.length, 1, 'timeout does not request');
    assert.equal(p.begin(true), 'pending', 'L must be able to retry');
    assert.equal(s.requests.length, 2);
    p.end();
    assert.equal(p.begin(false), 'drag', 'non-capture menu return is not a gesture');
    assert.equal(s.requests.length, 2);
    assert.equal(p.begin(true), 'pending', 'fresh entry click must be able to retry');
    assert.equal(s.requests.length, 3);
  });

  test(kind + ' retired timer cannot cancel a more recent explicit attempt', () => {
    const s = dom(kind), p = s.pointer;
    p.begin(true);
    s.advance(500);
    p.end();
    assert.equal(p.begin(true), 'pending');
    s.advance(900); // Old timer expires; new ticket has 500 ms left.
    assert.equal(p.poll(), 'pending');
    assert.equal(s.requests.length, 2);
    s.advance(500);
    assert.equal(p.poll(), 'drag');
  });

  for (const leave of ['timeout', 'blur', 'pause']) {
    test(kind + ' late ownership after ' + leave + ' releases without a new request', async () => {
      const s = dom(kind), p = s.pointer;
      p.begin(true);
      if (leave === 'timeout') s.advance(1400);
      else if (leave === 'blur') s.window.dispatchEvent(new Event('blur'));
      else p.end();
      const fallback = leave === 'timeout' ? 'drag' : leave === 'blur' ? 'lost' : 'idle';
      s.ownership();
      if (kind === 'promise') { s.resolve(0); await drainPromises(); }
      s.motion(60, 60);
      assert.equal(p.takeMotion(1280,720), null);
      s.advance(0);
      assert.equal(s.document.pointerLockElement, null);
      assert.equal(p.poll(), fallback);
      assert.equal(s.requests.length, 1);
    });
  }
}

test('a hidden document rejects capture until a fresh visible gesture', () => {
  const s = dom('promise'), p = s.pointer;
  s.document.hidden = true;
  assert.equal(p.begin(true), 'lost');
  assert.equal(s.requests.length, 0);
  s.document.hidden = false;
  assert.equal(p.poll(), 'lost');
  assert.equal(p.begin(true), 'pending');
  assert.equal(s.requests.length, 1);
});

test('a legacy event is admissible with new explicit same-canvas intent only', () => {
  const s = dom('legacy'), p = s.pointer;
  p.begin(true);
  s.advance(1400);
  assert.equal(p.begin(true), 'pending');
  // Legacy events do not say which old/new call was actually granted.
  s.ownership();
  assert.equal(p.poll(), 'locked');
  assert.equal(s.requests.length, 2);
});

for (const first of ['event', 'promise']) {
  test('modern lock requires current Promise and ownership, ' + first + ' first', async () => {
    const s = dom('promise'), p = s.pointer;
    p.begin(true);
    if (first === 'event') s.ownership();
    else { s.resolve(0); await drainPromises(); }
    assert.equal(p.poll(), 'pending');
    s.motion(120, 120);
    assert.equal(p.takeMotion(1280,720), null);
    assert.equal(s.exits, 0, 'event-before-Promise is not a denied lock');
    if (first === 'event') { s.resolve(0); await drainPromises(); }
    else s.ownership();
    assert.equal(p.poll(), 'locked');
    s.motion(100, 100);
    assert.equal(p.takeMotion(1280,720), null, 'capture warp is discarded');
    s.advance(101);
    s.motion(12, -8);
    assert.deepEqual(Array.from(p.takeMotion(1280,720)), [24,-16]);
  });
}

test('old fulfillment before a newer request confirms cannot enable it', async () => {
  const s = dom('promise'), p = s.pointer;
  p.begin(true);
  s.advance(1400);
  p.begin(true);
  s.ownership();
  s.resolve(0);
  await drainPromises();
  assert.equal(p.poll(), 'pending');
  s.motion(120, 120);
  assert.equal(p.takeMotion(1280,720), null);
  s.advance(0);
  assert.equal(p.poll(), 'drag');
  assert.equal(s.document.pointerLockElement, null);
  assert.equal(p.begin(true), 'pending');
  assert.equal(s.requests.length, 3, 'orphan cleanup must not wedge retry');
});

test('deferred orphan check leaves a confirmed newer request locked', async () => {
  const s = dom('promise'), p = s.pointer;
  p.begin(true);
  s.advance(1400);
  p.begin(true);
  s.ownership();
  s.resolve(0);
  await drainPromises();
  assert.equal(p.poll(), 'pending');
  s.resolve(1);
  await drainPromises();
  s.advance(0);
  assert.equal(p.poll(), 'locked');
  assert.equal(s.exits, 0);
});

test('real denial only settles its own modern ticket', async () => {
  const s = dom('promise'), p = s.pointer;
  p.begin(true);
  s.advance(1400);
  p.begin(true);
  s.reject(0);
  await drainPromises();
  assert.equal(p.poll(), 'pending', 'untagged error and stale reject must not deny the current Promise');
  s.reject(1);
  await drainPromises();
  assert.equal(p.poll(), 'drag');
  assert.equal(p.begin(true), 'pending');
  assert.equal(s.requests.length, 3);
});
