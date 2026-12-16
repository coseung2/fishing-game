#!/usr/bin/env python3
"""Reproduce exact #38 placed-material decisions in disposable native imports; no CI or export changes."""
import argparse
from contextlib import ExitStack
import hashlib
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import tempfile

HEAD = "a544a6ef7087ab183b3acb7a8255600fc100d8a2"
VERSION = "4.6.1.stable.official.14d19694e"
LINUX_SHA512 = ("5f812028bff7aa10f88e1ca7f923ed93cdd57b95c1b3061aaa1ec1aadd1514c296"
                "daef60492dd7296d59a652183649bfc5dc6eb5f853f602153640616ddae433")
PROJECT = "Sanbit isolated placed PBR QA"
PROP_DIR = "assets/aquarium/ornaments"
ASSET = {
    "plant": ("sanbit-creek-rosette.glb", "0c72dc3a48af759726f557d7d16add0a091e98d6", "0913b1505ee45b7f41dd39e56434a64237c9947a"),
    "stone": ("sanbit-waterworn-cobble.glb", "2133278ccfc08a3f997a881c26012af0ff878f59", "82c63376f46d96a6efaa61a402cc574ee06abd14"),
    "wood": ("sanbit-submerged-root.glb", "ba80c4f6da4997b801cb56f3af0b259e6deb34a5", "854febbc8288b9581ef6c2ea9300843b47d47bfb"),
}
SOURCE = {
    "scripts/aquarium/AquariumDecor.gd": "629e5032c5a45874e80d7f9c5f21e198723c39a4",
    "scripts/aquarium/AquariumDecorJournal.gd": "db49fb7197b7652dd0b592447afa13fcde6f0103",
    "assets/AquariumDecorMeshes.gd": "536183d7aaf2c9ed0bae3491fdbc21f792efd69b",
    "assets/AquariumPresentation.gd": "a6211d9841b52c021e41c8009f30c6371fba71a4",
    "Gowun.ttf": "2d87cc83583a37bd7828c638eb9bab6df3cf596c",
}
for prop_name, glb_blob, import_blob in ASSET.values():
    SOURCE[f"{PROP_DIR}/{prop_name}"] = glb_blob
    SOURCE[f"{PROP_DIR}/{prop_name}.import"] = import_blob
CASES = {
    "all": {"plant": "plant", "stone": "stone", "wood": "wood"},
    "missing-plant": {"plant": None, "stone": "wood", "wood": "wood"},
    "missing-stone": {"plant": "plant", "stone": None, "wood": "plant"},
    "missing-wood": {"plant": "stone", "stone": "stone", "wood": None},
}
ISSUE = re.compile(r"(?m)(^|\]\s)(ERROR:|SCRIPT ERROR:|PLACED_PBR_FAIL )")


def git_blob(data):
    return hashlib.sha1(f"blob {len(data)}\0".encode("ascii") + data).hexdigest()


def load_exact(tree):
    # The explicit source root may be resolved, but no descendant may be a
    # symlink (even intermediate components). Open beneath the owned dirfd
    # rather than resolving and re-opening a possibly changed pathname.
    actual = {}
    safe_open = os.O_RDONLY | os.O_CLOEXEC | os.O_NOFOLLOW
    dir_flags = safe_open | os.O_DIRECTORY
    root = os.open(tree.resolve(strict=True), dir_flags)
    try:
        for relative, expected in SOURCE.items():
            with ExitStack() as stack:
                parent = root
                parts = relative.split("/")
                for piece in parts[:-1]:
                    parent = os.open(piece, dir_flags, dir_fd=parent)
                    stack.callback(os.close, parent)
                raw = os.open(parts[-1], safe_open | os.O_NONBLOCK, dir_fd=parent)
                with os.fdopen(raw, "rb") as handle:
                    ls = os.fstat(handle.fileno())
                    if not stat.S_ISREG(ls.st_mode) or not 0 < ls.st_size <= 8_000_000:
                        raise RuntimeError(f"unsupported reviewed input: {relative}")
                    data = handle.read(8_000_001)
                if len(data) != ls.st_size or git_blob(data) != expected:
                    raise RuntimeError(f"not the reviewed #38 bytes: {relative}")
                actual[relative] = data
    finally:
        os.close(root)
    return actual


def run(engine, cwd, env, args):
    result = subprocess.run([str(engine), *args], cwd=cwd, env=env, stdin=subprocess.DEVNULL,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                            timeout=60, encoding="utf-8", errors="replace", check=False)
    if result.returncode or ISSUE.search(result.stdout):
        raise RuntimeError(result.stdout)
    return result.stdout


def write(tree, relative, data):
    to = tree / relative
    to.parent.mkdir(parents=True, exist_ok=True)
    to.write_bytes(data)


