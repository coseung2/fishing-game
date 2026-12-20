extends Node3D
## Rod-local dimensions in millimetres. Bake rigid fittings once, one surface per finish.
enum { GRAPHITE, ALLOY, BRASS, BRAID, RUBBER }
const FINISHES = [ ['26323c', .48, .32], ['b4c0c4', .86, .24], ['c69a54', .78, .29], ['91a584', .04, .63], ['191f23', .02, .76] ]
var used := {}
var batches: Array[SurfaceTool] = []

func _shaft(finish: int, a: Vector3, b: Vector3, r: float, end: float, sides := 32):
	used[finish] = true
	var tube := CylinderMesh.new()
	tube.bottom_radius = r * .001
	tube.top_radius = end * .001
	tube.height = a.distance_to(b) * .001
	tube.radial_segments = sides
	tube.rings = 0
	var axis := Basis(Quaternion(Vector3.UP, (b-a).normalized()))
	batches[finish].append_from(tube, 0, Transform3D(axis, (a+b)*.0005 - pivot))

func _spool(finish: int, z: float, length_mm: float, r: float, end: float):
	_shaft(finish, Vector3(0,-76,z), Vector3(0,-76,z-length_mm), r, end)

var crank: MeshInstance3D
var rotor: MeshInstance3D
const ROLLER := Vector3(-46,-76,-309)

func line_exit() -> Vector3:
	return rotor.transform * (ROLLER*.001 - rotor.position + Vector3(0,0,-.003))
var pivot := Vector3.ZERO
var spool: MeshInstance3D
var turns := 0.0

func wind(dt: float) -> void:
	turns = fposmod(turns + dt * 1.25, 5.0)
	crank.rotation.x = turns * TAU
	rotor.rotation.z = -turns * TAU * 5.2
	# One out-and-back stroke per 2.5 crank turns; no discontinuity at wrap.
	spool.position.z = -.003 * (1.0 - cos(turns * TAU / 2.5))

func _begin(origin: Vector3):
	pivot = origin
	for spec in FINISHES:
		var batch := SurfaceTool.new()
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		batches.append(batch)

