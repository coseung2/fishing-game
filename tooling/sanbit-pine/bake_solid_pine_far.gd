extends SceneTree
## Standalone offscreen bake from the actual closed Sanbit mid-distance mesh.
## Run under Godot 4.6.1 Forward+; no external textures, camera input or game state.
const Kit := preload("res://maps/photoreal/NatureKit.gd")
class StillAir:
	extends Node3D
	func windy(material: ShaderMaterial) -> void:
		material.set_shader_parameter("gust",0.0)

const ROOT:=Vector3(-0.002725,0.0,0.001169)
const STEM:=Vector3(0.852820,12.0,0.320960)
const FIT_WIDTH:=0.57/13.662011
const FIT_HEIGHT:=1.0/18.088177
const SCREEN:=Vector2i(384,576)
const VIEW_COUNT:=12
const ELEVATION_DEGREES:=[-18.0,-5.0,12.0,52.0]
const VIEW_H:=1.14
const CENTER:=0.48
var failed:=false


func _initialize() -> void:
	call_deferred("_bake")


func _capture_material(base: ShaderMaterial, leaf: bool, mode: String) -> ShaderMaterial:
	var code:=base.shader.code
	var signature := "ALBEDO = COLOR.rgb;" if leaf else "ALBEDO = c.rgb * COLOR.rgb * tint.rgb;"
	var mode_line := "render_mode cull_back;" if leaf else "render_mode cull_disabled;"
	if code.count(signature)!=1 or code.count(mode_line)!=1:
		return null
	code=code.replace(mode_line,mode_line.replace(";",", unshaded;"))
	var append:=""
	match mode:
		"albedo":
			pass
		"material":
			append="\n\tALBEDO = vec3(COLOR.a);" if leaf else "\n\tALBEDO = vec3(0.0);"
		"normal":
			append="""
	vec2 xy = texture(relief, UV).rg * 2.0 - 1.0;
	vec3 nm = vec3(xy, sqrt(max(0.0, 1.0-dot(xy, xy))));
	vec3 raw_n = normalize(NORMAL);
	vec3 raw_t = normalize(TANGENT);
	vec3 raw_b = normalize(BINORMAL);
	if (!FRONT_FACING) { raw_n = -raw_n; }
	vec3 mapped = normalize(raw_t*nm.x + raw_b*nm.y + raw_n*nm.z);
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * normalize(mix(raw_n, mapped, relief_strength)));
	vec3 encoded = clamp(n * 0.5 + 0.5, vec3(0.0), vec3(1.0));
	// The 8-bit readback is display-sRGB. Invert that conversion so the
	// encoded blue/green/red vector in the raw PNG is unsigned linear data.
	ALBEDO = mix(encoded/12.92, pow((encoded+0.055)/1.055,vec3(2.4)), greaterThan(encoded,vec3(0.04045)));"""
	if mode=="normal" and leaf:
		append="""
	vec3 n = normalize(mat3(INV_VIEW_MATRIX) * NORMAL);
	vec3 encoded = clamp(n * 0.5 + 0.5, vec3(0.0), vec3(1.0));
	ALBEDO = mix(encoded/12.92, pow((encoded+0.055)/1.055,vec3(2.4)), greaterThan(encoded,vec3(0.04045)));"""
	if not append.is_empty():
		code=code.replace(signature,signature+append)
	var sh:=Shader.new()
	sh.code=code
	var mat:=base.duplicate(false) as ShaderMaterial
	mat.shader=sh
	for uniform in base.shader.get_shader_uniform_list():
		var key: String=uniform.name
		var v=base.get_shader_parameter(key)
		if v!=null: mat.set_shader_parameter(key,v)
	mat.set_shader_parameter("gust",0.0)
	return mat


