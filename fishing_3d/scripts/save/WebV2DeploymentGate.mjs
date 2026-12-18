/**
 * Detached fail-closed admission for the isolated Web V2 journal.
 *
 * No global installation and no default deployment. The current scope is the
 * authenticated, private /optin loopback shell only. This module never opens
 * IndexedDB/IDBFS itself, obtains credentials, touches legacy data, or selects
 * an alternate backend. Trusted shell, lease/provisioning and a strict
 * no-create journal port must all be connected and independently verified.
 */
const PATH = "/optin/index.html";
const PLAN = "sanbit-v2-loopback-admission-1";
export const PORT = "sanbit-v2-private-no-create-witness-3";
const MAX_TEXT = 4_000_000;
const MAX_ROWS = 20_000;
const LEGACY_CAP = 9;
const BEGIN = '{"format":"sanbit.collection.v2","rows":[';
const END = "]}";
const EMPTY = BEGIN + END;
const SPECIES_KEY = /^[a-z][a-z0-9_]{0,63}$(?![\s\S])/;
const PLACES = new Set(["bag", "tank", "release"]);
const MAX_SESSION_OPS = 256;
const HEX = /^[0-9a-f]{32}$/;
const HASH = /^[0-9a-f]{64}$/;
const encoder = new TextEncoder();
const decoder = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true });
const freeze = Object.freeze;
const isId = x => typeof x === "string" && x.length === 32 && HEX.test(x);
const isHash = x => typeof x === "string" && x.length === 64 && HASH.test(x);
const positive = x => Number.isSafeInteger(x) && x > 0;
const callable = x => typeof x === "function";
const result = (status, reason, more = {}) => freeze({ status, reason, ...more });

function bytes(text) {
  if (typeof text !== "string" || !text.length || text.length > MAX_TEXT) return null;
  const data = encoder.encode(text);
  // Reject replacement on unpaired surrogates; do not normalize canonical data.
  return data.length <= MAX_TEXT && decoder.decode(data) === text ? data : null;
}

function loopback(value) {
  if (typeof value !== "string" || !/^http:\/\/127\.0\.0\.1:[1-9][0-9]{3,4}$/.test(value)) return null;
  try {
    const u = new URL(value);
    return u.origin === value && Number(u.port) >= 1024 ? value : null;
  } catch { return null; }
}

function pinCatalog(keys) {
  if (!Array.isArray(keys) || keys.length < LEGACY_CAP) return null;
  const copy = Array.from(keys);
  return copy.every(k => typeof k === "string" && SPECIES_KEY.test(k)) &&
    new Set(copy).size === copy.length ? freeze(copy) : null;
}

function pinTarget(deployment) {
  const origin = deployment?.protocol === PLAN ? loopback(deployment.origin) : null;
  const profile = deployment?.profile, epoch = deployment?.epoch;
  if (!origin || !isId(profile) || !positive(epoch)) return null;
  // epoch is the independently provisioned storage generation, not the lease
  // counter. A lease rotation must keep this namespace unchanged.
  return freeze({ origin, path: PATH, profile, epoch,
    namespace: "sanbit-v2-private:" + profile + ":" + epoch });
}

function collectionText(text) {
  return typeof text === "string" && text.startsWith(BEGIN) && text.endsWith(END);
}

function extendedRowText(row, keys) {
  if (!row || typeof row !== "object" || Array.isArray(row)) return null;
  const { id, species, cm10, grams, place, appearance_seed } = row;
  const seeded = Object.hasOwn(row, "appearance_seed");
  if (Object.keys(row).length !== (seeded ? 6 : 5) || !Number.isSafeInteger(id) ||
      id < LEGACY_CAP || id > 2147483647 || id >= keys.length || species !== keys[id] ||
      !positive(cm10) || cm10 > 100000 || !positive(grams) || grams > 100000000 ||
      !PLACES.has(place) || (seeded && (!positive(appearance_seed) || appearance_seed > 2147483647)))
    return null;
  // Exact ASCII key order and integer spellings of ExtendedCollectionCodec.
  return JSON.stringify({ ...(seeded ? { appearance_seed } : {}), cm10, grams, id, place, species });
}

function appendsOneRow(prior, candidate, keys) {
  if (!collectionText(prior) || !collectionText(candidate) || candidate.length <= prior.length) return false;
  const boundary = prior.length - END.length;
  if (!candidate.startsWith(prior.slice(0, boundary))) return false;
  const hasRows = boundary !== BEGIN.length;
  if (hasRows && candidate[boundary] !== ",") return false;
  const extra = candidate.slice(boundary + (hasRows ? 1 : 0), -END.length);
  // A comma, a second row, a changed prefix, duplicate keys, or alternate
  // spelling cannot masquerade as one canonical appended record.
  try { return extendedRowText(JSON.parse(extra), keys) === extra; }
  catch { return false; }
}

