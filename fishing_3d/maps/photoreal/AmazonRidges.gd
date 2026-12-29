extends RefCounted
## The Anavilhanas reach is a river between low, forested islands. A fitted
## satellite transect controls patches of canopy, not geology: DSM already
## includes the leaves, so roots sit on an independent low sediment shelf.
## The inner 264.5 m of game ground, the island and both casting banks stay.
const DIR:='res://assets/photoreal/amazon_blackwater/ridges/'
const SCANS:='res://assets/photoreal/'
const PANO:='kloofendal_48d_partly_cloudy_puresky_2k.hdr'
const SUN_HEIGHT:=47.88049
const TRUE_BEARING:=254.92143 # measured clockwise from the map's north (-Z).
const LIGHT_YAW:=-74.92143 # Godot directional Basis.z, not the compass bearing
const SKY_YAW:=-40.668136 # longitude 214.253294 minus true bearing
const INNER:=132.25
const OUTER:=360.0
const SEG:=230
const RINGS:=[132.25,135.0,139.0,146.0,155.0,166.0,180.0,197.0,217.0,242.0,269.0,301.0,332.0,360.0]
const TYPES:= ['leaning_bank','forked_canopy','emergent_fan','pinnate']
const NOMINAL:=[15.0,20.0,25.0,15.0]
const SEED:=731583
const SIDES:=12

class SkyCompass extends Node:
	var env:Environment
	var lamp:DirectionalLight3D
	var offset:float
	# Clear day uses the photographed disk. In other hours the same panorama
	# is sampled by WeatherSky in local space. Follow its outgoing yaw and
	# convert the inherited dusk glow from world to sky coordinates as well.
	func _process(_delta:float)->void:
		if env==null or env.sky==null or not is_instance_valid(lamp): return
		var turn:=lamp.rotation.y+offset
		if absf(angle_difference(env.sky_rotation.y,turn))>.00003: env.sky_rotation=Vector3(0,turn,0)
		var sky_mat:=env.sky.sky_material as ShaderMaterial
		if sky_mat==null or sky_mat.shader==null or sky_mat.shader.resource_path!='res://maps/photoreal/WeatherSky.gdshader': return
		var d:=lamp.basis.z
		var aim:=Basis(Vector3.UP,-turn)*Vector3(d.x,.10,d.z).normalized()
		var previous:Variant=sky_mat.get_shader_parameter('glow_to')
		if not previous is Vector3 or aim.distance_squared_to(previous)>.000001: sky_mat.set_shader_parameter('glow_to',aim)

static func day_angle()->Vector3:
	return Vector3(-SUN_HEIGHT,LIGHT_YAW,0.)

## Let MapBase's _photoreal_air run first, then install this map's own actual
## panorama before WeatherLook.setup caches it. No common files or sky IDs.
static func sky(world,env:Environment,air:Dictionary)->void:
	var photo:=load(DIR+PANO) as Texture2D
	if photo==null or env.sky==null: push_error('Rio Negro daylight HDRI missing');return
	var material:=PanoramaSkyMaterial.new();material.panorama=photo
	material.energy_multiplier=float(air.get('sky_energy',.91))
	env.sky.sky_material=material
	env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution=1.-clampf(float(air.get('bounce_share',.19)),0.,1.)
	env.ambient_light_color=Color(str(air.get('bounce','c0c8ad')))
	env.ambient_light_energy=float(air.get('bounce_energy',1.21))
	env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
	env.fog_light_color=Color('c0ced0');env.volumetric_fog_albedo=env.fog_light_color
	var degrees:float=float(air.get('hdri_yaw',SKY_YAW))
	var pair:Variant=air.get('hdri_sun',[SUN_HEIGHT,LIGHT_YAW])
	world.sun.rotation_degrees=Vector3(-float(pair[0]),float(pair[1]),0)
	world.sun.light_color=Color('fff1dc')
	env.sky_rotation=Vector3(0,deg_to_rad(degrees),0)
	var align:=world.get_node_or_null('RioNegroSkyCompass') as SkyCompass
	if align==null:
		align=SkyCompass.new();align.name='RioNegroSkyCompass';align.process_priority=1;world.add_child(align)
	align.env=env;align.lamp=world.sun;align.offset=deg_to_rad(degrees-float(pair[1]))

