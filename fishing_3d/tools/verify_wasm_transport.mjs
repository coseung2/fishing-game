// Local protocol check, not a deployment server.
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { createReadStream } from 'node:fs';
import { createServer, request } from 'node:http';
import { join, resolve } from 'node:path';
import { Writable, Transform } from 'node:stream';
import { pipeline } from 'node:stream/promises';
import { pathToFileURL } from 'node:url';
import { createBrotliDecompress } from 'node:zlib';
import { WASM, SIDECAR, PCK, WASM_TYPE, exportDirectory, fingerprint, hashCounter, readWasmManifest, sameBytes } from './prepare_wasm_sidecar.mjs';

// RFC 9110 §12.5.3. Missing/empty means use conservative identity here.
// With no explicit identity weight, any acceptable br is preferred to the
// default identity fallback; explicit identity weights are compared normally.
export function chooseWasmEncoding(header) {
  const weights = new Map();
  for (const item of (Array.isArray(header) ? header.join(',') : header ?? '').split(',')) {
    const [coding, ...params] = item.toLowerCase().split(';').map(part => part.trim());
    if (!['br', 'identity', '*'].includes(coding)) continue;
    let q = 1;
    if (params.length) {
      const match = params.length === 1 && /^q\s*=\s*(0(?:\.\d{0,3})?|1(?:\.0{0,3})?)$/.exec(params[0]);
      // A malformed br item should not turn on compression. A malformed
      // identity/wildcard item isn't an explicit refusal of identity.
      if (!match && coding !== 'br') continue;
      q = match ? Number(match[1]) : 0;
    }
    // If repeated, the most restrictive quality wins, so a veto stays a veto.
    weights.set(coding, Math.min(weights.get(coding) ?? 1, q));
  }
  const br = weights.get('br') ?? weights.get('*') ?? 0;
  const identity = weights.get('identity') ?? (weights.get('*') === 0 ? 0 : undefined);
  if (br > 0 && (identity === undefined || br >= identity)) return 'br';
  if (identity === undefined || identity > 0) return 'identity';
  return null;
}

async function verifyFiles(dir, manifest) {
  for (const [name, entry] of [
    [WASM, manifest.identity], [SIDECAR, manifest.brotli], [PCK, manifest.unchanged_pck],
  ]) {
    if (!sameBytes(await fingerprint(join(dir, name)), entry)) {
      throw new Error('Export file disagrees with the manifest: ' + name);
    }
  }
  if (!sameBytes(await fingerprint(join(dir, SIDECAR), createBrotliDecompress()), manifest.identity)) {
    throw new Error('Brotli decodes to different bytes');
  }
}

export async function withLocalWasmServer(directory, check) {
  const dir = await exportDirectory(directory);
  const manifest = await readWasmManifest(dir);
  await verifyFiles(dir, manifest);
  const server = createServer((req, res) => {
    if (req.url?.split('?', 1)[0] !== '/' + WASM) { res.writeHead(404).end(); return; }
    if (!['GET', 'HEAD'].includes(req.method)) {
      res.writeHead(405, { Allow: 'GET, HEAD' }).end();
      return;
    }

    const encoding = chooseWasmEncoding(req.headers['accept-encoding']);
    const headers = { Vary: 'Accept-Encoding', 'Cache-Control': 'no-store' };
    if (!encoding) { res.writeHead(406, headers).end(); return; }
    const entry = encoding === 'br' ? manifest.brotli : manifest.identity;
    headers['Content-Type'] = WASM_TYPE;
    headers['Content-Length'] = String(entry.bytes);
    if (encoding === 'br') headers['Content-Encoding'] = 'br';
    res.writeHead(200, headers);
    if (req.method === 'HEAD') { res.end(); return; }
    pipeline(createReadStream(join(dir, entry.file)), res).catch(() => res.destroy());
  });
  const listening = once(server, 'listening');
  server.listen(0, '127.0.0.1');
  await listening;
  try {
    const outcome = await check(server.address().port, manifest);
    // Confirm no original PCK/WASM changes even during the loopback test.
    for (const item of [manifest.identity, manifest.unchanged_pck]) {
      if (!sameBytes(await fingerprint(join(dir, item.file)), item)) throw new Error('Original changed: ' + item.file);
    }
    return outcome;
  } finally {
    await new Promise((resolveClose, reject) => {
      server.close(error => error ? reject(error) : resolveClose());
      server.closeAllConnections();
    });
  }
}

