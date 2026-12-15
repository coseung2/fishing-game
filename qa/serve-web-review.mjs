// Private loopback review for an already-exported, single-threaded Godot 4.6.1 Web build.
import { createHash } from 'node:crypto';
import { once } from 'node:events';
import { lstat, open, realpath } from 'node:fs/promises';
import { createServer } from 'node:http';
import { join, resolve } from 'node:path';
import { pipeline } from 'node:stream/promises';
import { pathToFileURL } from 'node:url';
import { createBrotliDecompress } from 'node:zlib';

const HOST = '127.0.0.1';
const FILES = {
  'index.html': 'text/html; charset=utf-8',
  'index.js': 'text/javascript; charset=utf-8',
  'index.wasm': 'application/wasm',
  'index.pck': 'application/octet-stream',
  'index.audio.worklet.js': 'text/javascript; charset=utf-8',
  'index.audio.position.worklet.js': 'text/javascript; charset=utf-8',
  'index.png': 'image/png',
  'index.icon.png': 'image/png',
  'index.apple-touch-icon.png': 'image/png',
};
const CSP = [
  "default-src 'self' blob: data:",
  "script-src 'self' blob: 'unsafe-inline' 'unsafe-eval'",
  "style-src 'self' 'unsafe-inline'",
  "connect-src 'self'",
  "object-src 'none'",
  "frame-ancestors 'none'",
  "base-uri 'none'",
  "form-action 'none'",
].join('; ');

async function fingerprint(file, decoder = null, expectedBytes = file.info.size) {
  const handle = await openSame(file);
  const hash = createHash('sha256');
  let bytes = 0;
  const count = async iterable => {
    for await (const chunk of iterable) {
      bytes += chunk.length;
      if (bytes > expectedBytes) throw new Error('Export file has unexpected length: ' + file.name);
      hash.update(chunk);
    }
  };
  try {
    const read = handle.createReadStream({ autoClose: false, start: 0 });
    if (decoder) await pipeline(read, decoder, count);
    else await pipeline(read, count);
  } finally { await handle.close(); }
  if (bytes !== expectedBytes) throw new Error('Export file has unexpected length: ' + file.name);
  return { bytes, sha256: hash.digest('hex') };
}
async function fileInfo(dir, name) {
  const path = join(dir, name);
  const info = await lstat(path);
  if (!info.isFile() || !info.size) throw new Error('Not a regular, nonempty file: ' + name);
  return { name, path, info };
}
async function openSame(file) {
  const handle = await open(file.path, 'r');
  try {
    const newInfo = await handle.stat();
    if (!newInfo.isFile() || ['size','mtimeMs','dev','ino'].some(k => newInfo[k] !== file.info[k])) {
      throw new Error('Export changed; stop the launcher and use a fresh export: ' + file.name);
    }
    return handle;
  } catch (error) { await handle.close(); throw error; }
}
async function smallFile(file, limit) {
  if (file.info.size > limit) throw new Error('Unexpectedly large file: ' + file.name);
  const handle = await openSame(file);
  try { return await handle.readFile('utf8'); }
  finally { await handle.close(); }
}
async function magic(file, expected) {
  const handle = await openSame(file);
  const prefix = Buffer.alloc(expected.length);
  try {
    const { bytesRead } = await handle.read(prefix, 0, prefix.length, 0);
    if (bytesRead !== expected.length || !prefix.equals(expected)) {
      throw new Error('Not the expected Web export: ' + file.name);
    }
  } finally { await handle.close(); }
}
const equalDigest = (got, want, name) => got.bytes === want?.bytes && got.sha256 === want?.sha256 && want.file === name;

export function wasmEncoding(value, canBr) {
  const q = new Map();
  for (const item of (value ?? '').toLowerCase().split(',')) {
    const [coding, ...parameters] = item.trim().split(';').map(x => x.trim());
    if (!['br','identity','*'].includes(coding)) continue;
    const weight = parameters.length === 0 ? 1 :
      parameters.length === 1 ? /^q\s*=\s*(0(?:\.\d{0,3})?|1(?:\.0{0,3})?)$/.exec(parameters[0])?.[1] : undefined;
    if (weight === undefined && coding !== 'br') continue;
    q.set(coding, Math.min(q.get(coding) ?? 1, Number(weight ?? 0)));
  }
  const br = q.get('br') ?? q.get('*') ?? 0;
  const identity = q.get('identity') ?? (q.get('*') === 0 ? 0 : undefined);
  if (canBr && br > 0 && (identity === undefined || br >= identity)) return 'br';
  return identity === 0 ? null : 'identity';
}

