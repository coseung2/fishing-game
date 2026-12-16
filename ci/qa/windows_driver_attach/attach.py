"""Asset-free, owner-only installed browser WebDriver attach diagnostic."""
from __future__ import annotations
import contextlib
import hashlib
import http.client
import importlib.util
import json
import os
from pathlib import Path
import re
import socket
import stat
import struct
import subprocess
import sys
import tempfile
import time

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[2]
class Halt(Exception):
    pass


def need(value,why):
    if not value:raise Halt(why)
    return value


def load_native():
    global win,need,Halt
    spec=importlib.util.spec_from_file_location("windows_driver_ownership",HERE/"win_ownership.py")
    win=importlib.util.module_from_spec(spec);sys.modules[spec.name]=win;spec.loader.exec_module(win)
    need,Halt=win.need,win.Halt

REPO="coseung2/fishing-game"
OWNER="coseung2"
BASE="8e29ceb98c6657d42a2c572a5056b082a595cbd9"
TREE="18ebdefdfec75801055ac64542c42d4b36c45495"
GAME="ffe7c202e1466c0008b71d9b47f93b33f6a4cd88"
BASE_REF="qa/windows-full-web-native-pipe-20261216"
BRANCH="qa/windows-stock-driver-attach-20261216"
IMAGE="win25-vs2026"
IMAGE_VERSION="20261207.335.1"
WF=".github/workflows/qa-windows-stock-driver-attach-20261216.yml"
ALLOWED={WF,*("ci/qa/windows_driver_attach/"+f for f in ("attach.py","win_ownership.py","test_attach.py","README.md"))}
BROWSERS={
    "chrome":{
       "folder":"Google/Chrome/Application","exe":"chrome.exe","driver":"chromedriver.exe",
       "driver_dir":"ChromeDriver","driver_env":"CHROMEWEBDRIVER","browser_version":(158,0,8127,108),
       "driver_version":(158,0,8127,107),"sha":"b0e30c8a3b531dee8f5688da8dac56c8d3beef311d45ad4f304830f47dfc6ce7",
       "caps":"goog:chromeOptions","name":"chrome","vendor":"goog",
    },
    "edge":{
       "folder":"Microsoft/Edge/Application","exe":"msedge.exe","driver":"msedgedriver.exe",
       "driver_dir":"EdgeDriver","driver_env":"EDGEWEBDRIVER","browser_version":(158,0,4370,61),
       "driver_version":(158,0,4370,61),"sha":"a650903e4105d1524e5e71aa19a38879699a803e9393bb60be5a5238c5ed85bd",
       "caps":"ms:edgeOptions","name":"MicrosoftEdge","vendor":"ms",
    },
}
PUBLIC_ENV=frozenset(("systemroot","systemdrive","windir","number_of_processors","programfiles",
                      "programfiles(x86)","programw6432","commonprogramfiles","path","pathext","comspec"))
LIMIT=65536
UUID=r"[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"
DEV_PATH=re.compile(r"/devtools/browser/("+UUID+r")")
PAGE_PATH=re.compile(r"/devtools/page/([0-9a-fA-F]{32})")
SESSION=re.compile(r"(?:[0-9a-fA-F]{32}|"+UUID+r")")
LABEL=re.compile(r"[a-z][a-z0-9-]{1,59}")
HEX40=re.compile(r"[a-f0-9]{40}")


def plain(p):
    try:
        return p.is_absolute() and p.resolve(strict=True)==p and all(
            not q.is_symlink() and not getattr(q.lstat(),"st_file_attributes",0)&0x400
            for q in (p,*p.parents))
    except (OSError,RuntimeError): return False


def shape(o): return o if type(o) is dict else {}


def strict_json(buf):
    def pairs(seq):
        result=dict(seq);need(len(result)==len(seq),"duplicate-json-key");return result
    def bad(_):raise Halt("nonfinite-json")
    need(0<len(buf)<=LIMIT,"json-size")
    try:
        return json.loads(buf.decode("utf-8"),object_pairs_hook=pairs,parse_constant=bad)
    except (UnicodeError,json.JSONDecodeError,RecursionError):
        raise Halt("json-shape") from None


