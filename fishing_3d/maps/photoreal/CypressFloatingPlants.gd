extends RefCounted
## Caddo shape-only floating plants. Deterministic actual ArrayMesh shells;
## no new LFS, texture source, position/cast/ground changes or global RNG.
const SEEDS := [184912,184953,184974]
const PHASES := [5.624252249038079,4.136275178951541,4.636061845757602]
const CENTRES := [
	[Vector2(.09682,.02502),Vector2(-.17034,.12922),Vector2(-.02349,-.28439),Vector2(.26662,.21461),Vector2(-.386,-.06214),Vector2(.27757,-.33395),Vector2(-.2138,.42258)],
	[Vector2(.09949,.01011),Vector2(-.12536,.17321),Vector2(-.01277,-.28507),Vector2(.26175,.22053),Vector2(-.37417,-.11339),Vector2(.27979,-.3321),Vector2(-.16502,.44391)],
	[Vector2(.09884,.01516),Vector2(-.18176,.1126),Vector2(.07649,-.27491),Vector2(.2816,.19453),Vector2(-.38537,-.06595),Vector2(.29411,-.31948),Vector2(-.20784,.42554)]]
const AZIMUTHS := [[2.12451,5.47017,5.66735,.85296,2.41507,3.8937,1.68406],[5.31615,5.5366,2.82364,5.435,2.30183,1.28645,4.75177],[3.04284,3.08609,1.1072,5.93189,.97582,4.63249,.86607]]
# Earlier bed projected union areas near LOD: .3569/.3072/.2715 m².
# Keep the same bed anchors, with fewer long, narrower pond-lily leaves.
const PAD_IDS := [[0,1,2,3,4,6],[0,2,3,5,6],[0,1,2,4,6]]
const PAD_LENGTH := [.392,.388,.377]
const PAD_WIDTH := [.226,.227,.214]
const DUCK_TILE_M := .075

