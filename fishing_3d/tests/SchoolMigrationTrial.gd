extends "res://tools/CheckedTree.gd"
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
	if place==Schools.RESERVOIR:
		sanbit_legacy()
		print("SCHOOL_SETTLE %s stations=%d median_ms=%.3f max_ms=%.3f"%[place,sites.size(),times[times.size()>>1],times[-1]])
		return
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
	depth_trial()
	real_depth_trial()
	if survey:
		balance(place)
		if place in ["amazon_blackwater","jeju_rocks"]:wider(place,115. if place=="amazon_blackwater" else 80.)


class DepthProbe extends RefCounted:
	var place_id := "mist_valley"
	var depth := 1.
	var blocked := false
	func height(_x:float,_z:float)->float:return -depth
	func cast_blocked(_q:Vector3)->bool:return blocked

func depth_trial() -> void:
	var s=g.f.schools
	var saved:WeakRef=s._habitat
	var probe:=DepthProbe.new()
	probe.place_id=g.map_id
	s._habitat=weakref(probe)
	var q:Vector2=s._sites[0][0]
	var f=g.f
	f._spot_place=g.map_id
	f.bite_conditions={"time":"day","weather":"clear"}
	f.spot_conditions={"spot":"shallows"}
	s.minute=540.
	var base:=probabilities(f,"worm")
	var last:=base
	var largest:=0.
	for n in 35:
		probe.depth=.119+float(n)*.01
		f.spot_conditions={"spot":"shallows"}
		f._read_schools(probe,Vector3(q.x,0,q.y))
		var vals:=probabilities(f,"worm")
		for i in vals.size(): largest=maxf(largest,absf(vals[i]-last[i]))
		if n==0:check(vals==base,"dry/shallow baseline")
		last=vals
	probe.blocked=true
	f.spot_conditions={"spot":"shallows"}
	f._read_schools(probe,Vector3(q.x,0,q.y))
	check(probabilities(f,"worm")==base,"blocked baseline")
	s._habitat=saved
	print("DEPTH_CONTINUITY %s max_1cm_step_pp=%.4f"%[g.map_id,largest*100.])
	check(largest<.12,"abrupt depth probability step")

func real_depth_trial() -> void:
	var s=g.f.schools
	var f=g.f
	var count:=0
	var worst_pp:=0.
	for limit in [.12,.45]:
		var found:=false
		for ii in mini(s._sites.size(),40):
			var center:Vector2=s._sites[ii][0]
			for n in 8:
				var dir:=Vector2.from_angle(n*TAU/8.)
				var near:=center
				for metres in range(1,13):
					var far:=center+dir*metres
					if -g.w.height(far.x,far.y)>=limit:
						near=far
						continue
					for bisect in 18:
						var q:=near.lerp(far,.5)
						if -g.w.height(q.x,q.y)>=limit:near=q
						else:far=q
					var q1:=near-dir*.001;var q2:=far+dir*.001
					if g.w.cast_blocked(Vector3(q1.x,0,q1.y)) or g.w.cast_blocked(Vector3(q2.x,0,q2.y)):break
					var d1:float=-g.w.height(q1.x,q1.y);var d2:float=-g.w.height(q2.x,q2.y)
					if d1<limit or d2>limit or absf(d1-limit)>.015 or absf(d2-limit)>.015:break
					f.spot_conditions={"spot":"shallows"}
					f._read_schools(g.w,Vector3(q1.x,0,q1.y))
					var a:=probabilities(f,"worm")
					f.spot_conditions={"spot":"shallows"}
					f._read_schools(g.w,Vector3(q2.x,0,q2.y))
					var b:=probabilities(f,"worm")
					var gap:=0.
					for k in a.size():gap=maxf(gap,absf(a[k]-b[k])*100.)
					worst_pp=maxf(worst_pp,gap)
					print("REAL_DEPTH %s threshold=%.2f depths=%.6f/%.6f odds_delta_pp=%.4f"%[g.map_id,limit,d1,d2,gap])
					check(gap<3.0,"real shoreline discontinuity "+g.map_id)
					count+=1;found=true;break
				if found:break
			if found:break
	print("REAL_DEPTH_SUM %s crossings=%d max_delta_pp=%.4f"%[g.map_id,count,worst_pp])