def git(*args):
    return subprocess.check_output(["git","--no-lazy-fetch",*args],cwd=ROOT,timeout=55,
        stderr=subprocess.DEVNULL)


def oid(x):return git("rev-parse","--verify",x).decode("ascii").strip()


def owner_event(env,event):
    pin={
      "GITHUB_ACTIONS":"true","RUNNER_OS":"Windows","RUNNER_ARCH":"X64",
      "RUNNER_ENVIRONMENT":"github-hosted","GITHUB_REPOSITORY":REPO,"GITHUB_REPOSITORY_OWNER":OWNER,
      "GITHUB_EVENT_NAME":"pull_request","GITHUB_ACTOR":OWNER,"GITHUB_TRIGGERING_ACTOR":OWNER,
      "GITHUB_RUN_ATTEMPT":"1","ImageOS":IMAGE,"ImageVersion":IMAGE_VERSION}
    need(all(env.get(k)==v for k,v in pin.items()),"host-image-or-owner-provenance")
    e=shape(event);pr=shape(e.get("pull_request"));repo=shape(e.get("repository"))
    h,b=shape(pr.get("head")),shape(pr.get("base"))
    rid=repo.get("id");sha=h.get("sha")
    def same(r):
        r=shape(r);return r.get("private") is True and r.get("full_name")==REPO and type(r.get("id")) is int and r["id"]==rid
    need(e.get("action")=="opened" and shape(e.get("sender")).get("login")==OWNER and
         shape(repo.get("owner")).get("login")==OWNER and type(rid) is int and rid>0 and same(repo) and
         shape(pr.get("user")).get("login")==OWNER and pr.get("draft") is True and
         same(h.get("repo")) and same(b.get("repo")) and h.get("ref")==BRANCH and b.get("ref")==BASE_REF and
         b.get("sha")==BASE and type(sha) is str and HEX40.fullmatch(sha) and env.get("APPROVED_HEAD")==sha,
         "first-private-draft-event-provenance")
    return sha


def verify_source():
    need(sys.platform=="win32" and Path.cwd()==ROOT,"not-hosted-worktree")
    event=Path(os.environ.get("GITHUB_EVENT_PATH",""))
    need(event.is_file() and 0<event.stat().st_size<=LIMIT,"event-file")
    head=owner_event(os.environ,strict_json(event.read_bytes()))
    need(oid("HEAD")==head and git("rev-list","--parents","-n","1",head).decode().split()==[head,BASE] and
         oid(BASE+"^{tree}")==TREE and oid(BASE+":fishing_3d")==oid("HEAD:fishing_3d")==GAME,"source-ancestry")
    rows=git("diff-tree","--no-commit-id","--name-status","--no-renames","-r","-z",BASE,head).split(b"\0")
    need(rows[-1]==b"" and len(rows)==2*len(ALLOWED)+1 and
         set(zip(rows[0:-1:2],rows[1:-1:2]))=={(b"A",x.encode()) for x in ALLOWED},"source-delta")
    for path in sorted(ALLOWED):
        local=ROOT/path
        need(plain(local) and local.is_file(),"source-worktree")
        exact=git("cat-file","blob","HEAD:"+path)
        sha=hashlib.sha1(b"blob %d\0"%len(exact)+exact,usedforsecurity=False).hexdigest()
        need(oid("HEAD:"+path)==sha and local.read_bytes().replace(b"\r\n",b"\n")==exact,"source-worktree")
    need(not (ROOT/"fishing_3d").exists(),"asset-path-should-not-be-checked-out")


def pe_digest(path):
    need(plain(path) and path.is_file() and 256<=path.stat().st_size<=256*1024*1024,"installed-source-file")
    with path.open("rb") as src:
        h=src.read(64)
        need(len(h)==64 and h[:2]==b"MZ","installed-pe")
        off,=struct.unpack_from("<I",h,60)
        need(64<=off<=1024*1024,"installed-pe")
        src.seek(off);h=src.read(26)
        need(len(h)==26 and h[:6]==b"PE\0\0\x64\x86" and h[24:26]==b"\x0b\x02","installed-pe-amd64")
        src.seek(0)
        return hashlib.file_digest(src,"sha256").hexdigest()


