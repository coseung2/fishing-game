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
if __name__=="__main__": unittest.main()
