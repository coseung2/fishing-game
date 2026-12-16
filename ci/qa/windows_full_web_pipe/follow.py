"""One successor-only, owner-opened original Web gate with Win32 HANDLE CDP."""
from __future__ import annotations

import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[2]
BASE="b71fd4eb877d1d599785a6d98ed44c764c9054f1"
BASE_TREE="ef92a9f2a12c77c497130df33cd6f66119c8584a"
BASE_REF="qa/windows-full-web-20261216"
BRANCH="qa/windows-full-web-native-pipe-20261216"
ORIGINAL_GATE="ci/qa/windows_full_web/gate.py"
OLD_GATE_BLOB="da44d976fe23d590e9d3338583d7a4d5e98fbc64"
PROBE="ci/qa/windows_full_web/probe.mjs"
EXPECTED={
    ("M",PROBE),
    ("A",".github/workflows/qa-windows-full-web-native-pipe-20261216.yml"),
    *{("A","ci/qa/windows_full_web_pipe/"+name) for name in
      ("win_pipe_bridge.py","follow.py","test_pipe_bridge.py","README.md")},
}
UNCHANGED={
    ORIGINAL_GATE:OLD_GATE_BLOB,
    "ci/qa/windows_full_web/FullWebObserver.gd":"0a65c222fdd883578233e2e96f6090079ac638cf",
    "ci/qa/windows_full_web/probe.test.mjs":"c904c4c26717241abe1e0a2f652503bd5b61bb21",
    "ci/release/pck_inventory.py":"59fe3fd5bd5d8719907e6c3e75b469de726094e5",
}


def need(ok,why):
    if not ok:
        raise RuntimeError(why)


def git(*args):
    return subprocess.check_output(["git","--no-lazy-fetch",*args],cwd=ROOT,timeout=120)


def oid(spec):
    return git("rev-parse","--verify",spec).decode("ascii").strip()


def checked(path,want):
    work=ROOT/path
    real=work.is_file() and all(not p.is_symlink() and not getattr(p.lstat(),"st_file_attributes",0)&0x400
                                for p in (work,*work.parents)) and work.resolve()==work
    need(real,"Missing or substituted QA file "+path)
    blob=git("cat-file","blob",want)
    fingerprint=hashlib.sha1(b"blob %d\0"%len(blob)+blob,usedforsecurity=False).hexdigest()
    need(fingerprint==want and work.read_bytes().replace(b"\r\n",b"\n")==blob,"Dirty QA file "+path)


def inherit():
    # Verify the historical gate before loading it. It owns all asset/renderer invariants.
    need(oid("HEAD:"+ORIGINAL_GATE)==OLD_GATE_BLOB,"Wrong historical gate")
    checked(ORIGINAL_GATE,OLD_GATE_BLOB)
    spec=importlib.util.spec_from_file_location("_frozen_windows_full_web",ROOT/ORIGINAL_GATE)
    gate=importlib.util.module_from_spec(spec)
    sys.modules[spec.name]=gate
    spec.loader.exec_module(gate)
    gate.BASE,gate.BASE_TREE,gate.BASE_REF,gate.BRANCH=BASE,BASE_TREE,BASE_REF,BRANCH
    return gate


def verify(gate):
    approved=gate.hosted_scope()
    head=oid("HEAD")
    need(approved==head and git("rev-list","--parents","-n","1",head).decode().split()==[head,BASE]
         and oid(BASE+"^{tree}")==BASE_TREE,"Not the exact direct #30 transport successor")
    need(oid("HEAD:fishing_3d")==oid(BASE+":fishing_3d")==gate.GAME
         and oid("HEAD:.gitattributes")==oid(BASE+":.gitattributes")==gate.ATTR,
         "Game or LFS attributes changed")
    d=git("diff-tree","--no-commit-id","--name-status","--no-renames","-r","-z",BASE,head).split(b"\0")
    need(d[-1]==b"" and len(d)==2*len(EXPECTED)+1 and
         {(d[i].decode(),d[i+1].decode()) for i in range(0,len(d)-1,2)}==EXPECTED,
         "Unexpected change outside the reviewed QA transport scope")
    for _,path in EXPECTED:
        checked(path,oid("HEAD:"+path))
    for p,h in UNCHANGED.items():
        need(oid("HEAD:"+p)==h,"Changed historical QA dependency")
        checked(p,h)
    print("WINDOWS_NATIVE_PIPE_SOURCE",json.dumps({"head":head,"parent":BASE,"game":gate.GAME}),flush=True)


def main():
    need(sys.platform=="win32","Hosted Windows only")
    gate=inherit()
    verify(gate)
    temp=Path(os.environ["RUNNER_TEMP"]).resolve(strict=True)
    bridge=HERE/"win_pipe_bridge.py"
    with tempfile.TemporaryDirectory(prefix="sanbit-original-web-native-pipe-",dir=temp) as root:
        work=Path(root)
        profile=work/"isolate"
        env=gate.isolated_env(profile)
        env.update(SANBIT_PRIVATE_PIPE_WORK=str(work),SANBIT_PRIVATE_PIPE_TEMP=str(temp))
        exe=str(Path(sys.executable).resolve(strict=True))
        check=subprocess.run([exe,"-IB",str(bridge),"--selftest"],cwd=work,env=env,timeout=24,
              stdout=subprocess.PIPE,stderr=subprocess.STDOUT,encoding="utf-8",errors="replace")
        expected="WINDOWS_NATIVE_PIPE_SELFTEST fragmented_utf8_nul=2 sentinel_denied=1 process_closed=1"
        need(check.returncode==0 and check.stdout.strip()==expected,"Native Windows HANDLE inheritance self-test failed")
        print(expected,flush=True)
        engine=gate.official_engine(work,profile)
        project=gate.copy_original(work)
        parser=gate.load_parser(ROOT/gate.PCK_PARSER)
        stock,observed=gate.build_pair(engine,env,work,project,parser)
        node=shutil.which("node")
        need(node is not None,"Installed Node.js missing")
        statuses=[]
        for label in ("chrome","edge"):
            try:
                browser=gate.browser_path(label)
                print("WINDOWS_FULL_WEB_BROWSER_BINARY",label,gate.digest(browser),browser.stat().st_size,flush=True)
                out=work/f"{label}-profiles"
                out.mkdir()
                run=subprocess.run([node,str(ROOT/PROBE),label,str(browser),str(stock),str(observed),str(out),
                                    exe,str(bridge),str(temp)],cwd=work,env=env,timeout=425)
                statuses.append(run.returncode==0)
            except (RuntimeError,OSError,subprocess.TimeoutExpired) as e:
                print("WINDOWS_FULL_WEB_PLATFORM_BLOCKED",label,type(e).__name__,flush=True)
                statuses.append(False)
        return 0 if statuses==[True,True] else 1


if __name__=="__main__":
    try:
        raise SystemExit(main())
    except (RuntimeError,OSError,subprocess.TimeoutExpired,subprocess.CalledProcessError) as e:
        print("WINDOWS_NATIVE_PIPE_BUILD_BLOCKED",str(e)[:400].replace("::",": :"),flush=True)
        raise SystemExit(1)
