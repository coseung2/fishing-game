"""Build and gate an exact owner-only Godot 4.6.1 standalone Windows x64 package."""
from __future__ import annotations

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import stat
import struct
import subprocess
import sys
import tempfile
import zipfile
import zlib

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
BASE = "aeab63c730c32d9104c9046ee61636093755fa49"
BASE_TREE = "0476b5134a94698c0d230fa90143786ab7dfe90c"
PREVIOUS_NATIVE_QA = "fa4f884f5642757bd936f0142cd666c5bc9975fa"
PREVIOUS_NATIVE_QA_TREE = "2d5a22ce91deba1213de9e70e98ff399bd7ea4e3"
PREVIOUS_AUDIO_QA = "6610efd0650fef62082370945b087504fbfdffda"
PREVIOUS_AUDIO_QA_TREE = "219be0878f56e960c6ca3939482e4eb0a608b008"
PREVIOUS_TITLE_QA = "4e27d6207b7197d75baeae1ff3864edcad4c0006"
PREVIOUS_TITLE_QA_TREE = "302236c4f67bde5117d5a0d8d9c79287c3b30e81"
PREVIOUS_SCORER_QA = "0182561e36aa4ac686f59e7d4b99695833cee97d"
PREVIOUS_SCORER_QA_TREE = "422dd9124719f13344eb5e1b0645ae220ca78b34"
FORWARD_REPAIR = frozenset({
    ".github/workflows/qa-private-native-windows-20261216.yml",
    "ci/qa/windows_play_replay.py",
    "ci/release/windows_release.py",
})
BASE_GAME = "b6123b84a9ad563f614e01be0ae6ee4a5cbd051a"
ATTRS = "051fd9ed08cab4f4fa5a9b5c4f38addae84f4f45"
PINNED_GAME = "ffe7c202e1466c0008b71d9b47f93b33f6a4cd88"
PINNED_GAME_OVERRIDES = {
    "fishing_3d/Cornea.gdshader": {"status": "A", "blob": "6f8f05cd4e539c10e82673ec2e7451daa08dafa5",
        "sources": ["22ca40c031792362aa9ed25c23b33cfef40fd30b"]},
    "fishing_3d/Cornea.gdshader.uid": {"status": "A", "blob": "9693a784623d07c68ef1fcd3b0278057c995018a",
        "sources": ["22ca40c031792362aa9ed25c23b33cfef40fd30b"]},
    "fishing_3d/Credits.txt": {"status": "M", "blob": "f19c139eb570a1793d1e32c7e45d8da4875a8c8e",
        "sources": ["1ba6f591e8e9d53073cee9bbe60b04403a3de57a"]},
    "fishing_3d/Lake.gd": {"status": "M", "blob": "8981b1ef4486d210c45f09ef2188b5874b938c80",
        "sources": ["9c6a16cfbbac67b7f6c3ec72610058321bd13174", "6f516d1cb5fbb09f10f3b859efe682c6397e8a08"]},
    "fishing_3d/Specimen.gd": {"status": "M", "blob": "eb77b5a976c832765a47d4a97e50ce3dc2c7a038",
        "sources": ["12489177f8663f8dd990d21454f7b24227dc2b42", "d2124bc77e03591c3094f57ffd2670375799efcc"]},
    "fishing_3d/Water.gdshader": {"status": "M", "blob": "af2c9862e49a1cf132365c7227b49ce5339ce9a7",
        "sources": ["ae547bfc699128d5cdfbe6949f9fd5ce56b3c15a"]},
    "fishing_3d/assets/HeroApproach.gd": {"status": "A", "blob": "4ab796bfbf4b7bf0cd1f8ccd1c20f4e3b9affae6",
        "sources": ["5eb1d98b08ea60226934f5e396d45f99cce96c83"]},
    "fishing_3d/assets/HeroApproach.gd.uid": {"status": "A", "blob": "ae765dc7adb86d299eca718637b49cb68db64638",
        "sources": ["5eb1d98b08ea60226934f5e396d45f99cce96c83"]},
    "fishing_3d/assets/SetDressing.gd": {"status": "M", "blob": "cc8984c3975fa4eb5b8bc4833283b9d281bac514",
        "sources": ["5eb1d98b08ea60226934f5e396d45f99cce96c83"]},
    "fishing_3d/assets/fish/FRESHWATER_FIELD_KIT_V3_LICENSE.txt": {"status": "A", "blob": "fbc89365cb8571d8bc67392d3cb01c85afdef716",
        "sources": ["1ba6f591e8e9d53073cee9bbe60b04403a3de57a"]},
    "fishing_3d/tests/HeroApproachTrial.gd": {"status": "A", "blob": "1134c738a14f02df5f3476c935e938fc36d0404a",
        "sources": ["5eb1d98b08ea60226934f5e396d45f99cce96c83"]},
    "fishing_3d/tests/HeroApproachTrial.gd.uid": {"status": "A", "blob": "cdbb091c179c74bdf4775274211ca264aae6fdbd",
        "sources": ["5eb1d98b08ea60226934f5e396d45f99cce96c83"]},
    "fishing_3d/tests/PointerUxTrial.gd": {"status": "M", "blob": "3d6ffcf5c8de6ffca2ff41924451963f62eef2d7",
        "sources": ["6f516d1cb5fbb09f10f3b859efe682c6397e8a08"]},
    "fishing_3d/tests/SpecimenTrial.gd": {"status": "M", "blob": "e935128817302ce018f5d2dda6157cf6f6f06394",
        "sources": ["22ca40c031792362aa9ed25c23b33cfef40fd30b"]},
}
LFS_COUNT, LFS_TOTAL, MEDIA_COUNT = 252, 9_777_434, 318
POINTER = re.compile(rb"version https://git-lfs.github.com/spec/v1\noid sha256:([0-9a-f]{64})\nsize ([1-9][0-9]*)\n")
BRANCH = "qa/private-native-windows-20261216"
NOTICE_SHA256 = {
    "NOTICES.md": "b72090356c65cc540d7143527cdbea3bf24fbf91292d8d837bf84338ec095e65",
    "NOTICE-SHA256SUMS.txt": "c2d800f6256179d9492aa46e4234883265ebeafb76ef7af9b915e66d65ee50d1",
    "notices/Credits.txt": "ca0db791a5cc8626e3eafab18b30b3b2ac8de57ae47ad7cf4fa0cd3c942f3091",
    "notices/FRESHWATER_FIELD_KIT_V3_LICENSE.txt": "070baa102da6712e6ded947f062fedb36ceb2314b7df18928d1712376e6333fa",
    "notices/OFL.txt": "3e5acd28c1f57250f9486bd280b9f268c563687543f25a186c632a56400bbc25",
    "notices/GODOT-LICENSE.txt": "b0435e3b3e4e55238f05f4b306f30524a1b2e20147810d436eaa554fa6855c80",
    "notices/GODOT-COPYRIGHT.txt": "dc043a7dbf69632560219e72fbc61ef9fa7338c7a773660acd81b51590b69104",
}
PCK_PARSER_GIT = "59fe3fd5bd5d8719907e6c3e75b469de726094e5"
PLAY_REPLAY_GIT = "7bbdf1f55e1ec4fc8b1d2803a72bd87db061e3ae"
FILES = frozenset({
    *("ci/release/outer/" + name for name in NOTICE_SHA256),
    ".github/workflows/qa-private-native-windows-20261216.yml",
    "ci/qa/windows_play_replay.py",
    "ci/release/README-ko.txt",
    "ci/release/native-snapshot.json",
    "ci/release/pck_inventory.py",
    "ci/release/windows-preset.cfg",
    "ci/release/windows_release.py",
})
OFFICIAL = "4.6.1.stable.official.14d19694e"
RELEASE = "https://github.com/godotengine/godot-builds/releases/download/4.6.1-stable"
EDITOR = "Godot_v4.6.1-stable_win64.exe"
CONSOLE = "Godot_v4.6.1-stable_win64_console.exe"
TEMPLATES = "Godot_v4.6.1-stable_export_templates.tpz"
ARCHIVES = {
    EDITOR + ".zip": "67c63291115c66ebe7145415b5aac235e1667e417d6cd3d1975848670a1d31cbfad111c8231cb53195bb62e6e4fde951d97aaca227736a94f93dcbf8f23b1fbb",
    TEMPLATES: "d80001711c07973b1fd3e88077ba99644e19db7c9e52627e16f38a2937879f809f94dbd8493936fb8204908bbc57a521d41173dce5208061fe4c99772490c541",
}
EDITOR_MEMBERS = {
    EDITOR: "1e5efe381f62ee1cea6bc18caac71c0c74bd6e68e6af5c6efb3dbe76628f61c7",
    CONSOLE: "bd9e27c6994a128aaab45cdda4d372de87b91900618ba2de55c6aa29248d5b56",
}
TEMPLATE_MEMBERS = {
    "windows_debug_x86_64.exe": "8515cd8041a906bdf82a3c9926125e20f642a1062cb2a45a962f3a43dffa41ed",
    "windows_release_x86_64.exe": "6a0266cb7571aa4d437a32094acd353f020c77dcf7ff5a3305ae45d0609e5c20",
}
EXE_NAME, PCK_NAME = "SanbitReservoir.exe", "SanbitReservoir.pck"
ZIP_NAME = "SanbitReservoir-Windows-x64.zip"
EMPTY_TANK_DIAGNOSTIC_NAME = "sanbit-windows-empty-tank-diagnostic.png"
PNG_MAGIC = b"\x89PNG\r\n\x1a\n"
PNG_LIMIT = 1_100_000
EDITOR_ONLY = ("res://assets/library/",)
RELEASE_PACKAGE = frozenset({EXE_NAME, PCK_NAME, "README-ko.txt", "BUILD.json", "SHA256SUMS.txt", *NOTICE_SHA256})
STAGES = ("title", "walk", "cast", "bite", "fight", "catch", "store", "tank", "restart", "restored")
SHA1 = re.compile(r"[a-f0-9]{40}")


