"""CPU/synthetic contract tests only. No Godot real renderer or CI invocation."""
import collections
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
# The gate as it was before the split (commit 02e3eb33), kept as files so a
# shallow clone can compare with it.
BASE = Path(__file__).resolve().parent / "fixtures" / "split_base"
MARK = r"(?m)^SHADER_CHECK forward_plus drawn=191 skipped=0 files=191$"
PASS = "SHADER_CHECK forward_plus drawn=191 skipped=0 files=191"


def yaml_workflow():
    import yaml
    return yaml.load((ROOT/".github/workflows/godot-desktop.yml").read_text(encoding="utf-8"), Loader=yaml.BaseLoader)["jobs"]


class Plan(unittest.TestCase):
    def test_exact_split_plan(self):
        all_plans = {}
        with contextlib.redirect_stdout(io.StringIO()):
            for mode in (*g.INDEPENDENT_PHASES, "shaders-export"):
                plan = []
                g.verify(ROOT, shaders=mode in ("shader-check", "look", *g.LOOK_SHARDS, "shaders-export"),
                         look=ROOT / "fixture-look" if mode in ("look", *g.LOOK_SHARDS, "shaders-export") else None,
                         only=mode, plan=plan)
                all_plans[mode] = plan
        shader = all_plans["shader-check"]
        self.assertEqual(len(shader), 7)
        self.assertEqual(shader[2]["args"][-1],"--gate-catalog")
        expected=list(g.checked_shader_paths(ROOT/"fishing_3d"))
        q,r=divmod(len(expected),4)
        self.assertEqual([len(x["group"]["paths"]) for x in shader[3:]], [q+(i<r) for i in range(4)])
        paths=[p for step in shader[3:] for p in step["group"]["paths"]]
        self.assertEqual(paths,expected)
        self.assertTrue(all(x["limit"]==1648 and x["guarded_shader"] for x in shader[3:]))
        self.assertTrue(all("SHADER_GROUP_PASS" in x["markers"][0] for x in shader[3:]))
        combined=all_plans["shaders-export"]
        self.assertEqual(combined[2]["markers"],[rf"(?m)^SHADER_CHECK forward_plus drawn={len(paths)} skipped=0 files={len(paths)}$"])
        self.assertEqual(combined[2]["limit"],120+8*len(paths))
        self.assertEqual(combined[3:],all_plans["look"][2:]+all_plans["export"][2:])
        # Exact command plan, not just PNG names: includes both non-PNG probes,
        # render settings, every marker, limit and output.
        canonical = lambda step: json.dumps(step, sort_keys=True)
        full = all_plans["look"]
        shards = [all_plans[mode] for mode in g.LOOK_SHARDS]
        for shard in shards:
            self.assertEqual(shard[:2], full[:2])
        self.assertEqual(collections.Counter(canonical(x) for x in full[2:]),
                         collections.Counter(canonical(x) for shard in shards for x in shard[2:]))
        for shard in shards:
            self.assertTrue(any(a.endswith(".png") for x in shard for a in x["args"]))
        look_job = yaml_workflow()["look"]
        self.assertEqual(look_job["strategy"]["fail-fast"], "false")
        self.assertEqual([f"look-{i}" for i in look_job["strategy"]["matrix"]["shard"]], list(g.LOOK_SHARDS))
        self.assertEqual(set(look_job["strategy"]["matrix"]), {"shard"})
        self.assertTrue(any("--only look-${{ matrix.shard }} --shaders --look" in x.get("run", "") for x in look_job["steps"]))
        for name in ("look", "gate-evidence-look"):
            self.assertTrue(any(x.get("with", {}).get("name") == name + "-${{ matrix.shard }}-${{ github.run_attempt }}" for x in look_job["steps"]))
        download = next(x for x in yaml_workflow()["verify"]["steps"] if x.get("with", {}).get("path") == "gate-look")
        self.assertEqual(download["with"]["pattern"], "look-*-${{ github.run_attempt }}")
        self.assertEqual(download["with"]["merge-multiple"], "false")
        self.assertEqual(len(all_plans["tests"]), 3 + len(g.select_checks(ROOT/"fishing_3d")) + 2)
        self.assertEqual(len(all_plans["export"]), 3)

    def test_base_legacy_actual_call_contract(self):
        with tempfile.TemporaryDirectory() as td:
            d = Path(td)
            base_path = d/"base.py"
            base_path.write_bytes((BASE/"godot_gate.py.txt").read_bytes())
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
            # Verbose is the only deliberate change to the old trial
            # invocations; keep their paths, order, marker and limit exact.
            current = []
            for args, kw, override in records[1]:
                is_trial = args[:1] == ("--script",) and args[1].startswith("tests/")
                self.assertEqual(args.count("--verbose"), int(is_trial))
                if is_trial:
                    args = tuple(a for a in args if a != "--verbose")
                current.append((args, kw, override))
            self.assertEqual(records[0], current)

    def test_workflow_graph_pin_and_fight(self):
        import yaml  # fixture runner only; production gate remains stdlib
        now=(ROOT/".github/workflows/godot-desktop.yml").read_text()
        before=(BASE/"godot-desktop.yml.txt").read_text(encoding="utf-8")
        a,b=[yaml.load(x,Loader=yaml.BaseLoader) for x in (now,before)]
        paths=b["on"]["pull_request"]["paths"]
        paths[paths.index("ci/godot_gate.py")]="ci/**"
        paths.insert(paths.index("fishing_3d/**")+1,"native/**")
        self.assertEqual(a["on"],b["on"])
        self.assertEqual(a["permissions"],b["permissions"])
        self.assertEqual(a["concurrency"],b["concurrency"])
        self.assertEqual(now.split("  # The tug fight experiment",1)[1],before.split("  # The tug fight experiment",1)[1])
        required=["trials","shader-check","look","windows-export"]
        self.assertEqual(a["jobs"]["verify"]["needs"],["native-core","contracts",*required])
        contracts=a["jobs"]["contracts"]
        self.assertEqual(contracts["if"],b["jobs"]["trials"]["if"])
        self.assertEqual(contracts["runs-on"],"ubuntu-24.04")
        self.assertEqual(contracts["steps"][0]["with"]["lfs"],"false")
        self.assertIn("ci/test_gate_split.py",contracts["steps"][-1]["run"])
        self.assertIn('[ "$CONTRACTS" = success ]',a["jobs"]["verify"]["steps"][0]["run"])
        self.assertIn("native-core", a["jobs"]["verify"]["needs"])
        self.assertIn('[ "$NATIVE_CORE" = success ]', a["jobs"]["verify"]["steps"][0]["run"])
        core = a["jobs"]["native-core"]
        self.assertTrue(any("cargo +1.93.1 test --release --locked" in x.get("run", "") for x in core["steps"]))
        self.assertTrue(any("cargo +1.101.0 build --release --locked --target x86_64-unknown-linux-gnu" in x.get("run", "") for x in core["steps"]))
        native_upload = next(x for x in core["steps"] if x.get("uses", "").startswith("actions/upload-artifact"))
        self.assertEqual(native_upload["with"]["name"], "native-fight-linux-${{ github.run_attempt }}")
        self.assertEqual(native_upload["with"]["if-no-files-found"], "error")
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
        self.assertEqual(len([x for x in verify["steps"] if x.get("uses","").startswith("actions/download-artifact@d3f86a106a0bac45b974a628896c90dbdf5c8093")]),3)
        self.assertNotIn("tee",now)