function copyGrant(raw, ticket, target) {
  if (!raw || raw.ticket !== ticket || raw.origin !== target.origin || raw.path !== PATH ||
      raw.profile !== target.profile || raw.epoch !== target.epoch || !isId(raw.lease) ||
      (raw.mode !== "cold" && raw.mode !== "fresh")) return null;
  // From the trusted authority; not a DOM flag, query argument or local marker.
  const scope = freeze({ ...target, lease: raw.lease });
  if (raw.mode === "fresh") {
    // A new, never previously used profile proved outside this storage partition.
    if (raw.basis !== "reserved-never-used" || !isId(raw.bootstrap) || !bytes(raw.empty)) return null;
    return freeze({ mode:"fresh", scope, ticket, id:raw.bootstrap, text:raw.empty });
  }
  const c = raw.checkpoint;
  if (raw.basis !== "externally-known-autonomous-v2" || !c || !isId(c.id) || !isId(c.writer) ||
      c.writer === scope.lease || !(c.before === "absent" || isHash(c.before)) || !bytes(c.text)) return null;
  if (c.kind !== (c.before === "absent" ? "init" : "commit")) return null;
  return freeze({ mode:"cold", scope, ticket, id:c.id, kind:c.kind, writer:c.writer,
    before:c.before, text:c.text });
}

const sameScope = (a, b) => !!a && a.origin === b.origin && a.path === b.path &&
  a.profile === b.profile && a.epoch === b.epoch && a.namespace === b.namespace;
const exactAbsence = (probe, scope) => probe?.kind === "absent" &&
  probe.readonlyComplete === true && probe.databaseExists === false && sameScope(probe, scope) &&
  probe.checkpoint === null && probe.receipt === null;

const sameCheckpoint = (row, expected) => !!row && !!expected &&
  row.id === expected.id && row.writer === expected.writer && row.text === expected.text;

function sameReceipt(receipt, scope, expected) {
  return !!receipt && !!expected && sameScope(receipt, scope) &&
    receipt.id === expected.id && receipt.kind === expected.kind && receipt.writer === expected.writer &&
    receipt.before === expected.before && receipt.after === expected.after;
}

function exactCheckpoint(probe, scope, expected) {
  return probe?.kind === "snapshot" && probe.readonlyComplete === true &&
    probe.databaseExists === true && sameScope(probe, scope) &&
    sameCheckpoint(probe.checkpoint, expected) && sameReceipt(probe.receipt, scope, expected);
}

/**
 * The factory inputs are privileged capabilities supplied by the verified
 * shell, not values from users or JavaScriptBridge command arguments.
 *
 * deployment => externally anchored {origin, protocol, profile, epoch}
 * catalogKeys => pinned ordered species_id keys from the exact game catalog
 * observePage() => {href, secureContext, topLevel}
 * authorize(ticket) => externally anchored grant for exactly that profile/generation
 * holds(scope) => live synchronous exclusive lease, including exact scope.lease;
 *   a cold admission uses a fresh lease nonce, distinct from its prior writer
 * spendFresh(grant) => {status:"spent-now", ticket, profile, epoch, lease, bootstrap}
 *   from a durable authority outside the browser DB that is being checked.
 * isCanonical(text) and isCanonicalEmpty(text) => trusted codec booleans
 * journal.probe(scope, id, guard) => existing-only, completed readonly
 *   evidence (never upgrades/creates storage); distinguish no database
 *   from an existing store or schema without its expected row
 * journal.createFresh(operation, guard) => strict atomic genesis + receipt,
 *   exact fresh-only absence check, guard checked again before any writes
 * journal.commitExisting(operation, guard, admitAppend) => existing-only CAS.
 *   Before any write it calls admitAppend once, synchronously inside the
 *   same transaction, using the exact current checkpoint, its prior receipt,
 *   and the receipt indexed by operation.id. The snapshot contains scope
 *   fields plus {transactionActive:true, databaseExists:true, checkpoint,
 *   priorReceipt, operationReceipt}; null operationReceipt means proven
 *   absent. No write when checking fails or evidence is missing. Both the
 *   one-row append and new immutable receipt land atomically. Keep all
 *   receipt IDs for the generation (no pruning/reuse); guard is checked
 *   again just before writes. A write result is not a readonly witness.
 */
