extends RefCounted
## Height-indexed trunk centre and radius for the photoscanned trees.
## The planted tree keeps its scan's own bend and lean; a fixed vertical
## cylinder cuts a leaning trunk, so the bark shader reads this table instead.
const DIR := "res://assets/photoreal/trees/"
const SAMPLES := 64
const STEP := 0.25
## Branch stubs stay this far (metres) outside the measured trunk surface.
const STUB := 0.20

static var _profiles := {}
static var _luts := {}

static func _read(id:String)->Dictionary:
	if _profiles.has(id): return _profiles[id]
	var scene:Node=load(DIR + id + ".glb").instantiate()
	var mi:=scene.find_child("l0",true,false) as MeshInstance3D
	var mesh:ArrayMesh=mi.mesh
	var pts:=PackedVector3Array()
	for s in mesh.get_surface_count():
		var mat:=mesh.surface_get_material(s)
		if mat==null or not str(mat.resource_name).begins_with("bark"): continue
		var arr:=mesh.surface_get_arrays(s)
		var vs:Variant=arr[Mesh.ARRAY_VERTEX]
		if vs is PackedVector3Array: pts.append_array(vs)
	var height:=mesh.get_aabb().end.y
	scene.free()
	var n:=int(ceil(height / STEP)) + 1
	var centers:Array[Vector2]=[]
	var radii:Array[float]=[]
	var band_n:Array[int]=[]
	var center:=Vector2.ZERO
	var rad:=0.35
	for i in n:
		var y:=float(i) * STEP
		var cand:Array[Vector2]=[]
		for wideness in [maxf(.40, rad + .08), .75, 1.20]:
			cand.clear()
			for p:Vector3 in pts:
				if absf(p.y - y) > .16: continue
				var q:=Vector2(p.x, p.z)
				if q.distance_to(center) <= wideness: cand.append(q)
			if cand.size() >= 5: break
		if cand.is_empty():
			centers.append(center); radii.append(rad); band_n.append(0)
			continue
		var xs:Array[float]=[]
		var zs:Array[float]=[]
		for q in cand:
			xs.append(q.x); zs.append(q.y)
		xs.sort(); zs.sort()
		center=Vector2(xs[xs.size() / 2], zs[zs.size() / 2])
		var ds:Array[float]=[]
		for q in cand: ds.append(q.distance_to(center))
		ds.sort()
		rad=clampf(ds[mini(ds.size() - 1, int(ds.size() * .75))], .18, .34)
		centers.append(center); radii.append(rad); band_n.append(cand.size())
	# Smooth the axis a little so branch knots do not jog the cut line.
	var smooth:Array[Vector2]=centers.duplicate()
	for i in centers.size():
		var a:=centers[maxi(0, i - 1)]
		var b:=centers[i]
		var c:=centers[mini(centers.size() - 1, i + 1)]
		smooth[i]=(a + b * 2.0 + c) * .25
	var prof:={"height":height,"centers":smooth,"raw_centers":centers,"radii":radii,"bands":band_n,"verts":pts}
	_profiles[id]=prof
	return prof

static func height(id:String)->float:
	return float(_read(id).height)
static func center_at(id:String,y:float)->Vector2:
	var p:=_read(id)
	var f:=clampf(y / float(p.height), 0.0, 1.0) * float((p.centers as Array).size() - 1)
	var i:=int(floorf(f)); var j:=mini(i + 1, (p.centers as Array).size() - 1)
	return (p.centers as Array)[i].lerp(p.centers[j], f - float(i))
static func radius_at(id:String,y:float)->float:
	var p:=_read(id)
	var f:=clampf(y / float(p.height), 0.0, 1.0) * float((p.radii as Array).size() - 1)
	var i:=int(floorf(f)); var j:=mini(i + 1, (p.radii as Array).size() - 1)
	return lerpf(float((p.radii as Array)[i]), float((p.radii as Array)[j]), f - float(i))
static func bark_vertices(id:String)->PackedVector3Array:
	return _read(id).verts
static func bands(id:String)->Array:
	return _read(id).bands

## 64x1 RGBAF strip: R,G stem centre raw x,z; B trunk radius raw; A 1.
static func lut(id:String)->Texture2D:
	if _luts.has(id): return _luts[id]
	var p:=_read(id)
	var img:=Image.create(SAMPLES, 1, false, Image.FORMAT_RGBAF)
	for k in SAMPLES:
		var t:=float(k) / float(SAMPLES - 1)
		var y:=t * float(p.height)
		var c:=center_at(id, y)
		img.set_pixel(k, 0, Color(c.x, c.y, radius_at(id, y), 1.0))
	var tex:=ImageTexture.create_from_image(img)
	_luts[id]=tex
	return tex
