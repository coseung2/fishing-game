"""Exact cast conditional probability panel with First10 observed cycle timing.
Pilot estimates use fixed baseline measured landing and bycatch volumes."""
import argparse, collections, csv, json, statistics
from pathlib import Path
p=argparse.ArgumentParser(description=__doc__)
p.add_argument('logs',type=Path); p.add_argument('first10',type=Path); p.add_argument('out',type=Path)
p.add_argument('--pilot-summary',type=Path); p.add_argument('--days',type=int,default=10)
a=p.parse_args()
maps=['sanbit_reservoir','tidal_flat','open_sea']; periods=['dawn','day','dusk','night']
rows={}
for f in sorted(a.logs.rglob('*.log')):
    for line in f.read_text(errors='replace').splitlines():
        if 'SCRIPT ERROR:' in line or line.startswith('ERROR:'): raise SystemExit(f'{f}: {line}')
        if line.startswith('SURPRISE_ODDS '):
            r=json.loads(line.removeprefix('SURPRISE_ODDS '))
            if 'error' in r: raise SystemExit(str(r))
            k=(r['place'],r['seed'])
            if k in rows: raise SystemExit(f'duplicate {k}')
            c=r['cast']; assert r['period']==c['period']
            if abs(c['odds']['base']['suits']-c['suits_hook'])>1e-5: raise SystemExit(f'suits mismatch {k} {c["suits_hook"]} {c["odds"]["base"]["suits"]}')
            rows[k]=r
