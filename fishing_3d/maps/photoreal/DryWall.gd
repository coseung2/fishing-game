extends RefCounted
## Dry-stone walling (batdam): angular field stones fitted against each other,
## each bearing on the two below it, with only cracks of light between. The
## stones are the cells of a shaken running bond seen from the side, broken
## through the wall's thickness, so neighbours always meet.

const LONG := .36 # From one stone to the next along a course, m.
const TALL := .25 # From one course to the next, m.
const COURSES := 5
const CRACK := .008 # Half the gap between two stones, m.


## One stretch of wall from x = `from` to `to`. line: Callable(x) -> z.
## ground: Callable(x, z) -> y. open: Callable(x) -> true in a gateway.
## Returns the arrays of one mesh; COLOR.r is each stone's own shade.
static func shape(from: float, to: float, line: Callable, ground: Callable, open: Callable, seed_value: int) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	for i in range(floori(from / LONG), floori(to / LONG)):
		for j in COURSES:
			var at := _site(i, j, seed_value)
			if not at.is_finite(): continue
			if open.call(at.x): continue
			var own := _chance(i, j, 3, seed_value)
			# The crest is ragged: stones gone, and here and there a dip.
			var worn := .5 + .5 * sin(at.x * .37 + seed_value)
			if j == COURSES - 1 and own > .62 - .4 * worn: continue
			if j == COURSES - 2 and own > .97 - .12 * worn: continue
			var poly := PackedVector2Array()
			for k in 9: poly.append(Vector2.from_angle(k * TAU / 9.0 + own) * LONG * 1.0)
			for dj in range(-2, 3):
				for di in range(-2, 3):
					if di == 0 and dj == 0: continue
					var to_it := _site(i + di, j + dj, seed_value) - at
					if not to_it.is_finite(): continue
					poly = _cut(poly, to_it.normalized(), to_it.length() * .5 - CRACK)
			if poly.size() < 3: continue
			var z: float = line.call(at.x)
			var foot: float = ground.call(at.x, z)
			_stone(points, normals, colours, indices, Vector3(at.x, foot - .10 + at.y, z + (_chance(i, j, 4, seed_value) - .5) * .12), poly, .23 + .07 * _chance(i, j, 5, seed_value) - .012 * j, own, i * 31 + j)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## Where a stone sits in the wall's face. One in six is not there, and those
## round it are the bigger for it.
static func _site(i: int, j: int, seed_value: int) -> Vector2:
	if _chance(i, j, 11, seed_value) < .17: return Vector2.INF
	var x := (i + .5 * (j & 1)) * LONG
	return Vector2(x + (_chance(i, j, 1, seed_value) - .5) * LONG * .62, j * TALL + (_chance(i, j, 2, seed_value) - .5) * TALL * .62 + .03 * sin(x * 1.7 + seed_value))


static func _stone(points: PackedVector3Array, normals: PackedVector3Array, colours: PackedColorArray, indices: PackedInt32Array, at: Vector3, poly: PackedVector2Array, half: float, own: float, salt: int) -> void:
	var n := poly.size()
	var middle := Vector2.ZERO
	for p in poly: middle += p / n
	# Front face, its broken arris, the bed through the wall, and the back.
	var rings := []
	for r: Vector2 in [Vector2(-1.0, .60), Vector2(-.74, .97), Vector2(.74, .97), Vector2(1.0, .60)]:
		var ring := PackedVector3Array()
		for k in n:
			var p := middle + (poly[k] - middle) * r.y
			var chip := (_chance(k, int(r.x * 50.0), 7, salt) - .5)
			ring.append(at + Vector3(p.x, p.y, r.x * half + chip * .055))
		rings.append(ring)
	var heart := at + Vector3(middle.x, middle.y, 0)
	var shade := Color(own, 1, 1)
	# Each belt keeps its own corners, so the arrises stay sharp.
	for r in 3:
		var first := points.size()
		for e in 2:
			for k in n:
				var p: Vector3 = rings[r + e][k]
				var way := Vector3(p.x - heart.x, p.y - heart.y, 0).normalized()
				points.append(p)
				normals.append((way + Vector3(0, 0, [-1.1, 0.0, 1.1][r]) + (p - heart).normalized() * .25).normalized())
				colours.append(shade)
		for k in n:
			var l := (k + 1) % n
			_face(points, indices, first + k, first + l, first + n + l, heart)
			_face(points, indices, first + k, first + n + l, first + n + k, heart)
	for side in 2:
		var ring: PackedVector3Array = rings[0 if side == 0 else 3]
		var out := -1.0 if side == 0 else 1.0
		var first := points.size()
		points.append(heart + Vector3((own - .5) * .06, 0, out * half * 1.10))
		normals.append(Vector3((own - .5) * .3, .1, out).normalized())
		colours.append(shade)
		for k in n:
			points.append(ring[k])
			normals.append((Vector3(0, 0, out) + (ring[k] - heart).normalized() * .3).normalized())
			colours.append(shade)
		for k in n: _face(points, indices, first, first + 1 + k, first + 1 + (k + 1) % n, heart)


