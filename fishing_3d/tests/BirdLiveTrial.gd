extends "res://tools/CheckedTree.gd"
## CI: (?m)^BIRD_LIVE_TRIAL: [1-9]\d* checks, 0 failures$
## Actual map builds and their existing flock registrations. The motion
## simulation, site geometry and MultiMesh submission are tested separately
## from screen/pixel/Windows renderer acceptance.
const Catalog=preload("res://maps/MapCatalog.gd")
const Motion=preload("res://maps/photoreal/BirdMotion.gd")
const Sea=preload("res://maps/photoreal/SeaBirds.gd")
const Habitat=preload("res://maps/photoreal/BirdHabitat.gd")
const FLOCKS={
	"estuary_breakwater":{"gull":14},
	"open_sea":{"gull":13},
	"jeju_rocks":{"gull":6,"cormorant":3},
	"tidal_flat":{"gull":6},
	"fuji_lake":{"kite":2,"crow":5},
	"solgae_bend":{"kite":2},
	"amazon_blackwater":{"macaw":4,"tern":3,"vulture":6},
	"casimbu_riffle":{"swallow":7,"macaw":2,"vulture":4},
	"cypress_bayou":{"egret":3},
	"mist_valley":{"egret":2}
}
class Host extends Node3D:
	var p:=CharacterBody3D.new()
	func _ready()->void:
		add_child(p)
		p.position=Vector3(10000,0,10000)

class Ridge extends Node3D:
	var place_id:="bird_height_fixture"
	var _bird_perches:Array[Dictionary]=[]
	var _flocks:Array[Dictionary]=[]
	var peak:=Vector2.INF
	var height_calls:=0
	var peak_height:=31.0
	func within(node:Node3D,top:Node3D)->Transform3D:
		var p:=Transform3D.IDENTITY
		while node!=top:
			p=node.transform*p
			node=node.get_parent() as Node3D
		return p
	func drawn_height(x:float,z:float)->float:
		height_calls+=1
		return peak_height if Vector2(x,z).distance_squared_to(peak)<.01 else 0.0

var checks:=0
var failures:=0
func _initialize()->void: run.call_deferred()
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("BIRD_LIVE_FAIL: ",what)

func motion()->void:
	var perches:=PackedVector3Array([Vector3(2,-7,3),Vector3(-5,-6,7)])
	var water:=PackedVector3Array([Vector3(6,-9,3),Vector3(-6,-9,-7)])
	for species:String in ["gull","kite","swallow","egret","macaw","crow","vulture","cormorant","tern"]:
		var seen:={}
		var farthest:=0.0
		var smooth:=true
		var same:=true
		var bearing_change:=false
		var peak_preen:=0.0
		for i in 3:
			var b=Motion.new(51097+i*337,species,24.0,perches[0],0.0)
			var c=Motion.new(51097+i*337,species,24.0,perches[0],0.0)
			var old:Vector3=b.pos
			var out:=Vector3.ZERO
			for k in 6500:
				b.step(.1,Vector3.RIGHT,.85,Vector3.INF,perches,water)
				c.step(.1,Vector3.RIGHT,.85,Vector3.INF,perches,water)
				same=same and b.pos.is_equal_approx(c.pos) and b.state==c.state
				smooth=smooth and b.pos.is_finite() and old.distance_to(b.pos)<5.1
				old=b.pos
				farthest=maxf(farthest,Vector2(b.pos.x,b.pos.z).length())
				peak_preen=maxf(peak_preen,b.preen)
				if b.state==Motion.State.DEPART: out=Vector3(b.pos.x,0,b.pos.z).normalized()
				if b.state==Motion.State.RETURN and out.length_squared()>.5:
					bearing_change=bearing_change or out.dot(Vector3(b.pos.x,0,b.pos.z).normalized())<.80
				seen[b.state]=true
		ck(same,species+" reproducible private stream")
		ck(smooth,species+" continuous finite world motion")
		ck(farthest>1700.0 and bearing_change,species+" physically distant and different inbound bearing")
		ck(seen.has(Motion.State.REST) and seen.has(Motion.State.TAKEOFF) and seen.has(Motion.State.RETURN),species+" settle/takeoff/return")
		ck(seen.has(Motion.State.FLAP) or seen.has(Motion.State.GLIDE),species+" airborne")
		ck(not seen.has(Motion.State.FLOAT) or species in ["gull","cormorant"],species+" water rest restricted")
		ck(not seen.has(Motion.State.HOVER) or species in ["gull","kite","tern"],species+" hover restricted")
		if species=="gull": ck(seen.size()==11 and peak_preen>.6,"gulls exercise all 11 states and preening")
		print("BIRD_STATES ",species," ",seen.keys()," far=",snappedf(farthest,.01)," preen=",peak_preen)
	var b=Motion.new(281,"gull",18.0,perches[0],0.0)
	b.step(.02,Vector3.RIGHT,.8,Vector3.INF,perches,water)
	ck(b.grounded and b.fold>.9,"perched initially, wings closed")
	var old:Vector3=b.pos
	perches[0]+=Vector3(.02,.04,.03)
	b.step(.02,Vector3.RIGHT,.8,Vector3.INF,perches,water)
	ck(b.pos.is_equal_approx(old+Vector3(.02,.04,.03)),"moves with the real boat support")
	b.step(.02,Vector3.RIGHT,.8,b.pos+Vector3(1,0,0),perches,water)
	ck(b.state==Motion.State.TAKEOFF and not b.grounded,"approaching pedestrian startles perched bird")
	old=b.pos
	for i in 8: b.step(.02,Vector3.RIGHT,.8,Vector3.INF,perches,water)
	ck(b.pos.y>old.y and Vector2(b.pos.x-old.x,b.pos.z-old.z).length()<.4,"clears support vertically")

