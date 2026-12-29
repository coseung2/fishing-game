extends Node3D
## The corner of the auction hall where the day is chalked up: a green board on
## two timber posts under an enamel lamp, and beside it the desk where the
## catch is weighed, with its dial scale, the day book and the auctioneer's
## bell, trays stacked by it and laid out along the floor for the morning.
## The node stands at the board's middle and faces out of it along z; everything
## below is in that frame. What the board says comes from FishMarket, written
## again when the date turns.

const FishMarket := preload("res://scripts/shop/FishMarket.gd")
const Catalog := preload("res://scripts/data/SanbitCatchProfile.gd")
const Timber := preload("res://maps/photoreal/Timber.gd")
const Mesher := preload("res://assets/AquariumMeshes.gd")
const Props := preload("res://assets/Props.gd")
const RockKit := preload("res://maps/RockKit.gd")
const SIZE := Vector2(2.5, 1.24)
## Texels of the writing to a metre of board.
const FINE := 640.0
## The desk's middle and the top it is worked at, from the board.
const DESK := Vector2(-3.4, .38)
const DESK_TALL := .80
## The underside of the rebuilt hall roof over the quay apron.
const CEILING_Y := 4.61

var day := -1
var _slate: ShaderMaterial
var _writing: SubViewport
var _look_again := 0.0
## The hall's floor, below the board's middle.
var _foot := -1.42
var _ceiling := 1.89


func _init(place = null, at := Transform3D.IDENTITY) -> void:
	name = &"MarketStall"
	transform = at
	if place == null: return
	_foot = 1.30 - at.origin.y
	_ceiling = CEILING_Y - at.origin.y
	_board(place)
	_desk(place)
	_trays(place)


## An open fish tray, 62 by 40 cm: a floor, four sides, a rolled rim.
static func _tray(tool: SurfaceTool, lie: Transform3D) -> void:
	Timber.piece(tool, lie * Transform3D(Basis(), Vector3(0, .012, 0)), Vector3(.60, .024, .40), .005)
	for s: float in [-1.0, 1.0]:
		Timber.piece(tool, lie * Transform3D(Basis(), Vector3(0, .085, s * .195)), Vector3(.62, .17, .018), .006)
		Timber.piece(tool, lie * Transform3D(Basis(), Vector3(s * .30, .085, 0)), Vector3(.018, .17, .40), .006)
		Timber.piece(tool, lie * Transform3D(Basis(), Vector3(0, .165, s * .205)), Vector3(.64, .018, .03), .006)


func _ready() -> void:
	_chalk(FishMarket.today())


func _process(dt: float) -> void:
	_look_again -= dt
	if _look_again > 0.0: return
	_look_again = 5.0
	if day != FishMarket.today(): _chalk(FishMarket.today())


# --- The board ----------------------------------------------------------------------

