/* Inline, fresh-only. No game markup, code, or storage before the selected gate. */
function wireFreshLab(sealed, bootStock, compile) {
  "use strict";
  const origin = 'http://127.0.0.1:18746';
  const legacy = 'http://127.0.0.1:18745';
  const route = '/lab/index.html', claimPath = '/lab/claim-v1';
  const marker = 'sanbit-owned-fresh-lab-v1@3d89d4ef34485a93629db671a68a7ca8e24e6d6c';
  const scope = origin + route;
  const protocol = 'sanbit-owned-fresh-claim-v1';
  const lockName = 'sanbit-reservoir:godot-userfs';
  const MAX_ANSWER = 8192;
  const button = document.getElementById('fresh-lab-start');
  const notice = document.getElementById('fresh-lab-notice');
  const lab = document.getElementById('fresh-lab-controls');
  let taken = false, suspended = false;
  const hex = (x, n=64) => typeof x === 'string' && x.length === n && /^[0-9a-f]+$/.test(x) && !/^0+$/.test(x);
  const bytes = x => Uint8Array.from(x.match(/../g), v => parseInt(v, 16));
  const toHex = x => Array.from(x, b => b.toString(16).padStart(2,'0')).join('');
  const encoding = new TextEncoder();
  const assert = ok => { if (!ok) throw new Error('lab rejected'); };
  const keys = (x, names) => x && typeof x === 'object' && !Array.isArray(x) &&
    Object.keys(x).length === names.length && names.every(k => Object.hasOwn(x,k));
  const flat = x => JSON.stringify(Object.fromEntries(Object.keys(x).sort().map(k => [k, x[k]])));
  const okNow = () => !suspended && window.self === window.top && window.isSecureContext === true &&
    origin !== legacy && window.location.origin === origin && window.location.href === scope &&
    document.URL === scope && document.baseURI === scope && !navigator.serviceWorker?.controller &&
    document.querySelectorAll('meta[name="sanbit-owned-fresh-lab"]').length === 1 &&
    document.querySelector('meta[name="sanbit-owned-fresh-lab"]')?.content === marker &&
    sealed.marker === marker && sealed.origin === origin && sealed.legacy_origin === legacy &&
    sealed.route === route && ['bundle_sha256','provision_sha256','profile_sha256','socket_sha256',
      'engine_js_sha256','authority_public_raw','reservation_public_raw'].every(k => hex(sealed[k])) &&
    compile.threads === false && compile.executable === "index" && !compile.serviceWorker &&
    keys(compile.fileSizes,["index.pck","index.wasm"]) &&
    Object.values(compile.fileSizes).every(x => Number.isSafeInteger(x) && x > 0);
  const stop = () => {
    button.disabled = true;
    notice.textContent = '검수판을 시작하지 않았어요. 새 전용 프로필과 승인된 검수 실행이 필요해요.';
    lab.hidden = false;
  };
  window.addEventListener('pagehide', () => { suspended = true; button.disabled = true; });
  window.addEventListener('pageshow', event => { if (event.persisted) { suspended = true; stop(); } });

  function bounded(work, ms, controller=null) {
    let clock;
    return Promise.race([Promise.resolve().then(work), new Promise((_, reject) => {
      clock = window.setTimeout(() => { controller?.abort(); reject(new Error('lab timeout')); }, ms);
    })]).finally(() => window.clearTimeout(clock));
  }

  async function envelope(response) {
    assert(response.status === 200 && !response.redirected && response.url === origin + claimPath);
    assert(response.headers.get('content-type') === 'application/json' && response.body);
    const reader = response.body.getReader();
    const out = new Uint8Array(MAX_ANSWER);
    let used = 0;
    try {
      while (true) {
        const {done, value} = await reader.read();
        if (done) break;
        assert(value instanceof Uint8Array && value.length > 0 && used + value.length <= MAX_ANSWER);
        out.set(value, used);
        used += value.length;
      }
    } finally { reader.releaseLock(); }
    const raw = new TextDecoder('utf-8', {fatal:true}).decode(out.subarray(0,used));
    const msg = JSON.parse(raw);
    assert(keys(msg,['payload','signature']) && typeof msg.payload === 'string' &&
      hex(msg.signature,128) && flat(msg) === raw);
    return msg;
  }

  async function verifiedClaim() {
    const random = window.crypto.getRandomValues(new Uint8Array(32));
    const challenge = toHex(random);
    assert(hex(challenge));
    const controller = new AbortController();
    const data = await bounded(async () => {
      assert(okNow());
      const response = await window.fetch(origin + claimPath, {
        method:'POST', credentials:'omit', mode:'same-origin', redirect:'error', cache:'no-store',
        referrerPolicy:'no-referrer', signal:controller.signal, headers:{'Content-Type':'application/json'},
        body:flat({protocol, challenge, marker, provision_sha256:sealed.provision_sha256})
      });
      const msg = await envelope(response);
      const verifier = await window.crypto.subtle.importKey('raw', bytes(sealed.authority_public_raw),
        {name:'Ed25519'},false,['verify']);
      assert(await window.crypto.subtle.verify({name:'Ed25519'}, verifier,
        bytes(msg.signature), encoding.encode(msg.payload)));
      const p = JSON.parse(msg.payload);
      const base = {
        protocol, challenge, marker, origin, legacy_origin:legacy, route,
        bundle_sha256:sealed.bundle_sha256, profile_sha256:sealed.profile_sha256,
        socket_sha256:sealed.socket_sha256, provision_sha256:sealed.provision_sha256,
        engine_js_sha256:sealed.engine_js_sha256, decision:'fresh-owner-only',
        authority:'independently-witnessed-and-durably-consumed'
      };
      assert(keys(p,[...Object.keys(base),'issued_ms','expires_ms','asset_ticket','consumption_sha256']) &&
        Object.entries(base).every(([k,v]) => p[k] === v) && flat(p) === msg.payload);
      const now = Date.now();
      assert(Number.isSafeInteger(p.issued_ms) && Number.isSafeInteger(p.expires_ms) &&
        0 <= now - p.issued_ms && now < p.expires_ms && p.expires_ms - p.issued_ms <= 30000 &&
        hex(p.asset_ticket) && hex(p.consumption_sha256) && p.asset_ticket !== p.consumption_sha256);
      return Object.freeze(p);
    }, 7000, controller);
    assert(okNow() && Date.now() < data.expires_ms);
    return data;
  }

  async function loadEngine(asset) {
    const script = document.createElement('script');
    script.src = asset + '.js';
    script.integrity = 'sha256-' + btoa(String.fromCharCode(...bytes(sealed.engine_js_sha256)));
    script.crossOrigin = 'anonymous';
    script.referrerPolicy = 'no-referrer';
    try {
      await bounded(() => new Promise((resolve, reject) => {
        assert(okNow());
        script.onload = resolve;
        script.onerror = reject;
        document.head.appendChild(script);
      }), 20000);
    } catch (e) { script.remove(); throw e; }
    assert(okNow() && typeof window.Engine === 'function');
  }

  if (!okNow()) { stop(); return; }
  button.addEventListener('click', async event => {
    if (!event.isTrusted || taken || suspended) return;
    taken = true;
    button.disabled = true;
    notice.textContent = '전용 저장 공간을 확인하고 있어요.';
    try {
      assert(okNow() && typeof navigator.locks?.request === 'function');
      await navigator.locks.request(lockName, {mode:'exclusive', ifAvailable:true}, async lock => {
        assert(lock && lock.name === lockName && lock.mode === 'exclusive' && okNow());
        // No authority claim is spent on a busy tab. The exact stock Web Lock
        // name and exclusive lifetime extend through the subsequent owner mount.
        const chosen = await verifiedClaim();
        assert(okNow() && Date.now() < chosen.expires_ms);
        // Corroboration only. Absence does not mint an owner capability. Do not
        // open, create, delete, or upgrade any database here.
        const listed = await bounded(() => window.indexedDB.databases(), 3000);
        assert(Array.isArray(listed) && listed.length === 0 && okNow() && Date.now() < chosen.expires_ms);
        const asset = origin + '/lab/session/' + chosen.asset_ticket + '/index';
        await loadEngine(asset);
        assert(okNow() && Date.now() < chosen.expires_ms && !window.SanbitProfileBootV1);
        const missing = window.Engine.getMissingFeatures({threads:false});
        assert(Array.isArray(missing) && missing.length === 0);
        lab.hidden = true;
        // The stock runtime takes over the already-held owner lock. Only its
        // actual onExit callback resolves it; a partial mount keeps it held.
        await new Promise(released => {
          try { bootStock(asset, lock, released); }
          catch (_) { stop(); /* Never hand out a second lease in this document. */ }
        });
      });
    } catch (_) { stop(); }
  });
}
