extends RefCounted
## Visual-only Brazilian shield outside the playable circle. Real triangle
## interpolation is also used by root/leaf anchor assembly. Never edit land,
## collisions, logic height, map RNG or shared weather.
const GRID_HALF := 220.0
const STEP := 2.0
const WIDTH := 221
const INNER := 86.0
const OUTER := 216.0
const ORIGINAL_HALF := 110.0
const TILES := 10
const TILE_CELLS := 22
const SHADER := preload('res://maps/photoreal/CasimbuOuterRidges.gdshader')
var heights := PackedFloat32Array()
var covered := PackedByteArray()
var colours := PackedColorArray()
var terrain_triangles := 0
var holder:Node3D

static func _material()->ShaderMaterial:
	var mat:=ShaderMaterial.new()
	mat.shader=SHADER
	for pair in [['soil','forest_leaves_03'],['rock','dark_rock']]:
		var prefix:String='res://assets/photoreal/'+pair[1]
		for suffix in ['_diff.webp','_nor.webp','_arm.webp']:
			if not ResourceLoader.exists(prefix+suffix):return null
		mat.set_shader_parameter(pair[0],load(prefix+'_diff.webp'))
		mat.set_shader_parameter(pair[0]+'_n',load(prefix+'_nor.webp'))
		mat.set_shader_parameter(pair[0]+'_arm',load(prefix+'_arm.webp'))
	return mat

## Explicit visual height formula. Original terrain caps elevations at 26 m;
## outside walk bounds, low weathered knolls and unequal shoulders hide its
## straight truncation. The old far mountains still supply the distant crest.
static func form(world,x:float,z:float)->float:
	var rad:=Vector2(x,z).length()
	var d:=float(world.shore(x,z))
	var map_h:=float(world.drawn_height(x,z)) if maxf(absf(x),absf(z))<=ORIGINAL_HALF else float(world.height(x,z))
	var extent:=maxf(absf(x),absf(z))
	var land:=smoothstep(.8,7.0,d)
	# Beyond the authored water plane, close the distant drainage in low
	# rising land instead of leaving an unrendered water channel.
	land=maxf(land,smoothstep(116.0,146.0,extent))
	var knolls:=3.8*sin(x*.039+1.2*sin(z*.045))+2.8*cos(z*.058-x*.019)+1.5*sin(z*.112+x*.091)
	var ribs:=.68*sin(x*.33+z*.14)+.42*cos(z*.40-x*.17)
	var rise:=6.7+knolls*.52+ribs*.65
	# Start under the existing mesh; beyond 94m the outer hilly surface
	# rises positively so the original cap cannot poke through this join.
	var skirt:=smoothstep(INNER,102.0,rad)
	var near_h:=map_h-.12 + skirt*maxf(.24,rise)*land
	# Continue the river's genuine lower run wherever it is still within
	# this background. Land transitions to shield hills, not the map's cap.
	var wide:=smoothstep(114.0,154.0,maxf(absf(x),absf(z)))
	var h:=lerpf(near_h,lerpf(map_h,23.4+knolls+ribs,land),wide)
	# Overlap the first old ridge at ~200m: its foothill is underneath this
	# low outer shoulder, and its own crest is left alone.
	var back:=smoothstep(182.0,212.0,rad)
	h=lerpf(h,lerpf(map_h,-2.2,land),back)
	# Beyond the authored water plane, stop an open bed at the far edge;
	# this floor is blended away again below the old mountain foothills.
	return lerpf(h,maxf(h,.25),smoothstep(112.0,124.0,extent)*(1.0-back))

func _index(i:int,j:int)->int:return j*WIDTH+i
func _grid(x:float,z:float)->Vector2:return Vector2((x+GRID_HALF)/STEP,(z+GRID_HALF)/STEP)

## The same every time, so kept in the place's baked file.
func build_field(world)->void:
	var made:Array=world.keep('ridge_field',_field.bind(world))
	heights=made[0]
	colours=made[1]
	covered=made[2]

func _field(world)->Array:
	heights.resize(WIDTH*WIDTH)
	colours.resize(WIDTH*WIDTH)
	covered.resize((WIDTH-1)*(WIDTH-1))
	for j in WIDTH:
		for i in WIDTH:
			var x:=float(i)*STEP-GRID_HALF
			var z:=float(j)*STEP-GRID_HALF
			heights[_index(i,j)]=form(world,x,z)
			colours[_index(i,j)]=world.ground_color(x,z)
	for j in WIDTH-1:
		for i in WIDTH-1:
			# Entire cell lies beyond 86m: do not enter the playable disk.
			var a:=Vector2(i*STEP-GRID_HALF,j*STEP-GRID_HALF)
			var center:=a+Vector2.ONE*STEP*.5
			if center.length()>=INNER+STEP*.7071068 and center.length()<=OUTER:
				covered[j*(WIDTH-1)+i]=1
	return [heights,colours,covered]

func has_surface(x:float,z:float)->bool:
	var f:=_grid(x,z)
	var i:=floori(f.x)
	var j:=floori(f.y)
	return i>=0 and j>=0 and i<WIDTH-1 and j<WIDTH-1 and covered[j*(WIDTH-1)+i]!=0

