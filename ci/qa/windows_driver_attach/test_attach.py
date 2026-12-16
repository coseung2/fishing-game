"""Unprivileged fixture controls; no Windows GUI, browser, driver or network process."""
from contextlib import contextmanager
import ctypes as C
import importlib.util
from pathlib import Path
import os
import socket
import struct
import sys
import tempfile
import time
import unittest
from unittest.mock import Mock, patch

p=Path(__file__).resolve().with_name("attach.py")
spec=importlib.util.spec_from_file_location("owned_attach",p)
a=importlib.util.module_from_spec(spec)
sys.modules[spec.name]=a
spec.loader.exec_module(a)
a.load_native()
w=a.win
L="127.0.0.1"
PORT=49152
LOCAL=50991
PID=800
CLIENT=900
UUID="cded7132-0e65-48a2-9abc-442178cfec29"
PATH="/devtools/browser/"+UUID
TAB="A1"*16
TIME=time.monotonic()+500


def listen(pid=PID,addr=L,port=PORT):return (w.LISTEN,addr,port,"0.0.0.0",0,pid)
def established(pid=PID,client=CLIENT,ephemeral=LOCAL):
    return [(w.ESTABLISHED,L,PORT,L,ephemeral,pid),(w.ESTABLISHED,L,ephemeral,L,PORT,client)]


