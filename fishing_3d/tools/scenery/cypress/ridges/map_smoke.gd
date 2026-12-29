extends "res://tools/CheckedTree.gd"
## Run on the integrated CypressBayou map. This deliberately fails before
## the map owner wires the three hooks; a naked asset import is not a pass.
const GOLDEN_CONTRACT='8cd0babbd29cc89d4c239141949f3d3556acb4f2aa44b45f13c086e24fb469a0'
const LOW=preload('res://maps/photoreal/CypressRidges.gd')
var errors:=PackedStringArray()
func _initialize()->void: call_deferred('run')
func check(ok:bool, message:String)->void:
	if not ok: errors.append(message);push_error(message)
func run()->void:
	var w=load('res://maps/CypressBayou.gd').new()
	w.place_id='cypress_bayou';w.scanned=true;root.add_child(w);w.make()
	var casts:=PackedByteArray();var heights:=PackedInt32Array();var shore:=PackedInt32Array()
	for z in range(-64,65,3):
		for x in range(-64,65,3):
			casts.append(int(w.cast_blocked(Vector3(x,0,z))))
			heights.append(roundi(float(w.height(float(x),float(z)))*1000.))
			shore.append(roundi(float(w.shore(float(x),float(z)))*1000.))
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256)
	h.update(casts);h.update(heights.to_byte_array());h.update(shore.to_byte_array())
	for p:Vector3 in w._trunks: h.update(PackedInt32Array([roundi(p.x*1000.),roundi(p.y*1000.),roundi(p.z*1000.)]).to_byte_array())
	var contract:=h.finish().hex_encode()
	check(contract==GOLDEN_CONTRACT,'Changed map contact/casting contract for current map: '+contract)
	check(w.spawn().position.is_equal_approx(Vector3(.4,1.52,-1.6)) and w.spawn()==w.reset_point(),'Moved pier spawn/reset')
	check(w.walk_radius==71.0 and w._trunks.size()==110,'Walk radius or original obstacles changed')
	var group:Node3D=w.get_node_or_null('CaddoFloodplain')
	var compass:Node=w.get_node_or_null('CaddoSkyCompass')
	if group==null or compass==null or w.skies==null:
		check(false,'Integrated photoreal map did not install its floodplain and coordinated sky')
	else:
		var env:Environment=w.skies.env
		w.hear('dusk','clear')
		var photo:PanoramaSkyMaterial=env.sky.sky_material as PanoramaSkyMaterial
		check(photo!=null and photo==w.skies._photo and photo.panorama.resource_path.ends_with('autumn_field_puresky_2k.hdr'),'The clear-evening photograph did not reach the real weather setup')
		check(env.tonemap_mode==Environment.TONE_MAPPER_AGX and w.sun.directional_shadow_max_distance==72.0,'Film response/shadow range')
		var wm:ShaderMaterial=w.water.material_override
		check(wm.shader.resource_path.ends_with('WaterReal.gdshader') and is_equal_approx(wm.get_shader_parameter('lake'),1.85),'Caddo depth shader parameters missing')
		var ground := w._land.material_override as ShaderMaterial if is_instance_valid(w._land) else null
		var level:Variant = ground.get_shader_parameter('mirror_level') if ground != null else null
		check(level is float and level == 0.0,'지면 반사 절단 높이가 0m와 다름')
		check(is_instance_valid(w.mirror) and w.mirror.cull_mask == 1,'수면 반사 카메라 레이어 변경')
		check(group.get_child_count()==56,'Unexpected flooded forest batching')
		var initial:=env.sky_rotation.y; w.hear('dawn','rain')
		for i in 900: w.skies._process(.10);compass._process(.10)
		var light_dir:Vector3=Basis.from_euler(env.sky_rotation).inverse()*w.sun.basis.z.normalized()
		var hx:=fposmod(atan2(light_dir.x,-light_dir.z),TAU)/TAU*2048.0
		check(w.skies.settled() and is_equal_approx(wm.get_shader_parameter('rain'),1.0),'Weather did not reach rain')
		check(absf(angle_difference(initial,env.sky_rotation.y))>.85 and absf(hx-1230.5)<.6,'Sky did not follow the light in rain at dawn')
		print('CADDOSMOKE samples=%d trunk_obstacles=%d contract=%s roughness=%.3f sky_disc_u=%.3f failures=%d'%[casts.size(),w._trunks.size(),contract,wm.get_shader_parameter('roughness'),hx,errors.size()])
	w.free();quit(0 if errors.is_empty() else 1)