class TrialShards(unittest.TestCase):
    """Every gated trial runs in exactly one weighted CI shard."""
    def plan(self, only):
        steps = []
        with contextlib.redirect_stdout(io.StringIO()):
            g.verify(ROOT, only=only, plan=steps)
        return steps

    def test_each_trial_in_exactly_one_shard(self):
        trials = g.select_checks(ROOT / "fishing_3d")
        shards = [self.plan(only) for only in g.TEST_SHARDS]
        gated = lambda steps: [x for x in steps if x["args"][0] == "--script" and x["args"][1] != g.DECOR_NOTICE and g.native_proof_for(x["args"]) is None]
        ran = [x for steps in shards for x in gated(steps)]
        self.assertEqual(collections.Counter(x["args"][1] for x in ran),
                         collections.Counter(f"tests/{name}.gd" for name in trials))
        for x in ran:
            self.assertEqual(x["markers"], trials[Path(x["args"][1]).stem])
            self.assertEqual(x["limit"], 180)
            self.assertEqual(x["args"], ["--script", x["args"][1], "--verbose"])
        sizes = [len(gated(steps)) for steps in shards]
        self.assertTrue(all(sizes))
        weights = json.loads((ROOT/"ci/trial_timings.json").read_text())["seconds"]
        self.assertTrue(all(isinstance(v, (int, float)) and v > 0 for v in weights.values()))
        loads = [sum(weights.get(Path(x["args"][1]).stem, 30) for x in gated(steps)) + extra
                 for steps, extra in zip(shards, [30, 0, 0, 20], strict=True)]
        self.assertLessEqual(max(loads)-min(loads), max(weights.values()))
        # New declarations absent from history still run once; dictionary
        # insertion order cannot change the membership.
        new = {**trials, "UnseenFutureTrial": ["future proof"]}
        allocated = [g.shard_trials(new, mode) for mode in g.TEST_SHARDS]
        self.assertEqual(collections.Counter(n for a in allocated for n in a), collections.Counter(new.keys()))
        for mode, a in zip(g.TEST_SHARDS, allocated, strict=True):
            self.assertEqual(a, g.shard_trials(dict(reversed(list(new.items()))), mode))
        print("TRIAL_SHARDS", " ".join(f"{only}={n}" for only, n in zip(g.TEST_SHARDS, sizes)), f"total={len(trials)}")
        # The notice test's two phases run once, and each shard boots the game.
        full = self.plan("tests")
        notice = lambda steps: [x for x in steps if x["args"][:2] == ["--script", g.DECOR_NOTICE]]
        self.assertEqual(len(notice(full)), 2)
        for step in notice(full):
            self.assertEqual(step["args"][2:4], ["--verbose", "--"])
        self.assertEqual([x for steps in shards for x in notice(steps)], notice(full))
        for steps in shards:
            self.assertEqual(steps[:3], full[:3])
        proof = lambda steps: [x for x in steps if g.native_proof_for(x["args"]) is not None]
        native = proof(shards[0])
        self.assertEqual([x["args"] for x in native], [["--script", script, "--verbose", "--fixed-fps", "60", *extra]
                         for script, extra, _, _ in g.native_runtime_proofs(ROOT/"fishing_3d")])
        self.assertEqual([x["markers"] for x in native], [[marker] for _, _, marker, _ in g.native_runtime_proofs(ROOT/"fishing_3d")])
        self.assertEqual(shards[0][-len(native):], native)
        self.assertTrue(all(not proof(shard) for shard in shards[1:]))
        self.assertFalse(proof(full))

    def test_workflow_runs_all_shards_and_verify_waits(self):
        import yaml
        jobs = yaml.load((ROOT/".github/workflows/godot-desktop.yml").read_text(encoding="utf-8"), Loader=yaml.BaseLoader)["jobs"]
        job = jobs["trials"]
        self.assertEqual(job["strategy"]["fail-fast"], "false")
        self.assertEqual([f"tests-{n}" for n in job["strategy"]["matrix"]["shard"]], list(g.TEST_SHARDS))
        self.assertEqual(set(job["strategy"]["matrix"]), {"shard"})
        run = next(s for s in job["steps"] if "godot_gate.py" in s.get("run", ""))
        self.assertIn("--only tests-${{ matrix.shard }} ", run["run"])
        self.assertEqual(job["needs"], ["import-seed", "native-core"])
        self.assertIn("--native-fight-artifact", run["run"])
        download = next(s for s in job["steps"] if s.get("uses", "").startswith("actions/download-artifact"))
        self.assertEqual(download["if"], "matrix.shard == 1")
        self.assertEqual(download["with"]["name"], "native-fight-linux-${{ github.run_attempt }}")
        self.assertIn("--native-fight-artifact", jobs["verify"]["steps"][-1]["run"])
        upload = next(s for s in job["steps"] if s.get("uses", "").startswith("actions/upload-artifact"))
        self.assertEqual(upload["with"]["name"], "gate-evidence-tests-${{ matrix.shard }}-${{ github.run_attempt }}")
        self.assertIn("trials", jobs["verify"]["needs"])
        self.assertIn('[ "$TRIALS" = success ]', jobs["verify"]["steps"][0]["run"])



class TrialLeakDetails(unittest.TestCase):
    MARKER = r"(?m)^PROBE: 1 checks, 0 failures$"

    def run_fixture(self, raw, exit_code=0):
        output = io.StringIO()
        result = subprocess.CompletedProcess([], exit_code, stdout=raw)
        run = g.runner(ROOT, {})
        with patch.object(g.subprocess, "run", return_value=result) as child, contextlib.redirect_stdout(output):
            try:
                run("--script", "tests/Probe.gd", "--verbose", marker=self.MARKER)
            except SystemExit as error:
                failure = str(error)
            else:
                failure = None
        self.assertIn("--verbose", child.call_args.args[0])
        return output.getvalue(), failure

    def test_verbose_success_prints_only_marker(self):
        raw = "Loading resource: res://Probe.gd\n" + "PROBE: 1 checks, 0 failures\n" + "XR: Removed interface Native mobile\n"
        out, failure = self.run_fixture(raw)
        self.assertIsNone(failure)
        self.assertEqual(out.splitlines(), ["Godot --script tests/Probe.gd --verbose", "PROBE: 1 checks, 0 failures"])

    def test_failure_includes_leak_names_outside_tail(self):
        raw = ("PROBE: 1 checks, 0 failures\nERROR: 2 resources still in use at exit.\n"
               "Leaked instance: Resource:123 - Reference count: 1\n"
               "Resource still in use: res://gate_deliberate_leak_A.tres (Resource)\n"
               + "Orphan StringName: quiet\n" * 40
               + "Resource still in use: res://tail.tres (Resource)\n")
        out, failure = self.run_fixture(raw)
        self.assertIsNotNone(failure)
        self.assertIn("ERROR: 2 resources still in use at exit.", out)
        self.assertIn("Leaked instance: Resource:123", out)
        self.assertIn("res://gate_deliberate_leak_A.tres", out)
        self.assertEqual(out.count("res://tail.tres"), 1)
        self.assertEqual(out.count("Orphan StringName: quiet"), 29)

    def test_existing_exit_and_marker_rules_remain(self):
        for raw, code in (("PROBE: 1 checks, 0 failures\n", 7),
                          ("Loading resource: res://Probe.gd\n", 0),
                          ("PROBE: 1 checks, 0 failures\nSCRIPT ERROR: failed\n", 0)):
            with self.subTest(raw=raw, code=code):
                _, failure = self.run_fixture(raw, code)
                self.assertIsNotNone(failure)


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
        for name in (n for n in jobs["verify"]["needs"] if n not in ("contracts", "native-core")):
            self.assertEqual(jobs[name]["needs"], ["import-seed", "native-core"] if name == "trials" else "import-seed")
            uses = [s for s in jobs[name]["steps"] if s.get("with",{}).get("path") == ".gate-import-v2"]
            self.assertEqual(len(uses),1); entry=uses[0]
            self.assertEqual(entry["with"]["key"], "${{ needs.import-seed.outputs.key }}")
            self.assertEqual(entry["with"]["fail-on-cache-miss"], "true")
            self.assertNotIn("restore-keys",entry["with"])
            self.assertIn("actions/cache/restore@",entry["uses"])
        for mode in g.REQUIRED_PHASES:
            plan=[]
            with contextlib.redirect_stdout(io.StringIO()):
                g.verify(ROOT, shaders=mode in ("shader-check",*g.LOOK_SHARDS), only=mode,
                         look=ROOT/"fixture-look" if mode in g.LOOK_SHARDS else None, plan=plan)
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


def group_log(group):
    n=len(group["paths"]); modes=group["modes"]; skies=modes.count(3)
    seq=["start method=forward_plus display=X11 device=true",
         f"catalog files={group['total']} inventory_sha256={group['catalog']}"]
    rows=["Vulkan 1.4.318 - Forward+ - Using Device #0: Unknown - llvmpipe"]
    def push(items):
        rows.extend("SHADER_CHECK_PROGRESS elapsed_ms=1 "+x for x in items)
    push(seq)
    rows += ["SHADER_GROUP_SCOPE "+group["scope"], "SHADER_GROUP_RENDERER method=forward_plus driver=vulkan display=x11 device=true adapter=llvmpipe"]
    push(["scene_ready"])
    for i,(path,mode) in enumerate(zip(group["paths"],modes),1):
        push([f"shader_begin {i}/{n} path={path}", f"shader_setup {i}/{n} mode={mode} drawn={i} skipped=0"])
    push(["splash_setup_begin","splash_setup_done",f"layout_ready drawn={n} skipped=0 skies={skies} spatial={modes.count(0)} fog={modes.count(4)} canvas={modes.count(1)}"])
    frames=12+2*skies
    for i in range(1,frames+1):
        push([f"frame_enter frame={i}"])
        if 2<=i<2+2*skies:push([f"sky_switch frame={i} index={i//2-1}"])
        if i<frames:push([f"frame_post_draw event={i}"])
    rows += ["SHADER_CHECK_TIME to frame 4 1 s, the other 8 frames 1 s",
             f"SHADER_GROUP_PASS {group['scope']} count={n} frames={frames} post_draw={frames-1}"]
    return "\n".join(rows)+"\n"


