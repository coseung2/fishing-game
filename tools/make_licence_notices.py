# python tools/make_licence_notices.py <repo> [--rust-only] [--rust-doc DIR]
# Writes fishing_3d/THIRD_PARTY_LICENSES.txt and RUST_LIBRARY_NOTICES.txt (settings, licence tab).
# Run it with the Rust toolchain that builds the DLL; --rust-only after a toolchain update.
# When Godot, a crate or a listed work changes, edit the list here and the hash near the end.
import sys, io, re, tarfile, hashlib, subprocess, urllib.request as U
from html.parser import HTMLParser
from pathlib import Path
REPO = Path(sys.argv[1]).resolve()
R = REPO / 'fishing_3d'
NATIVE = REPO / 'native/fishing_godot'
class Notices(HTMLParser):
    def __init__(self):
        super().__init__()
        self.lines, self.buf, self.texts, self.depth, self.skip, self.pre, self.name = [], '', {}, 0, 0, None, ''
    def flush(self):
        s = ' '.join(self.buf.split())
        if s and s != 'Table of Contents': self.lines.append('    ' * self.depth + s)
        self.buf = ''
    def handle_starttag(self, tag, attrs):
        if tag in ('head', 'ul'): self.skip += 1
        elif tag == 'pre': self.flush(); self.pre = []
        elif tag in ('h1', 'h2', 'h3'): self.flush(); self.lines.append('')
        elif tag in ('p', 'summary'): self.flush()
        elif tag == 'div': self.flush(); self.lines.append(''); self.depth += 1
    def handle_endtag(self, tag):
        if tag in ('head', 'ul'): self.skip -= 1
        elif tag == 'pre':
            t = '\n'.join(l.rstrip() for l in ''.join(self.pre).split('\n')).strip('\n')
            n = self.texts.setdefault(t, len(self.texts) + 1)
            self.lines.append('    ' * self.depth + f'    {self.name}: see [text {n}]')
            self.pre = None
        elif tag == 'summary': self.name, self.buf = ' '.join(self.buf.split()), ''
        elif tag in ('h1', 'h2', 'h3', 'p'): self.flush()
        elif tag == 'div': self.flush(); self.depth -= 1
    def handle_data(self, d):
        if self.pre is not None: self.pre.append(d)
        elif not self.skip: self.buf += d.replace('\U0001F4E6', '')

def rust_notices():
    if '--rust-doc' in sys.argv:
        doc, ver = Path(sys.argv[sys.argv.index('--rust-doc') + 1]), 'from --rust-doc'
    else:
        def rustc(*a): return subprocess.run(['rustc', *a], cwd=NATIVE, check=True, capture_output=True, encoding='utf-8').stdout.strip()
        doc, ver = Path(rustc('--print', 'sysroot')) / 'share/doc/rust', rustc('-V')
    html = (doc / 'COPYRIGHT-library.html').read_text(encoding='utf-8')
    p = Notices(); p.feed(html); p.close(); p.flush()
    tree = html[html.index('id="in-tree-files"'):html.index('id="out-of-tree-dependencies"')]
    ids = sorted({w for v in re.findall(r'License:</b>\s*(.*?)</p>', tree) for w in re.split(r'[\s()]+', v) if w not in ('', 'AND', 'OR', 'WITH')})
    out = [f'Rust standard library and its dependencies ({ver})', ''] + p.lines
    for t, n in p.texts.items(): out += ['', '-' * 78, f'[text {n}]', '-' * 78, '', t]
    for i in ids: out += ['', '-' * 78, f'In-tree licence {i}', '-' * 78, '', (doc / 'licenses' / f'{i}.txt').read_text(encoding='utf-8').rstrip()]
    s = re.sub(r'\n{3,}', '\n\n', '\n'.join(l.rstrip() for l in '\n'.join(out).split('\n'))) + '\n'
    print('rust', ver, len(p.texts), 'texts', len(s.encode()), 'bytes', hashlib.sha256(s.encode()).hexdigest())
    return s.encode()

