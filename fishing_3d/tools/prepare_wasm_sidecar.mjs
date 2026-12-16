// Prepare the unchanged WASM representation of an existing offline Web export.
import { createReadStream, createWriteStream } from 'node:fs';
import { link, lstat, mkdtemp, open, readFile, rm, writeFile } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { Writable } from 'node:stream';
import { pipeline } from 'node:stream/promises';
import { constants, createBrotliCompress, createBrotliDecompress } from 'node:zlib';

export const WASM = 'index.wasm';
export const SIDECAR = 'index.wasm.br';
export const PCK = 'index.pck';
export const MANIFEST = 'index.wasm.transport.json';
export const WASM_TYPE = 'application/wasm';
const QUALITY = 6;

export function hashCounter() {
  let bytes = 0;
  const hash = createHash('sha256');
  return {
    add(chunk) { bytes += chunk.length; hash.update(chunk); },
    result() { return { bytes, sha256: hash.digest('hex') }; },
  };
}

export function sameBytes(a, b) {
  return a.bytes === b.bytes && a.sha256 === b.sha256;
}

export async function exportDirectory(directory) {
  const dir = resolve(directory);
  if (!(await lstat(dir)).isDirectory()) throw new Error('Expected a local export directory, not a link: ' + dir);
  return dir;
}

async function regular(path) {
  const entry = await lstat(path);
  if (!entry.isFile()) throw new Error('Expected a regular file, not a link or directory: ' + path);
  return entry;
}

export async function fingerprint(path, decoder = null) {
  const { size } = await regular(path);
  const counter = hashCounter();
  const target = new Writable({
    write(chunk, _encoding, done) { counter.add(chunk); done(); },
  });
  const source = createReadStream(path);
  if (decoder) await pipeline(source, decoder, target);
  else await pipeline(source, target);
  const value = counter.result();
  if (!decoder && value.bytes !== size) throw new Error('File size changed during read: ' + path);
  return value;
}

async function requireMagic(path, signature) {
  await regular(path);
  const file = await open(path, 'r');
  try {
    const prefix = Buffer.alloc(signature.length);
    const { bytesRead } = await file.read(prefix, 0, prefix.length, 0);
    if (bytesRead !== prefix.length || !prefix.equals(signature)) {
      throw new Error('Invalid Web export signature: ' + path);
    }
  } finally {
    await file.close();
  }
}

async function matchesIfPresent(path, expected, inputs) {
  try {
    const generated = await regular(path);
    if (generated.ino && inputs.some(input => input.dev === generated.dev && input.ino === generated.ino)) {
      throw new Error('Generated output aliases an original export file: ' + path);
    }
    if (!sameBytes(await fingerprint(path), expected)) {
      throw new Error('Refusing to overwrite a different generated file: ' + path + '. Use a clean export folder.');
    }
    return true;
  } catch (error) {
    if (error.code === 'ENOENT') return false;
    throw error;
  }
}

async function publish(temp, dest, expected, inputs) {
  // Temp and final path share the export filesystem. Link publishes all bytes
  // at once without allowing concurrent runs to replace an existing file.
  try {
    await link(temp, dest);
  } catch (error) {
    if (error.code !== 'EEXIST') throw error;
    if (!await matchesIfPresent(dest, expected, inputs)) throw new Error('Generated file changed during publication: ' + dest);
  }
}

async function validatedIdentity(path) {
  const data = await readFile(path);
  if (!WebAssembly.validate(data)) throw new Error('Invalid WebAssembly module: ' + path);
  return { bytes: data.length, sha256: createHash('sha256').update(data).digest('hex') };
}

export async function prepareWasm(directory) {
  const dir = await exportDirectory(directory);
  const wasm = join(dir, WASM);
  const pck = join(dir, PCK);
  await requireMagic(wasm, Buffer.from([0, 97, 115, 109, 1, 0, 0, 0]));
  await requireMagic(pck, Buffer.from('GDPC'));
  const inputs = [await regular(wasm), await regular(pck)];
  const identity = await validatedIdentity(wasm);
  const unchangedPck = await fingerprint(pck);

  const scratch = await mkdtemp(join(dir, '.wasm-transport-'));
  try {
    const compressed = join(scratch, SIDECAR);
    await pipeline(
      createReadStream(wasm),
      createBrotliCompress({ params: { [constants.BROTLI_PARAM_QUALITY]: QUALITY } }),
      createWriteStream(compressed, { flags: 'wx' }),
    );
    const br = await fingerprint(compressed);
    if (!sameBytes(await fingerprint(compressed, createBrotliDecompress()), identity)) {
      throw new Error('Brotli sidecar does not decode to the original WASM');
    }
    if (!sameBytes(await fingerprint(wasm), identity) || !sameBytes(await fingerprint(pck), unchangedPck)) {
      throw new Error('The identity WASM or PCK changed during preparation');
    }

    // No timestamps or absolute paths: the same input and toolchain yield
    // identical sidecar and manifest bytes.
    const manifest = {
      schema_version: 1,
      request_path: '/' + WASM,
      content_type: WASM_TYPE,
      codec: { encoding: 'br', quality: QUALITY, node: process.versions.node, brotli: process.versions.brotli },
      identity: { file: WASM, ...identity },
      brotli: { file: SIDECAR, ...br },
      unchanged_pck: { file: PCK, ...unchangedPck },
    };
    const tempManifest = join(scratch, MANIFEST);
    await writeFile(tempManifest, JSON.stringify(manifest, null, 2) + '\n', { flag: 'wx' });
    const manifestBytes = await fingerprint(tempManifest);
    const publishedBr = join(dir, SIDECAR);
    const publishedManifest = join(dir, MANIFEST);
    // Reject either collision before creating the other file. A late error can
    // leave a verified sidecar alone; rerunning with the same input completes it.
    await matchesIfPresent(publishedBr, br, inputs);
    await matchesIfPresent(publishedManifest, manifestBytes, inputs);
    await publish(compressed, publishedBr, br, inputs);
    await publish(tempManifest, publishedManifest, manifestBytes, inputs);
    return manifest;
  } finally {
    await rm(scratch, { recursive: true, force: true });
  }
}

export async function readWasmManifest(directory) {
  const path = join(directory, MANIFEST);
  if ((await regular(path)).size > 16_384) throw new Error('Unexpectedly large manifest');
  const m = JSON.parse(await readFile(path, 'utf8'));
  const entry = (value, file) => value?.file === file && Number.isSafeInteger(value.bytes)
    && value.bytes > 0 && /^[0-9a-f]{64}$/.test(value.sha256);
  if (m?.schema_version !== 1 || m.request_path !== '/' + WASM || m.content_type !== WASM_TYPE
    || m.codec?.encoding !== 'br' || m.codec?.quality !== QUALITY
    || !entry(m.identity, WASM) || !entry(m.brotli, SIDECAR) || !entry(m.unchanged_pck, PCK)) {
    throw new Error('Invalid WASM transport manifest');
  }
  return m;
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  if (process.argv.length !== 3 || process.argv[2] === '--help') {
    console.log('Usage: node prepare_wasm_sidecar.mjs <existing-web-export-directory>');
    process.exitCode = process.argv[2] === '--help' ? 0 : 2;
  } else {
    try { console.log(JSON.stringify(await prepareWasm(process.argv[2]), null, 2)); }
    catch (error) { console.error(error.message); process.exitCode = 1; }
  }
}
