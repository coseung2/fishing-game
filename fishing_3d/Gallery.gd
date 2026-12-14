extends Node3D
## Lays out every library model and built prop on a grid so they can be checked together.
const Props=preload('res://assets/Props.gd')
const CELL=3.2
const COLUMNS=10

var items=[]

func bounds(node,xform):
	var result=AABB()
	var first=true
	var stack=[[node,xform]]
	while stack.size():
		var entry=stack.pop_back()
		var current=entry[0]
		var world=entry[1]
		for child in current.get_children(): stack.append([child,world*child.transform])
		if current is MeshInstance3D:
			var box=world*current.get_aabb()
			result=box if first else result.merge(box)
			first=false
	return result

func label_at(pos,lines,hex):
	var l=Label3D.new()
	l.text=lines
	l.font=preload('res://Gowun.ttf')
	l.font_size=44
	l.pixel_size=.004
	l.width=760
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	l.modulate=Color(hex)
	l.outline_size=14
	l.outline_modulate=Color('0b1a1c')
	l.position=pos
	add_child(l)
	return l

func _ready():
	var manifest=JSON.parse_string(FileAccess.get_file_as_string('res://assets/catalog.json'))
	var ids=manifest.keys()
	ids.sort()
	for id in ids:
		var info=manifest[id]
		if not info.has('web_triangles'): continue
		var file='res://assets/models/'+id+'.glb'
		items.append({'name':info.name,'file':file,'tris':info.web_triangles,'zone':' / '.join(info.categories)})
	for prop in Props.catalog():
		items.append({'name':prop.name,'make':prop.make,'zone':prop.zone})
	var rows=ceili(items.size()/float(COLUMNS))
	var ground=PlaneMesh.new()
	ground.size=Vector2(COLUMNS*CELL+6,rows*CELL+8)
	var mat=StandardMaterial3D.new()
	mat.albedo_color=Color('7a7f6c')
	mat.roughness=.95
	var floor_mesh=MeshInstance3D.new()
	floor_mesh.mesh=ground
	floor_mesh.material_override=mat
	floor_mesh.position=Vector3(COLUMNS*CELL*.5-CELL*.5,0,rows*CELL*.5)
	add_child(floor_mesh)
	for i in items.size():
		var item=items[i]
		var node
		if item.has('file'): node=load(item.file).instantiate()
		else: node=item.make.call()
		add_child(node)
		var box=bounds(node,node.transform)
		var fit=minf(2.5/maxf(.01,maxf(box.size.x,box.size.z)),2.7/maxf(.01,box.size.y))
		node.scale=Vector3.ONE*fit
		box=bounds(node,node.transform)
		var column=i%COLUMNS
		var row=i/COLUMNS
		node.position=Vector3(column*CELL-box.get_center().x,-box.position.y,row*CELL-box.get_center().z)
		var kind='%dk 삼각형'%(item.tris/1000.0) if item.has('tris') else '직접 제작'
		label_at(Vector3(column*CELL,.06,row*CELL+1.42),item.name+'\n'+kind,'f4f1e2')
		var zone=label_at(Vector3(column*CELL,.06,row*CELL-1.46),item.zone,'c9d2b8')
		zone.font_size=30
	print('GALLERY rows ',rows,' items ',items.size())

func shot_points():
	var rows=ceili(items.size()/float(COLUMNS))
	var half_rows=ceili(rows/2.0)
	var half_cols=COLUMNS/2
	var points=[]
	for group in [[0,0],[half_cols,0],[0,half_rows],[half_cols,half_rows]]:
		var cx=(group[0]+half_cols/2.0)*CELL-CELL*.5
		var cz=(group[1]+half_rows/2.0)*CELL-CELL*.5
		points.append(Vector3(cx,0,cz))
	return points