def norm(b): return b.decode('utf-8').replace('\r\n', '\n').strip('\n')
def get(u): return U.urlopen(U.Request(u, headers={'User-Agent': 'license-notice'}), timeout=180).read()
def raw(p): return norm(get('https://raw.githubusercontent.com/' + p))
def tgz(u):
    with tarfile.open(fileobj=io.BytesIO(get(u))) as t:
        return {m.name.split('/', 1)[1]: norm(t.extractfile(m).read()) for m in t.getmembers() if m.isfile() and 'LICENSE' in m.name}
RULE, THIN, out = '=' * 78, '-' * 78, []
if '--rust-only' in sys.argv:
    (R / 'RUST_LIBRARY_NOTICES.txt').write_bytes(rust_notices()); sys.exit(0)
# Stop if the crates behind the DLL are no longer the ones listed below.
lock = (NATIVE / 'Cargo.lock').read_text(encoding='utf-8')
got = {f'{n} {v}' for n, v in re.findall(r'name = "([^"]+)"\nversion = "([^"]+)"', lock.replace('\r\n', '\n'))}
LINKED = 'fishing_core 0.1.0,fishing_godot 0.1.0,godot 0.5.6,godot-core 0.5.6,godot-ffi 0.5.6,godot-cell 0.5.6,glam 0.30.10,glam 0.32.1'.split(',')
MPL_BUILD = 'gdextension-api 0.5.2,godot-bindings 0.5.6,godot-codegen 0.5.6,godot-macros 0.5.6'.split(',')
BUILD = 'heck 0.5.0,libc 0.2.192,nanoserde 0.2.1,nanoserde-derive 0.2.1,proc-macro2 1.0.107,quote 1.0.47,unicode-ident 1.0.27,venial 0.6.1'.split(',')
if got != set(LINKED + MPL_BUILD + BUILD): sys.exit('Cargo.lock changed: ' + str(sorted(got ^ set(LINKED + MPL_BUILD + BUILD))))
def crate(spec):
    n, v = spec.split()
    with tarfile.open(fileobj=io.BytesIO(get(f'https://static.crates.io/crates/{n}/{n}-{v}.crate'))) as t:
        files = {m.name.split('/', 1)[1]: norm(t.extractfile(m).read()) for m in t.getmembers() if m.isfile() and m.name.count('/') == 1}
    info = files['Cargo.toml']
    lic = re.search(r'(?m)^license = "(.*)"', info).group(1)
    who = re.search(r'(?ms)^authors = \[(.*?)\]', info)
    who = ', '.join(re.findall(r'"(.*?)"', who.group(1))) if who else ''
    body = [f'{n} {v}  ({lic})' + (f'\nAuthors: {who}' if who else '')]
    body += [f'{k}:\n{files[k]}' for k in sorted(files) if k.startswith('LICENSE') and 'APACHE' not in k]
    return '\n\n'.join(body)
def head(s): out.extend(['', '', RULE, s, RULE, ''])
def part(s, *b): out.extend(['', THIN, s, THIN, '', '\n\n'.join(b)])
glam = tgz('https://static.crates.io/crates/glam/glam-0.32.1.crate')
pe = tgz('https://registry.npmjs.org/@threenative/procedural-environment/-/procedural-environment-0.1.28.tgz')
weeds = tgz('https://codeload.github.com/maxliebscher/WeedsJS/tar.gz/57807cb2974ddbe8e5281c88e56713352e596be2')
RUST = 'rust-lang/rust/4fe83d837d4fb63f0c49e9bf5c74ea07cb8ced25/'
APACHE2 = 'The Apache License 2.0 text is in section 4.'
out.append('''Evening Angler (산빛 저수지): 제3자 소프트웨어와 글꼴의 라이선스
Third-party software and font licences

사진, 소리, 모델 같은 자산의 출처 표기는 Credits.txt에 있습니다.
Attributions for photographs, sounds and models are in Credits.txt.
The licence texts below are copied from the upstream originals.

Contents
  1. Godot Engine 4.8 (with the engine's own third-party notices)
  2. Rust code in native/fishing_godot.dll (only in builds that carry the DLL)
  3. MIT: generators and shaders
  4. Apache License 2.0: screen icon generator
  5. SIL Open Font License 1.1: fonts''')
