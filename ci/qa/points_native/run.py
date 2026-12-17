"""Run the reviewed Points V3 native/script trials, never the browser gate."""
import argparse
import hashlib
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess
import sys
import tempfile

BASE = "5aa38250d597c3d9224f7aec343d6e0106815dfb"
ENGINE = "4.6.1.stable.official.14d19694e"
ENGINE_SHA512 = (
    "5f812028bff7aa10f88e1ca7f923ed93cdd57b95c1b3061aaa1ec1aadd1514c296"
    "daef60492dd7296d59a652183649bfc5dc6eb5f853f602153640616ddae433"
)
RUNNER = "ci/qa/points_native/run.py"
WORK = "fishing_3d"
UID_ROOT = Path("godot/app_userdata/Evening Angler")
GAME_TREE = "92991c002813bc065fa43e50e579691c1f20fc39"
JS_TRIALS = {
    "SaveSessionTrial.mjs": "0687e46a5ca32c1ab87e51a5330735eed387776e",
    "WebWalletWitnessTrial.mjs": "4a3cc04438b6fe586d0d994e6b3c0343a7501f44",
    "PointsSaveSessionTrial.mjs": "de9baf12cf5a929fa122695086b382c50b093b89",
}
LFS_POINTER = re.compile(rb"version https://git-lfs.github.com/spec/v1\noid sha256:([0-9a-f]{64})\nsize ([0-9]+)\n")
ANSI = re.compile(r"\x1b\[[0-9;]*[A-Za-z]")


def need(flag, message):
    if not flag:
        raise SystemExit(f"Points native gate: {message}")


def run(command, env, cwd, label, *, markers=(), timeout=180):
    result = subprocess.run(command, cwd=cwd, env=env, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, timeout=timeout, check=False)
    log = ANSI.sub("", result.stdout.decode("utf-8", "replace"))
    good = all(len(re.findall(rule, log, re.MULTILINE)) == 1 for rule in markers)
    if result.returncode or re.search(r"\b(?:ERROR|FATAL):", log) or not good:
        for line in log.splitlines()[-28:]:
            print(line[:400].replace("::", ": :"), file=sys.stderr)
        need(False, f"{label} failed: exit={result.returncode}, required markers={good}")
    if markers:
        print(label + ": " + "; ".join(re.search(r, log, re.MULTILINE)[0] for r in markers), flush=True)
    return log.strip()


def isolated(root, name):
    home = root / name
    env = {"PATH": "/usr/bin:/bin:/usr/local/bin", "LANG": "C.UTF-8"}
    for key, sub in (("HOME", "home"), ("TMPDIR", "tmp"), ("XDG_DATA_HOME", "data"),
                     ("XDG_CONFIG_HOME", "config"), ("XDG_CACHE_HOME", "cache"),
                     ("XDG_STATE_HOME", "state"), ("XDG_RUNTIME_DIR", "runtime")):
        directory = home / sub
        directory.mkdir(mode=0o700, parents=True)
        env[key] = str(directory)
    return env


