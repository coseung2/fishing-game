"""Private one-shot canonical Yellow Perch rebuild + actual Godot/Xvfb studio."""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tarfile
import zipfile

BASE = "85260ff84a42adf14ae631e48ee9db28f0313e9c"
FISH = "yellow_perch"
QA = "ci/fish-preview-qa"
ALLOWED = {".github/workflows/yellow-perch-preview-qa.yml", f"{QA}/run.py",
           *(f"{QA}/{x}.json" for x in ("measurements", "source", "qa-row"))}
STOCK = {
    "FISH_GUIDE.md":"c73bbf9fd0d497e443ed4fca2171f82b984196ec",
    "catalog.json":"c7537509eae1ec0856d4916a5fee188ba988acca",
    "tools/fish/produce.py":"877e086754032e1f2eddae0b7426e4c6fa53a20f",
    "tools/fish/build_fish.py":"4040eaeeffc70947512c2175e02f1a290acd81bd",
    "tools/fish/preview.gd":"e134a38d879525196b7ed0384ac32a9b26ab623c",
    "Specimen.gd":"266c06ac4f4dba36c27440d5ceb7e5b9cf457413",
    "Skin.gdshader":"9500200637ac7d1f6debf508222e338fdb927b3c",
    "scripts/data/SanbitCatchProfile.gd":"db331486bbb4f497219499c7b6df9d0babcf0630",
    "scripts/data/Individual.gd":"55fafcdabd0f2f0d151700a0acd46d4e900edc24",
    "scripts/data/SizeClass.gd":"b74e7db88a6edaa3acb0a128238c94b0a095fa14",
    "tests/FishModelTrial.gd":"4c3243b703d3acf000b8eac71b3e2323a2c441b3",
}
INPUT = {
    "measurements.json":"5c6198b6c2048494c85100a87cd93109f2ae677950324426d54afb8cdbbec9d5",
    "source.json":"d9bc6afad770d75417dfbcd996e343838eca7b3bc00b40846ae6c04311c58017",
    "qa-row.json":"057034343e56ce878c75c6aa38eec0f98de292d850d389ba5a6f987889e18f18",
}
PHOTO = ("https://upload.wikimedia.org/wikipedia/commons/f/f4/"
         "Yellow_Perch_%28Perca_flavescens%29_white_background.jpg")
PHOTO_SHA = "c205a1bd5d8bde21aeaa98c14f23106e7ad835b6f070f3f54d07ab544da95989"
B = "blender-4.5.16-linux-x64"
G = "Godot_v4.6.1-stable_linux.x86_64"
BZIP_SHA="23432b064977908beb1ab4b7f32f024e7331105c875c187dce002aff84b10c11"
GZIP_SHA="a76fd0fe1d44a2dd6c065b6f7b434ad75f5593c07bda3d3017f8304f2d069acbcf0f39cb5d0976f0434b56e9ea852032ddbcbdb7e0ce1c75a47e1dacb6794bd7"
PINS = {
    "normalized.png":"65fedcde7ec92f9f5d306da641b540891abc1a52a1298216afe9b40cda01cfbc",
    "prepared.png":"6c9fa9f843bffc8ff3880b19d68615fb5657694fb37f5d35524a7fbcf81a3050",
}
LOCAL_ASSETS = {
    FISH+".blend":"9d93063c6a2990a56031d03998d39342f82ddcb8c9e75ed8b9b5c3de9b01768f",
    FISH+".glb":"890294009885613b1fd05c05c30159a319e60281f3b868888b5f5445efd8d687",
    FISH+"_body.webp":"87297dda562d983e4d5748f46a5f7980bb913f17c091068d6de97c7bdc256da7",
    FISH+"_fins.webp":"f32b4358a5c5614ebacc947ce842d632996fef0f5c4a221dc12d161e6623b77f",
    FISH+"_normal.webp":"276e930eb9fd70409b9aba91525404f768475aa3ededa070fecabc3680e630f8",
}
LOCAL_PIXELS = {
    "body":[[1536,768],"f8e6d481327d5050ea4454c8f4c5c2e52f02db38c903494cbb7cf150dcc53331"],
    "fins":[[1024,469],"4d4319df8193679178c19745ca71821ec0e5e5891ef455d6acb11c22bb22ab45"],
    "normal":[[1024,512],"28f31cd3950bf923ab37881f6e35c527b9fc46d24c7166e408d6add2e543c0de"],
}
LOCAL_MODEL = ["33a42870718d5dc802930f4333aa8047e8c771b74d77a53035e645b61b715e1d",
               "01f93f0ea4df6f8d0f662f2eadff3615c46af45698d9295280863bc4b4a25ae2"]
