"""Verify a Linux x86-64 checkout of fishing_3d for the Windows desktop release.
Requires Python 3.11+, Git LFS and curl."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile

RELEASE = "https://github.com/godotengine/godot-builds/releases/download/4.6.1-stable"
ENGINE = "Godot_v4.6.1-stable_linux.x86_64"
TEMPLATES = "Godot_v4.6.1-stable_export_templates.tpz"
# Upstream SHA512-SUMS.txt for the standard editor and matching templates.
PINS = {
    ENGINE + ".zip": "a76fd0fe1d44a2dd6c065b6f7b434ad75f5593c07bda3d3017f8304f2d069acbcf0f39cb5d0976f0434b56e9ea852032ddbcbdb7e0ce1c75a47e1dacb6794bd7",
    TEMPLATES: "d80001711c07973b1fd3e88077ba99644e19db7c9e52627e16f38a2937879f809f94dbd8493936fb8204908bbc57a521d41173dce5208061fe4c99772490c541",
}

# A test joins the gate by naming the output that proves it passed, on its own
# line near the top: "## CI: <regular expression>". Repeat the line to require
# several. A new test therefore never edits this file. Deleting gated tests
# cannot pass unnoticed: fewer than MIN_TRIALS fails the gate.
MIN_TRIALS = 20
PRESET = "Windows Photoreal"
# Seed, then reopen in a second process. This trial only accepts its own empty profile.
DECOR_NOTICE = "tests/AquariumDecorReadOnlyTrial.gd"
HOME_PROJECT_TRIALS = {"CastGestureTrial", "DirectFightTrial", "SpinningBailTrial", "SurfaceFootstepsTrial"}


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
                target = work / "data/godot/export_templates/4.6.1.stable"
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
    print(f"Import cache {cache}: kept", flush=True)


def runner(work, default_env):
    """A function that runs Godot from the project folder and fails the gate
    on a nonzero exit, any "ERROR:" line or a missing marker; it returns the
    log without colour codes. A line matching show (a regex, or a list) is
    printed when it is there, without being required for the gate."""
    project = work / "fishing_3d"

    def run(*args, marker=None, limit=180, env=None, display=False, show=None):
        env = default_env if env is None else env
        print("Godot", *args, flush=True)
        # The trials run headless; the shader check needs a real renderer, so
        # it runs on a virtual display (software Vulkan and OpenGL from Mesa).
        engine = [work / ENGINE] if not display else [
            "xvfb-run", "-a", "-s", f"-screen 0 {SCREEN}", work / ENGINE]
        try:
            result = subprocess.run(
                [*engine, *([] if display else ["--headless"]), "--audio-driver", "Dummy", *args],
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
        errors = [line for line in log.splitlines() if "ERROR:" in line]
        markers = [marker] if isinstance(marker, str) else marker or []
        missing = [m for m in markers if not re.search(m, log)]
        if result.returncode or errors or missing:
            for line in (errors[:25] + log.splitlines()[-30:]):
                print("  " + line.replace("::", ": :"), flush=True)
            raise SystemExit(f"Godot gate failed (exit {result.returncode}, missing {missing!r})")
        for m in markers:
            print(re.search(m, log).group())
        for pattern in ([show] if isinstance(show, str) else show or []):
            note = re.search(pattern, log)
            if note:
                print(note.group())
        return log

    return run


def run_parallel_trials(work, default_env, trials, workers):
    """Run marked trials in bounded batches with isolated user data and fail-fast."""
    project = work / "fishing_3d"
    tasks = list(trials.items())

    def output_for(entry):
        entry["output"].flush()
        entry["output"].seek(0)
        return entry["output"].read().decode(errors="replace")

    def stop_batch(running):
        processes = list(running)
        for process in processes:
            if process.poll() is None:
                try:
                    os.killpg(process.pid, signal.SIGTERM)
                except ProcessLookupError:
                    pass
        deadline = time.monotonic() + 2
        while time.monotonic() < deadline and any(process.poll() is None for process in processes):
            time.sleep(0.05)
        for process in processes:
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
        for process in processes:
            process.wait()
        logs = {process: output_for(entry) for process, entry in running.items()}
        for entry in running.values():
            entry["output"].close()
        return logs

    def start(index, name, markers):
        if name in HOME_PROJECT_TRIALS:
            env = default_env
        else:
            profile = work / "trial-profiles" / name
            data = profile / "data"
            data.mkdir(parents=True, exist_ok=True)
            env = {**default_env, "HOME": str(profile), "XDG_DATA_HOME": str(data)}
        args = ["--script", f"tests/{name}.gd"]
        print("Godot", *args, flush=True)
        output = tempfile.TemporaryFile(dir=work)
        try:
            process = subprocess.Popen(
                [work / ENGINE, "--headless", "--audio-driver", "Dummy", *args],
                cwd=project, env=env, stdout=output, stderr=subprocess.STDOUT,
                start_new_session=True,
            )
        except OSError:
            output.close()
            raise
        return process, {
            "index": index, "name": name, "markers": markers,
            "output": output, "started": time.monotonic(),
        }

    next_task = 0
    while next_task < len(tasks):
        batch = []
        while next_task < len(tasks) and len(batch) < workers:
            name, markers = tasks[next_task]
            if name in HOME_PROJECT_TRIALS:
                if not batch:
                    batch.append((next_task, name, markers))
                    next_task += 1
                break
            batch.append((next_task, name, markers))
            next_task += 1

        running = {}
        completed = {}
        try:
            for index, name, markers in batch:
                process, entry = start(index, name, markers)
                running[process] = entry
        except OSError:
            stop_batch(running)
            raise

        while running:
            now = time.monotonic()
            expired = next(((process, entry) for process, entry in running.items()
                            if process.poll() is None and now - entry["started"] >= 180), None)
            if expired:
                process, _ = expired
                log = stop_batch(running)[process]
                for line in log.splitlines()[-30:]:
                    print("  " + line.replace("::", ": :"), flush=True)
                raise SystemExit("Godot gate failed (no exit after 180 s)")

            finished = [(process, entry) for process, entry in running.items() if process.poll() is not None]
            if not finished:
                time.sleep(0.05)
                continue

            failure = None
            for process, entry in finished:
                log = output_for(entry)
                errors = [line for line in log.splitlines() if "ERROR:" in line]
                missing = [marker for marker in entry["markers"] if not re.search(marker, log)]
                if process.returncode or errors or missing:
                    for line in errors[:25] + log.splitlines()[-30:]:
                        print("  " + line.replace("::", ": :"), flush=True)
                    failure = SystemExit(
                        f"Godot gate failed (exit {process.returncode}, missing {missing!r})"
                    )
                    break
                completed[entry["index"]] = (entry["markers"], log)

            if failure:
                stop_batch(running)
                for index in sorted(completed):
                    markers, log = completed[index]
                    for marker in markers:
                        print(re.search(marker, log).group())
                raise failure

            for process, entry in finished:
                running.pop(process)
                entry["output"].close()

        for index in sorted(completed):
            markers, log = completed[index]
            for marker in markers:
                print(re.search(marker, log).group())


def verify(work, shaders=False, look=None, only=None, trial_workers=1):
    """The gate. only=None runs all of it; only="tests" runs just the boot,
    the gated trials and the aquarium notice; only="shaders-export" runs just
    the shader check, the look sheets and the Windows export, so CI can run
    the two halves as two jobs side by side."""
    project = work / "fishing_3d"
    trials = select_checks(project)
    env = gate_env(work)

    run = runner(work, env)

    # The software renderer samples every texture on the processor, and
    # anisotropic filtering takes up to four times as many samples there. The
    # sheets do not need it; the exported game keeps its own setting.
    plain = project / "override.cfg"
    tests = only in (None, "tests")
    visuals = only in (None, "shaders-export")
    run("--version", marker=r"4\.6\.1\.stable\.official\.14d19694e")
    run("--import", limit=600)
    if tests:
        run("--quit-after", "5")  # configured main scene, not a test wrapper
        if trial_workers > 1:
            run_parallel_trials(work, env, trials, trial_workers)
        else:
            for name, marker in trials.items():
                run("--script", f"tests/{name}.gd", marker=marker)
    if visuals and shaders:
        # Every shader compiled and drawn on Forward+, the game's renderer.
        plain.write_text("[rendering]\ntextures/default_filters/anisotropic_filtering_level=0\n", encoding="utf-8")
        total = shader_files(project)
        run("--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
            "--resolution", SHADER_RESOLUTION,
            "--script", "tools/ShaderCheck.gd", display=True,
            # About 7.4 s a shader on the runner (139 took 1027 s): the limit
            # grows with them, so a new place does not run it out.
            limit=120 + 8 * total,
            marker=rf"(?m)^SHADER_CHECK forward_plus drawn={total} skipped=0 files={total}$",
            # How the time splits between compiling and drawing, so a run
            # shows where a slow check spends it.
            show=r"(?m)^SHADER_CHECK_TIME .+$")
        if look:
            look.mkdir(parents=True, exist_ok=True)
            for fish in LOOK_FISH:
                run("--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
                    "--script", "tools/fish/preview.gd", "++", str(fish),
                    str(look / f"fish_{fish}_forward_plus.png"), display=True, limit=300,
                    marker=r"(?m)^PREVIEW .+ OK$")
            # The nature kit (assets/photoreal/nature) is Forward+ only.
            run("--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
                "--script", "tools/scenery/nature_preview.gd", "++", str(look / "nature_forward_plus.png"),
                display=True, limit=300, marker=r"(?m)^NATURE_PREVIEW \d+ pieces OK$")
            # The downloaded plants that scenery() bends in the wind (MapBase.SWAYING).
            run("--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
                "--script", "tools/scenery/plant_sway_preview.gd", "++", str(look / "plant_sway_forward_plus.png"),
                display=True, limit=300, marker=r"(?m)^PLANT_SWAY [1-9]\d* plants OK$")
            # And where each place sets it (its ground and kit layer only).
            for place, sheet in LOOK_PLACES:
                cover, pieces = kit_asks(place)
                if not cover:
                    print(f"PLACE_PREVIEW {place} skipped: its kit asks for no cover", flush=True)
                    continue
                some = r"[1-9]\d*" if pieces else "0"
                run("--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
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
            run("--check-only", "--script", "tools/scenery/water_ab_probe.gd", limit=120)
            # And every place whose look gives its shore a swash and wet rim
            # (a kit or a "shore"), each built whole as the game builds it: checked
            # and measured, not drawn (drawing whole places on the software
            # renderer takes minutes each; pass a PNG to draw them locally).
            # The estuary's beach surf also runs up with the sea swell there.
            run("--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
                "--script", "tools/scenery/shore_swash_preview.gd",
                display=True, limit=420,
                marker=[*(rf"(?m)^SHORE_SWASH {place} at=\S+ rise=\d+\.\dcm travel=\d+\.\dcm$" for place in SHORE_PLACES),
                        *([r"(?m)^SHORE_SURF estuary_breakwater on the swell$"]
                          if "estuary_breakwater" in SHORE_PLACES else []),
                        rf"(?m)^SHORE_SWASH {len(SHORE_PLACES)} places OK$"])
    if tests:
        if not (project / DECOR_NOTICE).is_file():
            raise SystemExit(f"Missing aquarium backup notice test: {DECOR_NOTICE}")
        notice_home = work / "aquarium-read-only-qa-gate"
        for phase, checks in (("seed", 58), ("reopen", 54)):
            run("--script", DECOR_NOTICE, "--", phase, notice_home / "godot/app_userdata/Evening Angler",
                marker=rf"(?m)^AQUARIUM_DECOR_BACKUP_NOTICE {phase} pid=\d+ checks={checks} failures=0 ",
                env={**env, "XDG_DATA_HOME": str(notice_home)})

    if visuals:
        # The release preset, as players get it: an .exe with its .pck beside it.
        plain.unlink(missing_ok=True)
        desktop = work / "windows"
        desktop.mkdir()
        run("--export-release", PRESET, desktop / "EveningAngler.exe", limit=600)
        for name, magic in (("EveningAngler.exe", b"MZ"), ("EveningAngler.pck", b"GDPC")):
            artifact = desktop / name
            with artifact.open("rb") as stream:
                if not artifact.stat().st_size or stream.read(len(magic)) != magic:
                    raise SystemExit(f"Missing or invalid Windows output: {name}")
            print(name, artifact.stat().st_size, "bytes")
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
    run("--version", marker=r"4\.6\.1\.stable\.official\.14d19694e")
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
    parser.add_argument("--only", choices=("tests", "shaders-export"),
                        help="Run only one half of the gate: tests (boot and the gated trials) or "
                             "shaders-export (shader check, look sheets and Windows export; give --shaders too)")
    parser.add_argument("--import-cache", type=Path, metavar="DIR",
                        help="Start from the .godot import cache in DIR and write the run's refreshed .godot back there")
    parser.add_argument("--trial-workers", type=int, choices=(1, 2), default=1,
                        help="Run marked trials serially (1) or in bounded two-worker batches (2)")
    parser.add_argument("--fight-video", type=Path, metavar="DIR",
                        help="Only film the tug fight cases into DIR (needs xvfb-run and Mesa; ffmpeg makes MP4)")
    parser.add_argument("--fight-case", action="append", default=[], choices=[c for c, _ in FIGHT_CASES],
                        help="With --fight-video, film only this case (repeatable)")
    args = parser.parse_args()
    if args.look and not args.shaders:
        parser.error("--look needs --shaders")
    if args.only == "shaders-export" and not args.shaders:
        parser.error("--only shaders-export needs --shaders")
    if args.only == "tests" and (args.shaders or args.look):
        parser.error("--only tests compiles no shaders and draws no look sheets; drop --shaders and --look")
    if args.only and args.fight_video:
        parser.error("--only does not apply to --fight-video")
    if args.fight_case and not args.fight_video:
        parser.error("--fight-case needs --fight-video")
    cache = args.import_cache.resolve() if args.import_cache else None
    with tempfile.TemporaryDirectory(prefix="fishing-gate-") as tmp:
        work = Path(tmp)
        copy_project(work)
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
            install(work, args.archives)
            verify(work, args.shaders, args.look.resolve() if args.look else None, args.only, args.trial_workers)
        finally:
            if cache is not None:
                keep_import_cache(work, cache)


if __name__ == "__main__":
    main()
