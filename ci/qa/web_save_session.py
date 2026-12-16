"""QA only: compare the exact reviewed #5 Web export with the three approved save-shell blobs."""

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import tempfile

BASE = "aeab63c730c32d9104c9046ee61636093755fa49"
PREVIOUS_QA = "c3a34a5d8bde9d2d06e3b7e3270fcc3b3852e045"
PREVIOUS_QA_TREE = "3734075282d705eafe2ef718f18cea57b13a1fa7"
REPAIR_PATHS = {
    ".github/workflows/qa-web-save-session-20261216.yml",
    "ci/qa/web_save_session.py",
}
SOURCE_PR_19 = "f4ca25553bcf9b596c52a01b3363e4d520182e6e"
BASE_PROJECT = "b6123b84a9ad563f614e01be0ae6ee4a5cbd051a"
ATTR = "051fd9ed08cab4f4fa5a9b5c4f38addae84f4f45"
LFS_COUNT = 252
PRESET = "fishing_3d/export_presets.cfg"
STOCK_PRESET = "eee876862d157352a2b1b5364bdfcffd6ede8993"
SHELL_SETTING = b'html/custom_html_shell="res://tools/SaveSession.html"\n'
OVERLAY = {
    PRESET: "758e3126be709b443dd38e5e5ff18f337c7eff2b",
    "fishing_3d/tests/SaveSessionTrial.mjs": "281001c8568550fb3d19b08ce027f9bff70c6eec",
    "fishing_3d/tools/SaveSession.html": "c545e2f73dd7b1c3c1ff5d55f5fb1569c7a1fc0a",
}
INHERITED = {
    ".github/workflows/godot-web.yml": "0c491ef201d664d9d444edd94ed5eacbf75adfd8",
    "ci/godot_web_gate.py": "bcca2a4115177a74239681ba18957cccddb7f389",
    "ci/qa/CatchSmokeRenderBudget.gd": "34d7cdad53f81c482e3636465938740193a63996",
    "ci/qa/review-snapshot.json": "ed2979d50b2e9d87dc78f782a802c9d1f72f237b",
    "ci/web_catch_smoke.mjs": "ce98039703fa849cd7a26d3665c13e414b669ece",
    "ci/web_smoke.mjs": "cb4b28321f788597d714d1a01c32f62f95af5f09",
}
QA = {
    ".github/workflows/qa-web-save-session-20261216.yml",
    "ci/qa/save-session-snapshot.json",
    "ci/qa/web_save_session.py",
    "ci/qa/web_save_session_smoke.mjs",
}
CI = Path(__file__).resolve().parent.parent
ROOT = CI.parent


def git(*args):
    return subprocess.check_output(["git", "--no-lazy-fetch", *args], cwd=ROOT, timeout=60)


def sha(spec):
    return git("rev-parse", "--verify", spec).strip().decode("ascii")


def git_blob(data):
    return hashlib.sha1(b"blob %d\0" % len(data) + data, usedforsecurity=False).hexdigest()


def file_blob(path):
    return git_blob(path.read_bytes())


def reconstruct_stock(guard):
    # The sparse promisor checkout need not contain the parent-only preset blob.
    # Reconstruct its exact bytes offline and compare the pinned Git object hash.
    if guard.count(SHELL_SETTING) != 1:
        raise SystemExit("The guard preset must contain the single approved custom shell setting")
    stock = guard.replace(SHELL_SETTING, b"", 1)
    if git_blob(stock) != STOCK_PRESET:
        raise SystemExit("The offline stock preset does not match the pinned PR #5 blob")
    return stock


def regular_checkout(name, wanted):
    file = ROOT / name
    if not file.is_file() or file.resolve() != file or file_blob(file) != wanted:
        raise SystemExit(f"Unexpected checkout bytes: {name}")
    return file


def parents(commit):
    header = git("cat-file", "-p", commit).split(b"\n\n", 1)[0]
    declared = [line.split(b" ", 1)[1].decode("ascii")
                for line in header.splitlines() if line.startswith(b"parent ")]
    present = git("rev-list", "--parents", "-n", "1", commit).decode().split()[1:]
    if declared != present:
        raise SystemExit(f"QA ancestry is incomplete in the shallow checkout: {commit}")
    return present


