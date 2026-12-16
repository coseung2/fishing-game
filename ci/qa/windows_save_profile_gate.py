"""Private non-delivery verification of the draft native save-profile gate."""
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

ROOT = Path(__file__).resolve().parents[2]
BASE = "6992d7fcb0159a3ac63035e4422350120cc5d6df"
BASE_TREE = "6242417671c9ff8cba8af0f19aaa37ca1e6e6f44"
GAME_TREE = "ffe7c202e1466c0008b71d9b47f93b33f6a4cd88"
PREVIOUS_CAPTURE_QA = "1f601c8cc2d33a61507ba9debc82f3c764213cfd"
PREVIOUS_CAPTURE_TREE = "611d911c32432ef39835df8f935eae27fb18d5cb"
PREVIOUS_BUILD_QA = "6f4102f7d5a77feee1d39979cceedd15269091a1"
PREVIOUS_BUILD_TREE = "90539125a8d76043feb4f75ce88789a1815878c3"
PREVIOUS_LOCK_QA = "8a80e313b44788e7baa11f0748ed4512d6f0b774"
PREVIOUS_LOCK_TREE = "e9aa32f703494681f59783f4454c7ebb2bae0955"
PREVIOUS_LOCK_GAME = "0375b18ae375add922ad6b3950bfe681be1d05b2"
LOCK_ANCESTRY = (
    (PREVIOUS_CAPTURE_QA, PREVIOUS_CAPTURE_TREE),
    (PREVIOUS_BUILD_QA, PREVIOUS_BUILD_TREE),
    (PREVIOUS_LOCK_QA, PREVIOUS_LOCK_TREE), (BASE, BASE_TREE),
    ("b4ad9d11ce4de3b7e476296cb170b97f4499d81f", "035670146d1fa1bb10a5778e7650516f52bd6036"),
    ("0182561e36aa4ac686f59e7d4b99695833cee97d", "422dd9124719f13344eb5e1b0645ae220ca78b34"),
    ("4e27d6207b7197d75baeae1ff3864edcad4c0006", "302236c4f67bde5117d5a0d8d9c79287c3b30e81"),
    ("6610efd0650fef62082370945b087504fbfdffda", "219be0878f56e960c6ca3939482e4eb0a608b008"),
    ("fa4f884f5642757bd936f0142cd666c5bc9975fa", "2d5a22ce91deba1213de9e70e98ff399bd7ea4e3"),
    ("aeab63c730c32d9104c9046ee61636093755fa49", "0476b5134a94698c0d230fa90143786ab7dfe90c"),
)
FORWARD = {
    ".github/workflows/qa-native-save-profile-lock.yml": "M",
    "ci/qa/windows_save_profile_gate.py": "M",
    "ci/qa/windows_session_lock_replay.py": "M",
}
STOCK_LAKE = "8981b1ef4486d210c45f09ef2188b5874b938c80"
JOURNAL = "283882b5bdaaf45210bacf799faebf0b8cd11cfd"
DRIVER = "74f476dc074201f510256a9e6f8ff0dd5201e010"
REPLAY = "079a30ee8ec24dc8b183bd395609de3afada12d1"
BRANCH = "qa/native-save-profile-lock-20261216"
SRC_DIR = ROOT / "native/windows_save_lock"
QA_HARNESS = "ci/qa/windows_session_lock_replay.py"
QA_FILES = {
    QA_HARNESS: "578c086f5cf9fadc50bd2ab8811afe18a116d791",
    "ci/qa/windows_lock_directory_watch.py": "5db3d1171c1a3f6c82a45e4209657c2bd83ee6a1",
    "ci/qa/test_windows_session_lock_replay.py": "24c4c1cef80869f65fb79058fa7b3050a0282431",
}
DELIVERED_OUTER = (106978489, "b2a0d23882791bf9eee2bdf7dca1c99361cac5ae5fdd04693bdb28bf68199108")
DELIVERED_INNER = (106978313, "22a28c855b9f37eb6ea6cdd56cc27ec4a0d4f7231bbc2e1d56611384ea7ec05d")
DELIVERED_FILES = {
    "SanbitReservoir.exe": (104576512,"6a0266cb7571aa4d437a32094acd353f020c77dcf7ff5a3305ae45d0609e5c20"),
    "SanbitReservoir.pck": (72441040,"9bbe2c1029efe59eb6dcf3da45c3c5eff63d77f267d20d321f1df5ac2f0f4471"),
}
PATHS = {
    "fishing_3d/Lake.gd": "M",
    ".github/workflows/qa-native-save-profile-lock.yml": "A",
    "ci/qa/windows_save_profile_gate.py": "A",
    **{name:"A" for name in QA_FILES},
    **{f"native/windows_save_lock/{n}":"A" for n in
       ("README.md","build.py","SConstruct","build_profile.json","save_profile_lock.cpp","SanbitSaveProfileLock.gdextension")},
}
LOCK_NAME = "SanbitSaveProfileLock.gdextension"
DLL_NAME = "sanbit_save_profile_lock.dll"


