extends "res://tools/CheckedTree.gd"
## Original map lifecycle, with only the proposed isolated hooks installed in
## Probe. Use "-- --integrated" to require the production map to own the hooks.
## Structural tests, NOT a visual approval. RTX/PresentMon belongs to Local.
const R=preload('res://maps/photoreal/AmazonRidges.gd')
const MAP=preload('res://maps/AmazonBlackwater.gd')
class Probe extends 'res://maps/AmazonBlackwater.gd':
	func _photoreal_air(env:Environment,o:Dictionary):
		super._photoreal_air(env,o)
		preload('res://maps/photoreal/AmazonRidges.gd').sky(self,env,o)
		preload('res://maps/photoreal/AmazonRidges.gd').water_finish(water)
	func ridges(_c:Vector3,_r:float,_a0:float,_a1:float,_top:float,_hex:String,_jag:=.5,_steps:=120,_salt:=0.0)->MeshInstance3D:
		preload('res://maps/photoreal/AmazonRidges.gd').build(self);return null
	func reflect_lake(cam):
		preload('res://maps/photoreal/AmazonRidges.gd').reflect(self,cam)

var failures:=PackedStringArray()
var checks:=0
func _initialize():run.call_deferred()
func ok(v:bool,m:String)->void:
	checks+=1
	if not v:failures.append(m);push_error(m)
func profile(world)->String:
	var out:=PackedFloat32Array()
	for z in range(-82,83,3):
		for x in range(-82,83,3):
			out.append_array(PackedFloat32Array([float(world.height(x,z)),float(world.shore(x,z)),float(world.cast_blocked(Vector3(x,0,z)))]))
	var dig:=HashingContext.new();dig.start(HashingContext.HASH_SHA256);dig.update(out.to_byte_array())
	dig.update(world._trunks.to_byte_array());return dig.finish().hex_encode()
