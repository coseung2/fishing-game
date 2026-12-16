#!/usr/bin/env python3
"""Exact c41 native replay plus one externally timed, non-adaptive W witness."""
from __future__ import annotations

import hashlib
import importlib.util
import json
import os
from pathlib import Path
import sys
import threading
import time

GODOT_REPLAY="ci/qa/windows_aquarium_replay.py"
C41_REPLAY_BLOB="d8e691375e17c319be9e3cc3ac85ce4a0b0a0f5d"
HEAD_REF="qa/aquarium-windows-owner-package-v2-20261216"
REPO="coseung2/fishing-game"
W=ord("W")
# No movement input may be coincident with the fixed walk. Arrow, page, ctrl,
# shift, space, crouch, zoom and inherited cast keyboard/mouse controls.
NEUTRAL_KEYS=(W,ord("A"),ord("S"),ord("D"),ord("C"),0x20,0x21,0x22,0x25,0x26,0x27,0x28,
              0x10,0x11,0x12,1,2)
BANDS=((42,52,245,74),(24,128,140,151))
MS=1_000_000
HOLD_MS, CEILING_MS = 1000, 1100
SLOTS_MS=(150,500,800)
SLOT_LATE_MS=150
JOIN_MS=170


def wait_until(deadline,clock=time.monotonic_ns,sleep=time.sleep):
    while (left:=deadline-clock()) > 0:
        sleep(left/1_000_000_000)


def fixed_hold(prepare,edge,sample,is_play,clock=time.monotonic_ns,sleep=time.sleep):
    """The sampler has no input function and is joined only AFTER key-up."""
    ready,armed,stop=(threading.Event() for _ in range(3))
    down,up={},{}
    samples=[{"slot_ms":slot,"state":"not_read"} for slot in SLOTS_MS]
    distinct=set()
    sampler_error=False
    input_guard_ok=True
    release_owned=None

    def observe():
        nonlocal sampler_error
        try:
            prepare()
            ready.set()
            if not armed.wait(2.0) or stop.is_set() or down.get("sent")!=1:
                return
            origin=down["after"]
            deadline=origin+HOLD_MS*MS
            for row in samples:
                due=origin+row["slot_ms"]*MS
                if stop.wait(max(0,due-clock())/1_000_000_000):
                    return
                started=clock()
                if started<due or started>due+SLOT_LATE_MS*MS or started>=deadline:
                    row["state"]="missed_slot"
                    continue
                raw,held_before,held_after=sample()
                complete=clock()
                row.update(begin_us=(started-origin)//1000,end_us=(complete-origin+999)//1000,
                           w_before=held_before,w_after=held_after)
                if complete>=deadline:
                    row["state"]="outside_hold"
                    continue
                if not held_before or not held_after:
                    row["state"]="w_not_held"
                    continue
                if not is_play(raw):
                    row["state"]="not_play"
                    continue
                token=hashlib.sha256(raw).digest()
                row["state"]="cached" if token in distinct else "distinct"
                distinct.add(token)
        except Exception:
            sampler_error=True  # no screenshot, path, keyboard data or arbitrary external exception content
        finally:
            ready.set()

    worker=threading.Thread(target=observe,name="owned-game-read-only-witness",daemon=True)
    worker.start()
    try:
        # Prepared before W: do not spend the fixed physical hold setting up a sampler.
        if ready.wait(1.25) and not sampler_error:
            edge(True,down)
            if down.get("sent")==1:
                armed.set()
                wait_until(down["after"]+HOLD_MS*MS,clock,sleep)
    except Exception:
        input_guard_ok=False
    finally:
        try:
            # If the final down ownership check raised after the API accepted,
            # still unwind through the exact same strict input guard.
            if down.get("sent")==1:
                edge(False,up)
                release_owned=clock()
        except Exception:
            input_guard_ok=False
        finally:
            stop.set()
            armed.set()
            worker.join(JOIN_MS/1000)
    lo=(up["before"]-down["after"])//1000 if all(k in d for d,k in ((up,"before"),(down,"after"))) else None
    hi=(up["after"]-down["before"]+999)//1000 if all(k in d for d,k in ((up,"after"),(down,"before"))) else None
    snapshot=[dict(row) for row in samples]
    return {"hold_ms":HOLD_MS,"cap_ms":CEILING_MS,"down_send_count":down.get("sent"),
            "up_send_count":up.get("sent"),"held_min_us":lo,"held_max_us":hi,
            "observer_clean":not sampler_error and not worker.is_alive(),"input_guard_ok":input_guard_ok,
            "samples":snapshot,"distinct_count":sum(s["state"]=="distinct" for s in snapshot)},release_owned


