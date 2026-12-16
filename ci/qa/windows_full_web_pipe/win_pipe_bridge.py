"""Scoped Windows Chromium HANDLE transport; no listening socket or shell."""
from __future__ import annotations

import ctypes as C
from ctypes import wintypes as W
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from threading import Event, Lock, Thread
import time

PIPE = 3
INHERIT = 1
WAIT_TIMEOUT = 258
EOF_CODES = {109, 232, 233}
LIMIT = 14
LOG_LOCK = Lock()
BLOCK = 8192
PROFILE_RE = re.compile(r"(?:stock|observed)-[A-Za-z0-9]{6}")
WORK_RE = re.compile(r"sanbit-original-web-native-pipe-[A-Za-z0-9_]{6,24}")
BROWSERS = {
    "chrome": ("Google/Chrome/Application", "chrome.exe"),
    "edge": ("Microsoft/Edge/Application", "msedge.exe"),
}
ENV_ALLOW = {
    "systemroot", "windir", "systemdrive", "comspec", "path", "pathext", "number_of_processors",
    "programfiles", "programfiles(x86)", "commonprogramfiles", "appdata", "localappdata",
    "userprofile", "home", "temp", "tmp",
}
BROWSER_ERR = {
    b"remote debugging pipe file descriptors are not open": "chromium-rejected-pipe",
    b"remote debugging server could not start": "chromium-debug-unavailable",
    b"remote debugging is not allowed": "chromium-debug-unavailable",
    b"failed to create a processsingleton": "chromium-profile-start-failed",
    b"access is denied": "chromium-start-denied",
}
MARKS = frozenset({
    "bridge-launching", "browser-started", "browser-clean-exit", "browser-exited",
    "input-eof", "output-eof", "startup-invalid", "pipe-creation-failed",
    "browser-launch-failed", "pipe-io-failed", "browser-close-overdue", "bridge-exit",
    *BROWSER_ERR.values(),
})


class Failure(Exception):
    def __init__(self, stage, winerror=0):
        self.stage = stage
        self.winerror = winerror if type(winerror) is int and 0 <= winerror < 65_536 else 0


def require(ok, stage):
    if not ok:
        raise Failure(stage)


def log(stage, winerror=0):
    if stage not in MARKS:
        stage = "bridge-exit"
    code = winerror if type(winerror) is int and 0 < winerror < 65_536 else None
    with LOG_LOCK:
        print("WINDOWS_NATIVE_PIPE", json.dumps({"stage":stage, **({"winerror":code} if code else {})}),
              flush=True, file=sys.stderr)


def safe_handle(h):
    require(type(h) is int and 0 < h <= 0xffffffff, "pipe-creation-failed")
    return h


def handle_arg(child_read, child_write):
    a,b = safe_handle(child_read),safe_handle(child_write)
    require(a != b, "pipe-creation-failed")
    return f"--remote-debugging-io-pipes={a},{b}"


def argv(exe, profile, child_read, child_write):
    # Precisely the reviewed #30 browser options plus the explicit Win32 pipe flag.
    return [
        str(exe), "--headless", "--remote-debugging-pipe", handle_arg(child_read,child_write),
        "--user-data-dir="+str(profile), "--no-first-run", "--no-default-browser-check", "--disable-sync",
        "--disable-extensions", "--disable-background-networking", "--disable-component-update",
        "--disable-default-apps", "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1",
        "--proxy-server=http://127.0.0.1:9", "--proxy-bypass-list=127.0.0.1", "about:blank",
    ]


def absolute_plain(p):
    try:
        return (p.is_absolute() and p.resolve(strict=True) == p and all(
            not q.is_symlink() and not (getattr(q.lstat(),"st_file_attributes",0)&0x400)
            for q in (p,*p.parents)))
    except (OSError, RuntimeError):
        return False