def driver_record(file,want):
    need(plain(file) and file.is_file() and 0<file.stat().st_size<=128,"driver-install-marker")
    raw=file.read_bytes()
    try:
        v=raw.decode("utf-16" if raw.startswith((b"\xff\xfe",b"\xfe\xff")) else "utf-8-sig").strip()
    except UnicodeError:
        raise Halt("driver-install-marker") from None
    need(v==".".join(map(str,want)),"driver-install-marker")
    return True


def provenance(api,label,env):
    p=BROWSERS[label]
    candidates={Path(v)/p["folder"]/p["exe"] for v in
                (env.get("ProgramFiles"),env.get("ProgramFiles(x86)")) if v}
    installed=[h for h in candidates if plain(h) and h.is_file()]
    need(len(installed)==1,"installed-browser-ambiguous")
    exe=installed[0]
    drive=env.get("SystemDrive","")
    need(re.fullmatch(r"[A-Za-z]:",drive),"installed-driver-system-drive")
    home=Path(drive+"\\")
    d=home/"SeleniumWebDrivers"/p["driver_dir"]
    need(Path(env.get(p["driver_env"],""))==d and plain(d) and d.is_dir(),"installed-driver-source")
    driver=d/p["driver"]
    driver_record(d/"versioninfo.txt",p["driver_version"])
    bh,dh=pe_digest(exe),pe_digest(driver)
    bv,dv=api.version(exe),api.version(driver)
    need(bh==p["sha"] and bv==(p["browser_version"],)*2 and dv==(p["driver_version"],)*2 and
         bv[0][:3]==dv[0][:3],"installed-versions-or-hash-drift")
    return exe,driver,bh,dh


def browser_args(profile):
    # Same #32 stock args; only the transport selects an OS-allocated debug port.
    return [
      "--headless","--remote-debugging-port=0","--user-data-dir="+str(profile),
      "--no-first-run","--no-default-browser-check","--disable-sync","--disable-extensions",
      "--disable-background-networking","--disable-component-update","--disable-default-apps",
      "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1",
      "--proxy-server=http://127.0.0.1:9","--proxy-bypass-list=127.0.0.1","about:blank"]


def isolate(home):
    env={k:v for k,v in os.environ.items() if k.casefold() in PUBLIC_ENV}
    for k,leaf in (("APPDATA","roaming"),("LOCALAPPDATA","local"),("HOME","home"),("TEMP","temp")):
        p=home/leaf;p.mkdir(parents=True)
        env[k]=str(p)
    env.update(TMP=env["TEMP"],USERPROFILE=env["HOME"])
    return env


def parse_port(buf):
    try:
        m=re.fullmatch(rb"([1-9][0-9]{0,4})\r?\n(/devtools/browser/[a-f0-9-]{36})(?:\r?\n)?",buf)
        need(m and int(m[1])<65536 and DEV_PATH.fullmatch(m[2].decode("ascii")),"debug-port-file-shape")
        return int(m[1]),m[2].decode("ascii")
    except UnicodeError:raise Halt("debug-port-file-shape") from None


def port_file(profile,earliest):
    need(plain(profile) and profile.is_dir(),"profile-path")
    p=profile/"DevToolsActivePort"
    if not os.path.lexists(p):return None
    need(plain(p),"debug-port-file-reparse")
    a=p.lstat()
    need(stat.S_ISREG(a.st_mode) and 0<a.st_size<=192 and earliest<=a.st_mtime_ns<=time.time_ns()+10**9,
         "debug-port-file-freshness")
    with p.open("rb") as q:
        read=q.read(193); inside=os.fstat(q.fileno())
    b=p.lstat()
    key=lambda t:(t.st_dev,t.st_ino,t.st_mtime_ns,t.st_size)
    need(inside.st_ino and key(a)==key(inside)==key(b) and plain(p) and len(read)==a.st_size,"debug-port-file-race")
    return parse_port(read),key(a)