class SequentialGroups(unittest.TestCase):
    def test_catalog_generated_content_and_balanced_growth(self):
        with tempfile.TemporaryDirectory() as t:
            project=Path(t)
            for i in range(3):(project/f"{i}.gdshader").write_text("shader_type spatial;")
            with self.assertRaises(SystemExit):g.checked_shader_paths(project)
        for n in (4,5,6,7,191,192,193,257):
            modes={f"res://{i:04d}.gdshader":i%5 for i in range(n)}
            paths=list(modes)
            groups=[g.group_plan(paths,modes,{"attempt":"1"},i) for i in range(1,5)]
            self.assertEqual([p for r in groups for p in r["paths"]],paths)
            sizes=[len(r["paths"]) for r in groups]
            self.assertGreater(min(sizes),0);self.assertLessEqual(max(sizes)-min(sizes),1)
            log=f"SHADER_CHECK_PROGRESS elapsed_ms=1 catalog files={n} inventory_sha256={g.catalog_digest(paths)}\nSHADER_GROUP_CATALOG "+json.dumps(paths)+"\n"
            self.assertEqual(g.catalog_paths(log,modes),paths)
            for raw in (log+log,log.replace(paths[0],"res://wrong.gdshader"),log.replace("CATALOG ","CATALOGX "),log+PASS+"\n",log.replace(g.catalog_digest(paths),"0"*64)):
                with self.assertRaises(SystemExit):g.catalog_paths(raw,modes)

    def test_group_strict_raw_mutations(self):
        modes=g.checked_shader_paths(ROOT/"fishing_3d");paths=list(modes)
        for i in range(1,5):
            grp=g.group_plan(paths,modes,{"attempt":"2"},i)
            raw=group_log(grp)
            plan={"group":grp,"markers":[r"(?m)^SHADER_GROUP_PASS .+$"],"stream_shader":True}
            g.strict_log(raw,plan)
            lines=raw.splitlines()
            begin=next(l for l in lines if "shader_begin " in l)
            setup=next(l for l in lines if "shader_setup " in l)
            draw=next(l for l in lines if "frame_post_draw " in l)
            scope=next(l for l in lines if l.startswith("SHADER_GROUP_SCOPE "))
            marker=lines[-1]
            changes={
                "duplicate_setup":raw.replace(setup,setup+"\n"+setup,1),"missing_setup":raw.replace(setup+"\n","",1),
                "wrong_path":raw.replace(begin,begin+"x",1),"extra_path":raw.replace(begin,begin+"\n"+begin,1),
                "error":raw+"ERROR: compile\n","utf8":raw+"\ufffd\n","duplicate_pass":raw+marker+"\n",
                "absent_pass":raw.replace(marker,""),"ambiguous_pass":raw+PASS+"\n","bare_combined":raw+"SHADER_CHECK\n","tab_combined":raw+"SHADER_CHECK\tforward_plus\n","unknown_group":raw+"SHADER_GROUP_WAT x\n",
                "no_frame":raw.replace(draw+"\n","",1),"wrong_device":raw.replace("device=true","device=false"),
                "wrong_adapter":raw.replace("llvmpipe","fakeGPU"),"stale_scope":raw.replace(scope,scope.replace(grp["identity"],"f"*64)),
                "short_draw":raw.replace(marker,marker.replace("post_draw=","post_draw=0")),
                "reorder":raw.replace(begin+"\n"+setup,setup+"\n"+begin,1),
                "skip":raw.replace("skipped=0","skipped=1",1),"missing_splash":raw.replace("splash_setup_done","no_splash"),
                "late_setup":raw+setup+"\n","missing_frame":raw.replace("frame_enter frame=1\n","frame_enter frame=99\n",1),
            }
            for name,changed in changes.items():
                with self.subTest(group=i,name=name),self.assertRaises(SystemExit):g.strict_log(changed,plan)

    def test_global_budget_and_union_receipts(self):
        paths=list(g.checked_shader_paths(ROOT/"fishing_3d"))
        info=g.group_summary(paths,613)
        g.valid_group_aggregate(info,paths,[140,151,106,215])
        for x,times in [(dict(info,wall_s=611),[140,151,106,215]),(dict(info,wall_s=1649),[140,151,106,215]),
                        (dict(info,simultaneous=True),[140,151,106,215]),(info,[140,151,106]),(dict(info,catalog="bad"),[140,151,106,215])]:
            with self.assertRaises(SystemExit):g.valid_group_aggregate(x,paths,times)

    def test_real_child_group_stop_paths(self):
        marker=r"(?m)^SHADER_GROUP_PASS fixture$"; row="SHADER_GROUP_PASS fixture"
        def available(**_):
            return {"effective_available":14*1024*g.MIB,"host_available":14*1024*g.MIB,"cgroup_available":None}
        good="import ctypes,time;ctypes.CDLL(None).prctl(15,b'Godot_fixture',0,0,0);time.sleep(1.2);print("+repr(row)+")"
        cases=[
            ("pass",good,True,3,None),
            ("nonzero",f"print({row!r});raise SystemExit(7)",False,3,None),
            ("error",f"print({row!r});print('ERROR: shader')",False,3,None),
            ("duplicate",f"print({row!r});print({row!r})",False,3,None),
            ("ambiguous",f"print({row!r});print({PASS!r})",False,3,None),
            ("bare_combined",f"print({row!r});print('SHADER_CHECK')",False,3,None),
            ("timeout","import time;time.sleep(2)",False,.12,None),
            ("rss","import time;time.sleep(2)",False,3,{"members":1,"cpu_live_s":0,"rss_bytes_sum":g.SHADER_RSS_LIMIT+1,"godot_members":1}),
            ("lingering",f"import subprocess,sys;subprocess.Popen([sys.executable,'-c','import time;time.sleep(10)'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);print({row!r})",False,3,None),
        ]
        for name,code,ok,limit,stats in cases:
            with self.subTest(name=name), tempfile.TemporaryDirectory() as t, contextlib.redirect_stdout(io.StringIO()):
                d=Path(t); common={"cwd":d,"env":os.environ.copy(),"limit":limit,"marker":marker,"guarded":True,"shard":True,"raw_path":d/"raw.log","guard_path":d/"guard.jsonl"}
                with patch.object(g,"memory_headroom",available):
                    def perform():
                        return g.stream_shader_check([sys.executable,"-c",code],**common)
                    if stats:
                        with patch.object(g,"shader_process_stats",return_value={**stats,"godot_cpu_live_s":0,"godot_rss_bytes_sum":stats["rss_bytes_sum"]}):
                            with self.assertRaises(SystemExit):perform()
                    elif ok:
                        self.assertEqual(perform(),row)
                        self.assertGreater(g.verify_guard(d/"guard.jsonl",3,shard=True),0)
                    else:
                        with self.assertRaises(SystemExit):perform()

    def test_async_shutdown_four_real_groups_and_subreaper_restoration(self):
        # Reproduce an EXIT trap that sends TERM but does not wait. These
        # are ordinary OS processes, never an Xvfb or shader pass claim.
        with tempfile.TemporaryDirectory() as t,contextlib.redirect_stdout(io.StringIO()):
            d=Path(t); child=d/"child.py"; wrapper=d/"wrapper.sh"
            child.write_text(
                "import os,pathlib,signal,time\n"
                "def term(*_):\n time.sleep(.10);raise SystemExit(0)\n"
                "signal.signal(signal.SIGTERM,term)\n"
                "pathlib.Path('ready').write_text(str(os.getpid()))\n"
                "while True:time.sleep(.05)\n")
            wrapper.write_text('#!/bin/sh\n"$1" "$2" </dev/null >/dev/null 2>&1 &\nkid=$!\ntrap \'kill "$kid" 2>/dev/null\' EXIT\nwhile test ! -f ready; do sleep .01; done\nprintf \'SHADER_GROUP_PASS fixture\\n\'\nexit "$3"\n')
            def available(**_):
                return {"effective_available":14*1024*g.MIB,"host_available":14*1024*g.MIB,"cgroup_available":None}
            original=g.child_subreaper()
            # This unrelated group must not be reaped or signalled by any
            # renderer cleanup. It is explicitly owned/cleaned by this test.
            unrelated=subprocess.Popen([sys.executable,"-c","import time;time.sleep(30)"],start_new_session=True)
            try:
                deadline=time.monotonic()+8
                with patch.object(g,"memory_headroom",available):
                    for number in range(1,6):
                        old_flag=int(number in (3,4))
                        g.child_subreaper(old_flag)
                        folder=d/str(number);folder.mkdir()
                        guard=folder/"resource.jsonl"
                        kwargs=dict(cwd=folder,env=os.environ.copy(),limit=3,absolute_deadline=deadline,
                                    marker=r"(?m)^SHADER_GROUP_PASS fixture$",raw_path=folder/"raw.log",
                                    guard_path=guard,guarded=True,shard=True,group_scope=f"fixture-{number}")
                        command=["sh",str(wrapper),sys.executable,str(child),"0" if number<5 else "7"]
                        if number<5:
                            self.assertEqual(g.stream_shader_check(command,**kwargs),"SHADER_GROUP_PASS fixture")
                        else:
                            with self.assertRaisesRegex(SystemExit,"exit 7"):
                                g.stream_shader_check(command,**kwargs)
                        self.assertEqual(g.child_subreaper(),old_flag)
                        self.assertIsNone(unrelated.poll(), "unrelated child was touched")
                        child_pid=int((folder/"ready").read_text())
                        # The real child was adopted and reaped by the gate:
                        # no surviving /proc entry, not an ignored zombie.
                        self.assertFalse((Path("/proc")/str(child_pid)/"stat").exists())
                        rows=[json.loads(x) for x in guard.read_text().splitlines()]
                        accepted=[x for x in rows if x["kind"]=="group_exit"]
                        self.assertEqual(len(accepted),1 if number<5 else 0)
                        if accepted:self.assertIs(accepted[0]["group_empty"],True)
            finally:
                unrelated.terminate();unrelated.wait(timeout=3)
                g.child_subreaper(original)

    def test_failed_wrapper_cleanup_when_sampler_cannot_see_descendant(self):
        # The real isolated wrapper creates an ordinary long-lived child with
        # no inherited pipes and exits 7. Hide only the post-wrapper sample,
        # not the kernel process group, reproducing the blind-sampler case.
        with tempfile.TemporaryDirectory() as t,contextlib.redirect_stdout(io.StringIO()):
            w=Path(t);(w/"fishing_3d").mkdir()
            marker=r"(?m)^SHADER_GROUP_PASS fixture$"
            actual_stats=g.shader_process_stats
            missed=[]; launched=[]
            def blind_after_wrapper_exit(group):
                if not (Path("/proc")/str(group)/"stat").exists():
                    missed.append(group)
                    return None
                return actual_stats(group)
            def available(**_):
                return {"effective_available":14*1024*g.MIB,"host_available":14*1024*g.MIB,"cgroup_available":None}
            modes=g.checked_shader_paths(ROOT/"fishing_3d")
            paths=list(modes)
            child_code="import time;time.sleep(60)"
            code=("import subprocess,sys,pathlib;child=subprocess.Popen([sys.executable,'-c',"+repr(child_code)+
                  "],stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL);"
                  "pathlib.Path('owned-child.pid').write_text(str(child.pid));"
                  "print('SHADER_GROUP_PASS fixture');raise SystemExit(7)")
            def runner(*_,**__):
                def run(*args,**kw):
                    if args[-1]=="--gate-catalog":
                        return f"SHADER_CHECK_PROGRESS elapsed_ms=1 catalog files={len(paths)} inventory_sha256={g.catalog_digest(paths)}\nSHADER_GROUP_CATALOG "+json.dumps(paths)
                    if "group" in kw:
                        launched.append(kw["group"]["number"])
                        g.stream_shader_check([sys.executable,"-c",code],cwd=w,env=os.environ.copy(),limit=3,
                            marker=marker,guarded=True,shard=True,raw_path=w/"raw.log",guard_path=w/"guard.jsonl")
                return run
            with patch.object(g,"runner",runner),patch.object(g,"checked_shader_paths",return_value=modes),patch.object(g,"select_checks",return_value={}),patch.object(g,"memory_headroom",available),patch.object(g,"shader_process_stats",blind_after_wrapper_exit):
                with self.assertRaisesRegex(SystemExit,"Renderer process group still exists|Shader cleanup resource sample unavailable"):
                    g.verify(w,shaders=True,only="shader-check")
            self.assertEqual(launched,[1])
            self.assertTrue(missed)
            self.assertTrue((w/"owned-child.pid").exists())
            child=int((w/"owned-child.pid").read_text())
            stat=Path("/proc")/str(child)/"stat"
            end=time.monotonic()+2
            while time.monotonic()<end:
                try:
                    fields=stat.read_text().rsplit(") ",1)[1].split()
                except FileNotFoundError:break
                if fields[0]=="Z":break
                time.sleep(.02)
            else:self.fail("Owned descendant remained alive after failed group cleanup")
            guard=[json.loads(x) for x in (w/"guard.jsonl").read_text().splitlines()]
            self.assertFalse(any(x["kind"]=="group_exit" for x in guard))
            diagnostic=[x for x in guard if x["kind"]=="cleanup_failure"]
            self.assertTrue(diagnostic)
            self.assertTrue(any(x.get("reason")=="sampler_unavailable" and any(m["pid"]==child and m["state"]!="Z" for m in x.get("members",[])) for x in diagnostic))

    def test_global_deadline_shared_and_stop_before_next(self):
        def run_fixture(bad):
            seen=[]
            def runner(*_,**__):
                def run(*args,**kw):
                    if args[-1]=="--gate-catalog":
                        m=g.checked_shader_paths(ROOT/"fishing_3d");p=list(m)
                        return f"SHADER_CHECK_PROGRESS elapsed_ms=1 catalog files={len(p)} inventory_sha256={g.catalog_digest(p)}\nSHADER_GROUP_CATALOG "+json.dumps(p)
                    if "group" in kw:
                        seen.append(kw)
                        if bad and len(seen)==2:raise SystemExit("fixture guard stop")
                return run
            with tempfile.TemporaryDirectory() as t:
                w=Path(t); (w/"fishing_3d").mkdir()
                modes=g.checked_shader_paths(ROOT/"fishing_3d")
                with patch.object(g,"runner",runner),patch.object(g,"checked_shader_paths",return_value=modes),patch.object(g,"select_checks",return_value={}):
                    if bad:
                        with self.assertRaises(SystemExit):g.verify(w,shaders=True,only="shader-check")
                    else:g.verify(w,shaders=True,only="shader-check")
            return seen
        done=run_fixture(False); failed=run_fixture(True)
        self.assertEqual(len(done),4); self.assertEqual(len(failed),2)
        self.assertTrue(all(x["deadline"]==done[0]["deadline"] and x["limit"]==1648 and x["guarded_shader"] for x in done))