def die(why):
    raise SystemExit(why)


def git(*args, data=None):
    return subprocess.check_output(["git", "--no-lazy-fetch", *args], input=data, cwd=ROOT, timeout=120)


def oid(spec):
    return git("rev-parse", "--verify", spec).decode("ascii").strip()


def digest(path, algorithm="sha256"):
    with path.open("rb") as f:
        return hashlib.file_digest(f, algorithm).hexdigest()


def blob_hash(value):
    return hashlib.sha1(b"blob %d\0" % len(value) + value, usedforsecurity=False).hexdigest()


def clean_delta(older, newer):
    n = git("diff-tree", "-r", "--no-commit-id", "--name-status", "--no-renames", "-z", older, newer).split(b"\0")
    if not n or n[-1] or (len(n) - 1) % 2:
        die("Incomplete Git delta")
    rows = [(n[i].decode("ascii"), n[i + 1].decode("utf-8")) for i in range(0, len(n) - 1, 2)]
    if len(set(rows)) != len(rows):
        die("Duplicate Git delta")
    return set(rows)


def checked_blob(path, spec):
    raw = git("cat-file", "blob", spec)
    if blob_hash(raw) != oid(spec):
        die(f"Git blob integrity failed for {path}")
    return raw


def exact_parents(commit):
    header = git("cat-file", "-p", commit).split(b"\n\n", 1)[0]
    declared = [ln.split(b" ", 1)[1].decode("ascii")
                for ln in header.splitlines() if ln.startswith(b"parent ")]
    present = git("rev-list", "--parents", "-n", "1", commit).decode("ascii").split()[1:]
    if present != declared:
        die("Native QA ancestor metadata is incomplete in the shallow checkout")
    return present


