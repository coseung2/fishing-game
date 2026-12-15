"""One-off full-LFS native Compatibility eye comparison; never a release or FPS gate."""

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

BEFORE = "8302a3c43106770b84c330ba1f99e96303ab956e"
BEFORE_FILE = "3efa2338fbabf70f7fc73d0757b07588ecdade6158b90114ddad06fa2ffbf060"
AUDIT_FILE = "16d767aa723e8a83f03dcc1fd1db3b911a882698dfcbea23700bbbcce1186166"
SIZE = (1280, 720)
PHOTOS = {"dock.png", "tank-ten.png"} | {
    f"{fish}-{pose}.png"
    for fish in ("carp", "catfish", "trout")
    for pose in ("fight", "lift", "result-side", "result-oblique", "result-front")
}
WRAPPER = """[gd_scene load_steps=2 format=3]
[ext_resource type="Script" path="res://tools/VisualAudit.gd" id="1"]
[node name="VisualAudit" type="Node"]
script = ExtResource("1")
"""


def sha(path, algo="sha256"):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, algo).hexdigest()


def gate_module():
    spec = importlib.util.spec_from_file_location(
        "godot_web_gate", Path(__file__).with_name("godot_web_gate.py"))
    gate = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(gate)
    return gate


def validate_photos(directory, revision):
    wanted = PHOTOS | {"audit.json"}
    if {item.name for item in directory.iterdir()} != wanted:
        raise ValueError("Unexpected photos or report files")
    if any(not (directory / name).is_file() or (directory / name).is_symlink()
           for name in wanted):
        raise ValueError("Only regular reports and PNGs are permitted")
    audit = json.loads((directory / "audit.json").read_text())
    captures = [image["file"] for image in audit["captures"]]
    if (audit["revision"] != revision or list(audit["viewport"]) != list(SIZE)
            or audit["renderer"] != "gl_compatibility" or audit["mode"] != "photos"
            or audit["expected_models"] != "rigged" or len(captures) != len(PHOTOS)
            or set(captures) != PHOTOS or audit["windows"]):
        raise ValueError("Unexpected renderer, camera capture count or audit provenance")
    for name in PHOTOS:
        with (directory / name).open("rb") as image:
            header = image.read(24)
        if (not header.startswith(b"\x89PNG\r\n\x1a\n") or len(header) != 24
                or header[12:16] != b"IHDR" or struct.unpack(">II", header[16:]) != SIZE):
            raise ValueError(f"Invalid PNG: {name}")


def run(command, cwd, env, timeout):
    result = subprocess.run(command, cwd=cwd, env=env, text=True,
                            encoding="utf-8", errors="replace", stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, timeout=timeout)
    log = re.sub(r"\x1b\[[\d;]*m", "", result.stdout)
    if result.returncode or re.search(r"(?:SCRIPT |^)ERROR:", log, re.MULTILINE):
        print("\n".join(line.replace("::", ": :") for line in log.splitlines()[-40:]))
        raise RuntimeError("Godot visual command failed or logged an engine error")
    return log


def capture(project, engine, variant, revision, out):
    user_home = project.parent / ("home-" + variant)
    xdg = user_home / "data"
    env = {**os.environ, "HOME": str(user_home), "XDG_DATA_HOME": str(xdg),
           "XDG_CACHE_HOME": str(user_home / "cache"), "XDG_CONFIG_HOME": str(user_home / "config"),
           "LIBGL_ALWAYS_SOFTWARE": "1", "GODOT_SILENCE_ROOT_WARNING": "1", "LANG": "C.UTF-8"}
    pfx = [str(engine), "--audio-driver", "Dummy"]
    run([*pfx, "--headless", "--import"], cwd=project, env=env, timeout=420)
    log = run(["xvfb-run", "-a", "-s", "-screen 0 1920x1080x24", *pfx,
               "--display-driver", "x11", "--rendering-method", "gl_compatibility",
               "--rendering-driver", "opengl3", "--resolution", "1280x720",
               "res://tools/VisualAudit.tscn", "--", "--audit=photos", "--expect=rigged",
               f"--revision={revision}", "--device=GitHub Actions native software GL"],
              cwd=project, env=env, timeout=420)
    lines = [s.removeprefix("VISUAL_AUDIT_OK ").strip()
             for s in log.splitlines() if s.startswith("VISUAL_AUDIT_OK ")]
    if len(lines) != 1:
        raise ValueError("No unique successful camera capture in Godot output")
    source = Path(lines[0]).resolve()
    if not source.is_relative_to(xdg.resolve()):
        raise ValueError("Unexpected audit location")
    validate_photos(source, revision)
    dest = out / variant
    dest.mkdir()
    for name in sorted(PHOTOS | {"audit.json"}):
        shutil.copyfile(source / name, dest / name)
    print(variant, "saved", len(PHOTOS), "validated diagnostic PNGs", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline_adapter", type=Path)
    parser.add_argument("out", type=Path)
    args = parser.parse_args()
    gate = gate_module()
    if sha(args.baseline_adapter) != BEFORE_FILE:
        raise ValueError("Baseline is not the verified v3 rig adapter")
    if shutil.which("xvfb-run") is None:
        raise RuntimeError("Need xvfb-run on the standard Ubuntu runner")
    revision = gate.git("rev-parse", "HEAD").decode().strip()
    with tempfile.TemporaryDirectory(prefix="lake-eye-qa-") as temp:
        work = Path(temp)
        gate.copy_project(work)
        project = work / "fishing_3d"
        if sha(project / "tools/VisualAudit.gd") != AUDIT_FILE:
            raise ValueError("Expected exact approved VisualAudit script")
        if not (project / "Cornea.gdshader").is_file():
            raise ValueError("Eye-only candidate shader is missing")
        engine = work / gate.ENGINE
        archive = engine.with_suffix(".x86_64.zip")
        asset = gate.ENGINE + ".zip"
        subprocess.run(["curl", "-q", "-fsSL", "--proto", "=https", "--proto-redir", "=https",
                        "--retry", "2", "--max-time", "180", "-o", archive,
                        f"{gate.RELEASE}/{asset}"], check=True, timeout=240)
        if sha(archive, "sha512") != gate.PINS[asset]:
            raise ValueError("Godot binary archive failed official SHA-512 verification")
        with zipfile.ZipFile(archive) as package:
            engine.write_bytes(package.read(gate.ENGINE))
        engine.chmod(0o700)
        (project / "tools/VisualAudit.tscn").write_text(WRAPPER)
        specimen = project / "Specimen.gd"
        candidate = specimen.read_bytes()
        args.out.mkdir()
        specimen.write_bytes(args.baseline_adapter.read_bytes())
        capture(project, engine, "before", revision, args.out)
        specimen.write_bytes(candidate)
        capture(project, engine, "after", revision, args.out)
        (args.out / "comparison.json").write_text(json.dumps({
            "checkout_revision": revision, "before_adapter_commit": BEFORE,
            "before_adapter_sha256": BEFORE_FILE, "after_adapter_sha256": sha(specimen),
            "visual_audit_sha256": AUDIT_FILE, "renderer": "Godot 4.6.1 native Compatibility",
            "software_render": True, "viewport": SIZE, "verified_lfs": True,
            "comparison": "Same full-LFS Lake checkout; only Specimen.gd replaced for before.",
            "scope": "Scripted review poses only, not Web or target-device performance.",
        }, indent=2) + "\n")


if __name__ == "__main__":
    main()
