extends RefCounted
## Low-water Rio Negro. Dedicated render meshes only. The logical ground and
## MapBase._soil are not replaced; gameplay RNG, foot/cast grid, boat and forest
## placements stay untouched. World vectors in the plan are (x,z), in metres.
const Patch=preload('res://maps/photoreal/GroundPatch.gd')
const NearBank=preload('res://assets/photoreal/amazon_blackwater/ground/NearBankBudget.gd')
const A:='res://assets/photoreal/amazon_blackwater/ground/'
const ROOT:='res://assets/photoreal/'
const SEED:=81160197
const PATCH_LAYER:=4
const KAPOK:=Vector2(-24.,44.)
const SAND:='amazon_blackwater/ground/sand'
const MUD:='amazon_blackwater/ground/mud'

static func _near(w,x:float,d:float) -> Vector2:
	return Vector2(x,float(w.zb(x))+d)
static func _far(w,x:float,d:float) -> Vector2:
	return Vector2(x,float(w.zf(x))-d)
static func _keep(w,p:Vector2,padding:float=0.) -> bool:
	if absf(p.x)>124.-padding or absf(p.y)>122.-padding or w.on_dock(p.x,p.y):return false
	if absf(p.x)<4.8+padding and p.y>8.-padding and p.y<31.+padding:return false
	if p.distance_to(Vector2(5.4,15.))<3.9+padding:return false
	return p.distance_to(Vector2(-46.,4.))>16.+padding
static func _pose(w,p:Vector2,b:Basis) -> Transform3D:
	return Transform3D(b,Vector3(p.x,w.drawn_height(p.x,p.y),p.y))