def poll(fn,deadline,code):
    while time.monotonic()<deadline:
        v=fn()
        if v is not None and v is not False:return v
        time.sleep(.045)
    raise Halt(code)


def fraction(deadline,ceiling=8):
    remaining=deadline-time.monotonic()
    need(remaining>0,"overall-deadline")
    return min(remaining,ceiling)


@contextlib.contextmanager
def held_local(api,process,port,deadline,dual=False):
    # No HTTP bytes before this connected tuple appears on both sides under the expected PIDs.
    process.live()
    win.listener(api.tcp(),process.pid,port,dual)
    address="127.0.0.1"
    with socket.socket(socket.AF_INET,socket.SOCK_STREAM) as sock:
        sock.settimeout(fraction(deadline))
        sock.connect((address,port))
        num=sock.getsockname()
        need(sock.getpeername()==(address,port) and num[0]==address,"socket-address")
        def proved():
            process.live()
            rows=api.tcp()
            win.listener(rows,process.pid,port,dual)
            return win.established(rows,process.pid,port,os.getpid(),num[1])
        poll(proved,min(deadline,time.monotonic()+1.4),"socket-four-tuple-unproved")
        yield sock,proved


def fixed_http(api,process,port,method,path,deadline,allowed,body=None,dual=False):
    need((method,path) in allowed and type(port) is int and 0<port<65536
         and (body is None or method=="POST"),"unapproved-http")
    address="127.0.0.1"
    with held_local(api,process,port,deadline,dual) as (sock,_):
        sock.settimeout(fraction(deadline))
        conn=http.client.HTTPConnection(address,port,timeout=fraction(deadline))
        conn.auto_open=0
        conn.sock=sock
        try:
            # Plain local non-browser HTTP: no Origin, cookie, credentials, redirects or environment proxy.
            headers={"Host":address+":"+str(port),"Accept":"application/json","Connection":"close"}
            data=None
            if body is not None:
                data=json.dumps(body,separators=(",",":"),ensure_ascii=True).encode("ascii")
                need(len(data)<=2048,"http-payload")
                headers["Content-Type"]="application/json;charset=utf-8"
            conn.request(method,path,body=data,headers=headers)
            res=conn.getresponse()
            need(res.status==200 and not res.getheader("Location") and not res.getheader("Set-Cookie") and
                 (res.getheader("Content-Type") or "").split(";",1)[0].lower()=="application/json","http-boundary")
            cl=res.getheader("Content-Length")
            need(cl is None or (cl.isascii() and cl.isdecimal() and len(cl)<=5 and int(cl)<=LIMIT),"http-length")
            if res.chunked: need(cl is None,"http-length")
            # An absolute deadline is enforced even if a verified listener dribbles data.
            buf=bytearray()
            while not res.isclosed():
                sock.settimeout(fraction(deadline))
                p=res.read1(min(4096,LIMIT+1-len(buf)))
                if not p:break
                buf.extend(p)
                need(len(buf)<=LIMIT,"http-length")
            need(cl is None or len(buf)==int(cl),"http-body-truncated")
            return strict_json(buf)
        finally:
            conn.close()


def ws_exact(url,port,path):
    need(type(url) is str and url=="ws://127.0.0.1:"+str(port)+path,"debugger-websocket-url")


def named_version(value):
    if type(value) is not str:return None
    m=re.fullmatch(r"(?:Chrome|HeadlessChrome|Edg|MicrosoftEdge)/([0-9]{1,6}(?:\.[0-9]{1,6}){3})",value)
    return tuple(map(int,m[1].split("."))) if m else None


