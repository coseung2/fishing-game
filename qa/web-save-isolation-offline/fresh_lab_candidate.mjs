/* Detached assembler and pure policy. No listeners, disk access, fetch, or deployment. */
import {createHash, createPublicKey, randomBytes, verify as cryptoVerify} from 'node:crypto';

export const ORIGIN='http://127.0.0.1:18746', LEGACY='http://127.0.0.1:18745';
export const ROUTE='/lab/index.html', CLAIM='/lab/claim-v1';
export const MARKER='sanbit-owned-fresh-lab-v1@3d89d4ef34485a93629db671a68a7ca8e24e6d6c';
export const PROTOCOL='sanbit-owned-fresh-claim-v1';
export const STOCK_SHELL='ca2ad59b3edeb5e5692337ac83112b3fd3e6f9f0';
export const STOCK_PRESETS='d278c72ef930667ce2288bd4ba14f3ef81f1cc85';
export const GATE_SOURCE_SHA256='63473bab7004803cf0b26bde28c3c0c425457858ea75038e8697bd6af521f286';
const HOST='127.0.0.1:18746', EXPIRES=30_000, ASSET_TIME=180_000;
const HEX_FIELDS=['bundle_sha256','provision_sha256','profile_sha256','socket_sha256',
  'engine_js_sha256','authority_public_raw','reservation_public_raw'];
const FIXED={marker:MARKER,origin:ORIGIN,legacy_origin:LEGACY,route:ROUTE};
const allowedAssets=Object.freeze({
  'index.js':['script'], 'index.wasm':['empty'], 'index.pck':['empty'],
  'index.audio.worklet.js':['audioworklet','script'], 'index.audio.position.worklet.js':['audioworklet','script']
});
const deny=()=>({action:'deny'});
export const hex=(x,n=64)=>typeof x==='string'&&x.length===n&&/^[0-9a-f]+$/.test(x)&&!/^0+$/.test(x);
export const flat=x=>JSON.stringify(Object.fromEntries(Object.keys(x).sort().map(k=>[k,x[k]])));
const shape=(x, names)=>x&&typeof x==='object'&&!Array.isArray(x)&&
  Object.keys(x).length===names.length&&names.every(k=>Object.hasOwn(x,k));
const keep=(ok,reason)=>{if(!ok)throw new Error(reason);};
const sha=x=>createHash('sha256').update(x).digest('hex');
const blob=x=>createHash('sha1').update('blob '+Buffer.byteLength(x)+'\0').update(x).digest('hex');
const jsonInline=x=>JSON.stringify(x).replaceAll('<','\\u003c').replaceAll('>','\\u003e')
  .replaceAll('\u2028','\\u2028').replaceAll('\u2029','\\u2029');
const one=(s,a)=>s.includes(a)&&s.indexOf(a)===s.lastIndexOf(a);
const take=(s,a,b)=>{
  keep(one(s,a)&&one(s,b)&&s.indexOf(a)<s.indexOf(b),'stock source boundary');
  return s.slice(s.indexOf(a)+a.length,s.indexOf(b));
};
function replaceOnce(s,old,value) {
  keep(one(s,old),'stock source anchor');
  return s.replace(old,()=>value);
}

export function sealDescriptor(incoming) {
  keep(shape(incoming,[...Object.keys(FIXED),...HEX_FIELDS])&&
    Object.entries(FIXED).every(([k,v])=>incoming[k]===v)&&HEX_FIELDS.every(k=>hex(incoming[k]))&&
    new Set(HEX_FIELDS.map(k=>incoming[k])).size===HEX_FIELDS.length,'unsealed descriptor');
  // External artifact review/provisioning supplies these values. There is no
  // default issuer key, port substitution or fixture-derived authority.
  return Object.freeze(Object.fromEntries(Object.keys(incoming).sort().map(k=>[k,incoming[k]])));
}

