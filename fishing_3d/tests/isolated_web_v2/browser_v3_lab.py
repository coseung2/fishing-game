"""Opt-in single-run QA for the browser V3 port and frozen V2 adapter.

Uses only a new throwaway Chromium profile, a loopback HTTP fixture authority,
and the already sealed synthetic older Godot export. No current Lake, repo
writes, engine download, actual user profile, old v2 create/import, or deploy.
"""
import argparse
from hashlib import sha256
import hmac
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import re
import secrets
import shutil
import tempfile
import threading
import time
from urllib.parse import urlsplit

from playwright.sync_api import sync_playwright

HOST, PORT = "127.0.0.1", 47391
ORIGIN, WRONG = f"http://{HOST}:{PORT}", f"http://localhost:{PORT}"
ROUTE = "/optin/index.html"
PROFILE = "b5b15a624e3845ac8de3a09f614f8101"
EPOCH = 2
NS = f"sanbit-v2-private:{PROFILE}:{EPOCH}"
TARGET = f"sanbit.collection-v2.exclusive-lab3:{PROFILE}:{EPOCH}"
FIXTURE = "fishing-v2-release-proof-Lctzr6"
ADAPTER_SHA = "1593fde21caf84f3a5adec341a9b80681138dc79205889123e672f4caaaff8f1"
BROWSER_SHA = "78af8b346e62fd075f14f898754c867a217302095cac0efb5560f9307aff3121"
OLD_HARNESS_SHA = "f9ccdbf6aa0dcdaeb84bf2d29f549388f0bf47681313c3ef307eea88b17e12a9"
OLD_LAKE_SHA = "8adf7382e6bccc3e5caac21d0733e59f497aaa4a2d43f8c40330072af265f410"
OLD_JOURNAL_SHA = "900d8595c7aae277a94a150a1776db1e4257c89e150ef359694bb46e634d9712"
SAMPLE_SHA = "c7a8216fa8657195e2a1d721b9c4c5f32a4e52600d251168ffdd31ee8ba8c37d"
HEX = re.compile(r"[0-9a-f]{32}")
HEX256 = re.compile(r"[0-9a-f]{64}")
STABLE = {"origin":ORIGIN, "path":ROUTE, "profile":PROFILE, "epoch":EPOCH, "namespace":NS}
KEYS = [
    "mid_latitude_minnow", "mid_latitude_carp", "mid_latitude_catfish", "mid_latitude_bass",
    "mid_latitude_trout_or_salmon", "crucian_carp", "shiri", "northern_snakehead", "bluegill",
    "salchi", "bingeo", "julmolgae", "largemouth_bass", "mandarin_fish",
]
TYPES = {
    ".html":"text/html; charset=utf-8", ".mjs":"text/javascript; charset=utf-8",
    ".js":"text/javascript; charset=utf-8", ".png":"image/png",
    ".pck":"application/octet-stream", ".wasm":"application/wasm",
}
OLD_FILES = {
    "index.apple-touch-icon.png":"9b374ecbc8558f480421e646f38aaa8a69d5b1d65ff7b48d0735da214c46773a",
    "index.audio.position.worklet.js":"be33985bc7160d6bf9646f259cd86b259cd67b02ccb297ee5c44f8ac84327bc8",
    "index.audio.worklet.js":"5b476a9c9ce642c0ee4256436d1bc31d9c38f868aca0f9a8e2a57c18d2dec2a3",
    "index.html":"61e04c570e7af45fb86ea5576d1065aa5bc1f53ad55588035a57fa6db3459252",
    "index.icon.png":"08808dd5397e9a502cb3624944151f87a9705b5b66b5c365c5ca4c6ab51525f5",
    "index.js":"e3f56ee40e6f84371053db06692cfac15e2c8659547b11c6b2dfa1996dabd981",
    "index.pck":"82b6f1fde09a33921fc6a74245b4e09aacdcaf4d2d070ab9af62b4c0e2b40d96",
    "index.png":"3cb4495c0b98dfbe4b663cbf2b6836473572339beb66d902367893162a70be0e",
    "index.wasm":"99962b29677e42f3ba0258bd90fdc52ad90295954c4473e816ad02cfe5ff1d4f",
}
HTML = (b'<!doctype html><html lang=en><meta charset=utf-8>'
        b'<title>Sanbit isolated v3 QA</title>'
        b'<main>Disposable v3 storage laboratory</main>'
        b'<script type="module" src="/__v3/client.mjs"></script></html>')
