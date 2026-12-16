"""Read-only private Windows browser feasibility for the exact delivered #21 game tree."""
from __future__ import annotations

import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import zipfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
BASE = "6992d7fcb0159a3ac63035e4422350120cc5d6df"
BASE_TREE = "6242417671c9ff8cba8af0f19aaa37ca1e6e6f44"
OWNER = "coseung2"
REPO = "coseung2/fishing-game"
BASE_REF = "qa/private-native-windows-20261216"
BRANCH = "qa/windows-full-web-20261216"
GAME = "ffe7c202e1466c0008b71d9b47f93b33f6a4cd88"
ATTR = "051fd9ed08cab4f4fa5a9b5c4f38addae84f4f45"
PARSER = "59fe3fd5bd5d8719907e6c3e75b469de726094e5"
PROJECT = "18ac07af987c9ebae1ca6a2f22d1feb2a3452287"
PRESET = "eee876862d157352a2b1b5364bdfcffd6ede8993"
OBS = "FullWebObserver.gd"
AUTOLOAD = b'\n[autoload]\nPrivateWindowsWebObserver="*res://FullWebObserver.gd"\n'
FILES = frozenset({
    ".github/workflows/qa-windows-full-web-20261216.yml",
    *("ci/qa/windows_full_web/" + x for x in (OBS, "README.md", "gate.py", "probe.mjs", "probe.test.mjs")),
})
PCK_PARSER = "ci/release/pck_inventory.py"
POINTER = re.compile(rb"version https://git-lfs.github.com/spec/v1\noid sha256:([a-f0-9]{64})\nsize ([1-9][0-9]*)\n")
PROD = "4.6.1.stable.official.14d19694e"
ARCHIVES = {
    "Godot_v4.6.1-stable_win64.exe.zip": "67c63291115c66ebe7145415b5aac235e1667e417d6cd3d1975848670a1d31cbfad111c8231cb53195bb62e6e4fde951d97aaca227736a94f93dcbf8f23b1fbb",
    "Godot_v4.6.1-stable_export_templates.tpz": "d80001711c07973b1fd3e88077ba99644e19db7c9e52627e16f38a2937879f809f94dbd8493936fb8204908bbc57a521d41173dce5208061fe4c99772490c541",
}
MEMBERS = {
    "Godot_v4.6.1-stable_win64.exe": "1e5efe381f62ee1cea6bc18caac71c0c74bd6e68e6af5c6efb3dbe76628f61c7",
    "Godot_v4.6.1-stable_win64_console.exe": "bd9e27c6994a128aaab45cdda4d372de87b91900618ba2de55c6aa29248d5b56",
    "web_nothreads_release.zip": "565e7f86067175b76e953223c5dc84179709e2417b1aece8d6cfcca8baa91bc6",
}
WEB_NAMES = frozenset("index." + x for x in (
    "html", "js", "wasm", "pck", "png", "icon.png", "apple-touch-icon.png",
    "audio.worklet.js", "audio.position.worklet.js",
))
ADDED = {"res://FullWebObserver.gdc", "res://FullWebObserver.gd.remap"}
METADATA = {"res://project.binary", "res://.godot/uid_cache.bin"}
PACK_SIZE = re.compile(r'("index\.pck":)([0-9]+)')


def must(ok, why):
    if not ok:
        raise RuntimeError(why)


def git(*args, data=None):
    return subprocess.check_output(["git", "--no-lazy-fetch", *args], cwd=ROOT, input=data, timeout=120)


def oid(spec):
    return git("rev-parse", "--verify", spec).decode("ascii").strip()


def blob_hash(b):
    return hashlib.sha1(b"blob %d\0" % len(b) + b, usedforsecurity=False).hexdigest()


def digest(p, name="sha256"):
    with p.open("rb") as f:
        return hashlib.file_digest(f, name).hexdigest()


def verified_path(p):
    # Includes Windows reparse points, not only Unix symlinks. Never traverse one.
    return p.is_file() and all(not q.is_symlink() and not getattr(q.lstat(), "st_file_attributes", 0) & 0x400
                               for q in (p, *p.parents)) and p.resolve() == p