HOST = "https://files.pythonhosted.org/packages/"
WHEELS = {
    "numpy-2.5.5-cp312-cp312-manylinux_2_27_x86_64.manylinux_2_28_x86_64.whl":(
        "99/61/522b973ba38987b22a4a71beaed2ea6ac9fd4f687baaa2bc9a45100625e0/",
        "704d819265e5d1064d932968e9ee85fff2103ccc78c05b878c06943ba27b8507",17_000_000),
    "pillow-13.0.0-cp312-cp312-manylinux_2_27_x86_64.manylinux_2_28_x86_64.whl":(
        "e6/99/fdf65cc539e266ab93546c261bdf98411fe165c6e4e13f9dbf597097192b/",
        "42d63be3af4f9b951b199b0a9d23365d37ab14687e6d77b74940432c8515c4ca",7_144_542),
    "opencv_python_headless-4.11.0.86-cp37-abi3-manylinux_2_17_x86_64.manylinux2014_x86_64.whl":(
        "dd/5c/c139a7876099916879609372bfa513b7f1257f7f1a908b0bdc1c2328241b/",
        "0e0a27c19dd1f40ddff94976cfe43066fbbe9dfbb2ec1907d66c19caef42a57b",49_969_856),
}


def require(value, reason):
    if not value:
        raise RuntimeError(reason)


def digest(path, alg="sha256"):
    with path.open("rb") as f:
        return hashlib.file_digest(f, alg).hexdigest()


def git(*args):
    return subprocess.check_output(["git", *args], timeout=8).decode().strip()


def validate_source():
    head = os.environ.get("APPROVED_QA_HEAD","")
    require(os.environ.get("GITHUB_ACTIONS") == "true" and
            os.environ.get("GITHUB_REPOSITORY") == "coseung2/fishing-game" and
            os.environ.get("GITHUB_ACTOR") == "coseung2" and
            os.environ.get("GITHUB_RUN_ATTEMPT") == "1" and
            os.environ.get("GITHUB_EVENT_NAME") == "pull_request" and
            re.fullmatch("[0-9a-f]{40}", head) and git("rev-parse","HEAD") == head,
            "not approved owner-opened QA head")
    require(git("show","-s","--format=%P","HEAD") == BASE, "wrong or multiple parents")
    require(set(git("diff","--no-renames","--name-status",BASE,head).splitlines()) ==
            {"A\t"+p for p in ALLOWED}, "unexpected source scope")
    require(not git("status","--porcelain","--untracked-files=no"), "dirty tracked checkout")
    for k,v in STOCK.items():
        p=Path("fishing_3d",k)
        require(p.is_file() and not p.is_symlink() and git("hash-object",str(p)) == v,
                "stock dependency mismatch: "+k)
    for k,v in INPUT.items():
        p=Path(QA,k)
        require(p.is_file() and not p.is_symlink() and digest(p) == v,
                "sealed Yellow Perch input mismatch: "+k)
    require(sys.version_info[:2] == (3,12) and os.uname().machine == "x86_64" and
            all(shutil.which(x) for x in ("xvfb-run","Xvfb","xauth","curl")),
            "unexpected hosted CPython/image or missing stock Xvfb")
    return head


def download(url, path, expect, cap, env, redirects=False, alg="sha256"):
    args=["curl","-q","-fsS","--proto","=https","--max-time","85","--max-filesize",str(cap)]
    if redirects:
        args += ["--location","--max-redirs","4","--proto-redir","=https"]
    subprocess.run([*args,"-o",path,url],check=True,timeout=90,env=env)
    require(path.stat().st_size <= cap and digest(path,alg) == expect,
            "download did not match pinned bytes: "+path.name)


