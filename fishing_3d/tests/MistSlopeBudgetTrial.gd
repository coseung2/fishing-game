extends "res://tools/CheckedTree.gd"
## CI: (?m)^MIST_SLOPE_BUDGET: [1-9]\d* checks, 0 failures$
## Real Mist._slopes construction on the baked seated source lists, in the
## detached map state used by make(). The official map bin/key is not changed.
## A direct fixture alias deliberately exercises the renderer construction
## independently of the official source-key gate (which BakedPlacesTrial tests).
## Dummy can inspect scene resources and the original CPU pose metadata, not
## GPU MultiMesh buffers or runtime renderer LOD/culling/visual quality.
const Catalog:=preload("res://maps/MapCatalog.gd")
const Baked:=preload("res://maps/Baked.gd")
const Cover:=preload("res://maps/photoreal/ScanCover.gd")
const Budget:=preload("res://maps/photoreal/mist/MistCoverBudget.gd")
const COUNTS:={"fern":9014,"shrub":6073,"grass":2683,"herb":1614}
const RANGES:={"fern":Vector2(13.,72.),"shrub":Vector2(14.,110.),"grass":Vector2(11.,48.),"herb":Vector2(11.,44.)}
const EPS:=.001
var checks:=0
var failures:=0
var unavailable_bounds:=0

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=50:printerr("MIST_SLOPE_BUDGET_FAIL ",label)

func _same_box(a:AABB,b:AABB)->bool:
	return a.position.is_equal_approx(b.position) and a.size.is_equal_approx(b.size)

func _dispose_world(w)->void:
	# The detached actual MapCatalog map has not attached these engine nodes.
	w.mirror.free()
	w.reflection.free()
	w.sun.free()
	w.free()