## Moving deck translation is intentionally separated from the bird steering.
func rocking_bow()->void:
	var dt:=1.0/60.0
	var centre:=Vector3(2.5,.7,-2.5)
	var perches:=PackedVector3Array([centre])
	var water:=PackedVector3Array()
	var b=Motion.new(1986,"gull",18,centre+Vector3(0,6,8),6)
	b._initialized=true
	b.heading=deg_to_rad(16.0)
	b._land(centre,false,0)
	var peak:=0.0
	var err:=0.0
	var turns:=0
	var close:=0
	var ticks:=0
	for frame in range(1,900):
		var t:=frame*dt
		perches[0]=centre+Vector3(.12*sin(2*t),.14*sin(1.7*t),.06*sin(2.5*t))
		var old:float=b.heading
		var phase:int=b._landing_phase
		b.step(dt,Vector3.RIGHT,.45,Vector3.INF,perches,water)
		var turn:=absf(angle_difference(old,b.heading))
		peak=maxf(peak,turn)
		if phase>0:
			var delta:Vector3=b.pos-perches[0]
			err=maxf(err,Vector2(delta.x,delta.z).length())
			close+=1
		if turn>deg_to_rad(2.0): turns+=1
		ticks=frame
		if b.grounded: break
	print("MOTION_BOW ticks=",ticks," final_column=",close," peak_deg=",rad_to_deg(peak)," >2deg=",turns," max_horizontal_column_m=",err," landed=",b.grounded," touchdown_m=",b.pos.distance_to(perches[0]))
	ck(b.grounded and close>60 and b.pos.distance_to(perches[0])<.0001,"rocking bow descent reached real moving support")
	ck(peak<=deg_to_rad(2.0) and turns==0,"rocking bow direction changes at most 2 degrees per 60Hz tick")
	ck(err<.001,"final descent stays in bow-local vertical column")