def expect_witness(value):
    """Independent acceptance of the chronological clocks; no visual-score adaptation."""
    if not isinstance(value,dict):
        return False
    samples=value.get("samples")
    lo,hi=(value.get(k) for k in ("held_min_us","held_max_us"))
    if (value.get("hold_ms")!=HOLD_MS or value.get("cap_ms")!=CEILING_MS
            or any(type(value.get(k)) is not int or value[k]!=1 for k in ("down_send_count","up_send_count"))
            or type(lo) is not int or type(hi) is not int
            or not (HOLD_MS*1000 <= lo <= hi <= CEILING_MS*1000)
            or value.get("observer_clean") is not True or value.get("input_guard_ok") is not True
            or value.get("neutral_before") is not True
            or not isinstance(samples,list) or len(samples)!=len(SLOTS_MS)):
        return False
    distinct=0
    previous_end=-1
    for expected,row in zip(SLOTS_MS,samples,strict=True):
        if not isinstance(row,dict) or row.get("slot_ms")!=expected:
            return False
        state=row.get("state")
        if state not in ("missed_slot","not_read","outside_hold","cached","distinct"):
            return False  # off scene, externally held, unowned, or window guard failure is not acceptable
        if state in ("distinct","cached"):
            if state=="cached" and distinct==0:
                return False
            begin,end=(row.get(k) for k in ("begin_us","end_us"))
            if (not all(type(n) is int for n in (begin,end)) or
                    not (expected*1000 <= begin <= (expected+SLOT_LATE_MS)*1000 and
                         previous_end<=begin<=end<HOLD_MS*1000)
                    or row.get("w_before") is not True or row.get("w_after") is not True):
                return False
            previous_end=end
            distinct+=state=="distinct"
    return type(value.get("distinct_count")) is int and value["distinct_count"]==distinct and distinct>=2


def timed_desktop(qa,inherited):
    class FixedWalkDesktop(inherited):
        def neutral_walk(self,proc,hwnd,*,expect_w=False):
            self.guard(proc,hwnd)
            observed=all(bool(self.GetAsyncKeyState(key)&0x8000)==(expect_w and key==W)
                         for key in NEUTRAL_KEYS)
            self.guard(proc,hwnd)
            return observed

        def sampler_prepare(self,proc,hwnd):
            self.active_desktop()
            qa.need(self.GetAwarenessFromDpiAwarenessContext(self.GetThreadDpiAwarenessContext())==2,
                    "Read-only W observation thread must be per-monitor DPI aware")
            self.guard(proc,hwnd)

        def capture_w(self,proc,hwnd):
            start=self.neutral_walk(proc,hwnd,expect_w=True)
            if not start:
                return None,False,False
            raw=self.scan_frame(proc,hwnd,full_client=True)
            return raw,start,self.neutral_walk(proc,hwnd,expect_w=True)

        def timed_w(self,proc,hwnd,down,witness):
            real_send=self.SendInput
            def observe_api(*arguments):
                witness["before"]=time.monotonic_ns()
                delivered=real_send(*arguments)
                witness["after"]=time.monotonic_ns()
                witness["sent"]=delivered
                return delivered
            self.SendInput=observe_api
            try:
                # Exact inherited ownership, virtual-key mapping, KEYUP flags,
                # SendInput order, tracking and unwind; only stamp API bounds.
                self.send(proc,hwnd,[(W,down)])
            finally:
                self.SendInput=real_send
    return FixedWalkDesktop


