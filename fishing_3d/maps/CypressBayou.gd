extends 'res://maps/MapBase.gd'
## 사이프러스 호수: a cypress lake in the American South at golden hour, in
## the manner of Caddo Lake on the Texas-Louisiana line. Bald cypress stand in
## the shallows hung with Spanish moss, their knees poking out of tea-green
## water among lily pads and cattails. The angler fishes from the end of a
## long plank pier with a tin-roofed boathouse; a bait shop sits on stilts
## ashore. Egrets drift over, fireflies start up in the reeds, frogs and
## crickets fill the air.

const CENTER:=Vector3(0,0,-24)
const DECK:=.9
const BayouTrees := preload('res://maps/photoreal/CypressTrees.gd')
const BayouGround := preload('res://maps/photoreal/CypressGround.gd')
const BayouRidges := preload('res://maps/photoreal/CypressRidges.gd')
const LooseRoots := preload('res://maps/photoreal/CypressLooseRoots.gd')
const BayouLife := preload('res://maps/photoreal/CypressLife.gd')
## Metres round the player within which tall weeds lean aside (ScanCover.gd).
var weeds_part:=1.7
var _marina := preload('res://maps/photoreal/CypressProps.gd').new()
var _habitat:BayouLife
## Only populated by a matching Forward+ bake. Setup still owns live items/logs.
var baked_yoyo:Dictionary = {}

func radius_at(a:float)->float:
	return 58.0+9.0*sin(a*3.0+.6)+5.0*sin(a*7.0+2.1)
func shore(x,z):
	if absf(x)<1.3 and z>-1 and z<36: return 1.0
	if absf(x)<4.6 and z>-3.5 and z<6.5: return 1.0
	var v=Vector2(x-CENTER.x,z-CENTER.z)
	return v.length()-radius_at(v.angle())
func height(x,z):
	var v=Vector2(x-CENTER.x,z-CENTER.z)
	var s=v.length()-radius_at(v.angle())
	# The bed leaves the bank without a step: over a sudden drop the ground's
	# metre-wide triangles cut the waterline into teeth.
	if s<0: return -minf(-s,22)*.1+(noise.get_noise_2d(x*.4,z*.4)*.18-.28)*smoothstep(0.0,2.2,-s)
	var h=minf(s,6)*.07+maxf(0,s-6)*.12+maxf(0,s-30)*.25
	# The path to the bait shop has been filled up to the foot of its steps.
	h+=.52*exp(-pow((x-11.0)/1.9,2.0)-pow((z-37.6)/1.3,2.0))
	return h+smoothstep(2,10,s)*noise.get_noise_2d(x*.7,z*.7)*.5
## How thick last year's leaves lie: deep drifts with bare trodden mud between.
func _fallen(x:float,z:float)->float:
	# Some leaves lie even where the soil is trodden bare: no hard-edged plates.
	return lerpf(.26,.94,smoothstep(-.52,.26,noise.get_noise_2d(x*1.1+310.0,z*1.1-170.0)+.55*noise.get_noise_2d(x*4.6-90.0,z*4.6+60.0)))

func ground_color(x,z)->Color:
	var v=Vector2(x-CENTER.x,z-CENTER.z)
	var s=v.length()-radius_at(v.angle())
	var n=noise.get_noise_2d(x*2,z*2)
	# Alpha 0: the muddy, leafy margin and lake bed.
	if s<0:
		var bed=Color('8a7d5e').lerp(Color('5e5741'),clampf(-s/8,0,1))
		var out=Color(bed.r,bed.g,bed.b,0)
		if scanned:
			# Photoreal tier: wet dark tea-soaked mud at the waterline grading
			# into the paler bed; the web keeps its flat mud.
			var wet=clampf(1.0-smoothstep(0.0,1.3,-s),0.0,1.0)
			return Color(bed.r*.6,bed.g*.56,bed.b*.48,0).lerp(out,wet*.35)
		return out
	if s<4:
		var mud=Color('9a8c66').lerp(Color('8c8a5a'),.5+n*.5)
		var out=Color(mud.r,mud.g,mud.b,smoothstep(1.5,4,s))
		if scanned:
			# Damp, darker band at the bank's foot.
			var damp=1.0-smoothstep(0.0,1.4,s)
			out=Color(out.r*(1.0-.4*damp),out.g*(1.0-.37*damp),out.b*(1.0-.36*damp),_fallen(x,z)*smoothstep(.7,2.6,s))
		return out
	var land=Color('677a3c').lerp(Color('86843f'),.5+n*.5)*(.95+.08*n)
	if scanned:
		# Warm wet alluvium; the neutral bank scan keeps the grain with a little
		# warm tint instead of the main scan's deep orange.
		land=Color('f4e0cc').lerp(Color('dfcdb8'),.5+n*.5)*(.97+.06*n)
		# Older leaves lie dark and matted in the hollows, this year's pale on top.
		land*=lerpf(.70,1.04,smoothstep(-.30,.34,noise.get_noise_2d(x*2.7+40.0,z*2.7+210.0)))
		# Back in the wood nobody treads: the litter closes over the soil, and
		# years of it have gone dark underneath.
		var deep:=smoothstep(9.0,30.0,s)
		land*=lerpf(1.0,.74,deep)
		return Color(land.r,land.g,land.b,lerpf(_fallen(x,z),.94,deep*.75))
	return land
