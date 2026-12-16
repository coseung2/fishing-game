#!/usr/bin/env python3
"""Private, additive Windows proof; exact #21 scoring remains the ordinary authority."""
from __future__ import annotations

from contextlib import contextmanager
import ctypes as C
import hashlib
import importlib.util
import json
from pathlib import Path
import sys
import time

BASE_REPLAY = "079a30ee8ec24dc8b183bd395609de3afada12d1"
DECOR_NAME = "aquarium_decor_v1.json"
# Microsoft Keyboard Input Overview documents dedicated Set-1 E0 4B / E0 48.
# The low byte goes in KEYBDINPUT.wScan; KEYEVENTF_EXTENDEDKEY carries E0.
DECOR_ARROW_SCAN = {0x25: 0x4B, 0x26: 0x48}  # Left / Up only.
CANDIDATE_ROW = {"version": 1, "next_id": 2,
                 "items": [{"id": 1, "kind": "wood", "turn": 1, "x": -1, "z": -1}]}
BANDS = ((7, 83, 94, 147), (225, 101, 314, 146))
BUTTONS = ((9, 63, 28, 72), (37, 63, 55, 72), (65, 63, 85, 72))
FIRST_PLAY_SAMPLES = 6
FIRST_PLAY_GAP_NS = 400_000_000
FIRST_PLAY_DISTINCT = 4
FIRST_PLAY_DISTINCT_SPAN_NS = 1_200_000_000
FIRST_PLAY_LIMIT_NS = 18_000_000_000