func sanbit_legacy() -> void:
	var f=g.f
	var s=f.schools
	check(s._partner.is_empty() and s._rarity==Vector3.ONE,"Sanbit acquired new migration/normalizer")
	if baseline==null:return
	var ref=baseline.new()
	ref.settle(g.w,f.catalog,f.species_weights,100)
	# Keep the legacy in-place tell() independent of the current cast's overlay.
	var control=load("res://Angling.gd").new()
	control.catalog=f.catalog
	control.species_weights=f.species_weights
	control.schools=s
	control.hook_size=f.hook_size
	control._spot_place=g.map_id
	control.catch_log=f.catch_log
	check(ref.stations==s.stations,"Sanbit grid identity")
	var trials:=0
	for d in [100,101,107]:
		ref.turn(d);s.turn(d)
		for stamp in [0.,305.,435.,1055.,1200.]:
			var period:=Clock.period_at(stamp)
			ref.minute=stamp;s.minute=stamp
			f.bite_conditions={"time":period,"weather":"clear"}
			control.bite_conditions=f.bite_conditions
			# The approved Sanbit rare activity change intentionally changes day/night
			# rosters. Retain exact old-source parity for the unaffected dawn/dusk
			# roster/cues/odds and daily eligibility for every period.
			var gate_changed:=false
			for row:int in s._rows:
				check(ref.about(row)==s.about(row),"Sanbit daily roster gating")
				if ref.about(row,period)==s.about(row,period):continue
				check(period in ["day","night"] and s._of(row,"rarity","common")=="rare" and s.about(row) and s.about(row,period),"only selected rare activity gate can differ")
				gate_changed=true
			if gate_changed: continue
			check(ref.kept(period)==s.kept(period),"Sanbit period roster")
			for i in s.stations.size():
				check(ref.shows(i,period)==s.shows(i,period),"Sanbit cues")
				var q:Vector2=s.stations[i][0]+Vector2(.8,-.4)
				check(ref.shares(q.x,q.y,period)==s.shares(q.x,q.y,period),"Sanbit school weights")
				f._spot_place=g.map_id
				for row in s._rows:check(ref.about(row,period)==s.about(row,period),"Sanbit roster gating")
				if i%5!=0:continue
				var clean:Dictionary=f.Spots.conditions(g.w,Vector3(q.x,0,q.y),1<<30)
				for pair in [["worm","float"],["shrimp","bottom"],["worm","float_deep"]]:
					control.spot_conditions=clean.duplicate()
					ref.tell(control._bite_traits,q.x,q.y,period)
					control.spot_conditions.school="here"
					var before:Array=control._species_odds(pair[0],pair[1],true)
					seed(177);var old:int=control._draw_species(pair[0],pair[1])
					f.spot_conditions=clean.duplicate()
					f._read_schools(g.w,Vector3(q.x,0,q.y))
					check(before==f._species_odds(pair[0],pair[1],true),"Sanbit exact odds")
					seed(177);check(old==f._draw_species(pair[0],pair[1]),"Sanbit seeded draw")
					trials+=1
	control.free()
	print("SANBIT_EXACT stations=%d odds_draw_pairs=%d"%[s.stations.size(),trials])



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


## 10 minute quadrature; group identical stationary contexts. For the
## changing tidal-flat geometry sample representative water levels as well.
func time_samples(place:String)->Array:
	var groups:={}
	var tides:=Schools.Tides
	for m in range(5,1440,10):
		var per:=Clock.period_at(m)
		var moving:=m in [305,315,325,425,435,445,1055,1065,1075,1175,1185,1195]
		var key: String = "%s/%s/%s/%d/%d"%[per,tides.stage_at(place,m),tides.run_at(place,m),m if moving else 0,roundi(tides.level_at(place,m)/.15)]
		if not groups.has(key): groups[key]=[m,0.]
		groups[key][1]+=10.
	return groups.values()