func target_height()->void:
	var world:=Ridge.new()
	var root_space:=Node3D.new()
	var flock:=Node3D.new()
	world.add_child(root_space)
	root_space.add_child(flock)
	flock.position=Vector3(9,13,-17)
	flock.rotation=Vector3(.17,.47,-.09)
	var centre:=Vector3(4,.7,6)
	var radius:=20.0
	var seed:=-1
	var raw:=Vector3.ZERO
	# Independently find a procedural target in the previously unsampled belt.
	# Construction starts a vulture at 0.65r; mirror (if selected) is retained.
	for i in 250:
		var a:=fposmod(float(i)*.0131,TAU)
		var p:=Vector3(cos(a)*radius*.65,sin(a*2.1)*1.2,sin(a)*radius*.65)
		var control:=Motion.new(i,"vulture",radius,p,0.0)
		var goal:=control._local_goal()
		var dist:=Vector2(goal.x,goal.z).length()
		if dist>1.13*radius:
			seed=i
			raw=goal
			break
	var groups:=Habitat.prepare(world,flock,centre,radius,"vulture",1.0,[seed],false)
	var b:Motion=groups[0].motion
	var nominal:=b._local_goal()
	var flat_calls:=world.height_calls
	# Change the parent pose after construction as the sea root would be.
	root_space.position=Vector3(-41,0,22)
	var pose:=world.within(flock,world)
	var target:=pose*(centre+raw)
	world.peak=Vector2(target.x,target.z)
	var state:=b._rng.state
	var a:=fposmod(float(seed)*.0131,TAU)
	var initial:=Vector3(cos(a)*radius*.65,sin(a*2.1)*1.2,sin(a)*radius*.65)
	var control:=Motion.new(seed,"vulture",radius,initial,0.0)
	b._rng.state=control._rng.state
	var before:=world.height_calls
	var corrected:=pose*(centre+b._local_goal())
	var extra_queries:=world.height_calls-before
	var rng_unchanged:=b._rng.state==state
	# Reset to the seed state, not control's state after the reference goal.
	b._rng.state=Motion.new(seed,"vulture",radius,initial,0.0)._rng.state
	world.peak_height=61.0
	b._return_over()
	var return_site:=pose*(centre+b._return_site)
	var over_waypoint:=b._goal.y-b._return_site.y
	var descent_ok:=return_site.y>=66.9999 and over_waypoint>=1.9999
	var good:=seed>=0 and nominal==raw and Vector2(corrected.x,corrected.z).distance_to(world.peak)<.0001 and absf(corrected.y-37.0)<.0001 and rng_unchanged and extra_queries==1 and descent_ok
	print("HEIGHT_GOAL seed=",seed," reach=",Vector2(raw.x,raw.z).length()," nominal_y=",target.y," goal_y=",corrected.y," peak=",world.peak," goal_xz=",Vector2(corrected.x,corrected.z)," same_rng=",rng_unchanged," nominal_queries=",flat_calls," decision_queries=",extra_queries," return_site_y=",return_site.y," return_clearance_local_y=",over_waypoint," pass=",good)
	ck(seed>=0 and Vector2(raw.x,raw.z).length()>radius,"height fixture reaches outside original sampled radius")
	ck(nominal==raw and rng_unchanged and extra_queries==1,"procedural floor preserves clear goals and private RNG with one decision lookup")
	ck(Vector2(corrected.x,corrected.z).distance_to(world.peak)<.0001 and absf(corrected.y-37.0)<.0001,"exact transformed target includes terrain and species clearance")
	ck(descent_ok,"return overflight remains above newly clamped waypoint")
	world.free()