static func layout(w) -> Dictionary:
	var d:={'stone':[],'leaf':[],'sedge':[],'laje':[],'feet':[]}
	var r:=RandomNumberGenerator.new();r.seed=SEED
	for x:float in [-4.,-1.4,1.4,4.]:
		for z:float in [31.,34.5,38.]:d.feet.append(Vector2(x,z))
	# Hand-picked bank shelves, within the drawn ground and to the side of the
	# cast. Parts dip into tea-coloured water; no walk-on platform offshore.
	for s:Array in [[-37.7,true,-.08,1.05,0],[-33.4,true,.04,.63,2],
			[25.6,true,.14,.69,1],[29.6,true,-.12,1.05,3],[35.4,true,-.24,.71,2],
			[64.4,true,-.15,.89,2],[-66.8,true,.13,.76,1],
			[-54.2,false,.08,.98,0],[-13.4,false,-.12,.76,2],[29.2,false,.11,1.01,3]]:
		var p:=_near(w,s[0],s[2]) if s[1] else _far(w,s[0],s[2])
		if not _keep(w,p,2.):continue
		var base:=Basis(Vector3.UP,.20*sin(p.x*.37)+(.0 if s[1] else PI))
		base=base.scaled_local(Vector3(s[3],1.,s[3]*(.78+.07*int(s[4]))))
		d.laje.append([s[4],_pose(w,p,base)])
	# Chips and individually water-sorted quartz pebbles sit by the *sides* of
	# a shelf. The exposed sand tongue itself is not paved in little stones.
	for s:Array in d.laje:
		var t:Transform3D=s[1]
		var center:=Vector2(t.origin.x,t.origin.z)
		for i in r.randi_range(12,24):
			var angle:=r.randf_range(-PI,PI);var reach:=r.randf_range(.8,1.69)
			var p:=center+Vector2(cos(angle)*2.77*reach,sin(angle)*.85*reach)+Vector2(r.randfn(0.,.15),0.)
			if not _keep(w,p,.15) or (p.y>0. and absf(p.x)<16.):continue
			var h:=float(w.drawn_height(p.x,p.y))
			if h<-.75 or h>.64:continue
			var length_:=r.randf_range(.026,.144)*(.65 if p.distance_to(center)>3. else 1.)
			var b:=Basis(Vector3.UP,r.randf()*TAU).scaled_local(Vector3(length_,length_*r.randf_range(.68,1.07),length_*r.randf_range(.70,1.07)))
			d.stone.append([r.randi_range(0,3),_pose(w,p,b)])
	# Broken flood wrack. For each back-eddy loosely follow the existing bank,
	# then rotate individual leaves about the deposited direction. No unbroken
	# painted stripe and no floating autumn-red maple or oak silhouettes.
	for side in [true,false]:
		for c in (21 if side else 11):
			var x0:=r.randf_range(-69.,72.)
			if side and absf(x0)<8.: continue
			var shoulder:=r.randf_range(1.1,2.35) if c%3!=0 else r.randf_range(4.9,8.8)
			var m:=_drift_variant(c)
			for i in r.randi_range(4,12):
				var x:=x0+r.randfn(0.,.80)
				var dist:=shoulder+.27*sin(x*.74)+r.randfn(0.,.16)
				var p:=_near(w,x,dist) if side else _far(w,x,dist)
				if not _keep(w,p,.22):continue
				var angle:=r.randfn(.32*sin(x*.17)+.28,.77)
				var scale_:=r.randf_range(.70,1.35)
				d.leaf.append([(m+i%2)%6,_pose(w,p,Basis(Vector3.UP,angle).scaled_local(Vector3(scale_,scale_*r.randf_range(.84,1.24),scale_*r.randf_range(.78,1.22))))])
	# Organic matter accumulates in the lee of real piles and the large tree,
	# while veranda floors and the two-metre approach remain empty.
	for j in d.feet.size()+1:
		var c:Vector2=KAPOK if j==d.feet.size() else d.feet[j]
		for i in (29 if j==d.feet.size() else 4):
			var angle:=r.randf_range(-PI,PI);var reach:=r.randf_range(2.3,6.0) if c==KAPOK else r.randf_range(.23,.72)
			var p:=c+Vector2(cos(angle),sin(angle))*reach
			if not _keep(w,p,.04) or (absf(p.x)<.96 and p.y<32.):continue
			var s:=r.randf_range(.65,1.16)
			d.leaf.append([(j+i%3)%6,_pose(w,p,Basis(Vector3.UP,r.randf()*TAU).scaled_local(Vector3(s,1.,s)))])
	# Sparse separate sedges along the terrestrial forest margin only: no
	# continuous tall reedbed on the oligotrophic exposed fine-sand bar.
	for side in [true,false]:
		for c in (18 if side else 8):
			var x0:=r.randf_range(-79.,83.)
			if side and absf(x0)<11.0:continue
			var shoulder:=r.randf_range(5.1,10.3)
			for i in r.randi_range(2,4):
				var x:=x0+r.randfn(0.,.47);var dis:=shoulder+r.randfn(0.,.38)
				var p:=_near(w,x,dis) if side else _far(w,x,dis)
				if not _keep(w,p,.38) or p.distance_to(Vector2(0.,33.))<7.5 or p.distance_to(KAPOK)<4.5:continue
				var s:=r.randf_range(.68,1.30)
				d.sedge.append([(c+i%2)%3,_pose(w,p,Basis(Vector3.UP,r.randf()*TAU).scaled_local(Vector3(s*r.randf_range(.84,1.13),s,s)))])
	return d

static func _drift_variant(x:int)->int:return (x*7+int(x/3.)*5)%6

static func _mesh_table() -> Dictionary:
	var all_shapes:={}
	var scene:PackedScene=load(A+'shore_forms.glb')
	if scene==null:return all_shapes
	var node:=scene.instantiate()
	for kind:String in ['laje','chip','leaf','sedge']:
		var collection:=[]
		var k:=0
		while true:
			var levels:=[]
			for l in (3 if kind=='laje' else 2):
				var hit:=node.find_child('%s_%d_l%d'%[kind,k,l],true,false) as MeshInstance3D
				if hit==null:break
				levels.append(hit.mesh)
			if levels.size()!=(3 if kind=='laje' else 2):break
			collection.append(levels);k+=1
		all_shapes[kind]=collection
	node.free()
	return all_shapes

