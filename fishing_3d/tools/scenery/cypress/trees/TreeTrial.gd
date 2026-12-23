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
	var counts:={'hero':0,'bulk':0,'mirror':0,'treeSh':0,'knee':0,'kneeSh':0}
	var u:={}
	for item in TR.SHADER.get_shader_uniform_list():u[item.name]=true
	for key in ['wind_dir','gust','tissue','water_stem','mirror_only','base_map','relief_map','orm_map','ranges','model_height']:expect(u.has(key),'shader:'+key)
	for obj in w.get_children():
		expect(obj is MultiMeshInstance3D,'no physics nodes from the renderer')
		if not obj is MultiMeshInstance3D:continue
		var n:=obj as MultiMeshInstance3D;var mm:=n.multimesh;var label:=str(n.get_meta(&'cypress_pass'))
		var knee:=label.begins_with('knee');var hero:=label.contains('_hero_');var oak_:bool=label.begins_with('water_oak')
		expect(n.custom_aabb.get_center().length()<.001 && n.custom_aabb.size.y>0.7,'world tight AABB '+label)
		expect(mm.instance_count>0 && mm.use_custom_data,'per-instance bank/pigment '+label)
		var required:=3 if not knee else 1;var seen:={}
		expect(mm.mesh.get_surface_count()==required,'all physical surfaces '+label)
		for i in mm.mesh.get_surface_count():
			var mat:=mm.mesh.surface_get_material(i) as ShaderMaterial;expect(mat!=null,'game finish bound');if mat==null:continue
			var kind:int=mat.get_shader_parameter('tissue');seen[kind]=true
			expect(mat.get_shader_parameter('base_map') is Texture2D && mat.get_shader_parameter('relief_map') is Texture2D,'PBR maps '+label)
			if kind==0:expect(mat.get_shader_parameter('orm_map') is Texture2D,'bark ORM')
			expect(mat.get_shader_parameter('mirror_only')==label.ends_with('mirror'),'mirror/cut '+label)
			expect(mat.get_shader_parameter('water_stem')!=oak_,'wet stain on water stems only')
		expect(seen.size()==required && seen.has(0),'distinct physical surfaces '+label)
		if label.ends_with('_shade'):
			expect(n.layers==4 && n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,'one shadow pass')
			counts['kneeSh' if knee else 'treeSh']+=mm.instance_count
		elif hero:
			if label.ends_with('_l0'):counts.hero+=mm.instance_count
			elif label.ends_with('mirror'):counts.mirror+=mm.instance_count
			expect(n.layers==(1 if label.ends_with('mirror') else 4),'specimen layers')
		elif knee:
			if label.ends_with('_l1'):counts.knee+=mm.instance_count
		else:
			expect(label.ends_with('_l2') or label.ends_with('_l3'),'no bulk high draws')
			expect(n.layers==1 && n.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,'one chain shared by eye and mirror')
			if label.ends_with('_l2'):counts.bulk+=mm.instance_count
	expect(counts=={'hero':9,'bulk':17,'mirror':9,'treeSh':26,'knee':14,'kneeSh':14},'inventory: '+str(counts))
	for name_ in ['bald_fluted','bald_fork','water_oak','knee']:
		var scene:Node=load(TR.DIR+name_+'.glb').instantiate();var prev:=2147483647
		for i in 4:
			var raw:Mesh=(scene.find_child('l%d'%i,true,false) as MeshInstance3D).mesh
			var triangles:=0
			for s in raw.get_surface_count():triangles+=int(raw.surface_get_array_index_len(s)/3)
			expect(triangles>0 && triangles<prev,'monotone real LOD '+name_);prev=triangles
			if i==3 && name_!='knee':expect(triangles<=(3050 if name_=='water_oak' else 4550),'lightweight actual L3 '+name_)
		scene.free()
	w.free()
	print('CYPRESS_TREE_TRIAL checks=',nchecks,' failures=',bad,' counts=',counts)
	quit(1 if bad else 0)