# Both endpoints and the straight chord miss this 20 cm crest. Only the
# incoming tangent bends the actual midpoint into it.
func ridge_path()->void:
	var world:=Ridge.new()
	var flock:=Node3D.new()
	world.add_child(flock)
	flock.rotation=Vector3(.17,.47,-.09)
	var centre:=Vector3(4,14,6)
	var bird:Motion=Habitat.prepare(world,flock,centre,20,"vulture",1.0,[71],false)[0].motion
	flock.position=Vector3(-41,0,22)
	var start:=Vector3(-10,0,0)
	var end:=Vector3(10,0,0)
	var velocity:=Vector3(0,0,8)
	var reference:=Motion.new(71,"vulture",20,start,0)
	reference._velocity=velocity
	reference._route(Motion.State.GLIDE,end,10,0)
	var curve:=PackedVector3Array()
	for k in 200:
		reference._advance(reference._duration/200)
		curve.append(reference.pos)
	var crest:=flock.transform*(centre+curve[99])
	world.peak=Vector2(crest.x,crest.z)
	for high in [true,false]:
		world.peak_height=crest.y+(3.0 if high else -2.0)
		bird.pos=start
		bird._velocity=velocity
		var rng:=bird._rng.state
		var calls:=world.height_calls
		bird._route(Motion.State.GLIDE,end,10,0)
		var probes:=world.height_calls-calls
		calls=world.height_calls
		var lowest:=INF
		var identical:=bird._duration==reference._duration
		var largest:=0.0
		for k in 200:
			var previous:=bird.pos
			bird._advance(bird._duration/200)
			largest=maxf(largest,previous.distance_to(bird.pos))
			identical=identical and bird.pos==curve[k]
			var at:=flock.transform*(centre+bird.pos)
			if Vector2(at.x,at.z).distance_squared_to(world.peak)<.01:
				lowest=minf(lowest,at.y-world.peak_height)
		print("BIRD_RIDGE high=",high," clearance=",lowest," probes=",probes," advance_calls=",world.height_calls-calls," max_step=",largest)
		ck(lowest>0 and is_finite(lowest),"curved path crosses above narrow crest")
		ck(high or identical,"clear flight matches all original positions and timing")
		ck(bird._rng.state==rng and bird.pos.is_equal_approx(end) and largest<.3,"continuous flight retains RNG and endpoint")
		ck(probes<=31 and world.height_calls==calls,"bounded route probes and no interpolation queries")
	# A low first sample and a deep midpoint need more time to climb.
	# These level curves isolate the 10 m/s additive lift component.
	# An ascending base curve can produce a higher combined vertical speed.
	flock.rotation=Vector3.ZERO
	for peak in [Vector2(1,-.2),Vector2(10,20)]:
		bird.pos=start
		bird._velocity=Vector3.RIGHT*10
		reference.pos=start
		reference._velocity=bird._velocity
		reference._route(Motion.State.GLIDE,end,10,0)
		reference._advance(peak.x/10)
		var at_peak:=flock.transform*(centre+reference.pos)
		world.peak=Vector2(at_peak.x,at_peak.z)
		world.peak_height=at_peak.y+peak.y
		bird._route(Motion.State.GLIDE,end,10,0)
		var speed:=0.0
		var vertical_legs:=true
		var clearance:=INF
		var dt:=.002
		for k in ceili(bird._duration/dt)+1:
			var done:=bird._advance(dt)
			speed=maxf(speed,absf(bird._velocity.y))
			if peak.y==20 and bird.pos.x>start.x+.001 and bird.pos.x<end.x-.001:
				vertical_legs=vertical_legs and bird.pos.y>=20.99
			var at:=flock.transform*(centre+bird.pos)
			if Vector2(at.x,at.z).distance_squared_to(world.peak)<.01:
				clearance=minf(clearance,at.y-world.peak_height)
			if done: break
		print("BIRD_CLIMB peak=",peak," clearance=",clearance," vertical_mps=",speed," duration=",bird._duration)
		ck(is_finite(clearance) and clearance>.9 and bird.pos.is_equal_approx(end),"steep route clears crest and reaches goal")
		if peak.y==20: ck(vertical_legs,"deep cliff requires vertical climb before crossing and descent after")
		ck(speed<=10.01,"bounded climb and descent at early or high crest")
	# Ordinary glides carry 70% speed through the endpoint. Probe both
	# short ramps with nonzero incoming and outgoing horizontal velocity.
	for phase in [.05,.95]:
		reference.pos=start
		reference._velocity=Vector3.RIGHT*10
		reference._route(Motion.State.GLIDE,end,10)
		reference._advance(phase*2)
		var peak:=flock.transform*(centre+reference.pos)
		world.peak=Vector2(peak.x,peak.z)
		world.peak_height=peak.y-.2
		bird.pos=start
		bird._velocity=Vector3.RIGHT*10
		bird._route(Motion.State.GLIDE,end,10)
		var dt:=bird._duration/1000
		var jump:=0.0
		var peak_lift_speed:=0.0
		var gap:=INF
		for k in 1000:
			var vx:=bird._velocity.x
			bird._advance(dt)
			jump=maxf(jump,absf(vx-bird._velocity.x))
			peak_lift_speed=maxf(peak_lift_speed,absf(bird._velocity.y))
			var at:=flock.transform*(centre+bird.pos)
			if Vector2(at.x,at.z).distance_squared_to(world.peak)<.01:
				gap=minf(gap,at.y-world.peak_height)
		print("BIRD_GLIDE phase=",phase," max_delta_vx=",jump," exit=",bird._velocity.x," gap=",gap)
		ck(bird._duration>2 and peak_lift_speed<=10.01,"extended glide limits added vertical speed")
		ck(jump<1.0 and absf(bird._velocity.x-7.0)<.8,"extended glide retains smooth horizontal speed")
		ck(is_finite(gap) and gap>.9,"extended glide clears crest")
	var before:=world.height_calls
	bird._route(Motion.State.DEPART,Vector3(1900,110,0),20)
	ck(world.height_calls-before<=31,"kilometre departure has bounded terrain cost")
	world.free()

