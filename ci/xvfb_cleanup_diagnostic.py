"""Nonmerge diagnostic branch: actual Xvfb/X11 draw-readback lifecycle only.
No product checkout, game assets, LFS, import, export or shader acceptance.
"""
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time

spec = importlib.util.spec_from_file_location("gate", Path(__file__).with_name("godot_gate.py"))
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)
PARENT_TREE = "33b2fdef9c7b40348c2100346f91293775a3cdb8"
GATE_BLOB = "0fdce0e5ac5fe07e14e023c7290a429e4eb5ae45"
DIAG_PATHS = [".github/workflows/xvfb-group-cleanup-diagnostic.yml", "ci/xvfb_cleanup_diagnostic.py"]

# A real X11 client draws white pixels to a small mapped window and reads
# them back from the X server. No game binary, GPU, or shader is involved.
# The fixture uses the same unmodified xvfb-run command as the gate.
CLIENT = """import ctypes as c, json, os, pathlib, subprocess, sys, time
mode, output, number = sys.argv[1:]
info = {"pid": os.getpid(), "ppid": os.getppid(), "pgid": os.getpgrp(), "display": os.environ.get("DISPLAY")}
if mode == "linger":
    child = subprocess.Popen([sys.executable, "-c", "import time;time.sleep(60)"],
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    info["intentional_child"] = child.pid
pathlib.Path(output).write_text(json.dumps(info))
if not info["display"]:
    raise SystemExit("missing DISPLAY")
report = subprocess.check_output(["xdpyinfo"], text=True, timeout=5)
if "name of display:" not in report or "X.Org" not in report:
    raise SystemExit("not a live X.Org display")
x = c.CDLL("libX11.so.6")
V, I, U, L = c.c_void_p, c.c_int, c.c_uint, c.c_ulong
def bind(name, result, *args):
    method = getattr(x, name); method.restype = result; method.argtypes = args
    return method
display = bind("XOpenDisplay", V, c.c_char_p)(None)
if not display: raise SystemExit("XOpenDisplay failed")
screen = bind("XDefaultScreen", I, V)(display)
root = bind("XRootWindow", L, V, I)(display, screen)
black = bind("XBlackPixel", L, V, I)(display, screen)
white = bind("XWhitePixel", L, V, I)(display, screen)
create = bind("XCreateSimpleWindow", L, V, L, I, I, U, U, U, L, L)
win = create(display, root, 0, 0, 64, 64, 0, black, black)
gc = bind("XCreateGC", V, V, L, L, V)(display, win, 0, None)
if not win or not gc: raise SystemExit("X draw resource creation failed")
bind("XMapWindow", I, V, L)(display, win)
sync = bind("XSync", I, V, I)
set_color = bind("XSetForeground", I, V, V, L)
fill = bind("XFillRectangle", I, V, L, V, I, I, U, U)
get_image = bind("XGetImage", V, V, L, I, I, U, U, L, I)
get_pixel = bind("XGetPixel", L, V, I, I)
destroy_image = bind("XDestroyImage", I, V)
for frame in range(1, 5):
    set_color(display, gc, white if frame % 2 else black)
    fill(display, win, gc, 0, 0, 64, 64)
    sync(display, 0)
    image = get_image(display, win, 0, 0, 2, 2, L(-1).value, 2)
    if not image: raise SystemExit("XGetImage failed")
    pixel = get_pixel(image, 0, 0)
    destroy_image(image)
    if pixel != (white if frame % 2 else black): raise SystemExit("X11 pixel readback differed")
    print("XVFB_DIAG_X11_DRAW group=%s frame=%d pixel=%d" % (number, frame, pixel), flush=True)
vendor = bind("XServerVendor", c.c_char_p, V)(display).decode("ascii", "replace")
print("XVFB_DIAG_X11 group=%s display=%s vendor=%s" % (number, info["display"], vendor), flush=True)
bind("XFreeGC", I, V, V)(display, gc)
bind("XDestroyWindow", I, V, L)(display, win)
bind("XCloseDisplay", I, V)(display)
# Ensure the actual 1s process sampler witnesses this X11 client.
time.sleep(1.25)
print("SHADER_GROUP_PASS diagnostic_only group=%s x11_draws=4" % number, flush=True)
"""


def require(ok, message):
    if not ok:
        raise SystemExit("XVFB_DIAG failure: " + message)


def git(*args):
    return subprocess.check_output(["git", *args], text=True, timeout=30).strip()


def no_group(pgid):
    try:
        os.killpg(pgid, 0)
    except ProcessLookupError:
        return True
    return False


def verify_draw(raw, number):
    log = raw.read_text(encoding="utf-8")
    require("ERROR:" not in log and "\ufffd" not in log, "X11 client error")
    report = [line for line in log.splitlines() if line.startswith("XVFB_DIAG_X11 ")]
    require(len(report) == 1 and re.fullmatch(rf"XVFB_DIAG_X11 group={number} display=:\d+(?:\.\d+)? vendor=.+", report[0]),
            "not a real X11 client")
    draws = [x for x in log.splitlines() if x.startswith("XVFB_DIAG_X11_DRAW ")]
    require(len(draws) == 4 and all(re.fullmatch(rf"XVFB_DIAG_X11_DRAW group={number} frame={i} pixel=\d+", x)
            for i, x in enumerate(draws, 1)), "missing X11 draw/readback")
    pixels = [int(x.rsplit("=", 1)[1]) for x in draws]
    require(pixels[0] == pixels[2] and pixels[1] == pixels[3] and pixels[0] != pixels[1], "pixel draw/readback not alternating")
    require([x for x in log.splitlines() if x.startswith("SHADER_GROUP_PASS")] ==
            [f"SHADER_GROUP_PASS diagnostic_only group={number} x11_draws=4"], "missing/duplicate fixture marker")


