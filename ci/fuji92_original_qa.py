"""Non-merge Fuji #92 original-media check, only via the existing private PR job."""
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import tempfile

REPO = "coseung2/fishing-game"
REPO_ID = 1256220812
MAIN = "ecedd349f90b5a4b1fba197d825700b7bb713497"
PRODUCT = "edac2234c422b73b2b91a28cadb10fda2a01dd0b"
PRODUCT_TREE = "aed6720cfd8d7f27ebc0dcc6fe48a0b9d9f5ff07"
REVIEW_BRANCH = "qa/fuji92-original-replay-20261218"
BASE_GATE = "0aca0caeead901324c73c7f16c37c6a6ab1926e6"
TRIAL = "tests/FujiOriginalReplayTrial.gd"
ORACLE = "tests/FujiStockMapOracle.gd"
ORACLE_BLOB = "bb0661271c8a1eb40dfa1307e764f36ceb86bbf3"
ENGINE_SHA512 = "5f812028bff7aa10f88e1ca7f923ed93cdd57b95c1b3061aaa1ec1aadd1514c296daef60492dd7296d59a652183649bfc5dc6eb5f853f602153640616ddae433"
PROFILE_DIR = "fuji-id10-original-qa"
WITNESS = "witness.json"
ORDER = "catch.json.aquarium-order-v1.json"
V1 = "catch.json"
V2 = "catch.collection-v2.json"
BACKUP = V2 + ".bak"
SAVED_FILES = {V1, V2, BACKUP, ORDER, WITNESS}
HEX40 = re.compile(r"[0-9a-f]{40}")
HEX64 = re.compile(r"[0-9a-f]{64}")
MARKER = re.compile(r"(?m)^FUJI_ORIGINAL_QA (write|reopen|points-fixed) pid=(\d+) checks=(\d+) failures=0$")
QA_PATHS = ("ci/godot_web_gate.py", "ci/fuji92_original_qa.py",
            f"fishing_3d/{TRIAL}", f"fishing_3d/{ORACLE}")
_ADMISSION = object()


def stop(reason):
    raise SystemExit("FUJI QA HOLD: " + reason)


def sha(path, algorithm="sha256"):
    with path.open("rb") as file:
        return hashlib.file_digest(file, algorithm).hexdigest()


def git_hash(kind, data):
    return hashlib.sha1(f"{kind} {len(data)}\0".encode("ascii") + data,
                        usedforsecurity=False).hexdigest()


def git(repo, *args):
    return subprocess.check_output(["git", *args], cwd=repo, timeout=25,
                                   env={"PATH": os.defpath, "LANG": "C.UTF-8"})


def approved_event(env, event):
    if (env.get("GITHUB_ACTIONS") != "true" or env.get("GITHUB_EVENT_NAME") != "pull_request"
            or env.get("GITHUB_REPOSITORY") != REPO
            or env.get("GITHUB_REPOSITORY_ID") != str(REPO_ID)
            or env.get("GITHUB_RUN_ATTEMPT") != "1"):
        stop("not the isolated same-private PR job's first attempt")
    if not isinstance(event, dict):
        stop("invalid event JSON object")
    pr, repo = event.get("pull_request"), event.get("repository")
    number = event.get("number")
    if (event.get("action") != "opened" or not isinstance(pr, dict)
            or not isinstance(repo, dict) or type(number) is not int or number <= 0
            or pr.get("number") != number or pr.get("state") != "open"
            or pr.get("draft") is not True or repo.get("id") != REPO_ID
            or repo.get("full_name") != REPO or repo.get("private") is not True
            or env.get("GITHUB_REF") != f"refs/pull/{number}/merge"):
        stop("not a new same-private draft with the expected PR merge ref")
    base, head = pr.get("base"), pr.get("head")
    for branch in (base, head):
        r = branch.get("repo") if isinstance(branch, dict) else None
        if (not isinstance(r, dict) or r.get("id") != REPO_ID
                or r.get("full_name") != REPO or r.get("private") is not True):
            stop("head/base repository mismatch")
    head_sha, merge_sha = head.get("sha"), env.get("GITHUB_SHA")
    if (base.get("ref") != "main" or base.get("sha") != MAIN or head.get("ref") != REVIEW_BRANCH
            or not isinstance(head_sha, str) or not HEX40.fullmatch(head_sha)
            or head_sha in {MAIN, PRODUCT} or not isinstance(merge_sha, str)
            or not HEX40.fullmatch(merge_sha) or merge_sha in {MAIN, PRODUCT, head_sha}):
        stop("wrong pinned main, review branch, or head/merge identity")
    return head_sha, merge_sha


