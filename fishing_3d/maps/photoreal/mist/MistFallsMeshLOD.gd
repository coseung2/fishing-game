extends RefCounted
## Native ArrayMesh index-only LOD. The two source surfaces and their vertex
## attributes never change. Distances are world-space error proxies, NOT fixed
## metres or visibility ranges. Scope: the connected batholith & pooled talus.
const MID_WORLD_MIN := .052
const FAR_WORLD_MIN := .105
const MID_MASS_LIMIT := 16000
const FAR_MASS_LIMIT := 4400

static func _add(s:Dictionary,k:int,hi:int) -> void:
	if k>=0 and k<=hi:s[k]=true

static func _keys(s:Dictionary) -> PackedInt32Array:
	var v:=PackedInt32Array()
	for k:int in s:v.append(k)
	v.sort()
	return v

static func _dist_segment(v:Vector3,a:Vector3,b:Vector3) -> float:
	var d:=b-a
	return (v-(a+d*clampf((v-a).dot(d)/maxf(d.length_squared(),1.e-20),0.,1.))).length_squared()

# Conservative per-vertex local distance to the actual two coarse triangles,
# not merely a prescribed screen-distance. Handles skewed and uneven grid rows.
static func _dist_tri(v:Vector3,a:Vector3,b:Vector3,c:Vector3)->float:
	var ab:=b-a;var ac:=c-a;var n:=ab.cross(ac);var nn:=n.length_squared()
	if nn>1.e-20:
		var h:float=(v-a).dot(n);var q:=v-n*(h/nn)
		if ab.cross(q-a).dot(n)>=-1.e-9 and (c-b).cross(q-b).dot(n)>=-1.e-9 and (a-c).cross(q-c).dot(n)>=-1.e-9:
			return h*h/nn
	return minf(_dist_segment(v,a,b),minf(_dist_segment(v,b,c),_dist_segment(v,c,a)))

# Keep contours and sparse witnesses even when not exactly on a uniform
# decimation row/column. Fill the largest high-curvature intervals first.
static func _enrich(p:PackedVector3Array,stride:int,rows:int,is_col:bool,seed:PackedInt32Array,target:int)->PackedInt32Array:
	var hi:=stride-1 if is_col else rows-1
	var cross_hi:=rows-1 if is_col else stride-1
	var selected:Dictionary={}
	for k:int in seed:_add(selected,k,hi)
	_add(selected,0,hi);_add(selected,hi,hi)
	var witness:=PackedInt32Array()
	for w in range(0,cross_hi+1,maxi(1,cross_hi/12)):witness.append(w)
	if witness[-1]!=cross_hi:witness.append(cross_hi)
	var center:=cross_hi/2
	for j in range(maxi(0,center-7),mini(cross_hi,center+7)+1,3):
		if not witness.has(j):witness.append(j)
	while selected.size()<mini(target,hi+1):
		var ordered:=_keys(selected);var best_score:float=-1.;var best:int=-1
		for i:int in range(ordered.size()-1):
			var lo:=ordered[i];var up:=ordered[i+1];var gap:=float(up-lo)
			if gap<2.:continue
			for k:int in range(lo+1,up):
				var curve:=0.;var chord:=0.
				for w:int in witness:
					var a:Vector3=p[w*stride+lo] if is_col else p[lo*stride+w]
					var b:Vector3=p[w*stride+up] if is_col else p[up*stride+w]
					var v:Vector3=p[w*stride+k] if is_col else p[k*stride+w]
					curve=maxf(curve,_dist_segment(v,a,b))
					chord=maxf(chord,a.distance_to(b))
				var center_weight:=sin(PI*float(k-lo)/gap)
				var score:float=(sqrt(curve)+.075*chord)*(.5+.5*center_weight)
				if score>best_score:
					best_score=score;best=k
		if best<0:break
		selected[best]=true
	return _keys(selected)

static func _mass_cols(p:PackedVector3Array,stride:int,rows:int,base:PackedInt32Array,special:PackedInt32Array,target:int)->PackedInt32Array:
	var s:Dictionary={}
	for j:int in base:_add(s,j,stride-1)
	for j:int in special:_add(s,j,stride-1)
	var mid:=.5*(p[0].x+p[stride-1].x)
	for j:int in stride:
		# Crest-notch center & entire 2m-wide water corridor get dense exact
		# samples in BOTH reduced buffers, independent of camera/curvature.
		var x:=absf(p[j].x-mid)
		if x<=1.55 or (x<=2.30 and j%2==0):_add(s,j,stride-1)
	_add(s,0,stride-1);_add(s,stride-1,stride-1)
	return _enrich(p,stride,rows,true,_keys(s),target)

