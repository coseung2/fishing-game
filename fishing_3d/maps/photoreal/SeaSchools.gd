extends "res://maps/SeaLife.gd"
## What swims under the boat: horse mackerel and chub mackerel drawn to her
## shade and to the bait that goes over the side, a couple of metres down
## where the water still shows them. What is heard is the sea, the boat
## working at her anchor and, close to the reef head, gulls.

## The sea's own colour and how fast it takes a fish back (Shoal.gdshader).
var sea := Vector3(.0035, .017, .026)
## The skins, one for each of `clouds` in turn, and their lengths.
var skins := ['jeongaengi', 'godeungeo']
var longs := [.23, .30]
var _waters: Array[ShaderMaterial] = []
var _share := -1.0


func _init() -> void:
	super()
	calls = [{'id': 'dock_creak', 'name': '뱃전 삐걱이는 소리', 'takes': 3, 'from': 'pier', 'db': -20.0, 'gap': {'dawn': 21.0, 'day': 21.0, 'dusk': 21.0, 'night': 21.0}, 'wet': true}]


## The creak comes from the bow, where the anchor line pulls.
func _from(_kind: String) -> Vector3: return Vector3(0, 1.6, -7.4)


static func heard(_period_id: String, weather_id: String) -> PackedStringArray:
	return PackedStringArray(['빗소리', '너울', '삐걱이는 배'] if weather_id == 'rain' else ['너울', '삐걱이는 배', '갈매기'])


func _set_shoals() -> void:
	tint = Vector3.ONE
	var shapes := []
	for k in skins.size():
		skin = skins[k]
		shapes.append([_school(false), _school(true)])
	for i in clouds.size():
		var c: Array = clouds[i]
		var path := PackedVector3Array()
		for k in 48:
			var u := k * TAU / 48.0
			path.append(Vector3(c[0] + c[2] * cos(u), -c[3] - .35 * sin(u * 2.0), c[1] + c[2] * .62 * sin(u)))
		_shoal(shapes[i % shapes.size()], path, c[4], longs[i % longs.size()], 1.3 + c[4] * .010, .55)
	for s in _shoals:
		# Not one flat sheet of the same fish: some deep under the others and
		# half lost, a few up near the light, young ones among the grown.
		for i: int in s.nodes[0].multimesh.instance_count:
			var place: Transform3D = s.nodes[0].multimesh.get_instance_transform(i)
			place = Transform3D(place.basis * rng.randf_range(.74, 1.16), place.origin + Vector3.UP * (-.05 - 1.4 * pow(rng.randf(), 1.4)))
			for node in s.nodes: node.multimesh.set_instance_transform(i, place)
		for node in s.nodes:
			for surface in node.multimesh.mesh.get_surface_count():
				var m: ShaderMaterial = node.multimesh.mesh.surface_get_material(surface)
				_waters.append(m)
				m.set_shader_parameter('haze', .50)
				m.set_shader_parameter('cruise', .16)
				m.set_shader_parameter('sheen', 0.0)
		s.nodes[0].visibility_range_end = 9.0
		s.nodes[-1].visibility_range_begin = 9.0
		s.nodes[-1].visibility_range_end = 30.0
	daylight(1.0)


## The sea and its light by the hour, 1 at noon. Seen from above it is their
## backs one sees, no paler than the water; a flank that turns over shows.
func daylight(share: float) -> void:
	if is_equal_approx(share, _share): return
	_share = share
	for m: ShaderMaterial in _waters:
		m.set_shader_parameter('water', sea * share)
		m.set_shader_parameter('soft', Vector3(3.6, 1.3, 1.25) * share)
