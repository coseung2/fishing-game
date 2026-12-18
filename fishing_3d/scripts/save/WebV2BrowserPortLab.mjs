/**
 * One fixed, disconnected Web V2 browser laboratory. No auto-start, storage
 * fallback, real account, old database access, shell, or export integration.
 */
import { PORT } from "./WebV2DeploymentGate.mjs";

const origin = "http://127.0.0.1:47391";
const path = "/optin/index.html";
const profile = "b5b15a624e3845ac8de3a09f614f8101";
const epoch = 2;
const namespace = "sanbit-v2-private:" + profile + ":" + epoch;
const dbName = "sanbit.collection-v2.exclusive-lab3:" + profile + ":" + epoch;
const lockName = dbName + ":owner";
const version = 1;
const heads = "checkpoint", receipts = "receipts", headKey = "head";
const empty = '{"format":"sanbit.collection.v2","rows":[]}';
const protocol = "sanbit-v2-loopback-admission-1";
const limit = 4_000_000;
const waitMs = 7000;
export const LAB = Object.freeze({ origin, path, profile, epoch, namespace,
  dbName, lockName, version, empty, protocol, heads, receipts, headKey });

const stable = Object.freeze({ origin, path, profile, epoch, namespace });
const unknown = Object.freeze({ kind: "unknown" });
const refused = Object.freeze({ status: "refused" });
const completed = Object.freeze({ status: "transaction-complete" });
const freeze = Object.freeze;
const isToken = s => typeof s === "string" && s.length === 32 && /^[0-9a-f]+$/.test(s);
const isHash = s => typeof s === "string" && s.length === 64 && /^[0-9a-f]+$/.test(s);
const sameStable = v => !!v && v.origin === origin && v.path === path &&
  v.profile === profile && v.epoch === epoch && v.namespace === namespace;
const hex = bytes => [...bytes].map(x => x.toString(16).padStart(2, "0")).join("");

function correctPage() {
  try {
    const w = globalThis;
    return w.window === w && w.top === w && w.isSecureContext === true &&
      w.location.href === origin + path;
  } catch { return false; }
}

async function hashText(text) {
  if (typeof text !== "string" || !text || text.length > limit) return null;
  const bytes = new TextEncoder().encode(text);
  if (bytes.length > limit || new TextDecoder("utf-8", { fatal:true, ignoreBOM:true }).decode(bytes) !== text)
    return null;
  return hex(new Uint8Array(await globalThis.crypto.subtle.digest("SHA-256", bytes)));
}

function verifiedHead(record) {
  return sameStable(record) && isToken(record.id) && isToken(record.writer) &&
    typeof record.text === "string" && record.text.length > 0 && record.text.length <= limit;
}

function verifiedReceipt(record, id) {
  return sameStable(record) && record.id === id && isToken(record.writer) && isHash(record.after) &&
    ((record.kind === "init" && record.before === "absent") ||
     (record.kind === "commit" && isHash(record.before)));
}

function projectHead(v) { return freeze({ id:v.id, writer:v.writer, text:v.text }); }
function projectReceipt(v) {
  return freeze({ ...stable, id:v.id, writer:v.writer, kind:v.kind, before:v.before, after:v.after });
}

/**
 * Explicitly acquires a real, same-origin Web Lock for this one lab scope.
 * spendReservation is the privileged transport to the independent lab
 * reservation authority. It is not a DOM flag, a storage value, or a fallback.
 * Return null on wrong origin, missing capabilities, or actual contention.
 */
