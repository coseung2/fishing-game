import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { mkdtemp, readFile, rm, symlink, writeFile } from 'node:fs/promises';
import { request } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { runInNewContext } from 'node:vm';
import { brotliCompressSync, brotliDecompressSync } from 'node:zlib';
import { serveWebReview, wasmEncoding } from './serve-web-review.mjs';

const EMPTY_WASM = Buffer.from([0,97,115,109,1,0,0,0]);
const PCK = Buffer.from('GDPC loopback fixture');
const HTML = '<html><script>const GODOT_THREADS_ENABLED = false;</script></html>';
const entry = (file, bytes) => ({ file, bytes: bytes.length, sha256: createHash('sha256').update(bytes).digest('hex') });

async function fixture(t, makeBr = false) {
  const dir = await mkdtemp(join(tmpdir(), 'fishing-web-review-'));
  t.after(() => rm(dir, { recursive: true, force: true }));
  for (const [name, content] of Object.entries({
    'index.html': HTML, 'index.js': '// test', 'index.wasm': EMPTY_WASM,
    'index.pck': PCK, 'private.txt': 'not an export file'
  })) await writeFile(join(dir, name), content);
  if (makeBr) {
    const br = brotliCompressSync(EMPTY_WASM);
    await writeFile(join(dir, 'index.wasm.br'), br);
    await writeFile(join(dir, 'index.wasm.transport.json'), JSON.stringify({
      schema_version: 1, request_path: '/index.wasm', content_type: 'application/wasm',
      codec: { encoding: 'br' }, identity: entry('index.wasm', EMPTY_WASM),
      brotli: entry('index.wasm.br', br), unchanged_pck: entry('index.pck', PCK),
    }));
  }
  return dir;
}
async function stop(server) {
  await new Promise((resolve, reject) => {
    server.close(error => error ? reject(error) : resolve());
    server.closeAllConnections();
  });
}
function get(root, path, headers, method = 'GET') {
  const address = new URL(root);
  return new Promise((resolve, reject) => {
    const req = request({
      host: address.hostname, port: address.port, path, method, headers,
    }, res => {
      const chunks = [];
      res.on('data', chunk => chunks.push(chunk));
      res.on('end', () => resolve({ status: res.statusCode, headers: res.headers, data: Buffer.concat(chunks) }));
      res.on('error', reject);
    });
    req.on('error', reject);
    req.end();
  });
}

test('identity serves WebAssembly with exact MIME, no directory browsing, loopback only', async t => {
  const f = await serveWebReview(await fixture(t), {port:0});
  t.after(() => stop(f.server));
  assert.equal(f.server.address().address, '127.0.0.1');
  assert.equal((await get(f.url,'/')).data.toString(), HTML);
  const wasm = await get(f.url,'/index.wasm', {'Accept-Encoding':'gzip, br'});
  assert.equal(wasm.headers['content-type'], 'application/wasm');
  assert.equal(wasm.headers['cache-control'], 'no-store');
  assert.equal(wasm.headers['content-encoding'], undefined);
  assert.deepEqual(wasm.data, EMPTY_WASM);
  assert.equal((await get(f.url,'/index.wasm',{},'HEAD')).data.length, 0);
  assert.equal((await get(f.url,'/index.pck')).headers['content-type'], 'application/octet-stream');
  assert.ok(await WebAssembly.compileStreaming(await fetch(new URL('/index.wasm',f.url))));
  for (const path of ['/private.txt','/%2e%2e/private.txt','/index.wasm.br','/index.wasm.transport.json']) {
    assert.equal((await get(f.url,path)).status, 404, path);
  }
  assert.equal((await get(f.url,'/index.html',{ Host:'example.invalid' })).status, 400);
  assert.equal((await get(f.url,'/index.html',{},'POST')).status, 405);
});