func spawn()->Dictionary:
	return {'position':Vector3(.4,DECK+.62,-1.6),'yaw':.18,'pitch':-.1}
func reset_point()->Dictionary:
	return spawn()
func cast_blocked(target:Vector3)->bool:
	if absf(target.x)<1.6 and target.z>-1.5 and target.z<36: return true
	if absf(target.x)<5 and target.z>-4 and target.z<7: return true
	for t in _trunks:
		if Vector2(target.x-t.x,target.z-t.z).length()<t.y+.6: return true
	return false
## Named water, read from the trees as they stand and the bed under them: the
## ring round a flooded trunk, and the shallow ledge along the bank. Cypress
## stand out in open water here, so a drowned foot is as good as a fallen log.
const TREE_RING:=2.5
const TREE_DEEP:=.7
const LEDGE:=Vector2(.45,1.35)
func spot_at(x:float,z:float)->String:
	var deep:=-float(height(x,z))
	if deep>=TREE_DEEP:
		for t in _trunks:
			if Vector2(x-t.x,z-t.z).length()<=t.y+TREE_RING: return 'sunken'
	return 'edge' if deep>=LEDGE.x and deep<=LEDGE.y else ''
func ambience()->Dictionary:
	return BayouLife.soundscape()
func hear(period:String,weather_id:String,rod_tip:=Vector3.INF)->void:
	super.hear(period,weather_id,rod_tip)
	# The moon must not shine through the roof, but crisp leaf shadows on the
	# landing boards read as dark handprints: its shadows are blurred wide.
	if sun!=null:
		sun.shadow_enabled = true
		sun.shadow_opacity = .62 if period == 'night' else 1.0
		sun.shadow_blur = 3.4 if period == 'night' else 1.6
		# A sun with a width spreads each crown's shadow by too few samples: every
		# leaf at arm's length wears a weave of dots, at any filter quality.
		sun.light_angular_distance = 0.0
		# Past the landing the moon's shadows only cost time: nothing shows them.
		sun.directional_shadow_max_distance = 32.0 if period == 'night' else _shadow_far
		# The mist takes the morning sun in shafts; the moon only silvers it.
		# At midday it stands high: the same strength made a grey wall of the hill.
		sun.light_volumetric_fog_energy = {'night': .7, 'day': .8}.get(period, 1.7)
	_night_water(period=='night')
	if _under_roof!=null: _under_roof.ambient_color_energy={'night':.05,'dusk':.22,'dawn':.26}.get(period,.42)
	if is_instance_valid(_habitat): _habitat.hear(period,weather_id)
	var lit:float={'night':1.0,'dusk':.35}.get(period,0.0)
	if is_equal_approx(lit,_lit): return
	_lit=lit
	_marina.glow(lit)
	for lamp:OmniLight3D in _lamps:
		lamp.visible=lit>0.0
		lamp.light_energy=lit*lamp.get_meta('full')

## The catfish are fished for all night: the string of bulbs over the landing
## and the one on the bait shop's porch are lit from the evening on.
var _lamps:Array[OmniLight3D]=[]
var _lit:=0.0
var _shadow_far:=72.0
var _water_day:={}
## By day the tea-dark lake looks down into itself; by night nothing shows there
## and it turned to ink at one's feet. It holds a little of the sky's blue.
func _night_water(on:bool)->void:
	if not scanned or water==null or not water.material_override is ShaderMaterial: return
	var m:ShaderMaterial=water.material_override
	if _water_day.is_empty():
		# Not reflect_near: WeatherLook moves that one by the hour, and what it
		# holds on a first arrival by night is no daytime value to return to.
		for k in ['deep','shallow']: _water_day[k]=m.get_shader_parameter(k)
	var night:={'deep':Vector3(.135,.175,.205),'shallow':Vector3(.18,.22,.235)}
	for k in _water_day: m.set_shader_parameter(k,night[k] if on else _water_day[k])
