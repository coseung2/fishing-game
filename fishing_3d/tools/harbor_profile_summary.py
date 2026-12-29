"""Summarize raw HARBOR_PROFILE_JSON lines. Keep original logs for review."""
import argparse
import json
from pathlib import Path
from statistics import median

SPAN = {
    "Enter handler total": ("input.begin", "input.return"),
    "Travel total": ("travel.begin", "travel.pause_menu.done"),
    "Old place remove/free": ("travel.remove_old.begin", "travel.free_old.done"),
    "Factory load/new": ("travel.free_old.done", "travel.create.done"),
    "Add child / ready / make": ("travel.add_child.begin", "travel.add_child.done"),
    "Bake read/decompress": ("bake.read.begin", "bake.read.done"),
    "Estuary build": ("build.begin", "build.end"),
    "Village": ("build.quay.done", "build.village.done"),
    "Village lots": ("village.lots.begin", "village.lots.done"),
    "Forest": ("woods.begin", "woods.end"),
    "Forest floor": ("woods.hinterland.done", "woods.forest_floor.done"),
    "Graphics apply + bindings": ("travel.add_child.done", "travel.graphics.done"),
    "Arrive": ("arrive.begin", "arrive.end"),
    "Warmup": ("travel.arrive.done", "travel.warmup.done"),
    "Final play menu": ("travel.pause_menu.done", "title.play_menu.done"),
}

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
    if j["real_forward_plus"]:
        f = j["frames"]
        if len(f) != 12 or any(r["no"] != i+1 for i,r in enumerate(f)):
            raise ValueError(f"{filename}: incomplete real frame trace")
        spans["Enter -> first post_draw"] = f[0]["post_us"]/1000
        spans["Enter -> 12th post_draw"] = f[11]["post_us"]/1000
        spans["Input return -> first post_draw"] = (f[0]["post_us"]-t["input.return"])/1000
    return j, spans

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("logs", nargs="+")
    args = ap.parse_args()
    data = [read(log) for log in args.logs]
    cohort = {(j["base_sha"], j["bake_bin_sha256"], j["real_forward_plus"],
               j["gpu_counters"], j["gpu"], j["viewport_size"], j["root_msaa"],
               j["period"], j["weather"], j["preset"]) for j,_ in data}
    if len(cohort) != 1:
        raise SystemExit("Different source/render/settings/weather cohorts; do not pool them.")
    print("MODE", "REAL Forward+ post_draw" if data[0][0]["real_forward_plus"] else "HEADLESS validation only")
    print("Inclusive nested spans (ms; do NOT sum):")
    shared = set.intersection(*(set(s) for _,s in data))
    for name in list(SPAN)+["Enter -> first post_draw", "Input return -> first post_draw", "Enter -> 12th post_draw"]:
        if name in shared:
            vals = [s[name] for _,s in data]
            print(f"{name:35s} median {median(vals):10.3f}  samples {[round(v,3) for v in vals]}")
    print("\nAdjacent event deltas, first run (ms; consecutive intervals, sum to input.return):")
    rows = data[0][0]["events_us_from_enter"]
    for (start,a),(end,b) in zip(rows,rows[1:]):
        print(f"{(end-start)/1000:10.3f}  {a} -> {b}")
    print("\nRender counters are latest-frame values, optional, not a residency/upload breakdown.")
if __name__ == "__main__":
    main()