test('verified Brotli serves same canonical URL, negotiation and exact raw fallback', async t => {
  const f = await serveWebReview(await fixture(t,true), {port:0,brotli:true});
  t.after(() => stop(f.server));
  const br = await get(f.url,'/index.wasm',{'Accept-Encoding':'gzip, br'});
  assert.equal(br.headers['content-type'],'application/wasm');
  assert.equal(br.headers['content-encoding'],'br');
  assert.equal(br.headers.vary,'Accept-Encoding');
  assert.deepEqual(brotliDecompressSync(br.data), EMPTY_WASM);
  assert.deepEqual((await get(f.url,'/index.wasm',{'Accept-Encoding':'br;q=0'})).data, EMPTY_WASM);
  assert.equal((await get(f.url,'/index.wasm',{'Accept-Encoding':'br;q=0, identity;q=0'})).status,406);
  assert.equal(wasmEncoding('br;q=0.2,identity;q=0.9',true),'identity');
  assert.equal(wasmEncoding('br;q=oops,*;q=1',true),'identity');
  const response = await fetch(new URL('/index.wasm',f.url),{headers:{'Accept-Encoding':'br'}});
  assert.equal(response.headers.get('content-encoding'),'br');
  assert.ok(await WebAssembly.compileStreaming(response));
});

test('preflight fails closed on threaded builds, corrupt originals or stale sidecars', async t => {
  const dir = await fixture(t,true);
  await writeFile(join(dir,'index.pck'),Buffer.concat([PCK,Buffer.from(' changed')]));
  await assert.rejects(serveWebReview(dir,{port:0,brotli:true}),/do not match/);
  await writeFile(join(dir,'index.wasm'),'not wasm');
  await assert.rejects(serveWebReview(dir,{port:0}),/expected Web export/);
  await writeFile(join(dir,'index.html'),HTML.replace('false','true'));
  await assert.rejects(serveWebReview(dir,{port:0}),/single-threaded/);
});

test('port and origin stay fixed across restart; do not silently switch when occupied', async t => {
  const dir = await fixture(t);
  const one = await serveWebReview(dir,{port:0});
  const port = Number(new URL(one.url).port);
  try { await assert.rejects(serveWebReview(dir,{port}),{code:'EADDRINUSE'}); }
  finally { await stop(one.server); }
  const restarted = await serveWebReview(dir,{port});
  t.after(() => stop(restarted.server));
  assert.equal(restarted.url,one.url);
});

test('does not serve replaced or linked files', async t => {
  const dir = await fixture(t);
  const f = await serveWebReview(dir,{port:0});
  t.after(() => stop(f.server));
  await writeFile(join(dir,'index.js'),'// changed after startup');
  assert.equal((await get(f.url,'/index.js')).status,409);
  try { await symlink(join(dir,'private.txt'),join(dir,'index.png'),'file'); }
  catch (error) {
    if (process.platform === 'win32' && error.code === 'EPERM') return;
    throw error;
  }
  await assert.rejects(serveWebReview(dir,{port:0}),/Not a regular/);
});

test('sampler distinguishes CSS dimensions from backing pixels and rejects blur', async () => {
  const source = await readFile(new URL('./sample-review-frames.js', import.meta.url), 'utf8');
  let report, timestamp=0;
  class Canvas {
    width=1920;
    height=1080;
    getBoundingClientRect() { return { width:1280, height:720 }; }
  }
  const canvas = new Canvas();
  const context = {
    location: { hostname:'127.0.0.1', protocol:'http:' }, HTMLCanvasElement: Canvas, devicePixelRatio: 1.5,
    document: { querySelector: selector => selector === '#canvas' ? canvas : null, hasFocus: () => true, hidden: false },
    console: {info() {}, table(data) {report = data;}}, clearTimeout() {}, cancelAnimationFrame() {},
    setTimeout(fn, ms) { if (ms === 5000) queueMicrotask(fn); },
    requestAnimationFrame(fn) { queueMicrotask(() => fn(timestamp+=16.67)); return 1; },
  };
  await runInNewContext(source, context);
  assert.equal(report.css, '1280×720');
  assert.equal(report.framebuffer, '1920×1080');
  assert.equal(report.approxRafHz, 60);
  assert.equal(report.p95Ms, 16.7);
  context.document.hasFocus = () => false;
  await assert.rejects(runInNewContext(source, context), /not focused/);
});
