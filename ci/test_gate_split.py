"""CPU/synthetic contract tests only. No Godot real renderer or CI invocation."""
import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("gate", Path(__file__).with_name("godot_gate.py"))
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)
ROOT = Path(__file__).resolve().parent.parent
BASE = "02e3eb3314fb2d25dea0748b1e93e41f68e562d5"
MARK = r"(?m)^SHADER_CHECK forward_plus drawn=191 skipped=0 files=191$"
PASS = "SHADER_CHECK forward_plus drawn=191 skipped=0 files=191"


class Plan(unittest.TestCase):
    def test_exact_split_plan(self):
        all_plans = {}
        with contextlib.redirect_stdout(io.StringIO()):
            for mode in (*g.REQUIRED_PHASES, "shaders-export"):
                plan = []
                g.verify(ROOT, shaders=mode in ("shader-check", "look", "shaders-export"),
                         look=ROOT / "fixture-look" if mode in ("look", "shaders-export") else None,
                         only=mode, plan=plan)
                all_plans[mode] = plan
        shader = all_plans["shader-check"]
        self.assertEqual(len(shader), 3)
        self.assertEqual(shader[2]["limit"], 1648)
        self.assertEqual(shader[2]["markers"], [MARK])
        self.assertTrue(shader[2]["guarded_shader"])
        self.assertEqual(shader[2]["args"], ["--rendering-method","forward_plus","--rendering-driver","vulkan","--resolution","640x360","--script","tools/ShaderCheck.gd"])
        # Full combined visual legacy plan = exact shader + exact look + export
        # (version/import is independently repeated for the split).
        self.assertEqual([{**x,"guarded_shader":False} for x in shader] + all_plans["look"][2:] + all_plans["export"][2:], all_plans["shaders-export"])
        self.assertEqual(len(all_plans["tests"]), 3 + len(g.select_checks(ROOT/"fishing_3d")) + 2)
        self.assertEqual(len(all_plans["export"]), 3)

    def test_base_legacy_actual_call_contract(self):
        with tempfile.TemporaryDirectory() as td:
            d = Path(td)
            base_path = d/"base.py"
            base_path.write_bytes(subprocess.check_output(["git","show",BASE+":ci/godot_gate.py"],cwd=ROOT))
            spec = importlib.util.spec_from_file_location("base",base_path);base=importlib.util.module_from_spec(spec);spec.loader.exec_module(base)
            base.SHORE_PLACES=g.SHORE_PLACES  # module stored outside repo only for fixture
            records=[]
            for m in (base,g):
                work=d/"fixture";project=work/"fishing_3d";project.mkdir(parents=True,exist_ok=True)
                notice=project/m.DECOR_NOTICE;notice.parent.mkdir(exist_ok=True);notice.touch()
                log=[]
                def runner(_work,_env):
                    def run(*args,**kw):
                        o=project/"override.cfg";log.append((tuple(map(str,args)),kw,o.read_text() if o.exists() else None))
                        if args[0]=="--export-release":
                            f=Path(args[-1]);f.write_bytes(b"MZfixture");f.with_suffix(".pck").write_bytes(b"GDPCfixture")
                    return run
                desk=work/"windows"
                if desk.exists():
                    for f in desk.iterdir():f.unlink()
                    desk.rmdir()
                with patch.object(m,"runner",runner),patch.object(m,"select_checks",lambda _p:{"Example":r"PASS"}),patch.object(m,"shader_files",lambda _p:191),patch.object(m,"kit_asks",lambda _p:(True,True)),contextlib.redirect_stdout(io.StringIO()):
                    m.verify(work,shaders=True,look=work/"look")
                records.append(log)
            self.assertEqual(records[0],records[1])

    def test_workflow_graph_pin_and_fight(self):
        import yaml  # fixture runner only; production gate remains stdlib
        now=(ROOT/".github/workflows/godot-desktop.yml").read_text()
        before=subprocess.check_output(["git","show",BASE+":.github/workflows/godot-desktop.yml"],cwd=ROOT,text=True)
        a,b=[yaml.load(x,Loader=yaml.BaseLoader) for x in (now,before)]
        self.assertEqual(a["on"],b["on"])
        self.assertEqual(a["permissions"],b["permissions"])
        self.assertEqual(a["concurrency"],b["concurrency"])
        self.assertEqual(now.split("  # The tug fight experiment",1)[1],before.split("  # The tug fight experiment",1)[1])
        required=["trials","shader-check","look","windows-export"]
        self.assertEqual(a["jobs"]["verify"]["needs"],required)
        for name in required:
            job=a["jobs"][name]
            self.assertEqual(job["if"],b["jobs"]["trials"]["if"])
            self.assertEqual(job["runs-on"],"ubuntu-24.04")
            uploads=[x for x in job["steps"] if x.get("uses","").startswith("actions/upload-artifact")]
            self.assertTrue(uploads)
            for u in uploads:
                self.assertEqual(u["if"],"always()")
                self.assertEqual(u["with"]["if-no-files-found"],"error")
                self.assertIn("github.run_attempt",u["with"]["name"])
                self.assertNotRegex(u["with"]["path"],r"\.exe|\.pck")
        verify=a["jobs"]["verify"]
        self.assertIn("always()",verify["if"])
        self.assertIn("--verify-evidence",verify["steps"][-1]["run"])
        self.assertEqual(len([x for x in verify["steps"] if x.get("uses","").startswith("actions/download-artifact@d3f86a106a0bac45b974a628896c90dbdf5c8093")]),2)
        self.assertNotIn("tee",now)