WATCH = b'<!doctype html><title>Read-only earlier-fixture observer</title>'

# Existing-only read of a key in the synthetic old fixture, not used by the
# product port. Do not create or write a legacy database or adjacent v2 file.
READ_OLD = """async (path) => {
  const got=(await indexedDB.databases()).filter(x=>x.name==="/userfs");
  if(got.length!==1 || !Number.isSafeInteger(got[0].version)) return null;
  return await new Promise(resolve=>{
    const open=indexedDB.open("/userfs",got[0].version);
    open.onupgradeneeded=()=>open.transaction.abort();
    open.onerror=()=>resolve(null);
    open.onsuccess=()=>{
      const db=open.result;
      if(!db.objectStoreNames.contains("FILE_DATA")){db.close();resolve(null);return;}
      const tx=db.transaction("FILE_DATA","readonly");
      const req=tx.objectStore("FILE_DATA").get(path);
      tx.onabort=()=>{db.close();resolve(null);};
      tx.oncomplete=()=>{
        db.close();
        const data=req.result?.contents;
        resolve(data ? new TextDecoder().decode(data) : null);
      };
    };
  });
}"""

def verify_file(p, expected):
    insist(p.is_file() and not p.is_symlink(), "missing or linked pinned specimen")
    with p.open("rb") as f:
        insist(sha256_file(f) == expected, "pinned byte fingerprint mismatch: " + p.name)
    return p

def sha256_file(f):
    h = sha256()
    while chunk := f.read(1 << 20):
        h.update(chunk)
    return h.hexdigest()

def digest(s):
    return sha256(s.encode("utf-8")).hexdigest()

def token(s):
    return isinstance(s, str) and HEX.fullmatch(s) is not None

def jbytes(v):
    return json.dumps(v, ensure_ascii=True, separators=(",",":"), sort_keys=True)

def emit(marker, **fields):
    print(marker, json.dumps(fields, sort_keys=True, separators=(",",":")), flush=True)

def insist(flag, failure):
    if not flag:
        raise AssertionError(failure)

class Authority:
    """Real external test reservation, separate process/storage from Chromium.

    Its one-time entry survives browser process closure while this isolated
    runner is alive. It is not an account server or a durability claim.
    """
    def __init__(self, empty):
        self.http_key = secrets.token_hex(32)
        self.ticket, self.boot_id, self.op_a, self.op_b, self.op_new = (secrets.token_hex(16) for _ in range(5))
        self.empty = empty
        self.fresh_lease = None
        self.spent = False
        self.known = None
        self.lock = threading.Lock()
        self.counts = dict(authorize=0, fresh_grants=0, spend=0, spent_now=0, cold_grants=0)

    def reply(self, action, body):
        if not isinstance(body,dict) or any(body.get(k) != v for k,v in STABLE.items()) or \
                type(body["epoch"]) is not int or body.get("ticket")!=self.ticket or not token(body.get("lease")):
            return (403,{})
        lease = body["lease"]
        with self.lock:
            if action == "authorize":
                self.counts["authorize"] += 1
                mode=body.get("mode")
                if mode=="fresh" and not self.spent and self.known is None and self.fresh_lease is None:
                    self.fresh_lease=lease
                    self.counts["fresh_grants"] += 1
                    return 200,{**STABLE,"ticket":self.ticket,"lease":lease,"mode":"fresh",
                                "basis":"reserved-never-used","bootstrap":self.boot_id,"empty":self.empty}
                if mode=="cold" and self.known is not None and self.spent and self.known["writer"]!=lease:
                    self.counts["cold_grants"] += 1
                    return 200,{**STABLE,"ticket":self.ticket,"lease":lease,"mode":"cold",
                                "basis":"externally-known-autonomous-v2","checkpoint":dict(self.known)}
            elif action=="spend":
                self.counts["spend"] += 1
                if not self.spent and self.known is None and lease==self.fresh_lease and body.get("bootstrap")==self.boot_id:
                    self.spent=True  # atomic single spend before reply; no same-ticket retries
                    self.counts["spent_now"] += 1
                    return 200,{"status":"spent-now","ticket":self.ticket,"profile":PROFILE,
                                "epoch":EPOCH,"lease":lease,"bootstrap":self.boot_id}
        return 409,{}

    def record_known(self, real, writer, first, second):
        insist(self.spent and writer == self.fresh_lease, "no matching external consumed reservation")
        receipt = verify_witness(real, self.op_b, writer, first, second)
        with self.lock:
            insist(self.known is None, "checkpoint already externally recorded")
            self.known=dict(id=self.op_b, kind="commit", writer=writer,
                            before=receipt["before"], text=second)

    def stats(self):
        with self.lock:
            return dict(self.counts)