def model_fingerprint(p):
    d=p.read_bytes()
    require(d[:4] == b"glTF" and struct.unpack_from("<II",d,4)==(2,len(d)), "invalid glTF header")
    n,typ=struct.unpack_from("<II",d,12)
    require(typ==0x4E4F534A and n+28 <= len(d), "invalid glTF JSON chunk")
    doc=json.loads(d[20:20+n])
    m,bt=struct.unpack_from("<II",d,20+n)
    b=d[28+n:]
    require(bt==0x004E4942 and m==len(b), "invalid glTF binary chunk")
    require([(x["name"],len(x["primitives"])) for x in doc["meshes"]] ==
            [("Body",1),("Eyes",1),("Fins",1)] and
            [(x["name"],len(x["channels"])) for x in doc["animations"]] ==
            [("Swim",39),("Hover",39)] and [len(x["joints"]) for x in doc["skins"]]==[13],
            "unexpected model structure")
    doc["asset"].pop("generator",None)
    j=json.dumps(doc,sort_keys=True,separators=(",",":"),ensure_ascii=False,allow_nan=False)
    dig=hashlib.sha256()
    for v in doc["bufferViews"]:
        start=v.get("byteOffset",0)
        end=start+v["byteLength"]
        require(v["buffer"]==0 and 0<=start<end<=len(b),"invalid geometry bufferView")
        dig.update(b[start:end])
        dig.update(b"|")
    return [hashlib.sha256(j.encode()).hexdigest(),dig.hexdigest()]


