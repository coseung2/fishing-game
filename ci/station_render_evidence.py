"""One-off full-LFS native station comparison, no release, FPS, or audio claim."""

import argparse
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile
import zipfile

BASE = "76201731f25e3ff9d6de288eadd8d5fa0094aeee"
QA_PARENT = "2247a89a344230a914e51d0426fceaaf4313cce1"
STOCK_SCENERY = "cc8984c3975fa4eb5b8bc4833283b9d281bac514"
SIZE = (1280, 720)
VIEWS = {"A-front", "B-lateral", "C-oblique", "D-far", "E-nearer"}


def sha(path, algo="sha256"):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, algo).hexdigest()


def gate_module():
    spec = importlib.util.spec_from_file_location(
        "godot_web_gate", Path(__file__).with_name("godot_web_gate.py"))
    gate = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(gate)
    return gate


def run(command, cwd, env, timeout):
    result = subprocess.run(command, cwd=cwd, env=env, text=True,
                            encoding="utf-8", errors="replace", stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, timeout=timeout)
    log = re.sub(r"\x1b\[[\d;]*m", "", result.stdout)
    if result.returncode or re.search(r"(?:SCRIPT |^)ERROR:", log, re.MULTILINE):
        print("\n".join(line.replace("::", ": :") for line in log.splitlines()[-40:]))
        raise RuntimeError("Godot visual command failed or logged an engine error")
    return log



def validate(directory, variant):
    images = {f"{variant}-{key}.png" for key in VIEWS}
    report = f"{variant}-audit.json"
    allowed = images | {report}
    if {item.name for item in directory.iterdir()} != allowed:
        raise ValueError(f"{variant}: Unexpected photo or report paths")
    for item in directory.iterdir():
        if not item.is_file() or item.is_symlink():
            raise ValueError("Artifact must contain regular files")
    audit = json.loads((directory / report).read_text())
    if (audit["main"] != BASE or audit["variant"] != variant or audit["viewport"] != list(SIZE)
            or set(audit["poses"]) != images or not audit["engine"].startswith("4.6.1")):
        raise ValueError(f"{variant}: Unexpected audit metadata")
    for name in images:
        with (directory / name).open("rb") as image:
            header = image.read(24)
        if (len(header) != 24 or not header.startswith(b"\x89PNG\r\n\x1a\n")
                or header[12:16] != b"IHDR" or struct.unpack(">II", header[16:]) != SIZE):
            raise ValueError(f"Invalid PNG: {name}")
    if any((directory / name).stat().st_size > 3_000_000 for name in images):
        raise ValueError("Unexpectedly large image")
    return {key.removeprefix(variant + "-"): pose for key, pose in audit["poses"].items()}


def capture(project, engine, variant, dest):
    home = project.parent / ("home-" + variant)
    env = {**os.environ, "HOME": str(home), "XDG_DATA_HOME": str(home / "data"),
           "XDG_CACHE_HOME": str(home / "cache"), "XDG_CONFIG_HOME": str(home / "config"),
           "LIBGL_ALWAYS_SOFTWARE": "1", "LANG": "C.UTF-8"}
    action = [str(engine), "--audio-driver", "Dummy"]
    scripts = Path(__file__).resolve().parent
    run([*action, "--headless", "--import"], cwd=project, env=env, timeout=70)
    log = run(["xvfb-run", "-a", "-s", "-screen 0 1920x1080x24", *action,
               "--display-driver", "x11", "--rendering-method", "gl_compatibility",
               "--rendering-driver", "opengl3", "--resolution", "1280x720",
               "--script", str(scripts / "station-shots.gd"), "--", str(dest), variant, BASE],
              cwd=project, env=env, timeout=50)
    if sum(line.startswith("STATION_SHOT ") for line in log.splitlines()) != len(VIEWS):
        raise ValueError(f"{variant}: Wrong actual capture count")
    poses = validate(dest, variant)
    print(variant, "saved", len(poses), "validated poses", flush=True)
    return poses


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline_scenery", type=Path)
    parser.add_argument("out", type=Path)
    args = parser.parse_args()
    gate = gate_module()
    shot = Path(__file__).resolve().with_name("station-shots.gd")
    if subprocess.check_output(["git", "hash-object", args.baseline_scenery], timeout=10).decode().strip() != STOCK_SCENERY:
        raise ValueError("Stock scenery must match its authenticated Git blob")
    if gate.git("rev-parse", "HEAD^").decode().strip() != QA_PARENT:
        raise ValueError("Capture requires exactly the audited #62 first parent")
    changed = set(gate.git("diff", "--name-only", "HEAD^", "HEAD").decode().splitlines())
    if changed != {".github/workflows/station-render-qa.yml", "ci/station_render_evidence.py", "ci/station-shots.gd"}:
        raise ValueError("Unexpected scope in capture commit")
    if shutil.which("xvfb-run") is None:
        raise RuntimeError("Need xvfb-run on the standard Ubuntu runner")
    revision = gate.git("rev-parse", "HEAD").decode().strip()
    with tempfile.TemporaryDirectory(prefix="station-render-qa-") as tmp:
        work = Path(tmp)
        gate.copy_project(work)
        project = work / "fishing_3d"
        engine = work / gate.ENGINE
        asset = gate.ENGINE + ".zip"
        archive = work / asset
        subprocess.run(["curl", "-q", "-fsSL", "--proto", "=https", "--proto-redir", "=https",
                        "--max-time", "40", "-o", archive,
                        f"{gate.RELEASE}/{asset}"], check=True, timeout=45)
        if sha(archive, "sha512") != gate.PINS[asset]:
            raise ValueError("Godot archive failed official SHA-512 verification")
        with zipfile.ZipFile(archive) as package:
            engine.write_bytes(package.read(gate.ENGINE))
        engine.chmod(0o700)
        scene = project / "assets/SetDressing.gd"
        candidate = scene.read_bytes()
        output = args.out.resolve()
        output.mkdir()
        scene.write_bytes(args.baseline_scenery.read_bytes())
        before = capture(project, engine, "before", output / "before")
        scene.write_bytes(candidate)
        after = capture(project, engine, "after", output / "after")
        if before != after:
            raise ValueError("Before and after cameras do not match")
        (output / "comparison.json").write_text(json.dumps({
            "checkout_revision": revision, "baseline_scenery_commit": BASE,
            "baseline_scenery_sha256": sha(args.baseline_scenery), "after_scenery_sha256": sha(scene),
            "station_equipment_sha256": sha(project / "assets/StationEquipment.gd"),
            "shot_fixture_sha256": sha(shot), "poses": before, "verified_lfs": True,
            "viewport": SIZE, "renderer": "Godot 4.6.1 native Compatibility, llvmpipe/software GL",
            "scope": "Fixed camera visual comparison; not browser or hardware FPS.",
            "traversal": "Use exact #62 structural/route CI separately. These fixed poses are not player movement.",
        }, indent=2) + "\n")


if __name__ == "__main__":
    main()
