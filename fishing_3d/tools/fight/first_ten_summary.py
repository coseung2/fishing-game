"""Aggregate exactly 200 FirstTenMinutes.gd rows; no gameplay simulation here."""
import argparse, collections, csv, json, math, pathlib, statistics
p=argparse.ArgumentParser()
p.add_argument("log_dir", type=pathlib.Path)
p.add_argument("out_dir", type=pathlib.Path)
p.add_argument("--count",type=int,default=200)
p.add_argument("--start",type=int,default=1)
a=p.parse_args()
rows={}
bad=[]
for path in sorted(a.log_dir.glob("*.log")):
    for line in path.read_text(errors="replace").splitlines():
        if line.startswith("FIRST10_ROW "):
            row=json.loads(line.removeprefix("FIRST10_ROW "))
            if row["seed"] in rows: raise SystemExit(f"duplicate seed {row['seed']}")
            if "error" in row: raise SystemExit(f"fixture error {row}")
            rows[row["seed"]]=row
        elif "SCRIPT ERROR" in line or line.startswith("ERROR:"): bad.append((path.name,line))
wanted=set(range(a.start,a.start+a.count))
if set(rows)!=wanted or bad: raise SystemExit(f"missing={sorted(wanted-set(rows))}; extra={sorted(set(rows)-wanted)}; errors={bad[:10]}")
rows=list(rows.values())
rows.sort(key=lambda x:x["seed"])
n=len(rows)
full_window=all(r.get("full_window",False) for r in rows)
if any(r.get("full_window",False) for r in rows) and not full_window: raise SystemExit("mixed actual-sale and quote-only modes")
for r in rows:
    o=r["opening"]
    if not (o["map"]=="sanbit_reservoir" and o["hook"]==5 and o["gear"]=="(1, 1, 1)" and o["bait"]=="worm" and o["rig"]=="float" and o["points"]==0 and o["records"]==0 and o["minute"]==320.0 and o["native"]):
        raise SystemExit(f"bad start {r['seed']} {o}")
    if r["gear_first_tick"]>=0 and (r["gear_first_tick"]>36000 or r["gear_points"]<60 or not r["gear_options"]):
        raise SystemExit(f"bad gear result seed {r['seed']}")
    if r["first_land_tick"]>=0 and (r["first_bite_tick"]<0 or r["first_land_tick"]<r["first_bite_tick"] or not r["first_fish"]):
        raise SystemExit(f"bad bite/land seed {r['seed']}")
    if not 0<=r["ticks"]<=36000: raise SystemExit(f"bad horizon {r['seed']}")
a.out_dir.mkdir(parents=True,exist_ok=True)
(a.out_dir/"rows.json").write_text(json.dumps(rows,ensure_ascii=False,indent=2)+"\n")
def sec(x): return round(x/60,4) if x>=0 else None
def delta(r,x,y): return sec(r[x]-r[y]) if r[x]>=0 and r[y]>=0 else None
def pct(k): return round(100*k/n,2)
def fmt(x): return "미달/관측 없음" if x is None else f"{x:.2f}"
def quantile(vals,q):
    vals=sorted(vals); return vals[max(0,math.ceil(q*len(vals))-1)] if vals else None
def stat(k, transform=lambda r,k: sec(r[k])):
    v=[transform(r,k) for r in rows]; known=sorted(x for x in v if x is not None)
    augmented=sorted([x if x is not None else math.inf for x in v])
    def finite(x): return x if math.isfinite(x) else None
    return {"n":len(known),"missing":n-len(known),"min":min(known,default=None),"median_observed":statistics.median(known) if known else None,
            "p90_observed":quantile(known,.9),"max":max(known,default=None),
            "median_all":finite(statistics.median(augmented)),"p90_all":finite(quantile(augmented,.9))}
