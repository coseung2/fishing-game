"""Summarize raw HARBOR_PROFILE_JSON lines. Keep original logs for review."""
import argparse
import json
from pathlib import Path
from statistics import median

SPAN = {
    "Enter handler total": ("input.begin", "input.return"),
    "Travel total": ("travel.begin", "travel.pause_menu.done"),
    "Sanbit weather retirement": ("travel.retire_weather.begin", "travel.retire_weather.done"),
    "Drop previous Gyeonji": ("travel.drop_gyeonji.begin", "travel.drop_gyeonji.done"),
    "Old place remove/free": ("travel.remove_old.begin", "travel.free_old.done"),
    "Old remove_child (exit tree)": ("travel.remove_old.begin", "travel.remove_old.done"),
    "Old free (native aggregate)": ("travel.free_old.begin", "travel.free_old.done"),
    "LiveWater script exit": ("live_water.exit.begin", "live_water.exit.end"),
    "WeatherLook script exit": ("weather.exit.begin", "weather.exit.end"),
    "Factory load/new": ("travel.free_old.done", "travel.create.done"),
    "Add child / ready / make": ("travel.add_child.begin", "travel.add_child.done"),
    "Bake read/decompress": ("bake.read.begin", "bake.read.done"),
    "Estuary build": ("build.begin", "build.end"),
    "Quay total": ("quay.begin", "build.quay.done"),
    "East breakwater -> letters hit": ("build.east_breakwater.done", "bake.hit.harbour_letters_0"),
    "Letters hit -> quay done": ("bake.hit.harbour_letters_0", "build.quay.done"),
    "Quay materials/wall/apron": ("quay.begin", "quay.apron.done"),
    "Quay wall cast/kerbs/tyres": ("quay.scan.begin", "quay.scan.tyres.done"),
    "Quay worker boat": ("quay.worker.begin", "quay.worker.done"),
    "Quay market stall": ("quay.bollards.done", "quay.market_stall.done"),
    "Quay auction hall": ("hall.begin", "hall.end"),
    "Hall assets/openings/plan": ("hall.begin", "hall.window_plan.done"),
    "Hall authored model placement": ("hall.window_plan.done", "hall.model_place.done"),
    "Hall window inserts": ("hall.model_place.done", "hall.window_inserts.done"),
    "Hall piloti collisions": ("hall.window_inserts.done", "hall.piloti_collisions.done"),
    "Hall sign including cache use": ("hall.sign.begin", "hall.sign.done"),
    "Hall roof geometry/commit": ("hall.piloti_model.done", "hall.end"),
    "Quay hall -> lamps": ("quay.hall.done", "quay.street_lamps.done"),
    "Quay things/cart/post coil": ("quay.street_lamps.done", "quay.post_coil.done"),
    "Quay life props/nets": ("quay.post_coil.done", "quay.life_props.done"),
    "Quay drums": ("quay.life_props.done", "quay.drums.done"),
    "Quay marks/civil/ropes": ("quay.drums.done", "quay.ropes.done"),
    "Village": ("build.quay.done", "build.village.done"),
    "Village lots": ("village.lots.begin", "village.lots.done"),
    "Forest": ("woods.begin", "woods.end"),
    "Forest floor": ("woods.hinterland.done", "woods.forest_floor.done"),
    "Graphics apply + bindings": ("travel.add_child.done", "travel.graphics.done"),
    "Arrive": ("arrive.begin", "arrive.end"),
    "Warmup": ("travel.arrive.done", "travel.warmup.done"),
    "Final play menu": ("travel.pause_menu.done", "title.play_menu.done"),
}
for i in range(5):
    SPAN[f"Quay boat {i} build"] = (f"quay.boat.{i}.begin", f"quay.boat.{i}.build.done")
    SPAN[f"Quay boat {i} total"] = (f"quay.boat.{i}.begin", f"quay.boat.{i}.done")
