#!/usr/bin/env python3
"""Ephemeral same-repo hosted Windows QA. Never archives or uploads anything."""
from __future__ import annotations

import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
REPO = "coseung2/fishing-game"
BRANCH = "qa/aquarium-windows-owner-20261216"
TARGET_REF = "feature/aquarium-explore-and-decor-20261216"
AQUARIUM = "85079964c6deafc8bdda5f264f06efb573207715"
PRESENTATION = "9c64043859aeae03afbd1d92626fae566f6c5a3d"
SHIPPED = "6992d7fcb0159a3ac63035e4422350120cc5d6df"
SHIPPED_GAME = "ffe7c202e1466c0008b71d9b47f93b33f6a4cd88"
ATTRS = "051fd9ed08cab4f4fa5a9b5c4f38addae84f4f45"
PREVIOUS_QA = "d0d67ca6a13a7582b2e6a10173c7777b3f433d0e"
FIRST_PLAY_BASE = "b229c947c5eabbde79085ed1dfde939f133003fd"
ARROW_BASE = "7884b6c6ba92ed1b6d07ba326bef0f53cee183d2"
AFTER_R_BASE = "ccc631f3152d206878b500323ba4060bdc7074c0"
PREVIOUS_TREE = "eecb075bfd7f018f11f97e27fde67826fde3e46d"
UNCHANGED_GAME = "23017913858fe627d09884bd71cfd4f8c691c696"
FROZEN_REPLAY = "d8e691375e17c319be9e3cc3ac85ce4a0b0a0f5d"
WORKFLOW = ".github/workflows/qa-aquarium-windows-owner-20261216.yml"
DEPTH8_WORKFLOW = "731616543cee2c5b11de177db1cd1325326cace2"
INHERITED = {
    "ci/release/windows_release.py": "74f476dc074201f510256a9e6f8ff0dd5201e010",
    "ci/release/native-snapshot.json": "e6f65cb4684bb61850dd3a968bcd13c37e81c6dc",
    "ci/release/windows-preset.cfg": "86b03ec8f367297aeb9f34b5434994d1c50baa2d",
    "ci/release/pck_inventory.py": "59fe3fd5bd5d8719907e6c3e75b469de726094e5",
    "ci/qa/windows_play_replay.py": "079a30ee8ec24dc8b183bd395609de3afada12d1",
}
# Audited two-order merge: #22 exact 6ee76645 / #25 exact 7645a3a8.
GAME_DELTA = {
    "fishing_3d/Lake.gd": ("M","fe6406efe425b4d909354a3d604fb5101317b066"),
    "fishing_3d/Specimen.gd": ("M","fda6fdbb4b1b56f05fbab41a19ffe112c8077975"),
    "fishing_3d/tests/SpecimenTrial.gd": ("M","486f1a865e02da4681975e252f440b1164908cc0"),
    "fishing_3d/tests/AudioToggleTrial.gd": ("A","dfc60761c5474af0a6d1cd508ffec1069693443b"),
    "fishing_3d/tests/AudioToggleTrial.gd.uid": ("A","76bb6072e79fb8ecfd278895dc2836a1a882a46f"),
}
NEW_QA = frozenset({
    WORKFLOW,
    "ci/qa/windows_aquarium_gate.py","ci/qa/windows_aquarium_replay.py",
})
AQ_GATES = frozenset({
    "keyboard_forward","keyboard_lateral","mouse_drag","reset","tank_escape_pause",
    "editor_open","placed","editor_escape_stays_tank","reopened_exact_layout","reopened_visible_prop",
    "initial_play_warmup",
})
REQUIRED_PACKED = frozenset({
    "res://assets/AquariumPresentation.gdc","res://assets/AquariumDecorMeshes.gdc",
    "res://scripts/aquarium/AquariumDecor.gdc","res://scripts/aquarium/AquariumDecorJournal.gdc",
    "res://scripts/aquarium/AquariumNavigator.gdc",
})


def stop(why):
    raise ValueError(why)


def need(ok, why):
    if not ok:
        stop(why)


def blob(path, wanted):
    source=(ROOT/path).read_bytes().replace(b"\r\n",b"\n")
    value=hashlib.sha1(b"blob %d\0"%len(source)+source,usedforsecurity=False).hexdigest()
    need(value==wanted,"Independent #21 QA asset changed: "+path)
    return source


def pinned_tool(path, module):
    blob(path, INHERITED[path])
    spec=importlib.util.spec_from_file_location(module,ROOT/path)
    code=importlib.util.module_from_spec(spec)
    sys.modules[spec.name]=code
    spec.loader.exec_module(code)
    return code