func run()->void:
	root.size=Vector2i(1920,1080)
	var integrated:bool=OS.get_cmdline_user_args().has('--integrated')
	var w=MAP.new() if integrated else Probe.new()
	w.place_id='amazon_blackwater';w.scanned=true;w.look=JSON.parse_string(FileAccess.get_file_as_string('res://maps/photoreal/amazon_blackwater.json'))
	if not integrated:
		w.look.air.merge({'hdri_sun':[R.SUN_HEIGHT,R.LIGHT_YAW],'hdri_yaw':R.SKY_YAW,'mirror_width':1280,'base_period':'day','agx':true,
			'water_size':1120.,'sky_energy':.91,'bounce':'c0c8ad','bounce_share':.19,'bounce_energy':1.21,
			'reflect_far':[.85,.86,.85],'reflect_near':[.72,.73,.72],'wave_strength':.27,'shore_foam':.05,'exposure':.94},true)
	root.add_child(w);w.make()
	var f:Node3D=w.get_node_or_null('RioNegroFloodplain')
	if f==null:ok(false,'Map entry point did not attach the floodplain');w.free();quit(1);return
	var compass:Node=w.get_node_or_null('RioNegroSkyCompass');ok(compass!=null,'Sky compass missing')
	var im:=R._image();ok(im!=null and im.get_size()==Vector2i(160,128),'Canopy envelope size')
	var geo:ArrayMesh=f.get_node('AlluvialShelf').mesh
	var arr:=geo.surface_get_arrays(0);var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
	var edges:={};var volume:=0.;var top_wrong:=0;var degenerate:=0
	for j in range(0,ix.size(),3):
		var a:=v[ix[j]];var b:=v[ix[j+1]];var c:=v[ix[j+2]]
		var normal:=(c-a).cross(b-a);volume+=a.dot(c.cross(b))/6.
		if normal.length_squared()<.0000001:degenerate+=1
		if j<(R.RINGS.size()-1)*4*R.SEG*6 and normal.y<=0:top_wrong+=1
		for k in 3:
			var q:=ix[j+k];var n:=ix[j+(k+1)%3];var key:=Vector2i(mini(q,n),maxi(q,n))
			var count:Vector2i=edges.get(key,Vector2i.ZERO)
			edges[key]=count+Vector2i(1,1 if q<n else -1)
	var bad_edge:=0
	for val:Vector2i in edges.values():
		if val!=Vector2i(2,0):bad_edge+=1
	ok(bad_edge==0 and degenerate==0 and top_wrong==0 and volume>500000.,'Shelf openness/winding/area/volume %d/%d/%d/%.2f'%[bad_edge,degenerate,top_wrong,volume])
	var seam:=0.
	for i in 4*R.SEG:seam=maxf(seam,absf(v[i].y-float(w.height(v[i].x,v[i].z))))
	ok(seam<.001,'Playable seam not exact: '+str(seam))
	var min_ch:=INF
	for k in range(-360,361,2):
		var b:=R.banks(w,float(k));min_ch=minf(min_ch,b.y-b.x)
		if absi(k)<=132:ok(absf(b.x-float(w.zf(float(k))))<.00002 and absf(b.y-float(w.zb(float(k))))<.00002,'Changed original banks')
		else:
			for fraction:float in [.16,.50,.84]:
				var z:=lerpf(b.x,b.y,fraction);ok(R.surface_height(w,im,k,z)<-1.,'Closed water channel')
	ok(min_ch>=89.,'Narrowed river '+str(min_ch))
	var rows:=R.stands(w,im,v);var buckets:=R._buckets(rows);var partial_gpu:=0
	var trees:=[0,0,0,0];var lod:=[0,0];var tri:=0;var batches:=0;var renders:=0
	var instance_bounds:=0;var overlap:=0;var cast:=0;var roots:=0;var far:=0
	var tr_min:=INF;var tr_max:=-INF;var edge_min:=INF;var contact_max:=0.;var budget_max:=0
	for node in f.get_children():
		if not node is GeometryInstance3D:ok(false,'No gameplay nodes in renderer');continue
		ok(node.layers==1 and node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,'Reflection/shadow layers')
		if not node is MultiMeshInstance3D:continue
		var mm:MultiMesh=node.multimesh;var fields:=str(node.name).split('_')
		var k:=int(fields[1]);var rich:=int(fields[2]);trees[k]+=mm.instance_count;lod[rich]+=mm.instance_count;batches+=1
		var shape:=mm.mesh as ArrayMesh;var per:=shape.surface_get_array_index_len(0)/3
		tri+=per*mm.instance_count;renders+=mm.instance_count;budget_max=maxi(budget_max,per)
		ok(shape.surface_get_material(0) is ShaderMaterial,'Null vegetation material')
		var registered:Array=buckets[Vector3i(k,rich,int(fields[3]))]
		ok(registered.size()==mm.instance_count and R._anchor(registered)==node.position,'GPU batch list mapping')
		var base_box:=shape.get_aabb()
		for i in mm.instance_count:
			var expected:Transform3D=R._local(registered[i],node.position)
			var reported:=mm.get_instance_transform(i)
			# Dummy rendering storage does not retain individual instance data;
			# test the same offsets which the build uploads and its actual
			# configured culling box. Live GPU additionally checks round trip.
			if DisplayServer.get_name()=='headless' and reported==Transform3D.IDENTITY:partial_gpu+=1
			else:ok(reported.is_equal_approx(expected),'GPU transform differs')
			var box:=expected*base_box
			if not mm.custom_aabb.encloses(box):instance_bounds+=1
			var xf:Transform3D=node.transform*expected;var p:Vector3=xf.origin;var r:=maxf(absf(p.x),absf(p.z));var q:=Vector2(p.x,p.z)
			edge_min=minf(edge_min,r);var dry:=R._shore(w,p.x,p.z);var h:=R._root_y(v,q)
			contact_max=maxf(contact_max,absf(p.y+.12-h))
			if r<=R.INNER+2.499 or r>R.OUTER-8.999 or dry<3.24:overlap+=1
			if p.y<0.:roots+=1
			if xf.basis.determinant()<=0. or not xf.is_finite():instance_bounds+=1
			if r>200.:far+=1;tr_min=minf(tr_min,h);tr_max=maxf(tr_max,h)
	print('NEGROROOT overlap ',overlap,' underwater ',roots,' bad_bounds ',instance_bounds,' placement_error_m ',contact_max,' dummy_transform_slots ',partial_gpu)
	ok(overlap==0 and roots==0 and instance_bounds==0 and contact_max<.004,'Root, open channel, negative scale or ground mismatch')
	for count:int in trees:ok(count>8,'Morphology missing')
	ok(renders>430 and renders<1500 and tri<930000 and batches<=96 and far>250,'Density or draw budget changed')
	ok(tr_max<4.8 and tr_min>=0.,'DSM stacked on top of riparian geomorphology')
	var poses:=var_to_bytes(rows);var dig:=HashingContext.new();dig.start(HashingContext.HASH_SHA256);dig.update(poses)
	var pose_sha:=dig.finish().hex_encode()
	ok(var_to_bytes(R.stands(w,im,v))==poses,'Non-deterministic stands')
	var fingerprint:=profile(w);var rng_before:int=w._construction_rng.state if w._construction_rng!=null else -1
	ok(R.build(w) and f==w.get_node('RioNegroFloodplain') and rng_before==(w._construction_rng.state if w._construction_rng!=null else -1) and profile(w)==fingerprint,'Duplicate build or gameplay mutation')
	ok(w.walk_radius==115.,'보행 반경이 115m와 다름')
	ok(w._trunks.size()==70 and w.spawn()==w.reset_point(),'나무 장애물 수 또는 시작·복귀 지점 변경')
	var modelslib:=load(R.DIR+'igapo_forms.glb') as PackedScene
	var shapes:=modelslib.instantiate();var min_volume:=INF;var sum_shapes:=0;var min_dot:=1.
	for raw in shapes.find_children('*','MeshInstance3D',true,false):
		var mesh:Mesh=raw.mesh;var ar:=mesh.surface_get_arrays(0);var sv:PackedVector3Array=ar[Mesh.ARRAY_VERTEX];var sn:PackedVector3Array=ar[Mesh.ARRAY_NORMAL];var idx:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
		var vol:=0.
		for j in range(0,idx.size(),3):
			var a:=sv[idx[j]];var b:=sv[idx[j+1]];var c:=sv[idx[j+2]]
			vol+=a.dot(c.cross(b))/6.;min_dot=minf(min_dot,(c-a).cross(b-a).normalized().dot((sn[idx[j]]+sn[idx[j+1]]+sn[idx[j+2]]).normalized()))
		min_volume=minf(min_volume,vol);sum_shapes+=1
	ok(min_volume>0. and sum_shapes==8 and min_dot>.35,'Imported glTF volume')
	shapes.free()
	var env:Environment=w.skies.env;w.hear('day','clear')
	ok(env.sky.sky_material is PanoramaSkyMaterial and w.skies._photo==env.sky.sky_material and w.skies._photo.panorama.resource_path.ends_with(R.PANO),'Actual shared weather did not learn the local sky')
	var m:ShaderMaterial=w.water.material_override
	ok(m.shader.resource_path==w.REAL_WATER and m.get_shader_parameter('absorb')==Vector3(.18,.37,.68) and m.get_shader_parameter('caustics')==0.,'Optical uniforms')
	var absorb:Vector3=m.get_shader_parameter('absorb');var murk:float=m.get_shader_parameter('murk');var clarity:float=m.get_shader_parameter('clarity')
	var sigma:=absorb*((3.-2.*murk)/clarity)
	var tr:=Vector3(exp(-.5*sigma.x),exp(-.5*sigma.y),exp(-.5*sigma.z))
	ok(absf(tr.x-.4336)<.002 and tr.x>tr.y and tr.y>tr.z,'Absorption order must be red-brown on white sand')
	if m.get_shader_parameter('reflect_far') is Vector3:
		var ref:Vector3=m.get_shader_parameter('reflect_far')
		ok(ref.z>.79 and absf(ref.z-ref.x)<.05,'Tint removes blue sky reflection')
	var ground := w._land.material_override as ShaderMaterial if is_instance_valid(w._land) else null
	var level:Variant = ground.get_shader_parameter('mirror_level') if ground != null else null
	ok(level is float and level == 0.0,'지면 반사 절단 높이가 0m와 다름')
	ok(is_instance_valid(w.mirror) and w.mirror.cull_mask == 1,'수면 반사 카메라 레이어 변경')
	ok(w.sun.directional_shadow_max_distance==72. and absf(-w.sun.rotation_degrees.x-R.SUN_HEIGHT)<.008,'Directional light and shadow range')
	ok(env.tonemap_mode==Environment.TONE_MAPPER_AGX,'Film response')
	var at_clear:=env.sky_rotation.y
	for state:Array in [['day','clear'],['dawn','rain'],['night','clear'],['day','clear']]:
		w.hear(state[0],state[1])
		for i in 2200:w.skies._process(.1);compass._process(.1)
		ok(w.skies.settled(),'Weather did not settle')
		var local:Vector3=Basis.from_euler(env.sky_rotation).inverse()*w.sun.basis.z.normalized()
		var px:=fposmod(atan2(local.x,-local.z),TAU)/TAU*2048.;var py:=acos(clampf(local.y,-1.,1.))*1024./PI
		ok(absf(px-1218.863)<.12 and absf(py-239.613)<.09,'Shader-local solar coordinates %.3f %.3f' % [px,py])
		if state[0]=='day':
			ok(is_equal_approx(at_clear,env.sky_rotation.y) and w.skies.env.sky.sky_material==w.skies._photo,'Cannot restore clear day')
		elif state[0]=='dawn':
			ok(absf(angle_difference(at_clear,env.sky_rotation.y))>.9 and is_equal_approx(m.get_shader_parameter('rain'),1.),'No dawn azimuth/rain')
	var cam:=Camera3D.new();root.add_child(cam);cam.global_position=Vector3(.6,1.97,12.6);cam.rotation=Vector3(-.08,.06,0.)
	w.reflect_lake(cam)
	ok(w.reflection.size.x==1280 and w.mirror.global_position.distance_to(cam.global_position*Vector3(1,-1,1))<.0002,'Mirror resolution/position')
	ok((-w.mirror.global_basis.z).dot((-cam.global_basis.z).bounce(Vector3.UP))>.9998,'Mirror orientation')
	print('NEGRO_HORIZON mode=%s checks=%d failures=%d roots=%d types=%s lod[far,bank]=%s batches=%d tree_tris=%d shelf_tris=%d edges=%d outward_volume=%.1fm3 min_imported_form=%.3fm3 lowest_vnormal_dot=%.4f seam_mm=%.5f root_err_mm=%.5f inner_limit=%.2fm channel_min=%.2fm outer_shelf=%.3f..%.3fm mirrors=%s shallow50=%s stands_sha=%s game_sha=%s'%
		['integrated' if integrated else 'isolated hooks',checks,failures.size(),renders,trees,lod,batches,tri,ix.size()/3,edges.size(),volume,min_volume,min_dot,seam*1000.,contact_max*1000.,edge_min,min_ch,tr_min,tr_max,w.reflection.size,tr,pose_sha,fingerprint])
	cam.free();w.free();quit(0 if failures.is_empty() else 1)
