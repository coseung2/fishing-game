#!/usr/bin/env python3
"""Optional private Actions gate for the native journal lock; not the release builder."""
import argparse
from contextlib import contextmanager, ExitStack
import ctypes as C
from dataclasses import dataclass
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import time


REPLAY_BLOB = "079a30ee8ec24dc8b183bd395609de3afada12d1"  # exact delivered #21
BASELINE_PACKAGE = {
    "exe": {"bytes": 104576512, "sha256": "6a0266cb7571aa4d437a32094acd353f020c77dcf7ff5a3305ae45d0609e5c20"},
    "pck": {"bytes": 72441040, "sha256": "9bbe2c1029efe59eb6dcf3da45c3c5eff63d77f267d20d321f1df5ac2f0f4471"},
}
# Baseline negative is intentionally not a success, even when positively proven.
KNOWN_UNPROTECTED = 42
ADMISSION = "SANBIT_NATIVE_SAVE_ADMISSION="
READER = "SANBIT_NATIVE_JOURNAL_OPEN="
JOURNAL_NAME = "reservoir_demo_v1.json"
LOCK_SUFFIX = ".instance-lock"
DIALOG_CAPTION = "산빛 저수지"


class ContractFailure(RuntimeError):
    pass


def need(ok, message):
    if not ok:
        raise ContractFailure(message)