# Force a low crossing of Fuji's actual island on an independent motion.
func island_path(w)->void:
	var node:Node3D=w._flocks[0].node
	var pose:Transform3D=w.within(node,w)
	var inv:=pose.affine_inverse()
	var bird:Motion=Habitat.prepare(w,node,Vector3.ZERO,40,"kite",2.2,[71],false)[0].motion
	var centre:=Vector3(w.ISLAND.x,.7,w.ISLAND.y)
	bird.pos=inv*(centre-Vector3.RIGHT*10)
	var end:=inv*(centre+Vector3.RIGHT*10)
	bird._route(Motion.State.FLAP,end,10)
	var lowest:=INF
	for k in 240:
		bird._advance(bird._duration/240)
		var at:=pose*bird.pos
		lowest=minf(lowest,at.y-w.drawn_height(at.x,at.z))
	print("BIRD_FUJI_ISLAND clearance=",lowest)
	ck(lowest>0 and bird.pos.is_equal_approx(end),"low crossing clears Fuji island and reaches original goal")

# Outside this central square some maps extrapolate height beyond the
# mesh. Keep this independent oracle out of timing() and the game loop.
func trace_flights(id:String,w)->void:
	var lowest:=INF
	var samples:=0
	var hits:=0
	for k in 900:
		w._fly(16.0+k*.05,.05)
		for fl:Dictionary in w._flocks:
			var pose:Transform3D=w.within(fl.node,w)
			var visible:int=fl.node.multimesh.visible_instance_count
			for i in (fl.live.size() if visible<0 else visible):
				var bird:Motion=fl.live[i].motion
				if bird.grounded: continue
				var at:=pose*bird.pos
				if maxf(absf(at.x),absf(at.z))>95: continue
				var gap:float=at.y-w.drawn_height(at.x,at.z)
				lowest=minf(lowest,gap)
				samples+=1
				if gap<-.001:
					if hits==0: print("BIRD_HIT ",id," ",fl.species," ",bird.state," ",at)
					hits+=1
	print("BIRD_TRACE ",id," samples=",samples," hits=",hits," min=",lowest)
	ck(samples>0 and hits==0,id+" live flight above drawn terrain")

## Timings of the former path: same dummy MultiMesh calls, noise, transform,
## original data layout and the original path formula. Never used by game.
func legacy(w, flocks:Array,t:float)->void:
	for fl:Dictionary in flocks:
		var mm:MultiMesh=fl.node.multimesh
		var R:float=fl.radius
		for i in fl.birds.size():
			var b:Dictionary=fl.birds[i]
			var sd:float=b.seed
			var ang:float=b.phase+t*b.pace+w._track.get_noise_2d(t*3.0,sd)*1.2
			var r:float=R*(.65+.35*w._track.get_noise_2d(t*2.0,sd+300.0))
			var drift:=Vector3(w._track.get_noise_2d(t*1.2,sd+600.0),0,w._track.get_noise_2d(t*1.2,sd+900.0))*R*.35
			var pos:=Vector3(cos(ang)*r,w._track.get_noise_2d(t*4.0,sd+1200.0)*3.0,sin(ang)*r)+drift
			var vel:Vector3=(pos-b.last) if b.last!=Vector3.ZERO else Vector3(-sin(ang),0,cos(ang))
			b.last=pos
			if vel.length_squared()<1e-8: continue
			var heading:=atan2(-vel.x,-vel.z)
			var turn:=wrapf(heading-b.heading,-PI,PI)
			b.heading=heading
			b.bank=lerpf(b.bank,clampf(turn*40.0,-.7,.7),.08)
			var climb:=vel.y/maxf(.001,vel.length())
			b.flap=lerpf(b.flap,clampf(.35+climb*4.0+maxf(0.0,w._track.get_noise_2d(t*6.0,sd+1500.0))*1.2,0.0,1.0),.05)
			var basis:=Basis(Vector3.UP,heading)*Basis(Vector3.FORWARD,b.bank)*Basis(Vector3.RIGHT,clampf(climb,-.4,.4))
			mm.set_instance_transform(i,Transform3D(basis.scaled(Vector3.ONE*fl.size),pos))
			mm.set_instance_custom_data(i,Color(b.flap,0,0,0))