static func _patch_material(land:MeshInstance3D) -> ShaderMaterial:
	# ground() already registers its unique material with the local water
	# clock, so keep the instance and replace only this map's drawing shader.
	var m:=land.material_override as ShaderMaterial
	m.shader=preload('res://assets/photoreal/amazon_blackwater/ground/NegroSoil.gdshader')
	m.set_shader_parameter('main_scale',1./2.35)
	m.set_shader_parameter('alt_scale',1./30.)
	for pair:Array in [['sand_colour','fine_color'],['sand_normal','fine_normal'],['sand_arm','fine_arm'],['drift_colour','sand_macro']]:
		m.set_shader_parameter(pair[0],load(A+pair[1]+'.webp'))
	for pair:Array in [['mud_colour','diff'],['mud_normal','nor'],['mud_arm','arm']]:
		m.set_shader_parameter(pair[0],load(ROOT+'mud_forest_'+pair[1]+'.webp'))
	for pair:Array in [['litter_colour','diff'],['litter_normal','nor'],['litter_arm','arm'],['litter_height','height']]:
		m.set_shader_parameter(pair[0],load(ROOT+'forest_leaves_03_'+pair[1]+'.webp'))
	m.set_shader_parameter('mirror_level',0.0)
	return m

static func _display(holder:Node3D,kind:String,records:Array,table:Array,mat:ShaderMaterial,bounds:Array,cell:float) -> void:
	if records.is_empty() or table.is_empty():return
	var groups:={}
	for rec:Array in records:
		var t:Transform3D=rec[1]
		var key:=Vector3i(floori(t.origin.x/cell),int(rec[0]),floori(t.origin.z/cell))
		if not groups.has(key):groups[key]=[]
		groups[key].append(t)
	for key:Vector3i in groups:
		var items:Array=groups[key]
		var center:=Vector3.ZERO
		for t:Transform3D in items:center+=t.origin
		center/=float(items.size())
		for l in bounds.size():
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=table[key.y][l]
			mm.instance_count=items.size()
			for j in items.size():
				var t:Transform3D=items[j];t.origin-=center;mm.set_instance_transform(j,t)
			var draw:=MultiMeshInstance3D.new()
			draw.name='%s_%d_%d_%d_l%d'%[kind,key.x,key.y,key.z,l]
			draw.multimesh=mm;draw.position=center;draw.material_override=mat
			# Rocks and sedges along the water do reflect; clip at the actual
			# water plane in their shader. Tiny grounded litter is eye-only.
			draw.layers=1 if kind in ['laje','sedge'] else PATCH_LAYER
			draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if l==0 or kind=='laje' else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			draw.visibility_range_begin=0. if l==0 else float(bounds[l-1])
			draw.visibility_range_end=bounds[l]
			draw.visibility_range_begin_margin=0. if l==0 else .95
			draw.visibility_range_end_margin=1.35
			draw.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			# Drawing a rock follows the supplied terrain triangles at every
			# vertex, not just the instance's origin/mean height.
			draw.extra_cull_margin=1.75 if kind=='laje' else .16
			holder.add_child(draw)