def make_handler(authority, routes):
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def reply(self, status, data, mime="application/json; charset=utf-8", head=False):
            self.send_response(status)
            self.send_header("Content-Type",mime)
            self.send_header("Content-Length",str(len(data)))
            self.send_header("Cache-Control","no-store")
            self.send_header("X-Content-Type-Options","nosniff")
            self.end_headers()
            if not head:
                self.wfile.write(data)

        def get(self, head=False):
            supplied=self.headers.get("Host")
            if supplied not in (f"{HOST}:{PORT}", f"localhost:{PORT}"):
                self.reply(403,b"{}",head=head); return
            if self.path==ROUTE:
                self.reply(200,HTML,TYPES[".html"],head); return
            if self.path=="/watch.html" and supplied==f"{HOST}:{PORT}":
                self.reply(200,WATCH,TYPES[".html"],head); return
            if supplied != f"{HOST}:{PORT}" and not self.path.startswith("/__v3/"):
                self.reply(404,b"{}",head=head); return
            f=routes.get(self.path)
            if f is None:
                self.reply(404,b"{}",head=head); return
            self.send_response(200)
            self.send_header("Content-Type",TYPES[f.suffix])
            self.send_header("Content-Length",str(f.stat().st_size))
            self.send_header("Cache-Control","no-store")
            self.send_header("X-Content-Type-Options","nosniff")
            self.end_headers()
            if not head:
                with f.open("rb") as data:
                    shutil.copyfileobj(data,self.wfile)

        def do_GET(self):
            self.get()
        def do_HEAD(self):
            self.get(True)
        def do_POST(self):
            name={"/__v3/authorize":"authorize","/__v3/spend":"spend"}.get(self.path)
            provided=self.headers.get("X-Sanbit-V3-QA","")
            if name is None or self.headers.get("Host")!=f"{HOST}:{PORT}" or \
                    self.headers.get("Origin")!=ORIGIN or not provided.isascii() or \
                    not hmac.compare_digest(provided,authority.http_key) or \
                    self.headers.get("Content-Type")!="application/json":
                self.reply(403,b"{}"); return
            try:
                n=int(self.headers["Content-Length"])
                if not 1<=n<=4096:
                    raise ValueError("bad length")
                self.connection.settimeout(4)
                data=json.loads(self.rfile.read(n))
            except (TypeError,ValueError,OSError):
                self.reply(403,b"{}");return
            status,body=authority.reply(name,data)
            self.reply(status,jbytes(body).encode("ascii"))
    return Handler

def wait(action, accept, label, timeout=55):
    end=time.monotonic()+timeout
    while time.monotonic()<end:
        value=action()
        if accept(value):
            return value
        time.sleep(.08)
    raise AssertionError(label)

def children_of(pid):
    p=Path(f"/proc/{pid}/task/{pid}/children")
    try:
        return [int(i) for i in p.read_text().split()]
    except (FileNotFoundError, ProcessLookupError):
        return []

def own_process(profile):
    seen=set()
    frontier=[os.getpid()]
    found=[]
    needle=os.fsencode(f"--user-data-dir={profile}")
    while frontier:
        pid=frontier.pop()
        if pid in seen:
            continue
        seen.add(pid)
        frontier += children_of(pid)
        try:
            args=Path(f"/proc/{pid}/cmdline").read_bytes().split(b"\0")
        except (FileNotFoundError, ProcessLookupError):
            continue
        if needle in args and not any(x.startswith(b"--type=") for x in args):
            found.append(pid)
    return found[0] if len(found)==1 else None

