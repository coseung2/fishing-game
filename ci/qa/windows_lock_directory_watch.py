"""Windows-only QA observation of journal-directory mutations, with no game hooks.

ReadDirectoryChangesW requires a positively observed control notification before
the contender is launched. An overflow, a malformed record, or a missing
notification at teardown is a failure, never a negative observation.
"""
import ctypes as C
from pathlib import Path
import queue
import struct
import threading
import time
import uuid

FILE_NOTIFY_HEADER = struct.Struct("<III")
CHANGES = {1: "added", 2: "removed", 3: "modified", 4: "renamed-from", 5: "renamed-to"}
BUFFER_SIZE = 32 * 1024
INVALID_HANDLE = C.c_void_p(-1).value



class _FileTime(C.Structure):
    _fields_ = [("low", C.c_uint32), ("high", C.c_uint32)]


class _HandleInfo(C.Structure):
    _fields_ = [("attributes", C.c_uint32), ("creation", _FileTime),
                ("access", _FileTime), ("write", _FileTime),
                ("volume", C.c_uint32), ("size_high", C.c_uint32),
                ("size_low", C.c_uint32), ("links", C.c_uint32),
                ("index_high", C.c_uint32), ("index_low", C.c_uint32)]


class _Overlapped(C.Structure):
    _fields_ = [("internal", C.c_size_t), ("internal_high", C.c_size_t),
                ("offset", C.c_uint32), ("offset_high", C.c_uint32), ("event", C.c_void_p)]


def _function(dll, name, restype, *arguments):
    fn = getattr(dll, name)
    fn.restype, fn.argtypes = restype, arguments
    return fn


def marker_identity(info):
    if (info.attributes & (0x10 | 0x400) or info.size_high or info.size_low
            or info.links != 1 or not (info.index_high or info.index_low)):
        raise RuntimeError("Expected a stable regular zero-data marker with a file identity")
    return (info.volume, info.index_high, info.index_low,
            info.creation.high, info.creation.low, info.write.high, info.write.low)


def lock_metadata(path):
    """Ask for metadata with all sharing allowed, never open file content."""
    kernel = C.WinDLL("kernel32", use_last_error=True)
    create = kernel.CreateFileW
    create.restype = C.c_void_p
    create.argtypes = (C.c_wchar_p, C.c_uint32, C.c_uint32, C.c_void_p,
                       C.c_uint32, C.c_uint32, C.c_void_p)
    query = kernel.GetFileInformationByHandle
    query.restype = C.c_int32
    query.argtypes = (C.c_void_p, C.POINTER(_HandleInfo))
    close = kernel.CloseHandle
    close.restype = C.c_int32
    close.argtypes = (C.c_void_p,)
    # FILE_READ_ATTRIBUTES, all share modes, OPEN_EXISTING, OPEN_REPARSE_POINT.
    # A file held exclusively for ordinary read/write still allows attributes.
    handle = create(str(path), 0x80, 7, None, 3, 0x00200000, None)
    if handle in (None, INVALID_HANDLE):
        raise C.WinError(C.get_last_error())
    try:
        info = _HandleInfo()
        if not query(handle, C.byref(info)):
            raise C.WinError(C.get_last_error())
        return marker_identity(info)
    finally:
        if not close(handle):
            raise C.WinError(C.get_last_error())


def decode_notifications(raw):
    """Parse packed WinNT FILE_NOTIFY_INFORMATION; do not accept partial evidence."""
    out = []
    offset = 0
    while True:
        if offset + FILE_NOTIFY_HEADER.size > len(raw):
            raise ValueError("Incomplete directory change notification")
        nxt, action, width = FILE_NOTIFY_HEADER.unpack_from(raw, offset)
        end = offset + FILE_NOTIFY_HEADER.size + width
        if action not in CHANGES or width == 0 or width % 2 or end > len(raw):
            raise ValueError("Invalid directory change notification")
        name = raw[offset + FILE_NOTIFY_HEADER.size:end].decode("utf-16-le")
        if name in (".", "..") or any(c in name for c in "\0/\\:"):
            raise ValueError("Unexpected non-local directory notification")
        out.append((CHANGES[action], name))
        if not nxt:
            if len(raw) - end > 3:
                raise ValueError("Extra data after terminal directory change notification")
            return out
        if nxt % 4 or nxt < FILE_NOTIFY_HEADER.size + width or offset + nxt >= len(raw):
            raise ValueError("Invalid directory-change record offset")
        offset += nxt


