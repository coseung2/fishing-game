"""Verify a Linux x86-64 checkout of fishing_3d. Requires Python 3.11+, Git LFS and curl."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

RELEASE = "https://github.com/godotengine/godot-builds/releases/download/4.6.1-stable"
ENGINE = "Godot_v4.6.1-stable_linux.x86_64"
TEMPLATES = "Godot_v4.6.1-stable_export_templates.tpz"
# Upstream SHA512-SUMS.txt for the standard editor and matching templates.
PINS = {
    ENGINE + ".zip": "a76fd0fe1d44a2dd6c065b6f7b434ad75f5593c07bda3d3017f8304f2d069acbcf0f39cb5d0976f0434b56e9ea852032ddbcbdb7e0ce1c75a47e1dacb6794bd7",
    TEMPLATES: "d80001711c07973b1fd3e88077ba99644e19db7c9e52627e16f38a2937879f809f94dbd8493936fb8204908bbc57a521d41173dce5208061fe4c99772490c541",
}

# Each feature and test land together. Pin merged features in REQUIRED so
# deleting both sides cannot turn a required check into a silent skip.
REQUIRED = ("journal", "audio", "profile", "notebook", "pointer", "pointer-ux", "hero",
            "decor", "navigator", "aquarium", "models", "sizes", "individuals")
FEATURES = {
    "notebook": ("Lake.gd", "BaitNotebookTrial", r"(?m)^Bait notebook: 64 checks, 0 failures$"),
    "profile": ("scripts/data/SanbitCatchProfile.gd", "SanbitCatchProfileTrial", r'(?m)^SANBIT_PROFILE_SOURCE_TRIAL \{"arm":"candidate","checks":1490,"failures":0,"trace_rows":1012,"trace_sha256":"[0-9a-f]{64}"\}$'),
    "audio": ("Lake.gd", "AudioToggleTrial", r"Audio toggle: 39 checks, 0 failures"),
    "journal": ("scripts/save/CatchJournal.gd", "CatchJournalTrial", r"Catch journal: [1-9]\d* checks, 0 failures"),
    "individuals": ("scripts/data/Individual.gd", "IndividualTrial", r"(?m)^Individuals: [1-9]\d* checks, 0 failures$"),
    "sizes": ("scripts/data/SizeClass.gd", "SizeClassTrial", r"(?m)^Size classes: [1-9]\d* checks, 0 failures$"),
    "models": ("catch/models/", "FishModelTrial", r"(?m)^Fish models: [1-9]\d* species, \d+ checks, 0 failures$"),
    "pointer": ("scripts/input/FishingPointer.gd", "PointerInputTrial", r"Fishing pointer: [1-9]\d* checks, 0 failures"),
    "hero": ("assets/HeroApproach.gd", "HeroApproachTrial", r"Hero approach: 5 round trips, 5 casts, 0 failures"),
    "pointer-ux": ("scripts/input/FishingPointer.gd", "PointerUxTrial", r"(?m)^Pointer UX: 19 checks, 0 failures$"),
    "decor": ("scripts/aquarium/AquariumDecor.gd", "AquariumDecorTrial", r"(?m)^AQUARIUM_DECOR_TRIAL local: 105 checks, 0 failures$"),
    "navigator": ("scripts/aquarium/AquariumNavigator.gd", "AquariumNavigatorTrial", r"(?m)^Aquarium navigator: 57 checks, 0 failures$"),
    "aquarium": ("assets/AquariumPresentation.gd", "AquariumFeatureTrial", r"(?m)^AQUARIUM_FEATURE_TRIAL 317 checks / 0 failures$"),
}
# Seed, then reopen in a second process. This trial only accepts its own empty profile.
DECOR_NOTICE = "tests/AquariumDecorReadOnlyTrial.gd"


def git(*args, data=None):
    return subprocess.check_output(["git", *args], input=data, timeout=60)


def copy_project(work):
    """Copy only HEAD files, excluding stale imports, untracked assets and user data."""
    print("Checking", git("rev-parse", "HEAD").decode().strip(), git("lfs", "version").decode().strip())
    files = git("ls-tree", "-rz", "--name-only", "HEAD", "--", "fishing_3d")
    attrs = git("check-attr", "--cached", "-z", "--stdin", "filter", data=files).split(b"\0")
    if attrs[-1] or len(attrs) != 3 * files.count(b"\0") + 1 or attrs[::3] != files.split(b"\0"):
        raise SystemExit("Incomplete Git attribute inventory")
    count = total = 0
    for raw, _, kind in zip(attrs[:-1:3], attrs[1::3], attrs[2::3], strict=True):
        path = Path(os.fsdecode(raw))
        if not path.is_file() or path.resolve() != Path.cwd() / path:
            raise SystemExit(f"Missing or non-regular asset: {path!r}")
        dest = work / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(path, dest)
        if kind != b"lfs" and dest.stat().st_size <= 1024:
            if dest.read_bytes().startswith(b"version https://git-lfs.github.com/spec/v1\n"):
                raise SystemExit(f"LFS pointer missing filter attribute: {path!r}")
        if kind == b"lfs":
            pointer = git("show", f"HEAD:{path}")
            match = re.fullmatch(rb"version https://git-lfs.github.com/spec/v1\noid sha256:([0-9a-f]{64})\nsize (\d+)\n", pointer)
            if not match or dest.stat().st_size != int(match[2]):
                raise SystemExit(f"Invalid LFS pointer or unhydrated asset: {path!r}")
            with dest.open("rb") as asset:
                if hashlib.file_digest(asset, "sha256").hexdigest() != match[1].decode():
                    raise SystemExit(f"LFS SHA-256 mismatch: {path!r}")
            count += 1
            total += dest.stat().st_size
    if not count:
        raise SystemExit("No project LFS assets found")
    diff = subprocess.run(["git", "diff", "--quiet", "HEAD", "--", ".gitattributes", "fishing_3d"], timeout=60)
    if diff.returncode == 1:
        raise SystemExit("Tracked changes in .gitattributes or fishing_3d; check out a clean commit before testing.")
    if diff.returncode:
        raise SystemExit(f"Unable to compare tracked project files with HEAD (git diff exit {diff.returncode}).")
    print(f"Verified {count} hydrated LFS files ({total:,} bytes)")


def install(work, archives):
    for name, expected in PINS.items():
        archive = (archives or work) / name
        if not archives:
            print(f"Fetching {name}", flush=True)
            subprocess.run([
                "curl", "-q", "-fsSL", "--proto", "=https", "--proto-redir", "=https",
                "--retry", "2", "--max-time", "480", "--retry-max-time", "540",
                "-o", archive, f"{RELEASE}/{name}",
            ], check=True, timeout=600)
        with archive.open("rb") as stream:
            if hashlib.file_digest(stream, "sha512").hexdigest() != expected:
                raise SystemExit(f"SHA-512 mismatch: {name}")
        with zipfile.ZipFile(archive) as package:
            if name == TEMPLATES:
                target = work / "data/godot/export_templates/4.6.1.stable"
                target.mkdir(parents=True, exist_ok=True)
                for filename in ("web_nothreads_release.zip", "web_nothreads_debug.zip"):
                    (target / filename).write_bytes(package.read(f"templates/{filename}"))
            else:
                (work / ENGINE).write_bytes(package.read(ENGINE))
                (work / ENGINE).chmod(0o700)


def select_checks(project, required):
    """Allow an unmerged feature to be absent, never a half-present pair."""
    unknown = set(required) - set(FEATURES) - {"pck"}
    if unknown:
        raise SystemExit(f"Unknown required features: {sorted(unknown)}")

    def included(name, source, test):
        path, suite = project / source, project / test
        if name not in required and not path.exists() and not suite.exists():
            return False
        if not (path.is_dir() if source.endswith("/") else path.is_file()):
            raise SystemExit(f"Missing {name} feature: {source} (paired with {test})")
        if not suite.is_file():
            raise SystemExit(f"Missing {name} test: {test} (paired with {source})")
        return True

    trials = {
        "Smoke": r"CATCHES 50 TANK \d+",
        "TechniqueTrial": r"caught \[50,\s*50\] mean seconds",
        "CatchTrial": r"Catch trial: 5 journal entries, 2 in tank",
    }
    for feature, (source, name, marker) in FEATURES.items():
        if included(feature, source, f"tests/{name}.gd"):
            trials[name] = marker
    inventory = included("pck", "tools/pck_inventory.py", "tools/test_pck_inventory.py")
    return trials, inventory


def verify_inventory(project, env, pck):
    def python(*args):
        result = subprocess.run(
            [sys.executable, "-I", "-B", *args], cwd=project, env=env,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace", timeout=120,
        )
        if result.returncode:
            for line in result.stdout.splitlines()[-30:]:
                print("  " + line.replace("::", ": :"))
            raise SystemExit(f"PCK check failed (exit {result.returncode})")
        return result.stdout

    tests = python("-m", "unittest", "discover", "-s", "tools", "-p", "test_pck_inventory.py")
    match = re.search(r"Ran ([1-9]\d*) tests?\b", tests)
    if not match:
        raise SystemExit("No inventory tests ran")
    # Request all entries, not merely the largest 20. A partial report fails closed.
    report = json.loads(python("tools/pck_inventory.py", pck, "--json", "--verify-payloads", "--top", "250000"))
    entries = report["largest_files"]
    if (not report["payload_md5_verified"] or not entries or len(entries) != report["files"]
            or report["pack_bytes"] != pck.stat().st_size):
        raise SystemExit("Incomplete PCK inventory or payload verification")
    if any(row["path"].startswith("res://tools/") for row in entries):
        raise SystemExit("QA tools leaked into the Web release PCK")
    missing = sum(not row["target_in_pack"] for row in report["remaps"])
    print(f"PCK: {match[1]} tests, {len(entries)} verified payloads, no tools, "
          f"{missing} absent remap targets, {len(report['remap_metadata_unparsed'])} unparsed remaps")


def verify(work, required=()):
    project = work / "fishing_3d"
    trials, inventory = select_checks(project, (*REQUIRED, *required))
    env = {"HOME": str(work), "XDG_DATA_HOME": str(work / "data"),
           "PATH": os.defpath, "LANG": "C.UTF-8"}

    def run(*args, marker=None, limit=180, env=env):
        print("Godot", *args, flush=True)
        result = subprocess.run(
            [work / ENGINE, "--headless", "--audio-driver", "Dummy", *args],
            cwd=project, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, errors="replace", timeout=limit,
        )
        log = re.sub(r"\x1b\[[\d;]*m", "", result.stdout)
        errors = [line for line in log.splitlines() if "ERROR:" in line]
        proof = re.search(marker, log) if marker else None
        if result.returncode or errors or (marker and not proof):
            for line in (errors[:25] + log.splitlines()[-30:]):
                print("  " + line.replace("::", ": :"))
            raise SystemExit(f"Godot gate failed (exit {result.returncode}, expected {marker!r})")
        if proof:
            print(proof.group())

    run("--version", marker=r"4\.6\.1\.stable\.official\.14d19694e")
    run("--import", limit=600)
    run("--quit-after", "5")  # configured main scene, not a test wrapper
    for name, marker in trials.items():
        run("--script", f"tests/{name}.gd", marker=marker)
    if not (project / DECOR_NOTICE).is_file():
        raise SystemExit(f"Missing aquarium backup notice test: {DECOR_NOTICE}")
    notice_home = work / "aquarium-read-only-qa-gate"
    for phase, checks in (("seed", 56), ("reopen", 52)):
        run("--script", DECOR_NOTICE, "--", phase, notice_home / "godot/app_userdata/Evening Angler",
            marker=rf"(?m)^AQUARIUM_DECOR_BACKUP_NOTICE {phase} pid=\d+ checks={checks} failures=0 ",
            env={**env, "XDG_DATA_HOME": str(notice_home)})

    web = work / "web"
    web.mkdir()
    run("--export-release", "Web", web / "index.html", limit=420)
    for ext, magic in (("html", b""), ("js", b""), ("pck", b"GDPC"), ("wasm", b"\0asm")):
        artifact = web / f"index.{ext}"
        with artifact.open("rb") as stream:
            if not artifact.stat().st_size or stream.read(len(magic)) != magic:
                raise SystemExit(f"Missing or invalid Web output: {artifact.name}")
        print(artifact.name, artifact.stat().st_size, "bytes")
    if "const GODOT_THREADS_ENABLED = false;" not in (web / "index.html").read_text():
        raise SystemExit("Expected a single-threaded Web export")
    if inventory:
        verify_inventory(project, env, web / "index.pck")
    print("Web export passed; nothing deployed or uploaded.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archives", type=Path, help="Reuse the two pinned release archives offline")
    parser.add_argument("--require", choices=(*FEATURES, "pck"), action="append", default=[],
                        help="Require this feature and its tests even if both are absent; repeat for more")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="fishing-gate-") as tmp:
        work = Path(tmp)
        copy_project(work)
        install(work, args.archives)
        verify(work, args.require)


if __name__ == "__main__":
    main()
