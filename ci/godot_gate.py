"""Verify a Linux x86-64 checkout of fishing_3d for the Windows desktop release.
Requires Python 3.11+, Git LFS and curl."""

import argparse
import codecs
import ctypes
import hashlib
import io
import json
import math
import os
from pathlib import Path
import re
import selectors
import shutil
import signal
import struct
import subprocess
import sys
import tempfile
import threading
import time
import zipfile

VERSION = "4.8"
BUILD = f"{VERSION}.stable.official.6b1d9928d"
VERSION_MARKER = rf"(?m)^{re.escape(BUILD)}$"
RELEASE = f"https://github.com/godotengine/godot-builds/releases/download/{VERSION}-stable"
ENGINE = f"Godot_v{VERSION}-stable_linux.x86_64"
TEMPLATES = f"Godot_v{VERSION}-stable_export_templates.tpz"
# Upstream SHA512-SUMS.txt for the standard editor and matching templates.
PINS = {
    ENGINE + ".zip": "3b56f9fe8f0ea24c9af9ed820d6f7897664aef4aa0fba5fa8cfc2ed6022782bba1a7a1ca69b940e680b0e942b3e154c651db1609c9eb9c96f31f2fad8352193b",
    TEMPLATES: "1a9f118018565249d83751c9278940b08c1c00bf5c02951a55741a122cefed497fe7178832ec3818b3887f7adab03b0e4f07b0526080325292d2a08679f7e307",
}

# A test joins the gate by naming the output that proves it passed, on its own
# line near the top: "## CI: <regular expression>". Repeat the line to require
# several. A new test therefore never edits this file. Deleting gated tests
# cannot pass unnoticed: fewer than MIN_TRIALS fails the gate.
MIN_TRIALS = 20
PRESET = "Windows Photoreal"
# Seed, then reopen in a second process. This trial only accepts its own empty profile.
DECOR_NOTICE = "tests/AquariumDecorReadOnlyTrial.gd"


def git(*args, data=None):
    return subprocess.check_output(["git", *args], input=data, timeout=60)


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


def install(work, archives, templates=True):
    for name, expected in PINS.items():
        if name == TEMPLATES and not templates:
            continue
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
                stamp = f"{VERSION}.stable"
                if package.read("templates/version.txt").decode().strip() != stamp:
                    raise SystemExit(f"Unexpected template version; expected {stamp}")
                target = work / "data/godot/export_templates" / stamp
                target.mkdir(parents=True, exist_ok=True)
                for filename in ("windows_release_x86_64.exe", "windows_debug_x86_64.exe"):
                    (target / filename).write_bytes(package.read(f"templates/{filename}"))
            else:
                (work / ENGINE).write_bytes(package.read(ENGINE))
                (work / ENGINE).chmod(0o700)


def select_checks(project):
    """Every test that declares its proof."""
    trials = {}
    for suite in sorted((project / "tests").glob("*.gd")):
        proof = re.findall(r"(?m)^## CI: (.+?)\s*$", suite.read_text(encoding="utf-8"))
        if proof:
            trials[suite.stem] = proof
    if len(trials) < MIN_TRIALS:
        raise SystemExit(f"Only {len(trials)} gated tests, expected at least {MIN_TRIALS}")
    return trials


# Four independent runners, allocated deterministically from observed runtimes.
# Timing only influences assignment, never discovery, markers, args or limits.
TEST_SHARDS = ("tests-1", "tests-2", "tests-3", "tests-4")
LOOK_SHARDS = ("look-1", "look-2")
NATIVE_SHARD = TEST_SHARDS[0]
NATIVE_LIBRARY = "libfishing_godot.so"
NATIVE_MANIFEST = "manifest.json"
NATIVE_DESCRIPTOR = "native/fishing_godot/fishing.gdextension"
NATIVE_TARGET = "x86_64-unknown-linux-gnu"
NATIVE_RUST = "1.101.0"
NATIVE_PROOFS = (
    ("tools/CheckNative.gd", (), r"(?m)^CHECK_NATIVE ok abi=3$", "CHECK_NATIVE"),
    ("tests/RustFightTrial.gd", ("++", "--rust-fight", "--ci-smoke"),
     r"(?m)^RUST_CI_SMOKE cases=1 checks=[1-9]\d* failures=0 abi=3 captures=1 species=crucian_carp$", "RUST_CI_SMOKE"),
    ("tests/RatedGearRouteTrial.gd", ("++", "--rust-fight", "--ci-smoke"),
     r"(?m)^RATED_CI_SMOKE cases=1 checks=[1-9]\d* failures=0 abi=3 captures=1 species=pirarucu$", "RATED_CI_SMOKE"),
)


def native_json(raw):
    def unique(pairs):
        result = {}
        for key, value in pairs:
            if key in result:
                raise ValueError("duplicate native evidence key")
            result[key] = value
        return result
    def nonfinite(_):
        raise ValueError("non-finite native evidence value")
    return json.loads(raw, object_pairs_hook=unique, parse_constant=nonfinite)


def native_artifact(directory, identity):
    """Validate the exact same-run/attempt Linux cdylib, not a cached DLL."""
    if directory is None or directory.is_symlink() or not directory.is_dir():
        raise SystemExit("Missing native-fight artifact directory")
    if set(p.name for p in directory.iterdir()) != {NATIVE_LIBRARY, NATIVE_MANIFEST}:
        raise SystemExit("Missing/extra native-fight artifact files")
    manifest, library = directory / NATIVE_MANIFEST, directory / NATIVE_LIBRARY
    if any(p.is_symlink() or not p.is_file() for p in (manifest, library)):
        raise SystemExit("Non-regular native-fight artifact files")
    try:
        if manifest.stat().st_size > 4096:
            raise ValueError("oversized manifest")
        obj = native_json(manifest.read_text(encoding="utf-8"))
        expected = {"schema": 1, **{k: identity[k] for k in ("head", "tree", "run", "attempt")},
                    "target": NATIVE_TARGET, "rust": NATIVE_RUST}
        if (not isinstance(obj, dict) or set(obj) != set(expected) | {"bytes", "sha256"}
                or any(obj[k] != v or type(obj[k]) is not type(v) for k, v in expected.items())
                or type(obj["bytes"]) is not int or obj["bytes"] < 64
                or library.stat().st_size != obj["bytes"]
                or not isinstance(obj["sha256"], str) or not re.fullmatch(r"[0-9a-f]{64}", obj["sha256"])
                or file_sha(library) != obj["sha256"]):
            raise ValueError("manifest identity, size or digest mismatch")
        with library.open("rb") as f:
            elf = f.read(64)
        # ELF64 little-endian current-version x86_64 shared object.
        if (elf[:7] != b"\x7fELF\x02\x01\x01" or
                struct.unpack_from("<HHI", elf, 16) != (3, 62, 1) or
                struct.unpack_from("<H", elf, 52)[0] != 64):
            raise ValueError("not ELF64 x86-64 shared object")
    except (OSError, ValueError, TypeError, KeyError, struct.error) as exc:
        raise SystemExit(f"Invalid native-fight artifact: {exc}") from None
    return obj


def native_descriptor():
    """Use HEAD's descriptor with the Windows mapping replaced for Linux tests."""
    source = git("show", f"HEAD:{NATIVE_DESCRIPTOR}")
    if (not re.search(rb'(?m)^entry_symbol\s*=\s*"fishing_init"\s*$', source)
            or not re.search(rb'(?m)^\[libraries\]\s*$', source)
            or re.search(rb'(?m)^linux\.', source)):
        raise SystemExit("Unexpected tracked native extension descriptor")
    linux, count = re.subn(rb'(?m)^windows\.x86_64\s*=\s*"res://native/fishing_godot\.dll"[^\S\n]*$',
                           b'linux.x86_64 = "res://native/libfishing_godot.so"', source)
    if count != 1:
        raise SystemExit("Unexpected tracked Windows extension mapping")
    return linux


def native_receipt(manifest):
    return {"manifest": manifest, "descriptor_sha256": hashlib.sha256(native_descriptor()).hexdigest()}


def stage_native(work, directory, manifest):
    # The original tracked project and classic trials remain native-free. The
    # single native stage is introduced only after their existing commands.
    dest = work / "fishing_3d/native"
    if dest.exists() or dest.is_symlink():
        raise SystemExit("Native stage destination is not empty")
    dest.mkdir()
    shutil.copyfile(directory / NATIVE_LIBRARY, dest / NATIVE_LIBRARY)
    library = dest / NATIVE_LIBRARY
    if library.stat().st_size != manifest["bytes"] or file_sha(library) != manifest["sha256"]:
        raise SystemExit("Copied native-fight library differs from the verified artifact")
    descriptor = dest / "fishing.gdextension"
    descriptor.write_bytes(native_descriptor())
    # The prior editor import already prepared the classic project. Godot
    # reads this ordinary resource list on startup; don't regenerate or touch
    # the downloaded import snapshot or register extensions outside this copy.
    godot = work / "fishing_3d/.godot"
    if godot.is_symlink() or not godot.is_dir():
        raise SystemExit("Missing isolated Godot import directory")
    extensions = godot / "extension_list.cfg"
    if extensions.is_symlink() or (extensions.exists() and not extensions.is_file()):
        raise SystemExit("Unsafe isolated extension list")
    current = extensions.read_bytes() if extensions.exists() else b""
    entry = b"res://native/fishing.gdextension"
    if any(line.strip() == entry for line in current.splitlines()):
        raise SystemExit("Native extension was already registered before native stage")
    with extensions.open("ab") as f:
        if current and not current.endswith(b"\n"):
            f.write(b"\n")
        f.write(entry + b"\n")
    receipt = native_receipt(manifest)
    if file_sha(descriptor) != receipt["descriptor_sha256"]:
        raise SystemExit("Native descriptor differs from expected HEAD-derived content")
    return receipt



def shard_trials(trials, only):
    """The trials of one shard; every trial for any other phase."""
    if only not in TEST_SHARDS:
        return trials
    # Longest estimated jobs first; reserve time for native and notice phases.
    # Unknown/new tests still participate and receive a conservative estimate.
    weights = json.loads(Path(__file__).with_name("trial_timings.json").read_text(encoding="utf-8"))["seconds"]
    loads = [30, 0, 0, 20]
    assigned = [set() for _ in TEST_SHARDS]
    for name in sorted(trials, key=lambda n: (-weights.get(n, 30), n)):
        index = min(range(len(TEST_SHARDS)), key=lambda i: (loads[i], i))
        assigned[index].add(name)
        loads[index] += weights.get(name, 30)
    # Retain the original name order within every runner.
    return {name: trials[name] for name in trials if name in assigned[TEST_SHARDS.index(only)]}


# The sea swell lives twice: maps/Swell.gdshaderinc draws it, MapBase.swell_at
# puts the bobber and the floats on it. Both build it from SWELL_* constants.
SWELL_SHADER = "maps/Swell.gdshaderinc"
SWELL_SCRIPT = "maps/MapBase.gd"
CONSTRUCTOR = re.compile(r"\b(?:vec|Vector)[234]\s*\(")
NUMBER = re.compile(r"-?(?:\d+\.\d*|\.\d+|\d+)(?:[eE]-?\d+)?")


SHADER_COMMENT = re.compile(r"//[^\n]*|/\*.*?\*/", re.S)
# A GDScript string is matched first so a `#` inside it is not taken for a
# comment; the callback keeps strings and drops comments.
SCRIPT_TOKEN = re.compile(r'''"""(?:\\.|(?!""")[\s\S])*"""|\'\'\'(?:\\.|(?!\'\'\')[\s\S])*\'\'\''''
                          r'''|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'|#[^\n]*''')


def strip_shader_comments(text):
    """Shader code without its `//` and `/* */` comments."""
    return SHADER_COMMENT.sub("", text)


def strip_gdscript_comments(text):
    """GDScript without its `#` comments; strings, triple-quoted ones too, stay."""
    return SCRIPT_TOKEN.sub(lambda m: "" if m.group().startswith("#") else m.group(), text)


# Every kind of GDScript string with a `#` inside it, each followed by a
# comment; a `#` before an escaped quote is what tells whether the escape is
# read as part of the string.
SCRIPT_SAMPLE = "\n".join((
    'a = b // c + SWELL_A # SWELL_B',
    's = "#SWELL_C" + \'#\' # x',
    't = "#a\\"SWELL_D" + \'#a\\\'SWELL_E\' # y',
    'u = """\n# SWELL_F\n""" + \'\'\'\n# SWELL_G\n\'\'\' # z',
    'v = """a\\""" # SWELL_H\n""" + \'\'\'a\\\'\'\' # SWELL_I\n\'\'\' # w',
))
# The sample with its five comments gone and every string kept, written out
# so the expectation does not share a pattern with the code under test.
SCRIPT_KEPT = "\n".join((
    'a = b // c + SWELL_A ',
    's = "#SWELL_C" + \'#\' ',
    't = "#a\\"SWELL_D" + \'#a\\\'SWELL_E\' ',
    'u = """\n# SWELL_F\n""" + \'\'\'\n# SWELL_G\n\'\'\' ',
    'v = """a\\""" # SWELL_H\n""" + \'\'\'a\\\'\'\' # SWELL_I\n\'\'\' ',
))