def discover(version,targets,port,path,label):
    v=shape(version)
    ws_exact(v.get("webSocketDebuggerUrl"),port,path)
    numeric=named_version(v.get("Browser"))
    pin=BROWSERS[label]["browser_version"]
    need(numeric is not None and (numeric==pin or (label=="edge" and numeric[0]==pin[0]
         and v["Browser"].startswith(("Chrome/","HeadlessChrome/")))),"debugger-browser-version")
    protocol=v.get("Protocol-Version")
    need(type(protocol) is str and re.fullmatch(r"[0-9]{1,3}\.[0-9]{1,3}",protocol),"debugger-protocol")
    need(type(targets) is list and len(targets)==1 and type(targets[0]) is dict,"blank-target-count")
    page=targets[0];id=page.get("id"); page_ws=page.get("webSocketDebuggerUrl")
    need(page.get("type")=="page" and page.get("url")=="about:blank" and type(id) is str and
         PAGE_PATH.fullmatch("/devtools/page/"+id),"not-blank-target")
    ws_exact(page_ws,port,"/devtools/page/"+id)
    return numeric,protocol


def pair_socket(rows,bpid,bport,dpid,probe_pid):
    found=False
    accepted=[r for r in rows if r[0]==win.ESTABLISHED and r[2]==bport and r[5]==bpid]
    for row in accepted:
        need(row[1]==row[3]==win.LOCAL,"driver-browser-peer-address")
        remote=row[4]
        peers=[p for p in rows if p[:5]==(win.ESTABLISHED,win.LOCAL,remote,win.LOCAL,bport)]
        need(len(peers)==1 and peers[0][5] in (dpid,probe_pid),"driver-browser-peer-competing")
        if peers[0][5]==dpid:found=True
    return found


def hello(api,label,meta,root):
    exe,driver,bsha,dsha=meta
    pin=BROWSERS[label]
    browser_dir=root/"browser";browser_dir.mkdir()
    profile=browser_dir/"profile";profile.mkdir()
    service=root/"driver";service.mkdir()
    env=isolate(browser_dir);d_env=isolate(service)
    deadline=time.monotonic()+55
    out={"label":label,"image":IMAGE_VERSION,"status":"hold","stage":"browser-launch"}
    # Version-only and exact installed fingerprints; never a path, address, UUID, capability or raw error.
    out.update(browser=".".join(map(str,pin["browser_version"])),driver=".".join(map(str,pin["driver_version"])),
               browser_sha256=bsha,driver_sha256=dsha)
    try:
        need(plain(profile) and not any(profile.iterdir()),"profile-not-fresh")
        need(not any(r[0]==win.LISTEN and r[2]==9 for r in api.tcp()),"stock-egress-sink-is-occupied")
        earliest=time.time_ns()-150_000_000
        with win.Owned(api,exe,browser_args(profile),profile,env) as browser:
            out["stage"]="profile-port"
            def born():
                browser.live(); return port_file(profile,earliest)
            expected=poll(born,min(deadline,time.monotonic()+16),"debug-port-timeout")
            (bp,guid),_=expected
            def bproof():
                browser.live()
                need(port_file(profile,earliest)==expected,"profile-endpoint-changed")
                return win.listener(api.tcp(),browser.pid,bp,False)
            bproof()
            get={("GET","/json/version"),("GET","/json/list")}
            out["stage"]="browser-discovery"
            metadata=fixed_http(api,browser,bp,"GET","/json/version",deadline,get)
            targets=fixed_http(api,browser,bp,"GET","/json/list",deadline,get)
            discovered,protocol=discover(metadata,targets,bp,guid,label)
            out["stage"]="official-driver-launch"
            # Empty independent service. Never give the driver browser binary/launch/security flags.
            with win.Owned(api,driver,["--port=0","--silent"],service,d_env) as drv:
                def dport():
                    drv.live();return win.listener(api.tcp(),drv.pid,dual=True)
                dp=poll(dport,min(deadline,time.monotonic()+12),"driver-port-timeout")
                allowed={("GET","/status"),("POST","/session")}
                out["stage"]="driver-status"
                ready=fixed_http(api,drv,dp,"GET","/status",deadline,allowed,dual=True)
                need(shape(shape(ready).get("value")).get("ready") is True,"official-driver-not-ready")
                # Legacy two processes but both listeners pinned. The driver itself opens its
                # own WS; only the probe's sockets can be four-tuple checked before bytes.
                with held_local(api,browser,bp,deadline) as (_,held):
                    out["stage"]="official-driver-attach"
                    bproof();need(held(),"held-browser-peer-lost")
                    attached=fixed_http(api,drv,dp,"POST","/session",deadline,allowed,
                      {"capabilities":{"alwaysMatch":{"browserName":pin["name"],"acceptInsecureCerts":False,
                           pin["caps"]:{"debuggerAddress":"127.0.0.1:"+str(bp)}},"firstMatch":[{}]}},dual=True)
                    bproof();need(held(),"held-browser-peer-lost")
                    v=shape(shape(attached).get("value"))
                    sid=v.get("sessionId");caps=shape(v.get("capabilities"))
                    need(type(sid) is str and SESSION.fullmatch(sid),"driver-session-shape")
                    session="/session/"+sid
                    cmd=session+"/"+pin["vendor"]+"/cdp/execute"
                    allowed={("POST",cmd),("DELETE",session),("GET",session+"/url")}
                    try:
                        need(caps.get("browserVersion")==out["browser"] and
                             str(caps.get("browserName","")).casefold()==pin["name"].casefold(),
                             "official-driver-capability-mismatch")
                        def related():
                            bproof();drv.live()
                            need(held(),"held-browser-peer-lost")
                            return pair_socket(api.tcp(),browser.pid,bp,drv.pid,os.getpid())
                        poll(related,min(deadline,time.monotonic()+2),"driver-browser-peer-not-proven")
                        out["stage"]="official-browser-getversion"
                        current=fixed_http(api,drv,dp,"GET",session+"/url",deadline,allowed,dual=True)
                        need(shape(current).get("value")=="about:blank","driver-target-not-blank")
                        x=fixed_http(api,drv,dp,"POST",cmd,deadline,allowed,
                                     {"cmd":"Browser.getVersion","params":{}},dual=True)
                        info=shape(shape(x).get("value"))
                        need(named_version(info.get("product"))==discovered and info.get("protocolVersion")==protocol
                             and type(info.get("revision")) is str and bool(info["revision"]),"browser-cdp-version-unproven")
                        need(related(),"driver-browser-peer-not-proven")
                    finally:
                        # Release this exact session only. Jobs terminate their owned process trees regardless.
                        if time.monotonic()<deadline:
                            with contextlib.suppress(Halt,OSError,http.client.HTTPException):
                                fixed_http(api,drv,dp,"DELETE",session,deadline,allowed,dual=True)
            out["stage"]="owned-process-cleanup"
        out.update(status="passed",stage="asset-free-attach-handshake",render="not-run")
    except (Halt,OSError,http.client.HTTPException) as e:
        code=str(e) if isinstance(e,Halt) else "bounded-io-failure"
        out["reason"]=code if LABEL.fullmatch(code) else "unexpected-probe-failure"
    return out


