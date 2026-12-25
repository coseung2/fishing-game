extends SceneTree
## Exercises actual imported resources & the exact map integration API; headless
## is an engineering gate, not a picture. No physics RNG or global map changes.
const TR:=preload('res://maps/photoreal/CypressTrees.gd')
class World extends Node3D:
	func windy(mat:ShaderMaterial)->ShaderMaterial:
		mat.set_shader_parameter('gust',.28)
		mat.set_shader_parameter('wind_dir',Vector2(.9,-.3).normalized())
		return mat
var nchecks:=0;var bad:=0
func expect(ok:bool,text_:String)->void:
	nchecks+=1
	if not ok:bad+=1;printerr('FAIL: ',text_)
func _initialize()->void:call_deferred('_test')
func _test()->void:
	var w:=World.new()
	var wet:=[];var oak:=[];var knees:=[]
	for k in 14:
		var p:=Vector3(float(k%4)*14.-25,-1.3,float(k/4)*15.-15)
		wet.append(Transform3D(Basis(Vector3.UP,k*.81).scaled(Vector3(14.04,13,14.04)),p))
		knees.append(Transform3D(Basis(Vector3.UP,k*.71),p+Vector3(0,.9,0)))
	for k in 12:oak.append(Transform3D(Basis(Vector3.UP,k*.73).scaled(Vector3.ONE*16.),Vector3(k*6-30,.4,40)))
	TR.wet(w,wet,knees);TR.inland(w,oak)
	for pair in [[TR.SHADER,['wind_dir','gust','water_stem','mirror_only','base_map','relief_map','orm_map','ranges','model_height']],
			[TR.LEAF,['wind_dir','gust','tissue','mirror_only','base_map','relief_map','keep','ranges','model_height','share']]]:
		var u:={}
		for item in pair[0].get_shader_uniform_list():u[item.name]=true
		for key in pair[1]:expect(u.has(key),'shader:'+key)
	var counts:={'l0':0,'l1':0,'l2':0,'l3':0,'mirror':0,'shade':0,'knee':0,'kneeSh':0}
	for obj in w.get_children():
		expect(obj is MultiMeshInstance3D,'no physics nodes from the renderer')
		if not obj is MultiMeshInstance3D:continue
		var n:=obj as MultiMeshInstance3D;var mm:=n.multimesh;var label:=str(n.get_meta(&'cypress_pass'))
		var knee:=label.begins_with('knee');var part:=label.get_slice('_',label.get_slice_count('_')-1)
		expect(n.custom_aabb.get_center().length()<.001 && n.custom_aabb.size.y>0.7,'world tight AABB '+label)
		expect(mm.instance_count>0 && mm.use_custom_data,'per-instance bank/pigment '+label)
		if part=='shade' and not knee:
			expect(mm.mesh.get_surface_count()==1 and (mm.mesh.surface_get_material(0) as ShaderMaterial).shader==TR.CASTER,'solid shadow '+label)
			expect(n.layers==4 && n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,'one shadow pass')
			counts.shade+=mm.instance_count
			continue
		expect(mm.mesh.get_surface_count()==(1 if knee else 3),'wood, leaves and moss '+label)
		for i in mm.mesh.get_surface_count():
			var mat:=mm.mesh.surface_get_material(i) as ShaderMaterial;expect(mat!=null,'game finish bound');if mat==null:continue
			expect(mat.shader==(TR.SHADER if i==0 else TR.LEAF),'finish '+label)
			expect(mat.get_shader_parameter('base_map') is Texture2D && mat.get_shader_parameter('relief_map') is Texture2D,'PBR maps '+label)
			expect(mat.get_shader_parameter('mirror_only')==(part=='mirror'),'mirror/cut '+label)
			if i==0:
				expect(mat.get_shader_parameter('orm_map') is Texture2D,'bark ORM')
				expect(mat.get_shader_parameter('water_stem')!=label.begins_with('water_oak'),'wet stain on water stems only')
			else:
				expect(mat.get_shader_parameter('tissue')==i,'leaves then moss '+label)
				expect((mat.get_shader_parameter('keep') as PackedFloat32Array).size()==8,'mip cover '+label)
		if part=='shade':
			expect(n.layers==4 && n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,'one shadow pass')
			counts.kneeSh+=mm.instance_count
		elif knee:
			if part=='l1':counts.knee+=mm.instance_count
		else:
			expect(n.layers==(4 if part in ['l0','l1'] else 1) && n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,'near meshes for the eye alone '+label)
			counts[part]+=mm.instance_count
	expect(counts=={'l0':26,'l1':26,'l2':26,'l3':26,'mirror':26,'shade':26,'knee':14,'kneeSh':14},'inventory: '+str(counts))
	for i in 3:expect(TR.LEVELS[i].z==TR.LEVELS[i+1].x && TR.LEVELS[i].w==TR.LEVELS[i+1].y,'the meshes hand over without a gap')
	for name_ in ['bald_fluted','bald_fork','water_oak','knee']:
		var scene:Node=load(TR.DIR+name_+'.glb').instantiate();var prev:=2147483647
		for i in 4:
			var raw:Mesh=(scene.find_child('l%d'%i,true,false) as MeshInstance3D).mesh
			var triangles:=0
			for s in raw.get_surface_count():triangles+=int(raw.surface_get_array_index_len(s)/3)
			expect(triangles>0 && triangles<prev,'monotone real LOD '+name_);prev=triangles
			if i==3 && name_!='knee':expect(triangles<=3000,'light far mesh '+name_)
		scene.free()
	w.free()
	print('CYPRESS_TREE_TRIAL checks=',nchecks,' failures=',bad,' counts=',counts)
	quit(1 if bad else 0)
