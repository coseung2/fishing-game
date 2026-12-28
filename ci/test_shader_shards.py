"""Synthetic contract/process tests; these do not render shaders."""
import copy
import importlib.util
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
import unittest

spec = importlib.util.spec_from_file_location("shards", Path(__file__).with_name("shader_shards.py"))
s = importlib.util.module_from_spec(spec)
spec.loader.exec_module(s)
COMMIT, TREE, RUN = "a" * 40, "c" * 40, "b" * 32
NAMES, MODES = s.inventory(s.ROOT / "fishing_3d")


def fixture(index):
    scope, paths = s.scope(COMMIT, RUN, index, NAMES)
    n = len(paths)
    skies, spatial, fog, canvas = [sum(MODES[p] == i for p in paths) for i in [3, 0, 4, 1]]
    frames = 12 + 2 * skies
    lines = [
        "SHADER_CHECK_PROGRESS elapsed_ms=1 start method=forward_plus display=X11 device=true",
        f"SHADER_CHECK_PROGRESS elapsed_ms=2 catalog files=191 inventory_sha256={s.CATALOG}",
        "SHADER_DIAG_SCOPE " + s.scope_text(scope),
        "SHADER_DIAG_RENDERER method=forward_plus driver=vulkan display=x11 device=true adapter=llvmpipe (LLVM)",
    ]
    def progress(text):
        lines.append("SHADER_CHECK_PROGRESS elapsed_ms=5 " + text)
    progress("scene_ready")
    for i, path in enumerate(paths, 1):
        progress(f"shader_begin {i}/{n} path={path}")
        progress(f"shader_setup {i}/{n} mode={MODES[path]} drawn={i} skipped=0")
    progress("splash_setup_begin")
    progress("splash_setup_done")
    progress(f"layout_ready drawn={n} skipped=0 skies={skies} spatial={spatial} fog={fog} canvas={canvas}")
    for i in range(1, frames+1):
        progress(f"frame_enter frame={i}")
        k = i // 2 - 1
        if 0 <= k < skies:
            progress(f"sky_switch frame={i} index={k}")
        if i < frames:
            progress(f"frame_post_draw event={i}")
    lines.append("SHADER_CHECK_TIME to frame 4 1 s, the other 16 frames 2 s")
    lines.append(f"SHADER_DIAG_PASS {s.scope_text(scope)} count={n} frames={frames} post_draw={frames-1}")
    return scope, paths, "\n".join(lines)+"\n"