def fail(msg):
    raise SystemExit(msg)


def git(*args):
    return subprocess.check_output(["git","--no-lazy-fetch",*args],cwd=ROOT,timeout=120)


def oid(obj):
    return git("rev-parse","--verify",obj).decode("ascii").strip()


def clean_delta(older):
    output = git("diff-tree","-r","--no-commit-id","--no-renames","--name-status","-z",older,"HEAD").split(b"\0")
    if not output or output[-1] or (len(output)-1) % 2:
        fail("Incomplete release-candidate delta")
    pairs = [(output[i+1].decode("utf-8"),output[i].decode("ascii")) for i in range(0,len(output)-1,2)]
    if len(set(p[0] for p in pairs))!=len(pairs):
        fail("Ambiguous candidate delta")
    return dict(pairs)


def exact_parents(sha):
    declared = [line.removeprefix(b"parent ").decode("ascii")
                for line in git("cat-file","-p",sha).split(b"\n\n",1)[0].splitlines() if line.startswith(b"parent ")]
    live = git("rev-list","--parents","-n","1",sha).decode("ascii").split()
    if live!=[sha,*declared]:
        fail("The pinned Windows lock history is truncated; original LFS base must be present")
    return declared


def verified_scope():
    head = oid("HEAD")
    child = head
    for parent, parent_tree in LOCK_ANCESTRY:
        if exact_parents(child)!=[parent] or oid(parent+"^{tree}")!=parent_tree:
            fail("Expected the exact forward chain through the already-reviewed lock and release ancestors")
        child = parent
    if (clean_delta(PREVIOUS_CAPTURE_QA)!=FORWARD or clean_delta(BASE)!=PATHS
            or oid(BASE+":fishing_3d")!=GAME_TREE
            or oid(PREVIOUS_LOCK_QA+":fishing_3d")!=PREVIOUS_LOCK_GAME
            or oid(PREVIOUS_BUILD_QA+":fishing_3d")!=PREVIOUS_LOCK_GAME
            or oid(PREVIOUS_CAPTURE_QA+":fishing_3d")!=PREVIOUS_LOCK_GAME
            or oid("HEAD:fishing_3d")!=PREVIOUS_LOCK_GAME):
        fail("Unapproved concurrent replay forward or game/tree change")
    if oid("HEAD:fishing_3d/scripts/save/CatchJournal.gd")!=JOURNAL or oid(BASE+":fishing_3d/Lake.gd")!=STOCK_LAKE:
        fail("The existing journal or verified baseline changed")
    for name in (*PATHS,".gitattributes","ci/release/windows_release.py","ci/qa/windows_play_replay.py"):
        p=ROOT/name
        if not p.is_file() or p.is_symlink() or p.resolve()!=p or not stat.S_ISREG(p.stat().st_mode):
            fail(f"Unexpected worktree file: {name}")
        raw=git("cat-file","blob","HEAD:"+name)
        if p.read_bytes().replace(b"\r\n",b"\n")!=raw:
            fail(f"Uncommitted candidate bytes: {name}")
    if oid("HEAD:ci/release/windows_release.py")!=DRIVER or oid("HEAD:ci/qa/windows_play_replay.py")!=REPLAY:
        fail("Previously verified Windows gate changed")
    if any(oid("HEAD:"+name)!=expected for name,expected in QA_FILES.items()):
        fail("The independently reviewed multi-process harness bytes changed")
    print("WINDOWS_LOCK_EXACT_HEAD",head,"BASE",BASE,flush=True)
    return head


def import_checked(name, path):
    spec = importlib.util.spec_from_file_location(name,path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name]=module
    spec.loader.exec_module(module)
    return module


def run_editor(release, engine, project, env, *args, timeout=660):
    cmd=[engine,"--headless","--audio-driver","Dummy","--path",project,*args]
    result=subprocess.run(cmd,cwd=project,env=env,timeout=timeout,stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT,encoding="utf-8",errors="replace")
    if result.returncode or "ERROR:" in result.stdout:
        print(result.stdout[-12_000:].replace("::",": :"),flush=True)
        release.die(f"Candidate official editor gate failed at {args[0]}")