def require_delta(old, wanted_delta):
    raw = git("diff-tree", "-r", "--no-commit-id", "--name-status", "--no-renames", "-z", old, "HEAD").split(b"\0")
    actual_delta = set(zip((v.decode() for v in raw[:-1:2]), (v.decode() for v in raw[1:-1:2]), strict=True))
    if raw[-1] or actual_delta != wanted_delta or len(raw) != 2 * len(wanted_delta) + 1:
        raise SystemExit(f"HEAD contains changes outside the approved paths relative to {old}")


def verify_head():
    manifest_path = regular_checkout("ci/qa/save-session-snapshot.json", sha("HEAD:ci/qa/save-session-snapshot.json"))
    snap = json.loads(manifest_path.read_text(encoding="utf-8"))
    if (snap.get("schema_version") != 1 or snap.get("base_commit") != BASE
            or snap.get("base_project_tree") != BASE_PROJECT or snap.get("lfs_attributes") != ATTR
            or snap.get("approved_v2_source_pr_19") != SOURCE_PR_19
            or snap.get("lfs_objects") != LFS_COUNT or snap.get("reviewed_overlay") != OVERLAY
            or sorted(snap.get("qa_paths", [])) != sorted(QA)
            or not re.fullmatch(r"[0-9a-f]{40}", snap.get("guarded_project_tree", ""))):
        raise SystemExit("Invalid private save-session QA manifest")
    if (parents("HEAD") != [PREVIOUS_QA] or parents(PREVIOUS_QA) != [BASE]
            or sha(PREVIOUS_QA + "^{tree}") != PREVIOUS_QA_TREE):
        raise SystemExit("Expected the two-hop chain: sole parent pinned PR #20 QA, then sole parent pinned PR #5")
    if (sha(BASE + ":fishing_3d") != BASE_PROJECT or sha("HEAD:fishing_3d") != snap["guarded_project_tree"]
            or sha(BASE + ":.gitattributes") != ATTR or sha("HEAD:.gitattributes") != ATTR):
        raise SystemExit("Project tree or LFS attributes do not match the approved snapshot")
    require_delta(BASE, {("M" if name == PRESET else "A", name) for name in OVERLAY.keys() | QA})
    require_delta(PREVIOUS_QA, {("M", name) for name in REPAIR_PATHS})
    for name, want in INHERITED.items():
        if sha(BASE + ":" + name) != want or sha("HEAD:" + name) != want:
            raise SystemExit(f"Inherited PR #5 file changed: {name}")
        if name.startswith("ci/"):
            regular_checkout(name, want)
    for name, want in OVERLAY.items():
        if sha("HEAD:" + name) != want:
            raise SystemExit(f"Unexpected guarded game blob: {name}")
        regular_checkout(name, want)
    for name in QA:
        if name.startswith("ci/"):
            regular_checkout(name, sha("HEAD:" + name))
    original = json.loads((CI / "qa/review-snapshot.json").read_text(encoding="utf-8"))
    if original["project_tree"] != BASE_PROJECT or original["lfs_attributes"] != ATTR or original["lfs_objects"] != LFS_COUNT:
        raise SystemExit("Unrecognized inherited PR #5 manifest")
    for name, want in original["reviewed_blobs"].items():
        if sha(BASE + ":" + name) != want or sha("HEAD:" + name) != want:
            raise SystemExit(f"Inherited review source changed: {name}")
    if sha(BASE + ":" + PRESET) != STOCK_PRESET:
        raise SystemExit("Unrecognized stock export preset")
    stock = reconstruct_stock((ROOT / PRESET).read_bytes())
    print(f"PR #5 baseline {BASE}; exact guarded tree {snap['guarded_project_tree']}; three reviewed game blobs; two-path QA repair", flush=True)
    return stock


def inherited_gate():
    path = regular_checkout("ci/godot_web_gate.py", INHERITED["ci/godot_web_gate.py"])
    module_spec = importlib.util.spec_from_file_location("_pinned_review_gate", path)
    module = importlib.util.module_from_spec(module_spec)
    module_spec.loader.exec_module(module)
    return module