def configure(ctx):
    ctx.set_default_timeout(15000)
    def restrict(route):
        u=urlsplit(route.request.url)
        if u.scheme=="http" and u.netloc in (f"{HOST}:{PORT}", f"localhost:{PORT}"):
            route.continue_()
        else:
            route.abort("blockedbyclient")
    ctx.route("**/*",restrict)

def spawn(p, exe, profile, apphome):
    env={**os.environ,"HOME":str(apphome),"XDG_CONFIG_HOME":str(apphome/"config"),
         "XDG_CACHE_HOME":str(apphome/"cache"),"XDG_DATA_HOME":str(apphome/"data"),
         "LD_LIBRARY_PATH":str(exe.parent)}
    args=["--use-gl=angle","--use-angle=swiftshader","--enable-unsafe-swiftshader",
          "--disable-dev-shm-usage","--disable-background-timer-throttling","--disable-renderer-backgrounding",
          "--disable-background-networking","--disable-component-update","--no-first-run","--disable-extensions",
          "--host-resolver-rules=MAP localhost 127.0.0.1, MAP * ~NOTFOUND, EXCLUDE 127.0.0.1"]
    ctx=p.chromium.launch_persistent_context(str(profile),executable_path=str(exe),headless=True,
            viewport={"width":960,"height":560},args=args,env=env,service_workers="block")
    configure(ctx)
    return ctx

def lab_page(ctx, origin=ORIGIN):
    page=ctx.new_page()
    page.goto(origin+ROUTE,wait_until="domcontentloaded",timeout=25000)
    page.wait_for_function("typeof globalThis.sanbitV3LabQA !== 'undefined'")
    insist(page.url==origin+ROUTE,"wrong top-level test route")
    return page

def cmd(page, name, *args):
    return page.evaluate("([name,args])=>sanbitV3LabQA[name](...args)",[name,args])

def old_snapshot(page):
    return page.evaluate("""() => {
      const x=globalThis.saveV2Proof;
      return x?.path_v1 ? {path:x.path_v1, count:x.catalog_count, fresh:x.new_build,
          phase:x.screen, persistent:x.persistent, pending:x.pending,
          ids:JSON.parse(x.engine_all).map(r=>r.id)} : null;
    }""")

def old_bag(page, id, cm, seed, expected):
    page.bring_to_front()
    # Exact original old QA autoload injects only a synthetic caught specimen.
    # The actual unchanged old Godot input/decision/journal performs the bag save.
    page.evaluate("args=>saveV2Proof.control(...args)",[id,cm,seed])
    wait(lambda:old_snapshot(page),lambda s:s and s["phase"]=="result" and s["pending"],"old result stage")
    page.locator("#canvas").focus()
    page.keyboard.press("1")
    return wait(lambda:old_snapshot(page),lambda s:s and s["phase"]=="play" and
                not s["pending"] and s["ids"]==expected,"old actual bag/journal stage")

def legacy_bytes(watch, path, wanted):
    def ids(text):
        try:
            return [int(r["id"]) for r in json.loads(text)]
        except (TypeError,ValueError,KeyError):
            return None
    return wait(lambda:watch.evaluate(READ_OLD,path),lambda raw:ids(raw)==wanted,
                "old first-party IDBFS observed bytes")

def starts(tr, mode):
    return sum(1 for e in tr if e[:2]==["tx-start",mode])

def completions(tr, mode):
    return sum(1 for e in tr if e[:2]==["tx-complete",mode])

def verify_witness(w, op, writer, before, text):
    insist(w.get("kind")=="snapshot" and w.get("readonlyComplete") is True and
           w.get("databaseExists") is True and all(w.get(k)==v for k,v in STABLE.items()), "missing real readonly witness")
    insist(w.get("checkpoint")=={"id":op,"writer":writer,"text":text}, "wrong exact persisted head")
    expected={**STABLE,"id":op,"writer":writer,"kind":"init" if before is None else "commit",
              "before":"absent" if before is None else digest(before),"after":digest(text)}
    insist(w.get("receipt")==expected,"wrong immutable receipt")
    return expected