func balance(place:String) -> void:
	var f=g.f
	var s=f.schools
	var bait:String=f.chosen_bait()
	var prev:=PackedFloat64Array();var curr:=PackedFloat64Array()
	prev.resize(f.catalog.size());curr.resize(f.catalog.size())
	var kinds:=0;var batches:=0
	var t0:=Time.get_ticks_usec()
	var sites:Array=s._sites
	var tide_mass:={}
	for tm:Array in time_samples(place):
		var m:float=tm[0];var duration:float=tm[1]
		g.clock.set_minute(m)
		if g.w.has_method("settle_tide"):g.w.settle_tide()
		g._sync_bite_conditions()
		var tide:String=f.bite_conditions.get("tide","fresh")
		if not tide_mass.has(tide):
			tide_mass[tide]=[prev.duplicate(),curr.duplicate()]
		var count:=0
		var raw_a:=PackedFloat64Array();var raw_b:=PackedFloat64Array()
		raw_a.resize(f.catalog.size());raw_b.resize(f.catalog.size())
		for ix in sites.size():
			var at:Vector2=sites[ix][0]
			if g.w.height(at.x,at.y)>-.12 or g.w.cast_blocked(Vector3(at.x,0,at.y)):continue
			f.spot_conditions=f.Spots.conditions(g.w,Vector3(at.x,0,at.y),1<<30)
			f._spot_place=place
			var base:=probabilities(f,bait)
			f._read_schools(g.w,Vector3(at.x,0,at.y))
			var result:=probabilities(f,bait)
			for n in s._rows:
				raw_a[n]+=base[n];raw_b[n]+=result[n]
			count+=1
			if ix%maxi(1,ceili(float(sites.size())/samples))!=0:continue
			var seen:={}
			for k in 10:seen[f._draw_species(bait,"float")]=true
			kinds+=seen.size();batches+=1
		if count==0:continue
		for n in s._rows:
			prev[n]+=raw_a[n]*duration/count
			curr[n]+=raw_b[n]*duration/count
			tide_mass[tide][0][n]+=raw_a[n]*duration/count
			tide_mass[tide][1][n]+=raw_b[n]*duration/count
	var ratio:=class_ratio(f,prev,curr)
	var low:=INF;var high:=0.;var low_id:="";var high_id:=""
	for n in s._rows:
		if f.catalog[n].get("rarity","common")!="rare" or prev[n]<=0.:continue
		if curr[n]/prev[n]<low:low=curr[n]/prev[n];low_id=f.catalog[n].species_id
		if curr[n]/prev[n]>high:high=curr[n]/prev[n];high_id=f.catalog[n].species_id
	var average:=float(kinds)/batches
	print("SCHOOL_DAY %s class_ratio=%s rare_min=%s:%.3f rare_max=%s:%.3f ten=%.2f scale=%s cost_ms=%.1f"%[place,ratio,low_id,low,high_id,high,average,s._rarity,(Time.get_ticks_usec()-t0)/1000.])
	for tide:String in tide_mass:
		print("TIDE_BALANCE %s %s %s"%[place,tide,class_ratio(f,tide_mass[tide][0],tide_mass[tide][1])])
	for k in 3:check(absf(ratio[k]-1.)<=.10,"day rarity %s class %d ratio %.3f"%[place,k,ratio[k]])
	check(low>=.5 and high<=2.,"day individual rare %s %.3f..%.3f"%[place,low,high])
	check(average>=2. and average<=4.,"expected mean 2-4 in ten: "+place)

func class_ratio(f,a:PackedFloat64Array,b:PackedFloat64Array)->Vector3:
	var rarity_a:=Vector3.ZERO;var rarity_b:=Vector3.ZERO
	for n in a.size():
		var k:=Schools.CLASSES.find(f.catalog[n].get("rarity","common"))
		rarity_a[k]+=a[n];rarity_b[k]+=b[n]
	var ratio:=Vector3.ONE
	for k in 3:
		if rarity_a[k]>0.: ratio[k]=rarity_b[k]/rarity_a[k]
	return ratio
