extends RefCounted
## Original Sanbit station tools, drawn in metres for the north interior wall.
## Static scenery, not inventory. No scans, external textures or gameplay RNG.

const WALL_Z := 42.0 - 2.94 + 0.075 # Inside face of Reservoir.lodge()'s solid wall.
const IRON := Color("28383c")
const STEEL := Color("95adaf")
const BRASS := Color("c69350")
const WOOD := Color("b27946")
const CREAM := Color("f0deb0")
const ENAMEL := Color("247579")
const VERMILION := Color("d35431")

var _surface := SurfaceTool.new()
var _finish := StandardMaterial3D.new()


func place(world: Node3D) -> void:
	var group := Node3D.new()
	group.name = &"StationEquipment"
	group.position.z = WALL_Z
	world.add_child(group)
	_finish.vertex_color_use_as_albedo = true
	_finish.vertex_color_is_srgb = true
	_finish.roughness = 0.58
	# Local +Z faces the room. Mounts enter the wall 2 mm. All parts stay
	# inside the 32 cm capsule standoff and well clear of the counter.
	_hang(group, &"rescue_paddle", Vector2(6.06, 2.06), _paddle)
	_hang(group, &"hanging_scale", Vector2(6.68, 2.28), _scale)
	_hang(group, &"split_ring_pliers", Vector2(7.16, 2.22), _pliers)
	_hang(group, &"measuring_board", Vector2(6.92, 1.66), _board)


func _hang(group: Node3D, id: StringName, center: Vector2, build: Callable) -> void:
	_surface.clear()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	build.call()
	_surface.index()
	var tool := MeshInstance3D.new()
	tool.name = id
	tool.position = Vector3(center.x, center.y, 0.0)
	tool.mesh = _surface.commit()
	tool.material_override = _finish
	tool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tool.visibility_range_end = 18.0
	group.add_child(tool)


func _paddle() -> void:
	# A pair of pegs carries the T-grip. Laminated spine, brass drip stop,
	# two contrasting bands and a dark replaceable heel on the blade.
	for side: float in [-1.0, 1.0]:
		_pin(side * 0.044, 0.627, -0.002, 0.022, 0.021, IRON)
		_pin(side * 0.044, 0.627, 0.016, 0.094, 0.011, BRASS)
	_round(Vector3(-0.073, 0.658, 0.062), Vector3(0.073, 0.658, 0.062), 0.022, WOOD)
	_round(Vector3(0, -0.285, 0.062), Vector3(0, 0.66, 0.062), 0.017, WOOD)
	_round(Vector3(0, -0.157, 0.062), Vector3(0, -0.138, 0.062), 0.039, BRASS)
	_round(Vector3(0, -0.18, 0.062), Vector3(0, -0.153, 0.062), 0.022, IRON)
	_strip(Vector2(0, -0.242), Vector2(0, -0.392), 0.038, 0.206, 0.062, 0.024, ENAMEL)
	_strip(Vector2(0, -0.392), Vector2(0, -0.707), 0.206, 0.224, 0.062, 0.024, ENAMEL)
	_strip(Vector2(0, -0.707), Vector2(0, -0.754), 0.224, 0.177, 0.062, 0.024, IRON)
	_strip(Vector2(0, -0.25), Vector2(0, -0.563), 0.032, 0.006, 0.077, 0.009, WOOD)
	_strip(Vector2(0, -0.58), Vector2(0, -0.604), 0.212, 0.212, 0.075, 0.0, CREAM)
	_strip(Vector2(0, -0.616), Vector2(0, -0.67), 0.214, 0.216, 0.075, 0.0, VERMILION)


func _scale() -> void:
	# Round spring scale. The hook hangs from the lower shackle, not the wall.
	_pin(0, 0.207, -0.002, 0.078, 0.017, BRASS)
	_strip(Vector2(0, 0.207), Vector2(0, -0.198), 0.041, 0.027, 0.046, 0.022, STEEL)
	_pin(0, 0, 0.013, 0.072, 0.145, IRON, 32)
	_pin(0, 0, 0.068, 0.082, 0.15, BRASS, 32)
	_pin(0, 0, 0.081, 0.088, 0.133, CREAM, 32)
	for mark: int in 21:
		var direction := Vector2.DOWN.rotated(deg_to_rad(135.0 - 13.5 * mark))
		var inner := 0.084 if mark % 5 == 0 else 0.105
		_strip(direction * inner, direction * 0.122, 0.005, 0.007, 0.089, 0.0, IRON)
	_strip(Vector2(0.024, 0.024), Vector2(-0.074, -0.074), 0.016, 0.005, 0.091, 0.0, VERMILION)
	_pin(0, 0, 0.086, 0.097, 0.014, IRON)
	var hook := PackedVector2Array([Vector2(0, -0.19), Vector2(0, -0.259),
			Vector2(-0.029, -0.288), Vector2(-0.022, -0.326), Vector2(0.014, -0.341),
			Vector2(0.048, -0.323), Vector2(0.056, -0.292)])
	for i in range(1, hook.size()):
		var a := hook[i - 1]
		var b := hook[i]
		_round(Vector3(a.x, a.y, 0.046), Vector3(b.x, b.y, 0.046), 0.009, STEEL)