def owner_run_head(env, event):
    """Double-check the private first-open grant before any downloads or launch."""
    required = {
        "GITHUB_ACTIONS": "true", "RUNNER_OS": "Windows", "RUNNER_ARCH": "X64",
        "RUNNER_ENVIRONMENT": "github-hosted", "GITHUB_REPOSITORY": REPO,
        "GITHUB_REPOSITORY_OWNER": OWNER, "GITHUB_EVENT_NAME": "pull_request",
        "GITHUB_ACTOR": OWNER, "GITHUB_TRIGGERING_ACTOR": OWNER, "GITHUB_RUN_ATTEMPT": "1",
    }
    must(all(env.get(k) == v for k, v in required.items())
         and re.fullmatch(r"[1-9][0-9]*", env.get("GITHUB_RUN_ID", "")), "Not the first private owner-authorized hosted Windows run")
    event = mapping(event)
    pr, repo = (mapping(event.get(key)) for key in ("pull_request", "repository"))
    head, base = (mapping(pr.get(key)) for key in ("head", "base"))
    rid = repo.get("id")
    new_sha = head.get("sha")
    def same_repo(obj):
        obj = mapping(obj)
        return obj.get("private") is True and obj.get("full_name") == REPO and type(obj.get("id")) is int and obj["id"] == rid
    must(event.get("action") == "opened" and mapping(event.get("sender")).get("login") == OWNER
         and type(rid) is int and rid > 0 and same_repo(repo)
         and mapping(repo.get("owner")).get("login") == OWNER
         and mapping(pr.get("user")).get("login") == OWNER and pr.get("draft") is True
         and same_repo(head.get("repo")) and same_repo(base.get("repo"))
         and head.get("ref") == BRANCH and base.get("ref") == BASE_REF and base.get("sha") == BASE
         and type(new_sha) is str and re.fullmatch(r"[a-f0-9]{40}", new_sha)
         and env.get("APPROVED_HEAD") == new_sha,
         "Not the single opened draft with the exact private #21 base/head/owner grant")
    return new_sha


def mapping(obj):
    return obj if isinstance(obj, dict) else {}


def hosted_scope():
    must(sys.platform == "win32" and struct.calcsize("P") == 8 and Path.cwd() == ROOT,
         "Only the expected hosted Windows x64 working tree may run")
    path = Path(os.environ.get("GITHUB_EVENT_PATH", ""))
    must(path.is_file() and 0 < path.stat().st_size <= 2*1024*1024, "Missing valid GitHub event file")
    try:
        event = json.loads(path.read_bytes())
    except (UnicodeDecodeError, json.JSONDecodeError):
        raise RuntimeError("Unreadable GitHub event body") from None
    return owner_run_head(os.environ, event)


def verify_checkout(head):
    must(oid("HEAD") == head, "Checkout is not the exact private-event head")
    must(git("rev-list", "--parents", "-n", "1", head).decode().split() == [head, BASE],
         "QA commit must have only the immutable #21 direct parent")
    must(oid(BASE + "^{tree}") == BASE_TREE and oid(BASE + ":fishing_3d") == GAME
         and oid("HEAD:fishing_3d") == GAME and oid("HEAD:.gitattributes") == ATTR
         and oid("HEAD:" + PCK_PARSER) == PARSER and oid("HEAD:fishing_3d/project.godot") == PROJECT
         and oid("HEAD:fishing_3d/export_presets.cfg") == PRESET, "Unapproved gameplay or parser")
    delta = git("diff-tree", "--no-commit-id", "--name-status", "--no-renames", "-r", "-z", BASE, head).split(b"\0")
    must(delta[-1] == b"" and len(delta) == 2 * len(FILES) + 1 and
         set(zip(delta[0:-1:2], delta[1:-1:2])) == {(b"A", item.encode()) for item in FILES},
         "Unexpected private QA source delta")
    for item in FILES | {PCK_PARSER}:
        p = ROOT / item
        blob = git("cat-file", "blob", "HEAD:" + item)
        must(verified_path(p) and blob_hash(blob) == oid("HEAD:" + item)
             and p.read_bytes().replace(b"\r\n", b"\n") == blob, f"Dirty QA tool: {item}")
    print("Pinned private #21 game/source", BASE, GAME, flush=True)