def owned_launch(label, exe, temp_root, profile):
    require(sys.platform=="win32" and C.sizeof(W.HANDLE)==8 and label in BROWSERS, "startup-invalid")
    for p in (exe,temp_root,profile):
        require(absolute_plain(p),"startup-invalid")
    require(temp_root.is_dir() and profile.is_dir() and exe.is_file() and not any(profile.iterdir()),
            "startup-invalid")
    folder,expected=BROWSERS[label]
    allowed=[Path(v)/folder/expected for v in (
        os.environ.get("ProgramFiles"),os.environ.get("ProgramFiles(x86)")) if v]
    require(exe in allowed, "startup-invalid")
    work=profile.parent.parent
    require(work == Path(os.environ.get("SANBIT_PRIVATE_PIPE_WORK","")) and
            temp_root == Path(os.environ.get("SANBIT_PRIVATE_PIPE_TEMP","")), "startup-invalid")
    require(profile.parent.name==f"{label}-profiles" and work.parent==temp_root
            and WORK_RE.fullmatch(work.name) and PROFILE_RE.fullmatch(profile.name), "startup-invalid")


class API:
    def __init__(self):
        require(sys.platform=="win32","startup-invalid")
        k=C.WinDLL("kernel32",use_last_error=True)
        def bind(n,result,*args):
            f=getattr(k,n); f.restype=result; f.argtypes=args
            setattr(self,n,f)
        bind("CreatePipe",W.BOOL,C.POINTER(W.HANDLE),C.POINTER(W.HANDLE),C.c_void_p,W.DWORD)
        bind("CloseHandle",W.BOOL,W.HANDLE)
        bind("GetFileType",W.DWORD,W.HANDLE)
        bind("GetHandleInformation",W.BOOL,W.HANDLE,C.POINTER(W.DWORD))
        bind("ReadFile",W.BOOL,W.HANDLE,C.c_void_p,W.DWORD,C.POINTER(W.DWORD),C.c_void_p)
        bind("WriteFile",W.BOOL,W.HANDLE,C.c_void_p,W.DWORD,C.POINTER(W.DWORD),C.c_void_p)
        bind("CreateEventW",W.HANDLE,C.c_void_p,W.BOOL,W.BOOL,W.LPCWSTR)
        bind("SetEvent",W.BOOL,W.HANDLE)
        bind("WaitForSingleObject",W.DWORD,W.HANDLE,W.DWORD)

    def flags(self,h):
        flags=W.DWORD()
        require(self.GetHandleInformation(h,C.byref(flags)),"pipe-creation-failed")
        return flags.value

    def pipe(self):
        read,write=W.HANDLE(),W.HANDLE()
        if not self.CreatePipe(C.byref(read),C.byref(write),None,0):
            raise Failure("pipe-creation-failed",C.get_last_error())
        pair=(read.value,write.value)
        try:
            require(all(h and self.GetFileType(h)==PIPE and not self.flags(h)&INHERIT for h in pair),
                    "pipe-creation-failed")
        except BaseException:
            for h in pair:
                if h: self.CloseHandle(h)
            raise
        return pair

    def read(self,h,n=BLOCK):
        buf=C.create_string_buffer(n); size=W.DWORD()
        if not self.ReadFile(h,buf,n,C.byref(size),None):
            e=C.get_last_error()
            if e in EOF_CODES: return b""
            raise Failure("pipe-io-failed",e)
        return buf.raw[:size.value]

    def send(self,h,buf):
        while buf:
            part=buf[:BLOCK]
            backing=C.create_string_buffer(part,len(part))
            sent=W.DWORD()
            if not self.WriteFile(h,backing,len(part),C.byref(sent),None):
                raise Failure("pipe-io-failed",C.get_last_error())
            require(0<sent.value<=len(part),"pipe-io-failed")
            buf=buf[sent.value:]


def child_env():
    return {k:v for k,v in os.environ.items() if k.casefold() in ENV_ALLOW}