func _actual_slopes()->void:
	var parts:=Baked.read("mist_valley")
	var record:Dictionary=parts.get("mist_seated_slopes_0",{})
	check(record.has("beds"),"real official seated slope source exists")
	if not record.has("beds"):return
	var original:Dictionary=record.beds.duplicate(true)
	var w=Catalog.create("mist_valley")
	w.scanned=true
	w._learn_look()
	w.bake=Baked.new()
	# Test fixture only: use the exact stored source lists, even before Local
	# publishes the new source fingerprint. No production for_place bypass.
	w.bake.parts=parts
	var expected:Dictionary={}
	var forms:Dictionary={}
	var primary_seen:Dictionary={}
	var source_total:=0
	for id:String in COUNTS:
		var source:Array=original.get(id,[])
		var kinds:Array=Cover.forms(w,id)
		forms[id]=kinds
		check(source.size()==int(COUNTS[id]),"%s exact baseline source count"%id)
		check(not kinds.is_empty(),"%s actual scan forms present"%id)
		if kinds.is_empty():_dispose_world(w);return
		var old:Dictionary={}
		for i in source.size():old[source[i]]=i%kinds.size()
		check(old.size()==source.size(),"%s source full transforms independently unique"%id)
		expected[id]=old
		primary_seen[id]={}
		source_total+=source.size()
	check(source_total==19384,"exact baseline total")
	var rng_before:int=w._construction_rng.state
	var motion_before:int=w.motion_rng.state
	# The production caller itself, not a reimplemented slope builder.
	w._slopes()
	check(w._construction_rng.state==rng_before and w.motion_rng.state==motion_before,"layout batching does not advance construction/motion RNG")
	check(w.bake._counts.get("mist_seated_slopes",0)==1,"production code requested seated layout exactly once")
	check(w.bake.parts["mist_seated_slopes_0"].beds==original,"source cache fixture remains exact")
	check(w.get_meta("mist_plant_seat_report",{})==record.report,"seating report unchanged")
	var groups:Dictionary={}
	var eyes:=0
	var shadow:=0
	for child in w.get_children():
		check(child is MultiMeshInstance3D and child.has_meta("mist_cover_budget"),"slopes only create budget multimeshes, no collider or prop: "+str(child.name))
		if not child is MultiMeshInstance3D or not child.has_meta("mist_cover_budget"):continue
		var n:=child as MultiMeshInstance3D
		var r:Dictionary=n.get_meta("mist_cover_budget")
		var id:String=r.id
		if not expected.has(id):
			check(false,"unexpected non-slope species "+id);continue
		var poses:Array=r.poses
		var variant:int=r.variant
		var level:int=r.level
		var valid_variant:=variant>=0 and variant<(forms[id] as Array).size()
		check(valid_variant and not poses.is_empty(),str(n.name)+" variant/nonempty")
		if not valid_variant or poses.is_empty():continue
		var pair:Array=forms[id][variant]
		check(n.multimesh.instance_count==poses.size(),"actual count "+str(n.name))
		check(not n.multimesh.use_colors and not n.multimesh.use_custom_data and n.multimesh.transform_format==MultiMesh.TRANSFORM_3D,"same pose representation "+str(n.name))
		check(r.triangles==Budget.triangles(n.multimesh.mesh),"actual mesh triangle count "+str(n.name))
		check(n.visibility_range_fade_mode==GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED and n.visibility_range_begin_margin==0. and n.visibility_range_end_margin==0.,"no added LOD hysteresis/fade "+str(n.name))
		var is_shadow:bool=r.shadow
		check(n.cast_shadow==(GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if is_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF),"eye/shadow role "+str(n.name))
		check(bool(r.get("slope",false)) and bool(r.reflect) and n.layers==1,"all original slope eye/reflection and shrub shadow layer 1 "+str(n.name))
		var match_all:=true
		for pose:Transform3D in poses:
			if expected[id].get(pose,-1)!=variant:match_all=false
		check(match_all,"all tier poses equal exact original world poses/form indices "+str(n.name))
		var key:Array=[id,variant,poses[0]]
		if not groups.has(key):groups[key]={}
		var group:Dictionary=groups[key]
		check(not group.has(level),"one batch per group and level "+str(n.name))
		group[level]=n
		if is_shadow:shadow+=1
		else:eyes+=1
		if level==0:
			check(not is_shadow and int(r.get("source_lod",-1))==0 and n.multimesh.mesh==pair[0],"L0 original scan mesh "+str(n.name))
			var laid:Array=n.get_meta("laid",[])
			var exact_laid:=laid.size()==poses.size()
			if exact_laid:
				for i in poses.size():
					var local:Transform3D=poses[i]
					local.origin-=n.position
					if laid[i]!=local:exact_laid=false
			check(exact_laid,"exact original WaterBlocks local L0 pose metadata "+str(n.name))
			for tf:Transform3D in poses:
				if primary_seen[id].has(tf):check(false,"duplicate L0 placement "+str(n.name))
				primary_seen[id][tf]=true
		elif level==1:
			check(not is_shadow and int(r.get("source_lod",-1))==1 and n.multimesh.mesh==pair[1],"L1 original scan mesh "+str(n.name))
		elif is_shadow:
			check(id=="shrub" and int(r.get("source_lod",-1))==1 and n.multimesh.mesh==pair[1] and n.visibility_range_begin==0. and is_equal_approx(n.visibility_range_end,minf(RANGES[id].y,50.)),"only original shrub shadow mesh/range "+str(n.name))
		else:
			check(level==3 and int(r.get("source_lod",-1)) in [2,3],"only designated authored/generated far eye level "+str(n.name))
	for id:String in COUNTS:check(primary_seen[id].size()==int(COUNTS[id]),"%s all exact original primary poses once"%id)
	var grass_far:=0
	var grass_generated:=0
	var shadow_groups:=0
	for key:Array in groups:
		var g:Dictionary=groups[key]
		var id:String=key[0]
		check(g.has(0) and g.has(1),"near and middle coverage "+id)
		if not g.has(0) or not g.has(1):continue
		var near:MultiMeshInstance3D=g[0]
		var mid:MultiMeshInstance3D=g[1]
		var meta:Dictionary=near.get_meta("mist_cover_budget")
		var poses:Array=meta.poses
		var both:AABB=near.multimesh.mesh.get_aabb().merge(mid.multimesh.mesh.get_aabb())
		if g.has(3):
			both=both.merge(g[3].multimesh.mesh.get_aabb())
			if id=="grass":
				grass_far+=1
				if int(g[3].get_meta("mist_cover_budget").get("source_lod",-1))==3:grass_generated+=1
			check(Budget.triangles(g[3].multimesh.mesh)<Budget.triangles(mid.multimesh.mesh),"far mesh reduces triangles "+str(near.name))
		var bound:=AABB()
		for i in poses.size():
			var t:Transform3D=poses[i]
			t.origin-=near.position
			var b:=t*both
			bound=b if i==0 else bound.merge(b)
		bound=bound.grow(.45)
		var centre:Vector3=near.position+bound.get_center()
		var guard:=0.
		for t:Transform3D in poses:guard=maxf(guard,t.origin.distance_to(centre))
		var common:=true
		for level:int in g:
			var n:MultiMeshInstance3D=g[level]
			var r:Dictionary=n.get_meta("mist_cover_budget")
			if r.poses!=poses or not n.position.is_equal_approx(near.position) or not (r.center as Vector3).is_equal_approx(centre):common=false
			# Godot Dummy may return a zero custom AABB even after setter.
			var actual:AABB=n.multimesh.custom_aabb
			if actual.size==Vector3.ZERO:unavailable_bounds+=1
			elif not _same_box(actual,bound):common=false
		check(common,"identical conservative envelopes/centres across levels "+str(near.name))
		check(near.visibility_range_begin==0. and is_equal_approx(near.visibility_range_end,mid.visibility_range_begin),"no gap/overlap at near-mid boundary "+str(near.name))
		check(near.visibility_range_end>=RANGES[id].x-EPS and near.visibility_range_end>=guard+3.-EPS,"preserves original near distance and any root within three metres "+str(near.name))
		if g.has(3):
			var far:MultiMeshInstance3D=g[3]
			check(is_equal_approx(mid.visibility_range_end,far.visibility_range_begin) and far.visibility_range_begin>=34.-EPS and is_equal_approx(far.visibility_range_end,RANGES[id].y),"no mid-far gap/overlap; protected far split/end "+str(near.name))
		else:
			check(is_equal_approx(mid.visibility_range_end,RANGES[id].y),"missing optional far retains existing middle to original limit "+str(near.name))
		if id=="shrub":
			shadow_groups+=1
			check(g.has(2) and not g.has(4),"exactly one original shrub shadow interval "+str(near.name))
		else:
			check(not g.has(2) and not g.has(4),"no new nonshrub shadows "+str(near.name))
	check(grass_far>0,"grass retains a distant tier; synthetic fixture checks generated fallback if authored asset appears later")
	check(shadow_groups>0 and shadow>0 and eyes>0,"real slope eye and shrub shadow batches")
	print("MIST_SLOPE_BUDGET_DETAIL source=",source_total," groups=",groups.size()," eye_nodes=",eyes," shadow_nodes=",shadow," grass_far=",grass_far," grass_generated=",grass_generated," dummy_bounds_unavailable=",unavailable_bounds)
	_dispose_world(w)