for i in range(4):
    SPAN[f"Skiff {i} mesh load"] = (f"skiff.{i}.begin", f"skiff.{i}.mesh_load.done")
    SPAN[f"Skiff {i} textures"] = (f"skiff.{i}.mesh_load.done", f"skiff.{i}.textures.done")
    SPAN[f"Skiff {i} material overrides"] = (f"skiff.{i}.textures.done", f"skiff.{i}.material_overrides.done")
    SPAN[f"Skiff {i} total"] = (f"skiff.{i}.begin", f"skiff.{i}.end")
for kind in ("AuctionHall", "Cooperative"):
    SPAN[f"Fishery {kind} geometry"] = (f"fishery.{kind}.begin", f"fishery.{kind}.geometry.done")
    SPAN[f"Fishery {kind} mesh commit"] = (f"fishery.{kind}.geometry.done", f"fishery.{kind}.mesh_commit.done")
    SPAN[f"Fishery {kind} scene attach"] = (f"fishery.{kind}.mesh_commit.done", f"fishery.{kind}.attach.done")

def read(filename):
    lines = Path(filename).read_text(encoding="utf-8-sig", errors="replace").splitlines()
    matches = [json.loads(line.split("HARBOR_PROFILE_JSON ", 1)[1])
               for line in lines if line.startswith("HARBOR_PROFILE_JSON ")]
    if len(matches) != 1 or not any(line.startswith("HARBOR_PROFILE_OK ") for line in lines):
        raise ValueError(f"{filename}: expected exactly one complete trace")
    j = matches[0]
    rows = j["events_us_from_enter"]
    if any(rows[i][0] < rows[i-1][0] for i in range(1, len(rows))):
        raise ValueError(f"{filename}: nonmonotonic event trace")
    t = {label: us for us, label in rows}
    spans = {name: (t[b]-t[a])/1000 for name,(a,b) in SPAN.items() if a in t and b in t}
    if any(v < 0 for v in spans.values()):
        raise ValueError(f"{filename}: event interval reversed")
    if j["real_forward_plus"]:
        f = j["frames"]
        if len(f) != 12 or any(r["no"] != i+1 for i,r in enumerate(f)):
            raise ValueError(f"{filename}: incomplete real frame trace")
        spans["Enter -> first post_draw"] = f[0]["post_us"]/1000
        spans["Enter -> 12th post_draw"] = f[11]["post_us"]/1000
        spans["Input return -> first post_draw"] = (f[0]["post_us"]-t["input.return"])/1000
    return j, spans

def cohort(j):
    return (j.get("trace_version",1),j["base_sha"],j["bake_bin_sha256"],j["real_forward_plus"],
            j["gpu_counters"],j.get("pipeline_counters",False),j.get("teardown_detail",False),
            j["gpu"],j.get("gpu_api",""),j.get("render_method",""),j.get("render_driver",""),
            j["viewport_size"],j["root_msaa"],j.get("max_fps",0),j.get("vsync",-1),j["period"],j["weather"],j["preset"])

def group_pairs(data):
    pairs = {}
    for j, s in data:
        ident, mode = j.get("pair_id"),j.get("pair_mode")
        if not ident or mode not in ("cold","warm"): raise ValueError("paired mode requires paired receipts")
        p = pairs.setdefault(ident,{})
        if mode in p: raise ValueError("duplicate pair leg")
        p[mode]=(j,s)
    for ident,p in pairs.items():
        if set(p)!={"cold","warm"}: raise ValueError(f"incomplete pair {ident}")
        c,w=p["cold"][0],p["warm"][0]
        if not c.get("pair_signature") or c["pair_signature"]!=w.get("pair_signature") or c["pid"]==w["pid"]:
            raise ValueError(f"pair receipt/options/PID mismatch {ident}")
    return pairs