def verify_resources(records, scope):
    # The real gate applies its usual guard; the fixture intentionally has
    # no Godot process, so don't try to manufacture its production receipt.
    require(all(r.get("group_scope") == scope for r in records), "wrong guard scope")
    initial = records[0]
    require(initial["kind"] == "preflight" and initial["status"] == "sufficient" and
            initial["rss_limit"] == g.SHADER_RSS_LIMIT and initial["reserve"] == g.SHADER_RESERVE and
            initial["effective_available"] >= g.SHADER_RSS_LIMIT + g.SHADER_RESERVE, "guard preflight")
    samples = [r for r in records if r["kind"] == "sample"]
    require(samples and all(r["rss_bytes_sum"] <= g.SHADER_RSS_LIMIT and r["effective_available"] >= g.SHADER_RESERVE
            for r in samples), "guard samples")


def main():
    require(git("rev-parse", "HEAD^:ci/godot_gate.py") == GATE_BLOB and
            git("rev-parse", "HEAD:ci/godot_gate.py") == GATE_BLOB, "wrong production gate blob")
    require(git("rev-parse", "HEAD^^{tree}") == PARENT_TREE, "wrong production parent tree")
    require(git("diff", "--name-only", "HEAD^", "HEAD").splitlines() == DIAG_PATHS, "diagnostic-only paths differ")
    require(not Path("fishing_3d").exists(), "unexpected game checkout")
    wrapper = Path(shutil.which("xvfb-run"))
    print("XVFB_DIAG_PACKAGE", subprocess.check_output(["dpkg-query", "-W", "xvfb", "xauth", "x11-utils"], text=True).strip(), flush=True)
    print("XVFB_DIAG_WRAPPER", json.dumps({"sha256":g.file_sha(wrapper), "path":str(wrapper)}), flush=True)
    print("XVFB_DIAG_SOURCE", json.dumps({"run":os.environ.get("GITHUB_RUN_ID"),"attempt":os.environ.get("GITHUB_RUN_ATTEMPT"),"head": git("rev-parse", "HEAD"), "tree": git("rev-parse", "HEAD^{tree}"),
          "parent": git("rev-parse", "HEAD^"), "candidate_tree": PARENT_TREE, "gate_blob": GATE_BLOB, "paths": DIAG_PATHS}), flush=True)
    with tempfile.TemporaryDirectory(prefix="xvfb-cleanup-diagnostic-") as tmp:
        work = Path(tmp)
        client = work / "client.py"
        client.write_text(CLIENT, encoding="utf-8")
        deadline = time.monotonic() + 240  # one short diagnostic, not production's 1648s gate
        for number in range(1, 6):
            profile = work / f"profile-{number}"
            profile.mkdir()
            env = g.gate_env(profile)
            raw, guard, pidfile = profile / "renderer.log", profile / "resource.jsonl", profile / "pid.json"
            scope = f"diagnostic-only head={git('rev-parse','HEAD')} run={os.environ.get('GITHUB_RUN_ID')} attempt={os.environ.get('GITHUB_RUN_ATTEMPT')} group={number}"
            marker = rf"(?m)^SHADER_GROUP_PASS diagnostic_only group={number} x11_draws=4$"
            command = ["xvfb-run", "-a", "-s", f"-screen 0 {g.SCREEN}", sys.executable, str(client),
                       "normal" if number < 5 else "linger", str(pidfile), str(number)]
            before = g.child_subreaper()
            start = time.monotonic()
            failed = None
            try:
                g.stream_shader_check(command, cwd=profile, env=env, limit=45, absolute_deadline=deadline,
                                      marker=marker, raw_path=raw, guard_path=guard, guarded=True, shard=True, group_scope=scope)
            except SystemExit as error:
                failed = str(error)
            verify_draw(raw, number)
            info = json.loads(pidfile.read_text())
            require(no_group(info["pgid"]), f"group {number} not kernel-empty after cleanup")
            require(g.child_subreaper() == before, "subreaper flag not restored")
            records = [json.loads(x) for x in guard.read_text().splitlines()]
            verify_resources(records, scope)
            if number < 5:
                require(failed is None, f"group {number} unexpectedly failed: {failed}")
                require(records[-1]["kind"] == "group_exit" and records[-1]["exit"] == 0 and
                        records[-1]["group_empty"] is True, "kernel group exit receipt missing")
            else:
                require(failed == "Renderer process group still exists or cannot prove exit", f"wrong negative result: {failed}")
                require(not any(x["kind"] == "group_exit" for x in records), "negative control forged success")
                child = info["intentional_child"]
                require(any(row["kind"] == "cleanup_failure" and row.get("reason") == "deadline" and
                            any(m["pid"] == child and m["state"] != "Z" for m in row.get("members", [])) for row in records),
                        "did not detect intentional live child")
                require(not Path(f"/proc/{child}/stat").exists(), "intentional child not reaped")
            print("XVFB_DIAG_GROUP_RESULT", json.dumps({"group": number, "client": info,
                  "wall_s": time.monotonic() - start, "kernel_group_absent": True,
                  "expected_linger_failure": number == 5, "actual_failure": failed}), flush=True)
        require(time.monotonic() <= deadline, "diagnostic shared deadline exceeded")
    print("XVFB_DIAG_COMPLETE four real X11 draw/readback groups clean; intentional lingering child rejected and cleaned; NOT desktop acceptance", flush=True)


if __name__ == "__main__":
    main()
