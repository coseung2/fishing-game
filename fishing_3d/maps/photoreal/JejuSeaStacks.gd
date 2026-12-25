extends RefCounted
## Offshore-only closed columnar basalt bundles. Existing coastal Columns,
## terrain, cast blockers and foam remain owned by JejuRocks.
## Local XZ geometry is normalized at the actual y=0 polygon, not the top AABB.

static func yeo(center: Vector3, index: int) -> Array:
	return _make(Vector2(center.x, center.z), 3.7, 2.7-index*.3, -3.0, .35, 90+index, []).arrays

static func stack(spec: Array, index: int) -> Array:
	return _make(Vector2(spec[0], spec[1]), spec[2]*1.2, spec[3], -4.0, .66, 120+index, sockets(index)).arrays

# Replay the original independent pine RNG, consuming the identical four draws
# per tree including orientation and size. No map/global RNG mutation.
static func sockets(index: int) -> Array[Vector2]:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6411
	var result: Array[Vector2] = []
	for i in index+1:
		result.clear()
		var rad: float = [6.0, 4.6][i]
		for k in 13-i*4:
			result.append(Vector2(rng.randfn(0.0,rad*.28), rng.randfn(0.0,rad*.28)))
			rng.randf()
			rng.randf_range(1.9,3.3)
	return result

static func _chance(i: int, j: int, salt: int, seed_value: int) -> float:
	return fposmod(sin(float(i*127+j*311+salt*74+seed_value*13))*43758.5453,1.0)

# The open joints are formed by close-set hexagons, locally modified into five
# sides at broken edges. The radius at sea level is controlled independently
# of the broken plateau shoulders and sloping columns.
static func _make(center: Vector2, radius: float, high: float, bottom: float, cell: float, seed_value: int, pine: Array) -> Dictionary:
	var specs: Array[Dictionary] = []
	var extent := ceili(radius/cell)+3
	var reach := 0.0
	var tall := high>4.0
	for j in range(-extent,extent+1):
		for i in range(-extent,extent+1):
			var at := Vector2((i+.5*(j&1))*sqrt(3.0),j*1.5)*cell
			at += Vector2(_chance(i,j,1,seed_value)-.5,_chance(i,j,2,seed_value)-.5)*cell*.12
			var angle := at.angle()
			var rim := radius*(.88+.10*cos(angle*3.0+seed_value)+.075*sin(angle*5.0+seed_value*.73))
			if at.length()>rim: continue
			var off := at.length()/rim
			var own := _chance(i,j,3,seed_value)
			var n := 5 if off>.78 and own<.38 else 6
			var poly := PackedVector2Array()
			for k in n:
				var a := TAU*k/n+PI/6.0
				poly.append(Vector2.from_angle(a)*cell*(.96+.06*_chance(i,j,10+k,seed_value)))
			# Abrupt shoulders, tall irregular clusters, no radial pyramid.
			var zone := .65+.20*sin(at.x/radius*3.7+seed_value)+.15*cos(at.y/radius*4.3-seed_value)
			var level := 1.0-smoothstep(.59,1.12,off)
			var top := high*(.20+.70*level+.12*zone)*( .83+.17*own )
			if not tall: top=maxf(.24, roundf(top/.13)*.13)
			else: top=maxf(high*.12, roundf(top/.53)*.53)
			if i==0 and j==0: top=high
			top=minf(top,high)
			var rec := {"at":at,"poly":poly,"top":top,"own":own,"socket":false}
			specs.append(rec)
			for p in poly: reach=maxf(reach,(at+p).length())
	var scale := radius/reach
	for s in specs:
		s.at*=scale
		var scaled := PackedVector2Array()
		for p in s.poly: scaled.append(p*scale)
		s.poly=scaled
	# Preserve exact pine instance heights by special broken-top columns under
	# every original root. Trim adjoining tops only in the small support zone.
	var anchor_y := high*.90
	for p: Vector2 in pine:
		for s in specs:
			if not s.socket and (s.at-p).length()<cell*2.95:
				s.top=minf(s.top,anchor_y-cell*.43-.05)
		var poly := PackedVector2Array()
		for k in 6: poly.append(Vector2.from_angle(TAU*k/6.0+PI/6.0)*cell*.72)
		specs.append({"at":p,"poly":poly,"top":anchor_y,"own":.48,"socket":true})
	# Place a retained fracture crest away from the pine roots. The
	# nominal summit height is preserved without burying the trees.
	if not pine.is_empty():
		var crest: Dictionary={}
		var crest_score:=-INF
		for s in specs:
			if s.socket: continue
			var clearance:=INF
			for p: Vector2 in pine: clearance=minf(clearance,(s.at-p).length())
			if clearance<cell*2.95: continue
			var score: float=s.top+clearance*.13
			if score>crest_score:
				crest_score=score
				crest=s
		if not crest.is_empty(): crest.top=high
	var positions := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var index := PackedInt32Array()
	var shells: Array = []
	for s in specs:
		var records := _shell(s, bottom, cell, high)
		_emit(records.verts,records.faces,center,s.own,positions,normals,colours,index)
		shells.append(records)
	# Fallen fragments on the lower shoulders are seated by actual support
	# rays, away from pine roots. Their already-dry bases cannot change the
	# specified waterline. The mesh is closed just like each standing column.
	var rubble_count:=0
	for i in 36:
		if rubble_count>=(9 if tall else 6): break
		var angle:=TAU*(i+.37)/36.0+seed_value
		var at:=Vector2.from_angle(angle)*radius*.76
		var seat:=_support(shells,at,high)
		if seat<.12 or seat>high*.54: continue
		var rubble_radius:=cell*.20
		var supports: Array[float]=[seat]
		for k in 5:
			supports.append(_support(shells,at+Vector2.from_angle(TAU*k/5.0+angle)*rubble_radius,high))
		var low: float=supports.min()
		var upper: float=supports.max()
		if low<.10 or upper-low>cell*.25: continue
		var records:=_fragment(at,low-.025,upper+cell*.30,rubble_radius,angle,high)
		_emit(records.verts,records.faces,center,_chance(i,0,30,seed_value),positions,normals,colours,index)
		shells.append(records)
		rubble_count+=1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=positions
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colours
	arrays[Mesh.ARRAY_INDEX]=index
	return {"arrays":arrays,"shells":shells}