export async function serveWebReview(directory, { port = 8097, brotli = false } = {}) {
  if (!Number.isInteger(port) || port < 0 || port > 65535) throw new Error('Invalid port');
  const dir = await realpath(directory);
  const files = {};
  for (const name of Object.keys(FILES)) {
    try { files[name] = await fileInfo(dir, name); }
    catch (error) {
      if (error.code !== 'ENOENT' || ['index.html','index.js','index.wasm','index.pck'].includes(name)) throw error;
    }
  }
  const html = await smallFile(files['index.html'], 512 * 1024);
  if (!html.includes('const GODOT_THREADS_ENABLED = false;')) throw new Error('Use the single-threaded Godot Web preset.');
  await magic(files['index.wasm'], Buffer.from([0,97,115,109,1,0,0,0]));
  await magic(files['index.pck'], Buffer.from('GDPC'));
  const wasm = await fingerprint(files['index.wasm']);
  const pck = await fingerprint(files['index.pck']);
  let brFile;
  if (brotli) {
    brFile = await fileInfo(dir, 'index.wasm.br');
    const m = JSON.parse(await smallFile(await fileInfo(dir, 'index.wasm.transport.json'), 16_384));
    if (m?.schema_version !== 1 || m.content_type !== 'application/wasm' || m.request_path !== '/index.wasm' ||
        m.codec?.encoding !== 'br' || !equalDigest(wasm, m.identity, 'index.wasm') ||
        !equalDigest(pck, m.unchanged_pck, 'index.pck') ||
        !equalDigest(await fingerprint(brFile), m.brotli, 'index.wasm.br') ||
        !equalDigest(await fingerprint(brFile, createBrotliDecompress(), wasm.bytes), m.identity, 'index.wasm')) {
      throw new Error('Brotli sidecar and manifest do not match this exact export.');
    }
  }
  const server = createServer({ requestTimeout: 10000 }, async (req, res) => {
    if (req.headers.host !== HOST + ':' + server.address().port) return res.writeHead(400).end();
    if (!['GET','HEAD'].includes(req.method)) return res.writeHead(405, { Allow: 'GET, HEAD' }).end();
    const route = req.url.split('?', 1)[0];
    if (route === '/favicon.ico') return res.writeHead(204).end();
    const name = route === '/' ? 'index.html' : route.slice(1);
    if (!route.startsWith('/') || !Object.hasOwn(files, name)) return res.writeHead(404).end();
    const encoding = name === 'index.wasm' ? wasmEncoding(req.headers['accept-encoding'], !!brFile) : 'identity';
    if (encoding === null) return res.writeHead(406, { Vary: 'Accept-Encoding' }).end();
    const file = encoding === 'br' ? brFile : files[name];
    let handle;
    try {
      handle = await openSame(file);
      res.writeHead(200, {
        'Content-Type': FILES[name], 'Content-Length': file.info.size, 'Cache-Control': 'no-store',
        'Content-Security-Policy': CSP, 'X-Content-Type-Options': 'nosniff', 'Referrer-Policy': 'no-referrer',
        ...(name === 'index.wasm' ? { 'Vary': 'Accept-Encoding' } : {}),
        ...(encoding === 'br' ? { 'Content-Encoding': 'br' } : {}),
      });
      if (req.method === 'HEAD') res.end();
      else await pipeline(handle.createReadStream({autoClose:false,start:0}), res);
    } catch (error) {
      if (!res.headersSent && !res.destroyed) res.writeHead(409).end('Export changed. Restart after finishing the export.');
      else res.destroy();
    } finally { if (handle) await handle.close(); }
  });
  const listening = once(server, 'listening');
  server.listen(port, HOST);
  await listening;
  return { server, url: 'http://' + HOST + ':' + server.address().port + '/index.html', wasm, pck, brotli };
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const [dir, ...flags] = process.argv.slice(2);
  if (!dir || dir === '--help') {
    console.log('Usage: node qa/serve-web-review.mjs <web-export-folder> [--port 8097] [--brotli]');
    process.exitCode = dir ? 0 : 2;
  } else {
    try {
      if (Number(process.versions.node.split('.')[0]) < 22) throw new Error('Node.js 22+ is required.');
      const options = {};
      for (let i=0; i<flags.length; i++) {
        if (flags[i] === '--brotli') options.brotli = true;
        else if (flags[i] === '--port' && /^\d+$/.test(flags[i+1] ?? '') && Number(flags[i+1]) >= 1024) {
          options.port = Number(flags[++i]);
        } else throw new Error('Unknown or invalid argument: ' + flags[i]);
      }
      const { server, url, wasm, pck, brotli } = await serveWebReview(dir, options);
      console.log(url);
      console.log('WASM', wasm.bytes, 'bytes SHA256', wasm.sha256, brotli ? '(verified Brotli available)' : '(identity)');
      console.log('PCK ', pck.bytes, 'bytes SHA256', pck.sha256);
      console.log('Keep this address and browser profile unchanged when testing saves. Ctrl+C stops the server.');
      process.once('SIGINT', () => { server.close(); server.closeAllConnections(); });
    } catch (error) {
      console.error(error.code === 'EADDRINUSE' ? 'Port is in use. Stop the previous launcher; do not switch ports for a save/restart test.' : error.message);
      process.exitCode = 1;
    }
  }
}
