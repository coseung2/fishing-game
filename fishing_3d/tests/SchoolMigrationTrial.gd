extends SceneTree
## CI: SchoolMigration: 9 station maps, 0 failures
## Real map travel and casts. For the optional paired balance/settle survey pass
## -- --survey. Time weighting covers the full day. On Sanbit also pass --control=res://... (Schools.gd from the base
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
var seen_cues := {}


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
		if place != Schools.RESERVOIR: cues(place)
		else: excluded_cues(place)
		await process_frame
	check(g.travel("fuji_lake") and g.f.schools.smelt != null and g.f.schools._sites.is_empty(), "Fuji owns smelt")
	excluded_cues("fuji_lake")
	if survey:wider("fuji_lake",105.)
	check(g.travel("open_sea") and g.f.boils != null and g.f.schools._sites.is_empty(), "sea owns boils")
	excluded_cues("open_sea")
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
	if place != Schools.RESERVOIR:
		check(s._rarity.is_finite(), "non-finite rarity coefficients "+place)
		var represented := {}
		for pair:Array in s._residents:
			for row:int in pair:
				if row>=0:represented[row]=true
		for row:int in s._rows:check(represented.has(row),"missing resident %s row %d"%[place,row])
		for j in s._partner.size():
			check(s._partner[s._partner[j]]==j,"unpaired route "+place)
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
	if survey:
		balance(place)
		if place in ["amazon_blackwater","jeju_rocks"]:wider(place,115. if place=="amazon_blackwater" else 80.)


## Drive the real play callback on the newly traveled map, then accelerate only
## the visual cue clock to sample repeatable signals, not gameplay randomness.
func cues(place: String) -> void:
	var s = g.f.schools
	g.menu("play")
	g.clock.set_minute(435.)
	g._sync_bite_conditions()
	var bursts: Array = []
	var capture := func(at: Vector3, force: float) -> void:
		bursts.append([at, force, g.clock.minute])
	g.w.splashed.connect(capture)
	check(g._mobile_bubbles.is_empty(), "old-map bubbles "+place)
	g._mobile_cue_rng.seed = 91041
	g._mobile_cue = 0.
	g._physics_process(1./60.)
	check(g._mobile_cue > 0., "live play cue callback "+place)
	g.clock.set_minute(435.)
	g._sync_bite_conditions()
	for i in 50:
		g._mobile_cue = 0.
		var ground_state: int = g._ground_rng.state
		seed(7123)
		var wanted := randi()
		seed(7123)
		var before: Dictionary = s.shares(s._sites[0][0].x,s._sites[0][0].y,"day")
		g._tend_schools(.001)
		check(g._mobile_cue >= (9. if place in g.QUIET_SCHOOL_PLACES else 6.),"cue frequency "+place)
		# Re-time the game clock before releasing any queued bubble; its centre
		# must follow the actual school rather than the earlier captured grid.
		g.clock.set_minute(436. if i%2==0 else 435.)
		g._sync_bite_conditions()
		for bubble in g._mobile_bubbles: bubble[0]=0.
		g._tend_schools(.001)
		g.clock.set_minute(435.)
		g._sync_bite_conditions()
		check(before==s.shares(s._sites[0][0].x,s._sites[0][0].y,"day") and wanted==randi() and ground_state==g._ground_rng.state, "visual cue changes bite RNG/weights "+place)
		# Immediate cue at t=435 and queued bubble at t=436 share the same
		# public school centres; only the string's small lateral offset is allowed.
		var eye := Vector2(g.p.position.x,g.p.position.z)
		var centers: Dictionary = {}
		for event:Array in bursts:
			var pos: Vector2 = Vector2(event[0].x,event[0].z)
			var stamp:float=event[2]
			if not centers.has(stamp): centers[stamp]=s.schools_near(eye.x,eye.y,"day",stamp,34.)
			var nearest:=INF
			for rec:Dictionary in centers[stamp]:
				if rec.slot==0: nearest=minf(nearest, pos.distance_to(rec.at))
			check(nearest <= .161 and g._mobile_cue_at(pos),"cue off school/water %s %.3f"%[place,nearest])
		if not bursts.is_empty(): seen_cues[place]=int(seen_cues.get(place,0))+bursts.size()
		bursts.clear()
	check(seen_cues.has(place),"no surface cue "+place)
	# Travel must clear even a future scheduled string.
	g._mobile_bubbles.append([100., "old", Vector2.ZERO, Vector2.ZERO])
	g.w.splashed.disconnect(capture)
	print("SCHOOL_CUES %s emitted=%d"%[place,seen_cues.get(place,0)])

