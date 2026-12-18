"""Narrow native order/restart gate for the synced fishing-game #90.
For the isolated, non-merge Windows QA PR only. No deployments, account
tokens, PCKs, models, or real save files.
Place OrderReplaceTrial.gd alongside this script. Python 3.11+.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import ssl
import subprocess
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
import zipfile


REFERENCE = "569fb0b3ba5205bb3c13259b457dc80d1c605e33"
MAIN = "3eeb0c8a44e6e955c95ce3dd8c5f7f1b9cc7d53e"
REVIEWED = "515687ef0bed0b074fe149d219c8816e8485da04"
ORDER_TRIAL = "AquariumResidentOrderTrial.gd"
ORDER_TRIAL_BLOB = "6d582d8743c4fc64adb6b0ac9512001d150cbb9e"
PROJECT = "Sanbit Aquarium Native Rename Fixture"
USER_DIR = "sanbit-aquarium-order-replace-qa"
VERSION = "4.6.1.stable.official.14d19694e"
MARKER = "AQUARIUM_NATIVE_RENAME "
REPOSITORY = "coseung2/fishing-game"
BASE_REF = "fix/aquarium-resident-reopen-order"
HEAD_REF = "qa/aquarium-resident-reopen-order-windows-3eeb0c8"
QA_DIR = "ci/qa/aquarium_native_rename_current"
WORKFLOW = ".github/workflows/aquarium-resident-order-windows-current-qa.yml"
QA_FILES = {WORKFLOW, f"{QA_DIR}/verify_order_replace.py", f"{QA_DIR}/OrderReplaceTrial.gd", f"{QA_DIR}/{ORDER_TRIAL}"}
PRODUCT_PINS = {
    "fishing_3d/Lake.gd": "db5a0a6a747a716a44d74acdbc6428bd4597b627",
    "fishing_3d/catalog.json": "f92a90c6c697a0d6a14a23130be02f606777cbdf",
    "fishing_3d/scripts/aquarium/AquariumResidentOrder.gd": "119faf3c41b27ce7dbf37e3cf9c72adae4f2f318",
    "fishing_3d/scripts/aquarium/AquariumResidentOrder.gd.uid": "9a2b77ba1eb5e7596a9004f41139f4d02737e0b7",
    "fishing_3d/scripts/save/CatchJournal.gd": "f5bf50ae9db16f3bb4657a195582871cb2dc6a34",
    "fishing_3d/scripts/save/CatchReceiptShape.gd": "dd46181281510d969b7bd86ebeccafd644f13d6c",
    "fishing_3d/scripts/save/ExtendedCollectionCodec.gd": "04a59ec97f7137c4d4fa413893780e736ea93d23",
    "fishing_3d/scripts/save/ExtendedCollectionStore.gd": "70221ad91af14da9af028364f6ab28e8ad4167b5",
    "fishing_3d/tests/AquariumFeatureTrial.gd": "e1923b61ca30644fe3e2617b787e5c205090bd4b"
}
WIN = "Godot_v4.6.1-stable_win64"
LINUX = "Godot_v4.6.1-stable_linux.x86_64"
WIN_SHA256 = "088da0457e2d1f7f8a45e6d4605a42b756ea33b9ccd75059bdbc01bb31c2b40d"
LINUX_SHA256 = "cecd0cb6b55e931318a9d7237dc4197d69ea914966787a454808523626e2789f"
WIN_URL = "https://github.com/godotengine/godot-builds/releases/download/4.6.1-stable/Godot_v4.6.1-stable_win64.exe.zip"
WIN_SIZE = 79805408
ASSET_HOST = "release-assets.githubusercontent.com"
SOURCE_NAMES = (
    "source-v1.json",
    "source-v1.json.bak",
    "source-v1.collection-v2.json",
    "source-v1.collection-v2.json.bak",
)
SIDE_NAME = "source-v1.json.aquarium-order-v1.json"


def require(ok: bool, note: str) -> None:
    if not ok:
        raise SystemExit(note)


def sha(path: Path) -> str:
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()


def hosted_event() -> str:
    require(
        os.getenv("GITHUB_ACTIONS") == "true"
        and os.getenv("GITHUB_EVENT_NAME") == "pull_request"
        and os.getenv("GITHUB_REPOSITORY") == REPOSITORY
        and os.getenv("RUNNER_OS") == "Windows"
        and os.getenv("RUNNER_ARCH") == "X64"
        and os.getenv("RUNNER_ENVIRONMENT") == "github-hosted",
        "Network fetch is restricted to the designated GitHub-hosted Windows QA PR",
    )
    name = os.environ.get("GITHUB_EVENT_PATH", "")
    require(bool(name), "Read-only Actions event descriptor required")
    event_path = Path(name)
    require(event_path.is_file() and 1 <= event_path.stat().st_size <= 2 * 1024 * 1024,
            "Missing or oversized Actions event")
    event = json.loads(event_path.read_text(encoding="utf-8"))
    pr = event["pull_request"]
    base = pr["base"]
    head = pr["head"]
    require(event["action"] in {"opened", "reopened", "synchronize"}
            and base["ref"] == BASE_REF and base["sha"] == REFERENCE
            and head["ref"] == HEAD_REF and pr.get("draft") is True
            and event["repository"]["full_name"] == REPOSITORY
            and base["repo"]["full_name"] == REPOSITORY and head["repo"]["full_name"] == REPOSITORY
            and isinstance(head["sha"], str) and re.fullmatch(r"[0-9a-f]{40}", head["sha"]) is not None,
            "This is not the same-repo, pinned, draft-only current #90 QA child")
    return head["sha"]


def verified_child(git, head: str, *, parent: str = REFERENCE) -> None:
    actual = git("rev-parse", "--verify", "HEAD").decode("ascii").strip()
    lineage = git("rev-list", "--parents", "-n", "1", "HEAD").decode("ascii").split()
    require(actual == head and lineage == [head, parent], "QA HEAD must have exactly the pinned current #90 parent")
    delta = git("diff-tree", "--no-commit-id", "--no-renames", "--name-status", "-z",
                "-r", parent, head).split(b"\0")
    fields = [entry for path in sorted(QA_FILES) for entry in (b"A", path.encode("ascii"))]
    require(delta[-1:] == [b""] and len(delta) == len(fields) + 1
            and sorted(zip(delta[0:-1:2], delta[1:-1:2])) == sorted(zip(fields[::2], fields[1::2])),
            "QA child must add only the four reviewed QA paths")
    for path in QA_FILES:
        entry = git("ls-tree", "-z", head, "--", path)
        require(entry.startswith(b"100644 blob ") and entry.endswith(b"\t" + path.encode("ascii") + b"\0"),
                f"Not a plain test file: {path}")


def git_object(root: Path, *args: str) -> bytes:
    return subprocess.check_output(["git", "-C", str(root), "--no-replace-objects",
                                    "-c", "protocol.allow=never", *args], timeout=20,
                                   env={**os.environ, "GIT_TERMINAL_PROMPT": "0", "GIT_NO_LAZY_FETCH": "1"})


def blob_id(data: bytes) -> str:
    return hashlib.sha1(f"blob {len(data)}\0".encode("ascii") + data).hexdigest()


def verified_source(root: Path, project: Path, *, exact_checkout: bool, workflow_head: str | None = None) -> None:
    def git(*args: str) -> bytes:
        return git_object(root, *args)

    if workflow_head is not None:
        verified_child(git, workflow_head)
    elif exact_checkout:
        require(git("rev-parse", "--verify", "HEAD").decode("ascii").strip() == REFERENCE,
                "Windows evidence must run against an exact current #90 source checkout")
    if exact_checkout:
        raw = git("cat-file", "commit", REFERENCE).split(b"\n\n", 1)[0].splitlines()
        ancestry = [l.removeprefix(b"parent ").decode("ascii") for l in raw if l.startswith(b"parent ")]
        require(ancestry == [REVIEWED, MAIN], "Candidate does not preserve exact reviewed #90 and current main parents")
    for rel, expected in PRODUCT_PINS.items():
        if exact_checkout:
            observed = git("rev-parse", "--verify", f"{REFERENCE}:{rel}").decode().strip()
            require(observed == expected, f"Source object drift: {rel}")
            # Read object bytes, not Git-for-Windows checkout newline conversions.
            data = git("cat-file", "blob", observed)
        else:
            path = root / rel
            require(path.is_file() and path.resolve() == path, f"Missing/nonregular pinned file: {rel}")
            data = path.read_bytes()
        git_sha = blob_id(data)
        require(git_sha == expected, f"Source drift vs exact {REFERENCE[:8]}: {rel}")
        # No scene, full-game initialization, media or export dependencies.
        if rel.endswith(("/Lake.gd", "/AquariumFeatureTrial.gd")):
            continue
        dest = project / Path(rel).relative_to("fishing_3d")
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(data)


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None  # Check each Location before allowing any second request.


def release_target(url: str) -> bool:
    try:
        p = urllib.parse.urlsplit(url)
    except ValueError:
        return False
    return (p.scheme == "https" and p.netloc == ASSET_HOST and p.path.startswith("/")
            and not p.fragment and not any(ord(c) <= 32 for c in url))


def fetch_windows_archive(target: Path, *, opener=None) -> None:
    # No cookies, credentials, proxies or other download URLs. This optionally
    # follows the first-party GitHub Releases host after checking it explicitly.
    if opener is None:
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}),
                                            urllib.request.HTTPSHandler(context=ssl.create_default_context()),
                                            NoRedirect())
    url = WIN_URL
    deadline = time.monotonic() + 160
    for attempt in range(2):
        req = urllib.request.Request(url, headers={"Accept-Encoding": "identity"})
        try:
            response = opener.open(req, timeout=25)
        except urllib.error.HTTPError as error:
            with error:
                redirects = error.headers.get_all("Location", [])
                require(attempt == 0 and error.code in (301, 302, 303, 307, 308)
                        and len(redirects) == 1 and release_target(redirects[0]),
                        "Official Windows ZIP response or redirect was not allowed")
                url = redirects[0]
            continue
        except (OSError, urllib.error.URLError):
            raise SystemExit("Could not reach the official Windows ZIP host") from None
        with response, target.open("xb") as file:
            require(response.status == 200, "Windows ZIP download did not return HTTP 200")
            size_header = response.headers.get("Content-Length")
            require(size_header is None or size_header == str(WIN_SIZE), "Wrong official Windows ZIP length")
            digest = hashlib.sha256()
            size = 0
            while True:
                require(time.monotonic() < deadline, "Official Windows ZIP download took too long")
                chunk = response.read(1024 * 1024)
                if not chunk:
                    break
                size += len(chunk)
                require(size <= WIN_SIZE, "Oversized Windows ZIP")
                digest.update(chunk)
                file.write(chunk)
            require(size == WIN_SIZE and digest.hexdigest() == WIN_SHA256, "Official Windows ZIP SHA-256 or length mismatch")
        return
    raise SystemExit("Official Windows ZIP redirect limit exceeded")


def engine(archive: Path, temp: Path, linux: bool) -> Path:
    expected = LINUX_SHA256 if linux else WIN_SHA256
    names = [LINUX] if linux else [f"{WIN}.exe", f"{WIN}_console.exe"]
    require(archive.is_file() and sha(archive) == expected, "Official 4.6.1 archive digest mismatch")
    with zipfile.ZipFile(archive) as pack:
        for name in names:
            # Only the two fixed Windows executable names (one on Linux) are materialized.
            matches = [f for f in pack.infolist() if not f.is_dir() and Path(f.filename).name == name]
            require(len(matches) == 1, f"Missing/ambiguous official engine {name}")
            with pack.open(matches[0]) as stream, (temp / name).open("xb") as dest:
                shutil.copyfileobj(stream, dest)
            if linux:
                (temp / name).chmod(0o700)
    return temp / names[-1]


def run(exe: Path, project: Path, env: dict[str, str], *args: str) -> str:
    result = subprocess.run([str(exe), *args], cwd=project, env=env, text=True, encoding="utf-8",
                            errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            timeout=60, check=False)
    out = result.stdout
    print(out.rstrip(), flush=True)
    require(result.returncode == 0 and not re.search(r"(?m)^.*(?:SCRIPT ERROR|ERROR:|WARNING:)", out),
            f"Exact native process failed, exit {result.returncode}")
    return out


def snapshot(folder: Path) -> tuple[bytes, ...]:
    files = [folder / n for n in (*SOURCE_NAMES, SIDE_NAME)]
    require(all(p.is_file() and p.resolve() == p for p in files), "Expected fixture files missing")
    require({p.name for p in folder.iterdir()} == {*SOURCE_NAMES, SIDE_NAME}, "Unexpected fixture artifacts")
    return tuple(p.read_bytes() for p in files)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, required=True, help="Repository root with exact #91 source bytes")
    origin = parser.add_mutually_exclusive_group(required=True)
    origin.add_argument("--archive", type=Path, help="Previously downloaded official archive")
    origin.add_argument("--fetch-official-windows", action="store_true", help="Designated non-merge GitHub-hosted Windows QA only")
    parser.add_argument("--linux-dry-run", action="store_true", help="Check harness only; does not provide Windows evidence")
    a = parser.parse_args()
    system = "Linux" if a.linux_dry_run else "Windows"
    require(platform.system() == system and platform.machine().lower() in {"x86_64", "amd64"},
            f"Expected {system} x64")
    require(not (a.linux_dry_run and a.fetch_official_windows), "Linux dry-run is offline only")
    head = hosted_event() if a.fetch_official_windows else None
    cloud_temp = os.getenv("RUNNER_TEMP") if a.fetch_official_windows else None
    if a.fetch_official_windows:
        require(bool(cloud_temp) and Path(cloud_temp).is_dir(), "Hosted runner temporary directory is missing")
    with tempfile.TemporaryDirectory(prefix="sanbit-aquarium-rename-", dir=cloud_temp) as folder:
        tmp = Path(folder).resolve()
        base = tmp / "appdata"
        profile = base / USER_DIR
        local = tmp / "localappdata"
        project = tmp / "harness"
        for path in (base, local, project):
            path.mkdir()
        verified_source(a.source.resolve(), project, exact_checkout=not a.linux_dry_run, workflow_head=head)
        (project / "project.godot").write_text(
            f'config_version=5\n[application]\nconfig/name="{PROJECT}"\n'
            f'config/use_custom_user_dir=true\nconfig/custom_user_dir_name="{USER_DIR}"\n',
            encoding="utf-8",
        )
        shutil.copyfile(Path(__file__).with_name("OrderReplaceTrial.gd"), project / "OrderReplaceTrial.gd")
        trial = (Path(__file__).with_name(ORDER_TRIAL).read_bytes() if head is None
                 else git_object(a.source.resolve(), "cat-file", "blob", f"{head}:{QA_DIR}/{ORDER_TRIAL}"))
        require(blob_id(trial) == ORDER_TRIAL_BLOB, "The reviewed 112-check order trial bytes have changed")
        (project / ORDER_TRIAL).write_bytes(trial)
        if not a.linux_dry_run:
            print(f"AQUARIUM_CURRENT_SOURCE product={REFERENCE} main={MAIN} reviewed={REVIEWED}")
        release = a.archive.resolve() if a.archive is not None else tmp / (WIN + ".exe.zip")
        if a.fetch_official_windows:
            fetch_windows_archive(release)
        exe = engine(release, tmp, a.linux_dry_run)
        # Do not pass checkout tokens/credentials or the host user's data path.
        env = {k: os.environ[k] for k in ("SYSTEMROOT", "WINDIR", "COMSPEC", "PATH") if k in os.environ}
        env.update(APPDATA=str(base), LOCALAPPDATA=str(local), USERPROFILE=str(tmp), HOME=str(tmp),
                   TMP=str(tmp), TEMP=str(tmp), XDG_DATA_HOME=str(base), XDG_CACHE_HOME=str(local),
                   XDG_CONFIG_HOME=str(tmp / "config"), GODOT_SILENCE_ROOT_WARNING="1",
                   SANBIT_RENAME_FIXTURE="aquarium-order-91")
        version = run(exe, project, env, "--version").strip()
        require(version == VERSION, f"Unexpected official Godot version {version!r}")
        sent = {}
        before = None
        for phase in ("seed", "reopen"):
            log = run(exe, project, env, "--headless", "--audio-driver", "Dummy", "--path", str(project),
                      "--script", "OrderReplaceTrial.gd", "--", phase, str(profile), system)
            markers = [l[len(MARKER):] for l in log.splitlines() if l.startswith(MARKER)]
            require(len(markers) == 1, f"{phase}: missing or duplicated proof line")
            reply = json.loads(markers[0])
            require(reply["phase"] == phase and reply["os"] == system and reply["order"] == "12", f"{phase}: wrong phase/OS/order")
            evidence = snapshot(profile / "replace-fixture")
            digests = list(map(lambda b: hashlib.sha256(b).hexdigest(), evidence))
            require([*reply["authority"], reply["second"]] == digests, f"{phase}: engine hashes differ from raw bytes")
            if before is None:
                before = evidence
                require(re.fullmatch(r"[0-9a-f]{64}", reply["first"]) is not None and reply["first"] != reply["second"],
                        "Existing sidecar was not replaced with a different payload")
            else:
                require(evidence == before, "Reopen changed source, backup or sidecar bytes")
            sent[phase] = reply["pid"]
        require(sent["seed"] > 0 and sent["reopen"] > 0 and sent["seed"] != sent["reopen"], "Proof needs a different process")
        proof = run(exe, project, env, "--headless", "--audio-driver", "Dummy", "--path", str(project),
                    "--script", ORDER_TRIAL)
        require(re.search(r"(?m)^AQUARIUM_ORDER_TRIAL 112 checks / 0 failures$", proof) is not None,
                "Lost last-ten, mixed-history, or sidecar-conflict coverage")
        require(snapshot(profile / "replace-fixture") == before, "Order regression crossed its fixture boundary")
        tag = "LINUX_DRY_RUN_ONLY" if a.linux_dry_run else "WINDOWS_NATIVE_PASS"
        print(f"AQUARIUM_NATIVE_RENAME {tag} product={REFERENCE} main={MAIN} sidecar=1->12 four_source_files_unchanged order_checks=112")


if __name__ == "__main__":
    main()
