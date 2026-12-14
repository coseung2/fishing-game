"""Restore pinned CC0 source files without modifying the game or overwriting edits."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from urllib.parse import urlsplit
import zipfile

HERE = Path(__file__).resolve().parent
FILES = json.loads((HERE / 'originals.json').read_text(encoding='utf8'))


def download(url, dest):
    if urlsplit(url).netloc not in ('api.polyhaven.com', 'dl.polyhaven.org'):
        raise ValueError('Unexpected host')
    subprocess.run(['curl', '--proto', '=https', '-fsSL', '--retry', '2',
                    '--connect-timeout', '30', '--max-time', '1800', '-o', str(dest), url], check=True)


def valid(path, size, digest):
    if path.stat().st_size != size:
        return False
    with path.open('rb') as fp:
        return hashlib.file_digest(fp, 'sha256').hexdigest() == digest


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--dest', type=Path, default=Path.home() / 'Sanbit-originals')
    source = ap.add_mutually_exclusive_group(required=True)
    source.add_argument('--zip', type=Path)
    source.add_argument('--download', action='store_true')
    source.add_argument('--verify', action='store_true')
    ap.add_argument('--asset', choices=sorted({k.split('/')[0] for k in FILES}))
    args = ap.parse_args()
    root = args.dest.resolve()
    if not args.verify:
        root.mkdir(exist_ok=True, parents=True)
    if not root.is_dir():
        ap.error('Missing directory: ' + str(root))
    archive = zipfile.ZipFile(args.zip) if args.zip else None
    urls = {}
    failures = []
    count = 0
    for name, (size, digest) in FILES.items():
        key, rel = name.split('/', 1)
        if args.asset and key != args.asset:
            continue
        path = root / name
        try:
            if not path.resolve().is_relative_to(root) or path.is_symlink():
                raise ValueError('Invalid path')
            if path.exists() or args.verify:
                if not valid(path, size, digest):
                    raise ValueError('Existing file differs; move it aside before restoring')
            else:
                path.parent.mkdir(parents=True, exist_ok=True)
                with tempfile.TemporaryDirectory(dir=path.parent) as scratch:
                    tmp = Path(scratch) / 'partial'
                    if archive:
                        if archive.getinfo(name).file_size != size:
                            raise ValueError('Unexpected ZIP entry size')
                        with archive.open(name) as src, tmp.open('wb') as dst:
                            shutil.copyfileobj(src, dst, 1024 * 1024)
                    else:
                        if key not in urls:
                            meta = Path(scratch) / 'meta.json'
                            download('https://api.polyhaven.com/files/' + key, meta)
                            info = json.loads(meta.read_text(encoding='utf8'))['gltf']['1k']['gltf']
                            urls[key] = {k: v['url'] for k, v in info['include'].items()}
                            urls[key][key + '_1k.gltf'] = info['url']
                        download(urls[key][rel], tmp)
                    if not valid(tmp, size, digest):
                        raise ValueError('SHA-256 or size mismatch; use the pinned archive')
                    os.link(tmp, path)
            count += 1
        except (OSError, ValueError, KeyError, zipfile.BadZipFile, subprocess.CalledProcessError) as exc:
            failures.append(name)
            print(name, exc)
    if archive:
        archive.close()
    print(f'OK: {count}, failed: {len(failures)}')
    return int(bool(failures) or count == 0)


if __name__ == '__main__':
    raise SystemExit(main())