static func _face(points: PackedVector3Array, indices: PackedInt32Array, a: int, b: int, c: int, heart: Vector3) -> void:
	var out := (points[c] - points[a]).cross(points[b] - points[a])
	if out.dot(points[a] + points[b] + points[c] - heart * 3.0) < 0.0: indices.append_array([a, c, b])
	else: indices.append_array([a, b, c])


static func _cut(poly: PackedVector2Array, way: Vector2, far: float) -> PackedVector2Array:
	return preload('res://maps/photoreal/Columns.gd')._cut(poly, way, far)


static func _chance(i: int, j: int, salt: int, seed_value: int) -> float:
	return fposmod(sin(float(i * 127 + j * 311 + salt * 74 + seed_value * 13)) * 43758.5453, 1.0)


## Jeju-only batdam. The original shape() remains for all other callers.
## Independently seeded stone intervals are generated in global wall space;
## tile ownership follows the stone centre, never duplicate boundary stones.
static func shape_jeju(from:float,to:float,line:Callable,ground:Callable,open:Callable,seed_value:int)->Array:
	var pts:=PackedVector3Array()
	var norms:=PackedVector3Array()
	var colors:=PackedColorArray()
	var idx:=PackedInt32Array()
	var wall:=seed_value-300
	var heights:=[.46,.37,.32,.27,.22,.17]
	var levels:=[0.,.16,.32,.47,.61,.74]
	for gate in range(-6,7):
		var lo:=maxf(-75.,30.*gate-17.*wall+2.6)
		var hi:=minf(75.,30.*(gate+1)-17.*wall)
		if hi-lo<.03 or hi<from-.8 or lo>to+.8: continue
		# Dark core behind the face: a continuous inner fill so the joints
		# between stones never show sky, grass or the far side. Kept as
		# banded quads and marked COLOR.r = -1 for the trial.
		var cx:=maxf(lo+.02,from)
		var cx_end:=minf(hi-.02,to)
		while cx<cx_end-.05:
			var nx:=minf(cx+.55,cx_end)
			var cz0:float=line.call(cx)
			var cz1:float=line.call(nx)
			var cg0:float=ground.call(cx,cz0)
			var cg1:float=ground.call(nx,cz1)
			var cb:=pts.size()
			# The core stops below the top course so it fills the joints without
			# showing as a dark band over the crest.
			pts.append(Vector3(cx,cg0+.02,cz0))
			pts.append(Vector3(cx,cg0+.82,cz0))
			pts.append(Vector3(nx,cg1+.02,cz1))
			pts.append(Vector3(nx,cg1+.82,cz1))
			for q in 4:
				norms.append(Vector3(0,0,1))
				colors.append(Color(-1,1,1))
			idx.append_array([cb,cb+2,cb+1,cb+1,cb+2,cb+3])
			cx=nx
		for row in 6:
			var a:=lo+.012
			var serial:=0
			while a<hi-.045:
				var s:=gate*1000+serial
				var chance:=_chance(s,row,1,seed_value)
				var wide:=lerpf(.185,.62,pow(chance,1.45))
				if hi-a-wide<.11: wide=hi-a-.012
				var b:=a+wide
				var x:=(a+b)*.5
				var leave:=row==5 and _chance(s,row,3,seed_value)>.56+.20*sin(x*.39+seed_value)
				if row==4 and _chance(s,row,4,seed_value)>.98: leave=true
				if x>=from and x<to and wide>=.085 and not leave and not open.call(x):
					var h:float=heights[row]*lerpf(.84,1.16,_chance(s,row,7,seed_value))
					var embed:=h*lerpf(.20,.30,_chance(s,row,8,seed_value)) if row==0 else 0.
					var y:float=levels[row]-embed+(0. if row==0 else .026*sin(x*1.4+row*2.1))
					if row>=5: y+=.046*(_chance(s,row,42,seed_value)-.5)
					var dz:=.025*(_chance(s,row,6,seed_value)-.5)
					var thick:=clampf(wide*lerpf(.72,.90,_chance(s,row,9,seed_value)),.14,.46)
					_jeju_shell(pts,norms,colors,idx,line,ground,x,y,dz,wide,h,thick,s,row,seed_value)
				# Tight joints: a few stones bite into one another so the
				# courses bear against each other and no daylight shows.
				var gap:=lerpf(.003,.010,_chance(s,row,5,seed_value))
				if _chance(s,row,10,seed_value)<.35:
					gap-=lerpf(.004,.010,_chance(s,row,11,seed_value))
				a=b+maxf(gap,-.007)
				serial+=1
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=pts
	arrays[Mesh.ARRAY_NORMAL]=norms
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=idx
	return arrays

