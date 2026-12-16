#!/usr/bin/env python3
"""Independent intake of the approved private aquarium ZIP, never executing game bytes."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import shutil
import stat
import struct
import tempfile
import zipfile

NAME = "SanbitReservoir-Aquarium-Windows-x64-20261216.zip"
SIDECAR = NAME + ".sha256"
EXE, PCK = "SanbitReservoir.exe", "SanbitReservoir.pck"
FORMAT = "sanbit-private-aquarium-windows-v1"
REPO = "coseung2/fishing-game"
APPROVED_HEAD = "c41fa3ecd9ebd761db873f991c7e0851a29c7103"
GAME_TREE = "23017913858fe627d09884bd71cfd4f8c691c696"
ENGINE = "4.6.1.stable.official.14d19694e"
EXE_SHA256 = "6a0266cb7571aa4d437a32094acd353f020c77dcf7ff5a3305ae45d0609e5c20"
READED = {
    "README-ko.txt": "f6c8b3978b0e598657ca303808d6e0bbc47e557e7a9e870551c9af2a637765a4",
    "NOTICES.md": "b72090356c65cc540d7143527cdbea3bf24fbf91292d8d837bf84338ec095e65",
    "NOTICE-SHA256SUMS.txt": "c2d800f6256179d9492aa46e4234883265ebeafb76ef7af9b915e66d65ee50d1",
    "notices/Credits.txt": "ca0db791a5cc8626e3eafab18b30b3b2ac8de57ae47ad7cf4fa0cd3c942f3091",
    "notices/FRESHWATER_FIELD_KIT_V3_LICENSE.txt": "070baa102da6712e6ded947f062fedb36ceb2314b7df18928d1712376e6333fa",
    "notices/OFL.txt": "3e5acd28c1f57250f9486bd280b9f268c563687543f25a186c632a56400bbc25",
    "notices/GODOT-LICENSE.txt": "b0435e3b3e4e55238f05f4b306f30524a1b2e20147810d436eaa554fa6855c80",
    "notices/GODOT-COPYRIGHT.txt": "dc043a7dbf69632560219e72fbc61ef9fa7338c7a773660acd81b51590b69104",
}
SHA1, SHA256 = re.compile(r"[0-9a-f]{40}"), re.compile(r"[0-9a-f]{64}")
ID = re.compile(r"[1-9][0-9]{0,19}")
STAGES = ("title","walk","cast","bite","fight","catch","store","tank","restart","restored")
AQUARIUM = ("initial_play_warmup","keyboard_forward","keyboard_lateral","mouse_drag","reset",
            "tank_escape_pause","editor_open","placed","editor_escape_stays_tank",
            "reopened_exact_layout","reopened_visible_prop")
LAYOUT = {"version":1,"next_id":2,"items":[{"id":1,"kind":"wood","turn":1,"x":-1,"z":-1}]}
MB = 1024*1024
FILE_LIMITS = {EXE:128*MB,PCK:128*MB,"BUILD.json":64*1024,"SHA256SUMS.txt":8*1024,
               **{name: MB for name in READED}}
ARCHIVE_LIMIT = 192*MB


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def no_links(path, directory=False):
    """Refuse links/reparse points on the file and all components."""
    abs_path=Path(path).absolute()
    for child in (abs_path,*abs_path.parents):
        info=child.lstat()
        require(not stat.S_ISLNK(info.st_mode) and not (getattr(info,"st_file_attributes",0)&0x400),
                "Intake path contains a link or reparse point")
        require(stat.S_ISDIR(info.st_mode) if child!=abs_path or directory else stat.S_ISREG(info.st_mode),
                "Intake path is not an ordinary file/directory")
    return abs_path


def file_hash(path):
    with path.open("rb") as fp:
        return hashlib.file_digest(fp,"sha256").hexdigest()


def sidecar_content(sha):
    return f"{sha}  {NAME}\n".encode("ascii")


def exact_zip_members(z, limit, *, inner):
    rows=z.infolist()
    require(not z.comment and len(rows)==len(limit) and {f.filename for f in rows}==set(limit),
            "Unexpected, hidden or duplicate ZIP entries")
    total=0
    for f in rows:
        mode=(f.external_attr>>16)&0xffff
        require(f.orig_filename==f.filename and not f.is_dir() and not f.comment and
                not (f.flag_bits&0x2041) and not (f.external_attr&0x400)
                and stat.S_IFMT(mode) in (0,stat.S_IFREG)
                and f.compress_type in (zipfile.ZIP_STORED,zipfile.ZIP_DEFLATED)
                and 0<f.file_size<=limit[f.filename],
                "Non-file, linked, encrypted, malformed or oversized ZIP entry")
        if inner:
            require(f.create_system==3 and mode==0o100644 and not f.extra and f.compress_type==zipfile.ZIP_DEFLATED,
                    "Unexpected attributes in the known inner ZIP format")
        total+=f.file_size
    require(total<=sum(limit.values()),"Too much uncompressed ZIP data")
    return {f.filename:f for f in rows}


def unique_json(raw):
    def pairs(items):
        result=dict(items)
        require(len(result)==len(items),"Duplicate BUILD.json keys")
        return result
    def invalid(_):
        raise ValueError("Nonfinite JSON number")
    value=json.loads(raw.decode("utf-8"),object_pairs_hook=pairs,parse_constant=invalid)
    require(type(value) is dict,"Invalid BUILD.json object")
    return value


def check_build(receipt, head, run_id, pck_sha):
    require(set(receipt)=={"format","repository","delivery","package_commit","approved_game_commit","project_tree",
        "approved_qa_run","approved_qa_job","engine","run_id","run_attempt","source","runtime","members"} and
        receipt["format"]==FORMAT and receipt["repository"]==REPO and receipt["delivery"]=="private-owner"
        and receipt["package_commit"]==head and receipt["approved_game_commit"]==APPROVED_HEAD
        and receipt["project_tree"]==GAME_TREE and receipt["engine"]==ENGINE and receipt["run_id"]==run_id
        and type(receipt["run_attempt"]) is int and receipt["run_attempt"]==1
        and receipt["approved_qa_run"]=="49736594829" and receipt["approved_qa_job"]=="153215058611"
        and receipt["members"]=={EXE:EXE_SHA256,PCK:pck_sha},
        "Wrong provenance, run identity or independent payload digests")
    src=receipt["source"]
    require(type(src) is dict and set(src)=={"authored","lfs_count","lfs_bytes","omissions","pck_entries","remaps","lfs_index_sha256"}
        and all(type(src.get(k)) is int and src[k]==v for k,v in (("authored",318),("lfs_count",252),("lfs_bytes",9777434),("omissions",0)))
        and all(type(src.get(k)) is int for k in ("pck_entries","remaps"))
        and 318<=src["pck_entries"]<=3000 and 250<=src["remaps"]<=src["pck_entries"]
        and type(src["lfs_index_sha256"]) is str and SHA256.fullmatch(src["lfs_index_sha256"]),
        "Original source media or exported PCK inventory witness absent")
    run=receipt["runtime"]
    require(type(run) is dict and set(run)=={"viewport","input","renderer","audio_driver","attempts","stages","aquarium_checks",
        "processes","catch_sha256","reopened_catch_sha256","reopened_fish_motion_samples","layout","layout_sha256",
        "reopened_layout_sha256","reopened_prop_pixels","empty_prop_control_pixels","physical_audio_verified",
        "target_pc_performance_verified","multiwindow_verified"} and run["input"]=="Win32 SendInput"
        and run["viewport"]==[640,360] and run["renderer"] in ("opengl3","opengl3_angle")
        and run["audio_driver"] in ("default","Dummy")
        and run["attempts"] in (["default-default"],["default-default","default-Dummy"],
                                ["default-default","opengl3_angle-default"])
        and (run["audio_driver"]=="Dummy")==("default-Dummy" in run["attempts"])
        and ("opengl3_angle-default" not in run["attempts"] or run["renderer"]=="opengl3_angle")
        and type(run["stages"]) is dict and set(run["stages"])==set(STAGES) and all(v is True for v in run["stages"].values())
        and run["aquarium_checks"]==sorted(AQUARIUM)
        and all(run[k] is False for k in ("physical_audio_verified","target_pc_performance_verified","multiwindow_verified")),
        "Missing ordinary full Windows scope or an unsupported device claim")
    pids=run["processes"]
    row=run["layout"]
    require(type(pids) is list and len(pids)==2 and all(type(p) is int and p>0 for p in pids)
        and pids[0]!=pids[1] and type(run["reopened_fish_motion_samples"]) is int and run["reopened_fish_motion_samples"]>=2
        and row==LAYOUT and all(type(v) is int for v in (row["version"],row["next_id"],
                *(row["items"][0][n] for n in ("id","turn","x","z"))))
        and all(type(run[k]) is str and SHA256.fullmatch(run[k]) for k in ("catch_sha256","layout_sha256"))
        and run["catch_sha256"]==run["reopened_catch_sha256"] and run["layout_sha256"]==run["reopened_layout_sha256"]
        and type(run["reopened_prop_pixels"]) is int and type(run["empty_prop_control_pixels"]) is int
        and 0<=run["empty_prop_control_pixels"]<run["reopened_prop_pixels"]
        and run["reopened_prop_pixels"]>=max(12,run["empty_prop_control_pixels"]+8),
        "Genuine new process, original resident, separate layout bytes or visible decoration proof missing")


def verify_payload(directory, *, zip_sha, head, run_id, pck_sha):
    require(all(type(x) is str and pattern.fullmatch(x) for pattern,x in
                ((SHA256,zip_sha),(SHA1,head),(ID,run_id),(SHA256,pck_sha))),
            "Supply trusted exact ZIP/PCK SHA-256, candidate commit and Actions run ID")
    d=no_links(directory,directory=True)
    require({p.name for p in d.iterdir()}=={NAME,SIDECAR},"Delivery requires exactly the intended ZIP and checksum")
    path,side=no_links(d/NAME),no_links(d/SIDECAR)
    require(22<path.stat().st_size<=ARCHIVE_LIMIT,"Invalid owner ZIP byte size")
    content=sidecar_content(zip_sha)
    require(side.stat().st_size==len(content) and side.read_bytes()==content and file_hash(path)==zip_sha,
            "ZIP does not match independently bound external checksum")
    with path.open("rb") as stream:
        stream.seek(-22,2)
        sig,disk,cd_disk,n_disk,n_all,cd_size,cd_offset,comment=struct.unpack("<4s4H2IH",stream.read(22))
        require(sig==b"PK\x05\x06" and not disk and not cd_disk and not comment and
                n_disk==n_all==len(FILE_LIMITS) and cd_offset+cd_size==path.stat().st_size-22,
                "The known owner ZIP contains unexpected envelope, suffix or archive metadata")
    with zipfile.ZipFile(path) as z:
        m=exact_zip_members(z,FILE_LIMITS,inner=True)
        require(min(f.header_offset for f in m.values())==0,"Unexpected data before first ZIP member")
        with z.open(PCK) as packed:
            require(packed.read(4)==b"GDPC","No original Godot PCK header")
        with z.open(EXE) as binary:
            header=binary.read(64)
            require(len(header)==64 and header[:2]==b"MZ","No official Win64 PE")
            offset=struct.unpack_from("<I",header,60)[0]
            require(64<=offset<128*1024,"PE offset outside official template bounds")
            binary.seek(offset)
            require(binary.read(6)==b"PE\0\0\x64\x86","Executable is not Windows x86-64")
        build=unique_json(z.read("BUILD.json"))
        check_build(build,head,run_id,pck_sha)
        name_to_hash={}
        for name in sorted(set(FILE_LIMITS)-{"SHA256SUMS.txt"}):
            with z.open(name) as payload:
                name_to_hash[name]=hashlib.file_digest(payload,"sha256").hexdigest()
        require(name_to_hash[EXE]==EXE_SHA256 and name_to_hash[PCK]==pck_sha
                and all(name_to_hash[n]==sha for n,sha in READED.items()),
                "Exact fresh played EXE/PCK, Korean guide or inherited notice changed")
        sums="".join(f"{h}  {n}\n" for n,h in name_to_hash.items()).encode("ascii")
        require(z.read("SHA256SUMS.txt")==sums,"Inner manifest is not the exact ordered full content inventory")
    return {"name":NAME,"bytes":path.stat().st_size,"zip_sha256":zip_sha,"exe_sha256":EXE_SHA256,
            "pck_sha256":pck_sha,"package_commit":head,"run_id":run_id,"members":len(FILE_LIMITS)}


def verify_actions_zip(archive, **expected):
    p=no_links(archive)
    require(22<p.stat().st_size<=ARCHIVE_LIMIT+1024*1024,"Outer Actions archive exceeds strict intake bound")
    with zipfile.ZipFile(p) as wrapper, tempfile.TemporaryDirectory(prefix="sanbit-owner-intake-") as tmp:
        exact_zip_members(wrapper,{NAME:ARCHIVE_LIMIT,SIDECAR:512},inner=False)
        private=Path(tmp)
        # Never extract a member path or mode supplied by the carrier.
        for leaf in (NAME,SIDECAR):
            with wrapper.open(leaf) as source, (private/leaf).open("xb") as out:
                shutil.copyfileobj(source,out,length=1024*1024)
        return verify_payload(private,**expected)


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    group=ap.add_mutually_exclusive_group(required=True)
    group.add_argument("--directory",type=Path)
    group.add_argument("--actions-zip",type=Path)
    for opt in ("zip-sha","pck-sha","head","run-id"):
        ap.add_argument("--"+opt,required=True,help="Pin from the separately authenticated successful hosted run")
    a=ap.parse_args()
    args={"zip_sha":a.zip_sha,"pck_sha":a.pck_sha,"head":a.head,"run_id":a.run_id}
    try:
        result=verify_actions_zip(a.actions_zip,**args) if a.actions_zip else verify_payload(a.directory,**args)
        print("AQUARIUM_OWNER_PACKAGE_INTAKE_OK",json.dumps(result,separators=(",",":"),sort_keys=True))
    except (ValueError,KeyError,TypeError,OSError,OverflowError,zipfile.BadZipFile,NotImplementedError) as error:
        ap.exit(2,"Owner intake refused: "+type(error).__name__+"\n")


if __name__=="__main__":
    main()
