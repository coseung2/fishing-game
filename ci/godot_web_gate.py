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

# A test joins the gate by naming the output that proves it passed, on its own
# line near the top: "## CI: <regular expression>". Repeat the line to require
# several. A new test therefore never edits this file. Deleting gated tests
# cannot pass unnoticed: fewer than MIN_TRIALS fails the gate.
MIN_TRIALS = 20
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


def select_checks(project):
    """Every test that declares its proof, and the PCK check when its tool is present."""
    trials = {}
    for suite in sorted((project / "tests").glob("*.gd")):
        proof = re.findall(r"(?m)^## CI: (.+?)\s*$", suite.read_text(encoding="utf-8"))
        if proof:
            trials[suite.stem] = proof
    if len(trials) < MIN_TRIALS:
        raise SystemExit(f"Only {len(trials)} gated tests, expected at least {MIN_TRIALS}")
    tool, test = project / "tools/pck_inventory.py", project / "tools/test_pck_inventory.py"
    if tool.exists() != test.exists():
        raise SystemExit("PCK inventory tool and its test must land together")
    return trials, tool.exists()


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


def reservoir_reopen(work, run, env, markers):
    """Opt-in: run #55 once and check its two real commits after native process exit."""
    if (not work.name.startswith("fishing-gate-") or env["HOME"] != str(work)
            or env["XDG_DATA_HOME"] != str(work / "data") or (work / "data").resolve() != work / "data"):
        raise SystemExit("Reservoir restart requires the isolated gate")
    nonce = os.urandom(16).hex()
    data = work / "data" / ("qa-loop-" + nonce)
    data.mkdir(mode=0o700)  # Never reuse a profile, even if it appears empty.
    pair = data / "pair"
    pair.mkdir(mode=0o700)
    owned = pair.stat().st_ino
    fresh = {**env, "XDG_DATA_HOME": str(data)}
    cmd = ("--script", "tests/ReservoirLoopTrial.gd", "--")
    names = ("loop.json", "loop.json.bak")

    def snapshot():
        if (pair.resolve() != pair or pair.stat().st_ino != owned
                or sorted(p.name for p in pair.iterdir()) != list(names)):
            raise SystemExit("Unexpected reservoir files or directories")
        app = data / "godot/app_userdata/Evening Angler"
        engine_dirs = {"logs", "shader_cache", "vulkan"}
        if app.resolve() != app or (app.exists() and any(
                p.name not in engine_dirs or p.is_symlink() or not p.is_dir() for p in app.iterdir())):
            raise SystemExit("Unexpected file in the disposable engine user directory")
        result = []
        for name in names:
            p = pair / name
            st = p.lstat()
            if p.is_symlink() or not p.is_file() or st.st_nlink != 1 or not 0 < st.st_size <= 4096:
                raise SystemExit("Invalid reservoir journal")
            result.append((hashlib.sha256(p.read_bytes()).hexdigest(), st.st_ino, st.st_mtime_ns))
        return result

    seed = run(*cmd, "seed", nonce, marker=markers, env=fresh)
    receipt = re.findall(r"(?m)^RESERVOIR_SEED ([1-9]\d*) ([0-9a-f]{64}) ([0-9a-f]{64}) "
                         r"(res://catch/models/[a-z0-9_-]+_body\.webp)$", seed)
    if len(receipt) != 1 or seed.count("RESERVOIR_SEED ") != 1:
        raise SystemExit("Missing or duplicate reservoir receipt")
    pid, journal, backup, skin = receipt[0]
    before = snapshot()
    if journal == backup or [row[0] for row in before] != [journal, backup]:
        raise SystemExit("Seed bytes differ from the two live checkpoints")
    log = run(*cmd, "reopen", nonce, env={**fresh, "QA_LOOP_SKIN": skin,
                                         "QA_LOOP_SHA": journal, "QA_LOOP_BAK": backup})
    reopened = re.findall(r"(?m)^RESERVOIR_REOPEN ([1-9]\d*)$", log)
    if (len(reopened) != 1 or log.count("RESERVOIR_REOPEN ") != 1
            or reopened[0] == pid or snapshot() != before):
        raise SystemExit("Missing fresh process or reservoir data changed on reopen")
    print(f"Reservoir restart: pids={pid}/{reopened[0]} tank=4 bag=7 moving=1 wallet=0 "
          f"sha256={journal} backup={backup}")
    # The gate's existing temporary HOME owns this fresh profile even on failure.


def verify(work, *, restart=False):
    project = work / "fishing_3d"
    trials, inventory = select_checks(project)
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
        markers = [marker] if isinstance(marker, str) else marker or []
        missing = [m for m in markers if not re.search(m, log)]
        if result.returncode or errors or missing:
            for line in (errors[:25] + log.splitlines()[-30:]):
                print("  " + line.replace("::", ": :"))
            raise SystemExit(f"Godot gate failed (exit {result.returncode}, missing {missing!r})")
        for m in markers:
            print(re.search(m, log).group())
        return log

    run("--version", marker=r"4\.6\.1\.stable\.official\.14d19694e")
    run("--import", limit=600)
    run("--quit-after", "5")  # configured main scene, not a test wrapper
    if restart and "ReservoirLoopTrial" not in trials:
        raise SystemExit("ReservoirLoopTrial is not gated")
    for name, marker in trials.items():
        if restart and name == "ReservoirLoopTrial":
            reservoir_reopen(work, run, env, marker)
        else:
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
    parser.add_argument("--reservoir-reopen", action="store_true", help="Also verify native process restart")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="fishing-gate-") as tmp:
        work = Path(tmp)
        copy_project(work)
        install(work, args.archives)
        verify(work, restart=args.reservoir_reopen)


if __name__ == "__main__":
    main()
