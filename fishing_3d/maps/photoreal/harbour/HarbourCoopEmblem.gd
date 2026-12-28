extends RefCounted
## The round mark of the made-up 솔바람 어민회: a wind-bent sea pine over two
## swells, inside a blue rim. Drawn for this game and like no real
## cooperative's mark, whose logos are trademarks and stay out of it.
## Cut from sheet, in real relief: +Z faces out, one unit is the outer radius.
const RIM:=Color('0d3f78')
const FACE:=Color('e9ece8')
const PINE:=Color('1c5a4a')
const SEA:=Color('1b6aa8')


static func _round(radius:float,at:=Vector2.ZERO,wide:=1.0,count:=72)->PackedVector2Array:
	var out:=PackedVector2Array()
	for i in count:
		var a:=TAU*i/count
		out.append(at+Vector2(cos(a)*wide,sin(a))*radius)
	return out


## A pad of needles: flat below, lobed above.
static func _pad(at:Vector2,half:float,high:float)->PackedVector2Array:
	var out:=PackedVector2Array()
	for i in 49:
		var a:=PI*i/48.0
		var lobe:=1.0+.10*absf(sin(a*3.5))
		out.append(at+Vector2(cos(a)*half*lobe,sin(a)*high*lobe))
	for i in range(1,12):
		var u:=i/12.0
		out.append(at+Vector2(lerpf(-half,half,u),-.18*high*sin(u*PI)))
	return out


static func _swell(low:float,thick:float,shift:float)->PackedVector2Array:
	var out:=PackedVector2Array()
	for i in 61:
		var x:=lerpf(-1.0,1.0,i/60.0)
		out.append(Vector2(x,low+.055*sin(x*7.4+shift)))
	for i in range(60,-1,-1):
		var x:=lerpf(-1.0,1.0,i/60.0)
		out.append(Vector2(x,low+thick+.055*sin(x*7.4+shift)))
	return out


static func _cut(tool:SurfaceTool,shape:PackedVector2Array,back:float,front:float,colour:Color)->void:
	if Geometry2D.is_polygon_clockwise(shape): shape.reverse()
	var faces:=Geometry2D.triangulate_polygon(shape)
	tool.set_color(colour)
	tool.set_normal(Vector3.BACK)
	for i in range(0,faces.size(),3):
		var a:=shape[faces[i]]
		var b:=shape[faces[i+1]]
		var c:=shape[faces[i+2]]
		if (b-a).cross(c-a)>0.0:
			var held:=b
			b=c
			c=held
		for p:Vector2 in [a,b,c]: tool.add_vertex(Vector3(p.x,p.y,front))
	for i in shape.size():
		var a:=shape[i]
		var b:=shape[(i+1)%shape.size()]
		var way:=(b-a).normalized()
		tool.set_normal(Vector3(way.y,-way.x,0))
		for p:Vector3 in [Vector3(a.x,a.y,back),Vector3(b.x,b.y,front),Vector3(b.x,b.y,back),Vector3(a.x,a.y,back),Vector3(a.x,a.y,front),Vector3(b.x,b.y,front)]: tool.add_vertex(p)


static func build()->ArrayMesh:
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cut(tool,_round(1.0),0.0,.085,RIM)
	var face:=_round(.86)
	_cut(tool,face,.085,.10,FACE)
	for swell:Array in [[-.66,.16,.4],[-.38,.10,1.7]]:
		for part:PackedVector2Array in Geometry2D.intersect_polygons(_swell(swell[0],swell[1],swell[2]),face):
			_cut(tool,part,.10,.125,SEA)
	# The trunk leans off the wind and forks once.
	_cut(tool,PackedVector2Array([Vector2(-.24,-.20),Vector2(-.08,-.20),Vector2(-.05,-.02),Vector2(.05,.16),Vector2(.17,.36),Vector2(.10,.40),Vector2(-.03,.22),Vector2(-.14,.06)]),.10,.120,PINE)
	_cut(tool,PackedVector2Array([Vector2(-.12,.04),Vector2(-.08,.13),Vector2(-.30,.20),Vector2(-.33,.16)]),.10,.119,PINE)
	_cut(tool,_pad(Vector2(-.34,.17),.25,.13),.10,.124,PINE)
	_cut(tool,_pad(Vector2(.30,.18),.29,.14),.10,.126,PINE)
	_cut(tool,_pad(Vector2(.10,.40),.38,.20),.10,.130,PINE)
	tool.index()
	return tool.commit()
