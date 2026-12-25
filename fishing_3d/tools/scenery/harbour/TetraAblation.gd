extends SceneTree
## Forward+ only, one independent process per variant, fixed-fps 60,
## same 40-frame capture. Args: absolute output dir, A|B|C|D, sea|tetra,
## optional period:sky. A old geometry + old material, B new geometry +
## old material, C old geometry + new material, D new both. Shared water
## never modified. Repeated A gives A/A rendering drift control.
const Harbour=preload('res://maps/photoreal/Harbour.gd')
func _initialize():run.call_deferred()
static func old_tetrapod(seed_value: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 1.6
	const SIDES := 28
	for leg: Vector3 in [Vector3(0, 1, 0), Vector3(.943, -.333, 0), Vector3(-.471, -.333, .816), Vector3(-.471, -.333, -.816)]:
		var turn := Basis(Quaternion(Vector3.UP, leg.normalized()))
		var rings := []
		for r: Vector2 in [Vector2(.47, .05), Vector2(.385, .42), Vector2(.325, .80), Vector2(.275, 1.09), Vector2(.235, 1.16), Vector2(0.0, 1.165)]:
			var ring := PackedVector3Array()
			for i in SIDES:
				var a := TAU * i / SIDES
				var p := turn * Vector3(cos(a) * r.x, r.y, sin(a) * r.x)
				ring.append(p * (1.0 + .018 * noise.get_noise_3dv(p * 2.0)))
			rings.append(ring)
		for j in rings.size() - 1:
			for i in SIDES:
				var k := (i + 1) % SIDES
				tool.set_smooth_group(0 if j < 3 else j)
				for p: Vector3 in [rings[j][i], rings[j + 1][k], rings[j + 1][i], rings[j][i], rings[j][k], rings[j + 1][k]]: tool.add_vertex(p)
	tool.generate_normals()
	tool.index()
	return tool.commit()

func run():
	var a:=OS.get_cmdline_user_args()
	if a.size()<3 or not a[1] in ['A','B','C','D'] or not a[2] in ['sea','tetra']:
		printerr('Usage: -- out_dir A|B|C|D sea|tetra [period:sky]');quit(2);return
	var views:Dictionary=JSON.parse_string(FileAccess.get_file_as_string('res://tools/scenery/look/views/estuary_breakwater.json'))
	var v:Array=views[a[2]]
	DirAccess.make_dir_recursive_absolute(a[0])
	root.size=Vector2i(1920,1080)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var map=load('res://maps/MapCatalog.gd').create('estuary_breakwater')
	root.add_child(map)
	var eye:=Camera3D.new();eye.fov=70;root.add_child(eye);eye.current=true
	eye.position=Vector3(v[0][0],v[0][1],v[0][2]);eye.rotation_degrees=Vector3(v[1][0],v[1][1],v[1][2])
	var far=map.get('view_far');eye.far=maxf(420.,float(far) if far!=null else 0.)
	if a.size()>3:map.hear(a[3].get_slice(':',0),a[3].get_slice(':',1))
	for k in 4:
		var node:MultiMeshInstance3D=map.get_node('HarbourTetraWest_'+str(k) if k<3 else 'HarbourTetraEast')
		if a[1] in ['A','C']:node.multimesh.mesh=old_tetrapod(60+k)
		if a[1] in ['A','B']:node.material_override=Harbour.sea_concrete(Color('64625c' if k<3 else '66645e'),.5)
	for i in 40:
		map.reflect_lake(eye)
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(a[0].path_join(a[1]+'_'+a[2]+'.png'))
	print('TETRA ABLATION ',a[1],' ',a[2],' eye=',eye.position,' rotation=',eye.rotation_degrees,' fov=',eye.fov,' clock frame 40; compare independent fixed-fps runs')
	quit()