def read_tree(repo, tree):
    rows = {}
    for row in git(repo, "ls-tree", "-z", tree).split(b"\0")[:-1]:
        attrs, path = row.split(b"\t", 1)
        mode, typ, sha_hex = attrs.split()
        if b"/" in path or path in rows or not HEX40.fullmatch(sha_hex.decode("ascii")):
            stop("invalid or duplicate Git tree entry")
        rows[path] = (mode, typ, sha_hex.decode("ascii"))
    return rows


def tree_hash(entries):
    ordered = sorted(entries.items(), key=lambda pair: pair[0] + (b"/" if pair[1][1] == b"tree" else b""))
    payload = b"".join(mode.lstrip(b"0") + b" " + path + b"\0" + bytes.fromhex(oid)
                       for path, (mode, _, oid) in ordered)
    return git_hash("tree", payload)


def tree_entry(tree, key, typ):
    entry = tree.get(key)
    if entry is None or entry[1] != typ or entry[0] != (b"040000" if typ == b"tree" else b"100644"):
        stop("review tree missing an expected regular entry")
    return entry[2]


def project_without_qa(head_tree, lookup):
    def checked_tree(oid):
        entries = dict(lookup(oid))
        if tree_hash(entries) != oid:
            stop("could not authenticate checkout tree entries")
        return entries

    top = checked_tree(head_tree)
    ci = checked_tree(tree_entry(top, b"ci", b"tree"))
    game = checked_tree(tree_entry(top, b"fishing_3d", b"tree"))
    tests = checked_tree(tree_entry(game, b"tests", b"tree"))
    actual = {
        QA_PATHS[0]: tree_entry(ci, b"godot_web_gate.py", b"blob"),
        QA_PATHS[1]: tree_entry(ci, b"fuji92_original_qa.py", b"blob"),
        QA_PATHS[2]: tree_entry(tests, b"FujiOriginalReplayTrial.gd", b"blob"),
        QA_PATHS[3]: tree_entry(tests, b"FujiStockMapOracle.gd", b"blob"),
    }
    if actual[QA_PATHS[0]] == BASE_GATE or actual[QA_PATHS[3]] != ORACLE_BLOB:
        stop("review gate or exact independent stock oracle missing")
    ci[b"godot_web_gate.py"] = (b"100644", b"blob", BASE_GATE)
    del ci[b"fuji92_original_qa.py"]
    del tests[b"FujiOriginalReplayTrial.gd"]
    del tests[b"FujiStockMapOracle.gd"]
    top[b"ci"] = (b"040000", b"tree", tree_hash(ci))
    game[b"tests"] = (b"040000", b"tree", tree_hash(tests))
    top[b"fishing_3d"] = (b"040000", b"tree", tree_hash(game))
    if tree_hash(top) != PRODUCT_TREE:
        stop("unexpected content outside the exact four-path test overlay")
    return actual