def check_lab(ctx1, authority, samples):
    empty, first, second, third=samples
    config={"key":authority.http_key,"ticket":authority.ticket,
            "canonical":samples,"catalogKeys":KEYS}
    wrong=lab_page(ctx1,WRONG)
    insist(cmd(wrong,"boot",{**config,"mode":"fresh"})=={"status":"no-owner-or-capability"},"wrong origin obtained owner")
    insist(cmd(wrong,"targetInventory")==[] and cmd(wrong,"trace")==[],"wrong origin reached storage")
    wrong.close()
    unsupported=lab_page(ctx1)
    cmd(unsupported,"disableInventory")
    insist(cmd(unsupported,"boot",{**config,"mode":"fresh"})=={"status":"no-owner-or-capability"},"missing inventory opened storage")
    insist(cmd(unsupported,"targetInventory")==[] and cmd(unsupported,"trace")==[],"unsupported reached storage")
    unsupported.close()
    holder=lab_page(ctx1)
    insist(cmd(holder,"holdOnly") is True and cmd(holder,"locked")=={"held":["exclusive"],"pending":0},"no genuine Web Lock")
    peer=lab_page(ctx1)
    insist(cmd(peer,"boot",{**config,"mode":"fresh"})=={"status":"no-owner-or-capability"},"contending tab obtained owner")
    insist(cmd(peer,"trace")==[] and cmd(peer,"targetInventory")==[],"loser created or opened DB")
    insist(not any(authority.stats().values()),"denied tab contacted external reservation authority")
    insist(cmd(holder,"closeOwner") is False and cmd(peer,"locked")=={"held":[],"pending":0},"test hold not released")
    holder.close(); peer.close()
    emit("V3_DENIED_NO_STORAGE", wrong_origin=True, absent_inventory_api=True, contended_real_web_lock=True)

    old=ctx1.new_page()
    errors=[]
    old.on("pageerror",lambda e: errors.append(type(e).__name__))
    old.goto(ORIGIN+"/legacy/index.html",wait_until="domcontentloaded",timeout=60000)
    s=wait(lambda:old_snapshot(old),lambda x:x and x["phase"]=="intro" and x["persistent"] and x["ids"]==[],
           "pinned old Godot export did not boot in fresh profile",65)
    insist(s["count"]==9 and s["fresh"] is False,"wrong Godot fixture build")
    watch=ctx1.new_page()
    watch.goto(ORIGIN+"/watch.html",wait_until="domcontentloaded")
    old_bag(old,1,35.5,1001,[1])
    initial=legacy_bytes(watch,s["path"],[1])

    a=lab_page(ctx1)
    boot=cmd(a,"boot",{**config,"mode":"fresh"})
    insist(boot.get("status")=="ready" and boot.get("bytes")==empty and boot.get("genuineHeld") is True,
           "positive reserved genesis missing")
    lease=boot["scope"]["lease"]
    verify_witness(cmd(a,"raw",authority.boot_id),authority.boot_id,lease,None,empty)
    insist(cmd(a,"targetInventory")==[{"name":TARGET,"version":1}],"wrong v3 target version")
    insist(cmd(a,"submit",authority.op_a,first).get("bytes")==first,"first exact canonical row not witnessed")
    verify_witness(cmd(a,"raw",authority.op_a),authority.op_a,lease,empty,first)
    insist(cmd(a,"submit",authority.op_b,second).get("bytes")==second,"second exact canonical row not witnessed")
    before=cmd(a,"trace")
    for _ in range(2):
        insist(cmd(a,"retry",authority.op_b).get("bytes")==second,"same token readonly witness missing")
    after=cmd(a,"trace")
    insist(starts(after,"readwrite")==starts(before,"readwrite")==3 and
           completions(after,"readwrite")==3 and completions(after,"readonly")==completions(before,"readonly")+2 and
           all(e[2]=="strict" for e in after if e[:2]==["tx-start","readwrite"]),
           "strict genesis/appends or readonly-only same-token replay unproved")

    insist(old_snapshot(old)["ids"]==[1],"old tab was not kept stale")
    old_bag(old,3,37.4,1003,[1,3])
    latest=legacy_bytes(watch,s["path"],[1,3])
    insist(not errors and latest!=initial,"actual older runtime append not witnessed")
    proof=cmd(a,"raw",authority.op_b)
    authority.record_known(proof,lease,first,second)
    emit("V3_GODOT_STALE_V1_SURVIVES", legacy_ids=[1,3], v2_ids=[9,10], digest=digest(second),
         strict_completed=3, witness_only_retries=2, external_single_spends=authority.stats()["spent_now"])
    insist(cmd(a,"closeOwner") is False and cmd(a,"locked")=={"held":[],"pending":0},"actual owner loss not witnessed")
    loss_count=cmd(a,"trace")
    insist(cmd(a,"submit",authority.op_new,third).get("status")=="read-only" and cmd(a,"trace")==loss_count,
           "released lease reached storage again")
    return boot["scope"], config