## This is a local override, not a shared WaterReal shader change. Do not take
## its brown transmission coefficient as a measured in-situ attenuation.
static func water_finish(node:MeshInstance3D)->void:
	if node==null: return
	var m:=node.material_override as ShaderMaterial
	if m==null or m.shader==null or m.shader.resource_path!='res://maps/photoreal/WaterReal.gdshader': return
	m.set_shader_parameter('absorb',Vector3(.18,.37,.68))
	m.set_shader_parameter('refraction',.043)
	m.set_shader_parameter('roughness',.073)
	m.set_shader_parameter('mirror_wobble',.018)
	# The calm-river branch advects its inclinations with the map's existing
	# westward flow and does not add white-water break, standing swell or grid.
	m.set_shader_parameter('lake',1.14)
	m.set_shader_parameter('silt',.14)
	m.set_shader_parameter('caustics',0.)
	m.set_shader_parameter('night_mirror',.92)

## Called after the map's scanned branch selects this path INSTEAD OF
## super.reflect_lake. Resizing after super would reallocate twice per frame.
## Same mirror transform as the pinned MapBase. Width is an opt-in of THIS map.
static func reflect(world,cam:Camera3D)->void:
	var viewport:Viewport=world.get_viewport()
	var size:=viewport.get_visible_rect().size
	var air:Dictionary=world.look.get('air',{})
	# As in MapBase: without the sun's shadows nobody looks at the picture.
	var width:=clampi(int(air.get('mirror_width',1280)),384,1920) if world.sun.shadow_enabled else 384
	var resolution:=Vector2i(width,maxi(144,roundi(float(width)*size.y/maxf(1.,size.x))))
	if world.reflection.size!=resolution: world.reflection.size=resolution
	world.mirror.fov=cam.fov
	var direction:=(-cam.global_basis.z).bounce(Vector3.UP)
	var point:=cam.global_position*Vector3(1,-1,1)
	world.mirror.look_at_from_position(point,point+direction,Vector3.UP)

static func _image()->Image:
	return load(DIR+'riparian_envelope.png') as Image

## z range [north bank, south bank]; outside the original map each bank
## continues from its actual position AND tangent, then opens into a gentle
## bend. No radius threshold ever joins the two banks.
static func banks(world,x:float)->Vector2:
	if absf(x)<=INNER: return Vector2(float(world.zf(x)),float(world.zb(x)))
	var sign_x:=signf(x);var x0:=sign_x*INNER;var dist:=absf(x)-INNER
	var rim:=Vector2(float(world.zf(x0)),float(world.zb(x0)))
	var slope:=(Vector2(float(world.zf(x0+sign_x*.2)),float(world.zb(x0+sign_x*.2)))-rim)*5.
	var fade:=smoothstep(0.,100.,dist)
	var bend:=(.048*dist+15.*sin(dist*.014))*sign_x
	var fan:=7.*sin(dist*.010+1.1)+.031*dist
	return rim+slope*(dist*exp(-dist/22.))+Vector2(bend-fan,bend+fan)*fade

static func _shore(world,x:float,z:float)->float:
	var b:=banks(world,x);return maxf(b.x-z,z-b.y)

static func sample(im:Image,x:float,z:float,b:Vector2)->Color:
	var north:=z<(b.x+b.y)*.5
	var dry:=maxf(0., b.x-z if north else z-b.y)
	var sx:=clampf((x/OUTER*.5+.5)*159.,0.,159.)
	var sy:=clampf(dry/316.*63.,0.,63.)+(0. if north else 64.)
	var x0:=floori(sx);var y0:=floori(sy);var y1:=mini(y0+1,63 if north else 127)
	return im.get_pixel(x0,y0).lerp(im.get_pixel(mini(159,x0+1),y0),sx-x0).lerp(
		im.get_pixel(x0,y1).lerp(im.get_pixel(mini(159,x0+1),y1),sx-x0),sy-y0)