def git_snapshot(checkout, temp, head, tree):
    env = isolated(temp, "checkout")
    env.update(GIT_CONFIG_GLOBAL="/dev/null", GIT_CONFIG_NOSYSTEM="1", GIT_OPTIONAL_LOCKS="0",
               GIT_NO_LAZY_FETCH="1", GIT_NO_REPLACE_OBJECTS="1", GIT_ALLOW_PROTOCOL="", GIT_TERMINAL_PROMPT="0",
               GIT_LFS_SKIP_SMUDGE="1", GIT_CONFIG_COUNT="2", GIT_CONFIG_KEY_0="core.fsmonitor",
               GIT_CONFIG_VALUE_0="false", GIT_CONFIG_KEY_1="core.hooksPath", GIT_CONFIG_VALUE_1="/dev/null")
    prefix = ["git", "--no-replace-objects"]

    def git(*args):
        return run([*prefix, *args], env, checkout, "Git source verification", timeout=60)

    need(Path(git("rev-parse", "--show-toplevel")) == checkout, "run from the repository root")
    short = subprocess.run([*prefix, "symbolic-ref", "--quiet", "HEAD"], cwd=checkout, env=env,
                           capture_output=True, timeout=30, check=False)
    need(short.returncode == 1 and not short.stdout and not short.stderr, "need a detached checkout")
    need(git("rev-parse", "HEAD") == head and git("rev-parse", "HEAD^{tree}") == tree,
         "checkout does not match the independently reviewed head and tree")
    git("merge-base", "--is-ancestor", BASE, head)
    need(git("rev-parse", f"HEAD:{WORK}") == GAME_TREE, "not the exact composed Points V3 game subtree")
    git("diff", "--cached", "--quiet", "HEAD", "--")
    attrs = "051fd9ed08cab4f4fa5a9b5c4f38addae84f4f45"
    need(git("rev-parse", "HEAD:.gitattributes") == attrs and
         git("hash-object", "--no-filters", "--", ".gitattributes") == attrs,
         "LFS rules changed from the reviewed base")
    need(git("hash-object", "--no-filters", "--", str(Path(__file__).resolve())) ==
         git("rev-parse", f"HEAD:{RUNNER}"), "unexpected current runner bytes")

    # Read exact tree objects and hydrated worktree bytes without Git LFS clean/smudge.
    # In a cold checkout even a Git diff through LFS clean can modify .git/config.
    project = temp / WORK
    project.mkdir()
    entries = subprocess.check_output([*prefix, "ls-tree", "-rz", GAME_TREE], cwd=checkout, env=env, timeout=60)
    count = total = 0
    for record in entries.rstrip(b"\0").split(b"\0"):
        meta, name = record.split(b"\t", 1)
        mode, kind, key = meta.decode("ascii").split()
        relative = Path(os.fsdecode(name))
        source = checkout / WORK / relative
        need(mode in ("100644", "100755") and kind == "blob" and not relative.is_absolute()
             and ".." not in relative.parts and source.is_file() and source.resolve() == source,
             "missing or non-regular path in the reviewed project")
        data = source.read_bytes()
        if hashlib.sha1(f"blob {len(data)}\0".encode() + data).hexdigest() == key:
            need(not LFS_POINTER.fullmatch(data), "unhydrated LFS pointer in the reviewed project")
        else:
            pointer = LFS_POINTER.fullmatch(subprocess.check_output(
                [*prefix, "cat-file", "blob", key], cwd=checkout, env=env, timeout=60))
            need(pointer and len(data) == int(pointer[2]) and hashlib.sha256(data).hexdigest() == pointer[1].decode(),
                 "worktree source or hydrated media bytes disagree with the reviewed tree")
            count += 1
            total += len(data)
        dest = project / relative
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)
    need((count, total) == (252, 9_777_434), "missing or mismatched original LFS inventory")
    print("Original LFS: 252 hydrated files, 9,777,434 exact bytes", flush=True)
    for name, key in JS_TRIALS.items():
        need(git("rev-parse", f"HEAD:{WORK}/tests/{name}") == key, f"wrong exact shell test: {name}")
    return project


