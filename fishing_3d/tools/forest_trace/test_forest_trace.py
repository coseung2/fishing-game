"""Synthetic launcher tests: never launches Godot or reads a user profile."""
import contextlib, io, json, pathlib, sys, tempfile, unittest
import forest_trace as f

FAKE = r'''
import os, pathlib, json, sys, time
args=dict(x[2:].split("=",1) for x in sys.argv if x.startswith("--trace-") and "=" in x)
root=pathlib.Path(args["trace-profile-root"])
assert os.environ["APPDATA"]==str(root) and os.environ["XDG_DATA_HOME"]==str(root)
src=args["trace-source"]; dst=args["trace-quick"]
with (root/"quick-progress.jsonl").open("w",encoding="utf8") as out:
    count=int(args["trace-roundtrips"])*2
    for i in range(count):
        frm,to=(src,dst) if i%2==0 else (dst,src)
        names=["bake_key_accepted","bake_variant_end","bake_parts","fade_done","uncovered_post_draw","cover_input_gate_open"]
        events=[dict(name=n,us=100000,detail=3 if n=="bake_parts" else None) for n in names]
        events += [dict(name="settle_logical",us=10+i,detail=i) for i in range(1,7)]
        trace=dict(source="4acde3a66a7b7959f3771fec862054b64243baa4",quick=True,from_=frm,to=to,events=events);trace["from"]=trace.pop("from_")
        row=dict(kind="leg",completed_legs=i+1,to=to,trace=trace);row["from"]=frm
        out.write(json.dumps(row)+"\n");out.flush()
        if os.path.basename(__file__)=="timeout.py": time.sleep(10)
    out.write(json.dumps(dict(kind="final",success=True))+"\n");out.flush()
'''

class QuickTest(unittest.TestCase):
    def run_case(self, name, seconds, expect_code, expected):
        with tempfile.TemporaryDirectory() as t:
            root=pathlib.Path(t)
            script=root/name;script.write_text(FAKE)
            output=root/"output"
            with contextlib.redirect_stdout(io.StringIO()):
                code=f.run_quick_process([sys.executable,str(script)],root,output,"sanbit_reservoir","mist_valley",2,seconds)
            result=json.loads((output/"quick-result.json").read_text())
            self.assertEqual(code,expect_code)
            self.assertEqual(result["completed_legs"],expected)
            self.assertEqual(result["completed_roundtrips"],expected//2)
            self.assertEqual(result["success"],expect_code==0)
            self.assertEqual(result["timeout"],expect_code!=0)
            self.assertEqual(len(result["leg_times"]),expected)
            with self.assertRaises(FileExistsError):
                f.run_quick_process([sys.executable,str(script)],root,output,"sanbit_reservoir","mist_valley",1,seconds)
    def test_completed(self): self.run_case("finish.py",5,0,4)
    def test_timeout_partial(self): self.run_case("timeout.py",0.75,4,1)

class CommitGuardTest(unittest.TestCase):
    def test_exact_sha_marker(self):
        cold="99abc4cec06fc4e7aff6611ba3d6c169d8469319"
        self.assertIn('const SOURCE_SHA := "'+cold+'"',f.target_script("TravelTrace.gd",cold))
        self.assertIn('const SOURCE_SHA := "'+f.SHA+'"',f.target_script("TravelTrace.gd",f.SHA))
        for invalid in ("main","99abc4c","HEAD^","../bad","A"*40):
            with self.assertRaises(ValueError): f.full_commit(invalid)
    def test_source_bundle_fail_closed(self):
        from unittest.mock import patch
        known="1"*40; unknown="2"*40
        with tempfile.TemporaryDirectory() as tmp:
            d=pathlib.Path(tmp)
            files={"Boot.gd":"func ready():\n pass\n","Lake.gd":"a\n"}
            (d/"patches.json").write_text(json.dumps({"Boot.gd":[[" pass\n"," new\n"]],"Lake.gd":[["a\n","b\n"]]}))
            (d/"source_sha256.json").write_text(json.dumps({known:{k:f.sha(v) for k,v in files.items()}}))
            def fake_show(args): return files[args[-1].split("fishing_3d/")[1]].encode()
            with patch.object(f,"HERE",d),patch.object(f.subprocess,"check_output",side_effect=fake_show):
                profile,originals,changes=f.source_bundle(d,unknown)
                self.assertEqual(profile,known)
                self.assertEqual(changes["Boot.gd"],"func ready():\n new\n")
                files["Boot.gd"]+="new_changed_but_same_anchor\n"
                with self.assertRaisesRegex(ValueError,"unreviewed"):
                    f.source_bundle(d,unknown)
                with self.assertRaisesRegex(ValueError,"unreviewed"):
                    f.source_bundle(d,known)
    def test_quick_source_identity(self):
        cold="99abc4cec06fc4e7aff6611ba3d6c169d8469319"
        with tempfile.TemporaryDirectory() as tmp:
            root=pathlib.Path(tmp); exe=root/"finish.py";exe.write_text(FAKE.replace(f.SHA,cold))
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(f.run_quick_process([sys.executable,str(exe)],root,root/"good","sanbit_reservoir","mist_valley",1,5,cold),0)
                self.assertEqual(f.run_quick_process([sys.executable,str(exe)],root,root/"wrong","sanbit_reservoir","mist_valley",1,5,f.SHA),4)
            result=json.loads((root/"wrong"/"quick-result.json").read_text())
            self.assertEqual(result["completed_legs"],0)
            self.assertFalse(result["success"])


if __name__=="__main__": unittest.main()
