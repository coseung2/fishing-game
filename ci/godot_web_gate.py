"""Verify a Linux x86-64 checkout of fishing_3d. Requires Python 3.11+, Git LFS and curl."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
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


def git(*args, data=None):
    return subprocess.check_output(["git", *args], input=data, timeout=60)


def verify_review_snapshot():
    """Pin the complete project tree, not just a few reviewed source patches."""
    manifest_file = Path(__file__).with_name("qa") / "review-snapshot.json"
    manifest = json.loads(manifest_file.read_text(encoding="utf-8"))
    sha = re.compile(r"[0-9a-f]{40}")
    heads = [manifest.get("baseline"), *manifest.get("sources", {}).values(),
             manifest.get("project_tree"), manifest.get("lfs_attributes")]
    if (manifest.get("schema_version") != 1 or set(manifest.get("sources", {})) != {"save", "pointer"}
            or any(not isinstance(value, str) or not sha.fullmatch(value) for value in heads)
            or type(manifest.get("lfs_objects")) is not int or manifest["lfs_objects"] <= 0
            or len(manifest.get("reviewed_blobs", {})) != 10):
        raise SystemExit("Invalid private review snapshot manifest")
    for name, want in (("fishing_3d", manifest["project_tree"]), (".gitattributes", manifest["lfs_attributes"]),
                       *manifest["reviewed_blobs"].items()):
        if name not in ("fishing_3d", ".gitattributes") and not re.fullmatch(r"fishing_3d/[A-Za-z0-9_./-]+", name):
            raise SystemExit("Out-of-scope snapshot path")
        if git("rev-parse", "HEAD:" + name).decode().strip() != want:
            raise SystemExit(f"Review snapshot SHA mismatch: {name}")
    print(f"Approved reviewed project tree {manifest['project_tree']}, with 10 reviewed game blobs")
    print(f"Review sources: QA {manifest['baseline']}, save {manifest['sources']['save']}, pointer {manifest['sources']['pointer']}")
    return manifest


def copy_project(work, expected_lfs):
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
    if count != expected_lfs:
        raise SystemExit(f"Expected {expected_lfs} approved LFS files, verified {count}")
    git("diff", "--quiet", "HEAD", "--", ".gitattributes", "fishing_3d")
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


def verify(work, browser_checks=()):
    project = work / "fishing_3d"
    env = {"HOME": str(work), "XDG_DATA_HOME": str(work / "data"),
           "PATH": os.defpath, "LANG": "C.UTF-8"}

    def run(*args, marker=None, limit=180, cwd=project):
        print("Godot", *args, flush=True)
        result = subprocess.run(
            [work / ENGINE, "--headless", "--audio-driver", "Dummy", *args],
            cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            text=True, errors="replace", timeout=limit,
        )
        log = re.sub(r"\x1b\[[\d;]*m", "", result.stdout)
        errors = [line for line in log.splitlines() if "ERROR:" in line]
        markers = (marker,) if isinstance(marker, str) else marker or ()
        proofs = [re.search(item, log) for item in markers]
        if result.returncode or errors or any(not proof for proof in proofs):
            for line in (errors[:25] + log.splitlines()[-30:]):
                print("  " + line.replace("::", ": :"))
            raise SystemExit(f"Godot gate failed (exit {result.returncode}, expected {marker!r})")
        for proof in proofs:
            print(proof.group())

    run("--version", marker=r"4\.6\.1\.stable\.official\.14d19694e")
    run("--import", limit=600)
    run("--quit-after", "5")  # configured main scene, not a test wrapper
    trials = {
        "Smoke": r"CATCHES 50 TANK 10",
        "TechniqueTrial": r"caught \[50,\s*50\] mean seconds",
        "CatchTrial": (
            r"Catch trial: 5 journal entries, 2 in tank",
            r"Catch recovery: newer catch preserved, confirmation cancellable, unsaved release leaves disk and tank unchanged",
        ),
        "CatchJournalTrial": r"Catch journal: 133 checks, 0 failures",
        "SpecimenTrial": r"Specimen trial: 3 rig slots, 2 profiles, 0 failures",
        "PointerInputTrial": r"Fishing pointer: 36 checks, 0 failures",
        "PointerUxTrial": r"Pointer UX: 15 checks, 0 failures",
    }
    for name, marker in trials.items():
        run("--script", f"tests/{name}.gd", marker=marker)

    node = shutil.which("node")
    if not node:
        raise SystemExit("Node.js 22+ is required for the pointer bridge and browser tests")
    bridge = subprocess.run(
        [node, "--test", "--test-reporter=tap", "tests/PointerBridgeTrial.mjs"],
        cwd=project, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        text=True, errors="replace", timeout=120,
    )
    expected = {"tests": 17, "pass": 17, "fail": 0, "skipped": 0, "todo": 0}
    if bridge.returncode or any(not re.search(rf"(?m)^# {k} {n}\s*$", bridge.stdout) for k, n in expected.items()):
        print(bridge.stdout[-5000:].replace("::", ": :"))
        raise SystemExit("Pointer bridge gate failed")
    print("Pointer bridge: 17 checks, 0 failures")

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
    print("Web export passed; nothing deployed or uploaded.", flush=True)
    for browser_check in browser_checks:
        browser_export = web
        if browser_check == "web_catch_smoke.mjs":
            qa_project = work / "qa-catch"
            shutil.copytree(project, qa_project, ignore=shutil.ignore_patterns(".godot"))
            project_config = qa_project / "project.godot"
            config = project_config.read_text()
            hook = "CatchSmokeRenderBudget"
            entry = f'{hook}="*res://{hook}.gd"'
            if hook in config or (qa_project / f"{hook}.gd").exists():
                raise SystemExit("QA render-budget autoload conflicts with project content")
            if re.search(r"(?m)^\[autoload\]\s*$", config):
                config = re.sub(r"(?m)^\[autoload\] *$", f"[autoload]\n{entry}", config, count=1)
            else:
                config = config.rstrip() + f"\n\n[autoload]\n{entry}\n"
            ordinary_release = web / "index.pck"
            with ordinary_release.open("rb") as stream:
                digest_before = hashlib.file_digest(stream, "sha256").digest()
            project_config.write_text(config)
            shutil.copyfile(Path(__file__).with_name("qa") / f"{hook}.gd", qa_project / f"{hook}.gd")
            browser_export = work / "web-catch-qa"
            browser_export.mkdir()
            print("Building separate render-budget QA export; normal release untouched.", flush=True)
            run("--import", limit=600, cwd=qa_project)
            run("--export-release", "Web", browser_export / "index.html", limit=420, cwd=qa_project)
            with ordinary_release.open("rb") as stream:
                if hashlib.file_digest(stream, "sha256").digest() != digest_before:
                    raise SystemExit("Normal release changed during disposable QA export")
        chrome = shutil.which("google-chrome") or shutil.which("chromium")
        if not chrome:
            raise SystemExit("Browser checks require Chrome or Chromium")
        print(f"Browser gate: {browser_check}", flush=True)
        profile = work / (Path(browser_check).stem + "-profile")
        with subprocess.Popen(
            [node, Path(__file__).with_name(browser_check), chrome, browser_export, profile],
            env=env, start_new_session=True,
        ) as smoke:
            try:
                if smoke.wait(timeout=780 if browser_check == "web_catch_smoke.mjs" else 360):
                    raise SystemExit(f"Browser check failed: {browser_check}")
            except (subprocess.TimeoutExpired, KeyboardInterrupt):
                os.killpg(smoke.pid, signal.SIGKILL)
                raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archives", type=Path, help="Reuse the two pinned release archives offline")
    parser.add_argument("--browser-smoke", dest="browser_checks", action="append_const", const="web_smoke.mjs",
                        help="Open the unmodified release in isolated headless Chrome; combinable with --browser-catch")
    parser.add_argument("--browser-catch", dest="browser_checks", action="append_const", const="web_catch_smoke.mjs",
                        help="Catch one fish and reopen a fresh test profile in headless Chrome")
    args = parser.parse_args()
    snapshot = verify_review_snapshot()
    with tempfile.TemporaryDirectory(prefix="fishing-gate-") as tmp:
        work = Path(tmp)
        copy_project(work, snapshot["lfs_objects"])
        install(work, args.archives)
        verify(work, args.browser_checks or ())


if __name__ == "__main__":
    main()
