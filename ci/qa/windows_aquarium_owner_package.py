#!/usr/bin/env python3
"""Fresh private Windows owner build, real c41 replay, then verified byte-bound ZIP."""
from __future__ import annotations

import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import stat
import struct
import subprocess
import sys
import tempfile
import zipfile

HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
REPO="coseung2/fishing-game"
OWNER="coseung2"
BASE_REF="qa/aquarium-windows-owner-20261216"
BRANCH="qa/aquarium-windows-owner-package-final-20261216"
PROVEN="c41fa3ecd9ebd761db873f991c7e0851a29c7103"
PROVEN_TREE="2164d438de0f5226dcbdcb818ef5bc5cae229be6"
GAME_TREE="23017913858fe627d09884bd71cfd4f8c691c696"
SHIPPED="6992d7fcb0159a3ac63035e4422350120cc5d6df"
SHIPPED_GAME="ffe7c202e1466c0008b71d9b47f93b33f6a4cd88"
ATTRS="051fd9ed08cab4f4fa5a9b5c4f38addae84f4f45"
CHAIN=(PROVEN,
       "d0d67ca6a13a7582b2e6a10173c7777b3f433d0e",
       "b229c947c5eabbde79085ed1dfde939f133003fd",
       "7884b6c6ba92ed1b6d07ba326bef0f53cee183d2",
       "ccc631f3152d206878b500323ba4060bdc7074c0",
       "85079964c6deafc8bdda5f264f06efb573207715",
       "9c64043859aeae03afbd1d92626fae566f6c5a3d",SHIPPED)
GATE="ci/qa/windows_aquarium_gate.py"
GATE_BLOB="0771593b3fb958128e50fab3e69fa1ac01e2c5b2"
README="ci/qa/windows_aquarium_owner_README-ko.txt"
INTAKE="ci/qa/verify_windows_aquarium_owner_package.py"
OBSERVATION="ci/qa/windows_aquarium_owner_observation.py"
WORKFLOW=".github/workflows/qa-aquarium-windows-owner-package-final-20261216.yml"
PACKAGE_PATHS={
    WORKFLOW:"1b21989215eb013a70d8dda099dfb8b5ac3dd76c",
    OBSERVATION:"263ee7d198680f3b6f9eee078bf3a771ffb1c970",
    README:"ed43393f96e14aa64b5ddad621087f87f3b46e4c",
    INTAKE:"0c10fc26ed31a573927abd6e4d882bafd4e58060",
    "ci/qa/windows_aquarium_owner_package.py":None,
}
OLDER={
    GATE:GATE_BLOB,
    "ci/qa/windows_aquarium_replay.py":"d8e691375e17c319be9e3cc3ac85ce4a0b0a0f5d",
    ".github/workflows/qa-aquarium-windows-owner-20261216.yml":"731616543cee2c5b11de177db1cd1325326cace2",
}
HEX40=re.compile(r"[a-f0-9]{40}")
RUN_ID=re.compile(r"[1-9][0-9]{0,19}")


def need(ok,why):
    if not ok:
        raise ValueError(why)


def git(*parts):
    return subprocess.check_output(["git","--no-lazy-fetch",*parts],cwd=ROOT,timeout=120)


def oid(reference):
    return git("rev-parse","--verify",reference).decode("ascii").strip()


def exact_work_blob(path,digest=None):
    entry=git("ls-tree","HEAD","--",path).decode("utf-8").split()
    need(len(entry)==4 and entry[0]=="100644" and entry[1]=="blob" and entry[3]==path
         and (digest is None or entry[2]==digest),"Unapproved checkout path or blob "+path)
    local=ROOT/path
    info=local.lstat()
    need(stat.S_ISREG(info.st_mode) and not (getattr(info,"st_file_attributes",0)&0x400)
         and local.resolve()==local,"Unexpected local path or reparse point "+path)
    raw=git("cat-file","blob","HEAD:"+path)
    thought=hashlib.sha1(b"blob %d\0"%len(raw)+raw,usedforsecurity=False).hexdigest()
    actual=local.read_bytes()
    need(thought==entry[2] and (actual==raw or actual.replace(b"\r\n",b"\n")==raw),
         "Exact committed and checkout bytes disagree "+path)
    return raw


