extends SceneTree
## Says in one line per part what a place is built of, so moving code about can
## be shown to have moved nothing on the ground: every flock's instances, every
## mesh, solid and light with where it stands and what it wears, and the map of
## what stands in the soil. Compare two runs with diff.
##
##   pwsh tools/hidden.ps1 60 out.log <godot> --path . --audio-driver Dummy --rendering-method forward_plus --script res://tools/scenery/look/signature.gd ++ <out.txt> <place id>


func _initialize() -> void: run.call_deferred()


static func short(data: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	h.update(data if not data.is_empty() else PackedByteArray([0]))
	return h.finish().hex_encode().left(12)


static func worn(m: Material) -> String:
	if m == null: return '-'
	if not m is ShaderMaterial: return m.get_class() + (':' + m.albedo_color.to_html() if m is BaseMaterial3D else '')
	if m.shader == null: return 'none'
	var said: String = m.shader.resource_path.get_file()
	for p in m.shader.get_shader_uniform_list():
		var v: Variant = m.get_shader_parameter(p.name)
		if v == null or v is RID: continue
		said += ' %s=%s' % [p.name, (v.resource_path.get_file() if v is Resource else str(v))]
	return said + ('+' + worn(m.next_pass) if m.next_pass != null else '')


static func form(mesh: Mesh) -> String:
	if mesh == null: return '-'
	var n := 0
	for s in mesh.get_surface_count(): n += (mesh as ArrayMesh).surface_get_array_len(s) if mesh is ArrayMesh else 1
	return '%s %d %d %s' % [mesh.get_class(), mesh.get_surface_count(), n, mesh.get_aabb()]


func run() -> void:
	var a := OS.get_cmdline_user_args()
	var map = load('res://maps/MapCatalog.gd').create(a[1])
	map.make()
	var rows := PackedStringArray()
	for node: Node in map.find_children('*', '', true, false):
		# Names Godot makes up count the nodes made before them.
		var row := String(node.get_class())
		if not String(node.name).begins_with('@'): row += ' ' + String(node.name)
		if node is Node3D: row += ' at ' + str(map.within(node, map))
		if node is MultiMeshInstance3D and node.multimesh != null:
			var mm: MultiMesh = node.multimesh
			row += ' x%d %s [%s]' % [mm.instance_count, short(mm.buffer.to_byte_array()), form(mm.mesh)]
			if mm.mesh != null: for s in mm.mesh.get_surface_count(): row += ' {%s}' % worn(mm.mesh.surface_get_material(s))
		elif node is MeshInstance3D: row += ' [%s]' % form(node.mesh)
		if node is GeometryInstance3D: row += ' over{%s} shade%d layers%d %.0f-%.0f' % [worn(node.material_override), node.cast_shadow, node.layers, node.visibility_range_begin, node.visibility_range_end]
		if node is CollisionShape3D and node.shape is BoxShape3D: row += ' box ' + str(node.shape.size)
		rows.append(row)
	var soil = map.get('_soil') if map.get('_soil') != null else (map.dress.soil if map.get('dress') != null else null)
	if soil != null: rows.append('SOIL ' + short(soil._feet.get_data()))
	FileAccess.open(a[0], FileAccess.WRITE).store_string('\n'.join(rows) + '\n')
	print('SIGNATURE %s %d parts %s' % [a[1], rows.size(), short('\n'.join(rows).to_utf8_buffer())])
	map.free()
	quit(0)
