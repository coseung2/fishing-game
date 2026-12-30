extends 'res://maps/MapBase.gd'
## 푸른여 선상: a charter fishing boat lying to its anchor over a reef far off
## Korea's south coast, on a hazy afternoon late in August. The angler fishes
## from the open stern deck into deep grey-blue water with the sun's road on
## it; three more boats work the same reef, whose head breaks the surface off
## the bow under a small light, shearwaters go by low over the swell, and the
## islands are no more than shapes in the damp air. There is no shore: the
## whole place is the deck and the sea.
##
## Photoreal tier: the sea is SeaWaterReal.gdshader over SeaWaves.gd, the sky
## SeaSky.gdshader, the boats CharterBoat.gd, the rock OffshoreRock.gd, the
## birds SeaBirds.gd and the fish SeaSchools.gd, all in maps/photoreal.

## The deck the angler stands on, above the waterline.
const DECK:=1.05
## Half the deck's width and its fore and aft ends.
const HALF_BEAM:=2.25
const BOW_Z:=-7.0
const STERN_Z:=7.3
## The reef top far below, and the sea bed around it.
const REEF_DEPTH:=26.0
const BED_DEPTH:=40.0
## The rock islet with its light, out on the reef's edge.
const ISLET:=Vector3(-62,0,-95)
## The reef light's one round concrete base: 25 % wider than the tower body,
## its top the tower's foot, sunk 2 m under the lowest rock measured round its
## 32-point perimeter. OpenSeaTrial checks the rock under every point.
const REEF_TOWER_R:=1.02
const REEF_BASE_R:=1.275
const REEF_BASE_AT:=Vector3(2.25,6.0,.15)
const REEF_BASE_BOTTOM:=2.815
## The boat is held this far from her berth (m): her way out is cut to nothing
## with 80 m still to go, so she never drives off the sea.
const EDGE_M:=1500.0
## The upper helm's places come from the model kit itself (UpperHelm.get_anchors),
## in the boat's own frame: the ladder foot on deck, the floor and eye at the
## stand, the wheel. Set in _init so the kit and the game share one set of numbers.
var _anchors:Dictionary={}
var HELM_LADDER:=Vector3.ZERO
var HELM_FLOOR:=Vector3.ZERO
var HELM_EYE:=Vector3.ZERO
var HELM_WHEEL:=Vector3.ZERO
## Where a lure rod's stand points aft over the stern while trolling (Troll):
## on deck inside the stern rail, a little apart for each rod slot.
const TROLL_HOLDER:=Vector3(1.45,DECK,STERN_Z-.52)
const TROLL_APART:=.48
## How far the wheel turns at full rudder (rad) and the lever at full ahead.
const WHEEL_TURN:=2.2
const LEVER_TURN:=.55

const RockKit=preload('res://maps/RockKit.gd')
const Helm=preload('res://scripts/fishing/Helm.gd')
const UpperHelm=preload('res://maps/photoreal/UpperHelm.gd')

## Where the light comes from, in degrees: the sun stands over the starboard
## quarter, forty degrees up, as it does here at a quarter to four in late
## August, and lays its road on the water the angler fishes.
const SUN_YAW:=-40.0
## How far the sea is drawn, to where the air has long closed over it.
const SEA_FAR:=7000.0

func _init():
	super()
	wade=.04 # Over the rail there is only deep water.
	walk_radius=9.0
	view_far=SEA_FAR+200.0
	_anchors=UpperHelm.get_anchors(UpperHelm.ROOT_DEFAULT,DECK)
	HELM_LADDER=_anchors.ladder_foot
	HELM_FLOOR=_anchors.stand
	HELM_EYE=_anchors.eye
	HELM_WHEEL=_anchors.wheel_pivot

## There is no land anywhere: everything is sea, far from any waterline.
func shore(x,z):
	return -40.0
func height(x,z):
	# The reef rises under the boat out of a deeper bed, rough on top.
	var r:=Vector2(x,z).length()
	var top:=-REEF_DEPTH+noise.get_noise_2d(x*.08,z*.08)*3.0
	return lerpf(top,-BED_DEPTH,smoothstep(40.0,160.0,r))
func ground_color(x,z)->Color:
	var n:=noise.get_noise_2d(x*.5,z*.5)
	var c:=Color('5c6a62').lerp(Color('7a7c66'),.5+.5*n)
	return Color(c.r,c.g,c.b,1)

const SPAWN_POS:=Vector3(.6,DECK+.04,6.3)
const SPAWN_YAW:=PI
func spawn()->Dictionary:
	# At the stern rail, facing aft over the open water; she turns on her helm,
	# so the deck's own place turns with her.
	return {'position':_boat_point(SPAWN_POS),'yaw':SPAWN_YAW+helm.yaw,'pitch':-.18}
func reset_point()->Dictionary:
	return spawn()
func cast_blocked(target:Vector3)->bool:
	# The hull wherever she lies, with a little room for its flare, and the
	# islet where it stands in the shifted sea.
	var islet:=Vector2(ISLET.x,ISLET.z)-helm.pos
	if Vector2(target.x,target.z).distance_to(islet)<16.0: return true
	var local:=Basis(Vector3.UP,-helm.yaw)*target
	return absf(local.x)<HALF_BEAM+.8 and local.z>BOW_Z-1.5 and local.z<STERN_Z+.6
func ambience()->Dictionary:
	return {'birds':-24.0,'wind':-16.0,'shore':-13.0,
		'birds_stream':'res://maps/audio/gulls.ogg','shore_stream':'res://maps/audio/lapping.ogg'}

func build():
	Props.bind_place(self)
	_seed_construction(70211)
	noise.seed=7021
	noise.frequency=.05
	# The boat and the deck the angler stands on stay at the origin; the sea
	# (everything fixed in the water) shifts past her as she sails.
	_boat_visual=Node3D.new()
	_boat_visual.name='Boat'
	add_child(_boat_visual)
	_boat_body=Node3D.new()
	_boat_body.name='BoatBody'
	add_child(_boat_body)
	sea_root=Node3D.new()
	sea_root.name='Sea'
	add_child(sea_root)
	_obstacle_list=_obstacles()
	# She lies to her anchor, bow into the breeze.
	set_wind(Vector2(.24,.97),.7)
	ground(220,7.0,preload('res://nature/rocky_terrain_02Diffuse.webp'),preload('res://nature/rocky_terrain_02nor_gl.webp'),.12,.4)
	_to_sea(_land)
	charter_boat()
	deck_gear()
	other_boat()
	wake()
	islet()
	reef_buoy()
	var env=weather({'sky_light':true,
		'horizon':Vector3(.7,.82,.94),'zenith':Vector3(.18,.38,.78),
		'cloud_light':Vector3(1,1,.98),'cloud_dark':Vector3(.66,.72,.8),'cover':Vector2(.3,.68),
		'ambient':Color('c6d8e8'),'ambient_energy':.9,
		'fog':.0012,'fog_color':Color('a9c4dc'),'sun_scatter':.1,
		'sun_angle':Vector3(-40,SUN_YAW,0),'sun_color':Color('fff3e0'),'sun_energy':1.25,
		'deep':Vector3(.01,.08,.2),'shallow':Vector3(.015,.1,.22),
		'reflect_far':Vector3(.7,.82,.95),'reflect_near':Vector3(.52,.68,.84),
		'swell':.22,'murk':.6,'water_size':1600.0,
		'tonemap':Environment.TONE_MAPPER_FILMIC,'exposure':1.08,'white':6.0,'bloom':.16,
		'mirror_far':3000.0,
	})
	if scanned: _open_air(env)
	if scanned:
		_islands()
		life()
		Props.release()
		_apply_boat()
		return
	# Islands low on the horizon, as off the south coast.
	ridges(Vector3.ZERO,520,-PI*.95,-PI*.55,34,'5a6c66',.55,120,2.0)
	ridges(Vector3.ZERO,640,-PI*.4,-PI*.05,22,'66787a',.5,120,6.0)
	ridges(Vector3.ZERO,580,PI*.3,PI*.6,28,'5e7068',.6,120,11.0)
	life()
	Props.release()
	_apply_boat()

var sea_root:Node3D
var _boat_visual:Node3D
var _boat_body:Node3D
var _sea_water:ShaderMaterial
var _engine:AudioStreamPlayer3D
var _upper_helm:Node3D
var _obstacle_list:Array=[]
var helm:=Helm.new()

## Where sea things stand: the sea that shifts past the boat, so every island,
## buoy, other boat, bird, boil and sea sound keeps its own place in the sea.
func sea_parent()->Node3D:
	return sea_root if sea_root!=null else self

func _to_sea(node:Node)->Node:
	if node!=null and node.get_parent()!=sea_root:
		if node.get_parent()!=null: node.get_parent().remove_child(node)
		sea_root.add_child(node)
	return node

func _to_visual(node:Node)->Node:
	if node!=null and node.get_parent()!=_boat_visual:
		if node.get_parent()!=null: node.get_parent().remove_child(node)
		_boat_visual.add_child(node)
	return node