export function buildLabShell(stock, gateSource, descriptor) {
  const d=sealDescriptor(descriptor);
  keep(typeof stock==='string'&&blob(stock)===STOCK_SHELL,'wrong stock SaveSession.html');
  keep(typeof gateSource==='string'&&sha(gateSource)===GATE_SOURCE_SHA256&&gateSource.startsWith('/* Inline, fresh-only.')&&
    gateSource.includes('function wireFreshLab(')&&!/<!--|<\/script/i.test(gateSource),'invalid reviewed gate source');
  // The final listener must independently pin this output and the gate source.
  // The stock app markup is in a JS string, not parsed/discovered pre-admission.
  const licenseAndHead=take(stock,'<!DOCTYPE html>\n','\t\t$GODOT_HEAD_INCLUDE\n');
  let gameBody=take(stock,'\t<body>\n','\t\t<script src="$GODOT_URL"></script>');
  gameBody=replaceOnce(gameBody,'src="$GODOT_SPLASH" ','');
  const stockScript=take(stock,'\t\t<script>\n','\t\t</script>');
  let scoped=take(stockScript,'const THREADED_ENGINE = $GODOT_THREADS_ENABLED;\n','\n\tfunction temporaryOnly(message)');
  const choices=take(scoped,'\n\tfunction offerReload(message, temporary) {','\n\tfunction reportBootFailure(grant) {');
  scoped=replaceOnce(scoped,'\n\tfunction offerReload(message, temporary) {'+choices,
    '\n\tfunction offerReload(message) {\n\t\tnotice.textContent = message;\n\t\tshow("notice");\n\t}\n');
  scoped=replaceOnce(scoped,'\t\t\twindow.location.reload();','\t\t\tterminal = true;');
  scoped=replaceOnce(scoped,'\t\t\tconsole.log(...args);','\t\t\t// Preserve the mount-failure diagnostic without printing asset capabilities.');
  scoped=replaceOnce(scoped,'\t\t\tconsole.error(error);','\t\t\tconsole.error("SANBIT_OWNED_LAB_BOOT_FAILED");');
  scoped=replaceOnce(scoped,'\t\tif (startTaken || pageSuspended) return;',
    '\t\tif (startTaken || pageSuspended || kind !== "owner" || lock !== heldLock) return;');
  keep(!scoped.includes("begin('temporary'")&&!scoped.includes('location.reload')&&
    !scoped.includes('.locks.request'), 'temporary or duplicate acquisition remained');

  const csp="default-src 'none'; script-src 'self' 'unsafe-inline' 'wasm-unsafe-eval'; connect-src 'self'; worker-src 'self' blob:; img-src 'self' data:; style-src 'unsafe-inline'; base-uri 'none'; object-src 'none'; form-action 'none'";
  return '<!DOCTYPE html>\n'+licenseAndHead+
    '\t\t<meta name="sanbit-owned-fresh-lab" content="'+MARKER+'">\n'+
    '\t\t<meta name="referrer" content="no-referrer">\n'+
    '\t\t<meta http-equiv="Content-Security-Policy" content="'+csp+'">\n'+
    '\t</head>\n\t<body>\n'+
    '\t<main id="fresh-lab-controls" style="padding:2rem;touch-action:auto"><h1>저장 격리 검수판</h1>'+
    '<p id="fresh-lab-notice" role="status">승인한 새 전용 검수 프로필로만 시작할 수 있어요.</p>'+
    '<button id="fresh-lab-start" type="button">전용 검수 시작</button></main>\n'+
    '\t<script>\n'+gateSource+'\n'+
    'const rawConfig = $GODOT_CONFIG;\n'+
    'const labThreads = $GODOT_THREADS_ENABLED;\n'+
    'function bootStock(asset, heldLock, release) {\n'+
    '  const fileSizes = Object.fromEntries(Object.entries(rawConfig.fileSizes || {}).map(([k,v]) => [asset + k.slice(5),v]));\n'+
    '  const CONFIG = {...rawConfig, executable:asset, mainPack:asset+".pck", fileSizes};\n'+
    '  const template = document.createElement("template");\n'+
    '  template.innerHTML = '+jsonInline(gameBody)+';\n'+
    '  document.body.appendChild(template.content.cloneNode(true));\n'+
    scoped+'\n\tvoid begin("owner", heldLock, release);\n}());\n}\n'+
    'wireFreshLab(Object.freeze('+jsonInline(d)+'), bootStock, Object.freeze({threads:labThreads, executable:rawConfig.executable, serviceWorker:rawConfig.serviceWorker, fileSizes:rawConfig.fileSizes}));\n'+
    '\t</script>\n\t</body>\n</html>\n';
}