func _lamp_light(at:Vector3,full:float,reach:float)->void:
	var o:=OmniLight3D.new()
	o.position=at
	o.light_color=Color('ffd3a6')
	o.omni_range=reach
	o.omni_attenuation=2.8
	o.light_size=.25
	o.visible=false
	o.set_meta('full',full)
	add_child(o)
	_lamps.append(o)
func heard(period:String,weather_id:String)->PackedStringArray:
	return BayouLife.heard_here(period,weather_id)
func set_audible(on:bool):
	super.set_audible(on)
	if is_instance_valid(_habitat): _habitat.power(on)

func _photoreal_air(env:Environment,o:Dictionary):
	super._photoreal_air(env,o)
	# A thousand crowns over crowns: at 8192 filling the sun's shadow maps took
	# longer than the wood itself, and dappled leaf shade shows no difference.
	_shadow_atlas=4096
	# As hear() keeps them, for a place looked at before its first hour.
	if sun!=null:
		sun.shadow_blur=1.6
		sun.light_angular_distance=0.0
	# A faint far mist and soft shafts between crowns through the existing
	# volumetric density and sun fog energy only; reflections and water stay clear.
	env.volumetric_fog_density=maxf(env.volumetric_fog_density,.0007)
	# Not too much toward the sun, or it hangs a white ball in the crowns.
	env.volumetric_fog_anisotropy=.36
	# The mist is not lit from the sky: with any lean forward Godot reads the sky
	# along the eye, and the photograph's own sun hung as a ball in the crowns.
	env.volumetric_fog_ambient_inject=0.0
	if sun!=null: sun.light_volumetric_fog_energy=1.7
	# WeatherLook learns this photographed sky, not the plain sky, at setup.
	BayouRidges.sky(self,env,o)
	# Under a closed canopy the light comes from few places: what is roofed,
	# rooted or stacked keeps its shade, or the wood reads as cut paper.
	env.ssao_intensity=2.6
	env.ssao_radius=1.25
	env.ssao_light_affect=.35
	# Morning mist lies on the open water well off the landing, knee deep: a few
	# separate banks of it, thick in the middle, with clear water between them.
	if get_node_or_null('BayouMist')==null:
		var mist:=Node3D.new()
		mist.name='BayouMist'
		add_child(mist)
		var local:=RandomNumberGenerator.new()
		local.seed=7713
		for bank:Array in [[-20.,-47.,30.,13.],[9.,-61.,34.,12.],[34.,-38.,22.,10.],[-47.,-26.,20.,17.],[-58.,6.,17.,22.],[52.,-9.,18.,20.],[-31.,-70.,26.,12.]]:
			load('res://maps/photoreal/MistVolumes.gd').add(mist,Vector3(bank[0],.55,bank[1]),Vector3(bank[2],local.randf_range(1.3,2.1),bank[3]),{'density':local.randf_range(.055,.10),'scale':.11,'pool':.85,'edge':1.0,'glow':.24,'drift':Vector3(.012,0,.006)},true)
	# Under the landing's roof the sky is not overhead: what light there is comes
	# in low from the water and the wood round it.
	if _under_roof==null:
		_under_roof=ReflectionProbe.new()
		_under_roof.name='BayouUnderRoof'
		_under_roof.position=Vector3(0,DECK+2.55,3.7)
		_under_roof.size=Vector3(10.6,4.0,7.4)
		_under_roof.blend_distance=.9
		_under_roof.interior=true
		_under_roof.ambient_mode=ReflectionProbe.AMBIENT_COLOR
		_under_roof.ambient_color=Color('a9a488')
		_under_roof.ambient_color_energy=.42
		_under_roof.intensity=.55
		_under_roof.max_distance=60.0
		_under_roof.update_mode=ReflectionProbe.UPDATE_ONCE
		add_child(_under_roof)

var _under_roof:ReflectionProbe
var _trunks:PackedVector3Array=PackedVector3Array()
## Each trunk's original wet-stand pose (same transform for both renderers),
## so rules can find the real rendered bark without reading a MultiMesh.
var _tree_poses:Array=[]