def verify_source():
    head = oid("HEAD")
    ancestry = ((PREVIOUS_SCORER_QA, PREVIOUS_SCORER_QA_TREE),
                (PREVIOUS_TITLE_QA, PREVIOUS_TITLE_QA_TREE),
                (PREVIOUS_AUDIO_QA, PREVIOUS_AUDIO_QA_TREE),
                (PREVIOUS_NATIVE_QA, PREVIOUS_NATIVE_QA_TREE), (BASE, BASE_TREE))
    current = head
    for parent, tree in ancestry:
        if exact_parents(current) != [parent] or oid(parent + "^{tree}") != tree:
            die("Expected the exact four pinned PR #21 QA attempts over pinned PR #5")
        if parent != BASE and clean_delta(parent, current) != {("M", name) for name in FORWARD_REPAIR}:
            die("Each native QA forward delta must modify only the replay, gateway, and workflow")
        current = parent
    if oid(BASE + ":fishing_3d") != BASE_GAME or oid("HEAD:.gitattributes") != ATTRS or oid(BASE + ":.gitattributes") != ATTRS:
        die("Unapproved baseline tree or LFS policy change")
    # Interpret the committed data, not mutable untracked workflow inputs.
    name = "ci/release/native-snapshot.json"
    snap = json.loads(checked_blob(name, "HEAD:" + name))
    if (snap.get("schema_version") != 1 or snap.get("approved_release_base") != BASE
            or snap.get("base_repo_tree") != BASE_TREE or snap.get("base_game_tree") != BASE_GAME
            or snap.get("lfs_attributes") != ATTRS or snap.get("original_lfs_objects") != LFS_COUNT
            or snap.get("original_lfs_bytes") != LFS_TOTAL or snap.get("pointer_ux_checks") != 19
            or snap.get("original_authored_binaries") != MEDIA_COUNT or snap.get("candidate_profile") != "polish"
            or snap.get("artifact_audience") != "private-repository-owner-only"
            or snap.get("candidate_game_tree") != PINNED_GAME or oid("HEAD:fishing_3d") != PINNED_GAME):
        die("Invalid or unauthorized native-release manifest")
    overlay = snap.get("overlay")
    if overlay != PINNED_GAME_OVERRIDES:
        die("Release overlay must match the exact approved fourteen paths, source revisions and blobs")
    expected = {("A", p) for p in FILES}
    for path, approval in PINNED_GAME_OVERRIDES.items():
        if oid("HEAD:" + path) != approval["blob"] or not path.endswith((".gd", ".gdshader", ".uid", ".txt")):
            die(f"Unapproved game overlay bytes: {path}")
        expected.add((approval["status"], path))
    if clean_delta(BASE, head) != expected:
        die("Unapproved source or QA file delta")
    # CI tool/scripts are always checked out verbatim. CRLF working-tree conversions
    # are accepted only when identical after reversing the routine conversion.
    for name in sorted(p for p in FILES if p.startswith("ci/")):
        original = checked_blob(name, "HEAD:" + name)
        actual = (ROOT / name).read_bytes()
        if actual != original and actual.replace(b"\r\n", b"\n") != original:
            die(f"Dirty release tool: {name}")
    for name, frozen in (("ci/release/pck_inventory.py", PCK_PARSER_GIT),
                         ("ci/qa/windows_play_replay.py", PLAY_REPLAY_GIT)):
        if oid("HEAD:" + name) != frozen:
            die(f"An independently reviewed release test changed: {name}")
    print(f"Exact release revision {head}; tree {snap['candidate_game_tree']}; {len(overlay)} approved game-file overlays", flush=True)
    return head, snap


def tree_entries(rev):
    out = git("ls-tree", "-r", "-z", rev, "--", "fishing_3d")
    parts = out.split(b"\0")
    if parts[-1] or not parts[:-1]:
        die(f"Incomplete project tree {rev}")
    lookup = {}
    for item in parts[:-1]:
        meta, path = item.split(b"\t", 1)
        mode, typ, sha = meta.decode("ascii").split()
        name = path.decode("utf-8")
        if (mode not in ("100644", "100755") or typ != "blob" or not SHA1.fullmatch(sha)
                or not name.startswith("fishing_3d/") or name in lookup
                or any(p in ("", ".", "..") or re.search(r'[\\:\x00-\x1f<>|?*"]', p) for p in name.split("/"))):
            die(f"Unexpected project tree entry {name!r}")
        lookup[name] = sha
    if len(set(x.casefold() for x in lookup)) != len(lookup):
        die("Project has case-colliding Windows paths")
    return lookup


def lfs_filter(rev, rows):
    names = b"".join(key.encode() + b"\0" for key in rows)
    attrs = git("check-attr", "--source=" + rev, "-z", "--stdin", "filter", data=names).split(b"\0")
    if attrs[-1] or attrs[::3] != names.split(b"\0") or any(label != b"filter" for label in attrs[1::3]):
        die("Incomplete Git LFS filter inventory")
    return {path.decode("utf-8"): rows[path.decode("utf-8")] for path, _, val in
            zip(attrs[:-1:3], attrs[1:-1:3], attrs[2:-1:3], strict=True) if val == b"lfs"}