func _bake() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty() or RenderingServer.get_current_rendering_method()!="forward_plus":
		printerr("Run in Forward+ with -- output-directory.")
		quit(2)
		return
	var out:=args[0]
	var kit:=load("res://maps/photoreal/NatureKit.gd") as Script
	var p: Array=kit.mesh("pine")
	if p.size()!=2:
		quit(3)
		return
	var stage := StillAir.new()
	var shape := Kit.ForestNearLod._opaque_pine_meshes(stage,p[0],false)
	if shape.size()!=2:
		stage.free()
		quit(6)
		return
	var source := shape[0]
	var import_xf: Transform3D=p[1]
	var viewport:=SubViewport.new()
	viewport.size=SCREEN
	viewport.own_world_3d=true
	viewport.transparent_bg=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d=Viewport.MSAA_DISABLED
	root.add_child(viewport)
	var world:=WorldEnvironment.new()
	var env:=Environment.new()
	env.background_mode=Environment.BG_CLEAR_COLOR
	env.ambient_light_source=Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode=Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure=1.0
	world.environment=env
	viewport.add_child(world)
	var cam:=Camera3D.new()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect=Camera3D.KEEP_HEIGHT
	cam.size=VIEW_H
	cam.near=0.03
	cam.far=12.
	viewport.add_child(cam)
	cam.make_current()
	var tree:=MeshInstance3D.new()
	tree.mesh=source
	tree.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ax:=Basis(Quaternion((STEM-ROOT).normalized(),Vector3.UP))
	var align:=Transform3D(ax,-(ax*ROOT))
	var fit:=Transform3D(Basis.from_scale(Vector3(FIT_WIDTH,FIT_HEIGHT,FIT_WIDTH)),Vector3.ZERO)*align*import_xf
	tree.transform=fit
	viewport.add_child(tree)
	var mats: Dictionary={}
	for mode in ["albedo","normal","material"]:
		var bark:=_capture_material(source.surface_get_material(0),false,mode)
		var leaves:=_capture_material(source.surface_get_material(1),true,mode)
		if bark==null or leaves==null:
			quit(4)
			return
		mats[mode]=[bark,leaves]
	var receipt: Array[Dictionary]=[]
	for mode in ["albedo","normal","material"]:
		tree.set_surface_override_material(0,mats[mode][0])
		tree.set_surface_override_material(1,mats[mode][1])
		for row in ELEVATION_DEGREES.size():
			var pitch:=deg_to_rad(ELEVATION_DEGREES[row])
			for i in VIEW_COUNT:
				var angle:=TAU*i/float(VIEW_COUNT)
				var at:=Vector3(0.,CENTER,0.)
				var bearing:=Vector3(sin(angle)*cos(pitch),sin(pitch),cos(angle)*cos(pitch))
				cam.look_at_from_position(at+bearing*4.0,at)
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var img:=viewport.get_texture().get_image()
				var name:="%s_%02d.png" % [mode,row*VIEW_COUNT+i]
				if img==null or not img.detect_alpha() or img.save_png(out.path_join(name))!=OK:
					printerr("BAKE missing coverage or PNG: ",name)
					failed=true
				receipt.append({"file":name,"azimuth":rad_to_deg(angle),"pitch":ELEVATION_DEGREES[row],"camera":str(cam.global_transform),"format":img.get_format()})
				print("PINE_BAKE ",name)
	var status:=FileAccess.open(out.path_join("receipt.json"),FileAccess.WRITE)
	status.store_string(JSON.stringify({
		"frames":receipt,"fit":str(fit),"mid_geometry_sha256":FileAccess.get_sha256("res://assets/photoreal/nature/sanbit_solid_pine.sbpine"),"wood_source_sha256":FileAccess.get_sha256("res://assets/photoreal/nature/pine.glb"),"source_piece":"#190 bark and the same actual solid Sanbit mid crown loaded by NatureKit",
		"width":SCREEN.x,"height":SCREEN.y,"vertical_span":VIEW_H,"center_y":CENTER,"views":VIEW_COUNT*ELEVATION_DEGREES.size(),"pitch_degrees":ELEVATION_DEGREES,
		"renderer":RenderingServer.get_current_rendering_method(),"unshaded_pbr_channels":true,"failed":failed},"  ")+"\n")
	status.close()
	viewport.free()
	stage.free()
	await process_frame
	quit(1 if failed else 0)
