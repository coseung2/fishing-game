"""One-off full-LFS native Compatibility hero approach comparison; never a release or FPS gate."""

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

BASE = "3879d47899a0468c52e510075b71f5de5b5c2b96"
BASE_SCENERY = "585cbd58bb06481cc2d3c2cd58222fe7c0083a9e0d85d5fe6a7114b2dade5199"
SHOT_SHA = "ca2ec27e9baf11c9e9c68449b26d3a196b394d310e5421e143180a3a382adb90"
SIZE = (1280, 720)
VIEWS = {"A-inside", "B-threshold", "C-landfall-back", "D-dock-forward-control"}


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
    return {key.removeprefix(variant + "-"): pose for key, pose in audit["poses"].items()}


def capture(project, engine, variant, dest):
    home = project.parent / ("home-" + variant)
    env = {**os.environ, "HOME": str(home), "XDG_DATA_HOME": str(home / "data"),
           "XDG_CACHE_HOME": str(home / "cache"), "XDG_CONFIG_HOME": str(home / "config"),
           "LIBGL_ALWAYS_SOFTWARE": "1", "LANG": "C.UTF-8"}
    action = [str(engine), "--audio-driver", "Dummy"]
    scripts = Path(__file__).resolve().parent
    run([*action, "--headless", "--import"], cwd=project, env=env, timeout=300)
    traversal = run([*action, "--headless", "--script", str(scripts / "hero-route-probe.gd")],
                    cwd=project, env=env, timeout=180)
    summary = [line.split(" ",1)[1] for line in traversal.splitlines() if line.startswith("ROUTE_SUMMARY ")]
    expected = {"exit", "landfall", "dock", "cast", "landfall_return", "outside_return", "ingress"}
    if len(summary) != 1 or json.loads(summary[0]) != {key: True for key in expected}:
        raise ValueError(f"{variant}: Walk/cast regression")
    print(variant, "actual W route, 6 legs and first cast passed", flush=True)
    log = run(["xvfb-run", "-a", "-s", "-screen 0 1920x1080x24", *action,
               "--display-driver", "x11", "--rendering-method", "gl_compatibility",
               "--rendering-driver", "opengl3", "--resolution", "1280x720",
               "--script", str(scripts / "hero-shots.gd"), "--", str(dest), variant, BASE],
              cwd=project, env=env, timeout=360)
    if sum(line.startswith("HERO_SHOT ") for line in log.splitlines()) != len(VIEWS):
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
    shot = Path(__file__).resolve().with_name("hero-shots.gd")
    if sha(args.baseline_scenery) != BASE_SCENERY or sha(shot) != SHOT_SHA:
        raise ValueError("Exact baseline and approved shot fixture required")
    if shutil.which("xvfb-run") is None:
        raise RuntimeError("Need xvfb-run on the standard Ubuntu runner")
    revision = gate.git("rev-parse", "HEAD").decode().strip()
    with tempfile.TemporaryDirectory(prefix="lake-hero-qa-") as tmp:
        work = Path(tmp)
        gate.copy_project(work)
        project = work / "fishing_3d"
        if not (project / "assets/HeroApproach.gd").is_file():
            raise ValueError("Candidate approach visual script missing")
        engine = work / gate.ENGINE
        asset = gate.ENGINE + ".zip"
        archive = work / asset
        subprocess.run(["curl", "-q", "-fsSL", "--proto", "=https", "--proto-redir", "=https",
                        "--retry", "2", "--max-time", "180", "-o", archive,
                        f"{gate.RELEASE}/{asset}"], check=True, timeout=240)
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
            "baseline_scenery_sha256": BASE_SCENERY, "after_scenery_sha256": sha(scene),
            "hero_visual_script_sha256": sha(project / "assets/HeroApproach.gd"),
            "shot_fixture_sha256": SHOT_SHA, "poses": before, "verified_lfs": True,
            "viewport": SIZE, "renderer": "Godot 4.6.1 native Compatibility, llvmpipe/software GL",
            "scope": "Fixed camera visual comparison; not browser or hardware FPS.",
            "traversal": "Six direct game movement legs and one standard cast passed both variants.",
        }, indent=2) + "\n")


if __name__ == "__main__":
    main()