func build():
	# Photoreal tier: the pier, boathouse and bait shop already take their
	# wood and metal scans from the place's look.paint/surface; binding the
	# place lets the shared props use its paint keys and Prop scans too.
	Props.bind_place(self)
	if scanned:
		BayouTrees.ask_ahead()
	_seed_construction(1849)
	noise.seed=4417
	noise.frequency=.05
	set_wind(Vector2(.9,-.3),.28)
	ground(200,1.0,preload('res://nature/forest_floorDiffuse.webp'),preload('res://nature/forest_floornor_gl.webp'),.25,.6,
		[preload('res://assets/materials/brown_mud_leaves_01_diff.webp'),preload('res://assets/materials/brown_mud_leaves_01_nor.webp'),.3,1.25])
	pier()
	boathouse()
	bait_shop()
	cypresses()
	shoreline()
	if scanned: BayouGround.apply(self,_land)
	var air={
		'horizon':Vector3(1.0,.82,.62),'zenith':Vector3(.34,.5,.72),
		'cloud_light':Vector3(1.0,.84,.66),'cloud_dark':Vector3(.62,.52,.56),'cover':Vector2(.3,.66),
		'ambient':Color('cfc6ad'),'ambient_energy':.72,
		'fog':.0062,'fog_sky':.55,'fog_color':Color('c4b48e'),'sun_scatter':.28,
		'sun_angle':Vector3(-26,-96,0),'sun_color':Color('ffc489'),'sun_energy':1.2,
		'deep':Vector3(.04,.06,.04),'shallow':Vector3(.11,.13,.08),
		'reflect_far':Vector3(1.0,.8,.62),'reflect_near':Vector3(.86,.72,.56),
		'murk':.45,'clarity':.6,'water_size':360.0,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.05,'white':5.0,'bloom':.32,'bloom_threshold':.9,
		'night_sun':.40,'night_exposure':.70,
		# Level ground takes nearly twice the light from a sun so high: with all
		# of its strength boards and dry leaves bleached.
		'noon_elevation':58.0,'noon_sun':.66,
	}
	if scanned:
		# Photoreal tier: the sky fills the shade cool and the haze turns paler,
		# so shaded leaves and reeds keep their greens under the warm low sun
		# instead of the whole bayou going one sepia tone.
		air['ambient']=Color('b8c3cc')
		air['ambient_energy']=.76
		air['fog_color']=Color('cdc7b8')
		air['sun_color']=Color('ffd49a')
		air['sun_energy']=1.22
		air['fog_sky']=.34
	weather(air)
	# WeatherLook reads the place's air through look.air; expose the runtime
	# dict (with the night dimming keys) so this place's night settings apply.
	var la:Dictionary=air.duplicate()
	if look.has('air') and look.air is Dictionary: la.merge(look.air,true)
	look['air']=la
	if scanned:
		BayouRidges.water_finish(water)
		water.material_override.set_shader_parameter('night_spec',.16)
		# A drowned foot just under the surface would else stand in a dull brown
		# skirt where the mirror breaks off.
		water.material_override.set_shader_parameter('shallow_mirror',.86)
		water.material_override.set_shader_parameter('seen_most',.035)
		water.material_override.set_shader_parameter('night_reflect',.74)
		BayouRidges.build(self)
	else: ridges(CENTER,250,-PI,PI,14,'4f5a36',.4,160,5.0)
	if scanned:
		for x in [-2.6,0.0,2.6]: _lamp_light(Vector3(x,DECK+2.3,.85),2.0,5.5)
		_lamp_light(Vector3(11,height(11,43)+3.3,40.6),2.6,7.0)
	life()
	if has_meta(&'_cypress_moss_surfaces'): remove_meta(&'_cypress_moss_surfaces')
	# No gameplay nodes, per-visit state or saves belong in BakePlaces. For an
	# unbaked working copy keep the original arrival-time finder as fallback.
	if bake != null and (preload('res://maps/Baked.gd').recording or bake.parts.has('cypress_yoyo_0')):
		baked_yoyo = keep('cypress_yoyo',preload('res://maps/YoyoBayou.gd').bake_sites.bind(self))
	Props.release()
	# The weather hour can be heard before build() makes the lamps and the
	# weather materials; apply that state now so night starts lit/matte.
	if _lit > 0.0:
		_marina.glow(_lit)
		for lamp: OmniLight3D in _lamps:
			lamp.visible=true
			lamp.light_energy=_lit*lamp.get_meta('full')

# The original three construction slots and colliders; also tag actual
# wood underfoot rather than guessing a footstep material from coordinates.
func pier(): _marina.pier(self)
func boathouse(): _marina.boathouse(self)
func bait_shop(): _marina.bait_shop(self)