## Photoreal tier: the damp late-August air, its sky, and the open sea under it.
func _open_air(env:Environment)->void:
	var air:Dictionary=look.get('air',{})
	var sky:ShaderMaterial=env.sky.sky_material
	sky.shader=load('res://maps/photoreal/SeaSky.gdshader')
	sky.set_shader_parameter('pano',load(Fidelity.DIR+'sky_kloofendal_38d_partly_cloudy_puresky.hdr'))
	sky.set_shader_parameter('turn',deg_to_rad(SUN_YAW+35.8))
	sky.set_shader_parameter('sun_way',Basis.from_euler(sun.rotation).z)
	for k in ['low_air','haze_high','veil','veiled','aureole']:
		if air.has(k): sky.set_shader_parameter(k,_shader_value(air[k]))
	env.sky.radiance_size=Sky.RADIANCE_SIZE_256
	# The sky is all the fill there is out here, but for what the sea and the
	# white boat throw back.
	env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution=1.0-float(air.get('bounce_share',.2))
	env.ambient_light_color=Color(str(air.get('bounce','8fa0aa')))
	env.ambient_light_energy=float(air.get('bounce_energy',1.4))
	# Things far off go into the sky behind them and not into one grey.
	env.fog_aerial_perspective=1.0
	env.fog_sky_affect=0.0
	# A sun behind thin cloud: its shadows have soft edges, all of one width,
	# for a wider sun freckles what lies close under a rail.
	sun.light_angular_distance=float(air.get('sun_wide',0.0))
	sun.shadow_blur=.8
	sun.shadow_normal_bias=.9
	var waves=load('res://maps/photoreal/SeaWaves.gd')
	(water as MeshInstance3D).mesh=waves.sheet(SEA_FAR)
	var m:ShaderMaterial=water.material_override
	m.shader=load('res://maps/photoreal/SeaWaterReal.gdshader')
	m.set_shader_parameter('waves',waves.texture(keep('waves',waves.tile)))
	m.set_shader_parameter('run_to',wind_dir)
	m.set_shader_parameter('sun_way',Basis.from_euler(sun.rotation).z)
	m.set_shader_parameter('hull',Vector3(HALF_BEAM+.02,HULL_BOW+.9,HULL_STERN))
	var hull_wl:=PackedVector4Array()
	for z: float in [7.55, 7.25, 5.0, 2.5, 0.0, -2.0, -4.0, -5.5, -7.0, -8.35]:
		hull_wl.append(Vector4(z,CharterBoat.waterline_half(z),0.0,0.0))
	m.set_shader_parameter('hull_wl',hull_wl)
	# The reef head, and the buoy the current drags past.
	var breaking:=PackedVector4Array([Vector4(ISLET.x,ISLET.z,9.4,.85),Vector4(WEST_MARK.x,WEST_MARK.z,1.05,.30)])
	breaking.resize(6)
	m.set_shader_parameter('rocks',breaking)
	m.set_shader_parameter('skirt',_skirt)
	m.set_shader_parameter('refraction',.011)
	# What the sea mirrors from close by: middle x, z, half its breadth, how
	# far off its dark lies on the water.
	var close:=PackedVector4Array([Vector4(0,-.4,2.4,1.5),Vector4(ISLET.x,ISLET.z,9.5,3.0),Vector4(WEST_MARK.x,WEST_MARK.z,1.1,.9)])
	for q in FLEET: close.append(Vector4(q[0].x,q[0].z,2.2*q[2],1.4))
	close.resize(8)
	m.set_shader_parameter('close_by',close)
	var lie:=PackedVector4Array([Vector4(0,1,7.9,0),Vector4(0,1,9.0,0),Vector4(0,1,1.1,0)])
	for q in FLEET: lie.append(Vector4(sin(q[1]),cos(q[1]),7.6*q[2],0))
	lie.resize(8)
	m.set_shader_parameter('close_lie',lie)
	# On so small a wet deck the screen has little to mirror but its own edges:
	# dark shapes with nothing standing over them.
	env.ssr_enabled=false
	_sea_water=m

var living
func _show_lamps(lit:float)->void:
	_lamps=lit
	if not _finishes.is_empty() and _finishes.has('bulb'):
		(_finishes.bulb as ShaderMaterial).set_shader_parameter('lit',lit*0.26)
	for lamp in _lights:
		lamp.visible=lit>0.0
		lamp.light_energy=lit*float(lamp.get_meta('full'))
func hear(period:String,weather_id:String,rod_tip:=Vector3.INF)->void:
	super.hear(period,weather_id,rod_tip)
	# Hairtail come to the lamps after dark, and the boat and lighthouse lamps
	# light what stands round them (before any living thing needs telling).
	var lit:float={'night':1.0,'dusk':.45}.get(period,0.0)
	if not is_equal_approx(lit,_lamps): _show_lamps(lit)
	if living==null: return
	living.hear(period,weather_id)
func heard(period:String,weather_id:String)->PackedStringArray:
	return living.heard(period,weather_id) if living!=null else PackedStringArray()
## In a sea fog there is nothing beyond the reef head.
func _process(dt:float)->void:
	super._process(dt)
	# The sun (or the moon at night) moves round the sky: keep the water's
	# sun glints and the islands' warm side on the same way.
	if _sea_water!=null:
		_sea_water.set_shader_parameter('sun_way',Basis.from_euler(sun.rotation).z)
	if _isle_mat!=null:
		_isle_mat.set_shader_parameter('sun_way',Basis.from_euler(sun.rotation).z)
	# She rides the same long swell as the buoys and the other boats.
	_apply_boat()
	# The engine's note follows her revs; at rest it fades out.
	if _engine!=null:
		var rev:float=helm.rev
		_engine.pitch_scale=lerpf(.72,1.38,rev)
		_engine.volume_db=lerpf(-60.0,-11.0,rev)
	if scanned and living!=null:
		var day=(water.material_override as ShaderMaterial).get_shader_parameter('daylight')
		living.daylight(1.0 if day==null else float(day))
	if skies==null or _isles.is_empty(): return
	var clear:bool=skies.now.get('fog',1.0)<20.0
	if _isles[0].visible!=clear:
		for o in _isles: o.visible=clear

# --- The helm -----------------------------------------------------------------
# The boat turns at the origin (deck, angler and all) while the sea shifts
# past her; what is in the sea keeps its own coordinates (sea_root).

## The sea's own coordinates of a point of the world the angler sees, and the
## boat's place in them (her berth is the sea's origin).
func sea_at(x:float,z:float)->Vector2:
	return Vector2(x,z)+helm.pos
func sea_origin()->Vector2:
	return helm.pos
func sea_shift()->Vector2:
	return helm.pos

func _obstacles()->Array:
	var out:=[[Vector2(ISLET.x,ISLET.z),17.0],[Vector2(WEST_MARK.x,WEST_MARK.z),1.4]]
	for q in FLEET: out.append([Vector2(q[0].x,q[0].z),6.5*float(q[2])])
	return out

## Whether a point of the sea's own water is taken: the islet, the reef buoy,
## another boat where she lies, or the boat's own berth.
func sea_blocked(x:float,z:float)->bool:
	if Vector2(x-ISLET.x,z-ISLET.z).length()<16.0: return true
	if Vector2(x-WEST_MARK.x,z-WEST_MARK.z).length()<2.5: return true
	for q in FLEET:
		if _in_hull(x-q[0].x,z-q[0].z,q[1],HALF_BEAM*q[2]+1.5,BOW_Z*q[2]-1.5,STERN_Z*q[2]+1.5): return true
	return _in_hull(x,z,0.0,HALF_BEAM+.8,BOW_Z-1.5,STERN_Z+.6)

static func _in_hull(x:float,z:float,yaw:float,beam:float,bow:float,stern:float)->bool:
	var p:=Basis(Vector3.UP,-yaw)*Vector3(x,0,z)
	return absf(p.x)<beam and p.z>bow and p.z<stern

func _boat_point(local:Vector3)->Vector3:
	return Basis(Vector3.UP,helm.yaw)*local

## The foot of the upper helm's ladder on deck, in the world the angler walks.
func helm_ladder_at()->Vector3:
	var p:=_boat_point(HELM_LADDER)
	return Vector3(p.x,DECK+.04,p.z)
## Where the angler stands and has their eye at the upper helm.
func helm_stand_at()->Vector3:
	return _boat_point(HELM_FLOOR)
func helm_eye_at()->Vector3:
	return _boat_point(HELM_EYE)
func helm_eye_height()->float:
	return HELM_EYE.y-HELM_FLOOR.y
## True with the angler's feet at the foot of the helm's ladder on deck.
func helm_ladder_near(at:Vector3)->bool:
	var d:=at-_boat_point(HELM_LADDER)
	return Vector2(d.x,d.z).length()<=1.0 and absf(d.y)<=.35