want={(m,i*50+j) for m in maps for i in range(4) for j in range(1,a.days+1)}
if set(rows)!=want: raise SystemExit(f'missing={sorted(want-set(rows))}, extra={sorted(set(rows)-want)}')
old=json.loads(a.first10.read_text()); assert len(old)==200
exposure=sum(r['quote_first_tick'] if r['quote_first_tick']>=0 else r['ticks'] for r in old)
land=sum(len(r['trace']) for r in old)
cycles=[y['t']-x['t'] for r in old for x,y in zip(r['trace'],r['trace'][1:])]
rate=land*216000/exposure
cast_rate=sum(r["casts"] for r in old)*216000/exposure
pilot=json.loads(a.pilot_summary.read_text()) if a.pilot_summary else {}
metrics=['rare','outside','trophy','big','fish_union','gross_quote_points','small_half_points','wait_mult']
out={'first10':{'n':len(old),'landings':land,'exposure_ticks':exposure,'catches_hour':rate,'casts_hour':cast_rate,'mean_intercatch_seconds':statistics.mean(cycles)/60,'median_intercatch_seconds':statistics.median(cycles)/60},'model_note':'Forecast transfers 200 Sanbit actual timing to fixed fish volume; no new gameplay dynamics. Pilot supplies bycatch rate & coastal correction separately. Quote undepreciated, not actual net; half-if-space is lower bound vs same catch quote.'}
table=[]
for m in maps:
    pols=sorted(rows[m,1]['cast']['odds'])
    out[m]={}
    for pol in pols:
        data={}
        for period in periods:
            r=[v for (q,_),v in rows.items() if q==m and v['period']==period]
            assert len(r)==a.days and len({x['date'] for x in r})==a.days
            st={k:statistics.fmean(v['cast']['odds'][pol][k] for v in r) for k in metrics}
            st['fish_union_per_hour_200_timing']=rate*st['fish_union']
            st['fish_only_minutes_per_event']=60/(rate*st['fish_union']) if st['fish_union'] else None
            st['gross_quote_won_hour_200_timing']=rate*100*st['gross_quote_points']
            st['small_half_quote_won_hour_200_timing']=rate*100*st['small_half_points']
            if m in pilot:
                c=pilot[m]['all']['period_counts'][period]; denom=c.get('casts',0); n=pilot[m]['all']['n']
                if denom:
                    st['pilot_period_casts']=denom
                    st['pilot_period_expected_union_per_session']=(c.get('fish_visible',0)*st['fish_union']+c.get('bycatch',0))/n
                    st['pilot_period_expected_quote_per_session']=c.get('fish_visible',0)*100*st['gross_quote_points']/n
            data[period]=st
            table.append({'map':m,'policy':pol,'period':period,**st})
        out[m][pol]=data
        if m in pilot:
            for cohort in ('dawn','day','all'):
                v=pilot[m][cohort]; n=v['n']; union=by=quote=0; valid=True
                for period in periods:
                    c=v['period_counts'][period]; st=data[period]
                    union+=c.get('fish_visible',0)*st['fish_union']+c.get('bycatch',0)
                    quote+=c.get('fish_visible',0)*st['gross_quote_points']*100
                    by+=c.get('bycatch',0)
                data['pilot_'+cohort]={'estimated_union_per_hour':union/n,'estimated_gap_min':60*n/union if union else None,'actual_union_per_hour':v['union_per_hour'],'actual_bycatch_per_hour':by/n,'estimated_gross_quote_won_hour':quote/n,'actual_wallet_plus_end_quote_won_hour':v['economy']['immediate_cash_plus_quote_won_per_hour']['mean']}
                nc=sum(x.get('casts',0) for x in v['period_counts'].values())
                d=data['pilot_'+cohort]
                weighted_union=sum(v['period_counts'][period].get('casts',0)*data[period]['fish_union'] for period in periods)/nc
                d['estimated_union_per_hour_200_timing']=rate*weighted_union+by/n
                d['estimated_gap_min_200_timing']=60/d['estimated_union_per_hour_200_timing'] if d['estimated_union_per_hour_200_timing'] else None
                # Class-specific conversion sensitivity: post-override assignment -> same-class visible,
                # not causal species survival. Crossovers and trophy-specific loss not modeled.
                pool=pilot[m]['all']['period_counts']
                ra=sum(x.get('assigned_rare',0) for x in pool.values())
                ro=sum(x.get('assigned_other',0) for x in pool.values())
                rva=sum(x.get('assigned_rare_visible_rare',0) for x in pool.values())
                rvo=sum(x.get('assigned_other_visible_other',0) for x in pool.values())
                ar=rva/ra if ra else None; ao=rvo/ro if ro else None
                wp_rare=sum(v['period_counts'][period].get('casts',0)*data[period]['rare'] for period in periods)/nc
                wp_other=max(0.,weighted_union-wp_rare)
                d['rare_conversion']={'rare_assigned':ra,'same_class_visible':rva,'ratio':ar,'other_assigned':ro,'other_same_class_visible':rvo,'other_ratio':ao}
                if ao is not None:
                    lo=cast_rate*(wp_other*ao+wp_rare*(ar if ar is not None else 0.))+by/n
                    hi=cast_rate*(wp_other*ao+wp_rare*(ar if ar is not None else 1.))+by/n
                    d['estimate_union_h_200_cast_timing_rare_conversion_bounds']=[lo,hi]
                    d['estimate_gap_min_200_cast_timing_rare_conversion_bounds']=[60/hi if hi else None,60/lo if lo else None]
                    d['estimate_union_h_pilot_cast_timing_rare_conversion_bounds']=[x for x in [nc/n*(wp_other*ao+wp_rare*(ar if ar is not None else 0.))+by/n,nc/n*(wp_other*ao+wp_rare*(ar if ar is not None else 1.))+by/n]]
                    rarevis=sum(x.get('visible_rare',0) for x in pool.values())
                    othervis=sum(x.get('visible_other',0) for x in pool.values())
                    rarerate=sum(x.get('nominal_rare_points',0) for x in pool.values())/rarevis if rarevis else None
                    otherrate=sum(x.get('nominal_other_points',0) for x in pool.values())/othervis if othervis else None
                    if ar is not None and rarerate is not None and otherrate is not None:
                        d['converted_gross_quote_model_won_per_hour']=100*nc/n*(wp_rare*ar*rarerate+(1-wp_rare)*ao*otherrate)
                        d['converted_gross_note']='Same-class assignment conversion and observed landed nominal quote per card. No new fight/time/decay; crossover and multi-fish amounts excluded.'



    if m in pilot:
        for pol in pols:
            for cohort in ('dawn','day','all'):
                d=out[m][pol]['pilot_'+cohort]
                b=out[m]['base']['pilot_'+cohort]
                baseq=b['estimated_gross_quote_won_hour']
                ratio=d['estimated_gross_quote_won_hour']/baseq if baseq else None
                d['estimated_gross_quote_change_pct']=(ratio-1)*100 if ratio is not None else None
                d['calibrated_wallet_plus_quote_sensitivity_won_hour']=ratio*b['actual_wallet_plus_end_quote_won_hour'] if ratio is not None else None
                d['calibrated_note']='Sensitivity only: same landed volume, payout/decay ratio and expenses. No actual candidate income measurement.'
                if 'converted_gross_quote_model_won_per_hour' in d and b.get('converted_gross_quote_model_won_per_hour',0)>0:
                    rr=d['converted_gross_quote_model_won_per_hour']/b['converted_gross_quote_model_won_per_hour']
                    d['converted_gross_quote_change_pct']=(rr-1)*100
                    d['converted_wallet_plus_quote_sensitivity_won_hour']=rr*b['actual_wallet_plus_end_quote_won_hour']


a.out.mkdir(parents=True,exist_ok=True)
(a.out/'odds_summary.json').write_text(json.dumps(out,ensure_ascii=False,indent=2,allow_nan=False)+'\n')
(a.out/'odds_rows.json').write_text(json.dumps([rows[k] for k in sorted(rows)],ensure_ascii=False,allow_nan=False)+'\n')
with (a.out/'odds_summary.csv').open('w',encoding='utf-8-sig',newline='') as f:
    w=csv.DictWriter(f,fieldnames=sorted({k for r in table for k in r})); w.writeheader(); w.writerows(table)
print('ODDS_PANEL',len(rows),'200-timing catches/hr',rate)
