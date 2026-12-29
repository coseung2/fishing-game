#!/usr/bin/env python3
"""Exact-SHA, copy-only forest travel diagnostic, plus JSON log summary."""
import argparse, hashlib, json, pathlib, os, re, subprocess, sys, tempfile, time
HERE = pathlib.Path(__file__).resolve().parent
SHA = "4acde3a66a7b7959f3771fec862054b64243baa4"
TARGETS = ("tools/TravelTrace.gd", "tools/TravelQuick.gd")
def sha(s): return hashlib.sha256(s.encode("utf-8")).hexdigest()
def read(p): return p.read_text(encoding="utf-8")
def git(root,*arg): return subprocess.check_output(["git","-C",str(root),*arg], text=True).strip()
def patched(src, edits):
    for a,b in edits:
        if src.count(a)!=1: raise ValueError("nonunique source anchor "+repr(a[:100]))
        src=src.replace(a,b,1)
    return src
def full_commit(commit):
    # Branch names, abbreviated ids and revision expressions cannot pin evidence.
    if not isinstance(commit,str) or not re.fullmatch(r"[0-9a-f]{40}",commit): raise ValueError("commit must be exact lowercase 40-hex SHA")
    return commit
def isolated_root(path,commit):
    root=pathlib.Path(path).resolve()
    if root!=pathlib.Path(git(root,"rev-parse","--show-toplevel")).resolve(): raise ValueError("root required")
    if root.parent.name!="worktrees" or root.parent.parent.name!=".claude" or not (root/".git").is_file(): raise ValueError("isolated repo worktree required directly under .claude/worktrees")
    if git(root,"rev-parse","HEAD")!=full_commit(commit): raise ValueError("exact source SHA required; HEAD must equal --commit")
    return root
def safe_path(project,relative):
    path=project/relative
    if path.is_symlink() or not path.resolve().is_relative_to(project.resolve()): raise ValueError("unsafe diagnostic path "+relative)
    return path
def source_bundle(root,commit):
    edits=json.loads(read(HERE/"patches.json"))
    profiles=json.loads(read(HERE/"source_sha256.json"))
    originals={}
    for f in edits:
        originals[f]=subprocess.check_output(["git","-C",str(root),"show",commit+":fishing_3d/"+f]).decode("utf-8").replace("\r\n","\n")
    observed={name:sha(src) for name,src in originals.items()}
    # Exact known revision must match its reviewed manifest. Unknown revisions
    # may reuse a reviewed *complete* source bundle, never anchor-only matching.
    if commit in profiles:
        chosen=commit if observed==profiles[commit] else None
    else:
        chosen=next((label for label,expected in profiles.items() if observed==expected),None)
    if chosen is None:
        raise ValueError("unreviewed hook-source bundle; no install. hashes="+json.dumps(observed,sort_keys=True))
    changes={f:patched(originals[f],replacements) for f,replacements in edits.items()}
    return chosen, originals, changes
def target_script(name,commit):
    content=read(HERE/name)
    if name=="TravelTrace.gd":
        old='const SOURCE_SHA := "'+SHA+'"'
        if content.count(old)!=1: raise ValueError("trace source marker mismatch")
        content=content.replace(old,'const SOURCE_SHA := "'+full_commit(commit)+'"',1)
    return content
def install(args):
    commit=full_commit(args.commit)
    root=isolated_root(args.worktree,commit)
    project=root/"fishing_3d"
    markers=[safe_path(project,f) for f in TARGETS]
    if git(root,"status","--porcelain","--untracked-files=all"): raise ValueError("worktree is not clean (tracked or untracked)")
    if any(marker.exists() for marker in markers): raise ValueError("trace script already exists")
    profile, originals, changes=source_bundle(root,commit)
    for f,src in originals.items():
        if read(safe_path(project,f))!=src: raise ValueError("worktree source mismatch "+f)
    # Every source and script is checked before the first write.
    scripts={p:target_script(p.name,commit) for p in markers}
    print("source_commit",commit,"reviewed_bundle",profile)
    for f,src in changes.items(): print("fishing_3d/"+f,sha(src))
    if not args.apply:
        print("dry run only; pass --apply to write into isolated worktree"); return
    for f,src in changes.items():
        safe_path(project,f).write_text(src,encoding="utf-8",newline="\n")
    for marker,src in scripts.items(): marker.write_text(src,encoding="utf-8",newline="\n")
    print("Installed diagnostic only. No commit/push. Remove by discarding this diagnostic worktree.")