async function onResponse(port, method, encoding, path, check) {
  return new Promise((resolveCheck, reject) => {
    const headers = encoding === undefined ? {} : { 'Accept-Encoding': encoding };
    const req = request({ hostname: '127.0.0.1', port, path, method, headers, agent: false }, res => {
      Promise.resolve().then(() => check(res)).then(resolveCheck, error => { res.destroy(); reject(error); });
    });
    req.setTimeout(20_000, () => req.destroy(new Error('Loopback HTTP timeout')));
    req.on('error', reject);
    req.end();
  });
}

async function compareBody(response, encoding, encoded, identity) {
  const wire = hashCounter(), decoded = hashCounter();
  const countWire = new Transform({
    transform(chunk, _enc, done) { wire.add(chunk); done(null, chunk); },
  });
  const sink = new Writable({ write(chunk, _enc, done) { decoded.add(chunk); done(); } });
  if (encoding === 'br') await pipeline(response, countWire, createBrotliDecompress(), sink);
  else await pipeline(response, countWire, sink);
  assert(sameBytes(wire.result(), encoded), 'HTTP body does not match the selected representation');
  assert(sameBytes(decoded.result(), identity), 'Decoded HTTP body does not match identity WASM');
}

export async function verifyWasmTransport(directory) {
  return withLocalWasmServer(directory, async (port, manifest) => {
    const cases = [
      { method: 'GET', accept: 'gzip, br', want: 'br' },
      { method: 'GET', accept: 'br;q=0, *;q=1', want: 'identity' },
      { method: 'GET', accept: 'gzip, deflate', want: 'identity' },
      { method: 'HEAD', accept: undefined, want: 'identity' },
      { method: 'HEAD', accept: 'BR; q=0.500, identity;q=0', want: 'br' },
      { method: 'HEAD', accept: 'br;q=0.5, identity;q=1', want: 'identity' },
      { method: 'GET', accept: 'br;q=0, identity;q=0', want: null },
      { method: 'GET', accept: 'gzip, identity;q=0', want: null },
    ];
    for (const { method, accept, want } of cases) {
      await onResponse(port, method, accept, manifest.request_path, async res => {
        assert.equal(res.headers.vary?.toLowerCase(), 'accept-encoding');
        assert.equal(res.statusCode, want === null ? 406 : 200);
        if (want === null) { for await (const chunk of res) assert.equal(chunk.length, 0); return; }
        const expected = want === 'br' ? manifest.brotli : manifest.identity;
        assert.equal(res.headers['content-encoding'], want === 'br' ? 'br' : undefined);
        assert.equal(res.headers['content-type'], WASM_TYPE);
        assert.equal(res.headers['content-length'], String(expected.bytes));
        if (method === 'HEAD') { for await (const chunk of res) assert.equal(chunk.length, 0); }
        else await compareBody(res, want, expected, manifest.identity);
      });
    }
    await onResponse(port, 'GET', 'br', '/' + SIDECAR, async res => {
      assert.equal(res.statusCode, 404, 'the physical sidecar URL is not the logical endpoint');
      for await (const chunk of res) assert.equal(chunk.length, 0);
    });
    return { checks: cases.length + 1, request_path: manifest.request_path, manifest };
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  if (process.argv.length !== 3 || process.argv[2] === '--help') {
    console.log('Usage: node verify_wasm_transport.mjs <prepared-web-export-directory>');
    process.exitCode = process.argv[2] === '--help' ? 0 : 2;
  } else {
    try {
      const result = await verifyWasmTransport(process.argv[2]);
      console.log('Loopback WASM transport: ' + result.checks + ' HTTP checks passed on ' + result.request_path);
      console.log('Decoded identity SHA-256: ' + result.manifest.identity.sha256);
      console.log('Unchanged PCK SHA-256: ' + result.manifest.unchanged_pck.sha256);
    } catch (error) { console.error(error.message); process.exitCode = 1; }
  }
}