# A compact synthetic far candidate with the exact AABB of its real mid
# mesh. It is not a plant design or quality claim; only structural admission
# and per-form routing are being exercised. The user-approved model work
# remains outside this test.
func _synthetic_far(base:Mesh,scale_factor:=1.,omit_mask:=0)->ArrayMesh:
	var box:=base.get_aabb()
	var lo:=box.position
	var hi:=box.end
	var p:=PackedVector3Array([lo,Vector3(hi.x,lo.y,hi.z),Vector3(lo.x,hi.y,hi.z),Vector3(hi.x,hi.y,lo.z)])
	if scale_factor!=1.:
		for i in p.size():p[i]*=scale_factor
	var idx:=PackedInt32Array([0,2,1,0,1,3,0,3,2,1,2,3])
	var m:=ArrayMesh.new()
	for i in base.get_surface_count():
		var ar:=[]
		ar.resize(Mesh.ARRAY_MAX)
		ar[Mesh.ARRAY_VERTEX]=p
		ar[Mesh.ARRAY_INDEX]=idx
		var format:int=(base as ArrayMesh).surface_get_format(i)&~omit_mask
		if format&Mesh.ARRAY_FORMAT_NORMAL:
			ar[Mesh.ARRAY_NORMAL]=PackedVector3Array([Vector3.UP,Vector3.UP,Vector3.UP,Vector3.UP])
		# A tangent is meaningful only with a normal; removing NORMAL in
		# the negative control may therefore remove TANGENT as well.
		if format&Mesh.ARRAY_FORMAT_NORMAL and format&Mesh.ARRAY_FORMAT_TANGENT:
			ar[Mesh.ARRAY_TANGENT]=PackedFloat32Array([1.,0.,0.,1.,1.,0.,0.,1.,1.,0.,0.,1.,1.,0.,0.,1.])
		if format&Mesh.ARRAY_FORMAT_COLOR:
			ar[Mesh.ARRAY_COLOR]=PackedColorArray([Color.WHITE,Color.WHITE,Color.WHITE,Color.WHITE])
		var uv:=PackedVector2Array([Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN,Vector2.ONE])
		if format&Mesh.ARRAY_FORMAT_TEX_UV:ar[Mesh.ARRAY_TEX_UV]=uv
		if format&Mesh.ARRAY_FORMAT_TEX_UV2:ar[Mesh.ARRAY_TEX_UV2]=uv
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,ar)
		m.surface_set_material(i,StandardMaterial3D.new()) # Intentionally distinct fixture material.
	return m