## Never feeds the player's collision height. This slim alluvial shelf is not
## the DSM elevation. Water occupancy carves minor backswales; the DSM's G
## channel is reserved exclusively for margins of the forest CANOPY.
static func surface_height(world,im:Image,x:float,z:float)->float:
	var r:=maxf(absf(x),absf(z))
	if r<=INNER+.00002: return float(world.height(x,z))
	var b:=banks(world,x); var dry:=maxf(b.x-z,z-b.y)
	var h:float
	if dry<0.:
		h=-minf(6.5,.30-dry*.22)
	else:
		var site:=sample(im,x,z,b)
		var foot:=.11*minf(dry,5.)+1.10*smoothstep(4.,19.,dry)
		var lift:=smoothstep(16.,61.,dry)
		var alluvium:=1.40+.47*sin(x*.033+z*.017)+.27*cos(x*.013-z*.028)
		h=foot+lift*(alluvium-1.1*site.b)
	if r<187.:
		var p:=Vector2(x,z)*(INNER/r)
		h=lerpf(float(world.height(p.x,p.y)),h,smoothstep(INNER,187.,r))
	return h

static func _edge(side:int,t:float,r:float)->Vector2:
	match side:
		0: return Vector2(t,-1.)*r
		1: return Vector2(1.,t)*r
		2: return Vector2(-t,1.)*r
		_: return Vector2(-1.,-t)*r

## Watertight annulus with the original 230 segments per side at the inner
## seam. i follows the perimeter; ring order is top inner->outer, bottom
## outer->inner and back up. One manifold; no duplicate corner vertices.
static func _terrain(world,im:Image)->Dictionary:
	# Kept in the place's baked file: thousands of heights, the same every time.
	var arrays:Array=world.keep('negro_shelf',_terrain_arrays.bind(world,im))
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return {'mesh':mesh,'vertices':arrays[Mesh.ARRAY_VERTEX],'indices':arrays[Mesh.ARRAY_INDEX]}

static func _terrain_arrays(world,im:Image)->Array:
	var v:=PackedVector3Array();var n:=PackedVector3Array();var uv:=PackedVector2Array()
	var tangents:=PackedFloat32Array();var colors:=PackedColorArray();var ix:=PackedInt32Array()
	var radial:Array=RINGS.duplicate();radial.append(OUTER);radial.append(INNER)
	var stride:=4*SEG
	for j in radial.size():
		for side in 4:
			for i in SEG:
				var p:=_edge(side,float(i)*2./SEG-1.,float(radial[j]))
				var bottom:=j>=RINGS.size()
				var y:=(-16. if bottom else surface_height(world,im,p.x,p.y))
				var normal:=Vector3.DOWN
				if not bottom:
					normal=Vector3(surface_height(world,im,p.x-.56,p.y)-surface_height(world,im,p.x+.56,p.y),
						1.12,surface_height(world,im,p.x,p.y-.56)-surface_height(world,im,p.x,p.y+.56)).normalized()
				var tangent:=(Vector3.RIGHT-normal*normal.x).normalized()
				v.append(Vector3(p.x,y,p.y));n.append(normal);uv.append(p*.27)
				tangents.append_array(PackedFloat32Array([tangent.x,tangent.y,tangent.z,-1.]))
				colors.append(Color(1.,smoothstep(3.,10.,_shore(world,p.x,p.y)),1.,1.))
	for j in radial.size():
		var k:=(j+1)%radial.size()
		for i in stride:
			var h:=(i+1)%stride;var a:=j*stride+i;var b:=j*stride+h
			var c:=k*stride+i;var d:=k*stride+h
			ix.append_array(PackedInt32Array([a,c,b,b,c,d]))
	var arrays:=[];arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=v;arrays[Mesh.ARRAY_NORMAL]=n;arrays[Mesh.ARRAY_TANGENT]=tangents
	arrays[Mesh.ARRAY_TEX_UV]=uv;arrays[Mesh.ARRAY_COLOR]=colors;arrays[Mesh.ARRAY_INDEX]=ix
	return arrays