func _board(place) -> void:
	var wood: Material = Timber.finish("weathered_brown_planks", .9, Color("8c9a92"), .88)
	var frame := Mesher.surface()
	for s: float in [-1.0, 1.0]:
		# The posts stand behind the frame, each on a sole plate with a brace back.
		var x := s * (SIZE.x * .5 - .16)
		Timber.piece(frame, Transform3D(Basis(), Vector3(x, (_foot + .80) * .5, -.075)), Vector3(.09, .80 - _foot, .07), .008)
		Timber.piece(frame, Transform3D(Basis(), Vector3(x, _foot + .035, -.10)), Vector3(.10, .07, .74), .010)
		Timber.piece(frame, Transform3D(Basis(Vector3.RIGHT, .52), Vector3(x, _foot + .46, -.255)), Vector3(.06, .86, .045), .007)
		Timber.piece(frame, Transform3D(Basis(), Vector3(s * (SIZE.x * .5 + .028), 0, 0)), Vector3(.075, SIZE.y + .13, .055), .009)
	for s: float in [-1.0, 1.0]:
		Timber.piece(frame, Transform3D(Basis(), Vector3(0, s * (SIZE.y * .5 + .030), .001)), Vector3(SIZE.x - .018, .075, .053), .009)
	Timber.piece(frame, Transform3D(Basis(), Vector3(0, _foot + .30, -.075)), Vector3(SIZE.x - .30, .08, .035), .008)
	# The ledge the chalk lies on, with its lip.
	Timber.piece(frame, Transform3D(Basis(), Vector3(0, -SIZE.y * .5 - .072, .062)), Vector3(SIZE.x * .72, .020, .105), .006)
	Timber.piece(frame, Transform3D(Basis(), Vector3(0, -SIZE.y * .5 - .058, .112)), Vector3(SIZE.x * .72, .030, .014), .005)
	Timber.put(self, frame, wood, Transform3D.IDENTITY, 120.0)
	var slate := Mesher.surface()
	Timber.piece(slate, Transform3D(), Vector3(SIZE.x, SIZE.y, .022), .003)
	_slate = ShaderMaterial.new()
	_slate.shader = load("res://maps/photoreal/Chalkboard.gdshader")
	_slate.set_shader_parameter("size", SIZE)
	Timber.put(self, slate, _slate, Transform3D.IDENTITY, 120.0)
	# Stubs of chalk and the felt wiper.
	var ledge := -SIZE.y * .5 - .062
	for k in 5:
		var chalk := Mesher.surface()
		var long: float = [.062, .035, .048, .026, .055][k]
		Mesher.lathe(chalk, Vector3.ZERO, PackedVector2Array([Vector2(.0006, 0), Vector2(.0048, .0008), Vector2(.0054, .004), Vector2(.0052, long - .003), Vector2(.0036, long), Vector2(.0006, long + .0006)]), 12)
		var lie := Transform3D(Basis(Vector3.UP, [.2, -.5, .1, 1.1, -.15][k]) * Basis(Vector3.BACK, PI * .5), Vector3([-.52, -.41, .18, .29, .40][k], ledge + .0055, .07 + .012 * (k % 2)))
		Timber.put(self, chalk, place.paint("f2e27a" if k == 1 else "f2efe8", .9), lie, 12.0)
	var wiper := Mesher.surface()
	Timber.piece(wiper, Transform3D(Basis(Vector3.UP, .12), Vector3(-.12, ledge + .034, .068)), Vector3(.135, .022, .048), .006)
	Timber.put(self, wiper, wood, Transform3D.IDENTITY, 20.0)
	var felt := Mesher.surface()
	for k in 5: Timber.piece(felt, Transform3D(Basis(Vector3.UP, .12), Vector3(-.12, ledge + .0115, .068) + Basis(Vector3.UP, .12) * Vector3(-.052 + k * .026, 0, 0)), Vector3(.023, .023, .046), .006)
	Timber.put(self, felt, place.paint("4a4f4c", .97), Transform3D.IDENTITY, 20.0)
	_lamp(place, Vector3(0, SIZE.y * .5 + .06, -.05), .62, Vector3(0, -.10, 0))
	place.solid(_in_map(Vector3(0, (_foot + SIZE.y * .5) * .5 - .05, -.04)), Vector3(SIZE.x + .12, SIZE.y * .5 - _foot + .1, .30))


## A place in the map's own frame, before the node is in the scene.
func _in_map(at: Vector3) -> Vector3: return transform * at


## An enamel shade on a bent pipe, reaching `out` over what it lights.
func _lamp(place, from: Vector3, out: float, aim: Vector3) -> void:
	var pipe := PackedVector3Array()
	for k in 15:
		var t := k / 14.0
		pipe.append(from + Vector3(0, .50 * sin(minf(1.0, t * 1.5) * PI * .5) - .16 * pow(maxf(0.0, t - .55) / .45, 2.0), out * pow(t, 1.7)))
	Props.bar(self, pipe, .011, place.paint("2d2f31", .5, .4), 12).visibility_range_end = 60.0
	var head := pipe[-1]
	var way := (head - pipe[-2]).lerp((aim - head).normalized(), .7).normalized()
	_shade(place, head, way)