func cypresses():
	var bark:Material
	if not scanned:
		var bk:=StandardMaterial3D.new()
		bk.albedo_texture=preload('res://assets/models/dead_tree_trunk_dead_tree_trunk_diff.jpg')
		bk.normal_enabled=true
		bk.normal_texture=preload('res://assets/models/dead_tree_trunk_dead_tree_trunk_nor_gl.jpg')
		bk.albedo_color=Color('b3a796')
		bk.uv1_triplanar=true
		bk.uv1_world_triplanar=true
		bk.uv1_scale=Vector3(.5,.25,.5)
		bk.roughness=.95
		bark=bk
	var shapes=[]
	for k in 3:
		var flare=_build_randf_range(1.0,1.4)
		if not scanned: shapes.append(lathe([Vector2(flare,-.8),Vector2(flare*.75,.1),Vector2(.55,.9),Vector2(.38,2.2),Vector2(.3,6),Vector2(.22,11),Vector2(.08,14)],12,bark,false))
	var crowns_at=[]
	# Keep the original wet stand poses/angles and all RNG draws. Visible
	# Forward+ crowns and hanging moss instead grow from the same living branches.
	var full=[]
	var moss_at=[]
	var knees=[]
	var count=0
	for i in 2600:
		if count>=110: break
		var p:Vector3
		if i%3==0:
			# A grove standing out in open water ahead of the pier.
			p=Vector3(_build_randf_range(-30,30),0,_build_randf_range(-60,-12))
		else:
			var a=_build_randf()*TAU
			var r=radius_at(a)+_build_randf_range(-22,6)
			p=CENTER+Vector3(cos(a)*r,0,sin(a)*r)
		if Vector2(p.x,p.z-15).length()<14 or Vector2(p.x-11,p.z-43).length()<9: continue
		# Keep a lane open ahead of the pier for casting.
		if absf(p.x)<6 and p.z<0 and p.z>-36: continue
		# Photoreal tier: wider clear water round the angler and pier so no
		# near tree fills the frame; the far cypress wall frames the pool.
		if scanned and absf(p.x)<11.0 and p.z<2.0 and p.z>-26.0: continue
		var ok=true
		for t in _trunks:
			if Vector2(p.x-t.x,p.z-t.z).length()<4.5: ok=false
		if not ok: continue
		var s=_build_randf_range(.75,1.25)
		var y=minf(height(p.x,p.z),.3)
		var trunk_scale=_build_randf_range(.9,1.2)
		var rot=_build_randf()*TAU
		var pose:=Transform3D(Basis(Vector3.UP,rot).scaled(Vector3(1.08,1,1.08)*13.0*s),Vector3(p.x,y-.4,p.z))
		if scanned:
			full.append(pose)
		else:
			var o=draw_mesh(self,shapes[count%3],Vector3(p.x,y,p.z),null)
			o.scale=Vector3(s,s*trunk_scale,s)
			o.rotation.y=rot
		_trunks.append(Vector3(p.x,.85*s,p.z))
		_tree_poses.append(pose)
		var top=y+12*s
		# Flat, feathery crowns in tiers, as old cypress grow.
		for tier in 3:
			var h=_build_randf_range(4,6)*s
			var turn:=_build_randf()*TAU
			var spread_x:=_build_randf_range(-1,1);var spread_z:=_build_randf_range(-1,1)
			if not scanned: crowns_at.append(Transform3D(Basis(Vector3.UP,turn).scaled(Vector3(1.4,1,1.4)*h),Vector3(p.x+spread_x,top-tier*2.6*s-h*.2,p.z+spread_z)))
		for m in _build_randi_range(8,13):
			var ang=_build_randf()*TAU
			var rr=_build_randf_range(.6,3.4)*s
			var strand_size:=Vector3(_build_randf_range(1.1,2.0),_build_randf_range(2.4,4.6),1)
			var strand_top:float=top-_build_randf_range(2,6)*s
			if not scanned: moss_at.append(Transform3D(Basis(Vector3.UP,ang).scaled(strand_size),Vector3(p.x+cos(ang)*rr,strand_top,p.z+sin(ang)*rr)))
		for k in _build_randi_range(3,7):
			var ang=_build_randf()*TAU
			var rr=_build_randf_range(1.4,3.4)*s
			var knee_at:=Vector3(p.x+cos(ang)*rr,-.25,p.z+sin(ang)*rr)
			var knee_turn:float=_build_randf()*TAU
			var knee_scale:float=_build_randf_range(.5,1.4)
			if scanned:
				# Light catches these only where the actual lake bed is shallow.
				knee_at.y=drawn_height(knee_at.x,knee_at.z)-.36
				if knee_at.y<-.87 or knee_at.y>.22: continue
				if absf(knee_at.x)<6 and knee_at.z>-36 and knee_at.z<7: continue
				# No knee right under an eye on the bank or in the water: a
				# metre-close cone would fill the foreground of that view.
				var too_near:=false
				for cam:Vector2 in [Vector2(-29,31),Vector2(32,26),Vector2(-20,37),Vector2(10,24)]:
					if Vector2(knee_at.x,knee_at.z).distance_to(cam)<3.6: too_near=true
				if too_near: continue
			# An uneven cluster: short fat lumps, tall pinched ones, leaning
			# each way. Same draw count as before so later trees do not move.
			var kw:=.98+.68*fposmod(knee_scale*1.73,1.0)
			var kd:=.92+.60*fposmod(knee_scale*2.91+knee_turn*.13,1.0)
			var kh:=.20+1.32*pow(fposmod(knee_scale*2.17+knee_turn*.07,1.0),1.15)
			var kb:=Basis(Vector3.UP,knee_turn)*Basis(Vector3.RIGHT,.30*sin(knee_turn*1.9)+.12*cos(knee_turn*3.1))*Basis(Vector3.FORWARD,.30*cos(knee_turn*2.3)+.10*sin(knee_turn*2.7))
			knees.append(Transform3D(kb*Basis.from_scale(Vector3(kw,kh,kd)),knee_at))
			if scanned and fposmod(knee_scale*7.31,1.0)<.78:
				# Companions of visibly different size folded into one clump:
				# a fat low lump and often a third narrow leaning one.
				for cix in (2 if fposmod(knee_scale*11.7,1.0)<.48 else 1):
					var ca:=knee_turn*2.1+knee_scale*4.0+cix*2.35
					var off:=Vector2.from_angle(ca)*(.34+.24*fposmod(knee_scale*(3.7+cix*2.1)+cix*.17,1.0))
					var at2:=Vector3(knee_at.x+off.x,knee_at.y-.05,knee_at.z+off.y)
					var ok2:=absf(at2.x)>=6.0 or at2.z<=-36.0 or at2.z>=7.0
					for cam:Vector2 in [Vector2(-29,31),Vector2(32,26),Vector2(-20,37),Vector2(10,24)]:
						if Vector2(at2.x,at2.z).distance_to(cam)<3.6: ok2=false
					if ok2:
						var fs:=.72 if cix==0 else .52
						var kb2:=Basis(Vector3.UP,ca+.9)*Basis(Vector3.RIGHT,.46*cos(ca*3.1))*Basis(Vector3.FORWARD,.40*sin(ca*2.7))
						knees.append(Transform3D(kb2*Basis.from_scale(Vector3(kw*(.82 if cix==0 else .66),kh*fs,kd*(.88 if cix==0 else .72))),at2))
		count+=1
	if scanned:
		BayouTrees.wet(self,full,knees)
	else:
		crowns(crowns_at,Vector3(.74,.78,.5),[0,2,3],'4c3c2e')
		_bayou_moss(moss_at)
		var knee=CylinderMesh.new()
		knee.top_radius=.03
		knee.bottom_radius=.17
		knee.height=.7
		knee.radial_segments=6
		knee.rings=0
		batch(knee,knees,bark)