## Drives the boat a step: W/S push the lever, A/D the rudder; with neither
## held she keeps her way and her rudder comes back. Returns how the world
## she carries moved: {turn: rad about the origin, move: Vector2 of the
## boat's own metres in the sea}.
func helm_step(dt:float,throttle_in:float=0.0,steer_in:float=0.0)->Dictionary:
	var was:=helm.pos
	var yaw_was:=helm.yaw
	helm.step(dt,throttle_in,steer_in,_obstacle_list,EDGE_M)
	var turn:=helm.yaw-yaw_was
	var move:=helm.pos-was
	_apply_boat()
	return {'turn':turn,'move':move}

## Puts the boat at a place of the sea facing `heading` (tests and resets).
func helm_place(at:Vector2,heading:=0.0)->void:
	helm.pos=at
	helm.yaw=wrapf(heading,-PI,PI)
	helm.turn_rate=0.0
	_apply_boat()

## A fresh helm at her berth (her throttle, way and rudder as on arrival).
func helm_reset(at:=Vector2.ZERO,heading:=0.0)->void:
	helm=Helm.new()
	helm.pos=at
	helm.yaw=wrapf(heading,-PI,PI)
	_apply_boat()

## Taking a trolling rod drops her to a slow way: the lever is eased back.
func helm_calm()->void:
	helm.throttle=minf(helm.throttle,Helm.LOW_LEVER)

## The stand's place for a rod trolling from the stern holder, by slot: on
## deck inside the stern rail, pointing aft over the water.
func troll_holder(slot:int=0)->Transform3D:
	var local:=TROLL_HOLDER+Vector3(-TROLL_APART*clampf(float(slot),0.0,2.0),0.0,0.0)
	var aft:=Vector3(sin(helm.yaw),0.0,cos(helm.yaw))
	var right:=aft.cross(Vector3.UP)
	return Transform3D(Basis(right,right.cross(aft),-aft),_boat_point(local))

## For the wake and the spray (not made here): where she lies, her bow's way,
## her speed (m/s and knots) and her way through the sea, in sea coordinates.
func boat_at()->Vector2:
	return helm.pos
func boat_forward()->Vector2:
	return helm.forward()
func boat_speed()->float:
	return helm.speed
func boat_knots()->float:
	return helm.speed_knots()
func boat_velocity()->Vector2:
	return helm.velocity()

func _apply_boat()->void:
	if _boat_body!=null: _boat_body.rotation.y=helm.yaw
	if _boat_visual!=null:
		var pitch:=helm.bow_lift/7.0
		var roll:=helm.heel
		var heave:=0.0
		if swell>0.0:
			var fwd:=Basis(Vector3.UP,helm.yaw)*Vector3(0,0,-1)
			var rgt:=Basis(Vector3.UP,helm.yaw)*Vector3(1,0,0)
			var hf:=swell_at(fwd.x*4.2,fwd.z*4.2)
			var ha:=swell_at(-fwd.x*4.2,-fwd.z*4.2)
			var hr:=swell_at(rgt.x*2.1,rgt.z*2.1)
			var hl:=swell_at(-rgt.x*2.1,-rgt.z*2.1)
			pitch+=atan((hf-ha)/8.4)
			roll+=atan((hr-hl)/4.2)
			heave=(hf+ha+hr+hl)*.25
		_boat_visual.rotation=Vector3(pitch,helm.yaw,roll)
		_boat_visual.position.y=heave
	# Every boat paint shader reads the same sea under her hull as the water.
	var sw:=float(swell)
	var tm:=swell_clock()
	for sm in _boat_skins:
		sm.set_shader_parameter('swell',sw)
		sm.set_shader_parameter('sea_offset',helm.pos)
		sm.set_shader_parameter('swell_time',tm)
	if sea_root!=null: sea_root.position=Vector3(-helm.pos.x,0.0,-helm.pos.y)
	if _sea_water!=null:
		_sea_water.set_shader_parameter('sea_offset',helm.pos)
		_sea_water.set_shader_parameter('hull_way',Vector2(-sin(helm.yaw),-cos(helm.yaw)))
	var sign_node:=get_node_or_null('TravelSign') as Node3D
	if sign_node!=null:
		sign_node.position=_boat_point(TRAVEL_SIGN)
		sign_node.rotation.y=TRAVEL_YAW+helm.yaw
		travel_sign_at=sign_node.global_position
	_apply_helm_controls()

## The upper helm's wheel, lever and dials follow the helm's state: the wheel
## turns with the rudder, the lever with the throttle, the speed dial with her
## way in knots and the RPM dial with her revs.
func _apply_helm_controls()->void:
	if _upper_helm==null: return
	var wheel:=_upper_helm.get_node_or_null('Wheel') as Node3D
	if wheel!=null: wheel.rotation.z=-helm.rudder*WHEEL_TURN
	var lever:=_upper_helm.get_node_or_null('ThrottleLever') as Node3D
	if lever!=null: lever.rotation.x=-helm.throttle*LEVER_TURN
	var speed_needle:=_upper_helm.get_node_or_null('SpeedGauge/Needle') as Node3D
	if speed_needle!=null: speed_needle.rotation.z=deg_to_rad(220.0-260.0*clampf(helm.speed_knots()/Helm.AHEAD_KN,0.0,1.0))
	var rpm_needle:=_upper_helm.get_node_or_null('RPMGauge/Needle') as Node3D
	if rpm_needle!=null: rpm_needle.rotation.z=deg_to_rad(220.0-260.0*clampf(helm.rev,0.0,1.0))

## The west swell is fixed in the sea: the water shader adds the boat's offset
## too, so a world point asks in the sea's own coordinates.
func swell_at(x:float,z:float,t:float=-1.0)->float:
	return super.swell_at(x+helm.pos.x,z+helm.pos.y,t)

## The wooden travel sign rides on the boat: it turns with her deck.
## The travel sign stands on the stern deck and turns with her (the boat
## stays at the origin while the sea shifts past, so it is placed in her
## frame each time _apply_boat runs).
const TRAVEL_SIGN:=Vector3(-.65,DECK+.04,6.65)
const TRAVEL_YAW:=PI
## The white all-round anchor lamp on a short pole at the stern rail: the
## visible source that warms the stern bulwark and rail at night.
func _stern_lamp(parent:Node3D)->void:
	var tool:=CharterBoat.new()
	# Stands clear of the middle sightline, on the starboard quarter of the
	# stern capping, its cowl carried on three brass stays off the housing.
	var x:=-0.60
	var z:=7.42
	var foot_y:=1.80
	tool.box('steel',Vector3(x,foot_y,z),Vector3(.12,.014,.12),.004)
	for k in 4:
		var a:=TAU*(k/4.0+.125)
		tool.turned('steel',Vector3(x+cos(a)*.045,foot_y+.009,z+sin(a)*.045),[Vector2(.007,0),Vector2(.007,.010),Vector2(.0,.012)],6)
	tool.turned('steel',Vector3(x,foot_y+.007,z),[Vector2(.025,0),Vector2(.025,.016),Vector2(.018,.026),Vector2(.015,.050),Vector2(.0,.052)],14)
	tool.rod('steel',[Vector3(x,foot_y+.02,z),Vector3(x,2.26,z)],.012,12)
	tool.turned('alloy',Vector3(x,2.25,z),[Vector2(.018,0),Vector2(.018,.022),Vector2(.030,.032),Vector2(.052,.042),Vector2(.060,.074),Vector2(.050,.100),Vector2(.036,.112),Vector2(.0,.114)],18)
	tool.turned('brass',Vector3(x,2.35,z),[Vector2(.020,0),Vector2(.020,.020),Vector2(.0,.028)],12)
	tool.turned('bulb', Vector3(x,2.33,z), [Vector2(.0,0), Vector2(.024,.001), Vector2(.038,.006), Vector2(.046,.018), Vector2(.048,.032), Vector2(.047,.052), Vector2(.043,.074), Vector2(.035,.098), Vector2(.026,.114), Vector2(.0,.118)], 28)
	# A pressed enamel shade with a soft bell profile and a smooth round
	# crown, held by three brass stays; sheet normals keep it round from above.
	tool.bell('pale', Vector3(x,2.50,z), [Vector2(.090,-.052),Vector2(.093,-.050),Vector2(.092,-.043),Vector2(.087,-.033),Vector2(.079,-.022),Vector2(.069,-.011),Vector2(.058,-.001),Vector2(.048,.008),Vector2(.040,.016),Vector2(.034,.025),Vector2(.031,.035),Vector2(.026,.043),Vector2(.018,.047),Vector2(.0002,.049)], 64)
	for k in 3:
		var a:=TAU*(k/3.0)+.52
		var way:=Vector3(cos(a),0,sin(a))
		var stay:=[]
		for j in 7:
			var t:=j/6.0
			stay.append(Vector3(x,lerpf(2.31,2.462,t)+.013*sin(t*PI),z)+way*(.056+.030*sin(t*PI*.86)))
		tool.rod('brass',stay,.0042,8)
	tool.turned('brass',Vector3(x,2.536,z),[Vector2(.020,0),Vector2(.020,.010),Vector2(.010,.020),Vector2(.0,.022)],18)
	# Cable leaves the housing underside, runs down the pole and enters the
	# capping below its face: no bare end hanging in the air.
	tool.rod('plastic',Array(CharterBoat.bent([Vector3(x,2.252,z+.018),Vector3(x+.010,2.22,z+.026),Vector3(x+.024,2.12,z+.030),Vector3(x+.016,1.98,z+.020),Vector3(x+.009,1.87,z+.030),Vector3(x+.045,1.78,z+.040),Vector3(x+.095,1.730,z+.020)],.035)),.0065,6)
	var parts:={}
	for name in tool.tools: parts[name]=CharterBoat.Mesher.finish(tool.tools[name]).surface_get_arrays(0)
	CharterBoat.hang(parent,parts,_finishes,{})
	_lamp_light(parent,Vector3(x,2.40,z),0.19,7.5,0.0,1.70)