def scope():
    need(sys.platform=="win32" and struct.calcsize("P")==8 and Path.cwd()==ROOT
         and os.getenv("GITHUB_ACTIONS")=="true" and os.getenv("RUNNER_OS")=="Windows"
         and os.getenv("RUNNER_ARCH")=="X64" and os.getenv("RUNNER_ENVIRONMENT")=="github-hosted"
         and os.getenv("GITHUB_REPOSITORY")==REPO and os.getenv("GITHUB_EVENT_NAME")=="pull_request",
         "Only the approved isolated same-private-repo hosted Windows x64 run is allowed")
    event=json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text(encoding="utf-8"))
    owner=event.get("repository",{})
    pr=event.get("pull_request",{})
    head,base=pr.get("head",{}),pr.get("base",{})
    need(owner.get("private") is True and owner.get("full_name")==REPO
         and pr.get("draft") is True and head.get("repo",{}).get("full_name")==REPO
         and head.get("repo",{}).get("private") is True and base.get("repo",{}).get("full_name")==REPO
         and head.get("ref")==BRANCH and base.get("ref")==TARGET_REF and base.get("sha")==AQUARIUM,
         "Only an explicitly reviewed private draft directly above frozen #26 is allowed")
    root=Path(os.environ["RUNNER_TEMP"]).resolve()
    need(root.is_dir(),"Isolated runner scratch is unavailable")
    return root,head.get("sha")


def source(release, event_head):
    head=release.oid("HEAD")
    need(head==event_head and release.exact_parents(head)==[PREVIOUS_QA]
         and release.oid(PREVIOUS_QA+"^{tree}")==PREVIOUS_TREE
         and release.oid("HEAD:fishing_3d")==UNCHANGED_GAME
         and release.exact_parents(PREVIOUS_QA)==[FIRST_PLAY_BASE]
         and release.exact_parents(FIRST_PLAY_BASE)==[ARROW_BASE]
         and release.exact_parents(ARROW_BASE)==[AFTER_R_BASE]
         and release.exact_parents(AFTER_R_BASE)==[AQUARIUM]
         and release.exact_parents(AQUARIUM)==[PRESENTATION]
         and release.exact_parents(PRESENTATION)==[SHIPPED]
         and release.oid(SHIPPED+":fishing_3d")==SHIPPED_GAME
         and release.oid("HEAD:.gitattributes")==ATTRS
         and release.oid(SHIPPED+":.gitattributes")==ATTRS,
         "Wrong, stale, shallow or unrelated project ancestry")
    forward={("M",path) for path in NEW_QA}
    need(release.clean_delta(PREVIOUS_QA,head)==forward,"Only the scoped physical decor-arrow QA and required checkout depth may change")
    approved={("A",p) for p in NEW_QA}|{(change,p) for p,(change,_) in GAME_DELTA.items()}
    need(release.clean_delta(AQUARIUM,head)==approved,
         "Unapproved change, media, shop, wallet, native-lock or attachment in successor checkout")
    for path,(_,expected) in GAME_DELTA.items():
        need(release.oid("HEAD:"+path)==expected,"Unexpected exact gameplay overlay: "+path)
    need(release.oid("HEAD:ci/qa/windows_aquarium_replay.py")==FROZEN_REPLAY,
         "The reviewed successor physical replay bytes changed")
    need(release.oid("HEAD:"+WORKFLOW)==DEPTH8_WORKFLOW, "The independently approved depth-only workflow changed")
    for path,wanted in INHERITED.items():
        need(release.oid("HEAD:"+path)==wanted,"Unapproved pinned QA Git blob: "+path)
        blob(path,wanted)
    for path in sorted(NEW_QA|set(GAME_DELTA)):
        info=release.git("ls-tree","HEAD","--",path).decode("utf-8").split()
        need(len(info)==4 and info[0]=="100644" and info[1]=="blob" and info[3]==path,
             "A successor source or QA path is not a regular approved blob")
        raw=release.checked_blob(path,"HEAD:"+path)
        work=(ROOT/path).read_bytes()
        need(work==raw or work.replace(b"\r\n",b"\n")==raw,
             "Successor source/tool has dirty worktree data: "+path)
    print("AQUARIUM_WINDOWS_EXACT_SOURCE",head,release.oid("HEAD:fishing_3d"),flush=True)
    return head


