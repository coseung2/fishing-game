"""Run with Python 3.11+ and the actual Godot executable (not a launcher)."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

PROJECT = Path(__file__).resolve().parents[1] / "fishing_3d"
WORKER = """extends SceneTree
const Journal = preload("res://scripts/save/CatchJournal.gd")
class Stalled extends Journal:
    func _promote(_tmp: String) -> Error:
        var ready := FileAccess.open(_path + ".ready", FileAccess.WRITE)
        ready.store_string(str(OS.get_process_id()))
        ready.close()
        OS.delay_msec(60000)
        return FAILED

func _initialize():
    var args := OS.get_cmdline_user_args()
    var writer = Stalled.new(args[0], 5) if args[1] == "hold" else Journal.new(args[0], 5)
    var result = writer.append({"id": 2, "cm": 31})
    print("RESULT=", result)
    quit(0 if result == (ERR_LOCKED if args[1] == "blocked" else OK) else 1)
"""


def check(engine, root):
    script = root / "writer.gd"
    script.write_text(WORKER, encoding="utf-8")
    journal = root / "catch.json"
    original = [{"id": 1, "cm": 20}]
    journal.write_text(json.dumps(original), encoding="utf-8")
    ready = root / "catch.json.ready"
    lock = root / "catch.json.writing"

    def launch(mode):
        profile = str(root / mode)
        env = dict(os.environ, APPDATA=profile, LOCALAPPDATA=profile, XDG_DATA_HOME=profile, HOME=profile)
        return subprocess.Popen([engine, "--headless", "--audio-driver", "Dummy", "--log-file",
                                 root / (mode + ".log"), "--script", script, "--", journal.as_posix(), mode],
                                cwd=PROJECT, env=env)

    def require(condition, reason):
        if not condition:
            raise RuntimeError(reason)

    def run(mode):
        with launch(mode) as worker:
            try:
                require(worker.wait(timeout=25) == 0, mode + " failed: " + (root / (mode + ".log")).read_text(encoding="utf-8"))
            finally:
                if worker.poll() is None:
                    worker.kill()
        log = (root / (mode + ".log")).read_text(encoding="utf-8")
        require("RESULT=" in log and "ERROR:" not in log, log)

    with launch("hold") as owner:
        try:
            deadline = time.monotonic() + 25
            while not ready.exists() or not ready.stat().st_size:
                require(owner.poll() is None and time.monotonic() < deadline, "writer did not reach promotion")
                time.sleep(0.05)
            require(int(ready.read_text()) == owner.pid, "pass the Godot executable directly")
            run("blocked")
            require(owner.poll() is None and json.loads(journal.read_text()) == original, "live owner lost")
        finally:
            if owner.poll() is None:
                owner.kill()
    require(lock.is_dir() and any(lock.iterdir()), "no orphaned claim")
    run("recover")
    require(json.loads(journal.read_text()) == original + [{"id": 2, "cm": 31}], "wrong recovery")
    require(json.loads((root / "catch.json.bak").read_text()) == original and not lock.exists(), "backup or lock")
    print("Journal crash: live contender blocked, killed before promote, recovered exactly once")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        check(sys.argv[1], Path(folder))