export function createDeploymentAdapter(options = {}) {
  const { deployment, catalogKeys, observePage, authorize, holds, spendFresh, journal,
          isCanonical, isCanonicalEmpty, sha256 } = options ?? {};
  const target = pinTarget(deployment), keys = pinCatalog(catalogKeys);
  const origin = target?.origin;
  const capable = !!target && !!keys && journal?.protocol === PORT && callable(journal.probe) &&
    callable(journal.createFresh) && callable(journal.commitExisting) &&
    [observePage, authorize, holds, spendFresh, isCanonical, isCanonicalEmpty, sha256].every(callable);
  let started = false, closed = false, leaseBroken = false, scope = null;
  let confirmed = null, pending = null, lastWitness = null, busy = false, reason = capable ? "not-admitted" : "disabled";
  const used = new Set();

  function pageMatches() {
    if (!capable || closed) return false;
    try {
      const p = observePage();
      return p?.href === origin + PATH && p.secureContext === true && p.topLevel === true;
    } catch { return false; }
  }
  function live() {
    if (!scope || closed || leaseBroken) return false;
    try { if (pageMatches() && holds(scope) === true) return true; } catch { /* fail closed */ }
    // Loss is terminal for this instance. A resumed/stale token must not
    // revive its cached readiness or resubmit a pending operation.
    leaseBroken = true;
    return false;
  }
  function readonly(why) {
    reason = why;
    confirmed = null; pending = null; lastWitness = null; busy = false; closed = true;
    return result("read-only", why);
  }
  function waiting(why) {
    reason = why;
    return result("pending", why, pending ? { id:pending.id } : {});
  }
  function status() {
    if (!capable) return result("read-only", "disabled");
    if (closed) return result("read-only", reason);
    if (scope && !live()) return readonly("owner-or-origin-lost");
    if (busy || pending) return waiting(reason);
    return confirmed ? result("ready", "verified", { bytes:confirmed.text, checkpoint:confirmed.id }) :
      result("read-only", reason);
  }
  function canonical(text) {
    try { return !!bytes(text) && collectionText(text) && isCanonical(text) === true; }
    catch { return false; }
  }
  function restoredCount(text, empty) {
    if (!canonical(text)) return null;
    try {
      if (empty) return text === EMPTY && isCanonicalEmpty(text) === true ? 0 : null;
      // Independent admission to the extended-only shard: a v1/stale/unknown
      // row cannot be offered as a new history, even with a valid envelope.
      const decoded = JSON.parse(text).rows;
      if (!Array.isArray(decoded) || decoded.length > MAX_ROWS) return null;
      const rows = decoded.map(row => extendedRowText(row, keys));
      return !rows.includes(null) && BEGIN + rows.join(",") + END === text ? rows.length : null;
    } catch { return null; }
  }
  async function digest(text) {
    const value = await sha256(bytes(text));
    if (!isHash(value)) throw Error("invalid digest");
    return value;
  }
  async function read(id) {
    if (!live()) return null;
    try { return await journal.probe(scope, id, live); } catch { return null; }
  }
  async function seal(id, kind, prior, next) {
    const after = await digest(next);
    if (!live()) return null;
    return freeze({ scope, id, kind, writer:scope.lease, prior, priorBytes:prior?.text ?? null,
      text:next, count:prior ? prior.count + 1 : 0, before:prior?.after ?? "absent", after });
  }
  function publish(expected, own = null) {
    confirmed = freeze({ id:expected.id, text:expected.text, writer:expected.writer,
      count:expected.count, kind:expected.kind, before:expected.before, after:expected.after });
    lastWitness = own;
    pending = null; busy = false; reason = "verified";
    return status();
  }
  async function witness(op) {
    const probe = await read(op.id);
    if (!live() || op !== pending) return readonly("owner-or-origin-lost");
    if (exactCheckpoint(probe, scope, op)) return publish(op, op);
    if (probe?.kind === "absent" && probe.readonlyComplete === true) return readonly("ambiguous-absence");
    if (probe?.kind === "unknown" || probe == null) return waiting("awaiting-readonly-witness");
    // A completed prior checkpoint without a new receipt might simply precede
    // eventual visibility. No rollback and never re-issue the mutation.
    if (op.prior === confirmed && op.prior && probe.kind === "snapshot" &&
        probe.readonlyComplete === true && probe.databaseExists === true &&
        sameScope(probe, scope) && sameCheckpoint(probe.checkpoint, op.prior) && probe.receipt === null)
      return waiting("only-prior-checkpoint-witnessed");
    return readonly("checkpoint-or-receipt-mismatch");
  }

  async function admit(ticket) {
    if (!capable) return result("read-only", "disabled");
    if (started || closed) return result("read-only", "already-attempted");
    started = true;
    if (!isId(ticket) || !pageMatches()) return readonly("wrong-or-disabled-origin");
    busy = true; reason = "checking-admission";
    try {
      const g = copyGrant(await authorize(ticket), ticket, target);
      if (!g || !pageMatches()) return readonly("unproven-history-or-origin");
      scope = g.scope;
      if (!live()) return readonly("owner-denied-or-contended");
      const count = restoredCount(g.text, g.mode === "fresh");
      if (count === null) return readonly("unverified-canonical-bytes");
      if (g.mode === "cold") {
        const expected = freeze({ ...g, count, after:await digest(g.text) });
        const probe = await read(g.id);
        if (!live()) return readonly("owner-or-origin-lost");
        if (!exactCheckpoint(probe, scope, expected))
          return readonly(probe?.kind === "absent" ? "ambiguous-absence" : "checkpoint-mismatch");
        used.add(g.id);
        return publish(expected);
      }
      // No proof of absence, no provisioning. This read never opens/creates
      // an old store, nor may it initialize the candidate namespace.
      const probe = await read(g.id);
      if (!live()) return readonly("owner-or-origin-lost");
      if (!exactAbsence(probe, scope)) return readonly("fresh-reservation-not-empty");
      const op = await seal(g.id, "init", null, g.text);
      if (!op || !live()) return readonly("owner-or-origin-lost");
      const spent = await spendFresh(g);
      if (!spent || spent.status !== "spent-now" || spent.ticket !== ticket ||
          spent.profile !== scope.profile || spent.epoch !== scope.epoch ||
          spent.lease !== scope.lease || spent.bootstrap !== op.id || !live())
        return readonly("fresh-reservation-not-spent-by-owner");
      // Only this call can initialize; retry never invokes it again.
      pending = op; used.add(op.id); reason = "awaiting-readonly-witness";
      try { await journal.createFresh(op, live); } catch { /* witness decides */ }
      return await witness(op);
    } catch { return readonly("admission-unavailable"); }
    finally { busy = false; }
  }

  async function submit(id, text) {
    if (!capable) return status();
    if (!live()) return readonly("owner-or-origin-lost");
    if (!confirmed || busy || pending) return status();
    // Two primitives, captured before the first await. Mutable caller objects
    // and opportunistic retry payloads can never overwrite a staged operation.
    if (!isId(id) || used.has(id) || used.size >= MAX_SESSION_OPS)
      return result("declined", "invalid-or-reused-operation");
    const prior = confirmed;
    if (prior.count >= MAX_ROWS || !canonical(text) || !appendsOneRow(prior.text, text, keys))
      return result("declined", "not-one-eligible-append");
    busy = true; reason = "checking-operation";
    try {
      const op = await seal(id, "commit", prior, text);
      if (!op || !live()) return readonly("owner-or-origin-lost");
      pending = op; used.add(op.id); reason = "awaiting-readonly-witness";
      let activeCompare = true, checked = false, allowed = false;
      const admitAppend = current => {
        if (!activeCompare || checked) { allowed = false; return false; }
        checked = true;
        allowed = live() && pending === op && current?.transactionActive === true &&
          current.databaseExists === true && sameScope(current, scope) &&
          current.operationReceipt === null && sameCheckpoint(current.checkpoint, prior) &&
          sameReceipt(current.priorReceipt, scope, prior) &&
          appendsOneRow(current.checkpoint.text, op.text, keys);
        return allowed;
      };
      try { await journal.commitExisting(op, live, admitAppend); }
      catch { /* witness decides */ }
      finally { activeCompare = false; }
      if (!live()) return readonly("owner-or-origin-lost");
      if (!allowed) return readonly("checkpoint-or-operation-conflict");
      return await witness(op);
    } catch { return readonly("commit-unavailable"); }
    finally { busy = false; }
  }

  async function retry(id) {
    if (!capable) return status();
    if (!live()) return readonly("owner-or-origin-lost");
    if (busy) return pending?.id === id ? status() : result("declined", "wrong-operation");
    // If delivery of the last successful result was lost, prove it again
    // read-only rather than replying from a cached success or issuing a write.
    const op = pending ?? lastWitness;
    if (!op || id !== op.id) return result("declined", "wrong-operation");
    pending = op; busy = true; reason = "awaiting-readonly-witness";
    try { return await witness(op); }
    catch { return readonly("witness-unavailable"); }
    finally { busy = false; }
  }

  return freeze({ status, admit, submit, retry, close: () => readonly("closed") });
}