head('1. Godot Engine 4.8-stable  https://godotengine.org')
part('LICENSE.txt', raw('godotengine/godot/4.8-stable/LICENSE.txt'))
part('COPYRIGHT.txt (all third-party components of the engine, with licence texts)', raw('godotengine/godot/4.8-stable/COPYRIGHT.txt'))
head('2. Rust code in native/fishing_godot.dll')
part('godot-rust (gdext) 0.5.6: crates godot, godot-core, godot-ffi, godot-cell. MPL-2.0',
     'Copyright (c) godot-rust; Bromeon and contributors.\nUsed unmodified. The Source Code Form is available at\nhttps://github.com/godot-rust/gdext/tree/v0.5.6',
     raw('godot-rust/gdext/v0.5.6/License.txt'))
part('glam 0.30.10 and 0.32.1. MIT OR Apache-2.0  https://github.com/bitshifter/glam-rs', 'Copyright 2020 Cameron Hart', glam['LICENSE-MIT'], APACHE2)
part('Rust standard library. MIT OR Apache-2.0  https://github.com/rust-lang/rust',
     raw(RUST + 'COPYRIGHT').split('\n\nLonger version:')[0].replace('Short version for non-lawyers:\n\n', ''),
     raw(RUST + 'LICENSE-MIT'), APACHE2,
     'The full notices for the library and its dependencies are in RUST_LIBRARY_NOTICES.txt.')
part('Crates used only while building the DLL (listed for completeness)',
     'MPL-2.0, same text and copyright as godot-rust above: ' + ', '.join(MPL_BUILD) + '.',
     'The Apache License 2.0 text for the dual-licensed crates below is in section 4.',
     *[crate(c) for c in BUILD])
head('3. MIT')
for n in ('Arbor', 'forest-kit', 'Outcrop'):
    part(f'{n}, in @threenative/procedural-environment 0.1.28 (nature kit meshes; forest-kit clump shapes in Wetland.gd)\nhttps://github.com/ThreeNativeHQ/threenative-engine', pe[f'LICENSES/{n}-MIT.txt'])
part('WeedsJS 0.24.1 (weed and moss meshes)  https://github.com/maxliebscher/WeedsJS', weeds['LICENSE'])
part('water-shader-lab (SplashSheet and SplashDrops shaders)  https://github.com/dxu/water-shader-lab', raw('dxu/water-shader-lab/d5b1d662859a0cbd421bcb8e885ae4158655eb4d/LICENSE'))
head('4. Apache License 2.0')
part('MOSS-Image-SFT and its turbo LoRA, OpenMOSS-Team (used to generate ui/art/icon_*)\nhttps://github.com/OpenMOSS/MOSS-Image', raw('OpenMOSS/MOSS-Image/a8b4ca1e2b4b6e863fb9ba054addf084fa5a4484/LICENSE'))
head('5. SIL Open Font License 1.1')
part('Gowun Dodum (Gowun.ttf)', norm((R / 'OFL.txt').read_bytes()))
part('Noto Sans CJK KR Bold (letter shapes of the harbour signs; the font file is not shipped)\nhttps://github.com/notofonts/noto-cjk',
     'Licensed under the SIL Open Font License, Version 1.1. The licence text is the\nsame as the one printed above for Gowun Dodum.')
text = '\n'.join(l.rstrip() for l in '\n'.join(out).split('\n')) + '\n'
sha = hashlib.sha256(text.encode()).hexdigest()
if not sha.startswith('7402da1d7050079'): sys.exit('THIRD_PARTY_LICENSES differs from the tested one: ' + sha)

rust = rust_notices()
(R / 'THIRD_PARTY_LICENSES.txt').write_bytes(text.encode())
(R / 'RUST_LIBRARY_NOTICES.txt').write_bytes(rust)
print('ok', sha)