## Barycentric interpolation of the VISIBLE triangle (not just the smooth
## field) roots the trees on decimated outer rings, where it matters most.
static func _root_y(v:PackedVector3Array,p:Vector2)->float:
	var r:=maxf(absf(p.x),absf(p.y));var ring:=0
	while ring<RINGS.size()-2 and r>float(RINGS[ring+1]): ring+=1
	var side:int;var t:float
	if absf(p.y)>=absf(p.x):
		side=0 if p.y<=0. else 2;t=p.x/r if side==0 else -p.x/r
	else:
		side=1 if p.x>0. else 3;t=p.y/r if side==1 else -p.y/r
	var off:=side*SEG+clampi(floori((t+1.)*.5*SEG),0,SEG-1)
	var stride:=SEG*4;var next:=(off+1)%stride
	var a:=v[ring*stride+off];var b:=v[ring*stride+next]
	var c:=v[(ring+1)*stride+off];var d:=v[(ring+1)*stride+next]
	var ax:=Vector2(a.x,a.z);var ba:=Vector2(b.x,b.z)-ax;var ca:=Vector2(c.x,c.z)-ax
	var pp:=p-ax;var den:=ba.cross(ca)
	var u:=pp.cross(ca)/den;var w:=ba.cross(pp)/den
	if u+w<=1.:return a.y+(b.y-a.y)*u+(c.y-a.y)*w
	var dx:=Vector2(d.x,d.z);ba=Vector2(b.x,b.z)-dx;ca=Vector2(c.x,c.z)-dx
	pp=p-dx;den=ba.cross(ca)
	return d.y+(b.y-d.y)*pp.cross(ca)/den+(c.y-d.y)*ba.cross(pp)/den

static func _soil()->ShaderMaterial:
	var m:=ShaderMaterial.new();m.shader=load(DIR+'IgapoLevee.gdshader')
	for key in {'sand':'diff','sand_n':'nor','sand_arm':'arm'}:
		var s:String={'sand':'diff','sand_n':'nor','sand_arm':'arm'}[key]
		m.set_shader_parameter(key,load(SCANS+'sandy_gravel_'+s+'.webp'))
	for key in {'litter':'diff','litter_n':'nor','litter_arm':'arm'}:
		var s:String={'litter':'diff','litter_n':'nor','litter_arm':'arm'}[key]
		m.set_shader_parameter(key,load(SCANS+'forest_leaves_03_'+s+'.webp'))
	return m

static func _foliage(k:int)->ShaderMaterial:
	var m:=ShaderMaterial.new();m.shader=load(DIR+'IgapoCanopy.gdshader')
	var leaf:='fern' if k==3 else 'oak'
	for param in {'leaves':'_leaf_color','veins':'_leaf_normal'}:
		var s:String={'leaves':'_leaf_color','veins':'_leaf_normal'}[param]
		m.set_shader_parameter(param,load(SCANS+'nature/'+leaf+s+'.webp'))
	m.set_shader_parameter('bark',load(SCANS+'nature/oak_bark_color.webp'))
	m.set_shader_parameter('fissures',load(SCANS+'nature/oak_bark_normal.webp'))
	m.set_shader_parameter('shaded_leaf',Color(['334432','364d35','40563d','3a4d33'][k]))
	m.set_shader_parameter('lit_leaf',Color(['708348','638050','8b9662','799052'][k]))
	return m

static func stands(world,im:Image,top:PackedVector3Array)->Array:
	# A jittered sampling grid supplies candidates only. Fitted real cover and
	# local channels decide occupancy; an independent RNG never touches casts.
	var rng:=RandomNumberGenerator.new();rng.seed=SEED
	var rows:=[];var nearby:={}
	for iz in range(-23,24):
		for ix in range(-23,24):
			var p:=Vector2((float(ix)+rng.randf_range(-.46,.46))*15.2,(float(iz)+rng.randf_range(-.46,.46))*15.2)
			var r:=maxf(absf(p.x),absf(p.y))
			if r<INNER+2.5 or r>OUTER-9.: continue
			var b:=banks(world,p.x);var dry:=maxf(b.x-p.y,p.y-b.y)
			if dry<3.25: continue
			var site:=sample(im,p.x,p.y,b)
			var coherent:=.50+.25*sin(p.x*.066+p.y*.055)+.25*cos(.027*p.x-.035*p.y)
			var chance:=clampf(.16+.57*site.r+.19*coherent-.30*site.b,.035,.91)
			if rng.randf()>chance: continue
			# Crown spread and trunk spacing need not be the same.
			var cell:=Vector2i(floori(p.x/8.),floori(p.y/8.));var clear:=true
			for j in range(-1,2):
				for i in range(-1,2):
					for q:Vector2 in nearby.get(cell+Vector2i(i,j),[]):
						if p.distance_squared_to(q)<60.84:clear=false
			if not clear: continue
			var y:=_root_y(top,p)
			if y<.24: continue
			if not nearby.has(cell):nearby[cell]=[]
			nearby[cell].append(p)
			var pick:=rng.randf(); var k:int
			if dry<30.:k=0 if pick<.73 else (3 if pick<.84 else 1)
			elif site.g>.48 and pick<.22:k=2
			else:k=3 if pick>.948 else (0 if pick<.21 else 1)
			# A highly reflective bright sand bar does not become a tall green
			# mountain. Envelope G controls marginal tree height alone, blended
			# with the in-map forest scale and capped well below mountain relief.
			var h:=lerpf(9.8,14.8+site.g*15.,.53+.43*coherent)
			if k==2:h=minf(28.,h*1.24)
			elif k==3:h*=.80
			if pick<.09 and k!=2:h*=.72
			h*=rng.randf_range(.90,1.085)
			var w:=rng.randf_range(.83,1.13);var s:=h/float(NOMINAL[k])
			var pose:=Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(s*w,s,s*w)),Vector3(p.x,y-.12,p.y))
			var rich:bool=r<153. and (dry<50. or rng.randf()<.28)
			rows.append([k,rich,pose,h,site.r,site.g])
	return rows