def windows_candidate(release, engine, profile, project, directory, build, binary, proof):
    descriptor=project/LOCK_NAME
    library=project/DLL_NAME
    if descriptor.exists() or library.exists():
        fail("Unexpected native files in verified source project")
    raw=(SRC_DIR/LOCK_NAME).read_bytes().replace(b"\r\n",b"\n")
    descriptor.write_bytes(raw)
    library.write_bytes(binary.read_bytes())
    export=project/"export_presets.cfg"
    config=project/"project.godot"
    config_before=config.read_bytes()
    before=export.read_bytes()
    if before.count(b"[preset.0]")!=1 or b"[preset.1]" in before:
        fail("The shipping Web preset is not preserved")
    env=release.isolated_environment(profile)
    run_editor(release,engine,project,env,"--import")
    run_editor(release,engine,project,env,"--check-only","--script","res://Lake.gd",timeout=120)
    preset=release.checked_blob("Windows Standalone preset","HEAD:ci/release/windows-preset.cfg")
    export.write_bytes(before.rstrip()+b"\n\n"+preset)
    try:
        run_editor(release,engine,project,env,"--export-release","Windows Standalone",directory/release.EXE_NAME)
    finally:
        export.write_bytes(before)
    if config.read_bytes()!=config_before or set(p.name for p in directory.iterdir())!={release.EXE_NAME,release.PCK_NAME,DLL_NAME}:
        fail("Unexpected Windows candidate package layout")
    if release.digest(directory/release.EXE_NAME)!=release.TEMPLATE_MEMBERS["windows_release_x86_64.exe"]:
        fail("Windows QA unexpectedly altered the fixed template EXE")
    if build.sha(directory/DLL_NAME)!=proof["sha256"]:
        fail("Godot did not export the exact compiled native dependency")
    return raw


def verify_lock_entries(release, pack, descriptor):
    parser=import_checked("sanbit_lock_pack",ROOT/"ci/release/pck_inventory.py")
    with pack.open("rb") as f:
        parsed=parser.read_pack(f)
        source={entry.path:entry for entry in parsed.entries}
        expected=("res://"+LOCK_NAME,"res://.godot/extension_list.cfg")
        for name in expected:
            if name not in source:
                fail(f"The draft Windows PCK omitted native loader input {name}")
        if any(p.casefold().endswith(".dll") for p in source):
            fail("Native DLL must use normal external Godot loading")
        for name,want in zip(expected,(descriptor,("res://"+LOCK_NAME).encode()+b"\n"),strict=True):
            raw=source[name]
            if raw.size>4096:
                fail("Unbounded extension config")
            f.seek(raw.offset)
            got=f.read(raw.size).replace(b"\r\n",b"\n")
            if got!=want:
                fail("Unexpected extension manifest contents")
    print("WINDOWS_LOCK_DESCRIPTOR_VALID",flush=True)


def package_fingerprint(directory, release, native):
    names={release.EXE_NAME,release.PCK_NAME}
    if native:
        names.add(DLL_NAME)
    entries=list(directory.iterdir())
    if {p.name for p in entries}!=names or any(
            not p.is_file() or p.is_symlink() or p.resolve(strict=True)!=p for p in entries):
        fail("Unexpected immutable test package paths")
    return {p.name:(release.digest(p),p.stat().st_size) for p in entries}


def regular_zip_members(archive, wanted):
    members=archive.infolist()
    if (len(members)!=len(wanted) or {m.filename for m in members}!=set(wanted)
            or any(m.is_dir() or stat.S_ISLNK(m.external_attr >> 16) or m.flag_bits & 1 for m in members)
            or archive.comment):
        fail("Unapproved private archive members")
    return {m.filename:m for m in members}