func _pliers() -> void:
	# Magnetic backing, forged jaws with a split-ring tooth, dipped handles.
	_pin(0, 0, -0.002, 0.042, 0.045, IRON)
	for side: float in [-1.0, 1.0]:
		var elbow := Vector2(side * 0.038, -0.068)
		var handle := Vector2(side * 0.048, -0.153)
		var inset: float = 0.046 + side * 0.006
		_strip(Vector2(side * -0.007, 0.09), Vector2.ZERO, 0.006, 0.024, inset, 0.013, STEEL)
		_strip(Vector2.ZERO, elbow, 0.024, 0.014, inset, 0.013, STEEL)
		_strip(elbow * 0.78, handle, 0.022, 0.029, inset, 0.022, VERMILION)
		_strip(handle, Vector2(side * 0.058, -0.166), 0.029, 0.024, inset, 0.022, IRON)
	_strip(Vector2(-0.01, 0.087), Vector2(0.002, 0.087), 0.009, 0.003, 0.052, 0.011, STEEL)
	_pin(0, 0, 0.035, 0.063, 0.018, BRASS)
	_pin(0, 0, 0.06, 0.066, 0.007, IRON)


func _board() -> void:
	# One metre between end marks. Paint the graduations directly as front
	# faces instead of drawing a box, text label or texture for every tick.
	_strip(Vector2(-0.55, 0), Vector2(0.55, 0), 0.165, 0.165, 0.015, 0.034, WOOD)
	_strip(Vector2(-0.521, 0), Vector2(0.521, 0), 0.135, 0.135, 0.034, 0.009, CREAM)
	_strip(Vector2(-0.507, -0.073), Vector2(-0.507, 0.073), 0.014, 0.014, 0.063, 0.068, IRON)
	for mark: int in 101:
		var x := -0.5 + 0.01 * mark
		var major := mark % 10 == 0
		var height := 0.091 if major else (0.054 if mark % 5 == 0 else 0.03)
		var width := 0.005 if major else 0.002
		var paint := VERMILION if mark % 50 == 0 else IRON
		_strip(Vector2(x, 0.057), Vector2(x, 0.057 - height), width, width, 0.04, 0.0, paint)
	for side: float in [-1.0, 1.0]:
		_pin(side * 0.535, 0, 0.03, 0.037, 0.008, BRASS)


func _pin(x: float, y: float, back: float, front: float, radius: float,
		paint: Color, sides: int = 8) -> void:
	_round(Vector3(x, y, back), Vector3(x, y, front), radius, paint, sides)


func _round(a: Vector3, b: Vector3, radius: float, paint: Color, sides: int = 8) -> void:
	var axis := (b - a).normalized()
	var guide := Vector3.RIGHT if absf(axis.y) > 0.9 else Vector3.UP
	var u := guide.cross(axis).normalized() * radius
	var v := axis.cross(u)
	var before := u
	for i: int in sides:
		var angle := TAU * (i + 1) / sides
		var after := u * cos(angle) + v * sin(angle)
		_triangle(a, a + before, a + after, paint)
		_triangle(b, b + after, b + before, paint)
		_quad(a + before, b + before, b + after, a + after, paint)
		before = after


func _strip(a: Vector2, b: Vector2, w0: float, w1: float,
		z: float, thickness: float, paint: Color) -> void:
	var right := Vector3(b.y - a.y, a.x - b.x, 0).normalized() * 0.5
	var p := Vector3(a.x, a.y, z) + Vector3.BACK * (thickness * 0.5)
	var q := Vector3(b.x, b.y, z) + Vector3.BACK * (thickness * 0.5)
	var rim := PackedVector3Array([p - right * w0, q - right * w1, q + right * w1, p + right * w0])
	_quad(rim[0], rim[1], rim[2], rim[3], paint)
	if thickness <= 0.0:
		return
	var back := Vector3.FORWARD * thickness
	_quad(rim[3] + back, rim[2] + back, rim[1] + back, rim[0] + back, paint)
	for i: int in 4:
		var edge := rim[(i + 1) % 4]
		_quad(rim[i] + back, edge + back, edge, rim[i], paint)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, paint: Color) -> void:
	_triangle(a, b, c, paint)
	_triangle(a, c, d, paint)


func _triangle(a: Vector3, b: Vector3, c: Vector3, paint: Color) -> void:
	# Clockwise when viewed from outside in Godot.
	_surface.set_normal((c - a).cross(b - a).normalized())
	_surface.set_color(paint)
	_surface.add_vertex(a)
	_surface.add_vertex(b)
	_surface.add_vertex(c)