def native_fixture(directory, identity):
    directory.mkdir()
    elf = bytearray(100)
    elf[:7] = b"\x7fELF\x02\x01\x01"
    struct.pack_into("<HHI", elf, 16, 3, 62, 1)
    struct.pack_into("<H", elf, 52, 64)
    library = directory / g.NATIVE_LIBRARY
    library.write_bytes(elf)
    manifest = {"schema": 1, **{k:identity[k] for k in ("head","tree","run","attempt")},
                "target":g.NATIVE_TARGET,"rust":g.NATIVE_RUST,"bytes":len(elf),"sha256":g.file_sha(library)}
    (directory / g.NATIVE_MANIFEST).write_text(json.dumps(manifest))
    return manifest


class NativeFight(unittest.TestCase):
    identity={"head":"a"*40,"tree":"b"*40,"run":"123","attempt":"2","engine":g.BUILD}

    def test_artifact_identity_digest_and_elf(self):
        for case in ("valid","missing","missing_manifest","extra","link","bad_size","corrupt",
                     "wrong_arch","wrong_type","wrong_class","wrong_endian","wrong_head","wrong_tree",
                     "wrong_run","wrong_attempt","wrong_target","wrong_rust","duplicate_key"):
            with self.subTest(case=case), tempfile.TemporaryDirectory() as td:
                d=Path(td)/"native";m=native_fixture(d,self.identity)
                library=d/g.NATIVE_LIBRARY;manifest=d/g.NATIVE_MANIFEST
                if case=="missing":library.unlink()
                elif case=="missing_manifest":manifest.unlink()
                elif case=="extra":(d/"untrusted.dll").touch()
                elif case=="link":library.rename(d.parent/"actual");library.symlink_to(d.parent/"actual")
                elif case=="bad_size":m["bytes"]+=1
                elif case=="corrupt":library.write_bytes(b"x"*100)
                elif case in ("wrong_arch","wrong_type","wrong_class","wrong_endian"):
                    b=bytearray(library.read_bytes())
                    if case=="wrong_arch":struct.pack_into("<H", b, 18, 183)
                    elif case=="wrong_type":struct.pack_into("<H", b, 16, 2)
                    elif case=="wrong_class":b[4]=1
                    else:b[5]=2
                    library.write_bytes(b);m["sha256"]=g.file_sha(library)
                elif case.startswith("wrong_"):m[case.removeprefix("wrong_")]="wrong"
                if manifest.exists():manifest.write_text(json.dumps(m) if case!="duplicate_key" else json.dumps(m)[:-1]+',"schema":1}')
                if case=="valid":self.assertEqual(g.native_artifact(d,self.identity),m)
                else:
                    with self.assertRaises(SystemExit):g.native_artifact(d,self.identity)

    def test_descriptor_and_isolated_registration(self):
        for case in ("valid","preexisting_native","preexisting_registration","unsafe_list","corrupt_after_verify"):
            with self.subTest(case=case),tempfile.TemporaryDirectory() as td:
                root=Path(td);d=root/"download";m=native_fixture(d,self.identity);work=root/"work"
                gd=work/"fishing_3d/.godot";gd.mkdir(parents=True)
                ext=gd/"extension_list.cfg";ext.write_bytes(b"res://other/extension.gdextension")
                if case=="preexisting_native":(gd.parent/"native").mkdir()
                elif case=="preexisting_registration":ext.write_bytes(b"res://native/fishing.gdextension\n")
                elif case=="unsafe_list":ext.unlink();ext.symlink_to(d/g.NATIVE_MANIFEST)
                elif case=="corrupt_after_verify":(d/g.NATIVE_LIBRARY).write_bytes(b"x"*100)
                with patch.object(g,"git",return_value=b'[configuration]\nentry_symbol = "fishing_init"\n[libraries]\nwindows.x86_64 = "res://native/fishing_godot.dll"\n'):
                    if case!="valid":
                        with self.assertRaises(SystemExit):g.stage_native(work,d,m)
                    else:
                        receipt=g.stage_native(work,d,m)
                        self.assertEqual(receipt,g.native_receipt(m))
                        self.assertEqual(ext.read_bytes(),b"res://other/extension.gdextension\nres://native/fishing.gdextension\n")
                        descriptor=gd.parent/"native/fishing.gdextension"
                        self.assertIn(b'linux.x86_64 = "res://native/libfishing_godot.so"',descriptor.read_bytes())
                        self.assertNotIn(b"windows.x86_64",descriptor.read_bytes())
                        self.assertEqual(g.file_sha(descriptor),receipt["descriptor_sha256"])
                        self.assertEqual(g.file_sha(gd.parent/"native"/g.NATIVE_LIBRARY),m["sha256"])

    def test_native_proofs_fail_closed(self):
        pass_lines=["CHECK_NATIVE ok abi=3","RUST_CI_SMOKE cases=1 checks=12 failures=0 abi=3 captures=1 species=crucian_carp","RATED_CI_SMOKE cases=1 checks=22 failures=0 abi=3 captures=1 species=pirarucu"]
        for (script,extra,marker,prefix),line in zip(g.NATIVE_PROOFS,pass_lines,strict=True):
            plan={"args":["--script",script,"--verbose","--fixed-fps","60",*extra],"markers":[marker],"stream_shader":False}
            for raw in (line+"\n",line+"\n"+line,line.replace("abi=3","abi=2"),line+"\nERROR: Native fail",
                        "Classic fallback\n","quiet exit 0\n",line+"\n"+prefix+" malformed"):
                with self.subTest(script=script,raw=raw):
                    if raw==line+"\n":self.assertEqual(g.strict_log(raw,plan),raw)
                    else:
                        with self.assertRaises(SystemExit):g.strict_log(raw,plan)
            # Local runner must reject a quiet bad exit even without receipt.
            with patch.object(g.subprocess,"run",return_value=subprocess.CompletedProcess([],0,stdout="quiet fallback")),contextlib.redirect_stdout(io.StringIO()):
                with self.assertRaises(SystemExit):g.runner(ROOT,{"XDG_DATA_HOME":str(ROOT/"data")})(*plan["args"],marker=marker)

    def test_trolling_matrix_no_quiet_or_retried_fallback(self):
        script,extra,marker,_=g.TROLL_MATRIX_PROOF
        plan={"args":["--script",script,"--verbose","--fixed-fps","60",*extra],"markers":[marker],"stream_shader":False}
        row={"species":"dotsaechi","rail":"stern","seed_index":0,"mode":"full_lake_60hz","status":"accepted",
             "native_result":"landed","native_time_s":30.2,"space_tick":20,"walk_m":0.6,
             "timely_open_water_net":True,"net_water":True,"journal_saved":True,
             "unsupported_ticks":0,"dry_nonhull_ticks":0,"dry_reach_ticks":0,"dry_net_ticks":0,"net_bad_frames":0,
             "landing_signals":1,"journal_before":0,"journal_after":1,"journal_sha256":"a"*64}
        summary={"rounds":1,"from":0,"rails":[0],"species":["dotsaechi"],"rows":1,"realized":1,"counts":{"accepted":1}}
        def logs(row=row,summary=summary,mode="TROLLING_NATIVE_LANDING_MATRIX_MODE ABI3_RUNTIME actual_abi=3"):
            return [mode,"TROLL_MATRIX "+json.dumps(row),"TROLL_MATRIX_SUMMARY "+json.dumps(summary),
                    "TROLLING_NATIVE_LANDING_MATRIX: 17 checks, 0 failures"]
        valid=logs()
        self.assertEqual(g.strict_log("\n".join(valid),plan),"\n".join(valid))
        mutations=[logs(mode="TROLLING_NATIVE_LANDING_MATRIX_MODE ABI2_RUNTIME actual_abi=2"),
                   valid[:1]+valid[2:],valid[:2]+[valid[1]]+valid[2:],
                   valid[:2]+["TROLL_MATRIX "+json.dumps({**row,"status":"failed"})]+valid[2:],
                   logs({**row,"status":"failed"}),logs({**row,"native_result":"line_break"}),
                   logs({**row,"space_tick":301}),logs({**row,"walk_m":2.1}),logs({**row,"dry_net_ticks":1}),
                   logs({**row,"journal_saved":False}),logs({**row,"journal_after":0}),
                   logs({**row,"landing_signals":True}),logs({**row,"seed_index":False}),
                   logs(summary={**summary,"rows":2}),logs(summary={**summary,"realized":2}),logs(summary={**summary,"counts":{"accepted":1,"setup_failed":1}}),
                   logs(summary={**summary,"rails":[False]}),valid[1:]+valid[:1]]
        for raw in mutations:
            with self.subTest(raw=raw),self.assertRaises(SystemExit):
                g.strict_log("\n".join(raw),plan)

    def test_activation_is_fail_closed(self):
        with tempfile.TemporaryDirectory() as td:
            d=Path(td);(d/"Angling.gd").write_text("extends Node\n");(d/"Camp.gd").write_text("extends Node\n")
            (d/"tests").mkdir()
            self.assertEqual(g.native_runtime_proofs(d),g.NATIVE_PROOFS)
            (d/"Angling.gd").write_text("func _native_troll_start(player,world):pass\n")
            with self.assertRaises(SystemExit):g.native_runtime_proofs(d)
            (d/"Angling.gd").write_text("func _native_troll_start(player,world):pass\nfunc _troll_native_context(world):pass\n")
            (d/"Camp.gd").write_text("func _troll_water(tr):pass\n")
            with self.assertRaises(SystemExit):g.native_runtime_proofs(d)
            (d/g.TROLL_MATRIX_PROOF[0]).touch()
            self.assertEqual(g.native_runtime_proofs(d),(*g.NATIVE_PROOFS,g.TROLL_MATRIX_PROOF))
            (d/"Camp.gd").write_text("extends Node\n")
            with self.assertRaises(SystemExit):g.native_runtime_proofs(d)