def open_delivered_baseline(release, artifact, temp, destination):
    if artifact.resolve(strict=True)!=artifact or not artifact.is_dir():
        fail("Expected the exact owner-private baseline read")
    files=list(artifact.iterdir())
    if len(files)!=1 or any(p.is_symlink() or p.resolve(strict=True)!=p or not p.is_file() for p in files):
        fail("The baseline download must be exactly one opaque archive")
    outer=files[0]
    if (outer.stat().st_size,release.digest(outer))!=DELIVERED_OUTER:
        fail("The baseline archive doesn't match the reviewed server digest")
    inner=temp/release.ZIP_NAME
    with zipfile.ZipFile(outer) as transport:
        members=regular_zip_members(transport,{release.ZIP_NAME})
        if members[release.ZIP_NAME].file_size!=DELIVERED_INNER[0]:
            fail("Wrong private inner package length")
        with transport.open(release.ZIP_NAME) as src,inner.open("xb") as out:
            shutil.copyfileobj(src,out,1024*1024)
    if (inner.stat().st_size,release.digest(inner))!=DELIVERED_INNER:
        fail("The baseline inner archive differs from the delivered release")
    with zipfile.ZipFile(inner) as packed:
        members=regular_zip_members(packed,release.RELEASE_PACKAGE)
        if any(members[n].file_size>32768 for n in ("BUILD.json","SHA256SUMS.txt")):
            fail("Unexpected private metadata size")
        sums={}
        for line in packed.read("SHA256SUMS.txt").decode("ascii").splitlines():
            match=re.fullmatch(r"([a-f0-9]{64})  (.+)",line)
            if not match or match[2] in sums:
                fail("Invalid delivered checksums")
            sums[match[2]]=match[1]
        if set(sums)!=(release.RELEASE_PACKAGE-{"SHA256SUMS.txt"}):
            fail("Incomplete delivered checksum set")
        # ZipExtFile verifies each CRC to EOF. Verify all member digests
        # before writing either executable-related file to the run directory.
        for name,want in sums.items():
            with packed.open(name) as stream:
                if hashlib.file_digest(stream,"sha256").hexdigest()!=want:
                    fail("Delivered package member digest mismatch")
        receipt=json.loads(packed.read("BUILD.json"))
        attested=receipt.get("complete_ordinary_windows_replay",{})
        if (receipt.get("git_revision")!=BASE or receipt.get("project_tree")!=GAME_TREE
                or receipt.get("engine")!=release.OFFICIAL or receipt.get("source_asset_count")!=318
                or receipt.get("source_lfs_objects")!=252 or receipt.get("source_lfs_bytes")!=9_777_434
                or receipt.get("audience")!="private-repository-owner-only"
                or attested.get("stages")!=dict.fromkeys(release.STAGES,True)
                or not re.fullmatch(r"[a-f0-9]{64}",attested.get("saved_file_sha256",""))
                or attested.get("saved_file_sha256")!=attested.get("restored_file_sha256")
                or attested.get("exe_sha256")!=DELIVERED_FILES[release.EXE_NAME][1]
                or attested.get("pck_sha256")!=DELIVERED_FILES[release.PCK_NAME][1]):
            fail("Baseline is not the authenticated, actually played Windows release")
        for name,(size,digest) in DELIVERED_FILES.items():
            if members[name].file_size!=size or sums[name]!=digest:
                fail("Unexpected delivered EXE/PCK member")
        for name in DELIVERED_FILES:
            with packed.open(name) as src,(destination/name).open("xb") as out:
                shutil.copyfileobj(src,out,1024*1024)
    print("WINDOWS_LOCK_BASELINE_EXACT",BASE,"original authenticated EXE/PCK",flush=True)


def run_multiple(release, directory, scratch, play, play_reports, candidate):
    label="candidate" if candidate else "baseline"
    receipt=scratch/f"{label}-lock-proof.json"
    profile=scratch/f"{label}-lock-profile"
    command=[sys.executable,"-IB",ROOT/QA_HARNESS,"--exe",directory/release.EXE_NAME,
             "--pck",directory/release.PCK_NAME,"--profile",profile,"--report",receipt,
             "--renderer",play["requested_renderer"],"--audio-driver",play["audio_driver"]]
    if play["audio_driver"]=="Dummy":
        command += ["--prior-audio-report",play_reports/"windows-play-default.json"]
    if candidate:
        command += ["--extension",directory/DLL_NAME,
                    "--exe-sha256",release.digest(directory/release.EXE_NAME),
                    "--pck-sha256",release.digest(directory/release.PCK_NAME),
                    "--extension-sha256",release.digest(directory/DLL_NAME)]
    else:
        command.append("--baseline-negative")
    result=subprocess.run(command,cwd=ROOT,timeout=1500,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                          encoding="utf-8",errors="replace")
    print(result.stdout[-12_000:].replace("::",": :"),flush=True)
    if not receipt.is_file() or receipt.is_symlink() or receipt.stat().st_size>1_000_000:
        fail(f"The {label} ownership gate did not emit a bounded report")
    actual=json.loads(receipt.read_bytes())
    marker= "NATIVE_LOCK_REAL_WINDOWS_QA_OK" if candidate else "NATIVE_LOCK_BASELINE_ADMITS_BOTH (intentional nonzero)"
    if (result.returncode!=(0 if candidate else 42) or marker not in result.stdout.splitlines()
            or actual.get("status")!=("pass" if candidate else "baseline_unprotected")
            or actual.get("phase")!="complete" or actual.get("package_unchanged") is not True
            or actual.get("baseline_negative") is not (not candidate)):
        fail(f"Real {label} Windows process-ownership QA failed; nothing uploaded")
    return actual