static func _buckets(rows:Array)->Dictionary:
	var buckets:={}
	for row:Array in rows:
		var xf:Transform3D=row[2];var p:=xf.origin
		var sector:=wrapi(floori((atan2(p.x,-p.z)+PI+PI/SIDES)/(TAU/SIDES)),0,SIDES)
		var key:=Vector3i(row[0],int(row[1]),sector)
		if not buckets.has(key):buckets[key]=[]
		buckets[key].append(xf)
	return buckets

static func _anchor(poses:Array)->Vector3:
	var a:=Vector3.ZERO
	for p:Transform3D in poses:a+=p.origin
	a=(a/poses.size()).snapped(Vector3.ONE);a.y=0.
	return a

static func _local(p:Transform3D,anchor:Vector3)->Transform3D:
	p.origin-=anchor
	return p

static func _plant(group:Node3D,rows:Array,models:Node)->bool:
	var assets:={};var buckets:=_buckets(rows)
	for k in TYPES.size():
		var m:=_foliage(k)
		for rich:bool in [false,true]:
			var name_s:String=TYPES[k]+'_'+('bank' if rich else 'far')
			var inst:=models.find_child(name_s,true,false) as MeshInstance3D
			if inst==null or inst.mesh==null:return false
			# build() read the models afresh: their meshes are ours to dress.
			var mesh:=inst.mesh as ArrayMesh;mesh.surface_set_material(0,m)
			assets[Vector2i(k,int(rich))]=mesh
	for key:Vector3i in buckets:
		var poses:Array=buckets[key];var a:=_anchor(poses)
		var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=assets[Vector2i(key.x,key.y)];mm.instance_count=poses.size()
		var bounds:=AABB();var base: AABB=mm.mesh.get_aabb()
		for i in poses.size():
			var t:=_local(poses[i],a);mm.set_instance_transform(i,t)
			var box:=t*base
			bounds=box if i==0 else bounds.merge(box)
		mm.custom_aabb=bounds.grow(.03)
		var node:=MultiMeshInstance3D.new();node.position=a;node.multimesh=mm
		node.name='IgapoGrove_%d_%d_%d'%[key.x,key.y,key.z];node.layers=1
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;group.add_child(node)
	return true

## Called once by AmazonBlackwater in place of its two generic mountain arcs.
## Abort cleanly if a PCK did not contain the baked survey or one of the forms.
static func build(world:Node3D)->bool:
	if world.get_node_or_null('RioNegroFloodplain')!=null:return true
	var im:=_image();var lib:=ResourceLoader.load(DIR+'igapo_forms.glb','',ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if im==null or im.get_size()!=Vector2i(160,128) or lib==null:
		push_error('Missing Rio Negro forest source; restore LFS/import');return false
	var group:=Node3D.new();group.name='RioNegroFloodplain'
	var land:=_terrain(world,im);var top:PackedVector3Array=land.vertices
	var rows:Array=world.keep('negro_stands',stands.bind(world,im,top))
	var node:=MeshInstance3D.new();node.name='AlluvialShelf';node.mesh=land.mesh;node.material_override=_soil()
	node.layers=1;node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;group.add_child(node)
	var models:=lib.instantiate();var ok:=_plant(group,rows,models);models.free()
	if not ok:group.free();push_error('Missing Rio Negro tree mesh');return false
	world.add_child(group)
	return true