def comment_self_test():
    """The stripping itself, so a change to it cannot quietly pass or fail
    the swell check."""
    shader = strip_shader_comments("#define A 1\nx = SWELL_A; // SWELL_B\ny /* SWELL_C\n */ = 2;")
    script = strip_gdscript_comments(SCRIPT_SAMPLE)
    # The whole output, so a string split in the wrong place fails here even
    # when its pieces happen to print the same text.
    expect = (shader == "#define A 1\nx = SWELL_A; \ny  = 2;", script == SCRIPT_KEPT)
    if not all(expect):
        raise SystemExit(f"comment stripping broke: shader {shader!r}, script {script!r}")


# The swash lives twice the same way: maps/Swash.gdshaderinc draws it (the
# photoreal water's edge and the ground's wet film), MapBase.swash_at gives
# its height to scripts (the kit preview picks its two moments by it). Its
# SWASH_DRY only shades the film, so GDScript has no copy of it.
SWASH_SHADER = "maps/Swash.gdshaderinc"
SWASH_SKIP = {"SWASH_DRY"}


def swell_twins(project):
    """The swell's SWELL_* constants are the same in the shader and in GDScript."""
    twins(project, "SWELL", SWELL_SHADER, 8, ("float h(", None), ("func swell_at(", "static func _s_fract("))


def swash_twins(project):
    """The swash's SWASH_* constants are the same in the shader and in GDScript."""
    twins(project, "SWASH", SWASH_SHADER, 2, ("vec2 swash_lap(", None), ("func swash_at(", "func blade_clump("), SWASH_SKIP)


def twins(project, prefix, shader_path, least, shader_span, script_span, skip=frozenset()):
    """A set of PREFIX_* constants is the same in a shader include and in
    MapBase, and both sides' formulas use every one of them."""
    shader = dict(re.findall(rf"(?m)^const\s+(?:float|vec[234])\s+({prefix}_\w+)\s*=\s*([^;]+);",
                             (project / shader_path).read_text(encoding="utf-8")))
    shader = {k: v for k, v in shader.items() if k not in skip}
    script = dict(re.findall(rf"(?m)^const\s+({prefix}_\w+)\s*:?=\s*([^#\n]+)",
                             (project / SWELL_SCRIPT).read_text(encoding="utf-8")))
    if len(shader) < least or shader.keys() != script.keys():
        raise SystemExit(f"{prefix}_* constants differ: shader {sorted(shader)} vs script {sorted(script)}")
    # The formulas must use every constant on both sides, so a number written
    # back into one of them as a literal fails here too.
    # Each formula runs from a line that starts with `start` up to one that
    # starts with `stop`, or to the end of the file. A name left only in a
    # comment does not count as used; each file strips its own language's
    # comments, since `//` divides in GDScript and `#` starts a GLSL directive.
    comment_self_test()
    for label, (start, stop), gdscript in (
            (shader_path, shader_span, False),
            (SWELL_SCRIPT, script_span, True)):
        text = (project / label).read_text(encoding="utf-8")
        begin = re.search(rf"(?m)^{re.escape(start)}", text)
        if not begin:
            raise SystemExit(f'{label}: start marker "{start}" not found')
        body = text[begin.start():]
        if stop:
            end = re.search(rf"(?m)^{re.escape(stop)}", body)
            if not end:
                raise SystemExit(f'{label}: end marker "{stop}" not found')
            body = body[:end.start()]
        body = (strip_gdscript_comments if gdscript else strip_shader_comments)(body)
        unused = [name for name in sorted(shader) if not re.search(rf"\b{name}\b", body)]
        if unused:
            raise SystemExit(f"{label}: the {prefix.lower()} formulas do not use {unused}")
    for name in sorted(shader):
        a = [float(v) for v in NUMBER.findall(CONSTRUCTOR.sub("", shader[name]))]
        b = [float(v) for v in NUMBER.findall(CONSTRUCTOR.sub("", script[name]))]
        if len(a) != len(b) or any(abs(x - y) > 1e-9 for x, y in zip(a, b)):
            raise SystemExit(f"{name} differs: {shader_path} {a} vs {SWELL_SCRIPT} {b}")
    print(f"{prefix}_TWINS {len(shader)} constants match")


# Folders tools/ShaderCheck.gd leaves out (besides hidden ones); keep in step.
SHADER_SKIP_DIRS = {"addons", "export", "build"}


def shader_files(project):
    """Count the .gdshader files tools/ShaderCheck.gd collects, so the gate
    knows how many Forward+ must draw. Prints the list, so a count that
    doesn't match shows which file is the cause."""
    names = []
    for folder, dirs, files in os.walk(project):
        dirs[:] = [d for d in dirs if not d.startswith(".") and d not in SHADER_SKIP_DIRS]
        names += [str((Path(folder) / name).relative_to(project)) for name in files if name.endswith(".gdshader")]
    if not names:
        raise SystemExit("No shaders found for the shader check")
    print(f"SHADER_FILES total={len(names)}")
    for name in sorted(names):
        print(f"  {name}")
    return len(names)


# Contact sheets on the software GPU, so a change to how fish and nature are
# drawn can be looked at, not only compiled: tools/fish/preview.gd for a
# scaled carp, a bass, a silver needlefish and a mackerel, and
# tools/scenery/nature_preview.gd for the nature kit, and
# tools/scenery/place_kit_preview.gd for the kit placed at each of
# LOOK_PLACES (MapBase.waterside_kit).
LOOK_FISH = (1, 12, 65, 131)
LOOK_PLACES = (("sanbit_reservoir", "sanbit_kit"), ("fuji_lake", "fuji_kit"), ("solgae_bend", "solgae_kit"),
               ("mist_valley", "mist_kit"), ("amazon_blackwater", "amazon_kit"),
               ("casimbu_riffle", "casimbu_kit"), ("tidal_flat", "tidal_kit"),
               ("estuary_breakwater", "estuary_kit"))
# The virtual screen for every Godot run; it fits tools/fish/preview.gd's
# 2000x1000 contact sheet, so grow it with the sheet.
SCREEN = "2048x1152x24"
# The window ShaderCheck.gd gets, instead of the project's 1280x720 base.
# It sets no size of its own, so the window is the project's base viewport
# (16:9), and only the camera fits the quads in view: the camera is placed
# from the vertical field of view alone, so the same 16:9 view at 640x360
# keeps every quad and the one canvas tile on screen (stretch "canvas_items"
# keeps the 2D canvas 1280x720 units whatever the window), with a quarter of
# the pixels for the software renderer to fill. The look sheets are left out:
# each sets its own viewport (2000x1000, 2000x2000, ...) because the PNG is
# what is reviewed, and fish/preview.gd sizes its own window to 2000x1000.
SHADER_RESOLUTION = "640x360"
# The places whose maps/photoreal look gives their shore a swash and wet rim
# (a "kit", or a "shore" without one), checked built whole by
# tools/scenery/shore_swash_preview.gd. Found the way that script finds them,
# so a new place needs no list here.
SHORE_PLACES = tuple(sorted(
    path.stem for path in (Path(__file__).resolve().parent.parent / "fishing_3d/maps/photoreal").glob("*.json")
    if any(isinstance(json.loads(path.read_text(encoding="utf-8")).get(key), dict) for key in ("kit", "shore"))))


def kit_asks(place):
    """Whether a place's kit asks for cover (plants) and for pieces (rocks or
    wood), read from its maps/photoreal look: the sheet must count just what
    is asked for, and a place that dresses its banks some other way has no
    sheet at all."""
    look = Path(__file__).resolve().parent.parent / "fishing_3d/maps/photoreal" / f"{place}.json"
    kit = json.loads(look.read_text(encoding="utf-8")).get("kit") or {}
    return bool(kit.get("cover")), int((kit.get("rocks") or {}).get("count", 0)) > 0 or bool(kit.get("wood"))


def gate_env(work):
    """The environment for the gate's Godot runs: a throwaway HOME and user
    data under the work folder, and Mesa's shader cache folder where the
    caller named one (MESA_SHADER_CACHE_DIR), kept outside that HOME so the
    software renderer's compiled shaders carry over to the next run."""
    env = {"HOME": str(work), "XDG_DATA_HOME": str(work / "data"),
           "PATH": os.defpath, "LANG": "C.UTF-8"}
    mesa_cache = os.environ.get("MESA_SHADER_CACHE_DIR")
    if mesa_cache:
        Path(mesa_cache).mkdir(parents=True, exist_ok=True)
        env["MESA_SHADER_CACHE_DIR"] = mesa_cache
    return env


def restore_import_cache(work, cache):
    """Start the work copy with the .godot import cache carried from an
    earlier run (--import-cache). Godot still checks every imported file
    against its source's hash, so a cache from another commit only saves
    re-importing the files that did not change."""
    if not cache.is_dir() or not any(cache.iterdir()):
        print(f"Import cache {cache}: nothing carried over yet", flush=True)
        return
    stamp = cache / ".gate-engine"
    if not stamp.is_file() or stamp.read_text(encoding="utf-8").strip() != BUILD:
        raise SystemExit(f"Not a {BUILD} gate cache: {cache}; use a new empty directory")
    shutil.copytree(cache, work / "fishing_3d/.godot", dirs_exist_ok=True)
    print(f"Import cache {cache}: restored", flush=True)


def keep_import_cache(work, cache):
    """Write the .godot this run imported back to the cache folder for the
    next run. Entries an older tree left behind are harmless: Godot ignores
    them and re-imports by the source file's own hash."""
    source = work / "fishing_3d/.godot"
    if not source.is_dir():
        return
    cache.mkdir(parents=True, exist_ok=True)
    shutil.copytree(source, cache, dirs_exist_ok=True)
    (cache / ".gate-engine").write_text(BUILD + "\n", encoding="utf-8")
    print(f"Import cache {cache}: kept", flush=True)


# Schema v2 is exact-project only: 4.8 rewrites tracked importer recipes in
# the disposable source tree. A .godot directory alone is not a warm import.
def file_sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def regular_files(root, *, omit_cache=False):
    if root.is_symlink() or not root.is_dir():
        raise SystemExit(f"Missing or unsafe import snapshot directory: {root}")
    files = {}
    for folder, dirs, names in os.walk(root):
        folder = Path(folder)
        if omit_cache and folder == root and ".godot" in dirs:
            dirs.remove(".godot")
        for name in dirs + names:
            f = folder / name
            if f.is_symlink() or (name in names and not f.is_file()):
                raise SystemExit(f"Non-regular import snapshot entry: {f}")
        for name in names:
            f = folder / name
            files[f.relative_to(root).as_posix()] = f
    return files


def recipes(project):
    return {key: path for key, path in regular_files(project, omit_cache=True).items()
            if key.endswith(".import")}


def project_tree():
    return git("rev-parse", "HEAD:fishing_3d").decode().strip()


def snapshot_import(work, cache, original, tree):
    project = work / "fishing_3d"
    generated = recipes(project)
    if not original or generated.keys() != original.keys():
        raise SystemExit("Godot changed the import recipe inventory")
    # Only completed, validated --import output can be published. Include
    # every generated file so missing/truncated/stale cache payloads fail.
    data = regular_files(project / ".godot")
    if "editor/filesystem_cache10" not in data or not any(k.startswith("imported/") for k in data):
        raise SystemExit("Incomplete Godot import output")
    rows = {}
    for name, path in generated.items():
        raw = path.read_bytes()
        rows[name] = [original[name], hashlib.sha256(raw).hexdigest(), raw.decode("utf-8")]
    manifest = {"version": 2, "build": BUILD, "tree": tree, "recipes": rows,
                "data": {name: file_sha(path) for name, path in data.items()}}
    cache.mkdir(parents=True, exist_ok=False)
    shutil.move(project / ".godot", cache / "data")
    (cache / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=True), encoding="ascii")
    rewritten = sum(original != derived for original, derived, _ in rows.values())
    print(f"Published exact import snapshot: {tree}, {rewritten}/{len(rows)} recipes rewritten, {len(data)} cache files", flush=True)


def restore_snapshot(work, cache, tree):
    # Validate the entire set before writing anything. Destination names come
    # only from this clean staged checkout; JSON keys never select targets.
    project = work / "fishing_3d"
    manifest = cache / "manifest.json"
    if (cache.is_symlink() or not cache.is_dir() or {p.name for p in cache.iterdir()} != {"data", "manifest.json"}
            or manifest.is_symlink() or not manifest.is_file() or manifest.stat().st_size > 32 * 1024 * 1024):
        raise SystemExit("Missing or unsafe exact import snapshot")
    def unique(pairs):
        result = dict(pairs)
        if len(result) != len(pairs):
            raise ValueError("duplicate JSON key")
        return result
    try:
        meta = json.loads(manifest.read_bytes(), object_pairs_hook=unique)
        if (set(meta) != {"version", "build", "tree", "recipes", "data"} or meta["version"] != 2
                or meta["build"] != BUILD or meta["tree"] != tree):
            raise ValueError("schema, engine or project tree")
        local, data = recipes(project), regular_files(cache / "data")
        if (not local or set(meta["recipes"]) != local.keys() or set(meta["data"]) != data.keys()
                or "editor/filesystem_cache10" not in data or not any(k.startswith("imported/") for k in data)
                or (project / ".godot").exists() or (project / ".godot").is_symlink()):
            raise ValueError("inventory or destination")
        for name, path in local.items():
            original, derived, contents = meta["recipes"][name]
            if file_sha(path) != original or hashlib.sha256(contents.encode("utf-8")).hexdigest() != derived:
                raise ValueError(f"recipe mismatch: {name}")
        for name, path in data.items():
            if file_sha(path) != meta["data"][name]:
                raise ValueError(f"cache file mismatch: {name}")
    except (ValueError, KeyError, TypeError, AttributeError) as e:
        raise SystemExit(f"Invalid exact import snapshot: {e}") from None
    shutil.copytree(cache / "data", project / ".godot")
    for name, path in local.items():
        original, derived, contents = meta["recipes"][name]
        if original != derived:
            path.write_bytes(contents.encode("utf-8"))
    print(f"Restored exact import snapshot: {tree}, {len(local)} recipes, {len(data)} cache files", flush=True)


