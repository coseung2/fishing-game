"""Validate actual session rows and compare them with conditional odds × measured duration.
No claim of exact new-policy gameplay income; model assumes baseline cast/landing rates."""
import argparse, collections, csv, json, math, random, statistics
from pathlib import Path
PLACES=('sanbit_reservoir','tidal_flat','open_sea')
PERIODS=('dawn','day','dusk','night')
LIMIT=216000
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('logs',type=Path)
p.add_argument('out',type=Path)
p.add_argument('--each',type=int,default=5)
p.add_argument('--places',nargs='+',choices=PLACES,default=list(PLACES))
p.add_argument('--first10',type=Path)
a=p.parse_args()
cat=json.loads((Path(__file__).resolve().parents[2]/"catalog.json").read_text())
assert 1<=a.each<=20 and len(set(a.places))==len(a.places)
def wanted(seed): return 'dawn' if 1<=seed<=a.each else 'day' if 51<=seed<=50+a.each else None
rows={}
for log in sorted(a.logs.rglob('*.log')):
    for line in log.read_text(errors='replace').splitlines():
        if 'SCRIPT ERROR:' in line or line.startswith('ERROR:'): raise SystemExit(f'{log}: {line}')
        if not line.startswith('SURPRISE_ROW '): continue
        r=json.loads(line.removeprefix('SURPRISE_ROW '))
        if 'error' in r: raise SystemExit(f'{log}: failed seed: {str(r)[:2000]}')
        key=(r['place'],r['seed'])
        if key in rows or r['schema']!=1 or r['ticks']!=LIMIT or not 0<r['play_ticks']<=LIMIT: raise SystemExit(f'{log}: invalid {key}')
        if r['opening']['period']!=wanted(r['seed']) or r['opening']['bait']!='worm' or not r['opening']['native']: raise SystemExit(f'{log}: unexpected opening {key}')
        ix={c['cast']:c for c in r['casts']}
        if len(ix)!=len(r['casts']) or not ix or r['attempted_casts']<len(ix): raise SystemExit(f'{log}: missing casts {key}')
        if any(not 0<=c['splash_tick']<=LIMIT or c['period'] not in PERIODS for c in ix.values()): raise SystemExit(f'{log}: invalid cast time {key}')
        seen=set()
        for e in r['events']:
            i=e['cast']
            if i in seen or i not in ix or e['kind'] not in ('fish','bycatch'): raise SystemExit(f'{log}: repeated/unlinked event {key}/{i}')
            seen.add(i)
            if not ix[i]['splash_tick']<=e['tick']<=e.get('visible_tick',e['tick'])<=LIMIT or e['period']!=ix[i]['period']: raise SystemExit(f'{log}: invalid event time {key}/{i}')
            if e['kind']=='fish' and bool(e['union'])!=bool(e['rare'] or e['trophy'] or e['outside']): raise SystemExit(f'{log}: wrong union {key}/{i}')
        ec=r['economy']
        if ec['wallet_net_points']+ec['carry_sale_quote_points']!=ec['immediate_cash_plus_quote_points']: raise SystemExit('bad economy')
        rows[key]=r
expected={(m,s) for m in a.places for s in list(range(1,1+a.each))+list(range(51,51+a.each))}
if set(rows)!=expected: raise SystemExit(f'missing={sorted(expected-set(rows))}; extra={sorted(set(rows)-expected)}')
if len({r['opening']['date'] for r in rows.values()})!=1: raise SystemExit('mixed dates')
def pct(xs,q): return sorted(xs)[max(0,math.ceil(len(xs)*q)-1)] if xs else None
def boot(xs):
    rng=random.Random(4406); n=len(xs)
    z=[sum(rng.choice(xs) for _ in range(n))/n for _ in range(2000)]
    return [pct(z,.025),pct(z,.975)]