DURS={
    "cover_open":("cover_open_begin","cover_open_end"),
    "catalog_create":("catalog_create_begin","catalog_create_end"),
    "worker_make":("worker_make_begin","worker_make_end"),
    "bake_key":("bake_key_begin","bake_key_accepted"),
    "bake_read":("bake_read_begin","bake_bytes_read"),
    "bake_zstd":("bake_bytes_read","bake_zstd_end"),
    "bake_decode":("bake_zstd_end","bake_variant_end"),
    "join":("join_begin","join_end"),
    "old_retire":("retire_begin","keep_shaders_begin"),
    "keep_shaders":("keep_shaders_begin","keep_shaders_end"),
    "old_remove":("keep_shaders_end","old_remove_end"),
    "old_free":("old_remove_end","old_free_end"),
    "world_assign":("world_assign_begin","world_assign_end"),
    "add_ready":("add_ready_begin","add_ready_end"),
    "graphics_apply":("graphics_begin","graphics_end"),
    "arrive":("graphics_end","arrive_end"),
    "warmup":("arrive_end","warmup_end"),
    "menu_play":("menu_play_begin","menu_play_end"),
    "settle":("restore_render_pace_3d","cover_input_gate_open"),
    "fade":("cover_input_gate_open","fade_done"),
}
def bake_metrics(events):
    t={e["name"]:e["us"]/1000 for e in events}
    def span(a,b):
        return round(t[b]-t[a],3) if a in t and b in t and t[b]>=t[a] else None
    return {
        "bake_file_io_ms":span("bake_io_begin","bake_bytes_read"),
        "bake_zstd_ms":span("bake_bytes_read","bake_zstd_end"),
        "bake_variant_ms":span("bake_zstd_end","bake_variant_end"),
        "post_bake_build_wall_ms":span("bake_parts","worker_make_end"),
        "worker_make_ms":span("worker_make_begin","worker_make_end"),
        "bake_keep_aggregate":next((e["detail"] for e in events if e["name"]=="bake_keep_aggregate"),None),
        # Per-API/engine materialization measurements need a separate validated diagnostic.
        "mesh_creation_ms":None,"mm_assignment_ms":None,"collision_creation_ms":None,
    }

def summarize(args):
    records=[]
    commit=full_commit(args.commit)
    for log in args.logs:
        for line in pathlib.Path(log).read_text(encoding="utf-8-sig",errors="replace").splitlines():
            if "FOREST_TRAVEL_TRACE " not in line: continue
            rec=json.loads(line.split("FOREST_TRAVEL_TRACE ",1)[1]); events=rec["events"]
            if rec.get("source")!=commit: raise ValueError("different SHA")
            times={}
            duplicates=[]
            for e in events:
                if e["name"] in times and e["name"]!="settle_logical": duplicates.append(e["name"])
                times.setdefault(e["name"], e["us"]/1000)
            row={"file":log,"commit":commit,"from":rec["from"],"to":rec["to"]}
            for label,(a,b) in DURS.items():
                row[label+"_ms"]=round(times[b]-times[a],2) if a in times and b in times and times[b]>=times[a] else None
            for n in ("covered_post_draw","new_3d_pre_draw","new_3d_post_draw","fading_post_draw","fade_done","uncovered_post_draw","cover_input_gate_open","first_w_move","w_event_lake","w_event_blocked_cover"):
                row[n+"_ms"]=times.get(n)
            row["bake_parts"]=next((e["detail"] for e in events if e["name"]=="bake_parts"),None)
            row["bake_valid"]=bool(row["bake_parts"] and "bake_key_rejected" not in times)
            row["duplicate_markers"]=duplicates
            row["settle_frames"]=[e["detail"] for e in events if e["name"]=="settle_logical"]
            row["quick"]=bool(rec.get("quick",False))
            row.update(bake_metrics(events))
            row["valid_trace"]=not duplicates and row["bake_valid"] and all(row[k+"_ms"] is not None for k in (*DURS,"covered_post_draw","new_3d_pre_draw","new_3d_post_draw","fade_done","uncovered_post_draw")) and (row["quick"] or row["first_w_move_ms"] is not None) and row["settle_frames"]==list(range(1,7))
            records.append(row)
    print(json.dumps(records,ensure_ascii=False,indent=2))
    if not records: return 2
    return 0 if all(r["valid_trace"] for r in records) else 3
