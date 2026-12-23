extends 'res://tools/scenery/amazon_blackwater/trees/StandBudget.gd'
## Executable Godot-import/ground-join tests. Source pose fixture from capture_pristine.gd.txt.
const FAMILIES=['mata_crown','mata_stem','igapo_single','igapo_compound','igapo_stem','kapok_crown','kapok_stem','acai_frond','acai_stem','support']
var count:=0
var submitted_palms:=[]
func submit(lab:String,center:Vector3,local:Transform3D)->void:
	if lab in ['acai_stem_hero_l0','acai_stem_grove_l2']:submitted_palms.append(Transform3D(Basis(),center)*local)
func test(ok:bool,why:String)->void:
	count+=1;expect(ok,why)
func key_p(p:Vector3)->Vector3i:return Vector3i(roundi(p.x*1000.),roundi(p.y*1000.),roundi(p.z*1000.))
func fins(m:ArrayMesh,seg:int)->void:
	var a:=m.surface_get_arrays(0);var pp:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
	var index:PackedInt32Array=a[Mesh.ARRAY_INDEX];var span:=6+seg*10
	test(index.size()==span*3*7,'exact 7 individually lofted fins')
	for r in 7:
		var vol:=0.;var edge:={};var cnt:={};var deg:=0
		for f in range(span*r,span*(r+1)):
			var ab:=pp[index[3*f]];var bc:=pp[index[3*f+1]];var ca:=pp[index[3*f+2]]
			var n:=(ca-ab).cross(bc-ab)
			if n.length_squared()<1.e-15:deg+=1
			vol-=ab.dot(bc.cross(ca))/6. # Godot front = clockwise
			var ring:=[key_p(ab),key_p(bc),key_p(ca)]
			for k in 3:
				var aa:Vector3i=ring[k];var bb:Vector3i=ring[(k+1)%3];var asc:bool=aa<bb
				var key:=str(aa if asc else bb)+'|'+str(bb if asc else aa)
				edge[key]=int(edge.get(key,0))+(1 if asc else -1);cnt[key]=int(cnt.get(key,0))+1
		var closed:=true
		for pair in edge:
			if edge[pair]!=0 or cnt[pair]!=2:closed=false
		test(deg==0 and closed and vol>.001,'closed outward fin %d/%d vol %s'%[seg,r,vol])
func screenshot(w:Node3D,out:String)->void:
	var world:=WorldEnvironment.new();var env:=Environment.new();env.background_mode=Environment.BG_COLOR;env.background_color=Color(.24,.31,.41);env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color(.90,.88,.80);env.ambient_light_energy=.64;world.environment=env;root.add_child(world)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-46,-31,0);sun.light_energy=1.4;root.add_child(sun)
	var cam:=Camera3D.new();root.add_child(cam);cam.position=Vector3(27,5,39);cam.look_at(Vector3(20,7,32));cam.current=true
	# Keep only local accepted palm/wet hero batches, not the entire 3k-tree stand.
	for node in w.get_children():
		if node is MultiMeshInstance3D and not str(node.get_meta(&'amazon_tree_pass','')).contains('hero_l'):node.visible=false
	root.add_child(w)
	for i in 3:await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image();test(image!=null and not image.is_empty() and image.save_png(out)==OK,'actual post-draw capture')
func _run()->void:
	var fixture:='';var image:=''
	for a in OS.get_cmdline_user_args():
		if a.begins_with('--poses='):fixture=a.trim_prefix('--poses=')
		if a.begins_with('--render='):image=a.trim_prefix('--render=')
	if fixture.is_empty():printerr('Expected -- --poses=/absolute/complete-poses.json');quit(2);return
	var j=JSON.parse_string(FileAccess.get_file_as_string(fixture))
	for family:String in FAMILIES:
		var meshes:Array=TREES._levels(family);test(meshes.size()==4,family+' import 4 distinct meshes')
		for mesh:ArrayMesh in meshes:
			test(mesh.get_surface_count()>=1 and mesh.surface_get_array_index_len(0)>0,'real imported faces '+family)
			if mesh.get_surface_count()==2:
				var a:=mesh.surface_get_arrays(1)
				test(a[Mesh.ARRAY_VERTEX].size()==a[Mesh.ARRAY_TEX_UV2].size() and a[Mesh.ARRAY_VERTEX].size()==a[Mesh.ARRAY_COLOR].size(),'per-leaf correction data '+family)
	var w:=run_fixture(j,submit);var originals:=poses(j.palm_stems);var fronds:=poses(j.palm_fronds);var palm_anchors:={};var palm_feet:={};var fidx:=0;var previous_max:=0.
	for xf:Transform3D in originals:
		var head:Vector3=fronds[fidx].origin;var foot:=2.*xf.origin-head;var k:=key_p(head);palm_anchors[k]=head;palm_feet[k]=foot
		previous_max=maxf(previous_max,(xf*Vector3(0,.5,0)).distance_to(head))
		while fidx<fronds.size() and fronds[fidx].origin.is_equal_approx(head):fidx+=1
	var err:=0.;var have:={};var nr_fins:=0
	for n in w.get_children():
		var name_:String=n.get_meta(&'amazon_tree_pass','')
		if name_.begins_with('kapok_fins_hero_l'):
			var level:=int(name_.right(1));fins(n.multimesh.mesh,[18,12,8,5][level]);nr_fins+=1
	for xf:Transform3D in submitted_palms:
		var head:=xf*Vector3(0,10,0);var k:=key_p(head)
		# Quantizing ±1 micrometre at a millimetre bin boundary is not a missing tree.
		if not palm_anchors.has(k):
			for near:Vector3i in palm_anchors:
				if head.distance_squared_to(palm_anchors[near])<1e-8:k=near;break
		test(palm_anchors.has(k) and not have.has(k),'unique reconstructed crown anchor')
		if palm_anchors.has(k):
			err=maxf(err,maxf(head.distance_to(palm_anchors[k]),xf.origin.distance_to(palm_feet[k])));have[k]=true
	test(have.size()==382 and err<.0001,'every açaí head & foot from true source positions')
	test(nr_fins==4,'four distinct closed buttress models')
	var tips:PackedVector3Array=w.get_meta(&'amazon_kapok_root_tips',PackedVector3Array());test(tips.size()==7,'seven terrain sample contacts supplied to ground artists')
	for i in tips.size():
		var d:=v(j.kapok_fin_rows[i]);var x:=-24.+sin(d.x)*d.y;var z:=44.+cos(d.x)*d.y
		test(tips[i].distance_to(Vector3(x,w.drawn_height(x,z),z))<.0001,'tip world position & ground height')
	if not image.is_empty():await screenshot(w,image)
	print('AMAZON_TREE_TRIAL checks=',count,' failures=',bad,' palms=',have.size(),' max_root_head_error_m=',err,' fins=',nr_fins*7,' before_unadjusted_top_max_m=',previous_max)
	w.free();quit(1 if bad else 0)
