"""Optional independent Forward+ shader diagnostic shards, NOT desktop acceptance.

Run only on an explicitly prepared separate imported project with a verified
Godot archive. Each invocation runs one real process; it never imports, exports,
changes the desktop gate, installs a renderer, or retries a failed shard.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import signal
import socket
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parent.parent
CATALOG = "d78c76f89f57a2a49f7e8c7e7010b1dd25ab1a2731c21828be06b97eb48a5736"
COUNT = 191
SIZE = 48
ENGINE = "4.8.stable.official.6b1d9928d"
ENGINE_SHA = "282e94c68452b889e85f8ce42bc08ddc3bab8fce0633c567ddd4856c02e1942a"
MODES = {"spatial": 0, "canvas_item": 1, "particles": 2, "sky": 3, "fog": 4}
SKIP = {"addons", "export", "build"}
MAX_LOG = 16 * 1024 * 1024
MIB = 1024 * 1024
# 8GiB-class host: leave at least 1GiB beyond sampled child group RSS.
MAX_RSS_MIB = 6144
MAX_TIMEOUT = 900
HEARTBEAT = 10
SAMPLE_SECONDS = 1
IMPORT_DEFAULTS = {"compress/high_quality_mode=0", "mipmaps/preserve_alpha_test_coverage=false",
                   "mipmaps/alpha_test_threshold=0.5", "mesh_library/use_node_names_as_mesh_names=false",
                   "mesh_library/create_categories_from_hierarchy=false", "array_mesh/deduplicate_surfaces=true",
                   "gltf/texture_map_mode=0"}


class DiagnosticError(Exception):
    pass


def require(ok, message):
    if not ok:
        raise DiagnosticError(message)


def sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def digest(paths):
    return hashlib.sha256("\n".join(paths).encode()).hexdigest()


def git(*args, data=None):
    return subprocess.check_output(["git", *args], cwd=ROOT, input=data, timeout=60)


def inventory(project):
    names = []
    for folder, dirs, files in os.walk(project):
        dirs[:] = [d for d in dirs if not d.startswith(".") and d not in SKIP]
        names += ["res://" + (Path(folder) / n).relative_to(project).as_posix()
                  for n in files if n.endswith(".gdshader")]
    names.sort()
    require(len(names) == len(set(names)) == COUNT and digest(names) == CATALOG,
            "canonical 191-path catalog differs")
    modes = {}
    for name in names:
        p = project / name[6:]
        require(p.is_file() and p.resolve() == p, "nonregular shader: " + name)
        m = re.search(r"(?m)^\s*shader_type\s+(\w+)\s*;", p.read_text(encoding="utf-8"))
        require(m and m[1] in MODES, "unknown shader mode: " + name)
        modes[name] = MODES[m[1]]
    return names, modes


def provenance(commit):
    require(re.fullmatch(r"[0-9a-f]{40}", commit), "exact commit required")
    require(git("rev-parse", "HEAD").decode().strip() == commit, "unexpected HEAD")
    require(subprocess.run(["git", "diff", "--quiet", "HEAD", "--", "fishing_3d", "ci"],
                           cwd=ROOT, timeout=60).returncode == 0, "dirty tracked checkout")
    return git("rev-parse", "HEAD^{tree}").decode().strip()


def scope(commit, run, shard, names):
    require(re.fullmatch(r"[0-9a-f]{40}", commit) and re.fullmatch(r"[0-9a-f]{32}", run),
            "invalid commit/run identity")
    require(type(shard) is int and 1 <= shard <= 4, "invalid shard number")
    require(len(names) == len(set(names)) == COUNT and names == sorted(names) and digest(names) == CATALOG,
            "catalog changed or noncanonical")
    start, end = (shard - 1) * SIZE, min(shard * SIZE, COUNT)
    subset = names[start:end]
    return {"commit": commit, "run": run, "shard": shard, "start": start, "end": end,
            "catalog": CATALOG, "subset": digest(subset)}, subset


def scope_text(s):
    return " ".join(f"{k}={s[k]}" for k in ("commit", "run", "shard", "start", "end", "catalog", "subset"))


def imported_sidecar(path):
    # Godot rewrites these cache-related fields during 4.8 import. Verify all
    # other settings against source and hash the actual sidecars separately.
    return [line for line in path.read_text(encoding="utf-8").splitlines()
            if line and line not in IMPORT_DEFAULTS and not line.startswith('uid="')]


def verify_project(project):
    """Byte-check prepared copy against immutable HEAD; LFS pointers against
    content size/SHA. Generated sidecar UID/default fields are not source edits.
    Never treat an imported cache stamp alone as source verification."""
    require(project != ROOT / "fishing_3d", "use a separate prepared project")
    require((project / ".godot/.gate-engine").read_text().strip() == ENGINE and
            (project / ".godot/imported").is_dir(), "missing exact import stamp/cache")
    raw = git("ls-tree", "-rz", "HEAD", "--", "fishing_3d").split(b"\0")
    entries = [x.split(b"\t", 1) for x in raw if x]
    paths = b"\0".join(path for _, path in entries) + b"\0"
    attrs = git("check-attr", "--cached", "-z", "--stdin", "filter", data=paths).split(b"\0")
    require(attrs[-1] == b"" and attrs[::3] == paths.split(b"\0"), "incomplete attributes")
    sidecars = hashlib.sha256()
    tracked = {Path(os.fsdecode(path)).relative_to("fishing_3d").as_posix() for _, path in entries}
    lfs = 0
    for (meta, path), (_, _, attr) in zip(entries, zip(attrs[:-1:3], attrs[1::3], attrs[2::3]), strict=True):
        rel = Path(os.fsdecode(path)).relative_to("fishing_3d")
        f = project / rel
        require(f.is_file() and f.resolve() == f, "missing/nonregular source " + str(rel))
        if attr == b"lfs":
            pointer = git("show", f"HEAD:{os.fsdecode(path)}")
            match = re.fullmatch(rb"version https://git-lfs.github.com/spec/v1\noid sha256:([0-9a-f]{64})\nsize (\d+)\n", pointer)
            require(match and f.stat().st_size == int(match[2]) and sha(f) == match[1].decode(),
                    "LFS mismatch " + str(rel))
            lfs += 1
        elif rel.suffix == ".import":
            require(imported_sidecar(f) == imported_sidecar(ROOT / "fishing_3d" / rel),
                    "unexpected imported sidecar changes " + str(rel))
            sidecars.update(str(rel).encode() + b"\0" + sha(f).encode() + b"\n")
        else:
            h = hashlib.sha1(f"blob {f.stat().st_size}\0".encode())
            with f.open("rb") as inp:
                while data := inp.read(1024 * 1024):
                    h.update(data)
            require(h.hexdigest() == meta.split()[-1].decode(), "source blob mismatch " + str(rel))
    # No arbitrary added source in a prepared copy. Godot may generate
    # sidecars for tracked assets; include any new sidecars in the fingerprint.
    for folder, dirs, files in os.walk(project):
        for name in dirs:
            require(not (Path(folder) / name).is_symlink(), "unexpected linked project directory")
        dirs[:] = sorted(name for name in dirs if name != ".godot")
        for name in sorted(files):
            f = Path(folder) / name
            rel = f.relative_to(project).as_posix()
            require(f.resolve() == f, "unexpected linked project file")
            if rel in tracked or rel == "override.cfg":
                continue
            require(f.suffix in (".uid", ".import") and str(Path(rel).with_suffix("")) in tracked,
                    "unexpected prepared project file " + rel)
            sidecars.update(rel.encode() + b"\0" + sha(f).encode() + b"\n")
    # The override used by the original software renderer, plus stdout flush.
    override = project / "override.cfg"
    expected = "[application]\nrun/flush_stdout_on_print=true\n[rendering]\ntextures/default_filters/anisotropic_filtering_level=0\n"
    require(override.is_file() and override.read_text() == expected, "wrong/missing isolated visual override")
    require(lfs > 0, "no hydrated LFS")
    return {"tracked_files": len(entries), "lfs": lfs, "generated_sidecars_sha256": sidecars.hexdigest()}


def sample(group):
    """Current Linux process-group RSS sum (shared pages double-counted), live
    CPU time, not unique memory, hard cgroup limit, or whole-job CPU."""
    ticks = os.sysconf("SC_CLK_TCK")
    pages = os.sysconf("SC_PAGE_SIZE")
    count = rss = cpu = 0
    for p in Path("/proc").iterdir():
        if not p.name.isdecimal():
            continue
        try:
            st = (p / "stat").read_text(errors="replace")
            fields = st[st.rfind(")") + 2:].split()
            if int(fields[2]) != group or fields[0] == "Z":
                continue
            count += 1
            cpu += int(fields[11]) + int(fields[12])
            rss += max(0, int(fields[21])) * pages
        except (OSError, ValueError, IndexError):
            continue
    return {"members": count, "rss_bytes_sum": rss, "cpu_live_s": cpu / ticks}


def preflight(output, rss_mib, limit):
    require(sys.platform.startswith("linux") and 1024 <= rss_mib <= MAX_RSS_MIB and
            30 <= limit <= MAX_TIMEOUT, "unsupported platform or resource bounds")
    require(shutil.which("xvfb-run", path=os.defpath) and shutil.which("Xvfb", path=os.defpath), "Xvfb unavailable")
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM):
            pass
    except OSError as e:
        raise DiagnosticError(f"local display socket unavailable: {e}") from e
    memory = re.search(r"(?m)^MemAvailable:\s+(\d+)", Path("/proc/meminfo").read_text())
    require(memory is not None, "memory headroom unavailable")
    available = int(memory[1]) * 1024
    # Also account for exposed cgroup-v2 maximum/headroom. No pretending to
    # install a cgroup or to guarantee RSS between samples.
    cgroup = None
    try:
        cg = next(line.split(":", 2)[2] for line in Path("/proc/self/cgroup").read_text().splitlines() if line.startswith("0::"))
        root = Path("/sys/fs/cgroup") / cg.lstrip("/")
        if not (root / "memory.max").exists():
            root = Path("/sys/fs/cgroup")
        value = (root / "memory.max").read_text().strip()
        if value != "max":
            cgroup = int(value) - int((root / "memory.current").read_text())
            available = min(available, cgroup)
    except (OSError, StopIteration, ValueError):
        pass
    disk = shutil.disk_usage(output).free
    require(available >= (rss_mib + 1024) * MIB and disk >= 1024 * MIB,
            f"insufficient preflight headroom: memory={available}, disk={disk}")
    return {"memory_headroom_bytes": available, "cgroup_headroom_bytes": cgroup, "disk_free": disk,
            "rss_sample_limit_mib": rss_mib, "timeout_s": limit}


def validate_log(log, s, paths, modes):
    clean = re.sub(r"\x1b\[[\d;]*m", "", log)
    require("ERROR:" not in clean and "\ufffd" not in clean, "shader ERROR/invalid UTF8")
    lines = clean.splitlines()
    require(not any(x.lstrip().startswith(("SHADER_CHECK ", "SHADER_CHECK_INVENTORY ")) for x in lines),
            "combined or inventory marker cannot satisfy a shard")
    scopes = [x for x in lines if x.lstrip().startswith("SHADER_DIAG_SCOPE")]
    require(scopes == ["SHADER_DIAG_SCOPE " + scope_text(s)], "missing/duplicate/incorrect scope")
    render = [x for x in lines if x.lstrip().startswith("SHADER_DIAG_RENDERER")]
    require(len(render) == 1 and re.fullmatch(r"SHADER_DIAG_RENDERER method=forward_plus driver=vulkan display=(?:x11|wayland) device=true adapter=.+", render[0]) and
            re.search(r"llvmpipe|lavapipe", render[0], re.I), "not real software Forward+ Vulkan")
    progress = []
    for x in lines:
        m = re.fullmatch(r"SHADER_CHECK_PROGRESS elapsed_ms=\d+ (.*)", x)
        if m:
            progress.append(m[1])
        elif x.lstrip().startswith("SHADER_CHECK_PROGRESS"):
            raise DiagnosticError("malformed progress")
    require([x for x in progress if x.startswith("catalog ")] ==
            [f"catalog files={COUNT} inventory_sha256={CATALOG}"], "full catalog receipt mismatch")
    expected = []
    n = len(paths)
    for i, path in enumerate(paths, 1):
        expected += [f"shader_begin {i}/{n} path={path}",
                     f"shader_setup {i}/{n} mode={modes[path]} drawn={i} skipped=0"]
    require([x for x in progress if x.startswith(("shader_begin", "shader_setup"))] == expected,
            "per-path setup evidence mismatch")
    skies = sum(modes[x] == 3 for x in paths)
    spatial = sum(modes[x] == 0 for x in paths)
    fog = sum(modes[x] == 4 for x in paths)
    canvas = sum(modes[x] == 1 for x in paths)
    require([x for x in progress if x.startswith("splash_setup")] == ["splash_setup_begin", "splash_setup_done"],
            "inline Splash setup not witnessed")
    require([x for x in progress if x.startswith("layout_ready")] ==
            [f"layout_ready drawn={n} skipped=0 skies={skies} spatial={spatial} fog={fog} canvas={canvas}"],
            "layout evidence mismatch")
    frames = 12 + 2 * skies
    require([x for x in progress if x.startswith("frame_enter")] ==
            [f"frame_enter frame={i}" for i in range(1, frames + 1)], "frame evidence mismatch")
    require([x for x in progress if x.startswith("sky_switch")] ==
            [f"sky_switch frame={j} index={i}" for i in range(skies) for j in (2+2*i, 3+2*i)],
            "sky rotation evidence mismatch")
    draws = [x for x in progress if x.startswith("frame_post_draw")]
    require([x for x in progress if x == "scene_ready"] == ["scene_ready"] and progress.index("scene_ready") < progress.index(expected[0]) < progress.index(expected[-1]) < progress.index("splash_setup_begin") < progress.index("splash_setup_done") < progress.index(next(x for x in progress if x.startswith("layout_ready"))) < progress.index("frame_enter frame=1"),
            "setup phases out of order")
    require(draws and draws == [f"frame_post_draw event={i}" for i in range(1, len(draws)+1)],
            "no contiguous real render callbacks")
    markers = [(i, x) for i, x in enumerate(lines) if x.lstrip().startswith("SHADER_DIAG_PASS")]
    require(len(markers) == 1, "missing or duplicate diagnostic final marker")
    i, marker = markers[0]
    before = sum(bool(re.fullmatch(r"SHADER_CHECK_PROGRESS elapsed_ms=\d+ frame_post_draw event=\d+", x)) for x in lines[:i])
    require(before > 0 and marker == f"SHADER_DIAG_PASS {scope_text(s)} count={n} frames={frames} post_draw={before}",
            "final scope/count/frame/callback mismatch")
    require(sum(x.startswith("SHADER_CHECK_TIME ") for x in lines) == 1 and
            any(x.startswith("SHADER_CHECK_TIME ") for x in lines[:i]), "missing/duplicate timing evidence")
    require(lines.index(scopes[0]) < lines.index(render[0]) < i and
            not any(x.startswith("SHADER_CHECK_PROGRESS") and "frame_post_draw" not in x for x in lines[i+1:]),
            "scope/render/final ordering mismatch")
    return {"count": n, "paths": paths, "frames": frames, "post_draw_at_receipt": before,
            "mode_counts": {k: sum(modes[x] == v for x in paths) for k, v in MODES.items()}}


def write_json(path, data):
    # Atomic final receipt; a killed runner may only leave started.json/logs.
    require(not path.exists(), "refusing to overwrite evidence " + path.name)
    tmp = path.with_suffix(path.suffix + ".tmp")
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


def run_process(command, cwd, env, output, limit, rss_mib, *, sampler=sample,
                poll=SAMPLE_SECONDS, heartbeat=HEARTBEAT, log_cap=MAX_LOG):
    started = time.monotonic()
    raw = output / "shader.log"
    heart = output / "heartbeat.jsonl"
    proc = None
    reason = "interrupted"
    peak = 0
    last = -heartbeat
    rc = None
    displayed = 0
    class Terminated(Exception):
        pass
    def on_term(*_):
        raise Terminated()
    prev = signal.signal(signal.SIGTERM, on_term)
    try:
        with raw.open("xb", buffering=0) as f, heart.open("x", encoding="utf-8") as h:
            proc = subprocess.Popen(command, cwd=cwd, env=env, stdout=f, stderr=subprocess.STDOUT,
                                    start_new_session=True)
            while proc.poll() is None:
                elapsed = time.monotonic() - started
                if elapsed >= limit:
                    reason = "timeout"
                    break
                if raw.stat().st_size > log_cap:
                    reason = "log_limit"
                    break
                try:
                    v = sampler(proc.pid)
                except (OSError, ValueError, IndexError):
                    reason = "resource_sample_unavailable"
                    break
                if not v["members"] and proc.poll() is None:
                    reason = "resource_sample_unavailable"
                    break
                peak = max(peak, v["rss_bytes_sum"])
                if v["rss_bytes_sum"] > rss_mib * MIB:
                    reason = "rss_limit"
                    break
                if elapsed - last >= heartbeat:
                    beat = {"elapsed_s": round(elapsed, 3), **v, "peak_sample_rss": peak, "log_bytes": raw.stat().st_size}
                    h.write(json.dumps(beat) + "\n")
                    h.flush()
                    os.fsync(h.fileno())
                    os.fsync(f.fileno())
                    print("SHADER_DIAG_HEARTBEAT", json.dumps(beat), flush=True)
                    last = elapsed
                # Child writes directly to file, so partial evidence survives.
                # Console is only a bounded progress mirror; raw log is truth.
                with raw.open("rb") as mirror:
                    mirror.seek(displayed)
                    chunk = mirror.read(65536)
                displayed += len(chunk)
                if chunk:
                    print(chunk.decode(errors="replace").replace("::", ": :"), flush=True)
                time.sleep(min(poll, max(0, limit - elapsed)))
            else:
                reason = "exit"
                try:
                    if sampler(proc.pid)["members"]:
                        reason = "descendant_after_exit"
                except (OSError, ValueError, IndexError):
                    reason = "resource_sample_unavailable"
            os.fsync(f.fileno())
            if raw.stat().st_size > log_cap:
                reason = "log_limit"
            else:
                with raw.open("rb") as mirror:
                    mirror.seek(displayed)
                    # Bounded final mirror; the complete raw file is the artifact.
                    tail = mirror.read(65536)
                if tail:
                    print(tail.decode(errors="replace").replace("::", ": :"), flush=True)
    except Terminated:
        reason = "SIGTERM"
    finally:
        try:
            if proc is not None:
                # Even a wrapper which exited can leave descendants.
                if reason != "exit" or proc.poll() is None:
                    try:
                        os.killpg(proc.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                rc = proc.wait(timeout=10)
        finally:
            signal.signal(signal.SIGTERM, prev)
    return {"reason": reason, "exit": rc, "elapsed_s": round(time.monotonic() - started, 3),
            "peak_sample_rss_bytes_sum": peak, "log_sha256": sha(raw), "heartbeat_sha256": sha(heart)}


def do_run(args):
    names, modes = inventory(ROOT / "fishing_3d")
    s, paths = scope(args.commit, args.run_id, args.shard, names)
    tree = provenance(args.commit)
    output = args.output.resolve() / f"shard-{args.shard}"
    require(not output.is_relative_to(ROOT / "fishing_3d") and
            not output.is_relative_to(args.project.resolve()), "output must be outside source/project")
    output.mkdir(parents=True, exist_ok=False)
    start = {"schema": 1, "scope": s, "tree": tree, "engine": ENGINE, "engine_sha256": ENGINE_SHA,
             "rss_limit_mib": args.rss_limit_mib, "timeout_s": args.timeout, "state": "started"}
    write_json(output / "started.json", start)
    result = {"schema": 1, "state": "failed", "scope": s, "tree": tree, "engine": ENGINE, "engine_sha256": ENGINE_SHA,
              "started_sha256": sha(output / "started.json")}
    try:
        resource = preflight(output, args.rss_limit_mib, args.timeout)
        project, engine, icd = args.project.resolve(), args.engine.resolve(), args.icd.resolve()
        require(sha(engine) == ENGINE_SHA, "wrong official editor binary")
        require(subprocess.check_output([engine, "--version"], timeout=30, env={"PATH": os.defpath, "LANG": "C.UTF-8"}).decode().strip() == ENGINE,
                "wrong editor build")
        icd_data = json.loads(icd.read_text())
        require("libvulkan_lvp" in Path(icd_data["ICD"]["library_path"]).name, "not a lavapipe ICD")
        source = verify_project(project)
        actual, actual_modes = inventory(project)
        require(actual == names and actual_modes == modes, "prepared shader inventory differs")
        profile = output / "profile"
        profile.mkdir()
        dirs = {k: str(profile / k.lower()) for k in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_RUNTIME_DIR", "MESA_SHADER_CACHE_DIR")}
        for value in dirs.values():
            Path(value).mkdir(mode=0o700)
        env = {"PATH": os.defpath, "LANG": "C.UTF-8", **dirs, "VK_ICD_FILENAMES": str(icd),
               "VK_DRIVER_FILES": str(icd), "MESA_SHADER_CACHE_MAX_SIZE": "256M"}
        cmd = ["xvfb-run", "-a", "-s", "-screen 0 2048x1152x24", str(engine), "--audio-driver", "Dummy",
               "--rendering-method", "forward_plus", "--rendering-driver", "vulkan", "--resolution", "640x360",
               "--script", "tools/ShaderCheck.gd", "--", f"--diagnostic-shard={args.shard}",
               f"--diagnostic-commit={args.commit}", f"--diagnostic-run={args.run_id}", f"--diagnostic-catalog={CATALOG}"]
        write_json(output / "preflight.json", {**resource, **source, "icd_sha256": sha(icd), "command": cmd})
        result["preflight_sha256"] = sha(output / "preflight.json")
        result["process"] = run_process(cmd, project, env, output, args.timeout, args.rss_limit_mib)
        require(result["process"]["reason"] == "exit" and result["process"]["exit"] == 0,
                "process stopped: " + str(result["process"]["reason"]))
        result["evidence"] = validate_log((output / "shader.log").read_text(encoding="utf-8", errors="replace"), s, paths, modes)
        result["state"] = "pass"
    except (DiagnosticError, OSError, ValueError, KeyError, subprocess.SubprocessError) as e:
        result["failure"] = str(e)
    finally:
        write_json(output / "receipt.json", result)
        print("SHADER_DIAG_RESULT", json.dumps(result, ensure_ascii=False), flush=True)
    return 0 if result["state"] == "pass" else (143 if result.get("process", {}).get("reason") == "SIGTERM" else 1)


def aggregate(output, commit, run, tree, names, modes):
    require({p.name for p in output.glob("shard-*")} == {f"shard-{i}" for i in range(1, 5)}, "missing/extra shard directories")
    total, seen = 0, set()
    results = []
    input_identity = None
    for i in range(1, 5):
        s, paths = scope(commit, run, i, names)
        d = output / f"shard-{i}"
        receipt = json.loads((d / "receipt.json").read_text())
        started = json.loads((d / "started.json").read_text())
        require(started["schema"] == 1 and started["state"] == "started" and 1024 <= started["rss_limit_mib"] <= MAX_RSS_MIB and 30 <= started["timeout_s"] <= MAX_TIMEOUT and started["scope"] == s and started["tree"] == tree and started["engine"] == ENGINE and started["engine_sha256"] == ENGINE_SHA,
                "started receipt identity differs")
        require(receipt["schema"] == 1 and receipt["started_sha256"] == sha(d / "started.json") and receipt["preflight_sha256"] == sha(d / "preflight.json") and receipt["state"] == "pass" and receipt["scope"] == s and receipt["tree"] == tree and receipt["engine"] == ENGINE and receipt["engine_sha256"] == ENGINE_SHA,
                "shard receipt identity/state mismatch")
        pre = json.loads((d / "preflight.json").read_text())
        require(pre["timeout_s"] == started["timeout_s"] and pre["rss_sample_limit_mib"] == started["rss_limit_mib"] and
                pre["tracked_files"] > 0 and pre["lfs"] > 0 and pre["disk_free"] >= 1024 * MIB and
                pre["memory_headroom_bytes"] >= (started["rss_limit_mib"] + 1024) * MIB, "preflight receipt mismatch")
        expected_tail = ["--audio-driver", "Dummy", "--rendering-method", "forward_plus", "--rendering-driver", "vulkan",
                         "--resolution", "640x360", "--script", "tools/ShaderCheck.gd", "--", f"--diagnostic-shard={i}",
                         f"--diagnostic-commit={commit}", f"--diagnostic-run={run}", f"--diagnostic-catalog={CATALOG}"]
        require(pre["command"][:4] == ["xvfb-run", "-a", "-s", "-screen 0 2048x1152x24"] and
                pre["command"][5:] == expected_tail, "command receipt mismatch")
        identity = (pre["tracked_files"], pre["lfs"], pre["generated_sidecars_sha256"], pre["icd_sha256"])
        require(input_identity is None or input_identity == identity, "prepared inputs differ between shards")
        input_identity = identity
        proc = receipt["process"]
        require(proc["reason"] == "exit" and proc["exit"] == 0 and
                (d / "shader.log").stat().st_size <= MAX_LOG and
                sha(d / "shader.log") == proc["log_sha256"] and sha(d / "heartbeat.jsonl") == proc["heartbeat_sha256"],
                "missing/invalid process/log evidence")
        require(0 <= proc["peak_sample_rss_bytes_sum"] <= started["rss_limit_mib"] * MIB and
                proc["elapsed_s"] <= started["timeout_s"] + 10, "resource receipt mismatch")
        beats = [json.loads(x) for x in (d / "heartbeat.jsonl").read_text().splitlines()]
        require(beats and all(0 <= b["elapsed_s"] <= started["timeout_s"] and b["members"] > 0 and
                              0 <= b["rss_bytes_sum"] <= b["peak_sample_rss"] <= proc["peak_sample_rss_bytes_sum"] and
                              0 <= b["log_bytes"] <= MAX_LOG and b["cpu_live_s"] >= 0 for b in beats),
                "invalid/missing heartbeat evidence")
        require(all(a["elapsed_s"] <= b["elapsed_s"] and a["peak_sample_rss"] <= b["peak_sample_rss"] and
                    a["log_bytes"] <= b["log_bytes"] for a, b in zip(beats, beats[1:])), "heartbeat order mismatch")
        actual = validate_log((d / "shader.log").read_text(encoding="utf-8", errors="replace"), s, paths, modes)
        require(actual == receipt["evidence"] and not seen.intersection(paths), "duplicate or forged path receipt")
        seen.update(paths)
        total += actual["count"]
        results.append({"shard": i, "count": actual["count"], "receipt_sha256": sha(d / "receipt.json")})
    require(total == COUNT and sorted(seen) == names and digest(sorted(seen)) == CATALOG, "incomplete aggregate")
    return {"state": "diagnostic_only", "commit": commit, "tree": tree, "run": run, "catalog": CATALOG,
            "files": total, "shards": results, "combined_gate": False}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    sub = p.add_subparsers(dest="action", required=True)
    def shared(name):
        a = sub.add_parser(name)
        a.add_argument("--commit", required=True)
        a.add_argument("--run-id", required=True)
        a.add_argument("--output", type=Path, required=True)
        return a
    r = shared("run")
    r.add_argument("--shard", type=int, required=True, choices=range(1, 5))
    r.add_argument("--project", type=Path, required=True)
    r.add_argument("--engine", type=Path, required=True)
    r.add_argument("--icd", type=Path, required=True)
    r.add_argument("--timeout", type=int, default=600)
    r.add_argument("--rss-limit-mib", type=int, default=6144)
    a = shared("aggregate")
    args = p.parse_args()
    if args.action == "run":
        return do_run(args)
    names, modes = inventory(ROOT / "fishing_3d")
    tree = provenance(args.commit)
    result = aggregate(args.output.resolve(), args.commit, args.run_id, tree, names, modes)
    write_json(args.output.resolve() / "aggregate.json", result)
    print("SHADER_DIAG_AGGREGATE", json.dumps(result), flush=True)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (DiagnosticError, OSError, ValueError, KeyError, subprocess.SubprocessError) as e:
        print("SHADER_DIAG_FAILED", e, file=sys.stderr)
        sys.exit(1)
