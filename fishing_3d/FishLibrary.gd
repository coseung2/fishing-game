extends RefCounted
static var cache={}
static var scans=JSON.parse_string(FileAccess.get_file_as_string('res://specimens/index.json'))
static func add_research(catalog):
	for data in scans:
		var fish=catalog[1].duplicate(true)
		var num=data.uid.left(6).hex_to_int()
		fish.erase('pack')
		fish.erase('max_cm')
		fish.scan=data.uid
		fish.name=data.title.split('🐟')[-1].strip_edges().left(33)
		if fish.name.is_empty() or fish.name.begins_with('CC0'): fish.name='표본 '+data.uid.left(7)
		fish.species_id='study_'+data.uid
		fish.length_cm=12+num%73
		fish.difficulty=18+num%22
		fish.pattern=['side','dash','dive','pattern_shift'][num%4]
		fish.baits=[['worm','shrimp','lure'][num%3]]
		catalog.append(fish)
static func load_model(key,scan):
	if cache.has(key): return cache[key]
	var file=FileAccess.open(('res://specimens/' if scan else 'res://shoal/')+key+'.bin',FileAccess.READ)
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	var texture=null
	if scan:
		var nv=file.get_32()
		var nf=file.get_32()
		var points=file.get_buffer(nv*12).to_vector3_array()
		var rgb=file.get_buffer(nv*3)
		var indices=file.get_buffer(nf*6)
		var colors=PackedColorArray()
		var faces=PackedInt32Array()
		var uv=PackedVector2Array()
		for i in nv:
			colors.append(Color8(rgb[i*3],rgb[i*3+1],rgb[i*3+2]))
			uv.append(Vector2(points[i].x+.5,.5-points[i].y))
		for i in nf*3: faces.append(indices.decode_u16(i*2))
		arrays[Mesh.ARRAY_VERTEX]=points
		arrays[Mesh.ARRAY_TEX_UV]=uv
		arrays[Mesh.ARRAY_COLOR]=colors
		arrays[Mesh.ARRAY_INDEX]=faces
	else:
		arrays[Mesh.ARRAY_VERTEX]=file.get_buffer(file.get_32()).to_vector3_array()
		arrays[Mesh.ARRAY_TEX_UV]=file.get_buffer(file.get_32()).to_vector2_array()
		arrays[Mesh.ARRAY_INDEX]=file.get_buffer(file.get_32()).to_int32_array()
		var image=Image.new()
		var error=image.load_webp_from_buffer(file.get_buffer(file.get_32()))
		if error!=OK: push_error('Fish atlas: '+key)
		image.generate_mipmaps()
		texture=ImageTexture.create_from_image(image)
	var raw=ArrayMesh.new()
	raw.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var st=SurfaceTool.new()
	st.create_from(raw,0)
	st.generate_normals()
	if cache.size()>=12: cache.erase(cache.keys()[0])
	cache[key]=[st.commit(),texture]
	return cache[key]