func timing(id:String,w)->void:
	var old:=[]
	for fl:Dictionary in w._flocks: old.append({"node":fl.node,"radius":fl.radius,"size":fl.size,"birds":fl.birds.duplicate(true)})
	var a:Array[int]=[]
	var b:Array[int]=[]
	for k in 900:
		var t:float=(k+1)/60.0
		var tick:int
		if k%2==0:
			tick=Time.get_ticks_usec();legacy(w,old,t)
			if k>=300: a.append(Time.get_ticks_usec()-tick)
			tick=Time.get_ticks_usec();w._fly(t,1.0/60.0)
			if k>=300: b.append(Time.get_ticks_usec()-tick)
		else:
			tick=Time.get_ticks_usec();w._fly(t,1.0/60.0)
			if k>=300: b.append(Time.get_ticks_usec()-tick)
			tick=Time.get_ticks_usec();legacy(w,old,t)
			if k>=300: a.append(Time.get_ticks_usec()-tick)
	a.sort();b.sort()
	print("BIRD_CPU_US ",id," legacy=",a[300],"/",a[570],"/",a[-1]," live=",b[300],"/",b[570],"/",b[-1]," median_delta=",b[300]-a[300]," (median/p95/max 600 each)")

## Exercise the same Habitat.redraw() packed-channel path with a new motion
## seeded at an actual water site. No mutation of the live flock or player.
func float_pose(w,node:Node3D,source:Habitat.Live,centre:Vector3,size:float,sea:bool)->void:
	var g:=Habitat.Live.new()
	g.size=size
	g.foot=source.foot
	g.water=source.water_base.duplicate()
	g.water_base=source.water_base.duplicate()
	g.motion=Motion.new(251,"gull",24.0,g.water[0],3.0)
	var buf:=PackedFloat32Array()
	buf.resize(16)
	var inv:=node.global_transform.affine_inverse()
	for k in 10:
		Habitat.redraw(w,node,buf,0,g,centre,size,.016,inv,Vector3.INF,Vector3.RIGHT,.6,true)
	var at:=node.to_global(centre+g.motion.pos)
	var base:=node.to_global(centre+g.water_base[0])
	var surface:float=w.swell_at(base.x,base.z)
	ck(g.motion.state==Motion.State.FLOAT and absf(buf[15]-.5)<.0001,"actual "+("native" if sea else "flock")+" water uses distinct .5 pose channel")
	ck(g.motion.fold>.98 and absf(g.motion.pitch)<.05,"stable float pose remains folded and within waterline")
	ck(absf(at.y-surface-(-.0035 if sea else -.008)*size)<.015,"float origin follows real swell with immersed belly offset")
	Habitat.redraw(w,node,buf,0,g,centre,size,.016,inv,centre+g.motion.pos+Vector3(.2,0,0),Vector3.RIGHT,.6,true)
	ck(g.motion.state==Motion.State.TAKEOFF and absf(buf[15])<.0001,"startled water bird exits float-only pose")