func travel_sign()->Dictionary:
	return {'position':_boat_point(TRAVEL_SIGN),'yaw':wrapf(TRAVEL_YAW+helm.yaw,-PI,PI)}
var _lamps:=0.0
var _lights:=[]
## The light of a row of squid lamps, dark till the evening.
func _lamp_light(parent:Node3D,at:Vector3,full:float,reach:float,orb_r:=.055,att:=1.05)->void:
	var o:=OmniLight3D.new()
	o.position=at
	o.light_color=Color('ffd79a')
	o.omni_range=reach
	o.omni_attenuation=att
	o.light_size=.6
	o.visible=false
	o.set_meta('full',full)
	parent.add_child(o)
	o.visible=_lamps>0.0
	o.light_energy=_lamps*full
	_lights.append(o)
	# The lamp glass itself is visible as the light's source: a small globe
	# on the existing lamp node, lit with the rest of the boat's bulbs. A lamp
	# with its own modelled globe calls with orb_r = 0 and adds none.
	if _finishes.has('bulb') and orb_r > 0.0:
		var orb:=MeshInstance3D.new()
		var ball:=SphereMesh.new()
		ball.radius=orb_r
		ball.height=orb_r*2.0
		ball.radial_segments=12
		ball.rings=6
		orb.mesh=ball
		orb.material_override=_finishes.bulb
		orb.position=at
		orb.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(orb)

const Offshore:=preload('res://maps/photoreal/OffshoreRock.gd')
## The islands: x, z, length, height, which way they lie, shape, how many
## summits, how high the cliffs break off. Off the quarter the angler faces
## lies the near one, its trees still to be made out; behind it and round the
## horizon others stand at every distance, down to a mainland range that is
## hardly more than a change in the haze.
const ISLES:=[[760.0,1090.0,700.0,104.0,.35,11,2,.34],[300.0,2500.0,560.0,150.0,-.2,27,1,.16],[-1400.0,2050.0,1100.0,128.0,-.6,31,4,.42],[-1180.0,180.0,300.0,56.0,1.3,47,2,.34],[-1150.0,-2500.0,1500.0,265.0,.1,53,3,.14],[118.0,-1050.0,210.0,40.0,.5,61,2,.50],[1350.0,-560.0,460.0,66.0,1.5,71,3,.26],[3300.0,2600.0,4200.0,250.0,-.7,83,7,.05],[2100.0,-3600.0,4600.0,270.0,.2,97,8,.05]]
var _isles:=[]
var _isle_mat:ShaderMaterial
func _islands()->void:
	_isle_mat=shaded('res://maps/photoreal/Isle.gdshader',{'sun_way':Basis.from_euler(sun.rotation).z})
	var m:=_isle_mat
	for i in ISLES.size():
		var q:Array=ISLES[i]
		var mesh:=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,keep('isle_%d'%i,func()->Array: return Offshore.island(q[2],q[3],q[5],q[7],q[6])))
		var o:MeshInstance3D=draw_mesh(sea_root,mesh,Vector3(q[0],0,q[1]),m)
		o.rotation.y=q[4]
		_isles.append(o)
		o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Three more charter boats working the same reef: the same yard's hulls in
## their owners' colours, each a little larger or smaller.
const FLEET:=[[Vector3(-46,-.05,-62),.62,.92,'93332b','a4a8a2'],[Vector3(70,-.06,-140),-1.1,1.08,'2c6a52','b9bab3'],[Vector3(140,-.05,60),2.4,.84,'ad7a2a','b4b8b8']]
func _fleet()->void:
	var parts:Dictionary=keep('fleet',func()->Dictionary: return CharterBoat.shape(false))
	for q in FLEET:
		var root:=Node3D.new()
		sea_root.add_child(root)
		root.position=q[0]
		root.rotation.y=q[1]
		var inner:=Node3D.new()
		inner.scale=Vector3.ONE*q[2]
		root.add_child(inner)
		var hull_skin:ShaderMaterial=_finishes.hull.duplicate()
		hull_skin.set_shader_parameter('band_paint',Color(q[3]))
		hull_skin.set_shader_parameter('paint',Color(q[4]))
		# They ride the swell: their antifouling stands higher, to stay awash.
		hull_skin.set_shader_parameter('load_line',.42)
		var trim:ShaderMaterial=_finishes.trim.duplicate()
		trim.set_shader_parameter('paint',Color(q[3]))
		_boat_skins.append(hull_skin)
		_boat_skins.append(trim)
		CharterBoat.hang(inner,parts,_finishes,{'hull':hull_skin,'trim':trim})
		for rail: Array in CharterBoat.rim(CharterBoat.WALL*.5,26):
			if rail[2]>.965: continue
			var pulpit:Vector3=rail[0]+Vector3.UP*CharterBoat.RAIL
			bird_perch(Vector3(0,pulpit.y+.099,CharterBoat.BOW-.16),'bow',inner)
			break
		_fenders(inner,[-2.2,1.4,4.9])
		_lamp_light(inner,Vector3(0,4.2,2.7),9.0,26.0)
		float_on_water(root,1.0)

## The reef head breaking the surface off the bow: one mass of bedded rock,
## bleached above and black with weed where the swell washes, with a small
## unmanned light on its shoulder.
var _skirt:=PackedFloat32Array()
func _reef_head()->void:
	var arrays:Array=keep('reef',func()->Array: return Offshore.reef(7021))
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var grain:=Fidelity.scan('seaside_rock')
	var joints:=Fidelity.scan('dark_rock')
	draw_mesh(sea_root,mesh,ISLET,shaded('res://maps/photoreal/ReefRock.gdshader',{'grain_colour':grain.albedo,'grain_relief':grain.normal,
		'joint_colour':joints.albedo,'joint_relief':joints.normal,'lichen_colour':Fidelity.scan('mossy_rock').albedo,
		'beds':Offshore.DIP,'swell':float(look.get('air',{}).get('swell',.3)),'mirror_level':0.0}))
	later(func(): bird_perch(BirdHabitat.top(mesh,Transform3D(Basis(),ISLET)),'rock',sea_root))
	_skirt=Offshore.foot(arrays[Mesh.ARRAY_VERTEX])
	# It breaks where the swell comes from.
	var weather_side:=int(fposmod(atan2(-wind_dir.y,-wind_dir.x)/TAU,1.0)*48.0)
	var spray:=RockKit.spray(ISLET+Vector3(-wind_dir.x,0,-wind_dir.y)*(_skirt[weather_side]-.3)+Vector3(0,.1,0),1.15,Callable(self,'later'))
	sea_root.add_child(spray)
	_reef_light(ISLET+REEF_BASE_AT)

