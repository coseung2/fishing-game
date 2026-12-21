extends Node3D
var pieces=[]
var rod=Node3D.new()
var crank=Node3D.new()
var bob=Node3D.new()
var tip=Marker3D.new()
var line=MeshInstance3D.new()
var world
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
	rod.add_child(crank)
	crank.position=Vector3(-.051,-.076,-.25)
	var arm=BoxMesh.new()
	arm.size=Vector3(.012,.074,.012)
	w.draw_mesh(crank,arm,Vector3(0,-.037,0),w.material('b9a264')).layers=2
	sphere(crank,Vector3(-.025,-.074,0),Vector3(.065,.022,.023),'302c27').layers=2
	sphere(crank,Vector3(.007,0,0),Vector3(.024,.022,.022),'d8aa57').layers=2
	tip.position.z=-2.08
	rod.add_child(tip)
	add_child(bob)
	bob.hide()
	sphere(bob,Vector3.ZERO,Vector3(.105,.21,.105),'ed321c')
	sphere(bob,Vector3.UP*.12,Vector3(.06,.23,.06),'ffcf80')
	line.mesh=CylinderMesh.new()
	line.mesh.radial_segments=5
	line.mesh.rings=0
	line.material_override=w.material('e5d2a6')
	add_child(line)
	line.hide()
	for child in rod.get_children():
		if child is MeshInstance3D: child.layers=2
	line.layers=2
func update_gear(f):
	if f.winding: crank.rotate_x(-8.*get_physics_process_delta_time())
	rod.rotation.x=.18+(.91*f.power if f.phase=='charge' else 0.0)+(.24 if f.phase=='fight' and f.held else 0.0)
	rod.rotation.y=.096
	var bend=0.0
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
		connect_line(bob.position)
func connect_line(end):
	line.show()
	var delta=tip.global_position-end
	line.position=end+delta*.5
	line.basis=Basis(Quaternion(Vector3.UP,delta.normalized())).scaled_local(Vector3(.003,delta.length()*.5,.003))
func fish(parent,i,_color):
	var o=preload('res://Specimen.gd').new()
	parent.add_child(o)
	o.setup(i)
	o.set_detail(world.sun.shadow_enabled)
	return o