static func _mass_rows(p:PackedVector3Array,stride:int,rows:int,front_n:int,rim_n:int,base:PackedInt32Array,special:PackedInt32Array,target:int)->PackedInt32Array:
	var s:Dictionary={}
	for j:int in base:_add(s,j,rows-1)
	for j:int in special:_add(s,j,rows-1)
	_add(s,0,rows-1);_add(s,rows-1,rows-1)
	for j:int in range(front_n-1,front_n+rim_n+2):_add(s,j,rows-1)
	# Explicit shelf/seams are supplied as special_rows when available; retain
	# coarse vertical distribution so a relatively flat outer bank is not erased.
	for j:int in range(0,front_n,maxi(2,front_n/6)):_add(s,j,rows-1)
	for j:int in range(front_n+rim_n,rows,maxi(2,(rows-front_n-rim_n)/4)):_add(s,j,rows-1)
	return _enrich(p,stride,rows,false,_keys(s),target)

static func _gridtri(ix:PackedInt32Array,a:int,b:int,c:int,d:int,flip:bool)->void:
	if flip:ix.append_array(PackedInt32Array([a,c,b,b,c,d]))
	else:ix.append_array(PackedInt32Array([a,d,b,a,c,d]))

static func _mass_index(p:PackedVector3Array,stride:int,rows:int,xs:PackedInt32Array,ys:PackedInt32Array,visible_front_last:int)->Array:
	var ix:=PackedInt32Array();var error_sq:=0.;var visible:=PackedFloat32Array()
	for j in range(ys.size()-1):
		for i in range(xs.size()-1):
			var a:=ys[j]*stride+xs[i];var b:=ys[j]*stride+xs[i+1]
			var c:=ys[j+1]*stride+xs[i];var d:=ys[j+1]*stride+xs[i+1]
			var flip:=p[b].distance_squared_to(p[c])<p[a].distance_squared_to(p[d])
			_gridtri(ix,a,b,c,d,flip)
			for y in range(ys[j],ys[j+1]+int(j==ys.size()-2)):
				for x in range(xs[i],xs[i+1]+int(i==xs.size()-2)):
					var v:=p[y*stride+x]
					var dist:float
					if flip:dist=minf(_dist_tri(v,p[a],p[c],p[b]),_dist_tri(v,p[b],p[c],p[d]))
					else:dist=minf(_dist_tri(v,p[a],p[d],p[b]),_dist_tri(v,p[a],p[c],p[d]))
					error_sq=maxf(error_sq,dist)
					if y<=visible_front_last and v.y>=-.25:visible.append(sqrt(dist))
	# Hidden back and bottom join the same reduced columns, without T-junctions.
	var bottom:=rows*stride
	for i in range(xs.size()-1):
		var left:=xs[i];var right:=xs[i+1];var a:=(rows-1)*stride+left;var b:=(rows-1)*stride+right
		var c:=bottom+left;var d:=bottom+right
		_gridtri(ix,a,b,c,d,false)
		_gridtri(ix,c,d,left,right,true)
		for k in range(left,right+1):
			error_sq=maxf(error_sq,_dist_segment(p[bottom+k],p[c],p[d]))
	# Re-triangulate end polygons (Godot geometry orientation), then explicitly
	# fix each outward normal exactly as the source near mass does.
	for side in [0,1]:
		var ends:=PackedInt32Array();var poly:=PackedVector2Array()
		var offset:=0 if side==0 else stride-1
		for y:int in ys:
			var at:=y*stride+offset;ends.append(at);poly.append(Vector2(p[at].z,p[at].y))
		ends.append(bottom+offset);poly.append(Vector2(p[bottom+offset].z,p[bottom+offset].y))
		var tri:=Geometry2D.triangulate_polygon(poly)
		if tri.size()!=(ends.size()-2)*3:return [PackedInt32Array(),INF]
		for j in range(0,tri.size(),3):
			var a:=ends[tri[j]];var b:=ends[tri[j+1]];var c:=ends[tri[j+2]]
			var nx:float=(p[c]-p[a]).cross(p[b]-p[a]).x
			if (nx>0.)==(side==1):ix.append_array(PackedInt32Array([a,b,c]))
			else:ix.append_array(PackedInt32Array([a,c,b]))
	return [ix,sqrt(error_sq),_visible_error(visible)]

static func _visible_error(v:PackedFloat32Array)->Vector2:
	if v.is_empty():return Vector2.ZERO
	v.sort()
	return Vector2(v[mini(v.size()-1,ceili(.95*v.size())-1)],v[-1])

static func _thresholds(middle:Vector2,far:Vector2)->Vector2:
	# Godot 4.6.2 compares native key*wscale/(AABB_dist*projection)
	# against viewport threshold / width. Default 1px: the visible
	# front near-vertex p95 is allowed ~.95px(mid)/2px(far), and
	# the measured isolated extrema ~4.75/5.35px at the change.
	# Not a fixed metric distance or a guarantee for normal/material popping.
	var mid_key:=maxf(MID_WORLD_MIN,maxf(middle.x/.95,middle.y/4.75))
	var far_key:=maxf(maxf(FAR_WORLD_MIN,mid_key*1.45),maxf(far.x/2.,far.y/5.35))
	return Vector2(mid_key,far_key)