def copy_verified(work):
    original, current = tree_entries(BASE), tree_entries("HEAD")
    orig_lfs, cur_lfs = lfs_filter(BASE, original), lfs_filter("HEAD", current)
    if orig_lfs != cur_lfs or len(cur_lfs) != LFS_COUNT:
        die("The original 252 LFS pointer objects must be preserved; additional assets need independent approval")
    binary_types = {".glb": 60, ".bin": 5, ".ttf": 1}
    raw_media = {name: sha for name, sha in original.items()
                 if name not in orig_lfs and Path(name).suffix.lower() in binary_types}
    if (sum(binary_types.values()) + LFS_COUNT != MEDIA_COUNT
            or {ext: sum(Path(name).suffix.lower() == ext for name in raw_media)
                for ext in binary_types} != binary_types
            or any(current.get(name) != sha for name, sha in raw_media.items())):
        die("An original rig, scenery mesh, legacy profile or font changed or disappeared")
    if (set(raw_media) | set(cur_lfs)) & set(
            name for name in current if name.startswith("fishing_3d/assets/library/")):
        die("The approved source inventory contains no archival binary exclusions")
    lfs, authored = {}, {}
    for name, sha in current.items():
        blob = git("cat-file", "blob", sha)
        if blob_hash(blob) != sha:
            die(f"Git blob changed: {name}")
        path = work / name
        sibling = ROOT / name
        path.parent.mkdir(parents=True, exist_ok=True)
        if name in cur_lfs:
            pointer = POINTER.fullmatch(blob)
            if (not pointer or not sibling.is_file() or sibling.resolve() != sibling
                    or sibling.stat().st_size != int(pointer[2])):
                die(f"Original asset is not hydrated: {name}")
            shutil.copyfile(sibling, path)
            if digest(path) != pointer[1].decode() or path.stat().st_size != int(pointer[2]):
                die(f"Original LFS SHA-256 mismatch: {name}")
            relative = name.removeprefix("fishing_3d/")
            lfs[relative] = [pointer[1].decode(), int(pointer[2])]
            authored[relative] = lfs[relative]
        elif blob.startswith(b"version https://git-lfs.github.com/spec/v1\n"):
            die(f"Unclassified LFS pointer: {name}")
        else:
            path.write_bytes(blob)
            if name in raw_media:
                authored[name.removeprefix("fishing_3d/")] = [hashlib.sha256(blob).hexdigest(), len(blob)]
    git("diff", "--quiet", "HEAD", "--", ".gitattributes", "fishing_3d")
    total = sum(v[1] for v in lfs.values())
    if total != LFS_TOTAL or len(authored) != MEDIA_COUNT:
        die("Original source media count or LFS byte total mismatch")
    print(f"Verified all {len(authored)} authored binary inputs, including "
          f"{len(lfs)} original LFS blobs byte-for-byte to pinned OIDs ({total:,} bytes)", flush=True)
    return lfs, authored


def fetch(url, path):
    exe = shutil.which("curl.exe") or shutil.which("curl")
    if not exe:
        die("Pinned release downloads require curl")
    subprocess.run([exe, "-q", "-fsSL", "--proto", "=https", "--proto-redir", "=https",
                    "--retry", "2", "--max-time", "480", "--retry-max-time", "540",
                    "-o", path, url], check=True, timeout=600)


def extract_member(archive, name, target, wanted):
    target.parent.mkdir(parents=True, exist_ok=True)
    with archive.open(name) as src, target.open("xb") as dst:
        shutil.copyfileobj(src, dst)
    if digest(target) != wanted:
        die(f"Unexpected official member bytes: {name}")


def install(work, offline_archives=None):
    profile = work / "engine-profile"
    appdata = profile / "appdata"
    templates = appdata / "Godot" / "export_templates" / "4.6.1.stable"
    tools = work / "official"
    tools.mkdir()
    for name, wanted in ARCHIVES.items():
        path = (offline_archives or tools) / name
        if offline_archives is None:
            fetch(RELEASE + "/" + name, path)
        if digest(path, "sha512") != wanted:
            die(f"Upstream archive SHA-512 mismatch: {name}")
        with zipfile.ZipFile(path) as archive:
            if name == TEMPLATES:
                for file, want in TEMPLATE_MEMBERS.items():
                    extract_member(archive, "templates/" + file, templates / file, want)
            else:
                if set(archive.namelist()) != set(EDITOR_MEMBERS):
                    die("Unexpected standard Windows editor archive shape")
                for file, want in EDITOR_MEMBERS.items():
                    extract_member(archive, file, tools / file, want)
    return tools / CONSOLE, profile

def isolated_environment(profile):
    # Keep basic Windows platform variables; no repository credential env.
    preserve = {"systemroot", "systemdrive", "windir", "comspec", "path", "pathext",
                "number_of_processors", "programfiles", "programfiles(x86)", "commonprogramfiles"}
    env = {k: v for k, v in os.environ.items() if k.casefold() in preserve}
    loc = {"APPDATA": profile / "appdata", "LOCALAPPDATA": profile / "local",
           "TEMP": profile / "temp", "USERPROFILE": profile}
    for key, directory in loc.items():
        directory.mkdir(parents=True, exist_ok=True)
        env[key] = str(directory)
    env.update({"TMP": env["TEMP"], "HOME": str(profile), "PYTHONUTF8": "1"})
    return env


def godot_gate(engine, profile, project, snap, out):
    env = isolated_environment(profile)

    def run(*args, marker=None, timeout=240):
        cmd = [engine, "--headless", "--audio-driver", "Dummy", "--path", project, *args]
        result = subprocess.run(cmd, env=env, cwd=project, timeout=timeout, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, encoding="utf-8", errors="replace")
        log = re.sub(r"\x1b\[[\d;]*m", "", result.stdout)
        wanted = () if marker is None else ((marker,) if isinstance(marker, str) else marker)
        if result.returncode or "ERROR:" in log or any(term not in log for term in wanted):
            print(log[-9000:].replace("::", ": :"), flush=True)
            die(f"Official native editor gate failed: {args[0]}, rc={result.returncode}")
        for term in wanted:
            print(term, flush=True)

    run("--version", marker=OFFICIAL)
    run("--import", timeout=660)
    run("--quit-after", "5")
    trials = [
        ("Smoke", "CATCHES 50 TANK 10"),
        ("TechniqueTrial", "caught [50, 50] mean seconds"),
        ("CatchTrial", ("Catch trial: 5 journal entries, 2 in tank",
                        "Catch recovery: newer catch preserved, confirmation cancellable, unsaved release leaves disk and tank unchanged")),
        ("CatchJournalTrial", "Catch journal: 133 checks, 0 failures"),
        ("SpecimenTrial", "Specimen trial: 3 rig slots, 2 profiles, 0 failures"),
        ("PointerInputTrial", "Fishing pointer: 36 checks, 0 failures"),
        ("PointerUxTrial", f"Pointer UX: {snap['pointer_ux_checks']} checks, 0 failures"),
    ]
    trials.append(("HeroApproachTrial", "Hero approach: 5 round trips, 5 casts, 0 failures"))
    for script, marker in trials:
        run("--script", f"tests/{script}.gd", marker=marker)
    game_config = project / "project.godot"
    project_before = game_config.read_bytes()
    preset = project / "export_presets.cfg"
    before = preset.read_bytes()
    if before.count(b"[preset.0]") != 1 or b"[preset.1]" in before:
        die("Unexpected existing presets; refusing to replace any approved preset")
    win_preset = checked_blob("windows-preset.cfg", "HEAD:ci/release/windows-preset.cfg")
    preset.write_bytes(before.rstrip() + b"\n\n" + win_preset)
    try:
        run("--export-release", "Windows Standalone", out / EXE_NAME, timeout=660)
    finally:
        preset.write_bytes(before)
    if game_config.read_bytes() != project_before:
        die("Export unexpectedly changed the actual gameplay config")
    if {x.name for x in out.iterdir()} != {EXE_NAME, PCK_NAME}:
        die("Unexpected Windows template dependency; investigate, never silently strip")
    if digest(out / EXE_NAME) != TEMPLATE_MEMBERS["windows_release_x86_64.exe"]:
        die("Exported Windows EXE is not the authentic unmodified official template")
    with (out / EXE_NAME).open("rb") as file:
        header = file.read(64)
        if len(header) != 64 or header[:2] != b"MZ":
            die("Missing Windows PE header")
        file.seek(struct.unpack_from("<I", header, 60)[0])
        if file.read(6) != b"PE\0\0\x64\x86":
            die("Windows EXE is not x86-64")