def check_worktree(root,commit=SHA):
    commit=full_commit(commit)
    root=isolated_root(root,commit)
    project=root/"fishing_3d"
    profile, originals, changes=source_bundle(root,commit)
    actual=set(git(root,"diff","--name-only","HEAD").splitlines())
    wanted={"fishing_3d/"+f for f in originals}
    if actual!=wanted: raise ValueError("unexpected dirty paths: "+str(actual^wanted))
    untracked=set(git(root,"ls-files","--others","--exclude-standard").splitlines())
    allowed={"fishing_3d/"+f for f in TARGETS} | {"fishing_3d/"+f+".uid" for f in TARGETS}
    if not untracked.issubset(allowed): raise ValueError("unexpected untracked paths: "+str(untracked-allowed))
    for f,src in changes.items():
        if read(safe_path(project,f))!=src: raise ValueError("wrong instrumented source "+f)
    for target in TARGETS:
        if read(safe_path(project,target))!=target_script(pathlib.Path(target).name,commit): raise ValueError("wrong diagnostic "+target)
    print("source_commit",commit,"reviewed_bundle",profile)
    return project
def run_quick_process(exe, project, out, src, dst, rounds, seconds, commit=SHA):
    commit=full_commit(commit)
    # Never reuse a test profile. Keep all child config/cache in the new profile.
    out=pathlib.Path(out).resolve()
    out.mkdir(parents=True,exist_ok=False)
    profile=pathlib.Path(tempfile.mkdtemp(prefix="forest-trace-profile-",dir=out)).resolve()
    env=os.environ.copy()
    for k in ("APPDATA","LOCALAPPDATA","XDG_DATA_HOME","XDG_CONFIG_HOME","XDG_CACHE_HOME"):
        env[k]=str(profile)
    cmd=[*(list(exe) if isinstance(exe,(list,tuple)) else [str(exe)]),"--path",str(project),"--rendering-method","forward_plus","--resolution","1920x1080","--audio-driver","Dummy","--","--trace-quick="+dst,"--trace-source="+src,"--trace-roundtrips="+str(rounds),"--trace-profile-root="+str(profile)]
    begin=time.monotonic(); timed_out=False
    with (out/"quick.log").open("wb") as log:
        proc=subprocess.Popen(cmd,env=env,stdout=log,stderr=subprocess.STDOUT)
        try: proc.wait(timeout=seconds)
        except subprocess.TimeoutExpired:
            timed_out=True; proc.terminate()
            try: proc.wait(timeout=2)
            except subprocess.TimeoutExpired: proc.kill(); proc.wait()
    elapsed=time.monotonic()-begin
    # Each done leg is flushed after completion; incomplete last line ignored.
    rows=[]
    progress=profile/"quick-progress.jsonl"
    if progress.exists():
        for line in progress.read_text(encoding="utf-8",errors="replace").splitlines():
            try: rows.append(json.loads(line))
            except json.JSONDecodeError: break
    legs=[r for r in rows if r.get("kind")=="leg"]
    verified=0
    for i,r in enumerate(legs):
        frm,to=(src,dst) if i%2==0 else (dst,src)
        if r.get("completed_legs")!=i+1 or r.get("from")!=frm or r.get("to")!=to: break
        trace=r.get("trace",{})
        if trace.get("source")!=commit or not trace.get("quick") or trace.get("from")!=frm or trace.get("to")!=to: break
        events=trace.get("events",[])
        marks={e["name"]:e for e in events if isinstance(e,dict) and "name" in e}
        if not all(n in marks for n in ("bake_key_accepted","bake_variant_end","bake_parts","fade_done","uncovered_post_draw","cover_input_gate_open")) or marks.get("bake_key_rejected") or not marks["bake_parts"].get("detail"): break
        if [e["detail"] for e in events if e.get("name")=="settle_logical"]!=list(range(1,7)): break
        verified+=1
    final=rows[-1] if rows and rows[-1].get("kind")=="final" else {}
    success=not timed_out and elapsed<=seconds and proc.returncode==0 and final.get("success") is True and verified==rounds*2 and len(legs)==verified
    leg_times=[]
    for row in legs[:verified]:
        m={e["name"]:e["us"]/1000 for e in row["trace"]["events"]}
        leg_times.append({"from":row["from"],"to":row["to"],"input_gate_ms":m.get("cover_input_gate_open"),"uncovered_post_draw_ms":m.get("uncovered_post_draw"),"new_3d_post_draw_ms":m.get("new_3d_post_draw"),**bake_metrics(row["trace"]["events"])})
    result={"commit":commit,"leg_times":leg_times,"source":src,"destination":dst,"requested_roundtrips":rounds,"completed_roundtrips":verified//2,"completed_legs":verified,"elapsed_s":round(elapsed,3),"timeout":timed_out,"exit":proc.returncode,"success":success,"profile":str(profile),"legs":legs,"warmups":[r for r in rows if r.get("kind")=="warmup"],"final":final,"proof":"quick detects uncovered draw callback; not OS presentation or W response"}
    (out/"quick-result.json").write_text(json.dumps(result,indent=2,ensure_ascii=False),encoding="utf8")
    print(json.dumps({k:v for k,v in result.items() if k not in ("legs","warmups")},ensure_ascii=False))
    return 0 if success else 4
def quick(args):
    if os.name!="nt" and sys.platform!="linux": raise ValueError("quick launcher profile isolation only configured for Windows/Linux")
    commit=full_commit(args.commit)
    project=check_worktree(args.worktree,commit)
    if not 1<=args.roundtrips<=20 or not 1<=args.seconds<=60: raise ValueError("roundtrips 1..20; timeout 1..60s")
    allowed={"sanbit_reservoir","mist_valley","solgae_bend","estuary_breakwater","cypress_bayou","fuji_lake","amazon_blackwater","casimbu_riffle","tidal_flat","open_sea","jeju_rocks"}
    src=args.source or ("tidal_flat" if args.destination=="sanbit_reservoir" else "sanbit_reservoir")
    if src==args.destination or src not in allowed or args.destination not in allowed: raise ValueError("invalid/identical source and destination")
    v=subprocess.check_output([args.godot,"--version"],text=True,timeout=10).strip()
    if not v.startswith("4.8.stable.official.6b1d9928d"): raise ValueError("stock 4.8 exact engine required, got "+v)
    return run_quick_process(args.godot,project,args.output,src,args.destination,args.roundtrips,args.seconds,commit)

def main():
    p=argparse.ArgumentParser(description=__doc__); sub=p.add_subparsers(dest="cmd",required=True)
    a=sub.add_parser("install"); a.add_argument("worktree");a.add_argument("--apply",action="store_true"); a.add_argument("--commit",default=SHA)
    b=sub.add_parser("summarize");b.add_argument("logs",nargs="+"); b.add_argument("--commit",default=SHA)
    q=sub.add_parser("quick");q.add_argument("worktree");q.add_argument("destination");q.add_argument("roundtrips",type=int);q.add_argument("--source");q.add_argument("--godot",required=True);q.add_argument("--output",required=True);q.add_argument("--seconds",type=int,default=60); q.add_argument("--commit",default=SHA)
    args=p.parse_args()
    try:
        if args.cmd=="install": install(args); return 0
        if args.cmd=="quick": return quick(args)
        return summarize(args)
    except (ValueError,OSError,subprocess.CalledProcessError,KeyError) as e:
        print("ERROR:",e,file=sys.stderr);return 1
if __name__=="__main__": sys.exit(main())