def require_checkout(repo):
    p = os.environ.get("GITHUB_EVENT_PATH", "")
    if not p or os.environ.get("GITHUB_EVENT_NAME") != "pull_request":
        stop("review preflight requires the real pull_request event")
    try:
        with Path(p).open("rb") as file:
            payload = file.read(2_000_001)
        if len(payload) > 2_000_000:
            stop("event exceeds preflight limit")
        selected, merge = approved_event(os.environ, json.loads(payload))
        if git(repo, "rev-parse", "--verify", "HEAD").decode().strip() != merge:
            stop("actual HEAD does not equal GITHUB_SHA")
        raw = git(repo, "cat-file", "-p", merge).partition(b"\n\n")[0].splitlines()
        if [x[7:].decode("ascii") for x in raw if x.startswith(b"parent ")] != [MAIN, selected]:
            stop("actual shallow merge parents do not bind main and PR head")
        tree = [x[5:].decode("ascii") for x in raw if x.startswith(b"tree ")]
        if len(tree) != 1 or not HEX40.fullmatch(tree[0]):
            stop("invalid merge tree")
        files = project_without_qa(tree[0], lambda digest: read_tree(repo, digest))
        for name, expected in files.items():
            path = repo / name
            if path.resolve() != path or not path.is_file() or git_hash("blob", path.read_bytes()) != expected:
                stop("dirty, missing or redirected QA overlay file")
    except (OSError, UnicodeError, ValueError, TypeError, subprocess.SubprocessError):
        stop("cannot authenticate event, checkout or Git objects")
    print(f"FUJI_ORIGINAL_BOUND main={MAIN} head={selected} merge={merge} product={PRODUCT}", flush=True)
    return (_ADMISSION, files)


def plain_snapshot(user_dir):
    if not user_dir.exists():
        return {}
    if user_dir.resolve() != user_dir or not user_dir.is_dir():
        stop("disposable QA namespace is not a regular directory")
    files = {}
    for f in user_dir.iterdir():
        if f.resolve() != f or not f.is_file() or f.stat().st_size > 4_000_000:
            stop("unexpected file shape in disposable catch namespace")
        files[f.name] = sha(f)
    return files


