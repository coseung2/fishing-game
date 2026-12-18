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

# Private, first-opened *diagnostic* only. This QA branch must not merge.
WEATHER_MAIN = "1c45f06fb8dba207be9c374f4da474b9182dc1f4"
WEATHER_DIAGNOSTIC_TREE = "6dcedb70feaa2c3aa2d2019211ad3f02dbe3cdb0"
WEATHER_STOCK_GATE_BLOB = "0aca0caeead901324c73c7f16c37c6a6ab1926e6"
WEATHER_REPO = "coseung2/fishing-game"
WEATHER_REPO_ID = 1256220812
WEATHER_BRANCH = "qa/sanbit-weather-discrete-native-20261218"
WEATHER_TRIAL = "tests/SanbitWeatherUniformDiagnostic.gd"
WEATHER_TRIAL_BLOB = "6e7d997eb517c135ac287f2f775b497a9412cc29"
WEATHER_ENGINE_SHA512 = "5f812028bff7aa10f88e1ca7f923ed93cdd57b95c1b3061aaa1ec1aadd1514c296daef60492dd7296d59a652183649bfc5dc6eb5f853f602153640616ddae433"
WEATHER_OK = r"(?m)^SANBIT_UNIFORM_DIAGNOSTIC_OK checks=34 failures=0 fixture_gameplay_files=0$"
WEATHER_JEJU_AUDIO = {
    "fishing_3d/maps/audio/gulls.ogg": (70187, "9faabddf7e629f35777a77f3fbdeb195c70ed3b7d0aaaa20cf85afb37b3148a3"),
    "fishing_3d/maps/audio/surf.ogg": (254545, "cff7d100f793169f0289ec7a9c91e277e07dc2e75caba0f168341e50fe778b9b"),
}


def git(*args, data=None):
    return subprocess.check_output(["git", *args], input=data, timeout=60)


def weather_refuse(reason):
    raise SystemExit(f"Sanbit diagnostic not admitted: {reason}")


def weather_oid(kind, data):
    return hashlib.sha1(f"{kind} {len(data)}\0".encode() + data).hexdigest()


def weather_ls_tree(tree):
    entries = {}
    raw = git("ls-tree", "-z", tree)
    if raw and not raw.endswith(b"\0"):
        weather_refuse("invalid Git tree")
    for record in raw.split(b"\0")[:-1]:
        header, path = record.split(b"\t", 1)
        mode, kind, oid = header.split(b" ")
        if path in entries or not path or b"/" in path or not re.fullmatch(rb"[0-9a-f]{40}", oid):
            weather_refuse("invalid Git tree entry")
        entries[path] = (mode, kind, oid)
    return entries


def weather_tree_oid(entries):
    names = sorted(entries, key=lambda n: n + (b"/" if entries[n][1] == b"tree" else b""))
    raw = b"".join(entries[n][0].lstrip(b"0") + b" " + n + b"\0" + bytes.fromhex(entries[n][2].decode())
                   for n in names)
    return weather_oid("tree", raw).encode()


def weather_verify_projection(checked_tree, workspace):
    """Subtract only this gate modification and the exact extra QA trial."""
    game_dir, ci_dir, test_dir = b"fishing_3d", b"ci", b"tests"
    test_name = Path(WEATHER_TRIAL).name.encode()
    try:
        root = weather_ls_tree(checked_tree)
        ci = weather_ls_tree(root[ci_dir][2])
        game = weather_ls_tree(root[game_dir][2])
        tests = weather_ls_tree(game[test_dir][2])
        gate_mode, gate_kind, gate_current = ci[b"godot_web_gate.py"]
        test = tests.pop(test_name)
        if (gate_mode, gate_kind) != (b"100644", b"blob") or gate_current == WEATHER_STOCK_GATE_BLOB.encode():
            weather_refuse("wrong QA entry point")
        if test != (b"100644", b"blob", WEATHER_TRIAL_BLOB.encode()):
            weather_refuse("unexpected diagnostic test blob")
        for path, oid in ((workspace / "ci/godot_web_gate.py", gate_current),
                          (workspace / "fishing_3d" / WEATHER_TRIAL, test[2])):
            if (path.resolve(strict=True) != path or not path.is_file() or not 1 <= path.stat().st_size <= 64_000
                    or weather_oid("blob", path.read_bytes()).encode() != oid):
                weather_refuse("checked-out QA source differs from Git")
        ci[b"godot_web_gate.py"] = (gate_mode, gate_kind, WEATHER_STOCK_GATE_BLOB.encode())
        game[test_dir] = (*game[test_dir][:2], weather_tree_oid(tests))
        root[ci_dir] = (*root[ci_dir][:2], weather_tree_oid(ci))
        root[game_dir] = (*root[game_dir][:2], weather_tree_oid(game))
        if weather_tree_oid(root).decode() != WEATHER_DIAGNOSTIC_TREE:
            weather_refuse("unreviewed change beyond the exact diagnostic and the two QA paths")
    except (KeyError, OSError, ValueError, subprocess.CalledProcessError, subprocess.TimeoutExpired):
        weather_refuse("unable to attest the approved Git projection")