def copy_original(work):
    raw = git("ls-tree", "-r", "-z", "HEAD", "--", "fishing_3d").split(b"\0")
    rows = {}
    for r in raw[:-1]:
        meta, path = r.split(b"\t", 1)
        mode, typ, key = meta.split()
        name = path.decode()
        must(mode in (b"100644", b"100755") and typ == b"blob" and name.startswith("fishing_3d/")
             and name.casefold() not in rows and not any(re.search(r'[\\:\x00-\x1f<>|?*"]', x)
                                                        or x in ("", ".", "..") for x in name.split("/")),
             "Unexpected or case-colliding media path")
        rows[name.casefold()] = (name, key.decode("ascii"))
    must(bool(rows) and raw[-1] == b"", "Incomplete Git file list")
    names = [name.encode() for name, _ in rows.values()]
    a = git("check-attr", "--source=HEAD", "-z", "--stdin", "filter", data=b"\0".join(names) + b"\0").split(b"\0")
    must(a[::3] == names + [b""] and all(x == b"filter" for x in a[1::3]), "Incomplete LFS attributes")
    count = total = 0
    media = {".glb": 0, ".bin": 0, ".ttf": 0}
    for (name, key), filt in zip(rows.values(), a[2::3], strict=True):
        b = git("cat-file", "blob", key)
        must(blob_hash(b) == key, "Bad Git source blob")
        target = work / name
        target.parent.mkdir(parents=True, exist_ok=True)
        if filt == b"lfs":
            ptr = POINTER.fullmatch(b)
            source = ROOT / name
            must(ptr and verified_path(source) and source.stat().st_size == int(ptr[2]),
                 "Missing or non-original LFS file: " + name)
            shutil.copyfile(source, target)
            must(target.stat().st_size == int(ptr[2]) and digest(target) == ptr[1].decode(),
                 "LFS SHA-256 mismatch: " + name)
            count += 1
            total += target.stat().st_size
        else:
            must(not b.startswith(b"version https://git-lfs.github.com/spec/v1\n"), "Unclassified LFS pointer")
            target.write_bytes(b)
            ext = target.suffix.lower()
            if ext in media:
                media[ext] += 1
    must((count, total, media) == (252, 9_777_434, {".glb": 60, ".bin": 5, ".ttf": 1}),
         "The 318 exact original authored media inputs were not verified")
    print("Verified 318 authored binaries, 252 original LFS", total, "bytes", flush=True)
    return work / "fishing_3d"


def project_binary(raw):
    must(raw[:4] == b"ECFG" and 8 <= len(raw) <= 65536, "Bad PCK project header")
    return counted_table(raw, 4, variant_table=True)


def uid_binary(raw):
    must(4 <= len(raw) <= 1024*1024, "Bad PCK UID table")
    return counted_table(raw, 0, variant_table=False)


def counted_table(raw, offset, variant_table):
    def take(n):
        nonlocal offset
        must(0 <= n <= len(raw) - offset, "Truncated PCK settings/UID row")
        result = raw[offset:offset+n]
        offset += n
        return result

    def u32():
        return struct.unpack("<I", take(4))[0]

    count = u32()
    must(count <= 15000, "Oversized PCK settings/UID table")
    values = {}
    for _ in range(count):
        if variant_table:
            name = take(u32()).decode("utf-8")
            value = take(u32())
        else:
            value = take(8)
            name = take(u32()).decode("utf-8")
        must(name and name not in values, "Duplicate PCK setting/UID")
        values[name] = value
    must(offset == len(raw), "Trailing PCK settings/UID bytes")
    return values