func build():
	_begin(Vector3.ZERO)
	# Ribbed EVA grip meets the inner curve of the curled fingers.
	_shaft(RUBBER, Vector3(0,0,-70), Vector3(0,0,-203), 18, 18)
	for i in 16:
		var z := -77 - i*8
		_shaft(RUBBER,Vector3(0,0,z),Vector3(0,0,z-4),18.7,18.1)
	_shaft(BRASS,Vector3(0,0,-203),Vector3(0,0,-206),18,17)
	_shaft(GRAPHITE,Vector3(0,0,-206),Vector3(0,0,-267),17,15)
	_shaft(BRASS,Vector3(0,0,-267),Vector3(0,0,-270),15,14.7)
	# Foot, swept neck, gearbox and rotor skirt.
	_shaft(GRAPHITE, Vector3(0,-11,-187), Vector3(0,-11,-266), 8, 6)
	_shaft(GRAPHITE, Vector3(0,-13,-236), Vector3(0,-63,-205), 6, 13)
	_spool(GRAPHITE,-169,36,9,29)
	_spool(GRAPHITE,-205,25,29,26)
	_spool(ALLOY,-230,4,27,30)
	_spool(GRAPHITE,-234,22,30,43)
	_spool(ALLOY,-255,10,29,29)
	# Port-side crank clears the housing and the player's grip.
	_shaft(ALLOY,Vector3(25,-76,-211),Vector3(-43,-76,-211),12,10)
	_finish('Body')
	_begin(Vector3.ZERO)
	_spool(BRASS,-256,3,40,39)
	_spool(ALLOY,-259,5,39,37)
	_spool(BRAID,-264,35,35,34)
	for i in 17:
		var radius := 35.4 - i*.056
		_spool(BRAID,-264-i*2,1.45,radius,radius-.55)
	_spool(BRASS,-299,1,36,38)
	_spool(BRASS,-300,2,38,38)
	_spool(BRASS,-302,1,38,37)
	_spool(ALLOY,-303,3,37,28)
	_spool(GRAPHITE,-306,7,21,16)
	_spool(BRASS,-313,2,10,9)
	spool = _finish('Spool')
	_begin(Vector3(0,-.076,-.211))
	_shaft(BRASS,Vector3(-43,-76,-211),Vector3(-48,-76,-211),11,11)
	_shaft(GRAPHITE,Vector3(-46,-76,-211),Vector3(-60,-118,-174),7,4)
	_shaft(ALLOY,Vector3(-58,-118,-174),Vector3(-75,-118,-174),5,4)
	var knob := _load_knob()
	if knob == null:
		_shaft(RUBBER,Vector3(-71,-118,-174),Vector3(-98,-118,-174),8,12)
		_shaft(RUBBER,Vector3(-98,-118,-174),Vector3(-102,-118,-174),12,10)
		_shaft(RUBBER,Vector3(-102,-118,-174),Vector3(-105,-118,-174),10,5)
		for i in 6:
			var x := -79 - 3*i
			var r := 9.6 + .44*i
			_shaft(RUBBER,Vector3(x,-118,-174),Vector3(x-1,-118,-174),r,r)
	crank = _finish('Crank')
	if knob != null:
		crank.add_child(knob)
		knob.position = Vector3(-.071,-.042,.037)
		knob.rotation.z = PI/2
	_begin(Vector3(0,-.076,-.281))
	# Bail pivots sit outside the line pack, with the wire sweeping over its nose.
	for side in [-1,1]:
		_shaft(GRAPHITE,Vector3(side*39,-76,-250),Vector3(side*48,-76,-257),5,4)
		_shaft(GRAPHITE,Vector3(side*48,-76,-257),Vector3(side*46,-76,-281),4,5)
		_shaft(BRASS,Vector3(side*43,-76,-281),Vector3(side*49,-76,-281),5,5)
	_shaft(GRAPHITE, Vector3(-46,-76,-281), ROLLER, 5, 3)
	_shaft(ALLOY, ROLLER + Vector3.LEFT*4, ROLLER + Vector3.RIGHT*4, 3, 3)
	var last := Vector3(46,-76,-281)
	for i in range(1,21):
		var t := i*PI/20
		var point := Vector3(46*cos(t),-76-34*sin(t),-281-47*sin(t)-28*pow(t/PI,4))
		_shaft(ALLOY,last,point,1.35,1.35,8)
		last = point
	rotor = _finish('Rotor')

func _finish(label: String) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for i in batches.size():
		if not used.has(i): continue
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(FINISHES[i][0])
		mat.metallic = FINISHES[i][1]
		mat.roughness = FINISHES[i][2]
		if i == BRAID and preload('res://maps/Fidelity.gd').photoreal():
			var braid := ShaderMaterial.new()
			braid.shader = load('res://maps/photoreal/ReelBraid.gdshader')
			batches[i].set_material(braid)
		else:
			batches[i].set_material(mat)
		batches[i].commit(mesh)
	used.clear()
	batches.clear()
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.layers = 2
	part.position = pivot
	add_child(part)
	return part

# Bob exports its +Z profile as glTF +Y. Rotate onto the port crank axle.
func _load_knob() -> Node3D:
	if not preload('res://maps/Fidelity.gd').photoreal(): return null
	var style := str(ProjectSettings.get_setting('tackle/reel/knob', 'river'))
	if not style.is_valid_identifier(): return null
	var path := 'res://assets/photoreal/reel/%s.glb' % style
	if not ResourceLoader.exists(path): return null
	var scene := load(path) as PackedScene
	if scene == null: return null
	var knob := scene.instantiate() as Node3D
	knob.name = 'BobKnob'
	for part in knob.find_children('*', 'MeshInstance3D', true, false):
		part.layers = 2
	return knob