class ImportSnapshot(unittest.TestCase):
    def make(self, d):
        seed, work, cache = d / "seed", d / "work", d / "cache"
        for root in (seed, work):
            (root / "fishing_3d/art").mkdir(parents=True)
            (root / "fishing_3d/art/a.glb.import").write_text("authored")
            (root / "fishing_3d/art/a.glb").write_bytes(b"source")
        p = seed / "fishing_3d"
        original = {k:g.file_sha(v) for k,v in g.recipes(p).items()}
        (p / "art/a.glb.import").write_text("canonical")
        for name in ["editor/filesystem_cache10", "imported/a.scn", "imported/a.md5"]:
            f = p / ".godot" / name
            f.parent.mkdir(parents=True, exist_ok=True)
            f.write_text(name)
        g.snapshot_import(seed, cache, original, "tree-A")
        return work, cache

    def test_independent_stage_writes_exact_derived_bytes_only(self):
        with tempfile.TemporaryDirectory() as t:
            d = Path(t); work, cache = self.make(d)
            g.restore_snapshot(work, cache, "tree-A")
            self.assertEqual((work/"fishing_3d/art/a.glb.import").read_bytes(), b"canonical")
            self.assertEqual((work/"fishing_3d/art/a.glb").read_bytes(), b"source")
            self.assertEqual((work/"fishing_3d/.godot/imported/a.scn").read_bytes(), b"imported/a.scn")
            self.assertTrue((cache/"data/imported/a.scn").is_file())
            with self.assertRaises(SystemExit): g.restore_snapshot(work, cache, "tree-A")

    def test_fail_closed_without_partial_restore(self):
        cases = ("engine","tree","schema","original","derived","truncated","missing","extra","data-bytes",
                 "data-deleted","data-extra","traversal","absolute-path","data-link","directory-link",
                 "recipe-link","manifest-link","duplicate-json","existing-destination","v1")
        for case in cases:
            with self.subTest(case=case), tempfile.TemporaryDirectory() as t:
                d = Path(t); work, cache = self.make(d)
                m = cache/"manifest.json"; j = json.loads(m.read_bytes())
                f = work/"fishing_3d/art/a.glb.import"; before = b"authored"
                sentinel = d/"untouched"; sentinel.write_bytes(b"sentinel")
                key = "art/a.glb.import"
                if case == "engine": j["build"] = "other"
                elif case == "tree": j["tree"] = "other"
                elif case == "schema": j["version"] = 1
                elif case == "original": before = b"edited"; f.write_bytes(before)
                elif case == "derived": j["recipes"][key][2] = "different"
                elif case == "missing": j["recipes"].pop(key)
                elif case in ("extra","traversal","absolute-path"):
                    j["recipes"][{"extra":"other.import","traversal":"../escape.import","absolute-path":str(sentinel)}[case]] = j["recipes"][key]
                elif case == "data-bytes": (cache/"data/imported/a.scn").write_bytes(b"other")
                elif case == "data-deleted": (cache/"data/imported/a.md5").unlink()
                elif case == "data-extra": (cache/"data/imported/b.scn").touch()
                elif case == "data-link":
                    z = cache/"data/imported/a.scn"; z.unlink(); z.symlink_to(sentinel)
                elif case == "directory-link": (cache/"data/other").symlink_to(d, target_is_directory=True)
                elif case == "recipe-link": f.unlink(); f.symlink_to(sentinel); before = b"sentinel"
                elif case == "existing-destination": (work/"fishing_3d/.godot").mkdir()
                if case == "truncated": m.write_bytes(b"{")
                elif case == "duplicate-json": m.write_text('{"version":1,'+json.dumps(j)[1:])
                elif case == "manifest-link": m.unlink(); m.symlink_to(sentinel)
                elif case == "v1": m.rename(cache/".gate-engine")
                else: m.write_text(json.dumps(j))
                with self.assertRaises(SystemExit): g.restore_snapshot(work, cache, "tree-A")
                self.assertEqual(f.read_bytes(), before)
                self.assertEqual(sentinel.read_bytes(), b"sentinel")
                self.assertFalse((work/"fishing_3d/.godot/imported/a.scn").exists())

    def test_workflow_one_seed_exact_only_and_unchanged_gate_limits(self):
        import yaml
        wf = yaml.load((ROOT/".github/workflows/godot-desktop.yml").read_text(), Loader=yaml.BaseLoader)
        jobs = wf["jobs"]; seed = jobs["import-seed"]; steps = seed["steps"]
        probe = next(s for s in steps if s.get("id") == "probe")
        self.assertEqual(probe["with"]["lookup-only"], "true")
        self.assertNotIn("restore-keys", probe["with"])
        self.assertIn("HEAD:fishing_3d", steps[1]["run"])
        self.assertEqual(steps[-1]["if"], "steps.probe.outputs.cache-hit != 'true'")
        self.assertIn("actions/cache/save@", steps[-1]["uses"])
        for name in jobs["verify"]["needs"]:
            self.assertEqual(jobs[name]["needs"], "import-seed")
            uses = [s for s in jobs[name]["steps"] if s.get("with",{}).get("path") == ".gate-import-v2"]
            self.assertEqual(len(uses),1); entry=uses[0]
            self.assertEqual(entry["with"]["key"], "${{ needs.import-seed.outputs.key }}")
            self.assertEqual(entry["with"]["fail-on-cache-miss"], "true")
            self.assertNotIn("restore-keys",entry["with"])
            self.assertIn("actions/cache/restore@",entry["uses"])
        for mode in g.REQUIRED_PHASES:
            plan=[]
            with contextlib.redirect_stdout(io.StringIO()):
                g.verify(ROOT, shaders=mode in ("shader-check","look"), only=mode,
                         look=ROOT/"fixture-look" if mode == "look" else None, plan=plan)
            self.assertEqual(plan[1]["args"], ["--import"]); self.assertEqual(plan[1]["limit"],600)