cast_bite=stat("first_bite_tick",lambda r,k:delta(r,k,"first_cast_tick"))
splash_bite=stat("first_bite_tick",lambda r,k:delta(r,k,"first_splash_tick"))
play_bite=stat("first_bite_tick")
land=stat("first_land_tick"); quote=stat("quote_first_tick"); gear=stat("gear_first_tick")
success3=sum(0<=r["first_land_tick"]<=180*60 for r in rows)
gear10=sum(0<=r["gear_first_tick"]<=600*60 for r in rows)
quote10=sum(0<=r["quote_first_tick"]<=600*60 for r in rows)
species=collections.defaultdict(list)
for r in rows:
    if r["first_fish"]: species[r["first_fish"]["name"]].append(r["first_fish"])
failure=collections.Counter()
for r in rows: failure.update(r["failures"])
affordable=[r["gear_fish"] for r in rows if r["gear_first_tick"]>=0]
top=sorted(rows,key=lambda r:(math.inf if r["first_bite_tick"]<0 else r["first_bite_tick"]-r["first_cast_tick"],r["seed"]),reverse=True)[:math.ceil(n*.1)]
first_all=[r["first_fish"] for r in rows if r["first_fish"]]
late_quote=[{"seed":r["seed"],"quote_seconds":sec(r["quote_first_tick"]),"end_seconds":sec(r["ticks"]),"failures":r["failures"]} for r in rows if r["quote_first_tick"]>=0 and r["gear_first_tick"]<0]
first_positive=sum(f.get("sellable_won",0)>0 for f in first_all)
first_in_bait=sum(f.get("sellable_won",0)==0 for f in first_all)
first_cash_positive=sum(f.get("immediate_cash_won",0)>0 for f in first_all)
tail_vals=[delta(r,"first_bite_tick","first_cast_tick") for r in top]
out={"count":n,"actual_shop_path_measured":not full_window,"first_fish_sellable_positive":first_positive,"first_fish_zero_sellable":first_in_bait,"first_fish_immediate_cash_positive":first_cash_positive,"first_fish_bag_median_won":statistics.median([f["bag_quote_won"] for f in first_all]) if first_all else None,"first_fish_sellable_median_won":statistics.median([f.get("sellable_won",0) for f in first_all]) if first_all else None,"late_quote_no_gear":late_quote,"longest_10pct_bite_mean_s":statistics.mean(tail_vals) if all(x is not None for x in tail_vals) else None,"cast_to_first_bite_seconds":cast_bite,"splash_to_first_bite_seconds":splash_bite,"play_to_first_bite_seconds":play_bite,
     "play_to_first_land_seconds":land,"play_to_affordable_sale_quote_seconds":quote,"play_to_shop_gear_enabled_seconds":gear,
     "first_land_le_180s":success3,"quote_le_600s":quote10,"shop_gear_le_600s":gear10,"gear_success_fish_median":statistics.median(affordable) if affordable else None,
     "gear_success_fish_min":min(affordable,default=None),"gear_success_fish_max":max(affordable,default=None),
     "first_fish_species":{k:len(v) for k,v in species.items()},"failures":dict(failure),"native_fights":sum(r["native_fights"] for r in rows),"classic_fights":sum(r["classic_fights"] for r in rows)}
