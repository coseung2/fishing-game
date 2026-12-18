// Private browser test entrypoint only. No game code calls this module.
import { createDeploymentAdapter } from "./WebV2DeploymentGate.mjs";
import { acquireWebV2BrowserLab, LAB } from "./WebV2BrowserPortLab.mjs";

const nativeInventory = IDBFactory.prototype.databases;
const nativeOpen = IDBFactory.prototype.open;
const nativeDelete = IDBFactory.prototype.deleteDatabase;
const nativeTransaction = IDBDatabase.prototype.transaction;
const log = [];
let session = null, gate = null, eraseAfterList = false;

function deleteExact() {
  return new Promise((resolve, reject) => {
    const r = nativeDelete.call(indexedDB, LAB.dbName);
    r.onsuccess = () => resolve(true);
    r.onerror = () => reject(r.error);
    r.onblocked = () => reject(new Error("deletion blocked by another connection"));
  });
}

// These observers call the genuine APIs. In the race test only, await an
// actual same-profile deletion after the completed inventory, before handing
// that unmodified inventory result back to the gated port.
IDBFactory.prototype.databases = async function() {
  const list = await nativeInventory.call(this);
  log.push(["inventory", list.some(d => d.name === LAB.dbName)]);
  if (eraseAfterList) {
    eraseAfterList = false;
    if (!list.some(d => d.name === LAB.dbName && d.version === LAB.version))
      throw new Error("race setup did not see exact database");
    await deleteExact();
    log.push(["real-delete-between-list-and-open"]);
  }
  return list;
};
IDBFactory.prototype.open = function(name, ...args) {
  const r = nativeOpen.call(this, name, ...args);
  if (name === LAB.dbName) {
    log.push(["open", args[0] ?? null]);
    r.addEventListener("upgradeneeded", event => log.push(["upgrade", event.oldVersion, event.newVersion]));
    r.addEventListener("error", () => log.push(["open-error", r.error?.name ?? "unknown"]));
  }
  return r;
};
IDBDatabase.prototype.transaction = function(...args) {
  const txn = nativeTransaction.apply(this, args);
  if (this.name === LAB.dbName) {
    log.push(["tx-start", txn.mode, txn.durability]);
    txn.addEventListener("complete", () => log.push(["tx-complete", txn.mode, txn.durability]));
    txn.addEventListener("abort", () => log.push(["tx-abort", txn.mode, txn.durability]));
  }
  return txn;
};

async function request(which, key, fields) {
  const r = await fetch("/__v3/" + which, {
    method:"POST", cache:"no-store", credentials:"omit", redirect:"error",
    headers:{ "Content-Type":"application/json", "X-Sanbit-V3-QA":key },
    body:JSON.stringify(fields),
  });
  if (r.status === 403 || r.status === 409) return null;
  if (!r.ok) throw new Error("unexpected fixture authority response");
  return await r.json();
}

async function hashBytes(bytes) {
  return [...new Uint8Array(await crypto.subtle.digest("SHA-256", bytes))]
    .map(n => n.toString(16).padStart(2,"0")).join("");
}

const snapshotPage = () => ({
  href:location.href, secureContext:isSecureContext === true, topLevel:window.top === window,
});

async function boot({ key, ticket, mode, canonical, catalogKeys }) {
  if (session) throw new Error("fresh tab required for another lease");
  const knownSamples = new Set(canonical);
  session = await acquireWebV2BrowserLab({
    enabled:true, spendReservation: fields => request("spend", key, fields),
  });
  if (!session) return { status:"no-owner-or-capability" };
  const scope = session.scope;
  gate = createDeploymentAdapter({
    deployment:LAB, catalogKeys, observePage:snapshotPage,
    authorize: t => request("authorize", key, { ...scope, ticket:t, mode }),
    holds:session.holds, spendFresh:session.spendFresh, journal:session.journal,
    isCanonical: text => knownSamples.has(text),
    isCanonicalEmpty: text => text === LAB.empty, sha256:hashBytes,
  });
  const result = await gate.admit(ticket);
  return { ...result, scope, genuineHeld:session.holds(scope) };
}

async function holdOnly() {
  if (session) throw new Error("fresh tab required");
  session = await acquireWebV2BrowserLab({
    enabled:true, spendReservation: () => { throw new Error("unexpected spend for lock-only boundary"); },
  });
  return session?.holds(session.scope) === true;
}

async function closeOwner() {
  if (!session) return null;
  await session.close();
  return session.holds(session.scope);
}

async function locked() {
  const state = await navigator.locks.query();
  return {
    held:state.held.filter(x => x.name === LAB.lockName).map(x => x.mode),
    pending:state.pending.filter(x => x.name === LAB.lockName).length,
  };
}

async function raw(id) {
  if (!session) throw new Error("real owner required");
  return await session.journal.probe(session.scope, id, () => session.holds(session.scope));
}

// The QA controller supplies a generated reservation capability directly
// to the isolated test page. No credential is present in HTML or the URL.
Object.defineProperty(globalThis, "sanbitV3LabQA", { value:Object.freeze({
  boot, holdOnly, closeOwner, locked, raw,
  submit: (id, text) => gate.submit(id, text),
  retry: id => gate.retry(id),
  current: () => gate?.status() ?? null,
  trace: () => structuredClone(log),
  targetInventory: async () => (await nativeInventory.call(indexedDB))
    .filter(e => e.name === LAB.dbName).map(e => ({ name:e.name, version:e.version })),
  disableInventory: () => Object.defineProperty(indexedDB, "databases", { value:undefined }),
  armActualEraseAfterList: () => { eraseAfterList = true; },
}), configurable:false });