def main():
    if (sys.platform!="win32" or struct.calcsize("P")!=8 or Path.cwd()!=ROOT
            or os.getenv("GITHUB_ACTIONS")!="true" or os.getenv("RUNNER_ENVIRONMENT")!="github-hosted"
            or os.getenv("RUNNER_OS")!="Windows" or os.getenv("RUNNER_ARCH")!="X64"
            or os.getenv("GITHUB_HEAD_REF")!=BRANCH
            or os.getenv("GITHUB_BASE_REF")!="qa/private-native-windows-20261216"
            or os.getenv("GITHUB_REPOSITORY")!="coseung2/fishing-game" or not os.getenv("RUNNER_TEMP")):
        fail("Use the approved isolated Windows QA branch")
    head=verified_scope()
    release=import_checked("previous_windows_release",ROOT/"ci/release/windows_release.py")
    if release.oid(release.BASE+"^{tree}")!=release.BASE_TREE:
        fail("Missing exact LFS ancestry")
    if release.oid("HEAD:ci/release/pck_inventory.py")!=release.PCK_PARSER_GIT:
        fail("Changed reviewed pack parser")
    build=import_checked("sanbit_save_profile_build",SRC_DIR/"build.py")
    runner_tmp=Path(os.environ["RUNNER_TEMP"]).resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="sanbit-lock-",dir=runner_tmp) as scratch:
        root=Path(scratch)
        lfs,authored=release.copy_verified(root)
        engine,profile=release.install(root)
        engine_env=release.isolated_environment(profile)
        native,proof=build.build(SRC_DIR,root/"b",engine,engine_env)
        project=root/"fishing_3d"
        baseline,candidate=root/"stock",root/"candidate"
        baseline.mkdir();candidate.mkdir()
        open_delivered_baseline(release,runner_tmp/"sanbit-lock-baseline-artifact",root,baseline)
        base_sig=package_fingerprint(baseline,release,False)
        release.media_inventory(baseline/release.PCK_NAME,authored)
        descriptor=windows_candidate(release,engine,profile,project,candidate,build,native,proof)
        candidate_sig=package_fingerprint(candidate,release,True)
        release.media_inventory(candidate/release.PCK_NAME,authored)
        verify_lock_entries(release,candidate/release.PCK_NAME,descriptor)
        if base_sig[release.EXE_NAME]!=candidate_sig[release.EXE_NAME] or base_sig[release.PCK_NAME]==candidate_sig[release.PCK_NAME]:
            fail("Baseline/candidate controls are not distinct packages on the same official engine")
        subprocess.run([sys.executable,"-IB",ROOT/"ci/qa/test_windows_session_lock_replay.py"],
                       cwd=ROOT,check=True,timeout=120)
        # Keep sessions serial. The locked candidate gets its full attempt
        # and independently gated lock checks before the historical negative.
        # Each immutable package still needs its own same-run WASAPI receipt.
        print("SANBIT_LOCK_CANDIDATE_PHASE_BEGIN",flush=True)
        guarded_play=root/"candidate-play"
        guarded_play.mkdir()
        play=release.windows_play(candidate,guarded_play)
        run_multiple(release,candidate,root,play,guarded_play,candidate=True)
        if package_fingerprint(candidate,release,True)!=candidate_sig:
            fail("Candidate concurrency QA changed its package")
        print("SANBIT_LOCK_BASELINE_PHASE_BEGIN",flush=True)
        base_play=root/"baseline-play"
        base_play.mkdir()
        baseline_mode=release.windows_play(baseline,base_play)
        run_multiple(release,baseline,root,baseline_mode,base_play,candidate=False)
        if (package_fingerprint(candidate,release,True)!=candidate_sig or package_fingerprint(baseline,release,False)!=base_sig):
            fail("Concurrent QA changed a package")
        print("SANBIT_PRIVATE_LOCK_QA_OK",head,"media",len(authored),"LFS",len(lfs),
              "candidate",json.dumps(candidate_sig,sort_keys=True),
              "audio",play["audio_driver"],"| no upload or shipped replacement",flush=True)


if __name__=="__main__":
    main()