func _reef_light(at:Vector3)->void:
	var tool:=CharterBoat.new()
	var white:='white'
	# One round cast-concrete base under the tower, only 25 % wider than the
	# tower body (radius 1.275 against 1.02): no plinth, no plinth lifts and no
	# part flaring out over the rock. It runs 2 m down into the rock, its bottom
	# face buried below the lowest point measured round the base, and its top is
	# the tower's foot so its exposed height stays 0.45-1.19 m all the way round.
	var base_bottom:=REEF_BASE_BOTTOM-REEF_BASE_AT.y
	tool.turned('footing',Vector3.ZERO,[Vector2(0.0,base_bottom),Vector2(REEF_BASE_R,base_bottom),Vector2(REEF_BASE_R,-.045),Vector2(REEF_BASE_R-.035,0.0),Vector2(0.0,0.0)],48)
	tool.turned(white,Vector3.ZERO,[Vector2(REEF_TOWER_R,0),Vector2(.96,.10),Vector2(.80,3.2),Vector2(.70,5.1),Vector2(.74,5.2),Vector2(1.04,5.36),Vector2(1.08,5.42),Vector2(1.08,5.56),Vector2(1.03,5.60),Vector2(0,5.60)],32)
	tool.turned(white,Vector3(0,5.6,0),[Vector2(.42,0),Vector2(.42,.42),Vector2(.38,.47),Vector2(0,.47)],24)
	tool.turned('bulb',Vector3(0,6.07,0),[Vector2(.20,0),Vector2(.24,.06),Vector2(.24,.40),Vector2(.17,.50),Vector2(0,.53)],20)
	tool.turned('plastic',Vector3(0,6.6,0),[Vector2(.26,0),Vector2(.26,.03),Vector2(.10,.10),Vector2(.02,.16),Vector2(.018,.7),Vector2(0,.7)],18)
	for k in 10:
		var way:=Vector3(cos(k*TAU/10.0),0,sin(k*TAU/10.0))*1.0
		tool.rod('steel',[way+Vector3.UP*5.58,way+Vector3.UP*6.5],.020,6)
	for y in [6.05,6.5]:
		var ring:=[]
		for k in 26: ring.append(Vector3(cos(k*TAU/24.0),y,sin(k*TAU/24.0)))
		tool.rod('steel',ring,.020,6)
	# The doorway sits 25 cm back inside a projecting frame, with a stone
	# threshold and a step below it, so the door is set into the tower wall and
	# not stuck on it. The panel that charges the lamp stands above.
	var door_yaw:=.72
	var door_basis:=Basis(Vector3.UP,door_yaw)
	var out_n:=Vector3(sin(door_yaw),0,cos(door_yaw))
	var along_t:=Vector3(cos(door_yaw),0,-sin(door_yaw))
	var door_y:=1.03
	var face_r:=.93
	var frame_front:=1.23
	var frame_r:=frame_front - .17
	# Jambs and lintel: the deep reveal around the leaf, its face at frame_front.
	for side in [-1.0,1.0]:
		tool.box('grey',out_n*frame_r+along_t*(.36*side)+Vector3(0,1.08,0),Vector3(.12,1.74,.34),.012,door_basis)
	tool.box('grey',out_n*frame_r+Vector3(0,1.94,0),Vector3(.86,.13,.34),.012,door_basis)
	# Threshold slab and a lower step down to the base, both within the base's
	# radius so nothing protrudes beyond the concrete on the rock side.
	tool.box('grey',out_n*(frame_front-.15)+Vector3(0,.165,0),Vector3(.84,.11,.34),.012,door_basis)
	tool.box('grey',out_n*(frame_front-.24)+Vector3(0,.055,0),Vector3(.98,.11,.46),.012,door_basis)
	# The leaf itself, set back inside the frame (front face face_r, well behind it).
	tool.box('door',out_n*(face_r-.02)+Vector3(0,door_y,0),Vector3(.58,1.62,.04),.020,door_basis)
	tool.box('grey',out_n*(face_r+.006)+Vector3(0,.58,0),Vector3(.40,.36,.014),.010,door_basis)
	tool.box('glass',out_n*(face_r+.006)+Vector3(0,1.34,0),Vector3(.32,.40,.014),.010,door_basis)
	tool.box('brass',out_n*(face_r+.018)+along_t*.20+Vector3(0,.99,0),Vector3(.035,.05,.035),.008,door_basis)
	tool.box('plastic',Vector3(0,6.15,1.12),Vector3(.9,.62,.04),.01,Basis(Vector3.RIGHT,-.7))
	var parts:={}
	for name in tool.tools: parts[name]=CharterBoat.Mesher.finish(tool.tools[name]).surface_get_arrays(0)
	var root:=Node3D.new()
	root.position=at
	sea_root.add_child(root)
	var grey:ShaderMaterial=_finishes.white.duplicate()
	grey.set_shader_parameter('paint',Color('8d8a80'))
	grey.set_shader_parameter('floor_y',-1.0)
	grey.set_shader_parameter('edges',Vector2(-.4,.6))
	grey.set_shader_parameter('night_keep',1.0)
	var chalk:ShaderMaterial=_finishes.white.duplicate()
	chalk.set_shader_parameter('floor_y',0.0)
	chalk.set_shader_parameter('edges',Vector2(2.7,5.2))
	chalk.set_shader_parameter('rust',.9)
	chalk.set_shader_parameter('night_keep',1.0)
	var footing:ShaderMaterial=grey.duplicate()
	footing.set_shader_parameter('paint',Color('8a877c'))
	footing.set_shader_parameter('gloss',.58)
	footing.set_shader_parameter('floor_y',REEF_BASE_BOTTOM-REEF_BASE_AT.y)
	footing.set_shader_parameter('dirt',.8)
	footing.set_shader_parameter('runs',.3)
	footing.set_shader_parameter('rust',.18)
	footing.set_shader_parameter('wear',.85)
	footing.set_shader_parameter('drips',0.0)
	var door_paint:ShaderMaterial=_finishes.white.duplicate()
	door_paint.set_shader_parameter('paint',Color('62757c'))
	door_paint.set_shader_parameter('floor_y',0.0)
	door_paint.set_shader_parameter('edges',Vector2(1.3,2.0))
	door_paint.set_shader_parameter('night_keep',1.0)
	CharterBoat.hang(root,parts,_finishes,{'grey':grey,white:chalk,'door':door_paint,'footing':footing})
	# The lantern's own light: the existing lamp shines out at night.
	var lantern:=OmniLight3D.new()
	lantern.position=Vector3(0,6.05,0)
	lantern.light_color=Color('ffd391')
	lantern.omni_range=72.0
	lantern.omni_attenuation=1.0
	lantern.light_size=.8
	lantern.visible=false
	lantern.set_meta('full',38.0)
	root.add_child(lantern)
	_lights.append(lantern)

## A west cardinal buoy on the reef's edge: yellow, black, yellow, two cones
## point to point, a lantern and its panels, weed at the waterline.
const WEST_MARK:=Vector3(28,0,-38)
func _west_mark()->void:
	var tool:=CharterBoat.new()
	tool.turned('yellow',Vector3.ZERO,[Vector2(0,-1.1),Vector2(.7,-1.1),Vector2(1.10,-.55),Vector2(1.16,-.45),Vector2(1.16,.42),Vector2(1.10,.50),Vector2(.62,.66),Vector2(.56,.70),Vector2(0,.70)],40)
	tool.turned('rubber',Vector3.ZERO,[Vector2(1.16,.10),Vector2(1.23,.12),Vector2(1.24,.24),Vector2(1.16,.27)],40)
	tool.turned('yellow',Vector3(0,.7,0),[Vector2(.44,0),Vector2(.42,.75),Vector2(0,.75)],28)
	tool.turned('plastic',Vector3(0,1.45,0),[Vector2(.425,0),Vector2(.40,.80),Vector2(0,.80)],28)
	tool.turned('yellow',Vector3(0,2.25,0),[Vector2(.405,0),Vector2(.38,.62),Vector2(.44,.66),Vector2(.44,.70),Vector2(0,.70)],28)
	for k in 4:
		var turn:=Basis(Vector3.UP,k*PI*.5+.4)
		tool.box('plastic',turn*Vector3(0,2.62,.47),Vector3(.44,.50,.03),.006,turn*Basis(Vector3.RIGHT,-.22))
		tool.rod('steel',Array(CharterBoat.bent([turn*Vector3(.86,.52,0),turn*Vector3(.86,.80,0),turn*Vector3(.72,.90,0),turn*Vector3(.46,.92,0)],.06)),.026,10)
		tool.rod('steel',[turn*Vector3(.38,2.94,0),turn*Vector3(.33,3.52,0),turn*Vector3(.24,3.66,0),turn*Vector3(.05,3.72,0)],.024,10)
		tool.box('steel',turn*Vector3(.38,2.955,0),Vector3(.09,.014,.07),.003,turn)
	var ring:=[]
	for k in 34: ring.append(Vector3(cos(k*TAU/32.0)*.345,3.38,sin(k*TAU/32.0)*.345))
	tool.rod('steel',ring,.016,8)
	tool.turned('plastic',Vector3(0,2.95,0),[Vector2(.10,0),Vector2(.10,.10),Vector2(.085,.12),Vector2(0,.12)],20)
	tool.turned('bulb',Vector3(0,3.07,0),[Vector2(.085,0),Vector2(.09,.16),Vector2(.05,.21),Vector2(0,.215)],20)
	# The topmark: a stout pole footed on the cage, each cone stayed to it.
	tool.turned('steel',Vector3(0,3.69,0),[Vector2(0,0),Vector2(.105,0),Vector2(.105,.016),Vector2(.052,.026),Vector2(.044,.075),Vector2(.036,.085),Vector2(.036,1.24),Vector2(.020,1.255),Vector2(0,1.26)],18)
	tool.turned('plastic',Vector3(0,3.86,0),[Vector2(0,0),Vector2(.285,.004),Vector2(.292,.012),Vector2(.288,.030),Vector2(.060,.455),Vector2(.052,.470),Vector2(0,.472)],34)
	tool.turned('plastic',Vector3(0,4.39,0),[Vector2(0,0),Vector2(.052,.002),Vector2(.060,.017),Vector2(.288,.442),Vector2(.292,.460),Vector2(.285,.468),Vector2(0,.472)],34)
	for k in 3:
		var way:=Vector3(cos(k*TAU/3.0),0,sin(k*TAU/3.0))
		tool.rod('steel',[Vector3(0,3.78,0)+way*.040,Vector3(0,3.864,0)+way*.20],.009,6)
	var parts:={}
	for name in tool.tools: parts[name]=CharterBoat.Mesher.finish(tool.tools[name]).surface_get_arrays(0)
	var root:=Node3D.new()
	sea_root.add_child(root)
	root.position=WEST_MARK-Vector3(0,.08,0)
	var yellow:ShaderMaterial=_finishes.hull.duplicate()
	for pair in [['paint',Color('c79a1c')],['band_paint',Color('c79a1c')],['bottom_paint',Color('3a3320')],['drain_every',50.0],['drain_at',90.0],['load_line',.16],['drips',2.0],['edges',Vector2(-.45,1.98)],['rust',.85],['floor_y',.9],['gloss',.5]]: yellow.set_shader_parameter(pair[0],pair[1])
	CharterBoat.hang(root,parts,_finishes,{'yellow':yellow})
	float_on_water(root,1.0)

