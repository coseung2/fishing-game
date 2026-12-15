"""QA on the private branch only: original-LFS native water A/B and uninstrumented Web release startup."""

import argparse
import hashlib
import importlib.util
import json
import math
import os
from pathlib import Path
import re
import shutil
import signal
import struct
import subprocess
import tempfile

BASE = "5d4abd158020df1054851a09e6e31f6a3ada0a5a"
QA_PRIOR = "4b2299a5b71bfbabbd26052f6ab60cbe1ba67326"
BASE_WATER = "058c0f67f703f61e6dbc28e4341c52a113b0c545bd69d8cf595bf2ed568de2bb"
GATE = "72afe9458d59141e9353acf65b001c4da7e444f70c8cb8a91b107899d0c754cc"
SHOTS = "9d6c07dacff0024d346eda4d2c9e929159a75c18a9f0696f5aa41f38fc581fba"
CANDIDATE = "86da781f39f88f3386dd39d38affaf7935ffa2db2aab7652ece186ed2dfafa42"
SIZE = (1280, 720)
VERSION = "4.6.1.stable.official.14d19694e"
SHADER = "fishing_3d/Water.gdshader"
VIEWS = {"A-dock", "B-bank-down", "C-grazing", "D-dock-phase2",
         "E-splash-early", "F-splash-late"}
EXACT_DIFF = {
    b".github/workflows/lake-water-qa.yml", b"ci/godot_web_gate.py",
    b"ci/lake_water_evidence.py", b"ci/water-shots.gd", b"ci/web_water_smoke.mjs",
    SHADER.encode(),
}


def sha(data):
    return hashlib.sha256(data).hexdigest()


def gate_module():
    path = Path(__file__).with_name("godot_web_gate.py")
    if sha(path.read_bytes()) != GATE:
        raise ValueError("The full-LFS gate must be the exact reviewed source")
    spec = importlib.util.spec_from_file_location("godot_web_gate", path)
    gate = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(gate)
    return gate


def run(command, cwd, env, timeout):
    with subprocess.Popen(command, cwd=cwd, env=env, text=True, encoding="utf-8",
                          errors="replace", stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, start_new_session=True) as process:
        try:
            log, _ = process.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            process.communicate()
            raise RuntimeError(f"Timed out after {timeout} seconds: {Path(command[0]).name}") from None
    log = re.sub(r"\x1b\[[\d;]*m", "", log)
    if process.returncode or re.search(r"^\s*(?:SCRIPT |SHADER )?ERROR:", log, re.MULTILINE):
        print("\n".join(line.replace("::", ": :") for line in log.splitlines()[-45:]))
        raise RuntimeError(f"Water QA command failed: {Path(command[0]).name}")
    return log


def validate(directory, variant):
    images = {f"{variant}-{key}.png" for key in VIEWS}
    report = directory / f"{variant}-audit.json"
    if {item.name for item in directory.iterdir()} != images | {report.name}:
        raise ValueError(f"{variant}: Unexpected photo or report paths")
    for item in directory.iterdir():
        if not item.is_file() or item.is_symlink() or item.stat().st_size > 5_000_000:
            raise ValueError("Only bounded regular files may be placed in evidence output")
    audit = json.loads(report.read_text())
    if (audit["main"] != BASE or audit["variant"] != variant or audit["viewport"] != list(SIZE)
            or audit.get("logic_only") is not False or not audit.get("adapter")
            or set(audit["poses"]) != images
            or audit["engine"] not in {VERSION, "4.6.1-stable (official)"}):
        raise ValueError(f"{variant}: Unexpected audit metadata")
    for name in images:
        with (directory / name).open("rb") as image:
            header = image.read(24)
        if (len(header) != 24 or not header.startswith(b"\x89PNG\r\n\x1a\n")
                or header[12:16] != b"IHDR" or struct.unpack(">II", header[16:]) != SIZE):
            raise ValueError(f"Invalid PNG: {name}")
    splash = audit["splash"]
    centre = splash["impact_screen"]
    landed = splash["landed_xz"]
    target = splash["target_xz"]
    expected_ages = {"E-splash-early": 0.30, "F-splash-late": 37 / 60}
    if (splash["transition"] != "flight→wait" or not 0 < splash["ticks"] <= 90
            or len(centre) != 2 or len(landed) != 2 or len(target) != 2
            or not all(math.isfinite(v) for v in centre + landed + target)
            or math.dist(landed, target) > 0.05
            or not (8 < centre[0] < SIZE[0] - 8 and 8 < centre[1] < SIZE[1] - 8)
            or set(splash["ages_s"]) != set(expected_ages)
            or any(not math.isfinite(splash["ages_s"][key])
                   or abs(splash["ages_s"][key] - age) > 0.0001
                   for key, age in expected_ages.items())):
        raise ValueError("Missing validated physical water impact or fixed ages")
    signals = audit["signals"]
    if set(signals) != set(expected_ages):
        raise ValueError("Missing same-phase active vs no-ring measurements")
    for result in signals.values():
        rms = result["ring_luma_rms"]
        peak = result["ring_luma_peak"]
        count = result["ring_pixels_at_least_3"]
        if not (0 < rms <= peak <= 255.0 and peak >= 3.0 and 3 <= count <= (69 * 21)):
            raise ValueError("Actual water ring must remain visible in the same-phase ROI")
    poses = {key.removeprefix(variant + "-"): pose for key, pose in audit["poses"].items()}
    return poses, splash, signals