class Builder:
	var pos:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var col:=PackedColorArray()
	var ids:=PackedInt32Array()
	var parts:Array[Dictionary]=[]
	func tri(a:int,b:int,c:int)->void:
		# Godot clockwise faces. Input is conventional outward CCW.
		ids.append(a);ids.append(c);ids.append(b)
	func shell(p:Array,u:Array,c:Array,f:Array,thickness:float,back:Vector3,kind:String)->void:
		var start:=pos.size()
		var first:=ids.size()
		var n:=p.size()
		var edge:={}
		for i in n:
			pos.append(p[i]);uv.append(u[i]);col.append(c[i])
		for i in n:
			var v:Vector3=p[i]
			var tint:Color=c[i]
			pos.append(v-Vector3.UP*thickness);uv.append(u[i]);col.append(Color(tint.r*back.x,tint.g*back.y,tint.b*back.z,tint.a))
		for face:Vector3i in f:
			var a:=face.x;var b:=face.y;var d:=face.z
			tri(start+a,start+b,start+d)
			tri(start+n+d,start+n+b,start+n+a)
			for e in [Vector2i(a,b),Vector2i(b,d),Vector2i(d,a)]:edge[e]=true
		for e:Vector2i in edge:
			if edge.has(Vector2i(e.y,e.x)):continue
			tri(start+e.y,start+e.x,start+n+e.x)
			tri(start+e.y,start+n+e.x,start+n+e.y)
		parts.append({'kind':kind,'start':start,'vertices':pos.size()-start,'first':first,'indices':ids.size()-first})
	func stem(at:Vector2,h:float)->void:
		var start:=pos.size();var first:=ids.size();var n:=8
		for j in 2:
			for i in n:
				var a:=TAU*i/n
				var r:=.0027 if j==0 else .0018
				pos.append(Vector3(at.x+r*cos(a),-.003 if j==0 else h,at.y+r*sin(a)))
				uv.append(Vector2(float(i)/n,float(j)));col.append(Color(.072,.123,.026,.62))
		for i in n:
			var k:=(i+1)%n
			tri(start+i,start+n+i,start+n+k);tri(start+i,start+n+k,start+k)
		# Top y+, bottom y- conventional CCW.
		for j in 2:
			var center:=pos.size();pos.append(Vector3(at.x,-.003 if j==0 else h,at.y));uv.append(Vector2(.5,float(j)));col.append(Color(.072,.123,.026,.62))
			for i in n:
				var a:=start+j*n+i;var b:=start+j*n+(i+1)%n
				if j==0:tri(center,a,b)
				else:tri(center,b,a)
		parts.append({'kind':'stalk','start':start,'vertices':pos.size()-start,'first':first,'indices':ids.size()-first})
	func mesh()->ArrayMesh:
		var norms:=PackedVector3Array();norms.resize(pos.size())
		var ts:=PackedVector3Array();ts.resize(pos.size())
		var bs:=PackedVector3Array();bs.resize(pos.size())
		for j in range(0,ids.size(),3):
			var a:=ids[j];var b:=ids[j+1];var c:=ids[j+2]
			var e:=pos[b]-pos[a];var d:=pos[c]-pos[a]
			var normal:=d.cross(e)
			assert(normal.length_squared()>1.e-21,'degenerate aquatic shell')
			var u:=uv[b]-uv[a];var v:=uv[c]-uv[a]
			var det:=u.x*v.y-u.y*v.x
			var tt:=Vector3.ZERO;var bt:=Vector3.ZERO
			if absf(det)>.0000000001:
				tt=(e*v.y-d*u.y)/det;bt=(d*u.x-e*v.x)/det
			for i in [a,b,c]:
				norms[i]+=normal.normalized();ts[i]+=tt;bs[i]+=bt
		# Preserve smooth surfaces while splitting the handful of hard cupped
		# sepal corner faces where averaging a shared normal faces backward.
		# Geometry remains watertight (same exact corner positions).
		for j in range(0,ids.size(),3):
			var a:=ids[j];var b:=ids[j+1];var c:=ids[j+2]
			var fn:Vector3=(pos[c]-pos[a]).cross(pos[b]-pos[a]).normalized()
			if fn.dot(norms[a].normalized()+norms[b].normalized()+norms[c].normalized())>=0.:continue
			for k in 3:
				var old:=ids[j+k];ids[j+k]=pos.size()
				pos.append(pos[old]);uv.append(uv[old]);col.append(col[old]);norms.append(fn);ts.append(ts[old]);bs.append(bs[old])
		var tangent:=PackedFloat32Array()
		for i in pos.size():
			var n:=norms[i].normalized();norms[i]=n
			var t:=ts[i]-n*ts[i].dot(n)
			if t.length_squared()<.00000001:t=n.cross(Vector3.RIGHT if absf(n.x)<.9 else Vector3.FORWARD)
			t=t.normalized()
			tangent.append(t.x);tangent.append(t.y);tangent.append(t.z);tangent.append(-1. if n.cross(t).dot(bs[i])<0. else 1.)
		var a:=[];a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX]=pos;a[Mesh.ARRAY_NORMAL]=norms;a[Mesh.ARRAY_TANGENT]=tangent;a[Mesh.ARRAY_TEX_UV]=uv;a[Mesh.ARRAY_COLOR]=col;a[Mesh.ARRAY_INDEX]=ids
		var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a);m.set_meta('floatparts',parts)
		return m

static func _duck_field(p:Vector2,ph:float)->float:
	var a:=p.angle()
	var radius:=.47+.098*sin(3.*a+ph)+.054*sin(7.*a-ph)+.025*cos(13.*a+ph)
	var f:=radius-Vector2(p.x,p.y*1.22).length()
	# Original actual macro outline and natural openings; no broad stochastic
	# shader holes. Perturb their cut edge millimetres, not their coverage.
	for h in [Vector4(-.14,.05,.081,.046),Vector4(.13,-.08,.048,.069),Vector4(.05,.26,.046,.091)]:
		f=minf(f,(Vector2((p.x-h.x)/h.z,(p.y-h.y)/h.w).length()-1.)*minf(h.z,h.w))
	return f+.0025*sin(p.x*103.+ph)*sin(p.y*109.-ph)

static func _carrier_vertex(p:Vector2,ph:float,pts:Array,tex:Array,colors:Array,keys:Dictionary)->int:
	var key:=Vector2i(roundi(p.x*1000000.),roundi(p.y*1000000.))
	if not keys.has(key):
		keys[key]=pts.size()
		# Original Mat pose y=.006..0078m; wafer-thin shell reaches water
		# instead of the former elevated 3mm thick mass.
		var y:=-.0056+.00050*cos(17.*p.x+ph)*sin(19.*p.y-4.*p.x)+.00018*cos(p.y*30.+ph)
		pts.append(Vector3(p.x,y,p.y));tex.append(p/DUCK_TILE_M)
		var light:=.83+.17*sin(p.x*10.+p.y*19.+ph)
		colors.append(Color(.119*light,.198*light,.048*light,.81))
	return keys[key]