def invoke(engine, project, home, phase, limit):
    env = {"PATH": os.defpath, "LANG": "C.UTF-8", "HOME": str(home / "home"),
           "XDG_DATA_HOME": str(home / "data"), "XDG_CONFIG_HOME": str(home / "config"),
           "XDG_CACHE_HOME": str(home / "cache"), "XDG_STATE_HOME": str(home / "state"),
           "FUJI_QA_HOME": str(home)}
    with tempfile.TemporaryFile(mode="w+b", dir=home) as out:
        child = subprocess.Popen([engine, "--headless", "--audio-driver", "Dummy", "--script", TRIAL, "--", phase],
                                 cwd=project, env=env, stdout=out, stderr=subprocess.STDOUT,
                                 start_new_session=True)
        try:
            code = child.wait(timeout=limit)
        except subprocess.TimeoutExpired:
            try:
                os.killpg(child.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            child.wait()
            stop(f"{phase} exceeded its fixed {limit}s timeout")
        if out.tell() > 2_000_000:
            stop(f"{phase} exceeded the bounded log budget")
        out.seek(0)
        log = re.sub(r"\x1b\[[0-?]*[ -/]*[@-~]", "", out.read().decode("utf-8", errors="replace"))
    markers = MARKER.findall(log)
    errors = [line for line in log.splitlines() if "ERROR:" in line or "FUJI_FAIL:" in line]
    if (code or errors or len(markers) != 1 or markers[0][:2] != (phase, str(child.pid))
            or int(markers[0][2]) < 20):
        for line in (errors[:18] + log.splitlines()[-24:]):
            print("  " + line.replace("::", ": :"))
        stop(f"{phase} lacked a clean phase/PID marker (exit {code})")
    print(MARKER.search(log).group(0), flush=True)
    return child.pid


def file_json(folder, key):
    with (folder / key).open("rb") as file:
        return json.load(file)


def witness_post_write(folder, hashes, pid):
    if set(hashes) != SAVED_FILES:
        stop("write must create only v1, v2, prior v2 backup, resident order and QA witness")
    note = file_json(folder, WITNESS)
    if not isinstance(note, dict) or note.get("pid") != pid:
        stop("unexpected write witness PID")
    wanted = {"v1_hash": V1, "v2_hash": V2, "v2_before": BACKUP, "order_hash": ORDER}
    if any(note.get(field) != hashes[name] for field, name in wanted.items()) or hashes[V2] == hashes[BACKUP]:
        stop("write witness does not match persisted journal/order bytes")
    row = note.get("row")
    legacy = file_json(folder, V1)
    if legacy != [{"id": 1, "cm": 42.0, "grams": 660, "place": "bag"}]:
        stop("ordinary v1 history did not preserve its exact synthetic bag row")
    current, prev = file_json(folder, V2), file_json(folder, BACKUP)
    if (not isinstance(row, dict) or set(row) != {"id", "species", "cm10", "grams", "place", "appearance_seed"}
            or row.get("id") != 10 or row.get("species") != "bingeo" or row.get("place") != "tank"
            or not all(type(row[k]) is int and row[k] > 0 for k in ("cm10", "grams", "appearance_seed"))
            or not isinstance(prev, dict) or not isinstance(current, dict)
            or prev.get("format") != "sanbit.collection.v2" or current.get("format") != prev.get("format")
            or prev.get("rows") != [{"id": 9, "species": "salchi", "cm10": 62, "grams": 13,
                                         "place": "bag", "appearance_seed": 5211}]
            or current.get("rows") != prev["rows"] + [row]):
        stop("new exact ID10 row or prior v2 history is incorrect")
    order = file_json(folder, ORDER)
    if (not isinstance(order, dict) or order.get("legacy") != hashes[V1]
            or order.get("extended") != hashes[V2] or order.get("order") != "2"
            or order.get("format") != "sanbit.aquarium-order.v1"):
        stop("resident order sidecar does not prove the new v2 tank event")
    return row


def run_originals(admission, work, project, engine, originals):
    if (not isinstance(admission, tuple) or admission[0] is not _ADMISSION
            or not isinstance(originals, tuple) or not all(type(x) is int and x > 0 for x in originals)
            or len(originals) != 2 or project != work / "fishing_3d" or engine.parent != work
            or sha(engine, "sha512") != ENGINE_SHA512):
        stop("original-LFS and pinned-engine preflight not satisfied")
    for relative in (TRIAL, ORACLE):
        target = project / relative
        if target.resolve() != target or git_hash("blob", target.read_bytes()) != admission[1]["fishing_3d/" + relative]:
            stop("copied QA script differs from the admitted checkout")
    print(f"FUJI_ORIGINAL_MEDIA verified_files={originals[0]} verified_bytes={originals[1]}", flush=True)
    with tempfile.TemporaryDirectory(prefix="fuji-original-qa-", dir=work) as tmp:
        root = Path(tmp)
        a, b = (root / "ordinary", root / "points")
        for home, kind in ((a, "ordinary"), (b, "points")):
            home.mkdir(mode=0o700)
            (home / ".fuji-disposable-profile").write_text(f"fuji92-original:{kind}\n", encoding="ascii")
            for directory in ("home", "data", "config", "cache", "state"):
                (home / directory).mkdir(mode=0o700)
        def namespace(home):
            return home / "data/godot/app_userdata/Evening Angler" / PROFILE_DIR
        ordinary, points = namespace(a), namespace(b)
        if plain_snapshot(ordinary) or plain_snapshot(points):
            stop("profile is not fresh")
        try:
            p1 = invoke(engine, project, a, "write", 430)
            before = plain_snapshot(ordinary)
            row = witness_post_write(ordinary, before, p1)
            p2 = invoke(engine, project, a, "reopen", 100)
            if p2 == p1 or plain_snapshot(ordinary) != before:
                stop("cold process replay changed bytes or reused the writer PID")
            p3 = invoke(engine, project, b, "points-fixed", 100)
            if p3 in (p1, p2) or plain_snapshot(points) or plain_snapshot(ordinary) != before:
                stop("native Points preview opened a save or touched the ordinary profile")
        except (OSError, UnicodeError, ValueError, TypeError, subprocess.SubprocessError):
            stop("cannot verify isolated process, witness or stored hashes")
        print(f"FUJI_ORIGINAL_PASS write_pid={p1} reopen_pid={p2} points_pid={p3} "
              f"id={row['id']} cm10={row['cm10']} grams={row['grams']} "
              f"v1={before[V1]} v2={before[V2]} order={before[ORDER]}", flush=True)