def media_inventory(pack, authored):
    helper = HERE / "pck_inventory.py"
    helper_bytes = helper.read_bytes()
    if blob_hash(helper_bytes.replace(b"\r\n", b"\n")) != PCK_PARSER_GIT:
        die("Refusing to import a changed PCK parser")
    spec = importlib.util.spec_from_file_location("_reviewed_pack", helper)
    pck = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = pck
    spec.loader.exec_module(pck)
    with pack.open("rb") as stream:
        parsed = pck.read_pack(stream)
        pck.verify_payloads(stream, parsed)
        links, unparsed = pck.import_links(stream, parsed)
    lookup = {row.path: row for row in parsed.entries}
    names = set(lookup)
    sources = {x["source"] for x in links if x["target_in_pack"]}
    if unparsed or any(not x["target_in_pack"] for x in links):
        die("Release pack has invalid or missing import references")
    if any(name.startswith(("res://tests/", "res://tools/")) or
           re.search(r"(CatchSmokeRenderBudget|VisualAudit|SaveCross|\.bak$|reservoir_demo_v1\.json$)", name)
           for name in names):
        die("QA tooling or save content must not ship")
    critical = {
        "Lake.tscn", "Lake.gd", "Reservoir.gd", "Tackle.gd", "Landing.gd",
        "Walker.gd", "Specimen.gd", "CatchCard.gd", "Water.gdshader", "catalog.json", "Credits.txt", "OFL.txt",
        "scripts/save/CatchJournal.gd", "scripts/input/FishingPointer.gd",
        "Cornea.gdshader", "assets/HeroApproach.gd", "assets/SetDressing.gd",
        "assets/fish/FRESHWATER_FIELD_KIT_V3_LICENSE.txt",
        "Gowun.ttf", "birds.mp3", "nature/wind.mp3", "nature/shore.mp3", "nature/cast.mp3",
        "assets/fish/common-carp.glb", "assets/fish/amur-catfish.glb", "assets/fish/rainbow-trout.glb",
        *(f"catch/fish{i}.{ext}" for i in range(5) for ext in ("bin", "webp")),
    }
    missing = sorted("res://" + f for f in critical if "res://" + f not in names | sources)
    if missing:
        die(f"Missing gameplay dependencies: {missing}")
    dropped = sorted(name for name in authored if "res://" + name not in names | sources)
    if dropped:
        die(f"Original authored media absent from release/remap inventory: {dropped}")
    if "res://project.binary" not in names or any(name.startswith(EDITOR_ONLY) for name in names):
        die("Release pack has the wrong project binary or includes archival source library")
    # For direct (not imported) media the actual packed bytes must still match.
    direct = 0
    with pack.open("rb") as stream:
        for resource, (want, size) in authored.items():
            entry = lookup.get("res://" + resource)
            if entry is None:
                continue
            stream.seek(entry.offset)
            if entry.size != size or pck.hash_stream(stream, entry.size, hashlib.sha256()) != want:
                die(f"Direct packed media changed: {resource}")
            direct += 1
    print(f"Native pack: {len(names)} MD5-verified files; {len(links)} resolved import references; "
          f"all {len(authored)} authored binary inputs represented ({direct} byte-exact direct); zero binary omissions", flush=True)
    print("Intentional code/tool exclusions: dormant Gallery script, tools, tests; no authored binary source excluded", flush=True)
    return {"entries": len(names), "resolved_import_refs": len(links),
            "authored_binary_sources": len(authored), "byte_exact_direct_sources": direct,
            "authored_binary_omissions": 0}


def startup_retry(rc, observed, payload_shas):
    """Only a declared default-attempt startup capability failure permits one retry."""
    state = observed.get("stages")
    if (rc != 1 or observed.get("status") != "fail" or observed.get("stage") != "launch"
            or observed.get("requested_renderer") != "default"
            or observed.get("audio_driver") != "default" or observed.get("package_unchanged") is not True
            or observed.get("desktop", {}).get("verified_interactive") is not True
            or not isinstance(state, dict) or state.keys() != set(STAGES)
            or any(value is not False for value in state.values())):
        return None
    packaged = observed.get("package", {})
    if any(packaged.get(name, {}).get("sha256") != payload_shas[name + "_sha256"] for name in ("exe", "pck")):
        return None
    code = observed.get("failure_code")
    if code == "audio_initialization":
        return "dummy"
    if code == "renderer_initialization":
        return "angle"
    return None


def diagnostic_path(path, directory=False):
    """Reject indirect or multiply linked inputs, even inside this disposable job."""
    info = path.lstat()
    if not (stat.S_ISDIR(info.st_mode) if directory else stat.S_ISREG(info.st_mode)):
        raise ValueError("Unexpected local diagnostic path type")
    if (path.resolve(strict=True) != path or getattr(info, "st_file_attributes", 0) & 0x400
            or not directory and info.st_nlink != 1):
        raise ValueError("Indirect local diagnostic path")
    return info