class Evidence(unittest.TestCase):
    identity={"head":"a"*40,"tree":"b"*40,"run":"123","attempt":"2","engine":g.BUILD}
    def make(self, out, look, manifest):
        look.mkdir()
        for mode in g.LOOK_SHARDS:
            directory = look/f"{mode}-2"
            directory.mkdir()
            # Real planned look filenames are populated below.
        plans={}
        for mode in g.REQUIRED_PHASES:
            p=out/f"gate-evidence-{mode}-2"
            with patch.object(g,"gate_identity",lambda:self.identity):
                ev=g.Evidence(p,mode)
            if mode=="shader-check":
                plans[mode]=[]
                g.verify(ROOT,shaders=True,only=mode,plan=plans[mode],identity=ev.identity)
                paths=list(g.checked_shader_paths(ROOT/"fishing_3d"))
                for i,plan in enumerate(plans[mode]):
                    raw=ev.begin(plan);guard=None
                    if i==0:raw.write_text(g.BUILD+"\n")
                    elif i==1:raw.write_text("imported\n")
                    elif i==2:raw.write_text(f"SHADER_CHECK_PROGRESS elapsed_ms=1 catalog files={len(paths)} inventory_sha256={g.catalog_digest(paths)}\nSHADER_GROUP_CATALOG "+json.dumps(paths)+"\n")
                    else:
                        raw.write_text(group_log(plan["group"]))
                        guard=p/(raw.name+".resource.jsonl")
                        rows=[{"kind":"preflight","effective_available":14*1024*g.MIB,"host_available":14*1024*g.MIB,"cgroup_available":None,"rss_limit":g.SHADER_RSS_LIMIT,"reserve":g.SHADER_RESERVE},
                              {"kind":"sample","rss_bytes_sum":100,"effective_available":14*1024*g.MIB,"host_available":14*1024*g.MIB,"cgroup_available":None,"members":2,"godot_members":1,"cpu_live_s":0.1,"elapsed_s":0.1},
                              {"kind":"group_exit","elapsed_s":1,"exit":0,"group_empty":True}]
                        guard.write_text("".join(json.dumps({**x,"group_scope":plan["group"]["scope"]})+"\n" for x in rows))
                    ev.accept(raw,plan,guard)
                ev.extra["shader_groups"]=g.group_summary(paths,5)
            elif mode in g.LOOK_SHARDS:
                # Exercise the actual path normalization and complete command
                # plans, not mocked miniature look plans. Outputs are fixtures.
                directory=look/f"{mode}-2"
                plans[mode]=[]
                g.verify(ROOT,shaders=True,look=directory,only=mode,plan=plans[mode])
                for plan in plans[mode]:
                    args=plan["args"]; lines=[]
                    if args==["--version"]:
                        lines=[g.BUILD]
                    elif "--script" in args:
                        script=args[args.index("--script")+1]
                        if script=="tools/fish/preview.gd":
                            lines=["PREVIEW fixture OK"]
                        elif script=="tools/scenery/nature_preview.gd":
                            lines=["NATURE_PREVIEW 1 pieces OK"]
                        elif script=="tools/scenery/plant_sway_preview.gd":
                            lines=["PLANT_SWAY 1 plants OK"]
                        elif script=="tools/scenery/place_kit_preview.gd":
                            place=args[args.index("++")+1]
                            n=int(g.kit_asks(place)[1])
                            lines=[f"PLACE_PREVIEW_SHALLOW {place} at=fixture depth=0.1 light=0.1 lit=0.1 peak=1",
                                   f"PLACE_PREVIEW_SWASH {place} at=fixture rise=1.0cm travel=1.0cm",
                                   f"PLACE_PREVIEW_HOLD {place} pieces={n} least=3 out=0 seen=0/1/1",
                                   f"PLACE_PREVIEW {place} cover=1 pieces={n} OK"]
                        elif script=="tools/scenery/shore_swash_preview.gd":
                            lines=[f"SHORE_SWASH {place} at=fixture rise=1.0cm travel=1.0cm" for place in g.SHORE_PLACES]
                            if "estuary_breakwater" in g.SHORE_PLACES:
                                lines.append("SHORE_CONTACT estuary_breakwater on terrain and swell")
                            lines.append(f"SHORE_SWASH {len(g.SHORE_PLACES)} places OK")
                        else:
                            self.assertEqual(script,"tools/scenery/water_ab_probe.gd")
                    for a in args:
                        if a.startswith("$LOOK/") and a.endswith(".png"):
                            (directory/a.removeprefix("$LOOK/")).write_bytes(b"\x89PNG\r\n\x1a\nfixture")
                    raw=ev.begin(plan);raw.write_text("\n".join(lines or ["fixture"])+"\n");ev.accept(raw,plan)
            elif mode==g.NATIVE_SHARD:
                plans[mode]=[]
                for (script,extra,marker,_),line in zip(g.NATIVE_PROOFS,("CHECK_NATIVE ok abi=3","RUST_CI_SMOKE cases=1 checks=13 failures=0 abi=3 captures=1 species=crucian_carp","RATED_CI_SMOKE cases=1 checks=7 failures=0 abi=3 captures=1 species=pirarucu"),strict=True):
                    plan=g.step_plan(ROOT,look,{"XDG_DATA_HOME":str(ROOT/"data")},["--script",script,"--verbose","--fixed-fps","60",*extra],marker=marker)
                    plans[mode].append(plan)
                    raw=ev.begin(plan);raw.write_text(line+"\n");ev.accept(raw,plan)
            else:
                plan=g.step_plan(ROOT,look,{"XDG_DATA_HOME":str(ROOT/"data")},["--script","fixture"],marker=r"(?m)^OK$")
                plans[mode]=[plan]
                raw=ev.begin(plan);raw.write_text("OK\n")
                ev.accept(raw,plan)
            if mode==g.NATIVE_SHARD:ev.extra["native_fight"]=g.native_receipt(manifest)
            if mode in g.LOOK_SHARDS:ev.extra["look"]=g.look_files(look/f"{mode}-2",ev.steps)
            if mode=="export":ev.extra["export"]={"EveningAngler.exe":{"bytes":100,"sha256":"a"*64,"format":"PE32+ x86-64"},"EveningAngler.pck":{"bytes":100,"sha256":"b"*64,"format":"GDPC v4 4.8.0"}}
            ev.finish(True)
        return plans

    def test_attempt_receipts_and_tampering(self):
        def edit(path,fn):
            x=json.loads(path.read_text());fn(x);path.write_text(json.dumps(x))
        mutations=[
            ("missing_phase",lambda out,look:(out/"gate-evidence-look-2-2").rename(out/"gate-evidence-look-2-1")),
            ("missing_shard",lambda out,look:(out/"gate-evidence-tests-2-2").rename(out.parent/"gone")),
            ("missing_receipt",lambda out,look:(out/"gate-evidence-tests-1-2/receipt.json").unlink()),
            ("mixed_attempt",lambda out,look:(out/"gate-evidence-tests-1-1").mkdir()),
            ("partial_rerun",lambda out,look:(out/"gate-evidence-shader-check-2").rename(out/"gate-evidence-shader-check-1")),
            ("failed",lambda out,look:edit(out/"gate-evidence-export-2/receipt.json",lambda x:x.update(state="failed"))),
            ("stale_attempt",lambda out,look:edit(out/"gate-evidence-tests-1-2/receipt.json",lambda x:x["identity"].update(attempt="1"))),
            ("different_head",lambda out,look:edit(out/"gate-evidence-tests-1-2/receipt.json",lambda x:x["identity"].update(head="c"*40))),
            ("missing_log",lambda out,look:(out/"gate-evidence-tests-1-2/0001.log").unlink()),
            ("raw_corrupt",lambda out,look:(out/"gate-evidence-tests-1-2/0001.log").write_text("bad")),
            ("missing_journal",lambda out,look:(out/"gate-evidence-tests-1-2/steps.jsonl").unlink()),
            ("native_receipt_missing",lambda out,look:edit(out/"gate-evidence-tests-1-2/receipt.json",lambda x:x["extra"].pop("native_fight"))),
            ("native_receipt_digest",lambda out,look:edit(out/"gate-evidence-tests-1-2/receipt.json",lambda x:x["extra"]["native_fight"]["manifest"].update(sha256="b"*64))),
            ("wrong_plan",lambda out,look:edit(out/"gate-evidence-tests-1-2/receipt.json",lambda x:x["steps"][0]["plan"].update(markers=[]))),
            ("extra_raw",lambda out,look:(out/"gate-evidence-tests-1-2/extra.log").touch()),
            ("no_guard",lambda out,look:(out/"gate-evidence-shader-check-2/0004.log.resource.jsonl").unlink()),
            ("missing_group",lambda out,look:edit(out/"gate-evidence-shader-check-2/receipt.json",lambda x:x["steps"].pop())),
            ("extra_group",lambda out,look:edit(out/"gate-evidence-shader-check-2/receipt.json",lambda x:x["steps"].append(x["steps"][-1]))),
            ("duplicate_group",lambda out,look:edit(out/"gate-evidence-shader-check-2/receipt.json",lambda x:x["steps"].__setitem__(-1,x["steps"][-2]))),
            ("wrong_scope",lambda out,look:edit(out/"gate-evidence-shader-check-2/receipt.json",lambda x:x["steps"][-1]["plan"]["group"].update(identity="c"*64))),
            ("global_budget",lambda out,look:edit(out/"gate-evidence-shader-check-2/receipt.json",lambda x:x["extra"]["shader_groups"].update(wall_s=1649))),

            ("look_changed",lambda out,look:next((look/"look-1-2").glob("*.png")).write_bytes(b"\x89PNG\r\n\x1a\nchanged")),
            ("look_missing_artifact",lambda out,look:(look/"look-2-2").rename(look/"look-2-1")),
            ("look_extra_artifact",lambda out,look:(look/"look-3-2").mkdir()),
            ("look_cross_shard",lambda out,look:next((look/"look-1-2").glob("*.png")).rename(look/"look-2-2/cross.png")),
            ("look_missing_shard",lambda out,look:(out/"gate-evidence-look-1-2").rename(out.parent/"gone")),
            ("trials_missing_fourth",lambda out,look:(out/"gate-evidence-tests-4-2").rename(out.parent/"gone")),
            ("export_hash_missing",lambda out,look:edit(out/"gate-evidence-export-2/receipt.json",lambda x:x["extra"]["export"]["EveningAngler.pck"].update(sha256=""))),
        ]
        for name,mutate in [("valid",None),*mutations]:
            with self.subTest(name=name),tempfile.TemporaryDirectory() as td:
                d=Path(td);out=d/"out";look=d/"look";out.mkdir();native=d/"native";manifest=native_fixture(native,self.identity);plans=self.make(out,look,manifest)
                real_verify=g.verify
                def planned(_work,shaders=False,look=None,only=None,evidence=None,plan=None,identity=None):
                    if only in g.LOOK_SHARDS:
                        return real_verify(_work,shaders=shaders,look=look,only=only,plan=plan,identity=identity)
                    plan.extend(plans[only])
                if mutate:mutate(out,look)
                with patch.object(g,"verify",planned),patch.object(g,"gate_identity",lambda:self.identity),contextlib.redirect_stdout(io.StringIO()):
                    if mutate:
                        with self.assertRaises((SystemExit,OSError,ValueError,KeyError)):g.verify_evidence(out,look,native)
                    else:g.verify_evidence(out,look,native)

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


