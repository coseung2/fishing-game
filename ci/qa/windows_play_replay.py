#!/usr/bin/env python3
"""Private hosted-Windows QA for the exact packaged game, with full rendering."""
import argparse
from contextlib import contextmanager
import ctypes as C
from hashlib import sha256
import json
import math
import os
from pathlib import Path
import re
import stat
import struct
import subprocess
import sys
import time
import zlib

TITLE = "Evening Angler"
VIEW = (640, 360)
W, H = 320, 180  # downsampled screen client, not a rendered-size override
USER_DATA = Path("Godot", "app_userdata", TITLE)
JOURNAL = "reservoir_demo_v1.json"
MARKS = ("title", "walk", "cast", "bite", "fight", "catch", "store", "tank",
         "restart", "restored")


class Failure(RuntimeError):
    pass


class ProbeTimeout(Failure):
    pass


class TitleTimeout(ProbeTimeout):
    pass


class EmptyTankTimeout(ProbeTimeout):
    pass


class RendererUnavailable(Failure):
    pass


class EngineErrors(Failure):
    pass


class AudioUnavailable(Failure):
    pass


def need(condition, message):
    if not condition:
        raise Failure(message)


def polling(predicate, timeout, description, interval=0.075):
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        found = predicate()
        if found is not None:
            return found
        time.sleep(interval)
    raise ProbeTimeout("No positive evidence: " + description)


def fingerprint(path):
    with path.open("rb") as f:
        return {"bytes": path.stat().st_size, "sha256": sha256_stream(f)}


def sha256_stream(f):
    h = sha256()
    for block in iter(lambda: f.read(1024 * 1024), b""):
        h.update(block)
    return h.hexdigest()


def check_no_links(path):
    # Reparse points (not just symlinks) could redirect a Windows profile.
    for part in (path, *path.parents):
        if os.path.lexists(part):
            info = part.lstat()
            attrs = getattr(info, "st_file_attributes", 0)
            need(not part.is_symlink() and not attrs & 0x400,
                 "Reparse point or symlink in a supplied path")


def new_paths(profile, report, temp):
    paths = [Path(os.path.abspath(p)) for p in (profile, report, temp)]
    profile, report, temp = paths
    for path in paths:
        check_no_links(path)
    need(temp.is_dir() and temp in profile.parents and temp in report.parents,
         "Use fresh profile and report paths beneath GitHub-hosted RUNNER_TEMP")
    need(profile != report and profile not in report.parents and report not in profile.parents,
         "Profile and report must be separate paths")
    need(not os.path.lexists(profile) and not os.path.lexists(report),
         "Profile and report must not already exist")
    need(profile.parent.is_dir() and report.parent.is_dir(),
         "Profile and report parent directories must exist")
    return profile, report


def package(exe, pck):
    exe, pck = [Path(os.path.abspath(p)) for p in (exe, pck)]
    for path in (exe, pck):
        check_no_links(path)
        need(path.is_file(), "Needs the existing packaged .exe and .pck")
    need(exe.suffix.lower() == ".exe" and pck == exe.with_suffix(".pck"),
         "The external .pck must use the .exe's exact stem and directory")
    need(not os.path.lexists(exe.parent / "override.cfg") and
         not os.path.lexists(exe.parent / "project.godot"), "Unexpected engine project override")
    # GDPC at offset 0 is the ordinary external pack, not an LFS pointer.
    with pck.open("rb") as f:
        need(f.read(4) == b"GDPC", "Not an external Godot PCK")
    with exe.open("rb") as f:
        need(f.read(2) == b"MZ", "Not a Windows executable")
    return exe, pck


def profile_env(profile):
    profile.mkdir(exist_ok=False, mode=0o700)
    paths = {key: profile / folder for key, folder in
             (("APPDATA", "Roaming"), ("LOCALAPPDATA", "Local"), ("TEMP", "Temp"),
              ("USERPROFILE", "Home"))}
    for p in paths.values():
        p.mkdir(exist_ok=False)
    system = Path(os.environ["SystemRoot"])
    # Only the child receives these overrides. Do not forward runner secrets or PATH.
    env = {key: str(value) for key, value in paths.items()}
    env.update({"TMP": env["TEMP"], "SystemRoot": str(system), "WINDIR": str(system),
                "PATH": str(system / "System32")})
    return env, paths["APPDATA"] / USER_DATA / JOURNAL


def journal_row(data):
    need(0 < len(data) <= 4096, "Unexpected journal length for one catch")

    def unique(items):
        obj = dict(items)
        need(len(obj) == len(items), "Duplicate catch field")
        return obj

    def nonfinite(_):
        raise Failure("Invalid number in journal")

    try:
        parsed = json.loads(data, object_pairs_hook=unique, parse_constant=nonfinite)
    except (UnicodeError, json.JSONDecodeError) as err:
        raise Failure("Journal is not valid JSON") from err
    need(isinstance(parsed, list) and len(parsed) == 1 and isinstance(parsed[0], dict),
         "Expected exactly one genuine catch in a fresh profile")
    row = parsed[0]
    need(set(row) == {"id", "cm", "grams", "place"}, "Unexpected catch fields")
    finite = lambda x: type(x) in (int, float) and -1e9 < x < 1e9 and math.isfinite(x)
    need(finite(row["id"]) and row["id"] in range(5) and
         finite(row["cm"]) and row["cm"] > 0 and
         finite(row["grams"]) and row["grams"] > 0 and row["grams"] == int(row["grams"]) and
         row["place"] == "tank", "Invalid aquarium catch")
    return {"id":int(row["id"]),"cm":row["cm"],"grams":row["grams"],"place":row["place"]}


def read_raw(path):
    if not path.exists():
        return None
    check_no_links(path)
    need(stat.S_ISREG(path.stat().st_mode), "Journal is not a regular file")
    with path.open("rb") as file:
        return file.read(4097)


BOOL, U32, I32, U16 = C.c_int32, C.c_uint32, C.c_int32, C.c_uint16
HANDLE, UPTR = C.c_void_p, C.c_size_t


class Point(C.Structure):
    _fields_ = [("x", I32), ("y", I32)]


class Rect(C.Structure):
    _fields_ = [("left", I32), ("top", I32), ("right", I32), ("bottom", I32)]


class GuiInfo(C.Structure):
    _fields_ = [("size", U32), ("flags", U32), ("active", HANDLE), ("focus", HANDLE),
                ("capture", HANDLE), ("menu", HANDLE), ("size_move", HANDLE),
                ("caret", HANDLE), ("rect", Rect)]


class Mouse(C.Structure):
    _fields_ = [("dx", I32), ("dy", I32), ("data", U32), ("flags", U32),
                ("time", U32), ("extra", UPTR)]


class Key(C.Structure):
    _fields_ = [("vk", U16), ("scan", U16), ("flags", U32), ("time", U32), ("extra", UPTR)]


