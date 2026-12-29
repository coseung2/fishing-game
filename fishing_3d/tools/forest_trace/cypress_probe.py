#!/usr/bin/env python3
"""Exact-source separate selected-bake materialization microbench; no product edits."""
import argparse,json,os,pathlib,subprocess,sys,tempfile,time,re
import forest_trace as guard
HERE=pathlib.Path(__file__).resolve().parent
SOURCE="1f1afd6443ab514485da5c084632d19e0b1b0723"
COPIED=("ProbeOps.gd","CypressBakeProbe.gd")
def install(root):
    root=guard.isolated_root(root,SOURCE)
    project=root/"fishing_3d"
    if guard.git(root,"status","--porcelain","--untracked-files=no"): raise ValueError("probe requires unpatched clean source worktree, not travel trace copy")
    for f,digest in json.loads(guard.read(HERE/"probe_sha256.json")).items():
        original=subprocess.check_output(["git","-C",str(root),"show",SOURCE+":fishing_3d/"+f]).decode("utf8").replace("\r\n","\n")
        if guard.sha(original)!=digest or guard.read(guard.safe_path(project,f))!=original: raise ValueError("probe source mismatch "+f)
    # Actual full bake fingerprint is validated independently by original Baked.for_place at runtime.
    dir_name="tools/forest_trace_probe/"
    allowed={"fishing_3d/"+dir_name+f for f in COPIED}|{"fishing_3d/"+dir_name+f+".uid" for f in COPIED}
    untracked=set(guard.git(root,"ls-files","--others","--exclude-standard").splitlines())
    if not untracked.issubset(allowed): raise ValueError("unrelated untracked files")
    for name in COPIED:
        path=guard.safe_path(project,dir_name+name)
        src=guard.read(HERE/name)
        if path.exists() and guard.read(path)!=src: raise ValueError("wrong existing probe "+name)
    folder=guard.safe_path(project,dir_name);folder.mkdir(parents=True,exist_ok=True)
    for name in COPIED:
        path=guard.safe_path(project,dir_name+name)
        if not path.exists(): path.write_text(guard.read(HERE/name),encoding="utf8",newline="\n")
    return project

def valid_record(row,repeats,bulk):
    if row.get("source")!=SOURCE or row.get("place")!="cypress_bayou" or not row.get("ok"): return False
    if not re.fullmatch(r"[0-9a-f]{64}",row.get("bake_key","")) or not re.fullmatch(r"[0-9a-f]{64}",row.get("bake_sha256","")): return False
    if row.get("measurement")!="standalone_worker_cpu_api_wall_only" or len(row.get("samples",[]))!=repeats: return False
    if not all(isinstance(row.get(k),int) and row[k]>0 for k in ("compressed_bytes","uncompressed_bytes")): return False
    for i,s in enumerate(row["samples"],1):
        if s.get("iteration")!=i or s.get("parts",0)<=0 or s.get("ground",{}).get("collision_children")!=1 or s.get("ground",{}).get("triangles",0)<=0: return False
        groups=s.get("shore_base_groups",[])
        expected={(k,b) for k in ("grass","sedge") for b in ([False,True] if bulk else [False])}
        if len(groups)!=len(expected) or {(g.get("kind"),g.get("bulk")) for g in groups}!=expected:return False
        for g in groups:
            if g.get("poses",0)<=0 or g.get("cells",0)<=0 or g.get("lod_slots")!=3*g["poses"] or g.get("batches")!=3*g["cells"]:return False
            if g["bulk"]:
                if g.get("buffer_calls")!=g["batches"] or g.get("buffer_bytes")!=g["lod_slots"]*48 or g.get("transform_calls")!=0:return False
            elif g.get("transform_calls")!=g["lod_slots"] or g.get("buffer_calls")!=0:return False
        if bulk:
            for k in ("grass","sedge"):
                a,b=[g for g in groups if g["kind"]==k]
                if any(a[field]!=b[field] for field in ("poses","cells","batches","lod_slots")):return False
    return True

def run(args):
    if os.name!="nt" and sys.platform!="linux": raise ValueError("Windows/Linux profile isolation only")
    if not 1<=args.repeats<=3 or not 1<=args.seconds<=60: raise ValueError("repeats 1..3, seconds 1..60")
    version=subprocess.check_output([args.godot,"--version"],text=True,timeout=10).strip()
    if not version.startswith("4.8.stable.official.6b1d9928d"): raise ValueError("stock exact Godot required")
    project=install(args.worktree)
    out=pathlib.Path(args.output).resolve();out.mkdir(parents=True,exist_ok=False)
    profile=pathlib.Path(tempfile.mkdtemp(prefix="forest-trace-profile-",dir=out))
    env=os.environ.copy()
    for k in ("APPDATA","LOCALAPPDATA","XDG_DATA_HOME","XDG_CONFIG_HOME","XDG_CACHE_HOME"): env[k]=str(profile)
    cmd=[args.godot,"--path",str(project),"--rendering-method","forward_plus","--audio-driver","Dummy","--script","res://tools/forest_trace_probe/CypressBakeProbe.gd","--","--probe-profile-root="+str(profile),"--probe-repeats="+str(args.repeats)]
    if args.bulk:cmd.append("--probe-bulk")
    begin=time.monotonic();timed_out=False
    with (out/"probe.log").open("wb") as log:
        proc=subprocess.Popen(cmd,env=env,stdout=log,stderr=subprocess.STDOUT)
        try:proc.wait(timeout=args.seconds)
        except subprocess.TimeoutExpired:
            timed_out=True;proc.terminate()
            try:proc.wait(timeout=2)
            except subprocess.TimeoutExpired:proc.kill();proc.wait()
    elapsed=time.monotonic()-begin
    rows=[]
    for line in (out/"probe.log").read_text(encoding="utf8",errors="replace").splitlines():
        if line.startswith("CYPRESS_BAKE_PROBE "):
            try: rows.append(json.loads(line.split(" ",1)[1]))
            except json.JSONDecodeError: pass
    ok=(not timed_out and elapsed<=args.seconds and proc.returncode==0 and len(rows)==1 and valid_record(rows[0],args.repeats,args.bulk))
    result={"success":ok,"elapsed_s":round(elapsed,3),"timeout":timed_out,"exit":proc.returncode,"requested_repeats":args.repeats,"bulk_optional":args.bulk,"raw":rows}
    (out/"probe-result.json").write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding="utf8")
    print(json.dumps({k:v for k,v in result.items() if k!="raw"}))
    return 0 if ok else 4

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("worktree");p.add_argument("--godot",required=True);p.add_argument("--output",required=True);p.add_argument("--repeats",type=int,default=2);p.add_argument("--seconds",type=int,default=60);p.add_argument("--bulk",action="store_true")
    try:sys.exit(run(p.parse_args()))
    except (OSError,ValueError,subprocess.CalledProcessError,KeyError) as e:
        print("ERROR:",e,file=sys.stderr);sys.exit(1)
