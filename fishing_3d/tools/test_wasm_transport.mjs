import assert from 'node:assert/strict';
import { access, link, mkdtemp, readFile, readdir, rm, symlink, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { fingerprint, MANIFEST, PCK, SIDECAR, WASM, prepareWasm } from './prepare_wasm_sidecar.mjs';
import { chooseWasmEncoding, verifyWasmTransport, withLocalWasmServer } from './verify_wasm_transport.mjs';

const EMPTY_MODULE = Buffer.from([0, 97, 115, 109, 1, 0, 0, 0]);
const PACK_FIXTURE = Buffer.from('GDPC transport fixture; no game data');

async function exportFixture(t) {
  const dir = await mkdtemp(join(tmpdir(), 'sanbit-wasm-'));
  t.after(() => rm(dir, { recursive: true, force: true }));
  await writeFile(join(dir, WASM), EMPTY_MODULE);
  await writeFile(join(dir, PCK), PACK_FIXTURE);
  await writeFile(join(dir, 'index.html'), '<canvas id="canvas"></canvas>');
  return dir;
}

test('negotiation respects q-values, explicit vetoes, wildcard and identity', () => {
  for (const [header, result] of [
    [undefined, 'identity'],
    ['', 'identity'],
    ['Gzip, BR', 'br'],
    ['br;q=0', 'identity'],
    ['br;q=0,*;q=1', 'identity'],
    ['*;q=0,br;q=1', 'br'],
    ['*;q=0', null],
    ['identity;q=0', null],
    ['*;q=0,identity;q=0.1', 'identity'],
    ['br;q=0.2,identity;q=1', 'identity'],
    ['identity ; q=0.1, br ; Q=0.50', 'br'],
    ['br;q=0, br;q=1, identity;q=0', null],
    [['br;q=0', 'br'], 'identity'],
    ['gzip', 'identity'],
    ['*,identity;q=0', 'br'],
    ['br;q=1.0000', 'identity'],
    ['br;q=bogus', 'identity'],
    ['*;q=bogus', 'identity'],
  ]) assert.equal(chooseWasmEncoding(header), result, String(header));
});

test('sidecar and manifest are deterministic; original export stays byte-identical', async t => {
  const a = await exportFixture(t), b = await exportFixture(t);
  const initial = await Promise.all([WASM, PCK, 'index.html'].map(file => fingerprint(join(a, file))));
  const first = await prepareWasm(a);
  assert.deepEqual(await prepareWasm(a), first);
  assert.deepEqual(await prepareWasm(b), first);
  for (const file of [SIDECAR, MANIFEST]) {
    assert.deepEqual(await readFile(join(a, file)), await readFile(join(b, file)));
  }
  assert.deepEqual(await Promise.all([WASM, PCK, 'index.html'].map(file => fingerprint(join(a, file)))), initial);
  assert.deepEqual((await readdir(a)).sort(), [WASM, PCK, 'index.html', SIDECAR, MANIFEST].sort());
});

test('an interrupted (sidecar-only) same-input run can finish', async t => {
  const done = await exportFixture(t), incomplete = await exportFixture(t);
  const expected = await prepareWasm(done);
  await writeFile(join(incomplete, SIDECAR), await readFile(join(done, SIDECAR)));
  assert.deepEqual(await prepareWasm(incomplete), expected);
});

test('reject different generated files without overwriting or publishing companion file', async t => {
  for (const [collision, other] of [[SIDECAR, MANIFEST], [MANIFEST, SIDECAR]]) {
    const dir = await exportFixture(t);
    await writeFile(join(dir, collision), 'Existing file belongs to another export');
    await assert.rejects(prepareWasm(dir), /Refusing to overwrite/);
    assert.equal(await readFile(join(dir, collision), 'utf8'), 'Existing file belongs to another export');
    await assert.rejects(access(join(dir, other)), { code: 'ENOENT' });
    assert.deepEqual(await readFile(join(dir, WASM)), EMPTY_MODULE);
    assert.deepEqual(await readFile(join(dir, PCK)), PACK_FIXTURE);
  }
});

test('reject wrong magic or an invalid module, and publish nothing', async t => {
  const dir = await exportFixture(t);
  await writeFile(join(dir, WASM), 'Not a WebAssembly module');
  await assert.rejects(prepareWasm(dir), /Web export signature/);
  await writeFile(join(dir, WASM), Buffer.concat([EMPTY_MODULE, Buffer.from([1])]));
  await assert.rejects(prepareWasm(dir), /Invalid WebAssembly module/);
  await assert.rejects(access(join(dir, SIDECAR)), { code: 'ENOENT' });
  await assert.rejects(access(join(dir, MANIFEST)), { code: 'ENOENT' });
});

test('rejects an output hard-linked to the original', async t => {
  const dir = await exportFixture(t);
  await link(join(dir, WASM), join(dir, SIDECAR));
  await assert.rejects(prepareWasm(dir), /aliases an original/);
  assert.deepEqual(await readFile(join(dir, WASM)), EMPTY_MODULE);
  await assert.rejects(access(join(dir, MANIFEST)), { code: 'ENOENT' });
});

test('does not follow a generated symlink', { skip: process.platform === 'win32' }, async t => {
  const dir = await exportFixture(t);
  await symlink(WASM, join(dir, SIDECAR));
  await assert.rejects(prepareWasm(dir), /regular file/);
  assert.deepEqual(await readFile(join(dir, WASM)), EMPTY_MODULE);
  await assert.rejects(access(join(dir, MANIFEST)), { code: 'ENOENT' });
});

test('verifier rejects altered originals or sidecar and untrusted manifest paths', async t => {
  for (const artifact of [WASM, PCK, SIDECAR, MANIFEST]) {
    const dir = await exportFixture(t);
    const manifest = await prepareWasm(dir);
    const counterfeit = artifact === MANIFEST
      ? JSON.stringify({ ...manifest, brotli: { ...manifest.brotli, file: '../untrusted.wasm.br' } })
      : 'changed bytes';
    await writeFile(join(dir, artifact), counterfeit);
    await assert.rejects(verifyWasmTransport(dir), /disagrees|Invalid WASM transport manifest/);
  }
});

test('loopback verifies real HTTP headers and encoded/decoded bytes, passes compileStreaming', async t => {
  const dir = await exportFixture(t);
  await prepareWasm(dir);
  assert.equal((await verifyWasmTransport(dir)).checks, 9);
  await withLocalWasmServer(dir, async port => {
    for (const token of ['br', 'br;q=0']) {
      const response = await fetch('http://127.0.0.1:' + port + '/index.wasm', {
        headers: { 'Accept-Encoding': token },
      });
      assert.equal(response.headers.get('content-encoding'), token === 'br' ? 'br' : null);
      assert(await WebAssembly.compileStreaming(response) instanceof WebAssembly.Module);
    }
  });
});