def base_replay():
    path = Path(__file__).with_name("windows_play_replay.py").resolve()
    data = path.read_bytes().replace(b"\r\n", b"\n")
    if hashlib.sha1(b"blob %d\0" % len(data) + data, usedforsecurity=False).hexdigest() != BASE_REPLAY:
        raise ValueError("The independent original #21 scorer changed")
    spec = importlib.util.spec_from_file_location("_verified_21_replay", path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


class LayoutMismatch(ValueError):
    def __init__(self, reason, observed):
        super().__init__(reason)
        self.observed = observed


def layout_witness(obj):
    """Report only typed allowlisted fields from the disposable generated row."""
    if type(obj) is not dict:
        return {"shape": "not-object"}

    def bounded(value, low, high):
        if type(value) is int and low <= value <= high:
            return value
        if type(value) is float and low <= value <= high:
            return {"type": "float", "value": value}
        return None

    witness = {"version": bounded(obj.get("version"), 0, 10),
               "next_id": bounded(obj.get("next_id"), 0, 1000000)}
    rows = obj.get("items")
    if type(rows) is not list:
        return dict(witness, items="not-array")
    witness["item_count"] = len(rows)
    witness["items"] = []
    for item in rows[:2]:
        if type(item) is not dict:
            witness["items"].append({"shape": "not-object"})
            continue
        kind = item.get("kind")
        witness["items"].append({
            "id": bounded(item.get("id"), 0, 1000000),
            "kind": kind if kind in ("plant", "stone", "wood") else None,
            "turn": bounded(item.get("turn"), 0, 3),
            "x": bounded(item.get("x"), -5, 5),
            "z": bounded(item.get("z"), -2, 3),
        })
    return witness


def ordinary_layout(raw):
    """One exact placement, no arbitrary profile content in this proof."""
    if raw is None or not 20 <= len(raw) <= 1024:
        raise LayoutMismatch("Expected the one expected already-committed decor snapshot",
                             {"shape": "missing-or-out-of-size-bound"})

    def unique(items):
        obj = dict(items)
        if len(obj) != len(items):
            raise ValueError("Duplicate JSON keys in saved decoration")
        return obj

    try:
        obj = json.loads(raw, object_pairs_hook=unique)
    except (ValueError, TypeError) as error:
        raise LayoutMismatch("Invalid or duplicate-key JSON in saved decoration",
                             {"shape": "invalid-json"}) from error
    if obj != CANDIDATE_ROW or any(type(v) is not int for v in (obj["version"], obj["next_id"],
            *(obj["items"][0][name] for name in ("id", "turn", "x", "z")))):
        raise LayoutMismatch("Wrong saved decoration identity, cell, or quarter-turn", layout_witness(obj))
    return obj


def editor_signature(qa, frame):
    # Three separate row buttons of the real panel, not a blurry tile or text
    # score. In the isolated gate these must appear only after explicit E.
    colors = ((34,66,73),(46,87,95),(51,102,91))
    inside = [sum(min(qa.distance(qa.rgb(frame,x,y), b) for b in colors) < 24
                  for x,y in qa.coords(box)) for box in BUTTONS]
    return {"row_tiles": inside, "visible": min(inside) >= 38}


def scene_shift(qa, first, second):
    return [qa.moving_pixels(first, second, bounds, 20, 2) for bounds in BANDS]


class HomeReset:
    """Evidence from one explicit R. Do not accept a broad tank cue by itself."""
    def __init__(self, idle):
        self.limits = [max(8,2*n+5) for n in idle]  # original thresholds
        self.min_delta = None
        self.last_delta = None
        self.max_delta = None
        self.samples = 0
        self.cue_matches = 0
        self.first = None

    def sample(self, cue, delta, frame_token, at):
        self.samples += 1
        self.cue_matches += bool(cue["match"])
        self.last_delta = list(delta)
        if self.min_delta is None:
            self.min_delta = list(delta)
            self.max_delta = list(delta)
        else:
            self.min_delta = [min(a,b) for a,b in zip(self.min_delta,delta,strict=True)]
            self.max_delta = [max(a,b) for a,b in zip(self.max_delta,delta,strict=True)]
        if not cue["match"] or any(x>bound for x,bound in zip(delta,self.limits,strict=True)):
            self.first = None
            return None
        if self.first is None:
            self.first = (frame_token,at,list(delta))
            return None
        previous,t0,anchor0 = self.first
        if frame_token==previous or at-t0 < .18:
            return None  # Repeated framebuffer, or no confirmed temporal separation.
        return {"anchor_delta":list(delta),"first_anchor_delta":anchor0,"anchor_limits":self.limits,
                "home_cue":cue,"distinct_matching_frames":2,"separation_ms":round((at-t0)*1000)}

    def timeout_evidence(self):
        return {"anchor_limits":self.limits,"anchor_min":self.min_delta,"anchor_last":self.last_delta,
                "anchor_max":self.max_delta,"samples":self.samples,"original_tank_cue_matches":self.cue_matches}


def initial_play_observation(qa, read_owned_client, clock=time.monotonic_ns, sleep=time.sleep):
    # Fixed neutral samples after the first accepted normal play, before T
    # can freeze cold camera/rod/physics history. Observe identities and the
    # original in_play cue, not a motion score or a favorable baseline.
    origin = clock()
    deadline = origin + FIRST_PLAY_LIMIT_NS
    observed = []
    distinct = {}
    matches = 0
    for _ in range(FIRST_PLAY_SAMPLES):
        if observed:
            delay = observed[-1] + FIRST_PLAY_GAP_NS - clock()
            if delay > 0:
                sleep(delay / 1_000_000_000)
        if clock() >= deadline:
            break
        raw = read_owned_client()  # Inherited physical HWND/DPI/foreground guarded BitBlt.
        at = clock()
        observed.append(at)
        frame = qa.from_bgra(raw)
        if not qa.in_play(frame, raw):
            break  # Seeing another mode is a failure, not a later restart.
        matches += 1
        distinct.setdefault(qa.sha256(raw).digest(), at)
    current = clock()
    unique_span = (next(reversed(distinct.values())) - next(iter(distinct.values()))) if distinct else 0
    gaps = [b-a for a,b in zip(observed,observed[1:])]
    proof = {"samples": len(observed), "original_in_play": matches, "distinct_frames": len(distinct),
             "elapsed_ms": (current-origin)//1_000_000, "distinct_span_ms": unique_span//1_000_000,
             "sample_clock_ms": [(at-origin)//1_000_000 for at in observed]}
    enough = (len(observed)==matches==FIRST_PLAY_SAMPLES and len(distinct)>=FIRST_PLAY_DISTINCT
              and unique_span>=FIRST_PLAY_DISTINCT_SPAN_NS and all(gap>=FIRST_PLAY_GAP_NS for gap in gaps)
              and current<=deadline)
    return enough, proof


def warm_driftwood(qa, frame):
    """Static visible prop in the canonical (-1,-1) slot, below fish-motion ROI."""
    out = 0
    for x,y in qa.coords((133,153,154,176)):
        r,g,b = qa.rgb(frame,x,y)
        if r >= 53 and r-g >= 8 and g-b >= 9:
            out += 1
    return out


def desktop_type(qa):
    class AquariumDesktop(qa.Desktop):
        """Real target-owned Windows right drag; never synthetic game input."""
        def _emit(self, event, proc, hwnd):
            self.guard(proc,hwnd)
            qa.need(self.SendInput(1,(qa.Input*1)(event),C.sizeof(qa.Input))==1,
                    "Windows refused actual aquarium pointer input")
            self.guard(proc,hwnd)

        def send(self, proc, hwnd, signals):
            # The pinned ordinary driver intentionally only maps simple keys.
            # Keep its original group behavior unless an editor arrow is
            # present; mixed groups are permitted only for held-key cleanup.
            if not any(name in DECOR_ARROW_SCAN for name, _ in signals):
                return super().send(proc, hwnd, signals)
            if len(signals) != 1:
                qa.need(all(not down for _, down in signals), "Unexpected grouped decoration key press")
                for name, down in signals:
                    self.send(proc, hwnd, [(name, down)])
                return
            name, down = signals[0]
            scan = DECOR_ARROW_SCAN[name]
            flags = 0x08 | 0x01 | (0 if down else 0x02)  # SCANCODE | EXTENDEDKEY | optional KEYUP.
            witness = {"vk":name,"scan":scan,"flags":flags,"edge":"down" if down else "up",
                       "map_ex":None,"sent":None,"owned_after":False}
            try:
                self.active_desktop()
                self.guard(proc, hwnd)
                # Non-authoritative runner diagnostic only; never substitute
                # or veto a public dedicated physical Set-1 scan.
                try:
                    mapped = self.MapVirtualKeyW(name, 4)
                    if type(mapped) is int and 0<=mapped<=0xffffffff:
                        witness["map_ex"] = mapped
                except (C.ArgumentError,OSError,TypeError,ValueError,OverflowError):
                    pass
                if down:
                    qa.need(not self.GetAsyncKeyState(name) & 0x8000 or name in self.held,
                            "Unowned arrow already pressed on runner desktop")
                event = qa.Input(1, qa.Union(key=qa.Key(vk=0,scan=scan,flags=flags)))
                self.guard(proc, hwnd)
                sent = self.SendInput(1, (qa.Input * 1)(event), C.sizeof(qa.Input))
                witness["sent"] = sent
                if sent == 1:
                    # Recorded before the final guard; unwind still uses the
                    # exact extended release and never targets a new HWND.
                    if down:
                        self.held.add(name)
                    else:
                        self.held.discard(name)
                qa.need(sent == 1, "Windows rejected dedicated arrow input")
                self.guard(proc, hwnd)
                witness["owned_after"] = True
            finally:
                print("Windows dedicated decor arrow:",json.dumps(witness,separators=(",",":")),flush=True)

        def _point(self, proc, hwnd, px, py):
            x,y = self.guard(proc,hwnd)
            qa.need(8<=px<qa.VIEW[0]-8 and 8<=py<qa.VIEW[1]-8,
                    "Aquarium pointer left the exact client bounds")
            point = qa.Point(x+px,y+py)
            qa.need(self.pointer_is_over(hwnd,point),"Aquarium pointer would target another window")
            vleft,vtop,vwidth,vheight=(self.GetSystemMetrics(k) for k in (76,77,78,79))
            qa.need(vwidth>=qa.VIEW[0] and vheight>=qa.VIEW[1],"Invalid virtual screen geometry")
            dx=round((point.x-vleft)*65535/(vwidth-1))
            dy=round((point.y-vtop)*65535/(vheight-1))
            qa.need(0<=dx<=65535 and 0<=dy<=65535,"Virtual cursor destination is outside the observed desktop")
            # MOVE | ABSOLUTE | VIRTUALDESK; only positively owned coordinates.
            move=qa.Input(0,qa.Union(mouse=qa.Mouse(dx=dx,dy=dy,flags=0xC001)))
            self._emit(move,proc,hwnd)
            observed=qa.Point()
            qa.need(self.GetCursorPos(C.byref(observed)) and self.pointer_is_over(hwnd,observed)
                    and abs(observed.x-point.x)<=2 and abs(observed.y-point.y)<=2,
                    "Physical cursor did not reach the intended aquarium client")

        def right_drag(self, proc, hwnd):
            qa.need(not self.held and not (self.GetAsyncKeyState(0x02)&0x8000)
                    and not (self.GetAsyncKeyState(0x01)&0x8000),
                    "Unexpected external held mouse button")
            self._point(proc,hwnd,300,169)
            self.guard(proc,hwnd)
            initial=qa.Input(0,qa.Union(mouse=qa.Mouse(flags=0x0008)))
            sent=self.SendInput(1,(qa.Input*1)(initial),C.sizeof(qa.Input))
            try:
                qa.need(sent==1,"Windows refused the owned right-drag start")
                self.guard(proc,hwnd)
                for i in range(1,7):
                    self._point(proc,hwnd,300+15*i,169+3*i)
                    time.sleep(.08)
            finally:
                if sent==1:
                    # Like the inherited gate, never send a release to a different HWND.
                    self._emit(qa.Input(0,qa.Union(mouse=qa.Mouse(flags=0x0010))),proc,hwnd)
    return AquariumDesktop


def replay_type(qa):
    class AquariumReplay(qa.Replay):
        _tank_open = False
        stage_checks = ("keyboard_forward","keyboard_lateral","mouse_drag","reset",
                        "tank_escape_pause","editor_open","placed","editor_escape_stays_tank",
                        "reopened_exact_layout","reopened_visible_prop","initial_play_warmup")

        @contextmanager
        def launch(self, attempt):
            # A genuinely new process starts at the title, not at whichever
            # camera was active when the previous client closed.
            self._tank_open=False
            try:
                with super().launch(attempt):
                    yield
            finally:
                self._tank_open=False

        def _aq(self, name, data):
            self.report.setdefault("aquarium", {})[name] = data
            print("Verified aquarium:",name,json.dumps(data,separators=(",",":")),flush=True)

        def _state(self, in_tank=True):
            def verify(frame,raw):
                if in_tank:
                    cue=qa.aquarium_evidence(frame,raw)
                    return cue if cue["match"] else None
                title,match=qa.title_evidence(frame,raw)
                return title if match and not qa.aquarium_evidence(frame,raw)["match"] else None
            return self.seek(verify,30,"ordinary tank home" if in_tank else "real Esc pause title, not a tank frame",
                             full_client=True)

        def _navigation(self):
            home,_=self._state()
            resets={}
            # Original stable empty scene: anchored stone and foliage in two
            # distinct rims; no fish, editor UI, or click-driven position seam.
            for name, action in (("keyboard_forward",lambda:self.key(ord("W"),1.45)),
                    ("keyboard_lateral",lambda:self.key(ord("D"),1.25)),
                    ("mouse_drag",lambda:self.desktop.right_drag(self.proc,self.hwnd))):
                start=self.frame()
                time.sleep(.40)
                mid=self.frame()
                time.sleep(.40)
                before=self.frame()
                idle=[max(a,b) for a,b in zip(scene_shift(qa,start,mid),scene_shift(qa,mid,before),strict=True)]
                minimum=[max(12,2*n+8) for n in idle]
                action()
                def shifted(frame):
                    found=scene_shift(qa,before,frame)
                    if all(x>=y for x,y in zip(found,minimum,strict=True)):
                        return {"idle":idle,"after":found,"required":minimum}
                    return None
                _,metrics=self.seek(shifted,22,f"genuine aquarium {name} physical camera parallax")
                self._aq(name,metrics)
                self.key(ord("R"))
                # The host compositor can still show the previous moving
                # view after R. Wait only here for actual original home
                # framing, not the first frame with a broad aquarium cue.
                observer=HomeReset(idle)

                def restored(frame,raw):
                    return observer.sample(qa.aquarium_evidence(frame,raw),scene_shift(qa,home,frame),
                                           qa.sha256(raw).digest(),time.monotonic())

                _,reset=self.seek(restored,12,"two fresh original aquarium home frames after R",
                                  full_client=True,details=observer.timeout_evidence)
                resets[name]=reset
            self._aq("reset",{"by_motion":resets})

        def play(self):
            if self._tank_open:
                if self.report["stage"]=="empty-tank-control":
                    self._navigation()
                self.key(0x1B)
                facing,cue = self._state(in_tank=False)
                qa.need(qa.palette(facing)>=24,"Pause did not restore the original full lake renderer")
                self._tank_open=False
                self._aq("tank_escape_pause",cue)
            super().play()  # exact original trusted Enter and original play matcher
            if self.report["stage"]=="title":
                qa.need("initial_play_warmup" not in self.report.get("aquarium",{}),
                        "Initial lake preflight must run exactly once")
                ok, proof=initial_play_observation(qa, lambda: self.desktop.scan_frame(
                    self.proc,self.hwnd,full_client=True))
                if not ok:
                    self.visual_timeout("fixed first active lake observation before T",proof)
                    raise qa.Failure("First ordinary play did not deliver the fixed active-frame preflight")
                self._aq("initial_play_warmup",proof)

        def tank(self):
            frame=super().tank()
            self._tank_open=True
            if self.report["stage"]=="empty-tank-control":
                self._empty_floor_shape=warm_driftwood(qa,frame)
            return frame

        def _panel(self, opened):
            def check(frame,raw):
                visible=editor_signature(qa,frame)
                here=qa.aquarium_evidence(frame,raw)
                return visible if here["match"] and visible["visible"]==opened else None
            return self.seek(check,25,"authentic Korean aquarium editor panel " +
                             ("opened" if opened else "closed while still inside tank"),full_client=True)

        def _decorate(self):
            file=self.journal.with_name(DECOR_NAME)
            original_catch=qa.read_raw(self.journal)
            qa.need(original_catch is not None, "No original real catch before optional decoration")
            qa.journal_row(original_catch)
            self._first_catch_sha = qa.sha256(original_catch).hexdigest()
            qa.need(qa.read_raw(file) is None,"Fresh linked profile already has decorations")
            before=self.frame()
            qa.need(not editor_signature(qa,before)["visible"],"Editor visible before explicit trusted input")
            qa.need(hasattr(self,"_empty_floor_shape"),"Missing original empty slot visual control")
            self.key(ord("E"))
            _,proof=self._panel(True)
            self._aq("editor_open",proof)
            # Same already-validated authored two-cell driftwood; safe rear
            # row, never occludes the existing original resident motion ROI.
            for key in (ord("3"),0x25,0x26,ord("R"),0x0D):
                self.key(key)
            result=qa.polling(lambda:qa.read_raw(file),18,"UI committed the separate on-disk decor")
            try:
                saved=ordinary_layout(result)
            except LayoutMismatch as e:
                # Fresh, owned QA profile and generated data only: no raw
                # file bytes, path, arbitrary fields, or private settings.
                details = {"expected": CANDIDATE_ROW, "observed": e.observed,
                           "bytes": len(result), "sha256": qa.sha256(result).hexdigest()}
                self.report["decor_layout_mismatch"] = details
                print("Windows decor layout mismatch:", json.dumps(details,separators=(",",":")),flush=True)
                raise qa.Failure(str(e)) from e
            self._decor_raw=result
            qa.need(qa.read_raw(self.journal)==original_catch,"Decor interaction modified the original catch journal")
            self._aq("placed",{"row":saved,"sha256":qa.sha256(result).hexdigest(),"first_pid":self.proc.pid})
            self.key(0x1B)
            _,proof=self._panel(False)
            self._aq("editor_escape_stays_tank",proof)
            self._visible_wood("visible newly placed driftwood")

        def _visible_wood(self, descriptor):
            def find(frame):
                mask=warm_driftwood(qa,frame)
                return mask if mask>=max(12,self._empty_floor_shape+8) else None
            _,mask=self.seek(find,15,descriptor)
            return {"new_warm_prop_pixels":mask,"empty_slot_warm_pixels":self._empty_floor_shape}

        def resident(self, empty):
            # Preserve original strict home/perimeter + moving resident proof;
            # the new low floor slot is below its analysis crop.
            metrics=super().resident(empty)
            if self.report["stage"]=="tank":
                self._decorate()
            elif self.report["stage"]=="restored-tank":
                result=qa.read_raw(self.journal.with_name(DECOR_NAME))
                caught=qa.read_raw(self.journal)
                qa.need(result==self._decor_raw and caught is not None and qa.sha256(caught).hexdigest()==self._first_catch_sha,
                        "Distinct process changed exact catch or layout bytes")
                qa.need(self.proc.pid!=self.report["process_details"][0]["pid"],"Not a fresh Windows process")
                self._aq("reopened_exact_layout",{"row":ordinary_layout(result),
                    "sha256":qa.sha256(result).hexdigest(),"catch_sha256":self._first_catch_sha,"pid":self.proc.pid})
                self._aq("reopened_visible_prop",self._visible_wood("visible driftwood after true restart"))
            return metrics

        def run(self):
            super().run()
            qa.need(set(self.report.get("aquarium",{}))==set(self.stage_checks),
                    "One or more new aquarium witnesses absent despite successful stock milestones")
            qa.need(qa.read_raw(self.journal.with_name(DECOR_NAME))==self._decor_raw,
                    "Closing the reopened game changed the persisted aquarium layout")

    return AquariumReplay


if __name__ == "__main__":
    qa=base_replay()
    qa.Desktop=desktop_type(qa)
    qa.Replay=replay_type(qa)
    try:
        sys.exit(qa.cli())
    except (qa.Failure,OSError,ValueError) as exc:
        print("Aquarium QA preflight:",exc,file=sys.stderr)
        sys.exit(1)
