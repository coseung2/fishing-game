"""Recreate count and weight tables; columns labeled draw never imply a landed catch."""
import argparse
import csv
import hashlib
import json
from collections import Counter
from pathlib import Path

p = argparse.ArgumentParser()
p.add_argument("panel", type=Path)
p.add_argument("old_rows", type=Path)
p.add_argument("out", type=Path)
a = p.parse_args()
cells = [json.loads(l.split(" ", 1)[1]) for l in a.panel.read_text().splitlines() if l.startswith("FIRST_SPECIES_CELL ")]
old = json.loads(a.old_rows.read_text())
assert len(cells) == len({(c["day"],c["site"]) for c in cells}) == 30
assert {c["site"] for c in cells} == {"east_bank","west_bank","dock"}
assert len(old)==len({o["seed"] for o in old})==200
assert {o["opening"]["day"] for o in old} == {1332224}
assert all(o["opening"]["weather"]=="clear" and o["opening"]["minute"]==320 and o["opening"]["gear"]=="(1, 1, 1)" and o["opening"]["hook"]==5 and o["opening"]["rig"]=="float" and o["opening"]["bait"]=="worm" for o in old)
oldname={o["seed"]:o["first_fish"]["name"] for o in old}
a.out.mkdir(parents=True,exist_ok=True)
def write(name,fields,rows):
    with (a.out/name).open("w",newline="",encoding="utf-8-sig") as f:
        w=csv.writer(f); w.writerow(fields); w.writerows(rows)
draws=[]; species=[]; summaries=[]; comparison=[]; bysite={}; total=Counter()
for c in cells:
    assert c["on_floor"] and c["depth"] >= .12 and c["conditions"]=={"time":"dawn","weather":"clear"} and len(c["first_drawn_rows_seed_1_to_n"])==200
    n=c["names"]; weights=c["weights"]; wsum=sum(weights.values()); names=[n[str(i)] for i in c["first_drawn_rows_seed_1_to_n"]]; counts=Counter(names); total.update(counts)
    bysite.setdefault(c["site"],Counter()).update(counts)
    observed,most=counts.most_common(1)[0]; kind="참마자"; share=100*weights.get("29",0)/wsum
    keeper,companion=[n.get(str(i),"-") for i in c["residents"]]
    factors=c["school_factors"]; neutral={i:w/factors[i] for i,w in weights.items()}; neutral_share=100*neutral["29"]/sum(neutral.values())
    summaries.append([c["date"],c["day"],c["site"],c["spot"].get("spot","open"),c["station"],keeper,companion,200,observed,most,counts[kind],share,neutral_share,len(counts)])
    for i,w in weights.items():
        species.append([c["date"],c["site"],i,n[i],counts[n[i]],factors[i],w,100*w/wsum])
    for s,name in enumerate(names,1):
        draws.append([c["date"],c["site"],s,name])
        if c["date"]=="2026-12-29" and c["site"]=="dock": comparison.append([s,name,oldname[s],int(name==oldname[s])])
write("draws.csv","calendar_date site paired_seed splash_species".split(),draws)
write("species.csv","calendar_date site catalog_row species splash_count school_factor actual_game_weight expected_pct".split(),species)
write("cells.csv","calendar_date game_day site spot station keeper companion n top_species top_count chammaja_count chammaja_expected_pct chammaja_pct_if_divide_out_school_only distinct_observed".split(),summaries)
write("prior_dock_comparison.csv","paired_seed new_first_draw prior_first_landed same_species".split(),comparison)
assert len(draws)==6000 and len(comparison)==200
result={"prior_source_sha256":hashlib.sha256(a.old_rows.read_bytes()).hexdigest(),"first_landed_previous":dict(Counter(oldname.values()).most_common()),"first_draw_current_baseline_dock":dict(Counter(r[1] for r in comparison).most_common()),"same_seed_draw_equals_previous_landed":sum(r[-1] for r in comparison),"pooled_all_dates_sites":dict(total.most_common()),"pooled_by_site":{s:dict(c.most_common()) for s,c in bysite.items()}}
(a.out/"summary.json").write_text(json.dumps(result,ensure_ascii=False,indent=2)+"\n")
print(json.dumps(result,ensure_ascii=False))