def load_parser(path):
    spec = importlib.util.spec_from_file_location("audited_pck_inventory", path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


def pck_map(path, parser):
    settings = {"res://project.binary", "res://.godot/uid_cache.bin"}
    metadata = {}
    with path.open("rb") as src:
        pack = parser.read_pack(src)
        parser.verify_payloads(src, pack)
        remaps, unparsed = parser.import_links(src, pack)
        must(not unparsed and all(r["target_in_pack"] for r in remaps), "Missing or unreadable export remap")
        manifest = {}
        for e in sorted(pack.entries, key=lambda row: row.offset):
            src.seek(e.offset)
            manifest[e.path] = (e.size, parser.hash_stream(src, e.size, hashlib.sha256()))
            if e.path in settings:
                must(e.size <= 1024*1024, "Oversized packed config")
                src.seek(e.offset)
                metadata[e.path] = src.read(e.size)
    must(settings <= metadata.keys(), "Required PCK settings missing")
    return manifest, metadata


def graft_observer(stock, observed, parser):
    """Assemble a scratch-only passive pack from exact stock compiled payloads.

    Godot may compile identical source to differing bytes across exports.
    Never serve a multi-export variant of a gameplay file.
    """
    original, donor = stock/"index.pck", observed/"index.pck"
    path = observed/"qa-stage.pck"
    with original.open("rb") as base, donor.open("rb") as supplement, path.open("xb") as out:
        bp, dp = parser.read_pack(base), parser.read_pack(supplement)
        a = {e.path:e for e in bp.entries}
        b = {e.path:e for e in dp.entries}
        must(b.keys()-a.keys() == ADDED and not(a.keys()-b.keys()), "Unexpected observer donor resources")
        base.seek(0)
        header = list(parser.HEADER.unpack(base.read(parser.HEADER.size)))
        must(header[:6] == [b"GDPC", 3, 4, 6, 1, 2] and bp.directory_end == bp.size,
             "Unexpected stock PCK header/flags")
        base.seek(0)
        remaining = bp.directory_start
        while remaining:
            block = parser.read_exact(base, min(remaining, 1024*1024), "original stock PCK")
            out.write(block)
            remaining -= len(block)
        table = {e.path:(e.offset-bp.file_base, e.size, e.md5) for e in a.values() if e.path not in METADATA}
        for name in sorted(ADDED | METADATA):
            entry = b[name]
            must(entry.size <= 1024*1024, "Oversized QA-only script or metadata")
            supplement.seek(entry.offset)
            payload = parser.read_exact(supplement, entry.size, name)
            must(hashlib.md5(payload, usedforsecurity=False).digest() == entry.md5, "Damaged observer payload")
            out.write(bytes((-out.tell()) % 16))
            table[name] = (out.tell()-bp.file_base, entry.size, entry.md5)
            out.write(payload)
        out.write(bytes((-out.tell()) % 16))
        header[-1] = out.tell()
        out.write(parser.U32.pack(len(table)))
        for name, entry in sorted(table.items()):
            raw = name.removeprefix("res://").encode()
            raw += bytes((-len(raw)) % 4)
            out.write(parser.U32.pack(len(raw)))
            out.write(raw)
            out.write(parser.ITEM.pack(*entry, 0))
        out.seek(0)
        out.write(parser.HEADER.pack(*header))
    html = observed/"index.html"
    text = html.read_text(encoding="utf-8")
    must(PACK_SIZE.findall(text) == [('"index.pck":', str(donor.stat().st_size))], "Unexpected donor PCK size")
    html.write_text(PACK_SIZE.sub(lambda m: m[1] + str(path.stat().st_size), text), encoding="utf-8", newline="\n")
    path.replace(donor)


def pair_proof(stock, observed, parser):
    for out in (stock, observed):
        must({p.name for p in out.iterdir()} == WEB_NAMES and all(verified_path(p) for p in out.iterdir())
             and (out / "index.wasm").stat().st_size == 37_685_705, "Unexpected Web release layout")
    for name in WEB_NAMES - {"index.pck", "index.html"}:
        must(digest(stock/name) == digest(observed/name), "The observer changed the stock Web runtime")
    html = lambda folder: (folder/"index.html").read_text(encoding="utf-8")
    key = PACK_SIZE
    s, q = html(stock), html(observed)
    for folder, t in ((stock, s), (observed, q)):
        m = key.findall(t)
        must(m == [('"index.pck":', str((folder/"index.pck").stat().st_size))]
             and "const GODOT_THREADS_ENABLED = false;" in t, "Unexpected HTML loader configuration")
    must(key.sub(r"\g<1>0", s) == key.sub(r"\g<1>0", q), "QA changed HTML besides its PCK size")
    a, am = pck_map(stock/"index.pck", parser)
    b, bm = pck_map(observed/"index.pck", parser)
    added = {"res://FullWebObserver.gdc", "res://FullWebObserver.gd.remap"}
    mutable = {"res://project.binary", "res://.godot/uid_cache.bin"}
    must(b.keys() - a.keys() == added and not (a.keys() - b.keys()), "Observer added/removed a non-QA PCK path")
    must(all(a[k] == b[k] for k in a.keys()-mutable), "The observer changed a stock payload")
    must("res://Lake.gdc" in a and "res://Water.gdshader" in a and
         not any(x.startswith(("res://tests/", "res://tools/")) for x in a),
         "Not the exact stock Shipping Web layout")
    config = "res://project.binary"
    ac, bc = project_binary(am[config]), project_binary(bm[config])
    # Godot encodes String values as type 4 + UTF-8 length + four-byte padding.
    autoload = b"*res://FullWebObserver.gd"
    expected = struct.pack("<II", 4, len(autoload)) + autoload + bytes((-len(autoload)) % 4)
    must(bc.pop("autoload/PrivateWindowsWebObserver", None) == expected and ac == bc,
         "Non-observer packed project setting differs")
    uid = "res://.godot/uid_cache.bin"
    au, bu = uid_binary(am[uid]), uid_binary(bm[uid])
    must(bu.keys()-au.keys() == {"res://FullWebObserver.gd"} and len(set(bu.values())) == len(bu),
         "Unexpected or duplicate QA UID path")
    must(all(au[k] == bu.get(k) for k in au), "Observer changed a stock UID")
    return {"stock": digest(stock/"index.pck"), "observed": digest(observed/"index.pck"),
            "common_payloads": len(a)-len(mutable), "observer_only_new_paths": 2}


def official_engine(work, profile):
    release = "https://github.com/godotengine/godot-builds/releases/download/4.6.1-stable/"
    target = profile/"appdata/Godot/export_templates/4.6.1.stable"
    target.mkdir(parents=True)
    for name, sha in ARCHIVES.items():
        p = work / name
        subprocess.run(["curl.exe", "-q", "-fsSL", "--proto", "=https", "--proto-redir", "=https",
                        "--connect-timeout", "30", "--max-time", "480", "--retry", "1",
                        "--retry-max-time", "500", "-o", str(p), release + name], timeout=530, check=True)
        must(digest(p, "sha512") == sha, "Official archive SHA-512 mismatch")
        layout = {
            f: work/f for f in MEMBERS if f.endswith(".exe")
        } if name.endswith(".exe.zip") else {
            "templates/web_nothreads_release.zip": target/"web_nothreads_release.zip"
        }
        with zipfile.ZipFile(p) as z:
            for member, dest in layout.items():
                with z.open(member) as src, dest.open("xb") as dst:
                    shutil.copyfileobj(src, dst)
                must(digest(dest) == MEMBERS[dest.name], "Official tool member hash mismatch")
        p.unlink()
    return work/"Godot_v4.6.1-stable_win64_console.exe"


def isolated_env(profile):
    allow = {"systemroot", "systemdrive", "windir", "comspec", "path", "pathext",
             "number_of_processors", "programfiles", "programfiles(x86)", "commonprogramfiles"}
    env = {k: v for k,v in os.environ.items() if k.casefold() in allow}
    for k, tail in (("APPDATA","appdata"), ("LOCALAPPDATA","local"), ("USERPROFILE","home"), ("TEMP","temp")):
        p = profile/tail
        p.mkdir(parents=True, exist_ok=True)
        env[k] = str(p)
    env["TMP"] = env["TEMP"]
    env["HOME"] = env["USERPROFILE"]
    return env


def build_pair(engine, env, work, project, parser, observer=HERE/OBS):
    def run(*args, timeout=360):
        res = subprocess.run([str(engine), "--headless", "--audio-driver", "Dummy", "--path", str(project), *args],
                             cwd=project, env=env, encoding="utf-8", errors="replace",
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=timeout)
        if res.returncode or "ERROR:" in res.stdout:
            print(res.stdout[-4000:].replace("::", ": :"), flush=True)
            raise RuntimeError("Godot import/export failed")
        return res.stdout
    must(PROD in run("--version"), "Unexpected Godot Engine build")
    stock, observed = (work/n for n in ("stock", "observed"))
    for folder in (stock, observed):
        folder.mkdir()
    config = project/"project.godot"
    original = config.read_bytes()
    preset = (project/"export_presets.cfg").read_bytes()
    must(b"[autoload]" not in original and not (project/OBS).exists(), "Stock project contains a QA observer")
    run("--import", timeout=470)
    run("--export-release", "Web", str(stock/"index.html"), timeout=470)
    must(config.read_bytes() == original and (project/"export_presets.cfg").read_bytes() == preset,
         "Stock export modified production configuration")
    (project/OBS).write_bytes(observer.read_bytes())
    config.write_bytes(original.rstrip(b"\n") + b"\n" + AUTOLOAD)
    run("--import", timeout=360)
    run("--export-release", "Web", str(observed/"index.html"), timeout=470)
    must(config.read_bytes() == original.rstrip(b"\n") + b"\n" + AUTOLOAD
         and (project/"export_presets.cfg").read_bytes() == preset, "Probe changed renderer/production settings")
    graft_observer(stock, observed, parser)
    summary = pair_proof(stock, observed, parser)
    print("WINDOWS_FULL_WEB_EXPORT", json.dumps(summary, sort_keys=True), flush=True)
    return stock, observed


def browser_path(label):
    folder, exe = {"chrome": ("Google/Chrome/Application", "chrome.exe"),
                   "edge": ("Microsoft/Edge/Application", "msedge.exe")}[label]
    for key in ("ProgramFiles", "ProgramFiles(x86)"):
        value = os.environ.get(key)
        p = (Path(value)/folder/exe) if value else None
        if p and verified_path(p):
            return p
    raise RuntimeError(f"The expected installed {label} executable is unavailable")


def main():
    verify_checkout(hosted_scope())
    root = Path(os.environ["RUNNER_TEMP"]).resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="sanbit-original-web-", dir=root) as temp:
        work = Path(temp)
        profile = work/"isolate"
        env = isolated_env(profile)
        engine = official_engine(work, profile)
        project = copy_original(work)
        parser = load_parser(ROOT/PCK_PARSER)
        stock, observed = build_pair(engine, env, work, project, parser)
        results = []
        for label in ("chrome", "edge"):
            try:
                # No npm packages, no workflows/tokens/host services passed to the browser.
                node = shutil.which("node")
                must(node is not None, "Node.js missing from hosted image")
                output = work/f"{label}-profiles"
                output.mkdir()
                browser = browser_path(label)
                print("WINDOWS_FULL_WEB_BROWSER_BINARY", label, digest(browser), browser.stat().st_size, flush=True)
                cp = subprocess.run([node, str(HERE/"probe.mjs"), label, str(browser),
                                     str(stock), str(observed), str(output)],
                                    cwd=work, env=env, timeout=425)
                results.append(cp.returncode == 0)
            except (RuntimeError, OSError, subprocess.TimeoutExpired) as e:
                print("WINDOWS_FULL_WEB_PLATFORM_BLOCKED", label, type(e).__name__, flush=True)
                results.append(False)
        return 0 if all(results) else 1


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (RuntimeError, OSError, subprocess.TimeoutExpired, subprocess.CalledProcessError) as exc:
        print("WINDOWS_FULL_WEB_BUILD_BLOCKED", str(exc)[:500].replace("::", ": :"), flush=True)
        raise SystemExit(1)