def main():
    verify_source()
    load_native()
    api=win.Host()
    env=os.environ
    temp=Path(env["RUNNER_TEMP"]).absolute()
    need(plain(temp) and temp.is_dir(),"runner-temp")
    with tempfile.TemporaryDirectory(prefix="sanbit-stock-driver-attach-",dir=temp) as d:
        home=Path(d)
        reports=[]
        for label in ("chrome","edge"):
            try:
                meta=provenance(api,label,env)
                owned=home/label;owned.mkdir()
                report=hello(api,label,meta,owned)
            except (Halt,OSError,http.client.HTTPException) as e:
                code=str(e) if isinstance(e,Halt) else "bounded-io-failure"
                report={"label":label,"status":"hold","stage":"installed-image-provenance",
                        "reason":code if LABEL.fullmatch(code) else "windowed-probe-failure"}
            reports.append(report["status"])
            print("WINDOWS_ASSET_FREE_DRIVER_ATTACH",json.dumps(report,sort_keys=True),flush=True)
        return 0 if reports==["passed","passed"] else 1


if __name__=="__main__":
    try: raise SystemExit(main())
    except Exception as e:
        why=str(e) if isinstance(e,Halt) else "unproven-local-platform"
        print("WINDOWS_ASSET_FREE_DRIVER_HOLD",why if LABEL.fullmatch(why) else "unproven-local-platform",flush=True)
        raise SystemExit(1)