export async function acquireWebV2BrowserLab({ enabled = false, spendReservation } = {}) {
  if (enabled !== true || typeof spendReservation !== "function" || !correctPage()) return null;
  let idb, locks, scope;
  try {
    idb = globalThis.indexedDB;
    locks = globalThis.navigator.locks;
    if (typeof idb?.databases !== "function" || typeof idb.open !== "function" ||
        typeof locks?.request !== "function" || typeof globalThis.crypto?.subtle?.digest !== "function")
      return null;
    scope = freeze({ ...stable, lease:hex(globalThis.crypto.getRandomValues(new Uint8Array(16))) });
  } catch { return null; }

  let announce, unlock, lockTask;
  const granted = new Promise(resolve => { announce = resolve; });
  const released = new Promise(resolve => { unlock = resolve; });
  const draining = new Set();
  let held = false, closed = false, spendStarted = false, createStarted = false, permit = null;

  function triggerRelease() {
    // Do not intentionally hand the lock to a new owner while an old
    // transaction may still be settling. Browser exit is handled by Web Locks.
    if (closed && draining.size === 0) unlock();
  }

  function stop() {
    if (closed) return;
    closed = true;
    held = false;
    globalThis.removeEventListener("pagehide", stop);
    for (const abort of draining) abort();
    triggerRelease();
  }

  function holds(candidate) {
    return held && !closed && correctPage() && sameStable(candidate) && candidate.lease === scope.lease;
  }
  function active(guard) {
    try { return holds(scope) && typeof guard === "function" && guard() === true; }
    catch { return false; }
  }

  async function inventory(guard) {
    if (!active(guard)) return "unknown";
    let timeout;
    try {
      const list = await Promise.race([
        idb.databases(),
        new Promise(resolve => { timeout = globalThis.setTimeout(() => resolve(null), waitMs); }),
      ]);
      if (!active(guard) || !Array.isArray(list) ||
          !list.every(x => typeof x?.name === "string" && Number.isSafeInteger(x.version) && x.version > 0))
        return "unknown";
      const target = list.filter(x => x.name === dbName);
      return target.length === 0 ? "absent" :
        target.length === 1 && target[0].version === version ? "existing" : "unknown";
    } catch { return "unknown"; }
    finally { if (timeout !== undefined) globalThis.clearTimeout(timeout); }
  }

  function connect(kind, guard) {
    if (!active(guard)) return Promise.resolve(null);
    return new Promise(resolve => {
      let settled = false, didCreate = false, rejected = false, req;
      const timeout = globalThis.setTimeout(() => { rejected = true; finish(null); }, waitMs);
      function finish(db) {
        if (settled) { db?.close(); return; }
        settled = true;
        globalThis.clearTimeout(timeout);
        resolve(db);
      }
      try { req = idb.open(dbName, version); }
      catch { finish(null); return; }
      req.onblocked = () => { rejected = true; finish(null); };
      req.onerror = () => finish(null);
      req.onupgradeneeded = event => {
        // Crucial no-create path. Listing may have raced with deletion.
        // Reject the actual upgrade transaction even after an earlier timeout.
        if (kind !== "fresh" || rejected || !active(guard) ||
            Number(event.oldVersion) !== 0 || Number(event.newVersion) !== version) {
          rejected = true;
          req.transaction.abort();
          return;
        }
        try {
          req.result.createObjectStore(heads);
          req.result.createObjectStore(receipts);
          didCreate = true;
          // Schema creation only. Genesis records use a separate strict
          // transaction. If interrupted here the empty schema stays blocked.
        } catch {
          rejected = true;
          req.transaction.abort();
        }
      };
      req.onsuccess = () => {
        const db = req.result;
        if (rejected || !active(guard) || db.version !== version ||
            (kind === "fresh") !== didCreate || db.objectStoreNames.length !== 2 ||
            !db.objectStoreNames.contains(heads) || !db.objectStoreNames.contains(receipts)) {
          db.close();
          finish(null);
          return;
        }
        finish(db);
      };
    });
  }

  function transact(db, mode, guard, setup) {
    if (!active(guard)) { db.close(); return Promise.resolve(null); }
    return new Promise(resolve => {
      let tx;
      try {
        tx = mode === "readwrite" ?
          db.transaction([heads, receipts], mode, { durability:"strict" }) :
          db.transaction([heads, receipts], mode);
      } catch { db.close(); resolve(null); return; }
      let answer = null, aborted = false;
      function abort() {
        aborted = true;
        try { tx.abort(); } catch { /* may already be completing */ }
      }
      function finish(value) {
        draining.delete(abort);
        db.close();
        triggerRelease();
        resolve(value);
      }
      draining.add(abort);
      db.onversionchange = abort;
      tx.onabort = () => finish(null);
      tx.onerror = () => { aborted = true; }; // native errors abort by default
      tx.oncomplete = () => finish(!aborted && active(guard) ? answer : null);
      try {
        const head = tx.objectStore(heads), receipt = tx.objectStore(receipts);
        if ((mode === "readwrite" && tx.durability !== "strict") ||
            [head, receipt].some(s => s.keyPath !== null || s.autoIncrement || s.indexNames.length)) {
          abort(); return;
        }
        setup({ head, receipt, tx, abort, answer: v => { answer = v; } });
      } catch { abort(); }
    });
  }

  // Defer the last read's callback to no promise, timer or microtask:
  // the transaction is active inside the native request success event.
  function allInTransaction(requests, abort, consume) {
    let remaining = requests.length;
    for (const request of requests) request.onsuccess = () => {
      if (--remaining !== 0) return;
      try { consume(requests.map(r => r.result)); } catch { abort(); }
    };
  }

  function acceptable(op, kind, guard) {
    return active(guard) && !!op && holds(op.scope) && op.writer === scope.lease &&
      op.kind === kind && isToken(op.id) && isHash(op.after);
  }

  async function spendFresh(grant) {
    if (spendStarted || !holds(grant?.scope) || grant.mode !== "fresh" ||
        !isToken(grant.id) || !isToken(grant.ticket) || grant.text !== empty) return null;
    spendStarted = true;
    try {
      const requested = freeze({ ...stable, lease:scope.lease, ticket:grant.ticket, bootstrap:grant.id });
      const proof = await spendReservation(requested);
      if (!holds(scope) || proof?.status !== "spent-now" || proof.ticket !== requested.ticket ||
          proof.profile !== profile || proof.epoch !== epoch || proof.lease !== scope.lease ||
          proof.bootstrap !== requested.bootstrap) return null;
      permit = freeze({ id:requested.bootstrap, ticket:requested.ticket });
      return freeze({ status:proof.status, ticket:requested.ticket, profile, epoch,
        lease:scope.lease, bootstrap:requested.bootstrap });
    } catch { return null; }
  }

  async function probe(candidateScope, id, guard) {
    if (!holds(candidateScope) || !isToken(id) || !active(guard)) return unknown;
    const listed = await inventory(guard);
    if (listed === "absent" && active(guard))
      return freeze({ ...stable, kind:"absent", databaseExists:false, readonlyComplete:true,
        checkpoint:null, receipt:null });
    if (listed !== "existing" || !active(guard)) return unknown;
    const db = await connect("existing", guard);
    if (!db) return unknown;
    return await transact(db, "readonly", guard, ({ head, receipt, abort, answer }) => {
      allInTransaction([head.get(headKey), receipt.get(id), receipt.count(id)], abort, ([h, r, n]) => {
        if (!active(guard) || !verifiedHead(h) || !(n === 0 || (n === 1 && verifiedReceipt(r, id)))) {
          abort(); return;
        }
        answer(freeze({ ...stable, kind:"snapshot", databaseExists:true, readonlyComplete:true,
          checkpoint:projectHead(h), receipt:n === 0 ? null : projectReceipt(r) }));
      });
    }) ?? unknown;
  }

  function writePair(op, head, receipt, guard, abort, answer) {
    if (!active(guard)) { abort(); return; }
    const h = { ...stable, id:op.id, writer:op.writer, text:op.text };
    const r = { ...stable, id:op.id, writer:op.writer, kind:op.kind, before:op.before, after:op.after };
    receipt.add(r, op.id); // no overwrite or pruning, including under later leases
    if (op.kind === "init") head.add(h, headKey);
    else head.put(h, headKey);
    answer(completed);
  }

  async function createFresh(op, guard) {
    if (createStarted || permit?.id !== op?.id || !acceptable(op, "init", guard) ||
        op.prior !== null || op.priorBytes !== null || op.before !== "absent" || op.text !== empty) return refused;
    createStarted = true;
    if (await hashText(op.text) !== op.after || await inventory(guard) !== "absent" || !active(guard)) return refused;
    const db = await connect("fresh", guard);
    if (!db) return refused;
    return await transact(db, "readwrite", guard, ({ head, receipt, abort, answer }) => {
      allInTransaction([head.count(), receipt.count()], abort, ([nh, nr]) => {
        if (nh !== 0 || nr !== 0) { abort(); return; }
        writePair(op, head, receipt, guard, abort, answer);
      });
    }) ?? refused;
  }

  async function commitExisting(op, guard, admitAppend) {
    if (!acceptable(op, "commit", guard) || typeof admitAppend !== "function" ||
        !isToken(op.prior?.id) || !isHash(op.before) || typeof op.priorBytes !== "string" ||
        op.priorBytes !== op.prior.text || op.before !== op.prior.after) return refused;
    if (await hashText(op.text) !== op.after || await inventory(guard) !== "existing" || !active(guard)) return refused;
    const db = await connect("existing", guard);
    if (!db) return refused;
    return await transact(db, "readwrite", guard, ({ head, receipt, tx, abort, answer }) => {
      allInTransaction([head.get(headKey), receipt.get(op.prior.id), receipt.count(op.id)],
        abort, ([h, prior, duplicate]) => {
          if (!active(guard) || !verifiedHead(h) || !verifiedReceipt(prior, op.prior.id) ||
              !(duplicate === 0 || duplicate === 1)) { abort(); return; }
          // The adapter's exact prior proof, ordered prefix and exactly-one
          // check happen now, inside the same live transaction as both writes.
          if (!admitAppend(freeze({ ...stable, transactionActive:true, databaseExists:true,
            checkpoint:projectHead(h), priorReceipt:projectReceipt(prior),
            operationReceipt:duplicate === 0 ? null : "present" }))) { abort(); return; }
          if (tx.durability !== "strict") { abort(); return; }
          writePair(op, head, receipt, guard, abort, answer);
        });
    }) ?? refused;
  }

  const journal = freeze({ protocol:PORT, probe, commitExisting, createFresh });
  const session = freeze({ scope, holds, journal, spendFresh, close: async () => { stop(); await lockTask; } });
  try {
    lockTask = locks.request(lockName, { mode:"exclusive", ifAvailable:true }, async lock => {
      if (!lock || lock.mode !== "exclusive" || lock.name !== lockName || !correctPage()) { announce(null); return; }
      held = true;
      globalThis.addEventListener("pagehide", stop, { once:true });
      announce(session);
      await released;
    }).then(() => { stop(); announce(null); }, () => { stop(); announce(null); });
  } catch { stop(); announce(null); }
  return granted;
}