static func _cut(tri:Array,ph:float,pts:Array,tex:Array,colors:Array,keys:Dictionary,faces:Array)->void:
	var clip:=[]
	for i in 3:
		var a:Vector2=tri[posmod(i-1,3)];var b:Vector2=tri[i]
		var fa:=_duck_field(a,ph);var fb:=_duck_field(b,ph)
		if (fa>=0.)!=(fb>=0.):clip.append((a*absf(fb)+b*absf(fa))/(absf(fa)+absf(fb)))
		if fb>=0.:clip.append(b)
	if clip.size()<3:return
	var ix:=[]
	for p:Vector2 in clip:ix.append(_carrier_vertex(p,ph,pts,tex,colors,keys))
	for j in range(1,ix.size()-1):faces.append(Vector3i(ix[0],ix[j],ix[j+1]))

static func _frond(m:Builder,at:Vector2,az:float,length:float,width:float,kind:String,lod:int)->void:
	var count:=8 if lod==0 else 6
	var points:=[Vector3(at.x,-.0048,at.y)]
	var uv:=[Vector2(.5,.5)]
	var color:=Color(.104,.203,.040,.94) if kind=='duck_mother' else Color(.143,.237,.052,.94)
	var colors:=[color]
	var f:=[]
	for j in count:
		var a:=TAU*j/count
		var p:=Vector2(cos(a)*length*.5,-sin(a)*width*.5).rotated(az)
		points.append(Vector3(at.x+p.x,-.0053+.00012*cos(a),at.y+p.y))
		uv.append(Vector2(.5+.5*cos(a),.5+.5*sin(a)))
		colors.append(color*Color(.92+.07*cos(a),.98,.94,1.))
		f.append(Vector3i(0,j+1,posmod(j+1,count)+1))
	m.shell(points,uv,colors,f,.00032,Vector3(.67,.66,.64),kind)

static func duck(k:int,lod:int)->ArrayMesh:
	var ph:float=PHASES[k]
	var n:int=[24,16,10][lod]
	var m:=Builder.new()
	var pts:=[];var tex:=[];var colors:=[];var faces:=[];var keys:={}
	for j in n:
		for i in n:
			var a:=Vector2(lerpf(-.69,.69,float(i)/n),lerpf(-.69,.69,float(j)/n));var b:=a+Vector2(1.38/n,0.);var c:=a+Vector2(1.38/n,1.38/n);var d:=a+Vector2(0.,1.38/n)
			_cut([a,c,b],ph,pts,tex,colors,keys,faces);_cut([a,d,c],ph,pts,tex,colors,keys,faces)
	m.shell(pts,tex,colors,faces,.00075,Vector3(.49,.45,.42),'carrier')
	var rng:=RandomNumberGenerator.new();rng.seed=int(SEEDS[k])+831
	var want:int=[156,38,0][lod]
	var placed:=0
	for i in 18000:
		if placed>=want:break
		var p:=Vector2(rng.randf_range(-.65,.65),rng.randf_range(-.58,.58))
		var f:=_duck_field(p,ph)
		if f<-.009 or f>.012:continue
		var a:=rng.randf()*TAU
		# actual unchanged instance scale .85–1.35 gives 2.04–4.995mm
		var length:=rng.randf_range(.0024,.00370)
		_frond(m,p,a,length,length*rng.randf_range(.53,.70),'duck_mother',lod)
		var off:=Vector2.from_angle(a+.92)*.00195
		_frond(m,p+off,a+1.61,rng.randf_range(.0024,.0030),.00135,'duck_daughter',lod)
		if placed%3==0:_frond(m,p-Vector2.from_angle(a)*.00201,a-.9,.0026,.00151,'duck_daughter',lod)
		placed+=1
	var mesh:=m.mesh();mesh.set_meta('frond_groups',placed);return mesh