func shoreline():
	# Inland wood: old broadleaf positions now carry dark cypress and pines,
	# with fewer oaks and every crown held dimmer so the far bank reads as a
	# deep-green wall instead of pale repeated trunks.
	var oaks=[]
	var moss_at=[]
	var cypress_a=[]
	var cypress_b=[]
	var spots=PackedVector2Array()
	for i in 1500:
		var x=_build_randf_range(-99,99)
		var z=_build_randf_range(-99,99)
		if shore(x,z)<6 or Vector2(x-11,z-43).length()<9 or (absf(x)<5 and z>30 and z<50): continue
		var h=_build_randf_range(7,13)
		var y=height(x,z)
		var turn:=_build_randf()*TAU
		if scanned:
			y=_seat(x,z,1.05)
			spots.append(Vector2(x,z))
			var own:=fposmod(sin(x*12.9898+z*78.233)*43758.5453,1.0)
			var tall:float=float(h)*1.65*1.12
			if own<.75:
				# The bole draws in again at its very foot, made to stand under
				# water: on land it is set down to where it is widest.
				var tr:=Transform3D(Basis(Vector3.UP,turn).scaled(Vector3(.98,tall/20.72,.98)),Vector3(x,y-1.25*tall/20.72,z))
				if posmod(i,2)==0: cypress_a.append(tr)
				else: cypress_b.append(tr)
			else:
				# The oak's foot spreads in one flat cone: under the soil but for its top.
				oaks.append(Transform3D(Basis(Vector3.UP,turn).scaled(Vector3(1.3,1,1.3)*h*1.65),Vector3(x,y-.3-.45*h*1.65/15.8,z)))
		else:
			oaks.append(Transform3D(Basis(Vector3.UP,turn).scaled(Vector3(1.3,1,1.3)*h),Vector3(x,y-.3,z)))
		if _build_randf()<.35:
			for m in 3:
				var mturn:=_build_randf()*TAU;var size_y:=_build_randf_range(1.5,2.8)
				var dx:=_build_randf_range(-2,2);var dz:=_build_randf_range(-2,2)
				if not scanned: moss_at.append(Transform3D(Basis(Vector3.UP,mturn).scaled(Vector3(1,size_y,1)),Vector3(x+dx,y+h*.45,z+dz)))
	if scanned:
		BayouTrees.inland(self,oaks,.58)
		cypress_a=BayouTrees.seated(self,'bald_fluted',cypress_a,1.25)
		cypress_b=BayouTrees.seated(self,'bald_fork',cypress_b,1.25)
		BayouTrees.inland_grove(self,'bald_fluted',cypress_a,.80)
		BayouTrees.inland_grove(self,'bald_fork',cypress_b,.80)
		_pines(spots)
		# The flooded stand's trees that a wader can reach stop one as well.
		var bank:=StaticBody3D.new();bank.name='Boles_bank'
		for t:Vector3 in _trunks:
			if shore(t.x,t.z)<-4.0: continue
			var c:=CollisionShape3D.new();c.shape=CylinderShape3D.new()
			c.shape.radius=t.y;c.shape.height=5.0
			c.position=Vector3(t.x,drawn_height(t.x,t.z)+1.7,t.z)
			bank.add_child(c)
		add_child(bank)
		LooseRoots.plant(self,{'bald_fluted':cypress_a,'bald_fork':cypress_b},oaks)
	else:
		crowns(oaks,Vector3(.66,.72,.5),[0,1,3])
		_bayou_moss(moss_at)