func _synthetic_world(parts:Dictionary):
	var w=Catalog.create("mist_valley")
	w.scanned=true
	w._learn_look()
	w.bake=Baked.new()
	w.bake.parts=parts
	return w

func _variant_poses(kinds:Array)->Array:
	var out:=[]
	for i in kinds.size():
		out.append(Transform3D(Basis(Vector3.UP,.13*float(i)).scaled(Vector3(.8,1.1,.7)),Vector3(32.+float(i)*.1,3.,2.)))
	return out

func _synthetic_lods()->void:
	var parts:=Baked.read("mist_valley")
	var w=_synthetic_world(parts)
	var kinds:Array=Cover.forms(w,"fern")
	check(kinds.size()>1,"actual fern has multiple independently selectable forms")
	if kinds.size()<2:_dispose_world(w);return
	var source:Mesh=kinds[0][1]
	var valid:=_synthetic_far(source)
	var malformed:=_synthetic_far(kinds[1][1],.1)
	check(Budget.slope_l2_valid(source,valid),"synthetic authored far admits lower triangles and same envelope")
	check(not Budget.slope_l2_valid(kinds[1][1],malformed),"authored far with wrong envelope rejected")
	check(not Budget.slope_l2_valid(source,source) and not Budget.slope_l2_valid(source,null),"identical/no authored mesh rejected")
	var required:=0
	for j in source.get_surface_count():required|=(source as ArrayMesh).surface_get_format(j)
	for attr:Array in [[Mesh.ARRAY_FORMAT_NORMAL,"normal"],[Mesh.ARRAY_FORMAT_COLOR,"color"],[Mesh.ARRAY_FORMAT_TEX_UV,"UV"],[Mesh.ARRAY_FORMAT_TANGENT,"tangent"],[Mesh.ARRAY_FORMAT_TEX_UV2,"UV2"]]:
		var mask:int=attr[0]
		if not required&mask:continue
		var missing:=_synthetic_far(source,1.,mask)
		check(missing.get_surface_count()==source.get_surface_count() and _same_box(missing.get_aabb(),source.get_aabb()) and Budget.triangles(missing)<Budget.triangles(source),"missing "+str(attr[1])+" control still has correct structure/bounds")
		var actually_absent:=false
		for j in missing.get_surface_count():
			if ((source as ArrayMesh).surface_get_format(j)&mask)!=0 and (missing.surface_get_format(j)&mask)==0:actually_absent=true
		if actually_absent:
			check(not Budget.slope_l2_valid(source,missing),"required shader attribute "+str(attr[1])+" omission rejects authored far")
		else:
			# Godot can normalize tangent storage when normals exist.
			# Do not assert a missing runtime bit when its API supplied it.
			check(mask==Mesh.ARRAY_FORMAT_TANGENT and Budget.slope_l2_valid(source,missing),"only engine-supplied tangent remains a valid runtime channel")
			var tangent_count:int=(missing.surface_get_arrays(0)[Mesh.ARRAY_TANGENT] as PackedFloat32Array).size()
			check(tangent_count==4*missing.surface_get_array_len(0),"engine-supplied tangent array has four floats per vertex")
			print("MIST_SLOPE_BUDGET_ENGINE_TANGENT source_format=",(source as ArrayMesh).surface_get_format(0)," candidate_format=",missing.surface_get_format(0)," tangent_float_count=",tangent_count," explicit_input=false")
	check((required&Mesh.ARRAY_FORMAT_NORMAL)!=0 and (required&Mesh.ARRAY_FORMAT_COLOR)!=0 and (required&Mesh.ARRAY_FORMAT_TEX_UV)!=0,"actual fern source uses normal/color/UV")
	var supplied:Array=[]
	supplied.resize(kinds.size())
	supplied[0]=valid
	supplied[1]=malformed
	if kinds.size()>2:supplied[2]=_synthetic_far(kinds[2][1],1.,Mesh.ARRAY_FORMAT_TEX_UV)
	var poses:=_variant_poses(kinds)
	Budget.spread(w,"fern",poses,13.,72.,false,true,supplied)
	var admitted:=0
	var fallback:=0
	for child in w.get_children():
		var n:=child as MultiMeshInstance3D
		var r:Dictionary=n.get_meta("mist_cover_budget")
		if int(r.level)==3:
			check(int(r.variant)==0 and int(r.source_lod)==2 and n.multimesh.mesh==valid and is_equal_approx(n.visibility_range_end,72.),"valid authored mesh routed only to its own form")
			for j in valid.get_surface_count():
				check(valid.surface_get_material(j)==source.surface_get_material(j),"accepted authored form uses exact original L1 surface material")
			admitted+=1
		if int(r.level)==1 and int(r.variant)>0:
			check(is_equal_approx(n.visibility_range_end,72.) and n.multimesh.mesh==kinds[r.variant][1],"absent/invalid individual form uses original middle all the way")
			fallback+=1
	check(admitted==1 and fallback==kinds.size()-1,"one authored form; each invalid or missing form falls back independently")
	_dispose_world(w)
	var grass=_synthetic_world(parts)
	var grass_kinds:Array=Cover.forms(grass,"grass")
	var available:Array=[]
	available.resize(grass_kinds.size())
	available[0]=_synthetic_far(grass_kinds[0][1])
	if grass_kinds.size()>1:available[1]=_synthetic_far(grass_kinds[1][1],.1)
	Budget.spread(grass,"grass",_variant_poses(grass_kinds),11.,48.,false,true,available)
	var generated:=0
	var authored_grass:=0
	for child in grass.get_children():
		var n:=child as MultiMeshInstance3D
		var r:Dictionary=n.get_meta("mist_cover_budget")
		if int(r.level)!=3:continue
		if int(r.variant)==0:
			check(int(r.source_lod)==2 and n.multimesh.mesh==available[0],"valid authored grass overrides generated lower mesh for only that form")
			for j in n.multimesh.mesh.get_surface_count():
				check(n.multimesh.mesh.surface_get_material(j)==grass_kinds[0][1].surface_get_material(j),"authored grass uses original L1 material")
			authored_grass+=1
		else:
			check(int(r.source_lod)==3 and n.multimesh.mesh!=available[r.variant],"missing/invalid authored grass retains generated L3")
			generated+=1
	check(authored_grass==1 and generated>0,"actual grass generated fallback and synthetic authored precedence coexist")
	_dispose_world(grass)

