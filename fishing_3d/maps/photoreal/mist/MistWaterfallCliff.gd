extends RefCounted
## Visual granite masses on the existing waterfall collision face. No terrain
## or physics edits. The BankFace remains as recessed crack substrate and the
## front slabs continue upstream into the original hill.
const CELL := 0.25
const BACK := 5.0
const STREAMS := [[-0.20,2.5],[-2.05,0.95],[1.75,1.15]]

static func _front_grid(mesh: Mesh, grid: Dictionary) -> void:
	var ar := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
	for p in points:
		var k := Vector2i(floori(p.x/CELL),floori(p.y/CELL))
		grid[k] = maxf(grid.get(k,-INF),p.z)
	# Include samples in broad triangular faces: a vertex-only lookup would
	# miss the interior of the new plate and allow the water to cut into it.
	var ix: PackedInt32Array = ar[Mesh.ARRAY_INDEX] if ar[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
	if points.size()>10000: return # original 7.5cm grid already dense
	var count := ix.size() if not ix.is_empty() else points.size()
	for t in range(0,count,3):
		var a := points[ix[t] if not ix.is_empty() else t]
		var b := points[ix[t+1] if not ix.is_empty() else t+1]
		var c := points[ix[t+2] if not ix.is_empty() else t+2]
		var steps := maxi(1,ceili(maxf(a.distance_to(b),maxf(b.distance_to(c),c.distance_to(a)))/CELL))
		for i in steps+1:
			for j in steps-i+1:
				var p := a+(b-a)*float(i)/steps+(c-a)*float(j)/steps
				var k := Vector2i(floori(p.x/CELL),floori(p.y/CELL))
				grid[k] = maxf(grid.get(k,-INF),p.z)

static func _near(grid: Dictionary, x: float, y: float, radius: int = 1) -> float:
	var key := Vector2i(floori(x/CELL),floori(y/CELL))
	var z := -INF
	for i in range(-radius,radius+1):
		for j in range(-radius,radius+1):
			z=maxf(z,grid.get(key+Vector2i(i,j),-INF))
	return z

static func _tri(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,inside: Vector3) -> void:
	var n := (c-a).cross(b-a).normalized()
	var order := [a,b,c]
	if n.dot((a+b+c)/3.0-inside)<0.0:
		n=-n
		order=[a,c,b]
	for p: Vector3 in order:
		st.set_normal(n)
		st.set_color(Color(0.82,0.0,0.0))
		st.set_uv(Vector2(p.x,p.y))
		st.add_vertex(p)

static func _quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,inside: Vector3) -> void:
	_tri(st,a,b,c,inside)
	_tri(st,a,c,d,inside)

## Each plate's front is one broad plane with broken/bevelled perimeter.
## The rear is a full polygon, 5m uphill and sunk below the existing height.
static func _plate(world,st: SurfaceTool,grid: Dictionary,x: float,y: float,sx: float,sy: float,k: int,limit: float) -> bool:
	var z := _near(grid,x,y,2)
	if not is_finite(z): return false
	var center := Vector3(x,y,minf(z+0.10,limit))
	var front: Array[Vector3]=[]
	var shoulder: Array[Vector3]=[]
	var rear: Array[Vector3]=[]
	# Irregular octagonal plate, consistent diagonal geological dip rather
	# than a rectangular retaining wall. Dominant face 1–3m across.
	var edges := [Vector2(-0.52,-0.31),Vector2(-0.31,-0.52),Vector2(0.30,-0.46),Vector2(0.49,-0.23),Vector2(0.48,0.34),Vector2(0.17,0.51),Vector2(-0.33,0.46),Vector2(-0.54,0.19)]
	var angle := 0.13+0.07*sin(k*1.71)
	var slope := 0.08*sin(k*2.19)
	for q: Vector2 in edges:
		var u:=q*Vector2(sx,sy)
		u.y+=u.x*angle
		var a:=center+Vector3(u.x*0.86,u.y*0.86,slope*u.x+0.055*u.y)
		a.z=minf(a.z,limit)
		front.append(a)
		shoulder.append(center+Vector3(u.x,u.y,minf(a.z-0.16,limit)-center.z))
	# True connection: rear ring uppermost sample embedded in terrain, then
	# shift as a single shell rather than collapsing individual vertices.
	var bury:=0.0
	for p in shoulder:
		bury=maxf(bury,p.y-float(world.height(p.x,p.z-BACK))+0.18)
	for p in shoulder:
		rear.append(p+Vector3(0,-bury,BACK*-1.0))
	var inside:=center+Vector3(0,-bury*0.5,-BACK*.5)
	for i in 8:
		var j:=(i+1)%8
		_tri(st,center,front[i],front[j],inside)
		_quad(st,front[i],shoulder[i],shoulder[j],front[j],inside)
		_quad(st,shoulder[i],rear[i],rear[j],shoulder[j],inside)
	for i in range(1,7):
		_tri(st,rear[0],rear[i],rear[i+1],inside)
	return true