def environment(fixture, phase):
    paths = {label: fixture / phase / label for label in ("home","data","config","cache","tmp")}
    for p in paths.values():
        p.mkdir(parents=True)
    env = {
        "PATH": "/usr/local/bin:/usr/bin:/bin", "LANG": "C.UTF-8",
        "HOME": str(paths["home"]), "XDG_DATA_HOME": str(paths["data"]),
        "XDG_CONFIG_HOME": str(paths["config"]), "XDG_CACHE_HOME": str(paths["cache"]),
        "TMPDIR": str(paths["tmp"]),
    }
    user_dir = paths["data"] / "godot" / "app_userdata" / PROJECT
    return env, user_dir


def trial(engine, scratch, source, script, name, arm):
    fixture = scratch / name
    tree = fixture / "project"
    tree.mkdir(parents=True)
    config = (f'config_version=5\n[application]\nconfig/name="{PROJECT}"\n'
              'config/features=PackedStringArray("4.6", "GL Compatibility")\n'
              '[rendering]\nrenderer/rendering_method="gl_compatibility"\n')
    write(tree, "project.godot", config.encode())
    for relative, data in source.items():
        if not relative.startswith(PROP_DIR + "/"):
            write(tree, relative, data)
    write(tree, "tests/AquariumPlacedPbrTrial.gd", script)
    for destination, actual in arm.items():
        if actual is None:
            continue  # In a clean import, there cannot be a leftover remap/cache.
        name_on_disk = ASSET[destination][0]
        original_bytes = source[f"{PROP_DIR}/{ASSET[actual][0]}"]
        write(tree, f"{PROP_DIR}/{name_on_disk}", original_bytes)
        write(tree, f"{PROP_DIR}/{name_on_disk}.import", source[f"{PROP_DIR}/{name_on_disk}.import"])

    common = ["--headless", "--audio-driver", "Dummy", "--path", str(tree)]
    import_env, _ = environment(fixture, "import")
    run(engine, tree, import_env, [*common, "--log-file", str(fixture/"editor.log"), "--import"])
    # Generated resources must come from the normal editor import. No PCK/remap
    # generator, cache copy, loose raster, or handwritten fake import is used.
    if list((tree / PROP_DIR).glob("*.png")):
        raise RuntimeError("3D-import policy unexpectedly produced loose derived PNGs")
    for kind, actual in arm.items():
        if actual is None:
            continue
        stem = ASSET[kind][0]
        if len(list((tree/".godot/imported").glob(stem + "-*.scn"))) != 1:
            raise RuntimeError(f"missing real native import artifact: {stem}")

    test_env, user_dir = environment(fixture, "trial")
    output = run(engine, tree, test_env, [*common, "--log-file", str(fixture/"trial.log"),
                 "--script", "res://tests/AquariumPlacedPbrTrial.gd", "--", name, str(user_dir)])
    pattern = rf"(?m)^AQUARIUM_PLACED_PBR {re.escape(name)}: ([1-9][0-9]*) checks, 0 failures$"
    matches = re.findall(pattern, output)
    if len(matches) != 1:
        raise RuntimeError(output)
    print(output, end="")
    return int(matches[0])


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--project", type=Path, required=True, help="read-only #38 fishing_3d directory (or exact input subset)")
    ap.add_argument("--godot", type=Path, required=True, help="official Godot 4.6.1 Linux x86-64 editor path")
    args = ap.parse_args()
    try:
        if not sys.platform.startswith("linux") or os.uname().machine != "x86_64":
            raise RuntimeError("this exact runner pins the official Linux x86-64 executable")
        godot = args.godot.resolve(strict=True)
        with godot.open("rb") as handle:
            engine_hash = hashlib.file_digest(handle, "sha512").hexdigest()
        if engine_hash != LINUX_SHA512:
            raise RuntimeError("Godot executable does not match pinned official 4.6.1 Linux SHA-512")
        source = load_exact(args.project)
        script = Path(__file__).with_name("AquariumPlacedPbrTrial.gd").read_bytes()
        with tempfile.TemporaryDirectory(prefix="sanbit-placed-pbr-", dir="/tmp") as temp:
            scratch = Path(temp)
            env, _ = environment(scratch, "identity")
            if run(godot, scratch, env, ["--headless","--version"]).strip() != VERSION:
                raise RuntimeError("engine did not report the exact reviewed build")
            total = sum(trial(godot,scratch,source,script,name,arm) for name,arm in CASES.items())
        print(f"AQUARIUM_PLACED_PBR_COMPLETE {HEAD} {total} checks, 0 failures; standalone native imports")
        return 0
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as exc:
        print(f"AQUARIUM_PLACED_PBR_HOLD: {exc}",file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