class JournalDirectoryWatch:
    """Ephemeral monitor for a fresh QA-only directory; no login or persistent agent."""

    def __init__(self, directory):
        self.directory = Path(directory)
        self.prefix = ".native-lock-nonjournal-proof-" + uuid.uuid4().hex
        self.arm_path = self.directory / (self.prefix + ".start")
        self.end_path = self.directory / (self.prefix + ".end")
        self.events = []
        self.messages = queue.Queue(maxsize=2048)
        self.thread = None
        self.failure = None
        self.stop = threading.Event()
        self.started = threading.Event()

    def _run(self):
        handle = event = None
        try:
            kernel = C.WinDLL("kernel32", use_last_error=True)
            H, D, B, OV = C.c_void_p, C.c_uint32, C.c_int32, C.POINTER(_Overlapped)
            create = _function(kernel, "CreateFileW", H, C.c_wchar_p, D, D, H, D, D, H)
            create_event = _function(kernel, "CreateEventW", H, H, B, B, C.c_wchar_p)
            reset = _function(kernel, "ResetEvent", B, H)
            close = _function(kernel, "CloseHandle", B, H)
            watch = _function(kernel, "ReadDirectoryChangesW", B, H, H, D, B, D, C.POINTER(D), OV, H)
            result = _function(kernel, "GetOverlappedResult", B, H, OV, C.POINTER(D), B)
            cancel = _function(kernel, "CancelIoEx", B, H, OV)
            wait = _function(kernel, "WaitForSingleObject", D, H, D)
            # FILE_LIST_DIRECTORY, all shares, OPEN_EXISTING, OVERLAPPED and BACKUP_SEMANTICS.
            handle = create(str(self.directory), 1, 7, None, 3, 0x42000000, None)
            if handle in (None, INVALID_HANDLE):
                raise C.WinError(C.get_last_error())
            event = create_event(None, True, False, None)
            if not event:
                raise C.WinError(C.get_last_error())
            # Align data buffer to DWORD as ReadDirectoryChangesW requires.
            buffer = (D * (BUFFER_SIZE // 4))()
            read = D()
            # File/directory names, attributes, size, last write and creation.
            while not self.stop.is_set():
                if not reset(event):
                    raise C.WinError(C.get_last_error())
                pending = _Overlapped(event=event)
                ref = C.byref(pending)
                queued = watch(handle, buffer, C.sizeof(buffer), False, 0x5F, None, ref, None)
                if not queued and C.get_last_error() != 997:  # ERROR_IO_PENDING
                    raise C.WinError(C.get_last_error())
                self.started.set()
                shutdown = False
                wait_error = None
                while True:
                    if self.stop.is_set():
                        shutdown = True
                        break
                    signal = wait(event, 60)
                    if signal == 0:  # WAIT_OBJECT_0
                        break
                    if signal != 258:  # WAIT_TIMEOUT
                        wait_error = C.get_last_error() or 1
                        shutdown = True
                        break
                if shutdown and not cancel(handle, ref) and C.get_last_error() != 1168:
                    # Keep the buffer and OVERLAPPED alive until the owned I/O
                    # really completes. Outer cleanup/report still has a bound.
                    self.failure = C.WinError(C.get_last_error())
                # Always drain, even on cancellation that races completion. The
                # outer thread joins with a bound; a stalled I/O can't pass QA.
                ok = result(handle, ref, C.byref(read), True)
                if wait_error is not None:
                    raise C.WinError(wait_error)
                if not ok:
                    code = C.get_last_error()
                    if shutdown and code == 995:  # ERROR_OPERATION_ABORTED
                        break
                    raise C.WinError(code)
                if not 0 < read.value <= C.sizeof(buffer):
                    raise RuntimeError("Directory notification buffer overflow or empty result")
                raw = C.string_at(C.addressof(buffer), read.value)
                for event_record in decode_notifications(raw):
                    self.messages.put_nowait(event_record)
        except Exception as err:
            self.failure = err
        finally:
            for owned in (event, handle):
                if owned not in (None, INVALID_HANDLE):
                    if not close(owned) and self.failure is None:
                        self.failure = C.WinError(C.get_last_error())
            self.started.set()

    def _check(self):
        if self.failure is not None:
            raise RuntimeError("Journal notification unavailable") from self.failure
        if len(self.events) > 2048:
            raise RuntimeError("Too many file notifications for one isolated launch window")

    def _wait_for_control(self, path, timeout=6):
        deadline = time.monotonic() + timeout
        seen = lambda: any(kind == "added" and name == path.name for kind, name in self.events)
        while time.monotonic() < deadline:
            self._check()
            try:
                self.events.append(self.messages.get(timeout=0.07))
                if seen():
                    self._check()
                    return
            except queue.Empty:
                pass
        raise RuntimeError("File watcher did not observe its isolated control notification")

    def __enter__(self):
        self.thread = threading.Thread(target=self._run, daemon=True, name="isolated-qa-directory-notifications")
        self.thread.start()
        try:
            if not self.started.wait(6):
                raise RuntimeError("File watcher did not start")
            self._check()
            # Read request is queued before this positive readiness control.
            self.arm_path.touch(exist_ok=False)
            self._wait_for_control(self.arm_path)
            return self
        except BaseException:
            self.finish()
            raise

    def finish(self):
        if self.thread is None:
            return
        try:
            self._check()
            self.end_path.touch(exist_ok=False)
            # Called only after the contender exited. Any prior namespace
            # mutations have to precede this QA-owned end barrier.
            self._wait_for_control(self.end_path)
        finally:
            self.stop.set()
            # The owned overlap is cancelled and drained independently of
            # these removals; never depend on a filesystem wake for teardown.
            for path in (self.arm_path, self.end_path):
                path.unlink(missing_ok=True)
            self.thread.join(5)
            if self.thread.is_alive():
                raise RuntimeError("Journal watcher did not stop")
        while True:
            try:
                self.events.append(self.messages.get_nowait())
            except queue.Empty:
                break
        self._check()

    def __exit__(self, *_):
        self.finish()