def pinned(path,digest,name):
    exact_work_blob(path,digest)
    spec=importlib.util.spec_from_file_location(name,ROOT/path)
    module=importlib.util.module_from_spec(spec)
    sys.modules[name]=module
    spec.loader.exec_module(module)
    return module


def hosted_owner_scope():
    env=os.environ
    required={"GITHUB_ACTIONS":"true","RUNNER_OS":"Windows","RUNNER_ARCH":"X64",
              "RUNNER_ENVIRONMENT":"github-hosted","GITHUB_REPOSITORY":REPO,"GITHUB_REPOSITORY_OWNER":OWNER,
              "GITHUB_EVENT_NAME":"pull_request","GITHUB_ACTOR":OWNER,"GITHUB_TRIGGERING_ACTOR":OWNER,
              "GITHUB_RUN_ATTEMPT":"1"}
    need(sys.platform=="win32" and struct.calcsize("P")==8 and Path.cwd()==ROOT
         and all(env.get(k)==v for k,v in required.items()) and RUN_ID.fullmatch(env.get("GITHUB_RUN_ID","")),
         "First owner-authorized private hosted Windows run only")
    event=json.loads(Path(env["GITHUB_EVENT_PATH"]).read_text(encoding="utf-8"))
    pr=event.get("pull_request",{})
    owner=event.get("repository",{})
    head,base=pr.get("head",{}),pr.get("base",{})
    need(event.get("action")=="opened" and event.get("sender",{}).get("login")==OWNER
         and owner.get("private") is True and owner.get("full_name")==REPO
         and owner.get("owner",{}).get("login")==OWNER and pr.get("user",{}).get("login")==OWNER
         and pr.get("draft") is True and
         all(x.get("repo",{}).get("full_name")==REPO and x["repo"].get("private") is True for x in (head,base))
         and head.get("ref")==BRANCH and base.get("ref")==BASE_REF and base.get("sha")==PROVEN
         and type(head.get("sha")) is str and HEX40.fullmatch(head["sha"]),
         "Only the direct same-private-repository draft opened by the owner is allowed")
    tmp=Path(env["RUNNER_TEMP"]).absolute()
    need(tmp.is_dir() and tmp.resolve()==tmp and not (getattr(tmp.lstat(),"st_file_attributes",0)&0x400),
         "Fresh runner-owned temporary directory required")
    return tmp,head["sha"],env["GITHUB_RUN_ID"]


def source(event_head):
    head=oid("HEAD")
    need(head==event_head and oid(PROVEN+"^{tree}")==PROVEN_TREE
         and oid("HEAD:fishing_3d")==oid(PROVEN+":fishing_3d")==GAME_TREE
         and oid("HEAD:.gitattributes")==oid(SHIPPED+":.gitattributes")==ATTRS
         and oid(SHIPPED+":fishing_3d")==SHIPPED_GAME,
         "Wrong approved QA revision, prior media provenance or game tree")
    for path,want in (PACKAGE_PATHS|OLDER).items():
        exact_work_blob(path,want)
    gate=pinned(GATE,GATE_BLOB,"_reviewed_c41_aquarium")
    release=gate.pinned_tool("ci/release/windows_release.py","_original_verified_windows_release")
    for check_base,check_parent in zip((head,*CHAIN),CHAIN):
        need(release.exact_parents(check_base)==[check_parent],"Historical media ancestry is incomplete")
    need(release.clean_delta(PROVEN,head)=={("A",p) for p in PACKAGE_PATHS},
         "A package review must add only the exact five approved packaging paths")
    for name,want in gate.INHERITED.items():
        exact_work_blob(name,want)
    intake=pinned(INTAKE,PACKAGE_PATHS[INTAKE],"_independent_owner_intake")
    need(intake.APPROVED_HEAD==PROVEN and intake.GAME_TREE==GAME_TREE and intake.EXE==release.EXE_NAME
         and intake.PCK==release.PCK_NAME and intake.ENGINE==release.OFFICIAL,
         "The reviewed owner intake and inherited Windows evidence contract disagree")
    snapshot=json.loads(exact_work_blob("ci/release/native-snapshot.json",gate.INHERITED["ci/release/native-snapshot.json"]))
    observation=pinned(OBSERVATION,PACKAGE_PATHS[OBSERVATION],"_private_neutral_owner_observation")
    return release,gate,intake,observation,snapshot,head