## The charter boat: the shared Korean fishing boat at a larger scale, with a
## walkable deck, bulwarks all round and a cabin the angler cannot walk into.
func charter_boat():
	# The boat is modelled in Blender (tools/blender/charter_boat.py): a lofted
	# hull with a hard chine, bevelled wheelhouse, swept rails and strake.
	# Its materials are replaced here with weathered ones.
	if scanned: _own_boat()
	else:
		var boat_root:Node3D=load('res://assets/models/charter_boat.glb').instantiate()
		_boat_visual.add_child(boat_root)
		_weather(boat_root)
	# The upper helm stands on the wheelhouse roof and turns and leans with her.
	_upper_helm=UpperHelm.build(_boat_visual,UpperHelm.ROOT_DEFAULT,DECK,Callable(self,'later'))
	# The engine's own loop at her stern: the helm's revs set its note.
	_engine=emitter('res://maps/audio/engine.ogg',Vector3(0,1.0,5.4),6.0,-80.0,60.0,_boat_visual)
	# The angler walks on the deck and is kept aboard by the bulwarks. Deck
	# and bulwark collision turn with the boat (the body below the visual).
	# Deck and bulwark collision follow the hull's taper toward the bow, in
	# short lengths, so the angler can neither walk off the narrow foredeck
	# nor stand outside the hull.
	var n:=16
	for i in n:
		var t0:=float(i)/n
		var t1:=float(i+1)/n
		var za:=lerpf(HULL_STERN,HULL_BOW,t0)
		var zb:=lerpf(HULL_STERN,HULL_BOW,t1)
		var half:=minf(_beam(t0),_beam(t1))-.12
		if half<.3: break
		solid(Vector3(0,DECK-.15,(za+zb)*.5),Vector3(half*2.0,.3,absf(zb-za)+.02),&"",_boat_body)
		for side in [-1.0,1.0]:
			var wall:=Basis(Vector3.UP,atan2(side*(_beam(t1)-_beam(t0)),zb-za))
			solid_at(Transform3D(wall,Vector3(side*(half+.06),DECK+.7,(za+zb)*.5)),Vector3(.12,1.4,absf(zb-za)+.05),_boat_body)
		if i==n-1 or minf(_beam(float(i+2)/n),_beam(t1))-.12<.3:
			solid(Vector3(0,DECK+.7,zb),Vector3(half*2.0+.2,1.4,.12),&"",_boat_body)
	solid(Vector3(0,DECK+.7,STERN_Z+.06),Vector3(HALF_BEAM*2.0+.2,1.4,.12),&"",_boat_body)
	# The cabin blocks the middle of the deck; narrower than the beam by more
	# than a person each side, so the angler can walk past it to the bow. Its
	# flat top is the upper helm's platform floor (UpperHelm's non-slip platform).
	solid(Vector3(0,DECK+(HELM_FLOOR.y-DECK)*.5,2.59),Vector3(2.85,HELM_FLOOR.y-DECK,3.97),&"",_boat_body)
	if scanned: return
	var c:=Vector3(0,DECK,2.7)
	for x in [-.35,.35]:
		var lamp:=SphereMesh.new()
		lamp.radius=.08
		lamp.height=.16
		draw_mesh(_boat_visual,lamp,c+Vector3(x,4.2,.9),glow('fff3d6',.5))
	var flag_o=flag(c+Vector3(0,4.6,.9),0.0,Vector2(.8,.5),Color('d8262c'),Color('f2d23a'),4.0)
	_to_visual(flag_o)
	for side in [-1.0,1.0]:
		var parent:=_boat_visual
		var anchor:=Props.label_anchor(parent)
		var at:=c+Vector3(side*1.48,1.05,0)
		var yaw:float=PI*.5*side
		later(func():
			var name_plate:=Label3D.new()
			name_plate.font=preload('res://maps/PlaceFont.gd').font()
			name_plate.text='푸른여호'
			name_plate.font_size=64
			name_plate.pixel_size=.006
			name_plate.modulate=Color('1f4f93')
			name_plate.outline_size=0
			name_plate.double_sided=false
			name_plate.position=at
			name_plate.rotation.y=yaw
			Props.attach_label(parent,name_plate,anchor)
		)
	# A rod holder rail along the stern, as on charter boats.
	var holder=CylinderMesh.new()
	holder.top_radius=.035
	holder.bottom_radius=.035
	holder.height=.42
	var holders=[]
	for i in 6:
		holders.append(Transform3D(Basis(Vector3.RIGHT,.5),Vector3(-1.8+i*.72,DECK+.95,STERN_Z-.05)))
	batch(holder,holders,paint('c9ccd0',.3,.7),_boat_visual)

const CharterBoat:=preload('res://maps/photoreal/CharterBoat.gd')
var _finishes:={}
var _boat_skins:Array[ShaderMaterial]=[]
func _track_skins(mats:Dictionary)->void:
	for m in mats.values():
		if m is ShaderMaterial and (m as ShaderMaterial).shader!=null and (m as ShaderMaterial).shader.resource_path=='res://maps/photoreal/BoatSkin.gdshader':
			if not _boat_skins.has(m): _boat_skins.append(m)
## Photoreal tier: the boat under the angler (maps/photoreal/CharterBoat.gd).
func _own_boat()->void:
	var own:=Node3D.new()
	own.name='CharterBoat'
	_boat_visual.add_child(own)
	_finishes=CharterBoat.finishes(self)
	_track_skins(_finishes)
	CharterBoat.hang(own,keep('own_boat',func()->Dictionary: return CharterBoat.shape(true)),_finishes)
	_fenders(own,[-2.6,.3,3.2,5.9])
	# The side fills sit at the existing roof lamp bars (no loose glowing orb).
	for side in [-1.0,1.0]: _lamp_light(own,Vector3(1.70*side,3.50,2.70),1.6,20.0,0.0)
	# The aft deck lamp under the roof eave throws a broad soft pool down the
	# stern deck, rail and the inside of the bulwark, not only the capping. Its
	# light is spread by low attenuation and a soft edge, with no floating orb.
	_lamp_light(own,Vector3(0,3.18,5.90),3.2,11.0,0.0,0.90)
	# The two flood lamps on the after wall fill the inner stern bulwark.
	for fx in [-.62, 1.02]:
		_lamp_light(own,Vector3(fx,3.02,4.78),0.95,8.0,0.0,1.22)
	_stern_lamp(own)
	_names(own,'푸른여호','여 수')
	var rod:=_tackle()
	var at:Array=CharterBoat.holders()
	for k in [4,6,7]:
		var h:Transform3D=at[k]
		for part in rod:
			var o:=MeshInstance3D.new()
			o.mesh=part[0]
			o.material_override=part[1]
			o.layers=2
			o.transform=Transform3D(Basis(h.basis.x,h.basis.z,-h.basis.y),h.origin-h.basis.y*.19)
			own.add_child(o)
	# Scanned things put down where there is room for them.
	for q in [['plastic_crate_01',Vector3(-1.62,DECK,5.30),.42,PI*.5+.06],['metal_toolbox',Vector3(1.17,DECK,4.86),.42,-.12]]:
		var o:Node3D=scenery(q[0],q[1],q[2],q[3],40)
		o.position=q[1]
		_out_of_mirror(o)
		_to_visual(o)
	# Between the window and the door, clear of both.
	_hang_up(own,'lifebuoy',Transform3D(Basis.IDENTITY,Vector3(-.25,DECK+1.73,4.655)),.66)
	_hang_up(own,'life_jacket',Transform3D(Basis(Vector3.UP,.10)*Basis(Vector3.RIGHT,.08),Vector3(1.24,DECK+.86,4.73)),.62)

