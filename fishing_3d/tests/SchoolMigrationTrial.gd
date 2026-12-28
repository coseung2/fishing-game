extends SceneTree
## CI: SchoolMigration: 9 station maps, 0 failures
## Real map travel and casts. For the optional paired balance/settle survey pass
## ++ --survey. On Sanbit also pass --control=res://... (Schools.gd from the base
## commit); previously unstationed maps use the unchanged no-modifier path.
const Schools := preload("res://scripts/fishing/Schools.gd")
const Clock := preload("res://scripts/fishing/GameClock.gd")
const MAPS := ["sanbit_reservoir","mist_valley","solgae_bend","estuary_breakwater","cypress_bayou",
	"amazon_blackwater","casimbu_riffle","tidal_flat","jeju_rocks"]
var g
var errors := 0
var survey := false
var baseline: Variant
var samples := 20
var seed_value := 7183


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, why: String) -> void:
	if not ok:
		errors += 1
		printerr("MIGRATION_FAIL ", why)


func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--survey": survey = true
		if arg.begins_with("--control="): baseline = load(arg.trim_prefix("--control="))
	seed(seed_value)
	g = load("res://Lake.tscn").instantiate()
	g.save_path = "user://migration-trial/journal.json"
	root.add_child(g)
	await process_frame
	g.menu("play")
	for place in MAPS:
		check(g.travel(place), "travel "+place)
		if g.map_id != place: continue
		visit(place)
		await process_frame
	check(g.travel("fuji_lake") and g.f.schools.smelt != null and g.f.schools._sites.is_empty(), "Fuji owns smelt")
	check(g.travel("open_sea") and g.f.boils != null and g.f.schools._sites.is_empty(), "sea owns boils")
	print("SchoolMigration: 9 station maps, %d failures" % errors)
	quit(1 if errors else 0)


func visit(place: String) -> void:
	var f = g.f
	var s = f.schools
	var times := []
	var reach: float = f.reach_of(f.POWER_CAST)
	for n in (5 if survey else 1):
		var start := Time.get_ticks_usec()
		s.settle(g.w,f.catalog,f.species_weights,100,reach)
		times.append((Time.get_ticks_usec()-start)/1000.0)
	times.sort()
	var sites: Array = s._sites
	check(not sites.is_empty(),"no wet stations "+place)
	if sites.is_empty(): return
	var paired := 0
	var far := 0.0
	for i in sites.size():
		var pos: Vector2 = sites[i][0]
		if s._partner[i] != i: paired += 1
		far = maxf(far,pos.length())
	check(far <= float(g.w.walk_radius)+reach+.001,"radius "+place)
	check(paired>0,"no migration routes "+place)
	var i := -1
	for j in sites.size():
		if s._partner[j] != j: i=j; break
	if i<0: return
	var a:Vector2=sites[i][0]
	var b:Vector2=sites[s._partner[i]][0]
	for boundary in [300.,420.,1050.,1170.]:
		var p:=Clock.period_at(boundary)
		for dt in [0.,7.5,15.,22.5,30.]:
			var t:=smoothstep(0.,30.,dt)
			var src:Vector2=s._at_end(i,Clock.period_after(p,-1))
			var dst:Vector2=s._at_end(i,p)
			var q:=src.lerp(dst,t)
			var found:=false
			for rec:Dictionary in s.schools_near(q.x,q.y,p,boundary+dt,.02):
				if str(rec.id).begins_with("%s:%d:"%[place,i]) and rec.at.distance_to(q)<.01:
					found=true
					check(rec.map_id==place and rec.minute==boundary+dt,"record contract "+place)
					break
			# Sanbit can leave stations empty when a day's roster changes.
			if place!=Schools.RESERVOIR: check(found,"route not found %s %.1f %.1f"%[place,boundary,dt])
			check(s._wet(g.w,q),"route wet "+place)
	var q:=a.lerp(b,.5)
	s.minute=435.
	seed(977)
	var before:=randi()
	seed(977)
	var first:Dictionary=s.shares(q.x,q.y,"day")
	var again:Dictionary=s.shares(q.x,q.y,"day")
	var next:=randi()
	check(first==again and next==before,"school query consumes RNG "+place)
	f.bite_conditions={"time":"day","weather":"clear"}
	f._spot_place=place
	f._read_schools(g.w,Vector3(q.x,0,q.y))
	check(f.spot_conditions.get("school" if place==Schools.RESERVOIR else "local_school")=="here","angling read "+place)
	if place!=Schools.RESERVOIR: check(not f.counts_bait(),"charged previously free bait "+place)
	print("SCHOOL_SETTLE %s sites=%d paired=%d median_ms=%.3f max_ms=%.3f"%
		[place,sites.size(),paired,times[times.size()>>1],times[-1]])
	if survey: balance(place)


