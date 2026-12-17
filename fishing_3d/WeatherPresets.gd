extends RefCounted
## Authored lighting keyframes, not a clock simulation. Weight order is clear, gold, mist.

enum Id { CLEAR, GOLDEN_HOUR, MORNING_FOG }

const COUNT := 3
const CLEAR_WEIGHTS := Vector3(1.0, 0.0, 0.0)
const OLD_WIND := Vector2(0.92848, 0.37139)
const LABELS := ["산빛 저녁", "황금 노을", "아침 안개"]
const HOURS := [18.0, 19.5, 6.5]
# 204 degrees (= -156) faces across the lake from the starting pier.
# Use the unwrapped 72 -> 204 arc so the moving low light follows the short turn.
const SUN_PITCH := Vector3(-32.0, -6.0, -14.0)
const SUN_YAW := Vector3(72.0, 204.0, 72.0)

class Frame extends RefCounted:
	var sun_rotation: Vector3
	var sun_color: Color
	var sun_energy: float
	var ambient_color: Color
	var ambient_energy: float
	var fog_color: Color
	var fog_density: float
	var wind: Vector2
	var wave: float
	var water_tint: Vector3
	var sky_payload: Vector4

static func goal(id: int) -> Vector3:
	match id:
		Id.GOLDEN_HOUR: return Vector3(0.0, 1.0, 0.0)
		Id.MORNING_FOG: return Vector3(0.0, 0.0, 1.0)
		_: return CLEAR_WEIGHTS

static func sample(weights: Vector3) -> Frame:
	var value := Frame.new()
	var yaw := SUN_YAW.dot(weights)
	value.sun_rotation = Vector3(SUN_PITCH.dot(weights), yaw, 0.0)
	value.sun_color = _color(Color("ffe3ba"), Color("ffbe80"), Color("dbe6ef"), weights)
	value.sun_energy = Vector3(1.04, 0.83, 0.55).dot(weights)
	value.ambient_color = _color(Color("c3d2dc"), Color("a69387"), Color("a9bcc7"), weights)
	value.ambient_energy = Vector3(0.73, 0.57, 0.55).dot(weights)
	value.fog_color = _color(Color("97abb4"), Color("c58e70"), Color("c8d6dd"), weights)
	value.fog_density = Vector3(0.0056, 0.0045, 0.0140).dot(weights)
	value.wind = OLD_WIND * weights.x + Vector2(0.8660254, 0.5) * weights.y + Vector2(0.9701425, 0.2425356) * weights.z
	value.wave = Vector3(1.0, 0.81, 0.62).dot(weights)
	value.water_tint = Vector3.ONE * weights.x + Vector3(1.06, 0.98, 0.89) * weights.y + Vector3(0.95, 1.01, 1.04) * weights.z
	# Do not calculate or write any special sky value at the exact stock endpoint.
	var bearing := deg_to_rad(yaw)
	value.sky_payload = Vector4.ZERO if weights == CLEAR_WEIGHTS else Vector4(weights.y, weights.z, sin(bearing), cos(bearing))
	return value

static func _color(clear: Color, gold: Color, mist: Color, weights: Vector3) -> Color:
	return Color(
			Vector3(clear.r, gold.r, mist.r).dot(weights),
			Vector3(clear.g, gold.g, mist.g).dot(weights),
			Vector3(clear.b, gold.b, mist.b).dot(weights))