def headless_aquarium(release, engine, profile, project):
    env=release.isolated_environment(profile)
    tests={
        "AudioToggleTrial":"Audio toggle: 39 checks, 0 failures",
        "AquariumNavigatorTrial":"Aquarium navigator: 57 checks, 0 failures",
        "AquariumDecorTrial":"AQUARIUM_DECOR_TRIAL local: 105 checks, 0 failures",
        "AquariumFeatureTrial":"AQUARIUM_FEATURE_TRIAL 231 checks / 0 failures",
    }
    for test,marker in tests.items():
        result=subprocess.run([engine,"--headless","--audio-driver","Dummy","--path",project,
                               "--script",f"tests/{test}.gd"],env=env,cwd=project,timeout=240,
                              stdout=subprocess.PIPE,stderr=subprocess.STDOUT,encoding="utf-8",errors="replace")
        logs=re.sub(r"\x1b\[[\d;]*m","",result.stdout)
        lines=logs.splitlines()
        if result.returncode or "ERROR:" in logs or not any(re.fullmatch(marker,q) for q in lines):
            print(logs[-6500:].replace("::",": :"),flush=True)
            stop("Exact added source regression failed: "+test)
        print(next(q for q in lines if re.fullmatch(marker,q)),flush=True)


def added_media_inventory(out):
    pck=pinned_tool("ci/release/pck_inventory.py","_aquarium_exact_pack_parser")
    with out.open("rb") as data:
        table=pck.read_pack(data)
    names={r.path for r in table.entries}
    need(REQUIRED_PACKED<=names,"Missing final authored aquarium script dependency in ordinary release")
    need(not any(p.startswith(("res://tests/","res://tools/","res://native/"))
                 or p.endswith((".gdextension",".dll","aquarium_decor_v1.json")) for p in names),
         "No QA seams, storage snapshots or native extensions may inhabit the candidate release")


def play_exact(release, out, work):
    exe,pck = out/release.EXE_NAME,out/release.PCK_NAME
    shas={"exe_sha256":release.digest(exe),"pck_sha256":release.digest(pck)}
    print("AQUARIUM_WINDOWS_CANDIDATE_BYTES",json.dumps(shas,sort_keys=True),flush=True)
    launcher=HERE/"windows_aquarium_replay.py"
    used=[]

    def invoke(renderer, audio, prior=None):
        attempt=f"{renderer}-{audio}"
        used.append(attempt)
        profile=work/("profile-"+attempt)
        report=work/("proof-"+attempt+".json")
        cmd=[sys.executable,"-IB",launcher,"--exe",exe,"--pck",pck,"--profile",profile,
             "--report",report,"--renderer",renderer,"--audio-driver",audio]
        if prior is not None:
            cmd.extend(("--prior-audio-report",prior))
        result=subprocess.run(cmd,timeout=1600)
        need(report.is_file() and release.digest(exe)==shas["exe_sha256"]
             and release.digest(pck)==shas["pck_sha256"],"Missing genuine replay evidence or package mutated")
        return result.returncode,json.loads(report.read_text(encoding="utf-8")),report

    renderer,audio="default","default"
    rc,data,first=invoke(renderer,audio)
    # Same exact #21 classifier: only a verified default pre-title startup
    # capability failure grants one fresh alternate. No second fallback.
    retry=release.startup_retry(rc,data,shas)
    if retry=="dummy":
        audio="Dummy"
        print("Known hosted WASAPI startup error; one fresh same-renderer profile uses Dummy.",flush=True)
        rc,data,_=invoke(renderer,audio,first)
    elif retry=="angle":
        renderer="opengl3_angle"
        print("Known host OpenGL startup error; one fresh profile uses regular ANGLE Compatibility.",flush=True)
        rc,data,_=invoke(renderer,audio)
    if rc:
        stop(f"Ordinary Windows or aquarium proof failed: {data.get('failure_code','unverified')}; no further retry")
    release.verify_play_report(data,shas)
    need(data.get("requested_renderer")==renderer and data.get("audio_driver")==audio
         and (renderer!="opengl3_angle" or data.get("renderer")=="opengl3_angle"),
         "Actual renderer or permitted audio differs from invocation")
    verify_added(data)
    return data,used