static func _lily_leaf(m:Builder,at:Vector2,az:float,length:float,width:float,lod:int,young:bool,phase:float)->void:
	# Spatterdock: oval/cardiac blade, overlapping basal lobes, radially
	# curved true 3D upper and lower surfaces. Longest axis .36–.41m.
	var n:int=[28,16,10][lod];var rows:int=[4,2,1][lod]
	var cut:=.19+.03*sin(phase)
	var top:=Color(.027,.073,.019,.15)*(Color(1.4,.89,.84,1.) if young else Color.WHITE)
	var p:=[Vector3(at.x,-.0047,at.y)];var uv:=[Vector2(.5,0.)];var colors:=[top];var f:=[]
	for row in range(1,rows+1):
		var t:=float(row)/rows
		for j in range(n+1):
			var a:=cut+(TAU-2.*cut)*float(j)/n
			var profile:=.985+.012*sin(3.*a+phase)+.012*sin(7.*a-phase)-.035*exp(-pow(minf(a,TAU-a),2.)/.075)
			var q:=Vector2(cos(a)*length*.5,-sin(a)*width*.5)*t*profile
			q=q.rotated(az)
			var lift:=.0023*t+.008*t*t*(.4+.6*cos(a-phase))+.0022*t*sin(6.*a+phase)
			if young:lift+=.012*t*t*(.55+.45*cos(a-phase))
			p.append(Vector3(at.x+q.x,-.0047+lift,at.y+q.y));uv.append(Vector2(a/TAU,t))
			var g:=.87+.12*t+.09*cos(a+phase)
			colors.append(Color(top.r*g,top.g*g,top.b*g,.15))
			if row==1 and j>0:f.append(Vector3i(0,j,j+1))
			elif row>1 and j>0:
				var o:=1+(row-2)*(n+1)+j-1
				f.append(Vector3i(o,o+n+1,o+n+2));f.append(Vector3i(o,o+n+2,o+1))
	m.shell(p,uv,colors,f,.00165,Vector3(1.8,.51,.84),'lily_leaf')

static func _petal(m:Builder,at:Vector2,low:float,az:float,ext:float,w:float,lift:float,clr:Color,lod:int,kind:String)->void:
	var n:int=[4,3,2][lod];var p:=[];var tc:=[];var colors:=[];var f:=[]
	for j in range(n+1):
		var t:=float(j)/n
		# Thick, upright cupped sepals, not a large radiating lotus blossom.
		var wide:=w*(.18+.82*sin(PI*t))
		for k in 3:
			var side:=float(k-1)*wide
			var q:=Vector2(ext*t*(1.-.20*t),side).rotated(az)
			p.append(Vector3(at.x+q.x,low+lift*t*t+absf(side)*.39,at.y+q.y))
			tc.append(Vector2(k*.5,t));colors.append(clr)
			if j>0 and k>0:
				var a:=(j-1)*3+k-1;f.append(Vector3i(a,a+1,a+4));f.append(Vector3i(a,a+4,a+3))
	m.shell(p,tc,colors,f,.0008,Vector3(.77,.76,.78),kind)

static func _flower(m:Builder,at:Vector2,phase:float,lod:int)->void:
	var height:=.073+.008*sin(phase)
	m.stem(at,height)
	# Nuphar cup: six yellow outer sepals, much smaller internal petals and
	# anthers, solitary ~25–30 mm flower on a real raised stalk.
	for j in 6:_petal(m,at,height,phase+TAU*j/6.,.0155,.006,.012,Color(.80,.58,.065,.47),lod,'flower_sepal')
	for j in (9 if lod<2 else 6):_petal(m,at,height+.005,phase+.36+TAU*j/(9. if lod<2 else 6.),.008,.0031,.010,Color(.87,.66,.08,.47),lod,'flower_inner')
	for j in (8 if lod==0 else 5):
		var a:=phase+j*2.39996
		_petal(m,at+Vector2.from_angle(a)*.0026,height+.007,a,.003,.0012,.009,Color(.64,.354,.043,.62),2,'flower_stamen')

static func lily(k:int,lod:int)->ArrayMesh:
	var m:=Builder.new()
	var ids:Array=PAD_IDS[k]
	# At the far authored LOD omit one peripheral leaf just as the original
	# reduced seven to six; same bed envelope, no separate gameplay position.
	for j in ids.size():
		if lod==2 and j==1:continue
		var i:int=ids[j]
		var phase:=float(PHASES[k])+i*1.73
		_lily_leaf(m,CENTRES[k][i],AZIMUTHS[k][i],float(PAD_LENGTH[k])+.003*sin(phase),float(PAD_WIDTH[k])+.006*sin(phase*.83),lod,i==5,phase)
	if k!=1:_flower(m,Vector2(.018,.057),PHASES[k],lod)
	return m.mesh()

static func lilies()->Array:
	var result := []
	for k in 3:
		var seq := []
		for lod in 3: seq.append(lily(k,lod))
		result.append(seq)
	return result

static func forms()->Dictionary:
	var result:={"lily":lilies(),"duckweed":[]}
	for k in 3:
		var du:=[]
		for lod in 3:du.append(duck(k,lod))
		result.duckweed.append(du)
	return result
