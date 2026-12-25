extends SceneTree
## Structural gate only; never substitutes for same-camera RTX sky/water/trees.
const LOW := preload('res://maps/photoreal/CypressRidges.gd')
var errors := PackedStringArray()

func _initialize() -> void:
	call_deferred('_run')

func check(ok:bool, message:String) -> void:
	if not ok:
		errors.append(message)
		push_error(message)

func _run() -> void:
	var start:=Time.get_ticks_usec()
	var map=load('res://maps/CypressBayou.gd').new()
	map.place_id='cypress_bayou';map.scanned=true
	map.noise.seed=4417;map.noise.frequency=.05
	map.add_child(map.sun);map.add_child(map.reflection);map.reflection.add_child(map.mirror)
	var im:=LOW._image()
	if im==null:
		check(false,'Missing CPU elevation image');map.free();quit(1);return
	var heights:=[];var root_hash:=''
	var rows:=LOW.stands(map,im)
	var r2:=LOW.stands(map,im)
	var bytes:=var_to_bytes(rows)
	var dig:=HashingContext.new();dig.start(HashingContext.HASH_SHA256);dig.update(bytes);root_hash=dig.finish().hex_encode()
	check(var_to_bytes(r2)==bytes,'Tree poses changed on a repeat build')
	var seeds:=[0,0,0,0];var bands:=[0,0,0];var tiers:=[0,0]
	var min_origin:=INF;var min_o:=INF;var min_water:=INF;var lo:=INF;var hi:=-INF
	var gap_min:=INF;var edge_max:=0.0;var seen:=[]
	var eye:=Vector3(.4,2.52,-1.6)
	for i in 24: seen.append(0.0)
	for row:Array in rows:
		var t:Transform3D=row[2];var p:=t.origin;var edge:=maxf(absf(p.x),absf(p.z))
		var f:=Vector2(p.x-eye.x,p.z-eye.z)
		var b:=int(floor(fposmod(atan2(f.x,-f.y),TAU)*24.0/TAU))%24
		var at_top:=rad_to_deg(atan2(p.y+float(row[4])-eye.y,f.length()))
		seen[b]=maxf(float(seen[b]),at_top)
		seeds[int(row[0])]+=1;bands[int(row[3])]+=1;tiers[int(row[1])]+=1
		min_origin=minf(min_origin,Vector2(p.x,p.z).length());min_o=minf(min_o,edge)
		var ground:=LOW.ground_at(map,im,p.x,p.z)
		min_water=minf(min_water,p.y);lo=minf(lo,ground);hi=maxf(hi,ground)
		check(absf(ground-p.y-.07)<.002,'floating root')
		if row[3]==0 and p.z< -100.0: gap_min=minf(gap_min,absf(p.x-LOW._river_axis(p.z)))
		check(t.basis.determinant()>0. and t.is_finite(),'Invalid grove transform')
	check(min_origin>map.walk_radius+25.,'Grove entered playable space')
	check(min_o>=102. and min_water>=.10,'Negative mirror-bank root')
	check(gap_min>=22.99,'Open-channel window encroachment')
	for side in 4:
		for i in LOW.SEGMENTS+1:
			var at:=LOW._edge(side,float(i)*2.0/LOW.SEGMENTS-1.,LOW.INNER)
			edge_max=maxf(edge_max,absf(LOW.ground_at(map,im,at.x,at.y)-float(map.height(at.x,at.y))))
	check(edge_max<.001,'Playable square seam >1 mm')
	var built:=LOW.build(map);check(built,'Entry point did not attach')
	var tree:Node=map.get_node_or_null('CaddoFloodplain');var batches:=0;var tri:=0;var apr_tri:=0;var wrong:=0;var counted:=0
	if tree:
		for node in tree.get_children():
			check(node.layers==1,'Backdrop must reflect actual 3D shapes')
			check(node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,'Far geometry casts local shadows')
			if node is MultiMeshInstance3D:
				batches+=1
				var mm:MultiMesh=node.multimesh;counted+=mm.instance_count
				for s in mm.mesh.get_surface_count(): tri+=mm.mesh.surface_get_array_index_len(s)*mm.instance_count/3
			elif node is MeshInstance3D:
				var mesh:ArrayMesh=node.mesh; var arrays:=mesh.surface_get_arrays(0)
				var ix:PackedInt32Array=arrays[Mesh.ARRAY_INDEX];var vs:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
				apr_tri+=ix.size()/3
				for j in range(0,ix.size(),3):
					var n:Vector3=(vs[ix[j+1]]-vs[ix[j]]).cross(vs[ix[j+2]]-vs[ix[j]])
					if not n.is_finite() or n.y>=-.0001: wrong+=1
			else: check(false,'Unexpected body or collision')
	check(counted==rows.size(),'Batched roots were lost')
	check(wrong==0 and apr_tri==16000,'Ground winding, seam or unexpected geometry changed')
	check(batches>0 and batches<=64,'Grove draw budget exceeded')
	check(tri<1300000,'Whole-landscape triangle budget exceeded')
	for n:int in seeds: check(n>=6,'Ecological stand missing')
	for n:float in seen: check(n>1.0 and n<18.0,'Unnatural hole or mountain above the horizon')
	var wet:=MeshInstance3D.new();wet.material_override=ShaderMaterial.new()
	wet.material_override.shader=load('res://maps/photoreal/WaterReal.gdshader');LOW.water_finish(wet)
	check(wet.material_override.get_shader_parameter('lake')==1.85,'Local water state missing')
	var env:=Environment.new();env.sky=Sky.new();LOW.sky(map,env,{})
	check(env.sky.sky_material is PanoramaSkyMaterial and env.sky.sky_material.panorama!=null,'Panorama not loaded')
	check(-map.sun.rotation_degrees.x>=26 and absf(-map.sun.rotation_degrees.x-29.0918)<.01,'Sun/sky altitude mismatch')
	# The map's GPU analyser photographs the actual result; this tests the
	# source-data geometry using Godot's exact orientation conventions.
	# See sky.glsl:207-213 and sky.cpp:1408-1414 at 4.6.1.
	var light_dir:Vector3=Basis.from_euler(env.sky_rotation).inverse()*map.sun.basis.z.normalized()
	var hx:=fposmod(atan2(light_dir.x,-light_dir.z),TAU)/TAU*2048.0
	var hy:=acos(clampf(light_dir.y,-1.,1.))/PI*1024.0
	check(absf(hx-1230.5)<.6 and absf(hy-346.5)<.6,'Sun no longer points to the HDR disc')
	print('CADDOSKY source_pixel=(1230.5,346.5) projected_pixel=(%.3f,%.3f) hdr_yaw=%.3f light_elevation=%.3f'%[hx,hy,LOW.SKY_YAW,-map.sun.rotation_degrees.x])
	# Actual local follower for every inherited light yaw, not just base dusk.
	var local_sky=map.get_node('CaddoSkyCompass')
	for turn in [-96.,-34.,0.,62.,158.]:
		map.sun.rotation_degrees.y=turn
		local_sky._process(0.)
		var pos:Vector3=Basis.from_euler(env.sky_rotation).inverse()*map.sun.basis.z.normalized()
		var xi:=fposmod(atan2(pos.x,-pos.z),TAU)/TAU*2048.0
		check(absf(xi-1230.5)<.6,'Moving sun lost at %.1f degrees'%turn)
	map.sun.rotation_degrees.y=LOW.SUN_YAW;local_sky._process(0.)
	check(wet.material_override.get_shader_parameter('absorb')==Vector3(.36,.41,.80),'Tea-water absorption missing')
	for val:float in seen: heights.append(snappedf(val,.1))
	print('CADDOBACK roots=%d species=%s bands=%s detail[far,grove]=%s nodes=%d tree_tris=%d apron=%d source_center=%.2fm origin_clearance=%.2fm sill=%.2f..%.2fm min_root_y=%.3fm aperture=%.2fm seam=%.6fm sky_profile=%s pose_sha=%s CPU_check_ms=%.1f failures=%d'%[rows.size(),seeds,bands,tiers,batches,tri,apr_tri,LOW._survey(im,0,0)+LOW.DATUM,min_origin,lo,hi,min_water,gap_min,edge_max,heights,root_hash,(Time.get_ticks_usec()-start)/1000.0,errors.size()])
	wet.free();map.free()
	quit(0 if errors.is_empty() else 1)