def receipt(intake,head,run_id,lfs,media,played,attempts):
    a=played["aquarium"]
    before,after,wood=(a[k] for k in ("placed","reopened_exact_layout","reopened_visible_prop"))
    build={
        "format":intake.FORMAT,"repository":REPO,"delivery":"private-owner","package_commit":head,
        "approved_game_commit":PROVEN,"project_tree":GAME_TREE,"approved_qa_run":"49736594829",
        "approved_qa_job":"153215058611","engine":played["engine"],"run_id":run_id,"run_attempt":1,
        "source":{"authored":media["authored_binary_sources"],"lfs_count":len(lfs),
             "lfs_bytes":sum(row[1] for row in lfs.values()),"omissions":media["authored_binary_omissions"],
             "pck_entries":media["entries"],"remaps":media["resolved_import_refs"],
             "lfs_index_sha256":hashlib.sha256(json.dumps(lfs,sort_keys=True,separators=(",",":")).encode()).hexdigest()},
        "members":{intake.EXE:played["exe_sha256"],intake.PCK:played["pck_sha256"]},
        "runtime":{"viewport":played["viewport"],"input":played["input"],"renderer":played["renderer"],
            "audio_driver":played["audio_driver"],"attempts":attempts,"stages":played["stages"],"aquarium_checks":sorted(a),
            "processes":played["processes"],"catch_sha256":played["saved_file_sha256"],
            "reopened_catch_sha256":played["restored_file_sha256"],
            "reopened_fish_motion_samples":played["restored_tank_motion_samples"],
            "layout":before["row"],"layout_sha256":before["sha256"],"reopened_layout_sha256":after["sha256"],
            "reopened_prop_pixels":wood["new_warm_prop_pixels"],"empty_prop_control_pixels":wood["empty_slot_warm_pixels"],
            "physical_audio_verified":played["physical_audio_verified"],"target_pc_performance_verified":False,"multiwindow_verified":False},
    }
    intake.check_build(build,head,run_id,played["pck_sha256"])
    return build


def pack_exact(out,ready,release,intake,build):
    notice_shas=release.NOTICE_SHA256
    need(intake.READED==dict(notice_shas,**{"README-ko.txt":intake.READED["README-ko.txt"]}),
         "Reviewed inherited notices differ from the independent intake contract")
    payload=build["members"]
    need({p.name for p in out.iterdir()}==set(payload),"Fresh export has more than the authentic EXE and PCK")
    for path,want in payload.items():
        need(intake.file_hash(intake.no_links(out/path))==want,"Game bytes changed after physical native proof")
    for name,want in notice_shas.items():
        ref="ci/release/outer/"+name
        raw=exact_work_blob(ref)
        need(hashlib.sha256(raw).hexdigest()==want,"Pinned distribution notice changed")
        dst=out/name
        dst.parent.mkdir(parents=True,exist_ok=True)
        dst.write_bytes(raw)
    guide=exact_work_blob(README,PACKAGE_PATHS[README])
    need(hashlib.sha256(guide).hexdigest()==intake.READED["README-ko.txt"],"Wrong package README")
    (out/"README-ko.txt").write_bytes(guide)
    (out/"BUILD.json").write_text(json.dumps(build,indent=2,sort_keys=True)+"\n",encoding="utf-8",newline="\n")
    lines="".join(f"{intake.file_hash(intake.no_links(out/n))}  {n}\n"
                  for n in sorted(set(intake.FILE_LIMITS)-{"SHA256SUMS.txt"}))
    (out/"SHA256SUMS.txt").write_bytes(lines.encode("ascii"))
    current=list(out.rglob("*"))
    need({p.relative_to(out).as_posix() for p in current if p.is_file()}==set(intake.FILE_LIMITS)
         and all(not p.is_symlink() and p.resolve()==p and (p==out/"notices" or p.is_file()) for p in current),
         "No extra file, raw QA material or link may ship")
    ready.mkdir()
    target=ready/intake.NAME
    with zipfile.ZipFile(target,"x",compression=zipfile.ZIP_DEFLATED,compresslevel=1,allowZip64=False) as z:
        for name in sorted(intake.FILE_LIMITS):
            item=zipfile.ZipInfo(name)
            item.create_system=3
            item.external_attr=0o100644<<16
            item.compress_type=zipfile.ZIP_DEFLATED
            with (out/name).open("rb") as src,z.open(item,"w") as dst:
                shutil.copyfileobj(src,dst,length=1024*1024)
    sha=intake.file_hash(target)
    (ready/intake.SIDECAR).write_bytes(intake.sidecar_content(sha))
    verified=intake.verify_payload(ready,zip_sha=sha,head=build["package_commit"],
                                  run_id=build["run_id"],pck_sha=payload[intake.PCK])
    for name,want in payload.items():
        need(intake.file_hash(intake.no_links(out/name))==want,"Game payload mutated while sealing")
    return verified