# ShaderCheck can spend many minutes in its first renderer frame. Unlike the
# other commands, stream this one so an externally stopped runner leaves the
# last stage and process sample in the job log. Never treat a heartbeat as a
# pass; the original full-count marker and zero-error/zero-exit rules remain.
SHADER_HEARTBEAT_SECONDS = 30
SHADER_LINE_LIMIT = 256 * 1024  # characters; reject oversized diagnostic lines


def shader_process_stats(group):
    """Current Linux process-group sample, not runner-wide memory or total CPU.

    RSS is a sum of resident pages (shared pages can be counted twice), and
    CPU time is the sum for currently visible group members, not elapsed time
    or lifetime group CPU after an exited member disappears.
    """
    try:
        ticks, page = os.sysconf("SC_CLK_TCK"), os.sysconf("SC_PAGE_SIZE")
        pids = os.listdir("/proc")
    except (OSError, ValueError):
        return None
    count = cpu = rss = 0
    godot_count = godot_cpu = godot_rss = 0
    for pid in pids:
        if not pid.isdecimal():
            continue
        try:
            stat = (Path("/proc") / pid / "stat").read_text(errors="replace")
            fields = stat[stat.rfind(")") + 2:].split()
            if int(fields[2]) != group or fields[0] == "Z":
                continue
            used = int(fields[11]) + int(fields[12])
            resident = max(0, int(fields[21]))
        except (OSError, ValueError, IndexError):
            continue  # a process exited or is not readable
        count += 1
        cpu += used
        rss += resident
        if stat[stat.find("(") + 1:stat.rfind(")")].startswith("Godot"):
            godot_count += 1
            godot_cpu += used
            godot_rss += resident
    if not count:
        return None
    return {"members": count, "cpu_live_s": cpu / ticks, "rss_bytes_sum": rss * page,
            "godot_members": godot_count, "godot_cpu_live_s": godot_cpu / ticks,
            "godot_rss_bytes_sum": godot_rss * page}


def shader_process_sample(group):
    stats = shader_process_stats(group)
    if stats is None:
        return None
    return (f"members={stats['members']} group_cpu_live_s={stats['cpu_live_s']:.1f} "
            f"group_rss_mib_sum={stats['rss_bytes_sum'] / 1048576:.1f} "
            f"godot_members={stats['godot_members']} godot_cpu_live_s={stats['godot_cpu_live_s']:.1f} "
            f"godot_rss_mib_sum={stats['godot_rss_bytes_sum'] / 1048576:.1f}")


# xvfb-run sends its server SIGTERM in its EXIT trap without waiting.
# An exited wrapper does not prove its group has exited. Use a short cleanup
# interval within the existing shared deadline, without ignoring live or
# zombie members; the gate must get ESRCH before accepting the next group.
SHADER_CLEANUP_SECONDS = 3.0


def child_subreaper(value=None):
    """Get/optionally set this Linux process's own subreaper flag."""
    prctl = ctypes.CDLL(None, use_errno=True).prctl
    prctl.argtypes = [ctypes.c_int, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_ulong]
    prctl.restype = ctypes.c_int
    previous = ctypes.c_int()
    if prctl(37, ctypes.addressof(previous), 0, 0, 0) != 0:  # PR_GET_CHILD_SUBREAPER
        raise SystemExit(f"Cannot read child subreaper flag (errno {ctypes.get_errno()})")
    if value is not None and value != previous.value and prctl(36, value, 0, 0, 0) != 0:  # PR_SET_CHILD_SUBREAPER
        raise SystemExit(f"Cannot set child subreaper flag (errno {ctypes.get_errno()})")
    return previous.value


def group_members(group):
    """Diagnostic only: include zombies and distinguish unreadable samples.
    Never use a missing /proc row as proof of group exit."""
    members, unreadable = [], 0
    try:
        entries = os.listdir("/proc")
    except OSError:
        return {"status": "unavailable", "members": []}
    for pid in entries:
        if not pid.isdecimal():
            continue
        try:
            stat = (Path("/proc") / pid / "stat").read_text(errors="replace")
            end = stat.rfind(")")
            fields = stat[end + 2:].split()
            if int(fields[2]) == group:
                members.append({"pid": int(pid), "ppid": int(fields[1]), "pgid": int(fields[2]),
                                "state": fields[0], "name": stat[stat.find("(") + 1:end]})
        except FileNotFoundError:
            continue  # exited during enumeration
        except (OSError, ValueError, IndexError):
            unreadable += 1
    return {"status": "partial" if unreadable else "ok", "unreadable": unreadable,
            "members": sorted(members, key=lambda x: x["pid"])}


def settle_shader_group(group, deadline, log, sample=None):
    """After the Popen leader is reaped, reap only adopted children in this
    owned PGID. Successful proof is the kernel reporting no such group."""
    started = time.monotonic()
    log("begin", group_members(group))
    reaped = []
    while True:
        try:
            while True:
                pid, status = os.waitpid(-group, os.WNOHANG)
                if pid == 0:
                    break
                reaped.append({"pid": pid, "wait_status": status})
        except ChildProcessError:
            pass  # no adopted children, not a group-empty proof
        try:
            os.killpg(group, 0)
        except ProcessLookupError:
            log("empty", {"elapsed_s": time.monotonic() - started, "reaped": reaped,
                          **group_members(group)})
            return True
        except OSError as error:
            log("failed", {"reason": "kernel_probe", "errno": error.errno, **group_members(group)})
            return False
        if time.monotonic() >= deadline:
            log("failed", {"reason": "deadline", "elapsed_s": time.monotonic() - started,
                           "reaped": reaped, **group_members(group)})
            return False
        if sample is not None:
            sample(group)
        time.sleep(min(.025, max(0, deadline - time.monotonic())))


