"""Counterfactual table from recorded catch events, not a gameplay simulation."""
import argparse, collections, csv, json, math, pathlib
P=argparse.ArgumentParser()
P.add_argument("rows",type=pathlib.Path,help="rows.json produced by first_ten_summary.py")
P.add_argument("catalog",type=pathlib.Path)
P.add_argument("out",type=pathlib.Path)
P.add_argument("--profiles",type=pathlib.Path,help="old diagnostic logs: mapping 'start_seed /isolated/profile' to actual catch log")
P.add_argument("--route-ticks",type=int,default=641,help="measured dock-to-shop and sale ticks; 641 in 48/48 baseline successes")
P.add_argument("--count",type=int,default=200)
a=P.parse_args()
rows=json.load(a.rows.open())
if len(rows)!=a.count or len({r["seed"] for r in rows})!=a.count:
    raise SystemExit("wrong/duplicate row count")
cat={r["species_id"]:r for r in json.load(a.catalog.open())}
profiles={} if not a.profiles else {int(x.split(maxsplit=1)[0]):pathlib.Path(x.split(maxsplit=1)[1].strip()) for x in a.profiles.read_text().splitlines()}
def rnd(x): return math.floor(x+.5)
def price(species,cm):
    r=cat[species]
    return max(1,rnd(r["value"]*max(.6,min(2,cm/max(1,r["nominal_cm"])))))
cases=[]
for row in rows:
    s=row["seed"]
    modern=all("nominal_points" in e for e in row["trace"])
    if not modern:
        start=max((seed for seed in profiles if seed<=s),default=None)
        if start is None: raise SystemExit(f"old record needs --profiles, seed {s}")
        fs=list(profiles[start].rglob(f"first10-seed-{s}/catch.catch-log-v1.json"))
        if len(fs)!=1: raise SystemExit(f"expected one fresh save log seed {s}")
        recent=json.load(fs[0].open())["recent"]
        if len(recent)!=len(row["trace"]): raise SystemExit(f"catch count mismatch seed {s}")
    previous=half=full=observed_half=0
    events=[]
    for i,e in enumerate(row["trace"]):
        cm=e["cm"] if modern else recent[i]["cm"]
        if not modern and recent[i]["species"]!=e["species"]: raise SystemExit(f"species mismatch seed {s}")
        v=price(e["species"],cm)
        if modern and e["nominal_points"]!=v: raise SystemExit(f"nominal mismatch seed {s}")
        delta=e["sale_quote"]-previous
        bait=delta==0
        if delta!=v and not (bait and cm<=13.000000001): raise SystemExit(f"quote mismatch seed {s}: {delta}/{v}")
        if modern and bool(e["bucket_delta"])!=bait: raise SystemExit(f"bucket mismatch seed {s}")
        if bait:
            half+=max(1,rnd(v/2))
            full+=v
            if modern: observed_half+=e["half_points"]
        previous=e["sale_quote"]
        base_cash=e["cash"]-observed_half
        events.append({"tick":e["t"],"species":e["species"],"cm":cm,"bag_points":v,"bait":bait,
                       "base_cash":base_cash,"base_sale":e["sale_quote"],"a":base_cash+e["sale_quote"],
                       "b":base_cash+e["sale_quote"]+half,"c":base_cash+e["sale_quote"]+full})
    cases.append({"seed":s,"events":events,"end_tick":row["ticks"],"full_window":row.get("full_window",False)})
a.out.mkdir(exist_ok=True,parents=True)
(a.out/"policy_replay_inputs.json").write_text(json.dumps(cases,ensure_ascii=False,indent=2))
grid=[]
for cost in (30,40,50,60):
    for policy in "abc":
        hits=[]
        unresolved=[]
        for c in cases:
            t=next((e["tick"] for e in c["events"] if e[policy]>=cost),None)
            if t is not None and t+a.route_ticks<=36000: hits.append(c["seed"])
            if t is None and c["end_tick"]<36000: unresolved.append(c["seed"])
        grid.append({"cost_won":cost*100,"policy":policy,"count":len(hits),"total":len(cases),
                     "pct":len(hits)*100/len(cases),"unresolved":len(unresolved),"upper_pct":(len(hits)+len(unresolved))*100/len(cases),"seeds":hits,"unresolved_seeds":unresolved})
(a.out/"policy_grid.json").write_text(json.dumps(grid,ensure_ascii=False,indent=2))
with (a.out/"policy_grid.csv").open("w",newline="",encoding="utf-8-sig") as f:
    w=csv.DictWriter(f,fieldnames=["cost_won","policy","count","total","pct","unresolved","upper_pct"]);w.writeheader()
    for g in grid:w.writerow({k:g[k] for k in w.fieldnames})
report=["# 첫 장비 10분 가격×미끼통 정책 재계산","",
        "같은 기록의 어종·길이·시각과 기존 의뢰/판매 견적을 사용하며 작은 물고기를 (a)0원, (b)반값(100원 단위 반올림), (c)제값 어망 판매로 계산. 실제 도크→관리소→매각 버튼 활성에 드는 관측 641 ticks를 더함. 신규 시나리오를 직접 시뮬레이션한 표는 아님. 원래 목표 달성 후 조기에 종료한 행에서 더 늦은 반대정책 달성은 미관측으로 범위를 표시한다.","",
        "| 가격 | 가: 0원 | 나: 반값 | 다: 제값 |","|---:|---:|---:|---:|"]
for c in (3000,4000,5000,6000):
    report.append("| "+str(c)+"원 | "+" | ".join((f"{g['pct']:g}% ({g['count']}/{g['total']})" if not g['unresolved'] else f"{g['pct']:g}~{g['upper_pct']:g}% (미관측 {g['unresolved']})") for g in grid if g["cost_won"]==c)+" |")
(a.out/"policy_grid.md").write_text("\n".join(report)+"\n")
print("\n".join(report))
