extends Node3D
var pieces=[]
var rod=Node3D.new()
var bob=Node3D.new()
var tip: Marker3D = Marker3D.new()
var line=MeshInstance3D.new()
var straight_line:=CylinderMesh.new()
var cast_line:=ImmediateMesh.new()
var world
const CAST_LINE_SECTIONS:=6
const CAST_LINE_SIDES:=5
func sphere(parent,p,size,hex):
	var g=SphereMesh.new()
	g.radial_segments=16
	g.rings=8
	var o=world.draw_mesh(parent,g,p,world.material(hex))
	o.scale=size
	return o
func setup(w,cam):
	world=w
	cam.add_child(rod)
	rod.position=Vector3(.29,-.33,-.39)
	for i in 12:
		var g=CylinderMesh.new()
		g.height=.182
		g.bottom_radius=.016-i*.001
		g.top_radius=g.bottom_radius-.001
		var o=w.draw_mesh(rod,g,Vector3(0,0,-.18*i),w.material('cd8842' if i%4==0 else '262533'))
		o.rotation.x=-PI/2
		pieces.append(o)
	for i in [2,4,6,8,10,11]:
		var guide=TorusMesh.new()
		guide.rings=12
		guide.ring_segments=5
		guide.outer_radius=.021-i*.001
		guide.inner_radius=guide.outer_radius-.002
		var ring=w.draw_mesh(rod,guide,Vector3(0,-guide.outer_radius-.007,-.18*i),w.material('857c65'))
		ring.rotation.x=PI/2
		ring.reparent(pieces[i])
	var reel=CylinderMesh.new()
	reel.top_radius=.047
	reel.bottom_radius=.048
	reel.height=.092
	w.draw_mesh(rod,reel,Vector3(0,-.076,-.25),w.material('3f4242')).rotation.x=PI/2
	for dz in [-.30,-.21]:
		var lip=CylinderMesh.new()
		lip.top_radius=.054
		lip.bottom_radius=.054
		lip.height=.009
		w.draw_mesh(rod,lip,Vector3(0,-.076,dz),w.material('b9a264')).rotation.x=PI/2
	sphere(rod,Vector3(0,-.04,-.23),Vector3(.018,.08,.018),'342e27')
	tip.position.z=-2.08
	rod.add_child(tip)
	add_child(bob)
	bob.hide()
	sphere(bob,Vector3.ZERO,Vector3(.105,.21,.105),'ed321c')
	sphere(bob,Vector3.UP*.12,Vector3(.06,.23,.06),'ffcf80')
	straight_line.radial_segments=CAST_LINE_SIDES
	straight_line.rings=0
	line.mesh=straight_line
	line.material_override=w.material('e5d2a6')
	add_child(line)
	line.hide()
	for child in rod.get_children():
		if child is MeshInstance3D: child.layers=2
	line.layers=2
func update_gear(f):
	rod.rotation.x=.18+(.91*f.power if f.phase=='charge' else 0.0)+(.24*f.tech.grip if f.phase=='fight' else 0.0)
	rod.rotation.y=.096
	var bend=0.0
	var cast_heading:=Vector3.ZERO
	var travel:=0.0
	if f.phase=='flight':
		# Follow the actual float, not a second flight clock or a fight input.
		var run: Vector3=(f.target-f.start)*Vector3(1,0,1)
		cast_heading=run.normalized()
		travel=clampf((f.bob-f.start).dot(cast_heading)/maxf(run.length(),.001),0,1)
		rod.rotation.x+=.91*f.power*(1.0-smoothstep(0.0,.30,travel))
		var take_up:=smoothstep(.46,.96,travel)
		bend=.18*4.0*take_up*(1.0-take_up)
	if f.phase=='fight':
		rod.rotation.y-=f.tech.side*.48
		rod.rotation.x+=f.tech.lift*.52-(.21 if f.tech.brake else 0.)
		bend=clampf(f.state.tension/106.,0,1)*.66
	var cursor=Vector3(0,0,.09)
	for i in pieces.size():
		var angle=-bend*pow(i/11.,1.85)
		var segment=Vector3(0,sin(angle),-cos(angle))*.18
		pieces[i].position=cursor+segment*.5
		pieces[i].rotation.x=-PI/2+angle
		cursor+=segment
	tip.position=cursor
	bob.visible=f.phase in ['fight','wait','bite','flight']
	line.visible=bob.visible
	if bob.visible:
		bob.position=f.bob
		if f.phase=='flight': _connect_cast_line(bob.position,cast_heading,travel,f.power)
		else: connect_line(bob.position)
	elif line.mesh==cast_line:
		line.mesh=straight_line
func _connect_cast_line(end: Vector3, heading: Vector3, travel: float, power: float) -> void:
	var start:=tip.global_position
	var chord:=end-start
	# The stock float starts at the eye, behind the tip. Let the line emerge
	# at zero width just beyond the tip instead of drawing it backward.
	var forward:=chord.dot(heading)
	if forward<=.02:
		line.hide()
		return
	var opening:=smoothstep(.02,.85,forward)
	var give:=smoothstep(.06,.33,travel)*(1.0-smoothstep(.46,.96,travel))
	var sag:=minf((.32+.58*power)*give*opening,.8*maxf(0.0,minf(start.y,end.y)))
	if sag==0.0 and opening==1.0:
		connect_line(end)
		return
	# Both ends stay on the real tip/float. World-down bow does not move
	# the line backward in plan view or take an above-water chord below the water surface.
	var side:=chord.cross(Vector3.UP).normalized()
	var positions:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var world_to_local:=global_transform.affine_inverse()
	var normal_to_local:=global_basis.transposed()
	for i in (CAST_LINE_SECTIONS+1):
		var u:=float(i)/CAST_LINE_SECTIONS
		var centre:=start+chord*u+Vector3.DOWN*(4.0*sag*u*(1.0-u))
		var tangent:=(chord+Vector3.DOWN*(4.0*sag*(1.0-2.0*u))).normalized()
		var across:=tangent.cross(side)
		for j in CAST_LINE_SIDES:
			var a:=TAU*j/CAST_LINE_SIDES
			var normal:=side*cos(a)+across*sin(a)
			positions.append(world_to_local*(centre+normal*(.0015*opening)))
			normals.append((normal_to_local*normal).normalized())
	cast_line.clear_surfaces()
	cast_line.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in CAST_LINE_SECTIONS:
		for j in CAST_LINE_SIDES:
			var a:=i*CAST_LINE_SIDES+j
			var b:=i*CAST_LINE_SIDES+(j+1)%CAST_LINE_SIDES
			for v in [a,b+CAST_LINE_SIDES,b,a,a+CAST_LINE_SIDES,b+CAST_LINE_SIDES]:
				cast_line.surface_set_normal(normals[v])
				cast_line.surface_add_vertex(positions[v])
	cast_line.surface_end()
	if line.mesh!=cast_line:
		line.transform=Transform3D.IDENTITY
		line.mesh=cast_line
	line.show()
func connect_line(end):
	if line.mesh!=straight_line: line.mesh=straight_line
	line.show()
	var delta=tip.global_position-end
	line.position=end+delta*.5
	line.basis=Basis(Quaternion(Vector3.UP,delta.normalized())).scaled_local(Vector3(.003,delta.length()*.5,.003))
func fish(parent,i,cm:=0.0,appearance_seed:=0):
	var o=preload('res://Specimen.gd').new()
	parent.add_child(o)
	o.setup(i,cm,appearance_seed)
	return o