(a.out_dir/"summary.json").write_text(json.dumps(out,ensure_ascii=False,indent=2)+"\n")
fields=["seed","weather","day","first_cast_s","first_splash_s","first_bite_play_s","first_bite_cast_s","first_bite_splash_s","first_land_s","species","cm","grams","bag_quote_won","sellable_won","immediate_cash_won","casts","landings","native_fights","classic_fights","affordable_quote_s","gear_enabled_shop_s","fish_until_gear","gear_points","gear_options","final_phase","final_screen","failures"]
with (a.out_dir/"seeds.csv").open("w",newline="",encoding="utf-8-sig") as f:
    w=csv.DictWriter(f,fieldnames=fields); w.writeheader()
    for r in rows:
        fish=r["first_fish"]; w.writerow(dict(seed=r["seed"],weather=r["opening"]["weather"],day=r["opening"]["day"],first_cast_s=sec(r["first_cast_tick"]),first_splash_s=sec(r["first_splash_tick"]),first_bite_play_s=sec(r["first_bite_tick"]),first_bite_cast_s=delta(r,"first_bite_tick","first_cast_tick"),first_bite_splash_s=delta(r,"first_bite_tick","first_splash_tick"),first_land_s=sec(r["first_land_tick"]),species=fish.get("name",""),cm=fish.get("cm"),grams=fish.get("grams"),bag_quote_won=fish.get("bag_quote_won"),sellable_won=fish.get("sellable_won"),immediate_cash_won=fish.get("immediate_cash_won"),casts=r["casts"],landings=r["landings"],native_fights=r["native_fights"],classic_fights=r["classic_fights"],affordable_quote_s=sec(r["quote_first_tick"]),gear_enabled_shop_s=sec(r["gear_first_tick"]),fish_until_gear=r["gear_fish"] if r["gear_fish"]>=0 else None,gear_points=r["gear_points"],gear_options=";".join(r["gear_options"]),final_phase=r["final_phase"],final_screen=r["final_screen"],failures=json.dumps(r["failures"],ensure_ascii=False)))
report=["# 산빛 새 저장 첫 10분 — 200 시드","",("전체시간 어획 전용: 실제 관리소 판매/장비 구매 활성은 미측정." if full_window else "실제 관리소 이동·판매 포함."),"",f"관측 {n}/{n}. 시간 단위 초, 게임 플레이 시작(제목에서 Enter) 기준이며, 투척 기준은 별도 표기. 600초 내 관측하지 못한 이벤트는 미관측으로 남긴다.","","| 지표 | 관측 수 | 전체 중앙 | 전체 p90 | 관측 최소~최대 |","|---|---:|---:|---:|---:|"]
for label,s in [("투척 놓음→첫 유효 입질",cast_bite),("착수→첫 유효 입질",splash_bite),("플레이 시작→첫 입질",play_bite),("플레이 시작→첫 랜딩",land),("어망 판매 견적+지갑 6,000원",quote),("실제 관리소 판매 후 구매 버튼 활성",gear)]:
    if full_window and s is gear:
        report.append("| 실제 관리소 판매 후 구매 버튼 활성 | 미측정 | 미측정 | 미측정 | 미측정 |")
        continue
    report.append(f"| {label} | {s['n']}/{n} | {(fmt(s['median_all']) if s['median_all'] is not None else '600초 내 미도달')} | {(fmt(s['p90_all']) if s['p90_all'] is not None else '600초 내 미도달')} | {fmt(s['min'])}~{fmt(s['max'])} |")
report+=["",f"- **3분 안 첫 랜딩:** {success3}/{n} ({pct(success3)}%).",f"- **10분 안 견적상 장비 가능:** {quote10}/{n} ({pct(quote10)}%).",("- **실제 상점 장비 버튼 활성:** 미측정(전체 어획 전용)." if full_window else f"- **10분 안 실제 상점 장비 버튼 활성:** {gear10}/{n} ({pct(gear10)}%)."),f"- 장비 성공 시 조건부 첫 장비까지 마릿수 중앙 {statistics.median(affordable) if affordable else '미관측'}, 범위 {min(affordable,default='-')}~{max(affordable,default='-')}. 성공자 시간 중앙 {fmt(gear['median_observed'])}, p90 {fmt(gear['p90_observed'])}초. 전체 중앙/p90은 미관측을 제거하지 않음.","","## 첫 물고기 어종과 판매 값","| 어종 | 마릿수 | 표기 bag 값 중앙(원) | 실제 어망 판매 가능 값 중앙(원) | 값 범위(원) |","|---|---:|---:|---:|---:|"]
for k,v in sorted(species.items(),key=lambda kv:(-len(kv[1]),kv[0])):
    vals=[f["bag_quote_won"] for f in v]; sale=[f.get("sellable_won",0) for f in v]
    report.append(f"| {k} | {len(v)} | {statistics.median(vals):g} | {statistics.median(sale):g} | {min(vals)}~{max(vals)} |")