# Feed a real built tower rather than asking the candidate's own clearance function
# whether its route is clear. Each trace crosses the lens's XZ footprint unless
# correctly diverted. Two low bearings and a high clear path exercise both outcomes.
func harbour_route_gate(w)->void:
	var chart:Motion.CoastAir=w.get_meta(&"bird_coast_air",null)
	ck(chart!=null and w._beacons.size()==2,"actual harbour clearance chart and two beacons")
	if chart==null: return
	for bulb:MeshInstance3D in w._beacons:
		var top:Vector3=w.within(bulb,w).origin
		for side in [Vector3.RIGHT, Vector3.BACK]:
			var start:Vector3=top+Vector3.DOWN*3.0-side*10.0
			var end:Vector3=start+side*20.0
			for guard in [false,true]:
				var bird:=Motion.new(281,"gull",18,start,0)
				if guard: bird.coast=chart
				bird._route(Motion.State.GLIDE,end,8.0,0.0)
				var inside:=false
				var finite:=true
				for k in 1200:
					var old:=bird.pos
					var done:=bird._advance(.025)
					finite=finite and bird.pos.distance_to(old)<.6
					var d:=bird.pos-top
					inside=inside or (Vector2(d.x,d.z).length()<1.35 and d.y<0.0 and d.y> -9.0)
					if done: break
				ck(finite and bird.pos.is_equal_approx(end),"harbour trace continuous and reached endpoint")
				ck(inside!=guard,"forced low route: control enters lighthouse, guarded route does not")
		var a:=top+Vector3(-10,chart.highest+2.0,0)
		var c:=Motion.new(124,"gull",18,a,0)
		c.coast=chart
		c._route(Motion.State.GLIDE,a+Vector3.RIGHT*20.,8.,0.)
		ck(c._detour==0,"no unnecessary detour when already above all roofs")

