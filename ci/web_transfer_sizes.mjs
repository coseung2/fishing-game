// QA only: count and validate compressed representations in memory; write no files.
import { createReadStream, statSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { join } from 'node:path';
import { Transform, Writable } from 'node:stream';
import { pipeline } from 'node:stream/promises';
import {
  constants, createBrotliCompress, createBrotliDecompress, createGzip, createGunzip,
} from 'node:zlib';

const [web] = process.argv.slice(2);
if (!web) throw new Error('Usage: node ci/web_transfer_sizes.mjs <web-export-dir>');

function hashTarget(hash) {
  return new Writable({ write(chunk, _enc, done) { hash.update(chunk); done(); } });
}
const modes = [
  ['gzip6', () => createGzip({ level: 6 }), createGunzip],
  ['brotli6', () => createBrotliCompress({ params: { [constants.BROTLI_PARAM_QUALITY]: 6 } }), createBrotliDecompress],
];
for (const file of ['index.wasm', 'index.pck']) {
  const path = join(web, file);
  const rawHash = createHash('sha256');
  await pipeline(createReadStream(path), hashTarget(rawHash));
  const stats = { file, identity: statSync(path).size, sha256: rawHash.digest('hex') };
  for (const [label, encoder, decoder] of modes) {
    const decodedHash = createHash('sha256');
    let bytes = 0;
    await pipeline(createReadStream(path), encoder(), new Transform({
      transform(chunk, _enc, done) { bytes += chunk.length; done(null, chunk); },
    }), decoder(), hashTarget(decodedHash));
    if (decodedHash.digest('hex') !== stats.sha256) throw new Error(`Decoded checksum mismatch: ${label} ${file}`);
    stats[label] = bytes;
  }
  console.log('cold-transfer-bytes', JSON.stringify(stats));
}