def reopen_lab(ctx2, authority, samples, previous, config):
    empty, first, second, third=samples
    b=lab_page(ctx2)
    got=cmd(b,"boot",{**config,"mode":"cold"})
    insist(got.get("status")=="ready" and got.get("bytes")==second and got.get("genuineHeld") is True,
           "authoritative cold checkpoint unavailable")
    writer=previous["lease"]
    insist(got["scope"]["lease"]!=writer and all(got["scope"].get(k)==v for k,v in STABLE.items()),
           "cold nonce must rotate while namespace and generation are unchanged")
    verify_witness(cmd(b,"raw",authority.op_b),authority.op_b,writer,first,second)
    past=cmd(b,"raw",authority.op_a)
    insist(past["checkpoint"]["id"]==authority.op_b and
           past["receipt"]=={**STABLE,"id":authority.op_a,"writer":writer,"kind":"commit",
                              "before":digest(empty),"after":digest(first)},"historical receipt did not persist")
    count=cmd(b,"trace")
    insist(cmd(b,"submit",authority.op_a,third).get("status")=="read-only","older operation replay caused success")
    new=cmd(b,"trace")
    insist(starts(new,"readwrite")==starts(count,"readwrite")+1 and
           completions(new,"readwrite")==0 and ["tx-abort","readwrite","strict"] in new,
           "duplicate ID was not rejected by actual strict CAS")
    verify_witness(cmd(b,"raw",authority.op_b),authority.op_b,writer,first,second)
    cmd(b,"closeOwner"); b.close()

    race=lab_page(ctx2)
    cmd(race,"armActualEraseAfterList")
    raced=cmd(race,"boot",{**config,"mode":"cold"})
    traced=cmd(race,"trace")
    insist(raced.get("status")=="read-only" and cmd(race,"targetInventory")==[] and
           ["real-delete-between-list-and-open"] in traced and ["upgrade",0,1] in traced and
           ["open-error","AbortError"] in traced and starts(traced,"readwrite")==0,
           "actual inventory/open race did not abort schema recreation")
    cmd(race,"closeOwner"); race.close()
    emptycold=lab_page(ctx2)
    denied=cmd(emptycold,"boot",{**config,"mode":"cold"})
    insist(denied.get("reason")=="ambiguous-absence" and cmd(emptycold,"targetInventory")==[] and
           cmd(emptycold,"trace")==[["inventory",False]],"erased known cold profile reopened or initialized")
    cmd(emptycold,"closeOwner");emptycold.close()
    spent=lab_page(ctx2)
    denied=cmd(spent,"boot",{**config,"mode":"fresh"})
    insist(denied.get("status")=="read-only" and cmd(spent,"targetInventory")==[] and cmd(spent,"trace")==[] and
           authority.stats()["spent_now"]==authority.stats()["spend"]==authority.stats()["fresh_grants"]==1,
           "external previously spent reservation was reused after erase")
    cmd(spent,"closeOwner")
    emit("V3_COLD_ROTATION_AND_ERASE", same_scope=True, distinct_lease=True, historic_receipt_persisted=True,
         duplicate_aborted=True, upgrade_abort_and_no_creation=True, reopened_erased_refused=True,
         external_spent_once=True)

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("--run-one-disposable",action="store_true",required=True)
    ap.add_argument("--scratch",type=Path,required=True)
    ap.add_argument("--prior",type=Path,required=True)
    ap.add_argument("--port-sha256",required=True)
    ap.add_argument("--client-sha256",required=True)
    args=ap.parse_args()
    insist(HEX256.fullmatch(args.port_sha256) and HEX256.fullmatch(args.client_sha256),"two exact input digests required")
    scratch=args.scratch.resolve(strict=True)
    prior=args.prior.resolve(strict=True)
    insist(prior.name==FIXTURE and prior.parent==scratch and scratch.is_dir() and scratch!=prior,
           "refuse unrecognized prior scratch fixture")
    here=Path(__file__).resolve().parent
    project=here.parent.parent
    insist(scratch in here.parents and prior not in here.parents,"stage tests outside the sealed earlier fixture")
    save=project/"scripts"/"save"
    adapter=verify_file(save/"WebV2DeploymentGate.mjs",ADAPTER_SHA)
    port=verify_file(save/"WebV2BrowserPortLab.mjs",args.port_sha256)
    client=verify_file(here/"browser_v3_lab_client.mjs",args.client_sha256)
    exe=verify_file(scratch/"hp2"/"localchrome"/"chromium",BROWSER_SHA)
    verify_file(prior/"browser-v2-proof.py",OLD_HARNESS_SHA)
    verify_file(prior/"legacy"/"Lake.gd",OLD_LAKE_SHA)
    verify_file(prior/"legacy"/"scripts"/"save"/"CatchJournal.gd",OLD_JOURNAL_SHA)
    data=verify_file(prior/"mitigation"/"canonical-samples.log",SAMPLE_SHA).read_text()
    one,two,other=json.loads(data.split("EXACT_CANONICAL ",1)[1])
    one_rows,two_rows,other_rows=(json.loads(x)["rows"] for x in (one,two,other))
    insist([r["id"] for r in one_rows]==[9] and [r["id"] for r in two_rows]==[9,10] and
           [r["id"] for r in other_rows]==[9,11] and one_rows==two_rows[:1]==other_rows[:1],
           "pinned Godot canonical inputs invalid")
    empty=jbytes({"format":"sanbit.collection.v2","rows":[]})
    third=jbytes({"format":"sanbit.collection.v2","rows":[*two_rows,other_rows[1]]})
    samples=[empty,one,two,third]
    routes={"/__v3/client.mjs":client,"/__v3/WebV2DeploymentGate.mjs":adapter,
            "/__v3/WebV2BrowserPortLab.mjs":port}
    for f,h in OLD_FILES.items():
        routes["/legacy/"+f]=verify_file(prior/"web"/"legacy"/f,h)

    authority=Authority(empty)
    handler=make_handler(authority,routes)
    with ThreadingHTTPServer((HOST,PORT),handler) as site:
        t=threading.Thread(target=site.serve_forever,daemon=True)
        t.start()
        try:
            with tempfile.TemporaryDirectory(prefix="sanbit-v3-browser-qa-",dir=scratch) as staged, sync_playwright() as p:
                staged=Path(staged)
                home,profile=staged/"home",staged/"profile"
                home.mkdir()
                profile.mkdir()
                insist(not list(profile.iterdir()),"not a brand-new test profile")
                ctx1=spawn(p,exe,profile,home)
                try:
                    pid1=wait(lambda:own_process(profile),lambda x:x is not None,"first owned Chromium PID",15)
                    previous,config=check_lab(ctx1,authority,samples)
                finally:
                    ctx1.close()
                wait(lambda:own_process(profile),lambda pid:pid is None,"first Chromium did not fully close",15)
                ctx2=spawn(p,exe,profile,home)
                try:
                    pid2=wait(lambda:own_process(profile),lambda x:x is not None,"second owned Chromium PID",15)
                    insist(pid1!=pid2,"browser process did not rotate")
                    reopen_lab(ctx2,authority,samples,previous,config)
                finally:
                    ctx2.close()
                wait(lambda:own_process(profile),lambda pid:pid is None,"second Chromium did not fully close",15)
                emit("WEB_V2_BROWSER_PORT_LAB_PASS",distinct_chromium_pids=[pid1,pid2],one_disposable_profile=True,
                     fixed_origin=ORIGIN,actual_owned_indexeddb=True,authority=authority.stats(),
                     no_integration=True,helper_old_result_seed=True)
        finally:
            site.shutdown()
            t.join(timeout=5)

if __name__=="__main__":
    main()