def trials(temp, project, editor, node):
    single = isolated(temp, "solo-profile-native")
    run([editor, "--version"], single, project, "Godot version", markers=(rf"^{re.escape(ENGINE)}$",))
    run([node, "--version"], single, project, "Node version", markers=(r"^v(?:2[2-9]|[3-9]\d)\.\d+\.\d+$",))
    base = [editor, "--headless", "--audio-driver", "Dummy", "--path", str(project)]
    run([*base, "--import"], isolated(temp, "import-profile-native"), project, "Headless import", timeout=600)

    def case(name, expected, env, mode=None):
        args = ["--", mode] if mode else []
        run([*base, "--script", "tests/" + name + ".gd", *args], env, project,
            name + (f"/{mode}" if mode else ""), markers=(expected,))

    def flow(name, title, group, env_key, modes, seed=None):
        env = isolated(temp, group)
        profile = Path(env["XDG_DATA_HOME"]) / UID_ROOT
        if seed is not None:
            profile.mkdir(parents=True)
            # Take only the six known data files from this invocation's confirmed flow/reopen.
            for part in ("reservoir_demo_v1.json", "reservoir_demo_v1.json.bak",
                         "sanbit_shop_established_v1.json", "sanbit_shop_genesis_v1.json",
                         "sanbit_shop_v1-a.json", "sanbit_shop_v1-b.json"):
                source = seed / part
                need(source.is_file() and source.resolve() == source, "controller seed file missing or linked")
                shutil.copyfile(source, profile / part)
        if env_key:
            env[env_key] = str(profile)
        for mode, marker in modes:
            case(name, title.format(mode=mode, marker=marker), env, mode)
        return profile

    mode_pattern = r"{mode} pid=[1-9]\d* checks={marker} failures=0"
    flow("ShopWebGenesisTrial", "^SHOP_WEB_GENESIS_TRIAL: " + mode_pattern + r"; simulated browser observer$",
         "genesis-profile-native", "SANBIT_GENESIS_QA_ROOT", (("stage", 45), ("resume", 139), ("reopen", 7)))
    flow("ShopWebCheckpointTrial", r"^SHOP_WEB_CHECKPOINT_TRIAL: 249 checks, 0 failures "
         r"\(simulated witnesses; real isolated files\)$", "checkpoint-profile-native", "SANBIT_CHECKPOINT_QA_ROOT", ((None, 249),))
    title = "^WEB_SHOP_CONTROLLER_TRIAL: " + mode_pattern + r"; scripted browser witnesses$"
    seed = flow("WebShopControllerTrial", title, "controller-profile-flow", "SANBIT_CONTROLLER_QA_ROOT",
                (("flow", 214), ("reopen", 12)))
    for mode, count in (("foreign-temp", 19), ("denied", 17), ("catch-drift", 28), ("catch-foreign", 15),
                        ("catch-local-post", 16), ("catch-vanishes", 13), ("grant-foreign-post", 30)):
        flow("WebShopControllerTrial", title, "controller-profile-" + mode, "SANBIT_CONTROLLER_QA_ROOT",
             ((mode, count),), seed=None if mode in ("foreign-temp", "denied") else seed)
    flow("ShopLakeLedgerTrial", r'^SHOP_LAKE_LEDGER_TRIAL \["{mode}"\] {marker} checks, 0 failures$',
         "ledger", None, (("seed", 32), ("reopen", 34)))
    case("LegacyBaitTrial", r"^Legacy bait compatibility: 78 checks, 0 failures$", isolated(temp, "bait"))
    case("WebShopProtectedPortTrial", r"^WEB_SHOP_PROTECTED_PORT_TRIAL: 22 checks, 0 failures "
         r"\(native denial; origin matrix\)$", isolated(temp, "port"))
    case("StationShopTrial", r"^Station shop: 121 checks, 0 failures$", isolated(temp, "station"))
    js = ["tests/" + name for name in JS_TRIALS]
    run([node, "--test", "--test-reporter=tap", *js], isolated(temp, "node"), project, "Shell simulations",
        markers=(r"^# tests 51$", r"^# pass 51$", r"^# fail 0$"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--head", required=True, help="independently reviewed full commit ID")
    parser.add_argument("--tree", required=True, help="independently reviewed root tree ID (not a project subtree)")
    parser.add_argument("--godot", type=Path, required=True, help="absolute path to official Linux x86-64 editor")
    parser.add_argument("--node", type=Path, required=True, help="absolute path to reviewer-vetted Node 22+")
    args = parser.parse_args()
    need(sys.version_info >= (3, 11), "need Python 3.11+")
    need(sys.platform == "linux" and platform.machine() == "x86_64", "only Linux x86-64 native review")
    need(all(re.fullmatch(r"[0-9a-f]{40}", value) for value in (args.head, args.tree)), "require full Git IDs")
    need(all(path.is_absolute() and path.is_file() for path in (args.godot, args.node)), "need explicit installed tools")
    try:
        with tempfile.TemporaryDirectory(prefix="sanbit-points-native-", dir="/tmp") as work:
            temp = Path(work)
            editor = temp / "godot"
            shutil.copyfile(args.godot, editor)
            with editor.open("rb") as stream:
                need(hashlib.file_digest(stream, "sha512").hexdigest() == ENGINE_SHA512, "official editor digest mismatch")
            editor.chmod(0o700)
            project = git_snapshot(Path.cwd().resolve(), temp, args.head, args.tree)
            trials(temp, project, editor, args.node.resolve(strict=True))
    except (OSError, subprocess.SubprocessError) as exc:
        need(False, f"isolated subprocess or file check could not run ({type(exc).__name__})")
    print("NATIVE SCRIPTED WITNESSES ONLY; no browser, export, hardware, or release proof.")


if __name__ == "__main__":
    main()