## The lowest ground round a stem's foot: set there, no side of it hangs in
## the air on a slope.
func _seat(x:float,z:float,r:float)->float:
	var low:float=drawn_height(x,z)
	for k in 8: low=minf(low,drawn_height(x+cos(k*TAU/8.0)*r,z+sin(k*TAU/8.0)*r))
	return low

## Taller dark pines standing in the inland wood, behind the old trunk ring.
## Private RNG: the map's own construction stream is untouched.
func _pines(spots:PackedVector2Array)->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=7319
	var cells:={}
	for p:Vector2 in spots:
		var c:=Vector2i(floori(p.x/3.0),floori(p.y/3.0))
		if not cells.has(c): cells[c]=[]
		cells[c].append(p)
	var pines:={'pine_a':[],'pine_b':[]}
	for i in 2400:
		if pines.pine_a.size()+pines.pine_b.size()>=220: break
		var x:=rng.randf_range(-97.0,97.0)
		var z:=rng.randf_range(-97.0,97.0)
		# Only past where one can walk: near by, their dead boughs hang at eye
		# height and read as torn paper.
		if x*x+z*z<pow(walk_radius+7.0,2.0): continue
		if shore(x,z)<7.2: continue
		if Vector2(x-11.0,z-43.0).length()<11.0 or (absf(x)<7.0 and z>30.0 and z<50.0): continue
		var p:=Vector2(x,z)
		var c:=Vector2i(floori(p.x/3.0),floori(p.y/3.0))
		var free:=true
		for oy in range(-1,2):
			for ox in range(-1,2):
				for q:Vector2 in cells.get(c+Vector2i(ox,oy),[]):
					if p.distance_squared_to(q)<8.41: free=false
		if not free: continue
		if not cells.has(c): cells[c]=[]
		cells[c].append(p)
		var tall:float=rng.randf_range(13.0,19.0)
		var wide:float=rng.randf_range(.88,1.14)
		var yaw:float=rng.randf()*TAU
		var id:='pine_a' if rng.randf()<.62 else 'pine_b'
		pines[id].append(Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3(wide,tall,wide)),Vector3(x,_seat(x,z,.55)-.12,z)))
	load('res://maps/photoreal/ScanTrees.gd').plant(self,pines)
	# Cattails and sedge along the waterline, lily pads in the shallows.
	var reeds_at=[]
	var heads=[]
	for i in 3200:
		var a=_build_randf()*TAU
		var r=radius_at(a)+_build_randf_range(-5,1.5)
		var p=CENTER+Vector3(cos(a)*r,0,sin(a)*r)
		if Vector2(p.x,p.z-15).length()<4 or absf(p.x)<2.5 and p.z>0: continue
		var tall=_build_randf_range(.9,1.9)
		var y=maxf(height(p.x,p.z),-.6)
		var angle:=_build_randf()*TAU
		var lean:=_build_randf()*.25
		if scanned: continue # Preserve the placement stream; the bed now owns the cattail stand.
		var pose:=Transform3D(Basis(Vector3.UP,angle)*Basis(Vector3.RIGHT,lean).scaled(Vector3(1,tall,1)),Vector3(p.x,y+tall*.5,p.z))
		reeds_at.append(pose)
		if i%3==0: heads.append(Transform3D(Basis(),Vector3(p.x,y+tall*.92,p.z)))
	if not scanned:
		reeds(reeds_at,'6f7b3c','a8a45e',.025,1.2)
		var head=CylinderMesh.new()
		head.top_radius=.035
		head.bottom_radius=.035
		head.height=.24
		head.radial_segments=6
		batch(head,heads,paint('5a3a22',.9))
	for i in 34:
		var a=_build_randf()*TAU
		var r=radius_at(a)-_build_randf_range(3,14)
		var p=CENTER+Vector3(cos(a)*r,0,sin(a)*r)
		if absf(p.x)<6 and p.z>-14: continue
		var turn:=_build_randf()*TAU
		if not scanned: prop('lily_pads',Vector3(p.x,0,p.z),turn)
	for i in 6:
		var a=_build_randf()*TAU
		var r=radius_at(a)-_build_randf_range(1,6)
		var p=CENTER+Vector3(cos(a)*r,0,sin(a)*r)
		var snag:Node3D=scenery(['dead_tree_trunk','dead_tree_trunk_02'][i%2],Vector3(p.x,-.35,p.z),_build_randf_range(4,7),_build_randf()*TAU,120)
		_weather_snag(snag)