# An exaggerated vertical spread verifies the guard branch instead of
# silently clamping a protected near root at 34m or the authored far limit.
# It is an isolated mathematical stress fixture, not a claimed playable bed.
func _steep_guard()->void:
	var w=_synthetic_world({})
	var forms_:Array=Cover.forms(w,"fern")
	var authored:Array=[]
	for pair:Array in forms_:authored.append(_synthetic_far(pair[1]))
	var poses:=_variant_poses(forms_)
	poses.append(Transform3D(Basis.IDENTITY,Vector3(32.,203.,2.)))
	Budget.spread(w,"fern",poses,13.,72.,false,true,authored)
	var seen:=0
	for child in w.get_children():
		var n:=child as MultiMeshInstance3D
		var r:Dictionary=n.get_meta("mist_cover_budget")
		if int(r.variant)!=0:continue
		seen+=1
		check(int(r.level)==0 and n.multimesh.instance_count==2,"guard reaching old far end omits invisible/zero-length lower tiers")
		var center:Vector3=r.center
		var need:=0.
		for t:Transform3D in r.poses:need=maxf(need,t.origin.distance_to(center)+3.)
		check(n.visibility_range_end>=need and n.visibility_range_end>72. and n.visibility_range_begin==0.,"steep group keeps protected near coverage, extends only as necessary")
	check(seen==1,"only one actual L0 for the protected tall group")
	_dispose_world(w)

func run()->void:
	_actual_slopes()
	_synthetic_lods()
	_steep_guard()
	print("MIST_SLOPE_BUDGET: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