def play_with_neutral_preflight(release,gate,observation,out,work):
    runner=work/"stock-c41-owner-launcher"
    runner.mkdir()
    alias=runner/"windows_aquarium_replay.py"
    alias.write_bytes(exact_work_blob(OBSERVATION,PACKAGE_PATHS[OBSERVATION]))
    previous=gate.HERE
    need(previous==HERE and gate.ROOT==ROOT,"Unexpected inherited replay launcher root")
    # Same read-only source gates, original scoring, hashes and proven single
    # startup-only capability fallback. HERE only chooses this new child entry.
    gate.HERE=runner
    try:
        played,attempts=gate.play_exact(release,out,work)
    finally:
        gate.HERE=previous
    proof=observation.neutral_host(played["aquarium"]["initial_play_warmup"])
    need(proof["eligible"] is True and played.get("owner_neutral_host")==proof,
         "The exact fresh release lacks eligible original neutral-host receipts")
    need(observation.walk_receipt(played.get("owner_walk_qpc")),
         "The exact fresh release lacks one original bounded physical W receipt")
    return played,attempts


def main():
    runner,event_head,run_id=hosted_owner_scope()
    release,gate,intake,observation,snapshot,head=source(event_head)
    final=runner/"sanbit-aquarium-owner-delivery"
    need(not final.exists() and not final.is_symlink(),"Do not overwrite an earlier owner output")
    release.BASE=SHIPPED
    with tempfile.TemporaryDirectory(prefix="sanbit-aquarium-native-owner-",dir=runner) as tmp:
        work=Path(tmp)
        lfs,authored=release.copy_verified(work)
        editor,profile=release.install(work)
        project=work/"fishing_3d"
        out=work/"game"
        out.mkdir()
        release.godot_gate(editor,profile,project,snapshot,out)
        gate.headless_aquarium(release,editor,profile,project)
        media=release.media_inventory(out/release.PCK_NAME,authored)
        gate.added_media_inventory(out/release.PCK_NAME)
        played,attempts=play_with_neutral_preflight(release,gate,observation,out,work)
        build=receipt(intake,head,run_id,lfs,media,played,attempts)
        ready=work/"sealed-owner-candidate"
        verified=pack_exact(out,ready,release,intake,build)
        need(not final.exists() and not final.is_symlink(),"An earlier owner output already exists")
        ready.rename(final)
    print("AQUARIUM_WINDOWS_OWNER_RELEASE_READY",json.dumps(verified,sort_keys=True,separators=(",",":")),flush=True)


if __name__=="__main__":
    try:
        main()
    except (ValueError,OSError,KeyError,TypeError,subprocess.SubprocessError,zipfile.BadZipFile) as error:
        print("Aquarium private owner package refused:",str(error).replace("::",": :")[:950],file=sys.stderr,flush=True)
        sys.exit(1)