## The shade itself, white within and green without, its bulb and its light.
func _shade(place, head: Vector3, way: Vector3) -> void:
	var turn := Basis(Quaternion(Vector3.UP, -way)) if absf(way.y) < .9999 else Basis()
	var at := Transform3D(turn, head)
	var outer := Mesher.surface()
	Mesher.lathe(outer, Vector3.ZERO, PackedVector2Array([Vector2(.176, -.142), Vector2(.180, -.136), Vector2(.170, -.112), Vector2(.112, -.052), Vector2(.052, -.026), Vector2(.034, -.018), Vector2(.032, .030), Vector2(.024, .040), Vector2(.0006, .041)]), 36)
	Timber.put(self, outer, place.paint("2c6f59", .34), at, 60.0)
	var inner := Mesher.surface()
	Mesher.lathe(inner, Vector3.ZERO, PackedVector2Array([Vector2(.0006, -.030), Vector2(.050, -.032), Vector2(.108, -.058), Vector2(.166, -.116), Vector2(.176, -.142)]), 36)
	# The inside is seen from below: the same outline drawn the other way round.
	var white: StandardMaterial3D = place._flat_paint("f4f2ec", .35, 0.0)
	white.emission_enabled = true
	white.emission = Color("ffdcae")
	white.emission_energy_multiplier = .55
	var lined := Timber.put(self, _inside_out(inner), white, at, 60.0)
	lined.set_meta(&"open", true)
	lined.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bulb := Mesher.surface()
	Mesher.lathe(bulb, Vector3.ZERO, PackedVector2Array([Vector2(.0006, -.122), Vector2(.016, -.119), Vector2(.029, -.104), Vector2(.031, -.088), Vector2(.022, -.066), Vector2(.015, -.050), Vector2(.015, -.034)]), 20)
	Timber.put(self, bulb, place.glow("ffd9a0", 3.2), at, 60.0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := SpotLight3D.new()
	light.position = head + way * .10
	light.basis = Basis.looking_at(way, Vector3.UP if absf(way.y) < .95 else Vector3.BACK)
	light.light_color = Color("ffd6a4")
	light.light_energy = 1.9
	light.light_specular = .35
	light.spot_range = 2.7
	light.spot_angle = 58.0
	light.spot_angle_attenuation = 1.2
	light.distance_fade_enabled = true
	light.distance_fade_begin = 60.0
	light.distance_fade_length = 15.0
	add_child(light)


static func _inside_out(tool: SurfaceTool) -> SurfaceTool:
	# Only CPU vertices are needed. Match the old intermediate mesh's
	# 16-bit octahedral normal encoding before reversing its inside face.
	var arrays := tool.commit_to_arrays()
	var out := Mesher.surface()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i in n.size():
		var packed := (n[i].octahedron_encode() * 65535.0).floor()
		n[i] = Vector3.octahedron_decode(packed / 65535.0)
	for i in range(0, v.size(), 3):
		for k: int in [0, 2, 1]: Mesher._vert(out, v[i + k], -n[i + k], uv[i + k])
	return out


# --- The desk -----------------------------------------------------------------------

func _desk(place) -> void:
	var mid := Vector3(DESK.x, _foot, DESK.y)
	var steel: Material = place.paint("6d7378", .5, .6)
	var legs := Mesher.surface()
	for x: float in [-.88, .88]:
		for z: float in [-.31, .31]:
			# Angle iron, its corner outward.
			Timber.piece(legs, Transform3D(Basis(), mid + Vector3(x, .38, z - signf(z) * .018)), Vector3(.005, .76, .042), .0015)
			Timber.piece(legs, Transform3D(Basis(), mid + Vector3(x - signf(x) * .018, .38, z)), Vector3(.042, .76, .005), .0015)
			Timber.piece(legs, Transform3D(Basis(), mid + Vector3(x - signf(x) * .012, .006, z - signf(z) * .012)), Vector3(.07, .012, .07), .003)
	for z: float in [-.31, .31]:
		for y: float in [.735, .20]: Timber.piece(legs, Transform3D(Basis(), mid + Vector3(0, y, z)), Vector3(1.76, .045, .006), .0015)
	for x: float in [-.88, .88]:
		for y: float in [.735, .20]: Timber.piece(legs, Transform3D(Basis(), mid + Vector3(x, y, 0)), Vector3(.006, .045, .62), .0015)
	Timber.put(self, legs, steel, Transform3D.IDENTITY, 80.0)
	# Boards for its top and the shelf under it, each a little off its neighbour.
	var boards := Mesher.surface()
	for k in 5: Timber.piece(boards, Transform3D(Basis(Vector3.UP, .0022 * sin(k * 4.1)), mid + Vector3(.006 * sin(k * 2.7), DESK_TALL - .021 + .0012 * sin(k * 7.7), -.292 + k * .146)), Vector3(1.90, .040, .1425), .006)
	for k in 4: Timber.piece(boards, Transform3D(Basis(), mid + Vector3(.008 * sin(k * 3.3), .238, -.228 + k * .152)), Vector3(1.74, .024, .146), .005)
	Timber.put(self, boards, Timber.finish("weathered_brown_planks", .62, Color("a9b8ac"), .80), Transform3D.IDENTITY, 80.0)
	var top := mid + Vector3.UP * DESK_TALL
	_scale(place, top + Vector3(.36, 0, -.05))
	_book(place, top + Vector3(-.12, 0, .12))
	_bell(place, top + Vector3(.70, 0, .10))
	# The tray of ice the fish wait in.
	var tray := Mesher.surface()
	_tray(tray, Transform3D(Basis(Vector3.UP, .06), top + Vector3(-.60, .002, .06) + Vector3(-.02, 0, 0)))
	Timber.put(self, tray, place.paint("a3a6a1", .55), Transform3D.IDENTITY, 80.0)
	_ice(place, top + Vector3(-.62, .03, .06), 611)
	# And one empty, with a coil of wet cord, on the shelf below.
	var under := Mesher.surface()
	for k in 2: _tray(under, Transform3D(Basis(Vector3.UP, -.05 + .04 * k), mid + Vector3(.42, .252 + k * .175, .01)))
	Timber.put(self, under, place.paint("2f6187", .55), Transform3D.IDENTITY, 60.0)
	var cord := PackedVector3Array()
	for k in 120: cord.append(mid + Vector3(-.36, .268 + k * .0006, 0) + Vector3(cos(k * .33) * (.17 - k * .0004), 0, sin(k * .33) * (.15 - k * .0004)))
	var coil := Mesher.surface()
	Mesher.rod(coil, cord, .009, 8)
	Timber.put(self, coil, place.paint("8d8258", .95), Transform3D.IDENTITY, 40.0)
	# A shade over the desk, on its flex from the ceiling; the new hall roof
	# sits lower than the old shed, so the flex stops at that underside.
	var hang := top + Vector3(.05, 1.42, .12)
	var rise := maxf(.25, _ceiling - hang.y)
	var flex := Mesher.surface()
	Mesher.rod(flex, PackedVector3Array([hang + Vector3.UP * .03, hang + Vector3(.004, rise * .42, 0), hang + Vector3(0, rise, 0)]), .005, 8)
	Timber.put(self, flex, place.paint("2d2f31", .5, .4), Transform3D.IDENTITY, 60.0)
	_shade(place, hang, Vector3.DOWN)
	place.solid(_in_map(mid + Vector3(0, .5, 0)), Vector3(1.92, 1.0, .74))


## A shop scale with a dial, green enamel: the pan over it, the needle at nought.
func _scale(place, at: Vector3) -> void:
	var body := Mesher.surface()
	Timber.piece(body, Transform3D(Basis(), at + Vector3(0, .030, 0)), Vector3(.30, .040, .26), .014)
	# The case narrows upward in one casting.
	for k in 4: Timber.piece(body, Transform3D(Basis(), at + Vector3(0, .066 + k * .036, -.012)), Vector3(.258 - k * .013, .050, .172 - k * .008), .018)
	var out := Basis(Vector3.RIGHT, PI * .5)
	Mesher.lathe(body, at + Vector3(0, .262, -.070), PackedVector2Array([Vector2(.0006, 0), Vector2(.128, .0), Vector2(.146, .010), Vector2(.150, .024), Vector2(.150, .118), Vector2(.158, .124), Vector2(.160, .138), Vector2(.152, .146), Vector2(.143, .144), Vector2(.140, .130)]), 48, out)
	Mesher.lathe(body, at + Vector3(0, .400, -.010), PackedVector2Array([Vector2(.040, 0), Vector2(.036, .022), Vector2(.020, .032), Vector2(.018, .070), Vector2(.046, .078), Vector2(.048, .086), Vector2(.0006, .088)]), 24)
	for x: float in [-.115, .115]:
		for z: float in [-.095, .095]: Mesher.lathe(body, at + Vector3(x, 0, z), PackedVector2Array([Vector2(.0006, 0), Vector2(.015, 0), Vector2(.017, .012), Vector2(.0006, .013)]), 14)
	Timber.put(self, body, place.paint("2c6f59", .34), Transform3D.IDENTITY, 40.0)
	var pan := Mesher.surface()
	Mesher.lathe(pan, at + Vector3(0, .484, -.010), PackedVector2Array([Vector2(.0006, 0), Vector2(.110, .0), Vector2(.150, .010), Vector2(.178, .030), Vector2(.184, .040), Vector2(.188, .041), Vector2(.186, .034), Vector2(.189, .044), Vector2(.182, .044), Vector2(.176, .034), Vector2(.148, .014), Vector2(.108, .005), Vector2(.0006, .004)]), 56)
	Timber.put(self, pan, Props.finish("b9c0c2", .32, .8), Transform3D.IDENTITY, 40.0)
	var face := at + Vector3(0, .262, .060)
	var card := Mesher.surface()
	Mesher.lathe(card, face - Vector3(0, 0, .004), PackedVector2Array([Vector2(.140, 0), Vector2(.140, .003), Vector2(.0006, .0032)]), 48, out)
	Timber.put(self, card, place.paint("f4f2ec", .5), Transform3D.IDENTITY, 40.0)
	var marks := Mesher.surface()
	for k in 50:
		var a := TAU * k / 50.0
		var long := .020 if k % 10 == 0 else .013 if k % 5 == 0 else .007
		var way := Vector3(sin(a), cos(a), 0)
		Timber.piece(marks, Transform3D(Basis(Vector3.BACK, -a), face + way * (.130 - long * .5)), Vector3(.0028 if k % 5 == 0 else .0014, long, .0012), .0004)
	Timber.put(self, marks, place.paint("1c1c1a", .6), Transform3D.IDENTITY, 14.0)
	for k in 5:
		var a := TAU * k / 5.0
		_figure(place,"%d" % (k * 4), face + Vector3(sin(a) * .094, cos(a) * .094, .0014), .024, Color("20211f"))
	_figure(place,"20 kg", face + Vector3(0, -.036, .0014), .015, Color("20211f"))
	var needle := Mesher.surface()
	Timber.piece(needle, Transform3D(Basis(), face + Vector3(0, .040, .006)), Vector3(.0044, .136, .0014), .0006)
	Mesher.lathe(needle, face + Vector3(0, 0, .002), PackedVector2Array([Vector2(.011, 0), Vector2(.010, .006), Vector2(.0006, .008)]), 18, out)
	Timber.put(self, needle, place.paint("b23a2e", .5), Transform3D.IDENTITY, 14.0)


func _figure(place, words: String, at: Vector3, high: float, ink: Color) -> void:
	var anchor:=Props.label_anchor(self)
	place.later(func():
		var l := Label3D.new()
		l.text = words
		l.font = preload("res://maps/PlaceFont.gd").font()
		l.font_size = 64
		l.pixel_size = high / 64.0
		l.modulate = ink
		l.outline_size = 0
		l.shaded = true
		l.double_sided = false
		l.position = at
		l.visibility_range_end = 9.0
		Props.attach_label(self,l,anchor)
	)


## The day book lying open on its boards, its leaves curling, a pencil across it.
func _book(place, at: Vector3) -> void:
	var turn := Basis(Vector3.UP, .14)
	var cover := Mesher.surface()
	Timber.piece(cover, Transform3D(turn, at + Vector3(0, .003, 0)), Vector3(.372, .005, .262), .002)
	Timber.put(self, cover, place.paint("2f5f9e", .8), Transform3D.IDENTITY, 14.0)
	for s: float in [-1.0, 1.0]:
		var rows := []
		for j in 5:
			var row := []
			for i in 17:
				var u := i / 16.0
				# The leaves rise from the fold and fall away to the edge.
				row.append(at + turn * Vector3(s * u * .178, .006 + .013 * sin(PI * pow(u, .55)) * (1.0 - .25 * u) + .002 * u, lerpf(-.124, .124, j / 4.0)))
			rows.append(row)
		var leaf := MeshInstance3D.new()
		leaf.mesh = Timber.skin(rows)
		leaf.material_override = place.paint("efe8d6", .92)
		leaf.visibility_range_end = 14.0
		leaf.set_meta(&"open", true)
		add_child(leaf)
	var ink := Mesher.surface()
	for side: float in [-1.0, 1.0]:
		for k in 11:
			for part in 3:
				var long: float = [.050, .022, .026][part] * (.7 + .3 * Mesher.salt(k * 3.1 + part + side))
				if Mesher.salt(k * 5.7 + part * 2.3 + side * 9.0) < .15: continue
				var u: float = [.32, .60, .82][part]
				var y := .006 + .013 * sin(PI * pow(u, .55)) * (1.0 - .25 * u) + .002 * u
				Timber.piece(ink, Transform3D(turn, at + turn * Vector3(side * u * .178, y + .0006, -.104 + k * .0195)), Vector3(long, .0008, .0036), .0003)
	Timber.put(self, ink, place.paint("3a3f4a", .9), Transform3D.IDENTITY, 6.0)
	var pencil := Mesher.surface()
	var tip := at + turn * Vector3(.118, .0235, .052)
	Mesher.lathe(pencil, tip, PackedVector2Array([Vector2(.0004, 0), Vector2(.0010, .003), Vector2(.0036, .014), Vector2(.0038, .150), Vector2(.0004, .1505)]), 6, Basis(Vector3.UP, 1.0) * Basis(Vector3.RIGHT, PI * .5 - .03))
	Timber.put(self, pencil, place.paint("c78a1b", .6), Transform3D.IDENTITY, 8.0)


## The brass hand bell the morning is opened with (scripts/audio/MarketBell.gd).
func _bell(place, at: Vector3) -> void:
	var brass := Mesher.surface()
	Mesher.lathe(brass, at, PackedVector2Array([Vector2(.0006, 0), Vector2(.050, .0), Vector2(.056, .0015), Vector2(.057, .006), Vector2(.050, .016), Vector2(.041, .034), Vector2(.036, .056), Vector2(.031, .072), Vector2(.020, .081), Vector2(.008, .084), Vector2(.008, .092), Vector2(.0006, .093)]), 40)
	Timber.put(self, brass, _brass(), Transform3D.IDENTITY, 14.0)
	var grip := Mesher.surface()
	Mesher.lathe(grip, at + Vector3(0, .090, 0), PackedVector2Array([Vector2(.006, 0), Vector2(.010, .004), Vector2(.009, .014), Vector2(.0125, .034), Vector2(.0135, .056), Vector2(.010, .076), Vector2(.0125, .084), Vector2(.009, .092), Vector2(.0006, .094)]), 20)
	Timber.put(self, grip, Timber.finish("dark_wooden_planks", 3.0, Color("a07a58"), .6), Transform3D.IDENTITY, 14.0)


static func _brass() -> StandardMaterial3D:
	var m := Timber.finish("rust_coarse_01", 5.0, Color("c49a4a"), .34)
	m.albedo_texture = null
	m.albedo_color = Color("c49a4a")
	m.metallic = .92
	m.normal_scale = .35
	return m


## Ice shovelled into a tray: broken lumps, no two the same way up.
func _ice(place, at: Vector3, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var poses := [[], [], []]
	for i in 240:
		var x := rng.randf_range(-.262, .262)
		var z := rng.randf_range(-.165, .165)
		var heap := .135 * (1.0 - .55 * pow(absf(x) / .27, 2.0) - .35 * pow(absf(z) / .17, 2.0)) + .02 * sin(x * 21.0 + z * 13.0)
		var size := rng.randf_range(.026, .058)
		poses[i % 3].append(Transform3D(Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU).scaled(Vector3(size, size * rng.randf_range(.5, .9), size * rng.randf_range(.7, 1.0))), at + Vector3(x, heap - rng.randf_range(0.0, .02), z)))
	var clear := StandardMaterial3D.new()
	clear.albedo_color = Color(.80, .88, .91)
	clear.roughness = .16
	clear.metallic_specular = .6
	clear.rim_enabled = true
	clear.rim = .35
	var grain: Dictionary = preload("res://maps/Fidelity.gd").scan("concrete_wall_007")
	if not grain.is_empty():
		clear.normal_enabled = true
		clear.normal_texture = grain.normal
		clear.normal_scale = .6
		clear.uv1_triplanar = true
		clear.uv1_scale = Vector3.ONE * 2.2
	for k in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = RockKit.rock(640 + k, .30, .35, 1)
		mm.instance_count = poses[k].size()
		for i in poses[k].size(): mm.set_instance_transform(i, poses[k][i])
		var o := MultiMeshInstance3D.new()
		o.multimesh = mm
		o.material_override = clear
		o.visibility_range_end = 30.0
		add_child(o)


# --- The trays ---------------------------------------------------------------------

## Stacked by the desk as they come off the boats, and laid in two compact
## rows by it, clear of the hall's pillars, washstand, cart and lamp posts.
func _trays(place) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 733
	var by := {}
	for c: String in ["2f6187", "a8893a", "2a6a5a", "a3a6a1"]: by[c] = Mesher.surface()
	for stack: Array in [[-5.35, .02, 6, "2f6187"], [-5.37, .47, 4, "2a6a5a"], [-6.10, -.02, 8, "a8893a"], [-6.13, .46, 5, "2f6187"]]:
		var turn := rng.randf_range(-.06, .06)
		for k: int in stack[2]:
			var hue: String = stack[3] if rng.randf() < .8 else "a3a6a1"
			_tray(by[hue], Transform3D(Basis(Vector3.UP, PI * .5 + turn + rng.randfn(0.0, .025)), Vector3(stack[0] + rng.randfn(0.0, .008), _foot + .004 + k * .175, stack[1] + rng.randfn(0.0, .008))))
		place.solid(_in_map(Vector3(stack[0], _foot + stack[2] * .0875, stack[1])), Vector3(.46, stack[2] * .175, .66))
	for row in 2:
		for k in 4:
			var hue: String = ["2a6a5a", "a8893a", "2f6187", "2a6a5a"][(k + row * 2) % 4]
			_tray(by[hue], Transform3D(Basis(Vector3.UP, rng.randfn(0.0, .03)), Vector3(-8.2 - k * .62 + rng.randfn(0.0, .010), _foot + .004, .70 - row * .48 + rng.randfn(0.0, .010))))
	place.solid(_in_map(Vector3(-9.13, _foot + .10, .46)), Vector3(2.48, .20, .88))
	for c: String in by: Timber.put(self, by[c], place.paint(c, .55), Transform3D.IDENTITY, 80.0)


# --- The writing -------------------------------------------------------------------

## Writes the day up. The picture is drawn once and kept.
func _chalk(on: int) -> void:
	day = on
	if _slate == null: return
	if _writing != null: _writing.queue_free()
	_writing = SubViewport.new()
	_writing.size = Vector2i(SIZE * FINE)
	_writing.transparent_bg = true
	_writing.disable_3d = true
	_writing.render_target_update_mode = SubViewport.UPDATE_ONCE
	var hand := Hand.new()
	hand.day = on
	hand.says = FishMarket.board(on, Catalog._rows)
	_writing.add_child(hand)
	add_child(_writing)
	_slate.set_shader_parameter("writing", _writing.get_texture())
	_slate.set_shader_parameter("written", 1.0)


class Hand extends Control:
	## The auctioneer's hand: letters of uneven size and slope, ruled off with
	## lines that are not quite straight.
	const FONT := preload("res://Gowun.ttf")
	const WHITE := Color(.90, .91, .86)
	const YELLOW := Color(.96, .85, .42)
	const RED := Color(.95, .56, .47)
	var says := {}
	var day := 0
	var _rng := RandomNumberGenerator.new()

	## Writes from `at`, the foot of the first letter, and says where it ended.
	func _write(words: String, at: Vector2, size_px: float, tone := WHITE, press := 1.0) -> float:
		var x := at.x
		for c in words:
			var big := int(size_px * _rng.randf_range(.95, 1.05))
			var foot := Vector2(x, at.y + _rng.randfn(0.0, size_px * .016))
			draw_set_transform(foot, _rng.randfn(-.012, .022), Vector2.ONE)
			# Gone over twice, as chalk is, so a stroke is as wide as its stub.
			for twice in 3:
				var off := Vector2.from_angle(twice * 2.1 + .4) * size_px * .017 * press
				draw_string(FONT, off, c, HORIZONTAL_ALIGNMENT_LEFT, -1, big, Color(tone, .62 + .2 * _rng.randf()))
			x += FONT.get_string_size(c, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x + size_px * _rng.randf_range(-.02, .03)
		draw_set_transform(Vector2.ZERO)
		return x

	func _rule(from: Vector2, to: Vector2, wide: float, tone := WHITE) -> void:
		var path := PackedVector2Array()
		var bow := _rng.randfn(0.0, 5.0)
		for k in 25:
			var t := k / 24.0
			path.append(from.lerp(to, t) + Vector2(0, bow * sin(PI * t) + _rng.randfn(0.0, .8)))
		draw_polyline(path, Color(tone, .75), wide, true)

	func _draw() -> void:
		_rng.seed = day * 31 + 7
		var date: Dictionary = Time.get_date_dict_from_unix_time(day * 86400)
		var wide := SIZE.x * FINE
		_write("오늘 시세", Vector2(64, 128), 92, WHITE, 1.3)
		_write("%d월 %d일" % [date.month, date.day], Vector2(wide - 330, 122), 60)
		_rule(Vector2(52, 160), Vector2(wide - 56, 156), 7.0)
		_write("귀한 물고기", Vector2(66, 226), 44, YELLOW)
		var y := 334.0
		for one: Dictionary in says.scarce:
			_write(str(Catalog._rows[one.row].name).trim_prefix("중위도 "), Vector2(96, y), 98, WHITE, 1.2)
			var small := "%dcm 이상" % one.min_cm if one.min_cm > 0 else ""
			if small != "": _write(small, Vector2(650, y - 6), 50)
			_write("%s배" % String.num(one.times, 1).trim_suffix(".0"), Vector2(1010, y), 100, YELLOW, 1.3)
			_write("%d마리" % one.most, Vector2(1290, y - 4), 66)
			y += 122.0
		_rule(Vector2(60, y - 72), Vector2(wide - 70, y - 78), 4.5)
		var names := ", ".join(PackedStringArray(says.plenty.map(func(row: int) -> String: return str(Catalog._rows[row].name).trim_prefix("중위도 "))))
		var x := _write("많이 들어옴", Vector2(66, y + 2), 44, RED)
		_write(names, Vector2(x + 44, y + 6), 62)