static func _trim_extras(col:PackedInt32Array,row:PackedInt32Array)->Array:
	# Inputs are witness hints, not unlimited mandatory indices. If too many
	# supplied, evenly retain up to six extras per axis rather than violate
	# whole-visible mesh budgets. Endpoint/rim/notch are always forced below.
	var cols:=PackedInt32Array();var rr:=PackedInt32Array()
	for i in mini(6,col.size()):cols.append(col[0 if col.size()==1 else roundi(i*float(col.size()-1)/float(maxi(1,mini(6,col.size())-1)))])
	for i in mini(6,row.size()):rr.append(row[0 if row.size()==1 else roundi(i*float(row.size()-1)/float(maxi(1,mini(6,row.size())-1)))])
	return [cols,rr]

## rows is the number of front/rim/cap rows BEFORE the hidden back/bottom
## row. special_cols/rows may include authored shelf and silhouette witness
## samples. Their integer indices must refer to this actual vertex prefix.
static func mass(p:PackedVector3Array,stride:int,rows:int,front_n:int,rim_n:int,special_cols:PackedInt32Array=PackedInt32Array(),special_rows:PackedInt32Array=PackedInt32Array())->Dictionary:
	assert(p.size()==(rows+1)*stride)
	var hints:=_trim_extras(special_cols,special_rows)
	var fx:=_mass_cols(p,stride,rows,PackedInt32Array(),hints[0],54)
	var fy:=_mass_rows(p,stride,rows,front_n,rim_n,PackedInt32Array(),hints[1],39)
	var mx:=_mass_cols(p,stride,rows,fx,hints[0],109)
	var my:=_mass_rows(p,stride,rows,front_n,rim_n,fy,hints[1],67)
	var middle:=_mass_index(p,stride,rows,mx,my,front_n+rim_n);var far:=_mass_index(p,stride,rows,fx,fy,front_n+rim_n)
	var mi:PackedInt32Array=middle[0];var fi:PackedInt32Array=far[0]
	assert(not mi.is_empty() and not fi.is_empty(),"Non-simple massif LOD end")
	assert(mi.size()<=MID_MASS_LIMIT*3 and fi.size()<=FAR_MASS_LIMIT*3,"Massif LOD budget exceeded")
	var keys:=_thresholds(middle[2],far[2])
	return {keys.x:mi,keys.y:fi}

static func _foot_index(p:PackedVector3Array,count:int,nx:int,ny:int,columns:int,rings:int)->Array:
	var ix:=PackedInt32Array();var error_sq:=0.;var visible:=PackedFloat32Array();var one:=(ny-1)*nx+2
	var theta:=PackedInt32Array();var phi:=PackedInt32Array()
	for i in columns:theta.append(roundi(i*float(nx)/columns))
	for j in rings:phi.append(roundi(j*float(ny-2)/(rings-1)) if rings>1 else 0)
	for s in count:
		var base:=one*s;var top:=base+(ny-1)*nx;var bot:=top+1
		for i in columns:
			var ii:=theta[i];var ni:=theta[(i+1)%columns]
			ix.append_array(PackedInt32Array([top,base+ii,base+ni,bot,base+(ny-2)*nx+ni,base+(ny-2)*nx+ii]))
			for j in range(phi.size()-1):
				var lo:=phi[j];var hi:=phi[j+1]
				var a:=base+lo*nx+ii;var b:=base+lo*nx+ni
				var c:=base+hi*nx+ii;var d:=base+hi*nx+ni
				# Exact original Godot winding for a circumferential strip.
				ix.append_array(PackedInt32Array([a,c,b,b,c,d]))
				for r in range(lo,hi+1):
					for k in range(ii,ni if ni>ii else nx):
						var v:=p[base+r*nx+k]
						var dst:=minf(_dist_tri(v,p[a],p[c],p[b]),_dist_tri(v,p[b],p[c],p[d]))
						error_sq=maxf(error_sq,dst)
						if v.y>=-.25:visible.append(sqrt(dst))
			# Source ring near each pole can curve between retained theta vertices.
			for k in range(ii,ni if ni>ii else nx):
				error_sq=maxf(error_sq,_dist_segment(p[base+k],p[base+ii],p[base+ni]))
				error_sq=maxf(error_sq,_dist_segment(p[base+(ny-2)*nx+k],p[base+(ny-2)*nx+ii],p[base+(ny-2)*nx+ni]))
	return [ix,sqrt(error_sq),_visible_error(visible)]

## ny is the original polar denominator, not count of rings (ny-1).
## E.g. twenty-four azimuth columns, ny=13 -> 12 full rings plus 2 poles.
static func feet(p:PackedVector3Array,count:int,nx:int,ny:int)->Dictionary:
	assert(p.size()==count*((ny-1)*nx+2))
	assert(nx>=12 and ny>=7)
	var middle:=_foot_index(p,count,nx,ny,12,7);var far:=_foot_index(p,count,nx,ny,8,5)
	var keys:=_thresholds(middle[2],far[2])
	return {keys.x:middle[0],keys.y:far[0]}