def visible(e): return e.get('visible',True)
def vt(e): return e.get('visible_tick',e['tick'])
def finite(v): return v if v is not None and math.isfinite(v) else None
def combine(batch):
    counts=collections.Counter(); fails=collections.Counter(); periods={p:collections.Counter() for p in PERIODS}
    first=[]; gaps=[]; unions=[]; econ={}; weights=collections.defaultdict(list)
    for r in batch:
        ev={e['cast']:e for e in r['events'] if visible(e)}
        times=[]
        for c in r['casts']:
            k=periods[c['period']]
            k.update({'casts':1,'hooked':int(c['hooked']),'odd_walk_drawn':int(c['odd_walk_drawn']),'odd_cling_attempts':int(c['odd_attempt']=='cling'),'odd_walk_attempts':int(c['odd_attempt']=='walk')})
            for pol,st in c.get('odds',{}).items(): weights[(c['period'],pol)].append(st)
            assigned=int(c['assigned_row'])
            aclass='rare' if 0<=assigned<len(cat) and cat[assigned].get('rarity')=='rare' else 'other'
            k['assigned_'+aclass]+=1
            if c.get('hooked',False):
                hit=int(c['bite_row'])
                hclass='rare' if 0<=hit<len(cat) and cat[hit].get('rarity')=='rare' else 'other'
                k['hooked_'+hclass]+=1
            e=ev.get(c['cast'])
            if e is None: continue
            if e['kind']=='fish':
                vclass='rare' if e['rare'] else 'other'
                k['visible_'+vclass]+=1
                k['assigned_'+aclass+'_visible_'+vclass]+=1
                k['nominal_'+vclass+'_points']+=e['bag_nominal_points']
            tags=['bycatch','bycatch_'+e.get('method','unknown')] if e['kind']=='bycatch' else ['fish_visible']+[k for k in ('rare','big','trophy','rare_big','outside','outside_applicable') if e[k]]
            if e['union']: tags.append('union'); times.append(vt(e)/3600)
            counts.update(tags); k.update(tags)
        counts['fish_landed']+=sum(e['kind']=='fish' for e in r['events'])
        times.sort(); unions.append(len(times)); first.append(times[0] if times else math.inf); gaps.extend(y-x for x,y in zip(times,times[1:]))
        fails.update(r['failures'])
    for field in ('wallet_net_points','carry_sale_quote_points','immediate_cash_plus_quote_points','realized_sale_points','bait_expense_points','repair_expense_points'):
        xs=[r['economy'][field]*100 for r in batch]
        econ[field.replace('_points','_won_per_hour')]={'mean':statistics.mean(xs),'median':statistics.median(xs),'p10':pct(xs,.1),'p90':pct(xs,.9),'bootstrap_95_mean':boot(xs)}
    n=len(batch); total=sum(unions)
    expected={}
    for pol in sorted({pol for _,pol in weights}):
        union=rare=trophy=big=outside=quote=half=0.
        period_rows={}
        for period in PERIODS:
            z=weights.get((period,pol),[])
            c=periods[period]
            if not z: continue
            stat={k:statistics.fmean(float(v[k]) for v in z) for k in ('rare','outside','trophy','big','fish_union','gross_quote_points','small_half_points','wait_mult')}
            landed=c['fish_visible']; by=c['bycatch']
            union+=landed*stat['fish_union']+by
            rare+=landed*stat['rare']; trophy+=landed*stat['trophy']; big+=landed*stat['big']; outside+=landed*stat['outside']
            quote+=landed*stat['gross_quote_points']*100; half+=landed*stat['small_half_points']*100
            period_rows[period]={'n_casts':c['casts'],'landed':landed,'bycatch':by,**stat}
        expected[pol]={'mode':'conditional odds, fixed actual baseline landed & bycatch volume, not gameplay candidate run','union_per_hour':union/n,'minutes_per_event':60*n/union if union else None,'rare_per_hour':rare/n,'trophy_per_hour':trophy/n,'big_per_hour':big/n,'outside_per_hour':outside/n,'gross_quote_won_hour':quote/n,'bucket_half_if_space_quote_won_hour':half/n,'periods':period_rows}
    return {'n':n,'visible_union':total,'union_per_hour':total/n,'union_bootstrap_95':boot(unions),'minutes_per_event_exposure':60*n/total if total else None,'seeds_without_visible_union':sum(u==0 for u in unions),'seeds_with_visible_union_by20min':sum(v<=20 for v in first),'first_visible_p50_min_right_censored':finite(pct(first,.5)),'first_visible_p90_min_right_censored':finite(pct(first,.9)),'observed_gap_p50':pct(gaps,.5),'counts':dict(counts),'period_counts':{k:dict(v) for k,v in periods.items()},'failures':dict(fails),'economy':econ,'conditional_models':expected}
out={m:{g:combine([r for (q,_),r in rows.items() if q==m and (g=='all' or r['opening']['period']==g)]) for g in ('all','dawn','day')} for m in a.places}
a.out.mkdir(parents=True,exist_ok=True)
if a.first10:
    b=json.loads(a.first10.read_text()); durations=[]; catch_count=0; wall_ticks=0
    for r in b:
        stop=r['quote_first_tick'] if r['quote_first_tick']>=0 else r['ticks']; wall_ticks+=stop; catch_count+=len(r['trace'])
        xs=[e['t'] for e in r['trace']]; durations.extend(y-x for x,y in zip(xs,xs[1:]) if y>x)
    timing={'count':len(b),'complete_intercatch_cycles':len(durations),'cycle_median_seconds':statistics.median(durations)/60,'cycle_mean_seconds':statistics.mean(durations)/60,'cycle_p10_seconds':pct(durations,.1)/60,'cycle_p90_seconds':pct(durations,.9)/60,'all_exposure_catches_per_hour':catch_count*216000/wall_ticks,'note':'First10 Sanbit fixed policy, includes early stop; transfer to coast is estimate only'}
    out['first10_reference']=timing
(a.out/'summary.json').write_text(json.dumps(out,ensure_ascii=False,indent=2,allow_nan=False)+'\n')
(a.out/'rows.json').write_text(json.dumps([rows[k] for k in sorted(rows)],ensure_ascii=False,allow_nan=False)+'\n')
with (a.out/'summary.csv').open('w',newline='',encoding='utf-8-sig') as f:
    w=csv.writer(f); w.writerow(['place','cohort','n','actual_union/h','actual_gap_min','rare','trophy','big','outside','bycatch','cash_won/h','quote_won/h','policy','estimated_union/h','estimated_gap_min','gross_quote_est_won/h'])
    for m in a.places:
        for cohort,v in out[m].items():
            c=v['counts']; ec=v['economy']
            for policy,z in v['conditional_models'].items():
                w.writerow([m,cohort,v['n'],v['union_per_hour'],v['minutes_per_event_exposure'],c.get('rare',0),c.get('trophy',0),c.get('big',0),c.get('outside',0),c.get('bycatch',0),ec['wallet_net_won_per_hour']['mean'],ec['carry_sale_quote_won_per_hour']['mean'],policy,z['union_per_hour'],z['minutes_per_event'],z['gross_quote_won_hour']])
print(f'SURPRISE_REDUCED {len(rows)} sessions')