## The same diagonal split as the source ground: a-b-d and a-d-c.
func terrain_y(x:float,z:float)->float:
	var f:=_grid(x,z)
	var i:=clampi(floori(f.x),0,WIDTH-2)
	var j:=clampi(floori(f.y),0,WIDTH-2)
	var u:=clampf(f.x-i,0.,1.)
	var v:=clampf(f.y-j,0.,1.)
	var a:=heights[_index(i,j)]
	var d:=heights[_index(i+1,j+1)]
	if u>=v:
		var b:=heights[_index(i+1,j)]
		return a+u*(b-a)+v*(d-b)
	var c:=heights[_index(i,j+1)]
	return a+v*(c-a)+u*(d-c)

func support_y(world,x:float,z:float)->float:
	var inside:=maxf(absf(x),absf(z))<=ORIGINAL_HALF
	if not has_surface(x,z):return float(world.drawn_height(x,z))
	var y:=terrain_y(x,z)
	return maxf(y,float(world.drawn_height(x,z))) if inside else y

func _vertex(i:int,j:int)->Vector3:
	return Vector3(i*STEP-GRID_HALF,heights[_index(i,j)],j*STEP-GRID_HALF)

func _normal(i:int,j:int)->Vector3:
	var l:=maxi(i-1,0)
	var r:=mini(i+1,WIDTH-1)
	var b:=maxi(j-1,0)
	var f:=mini(j+1,WIDTH-1)
	var dx:=(heights[_index(r,j)]-heights[_index(l,j)])/maxf(STEP*(r-l),.1)
	var dz:=(heights[_index(i,f)]-heights[_index(i,b)])/maxf(STEP*(f-b),.1)
	return Vector3(-dx,1.,-dz).normalized()

func _tile(tx:int,tz:int,mat:Material)->MeshInstance3D:
	return _tile_node(tx,tz,_tile_arrays(tx,tz),mat)

## Every tile's arrays, row by row; empty for a tile with nothing to draw.
func _all_tiles()->Array:
	var out:=[]
	for tz in TILES:
		for tx in TILES:out.append(_tile_arrays(tx,tz))
	return out

func _tile_arrays(tx:int,tz:int)->Array:
	var ix:=tx*TILE_CELLS
	var iz:=tz*TILE_CELLS
	var inds:=PackedInt32Array()
	var points:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var tint:=PackedColorArray()
	var width:=TILE_CELLS+1
	for j in width:
		for i in width:
			points.append(_vertex(ix+i,iz+j))
			normals.append(_normal(ix+i,iz+j))
			tint.append(colours[_index(ix+i,iz+j)])
			if i==TILE_CELLS or j==TILE_CELLS or covered[(iz+j)*(WIDTH-1)+ix+i]==0:continue
			var a:=j*width+i
			inds.append_array([a,a+1,a+width+1,a,a+width+1,a+width])
	if inds.is_empty():return []
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=points
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=tint
	arrays[Mesh.ARRAY_INDEX]=inds
	return arrays

func _tile_node(tx:int,tz:int,arrays:Array,mat:Material)->MeshInstance3D:
	if arrays.is_empty():return null
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var node:=MeshInstance3D.new()
	node.name='CasimbuOuterSlope_%d_%d'%[tx,tz]
	node.mesh=mesh
	node.material_override=mat
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	terrain_triangles+=floori((arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size()/3.0)
	return node

static func add(world):
	if not world.scanned:return null
	var mat:=_material()
	if mat==null:return null
	var shape=load('res://maps/photoreal/CasimbuOuterRidges.gd').new()
	shape.build_field(world)
	var root:=Node3D.new()
	root.name='CasimbuOuterShield'
	var tiles:Array=world.keep('ridge_tiles',shape._all_tiles)
	for tz in TILES:
		for tx in TILES:
			var node:MeshInstance3D=shape._tile_node(tx,tz,tiles[tz*TILES+tx],mat)
			if node!=null:root.add_child(node)
	shape.holder=root
	root.set_meta('outer_triangles',shape.terrain_triangles)
	world.add_child(root)
	return shape

## Preserve all original XZ and branch bases; move Y only to the actual visible
## surface. For the inner trees the real drawn surface is used as well. The
## caller preserves original solid() positions, and leaf sockets stay exact.
func seat(world,poses:Array)->Array:
	var result:=[]
	for old:Transform3D in poses:
		var at:=old.origin
		at.y=support_y(world,at.x,at.z)-.40
		result.append(Transform3D(old.basis,at))
	return result

## Optional sparse background gallery wood outside original forest domain.
## The Local foliage assembler may use these stable transforms/sockets, so
## no bare new tree is forced into the scene by add() alone.
func outer_forest(world)->Array:
	var rng:=RandomNumberGenerator.new()
	rng.seed=52817901
	var out:=[]
	for z in range(-194,195,10):
		for x in range(-194,195,10):
			var p:=Vector2(x+rng.randf_range(-3.,3.),z+rng.randf_range(-3.,3.))
			if maxf(absf(p.x),absf(p.y))<=122. or p.length()>192. or not has_surface(p.x,p.y):continue
			if float(world.shore(p.x,p.y))<4.:continue
			var y:=support_y(world,p.x,p.y)
			if y<1.0:continue
			var grove:=.5+.27*sin(p.x*.078+p.y*.061)+.21*sin(p.y*.103-p.x*.049)
			var north:=1.0+.25*(1.0-smoothstep(-120.,-35.,p.y))
			if rng.randf()>minf(.94,grove*.77*north):continue
			var h:=rng.randf_range(8.,15.)
			out.append(Transform3D(Basis(Vector3.UP,rng.randf()*TAU).scaled(Vector3(1.2,1.,1.2)*h),Vector3(p.x,y-.4,p.y)))
	return out