## Exact probabilities of the normal Angling draw (including whole-share pool
## rounding) and repeated ten-catch batches. Do not sum raw odds across points.
func probabilities(f, bait:String) -> Array:
	var vals:Array=f._species_odds(bait,"float",true)
	if f._hook_condition("float").is_empty() and not f._is_told(bait,"float"):
		var steps:=1
		for val in vals:
			if not is_equal_approx(float(val),roundf(float(val))): steps=20; break
		for i in vals.size():
			var w:=float(vals[i])
			vals[i]=maxi(1,roundi(w*steps)) if w>0 else 0
	var total:=0.
	for v in vals: total+=float(v)
	if total>0:
		for i in vals.size(): vals[i]=float(vals[i])/total
	return vals


func balance(place:String) -> void:
	var f=g.f
	var s=f.schools
	var ref
	if place==Schools.RESERVOIR and baseline:
		ref=baseline.new()
		ref.settle(g.w,f.catalog,f.species_weights,100)
	var bait:String=f.chosen_bait()
	var prev:=PackedFloat64Array()
	var curr:=PackedFloat64Array()
	prev.resize(f.catalog.size());curr.resize(f.catalog.size())
	var kinds:=0
	var batches:=0
	var within:=0
	var t0:=Time.get_ticks_usec()
	var sites:Array=s._sites
	var period_base := {}
	var period_now := {}
	for per in Clock.PERIODS:
		period_base[per] = prev.duplicate()
		period_now[per] = curr.duplicate()
	for ix in sites.size():
		var at:Vector2=sites[ix][0]
		for per in ["dawn","day","dusk","night"]:
			var m:=float(Clock.OUTING_STARTS[per])
			s.minute=m
			f.bite_conditions={"time":per,"weather":"clear"}
			f.spot_conditions=f.Spots.conditions(g.w,Vector3(at.x,0,at.y),1<<30)
			f._spot_place=place
			var clean:Dictionary=f.spot_conditions.duplicate()
			if ref and ref.tell(f._bite_traits,at.x,at.y,per): f.spot_conditions.school="here"
			var base:=probabilities(f,bait)
			f.spot_conditions=clean
			f._read_schools(g.w,Vector3(at.x,0,at.y))
			var result:=probabilities(f,bait)
			for n in curr.size():
				curr[n]+=result[n]; prev[n]+=base[n]
				period_base[per][n]+=base[n];period_now[per][n]+=result[n]
			# Integrate every site exactly above; draw ten at a smaller uniform sample.
			if ix % maxi(1,ceili(float(sites.size())/samples)) != 0: continue
			var seen:={}
			for k in 10: seen[f._draw_species(bait,"float")]=true
			kinds+=seen.size();batches+=1
			if seen.size()>=2 and seen.size()<=4: within+=1
	var worst:=0.;var relative:=0.;var offender:=""
	for j in curr.size():
		var gap:=absf(curr[j]-prev[j])*100./(sites.size()*4)
		if gap>worst: worst=gap;offender=f.catalog[j].species_id
		if prev[j]>0: relative=maxf(relative,absf(curr[j]-prev[j])/prev[j]*100.)
	for per in Clock.PERIODS:
		var gap:=0.;var rel:=0.
		for n in curr.size():
			var a:float=period_base[per][n];var b:float=period_now[per][n]
			gap=maxf(gap,100.*absf(b-a)/sites.size())
			if a>0.: rel=maxf(rel,100.*absf(b-a)/a)
		print("SCHOOL_PERIOD %s %s max_delta_pp=%.3f max_relative_pct=%.2f"%[place,per,gap,rel])
	print("SCHOOL_BALANCE %s bait=%s n=%d kinds=%.2f within=%d max_delta_pp=%.3f max_relative_pct=%.2f worst=%s cost_ms=%d"%
		[place,bait,batches,float(kinds)/batches,within,worst,relative,offender,(Time.get_ticks_usec()-t0)/1000])