func each_map(id:String)->void:
	var host=Host.new()
	root.add_child(host)
	var w=Catalog.create(id)
	w.scanned=false # actual Dummy headless tier, not a pretend Forward+.
	host.add_child(w)
	w.set_process(false)
	var counts:={}
	var perch_count:=0
	var water_count:=0
	var seeded:=[]
	for fl:Dictionary in w._flocks:
		counts[fl.species]=int(counts.get(fl.species,0))+fl.birds.size()
		ck(fl.live.size()==fl.birds.size(),id+" one state per bird "+fl.species)
		ck(fl.node.multimesh.instance_count==fl.birds.size(),id+" same mesh count "+fl.species)
		ck(fl.node.custom_aabb.size.x>=2*Habitat.REACH,id+" departure bounds")
		var mat:=fl.node.material_override as ShaderMaterial
		if mat!=null and mat.shader!=null and mat.shader.resource_path=="res://maps/Gull.gdshader":
			ck((mat.get_shader_parameter("black_tailed")==true)==(fl.species=="gull"),id+" palette is opt-in for real gull only "+fl.species)
		for i in fl.live.size():
			var g:Habitat.Live=fl.live[i]
			perch_count+=g.perches.size();water_count+=g.water.size()
			seeded.append(g.motion.pos)
			var surveyed:bool=id not in ["open_sea","estuary_breakwater"] and fl.species not in ["swallow","tern","cormorant"]
			ck(g.motion.survey_path.is_valid()==surveyed,id+" terrain survey assignment "+fl.species)
			for p:Vector3 in g.perches: ck(p.is_finite(),id+" finite authored perch")
			for p:Vector3 in g.water: ck(p.is_finite(),id+" finite water candidate")
	ck(counts==FLOCKS[id],id+" exact flock census got "+str(counts))
	if id=="amazon_blackwater":
		ck(w._flocks[0].node.multimesh.visible_instance_count==2 and w._flocks[1].node.multimesh.visible_instance_count==2 and w._flocks[2].node.multimesh.visible_instance_count==0,"Amazon remeshed visibility preserved")
	if id=="estuary_breakwater":
		harbour_route_gate(w)
		var kinds:={}
		for site:Dictionary in w._bird_perches: kinds[site.kind]=int(kinds.get(site.kind,0))+1
		ck(kinds.has("rail") and kinds.has("lamp") and kinds.has("rock") and kinds.has("bow"),"Estuary actual rail/lamp/armour/bow sites "+str(kinds))
		ck(perch_count>0 and water_count>0,"gulls have both hard support and water")
		var sampled:=false
		for fl:Dictionary in w._flocks:
			if fl.species!="gull": continue
			for g:Habitat.Live in fl.live:
				if g.water_base.is_empty(): continue
				float_pose(w,fl.node,g,Vector3.ZERO,fl.size,false)
				sampled=true
				break
			if sampled: break
		ck(sampled,"estuary actual water pose sample exists")
		# The same MapBase._fly() path finds a real player under Lake.
		w._fly(.016,.016)
		w._fly(.032,.016)
		var startled:=false
		for fl:Dictionary in w._flocks:
			for g:Habitat.Live in fl.live:
				if g.motion.state!=Motion.State.REST: continue
				host.p.global_position=fl.node.to_global(g.motion.pos)+Vector3(.3,0,0)
				w._fly(.048,.016)
				w._fly(.064,.016)
				startled=g.motion.state==Motion.State.TAKEOFF
				break
			if startled: break
		ck(startled,"actual MapBase startles a settled bird with real actor position")
		host.p.position=Vector3(10000,0,10000)
	timing(id,w)
	var changed:=false
	var k:=0
	for fl:Dictionary in w._flocks:
		for i in fl.live.size():
			var p:Vector3=fl.live[i].motion.pos
			if fl.node.multimesh.visible_instance_count<0 or i<fl.node.multimesh.visible_instance_count:
				var drawn:Vector3=fl.live[i].drawn
				ck(p.is_finite() and fl.birds[i].last.is_equal_approx(drawn),id+" runtime submission and finite state")
				var buf:PackedFloat32Array=fl.buffer
				var j:int=16*i
				ck(Vector3(buf[j+3],buf[j+7],buf[j+11]).is_equal_approx(drawn) and absf(Vector3(buf[j],buf[j+4],buf[j+8]).length()-fl.size)<.0001,id+" actual packed transform uses fixed physical scale")
				changed=changed or p.distance_to(seeded[k])>.01
			k+=1
	ck(changed,id+" real registered flock moved")
	if id=="open_sea":
		ck(perch_count>0 and water_count>0,"sea root supports and open water")
		# More than one formerly blocked site may become safe again. They
		# must not be lost if the boat covered a second site while moving.
		var restored:=false
		for fl:Dictionary in w._flocks:
			for g:Habitat.Live in fl.live:
				if g.water.size()<2: continue
				g.water[0]=Vector3.INF;g.water[1]=Vector3.INF
				g.blocked_water=true
				w._fly(15.1,.016)
				restored=g.water[0].is_finite() and g.water[1].is_finite()
				break
			if restored: break
		ck(restored,"multiple previously blocked sea sites revalidate")
		# Same real sea parent, separate native Forward+ decorative gull route;
		# actual shearwater material selection is checked, not rendered visibility.
		var birds=Sea.new()
		birds.setup(w,[[Vector3(0,14,16),14.0,3]],Sea.ABOUT)
		birds.set_process(false)
		var fog_kinds:=0
		for child in birds.get_children():
			if not child is MultiMeshInstance3D: continue
			var mat:=child.material_override as ShaderMaterial
			if mat==null or mat.shader==null: continue
			var gull:bool=child.multimesh==birds._mm.gull
			var shearwater:bool=child.multimesh==birds._mm.shearwater
			if not (gull or shearwater): continue
			fog_kinds+=1
			var shader_source:=FileAccess.get_file_as_string(mat.shader.resource_path)
			ck(("fog_disabled" in shader_source)==shearwater,"only the actual shearwater material bypasses scene fog")
			ck((mat.get_shader_parameter("live_gull")==true)==gull,"only the actual native gull enables gull pose and shading")
		ck(fog_kinds==2,"both native seabird material variants exercised")
		birds.prepare_live_gulls()
		for i in 120: birds._process(1.0/60.0)
		ck(birds._gull_groups.size()==3 and birds.birds[0].has("live"),"native SeaBirds decorative gull path")
		ck(birds.birds[0].live.motion.pos.is_finite(),"sea parent-local state")
		var sampled:=false
		for bird:Dictionary in birds.birds:
			if not bird.has("live") or bird.live.water_base.is_empty(): continue
			float_pose(w,birds,bird.live,bird.mid,bird.size,true)
			sampled=true
			break
		ck(sampled,"native actual water pose sample exists")
		birds.free()
	if id=="fuji_lake": island_path(w)
	trace_flights(id,w)
	print("BIRD_MAP ",id," ",counts," perch=",perch_count," water=",water_count)
	host.free()
	await process_frame

func run()->void:
	motion()
	rocking_bow()
	target_height()
	ridge_path()
	for id:String in FLOCKS: await each_map(id)
	print("BIRD_LIVE_TRIAL: ",checks," checks, ",failures," failures")
	await let_sounds_go()
	quit(0 if failures==0 else 1)