def validate_empty_tank_png(raw):
    """Accept pixel-only, bounded RGB(A) PNG; no text, icons, or extra images."""
    if not raw.startswith(PNG_MAGIC) or not 0 < len(raw) <= PNG_LIMIT:
        raise ValueError("Invalid bounded empty-tank PNG")
    offset, stride, tail = len(PNG_MAGIC), 0, False
    compressed = bytearray()
    while offset + 12 <= len(raw):
        size, kind = struct.unpack_from(">I4s", raw, offset)
        end = offset + 8 + size
        if end + 4 > len(raw) or struct.unpack_from(">I", raw, end)[0] != zlib.crc32(raw[offset + 4:end]):
            raise ValueError("Empty-tank PNG chunk integrity failed")
        value = raw[offset + 8:end]
        if kind == b"IHDR" and offset == len(PNG_MAGIC) and size == 13:
            w, h, depth, color, comp, filter_method, interlace = struct.unpack(">IIBBBBB", value)
            if (w, h, depth, comp, filter_method, interlace) != (640, 360, 8, 0, 0, 0) or color not in (2, 6):
                raise ValueError("Wrong empty-tank PNG dimensions or pixel format")
            stride = w * (3 if color == 2 else 4) + 1
        elif kind == b"IDAT" and stride and size:
            compressed.extend(value)
        elif kind == b"IEND" and not size and compressed and end + 4 == len(raw):
            tail = True
            break
        else:
            raise ValueError("Unapproved empty-tank PNG chunk")
        offset = end + 4
    if not tail:
        raise ValueError("Incomplete empty-tank PNG")
    decoder = zlib.decompressobj()
    pixels = decoder.decompress(compressed, stride * 360 + 1)
    if (len(pixels) != stride * 360 or not decoder.eof or decoder.unconsumed_tail or decoder.unused_data
            or any(f > 4 for f in pixels[::stride])):
        raise ValueError("Empty-tank PNG scanline integrity failed")


def archive_empty_tank_diagnostic(rc, observed, proof, profile, dest, package, requested, audio):
    """An optional failed-job screenshot is never sufficient for game delivery."""
    if rc != 1 or observed.get("status") != "fail" or observed.get("failure_code") != "empty_tank_timeout":
        return
    try:
        tmp = Path(os.environ["RUNNER_TEMP"]).resolve(strict=True)
        paths = {"exe": package[0], "pck": package[1]}
        run = [os.environ[k] for k in ("GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT")]
        work = proof.parent
        label = {"default": "default", "Dummy": "dummy"}[audio] if requested == "default" else "angle"
        if (os.environ.get("GITHUB_ACTIONS") != "true" or os.environ.get("RUNNER_OS") != "Windows"
                or os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted"
                or os.environ.get("RUNNER_ARCH") != "X64" or not all(re.fullmatch(r"[1-9][0-9]{0,19}", n) for n in run)
                or dest != tmp / EMPTY_TANK_DIAGNOSTIC_NAME or os.path.lexists(dest)
                or work.parent != tmp or not work.name.startswith("sanbit-tested-native-")
                or proof != work / ("windows-play-" + label + ".json")
                or profile != work / ("play-profile-" + label)):
            raise ValueError("Diagnostic is outside the exact hosted replay")
        diagnostic_path(work, directory=True)
        diagnostic_path(profile, directory=True)
        user_data = profile / "Roaming/Godot/app_userdata/Evening Angler"
        diagnostic_path(user_data, directory=True)
        diagnostic_path(profile / "godot-first.txt")
        if any(os.path.lexists(user_data / ("reservoir_demo_v1.json" + ext)) for ext in ("", ".tmp", ".bak")):
            raise ValueError("Fresh empty-tank attempt unexpectedly has a journal")
        if diagnostic_path(proof).st_size > 32_768 or json.loads(proof.read_bytes()) != observed:
            raise ValueError("Diagnostic report does not match the verified attempt")
        files = {k: {"sha256": digest(p), "bytes": p.stat().st_size} for k, p in paths.items()}
        stages = observed.get("stages")
        title = observed.get("evidence", {}).get("title", {})
        if (observed.get("schema_version") != 1 or observed.get("platform") != "windows-x86_64"
                or observed.get("stage") != "empty-tank-control" or observed.get("failure_stage") != "empty-tank-control"
                or observed.get("post_title_play_verified") is not True
                or observed.get("first_empty_tank_attempted") is not True
                or observed.get("empty_tank_journal_absent") is not True
                or type(title.get("title_ink")) is not int or title["title_ink"] <= 58
                or type(title.get("scene_palette")) is not int or title["scene_palette"] < 24
                or not ((type(title.get("hint_ink")) is int and title["hint_ink"] > 21)
                        or (isinstance(title.get("hint_geometry"), dict) and title["hint_geometry"].get("match") is True))
                or observed.get("actions_run") != run or observed.get("input") != "Win32 SendInput"
                or observed.get("capture") != "foreground client BitBlt"
                or observed.get("ordinary_full_scene") is not True or observed.get("package_unchanged") is not True
                or observed.get("desktop", {}).get("verified_interactive") is not True
                or not isinstance(stages, dict) or stages.keys() != set(STAGES)
                or any(value is not (name == "title") for name, value in stages.items())
                or observed.get("package") != files or observed.get("requested_renderer") != requested
                or observed.get("audio_driver") != audio or observed.get("physical_audio_verified") is not False):
            raise ValueError("Missing unchanged ordinary first empty-tank timeout evidence")
        details, diag = observed.get("process_details"), observed.get("empty_tank_diagnostic")
        if not isinstance(details, list) or len(details) != 1 or not isinstance(diag, dict):
            raise ValueError("No proven single game client")
        first = details[0]
        pid, hwnd = diag.get("pid"), diag.get("hwnd")
        expected_name = proof.stem + "-empty-tank-client.png"
        if (type(pid) is not int or pid <= 0 or type(hwnd) is not int or hwnd <= 0
                or first.get("pid") != pid or first.get("hwnd_owner_pid") != pid or first.get("hwnd") != hex(hwnd)
                or first.get("engine") != OFFICIAL or first.get("viewport") != [640, 360]
                or first.get("graceful_exit") is not False
                or first.get("actual") not in ("opengl3", "opengl3_angle")
                or requested != "default" and first.get("actual") != requested
                or diag.get("ownership_verified") is not True or diag.get("file") != expected_name
                or (diag.get("width"), diag.get("height")) != (640, 360)
                or type(diag.get("bytes")) is not int or not 0 < diag["bytes"] <= PNG_LIMIT
                or not re.fullmatch(r"[0-9a-f]{64}", diag.get("sha256", ""))):
            raise ValueError("Empty-tank PNG is not the exact confirmed game client")
        png = work / expected_name
        info = diagnostic_path(png)
        if info.st_size != diag["bytes"]:
            raise ValueError("Empty-tank PNG length changed")
        with png.open("rb") as f:
            raw = f.read(PNG_LIMIT + 1)
        if len(raw) != info.st_size or hashlib.sha256(raw).hexdigest() != diag["sha256"]:
            raise ValueError("Empty-tank PNG digest changed")
        validate_empty_tank_png(raw)

        # Only this exact failed hosted step may allow its separate diagnostic artifact.
        output = Path(os.environ["GITHUB_OUTPUT"])
        if (output.parent != tmp / "_runner_file_commands"
                or not re.fullmatch(r"set_output_[0-9a-f-]{36}", output.name)):
            raise ValueError("Invalid hosted step output path")
        diagnostic_path(output)
        created = False
        try:
            with dest.open("xb") as screenshot:
                created = True
                if screenshot.write(raw) != len(raw):
                    raise OSError("Short empty-tank PNG write")
            if digest(dest) != diag["sha256"]:
                raise OSError("Diagnostic copy failed its output digest")
            with output.open("a", encoding="ascii") as outs:
                outs.write("empty_tank_diagnostic=true\n")
        except OSError:
            if created:
                dest.unlink(missing_ok=True)
            raise
        print(f"OWNER_ONLY_EMPTY_TANK_DIAGNOSTIC 640x360 {len(raw)} bytes SHA-256 {diag['sha256']}; not a game package", flush=True)
    except (OSError, ValueError, TypeError, AttributeError, KeyError, zlib.error) as error:
        print(f"Optional first empty-tank diagnostic not archived: {error}", flush=True)