def main():
    head=validate_source()
    scratch=Path(os.environ["RUNNER_TEMP"]).resolve(strict=True)
    require(scratch.is_dir() and scratch != Path("/") and not scratch.is_relative_to(Path.cwd()),
            "not a fresh external runner temp")
    work=scratch/"yellow-perch-work"
    work.mkdir(mode=0o700)
    dest=scratch/"yellow-perch-preview"
    env={"PATH":os.defpath,"LANG":"C.UTF-8","LIBGL_ALWAYS_SOFTWARE":"1",
         "OMP_NUM_THREADS":"2","OPENBLAS_NUM_THREADS":"2"}
    for key,lea in {"HOME":"home","TMPDIR":"tmp","XDG_CONFIG_HOME":"config",
                    "XDG_CACHE_HOME":"cache","XDG_DATA_HOME":"data"}.items():
        p=work/lea
        p.mkdir(mode=0o700)
        env[key]=str(p)
    wheel_files=[]
    for n,(sub,pin,cap) in WHEELS.items():
        f=work/n
        download(HOST+sub+n,f,pin,cap,env)
        wheel_files.append(f)
    deps=work/"deps"
    subprocess.run([sys.executable,"-IB","-m","pip","--isolated","--disable-pip-version-check",
                    "install","--no-index","--no-deps","--no-cache-dir","--target",deps,*wheel_files],
                   env=env,check=True,timeout=45)
    photo=work/"original.jpg"
    download(PHOTO,photo,PHOTO_SHA,3_122_349,env)
    require(photo.stat().st_size==3_122_349, "public original size drift")
    ba=work/(B+".tar.xz")
    ga=work/(G+".zip")
    download("https://download.blender.org/release/Blender4.5/"+ba.name,
             ba,BZIP_SHA,430_000_000,env,True)
    download("https://github.com/godotengine/godot-builds/releases/download/4.6.1-stable/"+ga.name,
             ga,GZIP_SHA,74_000_000,env,True,"sha512")
    with tarfile.open(ba,"r:xz") as tar:
        tar.extractall(work,filter="data")
    blender=work/B/"blender"
    engine=work/G
    with zipfile.ZipFile(ga) as z, engine.open("xb") as f:
        require(z.namelist()==[G], "unexpected Godot archive contents")
        with z.open(G) as member:
            shutil.copyfileobj(member,f)
    engine.chmod(0o700)
    require(digest(blender)=="c752cdc50bc29b5968e23b6e5588936bb05046e29dbc119e26aab79a9de2b55b"
            and digest(engine,"sha512")=="5f812028bff7aa10f88e1ca7f923ed93cdd57b95c1b3061aaa1ec1aadd1514c296daef60492dd7296d59a652183649bfc5dc6eb5f853f602153640616ddae433",
            "extracted executable hash mismatch")
    args_path=Path(QA).resolve()
    driver=Path("fishing_3d/tools/fish/produce.py").resolve()
    out=work/"candidate"
    wrapper=("import sys,runpy;deps,script,*args=sys.argv[1:];sys.path.insert(0,deps);"
             "import cv2,numpy,PIL;"
             "assert (cv2.__version__,numpy.__version__,PIL.__version__)==('4.11.0','2.5.5','13.0.0');"
             "sys.argv=[script,*args];runpy.run_path(script,run_name='__main__')")
    subprocess.run(["xvfb-run","-a","-s","-screen 0 2560x1440x24 -nolisten tcp",
                    sys.executable,"-IB","-c",wrapper,deps,driver,photo,out,"--name",FISH,
                    "--preset","seabass","--strength",".25",
                    "--measurements",args_path/"measurements.json","--source",args_path/"source.json",
                    "--row",args_path/"qa-row.json","--blender",blender,"--godot",engine],
                   env=env,check=True,timeout=180)

    for filename,expected in PINS.items():
        require(digest(out/filename)==expected, "photopreparation drift: "+filename)
    model=(out/"model.log").read_text()
    preview_log=(out/"preview.log").read_text()
    require("4.6.1.stable.official.14d19694e" in model and
            "Fish models: 1 species, 229 checks, 0 failures" in model and "ERROR:" not in model,
            "incomplete model evidence")
    require("4.6.1.stable.official.14d19694e" in preview_log and "Compatibility" in preview_log and
            "llvmpipe" in preview_log.lower() and "ERROR:" not in preview_log and
            len(re.findall("^PREVIEW .+ OK$",preview_log,re.MULTILINE))==1,
            "missing scoped actual software Compatibility preview")
    qa=json.loads((out/"qa.json").read_text())
    require(qa["status"]=="needs_visual_review" and qa["model_checks"]==229 and qa.get("bytes",0)<=1_000_000,
            "stock preview gate not complete")

    sys.path.insert(0,str(deps))
    from PIL import Image
    tiles={}
    with Image.open(out/"preview.png") as im:
        require(im.size==(2000,1000), "noncanonical contact sheet size")
        for row,count in enumerate((5,4,5)):
            for col in range(count):
                roi=im.crop((400*col,333*row,400*col+400,333*row+333)).convert("L")
                lo,hi=roi.getextrema()
                require(hi-lo>=10, "blank canonical view")
                tiles[f"{row},{col}"]=[lo,hi]
    assets=out/"assets"
    actual={n:digest(assets/n) for n in LOCAL_ASSETS}
    runtime=sum((assets/n).stat().st_size for n in LOCAL_ASSETS if not n.endswith(".blend"))
    require(0<runtime<=1_000_000 and runtime==qa["bytes"], "runtime bytes disagree")
    rgba={}
    for part in LOCAL_PIXELS:
        with Image.open(assets/(FISH+"_"+part+".webp")) as im:
            rgba[part]=[list(im.size),hashlib.sha256(im.convert("RGBA").tobytes()).hexdigest()]
    semantics=model_fingerprint(assets/(FISH+".glb"))
    same={n:actual[n]==LOCAL_ASSETS[n] for n in actual}
    equivalent=rgba==LOCAL_PIXELS and semantics==LOCAL_MODEL
    result={"qa_head":head,"base":BASE,"photo_sha256":PHOTO_SHA,
            "engine":"4.6.1.stable.official.14d19694e", "blender":"4.5.16 LTS",
            "renderer_banner":[l for l in preview_log.splitlines()
                                if "Compatibility" in l and "llvmpipe" in l.lower()],
            "asset_scope":("byte-identical runtime" if all(v for n,v in same.items() if not n.endswith(".blend"))
                           else "same decoded textures and full glTF semantic/raw buffers; container(s) differ"
                           if equivalent else "host-generated candidate only; not equivalent to cloud candidate"),
            "exact_sha_matches":same,"asset_sha256":actual,"decoded_texture_fingerprints":rgba,
            "matches_local_geometry_and_texture_pixels":equivalent,"glb_geometry_fingerprints":semantics,
            "asset_bytes":runtime,"model_checks":229,"canonical_cells":tiles,
            "preview_sha256":digest(out/"preview.png"),"visual_accepted":False,"game_registered":False}
    dest.mkdir(mode=0o700)
    shutil.copyfile(out/"preview.png",dest/"preview.png")
    (dest/"receipt.json").write_text(json.dumps(result,indent=2,sort_keys=True)+"\n",encoding="utf-8")
    print("CANONICAL_YELLOW_PERCH_PREVIEW 14/14; art acceptance pending")
    print(json.dumps(result,sort_keys=True))


if __name__ == "__main__":
    main()
