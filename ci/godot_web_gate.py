"""Verify a Linux x86-64 checkout of fishing_3d. Requires Python 3.11+, Git LFS and curl."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import stat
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
WEATHER_MAIN = "3accdddcee8c659b9af96f3d89f55c5f2978bc21"
WEATHER_DIAGNOSTIC_TREE = "fe0121cf807f096879c80c888efd439606e87585"
WEATHER_STOCK_GATE_BLOB = "0aca0caeead901324c73c7f16c37c6a6ab1926e6"
WEATHER_REPO = "coseung2/fishing-game"
WEATHER_REPO_ID = 1256220812
WEATHER_BRANCH = "qa/sanbit-weather-smooth-post140-20261219"
WEATHER_TRIAL = "tests/SanbitSmoothWeatherTrial.gd"
WEATHER_TRIAL_BLOB = "5b76e824a09ec7eb02efb52699af79c8d3bb0ac7"
WEATHER_ENGINE_SHA512 = "5f812028bff7aa10f88e1ca7f923ed93cdd57b95c1b3061aaa1ec1aadd1514c296daef60492dd7296d59a652183649bfc5dc6eb5f853f602153640616ddae433"
WEATHER_OK = r"(?m)^SANBIT_SMOOTH_NATIVE_OK checks=39 failures=0 physics_hz=60 full_curves=5 fixture_gameplay_files=0$"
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
    if not re.fullmatch(r"qa/sanbit-weather-smooth-[a-z0-9-]+", WEATHER_BRANCH):
        weather_refuse("smooth native QA has no independently bound branch")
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
        marker_lines = [line for line in pr["body"].splitlines() if line.lstrip().startswith("SANBIT_WEATHER_SMOOTH_QA_APPROVED")]
        token = re.fullmatch(r"SANBIT_WEATHER_SMOOTH_QA_APPROVED_V1 base=([0-9a-f]{40}) head=([0-9a-f]{40}) tree=([0-9a-f]{40})",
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
    print(f"Sanbit smooth native QA: admitted original draft #{n}, base {WEATHER_MAIN}, head {token[2]}, tree {token[3]}", flush=True)


def weather_verify_original(work):
    for path, (length, oid) in WEATHER_JEJU_AUDIO.items():
        pointer = (f"version https://git-lfs.github.com/spec/v1\noid sha256:{oid}\nsize {length}\n").encode()
        asset = work / path
        if git("show", f"HEAD:{path}") != pointer or asset.resolve() != asset or not asset.is_file() or asset.stat().st_size != length:
            weather_refuse("required Jeju original audio pointer or hydration mismatch")
        with asset.open("rb") as stream:
            if hashlib.file_digest(stream, "sha256").hexdigest() != oid:
                weather_refuse("required Jeju original audio SHA-256 mismatch")
    print("Sanbit smooth native QA: both exact Jeju original audio files verified", flush=True)


WEATHER_XDG = {"XDG_DATA_HOME": "data", "XDG_CONFIG_HOME": "config", "XDG_CACHE_HOME": "cache",
               "XDG_STATE_HOME": "state", "XDG_RUNTIME_DIR": "runtime", "TMPDIR": "tmp"}
WEATHER_PROJECT_INPUTS = ("project.godot", "Lake.tscn", "Lake.gd", "Reservoir.gd", "Angling.gd",
                          "maps/MapBase.gd", "maps/MapCatalog.gd", "maps/JejuRocks.gd", WEATHER_TRIAL)
WEATHER_GAME_DIR = "Evening Angler"


def weather_inode(path, *, directory):
    """Canonical, owned and ordinary, never a symlink or hard-linked file."""
    try:
        meta = path.lstat()
        mode_ok = stat.S_ISDIR(meta.st_mode) if directory else stat.S_ISREG(meta.st_mode) and meta.st_nlink == 1
        if mode_ok and meta.st_uid == os.geteuid() and path.resolve(strict=True) == path:
            return (meta.st_dev, meta.st_ino)
    except (OSError, RuntimeError):
        pass
    weather_refuse("phase path is absent, aliased, unowned or not the expected type")


def weather_phase_begin(home):
    root_id = weather_inode(home, directory=True)
    if any(home.iterdir()):
        weather_refuse("phase HOME was not newly empty")
    paths = {}
    env = {"HOME": str(home), "PATH": os.defpath, "LANG": "C.UTF-8"}
    for variable, name in WEATHER_XDG.items():
        path = home / name
        path.mkdir(mode=0o700)
        paths[name] = weather_inode(path, directory=True)
        env[variable] = str(path)
    if len(set(paths.values()) | {root_id}) != len(paths) + 1:
        weather_refuse("phase directories share an identity")
    return root_id, paths, env


def weather_profile_entry(stage, relative, kind, provenance):
    # Exact safe portions remain readable; shell/Actions controls and unsafe
    # filename bytes are escaped. No file contents or absolute paths.
    sanitized = "".join(chr(b) if chr(b) in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789._ /-"
                        else f"%{b:02X}" for b in os.fsencode(relative))[:240]
    print("Sanbit profile " + json.dumps({"phase": stage, "path": sanitized, "type": kind,
           "provenance": provenance}, ensure_ascii=True, separators=(",", ":")), flush=True)


def weather_entry_kind(mode):
    return ("symlink" if stat.S_ISLNK(mode) else "directory" if stat.S_ISDIR(mode)
            else "file" if stat.S_ISREG(mode) else "fifo" if stat.S_ISFIFO(mode)
            else "socket" if stat.S_ISSOCK(mode) else "special")


def weather_profile(home, phase, **policy):
    try:
        return weather_profile_walk(home, phase, **policy)
    except OSError:
        weather_refuse("unable to inventory canonical disposable profile")


def weather_empty_editor_objectdb(home, path, observed, phase_ids):
    """One pinned-editor directory; no snapshot payloads or aliases."""
    expected = (observed.st_dev, observed.st_ino)
    if expected in phase_ids or weather_inode(path, directory=True) != expected:
        return "aliased-editor-objectdb-directory"

    def mount_id(fd):
        # This gate is Linux-only. st_dev alone does not detect bind mounts.
        with Path(f"/proc/self/fdinfo/{fd}").open("rb") as info:
            match = re.search(rb"(?m)^mnt_id:[ \t]+([0-9]+)$", info.read(2048))
        return match[1] if match else None

    flags = os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW
    home_fd = os.open(home, flags)
    try:
        leaf_fd = os.open(path, flags)
        try:
            opened = os.fstat(leaf_fd)
            home_mount = mount_id(home_fd)
            if ((opened.st_dev, opened.st_ino) != expected or opened.st_uid != os.geteuid()
                    or home_mount is None or mount_id(leaf_fd) != home_mount):
                return "aliased-editor-objectdb-directory"
            with os.scandir(leaf_fd) as children:
                if next(children, None) is not None:
                    return "nonempty-editor-objectdb-directory"
            return "empty-editor-objectdb-directory"
        finally:
            os.close(leaf_fd)
    finally:
        os.close(home_fd)


def weather_profile_walk(home, phase, *, pristine=False, scenario=False, moved_project=None):
    root_id, seeds, _ = phase
    if weather_inode(home, directory=True) != root_id:
        weather_refuse("phase HOME identity changed")
    stage = ("scenario-" if scenario else "import-") + ("before" if pristine else "after")
    allowed_home = set(seeds)
    if moved_project is not None:
        allowed_home.add("fishing_3d")
        if weather_inode(home / "fishing_3d", directory=True) != moved_project:
            weather_refuse("the scenario no longer owns the reviewed project directory")
    bad = False
    unfamiliar = [p for p in home.iterdir() if p.name not in allowed_home]
    if unfamiliar:
        for p in sorted(unfamiliar)[:64]:
            weather_profile_entry(stage, p.name, weather_entry_kind(p.lstat().st_mode), "unapproved-home-entry")
        if len(unfamiliar) > 64:
            weather_refuse("phase HOME audit entry bound exceeded")
        bad = True

    user = "data/godot/app_userdata/" + WEATHER_GAME_DIR
    objectdb_leaf = user + "/objectdb_snapshots"
    # Godot 4.6.1 OS::ensure_user_data_dir(): only these user-dir ancestors.
    permitted = {p: ("directory", "engine-userdata-path") for p in
                 ("data/godot", "data/godot/app_userdata", user)} if not pristine else {}
    if not pristine and not scenario:
        # Exact EditorPaths directories and EditorSettings/EditorHelp leaves
        # from official 4.6.1. Only the editor may create these in its own HOME.
        permitted.update({p: ("directory", "editor-path") for p in (
            "data/godot/export_templates", "config/godot", "cache/godot",
            "config/godot/text_editor_themes", "config/godot/script_templates", "config/godot/feature_profiles"
        )})
        permitted["config/godot/editor_settings-4.6.tres"] = ("file", "editor-settings")
        permitted["cache/godot/editor_doc_cache-4.6.res"] = ("file", "editor-doc-cache")
        # Godot 4.6.1 editor ObjectDBProfilerPanel eagerly enumerates its
        # user:// snapshot directory. Permit only the exact empty container.
        permitted[objectdb_leaf] = ("directory", "empty-editor-objectdb-directory")
    if not pristine and scenario:
        # One runtime and a pristine HOME: no backups or arbitrary .log names.
        permitted[user + "/logs"] = ("directory", "engine-logger-directory")
        permitted[user + "/logs/godot.log"] = ("file", "engine-current-log")

    entries = {}
    todo = []
    for name, expected in sorted(seeds.items()):
        path = home / name
        if weather_inode(path, directory=True) != expected:
            weather_profile_entry(stage, name, "directory", "xdg-identity-changed")
            weather_refuse("phase directory identity changed")
        todo.append((path, name + "/", 0))

    while todo:
        directory, prefix, depth = todo.pop()
        with os.scandir(directory) as scanned:
            # Never follow a link or scan across a mount/device. No logs or
            # file payloads are printed. Read only a bounded header for the two
            # explicitly named importer-written resource files.
            children = []
            for item in scanned:
                if len(entries) + len(children) >= 128:
                    weather_profile_entry(stage, prefix, "directory", "entry-limit")
                    weather_refuse("phase profile audit entry bound exceeded")
                children.append(item)
        for item in sorted(children, key=lambda t: t.name):
            relative = prefix + item.name
            meta = item.stat(follow_symlinks=False)
            kind = weather_entry_kind(meta.st_mode)
            approval = permitted.get(relative)
            safe = meta.st_uid == os.geteuid() and meta.st_dev == root_id[0]
            if kind == "symlink" or not safe or (kind == "file" and meta.st_nlink != 1):
                verdict = "unowned-or-aliased"
                approval = None
            elif relative == user + "/.recovery_mode_lock":
                # 4.6.1 main.cpp removes this lock on successful import.
                verdict = "orphaned-editor-lock"
            elif approval is not None and approval[0] == kind:
                verdict = approval[1]
                if verdict in ("editor-settings", "editor-doc-cache"):
                    head = b'[gd_resource type="EditorSettings" ' if verdict == "editor-settings" else b"RSCC"
                    cap = 4 * 1024**2 if verdict == "editor-settings" else 128 * 1024**2
                    if not len(head) < meta.st_size <= cap:
                        verdict = "invalid-editor-file"
                    else:
                        with (directory / item.name).open("rb") as f:
                            if f.read(len(head)) != head:
                                verdict = "invalid-editor-file"
                elif verdict == "empty-editor-objectdb-directory":
                    verdict = weather_empty_editor_objectdb(home, Path(item.path), meta, {root_id, *seeds.values()})
                elif verdict == "engine-current-log" and meta.st_size > 16 * 1024**2:
                    verdict = "engine-log-size-out-of-bound"
            else:
                verdict = "unapproved-profile-entry"
            if approval != (kind, verdict):
                bad = True
            entries[relative] = verdict
            weather_profile_entry(stage, relative, kind, verdict)
            if kind == "directory" and safe:
                if depth >= 8:
                    weather_refuse("phase profile audit nesting limit exceeded")
                todo.append((Path(item.path), relative + "/", depth + 1))

    if entries.get(user + "/logs") == "engine-logger-directory" and \
            entries.get(user + "/logs/godot.log") != "engine-current-log":
        weather_profile_entry(stage, user + "/logs", "directory", "orphaned-log-directory")
        bad = True
    if bad:
        weather_refuse("unexpected disposable profile artifact; see relative profile audit")
    if not entries:
        weather_profile_entry(stage, ".", "directory", "empty-private-profile")


def weather_project_inputs(project):
    ids = [weather_inode(project, directory=True)]
    for name in WEATHER_PROJECT_INPUTS:
        file = project / name
        identity = weather_inode(file, directory=False)
        with file.open("rb") as stream:
            ids.append((identity, hashlib.file_digest(stream, "sha256").hexdigest()))
    if len({x[0] for x in ids[1:]}) != len(ids) - 1:
        weather_refuse("source witness contains aliases")
    return ids


def weather_cache_ids(project):
    return tuple(weather_inode(project / p, directory=True) for p in (".godot", ".godot/imported"))


def weather_audited(run, audit):
    try:
        proof = run()
    except (OSError, subprocess.TimeoutExpired, SystemExit):
        try:
            audit()
        except (OSError, SystemExit) as error:
            print("Sanbit profile secondary audit failure: " + type(error).__name__
                  + (f" ({error})" if isinstance(error, SystemExit) else ""), flush=True)
        raise
    audit()
    return proof


def weather_native_phases(work, project, run):
    source = weather_project_inputs(project)
    engine = work / ENGINE
    engine_id = weather_inode(engine, directory=False)
    with engine.open("rb") as binary:
        if hashlib.file_digest(binary, "sha512").hexdigest() != WEATHER_ENGINE_SHA512:
            weather_refuse("Godot 4.6.1 official executable digest mismatch")

    with tempfile.TemporaryDirectory(prefix="weather-import-", dir=work) as name:
        importer = Path(name)
        stage = weather_phase_begin(importer)
        weather_profile(importer, stage, pristine=True)
        def import_project():
            run("--version", marker=r"(?m)^4\.6\.1\.stable\.official\.14d19694e$", env=stage[2])
            run("--import", limit=600, env=stage[2])

        weather_audited(import_project,
                        lambda: weather_profile(importer, stage))
        if weather_project_inputs(project) != source or weather_inode(engine, directory=False) != engine_id:
            weather_refuse("import changed guarded project inputs or executable")
        cache = weather_cache_ids(project)

    # Do not create a runtime HOME until the importer has exited, been audited,
    # and been removed. Transfer only the very same project on the same device.
    if os.path.lexists(importer):
        weather_refuse("importer HOME survived cleanup")
    with tempfile.TemporaryDirectory(prefix="weather-scenario-", dir=work) as name:
        scenario = Path(name)
        stage = weather_phase_begin(scenario)
        if scenario == importer or stage[0][0] != source[0][0]:
            weather_refuse("scenario HOME aliases importer or is on a different device")
        weather_profile(scenario, stage, pristine=True, scenario=True)
        relocated = scenario / project.name
        if os.path.lexists(relocated):
            weather_refuse("scenario project destination was not empty")
        project.rename(relocated)
        try:
            if (os.path.lexists(project) or weather_project_inputs(relocated) != source
                    or weather_cache_ids(relocated) != cache
                    or weather_inode(engine, directory=False) != engine_id):
                weather_refuse("same project, cache and binary did not reach fresh HOME")
            weather_verify_original(scenario)
            with engine.open("rb") as binary:
                if hashlib.file_digest(binary, "sha512").hexdigest() != WEATHER_ENGINE_SHA512:
                    weather_refuse("Godot executable changed after import")
            proof = weather_audited(
                lambda: run("--script", WEATHER_TRIAL, marker=WEATHER_OK, env=stage[2], cwd=relocated, echo_marker=False),
                lambda: weather_profile(scenario, stage, scenario=True, moved_project=source[0]))
        finally:
            if os.path.lexists(project) or weather_inode(relocated, directory=True) != source[0]:
                weather_refuse("refusing to restore an aliased, missing or replaced project directory")
            relocated.rename(project)

    if weather_project_inputs(project) != source or weather_cache_ids(project) != cache:
        weather_refuse("guarded project inputs or imported directory identity changed during native scenario")
    print(*proof, sep="\n", flush=True)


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

    def run(*args, marker=None, limit=180, env=env, cwd=project, echo_marker=True):
        print("Godot", *args, flush=True)
        result = subprocess.run(
            [work / ENGINE, "--headless", "--audio-driver", "Dummy", *args],
            cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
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
        proof = [re.search(m, log).group() for m in markers]
        if echo_marker:
            for line in proof:
                print(line)
        return proof

    weather_native_phases(work, project, run)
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