def capture(project, engine, variant, shots, out):
    home = project.parent / ("home-" + variant)
    env = {"HOME": str(home), "XDG_DATA_HOME": str(home / "data"), "PATH": os.defpath,
           "LIBGL_ALWAYS_SOFTWARE": "1", "LANG": "C.UTF-8"}
    command = [str(engine), "--audio-driver", "Dummy"]
    run([*command, "--headless", "--import"], project, env, 360)
    log = run(["xvfb-run", "-a", "-s", "-screen 0 1920x1080x24", *command,
               "--display-driver", "x11", "--rendering-method", "gl_compatibility",
               "--rendering-driver", "opengl3", "--resolution", "1280x720", "--fixed-fps", "30",
               "--script", str(shots), "--", str(out), variant, BASE], project, env, 420)
    if sum(line.startswith("WATER_SHOT ") for line in log.splitlines()) != len(VIEWS):
        raise ValueError(f"{variant}: Wrong actual capture count")
    print(f"{variant}: {len(VIEWS)} native Compatibility captures", flush=True)
    return validate(out, variant)


def web_smoke(project, work, engine, driver, chrome):
    env = {"HOME": str(work), "XDG_DATA_HOME": str(work / "data"),
           "PATH": os.defpath, "LANG": "C.UTF-8"}
    web = work / "unmodified-web"
    web.mkdir()
    run([str(engine), "--headless", "--audio-driver", "Dummy", "--export-release",
         "Web", str(web / "index.html")], project, env, 420)
    for ext, magic in (("pck", b"GDPC"), ("wasm", b"\0asm")):
        with (web / f"index.{ext}").open("rb") as body:
            if body.read(len(magic)) != magic:
                raise ValueError("Unexpected Web release signature")
    if "const GODOT_THREADS_ENABLED = false;" not in (web / "index.html").read_text():
        raise ValueError("Expected the unmodified single-thread Web release")
    node = shutil.which("node")
    if not node:
        raise RuntimeError("Node is required for the existing private-pipe smoke")
    result = run([node, str(driver), chrome, str(web), str(work / "chrome-profile")],
                 work, {**os.environ, "HOME": str(work)}, 390)
    marker = "Water Web smoke passed: unmodified release, software WebGL2 startup"
    if result.count(marker) != 1:
        raise RuntimeError("Missing required water Web startup signal")
    print(result.strip())
    return result.split(marker, 1)[1].strip()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline_file", type=Path)
    parser.add_argument("out", type=Path)
    args = parser.parse_args()
    if shutil.which("xvfb-run") is None:
        raise RuntimeError("Need explicitly provisioned native Compatibility and software GL")
    chrome = shutil.which("google-chrome") or shutil.which("chromium")
    if not chrome:
        raise RuntimeError("Need the GitHub runner's local browser")
    gate = gate_module()
    parent = gate.git("rev-parse", "HEAD^").decode().strip()
    revision = gate.git("rev-parse", "HEAD").decode().strip()
    changed = gate.git("diff", "--name-only", "-z", BASE, revision).split(b"\0")[:-1]
    verification = {b".github/workflows/lake-water-qa.yml", b"ci/lake_water_evidence.py"}
    repair = (parent == QA_PRIOR and gate.git("rev-parse", "HEAD^^").decode().strip() == BASE
              and set(gate.git("diff", "--name-only", "-z", parent, revision).split(b"\0")[:-1]) == verification)
    if not (parent == BASE or repair) or set(changed) != EXACT_DIFF or len(changed) != len(EXACT_DIFF):
        raise ValueError("Unexpected water changes; require exact baseline + QA files and checkout repair only")
    if not args.baseline_file.is_file() or args.baseline_file.is_symlink():
        raise ValueError("Missing regular baseline file from the pinned partial checkout")
    baseline = args.baseline_file.read_bytes()
    candidate = Path(SHADER).read_bytes()
    fixture = Path(__file__).resolve().with_name("water-shots.gd")
    driver = fixture.with_name("web_water_smoke.mjs")
    if (sha(baseline) != BASE_WATER or sha(candidate) != CANDIDATE
            or sha(fixture.read_bytes()) != SHOTS):
        raise ValueError("Require exact independently reviewed water before, candidate and shot fixture")
    output = args.out.resolve()
    output.mkdir()
    with tempfile.TemporaryDirectory(prefix="lake-water-qa-") as tmp:
        work = Path(tmp)
        gate.copy_project(work)
        gate.install(work, None)
        engine = work / gate.ENGINE
        if VERSION not in run([str(engine), "--version"], work, dict(os.environ), 60):
            raise ValueError("Unexpected pinned engine version")
        shader = work / SHADER
        project = shader.parent
        shader.write_bytes(baseline)
        before = capture(project, engine, "before", fixture, output / "before")
        shader.write_bytes(candidate)
        after = capture(project, engine, "after", fixture, output / "after")
        if before[:2] != after[:2]:
            raise ValueError("A/B cameras, clocks or cast/splash details did not match")
        smoke = web_smoke(project, work, engine, driver, chrome)
        (output / "comparison.json").write_text(json.dumps({
            "checkout_revision": revision, "baseline_commit": BASE, "baseline_water_sha256": BASE_WATER,
            "candidate_water_sha256": CANDIDATE, "fixture_sha256": SHOTS,
            "matched_poses_and_clocks": before[0], "matched_actual_splash": before[1],
            "same_phase_ring_visibility": {"before": before[2], "after": after[2]},
            "native": "Original LFS, Godot 4.6.1 Compatibility, Xvfb software GL",
            "web": "Unmodified candidate single-threaded release started in private Chrome using loopback",
            "web_smoke_stats": smoke, "scope": "No hardware timings, compiled artifacts or deploy; images are native only.",
        }, indent=2) + "\n")


if __name__ == "__main__":
    main()