report+=["","첫 물고기 bag 값은 카탈로그·실제 길이로 계산한 견적이며, 작은 생미끼통 예외와 구분한다. 즉시 지갑 수익은 CSV에 별도 기록.", f"- 첫 물고기 실제 판매 가능 {first_positive}/{n}, 판매 가능 값 0원(생미끼통 등) {first_in_bait}/{n}, 즉시 현금수익 양수 {first_cash_positive}/{n}.", f"- 견적 달성 후 10분 안 상점 장비 버튼 미달 {len(late_quote)}건: {late_quote}.", f"- 최장 10% 투척→입질 평균 {fmt(out['longest_10pct_bite_mean_s'])}초(미관측 포함이면 평균 미보고).","","## 투척→입질이 가장 긴 상위 10% (20 시드)","| 시드 | 입질 (초) | 첫 물고기 (초) | 어종 |","|---:|---:|---:|---|"]
for r in top: report.append(f"| {r['seed']} | {fmt(delta(r,'first_bite_tick','first_cast_tick'))} | {fmt(sec(r['first_land_tick']))} | {r['first_fish'].get('name','-')} |")
report+=["","## 시험 조건","- Godot 4.8 Linux headless, 실제 ABI3 native 확장. 기본 새 저장, 산빛 새벽 05:20, 지렁이/5호/찌/등급(1,1,1), 자동 장력 보조. 출발 후 Walker로 부두 끝 접근; 52 tick 차지, 타이머에 실제 입질 때 지연 0.12초 후 챔질. 고정 60 Hz 게임 ticks, 원래 낚시/어군/날씨/시계/낚시터/원자적 어망 및 지갑 경로 유지. 개인 appearance RNG만 독립 균등 시드로 고정(게임에서는 randomize), 그 외 global/weather/bycatch/home 시드 고정. 정상 값/밸런스 수정 없음.","- 가상의 일괄 입력 정책: 장력 85%에서 감기 해제, 65% 아래 다시 감기, 짧은 로드 들기, 실제 뜰채/들기·기록. 새 부품 정비 3초, 결과 확인 1초, 재투척 1.5초, 상점 2초를 가정. 보호종도 동일 bag 선택(방생 보상은 CSV/JSON 견적으로 별도). 판매 대상 견적+지갑이 6,000원에 도달하면 실제 도보 경로로 관리소 문턱 접근, 상점 열기/정상 매각, 3호 원줄 등의 장비 버튼 활성 여부 확인. 구매 버튼을 누르거나 실제 등급을 바꾸지 않음.","- 실제 라이브 10분을 빠르게 재생하는 모델이지 사람의 실기 200회/반응시간 분포/Forward+ 프레임 성능이 아니다. 초보자 조작 숙련도, 장소 탐색, 기다림, 종료/재접속 등의 행동은 포함되지 않음. 첫 장비 목표는 가장 저렴한 장비(3호 원줄 6,000원, 바늘 3호도 6,000원) 기준. 10분 중단 후 수익을 추정하지 않는다.",f"- 실제 겨루기 Native {out['native_fights']}회 / Classic {out['classic_fights']}회(첫 학습 기존 경로). 실패 분류 {dict(failure)}. 정상 종료 시 기존 ObjectDB/RID 경고는 환경 로그에 보존.","- 원본 제품 트리 변경 없음. 정확 SHA/라이브러리 provenance는 evidence README를 참조."]
(a.out_dir/"report.md").write_text("\n".join(report)+"\n",encoding="utf8")
print(json.dumps(out,ensure_ascii=False,indent=2))