export function appendLabPreset(stock) {
  keep(typeof stock==='string'&&blob(stock)===STOCK_PRESETS,'wrong stock export_presets.cfg');
  const previous='[preset.1]\n'+take(stock,'[preset.1]\n','[preset.2]\n');
  let trial=previous.replaceAll('[preset.1','[preset.4');
  trial=replaceOnce(trial,'name="Web Protected"','name="Web Protected Fresh Lab"');
  trial=replaceOnce(trial,'export_path="../../web-protected/index.html"',
    'export_path="../../web-owned-fresh-lab/index.html"');
  trial=replaceOnce(trial,'html/custom_html_shell="res://tools/SaveSession.html"',
    'html/custom_html_shell="res://tools/FreshOwnedLab.generated.html"');
  keep(stock.endsWith('\n')&&!trial.includes('protected_points'),'wrong native prefix');
  return stock+'\n'+trial;
}

export function createGateway(descriptor, hooks) {
  const d=sealDescriptor(descriptor);
  keep(hooks && typeof hooks.consumeVerifiedFreshReservation==='function' &&
       typeof hooks.signCanonicalGrant==='function','required independent authority missing');
  const time=hooks.now||Date.now;
  const ticket=hooks.assetToken||(()=>randomBytes(32).toString('hex'));
  const importKey=key=>createPublicKey({type:'spki',format:'der',
    key:Buffer.concat([Buffer.from('302a300506032b6570032100','hex'),Buffer.from(key,'hex')])});
  const publicKey=importKey(d.authority_public_raw), reservationKey=importKey(d.reservation_public_raw);
  // Bind the external consumption signature to this exact launcher instance.
  // This independent nonce makes copying an old signed receipt into a restarted
  // gateway insufficient even before enforcing the external durable ledger.
  const launcher_instance_sha256=randomBytes(32).toString('hex');
  let attempted=false, active=null;
  const nowOkay=x=>Number.isSafeInteger(x)&&x>0;
  const bound=req=>req && req.host===HOST && req.connection?.listener_address==='127.0.0.1'&&
    req.connection?.peer_address==='127.0.0.1'&&req.connection?.listener_port===18746&&
    req.connection?.socket_sha256===d.socket_sha256&&
    req.connection?.owned_profile_sha256===d.profile_sha256&&
    req.connection?.verified_by_launcher===true;
  // Request connection attributes above are trusted adapter data from a verified
  // owned process/socket and cannot be supplied via headers. No adapter included.
  function route(req) {
    if(!bound(req))return deny();
    if(req.method==='GET'&&req.target===ROUTE&&req.mode==='navigate'&&req.dest==='document'&&
       ['none','same-origin'].includes(req.site)&&
       (req.origin===null||req.origin===ORIGIN))return {action:'shell'};
    if(req.method==='POST'&&req.target===CLAIM&&req.origin===ORIGIN&&
       req.site==='same-origin'&&req.mode==='same-origin'&&req.dest==='empty'&&
       req.contentType==='application/json')return {action:'claim'};
    if(req.method!=='GET'||req.site!=='same-origin'||!['same-origin','cors'].includes(req.mode)||
      (req.origin!==null&&req.origin!==ORIGIN)||!active||time()>=active.until||
      typeof req.target!=='string'||!req.target.startsWith(active.prefix))return deny();
    const leaf=req.target.slice(active.prefix.length);
    if(!Object.hasOwn(allowedAssets,leaf)||!allowedAssets[leaf].includes(req.dest))return deny();
    // This opaque route can only select one reviewed manifest entry, never a
    // source path. Never emit the capability into logs/referrers.
    return {action:'asset',asset:leaf,bundle_sha256:d.bundle_sha256};
  }

  async function issue(req, raw) {
    if(route(req).action!=='claim'||attempted||typeof raw!=='string'||Buffer.byteLength(raw)>1024)
      return null;
    let q;
    try { q=JSON.parse(raw); } catch (_) { return null; }
    if(!shape(q,['protocol','challenge','marker','provision_sha256'])||flat(q)!==raw||
       q.protocol!==PROTOCOL||!hex(q.challenge)||q.marker!==MARKER||
       q.provision_sha256!==d.provision_sha256)return null;
    attempted=true; // No retry in this process, including unknown results.
    const ledgerRequest=Object.freeze({
      version:'sanbit-external-fresh-reservation-v1', launcher_instance_sha256,
      marker:MARKER, origin:ORIGIN,
      legacy_origin:LEGACY, route:ROUTE, challenge:q.challenge,
      bundle_sha256:d.bundle_sha256, profile_sha256:d.profile_sha256,
      socket_sha256:d.socket_sha256, provision_sha256:d.provision_sha256,
      engine_js_sha256:d.engine_js_sha256, authority_public_raw:d.authority_public_raw
    });
    try {
      // Must be an independently-owned atomic durable consume, NOT a Map,
      // localStorage, URL token, empty IDB list, or this closure's attempted bit.
      // The external issuer verifies prior owner intent, exact bundle/profile/
      // socket custody and new profile; a restart must see the same spent mark.
      const receipt=await hooks.consumeVerifiedFreshReservation(ledgerRequest);
      if(!shape(receipt,['status','commitment_sha256','consumption_sha256','signature'])||
        !hex(receipt.signature,128)||receipt.status!=='durably-consumed-verified-fresh-owner'||
        receipt.commitment_sha256!==sha(flat(ledgerRequest))||
        !hex(receipt.consumption_sha256))return null;
      const {signature:reservationProof, ...witness}=receipt;
      if(!cryptoVerify(null,Buffer.from(flat(witness)),reservationKey,Buffer.from(reservationProof,'hex')))
        return null;
      const issued_ms=time(), asset_ticket=ticket();
      if(!nowOkay(issued_ms)||!hex(asset_ticket)||asset_ticket===receipt.consumption_sha256)return null;
      const payload=flat({
        protocol:PROTOCOL, challenge:q.challenge, marker:MARKER, origin:ORIGIN,
        legacy_origin:LEGACY, route:ROUTE, bundle_sha256:d.bundle_sha256,
        profile_sha256:d.profile_sha256, socket_sha256:d.socket_sha256,
        provision_sha256:d.provision_sha256, engine_js_sha256:d.engine_js_sha256,
        decision:'fresh-owner-only',authority:'independently-witnessed-and-durably-consumed',
        issued_ms, expires_ms:issued_ms+EXPIRES, asset_ticket,
        consumption_sha256:receipt.consumption_sha256
      });
      const signature=await hooks.signCanonicalGrant(payload);
      if(!hex(signature,128)||!cryptoVerify(null,Buffer.from(payload),publicKey,Buffer.from(signature,'hex'))||
        route(req).action!=='claim'||time()>=issued_ms+EXPIRES)return null;
      active={prefix:'/lab/session/'+asset_ticket+'/',until:issued_ms+ASSET_TIME};
      return flat({payload,signature});
    } catch (_) { return null; }
  }

  return Object.freeze({route,issue});
}