def stream_shader_check(command, *, cwd, env, limit, marker,
                        heartbeat=SHADER_HEARTBEAT_SECONDS, line_limit=SHADER_LINE_LIMIT,
                        raw_path=None, guard_path=None, guarded=False, shard=False, absolute_deadline=None, group_scope=None):
    """Stream each child line once; keep only bounded line state and counters.

    Decode partial UTF-8 and CRLF like text-mode subprocess.run. A too-long
    line fails closed (even if otherwise a passing marker appears). Separate
    the child process group solely for sampling and timeout cleanup; never
    change the requested timeout or accept an absent/duplicate/malformed
    final marker.
    """
    started = time.monotonic()
    deadline = min(started + limit, absolute_deadline) if absolute_deadline is not None else started + limit
    next_beat = started
    decoder = io.IncrementalNewlineDecoder(codecs.getincrementaldecoder("utf-8")("replace"), True)
    buffer = ""
    dropping = False
    oversized = errors = matches = malformed = 0
    report = ""

    def line(raw):
        nonlocal errors, matches, malformed, report
        clean = re.sub(r"\x1b\[[\d;]*m", "", raw)
        # Do not let an engine log line become a GitHub Actions command.
        print(clean.replace("::", ": :"), flush=True)
        errors += "ERROR:" in clean
        if combined_marker(clean) or clean.lstrip().startswith(GROUP_MARKERS):
            if re.fullmatch(marker, clean):
                matches += 1
                report = clean
            else:
                malformed += 1

    def consume(text, final=False):
        nonlocal buffer, dropping, oversized
        pieces = text.split("\n")
        for index, piece in enumerate(pieces):
            complete = index < len(pieces) - 1 or final
            if not dropping:
                if len(buffer) + len(piece) > line_limit:
                    oversized += 1
                    print(f"SHADER_GATE oversized child line (>{line_limit} characters); failing gate", flush=True)
                    buffer = ""
                    dropping = True
                else:
                    buffer += piece
            if complete:
                if not dropping and (buffer or not final):
                    line(buffer)
                buffer = ""
                dropping = False

    # A runner may send SIGTERM to the Python parent. Retain shell exit 143
    # and clean up only the isolated command group before leaving. SIGKILL
    # cannot be handled; all lines/heartbeats already printed are still useful.
    class Terminated(Exception):
        pass

    def on_term(_signum, _frame):
        raise Terminated()

    previous_term = None
    proc = None
    raw_file = guard_file = None
    raw_bytes = 0
    lingering = False
    shard_group_empty = False
    previous_subreaper = None
    next_sample = started
    eof = timed_out = False

    def guard_record(row):
        if group_scope is not None:
            row = {**row, "group_scope": group_scope}
        if guard_file is not None:
            guard_file.write(json.dumps(row) + "\n")
            guard_file.flush()
            os.fsync(guard_file.fileno())
        # Console heartbeat stays periodic for readable logs; resource limits
        # also have their own explicit stop message.
        if row["kind"] == "preflight":
            print("SHADER_MEMORY_PREFLIGHT", json.dumps(row), flush=True)

    def cleanup_log(stage, details):
        row = {"stage": stage, "wrapper_rc": proc.returncode if proc is not None else None, **details}
        print("SHADER_GROUP_CLEANUP", json.dumps(row), flush=True)
        if stage == "failed":
            # Persist failure details in the partial resource artifact. Such a
            # row cannot appear in a successful verify_guard receipt.
            guard_record({"kind": "cleanup_failure", **row})

    def cleanup_sample(group):
        # Continue the same RSS/headroom guard during natural shutdown.
        nonlocal next_sample
        now = time.monotonic()
        if now < next_sample:
            return
        next_sample = now + 1
        stats = shader_process_stats(group)
        if stats is None:
            details = group_members(group)
            if details["status"] != "ok" or any(r["state"] != "Z" for r in details["members"]):
                cleanup_log("failed", {"reason": "sampler_unavailable", **details})
                raise SystemExit("Shader cleanup resource sample unavailable")
            return  # only no live members observed; still require kernel ESRCH
        try:
            available = memory_headroom()
        except SystemExit:
            cleanup_log("failed", {"reason": "headroom_unavailable", **group_members(group)})
            raise
        guard_record({"kind": "sample", "elapsed_s": round(now - started, 3), **stats, **available})
        if stats["rss_bytes_sum"] > SHADER_RSS_LIMIT or available["effective_available"] < SHADER_RESERVE:
            cleanup_log("failed", {"reason": "resource_limit", **group_members(group)})
            raise SystemExit("Shader sampled RSS/headroom watchdog stopped renderer cleanup")

    try:
        if raw_path is not None:
            raw_file = raw_path.open("xb", buffering=0)
        if guard_path is not None:
            guard_file = guard_path.open("x", encoding="utf-8")
        if guarded:
            diagnostics = {}
            try:
                available = memory_headroom(diagnostics=diagnostics)
            except SystemExit:
                guard_record({"kind": "preflight", **diagnostics, "status": "unavailable",
                              "rss_limit": SHADER_RSS_LIMIT, "reserve": SHADER_RESERVE})
                raise
            insufficient = available["effective_available"] < SHADER_RSS_LIMIT + SHADER_RESERVE
            guard_record({"kind": "preflight", **diagnostics, **available,
                          "status": "insufficient" if insufficient else "sufficient",
                          "rss_limit": SHADER_RSS_LIMIT, "reserve": SHADER_RESERVE})
            if insufficient:
                raise SystemExit("Shader memory preflight insufficient effective headroom")
        if threading.current_thread() is threading.main_thread():
            previous_term = signal.getsignal(signal.SIGTERM)
            signal.signal(signal.SIGTERM, on_term)
        if shard:
            # The gate is sequential; adopt orphaned descendants from this
            # renderer only while it runs, then restore our previous flag.
            previous_subreaper = child_subreaper()
            child_subreaper(1)
        if time.monotonic() >= deadline:
            raise SystemExit("Shared shader wall budget exhausted before renderer launch")
        proc = subprocess.Popen(command, cwd=cwd, env=env, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, start_new_session=True)
        with selectors.DefaultSelector() as selector:
            selector.register(proc.stdout, selectors.EVENT_READ)
            while not (eof and proc.poll() is not None):
                now = time.monotonic()
                if now >= deadline:
                    timed_out = True
                    break
                if guarded and now >= next_sample and proc.poll() is None:
                    stats = shader_process_stats(proc.pid)
                    if stats is None and proc.poll() is None:
                        raise SystemExit("Shader resource sample unavailable; stopping")
                    if stats is not None:
                        available = memory_headroom()
                        guard_record({"kind": "sample", "elapsed_s": round(now - started, 3), **stats, **available})
                        if stats["rss_bytes_sum"] > SHADER_RSS_LIMIT or available["effective_available"] < SHADER_RESERVE:
                            print("SHADER_MEMORY_STOP", json.dumps({**stats, **available}), flush=True)
                            raise SystemExit("Shader sampled RSS/headroom watchdog stopped renderer")
                    next_sample = now + 1
                if now >= next_beat:
                    sample = shader_process_sample(proc.pid) or "sample=unavailable"
                    if raw_file is not None:
                        os.fsync(raw_file.fileno())
                    print(f"SHADER_GATE_HEARTBEAT elapsed_s={now - started:.1f} "
                          f"limit_s={limit} {sample}", flush=True)
                    next_beat = now + heartbeat
                wait = max(0, min(deadline - now, next_beat - now, 1.0))
                for key, _ in selector.select(wait):
                    chunk = os.read(key.fd, 65536)
                    if chunk:
                        if raw_file is not None:
                            raw_file.write(chunk)
                            raw_bytes += len(chunk)
                            if raw_bytes > LOG_LIMIT:
                                raise SystemExit("Shader raw log exceeded evidence bound")
                        consume(decoder.decode(chunk))
                    else:
                        selector.unregister(key.fileobj)
                        eof = True
                        consume(decoder.decode(b"", final=True), final=True)
        if guarded and not shard and not timed_out and proc.poll() is not None and shader_process_stats(proc.pid) is not None:
            # A wrapper with a still-live child is not a completed check.
            lingering = True
            raise SystemExit("Shader wrapper left a live process group")
        if shard and not timed_out and eof and proc.poll() is not None:
            settle = min(deadline, time.monotonic() + SHADER_CLEANUP_SECONDS)
            shard_group_empty = settle_shader_group(proc.pid, settle, cleanup_log, cleanup_sample if guarded else None)
            if not shard_group_empty:
                lingering = True
                raise SystemExit("Renderer process group still exists or cannot prove exit")
            elapsed = time.monotonic() - started
            if time.monotonic() > deadline:
                raise SystemExit("Shader group exceeded remaining wall budget")
            if proc.returncode == 0:
                guard_record({"kind": "group_exit", "elapsed_s": elapsed, "exit": 0, "group_empty": True})
        if timed_out:
            if not eof:
                # Retain the last partial child line even if it never emitted
                # a newline before the deadline.
                consume(decoder.decode(b"", final=True), final=True)
            print(f"SHADER_GATE_TIMEOUT elapsed_s={time.monotonic() - started:.1f} "
                  f"errors={errors} markers={matches} malformed={malformed} oversized={oversized}", flush=True)
            raise SystemExit(f"Godot gate failed (no exit after {limit} s)")
    except Terminated:
        print(f"SHADER_GATE_INTERRUPTED signal=SIGTERM elapsed_s={time.monotonic() - started:.1f}",
              flush=True)
        raise SystemExit(128 + signal.SIGTERM) from None
    finally:
        # In particular, xvfb-run is a wrapper: kill its own group on timeout
        # or exception so a child holding the pipe cannot leave a renderer.
        try:
            if proc is not None:
                if lingering or not eof or proc.poll() is None or (shard and not shard_group_empty):
                    # Even an already-exited, unsuccessful wrapper can leave
                    # a descendant that closed its pipes. A missing sample
                    # cannot prove the owned group is gone.
                    if shard:
                        cleanup_log("aborting", group_members(proc.pid))
                    try:
                        os.killpg(proc.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                proc.stdout.close()
                proc.wait()
                if shard and not shard_group_empty:
                    # Error paths already failed. Reap our adopted children
                    # after SIGKILL, bounded by the original deadline.
                    settle_shader_group(proc.pid, min(deadline, time.monotonic() + 1), cleanup_log)
        finally:
            try:
                if previous_subreaper is not None:
                    child_subreaper(previous_subreaper)
            finally:
                if previous_term is not None:
                    signal.signal(signal.SIGTERM, previous_term)
                for output in (raw_file, guard_file):
                    if output is not None:
                        output.flush()
                        os.fsync(output.fileno())
                        output.close()
    print(f"SHADER_GATE_EXIT elapsed_s={time.monotonic() - started:.1f} "
          f"exit={proc.returncode} errors={errors} markers={matches} "
          f"malformed={malformed} oversized={oversized}", flush=True)
    if proc.returncode or errors or matches != 1 or malformed or oversized:
        raise SystemExit(f"Godot gate failed (exit {proc.returncode}, errors {errors}, "
                         f"shader markers {matches}, malformed {malformed}, oversized {oversized})")
    return report


REQUIRED_PHASES = (*TEST_SHARDS, "shader-check", *LOOK_SHARDS, "export")
# Local combined Classic and look commands retain their unsplit behavior.
INDEPENDENT_PHASES = ("tests", "look", *REQUIRED_PHASES)
LOG_LIMIT = 16 * 1024 * 1024
MIB = 1024 * 1024
SHADER_RSS_LIMIT = 10 * 1024 * MIB
SHADER_RESERVE = 2 * 1024 * MIB


def file_sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def atomic_json(path, data):
    tmp = path.with_suffix(".tmp")
    with tmp.open("x", encoding="utf-8") as f:
        json.dump(data, f, indent=2)
        f.write("\n")
        f.flush()
        os.fsync(f.fileno())
    os.replace(tmp, path)
    fd = os.open(path.parent, os.O_RDONLY | os.O_DIRECTORY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def gate_identity():
    head = git("rev-parse", "HEAD").decode().strip()
    tree = git("rev-parse", "HEAD^{tree}").decode().strip()
    run, attempt = os.environ.get("GITHUB_RUN_ID", ""), os.environ.get("GITHUB_RUN_ATTEMPT", "")
    if subprocess.run(["git", "diff", "--quiet", "HEAD", "--", "ci", ".github/workflows/godot-desktop.yml"], timeout=60).returncode:
        raise SystemExit("Evidence checkout CI source differs from HEAD")
    if head != os.environ.get("GITHUB_SHA") or not re.fullmatch(r"[0-9a-f]{40}", head) or not all(re.fullmatch(r"[1-9]\d*", x) for x in (run, attempt)):
        raise SystemExit("Evidence requires exact event SHA, run ID and attempt")
    return {"head": head, "tree": tree, "run": run, "attempt": attempt, "engine": BUILD}


def step_plan(work, look, default_env, args, marker=None, limit=180, env=None,
              display=False, show=None, stream_shader=False, guarded_shader=False, group=None):
    def canon(value):
        value = str(value)
        for root, token in ((look, "$LOOK"), (work, "$WORK")):
            if root is not None and (value == str(root) or value.startswith(str(root) + "/")):
                return token + value[len(str(root)):]
        return value
    result = {"args": [canon(a) for a in args], "markers": [marker] if isinstance(marker, str) else marker or [],
            "limit": limit, "display": display, "show": [show] if isinstance(show, str) else show or [],
            "stream_shader": stream_shader, "guarded_shader": guarded_shader,
            "data_home": canon((default_env if env is None else env)["XDG_DATA_HOME"])}
    if group is not None:
        result["group"] = group
    return result


# Authoritative inventory comes from ShaderCheck itself. The checked-out
# files independently witness its completeness; they never select a different
# shard or supply a fallback catalog.
GROUPS = 4
GROUP_BUDGET = 1648
GROUP_MARKERS = ("SHADER_GROUP_PASS", "SHADER_DIAG_PASS")


def combined_marker(line):
    # A bare token or a wrong whitespace separator is also an ambiguous
    # terminal claim. Do not confuse normal progress/time/inventory keys.
    return bool(re.match(r"SHADER_CHECK(?:\s|$)", line.lstrip()))
GROUP_MODES = {"spatial": 0, "canvas_item": 1, "particles": 2, "sky": 3, "fog": 4}


def checked_shader_paths(project):
    result = {}
    for folder, dirs, files in os.walk(project):
        dirs[:] = [d for d in dirs if not d.startswith(".") and d not in SHADER_SKIP_DIRS]
        for name in files:
            if name.endswith(".gdshader"):
                f = Path(folder) / name
                mode = re.search(r"(?m)^\s*shader_type\s+(\w+)\s*;", f.read_text(encoding="utf-8"))
                if not mode or mode[1] not in GROUP_MODES:
                    raise SystemExit(f"Unrecognized shader mode: {f}")
                result["res://" + f.relative_to(project).as_posix()] = GROUP_MODES[mode[1]]
    if len(result) < GROUPS:
        raise SystemExit("Not enough shaders for four nonempty groups")
    return dict(sorted(result.items()))


def catalog_digest(paths):
    return hashlib.sha256("\n".join(paths).encode("utf-8")).hexdigest()


def catalog_paths(log, expected):
    lines = [x for x in log.splitlines() if x.lstrip().startswith("SHADER_GROUP_CATALOG")]
    try:
        if len(lines) != 1 or not lines[0].startswith("SHADER_GROUP_CATALOG "):
            raise ValueError("absent/duplicate/malformed catalog")
        paths = json.loads(lines[0].split(" ", 1)[1])
        if paths != list(expected):
            raise ValueError("wrong catalog, order or path inventory")
    except (ValueError, TypeError) as e:
        raise SystemExit(f"Shader catalog invalid: {e}") from None
    witness = f"catalog files={len(paths)} inventory_sha256={catalog_digest(paths)}"
    if [x for x in progress_lines(log) if x.startswith("catalog ")] != [witness]:
        raise SystemExit("Catalog progress digest mismatch")
    if any(combined_marker(x) or x.lstrip().startswith(("SHADER_DIAG_", "SHADER_GROUP_SCOPE", "SHADER_GROUP_RENDERER", "SHADER_GROUP_PASS", "SHADER_GROUPS_"))
           for x in log.splitlines()):
        raise SystemExit("Catalog unexpectedly claimed draw acceptance")
    return paths


def group_plan(paths, modes, identity, group):
    q, r = divmod(len(paths), GROUPS)
    start = (group - 1) * q + min(group - 1, r)
    end = group * q + min(group, r)
    subset = paths[start:end]
    ident = hashlib.sha256(json.dumps(identity, sort_keys=True).encode("utf-8")).hexdigest()
    digest = catalog_digest(paths)
    scope = (f"identity={ident} group={group} start={start} end={end} "
             f"catalog={digest} subset={catalog_digest(subset)}")
    return {"paths": subset, "modes": [modes[x] for x in subset], "number": group,
            "identity": ident, "catalog": digest, "total": len(paths), "scope": scope}


def group_summary(paths, seconds):
    return {"files": len(paths), "groups": GROUPS, "catalog": catalog_digest(paths),
            "simultaneous": False, "wall_s": seconds}


def valid_group_aggregate(info, paths, seconds):
    if (len(seconds) != GROUPS or set(info) != set(group_summary(paths, 0))
            or info != group_summary(paths, info.get("wall_s")) or info["simultaneous"] is not False
            or type(info["files"]) is not int or type(info["groups"]) is not int
            or type(info["wall_s"]) not in (float, int)
            or not 0 < sum(seconds) <= info["wall_s"] <= GROUP_BUDGET):
        raise SystemExit("Invalid complete four-group aggregate or shared wall budget")


def progress_lines(log):
    result = []
    for row in log.splitlines():
        if row.lstrip().startswith("SHADER_CHECK_PROGRESS"):
            match = re.fullmatch(r"SHADER_CHECK_PROGRESS elapsed_ms=\d+ (.*)", row)
            if not match:
                raise SystemExit("Malformed shader progress")
            result.append(match[1])
    return result


def validate_group(log, group):
    def require(ok, msg):
        if not ok:
            raise SystemExit("Invalid shader group: " + msg)
    lines = log.splitlines()
    require(not any(combined_marker(x) or x.lstrip().startswith(("SHADER_DIAG_PASS", "SHADER_GROUP_CATALOG", "SHADER_CHECK_INVENTORY")) for x in lines), "unexpected acceptance/inventory marker")
    require([x for x in lines if x.lstrip().startswith("SHADER_GROUP_SCOPE")] ==
            ["SHADER_GROUP_SCOPE " + group["scope"]], "scope")
    renderer = [x for x in lines if x.lstrip().startswith("SHADER_GROUP_RENDERER")]
    require(len(renderer) == 1 and re.fullmatch(r"SHADER_GROUP_RENDERER method=forward_plus driver=vulkan display=(?:x11|wayland) device=true adapter=.+", renderer[0])
            and re.search(r"llvmpipe|lavapipe", renderer[0], re.I)
            and any(re.search(r"Vulkan .+Forward\+.+llvmpipe|Vulkan .+Forward\+.+lavapipe", x, re.I) for x in lines), "real software Forward+ Vulkan")
    progress = progress_lines(log)
    n, modes = len(group["paths"]), group["modes"]
    expected = [f"catalog files={group['total']} inventory_sha256={group['catalog']}", "scene_ready"]
    for i, (path, mode) in enumerate(zip(group["paths"], modes, strict=True), 1):
        expected += [f"shader_begin {i}/{n} path={path}", f"shader_setup {i}/{n} mode={mode} drawn={i} skipped=0"]
    skies = modes.count(3)
    expected += ["splash_setup_begin", "splash_setup_done",
                 f"layout_ready drawn={n} skipped=0 skies={skies} spatial={modes.count(0)} fog={modes.count(4)} canvas={modes.count(1)}"]
    frames = 12 + 2 * skies
    for i in range(1, frames + 1):
        expected.append(f"frame_enter frame={i}")
        if 2 <= i < 2 + 2 * skies:
            expected.append(f"sky_switch frame={i} index={i//2-1}")
    starts = [x for x in progress if x.startswith("start ")]
    require(len(starts) == 1 and progress[0] == starts[0] and
            bool(re.fullmatch(r"start method=forward_plus display=(X11|Wayland) device=true", starts[0])), "renderer start")
    require([x for x in progress if not x.startswith(("frame_post_draw ", "start "))] == expected, "ordered setup, path, layout or frame schedule")
    draws = [x for x in progress if x.startswith("frame_post_draw")]
    require(draws == [f"frame_post_draw event={i}" for i in range(1, len(draws)+1)], "callback order")
    for i in range(1, frames):
        a = progress.index(f"frame_enter frame={i}")
        b = progress.index(f"frame_enter frame={i+1}")
        require(any(x.startswith("frame_post_draw ") for x in progress[a+1:b]), "missing completed frame before next frame")
    require(not any(x.startswith("frame_post_draw ") for x in progress[:progress.index("frame_enter frame=1")]), "premature draw callback")
    marks = [(i, x) for i, x in enumerate(lines) if x.lstrip().startswith("SHADER_GROUP_PASS")]
    require(len(marks) == 1, "absent/duplicate final marker")
    index, marker = marks[0]
    before = sum(bool(re.fullmatch(r"SHADER_CHECK_PROGRESS elapsed_ms=\d+ frame_post_draw event=\d+", x)) for x in lines[:index])
    require(before >= frames - 1 and marker == f"SHADER_GROUP_PASS {group['scope']} count={n} frames={frames} post_draw={before}", "complete frame callback/marker")
    require(lines.index("SHADER_GROUP_SCOPE " + group["scope"]) < lines.index(renderer[0]) < index, "scope order")
    require(all(x.startswith(("SHADER_GROUP_SCOPE ", "SHADER_GROUP_RENDERER ", "SHADER_GROUP_PASS ")) for x in lines if x.lstrip().startswith("SHADER_GROUP")), "unknown or ambiguous group marker")
    require(not any("SHADER_CHECK_PROGRESS " in x and "frame_post_draw " not in x for x in lines[index+1:]), "progress after terminal")
    require(sum(x.startswith("SHADER_CHECK_TIME ") for x in lines[:index]) == 1 and sum(x.startswith("SHADER_CHECK_TIME ") for x in lines) == 1, "timing")
    return log


TROLL_MATRIX_PROOF = ("tests/TrollingNativeLandingMatrixTrial.gd",
    ("++", "--rust-fight", "--matrix-from=0", "--matrix-rounds=1", "--matrix-only-rail=stern", "--matrix-only-species=dotsaechi"),
    r"(?m)^TROLLING_NATIVE_LANDING_MATRIX: [1-9]\d* checks, 0 failures$", "TROLLING_NATIVE_LANDING_MATRIX:")


def native_runtime_proofs(project):
    """Activate when #411 is present; source signals forbid partial additions."""
    angling = (project / "Angling.gd").read_text(encoding="utf-8")
    camp = (project / "Camp.gd").read_text(encoding="utf-8")
    signals = (
        bool(re.search(r"(?m)^func _native_troll_start\(", angling)),
        bool(re.search(r"(?m)^func _troll_native_context\(", angling)),
        bool(re.search(r"(?m)^func _troll_water\(", camp)),
        (project / TROLL_MATRIX_PROOF[0]).is_file(),
    )
    if any(signals) and not all(signals):
        raise SystemExit("Partial native trolling feature: required production routes/matrix are missing")
    return (*NATIVE_PROOFS, TROLL_MATRIX_PROOF) if all(signals) else NATIVE_PROOFS


def native_proof_for(args):
    for script, extra, marker, prefix in (*NATIVE_PROOFS, TROLL_MATRIX_PROOF):
        if args == ["--script", script, "--verbose", "--fixed-fps", "60", *extra]:
            return marker, prefix
    return None


def validate_troll_matrix(log):
    """One real full-Lake sailfish route, enabled when #411 lands."""
    lines = log.splitlines()
    mode = [line for line in lines if line.lstrip().startswith("TROLLING_NATIVE_LANDING_MATRIX_MODE")]
    if mode != ["TROLLING_NATIVE_LANDING_MATRIX_MODE ABI3_RUNTIME actual_abi=3"]:
        raise SystemExit("Trolling proof lacks exact loaded ABI3 mode")
    def unique_record(prefix):
        found = [line for line in lines if line.lstrip().startswith(prefix)]
        if len(found) != 1 or not found[0].startswith(prefix):
            raise ValueError("missing/duplicate trolling matrix record")
        result = native_json(found[0][len(prefix):])
        if not isinstance(result, dict):
            raise ValueError("invalid trolling record")
        return result
    def number(value):
        return type(value) in (float, int) and math.isfinite(value)
    def require(condition):
        if not condition:
            raise ValueError("invalid trolling route evidence")
    try:
        row = unique_record("TROLL_MATRIX ")
        summary = unique_record("TROLL_MATRIX_SUMMARY ")
        require(row["species"] == "dotsaechi" and row["rail"] == "stern" and type(row["seed_index"]) is int and row["seed_index"] == 0
                and row["mode"] == "full_lake_60hz" and row["status"] == "accepted" and row["native_result"] == "landed")
        require(number(row["native_time_s"]) and row["native_time_s"] > 0
                and type(row["space_tick"]) is int and 0 <= row["space_tick"] <= 300
                and number(row["walk_m"]) and 0 <= row["walk_m"] <= 2)
        require(all(row[k] is True for k in ("timely_open_water_net", "net_water", "journal_saved"))
                and all(type(row[k]) is int and row[k] == 0 for k in
                        ("unsupported_ticks", "dry_nonhull_ticks", "dry_reach_ticks", "dry_net_ticks", "net_bad_frames"))
                and type(row["landing_signals"]) is int and row["landing_signals"] == 1 and type(row["journal_before"]) is int
                and type(row["journal_after"]) is int and row["journal_after"] == row["journal_before"] + 1
                and re.fullmatch(r"[0-9a-f]{64}", row["journal_sha256"]))
        require(type(summary["rounds"]) is int and summary["rounds"] == 1 and type(summary["from"]) is int and summary["from"] == 0 and summary["rails"] == [0] and type(summary["rails"][0]) is int
                and summary["species"] == ["dotsaechi"]
                and type(summary["rows"]) is int and summary["rows"] == 1
                and type(summary["realized"]) is int and summary["realized"] == 1
                and summary["counts"] == {"accepted": 1} and type(summary["counts"]["accepted"]) is int)
        require(lines.index(mode[0]) < next(i for i, line in enumerate(lines) if line.startswith("TROLL_MATRIX "))
                < next(i for i, line in enumerate(lines) if line.startswith("TROLL_MATRIX_SUMMARY "))
                < next(i for i, line in enumerate(lines) if line.startswith("TROLLING_NATIVE_LANDING_MATRIX:")))
    except (ValueError, TypeError, KeyError, StopIteration) as exc:
        raise SystemExit(f"Invalid native trolling evidence: {exc}") from None


def strict_log(raw, plan):
    log = re.sub(r"\x1b\[[\d;]*m", "", raw)
    if "ERROR:" in log or "\ufffd" in log or any(not re.search(m, log) for m in plan["markers"]):
        raise SystemExit("Evidence log has ERROR or missing required marker")
    if "group" in plan:
        return validate_group(log, plan["group"])
    proof = native_proof_for(plan["args"])
    if proof is not None:
        marker, prefix = proof
        lines = [line for line in log.splitlines() if line.lstrip().startswith(prefix)]
        if len(lines) != 1 or not re.fullmatch(marker, lines[0]):
            raise SystemExit("Native runtime marker is absent, duplicate or malformed")
        if prefix == TROLL_MATRIX_PROOF[3]:
            validate_troll_matrix(log)
    if plan["stream_shader"]:
        lines = [x for x in log.splitlines() if combined_marker(x)]
        if len(lines) != 1 or not re.fullmatch(plan["markers"][0], lines[0]):
            raise SystemExit("Evidence shader marker is absent, duplicate or malformed")
    return log


class Evidence:
    def __init__(self, directory, mode):
        if directory.is_relative_to((Path.cwd() / "fishing_3d").resolve()):
            raise SystemExit("Evidence must be outside the product project")
        self.directory = directory
        self.identity = {**gate_identity(), "mode": mode}
        self.steps, self.extra = [], {}
        directory.mkdir(parents=True, exist_ok=False)
        atomic_json(directory / "started.json", self.identity)
        (directory / "steps.jsonl").touch(exist_ok=False)

    def journal(self, entry):
        with (self.directory / "steps.jsonl").open("a", encoding="utf-8") as f:
            f.write(json.dumps(entry) + "\n")
            f.flush()
            os.fsync(f.fileno())

    def begin(self, plan):
        index = len(self.steps) + 1
        name = f"{index:04d}.log"
        self.journal({"state": "started", "index": index, "plan": plan})
        return self.directory / name

    def accept(self, path, plan, heartbeat=None):
        if not path.is_file() or path.stat().st_size > LOG_LIMIT:
            raise SystemExit("Missing or oversized evidence log")
        strict_log(path.read_text(encoding="utf-8", errors="replace"), plan)
        step = {"plan": plan, "log": path.name, "bytes": path.stat().st_size, "sha256": file_sha(path), "exit": 0}
        if heartbeat is not None:
            verify_guard(heartbeat, plan["limit"], shard="group" in plan, scope=plan.get("group", {}).get("scope"))
            step["guard_sha256"] = file_sha(heartbeat)
        self.steps.append(step)
        self.journal({"state": "accepted", "index": len(self.steps), **step})

    def finish(self, success):
        atomic_json(self.directory / "receipt.json", {"schema": 1, "identity": self.identity,
                    "state": "pass" if success else "failed", "started_sha256": file_sha(self.directory / "started.json"),
                    "journal_sha256": file_sha(self.directory / "steps.jsonl"), "steps": self.steps, "extra": self.extra})


def look_files(directory, steps):
    expected = sorted({a.removeprefix("$LOOK/") for step in steps for a in step["plan"]["args"]
                       if a.startswith("$LOOK/") and a.endswith(".png")})
    actual = sorted(p.name for p in directory.glob("*.png"))
    if not expected or actual != expected:
        raise SystemExit("Missing/extra review PNGs")
    files = {}
    for name in expected:
        p = directory / name
        if p.is_symlink():
            raise SystemExit("Invalid linked review PNG")
        with p.open("rb") as f:
            if p.stat().st_size <= 8 or f.read(8) != b"\x89PNG\r\n\x1a\n":
                raise SystemExit(f"Invalid review PNG {name}")
        files[name] = {"bytes": p.stat().st_size, "sha256": file_sha(p)}
    return files


def export_metadata(directory):
    exe, pck = directory / "EveningAngler.exe", directory / "EveningAngler.pck"
    with exe.open("rb") as f:
        dos = f.read(64)
        if len(dos) != 64 or dos[:2] != b"MZ":
            raise SystemExit("Invalid PE DOS header")
        f.seek(struct.unpack_from("<I", dos, 60)[0])
        head = f.read(26)
        if len(head) != 26 or head[:4] != b"PE\0\0" or struct.unpack_from("<H", head, 4)[0] != 0x8664 or struct.unpack_from("<H", head, 24)[0] != 0x20b:
            raise SystemExit("Export not Windows x64 PE32+")
    with pck.open("rb") as f:
        head = f.read(20)
        if len(head) != 20 or struct.unpack("<4sIIII", head) != (b"GDPC", 4, 4, 8, 0):
            raise SystemExit("Export not Godot 4.8 PCK v4")
    return {p.name: {"bytes": p.stat().st_size, "sha256": file_sha(p), "format": fmt}
            for p, fmt in ((exe, "PE32+ x86-64"), (pck, "GDPC v4 4.8.0"))}


def memory_headroom(proc=Path("/proc"), mount=Path("/sys/fs/cgroup"), diagnostics=None):
    """Conservative effective Linux headroom. Fail closed if memory/cgroup-v2
    accounting cannot be read; inspect all visible ancestor limits.

    Optional preflight diagnostics contain only memory accounting, not the
    raw proc file, environment or unstable container/user identifiers.
    """
    diag = diagnostics if diagnostics is not None else {}
    diag.update(cgroup_version="unknown", cgroup_path=None, limits=[],
                host_available=None, cgroup_available=None, effective_available=None)
    field = "MemAvailable"

    def scope_path(relative):
        # The hierarchy is useful, but identifiers in user/container scopes
        # are not. Keep the kernel memory file paths and scope depth visible.
        parts = []
        for segment in relative.split("/"):
            if not segment:
                continue
            segment = re.sub(r"(?i)[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}|[0-9a-f]{12,}", "<id>", segment)
            segment = re.sub(r"(?i)(user-|user@|session-)[0-9]+", r"\1<id>", segment)
            parts.append(segment)
        return "/" + "/".join(parts)

    try:
        text = (proc / "meminfo").read_text()
        match = re.search(r"(?m)^MemAvailable:\s+(\d+)\s+kB$", text)
        if not match:
            raise ValueError("MemAvailable is absent")
        host = int(match[1]) * 1024
        diag["host_available"] = host
        field = "/proc/self/cgroup"
        rows = (proc / "self/cgroup").read_text().splitlines()
        v2 = next((x.split(":", 2)[2] for x in rows if x.startswith("0::")), None)
        v1 = [x.split(":", 2) for x in rows if x.count(":") >= 2 and not x.startswith("0::")]
        v1_memory = next((x[2] for x in v1 if "memory" in x[1].split(",")), None)
        diag["cgroup_version"] = ("v2+v1-memory" if v1_memory is not None else "v2") if v2 is not None else ("v1" if v1 else "unknown")
        if v2 is None:
            if v1_memory is not None:
                diag["cgroup_path"] = scope_path(v1_memory)
            field = "cgroup-v2 membership"
            raise ValueError("cgroup-v2 membership is absent")
        relative = v2
        diag["cgroup_path"] = scope_path(relative)
        leaf = mount / relative.lstrip("/")
        if not leaf.resolve().is_relative_to(mount.resolve()):
            raise ValueError("cgroup escaped the visible mount")
        def is_true_cgroup2_root():
            """Confirm mount is the true cgroup v2 hierarchy root (not a
            partial/namespaced subtree mount) via /proc/self/mountinfo."""
            try:
                mount_str = str(mount)
                resolved_str = str(mount.resolve())
                matches = []
                for line in (proc / "self/mountinfo").read_text().splitlines():
                    if " - " not in line:
                        continue
                    left, right = line.split(" - ", 1)
                    lf, rf = left.split(), right.split()
                    if len(lf) < 5 or not rf:
                        continue
                    if lf[4] in (mount_str, resolved_str):
                        matches.append((lf[3], rf[0]))
                if len(matches) != 1:
                    return False
                root_field, fstype = matches[0]
                if root_field != "/" or fstype != "cgroup2":
                    return False
                # Linux cgroup v2 spec: memory controller must be listed in
                # readable cgroup.controllers, AND cgroup.events exists only
                # on non-root cgroups (so an apparent namespaced "/" carrying
                # cgroup.events or an unreadable probe must fail closed).
                controllers = (mount / "cgroup.controllers").read_text().split()
                if "memory" not in controllers:
                    return False
                try:
                    (mount / "cgroup.events").stat()
                    return False
                except FileNotFoundError:
                    return True
            except OSError:
                return False

        # Prove mount is the true cgroup v2 hierarchy root unconditionally
        # before trusting any visible memory.max (a partial/namespaced mount
        # could expose a readable 20GiB root while hiding an 8GiB ancestor).
        field = "cgroup2-hierarchy-root"
        if not is_true_cgroup2_root():
            raise ValueError("cgroup2 hierarchy root could not be verified")
        limits = []
        for directory in (leaf, *leaf.parents):
            if directory == mount.parent:
                break
            if not directory.is_relative_to(mount):
                raise ValueError("unexpected cgroup path")
            scope = scope_path("/" + str(directory.relative_to(mount))) if directory != mount else "/"
            row = {"path": scope, "memory.max": None, "memory.current": None}
            diag["limits"].append(row)
            field = scope.rstrip("/") + "/memory.max"
            try:
                value = (directory / "memory.max").read_text().strip()
            except FileNotFoundError:
                # Per Linux cgroup v2 docs, memory.max/memory.current exist
                # only on non-root cgroups. Mount was already verified above.
                if directory == mount:
                    row["memory.max"] = "not_applicable"
                    row["memory.current"] = "not_applicable"
                    continue
                raise
            if value == "max":
                row["memory.max"] = "max"
            else:
                cap = int(value)
                row["memory.max"] = str(cap)
                field = scope.rstrip("/") + "/memory.current"
                used = int((directory / "memory.current").read_text())
                row["memory.current"] = str(used)
                limits.append(cap - used)
        effective = min([host, *limits])
        result = {"host_available": host, "cgroup_available": min(limits) if limits else None,
                  "effective_available": effective}
        diag.update(result)
        return result
    except (OSError, ValueError, StopIteration, IndexError) as e:
        reason = ("missing" if isinstance(e, FileNotFoundError) else "unreadable" if isinstance(e, OSError)
                  else "v2_membership_absent" if field == "cgroup-v2 membership" else "invalid_or_absent")
        diag["failure"] = {"field": field, "reason": reason}
        raise SystemExit(f"Shader memory headroom unavailable: {field} ({reason})") from None


def verify_guard(path, limit=1648, shard=False, scope=None):
    rows = [json.loads(x) for x in path.read_text().splitlines()]
    if scope is not None and (not rows or any(row.get("group_scope") != scope for row in rows)):
        raise SystemExit("Stale or wrong-scope shader resource log")
    def valid_headroom(row, minimum):
        host, cgroup, effective = (row.get(k) for k in ("host_available", "cgroup_available", "effective_available"))
        return (type(host) is int and host >= 0 and (cgroup is None or type(cgroup) is int) and
                type(effective) is int and effective == min(host, cgroup if cgroup is not None else host) and effective >= minimum)
    if not rows or rows[0].get("kind") != "preflight" or not valid_headroom(rows[0], SHADER_RSS_LIMIT + SHADER_RESERVE) or rows[0].get("rss_limit") != SHADER_RSS_LIMIT or rows[0].get("reserve") != SHADER_RESERVE:
        raise SystemExit("Missing/insufficient shader preflight")
    terminal = rows[-1] if shard else None
    if shard and (set(terminal) != ({"kind", "elapsed_s", "exit", "group_empty"} | ({"group_scope"} if scope is not None else set())) or terminal["kind"] != "group_exit"
                  or type(terminal["exit"]) is not int or terminal["exit"] != 0 or terminal["group_empty"] is not True
                  or type(terminal["elapsed_s"]) not in (float, int) or not 0 < terminal["elapsed_s"] <= limit):
        raise SystemExit("Missing/invalid shard exit receipt")
    beats = rows[1:-1] if shard else rows[1:]
    if not beats or any(b.get("kind") != "sample" or type(b["rss_bytes_sum"]) is not int or not 0 <= b["rss_bytes_sum"] <= SHADER_RSS_LIMIT or
                        not valid_headroom(b, SHADER_RESERVE) or type(b["members"]) is not int or b["members"] <= 0 or not 0 <= b["cpu_live_s"] < float("inf") or
                        not 0 <= b["elapsed_s"] <= limit for b in beats):
        raise SystemExit("Missing/invalid shader resource samples")
    if any(a["elapsed_s"] > b["elapsed_s"] for a, b in zip(beats, beats[1:])):
        raise SystemExit("Shader resource sample order invalid")
    if shard:
        if beats[-1]["elapsed_s"] > terminal["elapsed_s"] or not any(b.get("godot_members", 0) > 0 for b in beats):
            raise SystemExit("Shader group missing real process sample or invalid duration")
        return terminal["elapsed_s"]


def verify_evidence(directory, look, native_directory):
    identity = gate_identity()
    manifest = native_artifact(native_directory, identity)
    work = Path.cwd().resolve()
    attempt = identity["attempt"]
    wanted = {f"gate-evidence-{mode}-{attempt}" for mode in REQUIRED_PHASES}
    if {p.name for p in directory.iterdir()} != wanted:
        raise SystemExit("Missing/extra same-attempt phase artifacts")
    look_wanted = {f"{mode}-{attempt}" for mode in LOOK_SHARDS}
    if look.is_symlink() or not look.is_dir() or {p.name for p in look.iterdir()} != look_wanted:
        raise SystemExit("Missing/extra same-attempt review sheet artifacts")
    for mode in REQUIRED_PHASES:
        phase = directory / f"gate-evidence-{mode}-{attempt}"
        if phase.is_symlink() or not phase.is_dir():
            raise SystemExit("Invalid phase artifact directory")
        start = json.loads((phase / "started.json").read_text())
        receipt = json.loads((phase / "receipt.json").read_text())
        exact = {**identity, "mode": mode}
        if start != exact or receipt["schema"] != 1 or receipt["identity"] != exact or receipt["state"] != "pass":
            raise SystemExit(f"Failed or wrong-attempt receipt: {mode}")
        if file_sha(phase / "started.json") != receipt["started_sha256"] or file_sha(phase / "steps.jsonl") != receipt["journal_sha256"]:
            raise SystemExit(f"Invalid receipt hashes: {mode}")
        plan = []
        mode_look = look / f"{mode}-{attempt}" if mode in LOOK_SHARDS else None
        if mode_look is not None and (mode_look.is_symlink() or not mode_look.is_dir()):
            raise SystemExit("Invalid review sheet artifact directory")
        verify(work, shaders=mode in ("shader-check", *LOOK_SHARDS), look=mode_look,
               only=mode, plan=plan, identity=exact)
        steps = receipt["steps"]
        if [step["plan"] for step in steps] != plan:
            raise SystemExit(f"Incomplete or different required commands: {mode}")
        journal = []
        group_seconds = []
        files = {"started.json", "steps.jsonl", "receipt.json"}
        for index, step in enumerate(steps, 1):
            name = f"{index:04d}.log"
            raw = phase / name
            if raw.is_symlink() or step["log"] != name or step["exit"] != 0 or raw.stat().st_size != step["bytes"] or step["bytes"] > LOG_LIMIT or file_sha(raw) != step["sha256"]:
                raise SystemExit(f"Invalid command evidence: {mode} {index}")
            raw_log = strict_log(raw.read_text(encoding="utf-8", errors="replace"), step["plan"])
            if mode == "shader-check" and index == 3:
                catalog_paths(raw_log, checked_shader_paths(work / "fishing_3d"))
            files.add(name)
            if step["plan"]["guarded_shader"]:
                guard = phase / (name + ".resource.jsonl")
                if guard.is_symlink() or file_sha(guard) != step["guard_sha256"]:
                    raise SystemExit("Invalid resource receipt hash")
                seconds = verify_guard(guard, step["plan"]["limit"], shard="group" in step["plan"], scope=step["plan"].get("group", {}).get("scope"))
                if seconds is not None:
                    group_seconds.append(seconds)
                files.add(guard.name)
            journal.extend([{"state": "started", "index": index, "plan": step["plan"]},
                            {"state": "accepted", "index": index, **step}])
        if [json.loads(x) for x in (phase / "steps.jsonl").read_text().splitlines()] != journal or {p.name for p in phase.iterdir()} != files:
            raise SystemExit(f"Missing/extra/incomplete command journal: {mode}")
        extra = receipt["extra"]
        if mode in LOOK_SHARDS:
            if extra != {"look": look_files(mode_look, steps)}:
                raise SystemExit("Downloaded review PNG hashes differ")
        elif mode == "export":
            meta = extra.get("export", {})
            if set(extra) != {"export"} or set(meta) != {"EveningAngler.exe", "EveningAngler.pck"} or any(
                    not isinstance(v["bytes"], int) or v["bytes"] <= 20 or not re.fullmatch(r"[0-9a-f]{64}", v["sha256"])
                    for v in meta.values()) or meta["EveningAngler.exe"]["format"] != "PE32+ x86-64" or meta["EveningAngler.pck"]["format"] != "GDPC v4 4.8.0":
                raise SystemExit("Invalid export metadata (binaries deliberately not uploaded)")
        elif mode == "shader-check":
            paths = checked_shader_paths(work / "fishing_3d")
            group_info = extra.get("shader_groups", {})
            valid_group_aggregate(group_info, list(paths), group_seconds)
            if set(extra) != {"shader_groups"}:
                raise SystemExit("Unexpected shader group metadata")
            print(f"SHADER_GROUPS_VERIFIED files={len(paths)} groups=4 simultaneous=false: {len(paths)} shaders checked in four groups, NOT simultaneous full-layout render ({len(paths)}개를 네 그룹에서 검사; 전체 동시 렌더링 아님)", flush=True)
        elif mode == NATIVE_SHARD:
            if extra != {"native_fight": native_receipt(manifest)}:
                raise SystemExit("Native fight evidence differs from the same-attempt artifact")
        elif extra:
            raise SystemExit("Unexpected phase metadata")
        print(f"Verified same-attempt {mode}: {len(steps)} strict command logs", flush=True)
    print(f"DESKTOP_GATE_EVIDENCE all {len(REQUIRED_PHASES)} required phases verified", flush=True)


def logged_child(command, project, env, limit, path):
    """Persist merged raw logs even before a child exits; no shell/tee status.
    Use an owned subprocess group, clean it on timeout or SIGTERM."""
    proc = None
    started = time.monotonic()
    next_flush = started
    lingering = False
    previous = None
    class Terminated(Exception):
        pass
    def on_term(_signum, _frame):
        raise Terminated()
    try:
        if threading.current_thread() is threading.main_thread():
            previous = signal.getsignal(signal.SIGTERM)
            signal.signal(signal.SIGTERM, on_term)
        with path.open("xb", buffering=0) as log:
            proc = subprocess.Popen(command, cwd=project, env=env, stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
            while proc.poll() is None:
                if time.monotonic() - started >= limit:
                    raise SystemExit(f"Godot gate failed (no exit after {limit} s)")
                if path.stat().st_size > LOG_LIMIT:
                    raise SystemExit("Godot raw log exceeded evidence bound")
                if time.monotonic() >= next_flush:
                    os.fsync(log.fileno())
                    next_flush = time.monotonic() + 30
                time.sleep(.25)
            # xvfb-run cleans its own children; allow a bounded settling tick
            # within the same requested command limit, otherwise fail closed.
            settle = min(started + limit, time.monotonic() + 1)
            while shader_process_stats(proc.pid) is not None and time.monotonic() < settle:
                time.sleep(.05)
            if shader_process_stats(proc.pid) is not None:
                lingering = True
                raise SystemExit("Godot wrapper left a live process group")
            os.fsync(log.fileno())
        if path.stat().st_size > LOG_LIMIT:
            raise SystemExit("Godot raw log exceeded evidence bound")
        return subprocess.CompletedProcess(command, proc.returncode, path.read_text(encoding="utf-8", errors="replace"))
    except Terminated:
        print("GODOT_EVIDENCE_INTERRUPTED signal=SIGTERM", flush=True)
        raise SystemExit(143) from None
    finally:
        try:
            if proc is not None:
                if lingering or proc.poll() is None:
                    try:
                        os.killpg(proc.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                proc.wait()
        finally:
            if previous is not None:
                signal.signal(signal.SIGTERM, previous)


def runner(work, default_env, evidence=None, look=None):
    """A function that runs Godot from the project folder and fails the gate
    on a nonzero exit, any "ERROR:" line or a missing marker; it returns the
    log without colour codes (only the final marker for streamed ShaderCheck).
    A line matching show (a regex, or a list) is printed when it is there,
    without being required for the gate."""
    project = work / "fishing_3d"

    def run(*args, marker=None, limit=180, env=None, display=False, show=None, stream_shader=False, guarded_shader=False, group=None, deadline=None):
        env = default_env if env is None else env
        print("Godot", *args, flush=True)
        # The trials run headless; the shader check needs a real renderer, so
        # it runs on a virtual display (software Vulkan and OpenGL from Mesa).
        engine = [work / ENGINE] if not display else [
            "xvfb-run", "-a", "-s", f"-screen 0 {SCREEN}", work / ENGINE]
        command = [*engine, *([] if display else ["--headless"]), "--audio-driver", "Dummy", *args]
        plan = step_plan(work, look, default_env, args, marker=marker, limit=limit, env=env,
                         display=display, show=show, stream_shader=stream_shader, guarded_shader=guarded_shader, group=group) if evidence is not None or group is not None or native_proof_for(list(map(str, args))) is not None else None
        raw_path = evidence.begin(plan) if evidence is not None else None
        if stream_shader:
            if group is not None and raw_path is None:
                raw_path = work / f"group-{group['number']}.log"
            heartbeat = raw_path.with_name(raw_path.name + ".resource.jsonl") if raw_path and guarded_shader else None
            options = {"raw_path": raw_path, "guard_path": heartbeat, "guarded": guarded_shader} if raw_path or guarded_shader else {}
            remaining = limit if deadline is None else min(limit, deadline - time.monotonic())
            if remaining <= 0:
                raise SystemExit("Combined renderer wall budget exhausted")
            report = stream_shader_check(command, cwd=project, env=env, limit=remaining, marker=marker,
                                         **options, **({"shard": True, "absolute_deadline": deadline, "group_scope": group["scope"]} if group is not None else {}))
            if group is not None:
                strict_log(raw_path.read_text(encoding="utf-8", errors="strict"), plan)
                verify_guard(heartbeat, limit, shard=True, scope=group["scope"])
            if evidence is not None:
                evidence.accept(raw_path, plan, heartbeat)
            return report
        started = time.monotonic()
        try:
            if raw_path is not None:
                result = logged_child(command, project, env, limit, raw_path)
            else:
                result = subprocess.run(
                    command,
                    cwd=project, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                    text=True, errors="replace", timeout=limit,
                )
        except subprocess.TimeoutExpired as late:
            # What it printed before the limit, to see how far it got.
            partial = late.stdout or b""
            if isinstance(partial, bytes):
                partial = partial.decode(errors="replace")
            for line in re.sub(r"\x1b\[[\d;]*m", "", partial).splitlines()[-30:]:
                print("  " + line.replace("::", ": :"), flush=True)
            raise SystemExit(f"Godot gate failed (no exit after {limit} s)") from None
        log = re.sub(r"\x1b\[[\d;]*m", "", result.stdout)
        if args == ("--import",):
            passes = re.findall(r"reimport \| Started \(Re\)Importing Assets \((\d+) steps\)", log)
            print(f"IMPORT_DIAGNOSTIC wall_s={time.monotonic()-started:.3f} reimport_pass_steps={passes}", flush=True)
        errors = [line for line in log.splitlines() if "ERROR:" in line]
        markers = [marker] if isinstance(marker, str) else marker or []
        missing = [m for m in markers if not re.search(m, log)]
        if result.returncode or errors or missing:
            # A verbose shutdown report can list many leaked objects before
            # the last 30 lines. Keep their identities even on an otherwise
            # quiet trial failure; leave successful console output unchanged.
            tail = log.splitlines()[-30:]
            leak_details = [line for line in log.splitlines()
                            if line.startswith(("Leaked instance: ", "Resource still in use: "))
                            and line not in tail]
            for line in (errors[:25] + leak_details + tail):
                print("  " + line.replace("::", ": :"), flush=True)
            raise SystemExit(f"Godot gate failed (exit {result.returncode}, missing {missing!r})")
        for m in markers:
            print(re.search(m, log).group())
        for pattern in ([show] if isinstance(show, str) else show or []):
            note = re.search(pattern, log)
            if note:
                print(note.group())
        if plan is not None and native_proof_for(plan["args"]) is not None:
            strict_log(log, plan)
        if evidence is not None:
            evidence.accept(raw_path, plan)
        return log

    return run


def verify(work, shaders=False, look=None, only=None, evidence=None, plan=None, identity=None, native_directory=None, native_manifest=None):
    """The gate. Keep the combined CLI and fight-video behavior; CI may run
    the required phases in independent jobs. plan is an in-memory
    expected-command recorder only: it never launches or writes a project.
    Each trial shard boots the main scene; the notice test runs in the last."""
    project = work / "fishing_3d"
    trials = select_checks(project)
    if only == NATIVE_SHARD and plan is None and (native_directory is None or native_manifest is None):
        raise SystemExit("Native fight stage requires the verified same-attempt artifact")
    native_proofs = native_runtime_proofs(project) if only == NATIVE_SHARD else ()
    env = gate_env(work) if plan is None else {"HOME": str(work), "XDG_DATA_HOME": str(work / "data")}

    if plan is not None:
        def run(*args, **kw):
            kw.pop("deadline", None)
            plan.append(step_plan(work, look, env, args, **kw))
    elif evidence is not None:
        run = runner(work, env, evidence=evidence, look=look)
    else:
        run = runner(work, env)

    # The software renderer samples every texture on the processor, and
    # anisotropic filtering takes up to four times as many samples there. The
    # sheets do not need it; the exported game keeps its own setting.
    plain = project / "override.cfg"
    tests = only in (None, "tests", *TEST_SHARDS)
    check_shaders = shaders and only in (None, "shaders-export", "shader-check")
    draw_look = shaders and look is not None and only in (None, "shaders-export", "look", *LOOK_SHARDS)
    export = only in (None, "shaders-export", "export")
    visual_override = "[rendering]\ntextures/default_filters/anisotropic_filtering_level=0\n"
    run("--version", marker=VERSION_MARKER)
    run("--import", limit=600)
    if tests:
        run("--quit-after", "5")  # configured main scene, not a test wrapper
        for name, marker in shard_trials(trials, only).items():
            run("--script", f"tests/{name}.gd", "--verbose", marker=marker)
    if only == NATIVE_SHARD:
        if plan is None:
            receipt = stage_native(work, native_directory, native_manifest)
            if evidence is not None:
                evidence.extra["native_fight"] = receipt
        # Assert actual loaded ABI and real smoke paths (never Classic fallback).
        for script, extra, marker, _ in native_proofs:
            if not (project / script).is_file():
                raise SystemExit(f"Missing native runtime proof script: {script}")
            run("--script", script, "--verbose", "--fixed-fps", "60", *extra, marker=marker, limit=180)
    if check_shaders:
        # Every shader compiled and drawn on Forward+, the game's renderer.
        # This is only the temporary gate work copy, not the product setting.
        if plan is None:
            plain.write_text("[application]\nrun/flush_stdout_on_print=true\n" + visual_override, encoding="utf-8")
        if only == "shader-check":
            start = time.monotonic()
            modes = checked_shader_paths(project)
            log = run("--script", "tools/ShaderCheck.gd", "++", "--gate-catalog",
                      marker=r"(?m)^SHADER_GROUP_CATALOG .+$")
            paths = list(modes) if plan is not None else catalog_paths(log, modes)
            identity = identity or (evidence.identity if evidence is not None else {"local": True})
            groups = []
            for number in range(1, GROUPS + 1):
                group = group_plan(paths, modes, identity, number)
                groups.append(group)
                n = len(group["paths"])
                marker = rf"(?m)^SHADER_GROUP_PASS {re.escape(group['scope'])} count={n} frames={12 + 2 * group['modes'].count(3)} post_draw=[1-9]\d*$"
                run("--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
                    "--resolution", SHADER_RESOLUTION, "--script", "tools/ShaderCheck.gd", "++",
                    f"--gate-group={number}", f"--gate-catalog-sha={group['catalog']}", f"--gate-scope={group['identity']}",
                    display=True, limit=GROUP_BUDGET, deadline=start + GROUP_BUDGET,
                    marker=marker, stream_shader=True, guarded_shader=True, group=group)
            if plan is None:
                duration = time.monotonic() - start
                if [p for group in groups for p in group["paths"]] != paths or duration > GROUP_BUDGET:
                    raise SystemExit("Shader union or shared wall budget invalid")
                if evidence is not None:
                    evidence.extra["shader_groups"] = group_summary(paths, duration)
                print(f"SHADER_GROUPS_CHECKED files={len(paths)} groups=4 simultaneous=false: {len(paths)} shaders checked in four groups, NOT simultaneous full-layout render ({len(paths)}개를 네 그룹에서 검사; 전체 동시 렌더링 아님)", flush=True)
        else:
            total = shader_files(project)
            run("--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
                "--resolution", SHADER_RESOLUTION,
                "--script", "tools/ShaderCheck.gd", display=True,
                # About 7.4 s a shader on the runner (139 took 1027 s): the limit
                # grows with them, so a new place does not run it out.
                limit=120 + 8 * total,
                marker=rf"(?m)^SHADER_CHECK forward_plus drawn={total} skipped=0 files={total}$",
                # Timing and all progress lines are streamed, even on failure.
                stream_shader=True)
        if plan is None:
            plain.write_text(visual_override, encoding="utf-8")
    if draw_look:
        if plan is None:
            if not check_shaders:
                plain.write_text(visual_override, encoding="utf-8")
            look.mkdir(parents=True, exist_ok=True)
        # Balance the independent draw commands using the five successful
        # hosted runs. All commands, including the non-PNG probes, remain in
        # the legacy combined order when not executing a CI look shard.
        def look_run(shard, *args, **kwargs):
            if only not in LOOK_SHARDS or only == LOOK_SHARDS[shard - 1]:
                run(*args, **kwargs)

        for fish in LOOK_FISH:
            look_run(1 if fish in (1, 12) else 2, "--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
                "--script", "tools/fish/preview.gd", "++", str(fish),
                str(look / f"fish_{fish}_forward_plus.png"), display=True, limit=300,
                marker=r"(?m)^PREVIEW .+ OK$")
        # The nature kit (assets/photoreal/nature) is Forward+ only.
        look_run(1, "--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
            "--script", "tools/scenery/nature_preview.gd", "++", str(look / "nature_forward_plus.png"),
            display=True, limit=300, marker=r"(?m)^NATURE_PREVIEW \d+ pieces OK$")
        # The downloaded plants that scenery() bends in the wind (MapBase.SWAYING).
        look_run(2, "--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
            "--script", "tools/scenery/plant_sway_preview.gd", "++", str(look / "plant_sway_forward_plus.png"),
            display=True, limit=300, marker=r"(?m)^PLANT_SWAY [1-9]\d* plants OK$")
        # And where each place sets it (its ground and kit layer only).
        for place, sheet in LOOK_PLACES:
            shard = 1 if place in ("tidal_flat", "amazon_blackwater", "solgae_bend") else 2
            cover, pieces = kit_asks(place)
            if not cover:
                if only not in LOOK_SHARDS or only == LOOK_SHARDS[shard - 1]:
                    print(f"PLACE_PREVIEW {place} skipped: its kit asks for no cover", flush=True)
                continue
            some = r"[1-9]\d*" if pieces else "0"
            look_run(shard,
                "--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
                "--script", "tools/scenery/place_kit_preview.gd", "++", place,
                str(look / f"{sheet}_forward_plus.png"), display=True, limit=420,
                marker=[rf"(?m)^PLACE_PREVIEW_SHALLOW {place} at=\S+ depth=0\.\d+ light=\d\.\d+ lit=\d\.\d+ peak=\d+$",
                        rf"(?m)^PLACE_PREVIEW_SWASH {place} at=\S+ rise=\d+\.\dcm travel=\d+\.\dcm$",
                        rf"(?m)^PLACE_PREVIEW_HOLD {place} pieces={some} least=[345] out=0 seen=\d+/[1-9]\d*/[1-9]\d*$",
                        rf"(?m)^PLACE_PREVIEW {place} cover=[1-9]\d* pieces={some} OK$"])
        # The water probe (tools/scenery/water_ab_probe.gd) draws a whole
        # place five times a frame, which takes the software renderer
        # longer than this step has; it is for a graphics card. Here it
        # is only parsed, so a broken script fails the gate.
        look_run(1, "--check-only", "--script", "tools/scenery/water_ab_probe.gd", limit=120)
        # And every place whose look gives its shore a swash and wet rim
        # (a kit or a "shore"), each built whole as the game builds it: checked
        # and measured, not drawn (drawing whole places on the software
        # renderer takes minutes each; pass a PNG to draw them locally).
        # The estuary couples its shore contact to real bed depth and swell.
        look_run(2, "--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
            "--script", "tools/scenery/shore_swash_preview.gd",
            display=True, limit=420,
            marker=[*(rf"(?m)^SHORE_SWASH {place} at=\S+ rise=\d+\.\dcm travel=\d+\.\dcm$" for place in SHORE_PLACES),
                    *([r"(?m)^SHORE_CONTACT estuary_breakwater on terrain and swell$"]
                      if "estuary_breakwater" in SHORE_PLACES else []),
                    rf"(?m)^SHORE_SWASH {len(SHORE_PLACES)} places OK$"])
    if draw_look and evidence is not None:
        evidence.extra["look"] = look_files(look, evidence.steps)
    if only in (None, "tests", TEST_SHARDS[-1]):
        if not (project / DECOR_NOTICE).is_file():
            raise SystemExit(f"Missing aquarium backup notice test: {DECOR_NOTICE}")
        notice_home = work / "aquarium-read-only-qa-gate"
        for phase, checks in (("seed", 58), ("reopen", 54)):
            run("--script", DECOR_NOTICE, "--verbose", "--", phase, notice_home / "godot/app_userdata/Evening Angler",
                marker=rf"(?m)^AQUARIUM_DECOR_BACKUP_NOTICE {phase} pid=\d+ checks={checks} failures=0 ",
                env={**env, "XDG_DATA_HOME": str(notice_home)})

    if export:
        # The release preset, as players get it: an .exe with its .pck beside it.
        desktop = work / "windows"
        if plan is None:
            plain.unlink(missing_ok=True)
            desktop.mkdir()
        run("--export-release", PRESET, desktop / "EveningAngler.exe", limit=600)
        if plan is not None:
            return
        for name, magic in (("EveningAngler.exe", b"MZ"), ("EveningAngler.pck", b"GDPC")):
            artifact = desktop / name
            with artifact.open("rb") as stream:
                if not artifact.stat().st_size or stream.read(len(magic)) != magic:
                    raise SystemExit(f"Missing or invalid Windows output: {name}")
            print(name, artifact.stat().st_size, "bytes")
        if evidence is not None:
            evidence.extra["export"] = export_metadata(desktop)
        print("Windows export passed; nothing deployed or uploaded.")


# The tug fight experiment (Angling.tug_mode) filmed in the real lake with
# Godot's Movie Maker, one case per film (tools/fight/fight_video.gd): the
# small fish under sensible play, then one big fish on one seed under sensible
# play (A), over-reeling (B), the drag backed off with no input (C1) and no
# input at all (C2). Each film keeps its input log beside it. The second
# number is each film's limit in seconds.
# Keep in step with the workflow matrix (.github/workflows/godot-desktop.yml, fight-video).
FIGHT_CASES = (("small_A", 900), ("big_A", 2400), ("big_B", 900), ("big_C1", 1500), ("big_C2", 1500))
FIGHT_SIZE, FIGHT_FPS = "960x540", "20"
FIGHT_RESULT = r"(landed|line_break|slack_off|spool_out)"


def fight_videos(work, out, only=()):
    cases = [(case, limit) for case, limit in FIGHT_CASES if not only or case in only]
    if not cases:
        raise SystemExit(f"No fight case among {only}")
    project = work / "fishing_3d"
    run = runner(work, gate_env(work))
    run("--version", marker=VERSION_MARKER)
    run("--import", limit=600)
    out.mkdir(parents=True, exist_ok=True)
    encoder = shutil.which("ffmpeg")
    for case, limit in cases:
        film = out / f"fight_{case}.avi"
        log = run("--rendering-method", "gl_compatibility", "--rendering-driver", "opengl3",
                  "--resolution", FIGHT_SIZE, "--write-movie", str(film), "--fixed-fps", FIGHT_FPS,
                  "--script", "tools/fight/fight_video.gd", "++", case, display=True, limit=limit,
                  marker=rf"(?m)^FIGHT_VIDEO {case} result={FIGHT_RESULT} t=\d+\.\ds .+$")
        (out / f"fight_{case}.log").write_text(log, encoding="utf-8")
        if not film.is_file() or film.stat().st_size < 4096:
            raise SystemExit(f"Movie Maker wrote no film for {case}")
        if encoder:
            mp4 = film.with_suffix(".mp4")
            subprocess.run([encoder, "-y", "-loglevel", "error", "-i", film, "-c:v", "libx264", "-preset", "veryfast",
                            "-crf", "30", "-pix_fmt", "yuv420p", "-movflags", "+faststart", mp4],
                           check=True, timeout=600)
            film.unlink()
            film = mp4
        print(f"{film.name} {film.stat().st_size:,} bytes")
    print("FIGHT_VIDEOS", len(cases), "films" + ("" if encoder else " (AVI, no ffmpeg)"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archives", type=Path, help="Reuse the two pinned release archives offline")
    parser.add_argument("--look", type=Path, metavar="DIR",
                        help="With --shaders, also save the fish, nature kit and placed kit sheets as PNG files in DIR")
    parser.add_argument("--shaders", action="store_true",
                        help="Also compile every shader on Forward+ and draw the look sheets (needs xvfb-run and Mesa)")
    parser.add_argument("--only", choices=("tests", *TEST_SHARDS, "shaders-export", "shader-check", "look", *LOOK_SHARDS, "export"),
                        help="Run legacy Classic tests (or CI shards: tests-1 also requires the native artifact), an independent shader-check/look/export phase, or legacy shaders-export "
                             "(shader check, optional look sheets and Windows export; give --shaders too)")
    parser.add_argument("--evidence", type=Path, help="Persist strict per-phase logs and terminal receipt outside the temporary work copy")
    parser.add_argument("--verify-evidence", type=Path, help="Verify downloaded same-attempt required phase artifacts without running Godot")
    parser.add_argument("--look-artifact", type=Path, help="Downloaded review PNG directory for --verify-evidence")
    parser.add_argument("--native-fight-artifact", type=Path, metavar="DIR",
                        help="Exact same-attempt Linux native artifact for tests-1 or evidence verification")
    parser.add_argument("--import-cache", type=Path, metavar="DIR",
                        help="Start from the .godot import cache in DIR and write the run's refreshed .godot back there")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--seed-import-snapshot", type=Path, metavar="DIR",
                       help="Create a new exact project 4.8 cache; no test or shader acceptance")
    group.add_argument("--read-import-snapshot", type=Path, metavar="DIR",
                       help="Require a complete exact snapshot; validate and restore only into the disposable project")
    parser.add_argument("--fight-video", type=Path, metavar="DIR",
                        help="Only film the tug fight cases into DIR (needs xvfb-run and Mesa; ffmpeg makes MP4)")
    parser.add_argument("--fight-case", action="append", default=[], choices=[c for c, _ in FIGHT_CASES],
                        help="With --fight-video, film only this case (repeatable)")
    args = parser.parse_args()
    if args.seed_import_snapshot:
        if any((args.only, args.look, args.shaders, args.evidence, args.verify_evidence, args.look_artifact,
                args.import_cache, args.fight_video, args.fight_case, args.native_fight_artifact)):
            parser.error("--seed-import-snapshot accepts only --archives")
        dest = args.seed_import_snapshot.absolute()
        if dest.exists() or dest.is_symlink():
            parser.error("seed destination already exists")
        with tempfile.TemporaryDirectory(prefix="fishing-import-seed-") as tmp:
            work = Path(tmp)
            copy_project(work)
            original = {name: file_sha(path) for name, path in recipes(work / "fishing_3d").items()}
            install(work, args.archives, templates=False)
            run = runner(work, gate_env(work))
            run("--version", marker=VERSION_MARKER)
            # Only first preparation for an exact tree; all four real gate
            # jobs still independently check the import under their 600s cap.
            run("--import", limit=1200)
            snapshot_import(work, dest, original, project_tree())
        return
    if args.read_import_snapshot and (args.import_cache or args.verify_evidence or args.only not in INDEPENDENT_PHASES):
        parser.error("--read-import-snapshot requires an independent phase and no legacy import cache")
    if args.verify_evidence:
        if not args.look_artifact or not args.native_fight_artifact or any((args.archives, args.only, args.look, args.shaders, args.evidence, args.import_cache, args.fight_video, args.fight_case)):
            parser.error("--verify-evidence requires --look-artifact and --native-fight-artifact and no other gate options")
        verify_evidence(args.verify_evidence.resolve(), args.look_artifact.resolve(), args.native_fight_artifact.absolute())
        return
    if args.look_artifact:
        parser.error("--look-artifact is only for --verify-evidence")
    if bool(args.native_fight_artifact) != (args.only == NATIVE_SHARD):
        parser.error("--native-fight-artifact is mandatory for tests-1 and otherwise only for --verify-evidence")
    if args.native_fight_artifact and args.import_cache:
        parser.error("Native fight cannot publish the isolated extension registration to a legacy import cache")
    if args.evidence and args.only not in INDEPENDENT_PHASES:
        parser.error("--evidence requires one independent phase")
    if args.only == "shader-check" and (not args.shaders or args.look):
        parser.error("--only shader-check needs --shaders and no --look")
    if args.only in ("look", *LOOK_SHARDS) and (not args.shaders or not args.look):
        parser.error("--only look needs --shaders and --look")
    if args.only == "export" and (args.shaders or args.look):
        parser.error("--only export does not compile shaders or draw look sheets")
    if args.look and not args.shaders:
        parser.error("--look needs --shaders")
    if args.only == "shaders-export" and not args.shaders:
        parser.error("--only shaders-export needs --shaders")
    if args.only in ("tests", *TEST_SHARDS) and (args.shaders or args.look):
        parser.error("--only tests compiles no shaders and draws no look sheets; drop --shaders and --look")
    if args.only and args.fight_video:
        parser.error("--only does not apply to --fight-video")
    if args.fight_case and not args.fight_video:
        parser.error("--fight-case needs --fight-video")
    evidence = Evidence(args.evidence.resolve(), args.only) if args.evidence else None
    success = False
    try:
        execute_gate(args, evidence)
        success = True
    finally:
        if evidence is not None:
            evidence.finish(success)


def execute_gate(args, evidence=None):
    cache = args.import_cache.resolve() if args.import_cache else None
    native_directory = args.native_fight_artifact.absolute() if args.native_fight_artifact else None
    manifest = native_artifact(native_directory, gate_identity()) if args.only == NATIVE_SHARD else None
    with tempfile.TemporaryDirectory(prefix="fishing-gate-") as tmp:
        work = Path(tmp)
        copy_project(work)
        if args.read_import_snapshot:
            restore_snapshot(work, args.read_import_snapshot.absolute(), project_tree())
        if cache is not None:
            restore_import_cache(work, cache)
        try:
            if args.fight_video:
                install(work, args.archives, templates=False)
                fight_videos(work, args.fight_video.resolve(), tuple(args.fight_case))
                return
            # Seconds, before the engine download: the swell's and the swash's two
            # copies agree.
            swell_twins(work / "fishing_3d")
            swash_twins(work / "fishing_3d")
            # The split shader/look jobs never need release export templates.
            if args.only in ("shader-check", "look", *LOOK_SHARDS):
                install(work, args.archives, templates=False)
            else:
                install(work, args.archives)
            if evidence is None:
                verify(work, args.shaders, args.look.resolve() if args.look else None, args.only, native_directory=native_directory, native_manifest=manifest)
            else:
                verify(work, args.shaders, args.look.resolve() if args.look else None, args.only, evidence=evidence, native_directory=native_directory, native_manifest=manifest)
        finally:
            if cache is not None:
                keep_import_cache(work, cache)

if __name__ == "__main__":
    main()