## A dead snag by the water wears grey-brown bark and a dark wet waterline.
func _weather_snag(node:Node)->void:
	for mi:MeshInstance3D in node.find_children('*','MeshInstance3D',true,false):
		var src:=mi.get_active_material(0) as BaseMaterial3D
		if src==null or mi.mesh.get_surface_count()!=1:continue
		var m:=ShaderMaterial.new()
		m.shader=preload("res://assets/photoreal/cypress/props/CypressWetWood.gdshader")
		if src.albedo_texture!=null:m.set_shader_parameter('albedo_scan',src.albedo_texture)
		if src.normal_texture!=null:m.set_shader_parameter('normal_scan',src.normal_texture)
		mi.material_override=m

## The original plain tier alone retains the old strands.
func _bayou_moss(poses:Array)->void:
	var strand:=QuadMesh.new()
	strand.size=Vector2.ONE
	strand.center_offset=Vector3(0,-.5,0)
	batch(strand,poses,windy(shaded('res://maps/Moss.gdshader',{'color':Color('a3a890'),'clump':0.0})))

func life():
	var eg:MultiMeshInstance3D=flock(CENTER+Vector3(0,14,-10),34,3,1.7,Color('f7f6f0'),Color('e8e6dc'),2.6,'egret')
	var west:=drift('fireflies',Vector3(-12,1.2,8),Vector3(14,.8,10),60,{'color':Color('d7ff7a'),'size':.045,'wander':1.4,'rise':.5,'blink':1.0,'strength':1.6})
	var east:=drift('fireflies',Vector3(16,1.2,22),Vector3(10,.8,10),40,{'color':Color('d7ff7a'),'size':.045,'wander':1.4,'rise':.5,'blink':1.0,'strength':1.6})
	drift('motes',Vector3(0,3,-6),Vector3(10,2.5,10),50,{'blink':0.0,'color':Color('ffd79a'),'size':.02,'wander':.8,'rise':.6,'strength':.45})
	fish_rises(scan_rise_spots(90,2.5,-.6),10.0,.28,Color('5b6a3b'))
	emitter(BayouLife.PILE,Vector3(0,.2,2),3.6,-15,23)
	_habitat=BayouLife.new()
	_habitat.install(self,eg,[west,east])