def windows_play(out, work, empty_tank_diagnostic=None):
    exe, data = out / EXE_NAME, out / PCK_NAME
    shas = {"exe_sha256": digest(exe), "pck_sha256": digest(data)}
    runner = ROOT / "ci/qa/windows_play_replay.py"

    def invoke(label, extra=()):
        proof = work / ("windows-play-" + label + ".json")
        profile = work / ("play-profile-" + label)
        cmd = [sys.executable, "-IB", runner, "--exe", exe, "--pck", data, "--profile", profile,
               "--report", proof, *extra]
        if empty_tank_diagnostic is not None:
            cmd.append("--capture-empty-tank-timeout")
        result = subprocess.run(cmd, timeout=1650)
        if not proof.is_file():
            die(f"Windows {label} replay did not produce evidence, rc={result.returncode}")
        observation = json.loads(proof.read_text(encoding="utf-8"))
        if digest(exe) != shas["exe_sha256"] or digest(data) != shas["pck_sha256"]:
            die("The played Windows package changed its immutable bytes")
        return result.returncode, observation, proof, profile

    rc, observed, first_report, profile = invoke("default")
    proof = first_report
    retry = startup_retry(rc, observed, shas)
    expected_audio, requested_renderer = "default", "default"
    if retry == "dummy":
        print("Cloud WASAPI output device unavailable before gameplay; one fresh retry uses the same package/default renderer with Dummy audio.", flush=True)
        rc, observed, proof, profile = invoke("dummy", ("--audio-driver", "Dummy", "--prior-audio-report", first_report))
        expected_audio = "Dummy"
    elif retry == "angle":
        print("Cloud default GL initialization unavailable; one fresh retry uses the same package/audio with ANGLE/D3D11 only.", flush=True)
        requested_renderer = "opengl3_angle"
        rc, observed, proof, profile = invoke("angle", ("--renderer", requested_renderer))
        if not rc and observed.get("renderer") != "opengl3_angle":
            die("The ANGLE fallback did not verify its actual driver")
    if rc:
        if empty_tank_diagnostic is not None:
            archive_empty_tank_diagnostic(rc, observed, proof, profile, empty_tank_diagnostic, (exe, data),
                                     requested_renderer, expected_audio)
        die(f"Complete native gameplay gate did not pass: {observed.get('failure_code', 'unverified')}. No game package.")
    if observed.get("audio_driver") != expected_audio:
        die("The verified audio backend does not match the commanded one-attempt policy")
    verify_play_report(observed, shas)
    print(f"WINDOWS_RELEASE_PLAY_OK complete ordinary play, original scene, actual process restart; audio={expected_audio}, output audibility unverified", flush=True)
    return observed


