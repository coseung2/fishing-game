"""Offline protocol controls only; Windows native echo is separately gated."""
from contextlib import redirect_stderr
import importlib.util
import io
import os
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch

path=Path(__file__).resolve().with_name("win_pipe_bridge.py")
spec=importlib.util.spec_from_file_location("pipe_bridge",path)
bridge=importlib.util.module_from_spec(spec)
spec.loader.exec_module(bridge)


class FakeWin:
    def __init__(self):
        self.pairs=iter(((200,204),(300,304)))
        self.closed=[]
        self.inheritable=set()
    def pipe(self): return next(self.pairs)
    def flags(self,h): return int(h in self.inheritable)
    def CloseHandle(self,h): self.closed.append(h)
    def inherit(self,h,enabled): self.inheritable.add(h) if enabled else self.inheritable.discard(h)


class Trial(unittest.TestCase):
    def test_handles_are_decimal_unique_and_bounded(self):
        self.assertEqual(bridge.handle_arg(200,304),"--remote-debugging-io-pipes=200,304")
        for a,b in [(0,1),(4,4),(-1,10),(1,2**32),(True,7),("5",7)]:
            with self.assertRaises(bridge.Failure): bridge.handle_arg(a,b)

    def test_exact_browser_arguments_no_debug_listener_or_renderer_override(self):
        exe=Path("Program Files")/"chrome.exe"; profile=Path("sandbox")/"stock-abc123"
        args=bridge.argv(exe,profile,200,304)
        self.assertEqual(args[:5],[str(exe),"--headless","--remote-debugging-pipe",
            "--remote-debugging-io-pipes=200,304","--user-data-dir="+str(profile)])
        self.assertEqual(args[5:],[
            "--no-first-run","--no-default-browser-check","--disable-sync","--disable-extensions",
            "--disable-background-networking","--disable-component-update","--disable-default-apps",
            "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1",
            "--proxy-server=http://127.0.0.1:9","--proxy-bypass-list=127.0.0.1","about:blank"])

    def test_no_fresh_origin_or_credentials_forwarded_as_environment(self):
        with patch.dict(os.environ,{"APPDATA":"owned","GITHUB_TOKEN":"fake-fixture","WALLET":"fake-fixture"},clear=True):
            self.assertEqual(bridge.child_env(),{"APPDATA":"owned"})

    def test_windows_startup_model_handles_close_and_no_shell(self):
        for failure in (False,True):
            api=FakeWin()
            child=object()
            broken=OSError("internal path or handle not for logs")
            broken.winerror=5
            with patch.object(os,"set_handle_inheritable",api.inherit,create=True), \
                 patch.object(subprocess,"STARTUPINFO",lambda **v:v,create=True), \
                 patch.object(subprocess,"STARTF_USESHOWWINDOW",1,create=True), \
                 patch.object(subprocess,"SW_HIDE",0,create=True), \
                 patch.object(subprocess,"Popen",return_value=child,side_effect=broken if failure else None) as proc:
                if failure:
                    with self.assertRaises(bridge.Failure) as e:
                        bridge.make_child(api,lambda a,b:["known.exe",bridge.handle_arg(a,b)],{},"profile")
                    self.assertEqual((e.exception.stage,e.exception.winerror),("browser-launch-failed",5))
                    self.assertEqual(set(api.closed),{200,204,300,304})
                else:
                    got=bridge.make_child(api,lambda a,b:["known.exe",bridge.handle_arg(a,b)],{},"profile")
                    self.assertEqual(got,(child,300,204))
                    self.assertEqual(api.closed,[200,304])
                self.assertEqual(api.inheritable,{200,304})
                self.assertEqual(proc.call_args.kwargs["startupinfo"]["lpAttributeList"],{"handle_list":[200,304]})
                self.assertIs(proc.call_args.kwargs["close_fds"],True)
                self.assertIs(proc.call_args.kwargs["shell"],False)
                self.assertEqual(proc.call_args.args[0],["known.exe","--remote-debugging-io-pipes=200,304"])
                self.assertEqual(proc.call_args.kwargs["stdin"],subprocess.DEVNULL)
                self.assertEqual(proc.call_args.kwargs["stdout"],subprocess.DEVNULL)
                self.assertEqual(proc.call_args.kwargs["stderr"],subprocess.PIPE)

    def test_only_capped_diagnostic_tokens_can_be_logged(self):
        out=io.StringIO()
        with redirect_stderr(out):
            bridge.log("GITHUB_TOKEN fake path",3756962)
            bridge.log("pipe-creation-failed",87)
        self.assertNotIn("TOKEN",out.getvalue())
        self.assertNotIn("3756962",out.getvalue())
        self.assertIn('"winerror": 87',out.getvalue())

    def test_fixture_has_two_real_nul_delimited_multibyte_frames_each_way(self):
        for part in (bridge.FIXTURE,bridge.ANSWER):
            chunks=part.split(b"\0")
            self.assertEqual(len(chunks),3)
            self.assertEqual(chunks[-1],b"")
            self.assertTrue(chunks[0].decode("utf-8").endswith("é"))
            self.assertTrue(chunks[1].decode("utf-8").endswith("한"))


if __name__=="__main__":
    unittest.main()