static func build(world,face: MeshInstance3D,center_x: float,fall_z: float,foot: Array,high: PackedFloat32Array) -> Dictionary:
	var grid: Dictionary={}
	_front_grid(face.mesh,grid)
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count:=0
	var limit:=fall_z+3.45 # Never move in front of the existing cast boundary.
	var left:float=foot[0][0].x
	var right:float=foot[-1][0].x
	for row in 5:
		var x:=left+0.8+0.9*float(row%2)
		var serial:=0
		while x<right-0.65:
			var k:=row*211+serial
			var sx:=1.45+1.38*(0.5+0.5*sin(k*1.97+2.1))
			var sy:=1.45+0.72*(0.5+0.5*sin(k*2.51+1.0))
			var y:=-0.2+row*1.70+(x-center_x)*0.11+0.16*sin(k*2.61)
			var t:=clampf((x-left)/(right-left),0,0.9999)*(high.size()-1)
			var j:=floori(t)
			var top:=lerpf(high[j],high[j+1],t-j)
			# Break up the upper silhouette, with irregular terminating
			# courses, without rebuilding the original terrain shape.
			if y<top-0.25 and y>-1.05:
				sy=minf(sy,2.0*(top-y+0.10))
				if sy>0.9 and _plate(world,st,grid,x,y,sx,sy,k,limit): count+=1
			x+=sx*0.92
			serial+=1
	var mesh:=st.commit()
	var node:=MeshInstance3D.new()
	node.name="MistGraniteMass"
	node.mesh=mesh
	# Original scan/shader stays owned by the map/material pass.
	node.material_override=face.material_override
	node.gi_mode=GeometryInstance3D.GI_MODE_STATIC
	world.add_child(node)
	_front_grid(mesh,grid)
	return {"grid":grid,"mesh":node,"plates":count}

# Cut the crest into irregular actual tongues instead of one broad
# transparent sheet at the lip. The inward cuts taper to the exact old
# vertices below row 5; the trajectory, stone clearance and feet remain.
static func _crest_point(points:Array,i:int,j:int,side:float,stream_id:int)->Array:
	var a:Array=points[i][j];var b:Array=points[i+1][j]
	var t:=clampf(float(j)/5.,0.,1.)
	var fade:=1.-smoothstep(.2,1.,t)
	var left:=fade*(.14+.11*sin(i*2.71+stream_id*8.1+j*.73))
	var right:=1.-fade*(.14+.11*sin(i*3.17+stream_id*5.3-j*.83))
	var u:=lerpf(left,right,side)
	if j>=5:return a if side==0. else b
	return [a[0].lerp(b[0],u),a[1].lerp(b[1],u)]

