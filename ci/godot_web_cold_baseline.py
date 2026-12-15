"""One-shot original-LFS Web byte audit; no browser, deploy, or export retention."""

import argparse
import os
from pathlib import Path
import re
import runpy
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
GATE = runpy.run_path(str(HERE / "godot_web_gate.py"))


def export_web(work):
    project = work / "fishing_3d"
    engine = work / GATE["ENGINE"]
    for directory in ("cache", "config"):
        (work / directory).mkdir(exist_ok=True)
    env = {
        "HOME": str(work), "XDG_DATA_HOME": str(work / "data"),
        "XDG_CACHE_HOME": str(work / "cache"), "XDG_CONFIG_HOME": str(work / "config"),
        "PATH": os.defpath, "LANG": "C.UTF-8",
    }

    def godot(*args, timeout):
        print("Godot", *args, flush=True)
        out = subprocess.run(
            [engine, "--headless", "--audio-driver", "Dummy", *args],
            cwd=project, env=env, timeout=timeout, check=False, text=True,
            errors="replace", stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        )
        log = re.sub(r"\x1b\[[\d;]*m", "", out.stdout)
        errors = [line for line in log.splitlines() if "ERROR:" in line]
        if out.returncode or errors:
            for line in errors[:25] + log.splitlines()[-30:]:
                print("  " + line.replace("::", ": :"), file=sys.stderr)
            raise SystemExit(f"Godot failed with exit {out.returncode}")
        return log

    version = godot("--version", timeout=20)
    if "4.6.1.stable.official.14d19694e" not in version:
        raise SystemExit("Unexpected Godot version")
    print(version.strip(), flush=True)
    godot("--import", timeout=600)

    web = work / "web"
    web.mkdir()
    godot("--export-release", "Web", web / "index.html", timeout=420)
    if "const GODOT_THREADS_ENABLED = false;" not in (web / "index.html").read_text():
        raise SystemExit("Expected a single-threaded Web release")
    for file, signature in (("index.pck", b"GDPC"), ("index.wasm", b"\0asm")):
        with (web / file).open("rb") as stream:
            if stream.read(len(signature)) != signature:
                raise SystemExit(f"Invalid Web output: {file}")
    return web


def audit(web, project):
    node = shutil.which("node")
    if not node:
        raise SystemExit("Node.js is required for streaming gzip/Brotli")
    subprocess.run([node, "--version"], check=True, timeout=15)
    print("=== PCK: exact packed payload ranking / aliases / MD5 check ===", flush=True)
    subprocess.run([
        sys.executable, "-I", project / "tools/pck_inventory.py",
        web / "index.pck", "--verify-payloads", "--top", "20",
    ], check=True, timeout=90)
    print("=== PCK and WASM: identity / gzip-6 / Brotli-6; decoded SHA-256 round-trip ===", flush=True)
    subprocess.run([node, HERE / "web_transfer_sizes.mjs", web], check=True, timeout=240)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--archives", type=Path, help="Reuse SHA-512-pinned editor/templates offline")
    args = p.parse_args()
    with tempfile.TemporaryDirectory(prefix="fishing-cold-baseline-") as tmp:
        work = Path(tmp)
        GATE["copy_project"](work)
        GATE["install"](work, args.archives)
        audit(export_web(work), work / "fishing_3d")
    print("Cold byte baseline passed; no generated files retained or uploaded.", flush=True)


if __name__ == "__main__":
    main()