## A scan hung by its middle, `span` metres high.
func _hang_up(parent:Node3D,id:String,at:Transform3D,span:float)->Node3D:
	var root:Node3D=load('res://assets/models/'+id+'.glb').instantiate()
	var box:=AABB()
	for mesh in root.find_children('*','MeshInstance3D',true,false):
		box=box.merge(within(mesh,root)*mesh.get_aabb()) if box.has_volume() else within(mesh,root)*mesh.get_aabb()
	var k:=span/box.size[box.size.max_axis_index()]
	parent.add_child(root)
	root.transform=at*Transform3D(Basis.from_scale(Vector3.ONE*k),-box.get_center()*k)
	_out_of_mirror(root)
	return root
func _out_of_mirror(node:Node)->void:
	for mesh in node.find_children('*','MeshInstance3D',true,false): mesh.layers=2

## Old tyres hung over the side to take the quay, each on its own short rope.
func _fenders(parent:Node3D,zs:Array)->void:
	var scene:Node=load('res://assets/models/old_tyre.glb').instantiate()
	var tyre:MeshInstance3D=scene.find_children('*','MeshInstance3D',true,false)[0]
	var ropes:=SurfaceTool.new()
	ropes.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in zs.size()*2:
		var side:float=-1.0 if i%2==0 else 1.0
		var z:float=zs[i/2]+.13*sin(i*2.3)
		var t:=CharterBoat.along(z)
		var drop:=.62+.05*sin(i*1.7)
		var on:=CharterBoat.side(t,CharterBoat.girth(t,drop))
		var up:=CharterBoat.side(t,CharterBoat.girth(t,.05))
		var o:=MeshInstance3D.new()
		o.mesh=tyre.mesh
		o.material_override=tyre.get_active_material(0)
		o.transform=Transform3D(Basis(Vector3.BACK,side*.05)*Basis(Vector3.UP,PI*.5*side+.05*sin(i*3.1))*Basis(Vector3.BACK,i*1.3).scaled(Vector3.ONE*(.96+.05*sin(i*4.7))),Vector3((on.x+.085)*side,on.y,on.z))
		parent.add_child(o)
		# One short rope per tyre on the far side only: up from the tyre to the
		# underside of the capping, where it is made fast out of sight. Nothing
		# is coiled round the rail or left hanging on deck.
		var tied:=[Vector3((on.x+.10)*side,on.y+.175,z),Vector3((on.x+.19)*side,on.y+.19,z),
			Vector3((on.x+.17)*side,on.y+.30,z),Vector3((up.x+.055)*side,up.y+.02,z),
			Vector3((up.x+.038)*side,up.y+.09,z)]
		CharterBoat.Mesher.rod(ropes,CharterBoat.bent(tied,.03),.0085,8)
	CharterBoat.hang(parent,{'fender_ropes':CharterBoat.Mesher.finish(ropes).surface_get_arrays(0)},{'fender_ropes':_finishes.rope})
	scene.free()

## Her name on both bows and, with her port, across the stern.
func _names(parent:Node3D,called:String,port:String,ink:=Color('1c3f6e'))->void:
	# Each letter lies on the flare where it is painted.
	for side in [-1.0,1.0]:
		for i in called.length():
			var t:float=.775+side*(i-(called.length()-1)*.5)*.0245
			var v:=CharterBoat.girth(t,.74)
			var p:=CharterBoat.side(t,v)
			var fore:=CharterBoat.side(t+.01,v)-CharterBoat.side(t-.01,v)
			var up:=CharterBoat.side(t,v-.03)-CharterBoat.side(t,v+.03)
			p.x*=side
			fore.x*=side
			up.x*=side
			var out:=fore.cross(up).normalized()
			if out.x*side<0.0: out=-out
			up=(up-out*up.dot(out)).normalized()
			_letters(parent,called[i],Transform3D(Basis(up.cross(out),up,out),p+out*.010),.0048,ink)
	_letters(parent,called,Transform3D(Basis.IDENTITY,Vector3(0,CharterBoat.DECK+.02,CharterBoat.STERN+.006)),.0050,ink)
	_letters(parent,port,Transform3D(Basis.IDENTITY,Vector3(0,CharterBoat.DECK-.30,CharterBoat.STERN+.006)),.0032,ink)
func _letters(parent:Node3D,text:String,at:Transform3D,size:float,ink:Color)->void:
	var anchor:=Props.label_anchor(parent)
	later(func():
		var o:=Label3D.new()
		o.font=preload('res://maps/PlaceFont.gd').font()
		o.text=text
		o.font_size=72
		o.pixel_size=size
		o.modulate=ink
		o.outline_modulate=Color(ink,.9)
		o.outline_size=5
		o.shaded=true
		o.double_sided=false
		o.alpha_cut=Label3D.ALPHA_CUT_OPAQUE_PREPASS
		o.transform=at
		o.layers=2
		Props.attach_label(parent,o,anchor)
	)

## A rod with its reel, as few meshes as it has finishes: [mesh, material].
## Along -z from the butt at the origin.
## Made once: no two visits' differ, and to read its parts back from the
## renderer and join them took a third of the way here.
static var _rigged:=[]

func _tackle()->Array:
	if not _rigged.is_empty(): return _rigged
	var rod:Node3D=load('res://assets/FishingRod.gd').build()
	var reel=load('res://assets/SpinningReel.gd').new()
	rod.add_child(reel)
	reel.build()
	var butt:=-INF
	for mesh in rod.find_children('*','MeshInstance3D',true,false): butt=maxf(butt,(within(mesh,rod)*mesh.get_aabb()).end.z)
	var by:={}
	for mesh:MeshInstance3D in rod.find_children('*','MeshInstance3D',true,false):
		if mesh.mesh==null: continue
		for i in mesh.mesh.get_surface_count():
			var m:=mesh.get_active_material(i)
			if not by.has(m):
				by[m]=SurfaceTool.new()
				by[m].begin(Mesh.PRIMITIVE_TRIANGLES)
			by[m].append_from(mesh.mesh,i,Transform3D(Basis(),Vector3(0,0,-butt))*within(mesh,rod))
	var out:=[]
	for m in by: out.append([by[m].commit(),m])
	rod.free()
	_rigged=out
	return out

## The hull's span along z and its half-breadth at a station t (0 stern ..
## 1 bow), as in tools/blender/charter_boat.py.
const HULL_STERN:=STERN_Z+.25
const HULL_BOW:=BOW_Z-1.3
static func _beam(t:float)->float:
	var s:=smoothstep(.55,1.0,t)
	return (HALF_BEAM+.15)*(1.0-pow(s,1.6))*(1.0-.04*(1.0-t))

## Weathered materials by the Blender material names: chalky gelcoat with rust
## drips and scratches, slimy antifouling, worn non-slip deck, brushed steel.
func _weather(root:Node):
	var tex:=func(n:String)->Texture2D: return load('res://assets/materials/'+n+'.webp')
	var tri:=func(m:StandardMaterial3D,scale:float):
		m.uv1_triplanar=true
		m.uv1_world_triplanar=true
		m.uv1_scale=Vector3.ONE*scale
	var made:={}
	var gel:=func(tint:Color)->StandardMaterial3D:
		var m:=StandardMaterial3D.new()
		m.albedo_color=tint
		m.albedo_texture=tex.call('boat_gelcoat_diff')
		m.roughness_texture=tex.call('boat_gelcoat_rough')
		m.roughness=1.0
		m.normal_enabled=true
		m.normal_texture=tex.call('boat_gelcoat_nor')
		m.normal_scale=.5
		tri.call(m,.35)
		return m
	made['gelcoat']=gel.call(Color.WHITE)
	made['trim']=gel.call(Color('e2e1dc'))
	made['boot']=gel.call(Color('2a5aa8'))
	made['roof']=gel.call(Color('3c6fb6'))
	var anti:=StandardMaterial3D.new()
	anti.albedo_texture=tex.call('boat_antifoul_diff')
	anti.roughness=.85
	tri.call(anti,.5)
	made['antifoul']=anti
	var deck:=StandardMaterial3D.new()
	deck.albedo_color=Color('b9bcb8')
	deck.albedo_texture=tex.call('concrete_floor_worn_001_diff')
	deck.normal_enabled=true
	deck.normal_texture=tex.call('concrete_floor_worn_001_nor')
	deck.roughness_texture=tex.call('concrete_floor_worn_001_rough')
	tri.call(deck,.8)
	made['deck']=deck
	var steel:=StandardMaterial3D.new()
	steel.albedo_color=Color('c8cbcd')
	steel.metallic=.9
	steel.roughness=.35
	steel.roughness_texture=tex.call('boat_gelcoat_rough')
	tri.call(steel,1.5)
	made['steel']=steel
	for node in root.find_children('*','MeshInstance3D',true,false):
		var mi:=node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src:=mi.mesh.surface_get_material(i)
			if src and made.has(src.resource_name):
				mi.set_surface_override_material(i,made[src.resource_name])