def make_child(api,make_argv,env,cwd):
    handles=[]
    child=None
    keep=[]
    try:
        child_r,parent_w=api.pipe(); handles.extend((child_r,parent_w))
        parent_r,child_w=api.pipe(); handles.extend((parent_r,child_w))
        passed=[safe_handle(child_r),safe_handle(child_w)]
        for h in passed:
            try:
                os.set_handle_inheritable(h,True)
            except OSError as e:
                raise Failure("pipe-creation-failed",getattr(e,"winerror",0)) from None
        require(all(api.flags(h)&INHERIT for h in passed) and
                all(not api.flags(h)&INHERIT for h in (parent_r,parent_w)), "pipe-creation-failed")
        si=subprocess.STARTUPINFO(dwFlags=subprocess.STARTF_USESHOWWINDOW,wShowWindow=subprocess.SW_HIDE,
                                  lpAttributeList={"handle_list":passed})
        args=make_argv(child_r,child_w)
        try:
            child=subprocess.Popen(args,executable=args[0],cwd=cwd,env=env,shell=False,
                                  stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.PIPE,
                                  close_fds=True,startupinfo=si)
        except OSError as e:
            raise Failure("browser-launch-failed",getattr(e,"winerror",0)) from None
        keep=[parent_r,parent_w]
        return child,parent_r,parent_w
    finally:
        # Close the browser's ends in the parent immediately, even on launch failure.
        for h in handles:
            if h not in keep: api.CloseHandle(h)


def wait_close(child,timeout):
    try:
        return child.wait(timeout=timeout)
    except subprocess.TimeoutExpired:
        return None


def close_owned(child):
    if child.poll() is not None: return child.returncode
    try:
        sysroot=os.environ.get("SystemRoot")
        if sysroot:
            # One exact process tree created by this adapter; never enumerate or kill by image name.
            subprocess.run([str(Path(sysroot)/"System32/taskkill.exe"),"/pid",str(child.pid),"/t","/f"],
                stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,
                timeout=4,check=False)
    except (OSError,subprocess.TimeoutExpired):
        pass
    if child.poll() is None:
        child.kill()
    return wait_close(child,3)


def pipe_stdio(api,child,parent_r,parent_w):
    import msvcrt
    stdin,stdout=sys.stdin.fileno(),sys.stdout.fileno()
    msvcrt.setmode(stdin,os.O_BINARY)
    msvcrt.setmode(stdout,os.O_BINARY)
    finish,drained=Event(),Event()
    closing=Event()
    fault=[]
    def mark(err):
        if not closing.is_set():
            fault.append(err)
            finish.set()
    def commands():
        try:
            while part:=os.read(stdin,BLOCK):
                api.send(parent_w,part)
            log("input-eof")
        except (OSError,Failure) as e:
            mark(e)
        finally:
            api.CloseHandle(parent_w)
            finish.set()
    def responses():
        try:
            while part:=api.read(parent_r):
                while part:
                    n=os.write(stdout,part)
                    require(n>0,"pipe-io-failed")
                    part=part[n:]
            log("output-eof")
        except (OSError,Failure) as e:
            mark(e)
        finally:
            api.CloseHandle(parent_r)
            drained.set()
            finish.set()
    def browser_log():
        found=set()
        pending=b""
        while part:=child.stderr.read1(1024):
            terms=(pending+part).lower()
            pending=terms[-100:]
            for phrase,code in BROWSER_ERR.items():
                if phrase in terms and code not in found:
                    found.add(code)
                    log(code)
    for fn in (commands,responses,browser_log):
        Thread(target=fn,daemon=True).start()
    try:
        while child.poll() is None and not finish.wait(.07):
            pass
        if child.poll() is None and wait_close(child,2.0) is None:
            closing.set()
            log("browser-close-overdue")
            close_owned(child)
        drained.wait(.8)
        if fault:
            e=fault[0]
            log("pipe-io-failed",getattr(e,"winerror",0))
            return 1
        ok=child.poll()==0
        log("browser-clean-exit" if ok else "browser-exited")
        return 0 if ok else 1
    finally:
        closing.set()
        close_owned(child)