class BakeDependencyContract(unittest.TestCase):
    def test_real_bake_dependency_coverage(self):
        spec = importlib.util.spec_from_file_location("bake_dependencies", Path(__file__).with_name("bake_dependencies.py"))
        deps = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(deps)
        project = ROOT / "fishing_3d"
        manifest = json.loads((project / "maps/bake_dependency_exceptions.json").read_text(encoding="utf-8"))
        errors = deps.audit(project, manifest)
        self.assertEqual(errors, [], "\n".join(errors))

    def test_bake_dependency_mutations_fail(self):
        spec = importlib.util.spec_from_file_location("bake_dependencies", Path(__file__).with_name("bake_dependencies.py"))
        deps = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(deps)
        project = ROOT / "fishing_3d"
        manifest = json.loads((project / "maps/bake_dependency_exceptions.json").read_text(encoding="utf-8"))
        with tempfile.TemporaryDirectory(prefix="bake-dependency-contract-") as folder:
            fixture = Path(folder)
            # Only scripts, no import cache, LFS models or generated bakes.
            for path in project.rglob("*.gd"):
                rel = path.relative_to(project)
                if any(part.startswith(".") for part in rel.parts): continue
                dst = fixture / rel
                dst.parent.mkdir(parents=True, exist_ok=True)
                dst.write_bytes(path.read_bytes())
                uid = path.with_suffix(".gd.uid")
                if uid.is_file(): dst.with_suffix(".gd.uid").write_bytes(uid.read_bytes())
            self.assertEqual(deps.audit(fixture, manifest), [])
            baked = fixture / "maps/Baked.gd"
            original = baked.read_text(encoding="utf-8")
            # An actual map ground dependency, removed from SHARED. No
            # exception exists for it and the real scanner must discover it.
            self.assertIn("'res://maps/MapBase.gd'", original)
            baked.write_text(original.replace("'res://maps/MapBase.gd',", "", 1), encoding="utf-8")
            errors = deps.audit(fixture, manifest)
            self.assertTrue(any("uncovered dependency res://maps/MapBase.gd" in x for x in errors), errors)
            baked.write_text(original, encoding="utf-8")
            # Exact incident regression: remove only Solgae's StreamCourse
            # key from the parsed source. Keep the physical Baked.gd intact.
            stream_course = "'res://maps/StreamCourse.gd',"
            self.assertEqual(original.count(stream_course), 1)
            reduced = original.replace(stream_course, "", 1)
            read_text = Path.read_text
            with patch.object(Path, "read_text", lambda path, *args, **kwargs:
                              reduced if path == baked else read_text(path, *args, **kwargs)):
                errors = deps.audit(fixture, manifest)
            self.assertIn("solgae_bend: uncovered dependency res://maps/StreamCourse.gd", errors)
            self.assertEqual(baked.read_text(encoding="utf-8"), original)
            # Reachability through an actual pre-existing script, not a
            # test-specific list returned by a stub. Comments/prose do not
            # create edges. The new dependency must be caught.
            source = fixture / "maps/MapBase.gd"
            baseline = source.read_text(encoding="utf-8")
            new_path = "res://maps/DependencyDriftProbe.gd"
            (fixture / "maps/DependencyDriftProbe.gd").write_text("extends RefCounted\n", encoding="utf-8")
            source.write_text(baseline + "\n# preload('" + new_path + "')\nvar __probe_text = 'example " + new_path + "'\n", encoding="utf-8")
            self.assertEqual(deps.audit(fixture, manifest), [])
            source.write_text(baseline + "\nconst DriftProbe = preload('" + new_path + "')\n", encoding="utf-8")
            errors = deps.audit(fixture, manifest)
            self.assertTrue(any("uncovered dependency " + new_path in x for x in errors), errors)
            source.write_text(baseline + "\nconst DriftAlias = 'DependencyDriftProbe.gd'\nfunc __drift_alias(): return load(DriftAlias)\n", encoding="utf-8")
            errors = deps.audit(fixture, manifest)
            self.assertTrue(any("uncovered dependency " + new_path in x for x in errors), errors)
            source.write_text(baseline + "\nfunc __drift(path): return load(path)\n", encoding="utf-8")
            self.assertTrue(any("unreviewed dynamic load" in x and "__drift" in x for x in deps.audit(fixture, manifest)))
            source.write_text(baseline, encoding="utf-8")
            # UID script path resolution is based on actual .gd.uid sidecars;
            # an unknown UID inheritance expression is not silently accepted.
            (fixture / "maps/DependencyDriftProbe.gd.uid").write_text("uid://driftprobe\n", encoding="utf-8")
            source.write_text(baseline + "\nconst DriftUID = preload('uid://driftprobe')\n", encoding="utf-8")
            errors = deps.audit(fixture, manifest)
            self.assertTrue(any("uncovered dependency " + new_path in x for x in errors), errors)
            source.write_text(baseline + "\nconst DriftUID = preload('uid://unknownprobe')\n", encoding="utf-8")
            self.assertTrue(any("unreviewed dynamic load" in x and "unknownprobe" in x for x in deps.audit(fixture, manifest)))
            source.write_text(baseline, encoding="utf-8")
            # A reviewed runtime-only path still contributes its transitive
            # class_name references: exceptions must not prune graph traversal.
            specimen = fixture / "Specimen.gd"
            specimen_baseline = specimen.read_text(encoding="utf-8")
            self.assertIn("res://Specimen.gd", manifest["common"])
            (fixture / "maps/DependencyDriftProbe.gd").write_text(
                "class_name DependencyDriftProbe\nextends RefCounted\n", encoding="utf-8")
            specimen.write_text(specimen_baseline + "\nvar __drift: DependencyDriftProbe\n", encoding="utf-8")
            errors = deps.audit(fixture, manifest)
            self.assertTrue(any("uncovered dependency " + new_path in x for x in errors), errors)
            specimen.write_text(specimen_baseline, encoding="utf-8")
            manifest["maps"].setdefault("sanbit_reservoir", {})[new_path] = "stale probe"
            self.assertTrue(any("stale local exception " + new_path in x for x in deps.audit(fixture, manifest)))