static func lay(w,land:MeshInstance3D) -> Node3D:
	if not w.scanned or w.place_id!='amazon_blackwater' or land==null:return null
	var previous:=w.get_node_or_null('NegroBank') as Node3D
	if previous!=null:return previous
	if not Patch.ready_for(MUD,SAND) or not ResourceLoader.exists(A+'shore_forms.glb'):return null
	var holder:=Node3D.new();holder.name='NegroBank';w.add_child(holder)
	var soil:=_patch_material(land)
	var paths=load('res://maps/photoreal/IgapoTrees.gd')
	var from:Vector2=paths.trail(w,0.0)
	var to:Vector2=paths.trail(w,1.0)
	soil.set_shader_parameter('trail_line',Vector4(from.x,from.y,to.x,to.y))
	var calm:=[[Rect2(-3.75,10.3,7.50,9.9),.0],[Rect2(-.98,19.4,1.96,12.),.04],[Rect2(-4.35,30.85,8.70,7.5),.24]]
	var skin=Patch.lay(w,land,1.15,132.25,MUD,SAND,Vector2(.043,.038),calm)
	# Do not change w._soil or introduce any new ground collision.
	skin.name='NegroScannedGround'
	var gate:=NearBank.new();gate.name='NearBankBudget';gate.setup(w,skin);holder.add_child(gate)
	var plan:=layout(w)
	for p:Vector2 in plan.feet:skin.foot(p,Vector2.ZERO,0.,.145,.36,.19,.67)
	skin.foot(KAPOK,Vector2.ZERO,0.,1.21,.83,.19,.65)
	var wear:=_mesh_table()
	var rock:=ShaderMaterial.new();rock.shader=preload('res://assets/photoreal/amazon_blackwater/ground/LajeStone.gdshader')
	for pair:Array in [['face_colour','face_color'],['face_normal','face_normal'],['face_arm','face_arm']]:
		rock.set_shader_parameter(pair[0],load(A+pair[1]+'.webp'))
	rock.set_shader_parameter('dry_specular',.072)
	rock.set_shader_parameter('mirror_level',float(soil.get_shader_parameter('mirror_level')))
	skin.dress(rock)
	var chip:=rock.duplicate() as ShaderMaterial;chip.set_shader_parameter('pebble',true);skin.dress(chip)
	var leaf:=ShaderMaterial.new();leaf.shader=preload('res://assets/photoreal/amazon_blackwater/ground/StrandLeaf.gdshader')
	leaf.set_shader_parameter('debris',load(ROOT+'mud_forest_arm.webp'))
	leaf.set_shader_parameter('mirror_level',0.0);skin.dress(leaf)
	var sedge:=leaf.duplicate() as ShaderMaterial;sedge.set_shader_parameter('live_sedge',true);skin.dress(sedge)
	_display(holder,'laje',plan.laje,wear.laje,rock,[15.,43.,132.],9.)
	_display(holder,'chip',plan.stone,wear.chip,chip,[6.6,25.],8.)
	_display(holder,'leaf',plan.leaf,wear.leaf,leaf,[6.2,18.],8.)
	_display(holder,'sedge',plan.sedge,wear.sedge,sedge,[12.,53.],12.)
	return holder

static func _root_tip(skin,tip:Vector2) -> void:
	skin.foot(tip,Vector2.ZERO,0.,.145,.39,.19,.52)
	skin.foot(tip.lerp(KAPOK,.25),Vector2.ZERO,0.,.22,.44,.20,.52)

## Called after the actual forest: no rerun of forest()/construction RNG.
## The giant kapok's seven buttress tips are read from the rendered meshes,
## not idealised as identical spokes or assumed to sit at ground height.
static func root_contacts(w,trunks:PackedVector3Array) -> Dictionary:
	var out:={'drowned':0,'buttress':0,'inside_foot_map':0}
	if not w.scanned or w.place_id!='amazon_blackwater':return out
	var skin=w.get_node_or_null('NegroScannedGround')
	if skin==null:return out
	for t:Vector3 in trunks:
		out.drowned+=1
		if absf(t.x)>63.3 or absf(t.z)>63.3:continue
		skin.foot(Vector2(t.x,t.z),Vector2.ZERO,0.,maxf(.18,t.y*.79),.29,.10,.43)
		out.inside_foot_map+=1
	# The map-specific four-LOD tree combines seven buttresses in one mesh.
	# Its author publishes the seven *actual* original angled ground tips.
	var consolidated=w.get_meta('amazon_kapok_root_tips',PackedVector3Array())
	if consolidated is PackedVector3Array and consolidated.size()==7:
		for at:Vector3 in consolidated:
			_root_tip(skin,Vector2(at.x,at.z));out.buttress+=1
		return out
	# A/B against the original tree without that metadata: recover each tip.
	for n:Node in w.get_children():
		if not n is MeshInstance3D:continue
		var part:=n as MeshInstance3D
		if Vector2(part.position.x,part.position.z).distance_squared_to(KAPOK)>.03 or part.mesh==null or part.mesh.get_surface_count()==0:continue
		var box:=part.mesh.get_aabb()
		if box.size.y>8.5 or box.size.y<2.4:continue
		var vs:PackedVector3Array=part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var best:=0.;var tip:=KAPOK
		for v:Vector3 in vs:
			var at:=part.transform*v
			var xz:=Vector2(at.x,at.z);var d:=xz.distance_squared_to(KAPOK)
			if d>best:best=d;tip=xz
		if best<13. or best>60.:continue
		_root_tip(skin,tip)
		out.buttress+=1
	return out