def serve(label,exe,temp_root,profile):
    exe,temp_root,profile=map(Path,(exe,temp_root,profile))
    owned_launch(label,exe,temp_root,profile)
    api=API()
    log("bridge-launching")
    child,r,w=make_child(api,lambda a,b:argv(exe,profile,a,b),child_env(),profile)
    log("browser-started")
    return pipe_stdio(api,child,r,w)


FIXTURE = b'req:1:\xc3\xa9\0req:2:\xed\x95\x9c\0'
ANSWER = b'res:1:\xc3\xa9\0res:2:\xed\x95\x9c\0'


def echo_child(a,b,sentinel):
    # Internal echo-only test: native pipes, fragmented binary frames and no filesystem/network.
    api=API()
    r,w,s=map(lambda x:safe_handle(int(x)),(a,b,sentinel))
    require(len({r,w,s})==3 and api.GetFileType(r)==PIPE and api.GetFileType(w)==PIPE,"pipe-creation-failed")
    C.set_last_error(0)
    # A non-listed inheritable event cannot be used by this child.
    require(not api.SetEvent(s) and C.get_last_error()==6, "startup-invalid")
    try:
        content=b""
        while len(content)<len(FIXTURE):
            part=api.read(r,1+(len(content)%3))
            require(part,"pipe-io-failed")
            content+=part
        require(content==FIXTURE,"pipe-io-failed")
        for chunk in (ANSWER[:7],ANSWER[7:13],ANSWER[13:-1],ANSWER[-1:]):
            api.send(w,chunk)
        require(api.read(r,1)==b"","pipe-io-failed")
    finally:
        api.CloseHandle(r);api.CloseHandle(w)
    return 0


def selftest():
    api=API()
    sentinel=api.CreateEventW(None,True,False,None)
    require(sentinel,"pipe-creation-failed")
    child=None
    try:
        os.set_handle_inheritable(sentinel,True)
        require(api.flags(sentinel)&INHERIT,"pipe-creation-failed")
        py=str(Path(sys.executable).resolve(strict=True)); script=str(Path(__file__).resolve(strict=True))
        child,r,w=make_child(api,lambda a,b:[py,"-IB",script,"--echo-child",str(a),str(b),str(sentinel)],child_env(),Path.cwd())
        try:
            for chunk in (FIXTURE[:7],FIXTURE[7:9],FIXTURE[9:15],FIXTURE[15:]):
                api.send(w,chunk)
        finally:
            api.CloseHandle(w)
        try:
            require(wait_close(child,LIMIT)==0 and api.WaitForSingleObject(sentinel,0)==WAIT_TIMEOUT,"startup-invalid")
            result=b""
            while part:=api.read(r,3):
                result+=part
                require(len(result)<=len(ANSWER),"pipe-io-failed")
            require(result==ANSWER,"pipe-io-failed")
        finally:
            api.CloseHandle(r)
        print("WINDOWS_NATIVE_PIPE_SELFTEST fragmented_utf8_nul=2 sentinel_denied=1 process_closed=1",flush=True)
        return 0
    finally:
        if child is not None: close_owned(child)
        api.CloseHandle(sentinel)


if __name__ == "__main__":
    try:
        cmd=sys.argv[1:]
        if cmd==["--selftest"]:
            result=selftest()
        elif len(cmd)==4 and cmd[0]=="--echo-child":
            result=echo_child(*cmd[1:])
        elif len(cmd)==5 and cmd[0]=="--serve":
            result=serve(*cmd[1:])
        else:
            raise Failure("startup-invalid")
    except (Failure,ValueError,OSError) as exc:
        log(getattr(exc,"stage","bridge-exit"),getattr(exc,"winerror",0))
        result=1
    raise SystemExit(result)