class Union(C.Union):
    _fields_ = [("mouse", Mouse), ("key", Key)]


class Input(C.Structure):
    _fields_ = [("kind", U32), ("event", Union)]


class DibHeader(C.Structure):
    _fields_ = [("size", U32), ("width", I32), ("height", I32), ("planes", U16),
                ("bits", U16), ("compression", U32), ("bytes", U32), ("xp", I32),
                ("yp", I32), ("colors", U32), ("important", U32)]


class BitmapInfo(C.Structure):
    _fields_ = [("header", DibHeader), ("first_color", U32)]


class Desktop:
    """No background gameplay input or personal profiles; only owned-window close."""
    def __init__(self):
        u = C.WinDLL("user32", use_last_error=True)
        k = C.WinDLL("kernel32", use_last_error=True)
        g = C.WinDLL("gdi32", use_last_error=True)
        w = C.WinDLL("wtsapi32", use_last_error=True)
        callback = C.WINFUNCTYPE(BOOL, HANDLE, C.c_ssize_t)

        def bind(lib, symbol, result, *args):
            fn = getattr(lib, symbol)
            fn.restype, fn.argtypes = result, args
            setattr(self, symbol, fn)

        bind(u, "SetProcessDpiAwarenessContext", BOOL, HANDLE)
        bind(u, "GetThreadDpiAwarenessContext", HANDLE)
        bind(u, "GetAwarenessFromDpiAwarenessContext", I32, HANDLE)
        bind(u, "GetForegroundWindow", HANDLE)
        bind(u, "SetForegroundWindow", BOOL, HANDLE)
        bind(u, "GetWindowThreadProcessId", U32, HANDLE, C.POINTER(U32))
        bind(u, "GetWindowTextW", I32, HANDLE, C.c_wchar_p, I32)
        bind(u, "EnumWindows", BOOL, callback, C.c_ssize_t)
        self.callback_type = callback
        bind(u, "IsWindowVisible", BOOL, HANDLE)
        bind(u, "IsIconic", BOOL, HANDLE)
        bind(u, "IsChild", BOOL, HANDLE, HANDLE)
        bind(u, "GetGUIThreadInfo", BOOL, U32, C.POINTER(GuiInfo))
        bind(u, "GetClientRect", BOOL, HANDLE, C.POINTER(Rect))
        bind(u, "GetWindow", HANDLE, HANDLE, U32)
        bind(u, "GetWindowRect", BOOL, HANDLE, C.POINTER(Rect))
        bind(u, "ClientToScreen", BOOL, HANDLE, C.POINTER(Point))
        bind(u, "WindowFromPoint", HANDLE, Point)
        bind(u, "GetCursorPos", BOOL, C.POINTER(Point))
        bind(u, "GetSystemMetrics", I32, I32)
        bind(u, "SendInput", U32, U32, C.POINTER(Input), I32)
        bind(u, "MapVirtualKeyW", U32, U32, U32)
        bind(u, "GetAsyncKeyState", C.c_int16, I32)
        bind(u, "PostMessageW", BOOL, HANDLE, U32, UPTR, C.c_ssize_t)
        bind(u, "GetProcessWindowStation", HANDLE)
        bind(u, "GetThreadDesktop", HANDLE, U32)
        bind(u, "OpenInputDesktop", HANDLE, U32, BOOL, U32)
        bind(u, "CloseDesktop", BOOL, HANDLE)
        bind(u, "GetUserObjectInformationW", BOOL, HANDLE, I32, HANDLE, U32, C.POINTER(U32))
        bind(u, "GetDC", HANDLE, HANDLE)
        bind(u, "ReleaseDC", I32, HANDLE, HANDLE)
        bind(k, "GetCurrentThreadId", U32)
        bind(k, "ProcessIdToSessionId", BOOL, U32, C.POINTER(U32))
        bind(w, "WTSQuerySessionInformationW", BOOL, HANDLE, U32, I32, C.POINTER(HANDLE), C.POINTER(U32))
        bind(w, "WTSFreeMemory", None, HANDLE)
        bind(g, "CreateCompatibleDC", HANDLE, HANDLE)
        bind(g, "CreateDIBSection", HANDLE, HANDLE, C.POINTER(BitmapInfo), U32, C.POINTER(HANDLE), HANDLE, U32)
        bind(g, "SelectObject", HANDLE, HANDLE, HANDLE)
        bind(g, "BitBlt", BOOL, HANDLE, I32, I32, I32, I32, HANDLE, I32, I32, U32)
        bind(g, "GdiFlush", BOOL)
        bind(g, "DeleteObject", BOOL, HANDLE)
        bind(g, "DeleteDC", BOOL, HANDLE)
        self.SetProcessDpiAwarenessContext(HANDLE(-4))  # per-monitor aware v2
        need(self.GetAwarenessFromDpiAwarenessContext(self.GetThreadDpiAwarenessContext()) == 2,
             "No per-monitor DPI context; screen coordinates are not proven")
        self.session_id = self.session(os.getpid())
        self.active_desktop()
        need(C.sizeof(Input) == (40 if C.sizeof(HANDLE) == 8 else 28), "Unsupported SendInput ABI")
        self.held = set()

    def session(self, pid):
        result = U32()
        need(self.ProcessIdToSessionId(pid, C.byref(result)), "No Windows process session")
        return result.value

    def object_name(self, handle):
        name = C.create_unicode_buffer(128)
        length = U32()
        need(handle and self.GetUserObjectInformationW(handle, 2, name, C.sizeof(name), C.byref(length)),
             "Cannot identify input desktop")
        return name.value.casefold()

    def active_desktop(self):
        need(self.session_id > 0 and self.object_name(self.GetProcessWindowStation()) == "winsta0",
             "No interactive window station (nonzero Session ID + WinSta0 required)")
        state, size = HANDLE(), U32()
        need(self.WTSQuerySessionInformationW(None, self.session_id, 8, C.byref(state), C.byref(size)),
             "Cannot verify active Windows session")
        try:
            need(state.value and size.value >= 4 and C.cast(state, C.POINTER(I32))[0] == 0,
                 "No active Windows session (locked/disconnected/service)")
        finally:
            self.WTSFreeMemory(state)
        d = self.OpenInputDesktop(0, False, 1)  # DESKTOP_READOBJECTS; never switch
        need(d, "No input desktop")
        try:
            need(self.object_name(d) == self.object_name(self.GetThreadDesktop(self.GetCurrentThreadId())) == "default",
                 "Input is not on this process's Default desktop")
        finally:
            self.CloseDesktop(d)

    def owner(self, hwnd):
        pid = U32()
        thread = self.GetWindowThreadProcessId(hwnd, C.byref(pid))
        return pid.value, thread

    def find(self, proc):
        def candidates():
            need(proc.poll() is None, f"Game exited before a real client window: {proc.returncode}")
            found = []

            @self.callback_type
            def inspect(hwnd, _):
                if self.owner(hwnd)[0] == proc.pid and self.IsWindowVisible(hwnd) and not self.IsIconic(hwnd):
                    title = C.create_unicode_buffer(128)
                    self.GetWindowTextW(hwnd, title, len(title))
                    if title.value == TITLE:
                        found.append(hwnd)
                return 1

            need(self.EnumWindows(inspect, 0), "Cannot enumerate game-owned windows")
            need(len(found) <= 1, "Ambiguous game client HWND")
            return found[0] if found else None

        hwnd = polling(candidates, 50, f"interactive '{TITLE}' window")
        need(self.session(proc.pid) == self.session_id, "Game is in a different Windows session")
        if self.GetForegroundWindow() != hwnd:
            # One normal, documented foreground request; no bypass if Windows denies it.
            self.SetForegroundWindow(hwnd)
        polling(lambda: True if self.GetForegroundWindow() == hwnd else None, 4, "game in foreground")
        self.guard(proc, hwnd)
        return hwnd

    def guard(self, proc, hwnd):
        need(proc.poll() is None, "Game process exited")
        pid, thread = self.owner(hwnd)
        need(pid == proc.pid and thread and self.GetForegroundWindow() == hwnd
             and self.IsWindowVisible(hwnd) and not self.IsIconic(hwnd),
             "Exact game HWND lost foreground/ownership; input and readback stopped")
        gui = GuiInfo()
        gui.size = C.sizeof(gui)
        need(self.GetGUIThreadInfo(thread, C.byref(gui)) and gui.active == hwnd
             and (gui.focus == hwnd or (gui.focus and self.IsChild(hwnd, gui.focus))),
             "Game client does not own keyboard focus")
        return self.client(hwnd)

    def client(self, hwnd):
        r, pt = Rect(), Point()
        need(self.GetClientRect(hwnd, C.byref(r)) and self.ClientToScreen(hwnd, C.byref(pt)),
             "Cannot verify game client bounds")
        need((r.right - r.left, r.bottom - r.top) == VIEW,
             "Game client is not the expected unscaled 640x360")
        x, y = pt.x, pt.y
        left, top, width, height = (self.GetSystemMetrics(i) for i in (76, 77, 78, 79))
        need(left <= x and top <= y and x + VIEW[0] <= left + width and y + VIEW[1] <= top + height,
             "Game client is off-screen")
        return x, y

    def pointer_is_over(self, hwnd, point):
        target = self.WindowFromPoint(point)
        return target and (target == hwnd or self.IsChild(hwnd, target))

    def send(self, proc, hwnd, signals):
        self.active_desktop()
        self.guard(proc, hwnd)
        events = []
        for name, down in signals:
            if name == "mouse":
                pt = Point()
                need(self.GetCursorPos(C.byref(pt)) and self.pointer_is_over(hwnd, pt),
                     "Mouse is not owned by the exact game client")
                events.append(Input(0, Union(mouse=Mouse(flags=2 if down else 4))))
            else:
                scan = self.MapVirtualKeyW(name, 0)  # simple left-hand keys only
                need(0 < scan < 256, "Cannot map physical keyboard scan code")
                events.append(Input(1, Union(key=Key(scan=scan, flags=8 | (0 if down else 2)))))
        n = len(events)
        for name, down in signals:
            if down:
                vk = 1 if name == "mouse" else name
                need(not self.GetAsyncKeyState(vk) & 0x8000 or name in self.held,
                     "Unowned key/button already pressed on runner desktop")
        self.guard(proc, hwnd)
        sent = self.SendInput(n, (Input * n)(*events), C.sizeof(Input))
        for name, down in signals[:sent]:
            if down:
                self.held.add(name)
            else:
                self.held.discard(name)
        need(sent == n, "Windows rejected real input (foreground or integrity level)")
        self.guard(proc, hwnd)

    def close(self, proc, hwnd):
        self.active_desktop()
        self.guard(proc, hwnd)
        need(not self.held, "Cannot close while an input is held")
        need(self.PostMessageW(hwnd,0x0010,0,0), "Windows rejected the owned window close")

    def require_clear_rect(self, hwnd, x, y):
        # Refuse any other visible higher-Z top-level window overlapping any
        # client pixel before persisting, even if technically transparent.
        seen = {hwnd}
        above = self.GetWindow(hwnd, 3)  # GW_HWNDPREV
        while above:
            need(above not in seen and len(seen)<512, "Unstable window Z order")
            seen.add(above)
            if self.IsWindowVisible(above) and not self.IsIconic(above):
                rect = Rect()
                need(self.GetWindowRect(above,C.byref(rect)), "Cannot verify whole client unobscured")
                intersects = (rect.left < x+VIEW[0] and rect.right > x
                              and rect.top < y+VIEW[1] and rect.bottom > y)
                need(not intersects, "A higher-Z window intersects the game client")
            above = self.GetWindow(above,3)

    def scan_frame(self, proc, hwnd, *, full_client=False, empty_tank_image=False):
        x, y = self.guard(proc, hwnd)
        points = [(x + i, y + j) for i in (3, VIEW[0] // 2, VIEW[0] - 4)
                  for j in (3, VIEW[1] // 2, VIEW[1] - 4)]
        need(all(self.pointer_is_over(hwnd, Point(*p)) for p in points), "Game client is obstructed")
        if empty_tank_image:
            self.require_clear_rect(hwnd,x,y)
        dc = self.GetDC(None)
        need(dc, "No accessible desktop screen pixels")
        memory, bitmap, previous = None, None, None
        try:
            memory = self.CreateCompatibleDC(dc)
            need(memory, "Cannot create capture buffer")
            ptr = HANDLE()
            header = DibHeader(C.sizeof(DibHeader), VIEW[0], -VIEW[1], 1, 32)
            info = BitmapInfo(header)
            bitmap = self.CreateDIBSection(memory, C.byref(info), 0, C.byref(ptr), None, 0)
            need(bitmap and ptr.value, "Cannot allocate capture bitmap")
            previous = self.SelectObject(memory, bitmap)
            need(previous and previous != HANDLE(-1).value, "Cannot select capture bitmap")
            need(self.BitBlt(memory, 0, 0, *VIEW, dc, x, y, 0x00CC0020) and self.GdiFlush(),
                 "Composited desktop readback failed")
            raw = C.string_at(ptr, VIEW[0] * VIEW[1] * 4)
        finally:
            if previous and previous != HANDLE(-1).value:
                self.SelectObject(memory, previous)
            if bitmap:
                self.DeleteObject(bitmap)
            if memory:
                self.DeleteDC(memory)
            self.ReleaseDC(None, dc)
        need(self.guard(proc, hwnd) == (x, y) and
             all(self.pointer_is_over(hwnd, Point(*p)) for p in points),
             "Game moved or was obscured during readback")
        if empty_tank_image:
            self.require_clear_rect(hwnd,x,y)
        return raw if full_client or empty_tank_image else from_bgra(raw)


def client_png(raw):
    """Encode only the verified top-down 640×360 game BGRA client."""
    width,height = VIEW
    stride=width*4
    need(len(raw)==stride*height,"Wrong owned client buffer size")
    scanlines = bytearray()
    for offset in range(0,len(raw),stride):
        bgra=raw[offset:offset+stride]
        rgb_row=bytearray(width*3)
        rgb_row[0::3],rgb_row[1::3],rgb_row[2::3]=bgra[2::4],bgra[1::4],bgra[0::4]
        scanlines.append(0)
        scanlines.extend(rgb_row)

    def chunk(kind,data):
        return (struct.pack(">I",len(data))+kind+data+
                struct.pack(">I",zlib.crc32(kind+data)))

    return (b"\x89PNG\r\n\x1a\n"+chunk(b"IHDR",struct.pack(">IIBBBBB",width,height,8,2,0,0,0))+
            chunk(b"IDAT",zlib.compress(scanlines,6))+chunk(b"IEND",b""))


def from_bgra(raw):
    need(len(raw) == VIEW[0] * VIEW[1] * 4, "Wrong screen-buffer size")
    rows = b"".join(raw[i:i + VIEW[0]*4] for i in range(0, len(raw), VIEW[0]*8))
    pixels = bytearray(W * H * 3)
    pixels[0::3], pixels[1::3], pixels[2::3] = rows[2::8], rows[1::8], rows[0::8]
    return bytes(pixels)


def rgb(frame, x, y):
    i = (y * W + x) * 3
    return frame[i], frame[i + 1], frame[i + 2]


def coords(box, step=1):
    x0, y0, x1, y1 = box
    return ((x,y) for y in range(y0,y1,step) for x in range(x0,x1,step))


def distance(a,b):
    return sum(abs(x-y) for x,y in zip(a,b))


def colors(frame, box, expected, tolerance):
    return sum(distance(rgb(frame,x,y), expected) < tolerance for x,y in coords(box))


def palette(frame):
    return len({(r>>4,g>>4,b>>4) for r,g,b in
                (rgb(frame,x,y) for x,y in coords((8,12,312,168),4))})


def title_signature(frame):
    return (colors(frame,(20,90,104,118),(255,244,221),34),
            colors(frame,(20,118,235,151),(255,244,221),65))


def guidance_geometry(raw):
    """Detect the shipped four-line intro hint at native 640×360 client scale."""
    width,height=VIEW
    need(len(raw)==width*height*4,"Incomplete native client readback")
    # Exact geometry calibrated on the hosted Windows screenshot and a
    # trusted-Enter fixture with the original Korean font. Native pixels
    # matter: downsampling the thin antialiased strokes loses their contrast.
    bands=((241,251),(258,269),(276,287),(293,304))
    spaces=((252,257),(270,275),(288,292))
    x0,x1=44,438
    gray=[
        [(299*raw[p+2]+587*raw[p+1]+114*raw[p]+500)//1000
         for p in range(4*(y*width+x0),4*(y*width+x1),4)]
        for y in range(239,306)
    ]
    rows={}
    for y in range(241,304):
        i=y-239
        peak=strokes=0
        last=False
        for center,above,below in zip(gray[i],gray[i-2],gray[i+2]):
            bright=center-max(above,below)>=18
            peak+=bright
            strokes+=bright and not last
            last=bright
        rows[y]=(peak,strokes)
    line_scores=[max(rows[y] for y in range(lo,hi)) for lo,hi in bands]
    peaks=[score[0] for score in line_scores]
    strokes=[score[1] for score in line_scores]
    gaps=[max(rows[y][0] for y in range(lo,hi)) for lo,hi in spaces]
    return {"match":min(peaks)>=28 and min(peaks)>=3*max(gaps) and min(strokes)>=8,
            "lines":peaks,"gaps":gaps,"strokes":strokes}


def title_evidence(frame, raw):
    title,hint=title_signature(frame)
    scene=palette(frame)
    geometry=guidance_geometry(raw) if hint<=21 else None
    evidence = {"title_ink":title,"hint_ink":hint,"scene_palette":scene,"hint_geometry":geometry}
    return evidence, title>58 and scene>=24 and (hint>21 or geometry["match"])


def in_play(frame,raw):
    title,hint=title_signature(frame)
    tank_title,tank_hint,tank_teal,_=tank_signature(frame)
    in_tank=tank_title>48 and tank_hint>10 and tank_teal>=13
    return (title<45 and hint<26 and not in_tank and palette(frame)>=24
            and not guidance_geometry(raw)["match"])


class TitleReadback:
    """In-memory observability only; never changes the existing predicate."""
    def __init__(self):
        self.first,self.last=None,None
        self.best=None
        self.best_score=-1.
        self.samples=0
        self.unique=set()
        self.started=time.monotonic()

    def add(self,frame,title,hint,palette_bins):
        if self.first is None:
            self.first=frame
        self.last=frame
        self.samples+=1
        self.unique.add(sha256(frame).digest())
        score=min(title/59,hint/22,palette_bins/24)
        if score>self.best_score:
            self.best_score=score
            self.best=[title,hint,palette_bins]

    def summary(self):
        need(self.last is not None, "No verified title frames")
        frame=self.last
        samples=[rgb(frame,x,y) for x,y in coords((0,0,W,H),5)]

        def quantile(channel, part):
            data=sorted(p[channel] for p in samples)
            return data[int((len(data)-1)*part)]

        # Warm near-white pixel counts by row band are independent of where
        # the exact shipped title predicate expects its two text blocks.
        band_cream=[colors(frame,(16,y,152,y+20),(255,244,221),78)
                    for y in range(0,H,20)]
        return {"readback_client":list(VIEW),"analysis_view":[W,H],
                "elapsed_seconds":round(time.monotonic()-self.started,1),
                "samples":self.samples,"distinct_samples":len(self.unique),
                "first_last_changed":moving_pixels(self.first,frame,(0,0,W,H),18,4),
                "rgb_05":[quantile(c,.05) for c in range(3)],
                "rgb_50":[quantile(c,.50) for c in range(3)],
                "rgb_95":[quantile(c,.95) for c in range(3)],
                "near_black":sum(max(p)<=8 for p in samples),
                "rgb_samples":len(samples),"palette_bins":palette(frame),
                "last_title_hint":list(title_signature(frame)),"best_title_hint_palette":self.best,
                "left_cream_20px_bands":band_cream}


def tank_signature(frame):
    cream = (255,244,221)
    title = colors(frame, (20,17,105,37), cream, 55)
    hint = colors(frame, (21,149,136,164), cream, 95)
    edge = tuple(rgb(frame,x,y) for x in (5,314) for y in (16,38,58,81,104,127,148,165))
    teal = sum(g-r > 12 and b-r > 15 and b > 58 for r,g,b in edge)
    return title, hint, teal, edge


def moving_pixels(before, after, box, tolerance=36, stride=1):
    return sum(distance(rgb(before,x,y),rgb(after,x,y)) > tolerance
               for x,y in coords(box,stride))


def component_lengths(points):
    points = set(points)
    while points:
        pt = points.pop()
        stack, xs, ys = [pt], [], []
        while stack:
            x, y = stack.pop()
            xs.append(x)
            ys.append(y)
            for dx,dy in ((-1,-1),(-1,0),(-1,1),(0,-1),(0,1),(1,-1),(1,0),(1,1)):
                p = x+dx, y+dy
                if p in points:
                    points.remove(p)
                    stack.append(p)
        yield len(xs), max(xs)-min(xs)+1, max(ys)-min(ys)+1


def charge_cue(frame):
    return colors(frame,(119,112,204,116),(52,179,154),24)


def bite_cue(frame):
    arc = []
    for x,y in coords((46,20,274,122)):
        r,g,b = rgb(frame,x,y)
        if (r>185 and r-g>55 and r-b>75) or (r>208 and r-g>95 and b-g>16):
            if min(distance((r,g,b), p) for p in ((214,137,23),(238,98,129))) < 24:
                arc.append((x,y))
    return max((n for n, w, h in component_lengths(arc) if 6<=w<=24 and 6<=h<=24), default=0)


def card_cue(frame):
    # Four visible action boxes, gated AFTER a fight and two card frames.
    # The frame's lake/reflection can be darker than the text stripes. Compare
    # edges to their own tile interior, not the absolute color of the scenery.
    dark, edge = [], []
    for i in range(4):
        x0 = 71.75 + 44.75 * i
        xs = (round(x0+5), round(x0+37))
        body = [rgb(frame,x,y) for x,y in coords((xs[0],159,xs[1],167))]
        dark.append(sum(r<43 and g<62 and b<70 for r,g,b in body) / len(body))
        interior = sum(sum(rgb(frame,x,y)) for x,y in coords((xs[0],158,xs[1],160))) / (2*(xs[1]-xs[0]))
        # Sample the top hairline across three rows to allow DPI/raster differences.
        edge.append(round(max(sum(sum(rgb(frame,x,y)) for x in range(*xs)) / (xs[1]-xs[0])
                              for y in (154,155,156,157)) - interior, 2))
    # Adjacent padding is not used as an absolute white threshold. Requiring
    # the following named HUD geometry + prior fight avoids sunset false positives.
    return {"ink": [round(p,3) for p in dark], "edge": edge,
            "match": min(dark)>.56 and min(edge)>10}


def fight_cue(frame):
    # Positive confirmation from the continuous pink chart stripe and its
    # wide dark panel, not from text or potentially exhausted reserve pips.
    def stripe(box):
        return sum(r>70 and r-g>24 and b-g>9 for r,g,b in
                   (rgb(frame,x,y) for x,y in coords(box)))
    stripes = [stripe((x,161,x+37,166)) for x in (124,169)]
    panel = [
        sum(r<43 and g<62 and b<70 for r,g,b in
            (rgb(frame,x,y) for x,y in coords((x0,167,x0+17,173))))
        for x0 in (108,193)
    ]
    return {"stripe":stripes,"panel":panel,
            "match": min(stripes)>6 and min(panel)>33}


def tank_difference(empty, frames):
    baseline = tank_signature(empty)
    interior = (46, 42, 274, 135)
    for frame in frames:
        title, hint, teal, edge = tank_signature(frame)
        need(title>48 and hint>10 and teal>=13 and
             all(distance(a,b)<=22 for a,b in zip(baseline[3],edge)),
             "Resident frames do not match the empty aquarium's perimeter")
    pivot = lambda a,b: {(x,y) for x,y in coords(interior)
                         if distance(rgb(a,x,y),rgb(b,x,y))>35}
    largest = lambda p: max((n for n,_,_ in component_lengths(p)), default=0)
    changes = [pivot(empty, f) for f in frames]
    # Motion has to occur on the novel shape, not anywhere in the camera view.
    motion = [len(pivot(f, g) & (changes[i] | changes[j]))
              for i,f in enumerate(frames) for j,g in enumerate(frames) if j>i]
    return {"new_shape":max(map(largest,changes)), "moving_shape_pixels":max(motion),
            "changed_sample_pairs":sum(n>=16 for n in motion)}


def read_log(path):
    if path.is_file():
        with path.open("rb") as f:
            raw = f.read(250_001)
        # Never decide that the log contained only startup audio errors if the
        # tail (which may report an unrelated fault) was not examined.
        return raw[:250_000].decode("utf-8", errors="replace") + (
            "\nERROR: QA log limit exceeded" if len(raw)>250_000 else "")
    return ""


FATAL = re.compile(r"(?:SCRIPT ERROR:|\bERROR:|shader.*failed|device lost)", re.I)
WASAPI_OUTPUT_PAIR = (
    'ERROR: Condition "hr != ((HRESULT)0x00000000)" is true. Returning: ERR_CANT_OPEN',
    'ERROR: WASAPI: init_output_device error.',
)


def audio_only(log):
    """Pinned 4.6.1 runner error pair, not any failure mentioning WASAPI."""
    lines = [line.strip() for line in re.sub(r"\x1b\[[0-9;]*m", "", log).splitlines()]
    errors = [(i,line) for i,line in enumerate(lines) if FATAL.search(line)]
    if not errors or len(errors)%2 or no_gl(log):
        return False
    for j,(i,line) in enumerate(errors):
        if line != WASAPI_OUTPUT_PAIR[j%2]:
            return False
        # When the template prints source context, it must be the WASAPI
        # module, not an unrelated ERR_CANT_OPEN returning the same HRESULT.
        context = next((tail for tail in lines[i+1:] if tail), "")
        if context.startswith("at:") and "drivers/wasapi/audio_driver_wasapi.cpp:" not in context.replace("\\","/"):
            return False
    return True


def verify_prior_audio(path, temp, current):
    path = Path(os.path.abspath(path))
    check_no_links(path)
    need(temp in path.parents and path.is_file() and path.stat().st_size<65_536,
         "Requires the fresh default-audio failure report in RUNNER_TEMP")
    try:
        prior = json.loads(path.read_text(encoding="utf-8"))
    except ValueError as e:
        raise Failure("Malformed prior audio report") from e
    run = current["actions_run"]
    need(len(run)==2 and all(isinstance(token,str) and re.fullmatch(r"[1-9][0-9]*",token)
                             for token in run), "Missing exact Actions run and attempt")
    need(isinstance(prior,dict) and prior.get("schema_version")==1 and
         prior.get("status")=="fail" and prior.get("stage")=="launch" and
         prior.get("failure_code")=="audio_initialization" and
         prior.get("audio_driver")=="default" and
         prior.get("stages")==dict.fromkeys(MARKS,False) and
         prior.get("package_unchanged") is True and
         prior.get("package")==current["package"] and
         prior.get("requested_renderer")==current["requested_renderer"] and
         prior.get("actions_run")==current["actions_run"],
         "Prior report is not the default output-device failure for this exact package, renderer and run")


def no_gl(log):
    return bool(re.search(r"Could not initialize (?:native OpenGL|ANGLE OpenGL)|"
                          r"Error initializing GLAD|Failed to create (?:an? )?OpenGL context",log,re.I))


def renderer_info(log, requested):
    plain = re.sub(r"\x1b\[[0-9;]*m", "", log)
    header = re.search(r"Godot Engine v(4\.6\.1\.stable\.official\.14d19694e)\b", plain)
    driver = re.search(r"^OpenGL API (.+? - Compatibility - Using Device: .+)$", plain, re.M)
    if not header or not driver:
        return None
    banner = driver.group(1).strip()
    if "angle" in banner.casefold():
        actual = "opengl3_angle"
    elif not banner.startswith("OpenGL ES"):
        actual = "opengl3"
    else:
        raise Failure("OpenGL ES renderer was not confirmed to be ANGLE")
    need(requested == "default" or actual == requested,
         "Requested ANGLE but renderer banner does not prove it")
    return {"engine": header.group(1), "actual": actual, "banner": banner[:240]}


class Replay:
    def __init__(self, desktop, exe, profile, renderer, report, empty_tank_png=None):
        self.desktop = desktop
        self.empty_tank_png = empty_tank_png
        self.exe, self.profile, self.renderer = exe, profile, renderer
        self.env, self.journal = profile_env(profile)
        self.report = report
        self.proc, self.hwnd = None, None
        self.console, self.engine_log = None, None

    def stage(self, name):
        self.report["stage"] = name
        print("Windows native QA:", name, flush=True)

    def mark(self, name, metrics=None):
        self.report["stages"][name] = True
        if metrics is not None:
            self.report["evidence"][name] = metrics
        print("Verified:", name, json.dumps(metrics or {}, separators=(",",":")), flush=True)

    def check_logs(self):
        log = read_log(self.console) + "\n" + read_log(self.engine_log)
        errors = [line.strip()[:260] for line in log.splitlines() if FATAL.search(line)]
        if errors:
            raise EngineErrors("Engine errors: " + " | ".join(errors[:3]))
        return log

    @contextmanager
    def launch(self, attempt):
        self.desktop.active_desktop()
        self.console = self.profile / f"process-{attempt}.txt"
        self.engine_log = self.profile / f"godot-{attempt}.txt"
        # Use default executable/PCK lookup, just as when the owner opens the exe.
        args = ["--windowed", "--resolution", "640x360",
                "--position", "72,72", "--log-file", str(self.engine_log)]
        if self.renderer == "opengl3_angle":
            args += ["--rendering-driver", self.renderer]
        if self.report["audio_driver"]=="Dummy":
            args += ["--audio-driver","Dummy"]  # unchanged rendering, input, save and package
        with self.console.open("xb") as stdout:
            self.proc = subprocess.Popen([str(self.exe), *args], executable=str(self.exe),
                                         cwd=self.exe.parent, env=self.env, stdin=subprocess.DEVNULL,
                                         stdout=stdout, stderr=subprocess.STDOUT)
            self.report["process_details"].append({"pid":self.proc.pid, "graceful_exit":False})
            try:
                self.hwnd = self.desktop.find(self.proc)
                info = polling(lambda: renderer_info(self.check_logs(),self.renderer),
                               12,"pinned Compatibility renderer banner")
                info.update({"viewport": list(VIEW), "hwnd_owner_pid": self.proc.pid,
                             "hwnd": hex(self.hwnd)})
                self.report["process_details"][-1].update(info)
                need(self.journal.parent.is_dir(), "Isolated engine user-data directory not created")
                check_no_links(self.journal.parent)
                yield
                self.stage(f"close-{attempt}")
                self.desktop.close(self.proc, self.hwnd)
                need(self.proc.wait(timeout=35)==0, "Game did not exit normally")
                self.report["process_details"][-1]["graceful_exit"] = True
                self.check_logs()
            except Failure as err:
                logs = read_log(self.console) + "\n" + read_log(self.engine_log)
                first_start = attempt=="first" and self.report["stage"]=="launch"
                if (first_start and self.hwnd is not None and isinstance(err,EngineErrors)
                        and self.report["audio_driver"]=="default" and audio_only(logs)):
                    raise AudioUnavailable("Pinned WASAPI output-device initialization failure: " + str(err)[:450]) from err
                if (first_start and not self.report["stages"]["title"] and no_gl(logs)
                        and WASAPI_OUTPUT_PAIR[1] not in logs):
                    raise RendererUnavailable("Engine explicitly reported GL initialization failure") from err
                try:
                    self.check_logs()
                except Failure as logs:
                    raise Failure(f"{err}; {logs}") from err
                raise
            finally:
                if self.proc.poll() is None:
                    # Abort only our own child on failure; never count it as a graceful close.
                    if self.desktop.held:
                        try:
                            self.send([(name,False) for name in sorted(self.desktop.held,key=str)])
                        except Failure:
                            pass
                    self.proc.terminate()
                    self.proc.wait(timeout=10)
                self.hwnd = None

    def send(self, signals):
        self.desktop.send(self.proc,self.hwnd,signals)

    def key(self, name, seconds=.07):
        self.send([(name,True)])
        time.sleep(seconds)
        self.send([(name,False)])

    def mouse(self, down):
        self.send([("mouse",down)])

    def frame(self):
        return self.desktop.scan_frame(self.proc,self.hwnd)

    def visual_timeout(self, cue, metrics):
        row={"stage":self.report["stage"],"cue":cue,"values":metrics}
        self.report["visual_timeout"]=row
        print("Windows visual cue:",json.dumps(row,separators=(",",":")),flush=True)

    def seek(self, predicate, seconds, name, *, full_client=False, details=None):
        frame,raw = None,None
        def scan():
            nonlocal frame,raw
            if full_client:
                raw=self.desktop.scan_frame(self.proc,self.hwnd,full_client=True)
                frame=from_bgra(raw)
                result=predicate(frame,raw)
            else:
                frame=self.frame()
                result=predicate(frame)
            return (frame,result) if result is not None else None
        try:
            return polling(scan, seconds, name)
        except Failure as err:
            if frame:
                t,h,b,_=tank_signature(frame)
                values = {
                    "palette":palette(frame),"title_ink":list(title_signature(frame)),
                    "aquarium":{"heading":t,"hint":h,"teal":b},
                    "charge":charge_cue(frame),"bite":bite_cue(frame),
                    "fight":fight_cue(frame),"card":card_cue(frame)}
                self.report["last_good_readback"]=values
                if isinstance(err,ProbeTimeout):
                    n=sum(max(rgb(frame,x,y))<=8 for x,y in coords((0,0,W,H),8))
                    values["near_black_grid_pixels"]=n
                    values["grid_samples"]=((W+7)//8)*((H+7)//8)
                    if raw is not None:
                        values["guidance_rows"]=guidance_geometry(raw)
                    if details is not None:
                        values["specific"]=details()
                    self.visual_timeout(name,values)
            raise

    def title(self):
        stats=TitleReadback()
        last=None

        def match(frame,raw):
            nonlocal last
            last,valid=title_evidence(frame,raw)
            stats.add(frame,last["title_ink"],last["hint_ink"],last["scene_palette"])
            return last if valid else None

        try:
            _, evidence = self.seek(match,45,"nonblank 3D title and instructions",full_client=True)
            return evidence
        except ProbeTimeout as err:
            if (self.report["stage"]!="title" or self.report["stages"]["title"]
                    or len(self.report["process_details"])!=1 or not stats.samples):
                raise
            launch=self.report["process_details"][0]
            if launch.get("hwnd_owner_pid")!=self.proc.pid or not launch.get("actual"):
                raise
            # Do not misclassify renderer, process, focus or input failures
            # as a title-cue deadline.
            self.check_logs()
            self.desktop.active_desktop()
            self.desktop.guard(self.proc,self.hwnd)
            summary=stats.summary()
            summary["last_hint_geometry"]=last["hint_geometry"]
            self.report["title_metrics"]=summary
            print("Windows title readback:",json.dumps(summary,separators=(",",":")),flush=True)
            raise TitleTimeout(str(err)) from err

    def play(self):
        self.key(0x0D)  # Enter
        self.seek(lambda frame,raw: True if in_play(frame,raw) else None,20,
                  "title/hints disappear, full lake draws",full_client=True)

    def tank(self):
        first=self.report["stage"]=="empty-tank-control"
        self.key(ord("T"))
        if first:
            self.report["first_empty_tank_attempted"]=True

        def matches(frame):
            title,hint,teal,_ = tank_signature(frame)
            return (title,hint,teal) if title>48 and hint>10 and teal>=13 else None

        try:
            return self.seek(matches,20,"rendered aquarium heading, hint and blue perimeter")[0]
        except ProbeTimeout as err:
            if (not first or not self.report.get("post_title_play_verified")
                    or self.report["stages"]!=dict(dict.fromkeys(MARKS,False),title=True)
                    or len(self.report["process_details"])!=1):
                raise
            launch=self.report["process_details"][0]
            if (launch.get("hwnd_owner_pid")!=self.proc.pid or not launch.get("actual")
                    or read_raw(self.journal) is not None):
                raise
            self.check_logs()
            self.desktop.active_desktop()
            self.desktop.guard(self.proc,self.hwnd)
            self.report["empty_tank_journal_absent"]=True
            if self.empty_tank_png is not None:
                try:
                    raw=self.desktop.scan_frame(self.proc,self.hwnd,empty_tank_image=True)
                    data=client_png(raw)
                    check_no_links(self.empty_tank_png)
                    self.desktop.guard(self.proc,self.hwnd)
                    self.check_logs()
                    with self.empty_tank_png.open("xb") as dest:
                        dest.write(data)
                    self.report["empty_tank_diagnostic"]={
                        "file":self.empty_tank_png.name,"pid":self.proc.pid,"hwnd":self.hwnd,
                        "width":VIEW[0],"height":VIEW[1],"bytes":len(data),
                        "sha256":sha256(data).hexdigest(),"ownership_verified":True}
                except EngineErrors:
                    raise
                except (Failure,OSError) as blocked:
                    self.report["empty_tank_diagnostic_unavailable"]=str(blocked)[:280]
                    print("Windows empty aquarium image withheld:",str(blocked)[:280],flush=True)
            raise EmptyTankTimeout(str(err)) from err

    def resident(self, empty):
        frames = []
        for _ in range(4):
            time.sleep(.45)
            frames.append(self.frame())
        motion = {}
        try:
            motion = tank_difference(empty,frames)
            need(motion["new_shape"]>=12 and motion["changed_sample_pairs"]>=2,
                 "No rendered fish silhouette moving against the empty aquarium")
        except Failure:
            baseline=tank_signature(empty)[3]
            views=[tank_signature(frame) for frame in frames]
            self.visual_timeout("aquarium resident",{
                "motion":motion,"view_signatures":[v[:3] for v in views],
                "max_perimeter_rgb_delta":[max(distance(a,b) for a,b in zip(baseline,v[3])) for v in views]})
            raise
        return motion

    def walk(self):
        # Background controls omit sky, central overlays, and the lower rippling
        # water. The bottom-left area includes nearby solid dock timber/posts
        # in the shipping spawn camera. Two distinct bands must both move.
        bands = ((42,52,245,74), (24,128,140,151))
        start = self.frame()
        time.sleep(.4)
        before = self.frame()
        idle = [moving_pixels(start,before,b,42,2) for b in bands]
        self.key(ord("W"), .54)
        time.sleep(.45)

        metrics={"ambient":idle,"required_strictly_above":[max(12,3*a+8) for a in idle]}
        def walked(after):
            diff = [moving_pixels(before,after,b,42,2) for b in bands]
            metrics["after_W"]=diff
            if all(m>max(12,3*a+8) for m,a in zip(diff,idle)):
                return {"ambient":idle,"after_W":diff}
        return self.seek(walked,15,"world parallax from actual W movement",details=lambda:metrics)[1]

    def run(self):
        need(read_raw(self.journal) is None, "Fresh test profile has a journal")
        self.stage("launch")
        with self.launch("first"):
            self.stage("title")
            self.mark("title", self.title())
            self.play()
            self.report["post_title_play_verified"]=True
            self.stage("empty-tank-control")
            empty = self.tank()
            time.sleep(.45)
            still = self.frame()
            idle = moving_pixels(empty,still,(46,42,274,135))
            if idle>5:
                self.visual_timeout("empty aquarium stable baseline",{"motion_pixels":idle})
            need(idle<=5,"Empty aquarium interior is changing unexpectedly")
            self.report["evidence"]["empty_tank"] = {"motion_pixels": idle}
            self.play()
            self.stage("walk")
            self.mark("walk",self.walk())
            self.stage("aim-and-charge")
            # The actual shipped R action returns to the dock, facing clear water.
            # It is never used as evidence for the preceding walking check.
            self.key(ord("R"))
            self.report["used_game_reset_key_for_cast"] = True
            time.sleep(.65)
            self.mouse(True)
            _, charge = self.seek(lambda f: charge_cue(f) if charge_cue(f) > 10 else None,
                                  15, "cyan charge bar from actual mouse hold")
            self.mouse(False)
            self.stage("bite")
            _, bite = self.seek(lambda f: bite_cue(f) if bite_cue(f)>10 else None,
                                100, "compact colored bite arc after release")
            self.mark("cast",{"charge_pixels":charge,"confirmed_by_visible_bite":True})
            self.mark("bite",{"arc_pixels":bite})
            self.mouse(True)  # native path: press-to-hook and hold to reel.
            self.stage("fight")
            def fighting(frame):
                c = fight_cue(frame)
                return c if c["match"] else None
            self.mark("fight",self.seek(fighting,30,"visible fight tension stripe and panel")[1])
            self.stage("catch")
            def result(frame):
                c = card_cue(frame)
                return c if c["match"] and charge_cue(frame)<5 and not fight_cue(frame)["match"] else None
            _, card = self.seek(result,210,"four visible catch-card choices after a fight")
            time.sleep(.22)
            second=self.frame()
            if result(second) is None:
                self.visual_timeout("second catch card frame",{
                    "first_card":card,"second_card":card_cue(second),
                    "charge":charge_cue(second),"fight":fight_cue(second)})
            need(result(second) is not None, "Result card did not persist across screen frames")
            self.mark("catch",card)
            self.mouse(False)
            self.stage("store")
            self.key(ord("3"))
            raw = polling(lambda: read_raw(self.journal), 12, "game-written, on-disk catch")
            row = journal_row(raw)
            self.mark("store",{"row":row,"bytes":len(raw),"sha256":sha256(raw).hexdigest()})
            self.seek(lambda f: True if not card_cue(f)["match"] else None,15,"result closes after commit")
            self.stage("tank")
            self.tank()
            self.mark("tank",self.resident(empty))
        need(read_raw(self.journal)==raw, "Journal changed during first process exit")
        self.stage("reopen")
        with self.launch("second"):
            one,two=self.report["process_details"]
            need(one["graceful_exit"] and one["pid"]!=two["pid"] and one["actual"]==two["actual"],
                 "Distinct normal restart with the same renderer was not proven")
            self.title()
            reopened_raw = read_raw(self.journal)
            need(reopened_raw==raw, "Reopen did not preserve exact journal bytes")
            self.mark("restart",{"first_pid":one["pid"],"second_pid":two["pid"],"same_raw_json":True})
            self.play()
            self.stage("restored-tank")
            self.tank()
            restored = self.resident(empty)
            self.mark("restored",restored)
            need(read_raw(self.journal)==reopened_raw, "Reopened aquarium changed the raw journal")
            self.report.update(saved=row, restored_record=journal_row(reopened_raw),
                               saved_file_sha256=sha256(raw).hexdigest(),
                               restored_file_sha256=sha256(reopened_raw).hexdigest(),
                               restored_tank_motion_samples=restored["changed_sample_pairs"])
        need(read_raw(self.journal)==raw, "Journal changed during second process exit")


def cli():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("exe","pck","profile","report"):
        parser.add_argument("--"+name, type=Path, required=True)
    parser.add_argument("--renderer", choices=("default","opengl3_angle"), default="default")
    parser.add_argument("--audio-driver", choices=("default","Dummy"), default="default")
    parser.add_argument("--prior-audio-report", type=Path)
    parser.add_argument("--capture-empty-tank-timeout", action="store_true")
    args = parser.parse_args()
    need((args.audio_driver=="Dummy") == (args.prior_audio_report is not None),
         "Dummy requires the exact preceding default-audio failure report")
    need(sys.platform == "win32" and os.getenv("GITHUB_ACTIONS") == "true"
         and os.getenv("RUNNER_OS") == "Windows" and os.getenv("RUNNER_ENVIRONMENT") == "github-hosted",
         "Only an isolated GitHub-hosted Windows desktop is supported, not a personal profile")
    temp = Path(os.path.abspath(os.environ["RUNNER_TEMP"]))
    profile, dst = new_paths(args.profile,args.report,temp)
    report = {"schema_version":1,"status":"fail","stage":"package","requested_renderer":args.renderer,
              "audio_driver":args.audio_driver,"physical_audio_verified":False,
              "actions_run":[os.getenv("GITHUB_RUN_ID"),os.getenv("GITHUB_RUN_ATTEMPT")],
              "stages":dict.fromkeys(MARKS,False),"process_details":[],"evidence":{},
              "ordinary_full_scene":True,"platform":"windows-x86_64",
              "input":"Win32 SendInput","capture":"foreground client BitBlt"}
    with dst.open("x",encoding="utf-8") as out:
        try:
            exe,pck = package(args.exe,args.pck)
            paths = {"exe":exe,"pck":pck}
            report["package"] = {key:fingerprint(path) for key,path in paths.items()}
            if args.prior_audio_report is not None:
                verify_prior_audio(args.prior_audio_report,temp,report)
            report["stage"] = "interactive-desktop"
            need(C.sizeof(HANDLE)==8 and os.environ.get("RUNNER_ARCH")=="X64", "Expected an x64 Windows runner")
            desk = Desktop()
            report["desktop"] = {"session_id":desk.session_id,"verified_interactive":True}
            tank_png=dst.with_name(dst.stem+"-empty-tank-client.png") if args.capture_empty_tank_timeout else None
            runner = Replay(desk,exe,profile,args.renderer,report,tank_png)
            try:
                runner.run()
            finally:
                report["package_unchanged"] = (
                    {key:fingerprint(path) for key,path in paths.items()} == report["package"])
            need(report["package_unchanged"] and all(report["stages"].values()),
                 "Package bytes changed or a gameplay checkpoint was not verified")
            first, second = report["process_details"]
            report.update(status="pass",stage="complete",
                          engine=second["engine"], renderer=second["actual"], viewport=list(VIEW),
                          processes=[first["pid"],second["pid"]],
                          exe_sha256=report["package"]["exe"]["sha256"],
                          pck_sha256=report["package"]["pck"]["sha256"])
        except (Failure,OSError,subprocess.TimeoutExpired) as e:
            report["failure"] = str(e)[:1000]
            report["failure_code"] = (
                "empty_tank_timeout" if isinstance(e,EmptyTankTimeout) else
                "title_timeout" if isinstance(e,TitleTimeout) else
                "audio_initialization" if isinstance(e,AudioUnavailable) else
                "renderer_initialization" if isinstance(e,RendererUnavailable) else "verification_failed")
            if isinstance(e,EmptyTankTimeout):
                report["failure_stage"]="empty-tank-control"
            elif isinstance(e,TitleTimeout):
                report["failure_stage"]="title"
            print("Windows native QA blocked:",report["stage"],report["failure"],file=sys.stderr,flush=True)
        finally:
            json.dump(report,out,ensure_ascii=False,allow_nan=False,indent=2)
            out.write("\n")
    return 0 if report["status"]=="pass" else 1


if __name__ == "__main__":
    try:
        sys.exit(cli())
    except (Failure,OSError) as e:
        print("Windows native QA preflight:",e,file=sys.stderr)
        sys.exit(1)