def weather_admission():
    env = os.environ
    if any(env.get(k) != v for k, v in {
        "GITHUB_ACTIONS": "true", "GITHUB_SERVER_URL": "https://github.com", "GITHUB_REPOSITORY": WEATHER_REPO,
        "GITHUB_EVENT_NAME": "pull_request", "GITHUB_RUN_ATTEMPT": "1",
        "GITHUB_ACTOR": "coseung2", "GITHUB_TRIGGERING_ACTOR": "coseung2", "GITHUB_WORKFLOW": "Godot web gate",
    }.items()):
        weather_refuse("only the owner's initial private pull-request event is supported")
    try:
        workspace = Path(env["GITHUB_WORKSPACE"])
        runner_temp = Path(env["RUNNER_TEMP"])
        event_file = Path(env["GITHUB_EVENT_PATH"])
        if (workspace != Path.cwd() or Path(__file__).resolve() != workspace / "ci/godot_web_gate.py"
                or not runner_temp.is_absolute()
                or event_file != runner_temp.resolve(strict=True) / "_github_workflow" / "event.json"
                or event_file.resolve(strict=True) != event_file or not event_file.is_file()
                or not 0 < event_file.stat().st_size <= 1_000_000):
            weather_refuse("invalid Runner checkout or event location")
        payload = json.loads(event_file.read_text(encoding="utf-8"))
        pr = payload["pull_request"]
        base, head = pr["base"], pr["head"]
        n = payload["number"]
        if (type(n) is not int or n <= 0 or pr["number"] != n or env.get("GITHUB_REF") != f"refs/pull/{n}/merge"
                or payload["action"] != "opened" or pr["state"] != "open" or pr["draft"] is not True
                or not pr["title"].startswith("[병합 금지] ")
                or payload["sender"]["login"] != "coseung2" or pr["user"]["login"] != "coseung2"
                or any(r["private"] is not True or r["full_name"] != WEATHER_REPO or r["id"] != WEATHER_REPO_ID
                       for r in (payload["repository"], base["repo"], head["repo"]))
                or base["ref"] != "main" or base["sha"] != WEATHER_MAIN or head["ref"] != WEATHER_BRANCH):
            weather_refuse("wrong draft, owner, private repository, source branch or event main")
        marker_lines = [line for line in pr["body"].splitlines() if line.lstrip().startswith("SANBIT_WEATHER_QA_APPROVED")]
        token = re.fullmatch(r"SANBIT_WEATHER_QA_APPROVED_V1 base=([0-9a-f]{40}) head=([0-9a-f]{40}) tree=([0-9a-f]{40})",
                             marker_lines[0]) if len(marker_lines) == 1 else None
        if token is None or token[1] != WEATHER_MAIN or token[2] != head["sha"]:
            weather_refuse("missing or mismatched owner approval token in the opened snapshot")
        checked_head = git("rev-parse", "HEAD").decode().strip()
        if not re.fullmatch(r"[0-9a-f]{40}", checked_head) or checked_head != env.get("GITHUB_SHA"):
            weather_refuse("Actions merge checkout mismatch")
        header = git("cat-file", "commit", "HEAD").split(b"\n\n", 1)[0].splitlines()
        tree_lines = [line[5:].decode() for line in header if line.startswith(b"tree ")]
        parents = [line[7:].decode() for line in header if line.startswith(b"parent ")]
        if tree_lines != [token[3]] or parents != [WEATHER_MAIN, token[2]]:
            weather_refuse("approved head/tree or raw shallow merge parents do not match")
        weather_verify_projection(token[3], workspace)
    except (AttributeError, KeyError, OSError, TypeError, ValueError, subprocess.CalledProcessError, subprocess.TimeoutExpired):
        weather_refuse("malformed event or unavailable checkout identity")
    print(f"Sanbit discrete diagnostic: admitted original draft #{n}, base {WEATHER_MAIN}, head {token[2]}, tree {token[3]}", flush=True)


def weather_verify_original(work):
    for path, (length, oid) in WEATHER_JEJU_AUDIO.items():
        pointer = (f"version https://git-lfs.github.com/spec/v1\noid sha256:{oid}\nsize {length}\n").encode()
        asset = work / path
        if git("show", f"HEAD:{path}") != pointer or asset.resolve() != asset or not asset.is_file() or asset.stat().st_size != length:
            weather_refuse("required Jeju original audio pointer or hydration mismatch")
        with asset.open("rb") as stream:
            if hashlib.file_digest(stream, "sha256").hexdigest() != oid:
                weather_refuse("required Jeju original audio SHA-256 mismatch")
    print("Sanbit discrete diagnostic: both exact Jeju original audio files verified", flush=True)


def weather_verify_no_game_files(work):
    # The engine may produce its own logs; no game profile file/directory may survive.
    home = work / "data/godot/app_userdata/Evening Angler"
    if home.resolve() != home:
        weather_refuse("profile directory redirected")
    if home.exists():
        if not home.is_dir():
            weather_refuse("unexpected game profile path")
        for entry in home.iterdir():
            if entry.name != "logs" or entry.is_symlink() or not entry.is_dir():
                weather_refuse("unexpected file or directory in disposable game profile")
            if any(log.is_symlink() or not log.is_file() or log.suffix != ".log" for log in entry.iterdir()):
                weather_refuse("non-engine data in disposable game profile")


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


def verify(work):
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

    with (work / ENGINE).open("rb") as binary:
        if hashlib.file_digest(binary, "sha512").hexdigest() != WEATHER_ENGINE_SHA512:
            weather_refuse("Godot 4.6.1 official executable digest mismatch")
    run("--version", marker=r"(?m)^4\.6\.1\.stable\.official\.14d19694e$")
    run("--import", limit=600)
    weather_verify_no_game_files(work)
    run("--script", WEATHER_TRIAL, marker=WEATHER_OK)
    weather_verify_no_game_files(work)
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
    args = parser.parse_args()
    weather_admission()
    with tempfile.TemporaryDirectory(prefix="fishing-gate-") as tmp:
        work = Path(tmp)
        copy_project(work)
        weather_verify_original(work)
        install(work, args.archives)
        verify(work)


if __name__ == "__main__":
    main()