## Coolers, a bait tray and a life ring on the stern deck.
func deck_gear():
	solid(Vector3(-1.5,DECK+.23,6.4),Vector3(.7,.45,.45),&"",_boat_body)
	if scanned: return
	_to_visual(scenery('plastic_crate_01',Vector3(-1.5,DECK,5.2),.55,.4,40))
	_to_visual(scenery('lifebuoy',Vector3(HALF_BEAM-.1,DECK+.55,4.2),.7,PI*.5,40))
	_to_visual(scenery('metal_toolbox',Vector3(1.6,DECK,4.6),.5,.2,40))
	var cooler=BoxMesh.new()
	cooler.size=Vector3(.7,.45,.45)
	draw_mesh(_boat_visual,cooler,Vector3(-1.5,DECK+.23,6.4),paint('d94b3a',.5))
	var lid=BoxMesh.new()
	lid.size=Vector3(.72,.06,.47)
	draw_mesh(_boat_visual,lid,Vector3(-1.5,DECK+.48,6.4),paint('f2f0ea',.5))

## A second boat working the same reef a little way off, riding the swell.
func other_boat():
	if scanned:
		_fleet()
		return
	var b:=boat('fishing','b83a33')
	_to_sea(b)
	b.position=Vector3(-46,0,-62)
	b.rotation.y=.9
	float_on_water(b,1.0)
	var c:=boat('fishing','2f8a5e')
	_to_sea(c)
	c.position=Vector3(70,0,-140)
	c.rotation.y=-1.3
	float_on_water(c,1.0)
	var d:=boat('fishing','e0a82e')
	_to_sea(d)
	d.position=Vector3(140,0,60)
	d.rotation.y=2.4
	float_on_water(d,1.0)
	for boat_at in [b,c,d]:
		bird_perch(Vector3(0,.60,-3.4),'bow',boat_at)
		boat_at.add_child(RockKit.spray(Vector3(0,.3,-4.2),.9,Callable(self,'later')))

## Gulls about the boat and the reef head, the brown birds that tell of fish
## (boil), and now and then a lone fish breaking the surface.
func life():
	_to_sea(gull_cries(ISLET+Vector3(0,14,0),16.0,44.0,20.0,-5.0))
	_to_sea(gull_cries(Vector3(6,11,34),24.0,70.0,14.0,-6.0))
	if scanned:
		living=load('res://maps/photoreal/SeaSchools.gd').new()
		# One small school off her side deck: x, z, metres across, depth, how many.
		living.clouds=[[6.4,1.2,2.6,1.7,26]]
		living.setup(self)
		var birds=load('res://maps/photoreal/SeaBirds.gd')
		_birds=birds.new()
		_birds.setup(self,[[ISLET+Vector3(0,17,0),20.0,7],[Vector3(6,11,34),20.0,3]],birds.FLOCK)
		_boil=load('res://maps/photoreal/SeaBoil.gd').new()
		_boil.setup(self,_birds)
		fish_rises(scan_rise_spots(45,3.0,-5.0),RISES,.45,Color('51606a'))
		# The nearest of the others keeps her engine turning over.
		emitter('res://maps/audio/engine.ogg',Vector3(-46,1,-62),7.0,-16.0,160.0,sea_root)
		return
	_to_sea(flock(Vector3(0,14,16),14,5,1.0,Color('efeeea'),Color('2b2b2e'),5.0))
	_to_sea(flock(Vector3(30,10,-30),30,3,.8,Color('e4e6e8'),Color('333336'),6.0))
	drift('motes',Vector3(0,2.0,12),Vector3(14,1.5,14),30,{'blink':0.0,'color':Color('ffffff'),'size':.016,'wander':.9,'rise':.2,'strength':.35})
	fish_rises(scan_rise_spots(45,3.0,-5.0),RISES,.45,Color('51606a'))

## A lone fish seldom shows (s between two): what feeds here feeds in a school.
const RISES:=50.0
var _birds:Node3D
var _boil:Node3D
## What the sea is doing now (Boils.now); Lake says so as its clock runs. The
## birds and the water show it, and nothing else does.
func boil(sea:Dictionary)->void:
	if _boil==null: return
	_birds.watch(sea)
	_boil.watch(sea)

## Rods standing in the stern holders, a fish box and a coil of rope.
func rods():
	var rod:=CylinderMesh.new()
	rod.top_radius=.006
	rod.bottom_radius=.016
	rod.height=2.6
	var poses=[]
	for i in [0,2,5]:
		var x:float=-1.8+i*.72
		# Butt in the holder, leaning out over the stern like the holder.
		var lean:=Basis(Vector3.RIGHT,.5)
		var butt:=Vector3(x,DECK+.8,STERN_Z-.15)
		poses.append(Transform3D(lean,butt+lean*Vector3(0,1.3,0)))
	batch(rod,poses,paint('1d2226',.4),_boat_visual)

## White water round the hull where the swell slaps it, and spray off the
## bow in the bigger seas.
func wake():
	if scanned: return # The water draws its own (SeaWaterReal.gdshader).
	var ring:=RockKit.foam_ring(1.0,.45,48,3.0)
	var o=draw_mesh(_boat_visual,ring,Vector3(0,.06,0),shaded('res://maps/Foam.gdshader',{'length_m':30.0,'strength':.45}))
	o.scale=Vector3(HALF_BEAM+.4,1,(STERN_Z-BOW_Z)*.5+.4)
	o.position.z=(STERN_Z+BOW_Z)*.5
	o.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_boat_visual.add_child(RockKit.spray(Vector3(0,.4,BOW_Z-.8),1.2,Callable(self,'later')))
	rods()

## A rock islet on the reef's edge: black rock stacks, foam round its foot
## and a small white light on top.
func islet():
	if scanned:
		_reef_head()
		return
	var shapes:=[RockKit.rock(701,.32,.2),RockKit.rock(702,.38,.15),RockKit.rock(703,.28,.3)]
	var poses=[[],[],[]]
	var local:=RandomNumberGenerator.new()
	local.seed=7021
	for k in 18:
		var a:=local.randf()*TAU
		var r:=local.randf_range(0.0,11.0)
		var s:=local.randf_range(4.0,10.0)*(1.0-r/16.0)
		poses[k%3].append(Transform3D(Basis(Vector3.UP,local.randf()*TAU).scaled(Vector3(s,s*(.7+local.randf()*.6),s)),ISLET+Vector3(cos(a)*r,local.randf_range(-1.5,s*.15),sin(a)*r)))
	var m:=RockKit.stone_material(Color('2c2b2a'),.5,.3,.6)
	for k in 3:
		var rock:MultiMeshInstance3D=batch(shapes[k],poses[k],m,sea_root)
		later(func(): BirdHabitat.batch_tops(self,rock,'rock',2,sea_root))
	var foam=draw_mesh(sea_root,RockKit.foam_ring(12.0,3.5,48,1.0),ISLET+Vector3(0,.06,0),shaded('res://maps/Foam.gdshader',{'length_m':60.0}))
	foam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea_root.add_child(RockKit.spray(ISLET+Vector3(9,.6,6),3.0,Callable(self,'later')))
	var white=paint('f1efe9',.5)
	var tower:=lathe([Vector2(1.2,0),Vector2(1.0,1.0),Vector2(.85,6.0),Vector2(1.05,6.2),Vector2(1.05,6.5),Vector2(.6,6.6),Vector2(.6,7.5),Vector2(0,8.0)],16,white)
	draw_mesh(sea_root,tower,ISLET+Vector3(0,5.5,0),white)
	var lamp:=CylinderMesh.new()
	lamp.top_radius=.5
	lamp.bottom_radius=.5
	lamp.height=.8
	draw_mesh(sea_root,lamp,ISLET+Vector3(0,12.6,0),glow('ffe2a8',.8))
	_to_sea(flock(ISLET+Vector3(0,14,0),18,5,1.0,Color('efeeea'),Color('2b2b2e'),5.0))

## A yellow and black reef marker riding the swell.
func reef_buoy():
	if scanned:
		_west_mark()
		return
	var root:=Node3D.new()
	sea_root.add_child(root)
	root.position=Vector3(28,0,-38)
	var body:=lathe([Vector2(.9,-.5),Vector2(1.0,0),Vector2(.7,.6),Vector2(.25,1.2),Vector2(.25,3.2),Vector2(0,3.3)],12,null)
	draw_mesh(root,body,Vector3.ZERO,paint('e6c021',.5))
	var band:=CylinderMesh.new()
	band.top_radius=.27
	band.bottom_radius=.27
	band.height=.8
	draw_mesh(root,band,Vector3(0,2.2,0),paint('1c1c1e',.5))
	for k in 2:
		var cone:=CylinderMesh.new()
		cone.top_radius=0.0
		cone.bottom_radius=.35
		cone.height=.5
		var o=draw_mesh(root,cone,Vector3(0,3.6+k*.55,0),paint('1c1c1e',.5))
		o.rotation.x=0.0 if k==0 else PI
	float_on_water(root,1.0)
	var foam=draw_mesh(sea_root,RockKit.foam_ring(1.1,.8,24,2.0),Vector3(28,.06,-38),shaded('res://maps/Foam.gdshader',{'length_m':6.0,'strength':.7}))
	foam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