static func _support(shells: Array, at: Vector2, high: float) -> float:
	var y:=-INF
	var ray:=Vector3(at.x,high+1.0,at.y)
	for shell in shells:
		var points: PackedVector3Array=shell.verts
		var faces: PackedInt32Array=shell.faces
		for k in range(0,faces.size(),3):
			var hit=Geometry3D.ray_intersects_triangle(ray,Vector3.DOWN,points[faces[k]],points[faces[k+1]],points[faces[k+2]])
			if hit!=null: y=maxf(y,hit.y)
	return y

static func _fragment(at: Vector2, low: float, high: float, radius: float, angle: float, summit: float) -> Dictionary:
	var verts:=PackedVector3Array()
	for j in 3:
		for k in 5:
			var a:=k*TAU/5.0+angle
			var q: Vector2=Vector2.from_angle(a)*radius*[.84,1.0,.72][j]
			var y:=lerpf(low,high,j*.5)+(.16*radius*sin(a*2.0) if j==2 else 0.0)
			verts.append(Vector3(at.x+q.x,minf(y,summit),at.y+q.y))
	var faces:=PackedInt32Array()
	for j in 2:
		for k in 5:
			var a:=j*5+k
			var b:=j*5+(k+1)%5
			faces.append_array([a,b,a+5,b,b+5,a+5])
	for k in range(1,4): faces.append_array([0,k+1,k,10,10+k,10+k+1])
	return {"verts":verts,"faces":faces,"socket":false,"fragment":true}

static func _shell(s: Dictionary, bottom: float, cell: float, high: float) -> Dictionary:
	var p: PackedVector2Array = s.poly
	var at: Vector2=s.at
	var own: float=s.own
	var top: float=s.top
	var socket: bool=s.socket
	var n:=p.size()
	# Ring at y=0 is exactly the original polygon. The lower heel sits into
	# the old submerged footprint; the concave notch is immediately below it.
	var notch:=maxf(bottom+.03,-cell*.36)
	var heel:=maxf(bottom+.015,-cell*.85)
	var levels: Array[float]=[bottom,heel,notch,0.0]
	if top>cell*.37: levels.append(cell*.37)
	if top>cell*.85: levels.append(top*.64)
	levels.append(top)
	# Ensure strictly increasing ring base y even on shorter broken drums.
	levels.sort()
	var rings: Array[float]=[]
	for y in levels:
		if rings.is_empty() or y-rings[-1]>.005: rings.append(y)
	var verts:=PackedVector3Array()
	var tilt:=Vector2.from_angle(own*TAU+.6)*cell*.27
	var cap_slope:=Vector2.from_angle(own*TAU+2.1)*minf(cell*.40, top*.21)
	if socket:
		tilt=Vector2.ZERO
		cap_slope=Vector2.ZERO
	for y in rings:
		var last:=y==rings[-1]
		var factor:=1.0
		if y==notch: factor=.79+.09*own
		elif y==heel: factor=1.03
		elif y>0.0: factor=lerpf(.99,.89+own*.09,y/top)
		elif y==bottom: factor=.97
		var shift:=tilt*clampf(y/top,-.4,1.0)
		for k in n:
			var q:=p[k]*factor
			var h:= minf(high,y+q.normalized().dot(cap_slope)) if last else y
			verts.append(Vector3(at.x+q.x+shift.x,h,at.y+q.y+shift.y))
	var faces:=PackedInt32Array()
	# Godot CW face convention (reverse of mathematical cross product).
	for j in rings.size()-1:
		for k in n:
			var a:=j*n+k
			var b:=j*n+(k+1)%n
			var c:=a+n
			var d:=b+n
			faces.append_array([a,b,c,b,d,c])
	# Counterclockwise x-z top ring has down-facing mathematical normal,
	# which is up-facing under Godot CW. Reverse on bottom.
	for k in range(1,n-1):
		faces.append_array([0,k+1,k])
		var first:=(rings.size()-1)*n
		faces.append_array([first,first+k,first+k+1])
	return {"verts":verts,"faces":faces,"socket":socket}

static func _emit(verts: PackedVector3Array, faces: PackedInt32Array, center: Vector2, own: float, positions: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, index: PackedInt32Array) -> void:
	for k in range(0,faces.size(),3):
		var a:=verts[faces[k]]
		var b:=verts[faces[k+1]]
		var c:=verts[faces[k+2]]
		var normal:=(c-a).cross(b-a).normalized()
		for p in [a,b,c]:
			index.append(positions.size())
			positions.append(p+Vector3(center.x,0,center.y))
			normals.append(normal)
			colours.append(Color(own,.84+.16*absf(normal.y),1.0))
