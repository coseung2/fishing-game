#!/usr/bin/env python3
"""C41 owner packaging: reject a pathological neutral host; observe the original walk."""
from __future__ import annotations

from contextlib import contextmanager
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import sys
import time

REPO="coseung2/fishing-game"
OWNER="coseung2"
HEAD_REF="qa/aquarium-windows-owner-package-final-20261216"
C41_REPLAY="ci/qa/windows_aquarium_replay.py"
C41_REPLAY_BLOB="d8e691375e17c319be9e3cc3ac85ce4a0b0a0f5d"
FIRST_MS=250
TOTAL_MS=4500
W=ord("W")
HOLD_MIN_US=540_000
HOLD_MAX_US=1_100_000
TRACE_FRAMES=208
_ABSENT=object()


def neutral_host(proof):
    """Use only the completed original six owned, in-play warm-up readbacks."""
    proof=proof if type(proof) is dict else {}
    counts=(proof.get("samples"),proof.get("original_in_play"))
    samples=proof.get("sample_clock_ms")
    elapsed=proof.get("elapsed_ms")
    complete=(all(type(n) is int and n==6 for n in counts)
              and type(samples) is list and len(samples)==6
              and all(type(x) is int and x>=0 for x in samples)
              and all(b-a>=400 for a,b in zip(samples,samples[1:]))
              and type(elapsed) is int and samples[-1]<=elapsed)
    return {"eligible":complete and samples[0]<=FIRST_MS and elapsed<=TOTAL_MS,
            "first_owned_readback_ms":samples[0] if complete else None,
            "elapsed_ms":elapsed if complete else None,
            "first_limit_ms":FIRST_MS,"elapsed_limit_ms":TOTAL_MS}


class WalkTrace:
    """Passive bounded QPC receipts for existing calls, never gameplay acceptance."""
    def __init__(self,clock=time.perf_counter_ns):
        self.clock=clock
        self.origin=clock()
        self.frames=[[None]*6 for _ in range(TRACE_FRAMES)]
        self.edges=[[None]*4 for _ in range(2)]
        self.transport=[[None]*4 for _ in range(2)]
        self.frame_calls=0
        self.input_calls=0
        self.stock_send_calls=0

    @contextmanager
    def observe(self,desktop,expected_child,expected_hwnd):
        own_send=vars(desktop).get("send",_ABSENT)
        own_scan=vars(desktop).get("scan_frame",_ABSENT)
        own_guard=vars(desktop).get("guard",_ABSENT)
        native=desktop.SendInput
        stock_send=desktop.send
        scan=desktop.scan_frame
        guard=desktop.guard
        clock=self.clock
        trace=self

        def received(count, events, size):
            # This is the pinned walk's existing physical W down/up API.
            # No sleeps, locks, I/O, allocation of buffers, serialization,
            # extra guard/capture, changed parameters or result interception.
            i=trace.input_calls
            trace.input_calls=i+1
            if i>=len(trace.edges):
                return native(count,events,size)
            row=trace.edges[i]
            row[2]=count
            row[0]=clock()
            sent=native(count,events,size)
            row[1]=clock()
            row[3]=sent
            return sent

        def sending(child, hwnd, signals):
            i=trace.stock_send_calls
            trace.stock_send_calls=i+1
            before=trace.input_calls
            result=stock_send(child,hwnd,signals)
            if i<2:
                # The original send returned through its pre/post ownership
                # checks. Record existing args only; never ask Windows again.
                row=trace.transport[i]
                row[0]=child is expected_child and hwnd==expected_hwnd
                row[1]=len(signals)==1 and signals[0][0]==W
                row[2]=row[1] and signals[0][1] is (i==0)
                row[3]=before==i and trace.input_calls==i+1
            return result

        def frame(proc, hwnd, *, full_client=False):
            i=trace.frame_calls
            trace.frame_calls=i+1
            if i>=TRACE_FRAMES:
                return scan(proc,hwnd,full_client=full_client)
            row=trace.frames[i]
            checks=0

            def already_guarded(child, window):
                nonlocal checks
                j=checks
                checks=j+1
                if j>=2:
                    return guard(child,window)
                k=1+2*j
                row[k]=clock()
                value=guard(child,window)
                row[k+1]=clock()
                return value

            # Timestamp only the scanner's two existing HWND/foreground/focus
            # checks. No guard override is installed when any W is held.
            desktop.guard=already_guarded
            row[0]=clock()
            try:
                result=scan(proc,hwnd,full_client=full_client)
                row[5]=clock()
                return result
            finally:
                if own_guard is _ABSENT:
                    del desktop.guard
                else:
                    desktop.guard=own_guard

        desktop.SendInput=received
        desktop.send=sending
        desktop.scan_frame=frame
        try:
            yield
        finally:
            desktop.SendInput=native
            if own_send is _ABSENT:
                del desktop.send
            else:
                desktop.send=own_send
            if own_scan is _ABSENT:
                del desktop.scan_frame
            else:
                desktop.scan_frame=own_scan

    def report(self):
        # Relative numbers only; never log pixels, HWND/PID, other keystrokes
        # or filesystem paths. Takes place after inherited keyup or unwind.
        at=lambda v: v-self.origin if v is not None else None
        edges=[]
        for label,row,transport in zip(("down","up"),self.edges[:self.input_calls],self.transport):
            edges.append(dict(edge=label,call_start_ns=at(row[0]),call_return_ns=at(row[1]),
                              requested=row[2],accepted=row[3],stock_owned_return=transport[0],
                              stock_w=transport[1],stock_correct_edge=transport[2],
                              one_native_call=transport[3]))
        return {"clock":"QPC","unit":"ns","frame_calls":self.frame_calls,
                "omitted_tail_frames":max(0,self.frame_calls-TRACE_FRAMES),
                "frame_fields":["scan_begin","pre_owner_begin","pre_owner_return",
                                "post_owner_begin","post_owner_return","scan_return"],
                "frames":[[at(v) for v in row] for row in self.frames[:self.frame_calls]],
                "stock_send_calls":self.stock_send_calls,"input_calls":self.input_calls,"w_sendinput":edges,
                "physical_receipt_bounds_us":receipt_bounds(edges)}