class Contracts(unittest.TestCase):
    def test_native_structures_and_tcp_port_network_order(self):
        self.assertEqual([C.sizeof(x) for x in (w.StartupEx,w.JobLimits,w.Tcp4,w.Tcp6)],[112,144,24,56])
        r=w.Tcp4(2,0x0100007f,socket.htons(PORT),0,0,PID)
        self.assertEqual(w.decode_tcp(struct.pack("<I",1)+bytes(r),w.IPV4),(listen(),))
        ip=w.Tcp6()
        ip.la[15]=1;ip.lp=socket.htons(PORT);ip.pid=PID;ip.state=2
        self.assertEqual(w.decode_tcp(struct.pack("<I",1)+bytes(ip),w.IPV6)[0][1],"::1")
        with self.assertRaises(w.Halt):w.decode_tcp(b"\x01\0\0\0",w.IPV4)

    def test_exact_browser_listener_and_permitted_driver_companion_only(self):
        self.assertEqual(w.listener([listen()],PID,PORT),PORT)
        self.assertIsNone(w.listener([listen(addr="::1")],PID,dual=True))
        self.assertEqual(w.listener([listen(),listen(addr="::1")],PID,dual=True),PORT)
        for rows,dual in [
            ([listen(),listen(pid=123)],True),([listen(),listen(pid=123,addr="::")],True),
            ([listen(addr="0.0.0.0")],True),([listen(addr="::")],True),
            ([listen(),listen(addr="::1")],False),([listen(),listen(port=PORT+1)],True),
            ([listen(),listen(addr="::ffff:127.0.0.1")],True),
            ([listen(pid=123)],True),([listen(),listen()],True),
        ]:
            with self.assertRaises(w.Halt):w.listener(rows,PID,PORT,dual)

    def test_raced_four_tuple_and_unrelated_driver_rejected(self):
        self.assertTrue(w.established(established(),PID,PORT,CLIENT,LOCAL))
        self.assertFalse(w.established(established()[:1],PID,PORT,CLIENT,LOCAL))
        for rows in (established(pid=999),established(client=999),established()+[established()[0]]):
            with self.assertRaises(w.Halt):w.established(rows,PID,PORT,CLIENT,LOCAL)
        self.assertTrue(a.pair_socket(established()+established(client=7,ephemeral=LOCAL+1),PID,PORT,CLIENT,7))
        self.assertFalse(a.pair_socket(established(client=7),PID,PORT,CLIENT,7))
        with self.assertRaises(w.Halt):a.pair_socket(established(client=87),PID,PORT,CLIENT,7)

    def test_no_http_bytes_when_kernel_accepted_owner_differs(self):
        proc=Mock(pid=PID);kernel=Mock()
        sock=Mock()
        sock.__enter__=Mock(return_value=sock);sock.__exit__=Mock(return_value=False)
        sock.getpeername.return_value=(L,PORT);sock.getsockname.return_value=(L,LOCAL)
        kernel.tcp.side_effect=[[listen()],[listen(),*established(pid=456,client=os.getpid())]]
        with patch.object(a.socket,"socket",return_value=sock),patch.object(a.http.client,"HTTPConnection") as http:
            with self.assertRaises(w.Halt):
                a.fixed_http(kernel,proc,PORT,"GET","/status",TIME,{("GET","/status")})
            http.assert_not_called()
        sock.__exit__.assert_called_once()

    def test_http_boundary_holds_exact_host_and_no_credentials(self):
        proc=Mock(pid=PID);api=Mock();sock=Mock()
        response=Mock(status=200)
        response.isclosed.return_value=False
        response.getheader.side_effect=lambda name: {"Content-Type":"application/json","Content-Length":"14"}.get(name)
        response.chunked=False
        response.read1.side_effect=[b'{"value":true}',b'']
        conn=Mock();conn.getresponse.return_value=response
        @contextmanager
        def validated(*args):yield sock,lambda:True
        with patch.object(a,"held_local",validated),patch.object(a.http.client,"HTTPConnection",return_value=conn):
            self.assertEqual(a.fixed_http(api,proc,PORT,"GET","/status",TIME,{("GET","/status")}),{"value":True})
        hdr=conn.request.call_args.kwargs["headers"]
        self.assertEqual(hdr,{"Host":"127.0.0.1:"+str(PORT),"Accept":"application/json","Connection":"close"})
        conn.close.assert_called_once()
        for bad in (302,401):
            response.status=bad
            with patch.object(a,"held_local",validated),patch.object(a.http.client,"HTTPConnection",return_value=conn):
                with self.assertRaises(w.Halt):
                    a.fixed_http(api,proc,PORT,"GET","/status",TIME,{("GET","/status")})
        response.status=200
        with self.assertRaises(w.Halt):
            a.fixed_http(api,proc,PORT,"GET","http://not-allowed.test/session",TIME,{("GET","/status")})

    def test_fresh_port_file_parsing_and_stale_rejection(self):
        good=(str(PORT)+"\n"+PATH+"\n").encode()
        self.assertEqual(a.parse_port(good),(PORT,PATH))
        for b in [b"0\n"+PATH.encode(),b"65536\n"+PATH.encode(),
                  (str(PORT)+"\n"+PATH+"?a=b").encode(),good+b"another\n",
                  str(PORT).encode()+b"\nws://127.0.0.1/devtools/browser/anything"]:
            with self.assertRaises(w.Halt):a.parse_port(b)
        with tempfile.TemporaryDirectory() as temp:
            base=Path(temp).resolve()
            signal=base/"DevToolsActivePort"
            self.assertIsNone(a.port_file(base,time.time_ns()-10**9))
            signal.write_bytes(good)
            with self.assertRaises(w.Halt):a.port_file(base,time.time_ns()+10**9)
            with patch.object(a,"plain",side_effect=lambda p:p==base):
                with self.assertRaises(w.Halt):a.port_file(base,time.time_ns()-10**9)

    def test_devtools_exact_guid_port_and_blank_scope(self):
        prefix="ws://127.0.0.1:"+str(PORT)
        v={"webSocketDebuggerUrl":prefix+PATH,"Browser":"HeadlessChrome/158.0.8127.108","Protocol-Version":"1.3"}
        t={"type":"page","url":"about:blank","id":TAB,"webSocketDebuggerUrl":prefix+"/devtools/page/"+TAB}
        self.assertEqual(a.discover(v,[t],PORT,PATH,"chrome"),((158,0,8127,108),"1.3"))
        for vv in ({"webSocketDebuggerUrl":prefix+PATH+"?a=1"},{"webSocketDebuggerUrl":prefix.replace("127.0.0.1","localhost")+PATH},
                   {"webSocketDebuggerUrl":prefix+"/devtools/browser/"+"0"*36},{"Browser":"HeadlessChrome/157.0.1.1"}):
            with self.assertRaises(w.Halt):a.discover({**v,**vv},[t],PORT,PATH,"chrome")
        for tt in ([t,t],[{**t,"url":"https://outside.invalid"}],[{**t,"webSocketDebuggerUrl":"ws://outside.invalid/s"}]):
            with self.assertRaises(w.Halt):a.discover(v,tt,PORT,PATH,"chrome")

    def test_strict_json_and_no_debug_network_or_renderer_drift(self):
        for txt in [b'{"a":1,"a":2}',b'{"a":NaN}',b'\xff',b'null'+b' '*a.LIMIT]:
            with self.assertRaises(w.Halt):a.strict_json(txt)
        args=a.browser_args(Path("fresh QA"))
        self.assertEqual(args.pop(1),"--remote-debugging-port=0")
        self.assertEqual(args,["--headless","--user-data-dir="+str(Path("fresh QA")),"--no-first-run",
           "--no-default-browser-check","--disable-sync","--disable-extensions","--disable-background-networking",
           "--disable-component-update","--disable-default-apps",
           "--host-resolver-rules=MAP * ~NOTFOUND, EXCLUDE 127.0.0.1",
           "--proxy-server=http://127.0.0.1:9","--proxy-bypass-list=127.0.0.1","about:blank"])
        src=p.read_text("utf-8")
        self.assertNotIn("--remote-allow-origins",src)
        self.assertNotIn("Cookie",src.split("headers={",1)[1].split("}",1)[0])

    def test_exact_open_event_image_and_owner_negative_controls(self):
        head="a"*40
        env={"GITHUB_ACTIONS":"true","RUNNER_OS":"Windows","RUNNER_ARCH":"X64","RUNNER_ENVIRONMENT":"github-hosted",
            "GITHUB_REPOSITORY":a.REPO,"GITHUB_REPOSITORY_OWNER":a.OWNER,"GITHUB_EVENT_NAME":"pull_request",
            "GITHUB_ACTOR":a.OWNER,"GITHUB_TRIGGERING_ACTOR":a.OWNER,"GITHUB_RUN_ATTEMPT":"1",
            "ImageOS":a.IMAGE,"ImageVersion":a.IMAGE_VERSION,"APPROVED_HEAD":head}
        repo={"id":7,"private":True,"full_name":a.REPO,"owner":{"login":a.OWNER}}
        event={"action":"opened","repository":repo,"sender":{"login":a.OWNER},
            "pull_request":{"draft":True,"user":{"login":a.OWNER},"head":{"ref":a.BRANCH,"sha":head,"repo":repo},
                            "base":{"ref":a.BASE_REF,"sha":a.BASE,"repo":repo}}}
        self.assertEqual(a.owner_event(env,event),head)
        for k,v in (("ImageVersion","newer"),("GITHUB_RUN_ATTEMPT","2"),("GITHUB_TRIGGERING_ACTOR","someone else")):
            with self.assertRaises(w.Halt):a.owner_event({**env,k:v},event)
        for change in ({"action":"synchronize"},{"repository":{**repo,"private":False}},
                       {"sender":{"login":"someone else"}}):
            with self.assertRaises(w.Halt):a.owner_event(env,{**event,**change})

    def test_redacted_result_if_error_text_holds_endpoint_or_auth(self):
        # Mock early failure after fake inventory; no real process and no network.
        with tempfile.TemporaryDirectory() as temp:
            root=Path(temp).resolve()
            with patch.object(w,"Owned",side_effect=w.Halt("browser token at http://private.invalid:8132")):
                got=a.hello(Mock(tcp=lambda: []),"chrome",(Path("c.exe"),Path("driver.exe"),"1"*64,"2"*64),root)
        self.assertEqual(got["reason"],"unexpected-probe-failure")
        self.assertNotIn("private.invalid",repr(got))
        self.assertNotIn("8132",repr(got))


    def test_driver_installer_manifest_strict_supported_encodings(self):
        v=(158,0,4370,61)
        with tempfile.TemporaryDirectory() as root:
            p=Path(root).resolve()/"versioninfo.txt"
            for codec in ("utf-8","utf-8-sig","utf-16"):
                p.write_bytes("158.0.4370.61\r\n".encode(codec))
                self.assertTrue(a.driver_record(p,v))
            p.write_bytes(b"158.0.4370.62\n")
            with self.assertRaises(w.Halt):a.driver_record(p,v)

    def test_native_command_is_created_suspended_contained_and_never_inherits(self):
        for succeed in (True,False):
            record=[]
            api=Mock(sid=b"same-fixture-token")
            exe=Path("owned-fixture.exe")
            api.CreateJobObjectW.return_value=700
            api.CloseHandle.side_effect=lambda h:record.append(("close",h)) or 1
            api.WaitForSingleObject.side_effect=lambda _,wait:w.WAIT_TIMEOUT if not wait else w.WAIT_OBJECT
            api.GetProcessId.return_value=7000
            api.created.return_value=123
            api.image.return_value=exe
            api.token.return_value=api.sid
            api.TerminateProcess.side_effect=lambda h,*_:record.append(("terminate-owned-handle",h)) or 1
            api.TerminateJobObject.side_effect=lambda h,*_:record.append(("terminate-owned-job",h)) or 1
            def init(ptr,n,flags,size):
                size._obj.value=256
                return bool(ptr)
            def spawn(app,buf,pa,ta,inherit,flags,env,cwd,si,out):
                self.assertIs(inherit,False)
                self.assertEqual(flags,0x08080404)
                self.assertEqual(app,"owned-fixture.exe")
                self.assertIn("--port=0",buf.value)
                self.assertNotIn("AUTHORIZATION",buf.value)
                out._obj.process,out._obj.thread,out._obj.pid=(902,903,7000)
                record.append(("created-suspended",902))
                return True
            def member(proc,job,out):
                self.assertEqual((proc,job),(902,700))
                out._obj.value=int(succeed)
                record.append(("owned-proof",proc))
                return True
            api.CreateProcessW.side_effect=spawn
            api.InitializeProcThreadAttributeList.side_effect=init
            api.IsProcessInJob.side_effect=member
            api.ResumeThread.side_effect=lambda h:record.append(("resume",h)) or 1
            if succeed:
                with w.Owned(api,exe,["--port=0"],Path("."),{}):pass
                self.assertEqual(record[:3],[("created-suspended",902),("owned-proof",902),("resume",903)])
            else:
                with self.assertRaises(w.Halt):w.Owned(api,exe,["--port=0"],Path("."),{})
                api.ResumeThread.assert_not_called()
                self.assertIn(("terminate-owned-handle",902),record)
            self.assertIn(("terminate-owned-job",700),record)

if __name__=="__main__":
    unittest.main()