func excluded_cues(place:String) -> void:
	var before:float=g._mobile_cue
	var state:int=g._mobile_cue_rng.state
	check(g._mobile_bubbles.is_empty(),"queued cues leaked across travel "+place)
	g._tend_schools(1.0)
	check(g._mobile_cue==before and g._mobile_cue_rng.state==state,"special map mobile cue "+place)


## Synthetic input at the map contract boundary; geometry/resources never change.
func wider(place:String, walk:float) -> void:
	var old:float=g.w.walk_radius
	g.w.walk_radius=walk
	var f=g.f;var s=f.schools
	var elapsed:=[]
	for run in 5:
		var t:=Time.get_ticks_usec()
		s.settle(g.w,f.catalog,f.species_weights,100,f.reach_of(f.POWER_CAST))
		elapsed.append((Time.get_ticks_usec()-t)/1000.)
	elapsed.sort()
	print("SCHOOL_WIDER %s walk=%.1f sites=%d median_ms=%.3f max_ms=%.3f"%[place,walk,s._sites.size(),elapsed[2],elapsed[-1]])
	if place=="fuji_lake":check(s.smelt!=null and s._sites.is_empty(),"expanded Fuji special regression")
	else:check(not s._sites.is_empty(),"expanded school map missing "+place)
	g.w.walk_radius=old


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
			var start:float={"dawn":300.,"day":420.,"dusk":1050.,"night":1170.}[per]
			var duration:float=Schools.DAY_MASS[per]
			var base:=PackedFloat64Array();var result:=PackedFloat64Array()
			base.resize(f.catalog.size());result.resize(f.catalog.size())
			f.bite_conditions={"time":per,"weather":"clear"}
			var clean:Dictionary=f.Spots.conditions(g.w,Vector3(at.x,0,at.y),1<<30)
			f._spot_place=place
			f.spot_conditions=clean.duplicate()
			if ref and ref.tell(f._bite_traits,at.x,at.y,per): f.spot_conditions.school="here"
			var before:=probabilities(f,bait)
			for k:int in s._rows:base[k]=before[k]
			# Three ten-minute midpoint samples cover movement; the remaining
			# time has one exactly stationary endpoint. No equal-period bias.
			for tm in [5.,15.,25.,30.]:
				s.minute=start+float(tm)
				f.spot_conditions=clean.duplicate()
				f._read_schools(g.w,Vector3(at.x,0,at.y))
				var pr:=probabilities(f,bait)
				var share:float=(duration-30. if tm==30. else 10.)/duration
				for k:int in s._rows:result[k]+=pr[k]*share
			for n in curr.size():
				curr[n]+=result[n]; prev[n]+=base[n]
				period_base[per][n]+=base[n];period_now[per][n]+=result[n]
			# Integrate every site exactly above; draw ten at a smaller uniform sample.
			if ix % maxi(1,ceili(float(sites.size())/samples)) != 0: continue
			var seen:={}
			for k in 10: seen[f._draw_species(bait,"float")]=true
			kinds+=seen.size();batches+=1
			if seen.size()>=2 and seen.size()<=4: within+=1
	var rarity_a:=Vector3.ZERO;var rarity_b:=Vector3.ZERO
	var low:=INF;var high:=0.;var low_id:="";var high_id:=""
	for j in curr.size():
		var ca:=0.;var cb:=0.
		for per:String in Schools.DAY_MASS:
			ca+=Schools.DAY_MASS[per]*period_base[per][j]
			cb+=Schools.DAY_MASS[per]*period_now[per][j]
		if ca<=0: continue
		var rarity:String=f.catalog[j].get("rarity","common")
		var k:=Schools.CLASSES.find(rarity)
		rarity_a[k]+=ca;rarity_b[k]+=cb
		if k==2 and cb/ca<low:low=cb/ca;low_id=f.catalog[j].species_id
		if k==2 and cb/ca>high:high=cb/ca;high_id=f.catalog[j].species_id
	var ratio:=Vector3.ONE
	for k in 3:
		if rarity_a[k]>0:ratio[k]=rarity_b[k]/rarity_a[k]
	var average:=float(kinds)/batches
	print("SCHOOL_DAY %s class_ratio=%s rare_min=%s:%.3f rare_max=%s:%.3f ten=%.2f scale=%s"%[place,ratio,low_id,low,high_id,high,average,s._rarity])
	if place==Schools.RESERVOIR:
		check(s._rarity==Vector3.ONE,"additional Sanbit calibration")
	else:
		for k in 3:check(absf(ratio[k]-1.)<=.10,"day rarity %s class %d ratio %.3f"%[place,k,ratio[k]])
		check(low>=.5 and high<=2.,"day individual rare %s %.3f..%.3f"%[place,low,high])
	check(average>=2. and average<=4.,"expected mean 2-4 in ten: "+place)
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