class Contract(unittest.TestCase):
    def test_exact_partition(self):
        all_paths = []
        for index in range(1, 5):
            sc, paths, log = fixture(index)
            self.assertEqual(s.validate_log(log, sc, paths, MODES)["count"], [48,48,48,47][index-1])
            all_paths += paths
        self.assertEqual(all_paths, NAMES)
        self.assertEqual(len(set(all_paths)), 191)

    def test_bad_scopes(self):
        for i in (0, 5, -1, True, 1.0):
            with self.subTest(i=i), self.assertRaises(s.DiagnosticError):
                s.scope(COMMIT, RUN, i, NAMES)
        for names in [NAMES[:-1], [*NAMES[:-1],NAMES[0]], list(reversed(NAMES))]:
            with self.assertRaises(s.DiagnosticError):
                s.scope(COMMIT,RUN,1,names)
        with self.assertRaises(s.DiagnosticError):
            s.scope("x"*40,RUN,1,NAMES)

    def test_strict_logs(self):
        sc, paths, log = fixture(1)
        marker = next(x for x in log.splitlines() if x.startswith("SHADER_DIAG_PASS"))
        variants = {
            "early_error": "ERROR: compile\n"+log,
            "late_error": log+"ERROR: after marker\n",
            "duplicate_marker": log+marker+"\n",
            "missing_marker": log.replace(marker,""),
            "bad_scope": log.replace("start=0 end=48","start=1 end=49"),
            "wrong_run": log.replace(RUN,"e"*32),
            "wrong_commit": log.replace(COMMIT,"f"*40),
            "dummy": log.replace("display=x11 device=true","display=headless device=false"),
            "not_software": log.replace("llvmpipe (LLVM)","RTX"),
            "combined": log+"SHADER_CHECK forward_plus drawn=191 skipped=0 files=191\n",
            "inventory": log+"SHADER_CHECK_INVENTORY files=191 sha256=x\n",
            "wrong_path": log.replace(paths[0],paths[1]),
            "missing_path": re.sub(r"(?m)^.*shader_begin 1/48.*\n","",log),
            "skipped": log.replace("drawn=1 skipped=0","drawn=1 skipped=1"),
            "wrong_mode": log.replace(f"mode={MODES[paths[0]]} drawn=1 skipped=0","mode=99 drawn=1 skipped=0"),
            "missing_splash": log.replace("splash_setup_done",""),
            "wrong_frame": log.replace("frame_enter frame=2","frame_enter frame=99"),
            "no_draw": re.sub(r"(?m)^.*frame_post_draw.*\n","",log),
            "wrong_final_frame": log.replace("post_draw=","post_draw=0"),
            "duplicate_scope": log+next(x for x in log.splitlines() if x.startswith("SHADER_DIAG_SCOPE"))+"\n",
            "invalid_utf8": log+"\ufffd",
            "bad_layout": log.replace("layout_ready drawn=48","layout_ready drawn=47"),
            "missing_timing": re.sub(r"(?m)^SHADER_CHECK_TIME.*\n","",log),
        }
        for name, bad in variants.items():
            with self.subTest(name=name), self.assertRaises(s.DiagnosticError):
                s.validate_log(bad, sc, paths, MODES)

    def make_aggregate(self, out):
        for i in range(1,5):
            d=out/f"shard-{i}";d.mkdir()
            sc,paths,log=fixture(i)
            started={"schema":1,"state":"started","scope":sc,"tree":TREE,"engine":s.ENGINE,
                     "engine_sha256":s.ENGINE_SHA,"rss_limit_mib":6144,"timeout_s":600}
            pre={"timeout_s":600,"rss_sample_limit_mib":6144,"tracked_files":6442,"lfs":1804,
                 "disk_free":2*s.MIB*1024,"memory_headroom_bytes":8*1024*s.MIB,
                 "generated_sidecars_sha256":"d"*64,"icd_sha256":"e"*64,
                 "command":["xvfb-run","-a","-s","-screen 0 2048x1152x24","/fake/engine",
                 "--audio-driver","Dummy","--rendering-method","forward_plus","--rendering-driver","vulkan",
                 "--resolution","640x360","--script","tools/ShaderCheck.gd","--",f"--diagnostic-shard={i}",
                 f"--diagnostic-commit={COMMIT}",f"--diagnostic-run={RUN}",f"--diagnostic-catalog={s.CATALOG}"]}
            s.write_json(d/"started.json",started);s.write_json(d/"preflight.json",pre)
            (d/"shader.log").write_text(log)
            (d/"heartbeat.jsonl").write_text(json.dumps({"elapsed_s":0.1,"members":2,"rss_bytes_sum":100,
                                                      "peak_sample_rss":100,"log_bytes":2,"cpu_live_s":0.0})+"\n")
            receipt={"schema":1,"state":"pass","scope":sc,"tree":TREE,"engine":s.ENGINE,"engine_sha256":s.ENGINE_SHA,
                     "started_sha256":s.sha(d/"started.json"),"preflight_sha256":s.sha(d/"preflight.json"),
                     "process":{"reason":"exit","exit":0,"elapsed_s":2,"peak_sample_rss_bytes_sum":100,
                                "log_sha256":s.sha(d/"shader.log"),"heartbeat_sha256":s.sha(d/"heartbeat.jsonl")},
                     "evidence":s.validate_log(log,sc,paths,MODES)}
            s.write_json(d/"receipt.json",receipt)

    def test_aggregate_and_tampering(self):
        mutations=[
            ("missing",lambda d:(d/"shard-4").rename(d/"missing")),
            ("partial",lambda d:(d/"shard-4/receipt.json").unlink()),
            ("extra",lambda d:(d/"shard-5").mkdir()),
            ("raw_hash",lambda d:(d/"shard-2/shader.log").write_text("fake")),
            ("heartbeat_hash",lambda d:(d/"shard-2/heartbeat.jsonl").write_text("fake")),
            ("preflight_hash",lambda d:(d/"shard-2/preflight.json").write_text("{}")),
            ("forged_count",lambda d:self.edit(d/"shard-2/receipt.json",lambda x:x["evidence"].update(count=48-1))),
            ("forged_exit",lambda d:self.edit(d/"shard-2/receipt.json",lambda x:x["process"].update(exit=1))),
            ("wrong_run",lambda d:self.edit(d/"shard-2/receipt.json",lambda x:x["scope"].update(run="c"*32))),
            ("wrong_commit",lambda d:self.edit(d/"shard-2/receipt.json",lambda x:x["scope"].update(commit="c"*40))),
            ("replayed_shard",lambda d:(d/"shard-2/receipt.json").write_bytes((d/"shard-1/receipt.json").read_bytes())),
            ("forged_log_and_hash",lambda d:self.forge_log(d/"shard-2")),
        ]
        with tempfile.TemporaryDirectory() as td:
            out=Path(td);self.make_aggregate(out)
            agg=s.aggregate(out,COMMIT,RUN,TREE,NAMES,MODES)
            self.assertEqual(agg["files"],191)
            self.assertFalse(agg["combined_gate"])
        for name,mutate in mutations:
            with self.subTest(name=name), tempfile.TemporaryDirectory() as td:
                out=Path(td);self.make_aggregate(out);mutate(out)
                with self.assertRaises((s.DiagnosticError,OSError,KeyError,ValueError)):
                    s.aggregate(out,COMMIT,RUN,TREE,NAMES,MODES)

    @staticmethod
    def edit(path, mutate):
        val=json.loads(path.read_text());mutate(val);path.write_text(json.dumps(val))

    def forge_log(self,d):
        log=d/"shader.log";log.write_text(log.read_text()+"ERROR: fake receipt\n")
        self.edit(d/"receipt.json",lambda x:x["process"].update(log_sha256=s.sha(log)))

    def test_prepared_source_integrity(self):
        import hashlib, shutil
        old = s.ROOT
        with tempfile.TemporaryDirectory() as td:
            root=Path(td)/"repo";root.mkdir();project=root/"fishing_3d";project.mkdir()
            prepared=Path(td)/"prepared"
            data=b"synthetic fixture LFS content"
            (root/".gitattributes").write_text("*.bin filter=lfs\n")
            (project/"asset.bin").write_text("version https://git-lfs.github.com/spec/v1\noid sha256:"+hashlib.sha256(data).hexdigest()+f"\nsize {len(data)}\n")
            (project/"source.gd").write_text("extends Node\n")
            (project/"texture.png").write_bytes(b"fixture")
            (project/"texture.png.import").write_text('[remap]\nuid="uid://fixture"\n[params]\ncompress/mode=2\n')
            def git(*args):
                subprocess.run(["git",*args],cwd=root,check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
            git("init");git("config","user.email","fixture@example.invalid");git("config","user.name","fixture")
            git("-c","filter.lfs.process=","-c","filter.lfs.clean=cat","-c","filter.lfs.required=false","add",".")
            git("commit","-m","fixture")
            shutil.copytree(project,prepared)
            (prepared/"asset.bin").write_bytes(data)
            (prepared/"texture.png.import").write_text('[remap]\nuid="uid://generated"\n[params]\ncompress/mode=2\ncompress/high_quality_mode=0\n')
            (prepared/".godot/imported").mkdir(parents=True)
            (prepared/".godot/.gate-engine").write_text(s.ENGINE)
            (prepared/"override.cfg").write_text("[application]\nrun/flush_stdout_on_print=true\n[rendering]\ntextures/default_filters/anisotropic_filtering_level=0\n")
            try:
                s.ROOT=root
                self.assertEqual(s.verify_project(prepared)["lfs"],1)
                (prepared/"source.gd").write_text("extends RefCounted\n")
                with self.assertRaises(s.DiagnosticError):s.verify_project(prepared)
                (prepared/"source.gd").write_text("extends Node\n")
                (prepared/"asset.bin").write_bytes(b"X"*len(data))
                with self.assertRaises(s.DiagnosticError):s.verify_project(prepared)
                (prepared/"asset.bin").write_bytes(data)
                (prepared/"extra.gd").write_text("extends Node\n")
                with self.assertRaises(s.DiagnosticError):s.verify_project(prepared)
                (prepared/"extra.gd").unlink()
                (prepared/"texture.png.import").write_text('[remap]\nuid="uid://generated"\n[params]\ncompress/mode=1\n')
                with self.assertRaises(s.DiagnosticError):s.verify_project(prepared)
            finally:
                s.ROOT=old


class Process(unittest.TestCase):
    def run_case(self, code, expected, **kwargs):
        with tempfile.TemporaryDirectory() as td:
            d=Path(td)
            opts={"limit":2,"rss_mib":1024,"poll":.03,"heartbeat":.04,**kwargs}
            result=s.run_process([sys.executable,"-u","-c",code],d,dict(os.environ),d,**opts)
            self.assertEqual(result["reason"],expected)
            self.assertEqual(s.sha(d/"shader.log"),result["log_sha256"])
            self.assertEqual(s.sha(d/"heartbeat.jsonl"),result["heartbeat_sha256"])
            self.assertTrue((d/"heartbeat.jsonl").exists())
            return result,(d/"shader.log").read_text(errors="replace")

    def test_process_exit_and_error(self):
        a,log=self.run_case("print('stage');import time;time.sleep(.08);print('done')","exit")
        self.assertEqual(a["exit"],0);self.assertIn("done",log)
        b,log=self.run_case("print('ERROR: crash');raise SystemExit(7)","exit")
        self.assertEqual(b["exit"],7);self.assertIn("ERROR: crash",log)

    def test_timeout_partial(self):
        result,log=self.run_case("import os,time;os.write(1,b'partial');time.sleep(10)","timeout",limit=.2)
        self.assertLess(result["elapsed_s"],2);self.assertNotEqual(result["exit"],0);self.assertEqual(log,"partial")

    def test_rss_limit(self):
        result,_=self.run_case("import time;buf=bytearray(20*1024*1024);time.sleep(10)","rss_limit",rss_mib=1)
        self.assertGreater(result["peak_sample_rss_bytes_sum"],s.MIB)

    def test_unavailable_sample(self):
        self.run_case("import time;time.sleep(10)","resource_sample_unavailable",
                      sampler=lambda _:{"members":0,"rss_bytes_sum":0,"cpu_live_s":0})

    def test_log_limit(self):
        self.run_case("print('x'*4096);import time;time.sleep(.2)","log_limit",log_cap=1000)

    def test_descendant_cleanup(self):
        result,_=self.run_case("import subprocess,sys;subprocess.Popen([sys.executable,'-c','import time;time.sleep(10)'])",
                               "descendant_after_exit")
        self.assertLess(result["elapsed_s"],2)

    def test_user_sigterm(self):
        with tempfile.TemporaryDirectory() as td:
            d=Path(td)
            code=f"""
import importlib.util,os,sys
from pathlib import Path
sp=importlib.util.spec_from_file_location('s',{str(Path(s.__file__))!r});m=importlib.util.module_from_spec(sp);sp.loader.exec_module(m)
p=Path({str(d)!r})
result=m.run_process([sys.executable,'-u','-c','import os,time;print(os.getpid());time.sleep(20)'],p,dict(os.environ),p,20,1024,poll=.05,heartbeat=.05)
import json
(p/'result.json').write_text(json.dumps(result))
"""
            p=subprocess.Popen([sys.executable,"-c",code],stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True)
            raw=d/"shader.log"
            child=None;deadline=time.monotonic()+5
            while time.monotonic()<deadline and child is None:
                if raw.exists():
                    text=raw.read_text().strip()
                    if text.isdigit():child=int(text)
                time.sleep(.03)
            self.assertIsNotNone(child)
            p.terminate();p.communicate(timeout=5)
            result=json.loads((d/"result.json").read_text())
            self.assertEqual(result["reason"],"SIGTERM")
            stat=Path("/proc")/str(child)/"stat"
            self.assertTrue(not stat.exists() or stat.read_text().split(") ")[1][0]=="Z")


if __name__ == "__main__":
    unittest.main(verbosity=2)