def timed_replay(qa,inherited):
    class FixedWalkReplay(inherited):
        def walk(self):
            n=self.desktop.neutral_walk
            qa.need(not self.desktop.held and n(self.proc,self.hwnd),"No prior action may move the neutral walk control")
            raw0=self.desktop.scan_frame(self.proc,self.hwnd,full_client=True)
            start=qa.from_bgra(raw0)
            time.sleep(.4)
            raw1=self.desktop.scan_frame(self.proc,self.hwnd,full_client=True)
            before=qa.from_bgra(raw1)
            qa.need(qa.in_play(start,raw0) and qa.in_play(before,raw1) and n(self.proc,self.hwnd),
                    "The initial walk controls were not untouched, ordinarily playing, and neutral")
            idle=[qa.moving_pixels(start,before,b,42,2) for b in BANDS]
            timing,released=fixed_hold(
                lambda:self.desktop.sampler_prepare(self.proc,self.hwnd),
                lambda down,trace:self.desktop.timed_w(self.proc,self.hwnd,down,trace),
                lambda:self.desktop.capture_w(self.proc,self.hwnd),
                lambda raw:qa.in_play(qa.from_bgra(raw),raw))
            timing["neutral_before"]=True
            self.report["fixed_walk_input"]=timing
            print("Windows fixed ordinary W witness:",json.dumps(timing,separators=(",",":")),flush=True)
            qa.need(expect_witness(timing) and released is not None,
                    "One fixed physical W hold did not yield trusted in-play draws inside its safety bound")
            settle=released+450*MS
            qa.need(time.monotonic_ns()<settle,"W observer exceeded the original 0.45 s post-release interval")
            wait_until(settle)
            metrics={"ambient":idle,"required_strictly_above":[max(12,3*a+8) for a in idle],
                     "fixed_walk_input":timing}
            def walked(after):
                diff=[qa.moving_pixels(before,after,b,42,2) for b in BANDS]
                metrics["after_W"]=diff
                if all(m>max(12,3*a+8) for m,a in zip(diff,idle)):
                    return {"ambient":idle,"after_W":diff}
            return self.seek(walked,15,"world parallax from actual W movement",details=lambda:metrics)[1]
    return FixedWalkReplay


def main():
    env=os.environ
    if (sys.platform!="win32" or env.get("GITHUB_REPOSITORY")!=REPO or env.get("GITHUB_ACTOR")!="coseung2" or
            env.get("GITHUB_TRIGGERING_ACTOR")!="coseung2" or env.get("GITHUB_HEAD_REF")!=HEAD_REF or
            env.get("GITHUB_RUN_ATTEMPT")!="1" or Path(env.get("GITHUB_WORKSPACE","")).resolve()!=Path.cwd()):
        raise ValueError("Not the designated private owner run")
    path=Path.cwd()/GODOT_REPLAY
    data=path.read_bytes().replace(b"\r\n",b"\n")
    if hashlib.sha1(b"blob %d\0"%len(data)+data,usedforsecurity=False).hexdigest()!=C41_REPLAY_BLOB:
        raise ValueError("Never start a changed c41 aquarium replay")
    spec=importlib.util.spec_from_file_location("_unchanged_c41_aquarium_replay",path)
    original=importlib.util.module_from_spec(spec)
    sys.modules[spec.name]=original
    spec.loader.exec_module(original)
    qa=original.base_replay()
    old_desktop=original.desktop_type(qa)
    old_replay=original.replay_type(qa)
    qa.Desktop=timed_desktop(qa,old_desktop)
    qa.Replay=timed_replay(qa,old_replay)
    try:
        return qa.cli()
    except (qa.Failure,OSError,ValueError) as error:
        print("Private fixed W replay preflight:",error,file=sys.stderr)
        return 1


if __name__=="__main__":
    try:
        sys.exit(main())
    except (ValueError,OSError) as error:
        print("Private fixed W replay scope refused:",error,file=sys.stderr)
        sys.exit(1)