## Retain the existing cascade material/spray pipeline. Real channels have
## separate geometrical widths; UV width is adjusted to preserve the existing
## shader's .9m fade without changing the shared shader.
## Returns where each stream comes down.
static func water(world,grid: Dictionary,x: float,fall_z: float,ledge: float,split_crest:=true) -> PackedVector3Array:
	var feet:=PackedVector3Array()
	for stream_id in STREAMS.size():
		var desc:Array=STREAMS[stream_id]
		for layer in (2 if stream_id==0 else 1):
			var st:=SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var points:=[] 
			const COLS:=8
			const ROWS:=28
			var uv_width:=3.2 if stream_id==0 else 2.4
			# Each strand is thrown clear on one arc, just far enough out to pass
			# whatever juts below it: followed step by step, the rock would put
			# the same crook in every strand.
			var throw:=PackedFloat32Array()
			for i in COLS+1:
				var far:=.75+.10*layer
				var start:=-INF
				for j in ROWS+1:
					var t:=float(j)/ROWS
					var y:=lerpf(ledge-.10,-.05,t*t*.35+t*.65)
					var px:=x+float(desc[0])+float(desc[1])*(0.90+0.20*t)*(float(i)/COLS-.5)
					var here:=_near(grid,px,y,1)
					if j<=2: start=maxf(start,maxf(fall_z-1.4+t*.4,here+.10+layer*.12 if is_finite(here) else -INF))
					elif is_finite(here): far=maxf(far,(here+.10+layer*.12-start)/sqrt(t))
				throw.append(minf(far,3.4))
			# The sheet hangs together: no strand far behind its neighbours,
			# where a block would cut it off square.
			var most:=0.0
			for far:float in throw: most=maxf(most,far)
			for i in COLS+1: throw[i]=lerpf(throw[i],most,.85)
			for pass_id in 2:
				var even:=throw.duplicate()
				for i in COLS+1: even[i]=(throw[maxi(i-1,0)]+throw[i]*2.0+throw[mini(i+1,COLS)])*.25
				throw=even
			for i in COLS+1:
				var line:=[]
				var lead:=-INF
				var lip:=-INF
				var run:=0.0
				var old:=Vector3.ZERO
				for j in ROWS+1:
					var t:=float(j)/ROWS
					var y:=lerpf(ledge-.10,-.05,t*t*.35+t*.65)
					var wide:float=desc[1]*(0.90+0.20*t)
					var px:=x+float(desc[0])+wide*(float(i)/COLS-.5)+.07*sin(t*5.0+stream_id)*t
					var here:=_near(grid,px,y,1)
					lead=maxf(lead,fall_z-1.4+t*.4)
					if is_finite(here) and j<=2: lead=maxf(lead,here+.10+layer*.12)
					lead+=.012
					# Off the lip it is thrown clear and falls free; only what juts out
					# past that breaks it.
					if j==2: lip=lead
					if j>2: lead=lip+throw[i]*sqrt(t)+.10*sin(i*2.3+stream_id*1.7+t*4.0)*t
					var p:=Vector3(px,y,lead)
					if j>0: run+=p.distance_to(old)
					old=p
					line.append([p,Vector2(float(i)/COLS*uv_width,run)])
				points.append(line)
			if layer==0: feet.append(points[COLS/2][ROWS][0])
			for i in COLS:
				for j in ROWS:
					var a:Array=_crest_point(points,i,j,0.,stream_id) if split_crest else points[i][j]
					var b:Array=_crest_point(points,i,j,1.,stream_id) if split_crest else points[i+1][j]
					var c:Array=_crest_point(points,i,j+1,0.,stream_id) if split_crest else points[i][j+1]
					var d:Array=_crest_point(points,i,j+1,1.,stream_id) if split_crest else points[i+1][j+1]
					for v:Array in [a,b,d,a,d,c]:
						st.set_uv(v[1])
						st.add_vertex(v[0])
			st.index()
			st.generate_normals()
			st.generate_tangents()
			var node=world.draw_mesh(world,st.commit(),Vector3.ZERO,world.shaded('res://maps/photoreal/Cascade.gdshader',{'drop':ledge+1.0,'wide':uv_width,'salt':stream_id*47.4+layer*23.7,'speed':3.2+layer*.5,'cover':1.0-layer*.25}))
			node.name="MistCascade_%d_%d"%[stream_id,layer]
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return feet
