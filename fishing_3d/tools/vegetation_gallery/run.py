"""Vegetation gallery: TreeGen plants -> GLBs -> one Forward+ comparison sheet.

CI only (.github/workflows/vegetation-gallery.yml); nothing here enters the game.
  python3 -I fishing_3d/tools/vegetation_gallery/run.py --treegen <ProcThreeTree checkout> --out <dir>
1. generate.mjs grows every plant in plants.json in headless Chrome and saves
   <out>/glb/*.glb and <out>/treegen_meta.json.
2. The pinned Godot 4.6.1 (ci/godot_gate.py) imports those GLBs in a throwaway
   project outside fishing_3d, then render_sheet.gd draws them on Forward+ under
   xvfb and writes <out>/vegetation_sheet.png, manifest.json and manifest.csv.
Needs Node, Google Chrome, curl, xvfb-run and Mesa's Vulkan driver."""

import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[2]
sys.path.insert(0, str(REPO / "ci"))
from godot_gate import ENGINE, PINS, RELEASE, SCREEN  # noqa: E402  (the same pinned engine as the gate)

PROJECT = """config_version=5

[application]
config/name="vegetation gallery (throwaway, not the game)"

[rendering]
renderer/rendering_method="forward_plus"
"""


def godot(work):
    archive = work / (ENGINE + ".zip")
    print("Fetching", archive.name, flush=True)
    subprocess.run(["curl", "-q", "-fsSL", "--proto", "=https", "--proto-redir", "=https", "--retry", "2",
                    "--max-time", "480", "-o", archive, f"{RELEASE}/{archive.name}"], check=True, timeout=600)
    with archive.open("rb") as stream:
        if hashlib.file_digest(stream, "sha512").hexdigest() != PINS[archive.name]:
            raise SystemExit(f"SHA-512 mismatch: {archive.name}")
    with zipfile.ZipFile(archive) as package:
        (work / ENGINE).write_bytes(package.read(ENGINE))
    (work / ENGINE).chmod(0o700)
    return work / ENGINE


def run(command, limit, env, marker=None):
    print("Running", *command[-6:], flush=True)
    try:
        result = subprocess.run(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                text=True, errors="replace", timeout=limit)
    except subprocess.TimeoutExpired as late:
        partial = late.stdout or ""
        if isinstance(partial, bytes):
            partial = partial.decode(errors="replace")
        print(partial[-6000:])
        raise SystemExit(f"No exit after {limit} s") from None
    log = re.sub(r"\x1b\[[\d;]*m", "", result.stdout)
    for line in log.splitlines():
        if line.startswith(("VEG_", "TREEGEN", "  ")) or "ERROR" in line or "WARNING" in line:
            print("  " + line.replace("::", ": :"), flush=True)
    if result.returncode or (marker and not re.search(marker, log)):
        print("\n".join(log.splitlines()[-40:]))
        raise SystemExit(f"Failed (exit {result.returncode}, marker {marker!r})")
    return log


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--treegen", type=Path, required=True, help="ProcThreeTree checkout at the pinned commit, after npm ci")
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    node = shutil.which("node") or "node"
    run([node, str(HERE / "generate.mjs"), "--treegen", str(args.treegen.resolve()), "--out", str(out)],
        2400, dict(os.environ), marker=r"(?m)^VEG_GENERATE \d+ GLBs OK$")

    with tempfile.TemporaryDirectory(prefix="veg-gallery-") as tmp:
        work = Path(tmp)
        engine = godot(work)
        project = work / "project"
        (project / "plants").mkdir(parents=True)
        (project / "project.godot").write_text(PROJECT, encoding="utf-8")
        shutil.copyfile(HERE / "render_sheet.gd", project / "render_sheet.gd")
        for glb in sorted((out / "glb").glob("*.glb")):
            shutil.copyfile(glb, project / "plants" / glb.name)
        env = {"HOME": str(work), "XDG_DATA_HOME": str(work / "data"), "PATH": os.defpath, "LANG": "C.UTF-8"}
        run([str(engine), "--version"], 60, env, marker=r"4\.6\.1\.stable\.official\.14d19694e")
        # Godot's own glTF import, as the game would do it.
        run([str(engine), "--headless", "--audio-driver", "Dummy", "--path", str(project), "--import"], 1200, env)
        log = run(["xvfb-run", "-a", "-s", f"-screen 0 {SCREEN}", str(engine), "--audio-driver", "Dummy",
                   "--rendering-method", "forward_plus", "--rendering-driver", "vulkan", "--path", str(project),
                   "--script", "res://render_sheet.gd", "++", str(out / "treegen_meta.json"), str(out),
                   str(REPO / "fishing_3d" / "Gowun.ttf")],
                  1200, env, marker=r"(?m)^VEG_GALLERY \d+ plants OK$")
    print(re.search(r"(?m)^VEG_GALLERY \d+ plants OK$", log).group())


if __name__ == "__main__":
    main()