def details(j):
    rows = j["events_us_from_enter"]
    print("\nAdjacent main-call deltas, first run (ms; consecutive intervals, sum to input.return):")
    for (start,a),(end,b) in zip(rows,rows[1:]):
        print(f"{(end-start)/1000:10.3f}  {a} -> {b}")
    if j.get("old_direct_child_types"):
        print("\nDirect old-map child types (counts, not native free cost):", j["old_direct_child_types"])
    signals=j.get("old_child_signal_rows",[])
    if signals:
        # Signals are emitted at engine boundaries; a gap is not a class's
        # destructor time, nor necessarily the full subtree exit.
        print("Sampled direct child types:",j.get("old_child_sample_types",{}))
        print("Direct child signal count:",len(signals),"of",2*j.get("old_child_observed_count",j["old_direct_child_count"]))
        print("Largest adjacent signal gaps (ms; not assigned destructor costs):")
        for gap,a,b in sorted(((r2[0]-r1[0],r1,r2) for r1,r2 in zip(signals,signals[1:])),key=lambda v:v[0],reverse=True)[:12]:
            print(f"{gap/1000:10.3f}  {a[1]} {a[2]} -> {b[1]} {b[2]}")
    worker=j.get("render_callback_rows",[])
    if worker:
        print("\nExisting LiveWater callbacks (us from Enter, card ID, thread ID):")
        for r in worker: print(r)
        for card in {r[2] for r in worker}:
            t={r[1]:r[0] for r in worker if r[2]==card}
            if "live_water.card_free.submit" in t and "live_water.card_free.begin" in t:
                print("submit -> callback begin (ms)", card, (t["live_water.card_free.begin"]-t["live_water.card_free.submit"])/1000)
            if "live_water.card_free.begin" in t and "live_water.card_free.end" in t:
                print("callback inclusive (ms)",card,(t["live_water.card_free.end"]-t["live_water.card_free.begin"])/1000)
    if j.get("pipeline_rows"):
        print("\nPipeline counter snapshots (canvas/mesh/surface/draw/specialization, query ms):")
        prev=None
        for start,end,label,counts in j["pipeline_rows"]:
            delta=None if prev is None else [a-b for a,b in zip(counts,prev)]
            print(f"{start/1000:.3f} {label}: counts {counts}, delta {delta}, query {(end-start)/1000:.3f}")
            prev=counts
    print("\nCounters are latest/accumulated values, not a GPU residency/upload or native wait breakdown.")

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--paired", action="store_true", help="compare complete cold/warm pairs, never pool legs")
    ap.add_argument("logs", nargs="+")
    args = ap.parse_args()
    data = [read(log) for log in args.logs]
    if len({cohort(j) for j,_ in data}) != 1:
        raise SystemExit("Different source/render/settings/weather cohorts; do not pool them.")
    print("MODE", "REAL Forward+ post_draw" if data[0][0]["real_forward_plus"] else "HEADLESS validation only")
    shared = set.intersection(*(set(s) for _,s in data))
    ordered = list(SPAN)+["Enter -> first post_draw", "Input return -> first post_draw", "Enter -> 12th post_draw"]
    print("Inclusive nested spans (ms; do NOT sum):")
    if args.paired:
        pairs=group_pairs(data)
        print(f"{len(pairs)} complete isolated-profile pairs: cold, warm, paired warm-minus-cold")
        for name in ordered:
            if name not in shared: continue
            cold=[p["cold"][1][name] for p in pairs.values()]
            warm=[p["warm"][1][name] for p in pairs.values()]
            diff=[w-c for c,w in zip(cold,warm)]
            print(f"{name:38s} cold {median(cold):10.3f} warm {median(warm):10.3f} delta {median(diff):10.3f}")
    else:
        if len({j.get("pair_mode","single") for j,_ in data})!=1:
            raise SystemExit("Mixed cold/warm modes; use --paired.")
        for name in ordered:
            if name in shared:
                vals = [s[name] for _,s in data]
                print(f"{name:38s} median {median(vals):10.3f}  samples {[round(v,3) for v in vals]}")
    details(data[0][0])
if __name__ == "__main__":
    main()