class BuilderDeferredContract(unittest.TestCase):
    def _scanner(self):
        spec = importlib.util.spec_from_file_location("deferred_resources", Path(__file__).with_name("deferred_resources.py"))
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        return module

    def test_actual_runtime_resource_constructors(self):
        scanner = self._scanner()
        project = ROOT / "fishing_3d"
        reviews = json.loads((project / scanner.MANIFEST).read_text(encoding="utf-8"))
        errors = scanner.audit(project, reviews)
        self.assertEqual(errors, [], "\n".join(errors))

    def test_literal_later_proves_only_its_own_lambda_body(self):
        scanner = self._scanner()
        # Synthetic lexical fixtures: no changes to the game or global
        # manifest; the actual source audit remains a separate test.
        cases = [
            ("inline", "later(func(): Label3D.new())", {}, {"Label3D": 1}),
            ("parenthesized", "w.later((func(): Label3D.new()))", {}, {"Label3D": 1}),
            ("trailing comma", "later(func(): Label3D.new(),)", {}, {"Label3D": 1}),
            ("Callable syntax", "later.call(func(): Label3D.new())", {}, {"Label3D": 1}),
            ("typed lambda", "later(func() -> void: Label3D.new())", {}, {"Label3D": 1}),
            ("multi-line", "later(func():\n\t\tLabel3D.new()\n\t)", {}, {"Label3D": 1}),
            ("sibling argument", "later(func(): Label3D.new(), NoiseTexture2D.new())",
             {"NoiseTexture2D": 1}, {"Label3D": 1}),
            ("ClassDB sibling argument", "later(func(): Label3D.new(), ClassDB.instantiate('NoiseTexture2D'))",
             {"NoiseTexture2D": 1}, {"Label3D": 1}),
            ("second lambda argument", "later(func(): Label3D.new(), func(): NoiseTexture2D.new())",
             {"NoiseTexture2D": 1}, {"Label3D": 1}),
            ("wrapped conditional", "later((func(): Label3D.new()) if true else Callable())",
             {"Label3D": 1}, {}),
            ("wrapped sibling argument", "later((func(): Label3D.new()), NoiseTexture2D.new())",
             {"NoiseTexture2D": 1}, {"Label3D": 1}),
            ("multi-line sibling", "later(func():\n\t\tLabel3D.new()\n\t, NoiseTexture2D.new())",
             {"NoiseTexture2D": 1}, {"Label3D": 1}),
            ("parameter default", "later(func(x=NoiseTexture2D.new()): Label3D.new())",
             {"NoiseTexture2D": 1}, {"Label3D": 1}),
            ("immediate call", "later((func(): Label3D.new()).call())", {"Label3D": 1}, {}),
            ("bound outer capture", "later((func(): Label3D.new()).bind(NoiseTexture2D.new()))",
             {"Label3D": 1, "NoiseTexture2D": 1}, {}),
            ("not first direct argument", "later([NoiseTexture2D.new(), func(): Label3D.new()])",
             {"Label3D": 1, "NoiseTexture2D": 1}, {}),
            ("nested worker callback", "later(func(): WorkerThreadPool.add_task(func(): Label3D.new()))",
             {"Label3D": 1}, {}),
            ("nested dedent", "later(func():\n\t\tvar cb=func():\n\t\t\tLabel3D.new()\n\t\tNoiseTexture2D.new()\n\t)",
             {"Label3D": 1}, {"NoiseTexture2D": 1}),
            ("nested direct later", "later(func(): later(func(): Label3D.new()))",
             {}, {"Label3D": 1}),
            ("constructor after call", "later(func(): Label3D.new()); NoiseTexture2D.new()",
             {"NoiseTexture2D": 1}, {"Label3D": 1}),
            ("comments and strings", "later(func():\n\t\t# ), NoiseTexture2D.new()\n\t\tvar s='Label3D.new()'\n\t\tLabel3D.new()\n\t)",
             {}, {"Label3D": 1}),
        ]
        for name, expression, unsafe, safe in cases:
            with self.subTest(name=name):
                found, deferred, _, issues = scanner.scan_source("func probe():\n\t"+expression+"\n")
                prefix = lambda records: {"probe|"+k:v for k,v in records.items()}
                self.assertEqual(found, prefix(unsafe))
                self.assertEqual(deferred, prefix(safe))
                self.assertEqual(issues, [])
        # Baked keep must never schedule later, even in a nested callback.
        _, _, _, issues = scanner.scan_source("func probe():\n\tkeep('x',func(): later(func(): Label3D.new()))\n")
        self.assertTrue(any("later inside keep callback" in e for e in issues), issues)
        self.assertTrue(any("deferred constructor inside keep callback" in e for e in issues), issues)

    def test_native_threaded_load_lexical(self):
        scanner = self._scanner()
        key = "probe|" + scanner.NATIVE_THREADED_LOAD
        blocked = [
            'ResourceLoader.load_threaded_request("res://asset.glb")',
            'ResourceLoader.load_threaded_request(\n\t\t"res://asset.glb"\n\t)',
            '(ResourceLoader\n\t\t. # continued member\n\t\tload_threaded_request("res://asset.glb"))',
            'ResourceLoader.\\\n\t\tload_threaded_request("res://asset.glb")',
            'var ask = ResourceLoader.load_threaded_request',
            'Callable(ResourceLoader, &"load_threaded_request").call("res://asset.glb")',
            'ResourceLoader.callv("load_threaded_request", ["res://asset.glb"])',
            'ResourceLoader[&"load_threaded_request"].call("res://asset.glb")',
            'later(func(): ResourceLoader.load_threaded_request("res://asset.glb"))',
        ]
        for expression in blocked:
            with self.subTest(expression=expression):
                found, deferred, sites, issues = scanner.scan_source("func probe():\n\t" + expression + "\n")
                self.assertEqual(found, {key: 1})
                self.assertEqual(sites[key]["line"], 2)
                self.assertEqual(deferred, {})
                self.assertEqual(issues, [])
        clean = """func probe():
    # ResourceLoader.load_threaded_request("res://asset.glb")
    var sample = 'ResourceLoader.load_threaded_request(path)'
    var multiline = \"\"\"ResourceLoader
    .load_threaded_request("res://asset.glb")\"\"\"
    var note = &"load_threaded_request"
    thread.start(ResourceLoader.load.bind("res://asset.glb"))
    ResourceLoader.load_threaded_get_status("res://asset.glb")
    other.load_threaded_request("not the engine singleton")
"""
        self.assertEqual(scanner.scan_source(clean), ({}, {}, {}, []))

    def test_native_threaded_load_wrapped_receiver(self):
        scanner = self._scanner()
        key = "probe|" + scanner.NATIVE_THREADED_LOAD
        blocked = [
            '(ResourceLoader).load_threaded_request("res://asset.glb")',
            '((ResourceLoader)).load_threaded_request("res://asset.glb")',
            '((ResourceLoader) as Object).load_threaded_request("res://asset.glb")',
            '((ResourceLoader as Object)).load_threaded_request("res://asset.glb")',
            '(ResourceLoader as Object).load_threaded_request',
            '(ResourceLoader as Object).call(&"load_threaded_request", "res://asset.glb")',
            '((ResourceLoader) as Object).call_deferred(&"load_threaded_request", "res://asset.glb")',
            '(ResourceLoader as Object).call_thread_safe("load_threaded_request", "res://asset.glb")',
            '((ResourceLoader as Object))[&"load_threaded_request"].call("res://asset.glb")',
            'Callable((ResourceLoader), "load_threaded_request")',
            'Callable((ResourceLoader as Object), &"load_threaded_request")',
            'Callable(ResourceLoader as Object, &"load_threaded_request")',
            'return (ResourceLoader as Object).callv("load_threaded_request", ["res://asset.glb"])',
            '(ResourceLoader\n\t\t as Object).load_threaded_request("res://asset.glb")',
            'var previous = 1\n\t(ResourceLoader).load_threaded_request("res://asset.glb")',
            'later(func(): (ResourceLoader as Object).load_threaded_request("res://asset.glb"))',
        ]
        for expression in blocked:
            with self.subTest(expression=expression):
                found, deferred, _, issues = scanner.scan_source("func probe():\n\t" + expression + "\n")
                self.assertEqual(found, {key: 1})
                self.assertEqual(deferred, {})
                self.assertEqual(issues, [])
        clean = [
            'other(ResourceLoader).load_threaded_request("not a proven singleton")',
            'other((ResourceLoader)).load_threaded_request("not a proven singleton")',
            'Callable(other(ResourceLoader), "load_threaded_request")',
            'other(ResourceLoader as Object).load_threaded_request("not a proven singleton")',
            '(ResourceLoader as Object).call("load", "res://asset.glb")',
            '(ResourceLoader).load_threaded_get("res://asset.glb")',
            'var description = "(ResourceLoader as Object).load_threaded_request(path)"',
            '# (ResourceLoader).load_threaded_request(path)',
            'other.ResourceLoader.load_threaded_request("not a proven singleton")',
        ]
        for expression in clean:
            with self.subTest(expression=expression):
                self.assertEqual(scanner.scan_source("func probe():\n\t" + expression + "\n"),
                                 ({}, {}, {}, []))

    def test_native_threaded_load_requires_exact_review(self):
        scanner = self._scanner()
        key = "existing|" + scanner.NATIVE_THREADED_LOAD
        call = 'ResourceLoader.load_threaded_request("res://asset.glb")'
        baseline = "func existing():\n\t" + call + "\n"
        _, _, sites, _ = scanner.scan_source(baseline)
        record = {"count": 1, "fingerprint": sites[key]["fingerprint"], "reason": "Known baseline call."}
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp)
            factory = project / "Reader.gd"
            factory.write_text(baseline, encoding="utf-8")
            empty = {"version": 1, "reviewed": {}}
            accepted = {"version": 1, "reviewed": {factory.name: {key: record}}}
            errors = scanner.audit(project, empty)
            self.assertTrue(any("unreviewed native threaded load " + key in x for x in errors), errors)
            self.assertEqual(scanner.audit(project, accepted), [])
            for dir_name in ("tests", "tools", ".godot"):
                folder = project / dir_name
                folder.mkdir()
                (folder / "Probe.gd").write_text(baseline, encoding="utf-8")
            self.assertEqual(scanner.audit(project, accepted), [])
            for title, mutated, marker in [
                ("comment and blank lines", "\n# unrelated comment\n" + baseline, None),
                ("second occurrence", baseline + "\t" + call + "\n", key + " x2"),
                ("same count resource change", baseline.replace("asset.glb", "other.glb"), key + " x1"),
                ("new function", baseline + "\nfunc new_site():\n\t" + call + "\n", "new_site|" + scanner.NATIVE_THREADED_LOAD),
                ("replacement reader", baseline.replace(call, "ResourceLoader.load('res://asset.glb')"), "stale constructor review path"),
            ]:
                with self.subTest(title=title):
                    factory.write_text(mutated, encoding="utf-8")
                    errors = scanner.audit(project, accepted)
                    if marker is None:
                        self.assertEqual(errors, [])
                    else:
                        self.assertTrue(any(marker in error for error in errors), errors)

    def test_builder_resource_mutations_fail(self):
        scanner = self._scanner()
        project = ROOT / "fishing_3d"
        # Mutate the actual known builder source, without writing the repo or
        # reducing scanner coverage of any other file.
        source = project / "maps/OpenSea.gd"
        baseline = source.read_text(encoding="utf-8")
        reviews = json.loads((project / scanner.MANIFEST).read_text(encoding="utf-8"))
        read_text = Path.read_text
        def audit_with(extra):
            with patch.object(Path, "read_text", lambda p, *a, **kw:
                              baseline+extra if p == source else read_text(p,*a,**kw)):
                return scanner.audit(project, reviews)
        self.assertEqual(audit_with("\n# NoiseTexture2D.new()\nconst __probe_text = 'Label3D.new()'\n"), [])
        for kind in sorted(scanner.DANGEROUS):
            with self.subTest(kind=kind):
                errors = audit_with(f"\nfunc __unsafe_worker():\n\treturn {kind}.new()\n")
                self.assertTrue(any("__unsafe_worker|"+kind in error for error in errors), errors)
        errors = audit_with("\nfunc __unsafe_deferred():\n\tcall_deferred(func(): Label3D.new())\n")
        self.assertTrue(any("__unsafe_deferred|Label3D" in e for e in errors), errors)
        errors = audit_with("\nfunc __unsafe_classdb():\n\treturn ClassDB.instantiate('NoiseTexture2D')\n")
        self.assertTrue(any("__unsafe_classdb|NoiseTexture2D" in e for e in errors), errors)
        self.assertEqual(audit_with("\nfunc __safe_worker():\n\tlater(func():\n\t\tvar label := Label3D.new()\n\t)\n"), [])
        errors = audit_with("\nfunc __unsafe_sibling():\n\tlater(func(): Label3D.new(), NoiseTexture2D.new())\n")
        self.assertTrue(any("__unsafe_sibling|NoiseTexture2D" in e for e in errors), errors)
        errors = audit_with("\nfunc __unsafe_keep():\n\tkeep('probe', func():\n\t\tlater(func(): Label3D.new())\n\t\treturn 0\n\t)\n")
        self.assertTrue(any("later inside keep callback" in e for e in errors), errors)
        # Exception counts aren't whole-file permission to add constructors.
        original = project / "Boot.gd"
        body = original.read_text(encoding="utf-8")
        changed = body.replace("var sheet := GradientTexture2D.new()", "var sheet := GradientTexture2D.new(); var extra := GradientTexture2D.new()", 1)
        self.assertNotEqual(body, changed)
        with patch.object(Path, "read_text", lambda p,*a,**kw: changed if p == original else read_text(p,*a,**kw)):
            errors = scanner.audit(project, reviews)
        self.assertTrue(any("Boot.gd" in e and "_show_cover|GradientTexture2D x2" in e for e in errors), errors)
        # Changing the same-count guarded function must also invalidate its
        # source proof, rather than turning the exception into a bypass.
        original = project / "maps/RockKit.gd"
        body = original.read_text(encoding="utf-8")
        changed = body.replace("OS.get_thread_caller_id()!=OS.get_main_thread_id()", "OS.get_thread_caller_id()==OS.get_main_thread_id()", 1)
        self.assertNotEqual(body, changed)
        with patch.object(Path, "read_text", lambda p,*a,**kw: changed if p == original else read_text(p,*a,**kw)):
            errors = scanner.audit(project, reviews)
        self.assertTrue(any("RockKit.gd" in e and "_attach_spray_ramp|GradientTexture1D x1" in e for e in errors), errors)


if __name__ == "__main__":
    unittest.main(verbosity=2)