static func _jeju_shell(pts:PackedVector3Array,norms:PackedVector3Array,colors:PackedColorArray,idx:PackedInt32Array,line:Callable,ground:Callable,x:float,bottom:float,dz:float,width:float,h:float,depth:float,serial:int,row:int,seed_value:int)->void:
	var start:=pts.size()
	var face_start:=idx.size()
	var near:=Vector2(x,line.call(x)).length()<52.0
	# Each field stone gets its own side count, squareness and ring profile, so
	# no two stones along a wall repeat the same rounded lump.
	var pick:=_chance(serial,row,14,seed_value)
	var n:int=(4+int(pick*4.0)) if near else (5+int(pick*2.0))
	var square:=.26+.12*_chance(serial,row,15,seed_value)
	var phase:=_chance(serial,row,17,seed_value)*TAU
	var lean:=_chance(serial,row,40,seed_value)-.5
	var ys: Array=[.06,.29,.62,.93] if near else [.14,.5,.85]
	var scales: Array=[.76,.95,1.,.83] if near else [.80,1.,.82]
	for k in scales.size():
		scales[k]=float(scales[k])*(.84+.20*_chance(serial,row+k*3,16,seed_value))
		ys[k]=clampf(float(ys[k])*(.92+.12*_chance(serial,row+k*4,18,seed_value)),.02,.93)
	var own:=_chance(serial,row,12,seed_value)
	var shade:=Color(own,1,0)
	var base_z:float=line.call(x)+dz
	var base_y:float=ground.call(x,base_z)+bottom
	# Field stone breaks along planes: each is a squarish lump with a few of its
	# corners knocked off flat, never a cobble rolled round by the sea.
	var breaks:=[]
	var planes:=5+int(_chance(serial,row,19,seed_value)*4.0)
	if width<.26: planes=0
	elif width<.34: planes=min(planes,4)
	for q in planes:
		var way:=Vector3(_chance(serial+q*13,row,31,seed_value)-.5,(_chance(serial+q*13,row,32,seed_value)-.5)*.8,_chance(serial+q*13,row,33,seed_value)-.5).normalized()
		breaks.append(Plane(way,lerpf(.75,1.08,_chance(serial+q*13,row,34,seed_value))))
	pts.append(Vector3(x,base_y,base_z))
	for k in ys.size():
		for j in n:
			var angle:=TAU*j/n+phase
			var c:=signf(cos(angle))*pow(absf(cos(angle)),square)
			var sn:=signf(sin(angle))*pow(absf(sin(angle)),square)
			var radius:float=scales[k]
			var weather:=.94+.045*sin(angle*3.+own*TAU+k*.6)+.025*sin(angle*5.-own*8.+k*1.1)
			var pit:=.0
			if absf(sn)>.65 and k>0 and k<4 and _chance(serial+j*37,row+k*17,13,seed_value)>.71:
				pit=minf(.010,depth*.055)
			var local:=Vector3(c*radius*minf(weather,1.),ys[k]*2.-1.,sn*radius*weather)
			for q: Plane in breaks:
				var over:=q.distance_to(local)
				if over>0.: local-=q.normal*over
			var px:=x+local.x*width*.5+local.y*width*.16*lean
			var pz:float=line.call(px)+dz+local.z*depth*.5-signf(sn)*pit+local.y*width*.10*lean
			var py:float=ground.call(px,pz)+bottom+h*(local.y*.5+.5)+.005*sin(angle*2.+own*TAU)*sin(PI*ys[k])
			pts.append(Vector3(px,py,pz))
	var end:=pts.size()
	pts.append(Vector3(x,base_y+h,base_z))
	for j in n:
		var next:=(j+1)%n
		idx.append_array([start,start+1+next,start+1+j])
		for k in ys.size()-1:
			var a:=start+1+k*n+j
			var b:=start+1+k*n+next
			idx.append_array([a,b+n,a+n])
			idx.append_array([a,b,b+n])
		idx.append_array([end,end-n+j,end-n+next])
	for i in range(start,end+1):
		norms.append(Vector3.ZERO)
		colors.append(shade)
	for i in range(face_start,idx.size(),3):
		var a:=idx[i]
		var b:=idx[i+1]
		var c:=idx[i+2]
		var v:Vector3=(pts[c]-pts[a]).cross(pts[b]-pts[a])
		norms[a]+=v
		norms[b]+=v
		norms[c]+=v
	for i in range(start,end+1): norms[i]=norms[i].normalized()
	if not near: return
	# Broken faces meet at an edge that catches the light, so they keep their own.
	var faces:=idx.slice(face_start,idx.size())
	idx.resize(face_start)
	for i in range(0,faces.size(),3):
		var flat: Vector3=(pts[faces[i+2]]-pts[faces[i]]).cross(pts[faces[i+1]]-pts[faces[i]]).normalized()
		for q in 3:
			var v: int=faces[i+q]
			idx.append(pts.size())
			pts.append(pts[v])
			norms.append(norms[v].lerp(flat,.72).normalized())
			colors.append(shade)