class Guard(unittest.TestCase):
    def test_effective_cgroup_ancestor_and_unavailable(self):
        with tempfile.TemporaryDirectory() as td:
            d=Path(td);proc=d/"proc";(proc/"self").mkdir(parents=True)
            (proc/"meminfo").write_text("MemAvailable:   14680064 kB\n")
            (proc/"self/cgroup").write_text("0::/team/leaf\n")
            mount=d/"cg";leaf=mount/"team"/"leaf";leaf.mkdir(parents=True)
            (proc/"self/mountinfo").write_text(f"29 24 0:26 / {mount} rw,nosuid - cgroup2 cgroup2 rw\n")
            (mount/"cgroup.controllers").write_text("cpuset cpu io memory pids\n")
            (mount/"memory.max").write_text("max")
            (mount/"team/memory.max").write_text(str(13*1024*g.MIB));(mount/"team/memory.current").write_text(str(g.MIB*1024))
            (leaf/"memory.max").write_text(str(15*1024*g.MIB));(leaf/"memory.current").write_text(str(512*g.MIB))
            m=g.memory_headroom(proc,mount)
            self.assertEqual(m["effective_available"],12*1024*g.MIB)
            (mount/"team/memory.current").write_text(str(4*1024*g.MIB))
            self.assertLess(g.memory_headroom(proc,mount)["effective_available"],g.SHADER_RSS_LIMIT+g.SHADER_RESERVE)
            (mount/"team/memory.max").unlink()
            with self.assertRaises(SystemExit):g.memory_headroom(proc,mount)

    def test_preflight_status_and_safe_diagnostics(self):
        with tempfile.TemporaryDirectory() as td:
            d=Path(td);proc=d/"proc";(proc/"self").mkdir(parents=True)
            (proc/"meminfo").write_text("MemAvailable: 14680064 kB\n")
            membership=proc/"self/cgroup"
            membership.write_text("0::/user-12345.slice/abcdef0123456789.scope\n")
            mount=d/"cg";leaf=mount/"user-12345.slice"/"abcdef0123456789.scope";leaf.mkdir(parents=True)
            (proc/"self/mountinfo").write_text(f"29 24 0:26 / {mount} rw,nosuid - cgroup2 cgroup2 rw\n")
            (mount/"cgroup.controllers").write_text("cpuset cpu io memory pids\n")
            for folder in (mount,leaf.parent,leaf):
                (folder/"memory.max").write_text("max")
            diag={}
            self.assertIsNone(g.memory_headroom(proc,mount,diag)["cgroup_available"])
            self.assertEqual(diag["cgroup_version"],"v2")
            self.assertEqual(diag["limits"][-1],{"path":"/","memory.max":"max","memory.current":None})
            self.assertNotIn("12345",json.dumps(diag))
            self.assertNotIn("abcdef0123456789",json.dumps(diag))
            self.assertEqual(diag["effective_available"],14*1024*g.MIB)
            original=g.memory_headroom
            def read(**kw):
                return original(proc,mount,**kw)
            def failed(status, reason=None):
                raw=d/(status+str(reason)+".raw");guard=d/(status+str(reason)+".jsonl")
                with patch.object(g,"memory_headroom",read),contextlib.redirect_stdout(io.StringIO()) as stdout:
                    with self.assertRaises(SystemExit):
                        g.stream_shader_check([sys.executable,"-c","raise Exception('must not launch')"],cwd=d,env=dict(os.environ),limit=2,marker=MARK,raw_path=raw,guard_path=guard,guarded=True)
                self.assertEqual(raw.stat().st_size,0)
                row=json.loads(guard.read_text())
                self.assertEqual(row["status"],status)
                self.assertIn("SHADER_MEMORY_PREFLIGHT",stdout.getvalue())
                if reason:self.assertEqual(row["failure"]["reason"],reason)
                return row
            (leaf/"memory.max").write_text(str(10*1024*g.MIB))
            (leaf/"memory.current").write_text(str(g.MIB))
            row=failed("insufficient")
            self.assertEqual(row["limits"][0]["memory.max"],str(10*1024*g.MIB))
            self.assertEqual(row["effective_available"],10*1024*g.MIB-g.MIB)
            (leaf/"memory.current").unlink()
            row=failed("unavailable","missing")
            self.assertEqual(row["host_available"],14*1024*g.MIB)
            self.assertTrue(row["failure"]["field"].endswith("/memory.current"))
            self.assertIsNone(row["effective_available"])
            (leaf/"memory.current").write_text("0")
            read_text=Path.read_text
            def denied(path,*args,**kwargs):
                if path == leaf/"memory.max":
                    raise PermissionError("private host detail")
                return read_text(path,*args,**kwargs)
            with patch.object(Path,"read_text",denied):
                row=failed("unavailable","unreadable")
                self.assertNotIn("private host detail",json.dumps(row))
            membership.write_text("5:memory:/user-12345.slice\n")
            row=failed("unavailable","v2_membership_absent")
            self.assertEqual(row["cgroup_version"],"v1")
            self.assertEqual(row["cgroup_path"],"/user-<id>.slice")
            self.assertEqual(row["limits"],[])

    def test_real_subprocess_guard_and_strict_markers(self):
        def available(**_):
            return {"effective_available":14*1024*g.MIB,"host_available":14*1024*g.MIB,"cgroup_available":None}
        variants=[
            ("true",f"print({PASS!r});import time;time.sleep(.15)",True),
            ("error",f"print('ERROR: compile');print({PASS!r});import time;time.sleep(.15)",False),
            ("duplicate",f"print({PASS!r});print({PASS!r});import time;time.sleep(.15)",False),
            ("missing","print('no marker');import time;time.sleep(.15)",False),
            ("signal",f"import os,signal;print({PASS!r});os.kill(os.getpid(),signal.SIGTERM)",False),
        ]
        for name,code,ok in variants:
            with self.subTest(name=name),tempfile.TemporaryDirectory() as td,patch.object(g,"memory_headroom",available),contextlib.redirect_stdout(io.StringIO()):
                d=Path(td);raw=d/"raw.log";guards=d/"guard.jsonl";cmd=[sys.executable,"-u","-c",code]
                if ok:
                    self.assertEqual(g.stream_shader_check(cmd,cwd=d,env=dict(os.environ),limit=3,marker=MARK,raw_path=raw,guard_path=guards,guarded=True),PASS)
                    g.verify_guard(guards,3)
                    self.assertEqual(json.loads(guards.read_text().splitlines()[0])["status"],"sufficient")
                else:
                    with self.assertRaises(SystemExit):g.stream_shader_check(cmd,cwd=d,env=dict(os.environ),limit=3,marker=MARK,raw_path=raw,guard_path=guards,guarded=True)
                self.assertTrue(raw.exists() and guards.exists())
        for stats in (None,{"members":1,"rss_bytes_sum":g.SHADER_RSS_LIMIT+1,"cpu_live_s":1,"godot_members":0,"godot_cpu_live_s":0,"godot_rss_bytes_sum":0}):
            with tempfile.TemporaryDirectory() as td,patch.object(g,"memory_headroom",available),patch.object(g,"shader_process_stats",lambda _:stats),contextlib.redirect_stdout(io.StringIO()):
                d=Path(td)
                with self.assertRaises(SystemExit):g.stream_shader_check([sys.executable,"-c","import time;time.sleep(5)"],cwd=d,env=dict(os.environ),limit=2,marker=MARK,raw_path=d/"raw",guard_path=d/"guard",guarded=True)
        with tempfile.TemporaryDirectory() as td,patch.object(g,"memory_headroom",lambda **_:{"effective_available":g.SHADER_RSS_LIMIT,"host_available":g.SHADER_RSS_LIMIT,"cgroup_available":None}),contextlib.redirect_stdout(io.StringIO()):
            d=Path(td)
            with self.assertRaisesRegex(SystemExit,"preflight"):
                g.stream_shader_check([sys.executable,"-c","raise Exception('must not launch')"],cwd=d,env=dict(os.environ),limit=2,marker=MARK,raw_path=d/"raw",guard_path=d/"guard",guarded=True)
            self.assertEqual((d/"raw").stat().st_size,0)

    def test_raw_timeout_and_parent_sigterm(self):
        with tempfile.TemporaryDirectory() as td:
            d=Path(td);raw=d/"raw"
            with self.assertRaisesRegex(SystemExit,"no exit"):
                g.logged_child([sys.executable,"-u","-c","import os,time;os.write(1,b'partial');time.sleep(10)"],d,dict(os.environ),.3,raw)
            self.assertEqual(raw.read_bytes(),b"partial")
            with self.assertRaisesRegex(SystemExit,"no exit"):
                g.stream_shader_check([sys.executable,"-u","-c","import os,time;os.write(1,b'partial');time.sleep(10)"],cwd=d,env=dict(os.environ),limit=.25,marker=MARK,raw_path=d/"shader")
            self.assertEqual((d/"shader").read_bytes(),b"partial")
        with tempfile.TemporaryDirectory() as td:
            d=Path(td)
            code=f"""
import importlib.util,sys,os
from pathlib import Path
p=Path({str(d)!r})
sp=importlib.util.spec_from_file_location('g',{str(Path(g.__file__))!r});m=importlib.util.module_from_spec(sp);sp.loader.exec_module(m)
m.logged_child([sys.executable,'-u','-c','import os,time;print(os.getpid());time.sleep(20)'],p,dict(os.environ),20,p/'raw')
"""
            p=subprocess.Popen([sys.executable,"-c",code],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
            deadline=time.monotonic()+5;child=None
            while time.monotonic()<deadline and child is None:
                if (d/"raw").exists():
                    raw=(d/"raw").read_text().strip()
                    if raw.isdigit():child=int(raw)
                time.sleep(.03)
            self.assertIsNotNone(child)
            p.terminate();p.communicate(timeout=5)
            self.assertEqual(p.returncode,143)
            stat=Path("/proc")/str(child)/"stat"
            self.assertTrue(not stat.exists() or stat.read_text().split(") ")[1][0]=="Z")


class Evidence(unittest.TestCase):
    identity={"head":"a"*40,"tree":"b"*40,"run":"123","attempt":"2","engine":g.BUILD}
    def make(self, out, look):
        look.mkdir()
        (look/"sample.png").write_bytes(b"\x89PNG\r\n\x1a\nfixture")
        plans={}
        for mode in g.REQUIRED_PHASES:
            p=out/f"gate-evidence-{mode}-2"
            with patch.object(g,"gate_identity",lambda:self.identity):
                ev=g.Evidence(p,mode)
            plan=g.step_plan(ROOT,look,{"XDG_DATA_HOME":str(ROOT/"data")},["--script","fixture"],marker=MARK if mode=="shader-check" else r"(?m)^OK$",stream_shader=mode=="shader-check",guarded_shader=mode=="shader-check")
            if mode=="look":plan["args"].append("$LOOK/sample.png")
            plans[mode]=[plan]
            raw=ev.begin(plan);raw.write_text((PASS if mode=="shader-check" else "OK")+"\n")
            guard=None
            if mode=="shader-check":
                guard=p/(raw.name+".resource.jsonl")
                guard.write_text(json.dumps({"kind":"preflight","effective_available":14*1024*g.MIB,"host_available":14*1024*g.MIB,"cgroup_available":None,"rss_limit":g.SHADER_RSS_LIMIT,"reserve":g.SHADER_RESERVE})+"\n"+
                                 json.dumps({"kind":"sample","rss_bytes_sum":100,"effective_available":14*1024*g.MIB,"host_available":14*1024*g.MIB,"cgroup_available":None,"members":2,"cpu_live_s":0.1,"elapsed_s":0.1})+"\n")
            ev.accept(raw,plan,guard)
            if mode=="look":ev.extra["look"]=g.look_files(look,ev.steps)
            if mode=="export":ev.extra["export"]={"EveningAngler.exe":{"bytes":100,"sha256":"a"*64,"format":"PE32+ x86-64"},"EveningAngler.pck":{"bytes":100,"sha256":"b"*64,"format":"GDPC v4 4.8.0"}}
            ev.finish(True)
        return plans

    def test_four_attempt_receipts_and_tampering(self):
        def edit(path,fn):
            x=json.loads(path.read_text());fn(x);path.write_text(json.dumps(x))
        mutations=[
            ("missing_phase",lambda out,look:(out/"gate-evidence-look-2").rename(out/"gate-evidence-look-1")),
            ("missing_receipt",lambda out,look:(out/"gate-evidence-tests-2/receipt.json").unlink()),
            ("mixed_attempt",lambda out,look:(out/"gate-evidence-tests-1").mkdir()),
            ("partial_rerun",lambda out,look:(out/"gate-evidence-shader-check-2").rename(out/"gate-evidence-shader-check-1")),
            ("failed",lambda out,look:edit(out/"gate-evidence-export-2/receipt.json",lambda x:x.update(state="failed"))),
            ("stale_attempt",lambda out,look:edit(out/"gate-evidence-tests-2/receipt.json",lambda x:x["identity"].update(attempt="1"))),
            ("different_head",lambda out,look:edit(out/"gate-evidence-tests-2/receipt.json",lambda x:x["identity"].update(head="c"*40))),
            ("missing_log",lambda out,look:(out/"gate-evidence-tests-2/0001.log").unlink()),
            ("raw_corrupt",lambda out,look:(out/"gate-evidence-tests-2/0001.log").write_text("bad")),
            ("missing_journal",lambda out,look:(out/"gate-evidence-tests-2/steps.jsonl").unlink()),
            ("wrong_plan",lambda out,look:edit(out/"gate-evidence-tests-2/receipt.json",lambda x:x["steps"][0]["plan"].update(markers=[]))),
            ("extra_raw",lambda out,look:(out/"gate-evidence-tests-2/extra.log").touch()),
            ("no_guard",lambda out,look:(out/"gate-evidence-shader-check-2/0001.log.resource.jsonl").unlink()),
            ("look_changed",lambda out,look:(look/"sample.png").write_bytes(b"\x89PNG\r\n\x1a\nchanged")),
            ("export_hash_missing",lambda out,look:edit(out/"gate-evidence-export-2/receipt.json",lambda x:x["extra"]["export"]["EveningAngler.pck"].update(sha256=""))),
        ]
        for name,mutate in [("valid",None),*mutations]:
            with self.subTest(name=name),tempfile.TemporaryDirectory() as td:
                d=Path(td);out=d/"out";look=d/"look";out.mkdir();plans=self.make(out,look)
                def planned(_work,shaders=False,look=None,only=None,evidence=None,plan=None):plan.extend(plans[only])
                if mutate:mutate(out,look)
                with patch.object(g,"verify",planned),patch.object(g,"gate_identity",lambda:self.identity),contextlib.redirect_stdout(io.StringIO()):
                    if mutate:
                        with self.assertRaises((SystemExit,OSError,ValueError,KeyError)):g.verify_evidence(out,look)
                    else:g.verify_evidence(out,look)

    def test_export_formats(self):
        with tempfile.TemporaryDirectory() as td:
            d=Path(td);exe=bytearray(100);exe[:2]=b"MZ";struct.pack_into("<I",exe,60,64);exe[64:68]=b"PE\0\0";struct.pack_into("<H",exe,68,0x8664);struct.pack_into("<H",exe,88,0x20b)
            (d/"EveningAngler.exe").write_bytes(exe);(d/"EveningAngler.pck").write_bytes(struct.pack("<4sIIII",b"GDPC",4,4,8,0)+b"fixture")
            self.assertEqual(g.export_metadata(d)["EveningAngler.exe"]["format"],"PE32+ x86-64")
            (d/"EveningAngler.pck").write_bytes(b"bad")
            with self.assertRaises(SystemExit):g.export_metadata(d)


    def test_cgroup_v2_true_root_and_fail_closed(self):
        def setup(td, *, mem_kb=15069112, mount_root="/", fstype="cgroup2",
                  controllers=True, root_max=None, mid_max="max", leaf_max="max",
                  mid_cur=None, mountinfo=True, dup_mount=False):
            proc = td / "proc"
            mount = td / "cgroup"
            leaf = mount / "system.slice/hosted-compute-agent.service"
            (proc / "self").mkdir(parents=True)
            leaf.mkdir(parents=True)
            (proc / "meminfo").write_text(f"MemAvailable:   {mem_kb} kB\n")
            (proc / "self/cgroup").write_text("0::/system.slice/hosted-compute-agent.service\n")
            if mountinfo:
                line = f"29 24 0:26 {mount_root} {mount} rw,nosuid - {fstype} cgroup2 rw\n"
                (proc / "self/mountinfo").write_text(line * (2 if dup_mount else 1))
            if controllers:
                (mount / "cgroup.controllers").write_text("cpuset cpu io memory pids\n")
            if root_max is not None:
                (mount / "memory.max").write_text(f"{root_max}\n")
            if mid_max is not None:
                (mount / "system.slice/memory.max").write_text(f"{mid_max}\n")
            if mid_cur is not None:
                (mount / "system.slice/memory.current").write_text(f"{mid_cur}\n")
            if leaf_max is not None:
                (leaf / "memory.max").write_text(f"{leaf_max}\n")
            return proc, mount

        # 1) GitHub-hosted ubuntu-24.04 shape: true v2 root missing memory.max,
        #    non-root leaf/mid "max", host MemAvailable 14.37 GiB -> allowed.
        with tempfile.TemporaryDirectory() as td:
            proc, mount = setup(Path(td))
            diag = {}
            res = g.memory_headroom(proc=proc, mount=mount, diagnostics=diag)
            self.assertEqual(res["host_available"], 15069112 * 1024)
            self.assertIsNone(res["cgroup_available"])
            self.assertEqual(res["effective_available"], 15069112 * 1024)
            root_row = next(r for r in diag["limits"] if r["path"] == "/")
            self.assertEqual(root_row["memory.max"], "not_applicable")
            self.assertEqual(root_row["memory.current"], "not_applicable")

        # 2) Finite ancestor limit -> effective_available bounded by ancestor.
        with tempfile.TemporaryDirectory() as td:
            proc, mount = setup(Path(td), mid_max=10 * 1024**3, mid_cur=2 * 1024**3)
            res = g.memory_headroom(proc=proc, mount=mount, diagnostics={})
            self.assertEqual(res["cgroup_available"], 8 * 1024**3)
            self.assertEqual(res["effective_available"], 8 * 1024**3)

        # 3) Partial/namespaced mount root != "/" -> fail closed.
        with tempfile.TemporaryDirectory() as td:
            proc, mount = setup(Path(td), mount_root="/docker/abc")
            diag = {}
            with self.assertRaises(SystemExit):
                g.memory_headroom(proc=proc, mount=mount, diagnostics=diag)
            self.assertEqual(diag["failure"]["field"], "cgroup2-hierarchy-root")

        # 3b) Partial/namespaced mount with readable finite root memory.max (20GiB)
        #     hiding a possible ancestor limit -> still fail closed!
        with tempfile.TemporaryDirectory() as td:
            proc, mount = setup(Path(td), mount_root="/docker/abc", root_max=20 * 1024**3)
            (mount / "memory.current").write_text(f"{1024**3}\n")
            diag = {}
            with self.assertRaises(SystemExit):
                g.memory_headroom(proc=proc, mount=mount, diagnostics=diag)
            self.assertEqual(diag["failure"]["field"], "cgroup2-hierarchy-root")

        # 4) Missing mountinfo -> fail closed.
        with tempfile.TemporaryDirectory() as td:
            proc, mount = setup(Path(td), mountinfo=False)
            with self.assertRaises(SystemExit):
                g.memory_headroom(proc=proc, mount=mount, diagnostics={})

        # 5) Duplicate/ambiguous mountinfo entries -> fail closed.
        with tempfile.TemporaryDirectory() as td:
            proc, mount = setup(Path(td), dup_mount=True)
            with self.assertRaises(SystemExit):
                g.memory_headroom(proc=proc, mount=mount, diagnostics={})

        # 6) Missing cgroup.controllers on root -> fail closed.
        with tempfile.TemporaryDirectory() as td:
            proc, mount = setup(Path(td), controllers=False)
            with self.assertRaises(SystemExit):
                g.memory_headroom(proc=proc, mount=mount, diagnostics={})

        # 6b) Apparent namespaced "/" carrying cgroup.events -> fail closed.
        with tempfile.TemporaryDirectory() as td:
            proc, mount = setup(Path(td))
            (mount / "cgroup.events").write_text("populated 1\nfrozen 0\n")
            with self.assertRaises(SystemExit):
                g.memory_headroom(proc=proc, mount=mount, diagnostics={})

        # 6c) Root cgroup.controllers lacking "memory" token -> fail closed.
        with tempfile.TemporaryDirectory() as td:
            proc, mount = setup(Path(td))
            (mount / "cgroup.controllers").write_text("cpuset cpu io pids\n")
            with self.assertRaises(SystemExit):
                g.memory_headroom(proc=proc, mount=mount, diagnostics={})

        # 7) Non-root ancestor missing memory.max -> fail closed.
        with tempfile.TemporaryDirectory() as td:
            proc, mount = setup(Path(td), mid_max=None)
            diag = {}
            with self.assertRaises(SystemExit):
                g.memory_headroom(proc=proc, mount=mount, diagnostics=diag)
            self.assertEqual(diag["failure"]["field"], "/system.slice/memory.max")

        # 8) Low host MemAvailable (8.96 GiB) -> still reported < 12 GiB minimum.
        with tempfile.TemporaryDirectory() as td:
            proc, mount = setup(Path(td), mem_kb=9395241)
            res = g.memory_headroom(proc=proc, mount=mount, diagnostics={})
            self.assertLess(res["effective_available"], g.SHADER_RSS_LIMIT + g.SHADER_RESERVE)


if __name__ == "__main__":
    unittest.main(verbosity=2)