def verify_added(report):
    a=report.get("aquarium",{})
    need(set(a)==AQ_GATES,"Some independent aquarium checkpoints did not run")
    warm=a["initial_play_warmup"]
    logged=warm.get("sample_clock_ms")
    distinct,span,elapsed=(warm.get(field) for field in ("distinct_frames","distinct_span_ms","elapsed_ms"))
    need(type(warm.get("samples")) is int and warm["samples"]==6
         and type(warm.get("original_in_play")) is int and warm["original_in_play"]==6
         and all(type(x) is int for x in (distinct,span,elapsed))
         and isinstance(logged,list) and len(logged)==6 and all(type(x) is int and x>=0 for x in logged)
         and all(y-x>=400 for x,y in zip(logged,logged[1:]))
         and 4<=distinct<=6 and 1200<=span<=logged[-1]-logged[0] and logged[-1]<=elapsed<=18000,
         "Initial normal lake lacked fixed active-frame evidence before T")
    motions={"keyboard_forward","keyboard_lateral","mouse_drag"}
    rests=a["reset"].get("by_motion",{})
    need(set(rests)==motions,"Each observed movement needs its own confirmed R reset")
    for key in sorted(motions):
        record=a[key]
        idle,after,required=(record.get(s) for s in ("idle","after","required"))
        need(all(isinstance(row,list) and len(row)==2 and all(type(n) is int and n>=0 for n in row)
                 for row in (idle,after,required))
             and required==[max(12,2*n+8) for n in idle] and all(x>=y for x,y in zip(after,required,strict=True)),
             "A real camera input lacked independent two-strip positive movement: "+key)
        home=rests[key]
        limits=[max(8,2*n+5) for n in idle]
        need(home.get("anchor_limits")==limits and home.get("distinct_matching_frames")==2
             and type(home.get("separation_ms")) is int and home["separation_ms"]>=180
             and home.get("home_cue",{}).get("match") is True
             and all(isinstance(d,list) and len(d)==2 and
                     all(type(x) is int and 0<=x<=bound for x,bound in zip(d,limits,strict=True))
                     for d in (home.get("first_anchor_delta"),home.get("anchor_delta"))),
             "R reset lacks two observed home anchor frames without widening: "+key)
    want={"version":1,"next_id":2,"items":[{"id":1,"kind":"wood","turn":1,"x":-1,"z":-1}]}
    saved,new=a["placed"],a["reopened_exact_layout"]
    need(saved.get("row")==new.get("row")==want and saved.get("first_pid")==report["processes"][0]
         and new.get("pid")==report["processes"][1]
         and saved.get("sha256")==new.get("sha256")
         and bool(re.fullmatch(r"[0-9a-f]{64}",new.get("sha256","")))
         and new.get("catch_sha256")==report["saved_file_sha256"]==report["restored_file_sha256"],
         "Separate saved layouts or catch bytes/PID changed on reopening")
    v=a["reopened_visible_prop"]
    need(type(v.get("new_warm_prop_pixels")) is int and type(v.get("empty_slot_warm_pixels")) is int
         and v["new_warm_prop_pixels"]>=max(12,v["empty_slot_warm_pixels"]+8),
         "Reopened game does not actually show the placed prop")


def main():
    runner,event_head=scope()
    release=pinned_tool("ci/release/windows_release.py","_aquarium_pinned_release_helpers")
    head=source(release,event_head)
    snap=json.loads(blob("ci/release/native-snapshot.json",INHERITED["ci/release/native-snapshot.json"]))
    # The signed-off shipped tree is the complete preserved media inventory;
    # do not reinterpret or invoke its old artifact publishing entrypoint.
    release.BASE=SHIPPED
    with tempfile.TemporaryDirectory(prefix="sanbit-aquarium-qa-",dir=runner) as scratch:
        work=Path(scratch)
        lfs,authored=release.copy_verified(work)
        template,profile=release.install(work)
        project=work/"fishing_3d"
        out=work/"game"
        out.mkdir()
        release.godot_gate(template,profile,project,snap,out)
        headless_aquarium(release,template,profile,project)
        media=release.media_inventory(out/release.PCK_NAME,authored)
        added_media_inventory(out/release.PCK_NAME)
        played,attempts=play_exact(release,out,work)
        proof={
            "result":"pass", "artifact":"none", "exact_head":head,"project_tree":release.oid("HEAD:fishing_3d"),
            "original_lfs_count":len(lfs), "original_authored_binary_count":len(authored), "media":media,
            "exe_sha256":played["exe_sha256"],"pck_sha256":played["pck_sha256"],
            "engine":played["engine"],"renderer":played["renderer"],"audio":played["audio_driver"],
            "processes":played["processes"],"stages":played["stages"],"aquarium":played["aquarium"],
            "physical_audio_verified":False,"multiplayer_or_multiple_window_claim":False,"attempts":attempts}
    print("AQUARIUM_WINDOWS_PRIVATE_QA_OK",json.dumps(proof,separators=(",",":"),sort_keys=True),flush=True)
    print("No package archive, upload, release, or deployment performed.",flush=True)


if __name__=="__main__":
    try:
        main()
    except (ValueError,KeyError,OSError,subprocess.SubprocessError) as exc:
        print("Private Windows aquarium QA blocked:",str(exc).replace("::",": :")[:950],file=sys.stderr,flush=True)
        sys.exit(1)