def receipt_bounds(edges):
    if (type(edges) is not list or len(edges)!=2
            or any(type(e) is not dict for e in edges)):
        return None
    down,up=edges
    clocks=[e.get(phase) for e in edges for phase in ("call_start_ns","call_return_ns")]
    if not (all(type(x) is int and x>=0 for x in clocks)
            and all(x<=y for x,y in zip(clocks,clocks[1:]))):
        return None
    d_in,d_out,u_in,u_out=clocks
    return [(u_in-d_out)//1000,(u_out-d_in+999)//1000]


def walk_receipt(proof):
    """One completed original stable-ownership W pair, no claimed game ticks."""
    if (type(proof) is not dict or proof.get("clock")!="QPC" or proof.get("unit")!="ns"
            or any(type(proof.get(k)) is not int or proof[k]!=2 for k in ("stock_send_calls","input_calls"))):
        return False
    edges=proof.get("w_sendinput")
    bounds=receipt_bounds(edges)
    return (bounds is not None and bounds==proof.get("physical_receipt_bounds_us")
            and HOLD_MIN_US<=bounds[0]<=bounds[1]<=HOLD_MAX_US
            and all(row.get("edge")==label and
                    all(type(row.get(k)) is int and row[k]==1 for k in ("requested","accepted")) and
                    all(row.get(k) is True for k in ("stock_owned_return","stock_w","stock_correct_edge","one_native_call"))
                    for label,row in zip(("down","up"),edges,strict=True)))


def replay_type(qa, inherited):
    class HostObservedReplay(inherited):
        _walk_trace=None

        def play(self):
            super().play()
            if self.report["stage"]=="title":
                cadence=neutral_host(self.report["aquarium"]["initial_play_warmup"])
                self.report["owner_neutral_host"]=cadence
                print("Windows owner package neutral host:",json.dumps(cadence,separators=(",",":")),flush=True)
                qa.need(cadence["eligible"],
                        "Original neutral first-play readbacks exceeded the one-shot host preflight; no package")

        def walk(self):
            trace=self._walk_trace=WalkTrace()
            with trace.observe(self.desktop,self.proc,self.hwnd):
                result=super().walk()  # untouched stock 0.4 / W 0.54 / 0.45 / two strict bands
            self._emit_walk_trace()
            qa.need(walk_receipt(self.report.get("owner_walk_qpc")),
                    "Original W did not yield one owned and bounded physical down/up receipt; no package")
            return result

        def _emit_walk_trace(self):
            if self._walk_trace is not None:
                row=self._walk_trace.report()
                self._walk_trace=None
                self.report["owner_walk_qpc"]=row
                print("Windows original walk QPC:",json.dumps(row,separators=(",",":")),flush=True)

        def run(self):
            try:
                return super().run()
            finally:
                # On failure midway through W, inherited launch cleanup owns
                # any release/termination. Nothing is printed before unwind.
                self._emit_walk_trace()

    return HostObservedReplay


def main():
    env=os.environ
    required={"GITHUB_ACTIONS":"true","RUNNER_OS":"Windows","RUNNER_ARCH":"X64",
              "RUNNER_ENVIRONMENT":"github-hosted","GITHUB_REPOSITORY":REPO,"GITHUB_REPOSITORY_OWNER":OWNER,
              "GITHUB_EVENT_NAME":"pull_request","GITHUB_ACTOR":OWNER,"GITHUB_TRIGGERING_ACTOR":OWNER,
              "GITHUB_HEAD_REF":HEAD_REF,"GITHUB_RUN_ATTEMPT":"1"}
    if (sys.platform!="win32" or any(env.get(k)!=v for k,v in required.items())
            or not env.get("GITHUB_WORKSPACE")
            or Path(env["GITHUB_WORKSPACE"]).resolve()!=Path.cwd()):
        raise ValueError("Not the designated private owner run")
    path=Path.cwd()/C41_REPLAY
    data=path.read_bytes().replace(b"\r\n",b"\n")
    if hashlib.sha1(b"blob %d\0"%len(data)+data,usedforsecurity=False).hexdigest()!=C41_REPLAY_BLOB:
        raise ValueError("Never start a changed c41 aquarium replay")
    spec=importlib.util.spec_from_file_location("_unchanged_c41_aquarium_replay",path)
    old=importlib.util.module_from_spec(spec)
    sys.modules[spec.name]=old
    spec.loader.exec_module(old)
    qa=old.base_replay()
    qa.Desktop=old.desktop_type(qa)
    qa.Replay=replay_type(qa,old.replay_type(qa))
    return qa.cli()


if __name__=="__main__":
    try:
        sys.exit(main())
    except (RuntimeError,ValueError,OSError) as error:
        print("Private owner observation refused:",error,file=sys.stderr)
        sys.exit(1)
