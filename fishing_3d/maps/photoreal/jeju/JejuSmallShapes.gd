extends RefCounted
## Local small-scale coastal shapes. No physics, shared material edits or RNG.
const Timber := preload("res://maps/photoreal/Timber.gd")
const BUCKET_RADIUS := 0.119
const BUCKET_HEIGHT := 0.218
const HANDLE_TOP := 0.356
const HANDLE_RADIUS := 0.0035
const STAVES := 16

# Godot uses clockwise front faces. Build quads/triangles against an explicit
# outward normal so every shell is visible from outside with CULL_BACK.
static func face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, out: Vector3, smooth_center := Vector3.INF) -> void:
	var n := (c-a).cross(b-a).normalized()
	var points := [a,b,c]
	if n.dot(out) < 0.0:
		points = [a,c,b]
		n = -n
	for p: Vector3 in points:
		var normal := n
		if smooth_center != Vector3.INF:
			normal = (p-smooth_center).normalized()
		st.set_normal(normal)
		# Grain is vertical; side faces use physical circumference / height.
		if absf(n.y) > 0.8:
			st.set_uv(Vector2(p.x,p.z))
		else:
			st.set_uv(Vector2(atan2(p.z,p.x)*0.1,p.y))
		st.add_vertex(p)

static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, out: Vector3) -> void:
	face(st,a,b,c,out)
	face(st,a,c,d,out)

static func start() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st

## Three different low-frequency rounded basalt fragments. Smooth worn shoulders
## and quiet silhouettes, not per-face shards. Radius remains close to the old
## unit-mesh envelope; the existing .12*s centre offset seats them in the bed.
static func grit_mesh(kind: int) -> ArrayMesh:
	const SIDES := 12
	const RINGS := 6
	var st := start()
	var rows: Array = []
	var phase := float(kind)*2.37
	for j in range(1,RINGS):
		var latitude := -PI*0.5+PI*j/RINGS
		var row: Array[Vector3] = []
		for i in SIDES:
			var a := TAU*i/SIDES
			var r := 0.5 + 0.035*cos(3.0*a+phase)*cos(latitude) + 0.025*sin(2.0*a-latitude+phase)
			var p := Vector3(cos(a)*cos(latitude),sin(latitude),sin(a)*cos(latitude))*r
			p *= Vector3(1.0+0.06*sin(phase),0.84+0.07*cos(phase),0.94+0.05*cos(phase+1.0))
			# Chips off the columns: broken along planes, not rolled into balls.
			for q in 8:
				var way := Vector3(sin(q*2.4+phase*3.1),1.9*(q+.5)/8.0-.95,cos(q*2.4+phase*3.1)).normalized()
				var over := p.dot(way)-(.27+.11*(.5+.5*sin(q*5.3+phase*7.0)))
				if over>0.0: p -= way*over
			row.append(p)
		rows.append(row)
	var bottom := Vector3(0,-0.5*(0.84+0.07*cos(phase)),0)
	var top := -bottom
	for i in SIDES:
		var k := (i+1)%SIDES
		face(st,bottom,rows[0][i],rows[0][k],bottom,Vector3.ZERO)
		for j in rows.size()-1:
			var a: Vector3 = rows[j][i]
			var b: Vector3 = rows[j][k]
			var c: Vector3 = rows[j+1][k]
			var d: Vector3 = rows[j+1][i]
			face(st,a,b,c,a+b+c,Vector3.ZERO)
			face(st,a,c,d,a+c+d,Vector3.ZERO)
		face(st,top,rows[-1][k],rows[-1][i],top,Vector3.ZERO)
	return st.commit()

static func radial(r: float, a: float, y: float) -> Vector3:
	return Vector3(cos(a)*r,y,sin(a)*r)

# One true closed stave: tapered, with 10mm wall thickness and end grain.
static func stave(st: SurfaceTool, i: int) -> void:
	var a0 := TAU*i/STAVES+0.0014
	var a1 := TAU*(i+1)/STAVES-0.0014
	var mid := (a0+a1)*0.5
	var t := BUCKET_HEIGHT+0.0017*sin(i*3.9)
	var a := radial(0.091,a0,0.004)
	var b := radial(0.091,a1,0.004)
	var c := radial(BUCKET_RADIUS,a1,t)
	var d := radial(BUCKET_RADIUS,a0,t)
	var e := radial(0.081,a0,0.004)
	var f := radial(0.081,a1,0.004)
	var g := radial(BUCKET_RADIUS-0.010,a1,t)
	var h := radial(BUCKET_RADIUS-0.010,a0,t)
	var n := radial(1,mid,0)
	quad(st,a,b,c,d,n)
	quad(st,e,h,g,f,-n)
	quad(st,d,c,g,h,Vector3.UP)
	quad(st,a,e,f,b,Vector3.DOWN)
	quad(st,a,d,h,e,-radial(1,a0+PI/2.0,0))
	quad(st,b,f,g,c,radial(1,a1+PI/2.0,0))