def shell_tests(project):
    node = shutil.which("node")
    if not node:
        raise SystemExit("Node.js 22+ is required")
    raw = subprocess.check_output(
        [node, "--test", "--test-reporter=tap", "tests/SaveSessionTrial.mjs"],
        cwd=project, env={"PATH": os.defpath, "LANG": "C.UTF-8"}, timeout=120, text=True,
    )
    expected = {"tests": 13, "pass": 13, "fail": 0, "skipped": 0, "todo": 0}
    if any(not re.search(rf"(?m)^# {key} {n}\s*$", raw) for key, n in expected.items()):
        raise SystemExit("Unexpected save-session shell trial counts")
    print("SaveSessionTrial: 13 checks, 0 failures (not a storage proof)", flush=True)


def browser_tabs(work):
    node = shutil.which("node")
    chrome = shutil.which("google-chrome") or shutil.which("chromium")
    if not node or not chrome:
        raise SystemExit("Same-profile check needs Node.js and Chrome/Chromium")
    qa_web = work / "web-catch-qa"
    shell_state(qa_web, guarded=True)
    delimiter = b'const SAVE_SESSION = "sanbit-reservoir:godot-userfs";'
    ordinary_code = (work / "web/index.html").read_bytes().split(delimiter, 1)[1]
    qa_code = (qa_web / "index.html").read_bytes().split(delimiter, 1)[1]
    if ordinary_code != qa_code:
        raise SystemExit("The render-budget QA export changed the approved release shell logic")
    env = {"HOME": str(work), "XDG_DATA_HOME": str(work / "data"), "PATH": os.defpath, "LANG": "C.UTF-8"}
    with subprocess.Popen(
        [node, CI / "qa/web_save_session_smoke.mjs", chrome, qa_web, work / "web-save-session-profile"],
        env=env, start_new_session=True,
    ) as proc:
        try:
            if proc.wait(timeout=420):
                raise SystemExit("Same-profile Web save-session check failed")
        except (subprocess.TimeoutExpired, KeyboardInterrupt):
            os.killpg(proc.pid, signal.SIGKILL)
            raise


def shell_state(web, guarded):
    data = (web / "index.html").read_bytes()
    if (b'const SAVE_SESSION = "sanbit-reservoir:godot-userfs";' in data) != guarded:
        raise SystemExit("Unexpected export shell")
    if guarded and (b"persistentPaths: []" not in data or b'const GODOT_THREADS_ENABLED = false;' not in data):
        raise SystemExit("Guarded release shell is missing its reviewed policy")


def compare(work, stock, gate):
    """One verified checkout copy; stock and guard builds never touch tracked files."""
    overlay = {name: (work / name).read_bytes() for name in OVERLAY}
    if any(file_blob(work / name) != want for name, want in OVERLAY.items()):
        raise SystemExit("Guarded overlay staging bytes do not match the reviewed blobs")
    (work / PRESET).write_bytes(stock)
    for name in OVERLAY.keys() - {PRESET}:
        (work / name).unlink()  # Only those two new files in the isolated test project.
    print("Stock control: genuine PR #5 preset, ordinary WebGL boot / click capture / aquarium", flush=True)
    gate.verify(work, ("web_smoke.mjs",))
    shell_state(work / "web", guarded=False)
    (work / "web").rename(work / "web-stock-control")
    (work / "web_smoke-profile").rename(work / "web-stock-profile")

    for name, data in overlay.items():
        (work / name).write_bytes(data)
    shell_tests(work / "fishing_3d")
    print("Guarded release: the same ordinary browser gate, then a separate render-budget catch + process restart", flush=True)
    gate.verify(work, ("web_smoke.mjs", "web_catch_smoke.mjs"))
    shell_state(work / "web", guarded=True)
    browser_tabs(work)
    print("SAVE_SESSION_QA_OK stock-and-guarded-release, 13 shell checks, separate render-budget catch/restart and same-profile hold-and-retry; no uploads", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archives", type=Path, help="Reuse the exact Godot release archives offline")
    args = parser.parse_args()
    stock = verify_head()
    if Path.cwd() != ROOT:
        raise SystemExit("Run from the checked-out repository root")
    gate = inherited_gate()
    with tempfile.TemporaryDirectory(prefix="fishing-save-session-qa-") as folder:
        work = Path(folder)
        gate.copy_project(work, LFS_COUNT)
        gate.install(work, args.archives)
        compare(work, stock, gate)


if __name__ == "__main__":
    main()