def verify_play_report(observed, shas):
    # Filled only by the authorized external Windows foreground validator.
    if (observed.get("schema_version") != 1 or observed.get("platform") != "windows-x86_64"
            or observed.get("status") != "pass" or observed.get("stage") != "complete"
            or observed.get("input") != "Win32 SendInput" or observed.get("package_unchanged") is not True
            or observed.get("desktop", {}).get("verified_interactive") is not True
            or observed.get("engine") != OFFICIAL
            or observed.get("audio_driver") not in ("default", "Dummy")
            or observed.get("physical_audio_verified") is not False
            or any(observed.get(key) != val for key, val in shas.items())
            or observed.get("renderer") not in ("opengl3", "opengl3_angle")
            or observed.get("ordinary_full_scene") is not True
            or observed.get("stages") != dict.fromkeys(STAGES, True)
            or not re.fullmatch(r"[0-9a-f]{64}", observed.get("saved_file_sha256", ""))
            or observed.get("saved_file_sha256") != observed.get("restored_file_sha256")):
        die("The intended untouched Windows game was not fully played")
    vp = observed.get("viewport")
    pids = observed.get("processes")
    record = observed.get("saved")
    if (vp != [640, 360]
            or not isinstance(pids, list) or len(pids) != 2 or len(set(pids)) != 2
            or any(type(p) is not int or p <= 0 for p in pids)
            or not isinstance(record, dict) or type(record.get("id")) is not int or record["id"] not in range(5)
            or not isinstance(record.get("cm"), (int, float)) or not 0 < record["cm"] < 300
            or not isinstance(record.get("grams"), (int, float)) or not 0 < record["grams"] < 100_000
            or record.get("place") != "tank" or observed.get("restored_record") != record
            or type(observed.get("restored_tank_motion_samples")) is not int
            or observed["restored_tank_motion_samples"] < 2):
        die("The Windows replay lacks actual separate process restore and visible resident motion")


def assemble(out, destination, head, snap, lfs, media, play):
    for name, want in NOTICE_SHA256.items():
        ref = "ci/release/outer/" + name
        raw = checked_blob(ref, "HEAD:" + ref)
        if hashlib.sha256(raw).hexdigest() != want:
            die(f"Unauthorized outer notice bytes: {name}")
        dest = out / name
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(raw)
    (out / "README-ko.txt").write_bytes(checked_blob("README-ko.txt", "HEAD:ci/release/README-ko.txt"))
    build = {
        "game": "Sanbit Reservoir", "audience": snap["artifact_audience"], "platform": "Windows x86-64",
        "git_revision": head, "project_tree": snap["candidate_game_tree"], "base_revision": BASE,
        "engine": OFFICIAL, "source_asset_count": MEDIA_COUNT, "source_lfs_objects": len(lfs), "source_lfs_bytes": LFS_TOTAL,
        "source_lfs_index_sha256": hashlib.sha256(json.dumps(lfs, sort_keys=True, separators=(",", ":")).encode()).hexdigest(),
        "media_inventory": media,
        "complete_ordinary_windows_replay": {
            **{k: play[k] for k in ("renderer", "viewport", "stages", "exe_sha256", "pck_sha256",
                                   "saved_file_sha256", "restored_file_sha256", "restored_tank_motion_samples",
                                   "audio_driver")},
            "audio_output_unverified": not play["physical_audio_verified"],
        },
        "limits": "Hosted Windows verification uses its software or virtual graphics; no frame rate, physical GPU or classroom license claim.",
    }
    (out / "BUILD.json").write_text(json.dumps(build, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    checksums = [f"{digest(out / name)}  {name}\n" for name in sorted(RELEASE_PACKAGE - {"SHA256SUMS.txt"})]
    (out / "SHA256SUMS.txt").write_text("".join(checksums), encoding="ascii")
    all_paths = list(out.rglob("*"))
    if ({p.relative_to(out).as_posix() for p in all_paths if p.is_file()} != RELEASE_PACKAGE
            or any(p.is_symlink() or (p.is_dir() and p != out / "notices") for p in all_paths)):
        die("Unapproved private package member")
    destination.mkdir(exist_ok=False)
    target = destination / ZIP_NAME
    with zipfile.ZipFile(target, "x", compression=zipfile.ZIP_DEFLATED, compresslevel=1) as z:
        for name in sorted(RELEASE_PACKAGE):
            entry = zipfile.ZipInfo(name)
            entry.compress_type = zipfile.ZIP_DEFLATED
            with (out / name).open("rb") as src, z.open(entry, "w") as dst:
                shutil.copyfileobj(src, dst)
    with zipfile.ZipFile(target) as z:
        if len(z.namelist()) != len(RELEASE_PACKAGE) or set(z.namelist()) != RELEASE_PACKAGE or z.testzip():
            die("Final ZIP integrity or allowlist failed")
        for name in (EXE_NAME, PCK_NAME):
            with z.open(name) as f:
                expected = play["exe_sha256" if name == EXE_NAME else "pck_sha256"]
                if hashlib.file_digest(f, "sha256").hexdigest() != expected:
                    die("The ZIP does not contain the exact played game bytes")
    print(f"OWNER_ONLY_WINDOWS_PACKAGE {target.name} {target.stat().st_size} bytes SHA-256 {digest(target)}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--archives", type=Path, help="Optional offline folder with the exact two official archives")
    parser.add_argument("--empty-tank-diagnostic", type=Path, help="Optional exact RUNNER_TEMP diagnostic on a failed first empty-tank gate")
    args = parser.parse_args()
    if (sys.platform != "win32" or struct.calcsize("P") != 8 or not args.output.is_absolute()
            or args.output.exists() or Path.cwd() != ROOT):
        die("Use 64-bit Windows Python at the approved repo root with a fresh absolute output directory")
    runner_tmp = Path(os.environ.get("RUNNER_TEMP", "")).resolve()
    if not os.environ.get("RUNNER_TEMP") or not runner_tmp.is_dir() or args.output.resolve().parent != runner_tmp:
        die("Output and isolated play profiles must stay directly beneath RUNNER_TEMP")
    if args.empty_tank_diagnostic is not None and (args.empty_tank_diagnostic != runner_tmp / EMPTY_TANK_DIAGNOSTIC_NAME
                                              or os.path.lexists(args.empty_tank_diagnostic)):
        die("First empty-tank diagnostic path must be a new exact PNG under RUNNER_TEMP")
    head, snap = verify_source()
    with tempfile.TemporaryDirectory(prefix="sanbit-tested-native-", dir=runner_tmp) as path:
        work = Path(path)
        lfs, authored = copy_verified(work)
        editor, profile = install(work, args.archives)
        out = work / "game"
        out.mkdir()
        project = work / "fishing_3d"
        godot_gate(editor, profile, project, snap, out)
        media = media_inventory(out / PCK_NAME, authored)
        play = windows_play(out, work, args.empty_tank_diagnostic)
        assemble(out, args.output, head, snap, lfs, media, play)


if __name__ == "__main__":
    main()