## Closed annulus, inner and outer side plus top/bottom.
static func ring(st: SurfaceTool, outer: float, inner: float, low: float, high: float, sides := 48) -> void:
	for i in sides:
		var a := TAU*i/sides
		var b := TAU*(i+1)/sides
		var n := radial(1,(a+b)/2.0,0)
		var ol := radial(outer,a,low)
		var oright := radial(outer,b,low)
		var oh := radial(outer,a,high)
		var ohr := radial(outer,b,high)
		var il := radial(inner,a,low)
		var ir := radial(inner,b,low)
		var ih := radial(inner,a,high)
		var ihr := radial(inner,b,high)
		quad(st,ol,oright,ohr,oh,n)
		quad(st,il,ih,ihr,ir,-n)
		quad(st,oh,ohr,ihr,ih,Vector3.UP)
		quad(st,ol,il,ir,oright,Vector3.DOWN)

static func base(st: SurfaceTool) -> void:
	for i in 48:
		var a := TAU*i/48
		var b := TAU*(i+1)/48
		var ol := radial(0.086,a,0)
		var rr := radial(0.086,b,0)
		var hi := radial(0.086,a,0.012)
		var hr := radial(0.086,b,0.012)
		quad(st,ol,rr,hr,hi,radial(1,(a+b)/2,0))
		face(st,Vector3.ZERO,ol,rr,Vector3.DOWN)
		face(st,Vector3(0,0.012,0),hi,hr,Vector3.UP)

## The handle is a capped tubular arch; ends are buried in the lateral
## ferrule holes (through the wall thickness, not free in space).
static func handle(st: SurfaceTool) -> void:
	const STEPS := 32
	const SIDES := 8
	var rows: Array = []
	for j in STEPS+1:
		var a := PI*j/STEPS
		var center := Vector3(0.111*cos(a),0.186+0.17*sin(a),0)
		var tangent := Vector3(-0.111*sin(a),0.17*cos(a),0).normalized()
		var normal := tangent.cross(Vector3.BACK).normalized()
		var row: Array[Vector3] = []
		for k in SIDES:
			var b := TAU*k/SIDES
			row.append(center+HANDLE_RADIUS*(cos(b)*normal+sin(b)*Vector3.BACK))
		rows.append(row)
	for j in STEPS:
		for k in SIDES:
			var i := (k+1)%SIDES
			var a: Vector3 = rows[j][k]
			var b: Vector3 = rows[j][i]
			var c: Vector3 = rows[j+1][i]
			var d: Vector3 = rows[j+1][k]
			var center := Vector3(0.111*cos(PI*(j+0.5)/STEPS),0.186+0.17*sin(PI*(j+0.5)/STEPS),0)
			quad(st,a,b,c,d,(a+b+c+d)*0.25-center)
	for j in [0,STEPS]:
		var end := Vector3(0.111*cos(PI*j/STEPS),0.186,0)
		for k in SIDES:
			face(st,end,rows[j][k],rows[j][(k+1)%SIDES],Vector3.DOWN)

static func bucket_meshes() -> Dictionary:
	var wood := start()
	base(wood)
	for i in STAVES:
		stave(wood,i)
	var iron := start()
	# Match the local radius at the upper and lower bands, slightly bedded
	# into the staves to remove light gaps without adding false metal walls.
	ring(iron,0.096,0.087,0.012,0.026)
	ring(iron,0.118,0.109,0.185,0.199)
	handle(iron)
	return {"wood": wood.commit(), "iron": iron.commit()}

static func place_bucket(world, at: Vector3, yaw: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = "JejuBaitBucket"
	# Identical original scenery settling: original .366970852 width scaled
	# .36/.54986237; use original sampled radius and same supplied origin.
	var reach := 0.366970852*0.36/0.54986237*0.4
	for i in 8:
		var a := TAU*i/8
		at.y = minf(at.y,world.height(at.x+cos(a)*reach,at.z+sin(a)*reach))
	world.add_child(pivot)
	pivot.position = at
	pivot.rotation.y = yaw
	var meshes := bucket_meshes()
	for kind in ["wood","iron"]:
		var node := MeshInstance3D.new()
		node.name = kind
		node.mesh = meshes[kind]
		node.material_override = Timber.finish("rough_wood" if kind=="wood" else "rusty_metal_02",3.2 if kind=="wood" else 4.0,Color("b8a58d") if kind=="wood" else Color("77716b"),0.87 if kind=="wood" else 0.78)
		if kind == "iron":
			node.material_override.metallic = 0.64
		node.visibility_range_end = 95.0
		node.visibility_range_end_margin = 4.0
		pivot.add_child(node)
	return pivot