def local_module(name):
    path = Path(__file__).resolve().with_name(name + ".py")
    if name == "windows_play_replay":
        data = path.read_bytes()
        blob = hashlib.sha1(b"blob %d\0" % len(data) + data, usedforsecurity=False).hexdigest()
        need(blob == REPLAY_BLOB, "The original #21 render/input replay must not be modified")
    spec = importlib.util.spec_from_file_location("_session_lock_" + name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def admission(text):
    """Exact ordered admission markers from ONE dedicated Godot log.

    A live log can end in a partial line; don't treat that fragment as evidence.
    An ACQUIRED decision without BEGIN is not yet gameplay/journal admission.
    """
    signals = []
    for line in text[:text.rfind("\n") + 1].splitlines():
        if line.startswith(ADMISSION):
            signals.append(line.removeprefix(ADMISSION))
        if line.startswith(READER):
            need(line == READER + "BEGIN", "Unexpected native journal-open signal")
            signals.append("BEGIN")
    possibles = {
        (): (None, False),
        ("ACQUIRED",): ("ACQUIRED", False),
        ("ACQUIRED", "BEGIN"): ("ACQUIRED", True),
        ("BUSY",): ("BUSY", False),
        ("UNAVAILABLE",): ("UNAVAILABLE", False),
    }
    need(tuple(signals) in possibles, "Invalid, repeated, or unguarded native journal-open signal")
    return possibles[tuple(signals)]


def journal_name(name):
    f = name.casefold()
    return f != JOURNAL_NAME + LOCK_SUFFIX and (f == JOURNAL_NAME or f.startswith(JOURNAL_NAME + "."))


def no_links(path):
    for parent in (path, *path.parents):
        if os.path.lexists(parent):
            info = parent.lstat()
            need(not stat.S_ISLNK(info.st_mode) and not getattr(info, "st_file_attributes", 0) & 0x400,
                 "A path in the isolated QA profile is a link or reparse point")


def journal_snapshot(journal):
    """Primary, backup, temp and quarantine/archives, including presence and identity."""
    need(journal.name == JOURNAL_NAME, "Unexpected journal basename")
    root = journal.parent
    no_links(root)
    if not root.exists():
        return {}
    out = {}
    for file in sorted(root.iterdir()):
        if not journal_name(file.name):
            continue
        info = file.lstat()
        need(not getattr(info, "st_file_attributes", 0) & 0x400 and stat.S_ISREG(info.st_mode),
             "Journal family contains a non-regular or reparse path")
        need(info.st_size < 8 * 1024 * 1024, "Unexpectedly large synthetic journal file")
        with file.open("rb") as handle:
            data = handle.read((8 * 1024 * 1024) + 1)
        now = file.lstat()
        sig = lambda st: (st.st_dev, st.st_ino, st.st_size, st.st_mtime_ns)
        need(sig(now) == sig(info) and len(data) == info.st_size,
             "Journal changed during read-only verification")
        out[file.name] = {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(),
                          "identity": [info.st_dev, info.st_ino], "mtime_ns": info.st_mtime_ns}
    return out


def changes_in_journal(events):
    return [(action, name) for action, name in events if journal_name(name)]


def single_owner(states):
    need(len(states) == 2 and sum(s == ("ACQUIRED", True) for s in states) == 1
         and sum(s == ("BUSY", False) for s in states) == 1,
         "Exactly one native journal owner and one pre-journal BUSY process required")
    return states.index(("ACQUIRED", True))


@dataclass
class Child:
    name: str
    proc: subprocess.Popen
    console: Path
    log: Path
    journal: Path
    env: dict
    record: dict
    requested_ns: int


def disjoint_positions(area, sizes):
    """Outer-rectangle targets inside the primary work area; never resize."""
    left, top, right, bottom = area
    room_w, room_h = right - left, bottom - top
    (w1, h1), (w2, h2) = sizes
    if min(room_w, room_h, w1, w2, h1, h2) <= 0:
        return None
    # Include breathing room for native window borders and shadows.
    margin, gap = 12, 16
    if w1 + w2 + gap + 2 * margin <= room_w and max(h1, h2) + 2 * margin <= room_h:
        return [(left + margin, top + margin), (left + margin + w1 + gap, top + margin)]
    if h1 + h2 + gap + 2 * margin <= room_h and max(w1, w2) + 2 * margin <= room_w:
        return [(left + margin, top + margin), (left + margin, top + margin + h1 + gap)]
    return None


def disjoint_inside(area, rects):
    left, top, right, bottom = area
    a, b = rects
    fits = all(left <= x < r <= right and top <= y < d <= bottom for x, y, r, d in rects)
    return fits and (a[2] <= b[0] or b[2] <= a[0] or a[3] <= b[1] or b[3] <= a[1])


def client_points(client):
    x, y, right, bottom = client
    w, h = right - x, bottom - y
    return [(x + i, y + j) for i in (3, w // 2, w - 4) for j in (3, h // 2, h - 4)]


def inside(area, rect):
    x, y, r, b = rect
    return area[0] <= x < r <= area[2] and area[1] <= y < b <= area[3]


def intersection(a, b):
    x, y, r, d = max(a[0], b[0]), max(a[1], b[1]), min(a[2], b[2]), min(a[3], b[3])
    return (x, y, r, d) if x < r and y < d else None


def point_inside(rect, x, y):
    return rect[0] <= x < rect[2] and rect[1] <= y < rect[3]


def park_geometry(area, target, peer_outer, peer_client):
    """The target stays wholly on-screen; retain a usable actual peer sliver."""
    visible = intersection(area, peer_client)
    if (not inside(area, target) or inside(area, peer_outer) or inside(area, peer_client) or not visible
            or min(visible[2] - visible[0], visible[3] - visible[1]) < 32
            or any(point_inside(peer_outer, x, y) for x, y in client_points(target))):
        return None
    return visible


def park_position(area, target, peer_outer, peer_client):
    l, t, r, b = area
    px, py, pr, pb = peer_outer
    w, h = pr - px, pb - py
    # Keep a visible strip instead of hiding/minimizing the game window.
    edge_x = min(112, w // 3)
    edge_y = min(112, h // 3)
    ix = max(l, min(px, r - w))
    iy = max(t, min(py, b - h))
    options = [(r - edge_x, iy), (l + edge_x - w, iy),
               (ix, b - edge_y), (ix, t + edge_y - h)]
    viable = []
    for x, y in options:
        candidate = (x, y, x + w, y + h)
        shifted = tuple(coord + delta for coord, delta in
                        zip(peer_client, (x - px, y - py, x - px, y - py), strict=True))
        if park_geometry(area, target, candidate, shifted):
            viable.append((intersection(target, candidate) is not None, (x, y)))
    # Prefer intersecting none of the subject client, even beyond the nine probes.
    return min(viable, key=lambda entry: entry[0])[1] if viable else None


class OwnedClientObstructed(ContractFailure):
    pass


class OwnedWindowPair:
    """Real overlapping clients are never sampled before positive visibility."""

    def __init__(self, qa, desktop, children):
        self.qa, self.desktop = qa, desktop
        self.clients = [(child, self._find_hwnd(child)) for child in children]
        need(len(self.clients) == 2 and len({c.proc.pid for c, _ in self.clients}) == 2
             and len({hwnd for _, hwnd in self.clients}) == 2,
             "Two distinct game-owned top-level windows must exist")
        self._verify_live()
        user = C.WinDLL("user32", use_last_error=True)
        self.set_position = user.SetWindowPos
        self.set_position.argtypes = (C.c_void_p, C.c_void_p, C.c_int, C.c_int,
                                      C.c_int, C.c_int, C.c_uint)
        self.set_position.restype = C.c_int32
        self.window_rect = user.GetWindowRect
        self.window_rect.argtypes = (C.c_void_p, C.POINTER(qa.Rect))
        self.window_rect.restype = C.c_int32
        work_area = user.SystemParametersInfoW
        work_area.argtypes = (C.c_uint, C.c_uint, C.c_void_p, C.c_uint)
        work_area.restype = C.c_int32
        area = qa.Rect()
        self.area = (area.left, area.top, area.right, area.bottom)
        if work_area(0x0030, 0, C.byref(area), 0):  # SPI_GETWORKAREA
            self.area = (area.left, area.top, area.right, area.bottom)
        self.before = self._rectangles()
        self.moved = set()
        self.parked = {}
        self.disjoint = False
        self.record = {"work_area": self.area, "before": self.before, "samples": [],
                       "clients": [{"pid": c.proc.pid, "hwnd": hex(hwnd)} for c, hwnd in self.clients]}

    def _position(self, hwnd, x, y, *, restoring=False):
        need(any(own == hwnd for _, own in self.clients), "Cannot position another process's window")
        if not restoring:
            self._verify_live()
        if self._outer(hwnd)[:2] == (x, y):
            return True
        # No resize, Z-order change, activation or minimization.
        if not self.set_position(hwnd, None, x, y, 0, 0, 0x0015):
            return False
        self.moved.add(hwnd)
        return True

    def place(self):
        need(self.area[2] > self.area[0] and self.area[3] > self.area[1],
             "Usable primary Windows work area not confirmed")
        targets = disjoint_positions(self.area, [(r - x, d - y) for x, y, r, d in self.before])
        if targets and not disjoint_inside(self.area, self.before):
            for (_, hwnd), (x, y) in zip(self.clients, targets, strict=True):
                if not self._position(hwnd, x, y):
                    break
        actual = self._rectangles()
        self.disjoint = disjoint_inside(self.area, actual)
        self.record.update(mode="disjoint" if self.disjoint else "peer-edge-parking", after=actual)
        print("Windows concurrent client layout:", json.dumps(self.record, separators=(",", ":")), flush=True)

    def restore(self):
        restored = []
        for (child, hwnd), orig in zip(self.clients, self.before, strict=True):
            if hwnd not in self.moved:
                continue
            desk = self.desktop
            desk.active_desktop()
            if child.proc.poll() is not None or desk.owner(hwnd)[0] != child.proc.pid:
                continue  # An exited or replaced HWND is never touched.
            need(desk.IsWindowVisible(hwnd) and not desk.IsIconic(hwnd)
                 and self._position(hwnd, *orig[:2], restoring=True) and self._outer(hwnd) == orig,
                 "Could not restore the moved owned window to its original placement")
            restored.append(child.proc.pid)
        self.record["restored_position_pids"] = restored

    def _find_hwnd(self, child):
        desk, qa = self.desktop, self.qa

        def locate():
            need(child.proc.poll() is None, "Concurrent trial process exited before showing its real window")
            desk.active_desktop()
            matches = []

            @desk.callback_type
            def inspect(hwnd, _):
                if (desk.owner(hwnd)[0] == child.proc.pid and desk.IsWindowVisible(hwnd)
                        and not desk.IsIconic(hwnd)):
                    title = C.create_unicode_buffer(128)
                    desk.GetWindowTextW(hwnd, title, len(title))
                    if title.value == qa.TITLE:
                        matches.append(hwnd)
                return 1

            need(desk.EnumWindows(inspect, 0), "Cannot enumerate concurrent owned game windows")
            need(len(matches) <= 1, "Ambiguous concurrent owned game window")
            return matches[0] if matches else None

        hwnd = qa.polling(locate, 50, "real unminimized window of launched child PID")
        need(desk.session(child.proc.pid) == desk.session_id, "Concurrent child is in a different session")
        return hwnd

    def _verify_live(self):
        desk = self.desktop
        desk.active_desktop()
        for child, hwnd in self.clients:
            pid, thread = desk.owner(hwnd)
            need(child.proc.poll() is None and pid == child.proc.pid and thread
                 and desk.IsWindowVisible(hwnd) and not desk.IsIconic(hwnd),
                 "A concurrent child did not remain live with its exact owned unminimized HWND")

    def _outer(self, hwnd):
        bounds = self.qa.Rect()
        need(self.window_rect(hwnd, C.byref(bounds)), "Cannot read an owned outer window rectangle")
        return (bounds.left, bounds.top, bounds.right, bounds.bottom)

    def _rectangles(self):
        self._verify_live()
        return [self._outer(hwnd) for _, hwnd in self.clients]

    def _client(self, hwnd):
        desk, qa = self.desktop, self.qa
        bounds, origin = qa.Rect(), qa.Point()
        need(desk.GetClientRect(hwnd, C.byref(bounds)) and desk.ClientToScreen(hwnd, C.byref(origin)),
             "Cannot measure actual owned client rectangle")
        w, h = bounds.right - bounds.left, bounds.bottom - bounds.top
        need((w, h) == qa.VIEW, "Concurrent client is not the exact unscaled QA viewport")
        return (origin.x, origin.y, origin.x + w, origin.y + h)

    def _peer(self, hwnd):
        return next(other for _, other in self.clients if other != hwnd)

    def _prepare_park(self, hwnd):
        self._verify_live()
        # A target may have been parked for the preceding observation. Its
        # original unscaled client must fit completely before it can be scored.
        original = next(r for (_, mine), r in zip(self.clients, self.before, strict=True) if mine == hwnd)
        need(self._position(hwnd, *original[:2]), "Could not return the sampled owned target to its original spot")
        target = self._client(hwnd)
        need(inside(self.area, target), "Sampled owned client is not wholly inside the actual work area")
        peer = self._peer(hwnd)
        proposed = park_position(self.area, target, self._outer(peer), self._client(peer))
        need(proposed is not None and self._position(peer, *proposed),
             "No measured visible peer edge placement avoids the owned target probes")
        self.parked = {hwnd: peer}
        self._geometry(hwnd)
        self.disjoint = False

    def _geometry(self, hwnd):
        self._verify_live()
        target = self._client(hwnd)
        need(inside(self.area, target), "Sampled owned client left the actual work area")
        if hwnd not in self.parked:
            return target, None
        peer = self.parked[hwnd]
        rect = park_geometry(self.area, target, self._outer(peer), self._client(peer))
        need(rect is not None, "The parked owned peer stopped retaining a safe visible sliver")
        return target, rect

    def _counts(self, hwnd, target):
        desk, qa = self.desktop, self.qa
        peer = self._peer(hwnd)
        owners = dict(target=0, peer=0, other=0, none=0)
        for x, y in client_points(target):
            hit = desk.WindowFromPoint(qa.Point(x, y))
            name = ("none" if not hit else "target" if hit == hwnd or desk.IsChild(hwnd, hit)
                    else "peer" if hit == peer or desk.IsChild(peer, hit) else "other")
            owners[name] += 1
        return owners

    def _peer_visible(self, hwnd, area):
        if area is None:
            return True
        x, y, r, b = area
        return bool(self.desktop.pointer_is_over(self._peer(hwnd), self.qa.Point((x + r) // 2, (y + b) // 2)))

    def __getattr__(self, attr):
        return getattr(self.desktop, attr)

    def _settle(self, child, hwnd):
        qa, desk = self.qa, self.desktop
        if desk.GetForegroundWindow() != hwnd:
            # One ordinary foreground request, never a bypass or another PID.
            desk.SetForegroundWindow(hwnd)

        def is_foreground():
            self._verify_live()
            return True if desk.GetForegroundWindow() == hwnd else None

        qa.polling(is_foreground, 6, "requested owned client in foreground")
        self._verify_live()
        # HWND_TOP without TOPMOST, no move/resize/noactivate.
        need(desk.GetForegroundWindow() == hwnd and self.set_position(hwnd, None, 0, 0, 0, 0, 0x0013),
             "Could not raise the exact owned foreground game window")
        stable, counts = 0, dict(target=0, peer=0, other=0, none=0)

        def clear_and_stable():
            nonlocal stable, counts
            target, sliver = self._geometry(hwnd)
            if desk.GetForegroundWindow() != hwnd:
                stable = 0
                return None
            counts = self._counts(hwnd, target)
            if counts["target"] != 9 or not self._peer_visible(hwnd, sliver):
                stable = 0
                return None
            try:
                desk.guard(child.proc, hwnd)
            except qa.Failure:
                stable = 0
                return None
            stable += 1
            return (target, sliver) if stable >= 4 else None

        try:
            target, sliver = qa.polling(clear_and_stable, 10, "stable unobstructed nine-point owned client",
                                       interval=.10)
        except qa.ProbeTimeout as err:
            self.record.setdefault("obstruction_counts", []).append(counts)
            print("Windows owned point counts:", json.dumps(counts, separators=(",", ":")), flush=True)
            raise OwnedClientObstructed("Stable unobstructed owned client not proven") from err
        self._verify_live()
        row = {"target_pid": child.proc.pid, "target_client": target, "peer_inside_client": sliver,
               "point_owners": counts}
        self.record["samples"].append(row)
        print("Windows owned client capture gate:", json.dumps(row, separators=(",", ":")), flush=True)

    def foreground(self, child):
        self._verify_live()
        matches = [hwnd for owner, hwnd in self.clients if owner is child]
        need(len(matches) == 1 and not self.desktop.held, "Unknown concurrent owned window or an input held")
        hwnd = matches[0]
        if self.disjoint:
            try:
                self._settle(child, hwnd)
                return hwnd
            except OwnedClientObstructed:
                # A disjoint pair can still be unusable in the clipped actual
                # compositor. Try only the deterministic safe peer placement.
                pass
        self._prepare_park(hwnd)
        self._settle(child, hwnd)
        return hwnd

    def scan_frame(self, proc, hwnd, *, full_client=False):
        need(any(child.proc is proc and owned_hwnd == hwnd for child, owned_hwnd in self.clients),
             "Readback not from a positively identified concurrent owned window")
        target, sliver = self._geometry(hwnd)
        need(self._counts(hwnd, target)["target"] == 9 and self._peer_visible(hwnd, sliver),
             "Owned capture geometry/visibility changed before scoring")
        # Exact original 640×360 viewport, foreground and nine-point BitBlt
        # gate; do not capture another window or weaken title scoring.
        frame = self.desktop.scan_frame(proc, hwnd, full_client=full_client)
        after_target, after_sliver = self._geometry(hwnd)
        need((after_target, after_sliver) == (target, sliver)
             and self._counts(hwnd, after_target)["target"] == 9 and self._peer_visible(hwnd, after_sliver),
             "Owned capture geometry/visibility changed while scoring")
        return frame


class LockProbe:
    def __init__(self, qa, observation, desktop, exe, profile, renderer, audio, report):
        self.qa, self.watch, self.desktop = qa, observation.JournalDirectoryWatch, desktop
        self.lock_metadata = observation.lock_metadata
        self.exe, self.profile, self.renderer, self.audio = exe, profile, renderer, audio
        self.report = report
        self.children = []
        self.logs = profile / "lock-qa-logs"

    def stage(self, phase):
        self.report["phase"] = phase
        print("Windows journal lock QA:", phase, flush=True)

    def preflight_profile(self, name):
        env, journal = self.qa.profile_env(self.profile / name)
        # The test creates only its own profile directory; the sentinel and
        # every journal byte must be absent until a real packaged process runs.
        journal.parent.mkdir(parents=True, exist_ok=False)
        no_links(journal)
        return env, journal

    @contextmanager
    def child(self, name, env, journal):
        self.desktop.active_desktop()
        console = self.logs / (name + ".stdout.txt")
        log = self.logs / (name + ".engine.txt")
        argv = [str(self.exe), "--windowed", "--resolution", "640x360",
                "--position", "72,72", "--log-file", str(log)]
        if self.renderer == "opengl3_angle":
            argv += ["--rendering-driver", self.renderer]
        if self.audio == "Dummy":
            argv += ["--audio-driver", self.audio]
        with console.open("xb") as out:
            requested_ns = time.monotonic_ns()
            proc = subprocess.Popen(argv, executable=str(self.exe), cwd=self.exe.parent,
                                    env=env, stdin=subprocess.DEVNULL, stdout=out,
                                    stderr=subprocess.STDOUT, close_fds=True)
            record = {"role": name, "pid": proc.pid, "profile": journal.parent.relative_to(self.profile).parts[0]}
            which = Child(name, proc, console, log, journal, env, record, requested_ns)
            self.report["children"].append(record)
            self.children.append(which)
            try:
                yield which
            finally:
                try:
                    if proc.poll() is None:
                        # Only this exact spawned process handle. This is an abort,
                        # never credited as the intentional post-commit crash test.
                        proc.terminate()
                        proc.wait(timeout=10)
                        record.setdefault("exit_kind", "QA abort")
                    record["exit_code"] = proc.returncode
                finally:
                    self.children.remove(which)

    def plain_log(self, child):
        return self.qa.read_log(child.log)

    def status(self, child):
        own = self.plain_log(child)
        errors = own + "\n" + self.qa.read_log(child.console)
        need(not self.qa.FATAL.search(errors), "Unexpected engine error for " + child.name)
        return admission(own)

    def wait_admitted(self, child):
        def owner():
            need(child.proc.poll() is None, "Game terminated before native admission")
            decision, begin = self.status(child)
            need(decision in (None, "ACQUIRED"), "Expected an independently available profile")
            return True if begin else None
        self.qa.polling(owner, 60, "native admission before journal startup")
        child.record["admission"] = "ACQUIRED"
        child.record["journal_begin"] = True
        self.validate_marker(child)

    def validate_marker(self, child):
        path = child.journal.with_name(JOURNAL_NAME + LOCK_SUFFIX)
        no_links(path.parent)
        return self.lock_metadata(path)  # never opens journal or marker contents

    def window(self, child, pair=None):
        """Use the unchanged #21 visual and renderer contract for an existing owned PID."""
        view = self.qa.Replay.__new__(self.qa.Replay)
        view.desktop = pair if pair is not None else self.desktop
        view.exe, view.profile, view.renderer = self.exe, self.profile, self.renderer
        view.env, view.journal = child.env, child.journal
        view.proc = child.proc
        view.hwnd = pair.foreground(child) if pair is not None else self.desktop.find(child.proc)
        view.console, view.engine_log = child.console, child.log
        info = self.qa.polling(lambda: self.qa.renderer_info(view.check_logs(), self.renderer), 12,
                              "pinned 4.6.1 native Compatibility renderer")
        child.record.update(info, hwnd_owner_pid=child.proc.pid)
        view.report = {"stage": "lock-QA-title", "stages": dict.fromkeys(self.qa.MARKS, False),
                       "process_details": [child.record], "evidence": {}}
        return view

    def title(self, child, pair=None):
        view = self.window(child, pair)
        child.record["real_title"] = view.title()
        return view

    @contextmanager
    def concurrent_windows(self, *children):
        pair = OwnedWindowPair(self.qa, self.desktop, children)
        self.report.setdefault("concurrent_window_layouts", []).append(pair.record)
        try:
            pair.place()
            yield pair
            pair._verify_live()
        finally:
            pair.restore()

    def graceful(self, child):
        view = self.window(child)
        self.desktop.close(child.proc, view.hwnd)
        need(child.proc.wait(timeout=35) == 0, "Owned game did not close normally")
        child.record["exit_kind"] = "normal owned window close"
        view.check_logs()

    def dismiss(self, child, expected="BUSY", exit_code=17):
        """Dismiss only the foreground Win32 modal of the positively blocked PID."""
        user = C.WinDLL("user32", use_last_error=True)
        get_class = user.GetClassNameW
        get_class.argtypes = (C.c_void_p, C.c_wchar_p, C.c_int)
        get_class.restype = C.c_int
        desk = self.desktop

        def owned_modal(hwnd):
            if not hwnd or desk.owner(hwnd)[0] != child.proc.pid or not desk.IsWindowVisible(hwnd):
                return False
            title, cls = C.create_unicode_buffer(128), C.create_unicode_buffer(32)
            desk.GetWindowTextW(hwnd, title, len(title))
            get_class(hwnd, cls, len(cls))
            return cls.value == "#32770" and title.value == DIALOG_CAPTION

        def find_modal():
            need(child.proc.poll() is None, "Blocked process exited without its own modal")
            desk.active_desktop()
            found = []

            @desk.callback_type
            def inspect(hwnd, _):
                if owned_modal(hwnd):
                    found.append(hwnd)
                return 1

            need(desk.EnumWindows(inspect, 0), "Could not enumerate Windows lock dialogs")
            need(len(found) <= 1, "Ambiguous owned Windows lock dialog")
            return found[0] if found else None

        def modal():
            desk.active_desktop()
            hwnd = desk.GetForegroundWindow()
            return hwnd if child.proc.poll() is None and owned_modal(hwnd) else None

        need(self.status(child) == (expected, False) and desk.session(child.proc.pid) == desk.session_id,
             "No exact pre-journal modal decision on the isolated interactive session")
        hwnd = self.qa.polling(find_modal, 15, "owned Korean lock modal")
        if modal() != hwnd:
            # One normal foreground request; never bypass restrictions.
            desk.SetForegroundWindow(hwnd)
            self.qa.polling(lambda: True if modal() == hwnd else None, 4,
                            "owned Korean lock modal in foreground")
        need(modal() == hwnd and not desk.held, "Lock modal lost the exact foreground")
        need(desk.PostMessageW(hwnd, 0x0010, 0, 0), "Could not close the owned lock modal")
        try:
            child.proc.wait(timeout=4)
        except subprocess.TimeoutExpired:
            # Some MessageBox styles can ignore close. A trusted Enter is allowed
            # only after revalidating the exact owner's active/modal focus.
            need(modal() == hwnd and not desk.held, "Owned modal lost foreground before Enter")
            thread = desk.owner(hwnd)[1]
            info = self.qa.GuiInfo()
            info.size = C.sizeof(info)
            need(desk.GetGUIThreadInfo(thread, C.byref(info)) and info.active == hwnd
                 and (info.focus == hwnd or (info.focus and desk.IsChild(hwnd, info.focus))),
                 "Modal did not have keyboard focus")
            scan = desk.MapVirtualKeyW(0x0D, 0)
            need(0 < scan < 256 and not desk.GetAsyncKeyState(0x0D) & 0x8000,
                 "Cannot safely deliver Enter to the owned modal")
            q = self.qa
            events = (q.Input * 2)(q.Input(1, q.Union(key=q.Key(scan=scan, flags=8))),
                                  q.Input(1, q.Union(key=q.Key(scan=scan, flags=10))))
            need(modal() == hwnd and desk.SendInput(2, events, C.sizeof(q.Input)) == 2,
                 "Windows rejected owned modal dismissal")
            child.proc.wait(timeout=12)
        need(child.proc.returncode == exit_code and self.status(child) == (expected, False),
             "Blocked game exited incorrectly or touched the journal admission path")
        child.record.update(admission=expected, journal_begin=False, dialog_caption=DIALOG_CAPTION,
                            hwnd_owner_pid=child.proc.pid, exit_kind="dismissed owned lock modal",
                            exit_code=child.proc.returncode)

    def untouched(self, watch, journal, before):
        diffs = changes_in_journal(watch.events)
        need(not diffs, "Protected journal mutation notification: " + str(diffs[:4]))
        need(journal_snapshot(journal) == before, "Blocked launch changed a journal family snapshot")
        return {"same_snapshot": True, "journal_change_events": 0,
                "positive_watch_controls": 2, "journal_files": sorted(before)}

    def simultaneous(self, baseline=False):
        self.stage("baseline-both-admit" if baseline else "fresh-same-profile-simultaneous")
        env, journal = self.preflight_profile("pair")
        before = journal_snapshot(journal)
        need(not before and not os.path.lexists(journal.with_name(JOURNAL_NAME + LOCK_SUFFIX)),
             "The same-profile race must start without a journal or lock sentinel")
        if baseline:
            # Negative is positive evidence of TWO real title screens, not
            # absence of a marker, absent corruption, or a generic failure.
            with self.child("baseline-A", env, journal) as a, self.child("baseline-B", env, journal) as b:
                with self.concurrent_windows(a, b) as live_pair:
                    self.title(a, live_pair)
                    self.title(b, live_pair)
                need(a.proc.poll() is None and b.proc.poll() is None
                     and self.status(a) == self.status(b) == (None, False),
                     "Baseline negative did not show two ordinary live clients")
                self.report["baseline_observation"] = {
                    "both_admitted": True, "pids": [a.proc.pid, b.proc.pid], "corruption_not_required": True}
                self.graceful(b)
                self.graceful(a)
            return  # CLI emits distinct nonzero known-baseline result.
        # Keep both owned games in scope when closing watcher; no product
        # notifications are allowed from the losing launch or read-only owner.
        holder = self.watch(journal.parent)
        with holder, ExitStack() as attempts:
            a = attempts.enter_context(self.child("pair-A", env, journal))
            b = attempts.enter_context(self.child("pair-B", env, journal))
            gap_ms = round((b.requested_ns - a.requested_ns) / 1_000_000)
            need(a.proc.pid != b.proc.pid and 0 <= gap_ms <= 1_000,
                 "Two different same-profile PIDs must be closely scheduled")
            both = [a, b]

            def decisions():
                vals = [self.status(c) for c in both]
                for c, (s, _) in zip(both, vals, strict=True):
                    need(c.proc.poll() is None and s != "UNAVAILABLE", "Fresh pair process failed before admission")
                return vals if all(s == "BUSY" or opened for s, opened in vals) else None

            states = self.qa.polling(decisions, 70, "two terminal startup decisions from actual packaged PIDs")
            i = single_owner(states)
            winner, loser = both[i], both[1-i]
            self.wait_admitted(winner)
            lock_id = self.validate_marker(winner)
            self.dismiss(loser)
            self.title(winner)
            need(winner.proc.poll() is None, "Winner did not stay live after contender closed")
            # Separate control while this owner remains live. No signal goes to
            # a busy/unknown/personal window. Its different APPDATA is real.
            self.stage("different-profile-while-owner-live")
            other_env, other_journal = self.preflight_profile("independent")
            need(other_journal != journal and other_env["APPDATA"] != env["APPDATA"], "Distinct profile not proven")
            with self.child("independent-D", other_env, other_journal) as d:
                self.wait_admitted(d)
                with self.concurrent_windows(winner, d) as live_pair:
                    self.title(d, live_pair)
                self.graceful(d)
            need(self.validate_marker(winner) == lock_id, "Lifetime marker changed while owner remained open")
            self.graceful(winner)
        self.report["simultaneous"] = {
            "pids": [a.proc.pid, b.proc.pid], "owner": winner.proc.pid, "blocked": loser.proc.pid,
            "different_profile": d.proc.pid, "launch_request_gap_ms": gap_ms,
            **self.untouched(holder, journal, before)}

    def unavailable(self):
        self.stage("invalid-lock-target-fails-closed")
        env, journal = self.preflight_profile("unavailable")
        before = journal_snapshot(journal)
        invalid_target = journal.with_name(JOURNAL_NAME + LOCK_SUFFIX)
        # Deliberately make only the *QA-owned* lock target a directory, with
        # no journal. Native Windows cannot treat it as a regular owned lock.
        invalid_target.mkdir(exist_ok=False)
        with self.watch(journal.parent) as holder, self.child("unavailable", env, journal) as c:
            def refused():
                need(c.proc.poll() is None, "Invalid-target process exited before its decision")
                decision, opened = self.status(c)
                need(decision in (None, "UNAVAILABLE") and not opened,
                     "Invalid target reached gameplay, or was mislabeled as a busy owner")
                return True if decision == "UNAVAILABLE" else None
            self.qa.polling(refused, 60, "fail-closed when the per-profile lock target is a directory")
            self.dismiss(c, "UNAVAILABLE", 18)
        need(invalid_target.is_dir() and not list(invalid_target.iterdir()),
             "The invalid lock target was changed")
        self.report["lock_unavailable"] = {**self.untouched(holder, journal, before),
                                           "pid": c.proc.pid, "invalid_target_unchanged": True}

    def ordinary_gameplay(self, base_report):
        self.stage("ordinary-unchanged-21-gameplay")
        qa = self.qa

        class GuardedReplay(qa.Replay):
            empty = None

            @contextmanager
            def launch(s, attempt):
                with super().launch(attempt):
                    def start():
                        need(s.proc.poll() is None, "Ordinary owner exited before the journal gate")
                        outcome, opened = admission(qa.read_log(s.engine_log))
                        need(outcome in (None, "ACQUIRED"), "Untaken ordinary profile refused its owner")
                        return True if opened else None
                    qa.polling(start, 60, "normal game admission before journal initialization")
                    s.report["process_details"][-1]["guarded_ordinary_start"] = True
                    yield

            def tank(s):
                frame = super().tank()
                if s.report["stage"] == "empty-tank-control":
                    s.empty = frame
                return frame

        replay = GuardedReplay(self.desktop, self.exe, self.profile / "ordinary",
                               self.renderer, base_report)
        replay.run()
        need(all(base_report["stages"].values()) and replay.empty is not None
             and all(x.get("guarded_ordinary_start") for x in base_report["process_details"]),
             "The unchanged normal play/catch/tank/close/reopen proof did not complete")
        base_report.update(status="pass", stage="complete")
        return replay

    def crash_reopen(self, replay):
        self.stage("busy-against-existing-committed-journal")
        journal, env = replay.journal, replay.env
        raw = self.qa.read_raw(journal)
        row = self.qa.journal_row(raw or b"")
        digest = hashlib.sha256(raw).hexdigest()
        need(digest == replay.report["saved_file_sha256"], "Crash test did not start from the UI-committed row")
        before = journal_snapshot(journal)
        with self.child("crash-owner-C", env, journal) as c:
            self.wait_admitted(c)
            self.title(c)
            need(journal_snapshot(journal) == before, "Opening the owner's durable journal changed it")
            lock_id = self.validate_marker(c)
            with self.watch(journal.parent) as holder, self.child("persisted-contender-E", env, journal) as e:
                def blocked():
                    need(c.proc.poll() is None and e.proc.poll() is None,
                         "Unexpected process exit before the same-profile lock decision")
                    decision, opened = self.status(e)
                    need(decision in (None, "BUSY") and not opened,
                         "Contender did not cleanly fail closed before reading the committed journal")
                    return True if decision == "BUSY" else None
                self.qa.polling(blocked, 60, "same-profile block while a durable catch exists")
                self.dismiss(e)
                need(c.proc.poll() is None, "Crash-owner did not stay alive through busy exit")
            self.report["blocked_with_record"] = self.untouched(holder, journal, before)
            need(self.validate_marker(c) == lock_id and not self.desktop.held,
                 "Not a clean, idle owned crash target")
            self.stage("force-exit-only-the-owned-process")
            # Popen.terminate on Windows operates on this child's OS handle,
            # not a searched PID. Wait for actual process termination.
            c.proc.terminate()
            need(c.proc.wait(timeout=15) != 0, "Expected a non-graceful controlled owner exit")
            c.record["exit_kind"] = "intentional TerminateProcess and wait after committed catch"
            need(self.validate_marker(c) == lock_id and journal_snapshot(journal) == before,
                 "Marker was cleaned up or the committed journal changed")

        self.stage("fresh-process-after-crash")
        with self.child("recovered-F", env, journal) as f:
            need(f.proc.pid != c.proc.pid, "Expected a fresh process after owned termination")
            self.wait_admitted(f)
            need(self.validate_marker(f) == lock_id, "Reopen did not reuse the existing persistent marker")
            view = self.title(f)
            need(self.qa.read_raw(journal) == raw, "New process did not retain the exact committed journal")
            view.play()
            view.tank()
            restored = view.resident(replay.empty)
            self.graceful(f)
        need(journal_snapshot(journal) == before, "Reopen/normal exit changed the committed journal family")
        self.report["crash_reopen"] = {
            "owner_pid": c.proc.pid, "new_pid": f.proc.pid, "same_marker": True,
            "committed_sha256": digest, "restored_record": row, "visible_resident": restored,
            "not_a_power_loss_or_inflight_commit_claim": True}


def cli():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("exe", "pck", "profile", "report"):
        parser.add_argument("--" + name, type=Path, required=True)
    for name in ("exe-sha256", "pck-sha256", "extension-sha256"):
        parser.add_argument("--" + name)
    parser.add_argument("--extension", type=Path)
    parser.add_argument("--baseline-negative", action="store_true")
    parser.add_argument("--renderer", choices=("default", "opengl3_angle"), default="default")
    parser.add_argument("--audio-driver", choices=("default", "Dummy"), default="default")
    parser.add_argument("--prior-audio-report", type=Path)
    args = parser.parse_args()
    need(sys.platform == "win32" and os.getenv("GITHUB_ACTIONS") == "true"
         and os.getenv("GITHUB_REPOSITORY") == "coseung2/fishing-game"
         and os.getenv("RUNNER_OS") == "Windows" and os.getenv("RUNNER_ARCH") == "X64"
         and os.getenv("RUNNER_ENVIRONMENT") == "github-hosted" and C.sizeof(C.c_void_p) == 8,
         "Only an approved isolated GitHub-hosted Windows x64 job is supported")
    need((args.audio_driver == "Dummy") == (args.prior_audio_report is not None),
         "Dummy audio requires the original exact previous default-audio failure report")
    qa = local_module("windows_play_replay")
    observation = local_module("windows_lock_directory_watch")
    temp = Path(os.path.abspath(os.environ["RUNNER_TEMP"]))
    profile, output = qa.new_paths(args.profile, args.report, temp)
    exe, pck = qa.package(args.exe, args.pck)
    need(temp in exe.parents, "Only a checked, isolated package under RUNNER_TEMP is supported")
    need(all(path != exe.parent and exe.parent not in path.parents and path not in exe.parents
             for path in (profile, output)), "Profile/report must be separate from the immutable package directory")
    paths = {"exe": exe, "pck": pck}
    baseline = args.baseline_negative
    if baseline:
        need(all(getattr(args, n) is None for n in ("exe_sha256", "pck_sha256", "extension", "extension_sha256")),
             "Baseline is fixed by the delivered archive fingerprints; no manifest override")
    else:
        need(args.extension is not None and all(re.fullmatch(r"[a-f0-9]{64}", x or "")
             for x in (args.exe_sha256, args.pck_sha256, args.extension_sha256)),
             "The candidate needs exact pre-reviewed EXE, PCK and Windows GDExtension DLL fingerprints")
        dll = Path(os.path.abspath(args.extension))
        qa.check_no_links(dll)
        need(exe.parent in dll.parents and dll.suffix.lower() == ".dll" and dll.is_file(),
             "Expected the real extension under the isolated candidate package")
        with dll.open("rb") as file:
            need(file.read(2) == b"MZ", "Invalid candidate Windows extension")
        paths["extension"] = dll
    found = {key: qa.fingerprint(path) for key, path in paths.items()}
    if baseline:
        need(found == BASELINE_PACKAGE, "Baseline negative must be the exact delivered #21 EXE/PCK")
    else:
        need({key: value["sha256"] for key, value in found.items()} ==
             {"exe": args.exe_sha256, "pck": args.pck_sha256, "extension": args.extension_sha256},
             "Candidate artifact does not match its pinned manifest")
        need(found["pck"] != BASELINE_PACKAGE["pck"], "Candidate still uses the unprotected baseline PCK")

    actions = [os.getenv("GITHUB_RUN_ID"), os.getenv("GITHUB_RUN_ATTEMPT")]
    need(all(isinstance(x, str) and re.fullmatch(r"[1-9][0-9]*", x) for x in actions),
         "Expected exact private Actions run identity")
    ordinary = {"schema_version":1, "status":"fail", "stage":"package",
                "requested_renderer":args.renderer, "audio_driver":args.audio_driver,
                "physical_audio_verified":False, "actions_run":actions,
                "stages":dict.fromkeys(qa.MARKS, False), "process_details":[],
                "evidence":{}, "ordinary_full_scene":True,
                "package": {key: found[key] for key in ("exe", "pck")}}
    if args.prior_audio_report is not None:
        qa.verify_prior_audio(args.prior_audio_report, temp, ordinary)
    report = {"schema_version":1, "status":"fail", "test":"native-journal-single-window",
              "phase":"interactive-desktop", "package":found, "children":[],
              "baseline_negative":baseline, "actions_run":actions, "ordinary":ordinary}
    code = 1
    with output.open("x", encoding="utf-8") as stream:
        try:
            profile.mkdir(exist_ok=False)
            probe = LockProbe(qa, observation, qa.Desktop(), exe, profile, args.renderer, args.audio_driver, report)
            probe.logs.mkdir(exist_ok=False)
            try:
                probe.simultaneous(baseline)
                if not baseline:
                    probe.unavailable()
                    replay = probe.ordinary_gameplay(ordinary)
                    probe.crash_reopen(replay)
                need(not probe.children, "Owned children were not cleaned up")
            finally:
                report["package_unchanged"] = ({key: qa.fingerprint(p) for key, p in paths.items()} == found)
            need(report["package_unchanged"], "Private package bytes changed")
            if baseline:
                report.update(status="baseline_unprotected", phase="complete")
                print("NATIVE_LOCK_BASELINE_ADMITS_BOTH (intentional nonzero)", flush=True)
                code = KNOWN_UNPROTECTED
            else:
                report.update(status="pass", phase="complete")
                print("NATIVE_LOCK_REAL_WINDOWS_QA_OK", flush=True)
                code = 0
        except (ContractFailure, qa.Failure, OSError, RuntimeError, subprocess.TimeoutExpired, ValueError) as err:
            report["failure"] = str(err).replace("::", ": :")[:850]
            print("Native lock QA blocked:", report["phase"], report["failure"], file=sys.stderr, flush=True)
        finally:
            json.dump(report, stream, ensure_ascii=False, allow_nan=False, indent=2)
            stream.write("\n")
    return code


if __name__ == "__main__":
    try:
        sys.exit(cli())
    except (RuntimeError, ValueError, OSError) as exc:
        print("Windows lock QA preflight:", exc, file=sys.stderr)
        sys.exit(1)
